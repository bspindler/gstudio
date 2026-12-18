class_name PlayerState
extends RefCounted
## What the player is doing: on foot, driving a car, or down. It decides whether the player can get into a
## car and where they stand after getting out. It reads no input and moves nothing but the player.
##
## Cars face -Z, so the driver's door is on the car's -X side.

## The player went from one mode to another.
signal mode_changed(mode: Mode)
## The car the player was driving was destroyed and threw them out. Emitted after mode_changed, with the wreck.
signal ejected(from: Car)

enum Mode { ON_FOOT, DRIVING, DOWN }

## How far from a car's bodywork the player can be and still get in.
const ENTER_RANGE := 2.5
## A standing person, for checking that a spot has room.
const BODY_RADIUS := 0.35
const BODY_HEIGHT := 1.8
## How far from the paint the player stands after stepping out of a door.
const DOOR_CLEARANCE := 0.7
## When both doors are blocked, spots are tried in rings round the car, this far from the paint.
const EXIT_RINGS: Array[float] = [0.7, 1.5, 2.3]
## Spacing of the spots along each ring.
const EXIT_SPOT_SPACING := 0.8
## The ground at an exit spot may be this far above or below the road under the car.
const EXIT_STEP_UP := 1.0
const EXIT_STEP_DOWN := 1.5
## The height at which the way from the car to an exit spot must be clear, so that the player does not
## step out through a wall or a fence.
const EXIT_CHEST_HEIGHT := 0.9
## A gap kept between a standing body and the ground when checking for room, so the ground does not count.
const EXIT_GROUND_SKIN := 0.1

var mode := Mode.ON_FOOT
## Where the player stands, at the level of their feet. While driving it is where they got in; use
## location() for where the player is now.
var position := Vector3.ZERO
## The car being driven, or null.
var car: Car


## Gets into `target` and returns true. Returns false, changing nothing, when the player is not on foot,
## the car is further than ENTER_RANGE away, or it is a wreck.
func enter_car(target: Variant) -> bool:
	if mode != Mode.ON_FOOT:
		return false
	if not is_instance_valid(target) or not target is Car:
		return false
	var wanted: Car = target
	if not wanted.is_inside_tree() or wanted.spec == null:
		return false
	if is_wreck(wanted) or distance_to_car(wanted, position) > ENTER_RANGE:
		return false
	car = wanted
	if not car.destroyed.is_connected(_on_car_destroyed):
		car.destroyed.connect(_on_car_destroyed)
	_set_mode(Mode.DRIVING)
	return true


## Gets out of the car and returns where the player now stands: beside the driver's door, or else the
## nearest spot with room. The car is left with its handbrake on. When the player is not driving, nothing
## changes and the result is where they already are.
func exit_car() -> Vector3:
	if mode != Mode.DRIVING:
		return position
	_leave_car()
	_set_mode(Mode.ON_FOOT)
	return position


## The player is down. They leave any car they were driving.
func go_down() -> void:
	if mode == Mode.DOWN:
		return
	if mode == Mode.DRIVING:
		_leave_car()
	_set_mode(Mode.DOWN)


## Puts a player who is down back on their feet at `at`.
func get_up(at: Vector3) -> void:
	if mode != Mode.DOWN:
		return
	position = at
	_set_mode(Mode.ON_FOOT)


## Where the player is now: the car while driving, else where they stand.
func location() -> Vector3:
	if mode == Mode.DRIVING and is_instance_valid(car) and car.is_inside_tree():
		# Remembered, so that a car which is freed under the player, or taken out of the world, still
		# leaves them somewhere.
		position = car.global_position
	return position


## True for a car that cannot be driven again: its damage has stalled it.
static func is_wreck(target: Object) -> bool:
	var damage: Variant = target.get(&"damage")
	return damage is Object and damage.has_method(&"stalled") and damage.stalled()


## Metres from `point` to the nearest part of a car's bodywork. Zero inside the car.
static func distance_to_car(target: Car, point: Vector3) -> float:
	var local := target.global_transform.affine_inverse() * point
	var half := Vector3(target.spec.width, target.spec.height, target.spec.length) * 0.5
	local.y -= half.y
	return (local.abs() - half).max(Vector3.ZERO).length()


