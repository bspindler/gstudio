class_name Audio
extends Node3D
## Puts sound in the world: gunfire, explosions, engines and tyres, sirens, rain, the police radio, guards' grunts.
## Add one to the world scene, at the origin. A one-off sound it plays becomes its child and removes itself when
## it is over, so a sound outlives whatever set it off (a throwable frees itself the moment it detonates).
##
## Gameplay code is hooked up by signal and does not know about sound:
##
##     audio.watch_weapon(weapon, muzzle_node)   # the gun's shot, or the suppressed shot, at the muzzle
##     audio.watch_throwable(throwable)          # the bang where it goes off
##     audio.watch_car(car)                      # a thud of metal at each crash, harder for a harder hit
##     audio.watch_dispatcher(dispatcher)        # sirens while the police respond, and a radio call at each change
##
## Sounds that ride on something are fixed to it once, and go when it goes:
##
##     var engine := audio.attach_car(car)       # engine and tyres; follows the car by itself (EngineSound)
##     engine.running = false                    # a parked car nobody is driving
##     audio.attach_siren(police_car)            # wails whenever `sirens_on` is true
##
## The rest is called for:
##
##     audio.set_rain(true)                      # the rain loop; it drops back under a roof by itself
##     audio.bark(guard.global_position)         # a wordless grunt
##     audio.play(&"explosion", pos)             # any one-off sound in SOUNDS
##
## Recorded sounds are fetched, not committed (tools/fetch_assets.sh, pinned in assets.lock.json, all CC0). The
## game runs without them: a sound that is not there is simply not played. The engine, tyre, siren and radio
## sounds are made in this repo by tools/gen_audio.gd and are always there.
##
## Sound runs on engine time, not the game Clock: it is for the ear only and decides nothing.

## The scene each kind of sound is played through. It sets the bus and how far the sound carries.
const SCENES := {
	&"shot": "res://scenes/audio/shot.tscn",
	&"explosion": "res://scenes/audio/explosion.tscn",
	&"bark": "res://scenes/audio/bark.tscn",
	&"siren": "res://scenes/audio/siren.tscn",
	&"engine": "res://scenes/audio/engine.tscn",
	&"rain": "res://scenes/audio/rain.tscn",
	&"radio": "res://scenes/audio/radio.tscn",
	&"crash": "res://scenes/audio/crash.tscn",
}

## The crash thud: not a file, so not in SOUNDS. stream() makes it in code.
const CRASH_SOUND := &"crash"
## The speed change in one hit, in m/s, at which a crash is at its loudest and deepest. The faintest is a hit of
## Car.CRASH_MIN_SPEED_CHANGE.
const CRASH_HEAVY_SPEED_CHANGE := 12.0
const CRASH_FAINT_DB := -22.0
const CRASH_FULL_DB := 2.0
const CRASH_FAINT_PITCH := 1.25
const CRASH_FULL_PITCH := 0.8
const _CRASH_HZ := 22050
const _CRASH_SECONDS := 0.4
## The rattle of loose metal: partials that are not in tune with one another, in Hz.
const _CRASH_RATTLE_HZ: Array[float] = [431.0, 787.0, 1293.0, 2137.0]

