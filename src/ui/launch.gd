extends Screen
## The first screen (owner, 2.0.1): which game? RIOT on one side, REDLINE on the other, each half a
## picture from the game itself. Logo, build and the way out live here too.

const RIOT := "res://src/ui/main_menu.tscn"
const SETTINGS := "res://src/ui/settings.tscn"
const SLANT := 0.13  ## how far the cut between the halves leans, as a share of the width
const GAP := 6.0
const SLIDE_S := 0.6
const TEXT_MARGIN := Vector2(48, 40)

var halves: Array[LaunchHalf] = []

func _init() -> void:
	is_home = true

func build() -> void:
	(body.get_parent() as Control).visible = false
	for g: Array in [["riot", "Riot", "RIOT", "Karts with guns. Battles, races and cups.", RIOT, "MenuTileButton"],
			["redline", "Redline", "REDLINE", "Fast cars, nitro, upgrades and a career.", RedlineHub.SCENE, "RlTileButton"]]:
		var h := LaunchHalf.new()
		h.name = g[1]
		h.right = g[0] == "redline"
		h.picture = MenuArt.pic("launch_" + str(g[0]))
		h.theme_type_variation = g[5]
		h.set_anchors_preset(Control.PRESET_FULL_RECT)
		h.pressed.connect(choose.bind(g[0], g[4]))
		add_child(h)
		move_child(h, frame.get_index())
		var col := RedlineTab.column(h, true)
		col.name = "Words"
		col.theme_type_variation = "LaunchColumn"
		col.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT if h.right else Control.PRESET_BOTTOM_LEFT)
		col.grow_vertical = Control.GROW_DIRECTION_BEGIN
		col.grow_horizontal = Control.GROW_DIRECTION_BEGIN if h.right else Control.GROW_DIRECTION_END
		var side := HORIZONTAL_ALIGNMENT_RIGHT if h.right else HORIZONTAL_ALIGNMENT_LEFT
		RedlineTab.text(col, g[2], "LaunchNameLabel").horizontal_alignment = side
		RedlineTab.text(col, g[3], "LaunchTextLabel").horizontal_alignment = side
		h.words = col
		halves.append(h)
	RedlineTab.text(header, "TORQUE RIOT", "LaunchBrandLabel", "Logo").vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var info := RedlineTab.text(header, "Version %s" % ProjectSettings.get_setting("application/config/version"), "LaunchSmallLabel", "Build")
	info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	RedlineTab.spacer(header)
	for b: Array in [["Settings", "gear", func() -> void: UiKit.go(self, SETTINGS)], ["Quit", "exit", func() -> void: get_tree().quit()]]:
		UiKit.icon_button(header, b[1], b[0], b[2])
	for c: Control in [frame, header.get_parent(), header]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE  # the halves are pressed through them
	if StartShow.due:
		StartShow.due = false
		_open_with_show()
	else:
		Updater.check_on_launch.call_deferred(self)
		CrashCard.open_on.call_deferred(self)
		ShaderKeep.begin(get_tree())

## The start-up show plays over this page; as it ends the two games slide in from their sides.
func _open_with_show() -> void:
	music = false
	var s := StartShow.new()
	for h in halves:
		h.slide = 1.0
	(header as Control).modulate.a = 0.0
	s.parting.connect(func() -> void:
		Audio.menu_music(true, "menu_riot")
		var t := create_tween().set_parallel().set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
		for h in halves:
			t.tween_property(h, "slide", 0.0, SLIDE_S if not Prefs.reduced_motion() else 0.01)
		t.tween_property(header, "modulate:a", 1.0, SLIDE_S))
	s.finished.connect(func() -> void:
		Updater.check_on_launch(self)
		CrashCard.open_on(self)
		ShaderKeep.begin(get_tree()))
	add_child(s)

## The game played last is the one a gamepad's A opens.
func first_focus() -> Control:
	return halves[1 if str(Prefs.get_value("profile", "last_game")) == "redline" else 0]

