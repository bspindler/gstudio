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
## tyre_screech.wav     loop: rubber sliding on asphalt, the dry part of a skid: grainy noise in the 1-3 kHz band.
## tyre_scrub.wav       loop: tyres scrubbing across a wet road: a lower hiss with water spray over it.
## siren_wail.wav       loop: a two-tone electronic wail, sweeping up and down once.
## radio_pursuit.wav    police radio: a burst of static and three rising beeps.
## radio_search.wav     police radio: static and two level beeps.
## radio_escalated.wav  police radio: static and four quick high beeps.
## radio_gave_up.wav    police radio: static and two falling beeps.
##
## phone_ring.wav       a cheap mobile phone: two short trills of two notes.
## alarm_bell.wav       an electric bell on a wall, struck twenty times a second, for five seconds.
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
	_save("tyre_screech.wav", _screech(3.0, 201), true)
	_save("tyre_scrub.wav", _scrub(4.0, 202), true)
	_save("siren_wail.wav", _siren(3.0, 620.0, 1380.0), true)
	_save("radio_pursuit.wav", _radio(1.1, [900.0, 1100.0, 1300.0], 0.09, 0.06, 301), false)
	_save("radio_search.wav", _radio(1.1, [1000.0, 1000.0], 0.14, 0.12, 302), false)
	_save("radio_escalated.wav", _radio(1.1, [1400.0, 1400.0, 1400.0, 1400.0], 0.06, 0.05, 303), false)
	_save("radio_gave_up.wav", _radio(1.1, [1100.0, 800.0], 0.16, 0.08, 304), false)
	_save("phone_ring.wav", _phone(1.3), false)
	_save("alarm_bell.wav", _bell(5.0), false)
	quit()


