class_name TrafficSpawner
extends Node3D
## Keeps the streets round the player alive: a set number of traffic cars and pedestrians, the traffic
## lights' signal heads, and the rail crossing's gate.
##
## Add it to the world, call setup(), and set `player` (and `camera`, when there is one). Each physics tick
## it tops the counts up, a car or two at a time, and takes away what the player has left behind.
##   - Cars appear in a lane within RADIUS of the player, never within MIN_SPAWN_DISTANCE of them and never
##     where they could see it happen. A car further than RADIUS goes once it is out of view, and never
##     while the player can see it.
##   - Pedestrians appear on the pavements, further off, under the same rules. Each walks round one city
##     block. Only blocks with pavement on all four sides are used.
## The counts come from the quality preset. Tell it about each gunshot with report_gunfire().

## A car has been put on the road: a new one, or a spare one brought out again.
signal car_spawned(car: TrafficCar)

const CAR_COUNT := {"High": 40, "Low": 15}
const PEDESTRIAN_COUNT := {"High": 20, "Low": 8}
## Cars are kept within this distance of the player.
const RADIUS := 250.0
## A car further than this from the player, and out of their sight, is put on rails (TrafficCar.set_far):
## it drives on, at a fraction of the cost. It comes off them FAR_MARGIN nearer, or as soon as it is in view.
const FAR_DISTANCE := 120.0
const FAR_MARGIN := 10.0
const MIN_SPAWN_DISTANCE := 20.0
## Pedestrians appear between these distances of the player, and are taken away, once out of view, beyond
## PEDESTRIAN_RADIUS and this margin.
const PEDESTRIAN_RADIUS := 150.0
const PEDESTRIAN_MIN_DISTANCE := 40.0
const PEDESTRIAN_MARGIN := 20.0
## A car this close to a shot panics; a pedestrian this close runs.
const GUNFIRE_PANIC_RADIUS := 25.0
const GUNFIRE_SCATTER_RADIUS := 40.0
## A shot heard this far away or further (WeaponSpec.noise_m, here the service pistol's) frightens over the
## whole of those two distances. A quieter one, a suppressed shot say, over that share of them.
const LOUD_SHOT_NOISE_M := 60.0
## How near a path in `keep_clear` counts as on it: wide enough to take in an avenue and its kerbs.
const KEEP_CLEAR_M := 12.0

## The player sees whatever is within this angle of where they look and not behind a sight blocker. It is
## wider than any camera's view, to leave a margin.
const VIEW_HALF_ANGLE := deg_to_rad(65.0)
## With no camera, the player's eyes are this far above their origin.
const EYE_HEIGHT := 1.5
## A car is taken away when it has been stuck this long, or lies off its wheels, and nobody is looking.
const STUCK_SECONDS := 12.0
## Room a new car needs, centre to centre, from every other: enough for one coming up behind at street
## speed to stop for it.
const CAR_SPACING := 25.0
## A new car stands at least this far from each end of its road.
const JUNCTION_CLEARANCE := 14.0
const TRIES_PER_TICK := 4
## How many cars are checked each tick for being left behind.
const CHECKS_PER_TICK := 8
## The lists of nearby roads and pavements are rebuilt when the player has moved this far.
const NEARBY_REFRESH_M := 40.0

## The car scenes traffic is drawn from. A scene listed twice is picked twice as often.
const CAR_SCENES: Array[String] = [
	"res://scenes/car_saloon.tscn", "res://scenes/car_saloon.tscn", "res://scenes/car_saloon.tscn", "res://scenes/car_van.tscn"
]
const _PAINTS: Array[Color] = [
	Color(0.07, 0.11, 0.2), Color(0.35, 0.05, 0.05), Color(0.5, 0.5, 0.52), Color(0.08, 0.08, 0.09),
	Color(0.75, 0.74, 0.7), Color(0.1, 0.25, 0.17), Color(0.55, 0.42, 0.2),
]
const _LAYER_WORLD_MASK := 1
## At most this many spare cars of each kind, and this many spare pedestrians, are kept.
const SPARES_KEPT := 12
const _PUT_AWAY_AT := Vector3(0.0, -500.0, 0.0)

