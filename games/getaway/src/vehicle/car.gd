class_name Car
extends RigidBody3D
## A car on four raycast wheels: a Jolt rigid body held up by spring-dampers and pushed by tyre forces.
##
## The body's origin is the point on the road under the middle of the car when it sits at rest, facing -Z.
## So placing a car on a road means giving it the road's position.
##
## Everything about how it drives comes from `spec`. The collision box and the four wheel rays are built
## from the spec when it first enters the tree, so a scene only adds what you see. A scene may have Node3D children at
## Wheels/FL, Wheels/FR, Wheels/RL and Wheels/RR; they are moved with the suspension and the steering. A
## child of one of those named Spin is turned as the wheel rolls: put the tyre and the rim under it.
##
## Tyres: each wheel's sideways force follows a Pacejka-style curve of its slip angle, which peaks near
## 8 degrees and keeps about 90% of the peak when sliding, so a car that is sideways still turns and still
## slows. Drive, brake and cornering forces share one grip budget per tyre, so a wet road, hard throttle or
## hard braking all leave less for cornering; a tyre the engine is spinning gives up its cornering first
## (POWER_GRIP_PRIORITY). The engine's push goes to the two rear wheels in proportion to their load. A
## handbraked rear wheel is locked: it only drags against the way it slides, which lets the tail step
## out. A tyre that is nearly still grips a spot on the road, which holds a parked car on a slope.
##
## Steering: the front wheels self-align with the way the nose is travelling, and the driver's input is
## added to that, up to a lock that shrinks with speed (steer_lock). Off the power and hands off, a slide
## straightens. On the power it does not: drive force takes grip from the rear tyres, and the driver holds
## the slide with the throttle and countersteer.
##
## Damage: every crash adds to `damage`. Damage cuts the tyres' grip and the top speed, and a car with too
## much of it stalls: its engine pushes nothing, though it still rolls, steers and brakes. A flat tyre
## (CarDamage.deflate) keeps only a part of its grip.
##
## Extending Car: Godot does not run a base script's _ready, _physics_process or _integrate_forces when a
## subclass defines its own without calling super. So Car uses none of them. It builds itself and does
## its per-tick work in _notification, which Godot runs at every level of a script's ancestry, and a
## subclass may define those three freely. A subclass that defines _notification is safe too.

## A collision passed at least `impulse` newton-seconds to the car. `other` is the body it hit.
signal crashed(impulse: float, other: Node)
## Emitted once when damage stops the car for good (CarDamage.stalled()). Whoever is driving is thrown out.
## A car given a new, sound CarDamage can be destroyed again.
signal destroyed

## Seconds the reset must be held, with the car going nowhere, before the car is put back on the road.
const RESET_HOLD_SECONDS := 3.0
## Height above the road at which a reset releases the car, so it lands on its springs.
const RESET_DROP := 0.3
## Without a reset target the car is righted on the ground found within this distance below it. With no
## ground there, it is righted this far above where it is.
const RESET_GROUND_SEARCH := 5.0
const RESET_LIFT_WITHOUT_GROUND := 1.0
## request_reset() counts as held for this long after a call, so a caller on render frames need not hit
## every physics tick.
const RESET_HELD_GRACE := 0.1
## Below this speed the car counts as going nowhere.
const NO_PROGRESS_SPEED := 2.0
## The car counts as off its wheels when its up axis is further than 60 degrees from vertical.
const OFF_WHEELS_UP_DOT := 0.5

## A collision is a crash when it changes the car's speed by at least this much, in m/s.
const CRASH_MIN_SPEED_CHANGE := 1.0
## After a crash with a body is reported, further contact with that body is the same crash for this long.
const CRASH_REPEAT_SECONDS := 0.25

## Shape of the sideways tyre curve: force = grip * load * sin(C * atan(B * slip angle)).
const TYRE_STIFFNESS_B := 18.0
const TYRE_SHAPE_C := 1.3
## Below this forward speed the slip angle is taken as if rolling this fast, which keeps a parked car still.
const SLIP_ANGLE_MIN_SPEED := 3.0
## Below this speed (m/s) at the road a tyre's tread grips a spot on the road and stretches from it.
const TREAD_GRIP_SPEED := 0.5
## Pull of the stretched tread, in newtons per metre, as a multiple of the car's mass. 100 holds a car on
## a 1 in 5 slope with a 5 mm stretch and stays well inside what one physics tick can resolve.
const TREAD_STIFFNESS_PER_KG := 100.0
## Rolling resistance as a share of the load on a wheel.
const ROLLING_RESISTANCE := 0.015
## Air drag in newtons per (m/s)^2, per square metre of frontal area: half the air density times a drag
## coefficient of 0.35.
const DRAG_PER_FRONTAL_AREA := 0.21

