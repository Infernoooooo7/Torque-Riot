class_name SfxSynth
extends RefCounted
## Procedurally generated sound effects (original, no asset licence needed): short PCM clips built
## from noise, sines and envelopes. Cached per name.

const RATE := 22050

const NAMES: PackedStringArray = ["explosion", "hit", "fire", "pickup", "boost", "beep", "horn", "horn_tri", "horn_fog", "horn_squeak", "ui_error", "ui_back", "ui_tick", "ui_click", "ui_confirm", "reload", "turret_shot", "gun_pistol", "gun_rifle", "gun_shotgun", "gun_sniper", "gun_rocket", "shot_tail", "ricochet", "hit_metal", "shot_far", "whiz", "wind_tow", "shotgun_pump", "bolt_cycle", "exhaust_pop", "blow_off", "crowd_cheer", "firework", "crash"]  ## every clip _make builds

static var _cache := SoundCache.new()

static func get_stream(sfx_name: String) -> AudioStreamWAV:
	if not _cache.has(sfx_name):
		_cache.put(sfx_name, _make(sfx_name))
	return _cache.at(sfx_name)

static func _make(sfx_name: String) -> AudioStreamWAV:
	match sfx_name:
		"explosion":
			return _render(0.9, func(t: float, rng: RandomNumberGenerator) -> float:
				var env := exp(-t * 5.0)
				return (rng.randf_range(-1, 1) * 0.8 + sin(TAU * 48.0 * t) * 0.6) * env)
		"hit":
			return _render(0.35, func(t: float, rng: RandomNumberGenerator) -> float:
				var env := exp(-t * 14.0)
				return (sin(TAU * 620.0 * t) * 0.5 + sin(TAU * 1310.0 * t) * 0.3 + rng.randf_range(-1, 1) * 0.4) * env)
		"fire":
			return _render(0.18, func(t: float, rng: RandomNumberGenerator) -> float:
				return rng.randf_range(-1, 1) * exp(-t * 30.0) + sin(TAU * 180.0 * t) * exp(-t * 20.0) * 0.5)
		"pickup":
			return _render(0.25, func(t: float, _rng: RandomNumberGenerator) -> float:
				return sin(TAU * (500.0 + 1400.0 * t) * t) * 0.5 * (1.0 - t / 0.25))
		"boost":
			return _render(0.6, func(t: float, rng: RandomNumberGenerator) -> float:
				return rng.randf_range(-1, 1) * sin(PI * t / 0.6) * 0.5)
		"beep":
			return _render(0.12, func(t: float, _rng: RandomNumberGenerator) -> float:
				return sin(TAU * 1250.0 * t) * 0.45)
		"horn":
			return _render(1.2, func(t: float, _rng: RandomNumberGenerator) -> float:
				var f := 220.0 if fmod(t, 0.6) < 0.3 else 165.0
				return (sin(TAU * f * t) + 0.4 * sin(TAU * f * 2.0 * t)) * 0.35 * minf(1.0, (1.2 - t) * 4.0))
		"horn_tri":
			return _render(0.9, func(t: float, _rng: RandomNumberGenerator) -> float:
				var f: float = [330.0, 415.0, 494.0][mini(int(t / 0.3), 2)]
				return (sin(TAU * f * t) + 0.3 * sin(TAU * f * 3.0 * t)) * 0.3 * minf(1.0, (0.9 - t) * 6.0))
		"horn_fog":
			return _render(1.4, func(t: float, _rng: RandomNumberGenerator) -> float:
				var f := 82.0
				return (sin(TAU * f * t) + 0.6 * sin(TAU * f * 2.0 * t) + 0.3 * sin(TAU * f * 3.0 * t)) * 0.3 \
					* minf(1.0, t * 8.0) * minf(1.0, (1.4 - t) * 3.0))
		"horn_squeak":
			return _render(0.5, func(t: float, _rng: RandomNumberGenerator) -> float:
				var f := 900.0 + 300.0 * sin(TAU * 7.0 * t)
				return sin(TAU * f * t) * 0.3 * minf(1.0, (0.5 - t) * 8.0))
		"ui_error":
			return _render(0.16, func(t: float, _rng: RandomNumberGenerator) -> float:
				return signf(sin(TAU * 140.0 * t)) * 0.18 * (1.0 - t / 0.16))
		"ui_back":
			return _render(0.1, func(t: float, _rng: RandomNumberGenerator) -> float:
				return sin(TAU * (420.0 - 1200.0 * t) * t) * 0.35 * (1.0 - t / 0.1))
		"turret_shot":  # sharp crack, low thump, a short mechanical clack of the action
			return _render(0.22, func(t: float, rng: RandomNumberGenerator) -> float:
				var crack := rng.randf_range(-1, 1) * exp(-t * 70.0)
				var thump := sin(TAU * (90.0 + 160.0 * exp(-t * 40.0)) * t) * exp(-t * 22.0) * 0.8
				var ct := t - 0.06
				var clack := (sin(TAU * 2600.0 * ct) * 0.4 + rng.randf_range(-0.3, 0.3)) * exp(-maxf(ct, 0.0) * 120.0) * (1.0 if ct > 0.0 else 0.0)
				return crack * 0.9 + thump + clack * 0.35)
		# 0.14.3 layered gun sounds: a body per gun at the shooter + "shot_tail" (the echo) + impact layers.
		"gun_pistol":  # snappy crack over a mid thump, slide clack
			return _render(0.26, func(t: float, rng: RandomNumberGenerator) -> float:
				var crack := rng.randf_range(-1, 1) * exp(-t * 60.0)
				var thump := sin(TAU * (110.0 + 220.0 * exp(-t * 45.0)) * t) * exp(-t * 18.0) * 0.8
				var ct := t - 0.05
				var clack := (sin(TAU * 3100.0 * ct) * 0.4 + rng.randf_range(-0.3, 0.3)) * exp(-maxf(ct, 0.0) * 140.0) * (1.0 if ct > 0.0 else 0.0)
				return crack + thump + clack * 0.3)
		"gun_rifle":  # supersonic snap, short and hard (full auto)
			return _render(0.16, func(t: float, rng: RandomNumberGenerator) -> float:
				var snap := rng.randf_range(-1, 1) * exp(-t * 110.0) * 1.2
				var body := sin(TAU * (140.0 + 300.0 * exp(-t * 60.0)) * t) * exp(-t * 30.0) * 0.7
				return snap + body)
		"gun_shotgun":  # deep boom with a wide noise blast
			return _render(0.5, func(t: float, rng: RandomNumberGenerator) -> float:
				var blast := rng.randf_range(-1, 1) * exp(-t * 22.0)
				var boom := sin(TAU * (55.0 + 120.0 * exp(-t * 25.0)) * t) * exp(-t * 7.0)
				return blast * 0.9 + boom)
		"gun_sniper":  # whip-crack, heavy boom, long body
			return _render(0.7, func(t: float, rng: RandomNumberGenerator) -> float:
				var whip := rng.randf_range(-1, 1) * exp(-t * 160.0) * 1.3
				var boom := sin(TAU * (48.0 + 200.0 * exp(-t * 30.0)) * t) * exp(-t * 5.0)
				var rumble := rng.randf_range(-1, 1) * exp(-t * 6.0) * 0.25
				return whip + boom + rumble)
		"gun_rocket":  # ignition pop, then the motor's roar rising away
			return _render(0.8, func(t: float, rng: RandomNumberGenerator) -> float:
				var pop := sin(TAU * 90.0 * t) * exp(-t * 25.0)
				var roar := rng.randf_range(-1, 1) * minf(1.0, t * 12.0) * exp(-t * 2.5) * (0.6 + 0.4 * sin(TAU * 31.0 * t))
				return pop * 0.8 + roar * 0.7)
		"shot_tail":  # the shot coming back off walls and containers: dull low-passed slaps that die away
			var lp := [0.0]
			return _render(1.3, func(t: float, rng: RandomNumberGenerator) -> float:
				lp[0] = lp[0] * 0.93 + rng.randf_range(-1, 1) * 0.07
				var slaps := 0.0
				for d: float in [0.09, 0.21, 0.38, 0.6]:
					slaps += exp(-maxf(t - d, 0.0) * 18.0) * (1.0 if t >= d else 0.0) * (1.0 - d)
				return lp[0] * 6.0 * (slaps * 0.6 + exp(-t * 3.0) * 0.4))
		"ricochet":  # a round glancing off: falling whine
			return _render(0.35, func(t: float, rng: RandomNumberGenerator) -> float:
				var f := 2600.0 - 3000.0 * t
				return (sin(TAU * f * t) * 0.5 + rng.randf_range(-0.2, 0.2)) * exp(-t * 9.0) * minf(1.0, t * 200.0))
		"hit_metal":  # round into a car body: inharmonic clang
			return _render(0.4, func(t: float, rng: RandomNumberGenerator) -> float:
				var clang := sin(TAU * 523.0 * t) * 0.4 + sin(TAU * 1371.0 * t) * 0.3 + sin(TAU * 2213.0 * t) * 0.2
				return (clang + rng.randf_range(-1, 1) * exp(-t * 60.0)) * exp(-t * 11.0))
		# 1.0.4 race audio
		"shot_far":  # a shot from far away: the crack gone, a dull thud and the valley rolling it back
			var lpf := [0.0]
			return _render(1.1, func(t: float, rng: RandomNumberGenerator) -> float:
				lpf[0] = lpf[0] * 0.96 + rng.randf_range(-1, 1) * 0.04
				var thud := sin(TAU * (60.0 + 40.0 * exp(-t * 20.0)) * t) * exp(-t * 14.0)
				var roll: float = float(lpf[0]) * 9.0 * exp(-t * 3.5) * (0.6 + 0.4 * sin(TAU * 3.0 * t))
				return thud * 0.7 + roll)
		"whiz":  # a round passing close: a short falling hiss
			return _render(0.22, func(t: float, rng: RandomNumberGenerator) -> float:
				var f := 3200.0 - 9000.0 * t
				var env := sin(PI * clampf(t / 0.22, 0.0, 1.0)) * exp(-t * 6.0)
				return (sin(TAU * maxf(f, 600.0) * t) * 0.35 + rng.randf_range(-1, 1) * 0.5) * env)
		"exhaust_pop":  # 1.0.12: unburnt fuel lighting off in the exhaust on a lift: a sharp low crack
			var st := [0.0, 0.0]
			return _render(0.12, func(t: float, rng: RandomNumberGenerator) -> float:
				var crack := rng.randf_range(-1, 1) * exp(-t * 160.0)
				var body := _reson(st, crack, 170.0, 90.0) * 0.5
				return (crack * 0.7 + body) * minf(1.0, t * 2000.0))
		"blow_off":  # 1.0.12: a turbo's blow-off valve venting on a lift: a bright falling sigh
			var st2 := [0.0, 0.0]
			return _render(0.5, func(t: float, rng: RandomNumberGenerator) -> float:
				var env := minf(1.0, t * 80.0) * exp(-t * 6.5)
				var hiss := _reson(st2, rng.randf_range(-1, 1), 2600.0 - 1400.0 * t, 1500.0)
				return hiss * 0.5 * env * (0.8 + 0.2 * sin(TAU * 28.0 * t)))
		"crash":  # 1.0.19: car into a barrier or a car: a heavy thump, a metal crunch, a rattle of bits
			var cr1 := [0.0, 0.0]
			var cr2 := [0.0, 0.0]
			return _render(0.7, func(t: float, rng: RandomNumberGenerator) -> float:
				var n := rng.randf_range(-1, 1)
				var thump := sin(TAU * (70.0 - 30.0 * t) * t) * exp(-t * 14.0)
				var crunch := (_reson(cr1, n, 900.0, 700.0) * 0.6 + _reson(cr2, n, 2400.0, 900.0) * 0.4) * exp(-t * 9.0)
				var rattle := (n if rng.randf() < 0.05 else 0.0) * 0.4 * exp(-t * 4.0)
				return clampf(thump * 0.9 + crunch + rattle, -1.0, 1.0))
		"crowd_cheer":  # 1.0.17: a stand on its feet: a roar that swells and fades, with whistles
			var c1 := [0.0, 0.0]
			var c2 := [0.0, 0.0]
			return _render(2.4, func(t: float, rng: RandomNumberGenerator) -> float:
				var n := rng.randf_range(-1, 1)
				var env := minf(1.0, t * 3.0) * exp(-maxf(0.0, t - 0.6) * 1.6)
				var roar := _reson(c1, n, 900.0, 900.0) * 0.5 + _reson(c2, n, 2300.0, 1400.0) * 0.25
				var whistle := sin(TAU * (2600.0 + 500.0 * sin(TAU * 1.3 * t)) * t) * 0.08 * maxf(0.0, sin(PI * t / 1.2))
				return (roar + whistle) * env)
		"firework":  # 1.0.17: a burst high up: a soft low boom, then the crackle of sparks
			var lp := [0.0]
			return _render(1.4, func(t: float, rng: RandomNumberGenerator) -> float:
				var n := rng.randf_range(-1, 1)
				lp[0] = lp[0] * 0.96 + n * 0.04
				var boom: float = float(lp[0]) * 9.0 * exp(-t * 7.0)
				var crackle := (n if rng.randf() < 0.035 else 0.0) * 0.6 * clampf((t - 0.15) * 4.0, 0.0, 1.0) * exp(-t * 2.2)
				return boom + crackle)
		"wind_tow":  # air rushing past in a slipstream (looped)
			var w := [0.0, 0.0]
			var wind := _render(2.0, func(t: float, rng: RandomNumberGenerator) -> float:
				w[0] = w[0] * 0.9 + rng.randf_range(-1, 1) * 0.1
				w[1] = w[1] * 0.995 + w[0] * 0.005  # slow gusts
				return w[0] * 2.4 * (0.75 + 0.25 * sin(TAU * 1.5 * t)) + w[1] * 3.0)
			wind.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wind.loop_begin = 0
			wind.loop_end = int(2.0 * RATE)
			return wind
		# 1.0.9 gun actions
		"shotgun_pump":  # fore-end racked back, then slammed forward
			return _render(0.36, func(t: float, rng: RandomNumberGenerator) -> float:
				var back := exp(-maxf(0.0, t - 0.01) * 70.0) * (1.0 if t >= 0.01 else 0.0)
				var slide := rng.randf_range(-1, 1) * 0.25 * (1.0 if t > 0.03 and t < 0.16 else 0.0) * exp(-(t - 0.03) * 12.0)
				var fwd := exp(-maxf(0.0, t - 0.2) * 55.0) * (1.0 if t >= 0.2 else 0.0)
				var ring := sin(TAU * 1500.0 * t) * 0.5 + sin(TAU * 2700.0 * t) * 0.25
				return (back * 0.8 + fwd * 1.1) * (ring + rng.randf_range(-0.45, 0.45)) * 0.6 + slide)
		"bolt_cycle":  # bolt up, back, forward, down: four metallic clicks
			return _render(0.5, func(t: float, rng: RandomNumberGenerator) -> float:
				var v := 0.0
				for c: Array in [[0.02, 0.7, 3200.0], [0.12, 1.0, 2100.0], [0.27, 1.0, 2300.0], [0.38, 0.8, 3600.0]]:
					var ct: float = t - float(c[0])
					if ct >= 0.0:
						v += float(c[1]) * exp(-ct * 95.0) * (sin(TAU * float(c[2]) * ct) * 0.6 + rng.randf_range(-0.4, 0.4))
				return v * 0.6)
		"reload":  # magazine out, magazine in: two metallic clacks
			return _render(0.45, func(t: float, rng: RandomNumberGenerator) -> float:
				var c1 := exp(-maxf(0.0, t - 0.02) * 90.0) * (1.0 if t >= 0.02 else 0.0)
				var c2 := exp(-maxf(0.0, t - 0.3) * 70.0) * (1.0 if t >= 0.3 else 0.0)
				var ring := sin(TAU * 1900.0 * t) * 0.5 + sin(TAU * 3100.0 * t) * 0.3
				return (c1 + c2 * 1.3) * (ring + rng.randf_range(-0.5, 0.5)) * 0.5)
		"ui_tick":
			return _render(0.03, func(t: float, _rng: RandomNumberGenerator) -> float:
				return sin(TAU * 2200.0 * t) * 0.2 * (1.0 - t / 0.03))
		"ui_click":
			return _render(0.05, func(t: float, _rng: RandomNumberGenerator) -> float:
				return sin(TAU * 2200.0 * t) * exp(-t * 80.0) * 0.4)
		"ui_confirm":
			return _render(0.16, func(t: float, _rng: RandomNumberGenerator) -> float:
				var f := 660.0 if t < 0.07 else 990.0
				return sin(TAU * f * t) * exp(-t * 12.0) * 0.4)
	return _render(0.05, func(_t: float, _rng: RandomNumberGenerator) -> float: return 0.0)

