extends GutTest

const WEAPONS := "res://data/weapons/"
const WEAPON_IDS := ["p9_service", "vx_smg", "breacher12", "kr_rifle", "harbor_marksman"]
const SUPPRESSOR := "res://data/attachments/suppressor.tres"
const HARBOR := "harbor"
const HERE := Vector3(3.0, 1.0, -2.0)

var audio: Audio
var world_root: Node3D


func before_each():
	world_root = add_child_autofree(Node3D.new())
	audio = Audio.new()
	world_root.add_child(audio)


func _cache_is_fetched() -> bool:
	return DirAccess.dir_exists_absolute("res://assets_cache/oga")


## A short stand-in for a fetched sound, so a test does not depend on the downloads being there.
func _stand_in(seconds := 0.2) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 8000
	var data := PackedByteArray()
	data.resize(int(seconds * 8000) * 2)
	stream.data = data
	return stream


## Puts a stand-in in place of every fetched sound, and returns them by sound name.
func _stand_in_for_all() -> Dictionary:
	var made := {}
	for sound: StringName in Audio.SOUNDS:
		if Audio.SOUNDS[sound].has("asset"):
			made[sound] = _stand_in()
			audio.streams[sound] = made[sound]
	return made


## Marks every fetched sound as asked for and not found: what a machine without the downloads ends up with.
func _nothing_is_fetched() -> void:
	for sound: StringName in Audio.SOUNDS:
		if Audio.SOUNDS[sound].has("asset"):
			audio.streams[sound] = null


func _weapon(id: String, suppressed := false) -> Weapon:
	var fitted: Array[AttachmentSpec] = []
	if suppressed:
		fitted.append(load(SUPPRESSOR))
	return Weapon.new(load(WEAPONS + id + ".tres"), fitted)


func _muzzle(at := HERE) -> Node3D:
	var muzzle := Node3D.new()
	muzzle.position = at
	world_root.add_child(muzzle)
	return muzzle


func _throwable(kind: String) -> Throwable:
	var throwable: Throwable = load("res://scenes/throwables/%s.tscn" % kind).instantiate()
	throwable.freeze = true
	throwable.position = HERE
	world_root.add_child(throwable)
	throwable.arm(Throwable.Context.new(Clock.ManualClock.new(), null, null, HARBOR))
	return throwable


func _dispatcher() -> Dispatcher:
	var graph := RoadGraph.new()
	graph.add_node(Vector3.ZERO)
	graph.add_node(Vector3(100.0, 0.0, 0.0))
	graph.add_edge(0, 1, "street", 2, 9.0)
	return Dispatcher.new(Clock.ManualClock.new(), Rng.new(7), graph, HeatState.new(), HabitMemory.new(), HARBOR)


func _ignore_warnings() -> void:
	for err in get_errors():
		err.handled = true


# --- buses ---


func test_the_bus_layout_has_the_six_buses():
	for bus in ["Master", "SFX", "Engines", "Ambience", "Radio", "Music"]:
		assert_ne(AudioServer.get_bus_index(bus), -1, "bus %s" % bus)
	for bus in ["SFX", "Engines", "Ambience", "Radio", "Music"]:
		assert_eq(AudioServer.get_bus_send(AudioServer.get_bus_index(bus)), &"Master", "%s feeds Master" % bus)
	assert_true(AudioServer.get_bus_effect(0, 0) is AudioEffectHardLimiter, "Master ends in a limiter, so stacked gunfire does not clip")


func test_every_scene_plays_on_a_bus_that_exists():
	for kind: StringName in Audio.SCENES:
		var scene: Node = autofree(load(Audio.SCENES[kind]).instantiate())
		var players: Array[Node] = scene.find_children("*", "AudioStreamPlayer3D", true, false)
		players.append_array(scene.find_children("*", "AudioStreamPlayer", true, false))
		if scene is AudioStreamPlayer3D or scene is AudioStreamPlayer:
			players.append(scene)
		assert_gt(players.size(), 0, "%s has a player" % kind)
		for player in players:
			assert_ne(player.bus, &"Master", "%s/%s is on a bus of its own" % [kind, player.name])
			assert_ne(AudioServer.get_bus_index(player.bus), -1, "%s/%s: bus %s exists" % [kind, player.name, player.bus])


