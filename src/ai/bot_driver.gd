class_name BotDriver
extends RefCounted
## Simple AI driver that outputs InputFrames (SPEC §6): seek a crate when empty-handed, then hunt
## the nearest rival and fire when aligned (rear use when chased); otherwise lap the waypoints.
## Avoids walls, backs out when stuck, drifts through wide turns.

const WORLD_MASK := 1
const ARRIVE_DIST := 7.0
const STEER_FULL_ANGLE := 0.6  ## rad of heading error for full steer
const LOOK_AHEAD := 7.0  ## m, wall probe
const STUCK_SPEED := 1.0
const STUCK_TICKS := 60
const REVERSE_TICKS := 50

var waypoints: PackedVector3Array
var index: int = 0
var visited: int = 0
var _stuck: int = 0
var _reverse: int = 0
var _seq: int = 0
## Set by MatchSession for combat-aware bots (null = racing line only, as in M1).
var combat: CombatSystem
var kart_id: int = -1
var _prev_fire: bool = false
## 1 = M3 behaviour (kept as the benchmark opponent), 2 = M6 (leads shots, picks weak targets,
## knows every weapon's range). Set by MatchSession from settings "bot_level".
var level: int = 2
## Arena layout scale (GreyboxArena.layout_scale): search ranges grow with the yard (2026-12-14).
var reach_scale: float = 1.0
## Difficulty (0.12.5; Normal = these defaults).
var throttle_cap: float = 1.0
var reaction_ticks: int = 0  ## a shot must stay lined up this many ticks before the bot fires
var corner_speed: float = RACE_CORNER_SPEED
var crate_chance: float = 1.0  ## Easy bots chase only some crates (1.0.1)
var overtakes: bool = false  ## Hard bots pass slower cars (1.0.1)
var rocket_starts: bool = false  ## Hard bots time the race start (1.0.21)
var _aim_ticks: int = 0

func apply_difficulty(d: BotDifficulty) -> void:
	level = d.level
	throttle_cap = d.throttle_cap
	reaction_ticks = int(round(d.reaction_s * NetConstants.TICK_RATE))
	corner_speed = d.corner_speed
	crate_chance = d.crate_chance
	overtakes = d.overtakes
	rocket_starts = d.rocket_starts

const HUNT_RANGE := 45.0
const FIRE_ALIGN := 0.12  ## rad
const REAR_THREAT_RANGE := 14.0
## Preferred firing distance window per weapon (m).
const FIRE_WINDOW := {&"rivet_spitter": Vector2(0, 26), &"flare_rocket": Vector2(4, 45),
	&"mortar_pod": Vector2(12, 28), &"bulwark_plate": Vector2(0, 14), &"overdrive_cell": Vector2(8, 40),
	&"bait_crate": Vector2(0, 0)}
const REAR_USERS: Array[StringName] = [&"rivet_spitter", &"mortar_pod", &"bait_crate", &"flare_rocket"]

func _init(p_waypoints: PackedVector3Array, start_index: int = 0) -> void:
	waypoints = p_waypoints
	index = start_index % maxi(1, waypoints.size())