func _phone(seconds: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(roundi(seconds * RATE))
	for i in out.size():
		var t := float(i) / RATE
		var trill := fmod(t, 0.6)
		if trill > 0.42:
			continue
		var hz := 1320.0 if fmod(trill, 0.07) < 0.035 else 1660.0
		# A square wave with its corners off: the small speaker of a cheap phone.
		out[i] = tanh(3.0 * sin(TAU * hz * t)) * 0.5 * minf(1.0, minf(trill, 0.42 - trill) * 200.0)
	return out


func _bell(seconds: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(roundi(seconds * RATE))
	for i in out.size():
		var t := float(i) / RATE
		var struck := exp(-fmod(t, 0.05) * 16.0)
		var tone := 0.0
		for partial: Array in [[1870.0, 1.0], [2510.0, 0.6], [4130.0, 0.35], [5290.0, 0.2]]:
			tone += partial[1] * sin(TAU * partial[0] * t)
		out[i] = tanh(tone * struck) * minf(1.0, (seconds - t) * 2.0)
	return out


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


## Rubber sliding on asphalt. A sliding tyre makes friction noise, not a note: this is white noise through three
## resonant bands, at about 900 Hz, 1.8 kHz and 3 kHz, each swelling and sinking a few times a second by itself,
## so the colour drifts while no pitch moves. No band is tuned or swept: there is no tone to waver. The rubber
## grips and lets go 40 to 120 times a second, which gives the sound its grain. The loop repeats without a seam
## (see _filtered, _swell and _grain).
func _screech(seconds: float, seed_value: int) -> PackedFloat32Array:
	var rng := _rng(seed_value)
	var count := roundi(seconds * RATE)
	var white := _white(count, rng)
	# [centre in Hz, Q, level]
	var bands: Array[Array] = [[900.0, 5.0, 0.8], [1800.0, 7.0, 1.0], [3000.0, 6.0, 0.45]]
	var out := PackedFloat32Array()
	out.resize(count)
	for band in bands:
		var ringing := _filtered(white, _band_pass(band[0], band[1]))
		var swell := _swell(count, seconds, 2.0, 6.0, rng)
		for i in count:
			out[i] += band[2] * ringing[i] * lerpf(0.45, 1.0, swell[i])
	var grain := _grain(count, seconds, 40.0, 120.0, rng)
	var loudest := _loudest(out)
	for i in count:
		# Driven a little into the soft limit, which roughens it.
		out[i] = tanh(out[i] / loudest * 1.6 * lerpf(0.35, 1.0, grain[i]))
	return out


## Tyres scrubbing across a wet road: the water takes the squeal away and leaves a lower, noisier "shhhrrr".
## Two parts. The scrub is noise with the top and the bottom taken off (250 Hz to 2 kHz), with the same
## stick-slip grain as the screech, shallower. The spray is the hiss of water thrown off the tread: noise from
## 3.5 to 7 kHz that comes in gusts and spatters. The loop repeats without a seam.
func _scrub(seconds: float, seed_value: int) -> PackedFloat32Array:
	var rng := _rng(seed_value)
	var count := roundi(seconds * RATE)
	var scrub := _filtered(_filtered(_white(count, rng), _high_pass(250.0)), _low_pass(2000.0))
	var spray := _filtered(_filtered(_white(count, rng), _high_pass(3500.0)), _low_pass(7000.0))
	var scrub_swell := _swell(count, seconds, 2.0, 6.0, rng)
	var gusts := _swell(count, seconds, 1.0, 4.0, rng)
	var spatter := _swell(count, seconds, 9.0, 24.0, rng)
	var grain := _grain(count, seconds, 40.0, 120.0, rng)
	var scrub_peak := _loudest(scrub)
	var spray_peak := _loudest(spray)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var sample := scrub[i] / scrub_peak * lerpf(0.6, 1.0, scrub_swell[i]) * lerpf(0.5, 1.0, grain[i])
		sample += 0.4 * spray[i] / spray_peak * lerpf(0.35, 1.0, gusts[i]) * lerpf(0.5, 1.0, spatter[i])
		out[i] = sample
	return out


## `count` samples of white noise.
func _white(count: int, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		out[i] = rng.randf_range(-1.0, 1.0)
	return out


func _loudest(samples: PackedFloat32Array) -> float:
	var loudest := 0.0
	for sample in samples:
		loudest = maxf(loudest, absf(sample))
	return maxf(loudest, 0.000001)


## The five numbers of a two-pole filter [b0, b1, b2, a1, a2] (the "Audio EQ Cookbook" forms) that passes a band
## around `hz`. `q` is the centre over the width of the band; the centre itself passes at full level.
func _band_pass(hz: float, q: float) -> Array[float]:
	var w := TAU * hz / RATE
	var alpha := sin(w) / (2.0 * q)
	var a0 := 1.0 + alpha
	return [alpha / a0, 0.0, -alpha / a0, -2.0 * cos(w) / a0, (1.0 - alpha) / a0]


## A two-pole filter that passes what is below `hz` and falls away above it, with no peak at the corner.
func _low_pass(hz: float) -> Array[float]:
	var w := TAU * hz / RATE
	var alpha := sin(w) / (2.0 * sqrt(0.5))
	var a0 := 1.0 + alpha
	var b1 := (1.0 - cos(w)) / a0
	return [b1 / 2.0, b1, b1 / 2.0, -2.0 * cos(w) / a0, (1.0 - alpha) / a0]


## A two-pole filter that passes what is above `hz` and falls away below it, with no peak at the corner.
func _high_pass(hz: float) -> Array[float]:
	var w := TAU * hz / RATE
	var alpha := sin(w) / (2.0 * sqrt(0.5))
	var a0 := 1.0 + alpha
	var b1 := -(1.0 + cos(w)) / a0
	return [-b1 / 2.0, b1, -b1 / 2.0, -2.0 * cos(w) / a0, (1.0 - alpha) / a0]


## The samples through a filter from _band_pass, _low_pass or _high_pass, as a loop: the filter runs round the
## samples twice and the second round is kept. By then it has forgotten its start, so the end of what it gives
## runs on into the beginning without a seam.
func _filtered(samples: PackedFloat32Array, filter: Array[float]) -> PackedFloat32Array:
	var count := samples.size()
	var out := PackedFloat32Array()
	out.resize(count)
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	for i in count * 2:
		var x := samples[i % count]
		var y := filter[0] * x + filter[1] * x1 + filter[2] * x2 - filter[3] * y1 - filter[4] * y2
		x2 = x1
		x1 = x
		y2 = y1
		y1 = y
		if i >= count:
			out[i - count] = y
	return out


## A level that wanders between 0 and 1 with no pattern to the ear, `low_hz` to `high_hz` times a second: five
## slow waves of different lengths added up. Each turns a whole number of times in the loop, so it repeats
## without a seam.
func _swell(count: int, seconds: float, low_hz: float, high_hz: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	# [turns in the loop, phase]
	var waves: Array[Array] = []
	for wave in 5:
		waves.append([float(rng.randi_range(ceili(low_hz * seconds), floori(high_hz * seconds))), rng.randf() * TAU])
	var out := PackedFloat32Array()
	out.resize(count)
	var lowest := INF
	var highest := -INF
	for i in count:
		var t := float(i) / count
		var sum := 0.0
		for wave in waves:
			sum += sin(TAU * wave[0] * t + wave[1])
		out[i] = sum
		lowest = minf(lowest, sum)
		highest = maxf(highest, sum)
	for i in count:
		out[i] = inverse_lerp(lowest, highest, out[i])
	return out


## Stick-slip: the tread grips the road, lets go and grips again, `low_hz` to `high_hz` times a second, the
## rate wandering between the two. The level out is 1.0 at each let-go and decays until the next; no two
## let-gos are equally strong. The rate is nudged so that a whole number of them fit the loop.
func _grain(count: int, seconds: float, low_hz: float, high_hz: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var rate := _swell(count, seconds, 0.5, 2.0, rng)
	var turns := PackedFloat32Array()
	turns.resize(count)
	var total := 0.0
	for i in count:
		turns[i] = total
		total += lerpf(low_hz, high_hz, rate[i]) / RATE
	var whole := roundi(total)
	var fit := whole / total
	var strength := PackedFloat32Array()
	for slip in whole:
		strength.append(rng.randf_range(0.4, 1.0))
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var turn := turns[i] * fit
		var since := turn - floorf(turn)
		# It rises over 2 ms, so a let-go is not a click.
		var rise := minf(since / lerpf(low_hz, high_hz, rate[i]) / 0.002, 1.0)
		out[i] = strength[int(turn) % whole] * exp(-since * 3.0) * rise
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
