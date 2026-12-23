class_name CombatSystem
extends Node3D
## Crates, weapons, projectiles, world entities (mines/decoys/bait), hits, smashes and respawns
## (SPEC §1, §4). The host decides; every change is an event applied identically on host and
## clients through apply_event() (MatchSession.emit_event replicates it). Projectiles move
## analytically from (origin, velocity/target, start tick) so clients simulate them locally.

signal hit_landed(victim: int, attacker: int, plates_left: int)
signal hit_blocked(victim: int)
signal kart_smashed(victim: int, attacker: int)
signal kart_respawned(kart_id: int)
signal weapon_fired(kart_id: int, weapon: StringName, rear: bool)
signal weapon_changed(kart_id: int, weapon: StringName)
signal crate_taken(crate_id: int, kart_id: int, weapon: StringName)
signal explosion(pos: Vector3, radius: float)
signal ghost_stole(ghost: int, killer: int)
signal finished_projectile(pid: int)
signal tick_changed(holder: int)
signal chip_landed(victim: int, attacker: int)
signal shot(kart_id: int, from: Vector3, to: Vector3, impact: int)  ## a straight bullet line (pistol / rivets); impact = SHOT_*
signal shield_pickups_changed  ## a Scrap Pistol rivet that didn't take a plate

const WEAPON_DEFS := {
	&"rivet_spitter": preload("res://data/weapons/rivet_spitter.tres"),
	&"flare_rocket": preload("res://data/weapons/flare_rocket.tres"),
	&"mortar_pod": preload("res://data/weapons/mortar_pod.tres"),
	&"bulwark_plate": preload("res://data/weapons/bulwark_plate.tres"),
	&"overdrive_cell": preload("res://data/weapons/overdrive_cell.tres"),
	&"bait_crate": preload("res://data/weapons/bait_crate.tres"),
	&"slick_can": preload("res://data/weapons/slick_can.tres"),
	&"tar_lobber": preload("res://data/weapons/tar_lobber.tres"),
	&"magnet_pulse": preload("res://data/weapons/magnet_pulse.tres"),
	&"tick_charge": preload("res://data/weapons/tick_charge.tres"),
	# Race crate guns (0.12.2): only in pools that name them (ModeDef.crate_pool), never in "all".
	&"gun_pistol": preload("res://data/weapons/gun_pistol.tres"),
	&"gun_rifle": preload("res://data/weapons/gun_rifle.tres"),
	&"gun_shotgun": preload("res://data/weapons/gun_shotgun.tres"),
	&"gun_sniper": preload("res://data/weapons/gun_sniper.tres"),
	&"gun_rocket": preload("res://data/weapons/gun_rocket.tres"),
}
const BEHAVIOURS := {
	&"rivet_spitter": preload("res://src/combat/weapons/rivet_spitter.gd"),
	&"flare_rocket": preload("res://src/combat/weapons/flare_rocket.gd"),
	&"mortar_pod": preload("res://src/combat/weapons/mortar_pod.gd"),
	&"bulwark_plate": preload("res://src/combat/weapons/bulwark_plate.gd"),
	&"overdrive_cell": preload("res://src/combat/weapons/overdrive_cell.gd"),
	&"bait_crate": preload("res://src/combat/weapons/bait_crate.gd"),
	&"slick_can": preload("res://src/combat/weapons/slick_can.gd"),
	&"tar_lobber": preload("res://src/combat/weapons/tar_lobber.gd"),
	&"magnet_pulse": preload("res://src/combat/weapons/magnet_pulse.gd"),
	&"tick_charge": preload("res://src/combat/weapons/tick_charge.gd"),
	&"gun_pistol": preload("res://src/combat/weapons/gun.gd"),
	&"gun_rifle": preload("res://src/combat/weapons/gun.gd"),
	&"gun_shotgun": preload("res://src/combat/weapons/gun.gd"),
	&"gun_sniper": preload("res://src/combat/weapons/gun.gd"),
	&"gun_rocket": preload("res://src/combat/weapons/gun_rocket.gd"),
}
## HUD colours by gun rarity (0.12.2).
const RARITY_COLORS := Rarity.COLORS
const MAGNET_PULL := 14.0  ## m/s² towards a vortex centre
const TICK_PASS_COOLDOWN_TICKS := 30
const TICK_BLAST_RADIUS := 3.0
const KART_HIT_RADIUS := 1.0  ## m, projectile vs kart
const DECOY_ABSORB_RADIUS := 1.2  ## m: a diverted rocket within this of its decoy is caught
const RAM_DISTANCE := 1.4  ## m between ball centres
const RAM_COOLDOWN_TICKS := 30
const WORLD_MASK := 1

var session: MatchSession
var mode: ModeDef
var is_host: bool = false
var hulls: Dictionary = {}  ## kart_id -> Hull
var crates: Dictionary = {}  ## crate_id -> {"pos": Vector3, "active": bool, "respawn": float, "node": Node3D}
var projectiles: Dictionary = {}  ## id -> Projectile
var entities: Dictionary = {}  ## id -> WorldEntity
var rng := RandomNumberGenerator.new()
var enabled_weapons: Array[StringName] = []
var round_over: bool = false
## Last projectile end: where the host said it stopped vs where this peer's own simulation of the
## proj_add data puts it at that host tick (LAN sync check).
var last_proj_end: Dictionary = {}
## Tick Charge: holder kart id (-1 none), who threw it, host tick it explodes.
var tick_holder: int = -1
var tick_owner: int = -1
var tick_expire: int = 0
var _tick_pass_ok_at: int = 0
var _tick_touching: Dictionary = {}  ## karts touching the holder last tick
var _strip_inside: Dictionary = {}  ## "kart:zone" -> true (boost on entry only)
## Global handling modifiers from Harbor Shifts (rain).
var env_grip_mult: float = 1.0
var env_wet: float = 0.0  ## 0..1 water on the ground (Kart.wet)

var _next_id: int = 1
var _prev_fire: Dictionary = {}  ## kart_id -> bool
var _auto_armed: Dictionary = {}  ## kart_id -> this held press may keep the pistol firing
var _fire_buffer: Dictionary = {}  ## kart_id -> last tick a recent Fire press may still fire
var _ram_cooldown: Dictionary = {}  ## "a:b" -> tick

## `weapons`: null = all weapons; an explicit list (possibly empty = crates off) from the lobby.
func setup(p_session: MatchSession, p_mode: ModeDef, host: bool, seed_value: int, weapons: Variant) -> void:
	_shield_rng.seed = seed_value + 11
	session = p_session
	mode = p_mode
	is_host = host
	rng.seed = seed_value
	enabled_weapons.clear()
	if weapons == null:
		for w: StringName in WEAPON_DEFS:
			if not (WEAPON_DEFS[w] as WeaponDef).gun:  # guns only where a mode's pool names them
				enabled_weapons.append(w)
	else:
		for w in weapons:
			if WEAPON_DEFS.has(StringName(w)):
				enabled_weapons.append(StringName(w))

## Always-available sidearm when the crate slot is empty (owner play-test: a Fire button that
## does nothing reads as broken). Not in the crate pool; host-owned cooldown = def.duration.
const SIDEARM_ID := &"scrap_pistol"
const SIDEARM_DEF: WeaponDef = preload("res://data/weapons/scrap_pistol.tres")
var _sidearm_ready: Dictionary = {}  ## kart id -> tick the pistol can fire again
const SIDEARM_BEHAVIOUR := preload("res://src/combat/weapons/scrap_pistol.gd")
const CHIP_WINDOW_S := 5.0  ## pistol chips older than this are forgotten