func think(kart: Kart, tick: int) -> InputFrame:
	var f := InputFrame.new()
	_seq += 1
	f.seq = _seq
	f.tick = tick
	if waypoints.is_empty():
		return f
	var pos := kart.get_kart_position()
	var target := waypoints[index]
	if Vector2(pos.x - target.x, pos.z - target.z).length() < ARRIVE_DIST:
		index = (index + 1) % waypoints.size()
		visited += 1
		target = waypoints[index]
	var fire_now := false
	var rear_now := false
	var race_throttle := -1.0
	var dodging := false
	if combat != null and kart_id != -1 and combat.hull(kart_id) != null:
		var race_track := combat.session.arena as RaceTrack
		var plan := {}
		if race_track != null:
			plan = _combat_plan_race(kart, pos, race_track)
			race_throttle = float(plan.get("throttle", -1.0))
		else:
			plan = _combat_plan(kart, pos) if level < 2 else _combat_plan_v2(kart, pos)
		if plan.has("goal"):
			target = plan["goal"]
		# Mode objectives (bolts, the Tick Tock bomb) win over wandering; an armed bot still fires.
		var m := combat.session.mode
		if race_track == null and m.has_method("bot_goal") and (combat.hull(kart_id).weapon == &"" or m is TickTock):
			var g: Variant = m.call("bot_goal", kart_id, pos)
			if g is Vector3:
				target = g
		fire_now = plan.get("fire", false)
		_aim_ticks = _aim_ticks + 1 if fire_now else 0
		fire_now = fire_now and _aim_ticks > reaction_ticks  # reaction time (easy bots hesitate)
		rear_now = plan.get("rear", false)
		if race_track == null and not combat.drums.drums.is_empty():
			if not fire_now and _drum_shot(kart, pos):
				fire_now = true
				rear_now = false
			var round_them: Variant = _round_drums(kart, pos, target)
			if round_them is Vector3:
				target = round_them
				dodging = true
	# Fire on a fresh press only (the host fires on the rising edge); race bots hold the trigger on
	# the automatic pistol.
	f.fire = fire_now and (not _prev_fire or _hold_trigger)
	f.rear_modifier = rear_now
	_prev_fire = fire_now
	var err := heading_error(kart, target)
	if _reverse > 0:
		_reverse -= 1
		f.throttle = -1.0
		f.steer = -signf(err) if absf(err) > 0.05 else 1.0
		return f
	f.steer = clampf(-err / STEER_FULL_ANGLE, -1.0, 1.0)
	f.throttle = 1.0 if absf(err) < 1.2 else 0.5
	var wall := _wall_ahead(kart) and not dodging
	if wall:
		f.steer = 1.0 if f.steer >= 0.0 else -1.0
		f.throttle = 0.6
	f.drift = absf(err) > 0.5 and absf(err) < 1.3 and kart.get_speed() > kart.tuning.drift_min_speed + 3.0
	f.throttle = minf(f.throttle, throttle_cap)
	if throttle_cap < 1.0 and kart.get_speed() > kart.tuning.max_speed * throttle_cap:
		f.throttle = minf(f.throttle, 0.0)  # 1.0.1: the cap is a top speed too (throttle only scales accel)
	if race_throttle >= 0.0 and not wall:
		f.throttle = minf(f.throttle, race_throttle)
		f.drift = f.drift or (race_throttle < 1.0 and kart.get_speed() > kart.tuning.drift_min_speed + 3.0)
	if absf(kart.get_speed()) < STUCK_SPEED and f.throttle > 0.0:
		_stuck += 1
		if _stuck > STUCK_TICKS:
			_stuck = 0
			_reverse = REVERSE_TICKS
	else:
		_stuck = 0
	return f

func _combat_plan(kart: Kart, pos: Vector3) -> Dictionary:
	var h := combat.hull(kart_id)
	var plan := {}
	var beacon := combat.session.mode as BeaconHold
	if beacon != null and not h.smashed:
		if beacon.holder == -1:
			plan["goal"] = beacon.beacon_pos  # grab it
			return plan
		if beacon.holder == kart_id:
			return plan  # keep lapping with it (default racing line)
		if h.weapon == &"" and pos.distance_to(beacon.beacon_pos) > 25.0 * reach_scale:
			pass  # far away and unarmed: fall through to crate hunting
		else:
			var hp := beacon.beacon_pos
			plan["goal"] = hp
			var window: Vector2 = FIRE_WINDOW.get(h.weapon, Vector2(0, 30))
			var d := pos.distance_to(hp)
			if h.weapon != &"" and absf(heading_error(kart, hp)) < FIRE_ALIGN and d >= window.x and d <= window.y:
				plan["fire"] = true
			return plan
	if h.weapon == &"":
		var best_d := INF
		for cid: int in combat.crates:
			var c: Dictionary = combat.crates[cid]
			var d := pos.distance_to(c["pos"])
			if c["active"] and d < best_d:
				best_d = d
				plan["goal"] = c["pos"]
		return plan
	var enemy := -1
	var enemy_d := INF
	var chaser := -1
	for id in combat.live_karts():
		if id == kart_id:
			continue
		var ep := combat.kart(id).get_kart_position()
		var d := pos.distance_to(ep)
		var to := ep - pos
		if to.dot(kart.forward_dir()) < 0.0 and d < REAR_THREAT_RANGE:
			chaser = id
		if d < enemy_d and d < HUNT_RANGE * reach_scale:
			enemy_d = d
			enemy = id
	if chaser != -1 and REAR_USERS.has(h.weapon):
		plan["fire"] = true
		plan["rear"] = true
		return plan
	if enemy == -1:
		return plan
	var ep2 := combat.kart(enemy).get_kart_position()
	plan["goal"] = ep2
	var window: Vector2 = FIRE_WINDOW.get(h.weapon, Vector2(0, 30))
	if absf(heading_error(kart, ep2)) < FIRE_ALIGN and enemy_d >= window.x and enemy_d <= window.y:
		plan["fire"] = true
	return plan

