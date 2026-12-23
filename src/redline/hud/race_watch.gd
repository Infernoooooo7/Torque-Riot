class_name RedlineRaceWatch
extends Node
## Watches the local car on this device and turns what it does into callouts and the numbers of the
## finish card (top speed, drift metres, near misses, air, nitro uses). Reads state and signals only;
## when the mode has its own result data (RedlineMode.result_for) the card prefers that.

signal passed(kart_id: int, clean: bool)

const REASONS := {"drift": &"drift", "near": &"near_miss", "air": &"air", "jump": &"air", "draft": &"draft",
	"slip": &"draft", "pass": &"pass", "overtake": &"pass"}

var session: MatchSession
var tuning: RedlineShowTuning
var callouts: RedlineCallouts
var car: Kart
var top_speed: float = 0.0  ## m/s
var drift_m: float = 0.0
var near_misses: int = 0
var air_s: float = 0.0
var nitro_uses: int = 0
var passes: int = 0
var tricks: int = 0  ## full turns landed
var wrecks: int = 0  ## rivals wrecked
var _trick: StringName = &""
var _drift_now: float = 0.0
var _air_now: float = 0.0
var _draft_now: float = 0.0
var _had_nitro: bool = false
var _reports_misses: bool = false
var _order: Array = []
var _touched: Dictionary = {}  ## kart_id -> race time of the last contact

func setup(p_session: MatchSession, p_tuning: RedlineShowTuning) -> void:
	name = "RaceWatch"
	session = p_session
	tuning = p_tuning
	callouts = RedlineCallouts.new(tuning)
	session.event_applied.connect(_on_event)

func _bind(k: Kart) -> void:
	car = k
	_reports_misses = car.has_signal(&"near_miss")
	if _reports_misses:
		car.connect(&"near_miss", _on_near_miss)
	if car.has_signal(&"nitro_gained"):
		car.connect(&"nitro_gained", _on_nitro_gained)
	if car.has_signal(&"nitro_leveled"):
		car.connect(&"nitro_leveled", func(level: int) -> void:
			if level >= RedlineCar.SURGE:
				callouts.land(&"blast" if level == RedlineCar.BLAST else &"surge"))
	if car.has_signal(&"stunt_landed"):
		car.connect(&"stunt_landed", _on_stunt)
	if car.has_signal(&"car_hit"):
		car.connect(&"car_hit", _on_car_hit)

func race() -> RaceMode:
	return session.mode as RaceMode

## Physics rate: distances add up the same at any frame rate.
func _physics_process(delta: float) -> void:
	var k: Kart = session.karts.get(session.local_kart_id)
	if k == null:
		return
	if k != car:
		_bind(k)
	var r := race()
	if r == null or not r.go or k.disabled or bool(r.state(session.local_kart_id).get("finished", false)):
		return
	var rc := k as RedlineCar
	observe(k, k.is_grounded(), rc != null and rc.drafting, delta)

## One tick of the car's driving.
func observe(k: Kart, on_ground: bool, in_draft: bool, delta: float) -> void:
	var speed := k.get_velocity().length()
	top_speed = maxf(top_speed, speed)
	if k.is_drifting() and on_ground:
		var m := speed * delta
		drift_m += m
		_drift_now += m
		if _drift_now >= tuning.drift_min_m:
			callouts.run(&"drift", _drift_now if callouts.find(&"drift") == null or not callouts.find(&"drift").live else m)
	elif _drift_now > 0.0:
		callouts.stop(&"drift")
		_drift_now = 0.0
	if not on_ground:
		_air_now += delta
	else:
		if _air_now >= tuning.air_min_s:
			air_s += _air_now
			callouts.land(&"air", _air_now)
		_air_now = 0.0
	if in_draft:
		_draft_now += delta
		if _draft_now >= tuning.draft_min_s:
			var e := callouts.find(&"draft")
			callouts.run(&"draft", delta if e != null and e.live else _draft_now)
	elif _draft_now > 0.0:
		callouts.stop(&"draft")
		_draft_now = 0.0
	var rc := k as RedlineCar
	var burning := rc != null and rc.nitro_active
	if burning and not _had_nitro:
		nitro_uses += 1
	_had_nitro = burning

func _process(delta: float) -> void:
	if callouts != null:
		callouts.tick(delta)

static func kind_of(reason: String) -> StringName:
	for k: String in REASONS:
		if reason.contains(k):
			return REASONS[k]
	return &""

func _on_near_miss(..._args: Array) -> void:
	near_misses += 1
	callouts.land(&"near_miss")

func _on_stunt(kind: int, turns: int) -> void:
	tricks += turns
	_trick = RedlineCallouts.trick(kind, turns)
	callouts.land(_trick)

func _on_nitro_gained(...args: Array) -> void:
	if args.size() < 2:
		return
	if StringName(args[0]) == RedlineCar.GAIN_STUNT:
		callouts.earn(_trick, float(args[1]))
		return
	if StringName(args[0]) == RedlineCar.GAIN_WRECK:
		wrecks += 1
		callouts.land(&"wreck")
		callouts.earn(&"wreck", float(args[1]))
		return
	var kind := kind_of(str(args[0]))
	if kind == &"":
		return
	if kind == &"near_miss" and not _reports_misses:
		_on_near_miss()
	callouts.earn(kind, float(args[1]))

func _on_car_hit(...args: Array) -> void:
	if args.is_empty():
		return
	for id: int in session.karts:
		if session.karts[id] == args[0] or (args[0] is int and id == int(args[0])):
			_touched[id] = race().race_time

## Overtakes from the live order: mine are callouts, being passed is a feed line.
func _on_event(kind: String, a: Array) -> void:
	if kind != "race_pos":
		return
	var me := session.local_kart_id
	var was := _order.find(me)
	var now := a.find(me)
	var r := race()
	var arcade := r as RedlineArcadeMode
	if arcade != null and not arcade.by_road():  # places by points: nobody was passed
		_order = a.duplicate()
		return
	if was >= 0 and now >= 0 and r != null and r.go and r.race_time >= tuning.pass_quiet_after_go \
			and not bool(r.state(me).get("finished", false)):
		for id: int in a:
			if id == me or not _order.has(id):
				continue
			if _order.find(id) < was and a.find(id) > now:
				var clean := r.race_time - float(_touched.get(id, -INF)) >= tuning.pass_clean_s
				passes += 1
				if clean:
					callouts.land(&"pass")
				passed.emit(id, clean)
	_order = a.duplicate()

## The finish card's numbers.
func result() -> Dictionary:
	var me := session.local_kart_id
	var r := race()
	var st := r.state(me) if r != null else {}
	var out := {"place": (r.finish_place(me) if r.finish_place(me) > 0 else r.place_of(me)) if r != null else 0,
		"time": float(st.get("finish_time", 0.0)), "best_lap": float(st.get("best_lap", 0.0)), "top_speed": top_speed * RedlineDriveState.KMH,
		"drift_m": drift_m, "near_misses": near_misses, "air_s": air_s, "nitro_uses": nitro_uses, "tricks": tricks, "wrecks": wrecks}
	if r != null and r.has_method(&"result_for"):
		var own: Variant = r.call(&"result_for", me)
		if own is Dictionary:
			for key: String in out:
				if (own as Dictionary).has(key) and own[key] != null:
					out[key] = own[key]
			for key: String in ["arcade", "points", "place_label"]:
				if (own as Dictionary).has(key):
					out[key] = own[key]
	return out
