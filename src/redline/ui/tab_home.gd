class_name RedlineHomeTab
extends RedlineTab
## REDLINE's front page: your car, the next career race with one big Race button, and seven
## pictures that lead to a free ride, the career, the daily race, a quick race, the arcade games, the garage and Wi-Fi.

const CARD_W := 400.0
const TILES_H := 150.0
const RACE_H := 72.0
const MAP_H := 70.0

var event: RedlineEvent
var _go: Button

func view() -> Array:
	return [-32.0, 8.0, 8.8, Vector2(0.24, -0.16)]

func first_focus() -> Control:
	return _go

func build() -> void:
	event = RedlineCareer.next_event(RedlineProfile.progress())
	var v := side_panel(CARD_W, false, "NextRace")
	(v.get_parent() as Control).offset_bottom = -(TILES_H + GAP)
	var track := RedlineCareer.track_for(event.track)
	text(v, "Next race", "RlKickerLabel")
	text(v, event.title, "RlBigLabel", "EventName")
	text(v, "%s · %d lap%s" % [track.display_name, event.laps, "" if event.laps == 1 else "s"], "RlDimLabel", "Where")
	var map := RedlineTrackMap.new()
	map.custom_minimum_size.y = MAP_H
	map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(map)
	map.set_track(track)
	var h := row(v)
	text(h, "Win", "RlTextLabel").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	RedlineGlyph.make(h, "credits", Vector2(24, 24))
	text(h, RedlineRewards.money(event.prize), "RlCreditsLabel", "Prize")
	var allowed := RedlineCareer.car_allowed(event, RedlineCars.car(RedlineProfile.selected))
	_go = button(v, "Race" if allowed else "Choose another car", "Race", _race, "RlPrimaryButton", Vector2(0, RACE_H))
	_car_name()
	var tiles := row(self, "Places")
	tiles.set_anchors_preset(Control.PRESET_BOTTOM_WIDE, true)  # true: see RedlineTab.setup
	tiles.offset_top = -TILES_H
	tiles.offset_bottom = 0.0
	var stars := RedlineCareer.total_stars(RedlineProfile.progress())
	var owned := RedlineCars.cars().filter(func(c: RedlineCarSpec) -> bool: return RedlineProfile.owns(str(c.id))).size()
	var today := RedlineDaily.today()
	for p: Array in [["FreeRide", "Free Ride", "Every world, one drive", "rl_free_ride", _arcade.bind(RedlineFreeRide.ID)],
			["Career", "Career", "%d stars won" % stars, "rl_career", hub.show_tab.bind("career")],
			["Daily", "Daily Race", "Bonus collected" if RedlineDaily.collected(today) else "Bonus %s" % RedlineRewards.money(RedlineDaily.bonus(RedlineDaily.streak(today) + 1)),
				"rl_" + str(RedlineDaily.pick(today)["track"]), hub.show_tab.bind("daily")],
			["QuickRace", "Quick Race", "Any track, your rules", "rl_quick", hub.show_tab.bind("quick")],
			["Arcade", "Arcade", "%d short games" % (RedlineArcade.all().size() - 1), "rl_arcade", _arcade.bind("")],
			["Garage", "Garage", "%d of %d cars" % [owned, RedlineCars.cars().size()], "rl_garage", hub.show_tab.bind("garage")],
			["Wifi", "Wi-Fi", "Race your friends", "rl_wifi", hub.open_wifi]]:
		PictureTile.make(tiles, "Go_" + str(p[0]), p[1], p[2], MenuArt.pic(p[3]), p[4], "RlTileButton")

## The car you drive, named large in the free corner.
func _car_name() -> void:
	var spec := RedlineCars.car(RedlineProfile.selected)
	var col := column(self, true)
	col.name = "MyCarName"
	col.set_anchors_preset(Control.PRESET_TOP_RIGHT, true)
	col.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	text(col, spec.display_name, "RlCarLabel").horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var h := row(col)
	h.alignment = BoxContainer.ALIGNMENT_END
	RedlineGlyph.tier(h, spec.tier, Vector2(30, 24))
	text(h, "Rating %d" % RedlineProfile.stats(RedlineProfile.selected).rating, "RlTextLabel")

## The arcade page; with a game chosen when the tile names one.
func _arcade(id: String) -> void:
	RedlineArcadeTab.choose(id)
	hub.show_tab("arcade")

func _race() -> void:
	if not RedlineCareer.car_allowed(event, RedlineCars.car(RedlineProfile.selected)):
		hub.show_tab("garage")
		return
	hub.start_race(RedlineCareer.event_race(event, RedlineProfile.player_look(), randi()))
