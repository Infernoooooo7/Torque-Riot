class_name RedlineScore
## REDLINE's driving music, composed and synthesised here (original): synthwave harmony over drum and
## bass, F minor, 174 bpm, a 16-bar loop in four layers that are recorded to the same length and stacked:
##   cruise  breakbeat, sub bass, warm chords
##   chase   reese bass, sixteenth arpeggio, busier hats
##   nitro   supersaw stabs, noise lifts, ride
##   final   the lead melody, claps, crashes
## Pure functions of the layer name, so each layer is built on its own worker thread.

const RATE := 32000
const LAYERS: Array[String] = ["cruise", "chase", "nitro", "final"]
const STEP := 2759  ## samples in a sixteenth: 174 bpm
const BARS := 16
const STEPS := BARS * 16
const LENGTH := STEP * STEPS
const LEVEL := {"cruise": 0.62, "chase": 0.5, "nitro": 0.5, "final": 0.46}  ## peak of each layer: all four together stay under full scale once mixed
const VERSION := 2  ## bump when the score changes: old caches are ignored
const CACHE := "user://redline_music_v%d_%s.pcm"

## Two bars a chord, as semitones from F1 (43.65 Hz): Fm9, Dbmaj7, Ab, Eb, then Fm, Db, Bbm, Cm.
const ROOTS: Array[int] = [0, -4, 3, -2, 0, -4, 5, -5]
const CHORDS: Array = [[0, 3, 7, 14], [0, 4, 7, 11], [0, 4, 7, 14], [0, 4, 7, 9], [0, 3, 7, 10], [0, 4, 7, 11], [0, 3, 7, 10], [0, 3, 7, 10]]
const F1 := 43.6535

## One bar of drums in sixteenths (velocity 0..9). A two-step break, varied every fourth bar.
const KICK: Array[String] = ["9000000000900000", "9000000000900070", "9000000000900000", "9000007000900000"]
const SNARE: Array[String] = ["0000900000009000", "0000900200009002", "0000900000009000", "0000900203009345"]
const HAT: Array[String] = ["6030603060306030", "6030603060306033", "6030603060306030", "6030603060303333"]
const HAT_FAST := "4356435643564356"
const REESE: Array[String] = ["8000008000800000", "8000008000008080"]
const ARP: Array[int] = [0, 1, 2, 3, 2, 1, 3, 2, 0, 2, 3, 1, 2, 3, 1, 2]
const STAB: Array[String] = ["9000009000009000", "9000009000900900"]
## The lead: [step in the 8-bar phrase, semitones above F4, length in steps]. Second time ends higher.
const LEAD: Array = [[0, 7, 6], [6, 10, 6], [12, 12, 12], [26, 10, 3], [29, 7, 3], [32, 8, 6], [38, 7, 6], [44, 3, 14],
	[64, 10, 6], [70, 12, 6], [76, 15, 12], [90, 14, 3], [93, 12, 3], [96, 10, 10], [106, 7, 6], [112, 5, 14]]

static func freq(semis: float) -> float:
	return F1 * pow(2.0, semis / 12.0)

static func build(layer: String) -> AudioStreamWAV:
	var data := _cached(layer)
	if data.is_empty():
		var l := PackedFloat32Array()
		var r := PackedFloat32Array()
		l.resize(LENGTH)
		r.resize(LENGTH)
		match layer:
			"cruise": _cruise(l, r)
			"chase": _chase(l, r)
			"nitro": _nitro(l, r)
			"final": _final(l, r)
		data = _pack(l, r, float(LEVEL[layer]))
		var f := FileAccess.open(CACHE % [VERSION, layer], FileAccess.WRITE)
		if f != null:  # next time it loads in a moment
			f.store_buffer(data)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = true
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = LENGTH
	return w

static func _cached(layer: String) -> PackedByteArray:
	var path := CACHE % [VERSION, layer]
	if FileAccess.file_exists(path):
		var data := FileAccess.get_file_as_bytes(path)
		if data.size() == LENGTH * 4:
			return data
	return PackedByteArray()

static func clear_cache() -> void:
	for layer in LAYERS:
		DirAccess.remove_absolute(CACHE % [VERSION, layer])

# ---------------------------------------------------------------- layers

static func _cruise(l: PackedFloat32Array, r: PackedFloat32Array) -> void:
	_drums(l, r, KICK, _kick(), 0.9, 0.0)
	_drums(l, r, SNARE, _snare(), 0.8, 0.0)
	_drums(l, r, HAT, _hat(0.035), 0.24, 0.25)
	for c in ROOTS.size():
		var at := c * 32 * STEP
		_sub(l, r, at, freq(ROOTS[c]), 32)
		_pad(l, r, at, c)