# --- engines ---


func test_engine_pitch_follows_rpm():
	var engine: EngineSound = add_child_autofree(load(Audio.SCENES[&"engine"]).instantiate())
	var pitches: Array[float] = []
	for revs in [0.0, 0.25, 0.5, 0.75, 1.0]:
		engine.set_revs(revs, 1.0)
		pitches.append(engine.get_node("Rev").pitch_scale)
	for i in range(1, pitches.size()):
		assert_gt(pitches[i], pitches[i - 1], "the rev note is higher at more revs (%s)" % [pitches])
	assert_almost_eq(pitches[0], EngineSound.pitch_for(0.0), 0.001)
	assert_gt(pitches[-1] / pitches[0], 2.0, "redline is more than an octave above idle")

	engine.set_revs(0.0, 0.0)
	var idle_at_idle: float = engine.get_node("Idle").volume_db
	var rev_at_idle: float = engine.get_node("Rev").volume_db
	engine.set_revs(0.9, 1.0)
	assert_lt(engine.get_node("Idle").volume_db, idle_at_idle, "the idle note fades as the revs climb")
	assert_gt(engine.get_node("Rev").volume_db, rev_at_idle, "and the rev note comes up")


func test_engine_is_louder_under_load():
	var engine: EngineSound = add_child_autofree(load(Audio.SCENES[&"engine"]).instantiate())
	engine.set_revs(0.6, 0.0)
	var coasting: float = engine.get_node("Rev").volume_db
	engine.set_revs(0.6, 1.0)
	assert_gt(engine.get_node("Rev").volume_db, coasting)


func test_revs_climb_through_each_gear_and_drop_at_the_change():
	assert_eq(EngineSound.revs_for(0.0, 0.0), 0.0, "standing still off the throttle is idle")
	assert_gt(EngineSound.revs_for(0.0, 1.0), 0.3, "full throttle with the car held still revs the engine")
	var changes := 0
	var last := EngineSound.revs_for(0.0, 0.0)
	for step in range(1, 101):
		var revs := EngineSound.revs_for(step / 100.0, 0.0)
		assert_between(revs, 0.0, 1.0)
		if revs < last - 0.1:
			changes += 1
		last = revs
	assert_eq(changes, EngineSound.GEAR_TOPS.size() - 1, "one drop in revs for each gear change")
	assert_almost_eq(EngineSound.revs_for(1.0, 1.0), 1.0, 0.001, "top speed is the redline in top gear")
	assert_almost_eq(EngineSound.revs_for(-0.1, -1.0), EngineSound.revs_for(0.1, 1.0), 0.001, "reverse sounds like first")


func test_tyres_squeal_only_when_sliding():
	var engine: EngineSound = add_child_autofree(load(Audio.SCENES[&"engine"]).instantiate())
	var tyres: AudioStreamPlayer3D = engine.get_node("Tyres")
	engine.set_slide(0.0)
	assert_false(tyres.playing, "rolling straight is quiet")
	engine.set_slide(EngineSound.SLIDE_FULL_MS)
	assert_true(tyres.playing)
	var full := tyres.volume_db
	engine.set_slide(lerpf(EngineSound.SLIDE_FROM_MS, EngineSound.SLIDE_FULL_MS, 0.3))
	assert_true(tyres.playing)
	assert_lt(tyres.volume_db, full, "a small slide is quieter than a big one")
	engine.set_slide(EngineSound.SLIDE_FROM_MS * 0.5)
	assert_false(tyres.playing)