## How far up from the road toward the centre of mass the tyres' sideways force pushes on the body. At the
## road (0) a car with this much grip leans until its inside wheels leave the ground in a hard turn, and
## then turns less; at the centre of mass (1) it would not lean at all.
const ROLL_CENTRE_SHARE := 0.2

## The most of a driven tyre's grip the engine may use.
const DRIVE_GRIP_SHARE := 0.95
## What a newton of brake force costs from a tyre's grip budget, against 1 for a newton of cornering
## force. At 0.75, a tyre braking as hard as it can keeps about two thirds of its cornering grip, so the
## car still steers under full braking. Drive force is charged in full: power takes grip from the rear
## tyres, which is what lets the throttle hold a slide.
const BRAKE_GRIP_COST := 0.75
## When drive and cornering together ask for more than a tyre has, how far the drive force is spared the
## cut: 0 cuts both alike, 1 cuts cornering alone. This is what makes the throttle steer the tail: more
## power, less grip at the back.
const POWER_GRIP_PRIORITY := 0.85
const BRAKE_FRONT_SHARE := 0.6
## Reverse gear: its share of the engine's push and of the top speed.
const REVERSE_FORCE_SHARE := 0.6
const REVERSE_SPEED_SHARE := 0.25
## How fast the driver turns the wheel, in shares of full lock per second.
const STEER_INPUT_SPEED := 6.0
## The steering lock halves at this speed (m/s) and shrinks with the square of the speed above it, so at
## motorway speeds full lock asks the front tyres for less than they can give and cannot spin the car.
const STEER_HALF_LOCK_SPEED := 10.0

## How much of the front wheels' self-aligning a driver holding full lock into the turn holds back.
const SELF_ALIGN_HELD_BACK := 0.5
## How much of the self-aligning full throttle and the handbrake each take away.
const SELF_ALIGN_POWER_CUT := 0.5
const SELF_ALIGN_HANDBRAKE_CUT := 0.5
## Travel angles of the nose (radians) between which a wobble becomes a slide, for the power cut.
const SELF_ALIGN_SLIDE_FROM := 0.14
const SELF_ALIGN_SLIDE_FULL := 0.44
## Forward speeds (m/s) between which self-aligning fades in.
const SELF_ALIGN_FROM_SPEED := 3.0
const SELF_ALIGN_FULL_SPEED := 8.0

## A tyre counts as sliding when it is dragged sideways at more than this angle (radians) to the way it
## points, well past the angle of its best grip, and its tread crosses the road faster than this (m/s). A
## locked wheel needs only the speed.
const SLIDE_SLIP_ANGLE := 0.3
const SLIDE_MIN_SPEED := 2.0

const TYRE_HALF_WIDTH := 0.12
## Wheelbase as a share of the car's length.
const WHEELBASE_SHARE := 0.6
## Ground clearance under the body as a share of the wheel radius.
const CLEARANCE_SHARE := 0.6

@export var spec: CarSpec

## True on a wet road: the tyres use grip_wet.
var surface_wet := false
## Returns the Vector3 where a reset should put the car: the nearest road node. When it is not set, a
## reset rights the car where it is.
var reset_target_provider: Callable
## How battered the car is. Crashes add to it. Assign a saved CarDamage to load a car, a new one to repair it.
var damage := CarDamage.new()
## How the car answers the player driving it, or null for a car that drives on its spec alone.
var tuning: DriveTuning
## Where the crash last reported by `crashed` came from: a vector in the car's own space, pointing from
## the middle of the car toward the hit (-Z is the front, +X the right). Set just before `crashed`.
var last_crash_from := Vector3.ZERO