static func _chase(l: PackedFloat32Array, r: PackedFloat32Array) -> void:
	var fast: Array[String] = [HAT_FAST]
	_drums(l, r, fast, _hat(0.022), 0.13, -0.35)
	for c in ROOTS.size():
		var saw := _reese(freq(ROOTS[c] + 12), 5)
		for bar in 2:
			_pattern(l, r, REESE[bar], saw, (c * 2 + bar) * 16, 0.5, 0.0)
		var plucks: Array[PackedFloat32Array] = []
		for s: int in CHORDS[c]:
			plucks.append(_pluck(freq(ROOTS[c] + 36 + s)))
		for i in 32:
			var p := plucks[ARP[i % 16] % plucks.size()]
			var at := (c * 32 + i) * STEP
			var pan := 0.45 * sin(i * 0.9)
			_add(l, p, at, 0.2 * (1.0 - pan))
			_add(r, p, at, 0.2 * (1.0 + pan))
			_add(l, p, at + STEP * 3, 0.07 * (1.0 + pan))  # a dotted echo, crossing over
			_add(r, p, at + STEP * 3, 0.07 * (1.0 - pan))

static func _nitro(l: PackedFloat32Array, r: PackedFloat32Array) -> void:
	var ride: Array[String] = ["5000500050005000"]
	_drums(l, r, ride, _hat(0.16), 0.12, 0.4)
	for c in ROOTS.size():
		var left := _saws(c, 0)
		var right := _saws(c, 1)
		for bar in 2:
			_pattern(l, l, STAB[bar], left, (c * 2 + bar) * 16, 0.4, 0.0)
			_pattern(r, r, STAB[bar], right, (c * 2 + bar) * 16, 0.4, 0.0)
	for k in 4:  # a lift into every fourth bar
		var lift := _lift(16)
		_add(l, lift, (k * 4 + 3) * 16 * STEP, 0.3)
		_add(r, lift, (k * 4 + 3) * 16 * STEP + 90, 0.3)

static func _final(l: PackedFloat32Array, r: PackedFloat32Array) -> void:
	var clap_bars: Array[String] = ["0000900000009000"]
	_drums(l, r, clap_bars, _clap(), 0.34, 0.0)
	var crash := _crash()
	for k in 4:
		_add(l, crash, k * 64 * STEP, 0.3)
		_add(r, crash, k * 64 * STEP + 170, 0.3)
	for turn in 2:
		for n: Array in LEAD:
			var semis := int(n[1]) + (9 if turn == 1 and int(n[0]) == 112 else 0)
			var tone := _lead(freq(semis + 36), int(n[2]))
			var at := (turn * 128 + int(n[0])) * STEP
			_add(l, tone, at, 0.34)
			_add(r, tone, at, 0.34)
			_add(l, tone, at + STEP * 3, 0.12)
			_add(r, tone, at + STEP * 6, 0.1)

# ---------------------------------------------------------------- sequencing

static func _drums(l: PackedFloat32Array, r: PackedFloat32Array, bars: Array[String], hit: PackedFloat32Array, gain: float, pan: float) -> void:
	for bar in BARS:
		_pattern(l, r, bars[bar % bars.size()], hit, bar * 16, gain, pan)

## l and r may be the same array (one channel of a stereo part): then it is added once.
static func _pattern(l: PackedFloat32Array, r: PackedFloat32Array, p: String, hit: PackedFloat32Array, first: int, gain: float, pan: float) -> void:
	var once := is_same(l, r)
	for i in 16:
		var v := p.unicode_at(i) - 48
		if v <= 0:
			continue
		var g := gain * v / 9.0
		_add(l, hit, (first + i) * STEP, g * (1.0 - maxf(0.0, pan)))
		if not once:
			_add(r, hit, (first + i) * STEP, g * (1.0 + minf(0.0, pan)))

## Tails wrap round the loop, so it has no seam.
static func _add(to: PackedFloat32Array, x: PackedFloat32Array, at: int, gain: float) -> void:
	var n := x.size()
	var o := at % LENGTH
	if o + n <= LENGTH:
		for i in n:
			to[o + i] += x[i] * gain
	else:
		for i in n:
			to[(o + i) % LENGTH] += x[i] * gain

## Level the layer to its peak and interleave; everything but the drums ducks under the kick upstream.
static func _pack(l: PackedFloat32Array, r: PackedFloat32Array, level: float) -> PackedByteArray:
	var peak := 0.0001
	for i in LENGTH:
		peak = maxf(peak, maxf(absf(l[i]), absf(r[i])))
	var g := 1.6 / peak  # a little soft clipping glues it together
	var k := level * 32767.0 / (1.6 / 1.9)
	var out := PackedByteArray()
	out.resize(LENGTH * 4)
	for i in LENGTH:
		var a := l[i] * g
		var b := r[i] * g
		out.encode_s16(i * 4, int(a / (1.0 + absf(a) * 0.5625) * k))
		out.encode_s16(i * 4 + 2, int(b / (1.0 + absf(b) * 0.5625) * k))
	return out