## Original "Let's go!" shout for the meme car: a pitched glottal buzz pushed through vowel
## formant filters ("leh" → "ts" hiss → "go-oh"), rising then falling like a hype shout.
## Made here, no sample of anyone; players can swap in their own file (Audio.custom_lets_go).
static func lets_go() -> AudioStreamWAV:
	if _cache.has("lets_go"):
		return _cache.at("lets_go")
	# Segments: [start, end, F1, F2, voiced, noise]
	var segs := [[0.0, 0.06, 400.0, 1200.0, 1.0, 0.0], [0.06, 0.2, 560.0, 1800.0, 1.0, 0.0],
		[0.2, 0.3, 0.0, 0.0, 0.0, 1.0], [0.3, 0.34, 300.0, 900.0, 0.6, 0.3], [0.34, 0.85, 560.0, 900.0, 1.0, 0.0]]
	var state := {"ph": 0.0, "b1": [0.0, 0.0], "b2": [0.0, 0.0], "hp": 0.0}
	var w := _render(0.9, func(t: float, rng: RandomNumberGenerator) -> float:
		var seg: Array = segs[segs.size() - 1]
		for s2: Array in segs:
			if t >= float(s2[0]) and t < float(s2[1]):
				seg = s2
		var f0 := 210.0 + 60.0 * sin(PI * clampf(t / 0.5, 0.0, 1.0)) - 50.0 * clampf((t - 0.5) / 0.4, 0.0, 1.0)
		state["ph"] = fmod(float(state["ph"]) + f0 / RATE, 1.0)
		var buzz := (float(state["ph"]) * 2.0 - 1.0) * float(seg[4])
		var f1 := float(seg[2])
		var f2 := float(seg[3])
		if t > 0.5:  # "go-oh" closes towards "oo"
			f1 = lerpf(f1, 330.0, clampf((t - 0.5) / 0.3, 0.0, 1.0))
		var v := 0.0
		if f1 > 0.0:
			v += _reson(state["b1"], buzz, f1, 90.0) + 0.6 * _reson(state["b2"], buzz, f2, 120.0)
		var hiss := rng.randf_range(-1, 1)
		state["hp"] = hiss - float(state["hp"]) * 0.2
		v += float(seg[5]) * float(state["hp"]) * 0.35
		var env := minf(1.0, t / 0.02) * minf(1.0, (0.9 - t) / 0.12)
		return clampf(v * 0.9 * env, -1.0, 1.0))
	_cache.put("lets_go", w)
	return w