## Every sound that is a file. A fetched one names its `asset` (an id in assets.lock.json) and, for an asset that
## is a zip, the `file` inside it; one made in this repo names its `path`. One-off sounds also have:
##   scene  the key of SCENES it is played through
##   pitch  how fast it is played (1.0 when left out)
##   db     decibels added to the scene's level (0.0 when left out)
##   from   seconds of lead-in skipped, for a recording that starts with silence (0.0 when left out)
## A gun's sound is "shot_" + its WeaponSpec id.
const SOUNDS := {
	&"shot_p9_service": {"asset": "sfx_bangs", "file": "shot_01.ogg", "scene": &"shot"},
	&"shot_vx_smg": {"asset": "sfx_bangs", "file": "shot_03.ogg", "scene": &"shot", "db": 4.0},
	&"shot_kr_rifle": {"asset": "sfx_bangs", "file": "shot_02.ogg", "scene": &"shot", "pitch": 0.88, "from": 0.02},
	&"shot_breacher12": {"asset": "sfx_bangs", "file": "cannon_04.ogg", "scene": &"shot"},
	&"shot_harbor_marksman": {"asset": "sfx_bangs", "file": "bang_10.ogg", "scene": &"shot"},
	&"shot_suppressed": {"asset": "sfx_suppressed_shot", "file": "", "scene": &"shot"},
	&"explosion": {"asset": "sfx_bangs", "file": "cannon_02.ogg", "scene": &"explosion", "pitch": 0.8},
	&"flash_bang": {"asset": "sfx_bangs", "file": "bang_01.ogg", "scene": &"explosion", "pitch": 1.25, "db": -3.0},
	&"concussion": {"asset": "sfx_bangs", "file": "bang_09.ogg", "scene": &"explosion", "pitch": 0.6},
	&"grunt_1": {"asset": "sfx_guard_grunts", "file": "yelling sounds/3grunt1.wav", "scene": &"bark", "db": 6.0, "from": 0.5},
	&"grunt_2": {"asset": "sfx_guard_grunts", "file": "yelling sounds/3grunt2.wav", "scene": &"bark", "db": 6.0, "from": 0.37},
	&"grunt_3": {"asset": "sfx_guard_grunts", "file": "yelling sounds/3grunt3.wav", "scene": &"bark", "db": 6.0},
	&"grunt_4": {"asset": "sfx_guard_grunts", "file": "yelling sounds/3grunt4.wav", "scene": &"bark", "db": 6.0, "from": 0.24},
	&"grunt_5": {"asset": "sfx_guard_grunts", "file": "yelling sounds/3grunt5.wav", "scene": &"bark", "db": 6.0, "from": 0.12},
	&"grunt_6": {"asset": "sfx_guard_grunts", "file": "yelling sounds/3grunt6.wav", "scene": &"bark", "db": 6.0, "from": 0.4},
	&"alarm_bell": {"path": "res://assets/audio/alarm_bell.wav", "scene": &"explosion", "db": -10.0},
	&"phone_ring": {"path": "res://assets/audio/phone_ring.wav"},
	&"rain": {"asset": "sfx_rain_loop", "file": ""},
	&"radio_pursuit": {"path": "res://assets/audio/radio_pursuit.wav"},
	&"radio_search": {"path": "res://assets/audio/radio_search.wav"},
	&"radio_escalated": {"path": "res://assets/audio/radio_escalated.wav"},
	&"radio_gave_up": {"path": "res://assets/audio/radio_gave_up.wav"},
}

## The shot of a gun that has no sound of its own.
const DEFAULT_SHOT := &"shot_p9_service"
## The shot of any gun with this attachment fitted.
const SUPPRESSOR_ID := &"suppressor"
const SUPPRESSED_SHOT := &"shot_suppressed"
## A shot carries as far as the scene says for a gun this loud (WeaponSpec.noise_m, here the service pistol's),
## and in proportion for a louder or a quieter one. A suppressor cuts noise_m, so it cuts how far the shot is heard.
const REFERENCE_NOISE_M := 60.0

## What each kind of throwable sounds like when it goes off. A kind with no entry makes no bang (smoke only hisses).
const DETONATION_SOUNDS := {
	&"frag": &"explosion",
	&"flash": &"flash_bang",
	&"concussion": &"concussion",
}

## What a guard may bark: grunts, no words. bark() picks one.
const BARKS: Array[StringName] = [&"grunt_1", &"grunt_2", &"grunt_3", &"grunt_4", &"grunt_5", &"grunt_6"]

## The radio call for each Dispatcher state, and for a rise in the response level. Beeps and static, no voice.
const RADIO_CALLS := {
	&"pursuit": &"radio_pursuit",
	&"search": &"radio_search",
	&"gave_up": &"radio_gave_up",
	&"escalated": &"radio_escalated",
}
## The Dispatcher states in which sirens wail.
const SIREN_STATES: Array[StringName] = [&"pursuit", &"search"]

## The most one-off sounds heard at once on each quality preset. One more makes the oldest stop.
const VOICE_LIMITS := {"High": 32, "Low": 12}

## Each one-off sound is played a little faster or slower than the last, by up to this share, so that automatic
## fire is not one sample repeated exactly.
const PITCH_JITTER := 0.04
## Sirens differ in pitch by up to this share, so that two cars do not wail as one.
const SIREN_DETUNE := 0.03
## How far down the rain drops with a roof overhead, how fast it fades there, and how far up a roof is looked for.
const RAIN_SHELTERED_DB := -12.0
const RAIN_FADE_DB_PER_S := 30.0
const RAIN_ROOF_REACH_M := 60.0

## A one-off sound is kept this long after its stream ends, to cover the mixer's buffer.
const _FREE_MARGIN_S := 0.1
const _SEED := 2406

