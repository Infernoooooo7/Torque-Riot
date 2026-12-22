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
	var t := RedlineTrack.new()
	t.track_def = track(str(settings.get("track", "")))
	return t

static func make_driver(session: MatchSession, _kart_id: int, start_index: int) -> BotDriver:
	return RedlineDriver.new(session.arena.get_waypoints(), start_index)