class Wheel:
	var ray: RayCast3D
	var visual: Node3D
	## The part of the visual that turns as the wheel rolls, or null.
	var spin_visual: Node3D
	## How fast the wheel turns, in radians per second, positive when rolling forward.
	var spin_rate := 0.0
	## How far the wheel has turned about its axle, in radians.
	var spin := 0.0
	## True while the tyre is sliding across the road and not rolling along it.
	var sliding := false
	var front := false
	var grounded := false
	## Current spring length, mount to wheel centre.
	var length := 0.0
	var contact := Vector3.ZERO
	var normal := Vector3.UP
	## Force the road pushes this wheel up with.
	var load := 0.0
	## How fast the tyre is scrubbing across the road, in m/s: sideways when it rolls, any way when it is locked.
	var slide := 0.0
	## True while the nearly still tyre holds on to the spot `anchor` on the road.
	var gripping := false
	var anchor := Vector3.ZERO


var _built := false
var _wheels: Array[Wheel] = []
## Seconds left, by instance id, for each body whose crash was just reported.
var _recent_crashes := {}
var _free_length := 0.0
var _throttle := 0.0
var _brake := 0.0
var _steer := 0.0
var _handbrake := false
## How far the handbrake has come on, 0..1.
var _handbrake_held := 0.0
## The steering input after the driver's hands have caught up with it, -1..1.
var _steer_held := 0.0
## Angle of the front wheels, in radians, positive to the right.
var _steer_angle := 0.0
var _reset_held_for := 0.0
var _since_reset_request := INF
## True once `destroyed` has been emitted for the damage the car has now.
var _destroyed := false


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_ENTER_TREE:
			if not _built:
				_build()
		NOTIFICATION_INTERNAL_PHYSICS_PROCESS:
			_tick(get_physics_process_delta_time())


## Runs once, the first time the car enters the tree. `spec` must be set by then.
func _build() -> void:
	if spec == null:
		push_error("Car '%s' has no spec, so it cannot drive." % name)
		return
	_built = true
	mass = spec.mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, spec.com_height, 0.0)
	# Drag and tyre forces are modelled here. The project's default damping would add a second, unreal drag.
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.0
	can_sleep = false
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 8
	_build_body()
	_build_wheels()
	# The internal tick is separate from set_physics_process, so a subclass that pauses its own
	# _physics_process does not switch the car's physics off.
	set_physics_process_internal(true)


## Sets what the driver is doing. It holds until the next call.
## `throttle` is -1..1, where negative drives in reverse. `brake` is 0..1.
## `steer` is -1..1, where positive turns right.
func set_input(throttle: float, brake: float, steer: float, handbrake: bool) -> void:
	_throttle = clampf(throttle, -1.0, 1.0)
	_brake = clampf(brake, 0.0, 1.0)
	_steer = clampf(steer, -1.0, 1.0)
	_handbrake = handbrake


func speed_kmh() -> float:
	return linear_velocity.length() * 3.6


## True while the driver is on the brake pedal: the brake lights are lit.
func is_braking() -> bool:
	return _brake > 0.0


## True while the driver is driving backward: the reversing light is lit.
func is_reversing() -> bool:
	return _throttle < 0.0


## How many wheels the car has, once it is built. They are counted front left, front right, rear left,
## rear right.
func wheel_count() -> int:
	return _wheels.size()


## True while that wheel's tyre is sliding on the road: locked by the handbrake, or dragged sideways well
## past its grip. This is when a tyre smokes.
func is_wheel_sliding(index: int) -> bool:
	return _wheels[index].sliding


## Where that wheel touches the road when the car sits at rest, in the car's own space.
func wheel_rest_contact(index: int) -> Vector3:
	var mount := _wheels[index].ray.position
	return Vector3(mount.x, 0.0, mount.z)


## The throttle the driver last asked for, -1..1 (see set_input). The engine's sound follows it.
func throttle() -> float:
	return _throttle


## How fast the hardest-sliding tyre on the road is scrubbing across it, in m/s: the sideways speed of a rolling
## tyre, the whole speed of one locked by the handbrake. 0.0 with every wheel in the air. The tyres' squeal
## follows it.
func tyre_slide_speed() -> float:
	var fastest := 0.0
	for wheel in _wheels:
		fastest = maxf(fastest, wheel.slide)
	return fastest