## Who the traffic is kept around. With no player the spawner does nothing.
var player: Node3D
## What the player sees through. With none, they see from EYE_HEIGHT above `player`, the way it faces.
var camera: Camera3D
## Other cameras the world is being watched through at the same time: a demo's, filming the player from
## the roadside. What any of them sees counts as in view.
var also_watching: Array = []
## Roads no car is put on: each a path of points, with everything within KEEP_CLEAR_M of it. Cars already
## there stay, and cars may still drive onto it. A demo keeps the corners of its route clear this way.
var keep_clear: Array[PackedVector3Array] = []
## The rail crossing's timetable, for police routing and the map. Null in a district with no crossing.
var crossing: CrossingTimer
## The traffic lights' signal heads.
var signals: TrafficSignals

var _district: DistrictGen.District
var _graph: RoadGraph
var _clock: Clock
var _rng: Rng
var _car_target := 0
var _pedestrian_target := 0
var _cars: Array[TrafficCar] = []
var _pedestrians: Array[Pedestrian] = []
## Cars and pedestrians put away for the next time one is wanted: hidden, out of the physics, not ticking.
## The cars are kept by the scene they were made from.
var _spare_cars := {}
# How many cars have been made with each body style: the models take turns.
var _made := {}
var _spare_pedestrians: Array[Pedestrian] = []
## For each city block with pavement all the way round it, the four corners of the line down the middle
## of that pavement.
var _beats: Array[PackedVector3Array] = []
## Ids of the drivable edges, and the beats, near where the player last was.
var _near_edges: Array[int] = []
var _near_beats: Array[PackedVector3Array] = []
var _near_from := Vector3.INF
var _next_check := 0
var _spawn_box: BoxShape3D


## `preset` is Settings.preset: "High" or "Low". Anything else counts as the default preset.
func setup(district: DistrictGen.District, game_clock: Clock, game_rng: Rng, preset: String) -> void:
	_district = district
	_graph = district.graph
	_clock = game_clock
	_rng = game_rng
	if not CAR_COUNT.has(preset):
		preset = Settings.DEFAULT_PRESET
	set_preset(preset)
	_spawn_box = BoxShape3D.new()
	_spawn_box.size = Vector3(2.4, 1.2, 5.6)
	_find_beats()
	# Made over now, while the game is loading, and not when the first of each drives up.
	for style: StringName in StreetModel.KINDS:
		for kind: StringName in StreetModel.kinds_for(style):
			StreetModel.parts(kind)
	signals = TrafficSignals.new()
	signals.setup(_graph, game_clock, preset)
	add_child(signals)
	if district.features.has("crossing"):
		crossing = CrossingTimer.new(game_clock, district.features.crossing.edge)
		var gate := CrossingTimer.Gate.new()
		gate.setup(crossing, _graph, district.features.crossing)
		add_child(gate)


## Changes how many cars and pedestrians are kept, to the new quality preset's counts. Those already out
## stay until the player leaves them behind.
func set_preset(preset: String) -> void:
	if not CAR_COUNT.has(preset):
		preset = Settings.DEFAULT_PRESET
	_car_target = CAR_COUNT[preset]
	_pedestrian_target = PEDESTRIAN_COUNT[preset]


func cars() -> Array[TrafficCar]:
	_forget_freed()
	return _cars.duplicate()


func pedestrians() -> Array[Pedestrian]:
	_forget_freed()
	return _pedestrians.duplicate()


## A shot was fired at `at`, heard up to `noise_m` metres away: cars close by panic and pedestrians in
## earshot run. A shot quieter than LOUD_SHOT_NOISE_M frightens over less ground, in proportion.
func report_gunfire(at: Vector3, noise_m := LOUD_SHOT_NOISE_M) -> void:
	_forget_freed()
	var reach := clampf(noise_m / LOUD_SHOT_NOISE_M, 0.0, 1.0)
	for car in _cars:
		if _flat_distance(car.global_position, at) <= GUNFIRE_PANIC_RADIUS * reach:
			car.panic(at)
	for walker in _pedestrians:
		if _flat_distance(walker.global_position, at) <= GUNFIRE_SCATTER_RADIUS * reach:
			walker.scatter(at)


## Whether the player could see something at `point`: it is within their field of view and nothing on the
## sight-blocker layer is in the way. The same goes for each camera in `also_watching`.
func in_view(point: Vector3) -> bool:
	if not is_instance_valid(player):
		return false
	var eye := camera.global_position if is_instance_valid(camera) else player.global_position + Vector3.UP * EYE_HEIGHT
	var facing := -(camera.global_basis.z if is_instance_valid(camera) else player.global_basis.z)
	if _seen_from(eye, facing, point):
		return true
	for other: Variant in also_watching:
		if is_instance_valid(other) and _seen_from(other.global_position, -other.global_basis.z, point):
			return true
	return false


