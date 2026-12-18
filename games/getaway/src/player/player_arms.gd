class_name PlayerArms
extends Node3D
## The gun in the player's hands: which one, firing it on foot and from a car, reloading, and what its
## bullets do to what they hit.
##
## The guns are the dealer's arsenal (setup()); with no dealer, the gun a new game starts with. Time and
## chance are injected the same way; until setup() is called it keeps a clock of its own, so a scene with
## nothing wired still shoots.
##
## Input: `fire` held fires at the gun's rate, `reload` reloads (and so does firing an empty gun),
## `next_weapon` takes the next gun.
##   - On foot a shot goes from the gun toward what the middle of the view is on, so it lands where the
##     camera looks. From cover without aiming it is blind fire, with Cover's wider spread.
##   - From a car a shot is allowed below CAR_FIRE_MAX_KMH and out of the side windows only: the view has to
##     be turned to one side. It leaves from that side's window.
##
## A hit is passed on to what was hit: `hit_by_gunfire(dir)` on the body (pedestrians), `hit(amount, point,
## dir)` on a Breakable that owns it, else `damage(amount, source)` on the body or its owner.
## Other systems hook on by signal and reference: `gunfire` for whoever hears shots (connect
## TrafficSpawner.report_gunfire with .unbind(1)), `fx` for flashes and impacts, `heat` for the police.

## A shot was fired from `at`. It is heard up to `noise_m` metres away.
signal gunfire(at: Vector3, noise_m: float)

## Firing from a car is only possible below this speed.
const CAR_FIRE_MAX_KMH := 25.0
## A shot from a car must be within this angle of straight out of a side window.
const SIDE_WINDOW_HALF_ANGLE := deg_to_rad(55.0)
## Where a shot from a car leaves it: this high above the road, this far outside the bodywork.
const WINDOW_HEIGHT := 1.05
const WINDOW_CLEARANCE := 0.15
## How far a bullet flies.
const RANGE_M := 300.0
## Heat for hurting someone is raised once for each one hurt by a pull of the trigger, however many pellets
## land, and only when the shot changed something: nothing for shooting someone who is already down.
## Shots raise the district's heat once, then not again until this many game seconds have gone by.
const SHOTS_HEAT_EVERY_S := 10.0

## The guns carried. setup() points it at the dealer's own list, so a gun bought or lost shows up here.
var weapons: Array[Weapon] = []
## The gun in hand, or null when none is carried.
var current: Weapon:
	get:
		return weapons[_index % weapons.size()] if not weapons.is_empty() else null
## Shows muzzle flashes and impacts. Optional; set it before or after setup().
var fx: Fx:
	set(value):
		fx = value
		_watched.clear()
## Raised by shots, and by what they do to people. Optional, with `district`.
var heat: HeatState
var district := ""
## The player's body, their state and their camera. PlayerFoot sets them.
var foot: PlayerFoot
var state: PlayerState
var camera_rig: CameraRig

var _clock: Clock
var _own_clock := true
var _rng: Rng
var _index := 0
var _ballistics: Ballistics
var _shots_heat_at := -INF
## What the shot being fired has hit so far: each target with hit points -> its hp before the shot, and how
## many pedestrians it knocked over.
var _hp_before := {}
var _knocked_over := 0
## The guns and the ballistics `fx` is already watching.
var _watched := {}
## Where the last shot left from, pointing the way it went. Muzzle flashes ride on it.
var _muzzle: Node3D


func _init() -> void:
	_clock = Clock.new()
	_rng = Rng.new(0x6e7a)
	_muzzle = Node3D.new()
	_muzzle.name = "Muzzle"
	_muzzle.top_level = true
	# Placed by hand at each shot, so not interpolated between physics ticks.
	_muzzle.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_muzzle)
	for id in Dealer.START_WEAPONS:
		var spec := Dealer.weapon_spec(id)
		if spec != null:
			weapons.append(Weapon.new(spec))