# ---------------------------------------------------------------- level 2 (M6)

## M6 bots: every weapon's real range, lead moving targets with projectile weapons, prefer weak or
## close rivals and skip shielded ones, aim tolerance from the target's size at that distance.
const TARGET_HALF_WIDTH := 1.4  ## m, a kart seen side-on, plus margin
const ALIGN_MIN := 0.08  ## rad
const ALIGN_MAX := 0.35
const WEAK_TARGET_BIAS := 0.6  ## one-plate rivals look this much closer
const SHIELDED_BIAS := 3.0
const FIRE_WINDOW_V2 := {&"rivet_spitter": Vector2(0, 28), &"flare_rocket": Vector2(3, 55),
	&"mortar_pod": Vector2(10, 24), &"bulwark_plate": Vector2(0, 10), &"overdrive_cell": Vector2(4, 30),
	&"tick_charge": Vector2(0, 26), &"magnet_pulse": Vector2(0, 13), &"slick_can": Vector2(6, 12),
	&"tar_lobber": Vector2(6, 12), &"bait_crate": Vector2(0, 0)}
const REAR_USERS_V2: Array[StringName] = [&"rivet_spitter", &"mortar_pod", &"bait_crate", &"flare_rocket",
	&"slick_can", &"tar_lobber", &"tick_charge"]

## Pickups that can't smash anyone: use them at once (behind, as a hazard) so the slot is free for
## the next crate.
const UTILITY_V2: Array[StringName] = [&"slick_can", &"tar_lobber"]  ## bait is a trap: kept for chasers
const SHIELD_DETOUR := 18.0  ## m: L2 bots fetch a shield pickup this close when their bar is empty
const TURN_COST := 20.0  ## m of extra distance per radian of turning, when choosing goals (tuned over 15 seeds)

