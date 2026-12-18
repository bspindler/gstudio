class_name Ballistics
extends RefCounted
## Hitscan bullets that go through cover. A round loses damage through car doors, thin walls and glass, and is
## stopped by concrete and by a body.
##
## What a collider is made of comes from a metadata entry on the collider node (the physics body the ray hits):
##
##     door_body.set_meta(Ballistics.MATERIAL_META, &"car_door")
##
## The value is a key of MATERIAL_LOSS. A collider with no entry, or with a name that isn't a key, counts as
## concrete and stops the bullet. People are tagged FLESH: it stops the bullet too, and throws no dust.

## Emitted by trace() with what the projectile hit, when it hit anything. Impact effects listen for it
## (Fx.watch_ballistics).
signal traced(hits: Array[Dictionary])

## The metadata key that names a collider's material.
const MATERIAL_META := &"ballistic_material"

## The share of its damage a round with penetration 0 loses going through each material. 1.0 stops every round.
const MATERIAL_LOSS := {
	&"car_door": 0.35,
	&"thin_wall": 0.5,
	&"concrete": 1.0,
	&"glass": 0.1,
	&"flesh": 1.0,
}

## The material of a person's body.
const FLESH := &"flesh"

const DEFAULT_MATERIAL := &"concrete"

# A stop for the trace loop, far above any real stack of cover.
const _MAX_LAYERS := 32

## Physics layers a bullet can hit. All of them by default.
var collision_mask := 0xFFFFFFFF
## Bodies a bullet ignores: the shooter, and the car the shooter sits in.
var exclude: Array[RID] = []

var _space: PhysicsDirectSpaceState3D


## `space` is the physics space to shoot in: `get_world_3d().direct_space_state` on any Node3D.
func _init(space: PhysicsDirectSpaceState3D) -> void:
	_space = space


## The damage left after a round goes through `material`: damage x (1 - loss x (1 - penetration)), or 0 when the
## material's loss is 1.0. Penetration is clamped to 0..1, and an unknown material counts as concrete.
static func penetrate(damage: float, penetration: float, material: StringName) -> float:
	var loss: float = MATERIAL_LOSS.get(material, MATERIAL_LOSS[DEFAULT_MATERIAL])
	if loss >= 1.0:
		return 0.0
	return damage * (1.0 - loss * (1.0 - clampf(penetration, 0.0, 1.0)))


## The material of a collider, read from its MATERIAL_META entry. Concrete when it has none.
static func material_of(collider: Object) -> StringName:
	if collider == null or not collider.has_meta(MATERIAL_META):
		return DEFAULT_MATERIAL
	return StringName(str(collider.get_meta(MATERIAL_META)))


## The first thing on the straight line from `from` to `to` that no round gets through: concrete, anything
## untagged, a person. Glass, thin walls and car doors are passed. Returns that ray hit ({collider, position,
## normal, rid, ...}), or an empty dictionary when a round fired along the line gets to `to`. `exclude` is
## the bodies the line starts inside or ignores: the shooter.
static func first_stop(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, exclude: Array[RID] = []) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var passed: Array[RID] = exclude.duplicate()
	for layer in _MAX_LAYERS:
		query.exclude = passed
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return {}
		if MATERIAL_LOSS.get(material_of(hit.collider), MATERIAL_LOSS[DEFAULT_MATERIAL]) >= 1.0:
			return hit
		passed.append(hit.rid)
	return {}


## One direction per pellet of a shot aimed along `aim`, each a unit vector scattered evenly over the weapon's
## spread cone. Pass each to trace(). Empty when `aim` has no length. `spread_mult` widens the cone: blind fire
## from cover passes Cover.spread_mult().
static func shot_directions(aim: Vector3, weapon: Weapon, rng: Rng, spread_mult := 1.0) -> Array[Vector3]:
	var dirs: Array[Vector3] = []
	if aim.is_zero_approx():
		return dirs
	var stats := weapon.effective()
	var forward := aim.normalized()
	var side := forward.cross(Vector3.UP)
	if side.is_zero_approx():
		side = forward.cross(Vector3.RIGHT)
	side = side.normalized()
	var spread := deg_to_rad(maxf(stats.spread_deg, 0.0)) * maxf(spread_mult, 0.0)
	for i in int(stats.pellets):
		# The square root spreads the pellets evenly over the cone's disc and not bunched at its centre.
		var off_axis := spread * sqrt(rng.randf())
		var around := TAU * rng.randf()
		dirs.append(forward.rotated(side, off_axis).rotated(forward, around).normalized())
	return dirs


## Follows one projectile from `from` along `dir` for up to `max_m` metres. Returns what it hit, nearest first,
## each as {collider, point, normal, damage}: normal is the surface's, facing back towards the shooter, and damage
## is what the projectile still carries when it arrives there.
## It goes on through each material at the cost penetrate() gives, and ends at the first one that stops it.
## A body is hit at most once. For a shotgun, call this once per direction from shot_directions().
func trace(from: Vector3, dir: Vector3, max_m: float, weapon: Weapon) -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	if dir.is_zero_approx() or max_m <= 0.0:
		return hits
	var stats := weapon.effective()
	var damage: float = stats.damage
	var query := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * max_m, collision_mask)
	var passed: Array[RID] = exclude.duplicate()
	while damage > 0.0 and hits.size() < _MAX_LAYERS:
		query.exclude = passed
		var hit := _space.intersect_ray(query)
		if hit.is_empty():
			break
		hits.append({"collider": hit.collider, "point": hit.position, "normal": hit.normal, "damage": damage})
		damage = penetrate(damage, stats.penetration, material_of(hit.collider))
		passed.append(hit.rid)
	if not hits.is_empty():
		traced.emit(hits)
	return hits
