extends Screen
## Daily Challenge card (post-1.0): today's circuit, car, weather, bots, laps and gold target, your
## best time today and your streak; Start runs the race (DailyChallenge.pending -> Practice).

const PRACTICE := "res://src/main/drive_test.tscn"
const CARD_COLUMNS := 2
const VALUE_MIN_W := 360.0

var challenge: Dictionary = {}

func _init() -> void:
	title_text = "DAILY CHALLENGE"
	back_target = MENU

func build() -> void:
	var date := DailyChallenge.today()
	challenge = DailyChallenge.pick(date)
	var state := DailyChallenge.load_state()
	var card := PanelContainer.new()
	card.name = "Card"
	card.theme_type_variation = "CardPanel"
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(card)
	var col := VBoxContainer.new()
	card.add_child(col)
	var track := load("res://data/tracks/%s.tres" % challenge["track"]) as TrackDef
	UiKit.label(col, "%s — %s" % [date, track.display_name], "TrackName", "SectionLabel")
	var grid := GridContainer.new()
	grid.name = "Details"
	grid.columns = CARD_COLUMNS
	col.add_child(grid)
	var best := DailyChallenge.best_on(state, date)
	var gold := float(challenge["gold"])
	var rows: Array = [
		["Car", Prefs.GARAGE.CARS.names[int(challenge["car"])]],
		["Venue", GreyboxArena.load_theme(str(challenge["map"])).display_name],
		["Weather", RaceMode.WEATHER_NAMES[maxi(0, RaceMode.WEATHERS.find(str(challenge["weather"])))]],
		["Bots", "%d × %s" % [DailyChallenge.RULES.bots, BotDifficulty.get_def(str(challenge["bot_difficulty"])).display_name]],
		["Race", "%d laps" % int(challenge["laps"])],
		["Gold", RacePanel._clock(gold)],
		["Best today", (RacePanel._clock(best) + ("  GOLD!" if best <= gold else "")) if best > 0.0 else "—"],
		["Streak", _days(DailyChallenge.streak_on(state, date))],
	]
	for r: Array in rows:
		var k := Label.new()
		k.text = str(r[0])
		k.theme_type_variation = "DimLabel"
		grid.add_child(k)
		var v := Label.new()
		v.name = "Value_" + str(r[0]).replace(" ", "")
		v.text = str(r[1])
		v.custom_minimum_size.x = VALUE_MIN_W
		grid.add_child(v)
	var start := UiKit.button(col, "Start", start_race, "Start", "PrimaryButton")
	start.size_flags_horizontal = Control.SIZE_SHRINK_CENTER

static func _days(n: int) -> String:
	return "%d day%s" % [n, "" if n == 1 else "s"]

func start_race() -> void:
	DailyChallenge.pending = challenge.duplicate()
	UiKit.go(self, PRACTICE)