func _combat_plan_v2(kart: Kart, pos: Vector3) -> Dictionary:
	var h := combat.hull(kart_id)
	if combat.session.mode is BeaconHold:
		return _combat_plan(kart, pos)  # beacon logic is shared
	var plan := {}
	if h.shield_hp <= 0.0:  # an empty shield bar and a pickup close by: grab it
		var best_s := SHIELD_DETOUR * reach_scale
		for sid: int in combat.shield_pickups:
			var sp := (combat.shield_pickups[sid] as Node3D).global_position
			var ds := pos.distance_to(sp)
			if ds < best_s:
				best_s = ds
				plan["goal"] = sp
		if plan.has("goal"):
			return plan
	if h.weapon == &"":
		# On the way to a crate, snipe with the always-loaded Scrap Pistol when a rival lines up.
		if combat.mode.sidearm:
			var pd := CombatSystem.weapon_def(CombatSystem.SIDEARM_ID)
			for id in combat.live_karts():
				if id == kart_id or not combat.session.mode.allows_damage(kart_id, id):
					continue
				var ep := combat.kart(id).get_kart_position()
				var d := pos.distance_to(ep)
				if d <= pd.range and absf(heading_error(kart, ep)) < deg_to_rad(pd.radius):
					plan["fire"] = true
					break
		var best_c := INF
		for cid: int in combat.crates:
			var c: Dictionary = combat.crates[cid]
			var cost: float = pos.distance_to(c["pos"]) + TURN_COST * absf(heading_error(kart, c["pos"]))
			if c["active"] and cost < best_c:
				best_c = cost
				plan["goal"] = c["pos"]
		if not plan.has("goal") and combat.mode.sidearm:
			# Every crate is respawning (12 s): go after the nearest rival with the pistol instead.
			var best_e := HUNT_RANGE * reach_scale
			for id in combat.live_karts():
				if id == kart_id or not combat.session.mode.allows_damage(kart_id, id):
					continue
				var ep := combat.kart(id).get_kart_position()
				if pos.distance_to(ep) < best_e:
					best_e = pos.distance_to(ep)
					plan["goal"] = ep
		return plan
	if UTILITY_V2.has(h.weapon):
		plan["fire"] = true
		plan["rear"] = true
		return plan
	var enemy := -1
	var best := INF
	var chaser := -1
	for id in combat.live_karts():
		if id == kart_id or not combat.session.mode.allows_damage(kart_id, id):
			continue
		var other := combat.kart(id)
		if other.ghost:
			continue
		var ep := other.get_kart_position()
		var d := pos.distance_to(ep)
		if (ep - pos).dot(kart.forward_dir()) < 0.0 and d < REAR_THREAT_RANGE:
			chaser = id
		var oh := combat.hull(id)
		var score := (d + TURN_COST * absf(heading_error(kart, ep))) \
			* (WEAK_TARGET_BIAS if oh.plates <= 1 else 1.0) * (SHIELDED_BIAS if oh.is_shielded() else 1.0)
		if score < best and d < HUNT_RANGE * reach_scale:
			best = score
			enemy = id
	if chaser != -1 and REAR_USERS_V2.has(h.weapon):
		plan["fire"] = true
		plan["rear"] = true
		return plan
	if enemy == -1:
		return plan
	var target := combat.kart(enemy)
	var ep2 := target.get_kart_position()
	var d2 := pos.distance_to(ep2)
	var def := CombatSystem.weapon_def(h.weapon)
	var aim := ep2
	if def != null and def.speed > 0.0:
		aim = ep2 + target.get_velocity() * (d2 / def.speed)  # lead the shot
	plan["goal"] = aim
	var window: Vector2 = FIRE_WINDOW_V2.get(h.weapon, Vector2(0, 30))
	var tol := clampf(atan2(TARGET_HALF_WIDTH, maxf(d2, 0.1)), ALIGN_MIN, ALIGN_MAX)
	if h.weapon == &"rivet_spitter" and def != null:
		tol = maxf(tol, deg_to_rad(def.radius))  # hitscan cone half-angle
	if absf(heading_error(kart, aim)) < tol and d2 >= window.x and d2 <= window.y:
		plan["fire"] = true
	return plan

# ------------------------------------------------------------------ race (0.12.0)
## Race bots chase a point a little way down the centreline (pure pursuit, never a waypoint they
## could miss and turn back for), ease off before tight bends, only detour for crates that lie ahead,
## shoot rivals ahead of them and drop rear weapons on chasers. They never turn round to hunt.
const RACE_LOOK_BASE := 7.0  ## m ahead along the track
const RACE_LOOK_PER_MS := 0.45  ## + this many m per m/s of speed
const RACE_BRAKE_SCAN := 30.0  ## m of track ahead checked for tight bends
const RACE_TIGHT_RADIUS := 16.0  ## m: a bend this tight needs braking
const RACE_CORNER_SPEED := 12.0  ## m/s through such a bend
const RACE_CRATE_AHEAD := 30.0  ## m: crates further than this are ignored
const RACE_CRATE_CONE := 0.45  ## rad either side of straight ahead
const RACE_HOLD_MAX := 5.0  ## s a race bot sits on a crate weapon before using it anyway
const RACE_DUMP_AHEAD := 60.0  ## m: ...at the nearest rival ahead within this
const RACE_PASS_AHEAD := 9.0  ## m: a car this close ahead on our line is passed (overtaking bots)
const RACE_PASS_LANE := 1.6  ## m either side of our line that counts as "on our line"
const RACE_PASS_SHIFT := 0.32  ## share of the road width the passing line moves across
const RACE_PISTOL_REACH := 0.6  ## race bots use the pistol only inside this share of its range
const RACE_PISTOL_ALIGN := 0.12  ## rad: and only on a clean line (crate weapons get the wide cone)
var _race_hint: int = -1
var _hold_trigger: bool = false
var _held_weapon: StringName = &""
var _held_ticks: int = 0