## The angle, in radians, that full steering input turns the front wheels by at `speed` m/s. It shrinks as
## the car goes faster, so the same push of the stick is a lane change at 200 km/h and a U-turn at 20.
func steer_lock(speed: float) -> float:
	var pace := speed / (STEER_HALF_LOCK_SPEED * (tuning.lock_at_speed() if tuning != null else 1.0))
	return deg_to_rad(spec.max_steer_deg) / (1.0 + pace * pace)


## Mean spring length of the four wheels. It equals spec.suspension_rest when the car sits at rest.
func ride_height() -> float:
	var total := 0.0
	for wheel in _wheels:
		total += wheel.length
	return total / _wheels.size() if not _wheels.is_empty() else 0.0


## Where each tyre on the road touches it, by wheel number in the order of CarDamage.wheels. A wheel in the
## air has no entry.
func tyre_contacts() -> Dictionary[int, Vector3]:
	var contacts: Dictionary[int, Vector3] = {}
	for i in _wheels.size():
		if _wheels[i].grounded:
			contacts[i] = _wheels[i].contact
	return contacts


## Call on every frame the reset input is held. Once it has been held for RESET_HOLD_SECONDS while the
## car is going nowhere (nearly stopped, or off its wheels), the car is put upright on the reset target.
## Letting go, or getting moving, starts the count again.
func request_reset() -> void:
	_since_reset_request = 0.0


## Emits `destroyed` if the car's damage has just stopped it for good. The car calls this itself after every
## crash. Call it after changing `damage` from outside: gunfire, a blast, a repair.
func check_destroyed() -> void:
	var wrecked := damage != null and damage.stalled()
	if wrecked and not _destroyed:
		_destroyed = true
		destroyed.emit()
	_destroyed = wrecked


## Puts the car at `xform`, standing still. Use this, not global_transform, to move a car from outside
## (a spawner, a swap, a reset): it also lets go of the road the tyres were gripping at the old place.
func teleport(xform: Transform3D) -> void:
	global_transform = xform
	# A jump, not a move: do not draw the car sliding from the old place to the new one.
	reset_physics_interpolation()
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_steer_held = 0.0
	_steer_angle = 0.0
	_reset_held_for = 0.0
	for wheel in _wheels:
		wheel.gripping = false


func _tick(delta: float) -> void:
	if not _handbrake:
		_handbrake_held = 0.0
	elif tuning == null:
		_handbrake_held = 1.0
	else:
		_handbrake_held = move_toward(_handbrake_held, 1.0, delta / tuning.handbrake_seconds())
	_update_steering(delta)
	_read_suspension()
	_apply_anti_roll()
	var grip := (spec.grip_wet if surface_wet else spec.grip_dry) * damage.handling_mult()
	if tuning != null:
		grip *= tuning.grip()
	for i in _wheels.size():
		var wheel := _wheels[i]
		if wheel.grounded:
			var at := wheel.contact - global_position
			apply_force(wheel.normal * wheel.load, at)
			var force := _tyre_force(wheel, grip * damage.tyre_grip_mult(i), delta)
			# The sideways part pushes on the body at its roll centre and the rest at the road.
			var sideways := global_basis.x * force.dot(global_basis.x)
			apply_force(force - sideways, at)
			apply_force(sideways, at + global_basis.y * center_of_mass.y * ROLL_CENTRE_SHARE)
		_place_visual(wheel, delta)
	apply_central_force(-linear_velocity * linear_velocity.length() * _air_drag())
	_report_crashes(delta)
	_update_reset(delta)


