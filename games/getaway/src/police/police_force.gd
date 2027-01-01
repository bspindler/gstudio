class_name PoliceForce
extends Node3D
## The district's police on the street: the dispatcher, the cruisers it gives orders to, and the roadblocks
## and spike strips of its cordon. It is the one node a scene needs to add for the hunt.
##
## Add it to the world, call setup(), and tell it who the police are after with set_target(). Each physics
## tick it moves the dispatcher on and then:
##   - keeps as many units on the street as the response level calls for (the patrols of level 1 when
##     nothing is happening). Units appear, and surplus ones go, only where the target cannot see it.
##   - stands a roadblock on each road the dispatcher has closed, up to MAX_ROADBLOCKS, the nearest to the
##     last sighting first, and lifts those no longer wanted. Like units, roadblocks appear and go only
##     where the target cannot see it, and never close to the target. Units route round them.
##   - makes the target wanted when a unit sees it crash or is rammed by it, and adds the heat for it.
## The clock is the owner's to advance.

## The target has been held: see ARREST_SECONDS.
signal caught

const SCENE := "res://scenes/police/police_force.tscn"

## Units on the street at level 1 and at level 2, by quality preset.
const UNITS := {"High": [3, 6], "Low": [2, 4]}
const MAX_ROADBLOCKS := {"High": 6, "Low": 3}
## A unit appears between these distances of the target.
const SPAWN_MIN_M := 120.0
const SPAWN_MAX_M := 450.0
## Called in during a response it comes from further off: nobody turns up round the next corner.
const SPAWN_MIN_RESPONDING_M := 260.0
## A roadblock is never set up closer to the target than this: it takes a road the target has yet to reach.
const ROADBLOCK_MIN_M := 100.0
## Beyond this distance the target does not see a unit or a roadblock appear, whatever is in between.
const UNSEEN_BEYOND_M := 250.0
## Room a new unit needs, centre to centre, from every other.
const UNIT_SPACING := 25.0
const JUNCTION_CLEARANCE := 14.0
const TRIES_PER_TICK := 4
## A unit stuck this long, or off its wheels, is taken off the street once the target cannot see it.
const STUCK_SECONDS := 10.0
## A crash by the target counts as seen when a unit has the target in sight within this long of it.
const WITNESS_SECONDS := 1.0
## Ramming police adds its heat at most this often.
const POLICE_CRASH_EVERY := 5.0
## The target is caught after standing still, or as good as, this long in a pursuit with a unit this near that
## can see it. Getting moving again starts the count afresh.
const ARREST_SECONDS := 6.0
const ARREST_M := 12.0
const ARREST_SPEED := 1.5
const _EYE_HEIGHT := 1.5
const _LAYER_WORLD_MASK := 1

var dispatcher: Dispatcher
var heat: HeatState
## Who the police are after, and what an observer can tell about them: see set_target().
var target: Node3D
var target_desc: Dictionary = {}

var _graph: RoadGraph
var _clock: Clock
var _rng: Rng
var _sight: Sight
var _crossing: CrossingTimer
var _district_id := ""
var _preset := Settings.DEFAULT_PRESET
var _units: Array[PoliceUnit] = []
var _roadblocks: Array[Roadblock] = []
## The edges that have a roadblock, as keys: shared with every unit.
var _blocked := {}
## The roads a unit may appear on.
var _spawn_edges: Array[int] = []
var _spawn_box: BoxShape3D
var _target_crashed_at := -INF
var _police_crash_at := -INF
var _held_for := 0.0


