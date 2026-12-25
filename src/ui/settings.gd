extends Screen
## Settings (SPEC §8.2, §9): Graphics (preset + advanced, render scale, FPS cap, benchmark),
## Audio (bus volumes), Controls (touch layout editor, opacity, left-handed, key list) and
## Accessibility (crew palette, UI scale, shake/flash, captions, hold/toggle, reduced motion).
## Everything saves to user://settings.cfg as it changes. Also opened over a match (overlay).

const TABS: PackedStringArray = ["Graphics", "Audio", "Controls", "Accessibility", "Updates", "About"]
const UPDATE_DIALOG := "res://src/ui/update_dialog.tscn"
const PRESETS: PackedStringArray = ["LOW", "MEDIUM", "HIGH", "ULTRA"]
const FPS_CAPS: Array[int] = [30, 60, 90, 120, 144, 165, 0]  ## 0 = the display's top refresh rate (1.0.25: 144/165)
const BENCHMARK := "res://src/main/benchmark.tscn"
const EFFECT_COST := "res://src/main/effect_cost.tscn"
const LAYOUT_EDITOR := "res://src/ui/touch_layout_editor.tscn"
const REPORT_BOX_MIN := Vector2(0, 360)  ## Show phone report: room for every line (scrolls beyond)
## Advanced graphics toggles: preset field -> label.
const ADVANCED := {
	"moon_shadows": "Sun and moon shadows", "headlight_shadows": "Own headlight shadows",
	"rival_headlights": "Rival headlights", "floodlight_shadows": "Floodlight shadows",
	"glow": "Glow", "lamp_halos": "Light round lamps", "edge_light": "Rim light", "light_cones": "Light shafts", "fog_cards": "Mist",
	"leaf_glow": "Sun through leaves", "caustics": "Light under water", "sky_haze": "Haze in the sky's colour",
	"fine_sky": "Sharp sky (from the next match)",
	"reflection_probes": "Reflections", "flat_mirror": "Mirrors in water and wet ground", "blob_shadows": "Soft shadow under cars", "occlusion": "Shade in corners",
	"weathering": "Dirt and cracks",
	"camera_rain": "Rain on the lens", "speed_lines": "Speed lines"}
const BUS_LABELS := {"Master": "Master", "Music": "Music", "SFX": "Effects", "UI": "Menus",
	"Announcer": "Announcer", "Ambience": "Ambience"}

var tab: String = "Graphics"
var content: VBoxContainer
var tab_buttons: Dictionary = {}

func _init() -> void:
	title_text = "Settings"
	back_target = MENU

func build() -> void:
	var rail := UiKit.rail(self)
	for t in TABS:
		tab_buttons[t] = UiKit.rail_button(rail, t, "Tab_" + t, func() -> void: show_tab(t))
	content = VBoxContainer.new()
	content.name = "Content"
	body.add_child(content)
	show_tab(tab, false)

func show_tab(t: String, focus: bool = true) -> void:
	tab = t
	for k: String in tab_buttons:
		(tab_buttons[k] as Button).set_pressed_no_signal(k == t)
	for c in content.get_children():
		content.remove_child(c)
		c.queue_free()
	match t:
		"Graphics": _graphics()
		"Audio": _audio()
		"Controls": _controls()
		"Accessibility": _access()
		"Updates": _updates()
		"About": _about()
	(body.get_parent() as ScrollContainer).scroll_vertical = 0
	if focus:
		refocus(tab_buttons[t])

func first_focus() -> Control:
	return tab_buttons.get(tab)

# ---------------------------------------------------------------- tabs