## Hands over game time, chance and the arsenal. With no dealer the guns carried stay as they are.
func setup(clock: Clock, rng: Rng, dealer: Dealer) -> void:
	_clock = clock
	_own_clock = false
	_rng = rng
	if dealer != null:
		weapons = dealer.weapons
		_index = 0


## Takes the next gun carried, round to the first again after the last.
func next_weapon() -> void:
	if not weapons.is_empty():
		_index = (_index + 1) % weapons.size()


## True when a shot from `car` along `aim` is allowed: the car is below CAR_FIRE_MAX_KMH and `aim` goes out
## of a side window, not through the windscreen or the rear window.
static func can_fire_from_car(car: Car, aim: Vector3) -> bool:
	if car.speed_kmh() >= CAR_FIRE_MAX_KMH:
		return false
	var local := car.global_basis.inverse() * aim
	var level := Vector2(local.x, local.z)
	if level.length() < 0.01:
		return false
	return absf(level.normalized().x) >= cos(SIDE_WINDOW_HALF_ANGLE)


## Fires the gun in hand out of the side window of `car` that `aim` points through. False when that is not
## allowed (can_fire_from_car) or the gun did not fire.
func fire_from_car(car: Car, aim: Vector3) -> bool:
	if not can_fire_from_car(car, aim):
		return false
	var side := signf(aim.dot(car.global_basis.x))
	var origin := (
		car.global_position
		+ car.global_basis.y * WINDOW_HEIGHT
		+ car.global_basis.x * side * (car.spec.width * 0.5 + WINDOW_CLEARANCE)
	)
	return shoot(origin, aim, [car.get_rid()])


## Fires the gun in hand from the player on foot, toward what the view is on. False when the gun did not
## fire, or there is nowhere to fire from (in cover with no opening).
func fire_on_foot() -> bool:
	var origin := foot.shot_origin()
	if origin == Vector3.INF:
		return false
	return shoot(origin, _aim_from(origin, []), [], foot.cover.spread_mult())


## Fires the gun in hand from `origin` along `aim`, if it can fire now. Each projectile is traced and what it
## hits takes the hit. `exclude` is what the bullets pass through as well as the player: the car they sit
## in. `spread_mult` widens the gun's spread. True when a shot was fired.
func shoot(origin: Vector3, aim: Vector3, exclude: Array[RID] = [], spread_mult := 1.0) -> bool:
	var weapon := current
	if weapon == null or aim.is_zero_approx() or not is_inside_tree():
		return false
	_watch(weapon)
	_muzzle.global_transform = Fx.aimed(origin, aim)
	if not weapon.fire(_clock):
		return false
	var ballistics := _ballistics_here()
	ballistics.exclude = exclude.duplicate()
	if foot != null:
		ballistics.exclude.append(foot.get_rid())
	_hp_before.clear()
	_knocked_over = 0
	for dir in Ballistics.shot_directions(aim, weapon, _rng, spread_mult):
		for hit in ballistics.trace(origin, dir, RANGE_M, weapon):
			_land(hit, dir)
	_add_heat_for_the_hurt()
	var kick := weapon.kick()
	if camera_rig != null:
		# The rig counts a turn to the left as positive.
		camera_rig.add_look(-deg_to_rad(kick.x), deg_to_rad(kick.y))
	if _clock.now() - _shots_heat_at >= SHOTS_HEAT_EVERY_S:
		_shots_heat_at = _clock.now()
		_add_heat(&"shots_fired")
	gunfire.emit(origin, float(weapon.effective().noise_m))
	return true