func _combat_plan_race(kart: Kart, pos: Vector3, t: RaceTrack) -> Dictionary:
	var plan := {}
	var path := t.path
	_race_hint = path.closest(pos, _race_hint)
	var s := path.dist_of(_race_hint)
	var speed := kart.get_speed()
	plan["goal"] = path.pos_at(s + RACE_LOOK_BASE + maxf(0.0, speed) * RACE_LOOK_PER_MS)
	var tight := INF
	var step := t.track_def.sample_step
	var k := 0.0
	while k < RACE_BRAKE_SCAN:
		tight = minf(tight, path.radius_at(path.index_at(s + k)))
		k += step * 2.0
	if tight < RACE_TIGHT_RADIUS and speed > corner_speed:
		plan["throttle"] = 0.2
	if overtakes:  # pull out from behind a slower car: aim for the side with more room
		var right := path.right_at(_race_hint)
		var fwd0 := kart.forward_dir()
		for id in combat.live_karts():
			if id == kart_id:
				continue
			var rel := combat.kart(id).get_kart_position() - pos
			var ahead := rel.dot(fwd0)
			if ahead > 0.0 and ahead < RACE_PASS_AHEAD and absf(rel.dot(right)) < RACE_PASS_LANE:
				var side := -signf(rel.dot(right)) if absf(rel.dot(right)) > 0.1 else 1.0
				var lateral := (pos - path.positions[_race_hint]).dot(right) + side * t.track_def.road_width * RACE_PASS_SHIFT
				lateral = clampf(lateral, -t.track_def.road_width * 0.4, t.track_def.road_width * 0.4)
				var g: Vector3 = plan["goal"]
				plan["goal"] = g + right * lateral
				break
	var h := combat.hull(kart_id)
	var fwd := kart.forward_dir()
	if h.weapon == &"":
		var best_c := RACE_CRATE_AHEAD
		for cid: int in combat.crates:
			var c: Dictionary = combat.crates[cid]
			var cp: Vector3 = c["pos"]
			var d := pos.distance_to(cp)
			if not _wants_crate(cid):
				continue
			if c["active"] and d < best_c and (cp - pos).dot(fwd) > 0.0 and absf(heading_error(kart, cp)) < RACE_CRATE_CONE:
				best_c = d
				plan["goal"] = cp
	var weapon := h.weapon
	_hold_trigger = false
	if weapon != _held_weapon:
		_held_weapon = weapon
		_held_ticks = 0
	elif weapon != &"":
		_held_ticks += 1
	if weapon == &"" and combat.mode.sidearm:
		weapon = CombatSystem.SIDEARM_ID
	if weapon == &"":
		return plan
	var held_def := CombatSystem.weapon_def(h.weapon) if h.weapon != &"" else null
	var is_gun := held_def != null and held_def.gun  # race guns have ammo: no need to dump them
	var impatient := h.weapon != &"" and not is_gun and _held_ticks > int(RACE_HOLD_MAX * NetConstants.TICK_RATE)
	if UTILITY_V2.has(weapon) or REAR_USERS_V2.has(weapon):
		for id in combat.live_karts():
			if id == kart_id or not combat.session.mode.allows_damage(kart_id, id):
				continue
			var ep := combat.kart(id).get_kart_position()
			if (ep - pos).dot(fwd) < 0.0 and pos.distance_to(ep) < REAR_THREAT_RANGE:
				plan["fire"] = true
				plan["rear"] = true
				return plan
	var def := CombatSystem.weapon_def(weapon)
	var window: Vector2 = FIRE_WINDOW_V2.get(weapon, Vector2(0, def.range if def != null else 30.0))
	for id in combat.live_karts():
		if id == kart_id or not combat.session.mode.allows_damage(kart_id, id):
			continue
		var ep := combat.kart(id).get_kart_position()
		var d := pos.distance_to(ep)
		if d < window.x or d > window.y or (ep - pos).dot(fwd) <= 0.0:
			continue
		# Race shots are snap shots at whoever is in front: the widest aim a human gets with assist.
		var tol := ALIGN_MAX
		if combat.mode.aim_assist:
			tol = maxf(tol, deg_to_rad(combat.mode.aim_assist_deg))
		if weapon == CombatSystem.SIDEARM_ID:
			if d > window.y * RACE_PISTOL_REACH:
				continue
			tol = RACE_PISTOL_ALIGN
		elif is_gun:
			tol = maxf(tol, deg_to_rad(def.radius))  # the gun's own aim cone, at least the crate-item cone
		if absf(heading_error(kart, ep)) < tol or (impatient and d < RACE_DUMP_AHEAD):
			plan["fire"] = true
			_hold_trigger = weapon == CombatSystem.SIDEARM_ID or (is_gun and def.automatic)
			break
	if impatient and not plan.has("fire"):  # nobody ahead: leave it behind for the chasers
		plan["fire"] = true
		plan["rear"] = REAR_USERS_V2.has(weapon) or UTILITY_V2.has(weapon)
	return plan

