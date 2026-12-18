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
## Particles run on engine time, not the game Clock: they are for the eye only and decide nothing.

## Every effect, and the scene it is made from. Each scene's root is a GPUParticles3D; some have more emitters and
## a light below it. Effects that are thrown off something (the flash, the two impacts) throw along their -Z.
const SCENES := {
	&"muzzle_flash": "res://scenes/fx/muzzle_flash.tscn",
	&"impact_sparks": "res://scenes/fx/impact_sparks.tscn",
	&"impact_dust": "res://scenes/fx/impact_dust.tscn",
	&"smoke_cloud": "res://scenes/fx/smoke_cloud.tscn",
	&"explosion": "res://scenes/fx/explosion.tscn",
	&"rain_splash": "res://scenes/fx/rain_splash.tscn",
	&"tyre_smoke": "res://scenes/fx/tyre_smoke.tscn",
}

## The effects that run until switched off: made with attach(), not spawn(). Every other effect is a burst.
const CONTINUOUS: Array[StringName] = [&"tyre_smoke", &"rain_splash"]

## On the Low preset every emitter has this share of the particles its scene was made with (never fewer than one).
const LOW_AMOUNT_SCALE := 0.4

## What a bullet throws off each material it hits: a key of Ballistics.MATERIAL_LOSS -> a key of SCENES.
const IMPACT_FX := {
	&"car_door": &"impact_sparks",
}
## What it throws off any material with no entry above: concrete, thin walls, glass, anything untagged.
const DEFAULT_IMPACT_FX := &"impact_dust"

## What each kind of throwable leaves when it goes off. A kind with no entry leaves nothing.
const DETONATION_FX := {
	&"frag": &"explosion",
	&"smoke": &"smoke_cloud",
}

## An impact is lifted this far off the surface it hit, so its particles are not born inside the wall.
const _IMPACT_LIFT_M := 0.02
## A burst is kept this long after its last particle is due to die, to cover the emitter's fixed time step.
const _FREE_MARGIN_S := 0.1

## Where the quality preset is read from, each time an effect is made. With none, effects are made for High.
var settings: Settings

# Every scene in SCENES, loaded once and held, so no shot waits on the disk.
var _scenes: Dictionary[StringName, PackedScene] = {}


func _init() -> void:
	for kind in SCENES:
		_scenes[kind] = load(SCENES[kind])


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
## of a gun fired from a moving car; the muzzle's -Z is the way the barrel points.
func watch_weapon(weapon: Weapon, muzzle: Node3D) -> void:
	weapon.fired.connect(_on_weapon_fired.bind(muzzle))


## Sparks or dust wherever a bullet traced by `ballistics` lands.
func watch_ballistics(ballistics: Ballistics) -> void:
	ballistics.traced.connect(impacts)


## The effect its kind leaves (DETONATION_FX) where the throwable goes off.
func watch_throwable(throwable: Throwable) -> void:
	throwable.detonated.connect(_on_detonated.bind(throwable.kind))


## One impact for each hit of a Ballistics.trace(): sparks or dust by the material hit (IMPACT_FX), thrown back
## off the surface.
func impacts(hits: Array[Dictionary]) -> void:
	for hit in hits:
		var kind: StringName = IMPACT_FX.get(Ballistics.material_of(hit.collider), DEFAULT_IMPACT_FX)
		var normal: Vector3 = hit.get("normal", Vector3.ZERO)
		spawn(kind, aimed(hit.point + normal * _IMPACT_LIFT_M, normal))


# An instance of an effect scene with its particle amounts scaled for the preset.
static func _instance(scene: PackedScene, preset: String) -> GPUParticles3D:
	var effect: GPUParticles3D = scene.instantiate()
	var share := amount_scale(preset)
	if share != 1.0:
		for emitter in emitters(effect):
			emitter.amount = maxi(1, roundi(emitter.amount * share))
	return effect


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
	# The timer stops while the game is paused, as the particles do.
	get_tree().create_timer(duration(effect) + _FREE_MARGIN_S, false).timeout.connect(effect.queue_free)
	return effect


# `muzzle` is untyped because it may have been freed since the weapon was watched.
func _on_weapon_fired(muzzle: Variant) -> void:
	if is_instance_valid(muzzle) and muzzle.is_inside_tree():
		_burst(&"muzzle_flash", muzzle)


func _on_detonated(pos: Vector3, kind: StringName) -> void:
	if DETONATION_FX.has(kind):
		spawn(DETONATION_FX[kind], Transform3D(Basis.IDENTITY, pos))
