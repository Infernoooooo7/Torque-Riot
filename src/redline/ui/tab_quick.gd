class_name RedlineQuickTab
extends RedlineTab
## Quick Race: any track, laps, rivals, difficulty, weather and traffic against cars matched to yours.

const LEFT_W := 520.0
const RIGHT_W := 280.0
const LAPS_MAX := 9
const RIVALS_MAX := 7
const DEFAULT_LAPS := 2
const DEFAULT_RIVALS := 5

static var choice: Dictionary = {}  ## kept while the game runs

var _map: RedlineTrackMap
var _track_name: Label
var _blurb: Label
var _length: Label
var _prize: Label
var _car: Label

func view() -> Array:
	return [-30.0, 8.0, 9.6, Vector2(0.24, 0.04)]

func build() -> void:
	var tracks := RedlineCareer.playable_tracks()
	if choice.is_empty():
		choice = {"track": 0, "laps": DEFAULT_LAPS, "rivals": DEFAULT_RIVALS, "difficulty": 1, "weather": 1, "time": 0, "traffic": 1}
	choice["track"] = mini(int(choice["track"]), tracks.size() - 1)
	var v := side_panel(LEFT_W)
	stepper(v, "Track", "Track", tracks.map(func(t: RedlineTrackDef) -> String: return t.display_name), int(choice["track"]), _choose.bind("track", 0))
	stepper(v, "Laps", "Laps", range(1, LAPS_MAX + 1), int(choice["laps"]) - 1, _choose.bind("laps", 1))
	stepper(v, "Rivals", "Rivals", range(1, RIVALS_MAX + 1), int(choice["rivals"]) - 1, _choose.bind("rivals", 1))
	stepper(v, "Difficulty", "Difficulty", BotDifficulty.IDS.map(func(d: String) -> String: return BotDifficulty.get_def(d).display_name), int(choice["difficulty"]), _choose.bind("difficulty", 0))
	stepper(v, "Weather", "Weather", RaceMode.WEATHER_NAMES, int(choice["weather"]), _choose.bind("weather", 0))
	stepper(v, "Time", "Time of day", RedlineTime.names(), int(choice["time"]), _choose.bind("time", 0))
	stepper(v, "Traffic", "Traffic", RedlineCivilians.RULES.amount_names, int(choice["traffic"]), _choose.bind("traffic", 0))
	var r := side_panel(RIGHT_W, true)
	_track_name = text(r, "", "RlBigLabel", "TrackName")
	_blurb = text(r, "", "RlDimLabel", "Blurb", true)
	_map = RedlineTrackMap.new()
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r.add_child(_map)
	_length = text(r, "", "RlDimLabel", "Length")
	_car = text(r, "", "RlDimLabel", "Car", true)
	var h := row(r)
	text(h, "Win", "RlDimLabel").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	RedlineGlyph.make(h, "credits", Vector2(24, 24))
	_prize = text(h, "", "RlCreditsLabel", "Prize")
	button(r, "Race", "Race", func() -> void: hub.start_race(settings()), "RlPrimaryButton", Vector2(0, 68))

func _choose(index: int, key: String, add: int) -> void:
	choice[key] = index + add
	refresh()

func settings() -> Dictionary:
	return RedlineCareer.quick_race(str(_track().id), int(choice["laps"]), int(choice["rivals"]), BotDifficulty.IDS[int(choice["difficulty"])],
		RaceMode.WEATHERS[int(choice["weather"])], RedlineProfile.player_look(), randi(), RedlineCivilians.RULES.amounts[int(choice["traffic"])],
		str(RedlineTime.ids()[int(choice["time"])]))

func _track() -> RedlineTrackDef:
	return RedlineCareer.playable_tracks()[int(choice["track"])]

func refresh() -> void:
	var t := _track()
	_track_name.text = t.display_name
	_blurb.text = t.blurb
	_map.set_track(t)
	var km := RedlineCareer.track_length(t) / 1000.0
	_length.text = "%.1f km lap · %.1f km race" % [km, km * int(choice["laps"])]
	var car := RedlineProfile.selected
	var rating := RedlineProfile.stats(car).rating
	_car.text = "%s, rating %d" % [RedlineCars.car(car).display_name, rating]
	var difficulty := BotDifficulty.IDS[int(choice["difficulty"])]
	_prize.text = RedlineRewards.money(RedlineRewards.quick_prize(RedlineField.shifted(rating, difficulty), int(choice["laps"]), difficulty))
