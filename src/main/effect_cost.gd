class_name EffectCost
extends Node3D
## What every graphics effect costs on this phone (graphics brief): one still view with cars in it, each effect
## switched on and off again and again so that heat and other apps hit both sides alike, and the difference in
## milliseconds. GPU time where the phone's driver tells it, whole-frame time where it doesn't.
## Settings > Speed test, or res://src/main/effect_cost.tscn -- --game=redline|riot --rounds=N --take=N --quit

signal finished(rows: Array[Dictionary])

const MENU := "res://src/ui/settings.tscn"
const VIEW := {"redline": ["crown_city", 0.02], "riot": ["harbor", 0.0]}
const CARS: PackedStringArray = ["falcata_v10", "halden_gt", "bellona_v12"]
const BUDGET_MS := 1000.0 / 60.0
const SETTLE := 6  ## frames after a switch that don't count
const TAKE := 24  ## frames measured per side per round (--take)
## Effect: [GraphicsPreset field, off, on]. New effects of the brief add their line here.
const EFFECTS := {
	"ACES film tone (off = old AgX)": ["aces", false, true],
	"Normal maps": ["normal_detail", 0, 2],
	"Roughness maps and smudges": ["surface_maps", false, true],
	"Dirt, cracks and patches": ["weathering", false, true],
	"Colour grade": ["grading", false, true],
	"Glow": ["glow", false, true],
	"Light round lamps": ["lamp_halos", false, true],
	"Rim light": ["edge_light", false, true],
	"Sun shadows": ["moon_shadows", false, true],
	"Shade in corners": ["occlusion", false, true],
	"Soft shadow under cars": ["blob_shadows", false, true],
	"Reflection probes": ["reflection_probes", false, true],
	"Mirrors in water and wet ground": ["flat_mirror", false, true],
	"Sun through leaves": ["leaf_glow", false, true],
	"Light under water (Underwater map)": ["caustics", false, true],
	"Mist": ["fog_cards", false, true],
	"Haze in the sky's colour": ["sky_haze", false, true],
	"Light shafts": ["light_cones", false, true],
	"Things beside the road": ["prop_reach", 0.0, 1.0],
	"2x edge smoothing": ["msaa", 0, 2],
}

static var game: String = "redline"
static var last_report: PackedStringArray = []  ## the phone report repeats it

var rounds: int = 6
var take: int = TAKE
var rows: Array[Dictionary] = []
var _quit: bool = false
var _label: Label
var _saved: Array = []

func _ready() -> void:
	var opts := LanTestAgent.parse_args(OS.get_cmdline_user_args())
	game = str(opts.get("game", game))
	rounds = int(opts.get("rounds", rounds))
	take = int(opts.get("take", take))
	_quit = opts.has("quit")
	_saved = [GraphicsSettings.overrides.duplicate(), Engine.max_fps, DisplayServer.window_get_vsync_mode()]
	_build()
	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.name = "Result"
	_label.position = Vector2(20, 20)
	_label.theme_type_variation = "HudWeapon"
	layer.add_child(_label)
	_run()

func _exit_tree() -> void:
	_restore()