func _graphics() -> void:
	var gs := GraphicsSettings
	var offered := gs.available_presets()  # CINEMATIC only in the cinematic build (0.14.4)
	var main := UiKit.group(content, "Quality")
	var preset := UiKit.options(offered, offered.find(gs.preset_name), func(i: int) -> void:
		gs.set_preset(offered[i])
		show_tab("Graphics", false))
	preset.name = "Preset"
	UiKit.row(main, "Quality preset%s" % (" (customised)" if not gs.overrides.is_empty() else ""), preset)
	UiKit.note(main, "LOW for long battery life, MEDIUM for 60 fps, HIGH for 120 fps, ULTRA and RTX UNLOCKED run at your display's full refresh rate (RTX UNLOCKED: every effect at maximum).")
	var cur := gs.effective()  # what the player chose, whatever the phone had to give up meanwhile
	var rs := UiKit.slider(0.5, 1.0, 0.05, cur.render_scale, func(v: float) -> void: gs.set_override("render_scale", v))
	rs.name = "RenderScale"
	UiKit.row(main, "Render scale", rs)
	var speed := UiKit.group(content, "Frame rate")
	var caps: PackedStringArray = []
	for c in FPS_CAPS:
		caps.append("Max (display)" if c == 0 else "%d fps" % c)
	var fps := UiKit.options(caps, FPS_CAPS.find(cur.fps_cap), func(i: int) -> void: gs.set_override("fps_cap", FPS_CAPS[i]))
	fps.name = "FpsCap"
	UiKit.row(speed, "Frame rate cap", fps)
	var heat := UiKit.check(bool(Prefs.get_value("access", "heat_guard")), func(on: bool) -> void:
		Prefs.set_value("access", "heat_guard", on))
	heat.name = "HeatGuard"
	UiKit.row(speed, "Heat guard", heat)
	UiKit.note(speed, "When the phone gets hot, lower the frame rate (90, then 60) until it cools down.",
		"HeatGuardHint")
	var show := UiKit.check(bool(Prefs.get_value("access", "show_fps")), func(on: bool) -> void:
		Prefs.set_value("access", "show_fps", on))
	show.name = "ShowFps"
	UiKit.row(speed, "Show FPS counter", show)
	var ps := UiKit.slider(0.25, 1.5, 0.25, cur.particle_scale, func(v: float) -> void: gs.set_override("particle_scale", v))
	ps.name = "Particles"
	var fx := UiKit.group(content, "Effects")
	UiKit.row(fx, "Particles", ps)
	for field: String in ADVANCED:
		var f := field
		var c := UiKit.check(bool(cur.get(f)), func(on: bool) -> void: gs.set_override(f, on))
		c.name = "Adv_" + f
		UiKit.row(fx, ADVANCED[f], c)
	if not overlay:
		var test := UiKit.group(content, "Speed test")
		UiKit.note(test, "Drive for 60 s at this preset, or see what each effect costs on this phone in milliseconds.")
		for g: String in ["riot", "redline"]:
			var pair := UiKit.hbox(test)
			var bench := UiKit.button(pair, "%s benchmark" % g.to_upper(), func() -> void:
				Benchmark.game = g
				UiKit.go(self, BENCHMARK), "Benchmark" if g == "riot" else "BenchmarkRedline")
			var cost := UiKit.button(pair, "%s effect costs" % g.to_upper(), func() -> void:
				EffectCost.game = g
				UiKit.go(self, EFFECT_COST), "EffectCost_" + g)
			for b: Button in [bench, cost]:
				b.custom_minimum_size.x = 340
	_phone_report()

## PHONE-REPORT (post-1.0): copy a short diagnostics text for the developer (clipboard only,
## nothing is sent), and Show it in a read-only box so it can be screenshotted too.
func _phone_report() -> void:
	var card := UiKit.group(content, "Phone report")
	var status := UiKit.note(card, "Device, GPU, frame rate and settings as text — no name, nothing sent.",
		"ReportStatus")
	var box := TextEdit.new()
	box.name = "ReportText"
	box.editable = false
	box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	box.custom_minimum_size = REPORT_BOX_MIN
	box.visible = false
	var copy := UiKit.button(card, "Copy phone report", func() -> void:
		box.text = PhoneReport.copy_to_clipboard()
		status.text = PhoneReport.COPIED_TEXT, "CopyReport", "PrimaryButton")
	copy.custom_minimum_size.x = 420
	var show := UiKit.check(false, func(on: bool) -> void:
		if on:
			box.text = PhoneReport.build(PhoneReport.collect())
		box.visible = on)
	show.name = "ShowReport"
	UiKit.row(card, "Show the report", show)
	card.add_child(box)

func _audio() -> void:
	var card := UiKit.group(content, "Volume")
	for bus: String in BUS_LABELS:
		var b := bus
		var s := UiKit.slider(0.0, 1.0, 0.05, float(Prefs.get_value("audio", b)), func(v: float) -> void:
			Prefs.set_value("audio", b, v))
		s.name = "Vol_" + b
		UiKit.row(card, BUS_LABELS[b], s)

