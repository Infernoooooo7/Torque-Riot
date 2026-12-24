class_name RedlineArcadeTab
extends RedlineTab
## Arcade: short games and Free Ride beside the real races. Pick one by its picture; the panel says how it
## works, what you have done there before, and starts it.

const PANEL_W := 480.0
const ROWS := 2
const START_W := 190.0

static var choice: Dictionary = {}  ## kept while the game runs

var _tiles: Dictionary = {}  ## id -> PictureTile
var _title: Label
var _how: Label
var _best: Label
var _prize: Label
var _options: VBoxContainer

func view() -> Array:
	return [-30.0, 8.0, 9.6, Vector2(-0.2, 0.04)]

func first_focus() -> Control:
	return _tiles.get(choice.get("id", ""))

## Open on this game; "" = what was last chosen, but not Free Ride, which has its own way in.
static func choose(id: String) -> void:
	if choice.is_empty():
		choice = {"id": RedlineArcade.all()[1].id, "track": 0, "rivals": {}, "difficulty": 1, "weather": 1, "time": 0}
	if not id.is_empty():
		choice["id"] = id
	elif str(choice["id"]) == RedlineFreeRide.ID:
		choice["id"] = RedlineArcade.all()[1].id

func build() -> void:
	if choice.is_empty():
		choose("")
	var grid := Control.new()
	grid.name = "Games"
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.set_anchors_preset(Control.PRESET_FULL_RECT)
	grid.offset_right = -(PANEL_W + GAP)
	add_child(grid)
	var i := 0
	var games := RedlineArcade.all()
	var top := games.size() / ROWS  # the longer row goes below
	for d in games:
		var row_no := 0 if i < top else 1
		var cols := top if row_no == 0 else games.size() - top
		var share := Vector2(1.0 / cols, 1.0 / ROWS)
		var b := PictureTile.make(grid, "Mode_" + d.id, d.title, d.blurb, MenuArt.pic("rl_" + d.id), pick.bind(d.id), "RlTileButton")
		b.toggle_mode = true
		b.dim_unless_pressed = true
		var at := Vector2(i - row_no * top, row_no) * share
		b.anchor_left = at.x
		b.anchor_top = at.y
		b.anchor_right = at.x + share.x
		b.anchor_bottom = at.y + share.y
		b.offset_left = GAP * at.x
		b.offset_top = GAP * at.y
		b.offset_right = -GAP * (1.0 - share.x - at.x)
		b.offset_bottom = -GAP * (1.0 - share.y - at.y)
		_tiles[d.id] = b
		i += 1
	var v := side_panel(PANEL_W, true)
	_title = text(v, "", "RlBigLabel", "GameName")
	_how = text(v, "", "RlDimLabel", "How", true)
	_options = column(v)
	_options.name = "Choices"
	spacer(v)
	var h := row(v)
	var told := VBoxContainer.new()  # what you did here before and what it pays, beside the start button
	told.name = "Told"
	told.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(told)
	_best = text(told, "", "RlTextLabel", "Best")
	var pays := row(told)
	RedlineGlyph.make(pays, "credits", Vector2(24, 24))
	_prize = text(pays, "", "RlCreditsLabel", "Prize")
	button(h, "Start", "Race", func() -> void: hub.start_race(settings()), "RlPrimaryButton", Vector2(START_W, 64))
	_fill_options()

func _game() -> RedlineArcadeDef:
	return RedlineArcade.by_id(str(choice["id"]))

func _rivals() -> int:
	return int((choice["rivals"] as Dictionary).get(choice["id"], _game().rivals_default))

func pick(id: String) -> void:
	Audio.play_ui("ui_tick")
	choice["id"] = id
	_fill_options()
	refresh()
	hub.rechain()

func _fill_options() -> void:
	for c in _options.get_children():
		_options.remove_child(c)
		c.queue_free()
	var d := _game()
	var tracks := RedlineCareer.playable_tracks()
	choice["track"] = mini(int(choice["track"]), tracks.size() - 1)
	stepper(_options, "Start in" if d.offline else "Track", "Track", tracks.map(func(t: RedlineTrackDef) -> String: return t.display_name), int(choice["track"]), _choose.bind("track"))
	var counts := range(d.rivals_min if d.offline else maxi(1, d.rivals_min), maxi(1, d.rivals_max) + 1)
	var rivals := stepper(_options, "Other cars" if d.offline else "Rivals", "Rivals", counts, maxi(0, counts.find(_rivals())), func(i: int) -> void:
		choice["rivals"][choice["id"]] = counts[i]
		refresh())
	rivals.visible = d.rivals_max > 0
	var difficulty := stepper(_options, "Difficulty", "Difficulty", BotDifficulty.IDS.map(func(x: String) -> String: return BotDifficulty.get_def(x).display_name),
		int(choice["difficulty"]), _choose.bind("difficulty"))
	difficulty.visible = d.rivals_max > 0
	stepper(_options, "Weather", "Weather", RaceMode.WEATHER_NAMES, int(choice["weather"]), _choose.bind("weather"))
	stepper(_options, "Time", "Time of day", RedlineTime.names(), int(choice["time"]), _choose.bind("time"))

func _choose(index: int, key: String) -> void:
	choice[key] = index
	refresh()

func _difficulty() -> String:
	return BotDifficulty.IDS[int(choice["difficulty"])] if _game().rivals_max > 0 else "normal"

func settings() -> Dictionary:
	return RedlineArcade.race(_game().id, str(_track().id), _rivals(), _difficulty(), RaceMode.WEATHERS[int(choice["weather"])],
		RedlineProfile.player_look(), randi(), str(RedlineTime.ids()[int(choice["time"])]))

func _track() -> RedlineTrackDef:
	return RedlineCareer.playable_tracks()[int(choice["track"])]

func refresh() -> void:
	var d := _game()
	for id: String in _tiles:
		(_tiles[id] as Button).set_pressed_no_signal(id == d.id)
		(_tiles[id] as Control).queue_redraw()
	_title.text = d.title
	_how.text = d.how
	var best := RedlineProfile.arcade_best(d.id, str(_track().id))
	_best.text = "Best here: %s" % d.best_text(best) if best > 0 else "Not played here yet"
	var rating := RedlineProfile.stats(RedlineProfile.selected).rating
	if d.credits_per_point > 0.0:
		_prize.text = "%s per 1,000 pts" % RedlineRewards.money(roundi(d.credits_per_point * 1000.0))
		return
	_prize.text = RedlineRewards.money(RedlineRewards.quick_prize(RedlineField.shifted(rating, _difficulty()), d.prize_laps, _difficulty()))