## Emits `crashed` once for each hit. A hit can take several ticks to play out, so after reporting a body
## the car does not report it again for CRASH_REPEAT_SECONDS. Damage is not held back: every tick of a hit
## adds its own impulse to `damage`, so the whole hit is counted however many ticks it takes.
func _report_crashes(delta: float) -> void:
	for id: int in _recent_crashes.keys():
		_recent_crashes[id] -= delta
		if _recent_crashes[id] <= 0.0:
			_recent_crashes.erase(id)
	var state := PhysicsServer3D.body_get_direct_state(get_rid())
	var impulses := {}
	# The push each body gave the car, as a vector. It points away from where the hit came from.
	var pushes := {}
	var damaged := false
	for i in state.get_contact_count():
		var id := state.get_contact_collider_id(i)
		var push := state.get_contact_impulse(i)
		impulses[id] = impulses.get(id, 0.0) + push.length()
		pushes[id] = pushes.get(id, Vector3.ZERO) + push
	for id: int in impulses:
		if impulses[id] < spec.mass * CRASH_MIN_SPEED_CHANGE:
			continue
		# Scaled by mass, so the same change of speed does the same damage to a heavy car as to a light one.
		var from: Vector3 = -(state.transform.basis.inverse() * pushes[id])
		damage.apply_impact(from, impulses[id] * CarDamage.REFERENCE_MASS / spec.mass)
		damaged = true
		if not _recent_crashes.has(id):
			_recent_crashes[id] = CRASH_REPEAT_SECONDS
			last_crash_from = from
			crashed.emit(impulses[id], instance_from_id(id) as Node)
	if damaged:
		check_destroyed()


func _build_body() -> void:
	var clearance := spec.wheel_radius * CLEARANCE_SHARE
	var box := BoxShape3D.new()
	box.size = Vector3(spec.width, spec.height - clearance, spec.length)
	var shape := CollisionShape3D.new()
	shape.name = "BodyShape"
	shape.shape = box
	shape.position = Vector3(0.0, clearance + box.size.y * 0.5, 0.0)
	add_child(shape)
	# Slippery paint: a car scraping a wall slides along it and is not grabbed by it.
	var paint := PhysicsMaterial.new()
	paint.friction = 0.3
	physics_material_override = paint
	# A bullet goes through the bodywork at a door's cost and reaches what is inside, the windows among it.
	if not has_meta(Ballistics.MATERIAL_META):
		set_meta(Ballistics.MATERIAL_META, &"car_door")


func _build_wheels() -> void:
	# The spring is longer than suspension_rest by what a quarter of the car's weight squeezes it, so
	# the car comes to rest exactly at suspension_rest.
	_free_length = spec.suspension_rest + _weight() * 0.25 / spec.suspension_stiffness
	var half_track := spec.width * 0.5 - TYRE_HALF_WIDTH
	var half_wheelbase := spec.length * WHEELBASE_SHARE * 0.5
	var mount_height := spec.wheel_radius + spec.suspension_rest
	# Each corner: its name, whether it is a front wheel, and -1 for the left side or +1 for the right.
	# _apply_anti_roll relies on this order: an axle's left wheel, then its right.
	for corner: Array in [["FL", true, -1.0], ["FR", true, 1.0], ["RL", false, -1.0], ["RR", false, 1.0]]:
		var wheel := Wheel.new()
		wheel.front = corner[1]
		wheel.length = _free_length
		wheel.ray = RayCast3D.new()
		wheel.ray.name = "Wheel" + corner[0]
		wheel.ray.position = Vector3(
			corner[2] * half_track, mount_height, -half_wheelbase if wheel.front else half_wheelbase
		)
		wheel.ray.target_position = Vector3.DOWN * (_free_length + spec.wheel_radius)
		wheel.ray.collision_mask = collision_mask
		# Cast by hand each physics tick, so the reading is never a tick old.
		wheel.ray.enabled = false
		wheel.ray.add_exception(self)
		add_child(wheel.ray)
		wheel.visual = get_node_or_null("Wheels/" + corner[0]) as Node3D
		if wheel.visual != null:
			wheel.spin_visual = wheel.visual.get_node_or_null("Spin") as Node3D
		_wheels.append(wheel)


## Looks again for each wheel's Spin, for a car whose wheels were put on after it was built.
func _find_spins() -> void:
	for wheel in _wheels:
		if wheel.visual != null:
			wheel.spin_visual = wheel.visual.get_node_or_null("Spin") as Node3D


func _update_steering(delta: float) -> void:
	# The driver's hands take a moment to move; the wheels' own castor does not.
	var rate := STEER_INPUT_SPEED * (tuning.steer_rate() if tuning != null else 1.0)
	_steer_held = move_toward(_steer_held, _steer, rate * delta)
	var max_lock := deg_to_rad(spec.max_steer_deg)
	_steer_angle = clampf(_steer_held * steer_lock(linear_velocity.length()) + _self_aligning_angle(), -max_lock, max_lock)