## Where the quality preset is read from, each time a sound is played. With none, sound is made for High.
var settings: Settings
## Every sound asked for so far, by its name in SOUNDS: the stream, or null for one that was not found. stream()
## fills it in on first use. Put a stream in first to play something else under that name.
var streams: Dictionary[StringName, AudioStream] = {}
## True while every attached siren wails. watch_dispatcher() switches it with the police response.
var sirens_on := false:
	set(value):
		sirens_on = value
		for siren in _sirens:
			_switch_siren(siren)
## True while the camera has a roof over it: the rain is then played RAIN_SHELTERED_DB lower.
var rain_sheltered := false

# Every scene in SCENES, loaded once and held, so no shot waits on the disk.
var _scenes: Dictionary[StringName, PackedScene] = {}
# The one-off sounds now playing, oldest first.
var _voices: Array[AudioStreamPlayer3D] = []
var _sirens: Array[AudioStreamPlayer3D] = []
var _rain: AudioStreamPlayer
var _radio: AudioStreamPlayer
var _phone: AudioStreamPlayer
# The rain's level under an open sky: what its scene was made with.
var _rain_open_db := 0.0
var _rng := Rng.new(_SEED)
# The cars whose crashes are heard already, by instance id.
var _heard_cars := {}


func _init() -> void:
	for kind in SCENES:
		_scenes[kind] = load(SCENES[kind])
	_rain = _scenes[&"rain"].instantiate()
	_rain_open_db = _rain.volume_db
	add_child(_rain)
	_radio = _scenes[&"radio"].instantiate()
	add_child(_radio)


## The most one-off sounds heard at once on the preset.
static func voice_limit(preset: String) -> int:
	return VOICE_LIMITS.get(preset, VOICE_LIMITS[Settings.DEFAULT_PRESET])


## True when the weapon has a suppressor fitted.
static func is_suppressed(weapon: Weapon) -> bool:
	for attachment in weapon.attachments:
		if attachment != null and attachment.id == SUPPRESSOR_ID:
			return true
	return false


## The key of SOUNDS a shot from the weapon plays, as it is fitted now.
static func shot_sound(weapon: Weapon) -> StringName:
	if is_suppressed(weapon):
		return SUPPRESSED_SHOT
	var own := StringName("shot_%s" % weapon.spec.id)
	return own if SOUNDS.has(own) else DEFAULT_SHOT


## The stream of a sound in SOUNDS. Null for a fetched sound that is not in the cache (AssetLib warns once for
## its asset) and for a name that is not in SOUNDS.
func stream(sound: StringName) -> AudioStream:
	if streams.has(sound):
		return streams[sound]
	var found: AudioStream = null
	var entry: Dictionary = SOUNDS.get(sound, {})
	if sound == CRASH_SOUND:
		found = _crash_sound()
	elif entry.has("asset"):
		found = AssetLib.audio(entry["asset"], entry.get("file", ""))
	elif entry.has("path") and ResourceLoader.exists(entry["path"], "AudioStream"):
		found = load(entry["path"]) as AudioStream
	streams[sound] = found
	return found


## Plays a one-off sound in the world at `at` and returns it. It removes itself when it is over. Null, and
## nothing is heard, when the sound's file is not there; null with a warning for a name that is not a one-off
## sound in SOUNDS.
func play(sound: StringName, at: Vector3) -> AudioStreamPlayer3D:
	var entry: Dictionary = SOUNDS.get(sound, {})
	if not _scenes.has(entry.get("scene", &"")):
		push_warning("Audio: '%s' is not a one-off sound, so nothing was played." % sound)
		return null
	var found := stream(sound)
	if found == null or not is_inside_tree():
		return null
	return _voice(found, entry["scene"], at, entry.get("db", 0.0), entry.get("pitch", 1.0), entry.get("from", 0.0))


# One one-off voice in the world, under the preset's limit, which removes itself when it is over.
func _voice(found: AudioStream, scene: StringName, at: Vector3, db: float, pitch: float, from := 0.0) -> AudioStreamPlayer3D:
	var voice: AudioStreamPlayer3D = _scenes[scene].instantiate()
	voice.stream = found
	voice.volume_db += db
	voice.pitch_scale = pitch * (1.0 + (_rng.randf() * 2.0 - 1.0) * PITCH_JITTER)
	_make_room()
	add_child(voice)
	voice.global_position = at
	# Placed after joining the tree: without this it would be blended in from where it joined.
	voice.reset_physics_interpolation()
	voice.play(from)
	_voices.append(voice)
	voice.tree_exiting.connect(_voices.erase.bind(voice))
	# The timer stops while the game is paused, as the sound does.
	var lasts := maxf(found.get_length() - from, 0.0) / voice.pitch_scale + _FREE_MARGIN_S
	get_tree().create_timer(lasts, false).timeout.connect(voice.queue_free)
	return voice