## Whether this bot goes for this crate: a fixed pick per (bot, crate), no RNG (races stay deterministic).
func _wants_crate(cid: int) -> bool:
	return crate_chance >= 1.0 or float(posmod(hash(Vector2i(kart_id, cid)), 1000)) < crate_chance * 1000.0

## Signed heading error to a point: positive = target is to the left (counter-clockwise).
static func heading_error(kart: Kart, target: Vector3) -> float:
	var d := target - kart.get_kart_position()
	var desired := atan2(-d.x, -d.z)
	return angle_difference(kart.heading, desired)

## Fuel drums (2.8): bots go round them, and shoot them when a rival stands close.
const DRUM_AHEAD := 16.0  ## m
const DRUM_WIDE := 3.0  ## m off our line that still counts as in the way
const DRUM_PASS := 3.8  ## m from their middle to the line round them
const DRUM_SAFE := 1.5  ## m more than the blast reaches: how far off a bot must be to shoot
const DRUM_ALIGN := 0.6  ## m off the line of fire at most
const DRUM_GUNS: Array[StringName] = [&"", &"rivet_spitter", &"flare_rocket"]

## Where to steer to get round drums on the way to `target` (null = the way is free).
func _round_drums(kart: Kart, pos: Vector3, target: Vector3) -> Variant:
	var way := Vector3(target.x - pos.x, 0, target.z - pos.z)
	var far := minf(DRUM_AHEAD, way.length())
	var i := combat.drums.in_the_way(pos, way.normalized(), far, DRUM_WIDE)
	if i == -1:
		i = combat.drums.in_the_way(pos, kart.forward_dir(), minf(DRUM_AHEAD, absf(kart.get_speed())), DRUM_WIDE)
	if i == -1:
		return null
	var at := combat.drums.drums[i].pos
	var to := Vector3(at.x - pos.x, 0, at.z - pos.z)
	var side := Vector3(-to.z, 0, to.x).normalized()
	var line := kart.forward_dir()
	if side.dot(line) < 0.0:
		side = -side  # the side the car is already going to
	for s: float in [1.0, -1.0]:  # the other one if cover stands there
		var past := at + side * s * DRUM_PASS
		if combat.drums.open_way(pos, Vector3(past.x, pos.y, past.z)):
			return past
	return at + side * DRUM_PASS

## Is a shot at drums straight ahead worth it: a rival in the blast, and we are out of it?
func _drum_shot(kart: Kart, pos: Vector3) -> bool:
	var h := combat.hull(kart_id)
	if level < 2 or not DRUM_GUNS.has(h.weapon) or (h.weapon == &"" and not combat.mode.sidearm):
		return false
	var reach := CombatSystem.weapon_def(CombatSystem.SIDEARM_ID).range
	var i := combat.drums.in_the_way(pos, kart.forward_dir(), reach, DRUM_ALIGN)
	if i == -1:
		return false
	var at := combat.drums.drums[i].pos
	var blast := FuelDrums.RULES.blast_radius
	if pos.distance_to(at) < blast + DRUM_SAFE or not combat.drums.open_way(pos, at):
		return false
	for id in combat.live_karts():
		if id != kart_id and combat.session.mode.allows_damage(kart_id, id) and combat.kart(id).get_kart_position().distance_to(at) < blast:
			return true
	return false

func _wall_ahead(kart: Kart) -> bool:
	var space := kart.ball.get_world_3d().direct_space_state
	var from := kart.ball.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from + kart.forward_dir() * LOOK_AHEAD, WORLD_MASK)
	var hit := space.intersect_ray(q)
	return not hit.is_empty() and (hit["normal"] as Vector3).dot(Vector3.UP) < Kart.MIN_GROUND_DOT