func _fit_safe_area() -> void:
	super._fit_safe_area()
	for h in halves:
		h.words.offset_bottom = frame.offset_bottom + MARGIN - TEXT_MARGIN.y
		h.words.offset_top = h.words.offset_bottom
		if h.right:
			h.words.offset_right = frame.offset_right + MARGIN - TEXT_MARGIN.x
			h.words.offset_left = h.words.offset_right
		else:
			h.words.offset_left = frame.offset_left - MARGIN + TEXT_MARGIN.x
			h.words.offset_right = h.words.offset_left

func choose(id: String, scene: String) -> void:
	Audio.play_ui("ui_confirm")
	Prefs.set_value("profile", "last_game", id)
	UiKit.go(self, scene)

## One slanted half of the screen. Only taps inside its own shape count.
class LaunchHalf extends Button:
	const DRIFT := 0.05  ## how far the picture slowly moves in
	const DRIFT_S := 16.0
	const PRESS_ZOOM := 0.03

	var right: bool = false
	var picture: Texture2D
	var words: Control
	var slide: float = 0.0:  ## 1 = still off its side of the screen
		set(v):
			slide = v
			position.x = size.x * 0.6 * v * (1.0 if right else -1.0)
	var _t: float = 0.0

	func _ready() -> void:
		for s: Signal in [mouse_entered, mouse_exited, focus_entered, focus_exited, button_down, button_up, resized]:
			s.connect(queue_redraw)
		set_process(not Prefs.reduced_motion())

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func shape() -> PackedVector2Array:
		var w := size.x
		var h := size.y
		var top := w * (0.5 + SLANT * 0.5)
		var foot := w * (0.5 - SLANT * 0.5)
		var g := GAP * 0.5
		if right:
			return PackedVector2Array([Vector2(top + g, 0), Vector2(w, 0), Vector2(w, h), Vector2(foot + g, h)])
		return PackedVector2Array([Vector2.ZERO, Vector2(top - g, 0), Vector2(foot - g, h), Vector2(0, h)])

	func _has_point(p: Vector2) -> bool:
		return Geometry2D.is_point_in_polygon(p, shape())

	func _draw() -> void:
		var pts := shape()
		var x0 := size.x
		var x1 := 0.0
		for p in pts:
			x0 = minf(x0, p.x)
			x1 = maxf(x1, p.x)
		var box := Rect2(x0, 0, x1 - x0, size.y)
		var zoom := 1.0 + DRIFT * (0.5 - 0.5 * cos(TAU * _t / DRIFT_S)) + (PRESS_ZOOM if button_pressed else 0.0)
		var lit := has_focus() or is_hovered() or button_pressed
		MenuArt.draw(self, picture, pts, box, Color.WHITE if lit else Color(0.8, 0.8, 0.84), zoom)
		var clear := Color(0.02, 0.03, 0.05, 0.0)
		var dark := Color(0.02, 0.03, 0.05, 0.85)
		# Dark foot under the words and a thin dark top under the logo, both cut to the same slant.
		for band: Array in [[0.5, 1.0, clear, dark], [0.0, 0.2, Color(dark, 0.6), clear]]:
			var a := _edge(float(band[0]))
			var b := _edge(float(band[1]))
			draw_polygon(PackedVector2Array([Vector2(a.x, a.z), Vector2(a.y, a.z), Vector2(b.y, b.z), Vector2(b.x, b.z)]),
				PackedColorArray([band[2], band[2], band[3], band[3]]))
		if lit:
			var c := (get_theme_stylebox("pressed") as StyleBoxFlat).border_color
			var e0 := _edge(0.0)
			var e1 := _edge(1.0)
			draw_line(Vector2(e0.x if right else e0.y, 0), Vector2(e1.x if right else e1.y, size.y), c, GAP, true)
			draw_rect(Rect2(e1.x if right else 0.0, size.y - GAP, e1.y - e1.x if right else e1.y, GAP), c)

	## Left x, right x and y of the half at a height (0 = top, 1 = bottom).
	func _edge(at: float) -> Vector3:
		var s := shape()
		return Vector3(lerpf(s[0].x, s[3].x, at), lerpf(s[1].x, s[2].x, at), size.y * at)