## The one-off sounds playing now, oldest first.
func voices() -> Array[AudioStreamPlayer3D]:
	return _voices.duplicate()


## The weapon's shot at `muzzle` every time it fires: the suppressed shot if a suppressor is fitted at that
## moment, the gun's own otherwise. Watching a weapon does not keep it alive.
func watch_weapon(weapon: Weapon, muzzle: Node3D) -> void:
	weapon.fired.connect(_on_weapon_fired.bind(weakref(weapon), muzzle))


## The bang its kind makes (DETONATION_SOUNDS) where the throwable goes off.
func watch_throwable(throwable: Throwable) -> void:
	throwable.detonated.connect(_on_detonated.bind(throwable.kind))


## A thud at the hit point each time the car crashes, louder and deeper the more the hit changed its speed.
## Watching a car a second time changes nothing.
func watch_car(car: Car) -> void:
	if _heard_cars.has(car.get_instance_id()):
		return
	_heard_cars[car.get_instance_id()] = true
	car.crashed.connect(_on_car_crashed.bind(car))


## Sirens while the dispatcher's response is a pursuit or a search, and a radio call each time its state changes
## or its level rises.
func watch_dispatcher(dispatcher: Dispatcher) -> void:
	dispatcher.state_changed.connect(_on_dispatch_state)
	dispatcher.escalated.connect(_on_escalated)
	sirens_on = dispatcher.state() in SIREN_STATES


## Fixes an engine and tyre sound to the car and returns it. It follows the car by itself and goes when the car
## goes. Set its `running` to false while nobody is driving the car.
func attach_car(car: Car) -> EngineSound:
	var engine: EngineSound = _scenes[&"engine"].instantiate()
	car.add_child(engine)
	return engine


## Fixes a siren to `parent` (a police car) and returns it. It wails while `sirens_on` is true, and goes when
## its parent goes.
func attach_siren(parent: Node3D) -> AudioStreamPlayer3D:
	var siren: AudioStreamPlayer3D = _scenes[&"siren"].instantiate()
	siren.pitch_scale = 1.0 + (_rng.randf() * 2.0 - 1.0) * SIREN_DETUNE
	parent.add_child(siren)
	_sirens.append(siren)
	siren.tree_exiting.connect(_sirens.erase.bind(siren))
	_switch_siren(siren)
	return siren


## A guard's wordless grunt at `at`: one of BARKS. Null when the grunts are not fetched.
func bark(at: Vector3) -> AudioStreamPlayer3D:
	return play(_rng.pick(BARKS), at)


## Starts or stops the rain loop. It is not placed in the world: it is all around. Silent when the loop is not
## fetched.
func set_rain(on: bool) -> void:
	if not on:
		_rain.stop()
		return
	var loop := stream(&"rain")
	if loop == null or not is_inside_tree() or _rain.playing:
		return
	_rain.stream = _looping(loop)
	_rain.play()


## One call on the police radio: a key of RADIO_CALLS. It is not placed in the world. A call cuts off the one
## before it.
func radio(event: StringName) -> void:
	var call := stream(RADIO_CALLS.get(event, &""))
	if call == null or not is_inside_tree():
		return
	_radio.stream = call
	_radio.play()


## The phone in the player's pocket rings once.
func ring_phone() -> void:
	var tone := stream(&"phone_ring")
	if tone == null or not is_inside_tree():
		return
	if _phone == null:
		_phone = _scenes[&"radio"].instantiate()
		add_child(_phone)
		_phone.stream = tone
	_phone.play()


## The player the rain loop is played through.
func rain_player() -> AudioStreamPlayer:
	return _rain


## The player radio calls are played through.
func radio_player() -> AudioStreamPlayer:
	return _radio


func _physics_process(_delta: float) -> void:
	if not _rain.playing:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		rain_sheltered = false
		return
	var from := camera.global_position
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * RAIN_ROOF_REACH_M, 1 << (Harbor.LAYER_WORLD - 1))
	rain_sheltered = not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _process(delta: float) -> void:
	var wanted := _rain_open_db + (RAIN_SHELTERED_DB if rain_sheltered else 0.0)
	_rain.volume_db = move_toward(_rain.volume_db, wanted, RAIN_FADE_DB_PER_S * delta)


# Stops the oldest one-off sounds until there is room for one more under the preset's limit.
func _make_room() -> void:
	var limit := voice_limit(settings.preset if settings != null else Settings.DEFAULT_PRESET)
	while _voices.size() >= limit:
		var oldest: AudioStreamPlayer3D = _voices.pop_front()
		oldest.stop()
		oldest.queue_free()


