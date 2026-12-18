class_name Pedestrian
extends Node3D
## Someone on foot, seen from a distance: a hooded figure that walks round a block's pavement and runs from
## gunfire and from fast cars. It has no collision body; it keeps out of the way instead.
##
## Routes come from the navigation mesh when the world has one, so a run for cover goes round buildings.
## Without one it walks straight at where it is going. Either way its feet are put on the ground under it,
## because the navigation mesh floats above the ground.

const WALK_SPEED := 1.4
const RUN_SPEED := 4.5
## How long a fright lasts.
const SCATTER_SECONDS := 6.0
## How far it tries to get from what frightened it.
const FLEE_DISTANCE := 25.0
## A car this fast (m/s), this close (m), is a threat.
const FAST_CAR_SPEED := 12.0
const CAR_FEAR_RADIUS := 14.0
## Physics ticks between looks for fast cars.
const LOOK_EVERY_TICKS := 8
const HEIGHT := 1.75
## How fast it turns to face the way it is going, in radians per second.
const TURN_SPEED := 8.0
const LAYER_WORLD_MASK := 1

const _COATS: Array[Color] = [
	Color(0.12, 0.13, 0.16), Color(0.25, 0.2, 0.16), Color(0.16, 0.22, 0.2), Color(0.3, 0.3, 0.32), Color(0.2, 0.14, 0.2)
]

static var _figure: CapsuleMesh
static var _coat_materials: Array[StandardMaterial3D] = []
static var _fear_shape: SphereShape3D

## The corners of the pavement it walks round, in order.
var beat := PackedVector3Array()

var _rng: Rng
var _next_corner := 0
## +1 walks the corners in order, -1 the other way round.
var _step := 1
var _path := PackedVector3Array()
var _path_index := 0
var _scatter_left := 0.0
var _ticks_to_look := 0


## `corners` is the beat, `next_corner` the index of the corner to walk to first, and `step` is +1 or -1 for
## which way round. Call before the pedestrian enters the tree.
func setup(corners: PackedVector3Array, next_corner: int, step: int, rng: Rng) -> void:
	beat = corners
	_next_corner = next_corner
	_step = step
	_rng = rng
	_ticks_to_look = rng.randi_range(0, LOOK_EVERY_TICKS - 1)


func _ready() -> void:
	if _figure == null:
		_figure = CapsuleMesh.new()
		_figure.radius = 0.24
		_figure.height = HEIGHT
		_fear_shape = SphereShape3D.new()
		_fear_shape.radius = CAR_FEAR_RADIUS
		for coat in _COATS:
			var material := StandardMaterial3D.new()
			material.albedo_color = coat
			material.roughness = 0.9
			_coat_materials.append(material)
	var body := MeshInstance3D.new()
	body.name = "Figure"
	body.mesh = _figure
	body.position.y = HEIGHT * 0.5
	body.material_override = _rng.pick(_coat_materials) if _rng != null else _coat_materials[0]
	add_child(body)


func is_scattering() -> bool:
	return _scatter_left > 0.0


## Runs away from `threat` for SCATTER_SECONDS, then goes back to its beat. For a threat that is moving,
## give its velocity: the pedestrian then runs out of its path, not along it.
func scatter(threat: Vector3, threat_velocity := Vector3.ZERO) -> void:
	_scatter_left = SCATTER_SECONDS
	var away := global_position - threat
	away.y = 0.0
	var travel := Vector3(threat_velocity.x, 0.0, threat_velocity.z).normalized()
	away -= travel * away.dot(travel)
	if away.length() < 0.1:
		away = Vector3.RIGHT.rotated(Vector3.UP, (_rng.randf() if _rng != null else 0.0) * TAU)
	_go_to(global_position + away.normalized() * FLEE_DISTANCE)


func _physics_process(delta: float) -> void:
	if _scatter_left > 0.0:
		_scatter_left -= delta
		if _scatter_left <= 0.0:
			_path = PackedVector3Array()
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


# The height of the ground at `at`, or the height it is already at where there is no ground to find.
func _ground_under(at: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.0, at + Vector3.DOWN * 2.0, LAYER_WORLD_MASK)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position.y if not hit.is_empty() else at.y


func _look_for_fast_cars() -> void:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _fear_shape
	query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP)
	query.collision_mask = LAYER_WORLD_MASK
	for hit in get_world_3d().direct_space_state.intersect_shape(query):
		var body := hit.collider as RigidBody3D
		if body != null and body.linear_velocity.length() >= FAST_CAR_SPEED:
			scatter(body.global_position, body.linear_velocity)
			return
