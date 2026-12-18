extends SceneTree
## Makes the sounds in assets/audio from oscillators and seeded noise, so the engines, the sirens and the police
## radio need no outside recording. The WAVs are committed; run this again only to change how they sound:
##
##     tools/godot.sh --headless --path games/getaway -s tools/gen_audio.gd
##     tools/godot.sh --headless --path games/getaway --import
##
## The same seeds give the same files on every run. Every file is 16-bit mono at RATE.
##
## engine_idle.wav      loop: a four-cylinder engine ticking over. EngineSound plays it faster as the revs rise.
## engine_rev.wav       loop: the same engine on the power, brighter. Crossfaded in over the idle.
## tyre_screech.wav     loop: tyres sliding across the road.
## siren_wail.wav       loop: a two-tone electronic wail, sweeping up and down once.
## radio_pursuit.wav    police radio: a burst of static and three rising beeps.
## radio_search.wav     police radio: static and two level beeps.
## radio_escalated.wav  police radio: static and four quick high beeps.
## radio_gave_up.wav    police radio: static and two falling beeps.
##
## The radio is beeps and static only: no voice, and nothing recorded from a real police radio.
##
## A loop is written with a "smpl" chunk naming its loop points, which Godot's WAV importer reads, so the
## imported sound loops with the importer's default settings.

const OUT := "res://assets/audio/"
const RATE := 22050
## Peak level of every file, as a share of full scale.
const PEAK := 0.8


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	_save("engine_idle.wav", _engine(1.0, 28.0, 0.35, 101), true)
	_save("engine_rev.wav", _engine(1.0, 100.0, 1.0, 102), true)
	_save("tyre_screech.wav", _screech(1.0, 201), true)
	_save("siren_wail.wav", _siren(3.0, 620.0, 1380.0), true)
	_save("radio_pursuit.wav", _radio(1.1, [900.0, 1100.0, 1300.0], 0.09, 0.06, 301), false)
	_save("radio_search.wav", _radio(1.1, [1000.0, 1000.0], 0.14, 0.12, 302), false)
	_save("radio_escalated.wav", _radio(1.1, [1400.0, 1400.0, 1400.0, 1400.0], 0.06, 0.05, 303), false)
	_save("radio_gave_up.wav", _radio(1.1, [1100.0, 800.0], 0.16, 0.08, 304), false)
	quit()


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


## A four-stroke, four-cylinder engine heard from outside, `seconds` long, firing `firing_hz` times a second.
## Each firing is a thump through the exhaust: two decaying resonances and a puff of noise. The four cylinders
## differ a little in strength, which gives the note its lumpy half-order beat. `brightness` (0..1) is how much
## of the harsh upper part there is: little at idle, a lot on the power.
##
## firing_hz * seconds must be a multiple of four, so that the loop ends on a whole turn of the four cylinders.
func _engine(seconds: float, firing_hz: float, brightness: float, seed_value: int) -> PackedFloat32Array:
	var rng := _rng(seed_value)
	var strength: Array[float] = []
	var resonance: Array[float] = []
	for cylinder in 4:
		strength.append(rng.randf_range(0.75, 1.0))
		resonance.append(rng.randf_range(0.94, 1.06))
	# One table of noise for each cylinder, played from its start at every firing, so the noise repeats with
	# the cylinders and the loop has no seam.
	var per_firing := int(RATE / firing_hz) + 2
	var noise: Array[PackedFloat32Array] = []
	for cylinder in 4:
		var table := PackedFloat32Array()
		var held := 0.0
		for i in per_firing:
			# Low-passed, so it is a puff and not a hiss.
			held = lerpf(held, rng.randf_range(-1.0, 1.0), lerpf(0.15, 0.6, brightness))
			table.append(held)
		noise.append(table)

	var low_hz := 2.6 * firing_hz
	var high_hz := 7.3 * firing_hz
	var out := PackedFloat32Array()
	var count := roundi(seconds * RATE)
	out.resize(count)
	for i in count:
		var turn := float(i) / RATE * firing_hz
		var cylinder := int(turn) % 4
		var since := (turn - floorf(turn)) / firing_hz
		var x := turn - floorf(turn)
		# The pulse: sharp at the firing, gone by the next one.
		var pulse := exp(-x * 5.0) * (1.0 - exp(-x * 60.0)) * strength[cylinder]
		var sample := pulse * sin(TAU * low_hz * resonance[cylinder] * since)
		sample += pulse * brightness * 0.6 * sin(TAU * high_hz * resonance[cylinder] * since)
		sample += pulse * lerpf(0.25, 0.45, brightness) * noise[cylinder][int(since * RATE)]
		# The smooth part of the note: the firing rate, its octave, and the half and quarter orders under it.
		sample += 0.55 * sin(TAU * turn)
		sample += 0.25 * lerpf(0.4, 1.0, brightness) * sin(TAU * turn * 2.0 + 0.7)
		sample += 0.3 * sin(TAU * turn * 0.5 + 1.3)
		sample += 0.18 * sin(TAU * turn * 0.25 + 2.1)
		out[i] = tanh(sample * lerpf(0.9, 1.15, brightness))
	return out