func test_tyre_pitch_barely_moves_and_a_gentle_slip_is_near_silent():
	var engine: EngineSound = add_child_autofree(load(Audio.SCENES[&"engine"]).instantiate())
	var gentle := lerpf(EngineSound.SLIDE_FROM_MS, EngineSound.SLIDE_FULL_MS, 0.2)
	for wet: bool in [false, true]:
		for layer: String in ["Tyres", "Scrub"]:
			var player: AudioStreamPlayer3D = engine.get_node(layer)
			var on := "%s, %s road" % [layer, "wet" if wet else "dry"]
			# From the first slip to three times a full slide: the note never bends more than 6%.
			for step in 61:
				engine.set_slide(lerpf(EngineSound.SLIDE_FROM_MS, EngineSound.SLIDE_FULL_MS * 3.0, step / 60.0) + 0.01, wet)
				assert_between(player.pitch_scale, 0.94, 1.06, "%s: pitch at step %d" % [on, step])
			engine.set_slide(gentle, wet)
			assert_lt(player.volume_db, -20.0, "%s: a gentle slip is under a tenth of full level" % on)
		engine.set_slide(EngineSound.SLIDE_FULL_MS, wet)
		var loudest: float = maxf(engine.get_node("Tyres").volume_db, engine.get_node("Scrub").volume_db)
		assert_gt(loudest, -6.0, "a hard slide is loud (%s)" % ("wet" if wet else "dry"))
		assert_lte(loudest, 0.0, "and never above the scene's level")


func test_wet_road_slide_is_scrub_over_a_faint_screech():
	var engine: EngineSound = add_child_autofree(load(Audio.SCENES[&"engine"]).instantiate())
	var screech: AudioStreamPlayer3D = engine.get_node("Tyres")
	var scrub: AudioStreamPlayer3D = engine.get_node("Scrub")
	for speed: float in [lerpf(EngineSound.SLIDE_FROM_MS, EngineSound.SLIDE_FULL_MS, 0.4), EngineSound.SLIDE_FULL_MS]:
		engine.set_slide(speed, true)
		assert_true(screech.playing and scrub.playing, "both layers are heard in a slide")
		assert_gt(scrub.volume_db, screech.volume_db + 6.0, "wet: the scrub leads at %.1f m/s" % speed)
		var wet_screech := screech.volume_db
		engine.set_slide(speed, false)
		assert_gt(screech.volume_db, scrub.volume_db + 6.0, "dry: the screech leads at %.1f m/s" % speed)
		assert_gt(screech.volume_db, wet_screech, "the screech is louder on a dry road")
	engine.set_slide(0.0, true)
	assert_false(screech.playing or scrub.playing, "rolling straight is quiet")


func test_engine_and_siren_loops_are_committed_and_loop():
	for path in ["engine_idle", "engine_rev", "tyre_screech", "tyre_scrub", "siren_wail"]:
		var stream := load("res://assets/audio/%s.wav" % path) as AudioStreamWAV
		assert_not_null(stream, path)
		if stream != null:
			assert_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD, "%s loops" % path)
			assert_gt(stream.loop_end, 0, "%s has a loop end" % path)


func test_switched_off_engine_is_silent():
	var engine: EngineSound = add_child_autofree(load(Audio.SCENES[&"engine"]).instantiate())
	engine.set_revs(0.5, 1.0)
	assert_true(engine.get_node("Rev").playing)
	engine.running = false
	engine.set_revs(0.5, 1.0)
	assert_false(engine.get_node("Rev").playing)
	assert_false(engine.get_node("Idle").playing)


# --- gunfire ---


func test_each_weapon_has_its_own_shot_sound():
	var seen := {}
	for id in WEAPON_IDS:
		var sound := Audio.shot_sound(_weapon(id))
		assert_true(Audio.SOUNDS.has(sound), "%s: %s is a sound" % [id, sound])
		var entry: Dictionary = Audio.SOUNDS.get(sound, {})
		seen["%s|%s" % [entry.get("file", ""), entry.get("pitch", 1.0)]] = true
	assert_eq(seen.size(), WEAPON_IDS.size(), "no two guns sound alike")
	var other := WeaponSpec.new()
	other.id = &"test_gun"
	assert_eq(Audio.shot_sound(Weapon.new(other)), Audio.DEFAULT_SHOT, "a gun with no sound of its own gets the default")