## Two-pole resonator (formant), state = [y1, y2].
static func _reson(st: Array, x: float, freq: float, bw: float) -> float:
	var r := exp(-PI * bw / RATE)
	var c := 2.0 * r * cos(TAU * freq / RATE)
	var y := (1.0 - r) * x + c * float(st[0]) - r * r * float(st[1])
	st[1] = st[0]
	st[0] = y
	return y * 6.0

## Rainforest chorus: insect buzz, a cicada pulse and bird calls, seamless 6 s loop.
static func jungle_ambience() -> AudioStreamWAV:
	if _cache.has("jungle"):
		return _cache.at("jungle")
	const SECONDS := 6.0
	var calls := [[0.4, 1800.0], [1.3, 2600.0], [2.2, 1500.0], [3.5, 2200.0], [4.6, 3000.0], [5.3, 1700.0]]
	var w := _render(SECONDS, func(t: float, rng: RandomNumberGenerator) -> float:
		var buzz := rng.randf_range(-1, 1) * 0.05 * (0.6 + 0.4 * sin(TAU * 0.5 * t))
		var cicada := sin(TAU * 4200.0 * t) * 0.04 * maxf(0.0, sin(TAU * 1.0 / 3.0 * t)) * (0.5 + 0.5 * sin(TAU * 38.0 * t))
		var birds := 0.0
		for c: Array in calls:
			var dt := t - float(c[0])
			if dt > 0.0 and dt < 0.25:  # a two-note whistle
				var f := float(c[1]) * (1.0 + 0.25 * sin(TAU * 9.0 * dt))
				birds += sin(TAU * f * dt) * 0.12 * sin(PI * dt / 0.25)
		return buzz + cicada + birds)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = int(SECONDS * RATE)
	_cache.put("jungle", w)
	return w

