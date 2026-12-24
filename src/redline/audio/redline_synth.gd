class_name RedlineSynth
## All of REDLINE's sound effects as pure functions (original synthesis, no samples): full-size engines
## and the race's noises. Safe on worker threads: no shared state. Music is RedlineScore.

const RATE := 32000
const PEAK := 0.88

## Engine loops: recorded at these shares of the rev range. "coast" is the same engine off the throttle.
const LAYERS: Array[String] = ["low", "mid", "high", "coast"]
const LAYER_AT := {"low": 0.1, "mid": 0.45, "high": 0.85, "coast": 0.5}
const ENGINE_SECONDS := 0.8

const CLIPS: Array[String] = ["wind", "nitro_loop", "nitro_hit", "whoosh", "wall", "impact", "thud", "clunk", "squeal", "gravel", "spray", "scrape", "siren", "yelp"]
const LOOPS: Array[String] = ["wind", "nitro_loop", "wall", "squeal", "gravel", "spray", "scrape", "siren", "yelp"]

static func layer_rpm(v: EngineVoice, layer: String) -> float:
	var want := lerpf(v.idle_rpm, v.redline_rpm, float(LAYER_AT[layer]))
	var cycle := maxi(16, roundi(RATE * 120.0 / want))  # whole samples per engine cycle: no drift at the seam
	return RATE * 120.0 / cycle

## One engine layer: exhaust pulses per cylinder through three resonances (body, pipe, bite), a sub at the
## crank's own rate for weight, intake breath between the pulses, and a touch of drive.
static func engine(v: EngineVoice, layer: String) -> AudioStreamWAV:
	var hi := float(LAYER_AT[layer])
	var coast := layer == "coast"
	var cycle := roundi(RATE * 120.0 / layer_rpm(v, layer))
	var cycles := maxi(2, roundi(ENGINE_SECONDS * RATE / cycle))
	var n := cycle * cycles
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(v.display_name + layer)
	var cyl := maxi(1, v.cylinders)
	var gap := float(cycle) / cyl
	var offs := PackedFloat32Array()
	var amps := PackedFloat32Array()
	for c in cyl:
		offs.append(0.0 if c == 0 else rng.randf_range(-v.uneven, v.uneven))
		amps.append(1.0 + rng.randf_range(-0.45, 0.45) * v.rough)
	var rasp := clampf(v.rasp + hi * 0.22 - (0.15 if coast else 0.0), 0.0, 1.0)
	var width := maxi(4, int(gap * (0.5 if coast else 0.3)))
	var ex := PackedFloat32Array()
	ex.resize(n)
	for k in cycles:
		for c in cyl:
			var at := int(k * cycle + (c + offs[c]) * gap)
			var amp := amps[c] * (1.0 + rng.randf_range(-0.14, 0.14) * (v.rough + 0.2))
			for j in width:
				var e := exp(-3.2 * j / width) * (1.0 - exp(-8.0 * j / width))
				ex[posmod(at + j, n)] += amp * e * ((1.0 - rasp) + rasp * rng.randf_range(-1.0, 1.0))
	var fire := EngineSound.firing_hz(layer_rpm(v, layer), v)
	var top := RATE * 0.42
	var body := _resonate(ex, minf(v.body_order * fire, top), v.body_q)
	var pipe := _resonate(ex, clampf(v.body_order * fire * 0.5, 60.0, top), v.body_q * 0.6)
	var edge := _edges(ex)
	var bite := _resonate(edge, clampf(v.body_order * fire * 2.6, 1100.0, 3400.0), 1.3)
	var air := _resonate(edge, 3900.0, 1.1)  # the rasp a phone speaker can actually play
	var crank := TAU / cycle * 2.0  # the crank turns twice a cycle
	var half := cyl * 0.5  # firing order of one bank: the deep note under it all
	var breath := 0.05 + 0.1 * hi
	var out := PackedFloat32Array()
	out.resize(n)
	var last := 0.0
	for pass_i in 2:  # twice round, so the filter's state at the seam is the steady one
		for i in n:
			var sub := sin(crank * half * i) * 0.42 + sin(crank * half * 0.5 * i) * 0.2
			var x := body[i] * 0.8 + pipe[i] * 0.45 + bite[i] * (0.3 if coast else 0.62 + 0.2 * hi) + sub * (0.4 if coast else 0.28)
			x += air[i] * (0.05 if coast else 0.14 + 0.12 * hi)
			x += rng.randf_range(-1.0, 1.0) * breath * absf(body[i]) if not coast else 0.0
			x = x * 1.5 / (1.0 + absf(x * 1.5)) + 0.12 * x * x / (1.0 + x * x)  # driven, a little lopsided: even harmonics
			last += (x - last) * (0.45 if coast else 0.92)
			out[i] = last
	_flatten_dc(out)
	return pack(out, RATE, true)