## Pistol rivets per plate: the weapon's own count unless the mode raises it (Race: the pack behind
## would otherwise shred whoever leads with the always-loaded pistol).
func chips_per_plate() -> int:
	return mode.sidearm_hits_per_plate if mode.sidearm_hits_per_plate > 0 else SIDEARM_DEF.count

## Health bar 0..1: plates and pistol chips (every peer computes it the same way).
func health(kart_id: int) -> float:
	var h := hull(kart_id)
	if h == null or h.smashed or h.max_plates <= 0:
		return 0.0
	var per := chips_per_plate()
	var now := session.tick if is_host else int(session.display_host_tick())
	var chips := h.chips if now - h.chip_tick <= int(CHIP_WINDOW_S * NetConstants.TICK_RATE) else 0
	return clampf(float(h.plates * per - chips) / float(h.max_plates * per), 0.0, 1.0)

## Straight bullet line for every peer to draw (pistol / Rivet Spitter): muzzle to hit or full range.
const SHOT_MISS := 0  ## the round flew to full range
const SHOT_WALL := 1  ## stopped by the world (sparks + dust)
const SHOT_KART := 2  ## hit a car (metal sparks)

func emit_shot(kart_id: int, from: Vector3, to: Vector3, impact: int = SHOT_MISS) -> void:
	session.emit_event("shot", [kart_id, from, to, impact])

# ---------------------------------------------------------------- turret spread (host)
var _bloom: Dictionary = {}  ## kart_id -> extra spread (deg) from recent shots

## Current spread half-angle (deg) of the turret on `kart_id`: base + bloom + a moving penalty.
func spread_deg(kart_id: int) -> float:
	var d := SIDEARM_DEF
	var moving := 0.0
	if session.karts.has(kart_id):
		var k := kart(kart_id)
		moving = clampf(absf(k.get_speed()) / maxf(0.1, k.tuning.max_speed), 0.0, 1.0) * d.spread_move
	return d.spread_base + float(_bloom.get(kart_id, 0.0)) + moving

var _bloom_tick: Dictionary = {}  ## kart_id -> tick of the last turret shot

func add_bloom(kart_id: int) -> void:
	_bloom_tick[kart_id] = session.tick
	_bloom[kart_id] = minf(SIDEARM_DEF.spread_max, float(_bloom.get(kart_id, 0.0)) + SIDEARM_DEF.spread_per_shot)

# ---------------------------------------------------------------- shield pickups (every 12 s)
var shield_pickups: Dictionary = {}  ## id -> Node3D
var _shield_timer: float = 0.0
var _shield_rng := RandomNumberGenerator.new()
const SHIELD_JITTER := 3.0  ## m around a waypoint
const SHIELD_COLOR := Color(0.25, 0.85, 1.0)

func _host_shield_pickups(delta: float) -> void:
	_shield_timer += delta
	if _shield_timer >= mode.shield_pickup_interval:
		_shield_timer = 0.0
		if shield_pickups.size() < mode.shield_pickup_max:
			var pts := session.arena.get_waypoints()
			var p := pts[_shield_rng.randi_range(0, pts.size() - 1)]
			host_spawn_shield(p + Vector3(_shield_rng.randf_range(-SHIELD_JITTER, SHIELD_JITTER), 0,
				_shield_rng.randf_range(-SHIELD_JITTER, SHIELD_JITTER)))
	for sid: int in shield_pickups.keys():
		var at := (shield_pickups[sid] as Node3D).global_position
		for id in live_karts():
			var kp := kart(id).get_kart_position()
			if Vector2(kp.x - at.x, kp.z - at.z).length() <= mode.shield_pickup_radius:
				host_take_shield(sid, id)
				break

func host_spawn_shield(at: Vector3) -> void:
	session.emit_event("shield_spawn", [new_id(), ground_at(at)])

func host_take_shield(sid: int, kart_id: int) -> void:
	if shield_pickups.has(sid):
		session.emit_event("shield_take", [sid, kart_id])

## Cyan shield pickup: a spinning hex token with a light beam (green beams = weapons, cyan = shield).
func _add_shield_pickup(sid: int, at: Vector3) -> void:
	var root := Node3D.new()
	root.name = "ShieldPickup%d" % sid
	add_child(root)
	root.global_position = at
	var token := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.45
	cyl.bottom_radius = 0.45
	cyl.height = 0.12
	cyl.radial_segments = 6
	var m := StandardMaterial3D.new()
	m.albedo_color = SHIELD_COLOR
	m.emission_enabled = true
	m.emission = SHIELD_COLOR
	m.emission_energy_multiplier = 2.5
	cyl.material = m
	token.mesh = cyl
	token.position.y = CRATE_HOVER + 0.2
	token.rotation_degrees.x = 90.0
	root.add_child(token)
	var beam := MeshInstance3D.new()
	var bc := CylinderMesh.new()
	bc.top_radius = CRATE_BEAM_RADIUS
	bc.bottom_radius = CRATE_BEAM_RADIUS
	bc.height = CRATE_BEAM_HEIGHT
	bc.radial_segments = 8
	bc.cap_top = false
	bc.cap_bottom = false
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bm.albedo_color = Color(SHIELD_COLOR, 0.22)
	bc.material = bm
	beam.mesh = bc
	beam.position.y = CRATE_BEAM_HEIGHT * 0.5
	root.add_child(beam)
	var tw := token.create_tween().set_loops()
	tw.tween_property(token, "rotation:y", TAU, 2.0).from(0.0)
	shield_pickups[sid] = root
	shield_pickups_changed.emit()

## Host: a pistol rivet hit `victim`. Every SIDEARM_DEF.count chips (within the window) = one hit.
func pistol_chip(victim: int, attacker: int, tick: int, amount: int = 1) -> void:
	var h := hull(victim)
	if h == null or h.smashed or round_over or not session.mode.allows_damage(attacker, victim):
		return
	if h.is_shielded():
		session.emit_event("blocked", [victim])
		return
	if h.shield_hp > 0.0:  # the shield bar soaks rivets first
		session.emit_event("shield_hp", [victim, maxf(0.0, h.shield_hp - float(amount) / chips_per_plate())])
		return
	var count := (h.chips if tick - h.chip_tick <= int(CHIP_WINDOW_S * NetConstants.TICK_RATE) else 0) + amount
	if count >= chips_per_plate():
		try_hit(victim, attacker, kart(attacker).get_kart_position())
		return
	session.emit_event("chip", [victim, attacker, count, tick])

# ======================================================================= aim assist

## Aim assist (lobby option "aim_assist"; people only, bots aim for themselves). Retuned for thumbs
## on a phone (owner, 2026-12-16; numbers in ModeDef):
## - Wide but weighted: rivals out to aim_assist_wide_deg off the fire line can be locked, and the
##   one nearest your crosshair line wins (score: angle in aim_assist_deg units, plus up to
##   aim_assist_dist_weight for distance), not simply the nearest car.
## - Sticky: track_assist() keeps each player's lock once per tick. Another rival takes it only by
##   scoring aim_assist_switch_margin better; a lock whose rival slips out of the wide cone lingers
##   out to aim_assist_stick_deg for aim_assist_stick_time, then lets go.
## - Fair: a wall between you breaks a lock at once; forward fire never locks anything beside or
##   behind you (rear fire looks only behind); only the host's lock moves a shot (deterministic, no
##   RNG). A client tracks its own lock the same way, for its crosshair only.
## Projectiles lead their rival by the real flight time (BaseWeapon.aim / intercept_time).
const ASSIST_MAX_DEG := 80.0  ## hard cap on every assist cone and lead, whatever the data says
const ASSIST_EPSILON := 0.001