## How far `point` is from the nearest part of the path through `line`, measured along the ground.
static func distance_to_line(point: Vector3, line: PackedVector3Array) -> float:
	var flat := Vector2(point.x, point.z)
	var nearest := INF
	for i in maxi(line.size() - 1, 1):
		var a := Vector2(line[i].x, line[i].z)
		var b := Vector2(line[mini(i + 1, line.size() - 1)].x, line[mini(i + 1, line.size() - 1)].z)
		var closest := a if a.is_equal_approx(b) else Geometry2D.get_closest_point_to_segment(flat, a, b)
		nearest = minf(nearest, flat.distance_to(closest))
	return nearest


func _seen_from(eye: Vector3, facing: Vector3, point: Vector3) -> bool:
	var to := Vector3(point.x - eye.x, 0.0, point.z - eye.z)
	if to.length() > 1.0 and to.angle_to(Vector3(facing.x, 0.0, facing.z)) > VIEW_HALF_ANGLE:
		return false
	var query := PhysicsRayQueryParameters3D.create(eye, point + Vector3.UP, Sight.SIGHT_BLOCKERS_MASK)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## A car of the given scene, made into a traffic car. It still needs its graph, clock and rng.
static func make_car(scene_path: String) -> TrafficCar:
	var car: Car = load(scene_path).instantiate()
	# The scene's script is Car. Changing a node's script drops what the old one held, so carry the spec over.
	var spec := car.spec
	car.set_script(TrafficCar)
	car.spec = spec
	car.spawner_owned = true
	return car as TrafficCar


func _physics_process(_delta: float) -> void:
	_forget_freed()
	if not is_instance_valid(player) or _graph == null:
		return
	var around := player.global_position
	signals.glow_focus = around
	if _near_from.distance_to(around) > NEARBY_REFRESH_M:
		_refresh_nearby(around)
	_check_cars(around)
	_check_pedestrians(around)
	if _cars.size() < _car_target:
		for attempt in TRIES_PER_TICK:
			if _try_spawn_car(around):
				break
	if _pedestrians.size() < _pedestrian_target:
		for attempt in TRIES_PER_TICK:
			if _try_spawn_pedestrian(around):
				break


func _refresh_nearby(around: Vector3) -> void:
	_near_from = around
	_near_edges.clear()
	for edge_index in _graph.edges.size():
		if not TrafficCar.is_drivable(_graph, edge_index) or _graph.edges[edge_index].kind == "crossing":
			continue
		if _graph.edge_length(edge_index) < 2.0 * JUNCTION_CLEARANCE + 2.0:
			continue
		var edge := _graph.edges[edge_index]
		var middle := _graph.nodes[edge.a].lerp(_graph.nodes[edge.b], 0.5)
		if _flat_distance(middle, around) < RADIUS + NEARBY_REFRESH_M:
			_near_edges.append(edge_index)
	_near_beats.clear()
	for beat in _beats:
		for corner in beat:
			if _flat_distance(corner, around) < PEDESTRIAN_RADIUS + NEARBY_REFRESH_M:
				_near_beats.append(beat)
				break


# Something else may free a car or a pedestrian (a wreck cleared away, say). Stop keeping count of those.
# The arguments are untyped: a freed object cannot be passed as a TrafficCar or a Pedestrian.
func _forget_freed() -> void:
	_cars = _cars.filter(func(car: Variant) -> bool: return is_instance_valid(car))
	_pedestrians = _pedestrians.filter(func(walker: Variant) -> bool: return is_instance_valid(walker))


# ---- cars ----