func _set_mode(new_mode: Mode) -> void:
	mode = new_mode
	mode_changed.emit(mode)


# The car the player is in was destroyed: they are thrown out on foot beside it.
func _on_car_destroyed() -> void:
	if mode != Mode.DRIVING:
		return
	var wreck := car
	_leave_car()
	_set_mode(Mode.ON_FOOT)
	ejected.emit(wreck)


func _leave_car() -> void:
	if is_instance_valid(car) and car.destroyed.is_connected(_on_car_destroyed):
		car.destroyed.disconnect(_on_car_destroyed)
	if is_instance_valid(car) and car.is_inside_tree():
		position = _exit_spot(car)
		# A car keeps its last input until it is given another. Without this it would drive off alone.
		car.set_input(0.0, 0.0, 0.0, true)
	car = null


## The spot to stand on after leaving `from`: the first of the driver's door, the passenger door, and
## rings of spots round the car, nearest the driver's door first, that has room. With no room anywhere,
## the roof of the car.
func _exit_spot(from: Car) -> Vector3:
	var space := from.get_world_3d().direct_space_state
	var origin := from.global_position
	var forward := -from.global_basis.z
	forward.y = 0.0
	if forward.length() < 0.1:
		# Standing on its nose or its tail: any heading will do.
		forward = from.global_basis.y
		forward.y = 0.0
	forward = forward.normalized() if forward.length() >= 0.1 else Vector3.FORWARD
	var right := forward.cross(Vector3.UP)
	var half_width := from.spec.width * 0.5
	var half_length := from.spec.length * 0.5

	var door := origin - right * (half_width + DOOR_CLEARANCE)
	var spots: Array[Vector3] = []
	for clearance in EXIT_RINGS:
		var side := half_width + clearance
		var end := half_length + clearance
		var along := -end
		while along <= end + 0.001:
			spots.append(origin + right * side + forward * along)
			spots.append(origin - right * side + forward * along)
			along += EXIT_SPOT_SPACING
		var across := -side + EXIT_SPOT_SPACING
		while across < side - 0.001:
			spots.append(origin + right * across + forward * end)
			spots.append(origin + right * across - forward * end)
			across += EXIT_SPOT_SPACING
	spots.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(door) < b.distance_squared_to(door))
	spots.push_front(origin + right * (half_width + DOOR_CLEARANCE))
	spots.push_front(door)

	for spot in spots:
		var standing: Variant = _standing_at(space, from, spot)
		if standing != null:
			return standing
	return origin + Vector3.UP * from.spec.height


## Where a person's feet would be at `spot`, or null when they cannot stand there: there is no ground,
## something is in the way, or something stands between the spot and the car.
func _standing_at(space: PhysicsDirectSpaceState3D, from: Car, spot: Vector3) -> Variant:
	var exclude: Array[RID] = [from.get_rid()]
	var down := PhysicsRayQueryParameters3D.create(
		spot + Vector3.UP * EXIT_STEP_UP, spot + Vector3.DOWN * EXIT_STEP_DOWN, 0xFFFFFFFF, exclude
	)
	var ground := space.intersect_ray(down)
	if ground.is_empty():
		return null
	var feet: Vector3 = ground.position

	var body := CapsuleShape3D.new()
	body.radius = BODY_RADIUS
	body.height = BODY_HEIGHT
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape = body
	room.transform = Transform3D(Basis.IDENTITY, feet + Vector3.UP * (BODY_HEIGHT * 0.5 + EXIT_GROUND_SKIN))
	room.exclude = exclude
	if not space.intersect_shape(room, 1).is_empty():
		return null

	var chest := Vector3.UP * EXIT_CHEST_HEIGHT
	# Glass is no wall here: the line starts inside the car, behind its own windows.
	var way := PhysicsRayQueryParameters3D.create(
		from.global_position + chest, feet + chest, 0xFFFFFFFF & ~Breakable.GLASS_MASK, exclude
	)
	if not space.intersect_ray(way).is_empty():
		return null
	return feet