## The angle the front wheels turn by themselves toward the way the nose is travelling, as castor does on
## a real car. In a slide it is the countersteer: let go and the car straightens, hold the turn and it
## drifts. The driver's steering is added on top.
func _self_aligning_angle() -> float:
	var nose := to_global(Vector3(0.0, 0.0, -spec.length * WHEELBASE_SHARE * 0.5))
	var velocity := _velocity_at(nose)
	var forward_speed := velocity.dot(-global_basis.z)
	if forward_speed < SELF_ALIGN_FROM_SPEED:
		return 0.0
	var travel_angle := atan2(velocity.dot(global_basis.x), forward_speed)
	# Hands off and off the power, the wheels follow the road fully, and in a small wobble they always
	# do. In a real slide, power and the handbrake take part of that away, so a slide under power does
	# not straighten by itself: the driver has to steer it or lift.
	var sliding := smoothstep(SELF_ALIGN_SLIDE_FROM, SELF_ALIGN_SLIDE_FULL, absf(travel_angle))
	var cut := tuning.align_cut() if tuning != null else 1.0
	var share := 1.0 - SELF_ALIGN_POWER_CUT * cut * maxf(_throttle, 0.0) * sliding
	share *= 1.0 - SELF_ALIGN_HANDBRAKE_CUT * cut * _handbrake_held
	# The driver decides the rest. Steering the way the nose is travelling (countersteer) brings the
	# wheels all the way round to it; steering against it (holding the turn) holds them back further.
	var countersteer := _steer_held * signf(travel_angle)
	if countersteer > 0.0:
		share = lerpf(share, 1.0, countersteer)
	else:
		share *= 1.0 + SELF_ALIGN_HELD_BACK * countersteer
	return travel_angle * share * smoothstep(SELF_ALIGN_FROM_SPEED, SELF_ALIGN_FULL_SPEED, forward_speed)


func _read_suspension() -> void:
	for wheel in _wheels:
		wheel.ray.force_raycast_update()
		wheel.grounded = wheel.ray.is_colliding()
		if not wheel.grounded:
			wheel.length = _free_length
			wheel.load = 0.0
			wheel.gripping = false
			wheel.sliding = false
			wheel.slide = 0.0
			continue
		wheel.contact = wheel.ray.get_collision_point()
		wheel.normal = wheel.ray.get_collision_normal()
		var reach := wheel.ray.global_position.distance_to(wheel.contact)
		wheel.length = clampf(reach - spec.wheel_radius, 0.0, _free_length)
		var closing_speed := -_velocity_at(wheel.contact).dot(wheel.normal)
		var spring := spec.suspension_stiffness * (_free_length - wheel.length)
		wheel.load = maxf(spring + spec.damping * closing_speed, 0.0)


## The anti-roll bar moves load from the less squeezed wheel of an axle to the more squeezed one. With a
## wheel in the air it has nothing to push against and does nothing.
func _apply_anti_roll() -> void:
	for first in [0, 2]:
		var left := _wheels[first]
		var right := _wheels[first + 1]
		if not (left.grounded and right.grounded):
			continue
		# Never take more off a wheel than it carries, so the bar adds no load to the axle as a whole.
		var shift := clampf(spec.anti_roll * (right.length - left.length), -left.load, right.load)
		left.load += shift
		right.load -= shift


