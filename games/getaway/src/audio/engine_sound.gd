class_name EngineSound
extends Node3D
## The sound of one car: its engine and its tyres. Audio.attach_car() fixes one to a car, and it then follows that
## car by itself, every drawn frame: the engine note rises with the revs and swells with the throttle, and the
## tyres are heard while they slide. A stalled car's engine is silent.
##
## The car has no gearbox, so the revs are made up from its speed: five gears spread over its top speed, each
## one climbing to the redline and dropping back as the next takes over (revs_for).
##
## The engine is two loops crossfaded: Idle, ticking over, and Rev, on the power. Both are sped up as the revs
## rise. The scene (scenes/audio/engine.tscn) sets how far each carries.
##
## A slide is two loops as well: Tyres, the screech of rubber on asphalt, and Scrub, the hiss and spray of tyres
## on a wet road. Both always play in a slide. On a dry road the screech leads; on a wet one (Car.surface_wet)
## the scrub leads and the screech is a faint edge under it. A slide is friction noise, not a note, so its
## pitch barely moves: only the level tells how hard the slide is.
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
## How fast the heard slide follows the real one, in m/s a second, so the tyres do not click on and off.
const SLIDE_RATE := 40.0
## Share of full level the tyres have at the first slip, and at full slide. Between the two the level rises as
## the square of the slide, so a gentle slip is close to silent and only a hard slide is loud.
const SLIP_START_LEVEL := 0.02
const SLIDE_FULL_LEVEL := 0.7
## How fast both tyre loops are played at the first slip and at full slide.
const SLIDE_PITCH_FROM := 0.96
const SLIDE_PITCH_TO := 1.04
## Share of the leading loop's level the other one has: the scrub on a dry road, the screech on a wet one.
const DRY_SCRUB_SHARE := 0.3
const WET_SCREECH_SHARE := 0.25

const _SILENT_DB := -80.0

## False for a car with its engine off: one nobody is driving. Audio.attach_car() leaves it on.
var running := true
## Where the engine is in its rev range: 0.0 ticking over, 1.0 at the redline.
var revs := 0.0

var _load := 0.0
var _slide := 0.0
var _stalled := false
# How many times the tyre loops have been started. Each start is at another place in them.
var _slides_heard := 0

@onready var _idle: AudioStreamPlayer3D = $Idle
@onready var _rev: AudioStreamPlayer3D = $Rev
@onready var _tyres: AudioStreamPlayer3D = $Tyres
@onready var _scrub: AudioStreamPlayer3D = $Scrub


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
	# Nothing is louder than a full slide, so the heard slide stops there and falls at once when the real one ends.
	_slide = move_toward(_slide, minf(car.tyre_slide_speed(), SLIDE_FULL_MS), SLIDE_RATE * delta)
	set_slide(_slide, car.surface_wet)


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


## Sets the sound of the tyres from how fast they are sliding across the road, in m/s, and whether the road is wet.
func set_slide(speed_ms: float, wet: bool = false) -> void:
	var amount := clampf(inverse_lerp(SLIDE_FROM_MS, SLIDE_FULL_MS, speed_ms), 0.0, 1.0)
	if amount <= 0.0:
		_tyres.stop()
		_scrub.stop()
		return
	var level := lerpf(SLIP_START_LEVEL, SLIDE_FULL_LEVEL, amount * amount)
	var pitch := lerpf(SLIDE_PITCH_FROM, SLIDE_PITCH_TO, amount)
	_tyres.volume_db = _db(level * (WET_SCREECH_SHARE if wet else 1.0))
	_tyres.pitch_scale = pitch
	_scrub.volume_db = _db(level * (1.0 if wet else DRY_SCRUB_SHARE))
	_scrub.pitch_scale = pitch
	if not _tyres.playing:
		_slides_heard += 1
		_start(_tyres)
		_start(_scrub)


# Starts a tyre loop somewhere new in it, so that two slides do not begin with the same second of sound.
func _start(loop: AudioStreamPlayer3D) -> void:
	loop.play(fposmod(_slides_heard * 0.618, 1.0) * loop.stream.get_length())


static func _db(level: float) -> float:
	return maxf(linear_to_db(level), _SILENT_DB)
