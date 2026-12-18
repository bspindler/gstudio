class_name Pedestrian
extends CharacterBody3D
## Someone on foot, seen from a distance: a hooded figure that walks round a block's pavement and runs from
## gunfire and from fast cars.
##
## Its body is a capsule on the "people" physics layer (LAYER_PEOPLE). Nothing collides with that layer, so
## a car's body is never stopped dead by a person. Instead:
##   - traffic's look-ahead rays include the layer, so traffic brakes for a pedestrian in the road;
##   - a pedestrian that a moving car reaches is knocked down: it is thrown clear of the car, falls over,
##     lies there for DOWN_SECONDS, then gets up and walks back to its beat. The signal is `knocked_down`.
##   - a bullet finds the layer too. A pedestrian that is shot falls the same way (hit_by_gunfire), and its
##     body is tagged Ballistics.FLESH, which stops the round.
##
## Routes come from the navigation mesh when the world has one, so a run for cover goes round buildings.
## Without one it walks straight at where it is going. Either way its feet are put on the ground under it,
## because the navigation mesh floats above the ground. Only the static world counts as ground: a car is
## never something to stand on.

## The pedestrian was knocked down. `by` is the car that did it, or null when it was shot.
signal knocked_down(by: Node3D)

## The physics layer pedestrians are on, numbered as in the editor, and the same layer as a mask bit.
const LAYER_PEOPLE := 4
const PEOPLE_MASK := 1 << (LAYER_PEOPLE - 1)

const WALK_SPEED := 1.4
const RUN_SPEED := 4.5
## How long a fright lasts.
const SCATTER_SECONDS := 6.0
## How far it tries to get from what frightened it.
const FLEE_DISTANCE := 25.0
## A car is a threat when it is coming this fast (m/s) and will pass within this many metres...
const FAST_CAR_SPEED := 17.0
const FAST_CAR_PASS_M := 10.0
## ...or when it is coming straight at the pedestrian too fast to stop short of them, braking at
## CAR_BRAKING (m/s^2) and leaving STOP_SHORT_M.
const AIMED_CAR_PASS_M := 2.5
const CAR_BRAKING := 5.0
const STOP_SHORT_M := 3.0
## How far away it notices cars, and the physics ticks between looks.
const CAR_FEAR_RADIUS := 14.0
const LOOK_EVERY_TICKS := 8
## A car touching it at this speed (m/s) or more knocks it down. Slower, it steps out of the way.
const KNOCK_DOWN_SPEED := 1.5
## A knocked-down pedestrian is thrown at this share of the car's speed, and this fast (m/s) to the side,
## away from the car's middle. It slides to rest at SLIDE_DECEL.
const KNOCK_SPEED_SHARE := 0.6
const KNOCK_SIDE_SPEED := 2.5
const SLIDE_DECEL := 12.0
## A pedestrian that is shot is thrown this fast (m/s) along the bullet's way.
const SHOT_THROW_SPEED := 2.0
## A pedestrian that has taken this much gunfire damage, in all, does not get up again.
const STAY_DOWN_DAMAGE := 40.0
## How long it lies there, and how long falling over and getting up each take.
const DOWN_SECONDS := 4.0
const FALL_SECONDS := 0.35
const RISE_SECONDS := 0.8
const HEIGHT := 1.75
const RADIUS := 0.24
## How fast it turns to face the way it is going, in radians per second.
const TURN_SPEED := 8.0
const LAYER_WORLD_MASK := 1

const _COATS: Array[Color] = [
	Color(0.12, 0.13, 0.16), Color(0.25, 0.2, 0.16), Color(0.16, 0.22, 0.2), Color(0.3, 0.3, 0.32), Color(0.2, 0.14, 0.2)
]

static var _figure: CapsuleMesh
static var _body_shape: CapsuleShape3D
static var _coat_materials: Array[StandardMaterial3D] = []
static var _fear_shape: SphereShape3D