## How far everything else steps back for the kick, `t` steps into the bar (kicks on 0 and 10).
static func _pump(i: int) -> float:
	var s := float(i % (STEP * 16)) / STEP
	var since := s if s < 10.0 else s - 10.0
	return 1.0 - 0.6 * exp(-since * 1.1)

# ---------------------------------------------------------------- instruments

static func _kick() -> PackedFloat32Array:
	var n := int(RATE * 0.26)
	var x := PackedFloat32Array()
	x.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		ph += TAU * (47.0 + 150.0 * exp(-t * 38.0)) / RATE
		var y := sin(ph) * 1.5 * exp(-t * 9.0) + (0.5 * sin(TAU * 2100.0 * t) * exp(-t * 420.0))
		x[i] = y / (1.0 + absf(y) * 0.5) * minf(1.0, (0.26 - t) * 40.0)
	return x

static func _snare() -> PackedFloat32Array:
	var n := int(RATE * 0.21)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var x := PackedFloat32Array()
	x.resize(n)
	var lp := 0.0
	var hp := 0.0
	for i in n:
		var t := float(i) / RATE
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.62
		hp += (lp - hp) * 0.13
		var y := (lp - hp) * exp(-t * 19.0) * 1.3 + (sin(TAU * 196.0 * t) + 0.6 * sin(TAU * 331.0 * t)) * exp(-t * 30.0) * 0.8
		x[i] = y * minf(1.0, (0.21 - t) * 40.0)
	return x

static func _clap() -> PackedFloat32Array:
	var n := int(RATE * 0.24)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var x := PackedFloat32Array()
	x.resize(n)
	var a := 0.0
	var b := 0.0
	for i in n:
		var t := float(i) / RATE
		a += (rng.randf_range(-1.0, 1.0) - a) * 0.4
		b += (a - b) * 0.12
		var env := exp(-t * 15.0)
		for k: float in [0.0, 0.011, 0.022]:
			if t >= k and t < k + 0.011:
				env = maxf(env, exp(-(t - k) * 160.0) * 1.2)
		x[i] = (a - b) * env * minf(1.0, (0.24 - t) * 40.0)
	return x

