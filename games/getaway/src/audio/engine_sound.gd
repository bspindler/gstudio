class_name EngineSound
extends Node3D
## The sound of one car: its engine and its tyres. Audio.attach_car() fixes one to a car, and it then follows that
## car by itself, every drawn frame: the engine note rises with the revs and swells with the throttle, and the
## tyres squeal while they slide. A stalled car's engine is silent.
##
## The car has no gearbox, so the revs are made up from its speed: five gears spread over its top speed, each
## one climbing to the redline and dropping back as the next takes over (revs_for).
##
## The engine is two loops crossfaded: Idle, ticking over, and Rev, on the power. Both are sped up as the revs
## rise. The scene (scenes/audio/engine.tscn) sets how far each carries.
##
## Sound runs on engine time, not the game Clock: it is for the ear only and decides nothing.

## Where each gear runs out, as a share of the car's top speed.
const GEAR_TOPS: Array[float] = [0.16, 0.3, 0.48, 0.72, 1.0]
## How far up the rev range full throttle takes an engine that is not turning the wheels: handbrake on.
const FREE_REVS := 0.45
## Speed of the Rev loop at idle and at the redline. The loop was made at 100 firings a second.
const IDLE_PITCH := 0.6
const REDLINE_PITCH := 1.75
## Speed of the Idle loop at idle, and where it would be at the redline (it has faded out well before).
const IDLE_LOOP_PITCH := 1.0
const IDLE_LOOP_TOP_PITCH := 2.2
## The Idle loop fades out, and the Rev loop in, between these revs.
const CROSSFADE_FROM := 0.03
const CROSSFADE_TO := 0.38
## Share of its full level the Rev loop has with the throttle shut.
const COASTING_LEVEL := 0.45
## How fast the revs can rise and fall, in rev ranges a second, and the throttle's swell, in full swings a second.
const REVS_RISE := 2.5
const REVS_FALL := 1.4
const LOAD_RATE := 6.0
## The tyres are heard from this much slide, in m/s, and are at their loudest from this much.
const SLIDE_FROM_MS := 2.5
const SLIDE_FULL_MS := 9.0
## How fast the heard slide follows the real one, in m/s a second, so the squeal does not click on and off.
const SLIDE_RATE := 40.0
## Share of its full level the squeal starts at, and its speed at the start and at full slide.
const SQUEAL_START_LEVEL := 0.2
const SQUEAL_PITCH_FROM := 0.9
const SQUEAL_PITCH_TO := 1.12

const _SILENT_DB := -80.0

## False for a car with its engine off: one nobody is driving. Audio.attach_car() leaves it on.
var running := true
## Where the engine is in its rev range: 0.0 ticking over, 1.0 at the redline.
var revs := 0.0

var _load := 0.0
var _slide := 0.0
var _stalled := false

@onready var _idle: AudioStreamPlayer3D = $Idle
@onready var _rev: AudioStreamPlayer3D = $Rev
@onready var _tyres: AudioStreamPlayer3D = $Tyres


## The revs of an engine, 0..1, from how fast its car is going as a share of its top speed (negative in reverse)
## and the throttle, -1..1.
static func revs_for(speed_share: float, throttle: float) -> float:
	var share := clampf(absf(speed_share), 0.0, 1.0)
	var geared := 1.0
	for top in GEAR_TOPS:
		if share <= top:
			geared = share / top
			break
	return clampf(maxf(geared, absf(throttle) * FREE_REVS), 0.0, 1.0)


## How fast the Rev loop is played at the given revs.
static func pitch_for(at_revs: float) -> float:
	return lerpf(IDLE_PITCH, REDLINE_PITCH, clampf(at_revs, 0.0, 1.0))


func _process(delta: float) -> void:
	follow(delta)


## Moves the sound `delta` seconds toward what the car it is fixed to is doing now. It runs every drawn frame.
func follow(delta: float) -> void:
	var car := get_parent() as Car
	if car == null or car.spec == null:
		return
	_stalled = car.damage != null and car.damage.stalled()
	var top_speed := maxf(car.spec.top_speed_kmh / 3.6, 1.0)
	var forward_speed := car.linear_velocity.dot(-car.global_basis.z)
	var wanted := revs_for(forward_speed / top_speed, car.throttle())
	var rate := REVS_RISE if wanted > revs else REVS_FALL
	_load = move_toward(_load, absf(car.throttle()), LOAD_RATE * delta)
	set_revs(move_toward(revs, wanted, rate * delta), _load)
	_slide = move_toward(_slide, car.tyre_slide_speed(), SLIDE_RATE * delta)
	set_slide(_slide)


## Sets the engine note: `at_revs` is 0..1 up the rev range, `engine_load` is how hard it is working, 0..1.
func set_revs(at_revs: float, engine_load: float = 0.0) -> void:
	revs = clampf(at_revs, 0.0, 1.0)
	if not running or _stalled:
		_idle.stop()
		_rev.stop()
		return
	var on_power := smoothstep(CROSSFADE_FROM, CROSSFADE_TO, revs)
	_idle.pitch_scale = lerpf(IDLE_LOOP_PITCH, IDLE_LOOP_TOP_PITCH, revs)
	_idle.volume_db = _db(1.0 - on_power)
	_rev.pitch_scale = pitch_for(revs)
	_rev.volume_db = _db(on_power * lerpf(COASTING_LEVEL, 1.0, clampf(engine_load, 0.0, 1.0)))
	if not _idle.playing:
		_idle.play()
	if not _rev.playing:
		_rev.play()


## Sets the tyres' squeal from how fast they are sliding across the road, in m/s.
func set_slide(speed_ms: float) -> void:
	var amount := clampf(inverse_lerp(SLIDE_FROM_MS, SLIDE_FULL_MS, speed_ms), 0.0, 1.0)
	if amount <= 0.0:
		_tyres.stop()
		return
	_tyres.volume_db = _db(lerpf(SQUEAL_START_LEVEL, 1.0, amount))
	_tyres.pitch_scale = lerpf(SQUEAL_PITCH_FROM, SQUEAL_PITCH_TO, amount)
	if not _tyres.playing:
		_tyres.play()


static func _db(level: float) -> float:
	return maxf(linear_to_db(level), _SILENT_DB)