## Howling wind: low rumble + a resonant whistle, gusting twice per loop (seamless). Winter, desert.
static func wind_ambience(key: String, strength: float, whistle_hz: float) -> AudioStreamWAV:
	if _cache.has("wind_" + key):
		return _cache.at("wind_" + key)
	const SECONDS := 6.0
	var lp := [0.0]
	var st: Array = [0.0, 0.0]
	var w := _render(SECONDS, func(t: float, rng: RandomNumberGenerator) -> float:
		var n := rng.randf_range(-1, 1)
		lp[0] = lp[0] * 0.97 + n * 0.03
		var gust := 0.55 + 0.45 * sin(TAU * 2.0 / SECONDS * t) * sin(TAU * 1.0 / SECONDS * t + 0.7)
		var whistle := _reson(st, n, whistle_hz * (1.0 + 0.3 * gust), 60.0) * 0.06
		return (lp[0] * 3.0 + whistle) * gust * strength)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = int(SECONDS * RATE)
	_cache.put("wind_" + key, w)
	return w

## Under the sea: deep low-passed rumble, slow surge, and bubbles popping now and then (seamless).
static func ocean_ambience() -> AudioStreamWAV:
	if _cache.has("ocean"):
		return _cache.at("ocean")
	const SECONDS := 6.0
	var lp := [0.0, 0.0]
	var pops := [0.5, 1.1, 1.3, 2.4, 3.2, 3.9, 4.4, 5.5]
	var w := _render(SECONDS, func(t: float, rng: RandomNumberGenerator) -> float:
		lp[0] = lp[0] * 0.985 + rng.randf_range(-1, 1) * 0.015
		lp[1] = lp[1] * 0.985 + lp[0] * 0.015
		var surge := 0.6 + 0.4 * sin(TAU * 1.0 / SECONDS * t)
		var b := 0.0
		for p: float in pops:
			var dt := t - p
			if dt > 0.0 and dt < 0.06:  # a rising "blip"
				b += sin(TAU * (600.0 + 9000.0 * dt) * dt) * 0.08 * (1.0 - dt / 0.06)
		return lp[1] * 14.0 * surge + b)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = int(SECONDS * RATE)
	_cache.put("ocean", w)
	return w

