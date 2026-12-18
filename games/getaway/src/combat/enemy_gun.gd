class_name EnemyGun
extends RefCounted
## The gun in an enemy's hands: firing it in bursts, reloading it, and saying whether a round fired from one
## place would get to another. EnemyAI decides when and at what; this does the shooting.
##
## Hits are landed through HitDispatch, as the player's are. Time and chance are passed to each call, so
## whoever owns the gun can be handed a new clock at any time.

## A shot was fired from `origin`. It is heard up to `noise_m` metres away.
signal fired(origin: Vector3, noise_m: float)

## Shots in a burst, and the shortest and longest pause between bursts.
const BURST_SHOTS := 3
const BURST_PAUSE_MIN_S := 0.6
const BURST_PAUSE_MAX_S := 1.4
## How far a bullet flies.
const RANGE_M := 300.0
## Nothing is fired with something this close in front of the gun: that is the shooter's own cover.
const MUZZLE_CLEAR_M := 2.5

var weapon: Weapon
## How many times wider than the gun's own spread the shots scatter. 1 is as accurate as the gun.
var aim_error := 3.0
## Shows muzzle flashes and impacts. Optional.
var fx: Fx
## Where the last shot left from, pointing the way it went. Muzzle flashes ride on it.
var muzzle: Node3D

var _shooter: CollisionObject3D
var _ballistics: Ballistics
var _fx_watching := false
var _burst_shots := 0
var _burst_wait := 0.0


## `shooter` is the body holding the gun: bullets and sight lines start outside it.
func _init(shooter: CollisionObject3D) -> void:
	_shooter = shooter
	muzzle = Node3D.new()
	muzzle.name = "Muzzle"
	muzzle.top_level = true
	# Placed by hand at each shot, so not interpolated between physics ticks.
	muzzle.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	shooter.add_child(muzzle)


## Moves the gun on by `delta` seconds: the pause between bursts runs down, and a reload whose time has
## come fills the magazine.
func tick(clock: Clock, delta: float) -> void:
	_burst_wait = maxf(_burst_wait - delta, 0.0)
	weapon.is_reloading(clock)


func is_empty() -> bool:
	return weapon.ammo_in_mag <= 0


func is_reloading(clock: Clock) -> bool:
	return weapon.is_reloading(clock)


## Starts a reload. True when one started.
func reload(clock: Clock) -> bool:
	return weapon.reload(clock)


## Fires one shot from `origin` at `at`, if the gun is ready and the burst allows: each projectile is traced
## and what it hits takes the hit. True when a shot was fired.
func fire(origin: Vector3, at: Vector3, clock: Clock, rng: Rng) -> bool:
	if _burst_wait > 0.0 or at.is_equal_approx(origin):
		return false
	muzzle.global_transform = Fx.aimed(origin, at - origin)
	_watch_with_fx()
	if not weapon.fire(clock):
		return false
	var ballistics := _ballistics_here()
	for dir in Ballistics.shot_directions(at - origin, weapon, rng, aim_error):
		for hit in ballistics.trace(origin, dir, RANGE_M, weapon):
			HitDispatch.land(hit, dir, _shooter)
	_burst_shots += 1
	if _burst_shots >= BURST_SHOTS:
		_burst_shots = 0
		_burst_wait = lerpf(BURST_PAUSE_MIN_S, BURST_PAUSE_MAX_S, rng.randf())
	fired.emit(origin, float(weapon.effective().noise_m))
	return true


## Whether a round fired from `from` gets to `to`. `is_target` is func(collider: Object) -> bool, true for
## what is being shot at. It does not get there when a building or anything else on the sight-blocker layer
## is between them, when anything a round cannot get through is (a wall, a parked car, another enemy, a
## passer-by), or when something stands right in front of the gun: the shooter's own cover, even the kind a
## round would go through. Glass, thin walls and car doors further off are shot through.
func is_clear(from: Vector3, to: Vector3, is_target: Callable) -> bool:
	var space := _shooter.get_world_3d().direct_space_state
	var own: Array[RID] = [_shooter.get_rid()]
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Sight.SIGHT_BLOCKERS_MASK)).is_empty():
		return false
	var nearest := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF, own))
	if nearest.is_empty() or is_target.call(nearest.collider):
		return true
	if nearest.position.distance_to(from) < MUZZLE_CLEAR_M:
		return false
	var stop := Ballistics.first_stop(space, from, to, own)
	return stop.is_empty() or is_target.call(stop.collider)


func _ballistics_here() -> Ballistics:
	if _ballistics == null:
		_ballistics = Ballistics.new(_shooter.get_world_3d().direct_space_state)
		_ballistics.exclude = [_shooter.get_rid()]
	return _ballistics


func _watch_with_fx() -> void:
	if fx == null or _fx_watching:
		return
	_fx_watching = true
	fx.watch_weapon(weapon, muzzle)
	fx.watch_ballistics(_ballistics_here())