func test_shot_plays_at_the_muzzle():
	var made := _stand_in_for_all()
	var weapon := _weapon("p9_service")
	audio.watch_weapon(weapon, _muzzle())
	weapon.fire(Clock.ManualClock.new())
	var voices := audio.voices()
	assert_eq(voices.size(), 1, "one shot, one voice")
	if voices.size() == 1:
		assert_same(voices[0].stream, made[&"shot_p9_service"])
		assert_almost_eq(voices[0].global_position, HERE, Vector3.ONE * 0.001)
		assert_eq(voices[0].bus, &"SFX")
		assert_true(voices[0].playing)


func test_suppressed_shot_uses_suppressed_stream():
	var made := _stand_in_for_all()
	var clock := Clock.ManualClock.new()
	var loud := _weapon("p9_service")
	var quiet := _weapon("p9_service", true)
	assert_eq(Audio.shot_sound(quiet), &"shot_suppressed")
	assert_ne(Audio.shot_sound(loud), &"shot_suppressed")

	audio.watch_weapon(quiet, _muzzle())
	quiet.fire(clock)
	var quiet_voice := audio.voices()[0]
	assert_same(quiet_voice.stream, made[&"shot_suppressed"], "the suppressed gun plays the suppressed shot")

	audio.watch_weapon(loud, _muzzle())
	loud.fire(clock)
	var loud_voice := audio.voices()[1]
	assert_same(loud_voice.stream, made[&"shot_p9_service"])
	assert_lt(quiet_voice.unit_size, loud_voice.unit_size, "and it does not carry as far")
	assert_lt(quiet_voice.max_distance, loud_voice.max_distance)


func test_fitting_a_suppressor_later_changes_the_next_shot():
	var made := _stand_in_for_all()
	var clock := Clock.ManualClock.new()
	var weapon := _weapon("kr_rifle")
	audio.watch_weapon(weapon, _muzzle())
	weapon.fire(clock)
	weapon.attachments.append(load(SUPPRESSOR))
	clock.advance(1.0)
	weapon.fire(clock)
	assert_same(audio.voices()[0].stream, made[&"shot_kr_rifle"])
	assert_same(audio.voices()[1].stream, made[&"shot_suppressed"])


func test_shot_from_a_freed_muzzle_is_dropped():
	_stand_in_for_all()
	var weapon := _weapon("p9_service")
	var muzzle := _muzzle()
	audio.watch_weapon(weapon, muzzle)
	muzzle.free()
	weapon.fire(Clock.ManualClock.new())
	assert_eq(audio.voices().size(), 0)


func test_watching_a_weapon_does_not_keep_it_alive():
	var weapon := _weapon("p9_service")
	var ref: WeakRef = weakref(weapon)
	audio.watch_weapon(weapon, _muzzle())
	weapon = null
	assert_null(ref.get_ref(), "the weapon is freed when its owner lets go of it")


# --- missing sounds ---


func test_missing_sound_is_silent_not_error():
	_nothing_is_fetched()
	var weapon := _weapon("p9_service")
	audio.watch_weapon(weapon, _muzzle())
	weapon.fire(Clock.ManualClock.new())
	var frag := _throwable("frag")
	audio.watch_throwable(frag)
	frag.detonate()
	assert_null(audio.bark(HERE))
	audio.set_rain(true)
	assert_null(audio.play(&"explosion", HERE))
	assert_eq(audio.voices().size(), 0, "nothing plays")
	assert_false(audio.rain_player().playing)
	assert_eq(get_errors().size(), 0, "and nothing is logged: the missing files were reported when first asked for")


func test_missing_cache_gives_no_stream_and_warns_once_for_the_asset():
	assert_null(AssetLib.audio("no_such_sound_pack", "bang.ogg"))
	assert_push_warning("no_such_sound_pack", "the first request warns and names the asset")
	assert_null(AssetLib.audio("no_such_sound_pack", "bang.ogg"))
	assert_null(AssetLib.audio("no_such_sound_pack", "another.ogg"))
	assert_eq(get_errors().size(), 1, "one warning for the asset, however many of its sounds are asked for")