func _try_spawn_car(around: Vector3) -> bool:
	if _near_edges.is_empty():
		return false
	var edge_index: int = _rng.pick(_near_edges)
	var edge := _graph.edges[edge_index]
	var from: int = edge.a
	var to: int = edge.b
	if _rng.randf() < 0.5:
		from = edge.b
		to = edge.a
	var lane := _rng.randi_range(0, maxi(floori(edge.lanes / 2.0), 1) - 1)
	var along := lerpf(JUNCTION_CLEARANCE, _graph.edge_length(edge_index) - JUNCTION_CLEARANCE, _rng.randf())
	var point := TrafficCar.lane_point(_graph, from, to, lane, along)
	var distance := _flat_distance(point, around)
	# The distances are to the car's middle, so leave half a car's length to spare.
	if distance < MIN_SPAWN_DISTANCE + 3.0 or distance > RADIUS - 10.0:
		return false
	for line in keep_clear:
		if distance_to_line(point, line) < KEEP_CLEAR_M:
			return false
	var heading := _graph.nodes[from].direction_to(_graph.nodes[to])
	for offset: float in [-3.0, 0.0, 3.0]:
		if in_view(point + heading * offset):
			return false
	for car in _cars:
		if car.global_position.distance_to(point) < CAR_SPACING:
			return false
	var space := get_world_3d().direct_space_state
	var down := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 2.0, point + Vector3.DOWN * 2.0, _LAYER_WORLD_MASK)
	var ground := space.intersect_ray(down)
	if ground.is_empty():
		# No road built here.
		return false
	var place := Transform3D(Basis.looking_at(heading), ground.position)
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape = _spawn_box
	room.transform = place.translated_local(Vector3(0.0, 0.3 + _spawn_box.size.y * 0.5, 0.0))
	if not space.intersect_shape(room, 1).is_empty():
		return false

	var scene: String = _rng.pick(CAR_SCENES)
	var car := _take_spare_car(scene)
	if car == null:
		car = make_car(scene)
		car.graph = _graph
		car.clock = _clock
		car.rng = _rng
		car.crossing = crossing
		car.lane = lane
		_choose_model(car)
		_paint(car)
		car.transform = place
		add_child(car)
	else:
		car.lane = lane
		_paint(car)
		car.teleport(place)
	car.drive(PackedInt32Array([from, to]))
	_cars.append(car)
	car_spawned.emit(car)
	return true


# Gives a new car the next of the detailed bodies there are for its kind. It keeps it when it is brought out again.
func _choose_model(car: TrafficCar) -> void:
	var look := car.get_node_or_null("Look") as CarLook
	if look == null:
		return
	var models := StreetModel.kinds_for(look.style)
	if models.is_empty():
		return
	var turn: int = _made.get(look.style, 0)
	look.street_model = models[turn % models.size()]
	_made[look.style] = turn + 1


# Gives the car one of the traffic colours: a new car before it enters the tree, which is when its bodywork
# is built, and a spare one as it is brought out again.
func _paint(car: TrafficCar) -> void:
	var look := car.get_node_or_null("Look") as CarLook
	if look != null:
		look.repaint(_rng.pick(_PAINTS))


# Takes a car off the road. One as good as new is put away to be brought out again, since making a car and
# freeing one are both slow enough to show as a dropped frame; a damaged one is freed.
func _retire_car(car: TrafficCar) -> void:
	var spares: Array = _spare_cars.get_or_add(car.scene_file_path, [])
	if not car.is_fit_to_reuse() or spares.size() >= SPARES_KEPT:
		car.queue_free()
		return
	car.reset_for_reuse()
	_put_away(car)
	spares.append(car)


# A spare car made from `scene`, back in the world and ready to be placed, or null when there is none.
func _take_spare_car(scene: String) -> TrafficCar:
	var spares: Array = _spare_cars.get(scene, [])
	while not spares.is_empty():
		var car: TrafficCar = spares.pop_back()
		if is_instance_valid(car):
			_bring_out(car)
			return car
	return null


# Hidden, out of the physics and not ticking, far under the district.
func _put_away(body: Node3D) -> void:
	body.visible = false
	body.process_mode = Node.PROCESS_MODE_DISABLED
	body.global_position = _PUT_AWAY_AT


func _bring_out(body: Node3D) -> void:
	body.process_mode = Node.PROCESS_MODE_INHERIT
	body.visible = true


# Looks at a few cars each tick: takes away the ones left behind, stuck or overturned, and puts the ones
# far off and out of sight on rails.
func _check_cars(around: Vector3) -> void:
	for i in mini(CHECKS_PER_TICK, _cars.size()):
		_next_check = (_next_check + 1) % _cars.size()
		var car := _cars[_next_check]
		var distance := _flat_distance(car.global_position, around)
		var broken := car.seconds_stuck() > STUCK_SECONDS or car.global_basis.y.y < Car.OFF_WHEELS_UP_DOT
		var seen := in_view(car.global_position)
		if (distance > RADIUS or broken) and not seen:
			_cars.remove_at(_next_check)
			_retire_car(car)
			if _cars.is_empty():
				return
			# The car after it has moved into its place: look at that one next.
			_next_check -= 1
		elif car.is_far():
			if seen or distance < FAR_DISTANCE - FAR_MARGIN:
				car.set_far(false)
		elif not seen and distance > FAR_DISTANCE:
			car.set_far(true)


