class_name RedlineStatBars
extends VBoxContainer
## The five numbers of a car as animated bars, with an optional preview of a change: the gain is
## drawn green and the new value stands beside the old one. Full scale = the fastest maxed car.

const KMH := 3.6
const BAR_H := 8.0
const ANIM_S := 0.35
const FLOOR := 0.6  ## the empty end of a bar, as a share of the weakest stock car
const ROWS: Array = [["top_speed", "Top speed", "%d km/h"], ["accel", "0-100 km/h", "%.1f s"], ["grip", "Grip", "%.2f g"],
	["brakes", "Braking", "%.2f g"], ["nitro", "Nitro", "%.1f s"]]

static var _range: Dictionary = {}  ## stat -> [low, high]

var shown: Dictionary = {}  ## stat -> 0..1 on screen now
var gain: Dictionary = {}  ## stat -> 0..1 at the end of the preview
var _values: Dictionary = {}
var _bars: Dictionary = {}
var _tween: Tween

static func values_of(s: RedlineStats) -> Dictionary:
	return {"top_speed": s.top_speed * KMH, "accel": s.accel_0_100, "grip": s.grip, "brakes": s.brake_g, "nitro": s.nitro_capacity}

static func _scale() -> Dictionary:
	if _range.is_empty():
		for c in RedlineCars.cars():
			var stock := values_of(RedlineUpgrades.stats(c, {}))
			var top := values_of(RedlineUpgrades.stats(c, RedlineUpgrades.maxed()))
			for k: String in stock:
				var r: Array = _range.get(k, [INF, 0.0])
				_range[k] = [minf(r[0], _good(k, stock[k])), maxf(r[1], _good(k, top[k]))]
		for k: String in _range:
			_range[k][0] *= FLOOR
	return _range

static func _good(stat: String, v: float) -> float:
	return 1.0 / v if stat == "accel" else v  # fewer seconds = a longer bar

static func share(stat: String, v: float) -> float:
	var r: Array = _scale()[stat]
	return clampf((_good(stat, v) - r[0]) / (r[1] - r[0]), 0.0, 1.0)

func _init() -> void:
	name = "StatBars"
	theme_type_variation = "RlStatColumn"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for row: Array in ROWS:
		var box := RedlineTab.column(self, true)
		box.name = "Stat_" + str(row[0])
		var line := HBoxContainer.new()
		box.add_child(line)
		var l := Label.new()
		l.text = row[1]
		l.theme_type_variation = "RlDimLabel"
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(l)
		var v := Label.new()
		v.theme_type_variation = "RlValueLabel"
		line.add_child(v)
		var after := Label.new()
		after.theme_type_variation = "RlGoodLabel"
		line.add_child(after)
		var bar := Control.new()
		bar.custom_minimum_size = Vector2(0, BAR_H)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.draw.connect(_draw_bar.bind(bar, row[0]))
		box.add_child(bar)
		_bars[row[0]] = bar
		_values[row[0]] = [v, after]
		shown[row[0]] = 0.0
		gain[row[0]] = 0.0

## Show `now`; with `next`, preview the change to it.
func show_stats(now: RedlineStats, next: RedlineStats = null) -> void:
	var a := values_of(now)
	var b := values_of(next) if next != null else a
	if _tween != null:
		_tween.kill()
	_tween = null
	var animate := is_inside_tree() and not Prefs.reduced_motion()
	if animate:
		_tween = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	for row: Array in ROWS:
		var k: String = row[0]
		(_values[k][0] as Label).text = str(row[2]) % a[k]
		var changed: bool = str(row[2]) % a[k] != str(row[2]) % b[k]
		(_values[k][1] as Label).text = "> " + str(row[2]) % b[k] if changed else ""
		(_values[k][1] as Label).visible = changed
		var to := [share(k, a[k]), share(k, b[k])]
		if animate:
			_tween.tween_method(_set_shown.bind(k), float(shown[k]), float(to[0]), ANIM_S)
			_tween.tween_method(_set_gain.bind(k), float(gain[k]), float(to[1]), ANIM_S)
		else:
			_set_shown(to[0], k)
			_set_gain(to[1], k)

func _set_shown(v: float, k: String) -> void:
	shown[k] = v
	(_bars[k] as Control).queue_redraw()

func _set_gain(v: float, k: String) -> void:
	gain[k] = v
	(_bars[k] as Control).queue_redraw()

func _draw_bar(bar: Control, k: String) -> void:
	var s := bar.size
	bar.draw_rect(Rect2(Vector2.ZERO, s), Color(1, 1, 1, 0.12))
	if float(gain[k]) > float(shown[k]):
		bar.draw_rect(Rect2(0, 0, s.x * float(gain[k]), s.y), Color("3ddc6a"))
	bar.draw_rect(Rect2(0, 0, s.x * float(shown[k]), s.y), Color("f2f4f8"))
