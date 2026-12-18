class_name Breakable
extends Node3D
## Something that breaks when hit hard enough: a window, a crate, a road barrier. It stands as one whole piece (its
## child nodes) until a single hit reaches its threshold. Then the whole piece goes and the rigid pieces of
## `broken_scene` take its place, thrown the way the hit pushed.
##
## It takes hits by method, like everything else a weapon can reach: `hit(amount, point, dir)` from a bullet or a
## crash, and `damage(amount, source)` from a blast. A physics body inside a breakable scene has the breakable as
## its `owner`, which is where Throwable looks for `damage`.
##
## Only the whole form goes when it breaks: the physics bodies among its children, with whatever is drawn
## under them. Any other child (a sound, a decal) stays, and so does the breakable itself, so its owner can
## still ask is_broken().
##
## Breaking adds new physics bodies, which Godot does not allow inside a physics callback. From a collision
## signal or a contact report, call it deferred: `breakable.hit.call_deferred(amount, point, dir)`.

## Emitted once, when it breaks, after its pieces are in the world.
signal broken

## Push given to the pieces for each point of hit amount, in newton-seconds. A frag gives about this much push for
## each point of its damage. A crash that knows its impulse passes impulse / IMPULSE_PER_AMOUNT as the amount.
const IMPULSE_PER_AMOUNT := 3.0
## No piece leaves faster than this, in metres per second, however hard the hit.
const MAX_PIECE_SPEED := 12.0
## The heat event a break raises.
const HEAT_EVENT := &"property_damage"
## The physics layer number (as in the editor, counted from 1) for glass that breaks: car windows. Nothing
## collides with it; bullets, blasts and whoever looks for glass find it there.
const LAYER_GLASS := 3
## The same layer as a collision-mask bit.
const GLASS_MASK := 1 << (LAYER_GLASS - 1)

## The smallest single hit that breaks it, on the scale of weapon damage. Weaker hits do nothing and do not add up.
@export var threshold := 10.0
## The broken form: a scene whose root has one RigidBody3D child for each piece, placed where that piece sits in
## the whole. With none, the breakable just disappears when it breaks.
@export var broken_scene: PackedScene

var _context: Context
var _broken := false


## The game services a breakable works through. One Context serves every breakable in a district.
class Context:
	extends RefCounted

	## Takes the pieces and tidies them away. May be null: then the pieces stay under the breakable for good.
	var debris: Debris
	## Takes the heat a break raises. May be null: then it raises none.
	var heat: HeatState
	## The district the heat is raised in.
	var district: String

	func _init(debris_node: Debris, heat_state: HeatState, district_id: String) -> void:
		debris = debris_node
		heat = heat_state
		district = district_id


## Holds the pieces of everything broken and keeps their number down: a piece is put to sleep once it is
## SLEEP_AFTER_S old, removed once it is DESPAWN_AFTER_S old, and removed early, oldest first, when there are more
## than MAX_PIECES. Ages are counted on the game clock. Add one to the world scene; it tidies every physics frame.
class Debris:
	extends Node

	const SLEEP_AFTER_S := 4.0
	const DESPAWN_AFTER_S := 30.0
	const MAX_PIECES := 200
	## A piece moving faster than this, in metres per second, is still falling or flying, and is left awake until
	## it slows: put to sleep, it would hang in the air.
	const SLEEP_BELOW_SPEED := 0.5

	var clock: Clock

	# The pieces, oldest first, with when each was added and whether it has been put to sleep yet.
	var _pieces: Array[RigidBody3D] = []
	var _added_at: Array[float] = []
	var _put_to_sleep: Array[bool] = []

	func _init(game_clock: Clock) -> void:
		clock = game_clock

	## How many pieces are in the world.
	func count() -> int:
		return _pieces.size()

	## The pieces in the world, oldest first.
	func pieces() -> Array[RigidBody3D]:
		return _pieces.duplicate()

	## Takes a piece that has no parent yet and puts it in the world at `at`. Removes the oldest pieces if that
	## makes more than MAX_PIECES.
	func add(piece: RigidBody3D, at: Transform3D) -> void:
		add_child(piece)
		piece.global_transform = at
		_pieces.append(piece)
		_added_at.append(clock.now())
		_put_to_sleep.append(false)
		while _pieces.size() > MAX_PIECES:
			_remove_oldest()

	## Puts to sleep and removes the pieces that are due. Runs every physics frame.
	func update() -> void:
		var now := clock.now()
		# A piece can be freed by something else, such as a test or the scene being torn down.
		for i in range(_pieces.size() - 1, -1, -1):
			if not is_instance_valid(_pieces[i]):
				_pieces.remove_at(i)
				_added_at.remove_at(i)
				_put_to_sleep.remove_at(i)
		while not _pieces.is_empty() and now - _added_at[0] >= DESPAWN_AFTER_S:
			_remove_oldest()
		for i in _pieces.size():
			if now - _added_at[i] < SLEEP_AFTER_S:
				break
			if not _put_to_sleep[i] and _pieces[i].linear_velocity.length() < SLEEP_BELOW_SPEED:
				_pieces[i].sleeping = true
				_put_to_sleep[i] = true

	func _physics_process(_delta: float) -> void:
		update()

	func _remove_oldest() -> void:
		var piece: RigidBody3D = _pieces.pop_front()
		_added_at.pop_front()
		_put_to_sleep.pop_front()
		if is_instance_valid(piece):
			piece.queue_free()