func _physics_process(delta: float) -> void:
	if _own_clock:
		_clock.advance(delta)
	var weapon := current
	if weapon == null or state == null:
		return
	# Also brings the magazine up to date when a reload has finished.
	weapon.is_reloading(_clock)
	var on_foot := state.mode == PlayerState.Mode.ON_FOOT and foot != null and foot.is_active()
	var driving := state.mode == PlayerState.Mode.DRIVING and is_instance_valid(state.car) and _controls_enabled()
	if not on_foot and not driving:
		return
	if Input.is_action_just_pressed(&"next_weapon"):
		next_weapon()
		weapon = current
	if Input.is_action_just_pressed(&"reload"):
		weapon.reload(_clock)
	if not Input.is_action_pressed(&"fire"):
		return
	if weapon.ammo_in_mag <= 0:
		weapon.reload(_clock)
	elif on_foot:
		fire_on_foot()
	else:
		var car := state.car
		var origin := car.global_position + car.global_basis.y * WINDOW_HEIGHT
		fire_from_car(car, _aim_from(origin, [car.get_rid()]))


func _controls_enabled() -> bool:
	return foot == null or foot.controls_enabled


# The way from `origin` to what the middle of the view is on, so a shot from the gun lands where the camera
# looks. With no camera, the way the body faces.
func _aim_from(origin: Vector3, exclude: Array[RID]) -> Vector3:
	if camera_rig == null or not camera_rig.is_inside_tree():
		return -foot.global_basis.z if foot != null else Vector3.FORWARD
	var view := camera_rig.view_direction()
	var eye := camera_rig.camera.global_position
	# What is between the camera and the shooter is not what is being aimed at.
	var from := eye + view * maxf((origin - eye).dot(view), 0.0)
	var query := PhysicsRayQueryParameters3D.create(from, from + view * RANGE_M, 0xFFFFFFFF, exclude)
	if foot != null:
		query.exclude = exclude + [foot.get_rid()]
	var seen := get_world_3d().direct_space_state.intersect_ray(query)
	var target: Vector3 = seen.position if not seen.is_empty() else from + view * RANGE_M
	var aim := target - origin
	# Something right in front of the gun: fire the way the view looks.
	return aim.normalized() if aim.length() > 0.5 and aim.dot(view) > 0.0 else view


func _ballistics_here() -> Ballistics:
	if _ballistics == null:
		_ballistics = Ballistics.new(get_world_3d().direct_space_state)
	_watch(_ballistics)
	return _ballistics


# Has `fx` show this gun's flash, or these ballistics' impacts, if it does not already.
func _watch(thing: RefCounted) -> void:
	if fx == null or _watched.has(thing):
		return
	_watched[thing] = true
	if thing is Weapon:
		fx.watch_weapon(thing, _muzzle)
	else:
		fx.watch_ballistics(thing)


# Passes one hit of a trace on to what was hit.
func _land(hit: Dictionary, dir: Vector3) -> void:
	var body: Variant = hit.collider
	if not is_instance_valid(body) or not body is Node:
		return
	if body.has_method(&"hit_by_gunfire"):
		if body.hit_by_gunfire(dir, hit.damage):
			_knocked_over += 1
		return
	if body.owner is Breakable:
		body.owner.hit(hit.damage, hit.point, dir)
		return
	var target: Node = body if body.has_method(&"damage") else body.owner
	if target == null or not target.has_method(&"damage"):
		return
	# As with a blast: only something with hit points can be wounded or killed.
	var hp: Variant = target.get(&"hp")
	if hp != null and not _hp_before.has(target):
		_hp_before[target] = hp
	target.damage(hit.damage, foot)


# One heat event for each one the shot just fired hurt: killed if it took their last hit points, wounded if it
# took some, or knocked a pedestrian over.
func _add_heat_for_the_hurt() -> void:
	for i in _knocked_over:
		_add_heat(&"wounded")
	for target: Variant in _hp_before:
		if not is_instance_valid(target):
			continue
		var before: float = _hp_before[target]
		var after: Variant = target.get(&"hp")
		if after <= 0.0 and before > 0.0:
			_add_heat(&"killed")
		elif after < before:
			_add_heat(&"wounded")
	_hp_before.clear()


func _add_heat(event: StringName) -> void:
	if heat != null:
		heat.add(district, event)
