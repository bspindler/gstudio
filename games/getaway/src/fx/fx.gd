class_name Fx
extends Node3D
## Puts particle effects in the world: muzzle flashes, bullet impacts, explosions, smoke, tyre smoke, rain splashes.
## Add one to the world scene, at the origin. Bursts it spawns become its children and remove themselves when they
## are over, so an effect outlives whatever set it off (a throwable frees itself the moment it detonates).
##
## Gameplay code is hooked up by signal and does not know about effects:
##
##     fx.watch_weapon(weapon, muzzle_node)   # a muzzle flash on every shot
##     fx.watch_ballistics(ballistics)        # sparks or dust where each bullet lands
##     fx.watch_throwable(throwable)          # an explosion or a smoke cloud when it goes off
##
## The two continuous effects are switched on and off by whoever owns them:
##
##     var smoke := fx.attach(&"tyre_smoke", rear_wheel)   # once, when the car is built
##     Fx.set_emitting(smoke, handbrake_sliding)           # each frame, or when the slide starts and stops
##
##     var splashes := fx.attach(&"rain_splash", camera_rig)   # held level, at ground height
##     Fx.set_emitting(splashes, raining)
##
## Particles run on engine time, not the game Clock: they are for the eye only and decide nothing. The one
## exception is the smoke cloud, which has to hide what Sight says it hides: given a `clock`, it ages by game
## time and goes when its 12 game seconds are up.

## Every effect, and the scene it is made from. Each scene's root is a GPUParticles3D; some have more emitters and
## a light below it. Effects that are thrown off something (the flash, the two impacts) throw along their -Z.
const SCENES := {
	&"muzzle_flash": "res://scenes/fx/muzzle_flash.tscn",
	&"impact_sparks": "res://scenes/fx/impact_sparks.tscn",
	&"impact_dust": "res://scenes/fx/impact_dust.tscn",
	&"smoke_cloud": "res://scenes/fx/smoke_cloud.tscn",
	&"explosion": "res://scenes/fx/explosion.tscn",
	&"flash_burst": "res://scenes/fx/flash_burst.tscn",
	&"concussion_puff": "res://scenes/fx/concussion_puff.tscn",
	&"rain_splash": "res://scenes/fx/rain_splash.tscn",
	&"tyre_smoke": "res://scenes/fx/tyre_smoke.tscn",
}

## The effects that run until switched off: made with attach(), not spawn(). Every other effect is a burst.
const CONTINUOUS: Array[StringName] = [&"tyre_smoke", &"rain_splash"]

## The bursts that age on the game clock when the spawner has one.
const CLOCKED: Array[StringName] = [&"smoke_cloud"]

## On the Low preset every emitter has this share of the particles its scene was made with (never fewer than one),
## and no effect carries a light.
const LOW_AMOUNT_SCALE := 0.4
## A suppressed shot shows this share of the flash's particles (never fewer than one), and no light.
const SUPPRESSED_FLASH_SHARE := 0.25

## What a bullet throws off each material it hits: a key of Ballistics.MATERIAL_LOSS -> a key of SCENES.
const IMPACT_FX := {
	&"car_door": &"impact_sparks",
	Ballistics.FLESH: NO_FX,
}
## What it throws off any material with no entry above: concrete, thin walls, glass, anything untagged.
const DEFAULT_IMPACT_FX := &"impact_dust"
## In IMPACT_FX, a material that throws nothing: a body is not masonry, and gives off no dust.
const NO_FX := &""

## What each kind of throwable leaves when it goes off. A kind with no entry leaves nothing.
const DETONATION_FX := {
	&"frag": &"explosion",
	&"smoke": &"smoke_cloud",
	&"flash": &"flash_burst",
	&"concussion": &"concussion_puff",
}

## An impact is lifted this far off the surface it hit, so its particles are not born inside the wall.
const _IMPACT_LIFT_M := 0.02
## A burst is kept this long after its last particle is due to die, to cover the emitter's fixed time step.
const _FREE_MARGIN_S := 0.1
## How often the pace of the clocked effects is set against the game clock, in seconds.
const _PACE_INTERVAL_S := 0.1
## A clocked effect never runs faster than this many times its own pace, however the game clock jumps.
const _MOST_PACE := 8.0

