class_name RedlineSound
extends Node3D
## Everything REDLINE makes heard besides the engines (each car has its own RedlineEngineSound): wind
## that rises with speed, tyres, nitro, the whoosh of cars and walls going past, impacts, the tunnel's
## echo, and the music. All clips come from RedlineSoundBank; loops nobody can hear are paused.

const BUS := &"RedlineCars"
const LOOPS: Array[String] = ["wind", "nitro_loop", "wall", "squeal", "gravel", "spray", "scrape"]
const SHOTS := 10
const RIVAL_LOOPS := 3  ## the nearest rivals whose tyres and nitro are heard
const AUDIBLE := 0.012
const FOLLOW := 10.0  ## /s
const UNIT_SIZE := 10.0
const REACH := 120.0
const PASS_SIDE := 7.0  ## m sideways: near enough to hear going past
const PASS_REL := 5.0  ## m/s of difference: slower than this there is no whoosh
const PASS_AGAIN := 0.7  ## s before the same car whooshes again
const REVERB_ROOM := 0.72
const NEAREST_EVERY := 6  ## frames

var session: MatchSession
var fx: RedlineFx
var music: RedlineMusic
var enabled: bool = false  ## headless hosts make no sound
var levels: Dictionary = {}  ## loop name -> 0..1 (tests read it)
var tunnel: float = 0.0  ## 0 outside .. 1 inside
var whooshes: int = 0
var impacts: int = 0
var _players: Dictionary = {}  ## loop name -> AudioStreamPlayer
var _rival_tyres: Array[AudioStreamPlayer3D] = []
var _rival_nitro: Array[AudioStreamPlayer3D] = []
var _shots: Array[AudioStreamPlayer3D] = []
var _next_shot: int = 0
var _side: Dictionary = {}  ## kart_id -> was ahead of me (+1) or behind (-1)
var _quiet: Dictionary = {}  ## kart_id -> s until it may whoosh again
var _near: Array[RedlineCarFx] = []
var _was_in_tunnel: bool = false
var _tick: int = 0

## The cars' own bus: into SFX (so the player's volume holds), with a reverb that only runs in tunnels.
static func ensure_bus() -> int:
	var i := AudioServer.get_bus_index(BUS)
	if i == -1:
		Audio.ensure_buses()
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, BUS)
		AudioServer.set_bus_send(i, &"SFX")
		var r := AudioEffectReverb.new()
		r.room_size = REVERB_ROOM
		r.damping = 0.35
		r.spread = 0.9
		r.predelay_msec = 28.0
		r.dry = 1.0
		r.wet = 0.0
		AudioServer.add_bus_effect(i, r)
		AudioServer.set_bus_effect_enabled(i, 0, false)
	return i

## Menus call this early, so the first race has its sounds and music from the first second. No-op on
## headless hosts and tests.
static func warm() -> void:
	if DisplayServer.get_name() != "headless":
		request_all()
		RedlineEngineSound.request(load("res://data/engines/%s.tres" % RedlineCars.car(RedlineProfile.selected).engine_voice))

static func request_all() -> void:
	for kind in RedlineSynth.CLIPS:
		RedlineSoundBank.ask(kind, RedlineSynth.clip.bind(kind))
	RedlineMusic.request()

func setup(p_session: MatchSession, p_fx: RedlineFx) -> void:
	name = "RedlineSound"
	session = p_session
	fx = p_fx
	for k in LOOPS:
		levels[k] = 0.0
	enabled = MatchSession.force_audio or DisplayServer.get_name() != "headless"
	if not enabled:
		return
	ensure_bus()
	request_all()
	for k in LOOPS:
		var p := AudioStreamPlayer.new()
		p.name = k.to_pascal_case()
		p.bus = BUS
		add_child(p)
		_players[k] = p
	for i in RIVAL_LOOPS:
		_rival_tyres.append(_spatial("RivalTyres%d" % i))
		_rival_nitro.append(_spatial("RivalNitro%d" % i))
	for i in SHOTS:
		_shots.append(_spatial("Shot%d" % i))
	music = RedlineMusic.new()
	add_child(music)
	music.setup(fx.TUNING)
	session.event_applied.connect(_on_event)

func _spatial(n: String) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = n
	p.bus = BUS
	p.unit_size = UNIT_SIZE
	p.max_distance = REACH
	p.attenuation_filter_cutoff_hz = Audio.MUFFLE_HZ
	p.attenuation_filter_db = Audio.MUFFLE_DB
	add_child(p)
	return p

func _exit_tree() -> void:
	var i := AudioServer.get_bus_index(BUS)
	if i != -1:
		AudioServer.set_bus_effect_enabled(i, 0, false)

func _on_event(kind: String, a: Array) -> void:
	if kind == "race_count" and int(a[0]) <= 3:
		Audio.play_ui("beep")
	elif kind == "race_go":
		_shot("nitro_hit", fx.eye(), -6.0, 1.25)
	elif kind == "race_finish" and int(a[0]) == session.local_kart_id:
		Audio.play_ui("crowd_cheer")