## Space: a deep station drone with slow beating partials and a faint shimmering pad (seamless).
static func space_ambience() -> AudioStreamWAV:
	if _cache.has("space"):
		return _cache.at("space")
	const SECONDS := 6.0
	var w := _render(SECONDS, func(t: float, rng: RandomNumberGenerator) -> float:
		var drone := sin(TAU * 55.0 * t) * 0.08 + sin(TAU * 55.5 * t) * 0.06 + sin(TAU * 82.5 * t) * 0.04
		var pad := (sin(TAU * 440.0 * t) + sin(TAU * 660.0 * t) * 0.7) * 0.012 * (0.5 + 0.5 * sin(TAU * t / SECONDS))
		return drone + pad + rng.randf_range(-1, 1) * 0.004)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = int(SECONDS * RATE)
	_cache.put("space", w)
	return w

## Volcano: a deep earth rumble, slow surges and lava crackle (seamless).
static func volcano_ambience() -> AudioStreamWAV:
	if _cache.has("volcano"):
		return _cache.at("volcano")
	const SECONDS := 6.0
	var lp := [0.0, 0.0]
	var w := _render(SECONDS, func(t: float, rng: RandomNumberGenerator) -> float:
		lp[0] = lp[0] * 0.995 + rng.randf_range(-1, 1) * 0.005
		lp[1] = lp[1] * 0.99 + lp[0] * 0.01
		var surge := 0.6 + 0.4 * sin(TAU * 1.0 / SECONDS * t) * sin(TAU * 2.0 / SECONDS * t)
		var crackle := rng.randf_range(-1, 1) * 0.25 if rng.randf() < 0.002 else 0.0
		return lp[1] * 60.0 * surge + crackle)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = int(SECONDS * RATE)
	_cache.put("volcano", w)
	return w