## The force of the road on one grounded tyre, along the road surface.
func _tyre_force(wheel: Wheel, grip: float, delta: float) -> Vector3:
	var limit := grip * wheel.load
	var velocity := _velocity_at(wheel.contact)
	var slide := velocity - wheel.normal * velocity.dot(wheel.normal)
	# The most a force may do in one tick is stop the wheel's share of the car. More would push it back
	# the other way and make a parked or locked-up car shake.
	var stop_force := spec.mass * 0.25 / delta
	var stretch := _tread_stretch(wheel, slide.length())

	var held := 0.0 if wheel.front else _handbrake_held
	var locked := Vector3.ZERO
	if held > 0.0:
		locked = -slide * stop_force + stretch * _tread_stiffness()
		var bite := tuning.handbrake_bite() if tuning != null else 1.0
		var locked_limit := limit * (1.0 - (1.0 - spec.handbrake_rear_grip_mult) * bite)
		if locked.length() > locked_limit:
			wheel.gripping = false
			locked = locked.limit_length(locked_limit)
	if held >= 1.0:
		wheel.sliding = slide.length() > SLIDE_MIN_SPEED
		wheel.spin_rate = 0.0
		wheel.slide = slide.length()
		return locked

	var heading := -global_basis.z
	if wheel.front:
		heading = heading.rotated(global_basis.y, -_steer_angle)
	var forward := (heading - wheel.normal * heading.dot(wheel.normal)).normalized()
	var right := forward.cross(wheel.normal)
	var forward_speed := velocity.dot(forward)
	var side_speed := velocity.dot(right)
	wheel.slide = absf(side_speed)

	var slip_angle := atan(side_speed / maxf(absf(forward_speed), SLIP_ANGLE_MIN_SPEED))
	wheel.sliding = absf(slip_angle) > SLIDE_SLIP_ANGLE and absf(side_speed) > SLIDE_MIN_SPEED
	# A handbrake that is half on already drags the tyre.
	wheel.sliding = wheel.sliding or (held >= 0.5 and slide.length() > SLIDE_MIN_SPEED)
	wheel.spin_rate = forward_speed / spec.wheel_radius
	var side_force := -limit * sin(TYRE_SHAPE_C * atan(TYRE_STIFFNESS_B * slip_angle))
	side_force = clampf(side_force, -stop_force * absf(side_speed), stop_force * absf(side_speed))
	side_force += stretch.dot(right) * _tread_stiffness()

	var brake_share := BRAKE_FRONT_SHARE if wheel.front else 1.0 - BRAKE_FRONT_SHARE
	var stopping := tuning.stopping() if tuning != null else 1.0
	var braking := _brake * spec.brake_force * stopping * brake_share * 0.5 + ROLLING_RESISTANCE * wheel.load
	var forward_hold := -stop_force * forward_speed + stretch.dot(forward) * _tread_stiffness()
	if absf(forward_hold) > braking:
		# The brake cannot hold this wheel still, so it rolls: the tread keeps only its sideways stretch.
		wheel.anchor -= forward * (wheel.anchor - wheel.contact).dot(forward)
	var forward_force := clampf(forward_hold, -braking, braking)
	if not wheel.front:
		var drive_limit := limit * DRIVE_GRIP_SHARE * (tuning.push() if tuning != null else 1.0)
		forward_force += clampf(_engine_force() * _drive_share(wheel), -drive_limit, drive_limit)

	# Drive, brake and cornering share one grip budget.
	var braking_now := forward_force * forward_speed < 0.0
	var extra := 1.0
	if tuning != null:
		# A tuned car brakes and pulls harder than its tyres would let it, and corners no better for it.
		extra = maxf(1.0, stopping if braking_now else tuning.push())
	forward_force = clampf(forward_force, -limit * extra, limit * extra)
	var forward_cost := (BRAKE_GRIP_COST if braking_now else 1.0) / extra
	var asked := Vector2(forward_force * forward_cost, side_force).length()
	if asked > limit:
		wheel.gripping = false
		var share := limit / asked
		if braking_now:
			forward_force *= share
			side_force *= share
		else:
			# A tyre spun by the engine keeps pushing and gives up cornering first.
			forward_force *= lerpf(share, 1.0, POWER_GRIP_PRIORITY)
			var spent := forward_force * forward_cost
			side_force = signf(side_force) * minf(absf(side_force), sqrt(maxf(limit * limit - spent * spent, 0.0)))
	return (forward * forward_force + right * side_force).lerp(locked, held)


## How far the tread of a nearly still tyre is stretched from where it gripped the road, as a vector along
## the road toward that spot. This is what holds a parked car on a slope: a force that needs no movement.
## A tyre that is moving, or has just broken loose, has no stretch and grips afresh where it is.
func _tread_stretch(wheel: Wheel, slide_speed: float) -> Vector3:
	if slide_speed > TREAD_GRIP_SPEED:
		wheel.gripping = false
		return Vector3.ZERO
	if not wheel.gripping:
		wheel.gripping = true
		wheel.anchor = wheel.contact
	var stretch := wheel.anchor - wheel.contact
	return stretch - wheel.normal * stretch.dot(wheel.normal)