## The corners of the pavement it walks round, in order. Empty, it stands where it is.
var beat := PackedVector3Array()

var _rng: Rng
var _next_corner := 0
## +1 walks the corners in order, -1 the other way round.
var _step := 1
var _path := PackedVector3Array()
var _path_index := 0
var _scatter_left := 0.0
var _ticks_to_look := 0
## Seconds since it was knocked down. INF when it is on its feet.
var _down_for := INF
## The speed it is still sliding at after being thrown.
var _thrown := Vector3.ZERO
## The gunfire damage it has taken.
var _wounds := 0.0
## The capsule and the figure hang from this, which tips over when the pedestrian falls.
var _frame: Node3D


## `corners` is the beat, `next_corner` the index of the corner to walk to first, and `step` is +1 or -1 for
## which way round. Call before the pedestrian enters the tree.
func setup(corners: PackedVector3Array, next_corner: int, step: int, rng: Rng) -> void:
	beat = corners
	_next_corner = next_corner
	_step = step
	_rng = rng
	_ticks_to_look = rng.randi_range(0, LOOK_EVERY_TICKS - 1)


## Starts a pedestrian that has walked before on a new beat, as setup() does for a new one: on its feet,
## calm, with nowhere yet to go. Place it afterwards.
func start_again(corners: PackedVector3Array, next_corner: int, step: int, rng: Rng) -> void:
	setup(corners, next_corner, step, rng)
	_path = PackedVector3Array()
	_path_index = 0
	_scatter_left = 0.0
	_down_for = INF
	_thrown = Vector3.ZERO
	if _frame != null:
		_tip(0.0)


func _init() -> void:
	collision_layer = PEOPLE_MASK
	collision_mask = 0
	set_meta(Ballistics.MATERIAL_META, Ballistics.FLESH)


func _ready() -> void:
	if _figure == null:
		_figure = CapsuleMesh.new()
		_figure.radius = RADIUS
		_figure.height = HEIGHT
		_body_shape = CapsuleShape3D.new()
		_body_shape.radius = RADIUS
		_body_shape.height = HEIGHT
		_fear_shape = SphereShape3D.new()
		_fear_shape.radius = CAR_FEAR_RADIUS
		for coat in _COATS:
			var material := StandardMaterial3D.new()
			material.albedo_color = coat
			material.roughness = 0.9
			_coat_materials.append(material)
	# Collision shapes must be direct children of the body, so the shape is tipped alongside the figure.
	var shape := CollisionShape3D.new()
	shape.name = "Body"
	shape.shape = _body_shape
	shape.position.y = HEIGHT * 0.5
	add_child(shape)
	_frame = Node3D.new()
	_frame.name = "Frame"
	add_child(_frame)
	var figure := MeshInstance3D.new()
	figure.name = "Figure"
	figure.mesh = _figure
	# It moves, so it is left out of the scene the global illumination is worked out from.
	figure.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	figure.position.y = HEIGHT * 0.5
	figure.material_override = _rng.pick(_coat_materials) if _rng != null else _coat_materials[0]
	_frame.add_child(figure)


func is_scattering() -> bool:
	return _scatter_left > 0.0


## True from the moment it is knocked down until it is back on its feet.
func is_down() -> bool:
	return _down_for < DOWN_SECONDS + RISE_SECONDS


## Runs away from `threat` for SCATTER_SECONDS, then goes back to its beat. For a threat that is moving,
## give its velocity: the pedestrian then runs out of its path, not along it. One lying on the ground
## stays there.
func scatter(threat: Vector3, threat_velocity := Vector3.ZERO) -> void:
	if is_down():
		return
	_scatter_left = SCATTER_SECONDS
	var away := global_position - threat
	away.y = 0.0
	var travel := Vector3(threat_velocity.x, 0.0, threat_velocity.z).normalized()
	away -= travel * away.dot(travel)
	if away.length() < 0.1:
		away = Vector3.RIGHT.rotated(Vector3.UP, (_rng.randf() if _rng != null else 0.0) * TAU)
	_go_to(global_position + away.normalized() * FLEE_DISTANCE)