## `preset` is Settings.preset. `district_id` is the id HeatState and HabitMemory know the district by, and
## `crossing` the rail crossing's timetable (TrafficSpawner.crossing), when the district has one.
func setup(
	district: DistrictGen.District,
	clock: Clock,
	rng: Rng,
	heat_state: HeatState,
	habits: HabitMemory,
	sight: Sight,
	preset: String,
	district_id: String = "harbor",
	crossing: CrossingTimer = null
) -> void:
	_graph = district.graph
	_clock = clock
	_rng = rng
	_sight = sight
	_crossing = crossing
	_district_id = district_id
	_preset = preset if UNITS.has(preset) else Settings.DEFAULT_PRESET
	heat = heat_state
	var ladder := Escalation.new()
	for level in ladder.levels.size():
		ladder.levels[level].units = UNITS[_preset][mini(level, UNITS[_preset].size() - 1)]
	# A unit set to watch a feature the player makes a habit of stands on the road at that feature.
	var feature_positions := {}
	for feature_id: String in district.features:
		var feature: Variant = district.features[feature_id]
		if feature is Dictionary and feature.has("position"):
			feature_positions[feature_id] = feature.position
	dispatcher = Dispatcher.new(clock, rng, _graph, heat, habits, district_id, feature_positions, ladder)
	dispatcher.state_changed.connect(_on_state_changed)
	_spawn_box = BoxShape3D.new()
	_spawn_box.size = Vector3(2.6, 1.2, 6.0)
	_spawn_edges.clear()
	for edge_index in _graph.edges.size():
		var usable: bool = TrafficCar.is_drivable(_graph, edge_index) and _graph.edges[edge_index].kind != "crossing"
		if usable and _graph.edge_length(edge_index) >= 2.0 * JUNCTION_CLEARANCE + 2.0:
			_spawn_edges.append(edge_index)


## Who the police look for: the player's car, or the player on foot. `desc` is what an observer can tell about
## them, passed to the dispatcher with each sighting; the force and its units keep this very dictionary, so
## the caller may change it as things change. Two keys are read here: `known` (one of the player's known cars:
## seen in a district hot enough, it is pursued on sight) and `wanted` (seen doing something: set it when the
## player commits a crime in view; the force sets it for crashes it sees, and clears it when the police give up).
func set_target(node: Node3D, desc: Dictionary = {}) -> void:
	if is_instance_valid(target) and target.has_signal(&"crashed") and target.is_connected(&"crashed", _on_target_crashed):
		target.disconnect(&"crashed", _on_target_crashed)
	target = node
	target_desc = desc
	if is_instance_valid(target) and target.has_signal(&"crashed"):
		target.connect(&"crashed", _on_target_crashed)
	for unit in _all_units():
		unit.target = target
		unit.target_desc = target_desc


## The units driving the streets. The cruisers parked at roadblocks are not among them.
func units() -> Array[PoliceUnit]:
	_forget_freed()
	return _units.duplicate()


func roadblocks() -> Array[Roadblock]:
	return _roadblocks.duplicate()


func _physics_process(delta: float) -> void:
	if dispatcher == null:
		return
	dispatcher.tick(delta)
	_forget_freed()
	_notice_crimes()
	_hold_target(delta)
	_keep_units()
	_keep_roadblocks()


## How near the target is to being caught: 0 when it is free, 1 when it is over.
func held_share() -> float:
	return minf(_held_for / ARREST_SECONDS, 1.0)


func _hold_target(delta: float) -> void:
	if not _is_held():
		_held_for = 0.0
		return
	var before := _held_for
	_held_for += delta
	if before < ARREST_SECONDS and _held_for >= ARREST_SECONDS:
		caught.emit()


func _is_held() -> bool:
	if dispatcher.state() != &"pursuit" or not is_instance_valid(target):
		return false
	var moving: Variant = target.get(&"linear_velocity") if target is RigidBody3D else target.get(&"velocity")
	if moving is Vector3 and moving.length() > ARREST_SPEED:
		return false
	for unit in _all_units():
		if unit.sees_target() and unit.global_position.distance_to(target.global_position) <= ARREST_M:
			return true
	return false


# Something else may free a unit. The array is changed in place: every unit holds it as its squad.
func _forget_freed() -> void:
	for i in range(_units.size() - 1, -1, -1):
		if not is_instance_valid(_units[i]):
			_units.remove_at(i)


