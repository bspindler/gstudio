class_name FootRoute
extends RefCounted
## The way someone on foot gets to a place: along the navigation mesh when there is one, else straight
## there. The walker asks way_to() every tick and moves that way itself.
##
## The navigation mesh floats above the ground, so only the level part of each point on a route is used. It
## may also still be baking, or have no path to give: neither is an error, the route is then a straight
## line, and it is worked out again every REROUTE_EVERY_S so a mesh that arrives late is picked up.

## A point on the route is reached within this distance.
const ARRIVE_M := 0.6
const REROUTE_EVERY_S := 1.5
## A route that ends further than this from where it was meant to go does not get there: the place cannot be
## reached on foot. The route is followed as far as it goes.
const UNREACHABLE_M := 1.5

var _walker: Node3D
var _agent: NavigationAgent3D
var _path := PackedVector3Array()
var _index := 0
var _to := Vector3.INF
var _age := 0.0


## `agent` is the walker's NavigationAgent3D. With none, every route is a straight line.
func _init(walker: Node3D, agent: NavigationAgent3D) -> void:
	_walker = walker
	_agent = agent


func tick(delta: float) -> void:
	_age += delta


## Drops the route, so the next way_to() works one out afresh.
func forget() -> void:
	_to = Vector3.INF


## The level way to go now to get to `to`, as a unit vector. Zero once the walker is there, or as near as
## the route goes.
func way_to(to: Vector3) -> Vector3:
	if _to == Vector3.INF or _to.distance_to(to) > 1.0 or _age > REROUTE_EVERY_S:
		_find(to)
	while _index < _path.size():
		var step := _path[_index] - _walker.global_position
		step.y = 0.0
		if step.length() > ARRIVE_M:
			return step.normalized()
		_index += 1
	return Vector3.ZERO


func _find(to: Vector3) -> void:
	_to = to
	_age = 0.0
	_path = PackedVector3Array([to])
	_index = 0
	if _agent == null or NavigationServer3D.map_get_iteration_id(_agent.get_navigation_map()) == 0:
		return
	_agent.target_position = to
	_agent.get_next_path_position()
	var found := _agent.get_current_navigation_path()
	if found.is_empty():
		return
	_path = found
	# The agent stops at the mesh's edge, short of a place right against cover: that last step is taken
	# straight.
	var last := found[found.size() - 1]
	var short_by := Vector2(last.x - to.x, last.z - to.z).length()
	if short_by > 0.05 and short_by <= UNREACHABLE_M:
		_path.append(to)