class AssistLock:
	var target: int = -1
	var rear: bool = false  ## the fire direction this lock belongs to (a lock never carries over)
	var hold_until: int = 0  ## tick a lock whose rival left the wide cone may linger until

var _assist_locks: Dictionary = {}  ## kart id -> AssistLock

## The rival a shot from `kart_id` (forward, or behind with `rear`) bends toward right now, or -1.
## Read-only: the held lock while it still holds, else the plain best pick. The HUD crosshair and the
## roof turret show the same kart.
func assist_target(kart_id: int, rear: bool = false) -> int:
	if not _assist_on(kart_id):
		return -1
	var lock: AssistLock = _assist_locks.get(kart_id)
	if lock != null and lock.rear == rear and lock.target != -1 and _assist_holds(kart_id, lock.target, rear):
		return lock.target
	return _assist_pick(kart_id, rear)

## Once per tick per person (host: every kart, before fire checks; a client: its own kart, for the
## crosshair): keep, switch or drop that kart's lock.
func track_assist(kart_id: int, rear: bool, tick: int) -> void:
	if not _assist_on(kart_id):
		_assist_locks.erase(kart_id)
		return
	var lock: AssistLock = _assist_locks.get(kart_id)
	if lock == null or lock.rear != rear:
		lock = AssistLock.new()
		lock.rear = rear
		_assist_locks[kart_id] = lock
	var hold_ticks := roundi(mode.aim_assist_stick_time * NetConstants.TICK_RATE)
	var held_score := INF
	if lock.target != -1:
		var off := _assist_off_deg(kart_id, lock.target, rear)
		if off <= _assist_wide_deg():
			lock.hold_until = tick + hold_ticks
		if tick <= lock.hold_until and _assist_holds(kart_id, lock.target, rear):
			held_score = _assist_score(kart_id, lock.target, off)
		else:
			lock.target = -1
	var best := _assist_pick(kart_id, rear)
	if best == -1 or best == lock.target:
		return
	var best_score := _assist_score(kart_id, best, _assist_off_deg(kart_id, best, rear))
	if lock.target == -1 or best_score + mode.aim_assist_switch_margin < held_score:
		lock.target = best
		lock.hold_until = tick + hold_ticks

func _assist_on(kart_id: int) -> bool:
	if not mode.aim_assist or not session.karts.has(kart_id):
		return false
	var h := hull(kart_id)
	if h == null or h.smashed:
		return false
	return int(session.owners.get(kart_id, MatchSession.BOT_OWNER)) != MatchSession.BOT_OWNER

func _assist_wide_deg() -> float:
	return clampf(mode.aim_assist_wide_deg, 0.0, ASSIST_MAX_DEG)

func _assist_stick_deg() -> float:
	return clampf(mode.aim_assist_stick_deg, _assist_wide_deg(), ASSIST_MAX_DEG)

## Degrees between the fire line and a rival that could be locked (alive, fair game, in range), or INF.
func _assist_off_deg(kart_id: int, target: int, rear: bool) -> float:
	if target == kart_id or not session.karts.has(target) or not session.mode.allows_damage(kart_id, target):
		return INF
	var h := hull(target)
	if h == null or h.smashed:
		return INF
	var k := kart(kart_id)
	var to := kart(target).get_kart_position() - k.get_kart_position()
	var flat := Vector3(to.x, 0.0, to.z)
	if to.length() > mode.aim_assist_range or flat.length() < ASSIST_EPSILON:
		return INF
	return rad_to_deg(flat.angle_to(-k.forward_dir() if rear else k.forward_dir()))

## Lower is better: the angle off your line (in core-cone widths) counts most, distance a little.
func _assist_score(kart_id: int, target: int, off_deg: float) -> float:
	var d := kart(target).get_kart_position().distance_to(kart(kart_id).get_kart_position())
	return off_deg / maxf(mode.aim_assist_deg, ASSIST_EPSILON) \
		+ mode.aim_assist_dist_weight * d / maxf(mode.aim_assist_range, ASSIST_EPSILON)

## Nothing solid between the two karts (muzzle height to muzzle height).
func _assist_clear(kart_id: int, target: int) -> bool:
	var up := Vector3.UP * BaseWeapon.MUZZLE_HEIGHT
	var q := PhysicsRayQueryParameters3D.create(kart(kart_id).get_kart_position() + up,
		kart(target).get_kart_position() + up, WORLD_MASK)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

## A held lock still holds: its rival is in range, within the stick cone, and in clear view.
func _assist_holds(kart_id: int, target: int, rear: bool) -> bool:
	return _assist_off_deg(kart_id, target, rear) <= _assist_stick_deg() and _assist_clear(kart_id, target)

## Best rival in the wide cone in clear view (lowest score; ties by kart id), or -1. Raycasts only as
## far down the ranking as it has to.
func _assist_pick(kart_id: int, rear: bool) -> int:
	var ranked: Array = []  ## [score, kart id]
	for id in live_karts():
		var off := _assist_off_deg(kart_id, id, rear)
		if off <= _assist_wide_deg():
			ranked.append([_assist_score(kart_id, id, off), id])
	ranked.sort_custom(func(x: Array, y: Array) -> bool:
		return float(x[0]) < float(y[0]) or (float(x[0]) == float(y[0]) and int(x[1]) < int(y[1])))
	for r: Array in ranked:
		if _assist_clear(kart_id, int(r[1])):
			return int(r[1])
	return -1

static func weapon_def(id: StringName) -> WeaponDef:
	if id == SIDEARM_ID:
		return SIDEARM_DEF
	return WEAPON_DEFS.get(id) as WeaponDef

## Weighted random weapon (SPEC §4: rarity-weighted, seeded on the host).
static func roll_weapon(generator: RandomNumberGenerator, pool: Array[StringName]) -> StringName:
	var total := 0.0
	for w in pool:
		total += (WEAPON_DEFS[w] as WeaponDef).rarity_weight
	var r := generator.randf() * total
	for w in pool:
		r -= (WEAPON_DEFS[w] as WeaponDef).rarity_weight
		if r <= 0.0:
			return w
	return pool[-1]

func new_id() -> int:
	_next_id += 1
	return _next_id

# ======================================================================= registration

func register_kart(kart_id: int) -> void:
	var h := Hull.new()
	h.mag_size = SIDEARM_DEF.magazine
	h.reset(mode.hull_plates)
	hulls[kart_id] = h

func unregister_kart(kart_id: int) -> void:
	hulls.erase(kart_id)
	_prev_fire.erase(kart_id)
	_fire_buffer.erase(kart_id)
	_auto_armed.erase(kart_id)
	_bloom.erase(kart_id)
	_bloom_tick.erase(kart_id)
	_assist_locks.erase(kart_id)

func add_crate_points(points: PackedVector3Array) -> void:
	if enabled_weapons.is_empty():
		return  # every weapon switched off in the lobby: no crates
	for i in points.size():
		crates[i] = {"pos": points[i], "active": true, "respawn": 0.0, "node": _make_crate_visual(points[i], false)}

func hull(kart_id: int) -> Hull:
	return hulls.get(kart_id) as Hull

func kart(kart_id: int) -> Kart:
	return session.karts.get(kart_id) as Kart

func live_karts() -> Array[int]:
	var out: Array[int] = []
	for id: int in session.karts:
		var h := hull(id)
		if h != null and not h.smashed:
			out.append(id)
	return out

# ======================================================================= host tick

