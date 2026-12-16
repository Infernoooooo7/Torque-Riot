extends TestCase
## HEAT-GUARD: the thermal-aware frame cap. A pure rule maps (chosen cap, panel rates, Android thermal
## status) to the cap actually used, and a hysteresis step keeps it from flapping: it drops at once
## when the phone gets hotter and only climbs back after a cool-down. Time is ticked, never wall clock.

const PANEL := [60.0, 90.0, 120.0, 165.0]

var rules: ThermalRules = ThermalGuard.RULES

func _rates(a: Array = PANEL) -> PackedFloat32Array:
	return PackedFloat32Array(a)

func _cap(chosen: int, status: int, rates: PackedFloat32Array = _rates()) -> int:
	return ThermalGuard.effective_cap(chosen, rates, status, rules)

func test_rules_live_in_data() -> void:
	assert_true(rules != null, "data/thermal_rules.tres loads")
	assert_eq(rules.moderate_status, ThermalGuard.MODERATE)
	assert_eq(rules.severe_status, ThermalGuard.SEVERE)
	assert_eq(rules.moderate_cap, 90)
	assert_eq(rules.floor_cap, 60)
	assert_eq(rules.severe_cap, 60)
	assert_gt(rules.cooldown_s, 0.0)
	assert_gt(rules.poll_s, 0.0)
	assert_lt(rules.poll_s, rules.cooldown_s, "several readings per cool-down")

func test_rule_table() -> void:
	# NONE / LIGHT: the player's cap, whatever it is.
	for s in [ThermalGuard.NONE, ThermalGuard.LIGHT]:
		assert_eq(_cap(120, s), 120, "status %d keeps 120" % s)
		assert_eq(_cap(0, s), 0, "status %d keeps Max" % s)
		assert_eq(_cap(30, s), 30, "status %d keeps 30" % s)
	# MODERATE: at most 90 (or the nearest supported rate <= 90, never below 60).
	assert_eq(_cap(120, ThermalGuard.MODERATE), 90)
	assert_eq(_cap(165, ThermalGuard.MODERATE), 90)
	assert_eq(_cap(0, ThermalGuard.MODERATE), 90, "Max (display) is limited too")
	assert_eq(_cap(60, ThermalGuard.MODERATE), 60, "a lower choice is kept")
	assert_eq(_cap(30, ThermalGuard.MODERATE), 30)
	assert_eq(_cap(90, ThermalGuard.MODERATE), 90)
	assert_eq(_cap(120, ThermalGuard.MODERATE, _rates([60.0, 120.0])), 60, "no 90 Hz mode: 60")
	assert_eq(_cap(144, ThermalGuard.MODERATE, _rates([60.0, 72.0, 144.0])), 72, "nearest mode <= 90")
	assert_eq(_cap(120, ThermalGuard.MODERATE, _rates([48.0, 120.0])), 60, "never below 60")
	assert_eq(_cap(120, ThermalGuard.MODERATE, PackedFloat32Array()), 90, "unknown panel: 90")
	# SEVERE and worse: 60.
	for s in [ThermalGuard.SEVERE, ThermalGuard.CRITICAL, ThermalGuard.EMERGENCY, ThermalGuard.SHUTDOWN]:
		assert_eq(_cap(120, s), 60, "status %d -> 60" % s)
		assert_eq(_cap(0, s), 60, "status %d Max -> 60" % s)
		assert_eq(_cap(30, s), 30, "status %d keeps 30" % s)
	# Unavailable: nothing changes.
	assert_eq(_cap(120, ThermalGuard.UNAVAILABLE), 120)
	assert_eq(_cap(0, ThermalGuard.UNAVAILABLE), 0)

func test_severe_allows_the_adaptive_floor() -> void:
	assert_false(ThermalGuard.is_severe(ThermalGuard.MODERATE, rules))
	assert_true(ThermalGuard.is_severe(ThermalGuard.SEVERE, rules))
	assert_true(ThermalGuard.is_severe(ThermalGuard.SHUTDOWN, rules))
	assert_false(ThermalGuard.is_severe(ThermalGuard.UNAVAILABLE, rules))

func test_polls_every_few_seconds_not_per_frame() -> void:
	var calls := [0]
	var g := ThermalGuard.new(func() -> int:
		calls[0] += 1
		return ThermalGuard.NONE)
	for i in 60:
		g.tick(1.0 / 60.0)
	assert_lt(float(calls[0]), 2.5, "at most a couple of reads in a second (%d)" % calls[0])
	calls[0] = 0
	for i in 600:
		g.tick(1.0 / 60.0)
	assert_eq(calls[0], int(10.0 / rules.poll_s), "one read per poll period")

func test_hysteresis_drops_at_once_and_climbs_after_cool_down() -> void:
	var st := [ThermalGuard.NONE]
	var g := ThermalGuard.new(func() -> int: return st[0])
	g.tick(rules.poll_s)
	assert_eq(g.applied, ThermalGuard.NONE)
	st[0] = ThermalGuard.SEVERE
	g.tick(rules.poll_s)
	assert_eq(g.applied, ThermalGuard.SEVERE, "hotter: applied at the next reading")
	st[0] = ThermalGuard.NONE
	var t := 0.0
	while t < rules.cooldown_s - rules.poll_s:
		g.tick(rules.poll_s)
		t += rules.poll_s
		assert_eq(g.applied, ThermalGuard.SEVERE, "still limited %.0f s into the cool-down" % t)
	# Flapping back up resets the cool-down.
	st[0] = ThermalGuard.SEVERE
	g.tick(rules.poll_s)
	st[0] = ThermalGuard.MODERATE
	t = 0.0
	while t < rules.cooldown_s - rules.poll_s:
		g.tick(rules.poll_s)
		t += rules.poll_s
		assert_eq(g.applied, ThermalGuard.SEVERE, "cool-down restarted after the flap")
	g.tick(rules.poll_s * 2.0)
	assert_eq(g.applied, ThermalGuard.MODERATE, "a full cool-down at a lower level: step back up")
	st[0] = ThermalGuard.NONE
	g.tick(rules.poll_s)  # the first cooler reading starts the cool-down clock
	g.tick(rules.cooldown_s * 0.6)
	assert_eq(g.applied, ThermalGuard.MODERATE, "cool-down counts from the first cooler reading")
	g.tick(rules.cooldown_s * 0.6)
	assert_eq(g.applied, ThermalGuard.NONE)

func test_unavailable_does_nothing() -> void:
	var g := ThermalGuard.new(func() -> int: return ThermalGuard.UNAVAILABLE)
	var changed := [0]
	g.changed.connect(func(_s: int) -> void: changed[0] += 1)
	for i in 10:
		g.tick(rules.poll_s)
	assert_eq(g.applied, ThermalGuard.UNAVAILABLE)
	assert_eq(changed[0], 0, "no change ever signalled")

func test_headless_and_desktop_read_unavailable() -> void:
	assert_ne(OS.get_name(), "Android", "tests run on the desktop")
	assert_eq(ThermalGuard.android_status(), ThermalGuard.UNAVAILABLE, "no Android runtime: -1")
	var g := ThermalGuard.new()
	g.tick(rules.poll_s * 3.0)
	assert_eq(g.applied, ThermalGuard.UNAVAILABLE, "the default provider does nothing here")
