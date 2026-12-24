class_name Redline
## REDLINE (2.0): full-size car racing with nitro and upgrades. The one place MatchSession and the
## menus ask for this mode's parts. Contract between its modules: docs/redline/CONTRACT.md.

const MODE := "redline"
const CAR_SCENE := "res://src/redline/redline_car.tscn"
const TRACK_DIR := "res://data/redline/tracks"

## Settings of the race the hub just picked; drive_test.gd takes and clears them.
static var pending: Dictionary = {}
static var _tracks: Array[RedlineTrackDef] = []

static func tracks() -> Array[RedlineTrackDef]:
	if _tracks.is_empty():
		_tracks.assign(RedlineCars.load_dir(TRACK_DIR))
	return _tracks

static func track(id: String) -> RedlineTrackDef:
	for t in tracks():
		if str(t.id) == id:
			return t
	return tracks()[0]

static func make_arena(settings: Dictionary) -> GreyboxArena:
	var def := track(str(settings.get("track", "")))
	var time := str(settings.get(RedlineTime.KEY, RedlineTime.OWN))
	var t := RedlineWorldAhead.take(str(def.id))  # Free Ride built it while you drove
	if t != null and t.time != time:
		t.free()
		t = null
	if t == null:
		t = RedlineTrack.new()
		t.track_def = def
		t.time = time
	if str(settings.get(RedlineArcade.KEY, "")) == RedlineFreeRide.ID:
		t.scatter = int(settings.get("bots", 0)) + 1
		t.grid_from = float(settings.get("free_from", NAN))
	return t

## The race, or one of the arcade games when the settings name one (src/redline/arcade/).
static func make_mode(settings: Dictionary) -> RedlineMode:
	var d := RedlineArcade.of(settings)
	return RedlineArcade.make_mode(d) if d != null else RedlineMode.new()

static func make_driver(session: MatchSession, kart_id: int, start_index: int) -> BotDriver:
	var d := RedlineDriver.new(session.arena.get_waypoints(), start_index)
	d.setup_race(session, kart_id, int((session.looks.get(kart_id, {}) as Dictionary).get("rival", -1)))
	return d

## Host: who fills the grid, [{"rival", "name", "look"}, ...] (see RedlineRivals.pick). Without a field
## from the hub they turn up in cars close to the players' own.
static func pick_rivals(session: MatchSession, count: int) -> Array[Dictionary]:
	var arcade := RedlineArcade.of(session.settings)
	if arcade != null and arcade.police:
		return RedlineBlueLights.patrol(arcade, count)
	var sum := 0.0
	for k: Kart in session.karts.values():
		sum += (k as RedlineCar).stats.rating
	return RedlineRivals.roster().pick(count, int(session.settings.get("seed", 0)), session.settings.get("redline_field", []),
		sum / maxi(1, session.karts.size()))