## Host: called once per physics tick after inputs were assigned.
func host_tick(frames: Dictionary, tick: int, delta: float) -> void:
	if round_over:
		return
	var rest_ticks := int(SIDEARM_DEF.spread_recover_delay * NetConstants.TICK_RATE)
	for id: int in _bloom.keys():
		if tick - int(_bloom_tick.get(id, -9999)) > rest_ticks:  # settles once the trigger rests
			_bloom[id] = maxf(0.0, float(_bloom[id]) - SIDEARM_DEF.spread_recover * delta)
	tick_hulls(delta)
	for id: int in hulls:
		var h: Hull = hulls[id]
		if h.smashed and not h.eliminated and h.respawn_left <= 0.0 and session.karts.has(id):
			if session.mode.can_respawn(id):
				_host_respawn(id)
			else:
				session.emit_event("eliminated", [id])
	_host_ghost_steals()
	_host_shield_pickups(delta)
	_host_surfaces(tick)
	_host_magnets(tick)
	_host_tick_charge(tick)
	for id: int in frames:
		track_assist(id, (frames[id] as InputFrame).rear_modifier, tick)
	for id: int in frames:
		_host_fire_check(id, frames[id] as InputFrame, tick)
	_host_crates(delta)
	_host_projectiles(tick)
	_host_entities(tick)
	_host_rams(tick)

## Shield/respawn timers run on every peer (clients only display them; respawn itself is an event).
func tick_hulls(delta: float) -> void:
	for id: int in hulls:
		(hulls[id] as Hull).tick(delta)

func _host_fire_check(id: int, f: InputFrame, tick: int) -> void:
	var pressed := f.fire
	var was: bool = _prev_fire.get(id, false)
	_prev_fire[id] = pressed
	var edge := pressed and not was
	var h := hull(id)
	if h == null or h.smashed or not session.karts.has(id) or session.mode.fire_locked(id):
		_fire_buffer.erase(id)
		return
	var weapon := h.weapon
	var gun_def := weapon_def(weapon) if weapon != &"" else null
	if gun_def != null and gun_def.gun:
		# A crate gun in the turret (0.12.2): its own cadence, full auto if it has it, until it's dry.
		if edge:
			_fire_buffer[id] = tick + int(round(mode.fire_buffer_time * NetConstants.TICK_RATE))
			_auto_armed[id] = true
		var gun_held := pressed and gun_def.automatic and bool(_auto_armed.get(id, false))
		if not gun_held and tick > int(_fire_buffer.get(id, -1)):
			return
		if tick < int(_sidearm_ready.get(id, 0)) or h.gun_ammo <= 0:
			return
		_sidearm_ready[id] = tick + int(round(gun_def.duration * NetConstants.TICK_RATE))
	elif weapon != &"":
		if not edge:
			return  # crate items: one use per fresh press (a held or buffered pistol press never spends one)
		_auto_armed[id] = false  # the press that used the item must not roll on into pistol fire
	else:
		# Pistol: a fresh press stays wanted for a moment (fires when the cooldown ends), and
		# holding Fire keeps it shooting at its own cadence (full auto).
		if edge:
			_fire_buffer[id] = tick + int(round(mode.fire_buffer_time * NetConstants.TICK_RATE))
		if edge:
			_auto_armed[id] = true  # full auto only from a press that started on the pistol
		var auto_held := pressed and SIDEARM_DEF.automatic and bool(_auto_armed.get(id, false))
		if not auto_held and tick > int(_fire_buffer.get(id, -1)):
			return
		if not mode.sidearm or tick < int(_sidearm_ready.get(id, 0)) or h.ammo <= 0:
			return  # off, between rounds, or reloading (a buffered press waits)
		weapon = SIDEARM_ID
		_sidearm_ready[id] = tick + int(round(SIDEARM_DEF.duration * NetConstants.TICK_RATE))
	_fire_buffer.erase(id)
	if weapon == &"tick_charge" and tick_holder != -1:
		return  # one live Tick Charge at a time: keep it for later
	var seed_value := rng.randi()
	session.emit_event("fired", [id, weapon, f.rear_modifier, seed_value, tick])
	var behaviour: GDScript = SIDEARM_BEHAVIOUR if weapon == SIDEARM_ID else BEHAVIOURS[weapon]
	behaviour.call("fire", self, id, weapon_def(weapon), f.rear_modifier, seed_value, tick)

func _host_crates(delta: float) -> void:
	# 1.0.27 perf: the karts that could take a crate (alive, empty-handed) once per tick, not per crate.
	var takers: Array[int] = []
	var at := PackedVector3Array()
	for id in live_karts():
		if hull(id).weapon == &"":
			takers.append(id)
			at.append(kart(id).get_kart_position())
	var reach := mode.crate_pickup_radius * mode.crate_pickup_radius
	for cid: int in crates:
		var c: Dictionary = crates[cid]
		if not c["active"]:
			c["respawn"] = float(c["respawn"]) - delta
			if float(c["respawn"]) <= 0.0:
				session.emit_event("crate_ready", [cid])
			continue
		var pos: Vector3 = c["pos"]
		for k in takers.size():
			if at[k].distance_squared_to(pos) <= reach:
				var id := takers[k]
				session.emit_event("crate_taken", [cid, id, roll_weapon(rng, enabled_weapons)])
				takers.remove_at(k)  # now holding a weapon: no second crate this tick
				at.remove_at(k)
				break

func _host_projectiles(tick: int) -> void:
	for pid: int in projectiles.keys():
		if not projectiles.has(pid):
			continue
		var p: Projectile = projectiles[pid]
		if p.kind == Projectile.Kind.ROCKET:
			_maybe_home_on_decoy(p, tick)
		var a := p.pos_at(float(tick - 1))
		var b := p.pos_at(float(tick))
		if p.kind == Projectile.Kind.SHELL:
			if tick >= p.end_tick():
				_explode(p, p.target, tick)
			continue
		# Rocket: a decoy it was diverted to absorbs it (no damage), then karts, world, range.
		if p.decoy_id != -1 and entities.has(p.decoy_id):
			var dpos: Vector3 = (entities[p.decoy_id] as WorldEntity).pos + Vector3.UP * BaseWeapon.MUZZLE_HEIGHT
			if _segment_point_distance(a, b, dpos) <= DECOY_ABSORB_RADIUS:
				# End where the rocket actually is (closest point of this tick's path), not at the
				# decoy's centre: that's where every peer draws it burst.
				session.emit_event("proj_end", [pid, _segment_closest_point(a, b, dpos), true, tick])
				continue
		var hit_id := _segment_hits_kart(a, b, p.owner)
		if hit_id != -1 and p.sticky:
			session.emit_event("proj_end", [pid, b, false, tick])
			if tick_holder == -1:
				attach_tick(hit_id, p.owner, tick)
			continue
		if hit_id != -1:
			var victim := hull(hit_id)
			var from_behind := _is_from_behind(hit_id, a)
			if victim.reflect_ready and victim.rear_shield_left > 0.0 and from_behind:
				session.emit_event("reflected", [hit_id])
				session.emit_event("proj_redirect", [pid, b, -p.velocity, tick, hit_id])
				continue
			_explode(p, b, tick)
			continue
		var space := get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(a, b, WORLD_MASK)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			_explode(p, hit["position"], tick)
			continue
		if p.origin.distance_to(b) > p.max_range:
			session.emit_event("proj_end", [pid, b, false, tick])
			if p.sticky:  # a missed Tick Charge lands as a trap
				var td := weapon_def(&"tick_charge")
				spawn_entity(WorldEntity.Kind.TICK_TRAP, p.owner, ground_at(b), td.rear_radius, 0.0, td.lifetime, tick)

