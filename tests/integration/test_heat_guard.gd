extends TestCase
## HEAT-GUARD: GraphicsSettings applies the thermal guard's cap (Engine.max_fps / DisplayRate) without
## touching the player's saved choice; Settings has a Heat guard switch (default on); the FPS counter
## says when heat is limiting; the HUD feed tells the player once per match. A fake status provider
## stands in for Android's PowerManager, and time is ticked by hand.

const TMP := "user://test_settings_heat.cfg"
const LANE_Z := 34.0
const FACE_WEST := PI * 0.5

var _status: Array[int] = [ThermalGuard.NONE]
var _saved_guard: ThermalGuard
var _saved_rates: PackedFloat32Array

func before_each() -> void:
	DirAccess.remove_absolute(TMP)
	GraphicsSettings.save_path = TMP
	_saved_guard = GraphicsSettings.thermal
	_saved_rates = DisplayRate.supported
	DisplayRate.supported = PackedFloat32Array([60.0, 90.0, 120.0])
	_status[0] = ThermalGuard.NONE
	GraphicsSettings.thermal = ThermalGuard.new(func() -> int: return _status[0])
	GraphicsSettings.set_override("fps_cap", 120)

func after_each() -> void:
	GraphicsSettings.thermal = _saved_guard
	DisplayRate.supported = _saved_rates
	Prefs.set_value("access", "heat_guard", true)
	Prefs.set_value("access", "show_fps", false)
	GraphicsSettings.save_path = GraphicsSettings.SAVE_PATH
	GraphicsSettings.overrides.clear()
	GraphicsSettings.preset_name = "MEDIUM"
	GraphicsSettings.apply()
	DirAccess.remove_absolute(TMP)

func _heat(status: int) -> void:
	_status[0] = status
	GraphicsSettings.thermal_tick(ThermalGuard.RULES.poll_s)

func _saved_cap() -> int:
	var cfg := ConfigFile.new()
	cfg.load(TMP)
	return int((cfg.get_value(GraphicsSettings.SECTION, "overrides", {}) as Dictionary).get("fps_cap", -1))

func test_heat_guard_on_by_default() -> void:
	assert_true(bool(Prefs.DEFAULTS.sections["access"]["heat_guard"]), "on by default")

func test_effective_cap_follows_the_heat_and_the_choice_is_kept() -> void:
	_heat(ThermalGuard.NONE)
	assert_eq(GraphicsSettings.effective_fps_cap(), 120, "cool: the chosen cap")
	assert_eq(GraphicsSettings.heat_limit(), 0, "not limiting")
	_heat(ThermalGuard.MODERATE)
	assert_eq(GraphicsSettings.effective_fps_cap(), 90, "moderate: 90")
	assert_eq(GraphicsSettings.heat_limit(), 90)
	_heat(ThermalGuard.SEVERE)
	assert_eq(GraphicsSettings.effective_fps_cap(), 60, "severe: 60")
	assert_true(GraphicsSettings.adaptive_active(), "severe: adaptive resolution may use its floor")
	assert_eq(GraphicsSettings.current.fps_cap, 120, "the player's choice is untouched")
	assert_eq(_saved_cap(), 120, "the saved choice is untouched")
	assert_eq(int(GraphicsSettings.overrides.get("fps_cap", -1)), 120)

func test_steps_back_up_only_after_the_cool_down() -> void:
	_heat(ThermalGuard.SEVERE)
	assert_eq(GraphicsSettings.effective_fps_cap(), 60)
	_heat(ThermalGuard.NONE)
	var cool := ThermalGuard.RULES.cooldown_s
	GraphicsSettings.thermal_tick(cool * 0.5)
	assert_eq(GraphicsSettings.effective_fps_cap(), 60, "half way through the cool-down: still 60")
	GraphicsSettings.thermal_tick(cool * 0.6)
	assert_eq(GraphicsSettings.effective_fps_cap(), 120, "cooled down: back to the chosen cap")
	assert_eq(GraphicsSettings.heat_limit(), 0)

func test_switch_off_means_no_limiting() -> void:
	_heat(ThermalGuard.CRITICAL)
	assert_eq(GraphicsSettings.effective_fps_cap(), 60)
	Prefs.set_value("access", "heat_guard", false)
	assert_eq(GraphicsSettings.effective_fps_cap(), 120, "guard off: the chosen cap, hot or not")
	assert_eq(GraphicsSettings.heat_limit(), 0)
	_heat(ThermalGuard.EMERGENCY)
	assert_eq(GraphicsSettings.effective_fps_cap(), 120)
	Prefs.set_value("access", "heat_guard", true)
	assert_eq(GraphicsSettings.effective_fps_cap(), 60, "back on: limited again")

func test_settings_switch_and_hint() -> void:
	var s: Node = load("res://src/ui/settings.tscn").instantiate()
	add_child(s)
	await get_tree().process_frame
	var check := s.find_child("HeatGuard", true, false) as CheckButton
	assert_true(check != null, "a Heat guard switch in Settings > Graphics")
	assert_true(s.find_child("HeatGuardHint", true, false) != null, "with a one-line hint")
	if check != null:
		assert_true(check.button_pressed, "on")
		check.button_pressed = false
		assert_false(bool(Prefs.get_value("access", "heat_guard")), "the switch saves the pref")
	s.queue_free()

func test_counter_shows_the_heat_limit() -> void:
	assert_eq(DebugOverlay.counter_text(60, 120, 0), "60 FPS · 120 Hz")
	assert_eq(DebugOverlay.counter_text(60, 120, 60), "60 FPS · 120 Hz · heat: limited to 60")
	var o := DebugOverlay.new()
	add_child(o)
	Prefs.set_value("access", "show_fps", true)
	_heat(ThermalGuard.SEVERE)
	for i in 40:
		await get_tree().process_frame
	var counter := o.find_child("FpsCounter", true, false) as Label
	assert_true(counter.text.contains("heat: limited to 60"), counter.text)
	Prefs.set_value("access", "heat_guard", false)
	for i in 40:
		await get_tree().process_frame
	assert_false(counter.text.contains("heat"), "guard off: no heat note")
	o.queue_free()

func test_hud_notice_once_per_match() -> void:
	var s := CombatHarness.session(self, {})
	s.host_add_kart(1, "Me", Vector3(10, 0, LANE_Z), FACE_WEST)
	var hud := s.create_presentation(false)
	await physics_frames(2)
	assert_eq(hud.kill_feed_lines().size(), 0, "nothing while cool")
	_heat(ThermalGuard.SEVERE)
	await physics_frames(1)
	assert_eq(hud.kill_feed_lines(), PackedStringArray(["Phone is hot — frame rate limited to 60"]))
	_heat(ThermalGuard.NONE)
	GraphicsSettings.thermal_tick(ThermalGuard.RULES.cooldown_s * 2.0)
	_heat(ThermalGuard.MODERATE)
	await physics_frames(1)
	assert_eq(hud.kill_feed_lines().size(), 1, "only the first time per match")
