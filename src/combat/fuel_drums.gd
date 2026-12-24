class_name FuelDrums
extends Node3D
## Fuel drums in the yard (2.8). The host decides when a group goes off (a bullet, a blast or a car at
## speed) and every peer hears of it as an event: "drum_blow" [group, who set it off] and "drum_ready"
## [group]. They stand at the same places everywhere, so nothing else is sent.

const RULES: DrumRules = preload("res://data/drums.tres")
const NEVER := -1

class Group:
	var pos: Vector3
	var live: bool = true
	var body: StaticBody3D
	var back_tick: int = 0
	var fuse_tick: int = NEVER  ## host: caught in a blast, goes off then
	var by: int = -1

var drums: Array[Group] = []
var _cs: CombatSystem
var _speed: Dictionary = {}  ## kart id -> m/s a tick ago: a crash has already slowed the car when it is noticed

static var _mesh: Mesh

func setup(cs: CombatSystem, points: PackedVector3Array) -> void:
	_cs = cs
	for g in drums:
		g.body.queue_free()
	drums.clear()
	for i in points.size():
		var g := Group.new()
		g.pos = points[i]
		g.body = _make_body(points[i], i)
		drums.append(g)

## Which groups stand, as this peer sees it.
func standing() -> Array:
	return drums.map(func(g: Group) -> bool: return g.live)

## The nearest group standing within `ahead` m in front of `from` and less than `wide` m off that line (-1 = none).
func in_the_way(from: Vector3, dir: Vector3, ahead: float, wide: float) -> int:
	var best := -1
	var near := ahead
	for i in drums.size():
		if not drums[i].live:
			continue
		var to := drums[i].pos - from
		var along := to.x * dir.x + to.z * dir.z
		if along > 0.0 and along < near and absf(to.x * dir.z - to.z * dir.x) < wide:
			near = along
			best = i
	return best

## Nothing but the drums themselves between two places on the ground.
func open_way(from: Vector3, to: Vector3) -> bool:
	return _clear(from, to)

func is_live(i: int) -> bool:
	return i >= 0 and i < drums.size() and drums[i].live

# ------------------------------------------------------------------ host

func host_tick(tick: int) -> void:
	for i in drums.size():
		var g := drums[i]
		if g.live:
			if g.fuse_tick != NEVER and tick >= g.fuse_tick:
				_blow(i, g.by, tick)
		elif tick >= g.back_tick and not _car_near(g.pos, RULES.back_clear):
			_cs.session.emit_event("drum_ready", [i])
	_host_rams(tick)

## A bullet of `by` ended at `to`.
func host_shot(to: Vector3, by: int, tick: int) -> void:
	for i in drums.size():
		if drums[i].live and _flat(to, drums[i].pos) <= RULES.shot_reach:
			_blow(i, by, tick)
			return

## Something else blew up at `at`: groups in reach go off with it.
func host_blast(at: Vector3, radius: float, by: int, tick: int) -> void:
	for g in drums:
		if g.live and g.fuse_tick == NEVER and _flat(at, g.pos) <= radius + RULES.body_radius:
			g.fuse_tick = tick + int(RULES.chain_delay * NetConstants.TICK_RATE)
			g.by = by

func _host_rams(tick: int) -> void:
	for id in _cs.live_karts():
		var k := _cs.kart(id)
		var now := k.get_velocity().length()
		if maxf(now, float(_speed.get(id, 0.0))) >= RULES.ram_speed:
			for i in drums.size():
				if drums[i].live and _flat(k.get_kart_position(), drums[i].pos) <= RULES.ram_reach:
					_blow(i, id, tick)
		_speed[id] = now

func _blow(i: int, by: int, tick: int) -> void:
	var g := drums[i]
	_cs.session.emit_event("drum_blow", [i, by])
	g.back_tick = tick + int(RULES.back_after * NetConstants.TICK_RATE)
	for id in _cs.live_karts():
		var at := _cs.kart(id).get_kart_position()
		if _flat(at, g.pos) <= RULES.blast_radius and _clear(g.pos, at):
			# Whoever drove into them is hurt by the drums, not by themselves.
			_cs.try_hit(id, -1 if id == by and _flat(at, g.pos) <= RULES.ram_reach + 1.0 else by, g.pos)
	host_blast(g.pos, RULES.blast_radius, by, tick)

## No wall or container between the drums and a car (other drums do not count).
func _clear(from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from + Vector3.UP, to + Vector3.UP, CombatSystem.WORLD_MASK)
	var mine: Array[RID] = []
	for g in drums:
		mine.append(g.body.get_rid())
	q.exclude = mine
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _car_near(p: Vector3, reach: float) -> bool:
	for id: int in _cs.session.karts:
		if _flat(_cs.kart(id).get_kart_position(), p) < reach:
			return true
	return false

static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

# ------------------------------------------------------------------ every peer

func apply(kind: String, a: Array) -> void:
	var i := int(a[0])
	if i < 0 or i >= drums.size():
		return
	var g := drums[i]
	g.live = kind == "drum_ready"
	g.fuse_tick = NEVER
	g.body.visible = g.live
	g.body.collision_layer = ArenaBuilder.WORLD_LAYER if g.live else 0
	if not g.live:
		_cs.explosion.emit(g.pos, RULES.blast_radius)

func _make_body(at: Vector3, i: int) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = "Drums%d" % i
	b.collision_layer = ArenaBuilder.WORLD_LAYER
	b.collision_mask = 0
	b.position = at
	b.rotation.y = i * 1.9  # no two groups stand alike
	var shape := CollisionShape3D.new()
	var c := CylinderShape3D.new()
	c.radius = RULES.body_radius
	c.height = RULES.body_height
	shape.shape = c
	shape.position.y = RULES.body_height * 0.5
	b.add_child(shape)
	var mi := MeshInstance3D.new()
	mi.name = "Look"
	if _mesh == null:
		_mesh = CoverKit.fuel_drums()
	mi.mesh = _mesh
	b.add_child(mi)
	add_child(b)
	return b