## Push of the engine at the current speed, positive forward. It falls as speed rises until, at top speed,
## it only just balances air drag and rolling resistance. Damage lowers the top speed, and a stalled engine
## pushes nothing.
func _engine_force() -> float:
	if damage.stalled():
		return 0.0
	var forward_speed := linear_velocity.dot(-global_basis.z)
	var top_speed := spec.top_speed_kmh / 3.6 * damage.top_speed_mult()
	var push := spec.engine_force * (tuning.push() if tuning != null else 1.0)
	if _throttle < 0.0:
		forward_speed = -forward_speed
		top_speed *= REVERSE_SPEED_SHARE
		push *= REVERSE_FORCE_SHARE
	var used := clampf(forward_speed / top_speed, 0.0, 1.0)
	var resistance_at_top := _air_drag() * top_speed * top_speed + ROLLING_RESISTANCE * _weight()
	return _throttle * lerpf(push, resistance_at_top, used * used)


## The share of the engine's push that goes to one rear wheel. The differential is a limited-slip one: it
## sends the push to the two wheels in proportion to the load each carries, so in a hard turn the unloaded
## inside wheel does not spin the power away and the loaded outside one gets enough to break loose.
func _drive_share(wheel: Wheel) -> float:
	var axle_load := _wheels[2].load + _wheels[3].load
	return wheel.load / axle_load if axle_load > 0.0 else 0.5


func _tread_stiffness() -> float:
	return spec.mass * TREAD_STIFFNESS_PER_KG


## Air drag in newtons per (m/s)^2.
func _air_drag() -> float:
	return DRAG_PER_FRONTAL_AREA * spec.width * spec.height


func _weight() -> float:
	return spec.mass * ProjectSettings.get_setting("physics/3d/default_gravity") * gravity_scale


func _velocity_at(point: Vector3) -> Vector3:
	return linear_velocity + angular_velocity.cross(point - to_global(center_of_mass))


func _place_visual(wheel: Wheel, delta: float) -> void:
	if wheel.visual == null:
		return
	wheel.visual.position = wheel.ray.position + Vector3.DOWN * wheel.length
	if wheel.front:
		wheel.visual.rotation.y = -_steer_angle
	if wheel.spin_visual != null:
		# The car faces -Z, so a wheel rolling forward turns backward about its +X axle. A wheel in the
		# air keeps turning at the rate it left the road with.
		wheel.spin = wrapf(wheel.spin - wheel.spin_rate * delta, -PI, PI)
		wheel.spin_visual.basis = Basis(Vector3.RIGHT, wheel.spin)


func _update_reset(delta: float) -> void:
	_since_reset_request += delta
	var held := _since_reset_request <= RESET_HELD_GRACE
	var off_wheels := global_basis.y.dot(Vector3.UP) < OFF_WHEELS_UP_DOT
	var going_nowhere := off_wheels or linear_velocity.length() < NO_PROGRESS_SPEED
	if not (held and going_nowhere):
		_reset_held_for = 0.0
		return
	_reset_held_for += delta
	if _reset_held_for >= RESET_HOLD_SECONDS:
		_reset_held_for = 0.0
		_put_back_on_road()


## The ground under the middle of the car, however the car is lying.
func _ground_below() -> Vector3:
	var from := to_global(center_of_mass)
	var query := PhysicsRayQueryParameters3D.create(
		from, from + Vector3.DOWN * RESET_GROUND_SEARCH, collision_mask, [get_rid()]
	)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return global_position + Vector3.UP * (RESET_LIFT_WITHOUT_GROUND - RESET_DROP)
	return hit.position


func _put_back_on_road() -> void:
	var target: Variant = reset_target_provider.call() if reset_target_provider.is_valid() else _ground_below()
	if not target is Vector3:
		push_warning("Car '%s': the reset target provider did not return a Vector3; resetting in place." % name)
		target = _ground_below()
	# Keep the way the car was pointing. A car standing on its nose has no heading, so use its roof's.
	var heading := -global_basis.z
	heading.y = 0.0
	if heading.length() < 0.1:
		heading = global_basis.y
		heading.y = 0.0
	if heading.length() < 0.1:
		heading = Vector3.FORWARD
	teleport(Transform3D(Basis.looking_at(heading.normalized(), Vector3.UP), target + Vector3.UP * RESET_DROP))
