class_name Cover
extends RefCounted
## Taking cover behind something solid: a wall, a car, a crate, a barrier.
##
## snap() looks for the nearest upright face within SNAP_RANGE and, if there is one, puts whoever is using it
## against that face. From there they are hidden, and can:
##   - peek(): lean out past an end of the cover (LEFT or RIGHT) or stand up over cover that is low (OVER),
##     to aim properly;
##   - fire without peeking: blind fire, the gun held out past the nearest opening. It is
##     blind_fire_spread_mult times less accurate. spread_mult() gives the number to use for a shot now.
##
## Cover moves nothing itself. Its user stands at stand_position() and fires from fire_origin().
## Left and right are as seen facing the cover.

## peek() directions.
const LEFT := -1
const OVER := 0
const RIGHT := 1

## How far away a face may be and still be snapped to, measured from the middle of the body.
const SNAP_RANGE := 1.5
## How far from the face the middle of the body is put.
const STAND_OFF := 0.45
## The height at which faces are looked for: anything this tall hides someone crouching.
const PROBE_HEIGHT := 0.6
## Cover with nothing at this height is low: it can be looked and fired over.
const HEAD_HEIGHT := 1.5
## An end of the cover can be peeked round when it is no further than this along the face.
const EDGE_REACH := 1.2
const EDGE_STEP := 0.15
## How far past the end the body steps out to peek, and the gun is held out for blind fire.
const PEEK_PAST_EDGE := 0.3
## The height a gun is fired from round an end of the cover.
const GUN_HEIGHT := 1.3
## How many ways round the body snap() looks.
const SNAP_DIRECTIONS := 16
## People are not cover.
const MASK := 0xFFFFFFFF & ~Pedestrian.PEOPLE_MASK

## How much wider a gun's spread is when fired from hiding.
var blind_fire_spread_mult := 2.5
## True from a snap() that found cover until leave().
var active := false
## Where the feet are while hidden.
var anchor := Vector3.ZERO
## The way the cover's face looks: level, pointing from the cover back at whoever is behind it.
var normal := Vector3.BACK
## True for cover that can be looked over.
var low := false
## True while leaning out or standing up to aim.
var peeking := false

var _space: PhysicsDirectSpaceState3D
var _exclude: Array[RID] = []
## How far the body has stepped from the anchor to peek.
var _lean := Vector3.ZERO


## Looks for cover within SNAP_RANGE of someone whose feet are at `feet`, and takes the nearest. True when
## there is some; `anchor`, `normal` and `low` then describe it. False, changing nothing, when there is none.
## `exclude` is the bodies that are not cover: the one looking for it.
func snap(space: PhysicsDirectSpaceState3D, feet: Vector3, exclude: Array[RID] = []) -> bool:
	var probe := feet + Vector3.UP * PROBE_HEIGHT
	var nearest := {}
	var nearest_distance := INF
	for i in SNAP_DIRECTIONS:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / SNAP_DIRECTIONS)
		var hit := _ray(space, probe, probe + way * SNAP_RANGE, exclude)
		if hit.is_empty() or absf(hit.normal.y) > 0.5:
			continue
		# A ray that meets a face at a slant is longer than the way straight to it.
		var face := Vector3(hit.normal.x, 0.0, hit.normal.z).normalized()
		var square := _ray(space, probe, probe - face * SNAP_RANGE, exclude)
		if not square.is_empty() and absf(square.normal.y) <= 0.5:
			hit = square
		var distance := probe.distance_to(hit.position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = hit
	if nearest.is_empty():
		return false

	_space = space
	_exclude = exclude.duplicate()
	normal = Vector3(nearest.normal.x, 0.0, nearest.normal.z).normalized()
	anchor = nearest.position + normal * STAND_OFF
	anchor.y = feet.y
	low = _open_at(anchor, HEAD_HEIGHT)
	active = true
	hide()
	return true


## Out of cover.
func leave() -> void:
	active = false
	hide()
	_space = null


## True while the cover is still there. A car drives off and a crate is shot to pieces: its user should
## leave() cover that no longer holds.
func holds() -> bool:
	return active and not _open_at(anchor, PROBE_HEIGHT)


## Leans out to aim: past the cover's end on the LEFT or RIGHT, or up OVER low cover. True when the cover has
## an opening that way; the user then stands at stand_position(). False, staying hidden, when it has none.
func peek(dir: int) -> bool:
	hide()
	if not active:
		return false
	if dir == OVER:
		peeking = low
		return peeking
	var edge := _edge_distance(dir)
	if edge == INF:
		return false
	_lean = _right() * dir * (edge + PEEK_PAST_EDGE)
	peeking = true
	return true


## Back behind the cover.
func hide() -> void:
	peeking = false
	_lean = Vector3.ZERO


## Where the feet belong now: at the anchor, or stepped out past the cover's end while peeking round it.
func stand_position() -> Vector3:
	return anchor + _lean


## Where a shot fired now leaves from: the gun of someone peeking, or blind_fire_origin() from hiding.
## Vector3.INF when no shot can be fired from here.
func fire_origin() -> Vector3:
	if not active:
		return Vector3.INF
	if peeking:
		return stand_position() + Vector3.UP * (HEAD_HEIGHT if _lean == Vector3.ZERO else GUN_HEIGHT)
	return blind_fire_origin()


## Where the gun is held to fire without peeking: over the top of low cover, else past the nearer end.
## Vector3.INF when the cover has no opening within reach.
func blind_fire_origin() -> Vector3:
	if not active:
		return Vector3.INF
	if low:
		return anchor + Vector3.UP * HEAD_HEIGHT
	var left := _edge_distance(LEFT)
	var right := _edge_distance(RIGHT)
	if left == INF and right == INF:
		return Vector3.INF
	var side := RIGHT if right <= left else LEFT
	return anchor + _right() * side * (minf(left, right) + PEEK_PAST_EDGE) + Vector3.UP * GUN_HEIGHT


## What to multiply a gun's spread by for a shot fired now: blind_fire_spread_mult from hiding, else 1.
func spread_mult() -> float:
	return blind_fire_spread_mult if active and not peeking else 1.0


# The way to the right along the cover, facing it.
func _right() -> Vector3:
	return (-normal).cross(Vector3.UP)


# How far along the face, to the LEFT or RIGHT, the cover ends: INF when it goes on past EDGE_REACH or
# something stands in the way of stepping there.
func _edge_distance(dir: int) -> float:
	var along := _right() * dir
	var chest := anchor + Vector3.UP * PROBE_HEIGHT
	var reach := EDGE_STEP
	while reach <= EDGE_REACH + 0.001:
		if not _ray(_space, chest, chest + along * (reach + PEEK_PAST_EDGE), _exclude).is_empty():
			return INF
		if _open_at(anchor + along * reach, PROBE_HEIGHT):
			return reach
		reach += EDGE_STEP
	return INF


# True when there is no cover in front of `feet` at `height`.
func _open_at(feet: Vector3, height: float) -> bool:
	var from := feet + Vector3.UP * height
	return _ray(_space, from, from - normal * (STAND_OFF + 0.5), _exclude).is_empty()


static func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, exclude: Array[RID]) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, MASK, exclude))