func _build() -> void:
	Bloom.forced = true  # by day there is none to measure
	var where: Array = VIEW[game]
	var arena: GreyboxArena
	if game == "redline":
		var t := RedlineTrack.new()
		t.track_def = load("res://data/redline/tracks/%s.tres" % where[0])
		arena = t
	else:
		arena = load("res://src/arena/greybox_arena.tscn").instantiate()
		arena.theme_id = where[0]
	add_child(arena)
	var cam := Camera3D.new()
	cam.fov = 66.0
	cam.far = 4000.0
	add_child(cam)
	cam.make_current()
	var from := Vector3(0, 3, 30)
	var ahead := Vector3(-0.42, 0, -0.9)
	if arena is RedlineTrack:
		var path := (arena as RaceTrack).path
		var s := path.length * float(where[1])
		from = path.pos_at(s) + Vector3.UP * 2.4
		ahead = (path.pos_at(s + 26.0) - path.pos_at(s)).normalized()
	cam.position = from
	cam.look_at(from + ahead * 26.0 + Vector3.DOWN * 1.6)
	for k in CARS.size():
		var v := KartVisual.new() if game == "riot" else RedlineCarVisual.new()
		add_child(v)
		v.setup_preview()
		if v is RedlineCarVisual:
			(v as RedlineCarVisual).show_car(RedlineCars.car(CARS[k]))
		v.position = from + ahead * (8.0 + 5.5 * k) + cam.global_basis.x * [-2.2, 2.3, -1.0][k]
		v.position.y = from.y - (2.4 if game == "redline" else 3.0)
		v.rotation.y = cam.rotation.y

func _run() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for _f in SETTLE * 3:
		await get_tree().process_frame
	var n := 0
	for effect: String in EFFECTS:
		n += 1
		_label.text = "Measuring %d of %d: %s" % [n, EFFECTS.size(), effect]
		var def: Array = EFFECTS[effect]
		var gpu := [PackedFloat32Array(), PackedFloat32Array()]
		var frame := [PackedFloat32Array(), PackedFloat32Array()]
		for r in rounds * 2:
			var side := r % 2
			GraphicsSettings.overrides[def[0]] = def[1 + side]
			GraphicsSettings.apply()
			Engine.max_fps = 0
			for _f in SETTLE:
				await get_tree().process_frame
			var last := Time.get_ticks_usec()
			for _f in take:
				await get_tree().process_frame
				if not is_inside_tree():
					return
				var now := Time.get_ticks_usec()
				frame[side].append((now - last) / 1000.0)
				last = now
				gpu[side].append(RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))
		GraphicsSettings.overrides = (_saved[0] as Dictionary).duplicate()
		rows.append(compare(effect, gpu, frame))
	_restore()
	last_report = report(rows, game, GraphicsSettings.preset_name)
	_label.text = "\n".join(last_report)
	print("\n".join(last_report))
	if _quit:
		finished.emit(rows)
		get_tree().quit()
		return
	var back := Button.new()
	back.name = "Back"
	back.text = "Back to settings"
	back.custom_minimum_size = UiKit.BUTTON_MIN
	back.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 20)
	back.pressed.connect(func() -> void: UiKit.go(self, MENU))
	_label.get_parent().add_child(back)
	back.grab_focus()
	finished.emit(rows)

func _restore() -> void:
	if _saved.is_empty():
		return
	Bloom.forced = false
	GraphicsSettings.overrides = _saved[0]
	GraphicsSettings.apply()
	Engine.max_fps = _saved[1]
	DisplayServer.window_set_vsync_mode(_saved[2])
	_saved = []

## Middle values, so that one hitch doesn't count. Off side first in both.
static func compare(effect: String, gpu: Array, frame: Array) -> Dictionary:
	var timed := median(gpu[1]) > 0.0
	var from: Array = gpu if timed else frame
	var off := median(from[0])
	var on := median(from[1])
	return {"effect": effect, "off_ms": off, "on_ms": on, "cost_ms": on - off, "gpu": timed}

static func median(v: PackedFloat32Array) -> float:
	if v.is_empty():
		return 0.0
	var s := v.duplicate()
	s.sort()
	return s[s.size() / 2]

static func report(rows_: Array[Dictionary], game_: String, preset_: String) -> PackedStringArray:
	var out: PackedStringArray = ["Effect costs, %s, %s (60 fps leaves %.1f ms)" % [game_.to_upper(), preset_, BUDGET_MS]]
	for r in rows_:
		out.append("%s: %+.2f ms (%.1f to %.1f%s)" % [r.effect, r.cost_ms, r.off_ms, r.on_ms, "" if r.gpu else ", whole frame"])
	return out