func _all_units() -> Array[PoliceUnit]:
	_forget_freed()
	var all := _units.duplicate()
	for block in _roadblocks:
		all.append_array(block.cars())
	return all


func _is_responding() -> bool:
	return dispatcher.state() == &"pursuit" or dispatcher.state() == &"search"


# Whether something at `point` is out of the target's sight: far off, or behind a sight blocker. With no
# target, everything is.
func _is_unseen(point: Vector3) -> bool:
	if not is_instance_valid(target):
		return true
	var eye := target.global_position + Vector3.UP * _EYE_HEIGHT
	if Vector2(point.x - eye.x, point.z - eye.z).length() > UNSEEN_BEYOND_M:
		return true
	var query := PhysicsRayQueryParameters3D.create(eye, point + Vector3.UP, Sight.SIGHT_BLOCKERS_MASK)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _is_near_target(point: Vector3, within: float) -> bool:
	if not is_instance_valid(target):
		return false
	return Vector2(point.x - target.global_position.x, point.z - target.global_position.z).length() < within


# ---- units ----


func _keep_units() -> void:
	var wanted: int = dispatcher.escalation.at(dispatcher.level() if _is_responding() else 1).units
	var have := {}
	for i in range(_units.size() - 1, -1, -1):
		var unit := _units[i]
		var broken := unit.seconds_stuck() > STUCK_SECONDS or unit.global_basis.y.y < Car.OFF_WHEELS_UP_DOT
		if (unit.unit_id >= wanted or broken) and _is_unseen(unit.global_position):
			_units.remove_at(i)
			unit.queue_free()
		else:
			have[unit.unit_id] = true
	for id in wanted:
		if have.has(id):
			continue
		for attempt in TRIES_PER_TICK:
			if _try_spawn_unit(id):
				break
		# One new unit a tick is plenty.
		return


func _try_spawn_unit(id: int) -> bool:
	if _spawn_edges.is_empty():
		return false
	var edge_index: int = _rng.pick(_spawn_edges)
	var edge := _graph.edges[edge_index]
	var from: int = edge.a
	var to: int = edge.b
	if _rng.randf() < 0.5:
		from = edge.b
		to = edge.a
	var along := lerpf(JUNCTION_CLEARANCE, _graph.edge_length(edge_index) - JUNCTION_CLEARANCE, _rng.randf())
	var point := TrafficCar.lane_point(_graph, from, to, 0, along)
	if _is_near_target(point, SPAWN_MIN_RESPONDING_M if _is_responding() else SPAWN_MIN_M) or not _is_near_target(point, SPAWN_MAX_M) and is_instance_valid(target):
		return false
	if not _is_unseen(point):
		return false
	for unit in _units:
		if unit.global_position.distance_to(point) < UNIT_SPACING:
			return false
	var space := get_world_3d().direct_space_state
	var down := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 2.0, point + Vector3.DOWN * 2.0, _LAYER_WORLD_MASK)
	var ground := space.intersect_ray(down)
	if ground.is_empty():
		return false
	var heading := _graph.nodes[from].direction_to(_graph.nodes[to])
	var place := Transform3D(Basis.looking_at(heading), ground.position)
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape = _spawn_box
	room.transform = place.translated_local(Vector3(0.0, 0.3 + _spawn_box.size.y * 0.5, 0.0))
	if not space.intersect_shape(room, 1).is_empty():
		return false

	var unit: PoliceUnit = load(PoliceUnit.SCENE).instantiate()
	unit.name = "Unit%d" % id
	unit.unit_id = id
	unit.squad = _units
	_equip(unit)
	unit.transform = place
	_units.append(unit)
	add_child(unit)
	return true


# Gives a cruiser, driving or parked, what it needs to see and to report.
func _equip(unit: PoliceUnit) -> void:
	unit.graph = _graph
	unit.clock = _clock
	unit.rng = _rng
	unit.crossing = _crossing
	unit.dispatcher = dispatcher
	unit.sight = _sight
	unit.heat = heat
	unit.district = _district_id
	unit.blocked = _blocked
	unit.target = target
	unit.target_desc = target_desc
	unit.crashed.connect(_on_unit_crashed)