func test_unknown_sound_plays_nothing_and_warns():
	assert_null(audio.play(&"no_such_sound", HERE))
	assert_push_warning("no_such_sound")


func test_every_fetched_sound_is_pinned_in_the_lock():
	var pinned := {}
	for entry: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(AssetLib.LOCK_PATH)):
		pinned[entry["id"]] = entry["license"]
	for sound: StringName in Audio.SOUNDS:
		var entry: Dictionary = Audio.SOUNDS[sound]
		if entry.has("asset"):
			assert_eq(pinned.get(entry["asset"], ""), "CC0-1.0", "%s comes from a pinned CC0 asset" % sound)
		else:
			assert_true(ResourceLoader.exists(entry["path"]), "%s is committed at %s" % [sound, entry.get("path")])


# With or without the downloads, every sound can be asked for and played: it is heard, or it is quietly not.
func test_every_sound_can_be_asked_for_with_or_without_the_downloads():
	for sound: StringName in Audio.SOUNDS:
		var found := audio.stream(sound)
		if Audio.SOUNDS[sound].has("scene"):
			var voice := audio.play(sound, HERE)
			assert_eq(voice != null, found != null, "%s plays exactly when its file is there" % sound)
			if voice != null:
				voice.free()
	audio.set_rain(true)
	assert_eq(audio.rain_player().playing, audio.stream(&"rain") != null)
	for err in get_errors():
		assert_true(err.is_push_warning() and err.contains_text("no fetched sound"), "only a missing download is logged: %s" % err.to_s())
	_ignore_warnings()


func test_fetched_sounds_load():
	if not _cache_is_fetched():
		pending("assets_cache/oga is missing; run tools/fetch_assets.sh to cover this test")
		return
	for sound: StringName in Audio.SOUNDS:
		assert_not_null(audio.stream(sound), sound)
		if Audio.SOUNDS[sound].has("scene"):
			var voice := audio.play(sound, HERE)
			assert_not_null(voice, "%s plays" % sound)
			assert_lt(Audio.SOUNDS[sound].get("from", 0.0), voice.stream.get_length(), "%s starts inside its file" % sound)
			voice.free()
	audio.set_rain(true)
	assert_true(audio.rain_player().playing, "the fetched rain plays")
	assert_true((audio.rain_player().stream as AudioStreamOggVorbis).loop, "and loops")
	assert_push_warning_count(0, "fetched sounds load without warnings")


# --- explosions ---


func test_frag_explodes_where_it_lands():
	var made := _stand_in_for_all()
	var frag := _throwable("frag")
	audio.watch_throwable(frag)
	frag.detonate()
	var voices := audio.voices()
	assert_eq(voices.size(), 1)
	if voices.size() == 1:
		assert_same(voices[0].stream, made[&"explosion"])
		assert_almost_eq(voices[0].global_position, HERE, Vector3.ONE * 0.001)
		assert_eq(voices[0].scene_file_path, Audio.SCENES[&"explosion"])


func test_smoke_grenade_makes_no_bang():
	_stand_in_for_all()
	var smoke := _throwable("smoke")
	audio.watch_throwable(smoke)
	smoke.detonate()
	assert_eq(audio.voices().size(), 0)


# --- voices ---


func test_voice_removes_itself_when_it_is_over():
	audio.streams[&"explosion"] = _stand_in(0.1)
	var voice := audio.play(&"explosion", HERE)
	assert_not_null(voice)
	await wait_seconds(0.1 / voice.pitch_scale + 0.4)
	assert_false(is_instance_valid(voice), "the voice is freed")
	assert_eq(audio.voices().size(), 0)