func _maybe_home_on_decoy(p: Projectile, tick: int) -> void:
	if p.homing:
		return
	var here := p.pos_at(float(tick))
	for eid: int in entities:
		var e: WorldEntity = entities[eid]
		if e.kind == WorldEntity.Kind.DECOY and e.owner != p.owner and e.pos.distance_to(here) < weapon_def(&"flare_rocket").rear_radius:
			var aim_at := e.pos + Vector3.UP * BaseWeapon.MUZZLE_HEIGHT
			var v := (aim_at - here).normalized() * p.velocity.length()
			session.emit_event("proj_redirect", [p.id, here, v, tick, p.owner])
			p.homing = true
			p.decoy_id = eid
			return

func _explode(p: Projectile, at: Vector3, tick: int) -> void:
	session.emit_event("proj_end", [p.id, at, true, tick])
	for id in live_karts():
		if id == p.owner:
			continue  # no self-damage
		if kart(id).get_kart_position().distance_to(at) <= p.splash + 0.5:
			try_hit(id, p.owner, at)

func _host_entities(tick: int) -> void:
	for eid: int in entities.keys():
		if not entities.has(eid):
			continue
		var e: WorldEntity = entities[eid]
		if tick >= e.expire_tick:
			session.emit_event("ent_end", [eid, false])
			continue
		# Only mines and bait crates trigger on touch; zones, decoys, magnets and Tick traps have
		# their own rules.
		if (e.kind != WorldEntity.Kind.MINE and e.kind != WorldEntity.Kind.BAIT) or tick < e.armed_tick:
			continue
		for id in live_karts():
			if id == e.owner:
				continue
			if kart(id).get_kart_position().distance_to(e.pos) <= e.radius:
				session.emit_event("ent_end", [eid, true])
				try_hit(id, e.owner, e.pos)
				break

func _host_rams(tick: int) -> void:
	var ids := live_karts()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a := ids[i]
			var b := ids[j]
			var ka := kart(a)
			var kb := kart(b)
			if ka.ball.global_position.distance_to(kb.ball.global_position) > RAM_DISTANCE:
				continue
			var key := "%d:%d" % [a, b]
			if tick - int(_ram_cooldown.get(key, -1000)) < RAM_COOLDOWN_TICKS:
				continue
			var closing := (ka.get_velocity() - kb.get_velocity()).length()
			if closing < mode.ram_min_speed:
				continue
			_ram_cooldown[key] = tick
			var ha := hull(a)
			var hb := hull(b)
			if ha.ram_shield_left > 0.0 and not hb.is_shielded() and _drives_into(a, b):
				smash(b, a)
			elif hb.ram_shield_left > 0.0 and not ha.is_shielded() and _drives_into(b, a):
				smash(a, b)

func _host_ghost_steals() -> void:
	for id: int in hulls:
		var h: Hull = hulls[id]
		if not h.smashed or not h.steal_ready or h.eliminated or not session.karts.has(id):
			continue
		var killer := h.last_smashed_by
		var kh := hull(killer)
		if kh == null or kh.smashed or not session.karts.has(killer):
			continue
		if kart(id).get_kart_position().distance_to(kart(killer).get_kart_position()) <= mode.ghost_touch_radius:
			session.emit_event("ghost_steal", [id, killer])

## Surface Shots: oil/tar change handling while inside; boost strips fire on entry.
func _host_surfaces(tick: int) -> void:
	for id: int in session.karts:
		var k := kart(id)
		var grip := env_grip_mult * session.arena.theme.grip_mult  # ice maps are slippery
		var speed := session.mode.speed_mult_for(id)
		var in_tar := false
		var h := hull(id)
		if h != null and not h.smashed:
			var p := k.get_kart_position()
			for eid: int in entities:
				var e: WorldEntity = entities[eid]
				if not WorldEntity.is_zone(e.kind):
					continue
				var key := "%d:%d" % [id, eid]
				var inside := Vector2(p.x - e.pos.x, p.z - e.pos.z).length() <= e.radius
				match e.kind:
					WorldEntity.Kind.OIL:
						if inside:
							grip *= mode.oil_grip_mult
					WorldEntity.Kind.TAR:
						if inside:
							speed *= mode.tar_speed_mult
							in_tar = true
					WorldEntity.Kind.STRIP:
						if tick < e.armed_tick:
							continue  # the dodger isn't boosted by its own fresh strip
						if inside and not _strip_inside.has(key):
							_strip_inside[key] = true
							k.apply_boost(mode.strip_boost_tier)
						elif not inside:
							_strip_inside.erase(key)
		k.grip_mult = grip
		k.wet = env_wet
		k.speed_mult = speed
		k.in_tar = in_tar

## Magnet Pulse: pull karts (and divert rockets) towards the centre, then pop with a hit.
func _host_magnets(tick: int) -> void:
	for eid: int in entities.keys():
		if not entities.has(eid):
			continue
		var e: WorldEntity = entities[eid]
		if e.kind != WorldEntity.Kind.MAGNET:
			continue
		if tick >= e.expire_tick:
			session.emit_event("ent_end", [eid, true])
			for id in live_karts():
				if id != e.owner and kart(id).get_kart_position().distance_to(e.pos) <= e.radius * 0.6:
					try_hit(id, e.owner, e.pos)
			continue
		if tick < e.armed_tick:
			continue
		for id in live_karts():
			var k := kart(id)
			var to := e.pos - k.get_kart_position()
			to.y = 0.0
			var d := to.length()
			if d > 0.5 and d <= e.radius:
				k.push(to / d * MAGNET_PULL / NetConstants.TICK_RATE)
		for pid: int in projectiles:
			var p: Projectile = projectiles[pid]
			var here := p.pos_at(float(tick))
			if p.kind == Projectile.Kind.ROCKET and not p.homing and here.distance_to(e.pos) <= e.radius:
				var v := (e.pos + Vector3.UP * BaseWeapon.MUZZLE_HEIGHT - here).normalized() * p.velocity.length()
				session.emit_event("proj_redirect", [pid, here, v, tick, p.owner])
				p.homing = true

## Tick Charge: sticks to a kart, passes on ramming, smashes the holder when the timer runs out.
func _host_tick_charge(tick: int) -> void:
	# Ground traps (rear use / missed throw): first rival to touch becomes the holder.
	for eid: int in entities.keys():
		if not entities.has(eid):
			continue
		var e: WorldEntity = entities[eid]
		if e.kind != WorldEntity.Kind.TICK_TRAP or tick < e.armed_tick or tick_holder != -1:
			continue
		for id in live_karts():
			if id != e.owner and kart(id).get_kart_position().distance_to(e.pos) <= e.radius:
				session.emit_event("ent_end", [eid, false])
				attach_tick(id, e.owner, tick)
				break
	if tick_holder == -1:
		return
	var h := hull(tick_holder)
	if h == null or not session.karts.has(tick_holder):
		session.emit_event("tick_clear", [])
		return
	if tick >= tick_expire:
		var victim := tick_holder
		var thrower := tick_owner
		session.emit_event("tick_clear", [])
		session.emit_event("explosion_fx", [kart(victim).get_kart_position(), TICK_BLAST_RADIUS])
		if not h.smashed:
			smash(victim, thrower if thrower != victim else -1)
		return
	if h.smashed:
		return  # a ghost holds on to it until it blows (it can't hurt a ghost)
	# Pass once per new contact: karts already touching the holder last tick don't take it back.
	var touching: Dictionary = {}
	var pass_to := -1
	for id in live_karts():
		if id == tick_holder:
			continue
		if kart(id).ball.global_position.distance_to(kart(tick_holder).ball.global_position) <= RAM_DISTANCE:
			touching[id] = true
			if not _tick_touching.has(id) and pass_to == -1 and tick >= _tick_pass_ok_at \
					and session.mode.allows_damage(tick_holder, id):
				pass_to = id
	_tick_touching = touching
	if pass_to != -1:
		_tick_touching = {tick_holder: true}  # the old holder is now "already touching" the new one
		session.emit_event("tick_pass", [tick_holder, pass_to, tick])