## Knocks the pedestrian over, as a car moving at `car_velocity` with its middle at `car_position` does.
func knock_down(car_position: Vector3, car_velocity: Vector3, by: Node3D = null) -> void:
	if is_down():
		return
	var travel := Vector3(car_velocity.x, 0.0, car_velocity.z)
	var aside := global_position - car_position
	aside.y = 0.0
	if travel.length() > 0.01:
		aside -= travel.normalized() * aside.dot(travel.normalized())
	if aside.length() < 0.05:
		aside = travel.cross(Vector3.UP)
	_fall(travel * KNOCK_SPEED_SHARE + aside.normalized() * KNOCK_SIDE_SPEED, by)


## A bullet travelling along `dir` hit the pedestrian with `amount` of damage. Gunfire calls this on the body
## it hit. A pedestrian on its feet is knocked over; one that has taken STAY_DOWN_DAMAGE in all stays down.
## True when this hit knocked it over, false when it was down already.
func hit_by_gunfire(dir: Vector3, amount := 0.0) -> bool:
	_wounds += maxf(amount, 0.0)
	if is_down():
		return false
	var along := Vector3(dir.x, 0.0, dir.z)
	_fall(along.normalized() * SHOT_THROW_SPEED if along.length() > 0.01 else Vector3.ZERO, null)
	return true


## True for a pedestrian that will not get up: it has taken STAY_DOWN_DAMAGE of gunfire.
func stays_down() -> bool:
	return _wounds >= STAY_DOWN_DAMAGE


# Goes down, sliding off at `thrown`.
func _fall(thrown: Vector3, by: Node3D) -> void:
	_down_for = 0.0
	_scatter_left = 0.0
	_path = PackedVector3Array()
	_path_index = 0
	_thrown = thrown
	if _thrown.length() > 0.01:
		# It falls the way it is thrown.
		rotation.y = atan2(-_thrown.x, -_thrown.z)
	knocked_down.emit(by)


func _physics_process(delta: float) -> void:
	if is_down():
		_lie_down(delta)
		return
	if _scatter_left > 0.0:
		_scatter_left -= delta
		if _scatter_left <= 0.0:
			_path = PackedVector3Array()
	if _touched_by_a_car():
		return
	_ticks_to_look -= 1
	if _ticks_to_look <= 0:
		_ticks_to_look = LOOK_EVERY_TICKS
		_look_for_fast_cars()
	if _path_index >= _path.size():
		if is_scattering():
			# It has run as far as it meant to and waits there until the fright passes.
			return
		if beat.is_empty():
			return
		_go_to(beat[_next_corner])
		_next_corner = posmod(_next_corner + _step, beat.size())
	_walk(delta)


func _walk(delta: float) -> void:
	var left := (RUN_SPEED if is_scattering() else WALK_SPEED) * delta
	var at := global_position
	while left > 0.0 and _path_index < _path.size():
		var to := _path[_path_index] - at
		to.y = 0.0
		var distance := to.length()
		if distance <= left:
			at += to
			left -= distance
			_path_index += 1
		else:
			at += to / distance * left
			rotation.y = rotate_toward(rotation.y, atan2(-to.x, -to.z), TURN_SPEED * delta)
			left = 0.0
	at.y = _ground_under(at)
	global_position = at


