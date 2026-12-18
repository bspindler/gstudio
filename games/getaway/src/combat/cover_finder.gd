class_name CoverFinder
extends RefCounted
## Finds a place behind cover for someone in a fight: one that hides them from where the threat is and still
## gives them a shot at it.
##
## Rays out from the body find the upright faces it could get behind, and Cover (the player's own cover
## rules) says what each is like: where the feet go, whether it can be looked over, whether an end is near
## enough to lean round. Whoever asks says what counts as having a shot.

## Faces are looked for along this many rays round the body, out to SEARCH_M.
const RAYS := 48
const SEARCH_M := 12.0
## No place nearer the threat than this is taken.
const MIN_FROM_THREAT_M := 5.0
## Two people keep this far apart behind the same cover.
const SPACING_M := 1.2
## The cover's face must be turned at least this far away from the threat: the cosine of the angle.
const FACING := 0.5


## The nearest place to `feet` behind cover from a threat whose feet are at `threat`: where to stand, or
## Vector3.INF with none within reach.
##   `exclude`   bodies that are not cover: the one looking.
##   `has_shot`  func(origin: Vector3) -> bool: whether a gun at `origin` has a shot at the threat. It is
##               asked for each way of firing from a place: over the top, and round either end.
##   `taken`     places others already have; nothing within SPACING_M of one is given.
static func find(
	space: PhysicsDirectSpaceState3D,
	feet: Vector3,
	threat: Vector3,
	exclude: Array[RID],
	has_shot: Callable,
	taken: Array[Vector3] = []
) -> Vector3:
	var probe := feet + Vector3.UP * Cover.PROBE_HEIGHT
	var best := Vector3.INF
	var best_distance := INF
	var tried: Array[Vector3] = []
	var trial := Cover.new()
	for i in RAYS:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / RAYS)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(probe, probe + way * SEARCH_M, Cover.MASK, exclude))
		if hit.is_empty() or absf(hit.normal.y) > 0.5:
			continue
		var face := Vector3(hit.normal.x, 0.0, hit.normal.z).normalized()
		var spot: Vector3 = hit.position + face * Cover.STAND_OFF
		spot.y = feet.y
		if not shields(face, spot, threat) or _level_distance(spot, threat) < MIN_FROM_THREAT_M:
			continue
		# Neighbouring rays land on the same face; one look at each stretch of it is enough.
		if _is_near_any(spot, tried, SPACING_M * 0.5):
			continue
		tried.append(spot)
		if not trial.snap(space, spot, exclude) or not shields(trial.normal, trial.anchor, threat):
			continue
		if _is_near_any(trial.anchor, taken, SPACING_M) or not can_fire_from(trial, has_shot):
			continue
		var distance := feet.distance_to(trial.anchor)
		if distance < best_distance:
			best_distance = distance
			best = trial.anchor
	return best


## Whether cover whose face looks along `normal`, used from `spot`, stands between there and `threat`.
static func shields(normal: Vector3, spot: Vector3, threat: Vector3) -> bool:
	var to_threat := Vector3(threat.x - spot.x, 0.0, threat.z - spot.z)
	return to_threat.length() > 0.1 and (-normal).dot(to_threat.normalized()) >= FACING


## Whether someone behind `at` can fire from it: over the top or round one of its ends, `has_shot` says yes
## for where the gun would be. `at` is left hidden.
static func can_fire_from(at: Cover, has_shot: Callable) -> bool:
	var can := false
	for way: int in [Cover.OVER, Cover.RIGHT, Cover.LEFT]:
		if at.peek(way) and has_shot.call(at.fire_origin()):
			can = true
			break
	at.hide()
	return can


static func _is_near_any(spot: Vector3, places: Array[Vector3], within: float) -> bool:
	for place in places:
		if place.distance_to(spot) < within:
			return true
	return false


static func _level_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