## Menu music (original): 8 bars at 96 BPM in A minor (Am-F-C-G), a warm detuned pad, a plucked
## arpeggio, sub bass and a soft kick/hat groove. Whole bars, so the loop seam is clean. Pure (no cache
## writes): Audio builds it once on a worker thread.
const MENU_MUSIC_BPM := 96.0
const MENU_MUSIC_BARS := 8
static func build_menu_music() -> AudioStreamWAV:
	var beat := 60.0 / MENU_MUSIC_BPM
	var bar := beat * 4.0
	var seconds := bar * MENU_MUSIC_BARS
	# Chord roots (Hz) per bar and their triads (semitones above the root).
	var roots := [110.0, 87.31, 130.81, 98.0, 110.0, 87.31, 130.81, 98.0]
	var triads := [[0, 3, 7], [0, 4, 7], [0, 4, 7], [0, 4, 7], [0, 3, 7], [0, 4, 7], [0, 4, 7], [0, 4, 7]]
	var arp_order := [0, 1, 2, 1, 0, 2, 1, 2]
	var lp := [0.0]
	var w := _render(seconds, func(t: float, rng: RandomNumberGenerator) -> float:
		var bi := int(t / bar) % MENU_MUSIC_BARS
		var tb := fmod(t, bar)
		var root: float = roots[bi]
		var tri: Array = triads[bi]
		var pad := 0.0
		for st: int in tri:
			var f := root * 2.0 * pow(2.0, st / 12.0)
			pad += sin(TAU * f * t) + sin(TAU * f * 1.004 * t) * 0.7 + sin(TAU * f * 2.0 * t) * 0.15
		var swell := 0.6 + 0.4 * sin(PI * tb / bar)
		var eighth := beat * 0.5
		var step := int(tb / eighth)
		var te := fmod(tb, eighth)
		var note: int = tri[arp_order[step % arp_order.size()]]
		var af := root * 4.0 * pow(2.0, note / 12.0)
		var arp := sin(TAU * af * te) * exp(-te * 9.0) + sin(TAU * af * 2.0 * te) * exp(-te * 14.0) * 0.3
		var bass := sin(TAU * root * 0.5 * t) * (0.7 + 0.3 * exp(-fmod(t, beat * 2.0) * 3.0))
		var tq := fmod(t, beat * 2.0)
		var kick := sin(TAU * 50.0 * tq * (1.0 + 2.0 * exp(-tq * 30.0))) * exp(-tq * 9.0)
		var th := fmod(t + beat * 0.5, beat)
		var hat := rng.randf_range(-1, 1) * exp(-th * 60.0)
		var mix := pad * 0.045 * swell + arp * 0.12 + bass * 0.16 + kick * 0.22 + hat * 0.03
		lp[0] = lp[0] * 0.55 + mix * 0.45  # soften the top end
		return lp[0])
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = int(seconds * RATE)
	return w