## Two-pole resonance over a loop, levelled by loudness (not peak, or the ringing body would drown the
## spiky upper bands), run twice round so the seam is silent.
static func _resonate(x: PackedFloat32Array, freq: float, q: float) -> PackedFloat32Array:
	return _level(Band.run(x, freq, freq / maxf(q, 0.4), RATE), 0.5)

## The loop's slope: its low end gone, so the upper bands get only what belongs to them.
static func _edges(x: PackedFloat32Array) -> PackedFloat32Array:
	var n := x.size()
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = x[i] - x[i - 1]  # index -1 wraps round the loop
	return out

static func _level(x: PackedFloat32Array, rms: float) -> PackedFloat32Array:
	var sum := 0.0
	for y in x:
		sum += y * y
	var g := rms / maxf(sqrt(sum / x.size()), 0.00001)
	for i in x.size():
		x[i] *= g
	return x

static func _flatten_dc(x: PackedFloat32Array) -> void:
	var sum := 0.0
	for y in x:
		sum += y
	sum /= x.size()
	for i in x.size():
		x[i] -= sum

static func _noise(n: int, seed_value: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var x := PackedFloat32Array()
	x.resize(n)
	for i in n:
		x[i] = rng.randf_range(-1.0, 1.0)
	return x

static func clip(kind: String) -> AudioStreamWAV:
	var out: PackedFloat32Array
	match kind:
		"wind": out = _wind()
		"nitro_loop": out = _nitro_loop()
		"nitro_hit": out = _nitro_hit()
		"whoosh": out = _whoosh()
		"wall": out = _wall()
		"impact": out = _impact()
		"thud": out = _thud()
		"clunk": out = _clunk()
		"squeal": out = _squeal()
		"gravel": out = _gravel()
		"spray": out = Band.run(_noise(RATE, 21), 3800.0, 4200.0, RATE)
		"scrape": out = _scrape()
		"siren": out = _siren(4.0, 880.0, 300.0)
		"yelp": out = _siren(0.45, 1000.0, 260.0)
	return pack(out, RATE, LOOPS.has(kind))

## A patrol car's horn: one tone sliding up and down once per loop, rounded off so it stays pleasant.
static func _siren(secs: float, middle: float, swing: float) -> PackedFloat32Array:
	var n := roundi(RATE * secs)
	var turns := roundf(middle * secs)  # whole turns per loop: no click at the seam
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := TAU * i / n
		var a := turns * t - swing * secs * cos(t - PI * 0.5)
		out[i] = tanh(1.3 * (sin(a) + 0.34 * sin(2.0 * a + 0.4) + 0.14 * sin(3.0 * a)))
	return Band.run(out, middle, middle * 2.4, RATE)

## Air over the body: a low rush and a thin hiss, both breathing slowly.
static func _wind() -> PackedFloat32Array:
	var n := RATE * 3
	var src := _noise(n, 31)
	var low := Band.run(src, 260.0, 420.0, RATE)
	var mid := Band.run(src, 900.0, 900.0, RATE)
	var high := Band.run(src, 4200.0, 3000.0, RATE)
	for i in n:
		var t := TAU * i / n
		low[i] = low[i] * 0.8 * (1.0 + 0.25 * sin(t * 2.0) + 0.15 * sin(t * 5.0)) + mid[i] * 1.5 * (1.0 + 0.3 * sin(t * 3.0 + 1.0)) + high[i] * 0.6
	return low

## Nitro burning: a torch roar with a deep fluttering floor under it.
static func _nitro_loop() -> PackedFloat32Array:
	var n := RATE * 2
	var src := _noise(n, 32)
	var roar := Band.run(src, 420.0, 520.0, RATE)
	var jet := Band.run(src, 1900.0, 1400.0, RATE)
	var rumble := Band.run(src, 70.0, 45.0, RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := TAU * i / n
		var flutter := 1.0 + 0.22 * sin(t * 46.0) + 0.12 * sin(t * 74.0)
		var x := roar[i] * 1.6 * flutter + jet[i] * 2.4 + rumble[i] * 0.9 + sin(t * 110.0) * 0.1 * flutter + sin(t * 164.0) * 0.06
		out[i] = x * 1.3 / (1.0 + absf(x * 1.3))
	return out

## Nitro lights: a chest thump, then the whoosh climbing away.
static func _nitro_hit() -> PackedFloat32Array:
	var n := int(RATE * 0.9)
	var src := _noise(n, 33)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var a := 0.0
	var b := 0.0
	for i in n:
		var t := float(i) / RATE
		phase += TAU * (38.0 + 90.0 * exp(-t * 16.0)) / RATE
		var cut := clampf(0.04 + t * 0.9, 0.04, 0.55)
		a += (src[i] - a) * cut
		b += (a - b) * cut
		var rush := (a - b * 0.6) * minf(t * 12.0, 1.0) * exp(-t * 3.2)
		var x := sin(phase) * exp(-t * 6.5) * 0.8 + rush * 5.0
		out[i] = x / (1.0 + absf(x) * 0.6) * minf(1.0, (0.9 - t) * 20.0)
	return out

## A car (or a bridge, a tunnel mouth) going past: air that swells, passes and drops.
static func _whoosh() -> PackedFloat32Array:
	var n := int(RATE * 0.62)
	var src := _noise(n, 34)
	var out := PackedFloat32Array()
	out.resize(n)
	var a := 0.0
	var b := 0.0
	for i in n:
		var t := float(i) / n
		var swell := exp(-pow((t - 0.34) / (0.13 if t < 0.34 else 0.24), 2.0))
		var cut := 0.06 + 0.3 * swell * (1.0 - t * 0.7)
		a += (src[i] - a) * cut
		b += (a - b) * 0.02
		out[i] = (a - b) * swell * minf(1.0, (1.0 - t) * 8.0)
	return out

## Air beating off a barrier or posts close by.
static func _wall() -> PackedFloat32Array:
	var n := RATE
	var x := Band.run(_noise(n, 35), 620.0, 700.0, RATE)
	for i in n:
		var beat := 0.5 + 0.5 * sin(TAU * 14.0 * i / n)
		x[i] *= 0.25 + 0.75 * beat * beat * beat
	return x

## Bodywork into a barrier: low slam, crunching panel, a scatter of trim.
static func _impact() -> PackedFloat32Array:
	var n := int(RATE * 0.8)
	var src := _noise(n, 36)
	var crunch := Band.run(src, 850.0, 900.0, RATE)
	var ring := Band.run(src, 2300.0, 130.0, RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 36
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var bits := 0.0
	for i in n:
		var t := float(i) / RATE
		phase += TAU * (46.0 + 70.0 * exp(-t * 22.0)) / RATE
		if rng.randf() < 26.0 / RATE * exp(-t * 2.0):
			bits = rng.randf_range(0.3, 0.9)
		bits *= 0.997
		var x := sin(phase) * exp(-t * 9.0) * 1.2 + crunch[i] * 2.6 * exp(-t * 11.0) + ring[i] * 2.2 * exp(-t * 7.0) + src[i] * bits * 0.16
		out[i] = x / (1.0 + absf(x) * 0.7) * minf(1.0, (0.8 - t) * 20.0)
	return out

## Landing: suspension bottoming out.
static func _thud() -> PackedFloat32Array:
	var n := int(RATE * 0.4)
	var low := Band.run(_noise(n, 37), 180.0, 200.0, RATE)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		phase += TAU * (42.0 + 45.0 * exp(-t * 26.0)) / RATE
		low[i] = (sin(phase) * exp(-t * 11.0) + low[i] * 2.2 * exp(-t * 18.0)) * minf(1.0, (0.4 - t) * 20.0)
	return low

## A gear going in.
static func _clunk() -> PackedFloat32Array:
	var n := int(RATE * 0.11)
	var src := _noise(n, 38)
	for i in n:
		var t := float(i) / RATE
		src[i] = (sin(TAU * 170.0 * t) * exp(-t * 60.0) + src[i] * 0.4 * exp(-t * 140.0) + sin(TAU * 900.0 * t) * 0.2 * exp(-t * 90.0)) * minf(1.0, (0.11 - t) * 60.0)
	return src

## Four full-size tyres sliding: lower and broader than a kart's squeal, howling on two close tones.
static func _squeal() -> PackedFloat32Array:
	var n := int(RATE * 1.5)
	var src := _noise(n, 39)
	var a := Band.run(src, 690.0, 26.0, RATE)
	var b := Band.run(src, 742.0, 30.0, RATE)
	var c := Band.run(src, 1430.0, 90.0, RATE)
	var rub := Band.run(src, 1000.0, 1100.0, RATE)
	for i in n:
		var t := TAU * i / n
		var w := 0.75 + 0.25 * sin(t * 4.0) * sin(t * 11.0)
		a[i] = (a[i] * 6.0 + b[i] * 5.0 + c[i] * 2.0) * w + rub[i] * 0.55
	return a

static func _gravel() -> PackedFloat32Array:
	var n := RATE
	var rng := RandomNumberGenerator.new()
	rng.seed = 40
	var x := PackedFloat32Array()
	x.resize(n)
	for i in n:
		if rng.randf() < 700.0 / RATE:
			var amp := rng.randf_range(0.3, 1.0)
			for j in 50:
				x[(i + j) % n] += amp * exp(-j / 8.0) * rng.randf_range(-1.0, 1.0)
	var ticks := _level(Band.run(x, 1700.0, 2200.0, RATE), 0.4)
	var grind := _level(Band.run(_noise(n, 41), 140.0, 160.0, RATE), 0.4)
	for i in n:
		ticks[i] = ticks[i] + grind[i] * 0.6
	return ticks

static func _scrape() -> PackedFloat32Array:
	var n := RATE
	var src := _noise(n, 42)
	var a := Band.run(src, 780.0, 90.0, RATE)
	var b := Band.run(src, 1870.0, 130.0, RATE)
	var c := Band.run(src, 3300.0, 260.0, RATE)
	var grit := Band.run(src, 1500.0, 2400.0, RATE)
	for i in n:
		var t := TAU * i / n
		a[i] = (a[i] * 2.2 + b[i] * 2.0 + c[i] * 1.2 + grit[i] * 0.6) * (0.7 + 0.3 * sin(t * 17.0) * sin(t * 31.0))
	return a

## Floats to a 16-bit clip, levelled to PEAK so nothing clips.
static func pack(x: PackedFloat32Array, rate: int, loop: bool) -> AudioStreamWAV:
	var peak := 0.0001
	for y in x:
		peak = maxf(peak, absf(y))
	var g := PEAK * 32767.0 / peak
	var data := PackedByteArray()
	data.resize(x.size() * 2)
	for i in x.size():
		data.encode_s16(i * 2, int(x[i] * g))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = x.size()
	return w

## Band-pass over a loop, run twice round so the end meets the start.
class Band:
	static func run(x: PackedFloat32Array, freq: float, bw: float, rate: int) -> PackedFloat32Array:
		var n := x.size()
		var r := exp(-PI * bw / rate)
		var c := 2.0 * r * cos(TAU * freq / rate)
		var rr := r * r
		var g := 1.0 - r
		var y1 := 0.0
		var y2 := 0.0
		var out := PackedFloat32Array()
		out.resize(n)
		for i in n:
			var y := g * x[i] + c * y1 - rr * y2
			y2 = y1
			y1 = y
		for i in n:
			var y := g * x[i] + c * y1 - rr * y2
			y2 = y1
			y1 = y
			out[i] = y
		return out