func test_low_preset_caps_the_voices():
	assert_lt(Audio.voice_limit("Low"), Audio.voice_limit("High"))
	audio.settings = Settings.new()
	audio.settings.preset = "Low"
	audio.streams[&"explosion"] = _stand_in(5.0)
	var first := audio.play(&"explosion", HERE)
	for i in Audio.voice_limit("Low") + 3:
		audio.play(&"explosion", HERE)
	assert_eq(audio.voices().size(), Audio.voice_limit("Low"), "never more than the limit at once")
	assert_false(audio.voices().has(first), "the oldest voice made way")


# --- guard barks ---


func test_bark_is_one_of_the_wordless_grunts():
	var made := _stand_in_for_all()
	var grunts: Array = Audio.BARKS.map(func(sound): return made[sound])
	assert_gt(Audio.BARKS.size(), 2, "more than a couple, so guards do not all sound the same")
	var heard := {}
	for i in 30:
		var voice := audio.bark(HERE)
		assert_true(grunts.has(voice.stream))
		assert_eq(voice.scene_file_path, Audio.SCENES[&"bark"])
		heard[voice.stream] = true
		voice.free()
	assert_gt(heard.size(), 1, "it is not the same grunt every time")
	for sound: StringName in Audio.BARKS:
		assert_string_contains(Audio.SOUNDS[sound]["file"], "grunt", "barks are grunts, not speech")


# --- sirens and the police radio ---


func test_sirens_and_radio_follow_the_dispatcher():
	var dispatcher := _dispatcher()
	var car := Node3D.new()
	world_root.add_child(car)
	var siren := audio.attach_siren(car)
	audio.watch_dispatcher(dispatcher)
	assert_same(siren.get_parent(), car, "the siren rides on the car")
	assert_false(siren.playing, "no response, no siren")

	dispatcher.report_sighting(Vector3.ZERO, {})
	assert_true(siren.playing, "the siren wails in a pursuit")
	assert_true(audio.radio_player().playing)
	assert_same(audio.radio_player().stream, audio.stream(&"radio_pursuit"))

	for step in 12:
		dispatcher.tick(0.25)
	assert_eq(dispatcher.state(), &"search")
	assert_true(siren.playing, "and through the search")
	assert_same(audio.radio_player().stream, audio.stream(&"radio_search"))

	for step in 4 * 80:
		dispatcher.tick(0.25)
	assert_eq(dispatcher.state(), &"gave_up")
	assert_false(siren.playing, "it stops when the police give up")
	assert_same(audio.radio_player().stream, audio.stream(&"radio_gave_up"))


func test_escalation_has_its_own_radio_call():
	var dispatcher := _dispatcher()
	audio.watch_dispatcher(dispatcher)
	dispatcher.report_sighting(Vector3.ZERO, {})
	dispatcher.escalate_to(2)
	assert_eq(dispatcher.level(), 2)
	assert_same(audio.radio_player().stream, audio.stream(&"radio_escalated"))
	assert_eq(audio.radio_player().bus, &"Radio")


func test_siren_attached_during_a_pursuit_starts_at_once():
	audio.sirens_on = true
	var car := Node3D.new()
	world_root.add_child(car)
	var siren := audio.attach_siren(car)
	assert_true(siren.playing)
	car.free()
	audio.sirens_on = false
	pass_test("switching the sirens after a car has gone does not touch the freed siren")


func test_radio_is_synthesised_and_committed():
	for event: StringName in Audio.RADIO_CALLS:
		var sound: StringName = Audio.RADIO_CALLS[event]
		assert_true(String(Audio.SOUNDS[sound]["path"]).begins_with("res://assets/audio/radio_"), "%s is made in the repo" % sound)
		assert_not_null(audio.stream(sound), sound)


# --- rain ---


func test_rain_loops_on_the_ambience_bus():
	audio.streams[&"rain"] = _stand_in(1.0)
	audio.set_rain(true)
	var rain := audio.rain_player()
	assert_true(rain.playing)
	assert_eq(rain.bus, &"Ambience")
	assert_eq((rain.stream as AudioStreamWAV).loop_mode, AudioStreamWAV.LOOP_FORWARD, "the rain is made to loop")
	audio.set_rain(false)
	assert_false(rain.playing)