# Thrown, lying and getting up: slides to rest where it was thrown, tips over, waits, and stands again.
func _lie_down(delta: float) -> void:
	_down_for += delta
	if stays_down():
		# Held at lying flat, short of the moment it would start to rise.
		_down_for = minf(_down_for, DOWN_SECONDS)
	var at := global_position + _thrown * delta
	_thrown = _thrown.move_toward(Vector3.ZERO, SLIDE_DECEL * delta)
	at.y = _ground_under(at)
	global_position = at
	# 0 standing, 1 flat on the ground.
	var flat := clampf(_down_for / FALL_SECONDS, 0.0, 1.0)
	if _down_for > DOWN_SECONDS:
		flat = 1.0 - clampf((_down_for - DOWN_SECONDS) / RISE_SECONDS, 0.0, 1.0)
	_tip(flat)
	if not is_down():
		_down_for = INF
		_tip(0.0)


# Tips the figure and its collision capsule forward by `flat` of a right angle, lifted so that, lying down,
# it rests on the ground and not half in it.
func _tip(flat: float) -> void:
	var tipped := Transform3D(Basis(Vector3.RIGHT, -flat * PI * 0.5), Vector3(0.0, RADIUS * flat, 0.0))
	_frame.transform = tipped
	var shape: CollisionShape3D = $Body
	shape.transform = tipped * Transform3D(Basis.IDENTITY, Vector3(0.0, HEIGHT * 0.5, 0.0))


# Sets the route to `target`: along the navigation mesh when there is one, else straight there.
func _go_to(target: Vector3) -> void:
	_path = PackedVector3Array([target])
	_path_index = 0
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return
	var route := NavigationServer3D.map_get_path(map, global_position, target, true)
	if not route.is_empty():
		_path = route


# The height of the ground at `at`, or the height it is already at where there is no ground to find. Only
# the static world is ground: the ray looks straight through cars and anything else that moves.
func _ground_under(at: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.0, at + Vector3.DOWN * 2.0, LAYER_WORLD_MASK)
	var space := get_world_3d().direct_space_state
	var seen_through: Array[RID] = []
	for attempt in 4:
		query.exclude = seen_through
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		if hit.collider is StaticBody3D:
			return hit.position.y
		seen_through.append(hit.rid)
	return at.y


# Deals with a car that has reached the pedestrian: a moving one knocks it down, a crawling one makes it
# step aside. True when it was knocked down.
func _touched_by_a_car() -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _body_shape
	query.transform = global_transform.translated_local(Vector3(0.0, HEIGHT * 0.5, 0.0))
	query.collision_mask = LAYER_WORLD_MASK
	for hit in get_world_3d().direct_space_state.intersect_shape(query, 8):
		var car := hit.collider as RigidBody3D
		if car == null:
			continue
		if car.linear_velocity.length() >= KNOCK_DOWN_SPEED:
			knock_down(car.global_position, car.linear_velocity, car)
			return true
		if not is_scattering():
			scatter(car.global_position)
	return false


func _look_for_fast_cars() -> void:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _fear_shape
	query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP)
	query.collision_mask = LAYER_WORLD_MASK
	for hit in get_world_3d().direct_space_state.intersect_shape(query):
		var car := hit.collider as RigidBody3D
		if car != null and _is_threat(car):
			scatter(car.global_position, car.linear_velocity)
			return


# A car is a threat when it is coming and will pass close: fast and near, or straight at the pedestrian
# and too fast to stop. Traffic keeping to its lane at street speed is not, nor is a car that is braking
# for the pedestrian in good time.
func _is_threat(car: RigidBody3D) -> bool:
	var velocity := Vector3(car.linear_velocity.x, 0.0, car.linear_velocity.z)
	var speed := velocity.length()
	if speed < KNOCK_DOWN_SPEED:
		return false
	var to_me := global_position - car.global_position
	to_me.y = 0.0
	var travel := velocity / speed
	var ahead := to_me.dot(travel)
	if ahead < 0.0:
		return false
	var passes_at := (to_me - travel * ahead).length()
	if speed >= FAST_CAR_SPEED and passes_at < FAST_CAR_PASS_M:
		return true
	return passes_at < AIMED_CAR_PASS_M and speed * speed / (2.0 * CAR_BRAKING) > ahead - STOP_SHORT_M