# ---- roadblocks ----


func _keep_roadblocks() -> void:
	var wanted := _roadblock_edges()
	var changed := false
	for i in range(_roadblocks.size() - 1, -1, -1):
		var block := _roadblocks[i]
		if not wanted.has(block.edge) and _is_unseen(block.global_position):
			_roadblocks.remove_at(i)
			_blocked.erase(block.edge)
			block.queue_free()
			changed = true
	var spiked := dispatcher.spike_edges()
	for edge_index in wanted:
		if _blocked.has(edge_index) or _roadblocks.size() >= MAX_ROADBLOCKS[_preset]:
			continue
		var edge := _graph.edges[edge_index]
		var middle := _graph.nodes[edge.a].lerp(_graph.nodes[edge.b], 0.5)
		if not _is_unseen(middle) or _is_near_target(middle, ROADBLOCK_MIN_M) or not _is_clear_of_cars(middle, edge):
			continue
		var block: Roadblock = load(Roadblock.SCENE).instantiate()
		add_child(block)
		block.place(_graph, edge_index, dispatcher.last_known_pos(), spiked.has(edge_index))
		for car in block.cars():
			_equip(car)
		_roadblocks.append(block)
		_blocked[edge_index] = true
		changed = true
	if changed:
		for unit in _units:
			unit.replan()


# The edges to block: the dispatcher's, the nearest to the last sighting first, as many as this preset has
# roadblocks for.
func _roadblock_edges() -> Array[int]:
	var edges := dispatcher.roadblock_edges()
	var from := dispatcher.last_known_pos()
	var distance := func(edge_index: int) -> float:
		var edge := _graph.edges[edge_index]
		return _graph.nodes[edge.a].lerp(_graph.nodes[edge.b], 0.5).distance_squared_to(from)
	edges.sort_custom(func(a: int, b: int) -> bool:
		var da: float = distance.call(a)
		var db: float = distance.call(b)
		return da < db or (da == db and a < b))
	return edges.slice(0, MAX_ROADBLOCKS[_preset])


# Whether no car stands where a roadblock on `edge` would go.
func _is_clear_of_cars(middle: Vector3, edge: Dictionary) -> bool:
	var box := BoxShape3D.new()
	box.size = Vector3(float(edge.width) + 2.0, 1.2, 8.0)
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape = box
	var along := _graph.nodes[edge.a].direction_to(_graph.nodes[edge.b])
	room.transform = Transform3D(Basis.looking_at(along), middle + Vector3.UP * 1.0)
	for hit in get_world_3d().direct_space_state.intersect_shape(room, 8):
		if hit.collider is Car:
			return false
	return true


# ---- crimes and heat ----


func _on_target_crashed(_impulse: float, _other: Node) -> void:
	_target_crashed_at = _clock.now()


func _on_unit_crashed(_impulse: float, other: Node) -> void:
	if other == null or other != target or _clock.now() - _police_crash_at < POLICE_CRASH_EVERY:
		return
	_police_crash_at = _clock.now()
	heat.add(_district_id, &"police_crash")
	target_desc["wanted"] = true


# A crash by the target that a unit saw makes the target wanted.
func _notice_crimes() -> void:
	if _clock.now() - _target_crashed_at > WITNESS_SECONDS:
		return
	for unit in _all_units():
		if unit.sees_target():
			_target_crashed_at = -INF
			heat.add(_district_id, &"property_damage")
			target_desc["wanted"] = true
			return


func _on_state_changed(state: StringName) -> void:
	if state == &"gave_up":
		# Lost: the police have nothing on the target until it is seen doing something again.
		target_desc.erase("wanted")
		target_desc.erase("clean")
		target_desc.erase("unseen")
