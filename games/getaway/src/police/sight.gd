class_name Sight
extends RefCounted
## Line of sight for everything that watches the player: patrol cars, traffic cameras and guards all ask this one
## service. A target is seen when it is within range, inside the observer's field of view, not behind anything on
## the sight-blocker physics layer, and not hidden by smoke.

## The physics layer number (as in the editor, counted from 1) for things that block sight: buildings, walls,
## tunnel roofs. Put a body on it with `body.set_collision_layer_value(Sight.LAYER_SIGHT_BLOCKERS, true)`.
const LAYER_SIGHT_BLOCKERS := 2
## The same layer as a collision-mask bit.
const SIGHT_BLOCKERS_MASK := 1 << (LAYER_SIGHT_BLOCKERS - 1)

## Defaults per kind of observer. A field of view is the whole cone, so 110 degrees is 55 to each side of forward.
const PATROL_CAR_FOV_DEG := 110.0
const PATROL_CAR_RANGE_M := 90.0
const CAMERA_FOV_DEG := 60.0
const CAMERA_RANGE_M := 60.0

## Game time. Smoke expires against this clock.
var clock: Clock
## The physics world the sight rays are cast in. With no world, nothing solid blocks sight.
var world: World3D

## Live smoke clouds, each { center: Vector3, radius: float, until_time: float }.
var _smoke: Array[Dictionary] = []


func _init(game_clock: Clock, physics_world: World3D = null) -> void:
	clock = game_clock
	world = physics_world


## Whether an observer at observer_pos, facing observer_fwd, sees target_pos. fov_deg is the whole cone angle and
## range_m the furthest distance seen. observer_fwd need not be unit length.
func can_see(observer_pos: Vector3, observer_fwd: Vector3, fov_deg: float, range_m: float, target_pos: Vector3) -> bool:
	var to_target := target_pos - observer_pos
	if to_target.length() > range_m:
		return false
	# An observer with no facing sees nothing. Without this, angle_to() would give 0 and it would see all round.
	if observer_fwd.is_zero_approx():
		return false
	# A target at the observer's own position has no direction; angle_to() gives 0 for it, so it counts as seen.
	if rad_to_deg(observer_fwd.angle_to(to_target)) > fov_deg * 0.5:
		return false
	if _blocked_by_solid(observer_pos, target_pos):
		return false
	return not _blocked_by_smoke(observer_pos, target_pos)


## Adds a ball of smoke that blocks every sight line through it until the clock reaches until_time.
func register_smoke(center: Vector3, radius: float, until_time: float) -> void:
	_smoke.append({"center": center, "radius": radius, "until_time": until_time})


func _blocked_by_solid(from: Vector3, to: Vector3) -> bool:
	if world == null:
		return false
	var query := PhysicsRayQueryParameters3D.create(from, to, SIGHT_BLOCKERS_MASK)
	return not world.direct_space_state.intersect_ray(query).is_empty()


func _blocked_by_smoke(from: Vector3, to: Vector3) -> bool:
	var now := clock.now()
	_smoke = _smoke.filter(func(cloud: Dictionary) -> bool: return cloud.until_time > now)
	for cloud in _smoke:
		var nearest := Geometry3D.get_closest_point_to_segment(cloud.center, from, to)
		if nearest.distance_to(cloud.center) <= cloud.radius:
			return true
	return false