func _switch_siren(siren: AudioStreamPlayer3D) -> void:
	if not siren.is_inside_tree():
		return
	if sirens_on and not siren.playing:
		# Each starts somewhere else in the sweep.
		siren.play(_rng.randf() * siren.stream.get_length())
	elif not sirens_on:
		siren.stop()


# The stream, set to repeat for ever. A fetched loop is a plain file, and Godot imports those to play once.
static func _looping(found: AudioStream) -> AudioStream:
	if found is AudioStreamWAV:
		var wav: AudioStreamWAV = found
		if wav.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = roundi(wav.get_length() * wav.mix_rate)
	elif found is AudioStreamOggVorbis or found is AudioStreamMP3:
		found.set(&"loop", true)
	return found


# `muzzle` is untyped because it may have been freed since the weapon was watched.
func _on_weapon_fired(weapon_ref: WeakRef, muzzle: Variant) -> void:
	var weapon: Weapon = weapon_ref.get_ref()
	if weapon == null or not is_instance_valid(muzzle) or not muzzle.is_inside_tree():
		return
	var voice := play(shot_sound(weapon), muzzle.global_position)
	if voice == null:
		return
	var reach := clampf(float(weapon.effective().noise_m) / REFERENCE_NOISE_M, 0.2, 3.0)
	voice.unit_size *= reach
	voice.max_distance *= reach


func _on_car_crashed(impulse: float, _other: Node, car: Car) -> void:
	var found := stream(CRASH_SOUND)
	if found == null or not is_inside_tree() or not car.is_inside_tree():
		return
	var speed_change := impulse / car.spec.mass
	var hard := clampf(inverse_lerp(Car.CRASH_MIN_SPEED_CHANGE, CRASH_HEAVY_SPEED_CHANGE, speed_change), 0.0, 1.0)
	_voice(
		found, CRASH_SOUND, _hit_point(car),
		lerpf(CRASH_FAINT_DB, CRASH_FULL_DB, hard), lerpf(CRASH_FAINT_PITCH, CRASH_FULL_PITCH, hard)
	)


# Where on the car's sides the last crash came from, half way up. The middle of the car when that is not known
# or the hit came from straight above or below.
static func _hit_point(car: Car) -> Vector3:
	var way := Vector3(car.last_crash_from.x, 0.0, car.last_crash_from.z)
	var middle := Vector3(0.0, car.spec.height * 0.5, 0.0)
	if way.is_zero_approx():
		return car.to_global(middle)
	way = way.normalized()
	var reach := minf(
		car.spec.width * 0.5 / maxf(absf(way.x), 0.001), car.spec.length * 0.5 / maxf(absf(way.z), 0.001)
	)
	return car.to_global(middle + way * reach)


# A short low thump with a rattle of metal over it, made here, so no sound file is needed.
static func _crash_sound() -> AudioStreamWAV:
	var count := int(_CRASH_HZ * _CRASH_SECONDS)
	var data := PackedByteArray()
	data.resize(count * 2)
	var noise := Rng.new(_SEED)
	var phase := 0.0
	for i in count:
		var t := float(i) / _CRASH_HZ
		# The thump drops from 110 Hz toward 45 Hz as it dies away.
		phase += TAU * (45.0 + 65.0 * exp(-t * 20.0)) / _CRASH_HZ
		var thump := sin(phase) * exp(-t * 12.0)
		var ring := 0.0
		for hz in _CRASH_RATTLE_HZ:
			ring += sin(TAU * hz * t)
		# Shaken about 35 times a second, which makes it a rattle and not a chime.
		var shake := 0.55 + 0.45 * sin(TAU * 35.0 * t)
		var rattle := (ring / _CRASH_RATTLE_HZ.size() + (noise.randf() * 2.0 - 1.0) * 0.6) * shake * exp(-t * 14.0)
		# Faded in over 2 ms and out over the last 20 ms, so that it does not click.
		var edges := minf(minf(t / 0.002, (_CRASH_SECONDS - t) / 0.02), 1.0)
		data.encode_s16(i * 2, int(clampf(thump * 0.75 + rattle * 0.45, -1.0, 1.0) * edges * 26000.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = _CRASH_HZ
	made.stereo = false
	made.data = data
	return made


func _on_detonated(pos: Vector3, kind: StringName) -> void:
	if DETONATION_SOUNDS.has(kind):
		play(DETONATION_SOUNDS[kind], pos)


func _on_dispatch_state(state: StringName) -> void:
	sirens_on = state in SIREN_STATES
	radio(state)


func _on_escalated(_level: int) -> void:
	radio(&"escalated")