func test_rain_is_quieter_under_a_roof():
	audio.streams[&"rain"] = _stand_in(1.0)
	var camera := Camera3D.new()
	world_root.add_child(camera)
	camera.make_current()
	audio.set_rain(true)
	await wait_physics_frames(3)
	assert_false(audio.rain_sheltered, "open sky")
	var open_db := audio.rain_player().volume_db

	var roof := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20.0, 0.5, 20.0)
	shape.shape = box
	roof.add_child(shape)
	roof.position = Vector3(0.0, 6.0, 0.0)
	world_root.add_child(roof)
	await wait_physics_frames(3)
	assert_true(audio.rain_sheltered, "a roof overhead")
	await wait_seconds(0.3)
	assert_lt(audio.rain_player().volume_db, open_db, "the rain fades down under it")


# --- cars ---


func test_attached_engine_follows_its_car():
	var car: Car = load("res://scenes/car_saloon.tscn").instantiate()
	car.freeze = true
	world_root.add_child(car)
	var engine := audio.attach_car(car)
	assert_same(engine.get_parent(), car, "the engine sound rides on the car")
	engine.follow(1.0)
	var idle_pitch: float = engine.get_node("Rev").pitch_scale

	car.linear_velocity = -car.global_basis.z * 20.0
	car.set_input(1.0, 0.0, 0.0, false)
	engine.follow(1.0)
	assert_gt(engine.revs, 0.2)
	assert_gt(engine.get_node("Rev").pitch_scale, idle_pitch, "a moving car's engine is higher than an idling one")

	car.damage.panels["front"] = 1.0
	engine.follow(1.0)
	assert_true(car.damage.stalled())
	assert_false(engine.get_node("Rev").playing, "a stalled engine is silent")


# --- crashes ---


func _parked_car() -> Car:
	var car: Car = load("res://scenes/car_saloon.tscn").instantiate()
	car.freeze = true
	world_root.add_child(car)
	return car


## Crashes the car at this speed change and returns what was heard, clearing the voice away.
func _crash(car: Car, speed_change: float) -> Dictionary:
	car.crashed.emit(car.spec.mass * speed_change, null)
	var voices := audio.voices()
	assert_eq(voices.size(), 1, "one crash, one voice")
	if voices.is_empty():
		return {"db": 0.0, "pitch": 0.0, "at": Vector3.ZERO}
	var heard := {"db": voices[0].volume_db, "pitch": voices[0].pitch_scale, "at": voices[0].global_position}
	voices[0].free()
	return heard


func test_a_harder_crash_is_louder_and_deeper_up_to_a_cap():
	var car := _parked_car()
	audio.watch_car(car)
	var soft := _crash(car, Car.CRASH_MIN_SPEED_CHANGE)
	var hard := _crash(car, 8.0)
	var full := _crash(car, Audio.CRASH_HEAVY_SPEED_CHANGE)
	var over := _crash(car, Audio.CRASH_HEAVY_SPEED_CHANGE * 4.0)
	assert_gt(hard["db"], soft["db"] + 6.0, "louder")
	assert_lt(hard["pitch"], soft["pitch"], "deeper")
	assert_almost_eq(over["db"], full["db"], 0.001, "and no louder than a heavy hit")


func test_watching_a_car_twice_does_not_double_the_thud():
	var car := _parked_car()
	audio.watch_car(car)
	audio.watch_car(car)
	_crash(car, 5.0)


func test_the_thud_is_at_the_side_that_was_hit():
	var car := _parked_car()
	audio.watch_car(car)
	car.last_crash_from = Vector3.FORWARD * 500.0
	var heard := _crash(car, 5.0)
	var nose := car.to_global(Vector3(0.0, car.spec.height * 0.5, -car.spec.length * 0.5))
	assert_almost_eq(heard["at"], nose, Vector3.ONE * 0.01)


func test_the_thud_is_made_in_code():
	var thud := audio.stream(Audio.CRASH_SOUND) as AudioStreamWAV
	assert_not_null(thud)
	assert_between(thud.get_length(), 0.2, 0.6, "short")
