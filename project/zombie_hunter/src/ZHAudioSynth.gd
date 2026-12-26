extends RefCounted
## Procedurally synthesised sound effects (no audio files required).
##
## Every sound is a small pile of filtered noise + oscillator sweeps rendered
## into a 16-bit AudioStreamWAV at first use and cached. They are intentionally
## rough and close-miked: gunshots are loud cracks with a low thump, groans are
## detuned falling saws with breath noise, and the wind loop is crossfaded
## brown noise with a faint 55 Hz drone so nights feel endless.
## Swap any function for a recorded AudioStream later without touching callers.

const RATE := 22050

static var _cache: Dictionary = {}


static func _wav(samples: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = data
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size()
	return stream


static func _rng(seed_value: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	return r


static func _norm(samples: PackedFloat32Array, peak := 0.9) -> void:
	var mx := 0.001
	for s in samples:
		mx = maxf(mx, absf(s))
	var g := peak / mx
	for i in samples.size():
		samples[i] *= g


static func _gunshot(key: String, dur: float, tau: float, thump_gain: float, seed_value: int) -> AudioStream:
	if _cache.has(key):
		return _cache[key]
	var rng := _rng(seed_value)
	var n := int(dur * RATE)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var lp := 0.0
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := exp(-t / tau)
		var crack := exp(-t * 90.0)
		var white := rng.randf_range(-1.0, 1.0)
		lp += 0.18 * (white - lp)
		phase += TAU * lerpf(160.0, 42.0, clampf(t / dur, 0.0, 1.0)) / RATE
		var s := lp * env * 1.6 + white * crack * 0.9 + sin(phase) * env * thump_gain
		samples[i] = s
	_norm(samples, 0.92)
	var stream := _wav(samples)
	_cache[key] = stream
	return stream


static func shotgun() -> AudioStream:
	return _gunshot("shotgun", 0.55, 0.10, 1.1, 11)


static func pistol() -> AudioStream:
	return _gunshot("pistol", 0.32, 0.05, 0.6, 22)


static func boom() -> AudioStream:
	if _cache.has("boom"):
		return _cache["boom"]
	var rng := _rng(33)
	var dur := 1.7
	var n := int(dur * RATE)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var lp := 0.0
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := exp(-t / 0.38)
		var white := rng.randf_range(-1.0, 1.0)
		lp += 0.05 * (white - lp)
		phase += TAU * lerpf(95.0, 27.0, clampf(t / dur, 0.0, 1.0)) / RATE
		samples[i] = sin(phase) * env * 1.5 + lp * env * 2.2 + white * exp(-t * 30.0) * 0.8
	_norm(samples, 0.95)
	var stream := _wav(samples)
	_cache["boom"] = stream
	return stream


static func _click(samples: PackedFloat32Array, at: float, pitch: float, gain: float, seed_value: int) -> void:
	var rng := _rng(seed_value)
	var start := int(at * RATE)
	var len := int(0.05 * RATE)
	var phase := 0.0
	for i in len:
		var idx := start + i
		if idx >= samples.size():
			break
		var t := float(i) / RATE
		var env := exp(-t * 140.0)
		phase += TAU * pitch / RATE
		samples[idx] += (rng.randf_range(-1.0, 1.0) * 0.8 + sin(phase) * 0.5) * env * gain


static func pump() -> AudioStream:
	if _cache.has("pump"):
		return _cache["pump"]
	var samples := PackedFloat32Array()
	samples.resize(int(0.45 * RATE))
	_click(samples, 0.0, 700.0, 0.8, 41)
	_click(samples, 0.16, 520.0, 0.9, 42)
	_norm(samples, 0.8)
	var stream := _wav(samples)
	_cache["pump"] = stream
	return stream


static func reload_shotgun() -> AudioStream:
	if _cache.has("reload_shotgun"):
		return _cache["reload_shotgun"]
	var samples := PackedFloat32Array()
	samples.resize(int(2.0 * RATE))
	for i in 4:
		_click(samples, 0.25 + float(i) * 0.32, 1500.0, 0.55, 50 + i)
	_click(samples, 1.65, 650.0, 0.9, 60)
	_click(samples, 1.82, 500.0, 0.95, 61)
	_norm(samples, 0.8)
	var stream := _wav(samples)
	_cache["reload_shotgun"] = stream
	return stream


static func reload_pistol() -> AudioStream:
	if _cache.has("reload_pistol"):
		return _cache["reload_pistol"]
	var samples := PackedFloat32Array()
	samples.resize(int(1.5 * RATE))
	_click(samples, 0.15, 1100.0, 0.7, 71)
	_click(samples, 0.55, 1400.0, 0.6, 72)
	_click(samples, 1.05, 900.0, 0.9, 73)
	_click(samples, 1.18, 700.0, 0.9, 74)
	_norm(samples, 0.8)
	var stream := _wav(samples)
	_cache["reload_pistol"] = stream
	return stream


static func dry_fire() -> AudioStream:
	if _cache.has("dry_fire"):
		return _cache["dry_fire"]
	var samples := PackedFloat32Array()
	samples.resize(int(0.18 * RATE))
	_click(samples, 0.0, 1900.0, 0.8, 81)
	_norm(samples, 0.7)
	var stream := _wav(samples)
	_cache["dry_fire"] = stream
	return stream


static func flesh_hit() -> AudioStream:
	if _cache.has("flesh_hit"):
		return _cache["flesh_hit"]
	var rng := _rng(91)
	var n := int(0.22 * RATE)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var lp := 0.0
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += 0.12 * (rng.randf_range(-1.0, 1.0) - lp)
		phase += TAU * lerpf(120.0, 55.0, t / 0.22) / RATE
		samples[i] = (lp * 1.4 + sin(phase) * 0.8) * exp(-t * 16.0)
	_norm(samples, 0.85)
	var stream := _wav(samples)
	_cache["flesh_hit"] = stream
	return stream


static func player_hurt() -> AudioStream:
	if _cache.has("player_hurt"):
		return _cache["player_hurt"]
	var rng := _rng(97)
	var n := int(0.28 * RATE)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		phase += TAU * lerpf(140.0, 75.0, t / 0.28) / RATE
		var saw := sin(phase) * 0.7 + sin(phase * 2.0) * 0.25
		var env := sin(PI * clampf(t / 0.28, 0.0, 1.0))
		samples[i] = (saw + rng.randf_range(-1.0, 1.0) * 0.15) * env
	_norm(samples, 0.8)
	var stream := _wav(samples)
	_cache["player_hurt"] = stream
	return stream


static func groan(variant: int) -> AudioStream:
	var key := "groan_%d" % variant
	if _cache.has(key):
		return _cache[key]
	var rng := _rng(1000 + variant * 37)
	var f0 := [88.0, 104.0, 71.0][variant % 3] * rng.randf_range(0.94, 1.06)
	var dur := rng.randf_range(1.1, 1.7)
	var n := int(dur * RATE)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var phase := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var u := t / dur
		var freq := f0 * lerpf(1.0, 0.72, u) * (1.0 + sin(t * TAU * 4.6) * 0.045)
		phase += TAU * freq / RATE
		lp += 0.06 * (rng.randf_range(-1.0, 1.0) - lp)
		var voice := sin(phase) + sin(phase * 2.0) * 0.45 + sin(phase * 3.0) * 0.22 + sin(phase * 0.5) * 0.3
		var env := smoothstep(0.0, 0.10, u) * (1.0 - smoothstep(0.65, 1.0, u))
		var am := 0.78 + 0.22 * sin(t * TAU * 0.9 + float(variant))
		samples[i] = (voice * 0.55 + lp * 1.1) * env * am
	_norm(samples, 0.75)
	var stream := _wav(samples)
	_cache[key] = stream
	return stream


static func growl() -> AudioStream:
	if _cache.has("growl"):
		return _cache["growl"]
	var rng := _rng(777)
	var n := int(0.55 * RATE)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var phase := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		phase += TAU * 58.0 / RATE
		lp += 0.10 * (rng.randf_range(-1.0, 1.0) - lp)
		var gate := 0.55 + 0.45 * sin(t * TAU * 11.0)
		var env := smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.35, 0.55, t))
		samples[i] = (sin(phase) * 0.8 + lp * 1.6) * gate * env
	_norm(samples, 0.8)
	var stream := _wav(samples)
	_cache["growl"] = stream
	return stream