# ---------------------------------------------------------------- one-shots

func _shot(clip_name: String, at: Vector3, db: float, pitch: float = 1.0) -> void:
	if not enabled:
		return
	var c := RedlineSoundBank.clip(clip_name)
	if c == null:
		return
	var p := _shots[_next_shot]
	_next_shot = (_next_shot + 1) % _shots.size()
	p.stream = c
	p.global_position = at
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()

func impact(at: Vector3, hard: float) -> void:
	impacts += 1
	_shot("impact", at, fx.TUNING.impact_db + lerpf(-14.0, 2.0, hard), lerpf(1.25, 0.85, hard))

func landing(at: Vector3, hard: float) -> void:
	_shot("thud", at, fx.TUNING.impact_db + lerpf(-10.0, 0.0, hard), lerpf(1.15, 0.9, hard))

func nitro_lit(c: RedlineCarFx, surge: bool = false) -> void:
	_shot("nitro_hit", c.last_xform.origin, fx.TUNING.nitro_db + (2.0 if c.local else -4.0), 0.82 if surge else 1.0)

func whoosh(at: Vector3, db: float, pitch: float) -> void:
	whooshes += 1
	_shot("whoosh", at, db, pitch)

# ---------------------------------------------------------------- every frame

func _process(delta: float) -> void:
	if session == null:
		return
	var me := fx.my_car()
	if me == null:
		return
	_tick += 1
	_passes(me, delta)
	want(me, delta)
	_tunnel(me, delta)
	if not enabled:
		return
	for k: String in _players:
		_play_loop(_players[k], k)
	if _tick % NEAREST_EVERY == 0:
		_pick_nearest(me)
	_rivals()
	_music(me, delta)

## Loop levels from the car's state (runs without audio too, so tests can read `levels`).
func want(me: RedlineCarFx, delta: float) -> void:
	var t := fx.TUNING
	var d := me.drive
	var pace := clampf(d.kmh / t.wind_full_kmh, 0.0, 1.15)
	var off := me.car.disabled
	var k := 1.0 - exp(-FOLLOW * delta)
	_follow("wind", 0.0 if off else pace * pace, k)
	_follow("nitro_loop", me.burn, k)
	var slide := clampf(inverse_lerp(t.smoke_slip * 0.6, t.smoke_slip_full, d.slip), 0.0, 1.0)
	if d.drifting:
		slide = maxf(slide, 0.45)
	slide *= clampf(d.speed / 12.0, 0.0, 1.0)
	slide = maxf(slide, d.wheelspin * 0.6)
	var is_wet := fx.wet() and not fx.covered(me)
	var on_ground := d.grounded and not off
	_follow("squeal", slide * (0.35 if is_wet else 1.0) if on_ground else 0.0, k)
	_follow("spray", clampf(d.speed / 50.0, 0.0, 1.0) if on_ground and is_wet else 0.0, k)
	var track := fx.track()
	var off_road := 0.0
	var wall := 0.0
	if track != null and me.hint >= 0:
		var at := me.last_xform.origin
		off_road = 1.0 if track.surface_at(at, me.hint) == RaceTrack.SURFACE_OFF else 0.0
		var gap := track.wall_gap(at, me.hint)
		wall = clampf(1.0 - (gap - RedlineFx.HALF_WIDTH) / t.wall_near, 0.0, 1.0) * clampf(d.speed / 60.0, 0.0, 1.0)
	var rc := me.car as RedlineCar
	var scraping := rc != null and rc.wall_side != 0.0 and d.speed > RedlineFx.SCRAPE_SPEED
	_follow("gravel", off_road * clampf(d.speed / 25.0, 0.0, 1.0) if on_ground else 0.0, k)
	_follow("wall", wall, k)
	_follow("scrape", 1.0 if scraping else 0.0, k)

func _follow(key: String, to: float, k: float) -> void:
	levels[key] = lerpf(levels[key], to, k)

func _play_loop(p: AudioStreamPlayer, key: String) -> void:
	if p.stream == null:
		var c := RedlineSoundBank.clip(key)
		if c == null:
			return
		p.stream = c
		p.play()
	var lv: float = levels[key]
	var silent := lv < AUDIBLE  # (stream_paused can't be read back in the frame play() is called)
	p.stream_paused = silent
	if silent:
		return
	p.volume_db = _db(key) + linear_to_db(minf(lv, 1.2))
	p.pitch_scale = pitch_of(key, lv)

func _db(key: String) -> float:
	var t := fx.TUNING
	match key:
		"wind": return t.wind_db
		"nitro_loop": return t.nitro_db
		"wall": return t.wall_whoosh_db
		"squeal": return t.squeal_db
		"gravel": return t.gravel_db
		"spray": return t.spray_db
	return t.scrape_db

static func pitch_of(key: String, lv: float) -> float:
	match key:
		"wind": return 0.7 + 0.65 * lv
		"nitro_loop": return 0.75 + 0.3 * lv
		"squeal": return 0.9 + 0.18 * lv
		"wall": return 0.8 + 0.6 * lv
	return 0.8 + 0.35 * lv