func attach_tick(holder: int, thrower: int, tick: int) -> void:
	var def := weapon_def(&"tick_charge")
	session.emit_event("tick_attach", [holder, thrower, tick + int(round(def.duration * NetConstants.TICK_RATE)), tick])

## Is `rammer` the one moving into `other` (not just parked while being hit)?
func _drives_into(rammer: int, other: int) -> bool:
	var to := kart(other).get_kart_position() - kart(rammer).get_kart_position()
	to.y = 0.0
	return to.length() > 0.01 and kart(rammer).get_velocity().dot(to.normalized()) >= mode.ram_min_speed * 0.5

func _host_respawn(id: int) -> void:
	var pose := session.mode.respawn_pose(id)
	if not pose.is_empty():
		session.emit_event("respawn", [id, pose[0], pose[1]])
		return
	var points := session.arena.get_spawn_points()
	var best := points[0]
	var best_d := -1.0
	for p in points:
		var nearest := INF
		for other in live_karts():
			nearest = minf(nearest, kart(other).get_kart_position().distance_to(p))
		if nearest > best_d:
			best_d = nearest
			best = p
	var heading := atan2(best.x, best.z)  # face the arena centre
	session.emit_event("respawn", [id, best, heading])

# ======================================================================= host decisions

## Host: one hit from `attacker` (kart id or -1 for the world) originating at `from_pos`.
## Returns true if it landed. Shields block; the last plate smashes. Never scores for self-hits.
func try_hit(victim: int, attacker: int, from_pos: Vector3) -> bool:
	var h := hull(victim)
	if h == null or h.smashed or victim == attacker or round_over:
		return false
	if attacker >= 0 and not session.mode.allows_damage(attacker, victim):
		return false  # Crew Brawl: friendly fire off
	if h.is_shielded() or (h.rear_shield_left > 0.0 and _is_from_behind(victim, from_pos)):
		session.emit_event("blocked", [victim])
		return false
	if h.shield_hp > 0.0:  # shield pickup: soaks this whole hit
		session.emit_event("shield_hp", [victim, 0.0])
		session.emit_event("blocked", [victim])
		return false
	var k := kart(victim)
	var away := k.get_kart_position() - from_pos
	away.y = 0.0
	if away.length() < 0.01:
		away = -k.forward_dir()
	var knock := away.normalized() * mode.knockback_speed + Vector3.UP * mode.knockback_up
	var left := h.plates - 1
	session.emit_event("hit", [victim, attacker, left, knock])
	if left <= 0:
		smash(victim, attacker)
	return true

## Host: eliminate a kart (SPEC §1). `attacker` -1 = no one (no point).
func smash(victim: int, attacker: int) -> void:
	var h := hull(victim)
	if h == null or h.smashed:
		return
	if attacker >= 0 and attacker != victim and not session.mode.allows_damage(attacker, victim):
		return  # Crew Brawl: no friendly smashes (rams, Tick Charge)
	session.emit_event("smash", [victim, attacker])

func _is_from_behind(victim: int, from_pos: Vector3) -> bool:
	var k := kart(victim)
	var to_src := from_pos - k.get_kart_position()
	to_src.y = 0.0
	return to_src.dot(k.forward_dir()) < 0.0

func _segment_hits_kart(a: Vector3, b: Vector3, owner: int) -> int:
	for id in live_karts():
		if id == owner or (owner >= 0 and not session.mode.allows_damage(owner, id)):
			continue
		if _segment_point_distance(a, b, kart(id).ball.global_position) <= KART_HIT_RADIUS:
			return id
	return -1