static func pickup() -> AudioStream:
	if _cache.has("pickup"):
		return _cache["pickup"]
	var n := int(0.22 * RATE)
	var samples := PackedFloat32Array()
	samples.resize(n)
	for i in n:
		var t := float(i) / RATE
		var freq := 660.0 if t < 0.1 else 990.0
		var tt := t if t < 0.1 else t - 0.1
		samples[i] = sin(TAU * freq * t) * exp(-tt * 18.0) * 0.6
	_norm(samples, 0.7)
	var stream := _wav(samples)
	_cache["pickup"] = stream
	return stream


static func wave_sting() -> AudioStream:
	if _cache.has("wave_sting"):
		return _cache["wave_sting"]
	var dur := 3.2
	var n := int(dur * RATE)
	var samples := PackedFloat32Array()
	samples.resize(n)
	for strike in [0.0, 1.15]:
		var start := int(strike * RATE)
		for i in n - start:
			var t := float(i) / RATE
			if t > 2.0:
				break
			var env := exp(-t * 1.6)
			var s := sin(TAU * 98.0 * t) * 0.7 + sin(TAU * 147.0 * t) * 0.35 + sin(TAU * 196.0 * t) * 0.2
			samples[start + i] += s * env * 0.7
	_norm(samples, 0.8)
	var stream := _wav(samples)
	_cache["wave_sting"] = stream
	return stream


static func wind_loop() -> AudioStream:
	if _cache.has("wind_loop"):
		return _cache["wind_loop"]
	var rng := _rng(4242)
	var dur := 7.0
	var n := int(dur * RATE)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var brown := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var white := rng.randf_range(-1.0, 1.0)
		brown = (brown + 0.02 * white) / 1.02
		lp += 0.04 * (white - lp)
		var gust := 0.55 + 0.28 * sin(t * TAU * 0.13) + 0.17 * sin(t * TAU * 0.047 + 1.7)
		var drone := sin(TAU * 55.0 * t) * 0.10 + sin(TAU * 82.4 * t) * 0.05
		samples[i] = (brown * 3.0 + lp * 0.5) * gust + drone * gust
	# Crossfade the tail into the head so the loop is click-free.
	var fade := int(0.8 * RATE)
	for i in fade:
		var w := float(i) / float(fade)
		samples[n - fade + i] = lerpf(samples[n - fade + i], samples[i], w)
	_norm(samples, 0.5)
	var stream := _wav(samples, true)
	_cache["wind_loop"] = stream
	return stream