func _controls() -> void:
	var touch := UiKit.group(content, "Touch buttons")
	var edit := UiKit.button(touch, "Edit touch layout", open_layout_editor, "EditLayout", "PrimaryButton")
	edit.custom_minimum_size.x = 360
	var op := UiKit.slider(0.2, 1.0, 0.05, float(Prefs.get_value("touch", "opacity")), func(v: float) -> void:
		Prefs.set_value("touch", "opacity", v))
	op.name = "TouchOpacity"
	UiKit.row(touch, "Button opacity", op)
	var lh := UiKit.check(bool(Prefs.get_value("touch", "left_handed")), func(on: bool) -> void:
		Prefs.set_value("touch", "left_handed", on))
	lh.name = "LeftHanded"
	UiKit.row(touch, "Left-handed (stick on the right)", lh)
	_tilt_controls()
	var drive := UiKit.group(content, "Driving")
	var gas := UiKit.check(bool(Prefs.get_value("access", "auto_throttle")), func(on: bool) -> void:
		Prefs.set_value("access", "auto_throttle", on))
	gas.name = "AutoThrottle"
	UiKit.row(drive, "REDLINE: accelerate automatically", gas)
	var views := UiKit.options(PackedStringArray(["Chase", "Far chase", "Hood"]),
		KartCamera.VIEWS.find(str(Prefs.get_value("access", "camera_view"))), func(i: int) -> void:
			Prefs.set_value("access", "camera_view", KartCamera.VIEWS[i]))
	views.name = "CameraView"
	UiKit.row(drive, "Camera (C / Back in a match)", views)
	var reset := UiKit.button(touch, "Reset touch layout", func() -> void:
		Prefs.reset_section("touch")
		show_tab("Controls"), "ResetLayout")
	reset.custom_minimum_size.x = 360
	var keys := UiKit.group(content, "Keyboard and gamepad")
	for action: String in Controls.ACTIONS:
		UiKit.note(keys, "%s: %s" % [action.replace("_", " ").capitalize(), _keys_for(action)])

## Steering Stick / Tilt (post-1.0): tilt sensitivity and Calibrate (current roll = straight).
func _tilt_controls() -> void:
	var steer := UiKit.group(content, "Steering")
	var t := TiltSteer.TUNING
	var tilt_on := str(Prefs.get_value("access", "steering")) == "tilt"
	var sens := UiKit.slider(t.sensitivity_min, t.sensitivity_max, t.sensitivity_step,
		float(Prefs.get_value("access", "tilt_sensitivity")), func(v: float) -> void:
			Prefs.set_value("access", "tilt_sensitivity", v))
	sens.name = "TiltSensitivity"
	var cal := Button.new()
	cal.name = "TiltCalibrate"
	cal.text = "Calibrate (hold the phone as you play, tap)"
	cal.custom_minimum_size = UiKit.BUTTON_MIN
	cal.pressed.connect(func() -> void:
		Audio.play_ui("ui_confirm")
		Prefs.set_value("access", "tilt_neutral", TiltSteer.new().current_roll_deg()))
	var enable := func(on: bool) -> void:
		sens.editable = on
		cal.disabled = not on
	var thumb := UiKit.options(PackedStringArray(["Arrows", "Fixed stick", "Auto steer"]), RedlineTouch.STYLES.find(str(Prefs.get_value("access", "redline_steer"))),
		func(i: int) -> void: Prefs.set_value("access", "redline_steer", RedlineTouch.STYLES[i]))
	thumb.name = "RedlineSteer"
	thumb.disabled = tilt_on
	var mode := UiKit.options(PackedStringArray(["Stick", "Tilt"]), 1 if tilt_on else 0, func(i: int) -> void:
		Prefs.set_value("access", "steering", "tilt" if i == 1 else "stick")
		enable.call(i == 1)
		thumb.disabled = i == 1)
	mode.name = "Steering"
	UiKit.row(steer, "Steering", mode)
	UiKit.row(steer, "REDLINE left thumb", thumb)
	UiKit.row(steer, "Tilt sensitivity", sens)
	UiKit.row(steer, "Tilt centre", cal)
	UiKit.note(steer, "Tilt: turn the phone like a wheel to steer; the stick only drives and brakes.",
		"TiltHint")
	UiKit.note(steer, "Auto steer: the car follows the road. Left and right pick a lane or a ramp; NITRO and DRIFT are yours.", "AutoHint")
	enable.call(tilt_on)