static func _hat(decay: float) -> PackedFloat32Array:
	var n := int(RATE * decay * 4.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var x := PackedFloat32Array()
	x.resize(n)
	var p1 := 0.0
	var p2 := 0.0
	for i in n:
		var w := rng.randf_range(-1.0, 1.0)
		var h := w - p1 * 1.2 + p2 * 0.35  # two samples of difference: only the top is left
		p2 = p1
		p1 = w
		x[i] = h * exp(-float(i) / RATE / decay) * minf(1.0, float(n - i) / 60.0)
	return x

static func _crash() -> PackedFloat32Array:
	var n := int(RATE * 1.9)
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	var x := PackedFloat32Array()
	x.resize(n)
	var a := 0.0
	for i in n:
		var w := rng.randf_range(-1.0, 1.0)
		a += (w - a) * 0.35
		x[i] = (w - a) * exp(-float(i) / RATE * 2.4) * minf(1.0, float(n - i) / 400.0)
	return x

## The floor: a sine with a second harmonic so a phone speaker finds it, breathing with the kick.
static func _sub(l: PackedFloat32Array, r: PackedFloat32Array, at: int, f: float, steps: int) -> void:
	var n := steps * STEP
	var ph := 0.0
	var dp := TAU * f / RATE
	for i in n:
		ph += dp
		var s := (i / STEP) % 16
		var gate := 1.0 if s < 6 or (s >= 7 and s < 10) or s >= 11 else 0.25
		var e := minf(1.0, minf(i, n - i) / 300.0) * _pump(at + i) * gate
		var y := (sin(ph) * 0.75 + 0.5 * sin(ph * 2.0) + 0.3 * sin(ph * 3.0) + 0.14 * sin(ph * 5.0)) * 0.36 * e
		l[at + i] += y
		r[at + i] += y

## Warm chord: two detuned soft saws a note, a different pair left and right, opening over two bars.
static func _pad(l: PackedFloat32Array, r: PackedFloat32Array, at: int, c: int) -> void:
	var n := 32 * STEP
	var notes: Array = CHORDS[c]
	var count := notes.size()
	var ph := PackedFloat32Array()
	var dp := PackedFloat32Array()
	for k in count:
		var f := freq(ROOTS[c] + 24 + int(notes[k]))
		for d: float in [0.997, 1.0035]:
			ph.append(fposmod(k * 0.37 + d * 11.0, 1.0))
			dp.append(f * d / RATE)
	var a := 0.0
	var b := 0.0
	for i in n:
		var sl := 0.0
		var sr := 0.0
		for k in count:
			var p := ph[k * 2] + dp[k * 2]
			p -= floorf(p)
			ph[k * 2] = p
			sl += p - 0.5
			p = ph[k * 2 + 1] + dp[k * 2 + 1]
			p -= floorf(p)
			ph[k * 2 + 1] = p
			sr += p - 0.5
		var cut := 0.06 + 0.12 * i / n
		a += (sl - a) * cut
		b += (sr - b) * cut
		var e := minf(1.0, minf(i, n - i) / 1200.0) * _pump(at + i) * 0.55
		l[at + i] += (a + b * 0.35) * e
		r[at + i] += (b + a * 0.35) * e

## Reese: three detuned saws beating against each other behind a closing filter, softly driven.
static func _reese(f: float, steps: int) -> PackedFloat32Array:
	var n := steps * STEP
	var x := PackedFloat32Array()
	x.resize(n)
	var p1 := 0.0
	var p2 := 0.33
	var p3 := 0.71
	var a := 0.0
	var b := 0.0
	var d := f / RATE
	for i in n:
		p1 = fmod(p1 + d * 0.988, 1.0)
		p2 = fmod(p2 + d, 1.0)
		p3 = fmod(p3 + d * 1.013, 1.0)
		var t := float(i) / n
		var cut := 0.05 + 0.16 * exp(-t * 3.0)
		a += ((p1 + p2 + p3 - 1.5) - a) * cut
		b += (a - b) * cut
		var y := b * 2.2
		x[i] = y / (1.0 + absf(y)) * minf(1.0, minf(i / 90.0, (n - i) / 500.0))
	return x

static func _pluck(f: float) -> PackedFloat32Array:
	var n := int(RATE * 0.24)
	var x := PackedFloat32Array()
	x.resize(n)
	var p := 0.0
	var q := 0.4
	var a := 0.0
	for i in n:
		var t := float(i) / RATE
		p = fmod(p + f / RATE, 1.0)
		q = fmod(q + f * 1.006 / RATE, 1.0)
		var w := (p - 0.5) + (0.5 if q < 0.35 else -0.5) * 0.6
		a += (w - a) * (0.08 + 0.5 * exp(-t * 26.0))
		x[i] = a * exp(-t * 14.0) * minf(1.0, minf(i / 40.0, (n - i) / 200.0))
	return x

## A supersaw stab: the chord on six detuned saws; `side` picks the left or right set.
static func _saws(c: int, side: int) -> PackedFloat32Array:
	var n := int(STEP * 4.5)
	var x := PackedFloat32Array()
	x.resize(n)
	for k in 3:
		var f := freq(ROOTS[c] + 36 + int(CHORDS[c][k]))
		for det: float in ([0.991, 1.004] if side == 0 else [0.996, 1.010]):
			var p := fposmod(k * 0.29 + det * 7.0, 1.0)
			var d := f * det / RATE
			for i in n:
				p += d
				p -= floorf(p)
				x[i] += p - 0.5
	var lp := 0.0
	for i in n:
		var t := float(i) / n
		lp += (x[i] - lp) * (0.16 + 0.5 * exp(-t * 5.0))
		x[i] = lp * exp(-t * 2.6) * minf(1.0, minf(i / 60.0, (n - i) / 400.0)) * 0.6
	return x

static func _lift(steps: int) -> PackedFloat32Array:
	var n := steps * STEP
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var x := PackedFloat32Array()
	x.resize(n)
	var a := 0.0
	var b := 0.0
	for i in n:
		var t := float(i) / n
		var cut := 0.03 + 0.5 * t * t
		a += (rng.randf_range(-1.0, 1.0) - a) * cut
		b += (a - b) * cut * 0.3
		x[i] = (a - b) * t * t * minf(1.0, (n - i) / 300.0)
	return x

## The lead: a saw and a hollow square an octave under, gliding vibrato after the note has settled.
static func _lead(f: float, steps: int) -> PackedFloat32Array:
	var n := steps * STEP
	var x := PackedFloat32Array()
	x.resize(n)
	var p := 0.0
	var q := 0.5
	var a := 0.0
	var b := 0.0
	for i in n:
		var t := float(i) / RATE
		var bend := 1.0 + 0.0045 * sin(TAU * 5.6 * t) * clampf(t * 3.0 - 0.4, 0.0, 1.0) - 0.03 * exp(-t * 45.0)
		p = fmod(p + f * bend / RATE, 1.0)
		q = fmod(q + f * bend * 0.5 / RATE, 1.0)
		var w := (p - 0.5) + (0.5 if q < 0.5 else -0.5) * 0.45
		a += (w - a) * 0.42
		b += (a - b) * 0.42
		x[i] = b * minf(1.0, minf(i / 160.0, (n - i) / 900.0)) * (0.75 + 0.25 * exp(-t * 4.0))
	return x
