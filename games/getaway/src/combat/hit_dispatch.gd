class_name HitDispatch
extends RefCounted
## What a bullet does to what it hits. The player's gun and the enemies' guns both land their hits here, so
## anything that can be shot is shot the same way by either.
##
## A hit, as Ballistics.trace() gives it, is passed on by what the collider is:
##   - a body with `hit_by_gunfire(dir, damage)` (a pedestrian) gets that call;
##   - a body owned by a Breakable has the Breakable take `hit(damage, point, dir)`;
##   - otherwise `damage(amount, source)` is called on the body, or on the scene that owns it.
## Anything else, such as a plain wall, takes nothing.

## What became of one hit.
class Landed:
	extends RefCounted

	## What took the hit: the body, the Breakable or the scene that owns the body. Null when nothing did.
	var struck: Node
	## True when the hit knocked a pedestrian over.
	var knocked_over := false
	## The hit points `struck` had before the hit. Null for something with none: it cannot be wounded.
	var hp_before: Variant = null


## Passes one hit of a trace, travelling along `dir`, on to what was hit. `source` is who fired.
static func land(hit: Dictionary, dir: Vector3, source: Variant) -> Landed:
	var landed := Landed.new()
	var body: Variant = hit.collider
	if not is_instance_valid(body) or not body is Node:
		return landed
	if body.has_method(&"hit_by_gunfire"):
		landed.struck = body
		landed.knocked_over = body.hit_by_gunfire(dir, hit.damage)
		return landed
	if body.owner is Breakable:
		landed.struck = body.owner
		body.owner.hit(hit.damage, hit.point, dir)
		return landed
	var target: Node = body if body.has_method(&"damage") else body.owner
	if target == null or not target.has_method(&"damage"):
		return landed
	landed.struck = target
	landed.hp_before = target.get(&"hp")
	target.damage(hit.damage, source)
	return landed