func _access() -> void:
	var look := UiKit.group(content, "Look")
	var feel := UiKit.group(content, "Feel")
	var pal := UiKit.options(Prefs.PALETTES.display_names, Prefs.PALETTES.names.find(str(Prefs.get_value("access", "palette"))),
		func(i: int) -> void: Prefs.set_value("access", "palette", Prefs.PALETTES.names[i]))
	pal.name = "Palette"
	UiKit.row(look, "Crew colours", pal)
	var scale := UiKit.slider(0.8, 1.4, 0.05, float(Prefs.get_value("access", "ui_scale")), func(v: float) -> void:
		Prefs.set_value("access", "ui_scale", v))
	scale.name = "UiScale"
	UiKit.row(look, "UI scale", scale)
	var shake := UiKit.slider(0.0, 1.0, 0.1, Prefs.shake_scale(), func(v: float) -> void: Prefs.set_value("access", "shake", v))
	shake.name = "Shake"
	UiKit.row(feel, "Screen shake", shake)
	var flash := UiKit.slider(0.0, 1.0, 0.1, Prefs.flash_scale(), func(v: float) -> void: Prefs.set_value("access", "flash", v))
	flash.name = "Flash"
	UiKit.row(feel, "Explosion flashes", flash)
	var hap := UiKit.slider(0.0, 1.0, 0.25, Prefs.haptics_scale(), func(v: float) -> void: Prefs.set_value("access", "haptics", v))
	hap.name = "Haptics"
	UiKit.row(feel, "Vibration", hap)
	var ch := UiKit.check(bool(Prefs.get_value("access", "crosshair")), func(on: bool) -> void:
		Prefs.set_value("access", "crosshair", on))
	ch.name = "Crosshair"
	UiKit.row(look, "Crosshair", ch)
	var cap := UiKit.check(Prefs.captions_on(), func(on: bool) -> void: Prefs.set_value("access", "captions", on))
	cap.name = "Captions"
	UiKit.row(look, "Announcer captions", cap)
	var modes: PackedStringArray = ["Hold", "Toggle"]
	var drift := UiKit.options(modes, 1 if bool(Prefs.get_value("access", "drift_toggle")) else 0, func(i: int) -> void:
		Prefs.set_value("access", "drift_toggle", i == 1))
	drift.name = "DriftMode"
	UiKit.row(feel, "Drift button", drift)
	var rear := UiKit.options(modes, 1 if bool(Prefs.get_value("access", "rear_toggle")) else 0, func(i: int) -> void:
		Prefs.set_value("access", "rear_toggle", i == 1))
	rear.name = "RearMode"
	UiKit.row(feel, "Rear button", rear)
	var rm := UiKit.check(Prefs.reduced_motion(), func(on: bool) -> void: Prefs.set_value("access", "reduced_motion", on))
	rm.name = "ReducedMotion"
	UiKit.row(look, "Reduced motion (menus fade only)", rm)

# ---------------------------------------------------------------- helpers

func open_layout_editor() -> void:
	if overlay:
		var ed: Screen = load(LAYOUT_EDITOR).instantiate()
		ed.overlay = true
		get_parent().add_child.call_deferred(ed)
	else:
		UiKit.go(self, LAYOUT_EDITOR)

static func _keys_for(action: String) -> String:
	var names: PackedStringArray = []
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			names.append(OS.get_keycode_string((ev as InputEventKey).physical_keycode))
		elif ev is InputEventJoypadButton:
			names.append("Pad %d" % (ev as InputEventJoypadButton).button_index)
	return ", ".join(names)

## Updates (0.12.3): this build's version, check now, and the launch check toggle.
func _updates() -> void:
	var card := UiKit.group(content, "Updates")
	UiKit.label(card, "This build: Torque Riot %s" % Updater.local_version(), "ThisVersion")
	var on := UiKit.check(bool(Prefs.get_value("profile", "update_check")), func(v: bool) -> void:
		Prefs.set_value("profile", "update_check", v))
	on.name = "CheckOnLaunch"
	UiKit.row(card, "Check for updates when the game starts", on)
	var status := UiKit.label(card, "New builds come from the game's GitHub releases.", "UpdateStatus", "DimLabel")
	var btn := UiKit.button(card, "Check for updates", func() -> void: pass, "CheckUpdates", "PrimaryButton")
	btn.pressed.connect(func() -> void:
		status.text = "Checking…"
		btn.disabled = true
		var up := Updater.new()
		add_child(up)
		up.checked.connect(func(info: Dictionary) -> void:
			btn.disabled = false
			up.queue_free()
			status.text = Updater.status_text(info)
			if info.has("version"):
				var d: Screen = load(UPDATE_DIALOG).instantiate()
				d.set("info", info)
				add_child(d))
		up.check())
	btn.custom_minimum_size.x = 420

const CREDITS := "res://src/ui/credits.tscn"
const STATS := "res://src/ui/stats_screen.tscn"
const HOW_TO := "res://src/ui/how_to_play.tscn"

## The small print, out of the way of the game (2.0.1): credits, how to play, statistics.
func _about() -> void:
	var card := UiKit.group(content, "Torque Riot")
	UiKit.note(card, "Version %s. An original kart battle and racing game for phones on the same Wi-Fi." % Updater.local_version(), "AboutText")
	UiKit.button(card, "How to play", func() -> void:
		var h: Screen = load(HOW_TO).instantiate()
		h.set("pauses", false)
		add_child(h), "HowTo", "MenuButton2")
	if not overlay:  # not in the middle of a match
		UiKit.button(card, "Statistics and achievements", func() -> void: UiKit.go(self, STATS), "Stats", "MenuButton2")
		UiKit.button(card, "Credits and licences", func() -> void: UiKit.go(self, CREDITS), "Credits", "MenuButton2")
