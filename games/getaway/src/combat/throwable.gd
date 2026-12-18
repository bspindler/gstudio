class_name Throwable
extends RigidBody3D
## A thrown frag, flashbang, smoke or concussion grenade. Once armed it goes off when its fuse runs out on the game
## clock, does what its kind does to everything in its radius, and removes itself.
##
## What it hits is found by method, not by type: a body takes damage if it (or the scene root that owns it) has
## `damage(amount, source)`, is blinded through `blind(seconds)` and stunned through `stun(seconds)`.

## Emitted once, at the moment it goes off, with where it went off.
signal detonated(pos: Vector3)

## Seconds from arming to going off.
const FUSE_S := 2.5
## The most of any one kind the player carries.
const MAX_CARRIED_PER_KIND := 2

const FRAG_DAMAGE := 120.0
## Push given to a rigid body at the centre of a frag blast, in newton-seconds. Like the damage, it falls off
## linearly to nothing at the edge of the radius.
const FRAG_IMPULSE := 400.0
const FLASH_BLIND_S := 4.0
## A flashbang blinds those facing within this many degrees of it.
const FLASH_FACING_DEG := 70.0
const SMOKE_S := 12.0
const CONCUSSION_STUN_S := 3.0

## What each kind does: the reach of its effect in metres, and the heat event raised when it goes off ("" for none).
const KINDS := {
	&"frag": {"radius": 8.0, "heat_event": &"shots_fired"},
	&"flash": {"radius": 12.0, "heat_event": &""},
	&"smoke": {"radius": 6.0, "heat_event": &""},
	&"concussion": {"radius": 7.0, "heat_event": &"concussion_used"},
}

## The most bodies one blast looks at.
const _MAX_BODIES := 64
## A blast is traced from this far above where the throwable lies, so the ground it rests on is not in the way.
const _BLAST_RAISE_M := 0.3

## Which of the KINDS this is. Each scene in scenes/throwables sets its own.
@export var kind: StringName = &"frag"

var _context: Context
var _thrower: Node
var _armed := false
var _detonate_at := 0.0
var _detonated := false


## The game services a throwable works through, handed over when it is armed.
class Context:
	extends RefCounted

	## Game time, for the fuse and for how long smoke lasts.
	var clock: Clock
	## Takes the smoke cloud, and says whether a flash is in plain view. May be null: then smoke hides nothing and
	## a flash is not stopped by walls.
	var sight: Sight
	## Takes the heat the throwable raises. May be null: then it raises none.
	var heat: HeatState
	## The district the heat is raised in.
	var district: String

	func _init(game_clock: Clock, sight_service: Sight, heat_state: HeatState, district_id: String) -> void:
		clock = game_clock
		sight = sight_service
		heat = heat_state
		district = district_id


## The throwables a player carries: at most MAX_CARRIED_PER_KIND of each kind.
class Pouch:
	extends RefCounted

	## Kind -> how many are carried. A kind with none has no entry.
	var _counts: Dictionary[StringName, int] = {}

	## How many of the kind are carried.
	func count(throwable_kind: StringName) -> int:
		return _counts.get(throwable_kind, 0)

	## Puts in up to `amount` of the kind and returns how many fitted. An unknown kind never fits.
	func add(throwable_kind: StringName, amount: int = 1) -> int:
		if not Throwable.KINDS.has(throwable_kind):
			push_warning("Throwable.Pouch: unknown kind '%s', so none was added." % throwable_kind)
			return 0
		var carried := count(throwable_kind)
		var fitted := clampi(amount, 0, Throwable.MAX_CARRIED_PER_KIND - carried)
		if fitted > 0:
			_counts[throwable_kind] = carried + fitted
		return fitted

	## Takes one of the kind out to throw. False when none is carried.
	func take(throwable_kind: StringName) -> bool:
		var carried := count(throwable_kind)
		if carried <= 0:
			return false
		if carried == 1:
			_counts.erase(throwable_kind)
		else:
			_counts[throwable_kind] = carried - 1
		return true

	## Empties the pouch: going down loses every throwable carried.
	func clear() -> void:
		_counts.clear()


## Starts the fuse. `thrower` is passed to whatever is damaged as the source, and raises no wounded or killed heat
## when caught in its own blast.
func arm(context: Context, thrower: Node = null) -> void:
	_context = context
	_thrower = thrower
	_detonate_at = context.clock.now() + FUSE_S
	_armed = true


func _physics_process(_delta: float) -> void:
	if _armed and not _detonated and _context.clock.now() >= _detonate_at:
		detonate()


## Sets it off now, wherever it is. Only the first call does anything.
func detonate() -> void:
	if _detonated or not is_inside_tree():
		return
	_detonated = true
	if not KINDS.has(kind):
		push_warning("Throwable: unknown kind '%s', so it did nothing." % kind)
		queue_free()
		return
	var pos := global_position
	var radius: float = KINDS[kind].radius
	detonated.emit(pos)
	_add_heat(KINDS[kind].heat_event)
	match kind:
		&"frag":
			_frag(pos, radius)
		&"flash":
			_flash(pos, radius)
		&"smoke":
			_smoke(pos, radius)
		&"concussion":
			_concussion(pos, radius)
	queue_free()