## Temple garden: soft breeze, wind-chime notes (pentatonic) and a deep temple bell once a loop.
static func temple_ambience() -> AudioStreamWAV:
	if _cache.has("temple"):
		return _cache.at("temple")
	const SECONDS := 8.0
	var chimes := [[0.6, 1046.5], [1.9, 1318.5], [2.4, 1568.0], [4.1, 1174.7], [5.3, 1396.9], [6.6, 1046.5]]
	var lp := [0.0]
	var w := _render(SECONDS, func(t: float, rng: RandomNumberGenerator) -> float:
		lp[0] = lp[0] * 0.985 + rng.randf_range(-1, 1) * 0.015
		var breeze: float = float(lp[0]) * 4.0 * (0.6 + 0.4 * sin(TAU * t / SECONDS))
		var c := 0.0
		for ch: Array in chimes:
			var dt := t - float(ch[0])
			if dt > 0.0 and dt < 1.5:
				c += sin(TAU * float(ch[1]) * dt) * exp(-dt * 3.0) * 0.05
		var bt := t - 3.0
		var bell: float = (sin(TAU * 98.0 * bt) + sin(TAU * 247.0 * bt) * 0.4) * exp(-bt * 0.9) * 0.12 if bt > 0.0 else 0.0
		return breeze + c + bell)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = int(SECONDS * RATE)
	_cache.put("temple", w)
	return w

## Rain hiss + slow harbor swell, seamless loop (Ambience bus).
static func ambience() -> AudioStreamWAV:
	if _cache.has("ambience"):
		return _cache.at("ambience")
	const SECONDS := 4.0
	var swell_hz := 1.0 / SECONDS  # one swell per loop so the seam lines up
	var lp := [0.0]
	var w := _render(SECONDS, func(t: float, rng: RandomNumberGenerator) -> float:
		lp[0] = lp[0] * 0.92 + rng.randf_range(-1, 1) * 0.08  # low-passed noise: rain on steel
		var swell := 0.5 + 0.5 * sin(TAU * swell_hz * t)
		return lp[0] * 1.6 + sin(TAU * 55.0 * t) * 0.04 * swell)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = int(SECONDS * RATE)
	_cache.put("ambience", w)
	return w

static func _render(seconds: float, fn: Callable) -> AudioStreamWAV:
	var n := int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for i in n:
		var v: float = clampf(fn.call(float(i) / RATE, rng), -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	return s