## Where the quality preset is read from, each time an effect is made. With none, effects are made for High.
var settings: Settings
## Game time. With one, the CLOCKED bursts age by it: they stand still while it does, and are removed when
## their time is up on it. With none they run on engine time like every other effect.
var clock: Clock

# Every scene in SCENES, loaded once and held, so no shot waits on the disk.
var _scenes: Dictionary[StringName, PackedScene] = {}
# The clocked bursts in the world, each { effect: GPUParticles3D, until: float (game time) }.
var _clocked: Array[Dictionary] = []
# Game time and engine time gone by since the pace was last set, and the game time last seen.
var _game_passed := 0.0
var _engine_passed := 0.0
var _clock_was := 0.0


func _init() -> void:
	for kind in SCENES:
		_scenes[kind] = load(SCENES[kind])


func _ready() -> void:
	# It only runs each frame while a clocked effect is out.
	set_process(false)


func _process(delta: float) -> void:
	var now := clock.now()
	_game_passed += now - _clock_was
	_engine_passed += delta
	_clock_was = now
	for i in range(_clocked.size() - 1, -1, -1):
		var effect: Variant = _clocked[i].effect
		if not is_instance_valid(effect):
			_clocked.remove_at(i)
		elif now >= _clocked[i].until:
			effect.queue_free()
			_clocked.remove_at(i)
	if _clocked.is_empty():
		set_process(false)
		return
	if _engine_passed < _PACE_INTERVAL_S:
		return
	# The particles age on engine time; their speed is what keeps them in step with the game clock.
	var pace := clampf(_game_passed / _engine_passed, 0.0, _MOST_PACE)
	_game_passed = 0.0
	_engine_passed = 0.0
	for entry in _clocked:
		for emitter in emitters(entry.effect):
			emitter.speed_scale = pace


## The share of its authored particles an emitter gets on the preset.
static func amount_scale(preset: String) -> float:
	return LOW_AMOUNT_SCALE if preset == "Low" else 1.0


## Every particle emitter in an effect: its root, and any below it.
static func emitters(effect: Node) -> Array[GPUParticles3D]:
	var found: Array[GPUParticles3D] = []
	if effect is GPUParticles3D:
		found.append(effect)
	for emitter in effect.find_children("*", "GPUParticles3D", true, false):
		found.append(emitter)
	return found


## Switches every emitter in an effect on or off. Switching off lets the particles already out finish.
static func set_emitting(effect: Node, on: bool) -> void:
	for emitter in emitters(effect):
		emitter.emitting = on


## Seconds from starting a burst to its last particle dying. An emitter gives out its particles over the first
## (1 - explosiveness) of its lifetime, and each then lives one lifetime.
static func duration(effect: Node) -> float:
	var longest := 0.0
	for emitter in emitters(effect):
		longest = maxf(longest, emitter.lifetime * (2.0 - emitter.explosiveness))
	return longest