## Damage and push, both strongest at the centre and falling off linearly to nothing at the radius. Neither passes
## through a solid wall.
func _frag(pos: Vector3, radius: float) -> void:
	var bodies := _bodies_reached(pos, radius)
	for body in bodies:
		if body is RigidBody3D:
			var away := body.global_position - pos
			var direction := Vector3.UP if away.is_zero_approx() else away.normalized()
			body.apply_central_impulse(direction * FRAG_IMPULSE * _falloff(away.length(), radius))
	for hit in _targets_with(bodies, pos, &"damage"):
		# A hit earlier in this blast can have taken this target out of the world.
		if not is_instance_valid(hit.target):
			continue
		var target: Node = hit.target
		var hp_before: Variant = target.get(&"hp")
		target.damage(FRAG_DAMAGE * _falloff(hit.distance, radius), _thrower)
		# Only something with hit points can be wounded or killed; a crate that takes damage raises no heat.
		if hp_before == null or target == _thrower or not is_instance_valid(target):
			continue
		var hp_after: Variant = target.get(&"hp")
		if hp_after <= 0.0 and hp_before > 0.0:
			_add_heat(&"killed")
		elif hp_after < hp_before:
			_add_heat(&"wounded")


## Blinds whoever is turned towards the flash with nothing solid, and no smoke, in between.
func _flash(pos: Vector3, radius: float) -> void:
	for hit in _targets_with(_bodies_within(pos, radius), pos, &"blind"):
		if not is_instance_valid(hit.target):
			continue
		var target: Node = hit.target
		var eye: Vector3 = target.global_position
		var facing: Vector3 = -target.global_basis.z
		var to_flash := pos - eye
		if not to_flash.is_zero_approx() and rad_to_deg(facing.angle_to(to_flash)) > FLASH_FACING_DEG:
			continue
		# The facing is settled above, so the line of sight is asked for with a full circle of view.
		if _context.sight != null and not _context.sight.can_see(eye, facing, 360.0, radius, pos):
			continue
		target.blind(FLASH_BLIND_S)


func _smoke(pos: Vector3, radius: float) -> void:
	if _context.sight != null:
		_context.sight.register_smoke(pos, radius, _context.clock.now() + SMOKE_S)


func _concussion(pos: Vector3, radius: float) -> void:
	for hit in _targets_with(_bodies_reached(pos, radius), pos, &"stun"):
		if is_instance_valid(hit.target):
			hit.target.stun(CONCUSSION_STUN_S)


func _add_heat(event: StringName) -> void:
	if event != &"" and _context != null and _context.heat != null:
		_context.heat.add(_context.district, event)


## 1 at the centre, falling linearly to 0 at the radius.
static func _falloff(distance: float, radius: float) -> float:
	return clampf(1.0 - distance / radius, 0.0, 1.0)


## Every physics body other than this one whose origin is within radius of pos.
func _bodies_within(pos: Vector3, radius: float) -> Array[Node3D]:
	var ball := SphereShape3D.new()
	ball.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform = Transform3D(Basis.IDENTITY, pos)
	query.collision_mask = 0xFFFFFFFF
	query.exclude = [get_rid()]
	var bodies: Array[Node3D] = []
	for hit in get_world_3d().direct_space_state.intersect_shape(query, _MAX_BODIES):
		var body := hit.collider as Node3D
		# The query also returns large bodies that only reach into the ball; the radius is measured to the origin.
		if body != null and not bodies.has(body) and body.global_position.distance_to(pos) <= radius:
			bodies.append(body)
	return bodies


## The bodies within radius of pos that a blast reaches: those with nothing on the sight-blocker layer (buildings,
## walls) between them and the blast. Cars and thin cover are not on that layer, so a blast carries through them.
func _bodies_reached(pos: Vector3, radius: float) -> Array[Node3D]:
	var space := get_world_3d().direct_space_state
	var from := pos + Vector3.UP * _BLAST_RAISE_M
	var reached: Array[Node3D] = []
	for body in _bodies_within(pos, radius):
		var query := PhysicsRayQueryParameters3D.create(from, body.global_position, Sight.SIGHT_BLOCKERS_MASK)
		# A body that is itself a sight blocker does not shield itself.
		if body is CollisionObject3D:
			query.exclude = [body.get_rid()]
		if space.intersect_ray(query).is_empty():
			reached.append(body)
	return reached


## The nodes among the bodies that have the method: the body itself or, failing that, the scene root that owns it.
## Returns one { target: Node, distance: float } for each, the distance in metres from pos. A target with several
## bodies appears once, at its nearest body. A target can be freed by what is done to an earlier one, so check
## is_instance_valid before using each.
func _targets_with(bodies: Array[Node3D], pos: Vector3, method: StringName) -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	var hit_of := {}
	for body in bodies:
		var target: Node = body
		if not target.has_method(method):
			target = body.owner
		if target == null or not target.has_method(method):
			continue
		var distance := body.global_position.distance_to(pos)
		if not hit_of.has(target):
			hit_of[target] = {"target": target, "distance": distance}
			hits.append(hit_of[target])
		elif distance < hit_of[target].distance:
			hit_of[target].distance = distance
	return hits
