extends "res://src/redline/world/neon_bay.gd"
## Neon City (2.1) with REDLINE's builders: the fight is on a skyscraper's roof, so the towers round it
## rise from streets far below. Lit fronts, sign boards and holograms, mirrored by the wet roof.
## The roof's own parts (parapet neon, AC units, masts, drones, searchlights) are themes/neon.gd's.

const STREET := -130.0  ## m: the streets below
const NEAREST := 24.0  ## m from the roof's edge to the first fronts
const RINGS := 5
const RING_GAP := 44.0
const PLOT := 36.0  ## m of ring per tower
const SIGN_CHANCE := 0.75

var yard: YardFrame

func raise(frame: YardFrame) -> Dictionary:
	yard = frame
	mast_from = 205.0  # these towers start at the streets below
	facade = shader("facade", {"window_gain": 1.0, "accent_gain": 1.1})
	signs = shader("sign", {"atlas": load(ATLAS), "gain": 1.6})
	for m: ShaderMaterial in [facade, signs]:
		yard.power(m)
	yard.lay_ground("asphalt_track", {})
	yard.fill(Color(0.13, 0.09, 0.2))
	_streets()
	_towers()
	_skyline()
	if yard.track == null:  # a circuit has more of its own to draw
		_holograms()
		_beams_at([Vector2(260, 130), Vector2(-230, -160), Vector2(60, -300)])
	_edge_light()
	_flush()
	return yard.finish()

func gap(p: Vector3, reach: float = 80.0, _over: float = INF) -> float:
	return yard.gap(p, reach)

## The glow of the traffic, far down between the towers.
func _streets() -> void:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var r := yard.half + NEAREST + RINGS * RING_GAP + 700.0
	for e: Vector3 in [Vector3(-r, 0, -r), Vector3(r, 0, -r), Vector3(r, 0, r), Vector3(-r, 0, -r), Vector3(r, 0, r), Vector3(-r, 0, r)]:
		v.append(e + Vector3.UP * STREET)
		c.append(Color(0.05, 0.035, 0.07, 0.6))
	add_mesh(_plain(v, c), RedlineKit.material(), "Streets")

func _towers() -> void:
	var h := yard.half
	for ring in RINGS:
		var r := h + NEAREST + ring * RING_GAP
		var n := maxi(4, int(r * 2.0 / PLOT))
		for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
			var along := Vector3.UP.cross(side)
			var b := Basis(along, Vector3.UP, side)
			for k in n:
				var w := rng.randf_range(20.0, 31.0)
				var d := rng.randf_range(20.0, 28.0)
				var s := ((k + 0.5) / n - 0.5) * 2.0 * r
				var front := side * (r + rng.randf_range(0.0, 7.0)) + along * s
				var top := rng.randf_range(-26.0, 34.0) + ring * 13.0 + (rng.randf_range(20.0, 50.0) if rng.randf() < 0.22 else 0.0)
				var xf := Transform3D(b, front + side * d * 0.5 + Vector3.UP * STREET)
				_tower(xf, w, d, top - STREET, rng.randf_range(0.35, 0.7), ring == 0)
				if ring > 1 or top < 4.0:
					continue
				yard.mirror(front, w, 0.0, minf(top, 38.0), Color(0.1, 0.085, 0.12) * rng.randf_range(0.8, 1.6))
				if rng.randf() < SIGN_CHANCE:
					_sign_on(Transform3D(b, front), w, top)

## A tall sign down the front, or a wide board across it.
func _sign_on(f: Transform3D, w: float, top: float) -> void:
	var out := -f.basis.z * 0.6
	if rng.randf() < 0.55:
		var cell := rng.randi() % 16
		var high := minf(rng.randf_range(16.0, 26.0), top + 10.0)
		var at := f.origin + out + f.basis.x * rng.randf_range(-0.36, 0.36) * w + Vector3.UP * (top - high * 0.5 - 2.0)
		_tall(Transform3D(f.basis * Basis(Vector3.UP, PI) * Basis.from_scale(Vector3(high * 0.25, high, 1.0)), at), cell, 1.2, rng.randf() < 0.1)
		halo(at, 14.0, high * 1.6, SIGN_COLORS[cell] * 0.45)
		yard.mirror(at, 6.0, maxf(0.0, at.y - high * 0.5), at.y + high * 0.5, SIGN_COLORS[cell] * 1.4)
	else:
		var cell := rng.randi() % 8
		var high := rng.randf_range(7.0, 10.0)
		var at := f.origin + out + Vector3.UP * clampf(top - high * 0.8, 3.0, 26.0)
		_wide(Transform3D(f.basis * Basis(Vector3.UP, PI) * Basis.from_scale(Vector3(high * 2.0, high, 1.0)), at), cell, 1.05)
		yard.mirror(at, high * 2.0, maxf(0.0, at.y - high * 0.5), at.y + high * 0.5, BOARD_COLORS[cell] * 1.1)

func _holograms() -> void:
	var h := yard.half
	var k := 0
	for e: Array in [[Vector3(-8.0, 27.0, -h - 14.0), 0.0, 5], [Vector3(h + 14.0, 30.0, 12.0), -PI * 0.5, 2], [Vector3(10.0, 25.0, h + 14.0), PI, 0]]:
		var cell: int = e[2]
		var m := shader("holo", {"gain": 0.8, "atlas": load(ATLAS), "cell": Vector4((cell % 2) * 0.25, (cell / 2) * 0.25, 0.25, 0.25)})
		yard.power(m)
		var q := QuadMesh.new()
		q.size = Vector2(28, 14)
		add_mesh(q, m, "Hologram%d" % k).transform = Transform3D(Basis(Vector3.UP, float(e[1])), e[0])
		yard.mirror(e[0], 24.0, 20.0, 34.0, BOARD_COLORS[cell] * 0.7)
		k += 1

## The parapet's neon, on the roof below it.
func _edge_light() -> void:
	var h := yard.half
	if yard.track != null:
		return
	var i := 0
	for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var along := Vector3.UP.cross(side)
		var c := Color(1.0, 0.15, 0.6) if i % 2 == 0 else Color(0.1, 0.9, 1.0)
		for k in 9:
			yard.pool(side * (h - 1.0) + along * (k / 8.0 - 0.5) * 2.0 * h, 9.0, c * 0.45)
		yard.mirror(side * (h + 1.0), h * 2.0, 0.6, 1.8, c * 0.9)
		i += 1