## Tyres sliding: a few squealing tones that waver, over a band of hiss. Every tone, every waver and every
## part of the hiss turns a whole number of times in the loop, so it repeats without a seam.
func _screech(seconds: float, seed_value: int) -> PackedFloat32Array:
	var rng := _rng(seed_value)
	var count := roundi(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	# [turns in the loop, level, waver depth in turns, waver turns in the loop, phase]
	var tones: Array[Array] = []
	for hz: float in [1040.0, 1310.0, 1575.0, 2130.0]:
		tones.append([roundf(hz * seconds), rng.randf_range(0.5, 1.0), rng.randf_range(1.5, 4.0), float(rng.randi_range(3, 9)), rng.randf() * TAU])
	var hiss: Array[Array] = []
	for part in 70:
		hiss.append([float(rng.randi_range(roundi(700.0 * seconds), roundi(3600.0 * seconds))), rng.randf_range(0.2, 1.0), rng.randf() * TAU])
	for i in count:
		var t := float(i) / count
		var sample := 0.0
		for tone in tones:
			sample += tone[1] * sin(TAU * tone[0] * t + tone[2] * sin(TAU * tone[3] * t + tone[4]))
		var rough := 0.0
		for part in hiss:
			rough += part[1] * sin(TAU * part[0] * t + part[2])
		# The squeal grabs and lets go a few times a second.
		var grab := 0.75 + 0.25 * sin(TAU * 7.0 * t)
		out[i] = sample * 0.3 * grab + rough * 0.05
	return out


## An electronic siren: one sweep up from `low_hz` to `high_hz` and back, through a horn. The pitches are
## nudged so that the tone turns a whole number of times over the sweep and the loop has no click.
func _siren(seconds: float, low_hz: float, high_hz: float) -> PackedFloat32Array:
	var count := roundi(seconds * RATE)
	var turns := PackedFloat32Array()
	turns.resize(count)
	var total := 0.0
	for i in count:
		turns[i] = total
		var sweep := 0.5 - 0.5 * cos(TAU * float(i) / count)
		total += lerpf(low_hz, high_hz, sweep) / RATE
	var fit := roundf(total) / total
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var turn := turns[i] * fit
		var sample := 0.0
		# A horn driver is close to a square wave with the top taken off. Three odd harmonics and no more, so
		# that the highest stays under half the sample rate and nothing folds back as a false tone.
		for harmonic: int in [1, 3, 5]:
			sample += sin(TAU * turn * harmonic) / (harmonic * (1.0 + 0.25 * harmonic))
		sample += 0.25 * sin(TAU * turn * 2.0)
		out[i] = sample
	return out


## One call on the police radio: the click of the channel opening, static, a run of beeps `beep_s` long and
## `gap_s` apart, and the burst of noise as the channel closes. No voice.
func _radio(seconds: float, beeps_hz: Array, beep_s: float, gap_s: float, seed_value: int) -> PackedFloat32Array:
	var rng := _rng(seed_value)
	var count := roundi(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	var open_s := 0.03
	var tail_s := 0.09
	var first_beep_s := 0.22
	var low := 0.0
	var high := 0.0
	for i in count:
		var t := float(i) / RATE
		# Static in a radio's narrow band: white noise with the bottom and the top taken off.
		var white := rng.randf_range(-1.0, 1.0)
		low = lerpf(low, white, 0.25)
		high = lerpf(high, low, 0.04)
		var static_noise := low - high
		var level := 0.22
		if t < open_s:
			level = 0.9 * (1.0 - t / open_s) + 0.22
		elif t > seconds - tail_s:
			level = 0.75
		var sample := static_noise * level
		for n in beeps_hz.size():
			var from := first_beep_s + n * (beep_s + gap_s)
			if t >= from and t < from + beep_s:
				# Ends eased over 5 ms, so a beep does not click.
				var edge := minf(minf(t - from, from + beep_s - t) / 0.005, 1.0)
				var tone := sin(TAU * float(beeps_hz[n]) * (t - from))
				sample += 0.6 * edge * (tone + 0.2 * sin(TAU * 2.0 * float(beeps_hz[n]) * (t - from)))
		# The whole call fades in and out over 4 ms.
		sample *= minf(minf(t, seconds - t) / 0.004, 1.0)
		# A small radio speaker overdrives.
		out[i] = tanh(sample * 1.5)
	return out


## Writes the samples as a 16-bit mono WAV, scaled so that the loudest is at PEAK. A loop gets a "smpl" chunk
## that loops the whole file.
func _save(file: String, samples: PackedFloat32Array, loops: bool) -> void:
	var loudest := 0.0
	for sample in samples:
		loudest = maxf(loudest, absf(sample))
	var scale := PEAK / loudest if loudest > 0.0 else 0.0
	var data := StreamPeerBuffer.new()
	for sample in samples:
		data.put_16(roundi(clampf(sample * scale, -1.0, 1.0) * 32767.0))

	var wav := StreamPeerBuffer.new()
	var smpl_size := 36 + 24
	var riff_size := 4 + (8 + 16) + (8 + data.get_size()) + ((8 + smpl_size) if loops else 0)
	wav.put_data("RIFF".to_ascii_buffer())
	wav.put_32(riff_size)
	wav.put_data("WAVE".to_ascii_buffer())
	wav.put_data("fmt ".to_ascii_buffer())
	wav.put_32(16)
	wav.put_16(1)  # PCM
	wav.put_16(1)  # mono
	wav.put_32(RATE)
	wav.put_32(RATE * 2)  # bytes a second
	wav.put_16(2)  # bytes a frame
	wav.put_16(16)  # bits a sample
	wav.put_data("data".to_ascii_buffer())
	wav.put_32(data.get_size())
	wav.put_data(data.data_array)
	if loops:
		wav.put_data("smpl".to_ascii_buffer())
		wav.put_32(smpl_size)
		wav.put_32(0)  # manufacturer
		wav.put_32(0)  # product
		wav.put_32(roundi(1.0e9 / RATE))  # nanoseconds a sample
		wav.put_32(60)  # MIDI unity note
		wav.put_32(0)  # pitch fraction
		wav.put_32(0)  # SMPTE format
		wav.put_32(0)  # SMPTE offset
		wav.put_32(1)  # one loop
		wav.put_32(0)  # no sampler data
		wav.put_32(0)  # loop id
		wav.put_32(0)  # type: forward
		wav.put_32(0)  # first sample of the loop
		wav.put_32(samples.size() - 1)  # last sample of the loop
		wav.put_32(0)  # fraction
		wav.put_32(0)  # play count: for ever
	var out := FileAccess.open(OUT + file, FileAccess.WRITE)
	if out == null:
		push_error("gen_audio: could not write %s%s" % [OUT, file])
		return
	out.store_buffer(wav.data_array)
	out.close()
	print("gen_audio: %s%s  %.2f s%s" % [OUT, file, float(samples.size()) / RATE, "  (loop)" if loops else ""])