## A transform at pos whose -Z points along dir: where a muzzle or a surface normal points. A dir with no length
## gives no rotation.
static func aimed(pos: Vector3, dir: Vector3) -> Transform3D:
	if dir.is_zero_approx():
		return Transform3D(Basis.IDENTITY, pos)
	var forward := dir.normalized()
	var up := Vector3.UP if absf(forward.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	return Transform3D(Basis.looking_at(forward, up), pos)


## One effect of the kind, made for the preset, not yet in the world and not yet emitting. Null, with a warning,
## for a kind that isn't in SCENES. It loads the scene each time, so it is for tools and tests; in the game, go
## through an Fx node's spawn() and attach().
static func make(kind: StringName, preset: String = Settings.DEFAULT_PRESET) -> GPUParticles3D:
	if not SCENES.has(kind):
		push_warning("Fx: unknown effect '%s', so none was made." % kind)
		return null
	return _instance(load(SCENES[kind]), preset)


## Sets off a burst in the world at `at` and returns it. It removes itself when it is over. Null, with a warning,
## for an unknown kind or a continuous one.
func spawn(kind: StringName, at: Transform3D) -> GPUParticles3D:
	var effect := _burst(kind, self)
	if effect != null:
		effect.global_transform = at
	return effect


## Fixes a continuous effect to `parent`, switched off, and returns it. Switch it with Fx.set_emitting(). It goes
## when its parent goes. Null, with a warning, for an unknown kind or a burst.
func attach(kind: StringName, parent: Node3D) -> GPUParticles3D:
	if SCENES.has(kind) and kind not in CONTINUOUS:
		push_warning("Fx: '%s' is a burst; use spawn()." % kind)
		return null
	var effect := _make(kind)
	if effect != null:
		parent.add_child(effect)
	return effect


## A muzzle flash at `muzzle` every time the weapon fires. The flash rides on the muzzle, so it stays on the barrel
## of a gun fired from a moving car; the muzzle's -Z is the way the barrel points. A suppressed weapon shows a
## small flash and throws no light.
func watch_weapon(weapon: Weapon, muzzle: Node3D) -> void:
	# Held weakly: a weapon that held itself through its own signal would never be freed.
	weapon.fired.connect(_on_weapon_fired.bind(muzzle, weakref(weapon)))


## Sparks or dust wherever a bullet traced by `ballistics` lands.
func watch_ballistics(ballistics: Ballistics) -> void:
	ballistics.traced.connect(impacts)


## The effect its kind leaves (DETONATION_FX) where the throwable goes off.
func watch_throwable(throwable: Throwable) -> void:
	throwable.detonated.connect(_on_detonated.bind(throwable.kind))


## One impact for each hit of a Ballistics.trace(): sparks or dust by the material hit (IMPACT_FX), thrown back
## off the surface. A hit on a body throws nothing.
func impacts(hits: Array[Dictionary]) -> void:
	for hit in hits:
		var kind: StringName = IMPACT_FX.get(Ballistics.material_of(hit.collider), DEFAULT_IMPACT_FX)
		if kind == NO_FX:
			continue
		var normal: Vector3 = hit.get("normal", Vector3.ZERO)
		spawn(kind, aimed(hit.point + normal * _IMPACT_LIFT_M, normal))


# An instance of an effect scene with its particle amounts scaled for the preset. On Low it has no lights.
static func _instance(scene: PackedScene, preset: String) -> GPUParticles3D:
	var effect: GPUParticles3D = scene.instantiate()
	_thin(effect, amount_scale(preset))
	if preset == "Low":
		_drop_lights(effect)
	return effect


# Leaves every emitter of an effect with a share of its particles, and never fewer than one.
static func _thin(effect: Node, share: float) -> void:
	if share == 1.0:
		return
	for emitter in emitters(effect):
		emitter.amount = maxi(1, roundi(emitter.amount * share))


static func _drop_lights(effect: Node) -> void:
	for light in effect.find_children("*", "Light3D", true, false):
		light.free()


# make(), from the scenes this node holds and for the preset in its settings.
func _make(kind: StringName) -> GPUParticles3D:
	if not _scenes.has(kind):
		push_warning("Fx: unknown effect '%s', so none was made." % kind)
		return null
	return _instance(_scenes[kind], settings.preset if settings != null else Settings.DEFAULT_PRESET)


# Makes a burst under `parent`, starts it, and books its removal.
func _burst(kind: StringName, parent: Node) -> GPUParticles3D:
	if kind in CONTINUOUS:
		push_warning("Fx: '%s' runs until switched off; use attach()." % kind)
		return null
	var effect := _make(kind)
	if effect == null:
		return null
	parent.add_child(effect)
	set_emitting(effect, true)
	if clock != null and kind in CLOCKED:
		if _clocked.is_empty():
			_clock_was = clock.now()
			_game_passed = 0.0
			_engine_passed = 0.0
			set_process(true)
		_clocked.append({"effect": effect, "until": clock.now() + duration(effect) + _FREE_MARGIN_S})
	else:
		# The timer stops while the game is paused, as the particles do.
		get_tree().create_timer(duration(effect) + _FREE_MARGIN_S, false).timeout.connect(effect.queue_free)
	return effect


# `muzzle` is untyped because it may have been freed since the weapon was watched.
func _on_weapon_fired(muzzle: Variant, weapon_ref: WeakRef) -> void:
	if not is_instance_valid(muzzle) or not muzzle.is_inside_tree():
		return
	var flash := _burst(&"muzzle_flash", muzzle)
	var weapon := weapon_ref.get_ref() as Weapon
	if flash != null and weapon != null and weapon.is_suppressed():
		_thin(flash, SUPPRESSED_FLASH_SHARE)
		_drop_lights(flash)


func _on_detonated(pos: Vector3, kind: StringName) -> void:
	if DETONATION_FX.has(kind):
		spawn(DETONATION_FX[kind], Transform3D(Basis.IDENTITY, pos))