static func _segment_closest_point(a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b - a
	var t := 0.0 if ab.length_squared() < 1e-6 else clampf((c - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return a + ab * t

static func _segment_point_distance(a: Vector3, b: Vector3, c: Vector3) -> float:
	var ab := b - a
	var t := 0.0 if ab.length_squared() < 1e-6 else clampf((c - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return (a + ab * t).distance_to(c)

# ======================================================================= spawning helpers (host)

func spawn_projectile(kind: int, owner: int, origin: Vector3, velocity: Vector3, target: Vector3,
		flight: float, splash: float, max_range: float, tick: int) -> int:
	var pid := new_id()
	session.emit_event("proj_add", [pid, kind, owner, origin, velocity, target, flight, splash, max_range, tick])
	return pid

## Tick Charge: mark a projectile as sticky on every peer.
func make_sticky(pid: int) -> void:
	session.emit_event("proj_sticky", [pid])

func spawn_entity(kind: int, owner: int, pos: Vector3, radius: float, arm_time: float, lifetime: float,
		tick: int) -> int:
	var eid := new_id()
	var armed := tick + int(round(arm_time * NetConstants.TICK_RATE))
	var expire := tick + int(round(lifetime * NetConstants.TICK_RATE))
	session.emit_event("ent_add", [eid, kind, owner, pos, radius, armed, expire])
	return eid

## Ground point below `p` (for drops/lobs), or `p` with y=0.
func ground_at(p: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 5.0, p + Vector3.DOWN * 20.0, WORLD_MASK)
	var hit := space.intersect_ray(q)
	return (hit["position"] as Vector3) if not hit.is_empty() else Vector3(p.x, 0.0, p.z)

# ======================================================================= events (host + clients)

func apply_event(kind: String, a: Array) -> void:
	match kind:
		"crate_taken":
			var c: Dictionary = crates.get(int(a[0]), {})
			if not c.is_empty():
				c["active"] = false
				c["respawn"] = mode.crate_respawn
				(c["node"] as Node3D).visible = false
			var h := hull(int(a[1]))
			if h != null:
				h.weapon = StringName(a[2])
				var wd := weapon_def(h.weapon)
				h.gun_ammo = wd.magazine if wd != null and wd.gun else 0
			crate_taken.emit(int(a[0]), int(a[1]), StringName(a[2]))
			weapon_changed.emit(int(a[1]), StringName(a[2]))
		"crate_ready":
			var c2: Dictionary = crates.get(int(a[0]), {})
			if not c2.is_empty():
				c2["active"] = true
				(c2["node"] as Node3D).visible = true
		"chip":
			var hc := hull(int(a[0]))
			if hc != null and a.size() > 3:
				hc.chips = int(a[2])
				hc.chip_tick = int(a[3])
			chip_landed.emit(int(a[0]), int(a[1]))
		"shield_hp":
			var hsp := hull(int(a[0]))
			if hsp != null:
				hsp.shield_hp = float(a[1])
		"shot":
			shot.emit(int(a[0]), a[1], a[2], int(a[3]) if a.size() > 3 else SHOT_MISS)
		"shield_spawn":
			_add_shield_pickup(int(a[0]), a[1])
		"shield_take":
			var hst := hull(int(a[1]))
			if hst != null:
				hst.shield_hp = 1.0
			if shield_pickups.has(int(a[0])):
				(shield_pickups[int(a[0])] as Node3D).queue_free()
				shield_pickups.erase(int(a[0]))
			shield_pickups_changed.emit()
		"fired":
			var h2 := hull(int(a[0]))
			var fired_def := weapon_def(StringName(a[1]))
			if h2 != null and fired_def != null and fired_def.gun:  # a gun round: keep the gun until dry
				h2.gun_ammo = maxi(0, h2.gun_ammo - 1)
				if h2.gun_ammo == 0:
					h2.weapon = &""
			elif h2 != null:
				h2.weapon = &""
				if StringName(a[1]) == SIDEARM_ID:  # every peer counts the magazine the same way
					h2.ammo = maxi(0, h2.ammo - 1)
					if h2.ammo == 0:
						h2.reload_left = SIDEARM_DEF.reload_time
			weapon_fired.emit(int(a[0]), StringName(a[1]), bool(a[2]))
			if h2 != null:
				weapon_changed.emit(int(a[0]), h2.weapon)
		"proj_add":
			var p := Projectile.new()
			p.id = int(a[0])
			p.kind = int(a[1])
			p.owner = int(a[2])
			p.origin = a[3]
			p.velocity = a[4]
			p.target = a[5]
			p.flight = float(a[6])
			p.splash = float(a[7])
			p.max_range = float(a[8])
			p.start_tick = int(a[9])
			p.node = _make_projectile_visual(p)
			projectiles[p.id] = p
		"proj_sticky":
			var ps: Projectile = projectiles.get(int(a[0]))
			if ps != null:
				ps.sticky = true
		"proj_redirect":
			var pr: Projectile = projectiles.get(int(a[0]))
			if pr != null:
				pr.origin = a[1]
				pr.velocity = a[2]
				pr.start_tick = int(a[3])
				pr.owner = int(a[4])
				pr.homing = true
		"proj_end":
			var pe: Projectile = projectiles.get(int(a[0]))
			if pe != null and not is_host and a.size() > 3:
				# Clients draw ~100 ms in the past: keep the projectile flying until the displayed
				# time reaches the host's end tick, so it visibly arrives where it hit.
				pe.end_at_tick = int(a[3])
				pe.end_pos = a[1]
				pe.end_exploded = bool(a[2])
				pe = null
			if pe != null:
				last_proj_end = {"id": pe.id, "kind": pe.kind, "host_pos": a[1],
					"local_pos": pe.pos_at(float(a[3])) if a.size() > 3 else a[1]}
				if pe.node != null:
					pe.node.queue_free()
				if pe.decal != null:
					pe.decal.queue_free()
				projectiles.erase(int(a[0]))
				if bool(a[2]):
					explosion.emit(a[1], pe.splash)
		"ent_add":
			var e := WorldEntity.new()
			e.id = int(a[0])
			e.kind = int(a[1])
			e.owner = int(a[2])
			e.pos = a[3]
			e.radius = float(a[4])
			e.armed_tick = int(a[5])
			e.expire_tick = int(a[6])
			e.node = _make_entity_visual(e)
			entities[e.id] = e
		"ent_end":
			var ee: WorldEntity = entities.get(int(a[0]))
			if ee != null:
				if ee.node != null:
					ee.node.queue_free()
				entities.erase(int(a[0]))
				if bool(a[1]):
					explosion.emit(ee.pos, ee.radius)
		"hit":
			var hv := hull(int(a[0]))
			if hv != null:
				hv.plates = int(a[2])
				hv.chips = 0  # a full hit takes the chipped plate
				if session.karts.has(int(a[0])):
					kart(int(a[0])).visual.set_plates(hv.plates, hv.max_plates)
			if is_host and session.karts.has(int(a[0])):
				kart(int(a[0])).apply_knockback(a[3], mode.stun_time)
			hit_landed.emit(int(a[0]), int(a[1]), int(a[2]))
		"blocked":
			hit_blocked.emit(int(a[0]))
		"reflected":
			var hr := hull(int(a[0]))
			if hr != null:
				hr.reflect_ready = false
		"smash":
			var hs := hull(int(a[0]))
			if hs != null:
				hs.smashed = true
				hs.plates = 0
				hs.respawn_left = mode.respawn_time
				hs.weapon = &""
				hs.shield_left = 0.0
				hs.ram_shield_left = 0.0
				hs.last_smashed_by = int(a[1])
				hs.steal_ready = mode.wreck_echo and int(a[1]) >= 0 and int(a[1]) != int(a[0]) \
					and session.mode.allows_damage(int(a[1]), int(a[0]))
			if session.karts.has(int(a[0])):
				if mode.wreck_echo:
					kart(int(a[0])).set_ghost(true)
				else:
					kart(int(a[0])).set_disabled(true)  # wrecked: no driving until the respawn
			kart_smashed.emit(int(a[0]), int(a[1]))
			weapon_changed.emit(int(a[0]), &"")
		"respawn":
			var hh := hull(int(a[0]))
			if hh != null:
				hh.reset(mode.hull_plates)
				hh.shield_left = mode.spawn_shield
				if session.karts.has(int(a[0])):
					kart(int(a[0])).visual.set_plates(hh.plates, hh.max_plates)
			if session.karts.has(int(a[0])):
				kart(int(a[0])).respawn_at(a[1], float(a[2]))
			session.on_kart_teleported(int(a[0]))
			kart_respawned.emit(int(a[0]))
		"explosion_fx":
			explosion.emit(a[0], float(a[1]))
		"ghost_steal":
			var hg := hull(int(a[0]))
			if hg != null:
				hg.steal_ready = false
			ghost_stole.emit(int(a[0]), int(a[1]))
		"eliminated":
			var he := hull(int(a[0]))
			if he != null:
				he.eliminated = true
			if session.karts.has(int(a[0])):
				kart(int(a[0])).set_ghost(false)
				kart(int(a[0])).set_disabled(true)
		"tick_attach":
			tick_holder = int(a[0])
			tick_owner = int(a[1])
			tick_expire = int(a[2])
			_tick_pass_ok_at = int(a[3]) + TICK_PASS_COOLDOWN_TICKS
			tick_changed.emit(tick_holder)
		"tick_pass":
			tick_holder = int(a[1])
			_tick_pass_ok_at = int(a[2]) + TICK_PASS_COOLDOWN_TICKS
			tick_changed.emit(tick_holder)
		"tick_clear":
			tick_holder = -1
			tick_changed.emit(-1)
		"shield":
			var hsh := hull(int(a[0]))
			if hsh != null:
				match String(a[1]):
					"full":
						hsh.shield_left = float(a[2])
						hsh.ram_shield_left = float(a[2])
					"rear":
						hsh.rear_shield_left = float(a[2])
						hsh.reflect_ready = true
	if kind.begins_with("tick_"):
		_update_tick_marker()

# ======================================================================= client-side motion

## Advance projectile visuals to host time `host_tick` (float, may be fractional).
func update_visuals(host_tick: float) -> void:
	for pid: int in projectiles.keys():
		var p: Projectile = projectiles[pid]
		if p.end_at_tick >= 0 and host_tick >= p.end_at_tick:
			var drawn: Vector3 = p.pos_at(float(p.end_at_tick))
			apply_event("proj_end", [pid, p.end_pos, p.end_exploded])
			last_proj_end = {"id": p.id, "kind": p.kind, "host_pos": p.end_pos, "local_pos": drawn}
			finished_projectile.emit(p.id)
			continue
		if p.node != null:
			p.node.global_position = p.pos_at(minf(host_tick, float(p.end_at_tick)) if p.end_at_tick >= 0 else host_tick)
	for cid: int in crates:
		var n: Node3D = crates[cid]["node"]
		n.rotation.y = host_tick * 0.02
		n.global_position.y = (crates[cid]["pos"] as Vector3).y + CRATE_HOVER + sin(host_tick * CRATE_BOB_RATE + cid) * CRATE_BOB

# ======================================================================= placeholder visuals

func _make_crate_visual(pos: Vector3, bait: bool) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	root.global_position = pos + Vector3.UP * 0.6
	var mi := MeshInstance3D.new()
	mi.name = "Crate"
	mi.mesh = _crate_mesh(bait)
	root.add_child(mi)
	if bait:
		return root  # the tell: fake crates have no light beam
	# Tall green light beam so crates can be found across the yard (hidden with the crate).
	var beam := MeshInstance3D.new()
	beam.name = "Beam"
	var cyl := CylinderMesh.new()
	cyl.top_radius = CRATE_BEAM_RADIUS
	cyl.bottom_radius = CRATE_BEAM_RADIUS
	cyl.height = CRATE_BEAM_HEIGHT
	cyl.radial_segments = 8
	cyl.cap_top = false
	cyl.cap_bottom = false
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bm.albedo_color = Color(0.25, 1.0, 0.4, 0.22)
	bm.disable_receive_shadows = true
	# Fade out near the camera: a beam crossing the near plane would wash the whole screen green.
	bm.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	bm.distance_fade_min_distance = CRATE_BEAM_FADE.x
	bm.distance_fade_max_distance = CRATE_BEAM_FADE.y
	cyl.material = bm
	beam.mesh = cyl
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.position.y = CRATE_BEAM_HEIGHT * 0.5
	root.add_child(beam)
	return root

## Scrap Crate look: dark steel box, glowing green edge frame (green = pickup, SPEC §8.3). Built
## once and shared: two surfaces, so a crate costs two draw calls.
const CRATE_SIZE := 0.9
const CRATE_EDGE := 0.08
static var _crate_meshes: Dictionary = {}
static func _crate_mesh(bait: bool) -> ArrayMesh:
	if _crate_meshes.has(bait):
		return _crate_meshes[bait]
	var mesh := ArrayMesh.new()
	var core := BoxMesh.new()
	core.size = Vector3.ONE * (CRATE_SIZE - CRATE_EDGE)
	var st := SurfaceTool.new()
	st.append_from(core, 0, Transform3D())
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.16, 0.18, 0.17)
	steel.metallic = 0.7
	steel.roughness = 0.45
	st.set_material(steel)
	st.commit(mesh)
	var frame := SurfaceTool.new()
	var h := CRATE_SIZE * 0.5
	for axis in 3:
		for a in [-1.0, 1.0]:
			for b in [-1.0, 1.0]:
				var bar := BoxMesh.new()
				var sz := Vector3.ONE * CRATE_EDGE
				sz[axis] = CRATE_SIZE
				bar.size = sz
				var pos := Vector3.ZERO
				pos[(axis + 1) % 3] = a * h
				pos[(axis + 2) % 3] = b * h
				frame.append_from(bar, 0, Transform3D(Basis(), pos))
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.2, 0.9, 0.35)
	glow.emission_enabled = true
	glow.emission = Color(0.2, 0.95, 0.35)
	glow.emission_energy_multiplier = 2.2 if not bait else 1.6  # bait also lacks the light beam
	frame.set_material(glow)
	frame.commit(mesh)
	_crate_meshes[bait] = mesh
	return mesh

const CRATE_HOVER := 0.6  ## m above the ground
const CRATE_BOB := 0.12  ## m
const CRATE_BOB_RATE := 0.05  ## rad per tick
const CRATE_BEAM_RADIUS := 0.18
const CRATE_BEAM_HEIGHT := 9.0
const CRATE_BEAM_FADE := Vector2(1.0, 5.0)  ## m: invisible inside 1 m of the camera, full from 5 m

func _make_projectile_visual(p: Projectile) -> Node3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.22 if p.kind == Projectile.Kind.ROCKET else 0.3
	s.height = s.radius * 2.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.45, 0.1)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.5, 0.1)
	mat.emission_energy_multiplier = 3.0
	s.material = mat
	mi.mesh = s
	add_child(mi)
	mi.global_position = p.origin
	if p.kind == Projectile.Kind.SHELL:
		p.decal = _make_telegraph(p.target, p.splash)
	return mi

var _tick_marker: Node3D

## Telegraph for the Tick Charge: a pulsing orange beacon above whoever holds it.
func _update_tick_marker() -> void:
	if _tick_marker != null:
		_tick_marker.queue_free()
		_tick_marker = null
	if tick_holder == -1 or not session.karts.has(tick_holder):
		return
	var mi := MeshInstance3D.new()
	mi.name = "TickMarker"
	var s := SphereMesh.new()
	s.radius = 0.35
	s.height = 0.7
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.35, 0.05)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.35, 0.05)
	mat.emission_energy_multiplier = 4.0
	s.material = mat
	mi.mesh = s
	kart(tick_holder).visual.add_child(mi)
	mi.position = Vector3(0, 1.7, 0)
	var tw := mi.create_tween().set_loops()
	tw.tween_property(mi, "scale", Vector3.ONE * 1.5, 0.2)
	tw.tween_property(mi, "scale", Vector3.ONE, 0.2)
	_tick_marker = mi

