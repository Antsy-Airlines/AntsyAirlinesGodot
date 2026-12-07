extends RefCounted
## Storm sounds made from noise when they are first needed, so the project ships no audio files for them:
## - rain drumming on the fuselage (a seamless loop)
## - thunder: a sharp crack that rolls off into a long low rumble (a few different ones)
## Made once per run and shared, so a second storm doesn't make them again.

# Declaring Default/Const variables
const RATE := 22050 # samples per second (plenty for rain and rumble)

# Declaring tracking variables
static var _rain: AudioStreamWAV
static var _thunder: Array[AudioStreamWAV] = []


static func rain() -> AudioStreamWAV:
	## This function gives the rain loop (made the first time)
	if _rain == null:
		_rain = _make_rain(2.0, 11)
	return _rain


static func thunder() -> Array[AudioStreamWAV]:
	## This function gives the thunder claps (made the first time)
	if _thunder.is_empty():
		for i in 3:
			_thunder.append(_make_thunder(4.5 + i, 101 + i * 7))
	return _thunder


static func _make_rain(seconds: float, seed_value: int) -> AudioStreamWAV:
	## This function makes rain on a metal roof: soft hiss plus lots of tiny ticks, looping without a seam
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var count := int(seconds * RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var low := 0.0
	var tick := 0.0
	for i in count:
		var white := rng.randf_range(-1.0, 1.0)
		low += 0.12 * (white - low) # muffled hiss, heard through the hull
		if rng.randf() < 0.004:
			tick = rng.randf_range(0.3, 0.9) * (1.0 if rng.randf() < 0.5 else -1.0)
		tick *= 0.93
		samples[i] = low * 0.9 + tick * 0.35
	# crossfading the end into the start, so the loop has no click
	var fade := int(0.1 * RATE)
	for i in fade:
		var t := float(i) / fade
		samples[i] = samples[i] * t + samples[count - fade + i] * (1.0 - t)
	samples.resize(count - fade)
	var wav := _to_wav(samples, 0.8)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = samples.size()
	return wav


static func _make_thunder(seconds: float, seed_value: int) -> AudioStreamWAV:
	## This function makes one thunder clap: a bright crack, then a rumble that swells and rolls away
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var count := int(seconds * RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var brown := 0.0
	var low := 0.0
	var swell := 1.0
	var swell_target := 1.0
	for i in count:
		var t := float(i) / RATE
		var white := rng.randf_range(-1.0, 1.0)
		brown = clampf(brown + white * 0.06, -1.0, 1.0) * 0.998 # deep rumble
		low += 0.05 * (brown - low)
		# the rumble comes in uneven rolls, like the sound bouncing off clouds
		if i % 2000 == 0:
			swell_target = rng.randf_range(0.35, 1.0)
		swell += 0.0015 * (swell_target - swell)
		var rumble := low * 2.6 * swell * exp(-t * 0.9) * minf(t / 0.08, 1.0)
		var crack := white * exp(-t * 18.0) * 0.8
		samples[i] = rumble + crack
	return _to_wav(samples, 0.95)


static func _to_wav(samples: PackedFloat32Array, peak: float) -> AudioStreamWAV:
	## This function packs samples into a 16-bit mono sound, scaled so the loudest one reaches peak
	var top := 0.0001
	for s in samples:
		top = maxf(top, absf(s))
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i] / top * peak, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	return wav