## Hands over the game services. Until then the breakable still breaks, but raises no heat and keeps its pieces.
func setup(context: Context) -> void:
	_context = context


func is_broken() -> bool:
	return _broken


## A hit of `amount` at the world position `point`, pushing along `dir` (any length; zero for no push). At or
## above the threshold it breaks: the pieces share the impulse amount x IMPULSE_PER_AMOUNT along `dir`, those
## nearest `point` taking the most of it. Only the first hit that breaks it does anything.
func hit(amount: float, point: Vector3, dir: Vector3) -> void:
	if _broken or amount < threshold:
		return
	_broken = true
	for child in get_children():
		var body := child as CollisionObject3D
		if body == null:
			continue
		# Out of the physics world now, not at the end of the frame: the pieces are born where it stands,
		# and a second bullet this frame must not find it.
		body.collision_layer = 0
		body.collision_mask = 0
		body.queue_free()
	var impulse := Vector3.ZERO if dir.is_zero_approx() else dir.normalized() * amount * IMPULSE_PER_AMOUNT
	_scatter(_take_pieces(), point, impulse)
	if _context != null and _context.heat != null:
		_context.heat.add(_context.district, HEAT_EVENT)
	broken.emit()


## Damage from a blast, as Throwable deals it. It breaks like a hit of the same amount with no push: the pieces
## drop where they are.
func damage(amount: float, _source: Variant = null) -> void:
	hit(amount, global_position, Vector3.ZERO)


## The pieces of the broken scene, lifted out of it. Each still holds its place in the whole as its transform.
func _take_pieces() -> Array[RigidBody3D]:
	var pieces: Array[RigidBody3D] = []
	if broken_scene == null:
		return pieces
	var root := broken_scene.instantiate()
	for child in root.get_children():
		if child is RigidBody3D:
			root.remove_child(child)
			child.owner = null
			pieces.append(child)
	root.free()
	return pieces


## Puts the pieces in the world where they sit in the whole, moving so that between them they carry `impulse`.
func _scatter(pieces: Array[RigidBody3D], point: Vector3, impulse: Vector3) -> void:
	var places: Array[Transform3D] = []
	var shares: Array[float] = []
	# The sum of share x mass, which the impulse is divided by so that the pieces' momentum adds up to it.
	var weighted_mass := 0.0
	for piece in pieces:
		var place := global_transform * piece.transform
		places.append(place)
		# A piece's share of the speed falls off with the square of its distance from the hit.
		var share := 1.0 / (1.0 + place.origin.distance_squared_to(point))
		shares.append(share)
		weighted_mass += share * piece.mass
	for i in pieces.size():
		var piece := pieces[i]
		# The debris node goes with its scene, and a context can outlive it.
		if _context != null and is_instance_valid(_context.debris):
			_context.debris.add(piece, places[i])
		else:
			# Top level, so a breakable that moves (a car window) does not drag its fallen pieces along.
			piece.top_level = true
			add_child(piece)
			piece.global_transform = places[i]
		piece.linear_velocity = (impulse * shares[i] / weighted_mass).limit_length(MAX_PIECE_SPEED)