# ---- pedestrians ----


func _try_spawn_pedestrian(around: Vector3) -> bool:
	if _near_beats.is_empty():
		return false
	var beat: PackedVector3Array = _rng.pick(_near_beats)
	var corner := _rng.randi_range(0, beat.size() - 1)
	var step := 1 if _rng.randf() < 0.5 else -1
	var next := posmod(corner + step, beat.size())
	var point := beat[corner].lerp(beat[next], _rng.randf())
	var distance := _flat_distance(point, around)
	if distance < PEDESTRIAN_MIN_DISTANCE or distance > PEDESTRIAN_RADIUS or in_view(point):
		return false
	var walker: Pedestrian = null
	while walker == null and not _spare_pedestrians.is_empty():
		var spare: Pedestrian = _spare_pedestrians.pop_back()
		if is_instance_valid(spare):
			walker = spare
	if walker == null:
		walker = Pedestrian.new()
		walker.setup(beat, next, step, _rng)
		walker.position = point
		walker.rotation.y = _rng.randf() * TAU
		walker.knocked_down.connect(_on_pedestrian_knocked_down.bind(walker))
		add_child(walker)
	else:
		_bring_out(walker)
		walker.start_again(beat, next, step, _rng)
		walker.global_position = point
		walker.rotation.y = _rng.randf() * TAU
		walker.reset_physics_interpolation()
	_pedestrians.append(walker)
	return true


# A traffic driver who has knocked someone down takes fright and stops.
func _on_pedestrian_knocked_down(by: Node3D, walker: Pedestrian) -> void:
	var driver := by as TrafficCar
	if driver != null:
		driver.panic(walker.global_position)


# Works out the beats: for each block whose lots are all kerbed, the line down the middle of the pavement
# round it, kept only where no building stands on that line.
func _find_beats() -> void:
	_beats.clear()
	var lots_of_block := {}
	for lot in _district.lots:
		lots_of_block.get_or_add(lot.block, []).append(lot)
	for block: Vector2i in lots_of_block:
		var lots: Array = lots_of_block[block]
		var all_kerbed := true
		var around: Rect2 = lots[0].pad
		for lot: Dictionary in lots:
			all_kerbed = all_kerbed and lot.raised
			around = around.merge(lot.pad)
		if not all_kerbed:
			continue
		var ring := around.grow(-DistrictGen.SIDEWALK * 0.5)
		if ring.size.x < 10.0 or ring.size.y < 10.0 or not _is_clear_of_buildings(ring, lots):
			continue
		var height := Harbor.KERB_HEIGHT
		_beats.append(PackedVector3Array([
			Vector3(ring.position.x, height, ring.position.y), Vector3(ring.end.x, height, ring.position.y),
			Vector3(ring.end.x, height, ring.end.y), Vector3(ring.position.x, height, ring.end.y),
		]))


# True when no lot's building ground comes within a pace of the outline of `ring`.
func _is_clear_of_buildings(ring: Rect2, lots: Array) -> bool:
	for lot: Dictionary in lots:
		var built: Rect2 = (lot.rect as Rect2).grow(0.5)
		# The outline misses a rect only when the rect is wholly inside it or wholly outside it.
		var inside := ring.grow(-0.01).encloses(built)
		if built.intersects(ring.grow(0.01)) and not inside:
			return false
	return true


func _check_pedestrians(around: Vector3) -> void:
	for i in range(_pedestrians.size() - 1, -1, -1):
		var walker := _pedestrians[i]
		var distance := _flat_distance(walker.global_position, around)
		if distance > PEDESTRIAN_RADIUS + PEDESTRIAN_MARGIN and not in_view(walker.global_position):
			_pedestrians.remove_at(i)
			if walker.is_down() or _spare_pedestrians.size() >= SPARES_KEPT:
				walker.queue_free()
			else:
				_put_away(walker)
				_spare_pedestrians.append(walker)


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