## Flat decal-like disc for Surface Shots: oil (black gloss), tar (brown), boost strip (cyan).
func _make_zone_visual(e: WorldEntity) -> Node3D:
	var mi := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = e.radius
	disc.bottom_radius = e.radius
	disc.height = 0.02
	var mat := StandardMaterial3D.new()
	match e.kind:
		WorldEntity.Kind.OIL:
			mat.albedo_color = Color(0.02, 0.02, 0.03)
			mat.roughness = 0.05
			mat.metallic = 0.3
		WorldEntity.Kind.TAR:
			mat.albedo_color = Color(0.12, 0.07, 0.03)
			mat.roughness = 0.6
		_:
			mat.albedo_color = Color(0.1, 0.9, 1.0)
			mat.emission_enabled = true
			mat.emission = Color(0.1, 0.9, 1.0)
			mat.emission_energy_multiplier = 1.5
	disc.material = mat
	mi.mesh = disc
	add_child(mi)
	mi.global_position = e.pos + Vector3.UP * 0.02
	return mi

## Pulsing orange ground ring where a big threat lands (SPEC §4 telegraphs).
func _make_telegraph(at: Vector3, radius: float) -> Node3D:
	var mi := MeshInstance3D.new()
	mi.name = "Telegraph"
	var ring := TorusMesh.new()
	ring.inner_radius = radius * 0.85
	ring.outer_radius = radius
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.4, 0.05)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.4, 0.05)
	mat.emission_energy_multiplier = 2.5
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material = mat
	mi.mesh = ring
	add_child(mi)
	mi.global_position = at + Vector3.UP * 0.05
	var tw := mi.create_tween().set_loops()
	tw.tween_property(mi, "scale", Vector3(1.0, 1.0, 1.0) * 0.8, 0.25)
	tw.tween_property(mi, "scale", Vector3.ONE, 0.25)
	return mi

func _make_entity_visual(e: WorldEntity) -> Node3D:
	if e.kind == WorldEntity.Kind.BAIT:
		return _make_crate_visual(e.pos, true)
	if WorldEntity.is_zone(e.kind):
		return _make_zone_visual(e)
	if e.kind == WorldEntity.Kind.MAGNET:
		var ring := _make_telegraph(e.pos, e.radius)  # big threat: telegraphed (SPEC §4)
		ring.name = "MagnetRing"
		return ring
	var mi := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.emission_enabled = true
	if e.kind == WorldEntity.Kind.MINE:
		var c := CylinderMesh.new()
		c.top_radius = 0.35
		c.bottom_radius = 0.45
		c.height = 0.2
		mat.albedo_color = Color(0.2, 0.2, 0.2)
		mat.emission = Color(1.0, 0.3, 0.05)  # orange = danger
		c.material = mat
		mi.mesh = c
	else:  # decoy flare
		var s := SphereMesh.new()
		s.radius = 0.3
		s.height = 0.6
		mat.albedo_color = Color(1.0, 0.2, 0.6)
		mat.emission = Color(1.0, 0.3, 0.6)
		mat.emission_energy_multiplier = 4.0
		s.material = mat
		mi.mesh = s
	add_child(mi)
	mi.global_position = e.pos + Vector3.UP * 0.15
	return mi