## The nearest rivals, a few times a second.
func _pick_nearest(me: RedlineCarFx) -> void:
	_near.clear()
	var at := me.last_xform.origin
	for id: int in fx.cars:
		var c: RedlineCarFx = fx.cars[id]
		if c == me or c.car.disabled:
			continue
		var d := c.last_xform.origin.distance_squared_to(at)
		if d > REACH * REACH:
			continue
		var i := 0
		while i < _near.size() and _near[i].last_xform.origin.distance_squared_to(at) <= d:
			i += 1
		if i < RIVAL_LOOPS:
			_near.insert(i, c)
			if _near.size() > RIVAL_LOOPS:
				_near.pop_back()

func _rivals() -> void:
	for i in RIVAL_LOOPS:
		var c: RedlineCarFx = null
		if i < _near.size() and is_instance_valid(_near[i]):
			c = _near[i]
		_rival_loop(_rival_nitro[i], "nitro_loop", c, c.burn if c != null else 0.0, fx.TUNING.nitro_db - 4.0)
		var slide := 0.0
		if c != null and c.drive.speed > 5.0:
			slide = 0.45 if c.drive.drifting else clampf(c.drive.slip - 0.08, 0.0, 0.6)
		_rival_loop(_rival_tyres[i], "squeal", c, slide, fx.TUNING.squeal_db - 4.0)

func _rival_loop(p: AudioStreamPlayer3D, key: String, c: RedlineCarFx, lv: float, db: float) -> void:
	if p.stream == null:
		var clip := RedlineSoundBank.clip(key)
		if clip == null:
			return
		p.stream = clip
		p.play()
	var silent := c == null or lv < AUDIBLE * 4.0
	p.stream_paused = silent
	if silent:
		return
	p.global_position = c.last_xform.origin
	p.volume_db = db + linear_to_db(lv)
	p.pitch_scale = pitch_of(key, lv)

## A car that changes from ahead to behind (or the other way) close beside me: air slaps past.
func _passes(me: RedlineCarFx, delta: float) -> void:
	var at := me.last_xform.origin
	var ahead := -me.last_xform.basis.z
	var v := me.car.get_velocity()
	for id: int in fx.cars:
		var c: RedlineCarFx = fx.cars[id]
		if c == me:
			continue
		var quiet := float(_quiet.get(id, 0.0)) - delta
		_quiet[id] = quiet
		var to := c.last_xform.origin - at
		var along := to.dot(ahead)
		var side := signf(along)
		var was := float(_side.get(id, 0.0))
		_side[id] = side
		if was == 0.0 or was == side or quiet > 0.0 or c.car.disabled or (to - ahead * along).length() > PASS_SIDE:
			continue
		var rel := (c.car.get_velocity() - v).length()
		if rel < PASS_REL:
			continue
		_quiet[id] = PASS_AGAIN
		var f := clampf(rel / 40.0, 0.0, 1.0)
		whoosh(c.last_xform.origin, fx.TUNING.pass_whoosh_db + lerpf(-12.0, 0.0, f), lerpf(0.8, 1.35, f))

func _tunnel(me: RedlineCarFx, delta: float) -> void:
	var inside := session.arena.has_method(&"in_tunnel") and bool(session.arena.call(&"in_tunnel", me.last_xform.origin))
	if inside != _was_in_tunnel:
		_was_in_tunnel = inside
		if me.drive.speed > 15.0:  # the mouth of the tunnel
			whoosh(me.last_xform.origin, fx.TUNING.wall_whoosh_db + 6.0, 0.7)
	var to := move_toward(tunnel, 1.0 if inside else 0.0, fx.TUNING.tunnel_fade * delta)
	if to == tunnel:
		return
	tunnel = to
	var i := AudioServer.get_bus_index(BUS)
	if not enabled or i == -1:
		return
	AudioServer.set_bus_effect_enabled(i, 0, tunnel > 0.01)
	(AudioServer.get_bus_effect(i, 0) as AudioEffectReverb).wet = tunnel * fx.TUNING.tunnel_wet

func _music(me: RedlineCarFx, delta: float) -> void:
	var race := session.mode as RaceMode
	if race == null:
		return
	var st := race.state(me.id)
	var finished := not st.is_empty() and bool(st["finished"])
	var last := race.go and not st.is_empty() and int(st["laps"]) >= race.laps_total() - 1 and race.laps_total() > 1
	RedlineMusic.mix_for(race.go, _rival_time(me), me.burn, last, finished, fx.TUNING, music.targets)
	if race.over:
		music.targets.fill(0.0)
	music.tick(delta)

## Seconds to the nearest car at my speed (INF when alone).
func _rival_time(me: RedlineCarFx) -> float:
	if _near.is_empty() or not is_instance_valid(_near[0]):
		return INF
	return _near[0].last_xform.origin.distance_to(me.last_xform.origin) / maxf(me.drive.speed, 10.0)
