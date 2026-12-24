class_name RedlineCareerTab
extends RedlineTab
## Career: chapters of five events. The left panel lists the events, the right one shows the picked
## event's track, rules, three star goals and prize.

const LEFT_W := 420.0
const RIGHT_W := 340.0
const EVENT_H := 60.0
const MAP_H := 92.0

var chapter: int = 0
var event: RedlineEvent
var _list: VBoxContainer
var _chapter_name: Label
var _chapter_note: Label
var _title: Label
var _where: Label
var _rules: Label
var _map: RedlineTrackMap
var _goals: Array = []  ## [glyph, label] per star
var _rating: Label
var _prize: Label
var _go: Button

func view() -> Array:
	return [-34.0, 9.0, 9.8, Vector2(0.08, 0.05)]

func build() -> void:
	event = RedlineCareer.next_event(RedlineProfile.progress())
	chapter = event.chapter
	var v := side_panel(LEFT_W)
	var head := row(v)
	button(head, "‹", "PrevChapter", _turn.bind(-1), "RlArrowButton", Vector2(56, 56))
	var names := column(head, true)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	_chapter_name = text(names, "", "RlValueLabel", "ChapterName")
	_chapter_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chapter_note = text(names, "", "RlDimLabel", "ChapterNote")
	_chapter_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button(head, "›", "NextChapter", _turn.bind(1), "RlArrowButton", Vector2(56, 56))
	_list = column(v)
	_list.name = "Events"
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var r := side_panel(RIGHT_W, true)
	_title = text(r, "", "RlBigLabel", "EventName")
	_where = text(r, "", "RlDimLabel", "Where")
	_map = RedlineTrackMap.new()
	_map.custom_minimum_size.y = MAP_H
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r.add_child(_map)
	_rules = text(r, "", "RlDimLabel", "Rules", true)
	for i in RedlineCareer.STARS:
		var h := row(r)
		var g := RedlineGlyph.make(h, "star", Vector2(24, 24))
		var l := text(h, "", "RlTextLabel", "Goal_%d" % i, true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_goals.append([g, l])
	var h2 := row(r)
	_rating = text(h2, "", "RlDimLabel", "Ratings")
	_rating.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	RedlineGlyph.make(h2, "credits", Vector2(24, 24))
	_prize = text(h2, "", "RlCreditsLabel", "Prize")
	_go = button(r, "", "Race", _start, "RlPrimaryButton", Vector2(0, 64))
	_fill_list()

func _turn(by: int) -> void:
	Audio.play_ui("ui_tick")
	chapter = posmod(chapter + by, RedlineCareer.DEF.chapter_names.size())
	event = RedlineCareer.events(chapter)[0]
	_fill_list()
	refresh()
	hub.rechain()

func _fill_list() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	for e in RedlineCareer.events(chapter):
		var b := card(_list, "Event_" + e.id, Vector2(0, EVENT_H), false, pick.bind(e))
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var h := inside(b)
		var open := RedlineProfile.event_open(e)
		text(h, e.title, "RlValueLabel" if open else "RlDimLabel").size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if not e.max_tier.is_empty():
			RedlineGlyph.tier(h, e.max_tier, Vector2(30, 24))
		if open:
			var bits := RedlineCareer.stars_of(RedlineProfile.progress(), e.id)
			for i in RedlineCareer.STARS:
				RedlineGlyph.make(h, "star", Vector2(22, 22), (bits >> i) & 1)
		else:
			RedlineGlyph.make(h, "lock", Vector2(24, 24)).tint = Color("a7aebd")

func pick(e: RedlineEvent) -> void:
	Audio.play_ui("ui_tick")
	event = e
	refresh()

func refresh() -> void:
	var d := RedlineCareer.DEF
	var progress := RedlineProfile.progress()
	_chapter_name.text = "%d. %s" % [chapter + 1, d.chapter_names[chapter]]
	if RedlineProfile.chapter_open(chapter):
		_chapter_note.text = "%d of %d stars" % [RedlineCareer.total_stars(progress, chapter), RedlineCareer.events(chapter).size() * RedlineCareer.STARS]
	else:
		_chapter_note.text = "Opens at %d stars, you have %d" % [d.chapter_stars[chapter], RedlineCareer.total_stars(progress)]
	for b: Button in _list.get_children():
		b.set_pressed_no_signal(b.name == "Event_" + event.id)
	var t := RedlineCareer.track_for(event.track)
	_title.text = event.title
	_where.text = t.display_name
	_map.set_track(t)
	var rules := ["%d lap%s" % [event.laps, "" if event.laps == 1 else "s"], RaceMode.WEATHER_NAMES[maxi(0, RaceMode.WEATHERS.find(event.weather))]]
	if event.time != RedlineTime.OWN:
		rules.append(RedlineTime.of(event.time).display_name)
	if event.traffic != "none":
		rules.append("busy road" if event.traffic == "busy" else "traffic")
	if not event.max_tier.is_empty():
		rules.append("tier %s cars" % event.max_tier if event.max_tier == "D" else "tier %s or lower" % event.max_tier)
	_rules.text = " · ".join(PackedStringArray(rules))
	var bits := RedlineCareer.stars_of(progress, event.id)
	var words := RedlineCareer.goal_texts(event)
	for i in RedlineCareer.STARS:
		(_goals[i][0] as RedlineGlyph).set_value((bits >> i) & 1)
		(_goals[i][1] as Label).text = words[i]
	var car := RedlineProfile.selected
	var mine := RedlineProfile.stats(car).rating
	_rating.text = "Rivals %d · You %d" % [RedlineCareer.field_rating(event, mine), mine]
	_prize.text = RedlineRewards.money(event.prize)
	var open := RedlineProfile.event_open(event)
	var allowed := RedlineCareer.car_allowed(event, RedlineCars.car(car))
	_go.disabled = not open
	_go.text = "Race" if open and allowed else ("Choose another car" if open else _why_closed())

func _why_closed() -> String:
	return "Finish the event before" if RedlineProfile.chapter_open(chapter) else "Win more stars first"

func _start() -> void:
	if not RedlineCareer.car_allowed(event, RedlineCars.car(RedlineProfile.selected)):
		hub.show_tab("garage")
		return
	hub.start_race(RedlineCareer.event_race(event, RedlineProfile.player_look(), randi()))
