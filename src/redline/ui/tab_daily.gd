class_name RedlineDailyTab
extends RedlineTab
## The daily race's page: the car you are lent stands in the showroom, the facts of the day on the left,
## the bonus and the start on the right.

const LEFT_W := 400.0
const RIGHT_W := 300.0
const RACE_H := 72.0

var day: Dictionary = {}
var _go: Button

func view() -> Array:
	return [-32.0, 8.0, 9.6, Vector2(0.04, 0.0)]

func first_focus() -> Control:
	return _go

func build() -> void:
	var date := RedlineDaily.today()
	day = RedlineDaily.pick(date)
	var track := RedlineCareer.track_for(day["track"])
	var spec := RedlineCars.car(day["car"])
	var v := side_panel(LEFT_W)
	text(v, "Today's race", "RlKickerLabel")
	text(v, track.display_name, "RlBigLabel", "TrackName")
	var map := RedlineTrackMap.new()
	map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(map)
	map.set_track(track)
	var facts := column(v, true)
	facts.name = "Facts"
	for r: Array in [["Car", spec.display_name], ["Laps", str(day["laps"])], ["Weather", RaceMode.WEATHER_NAMES[RaceMode.WEATHERS.find(day["weather"])]],
			["Time of day", RedlineTime.names()[RedlineTime.ids().find(day["time"])]], ["Traffic", RedlineCivilians.RULES.amount_names[RedlineCivilians.RULES.amounts.find(day["traffic"])]],
			["Rivals", "%d, %s" % [RedlineDaily.RULES.rivals, BotDifficulty.get_def(day["difficulty"]).display_name]]]:
		var h := row(facts)
		text(h, r[0], "RlDimLabel").size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text(h, r[1], "RlValueLabel")
	var r := side_panel(RIGHT_W, true)
	var done := RedlineDaily.collected(date)
	var streak := RedlineDaily.streak(date)
	text(r, "Bonus", "RlKickerLabel")
	var money := row(r)
	RedlineGlyph.make(money, "credits", Vector2(40, 40))
	text(money, RedlineRewards.money(RedlineDaily.bonus(streak if done else streak + 1)), "RlCarLabel", "Bonus")
	text(r, "Collected. A new race tomorrow." if done else "Finish in the top %d to collect it." % RedlineDaily.RULES.places,
		"RlGoodLabel" if done else "RlTextLabel", "Status", true)
	var h := row(r)
	text(h, "Days in a row", "RlDimLabel").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text(h, str(streak), "RlValueLabel", "Streak")
	if streak + 1 <= RedlineDaily.RULES.streak_max:
		var t := row(r)
		text(t, "Tomorrow", "RlDimLabel").size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text(t, RedlineRewards.money(RedlineDaily.bonus(streak + (1 if done else 2))), "RlCreditsLabel", "Tomorrow")
	spacer(r)
	text(r, "The same race for everybody. The car is lent to you for the day.", "RlDimLabel", "Note", true)
	_go = button(r, "Race", "Race", func() -> void: hub.start_race(RedlineDaily.race(date)), "RlPrimaryButton", Vector2(0, RACE_H))

func refresh() -> void:
	hub.showroom.set_look(RedlineDaily.look(day))
