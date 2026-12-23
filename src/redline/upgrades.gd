class_name RedlineUpgrades
## Pure upgrade maths for REDLINE: levels -> RedlineStats, costs. Levels are {path id: 0..max_level}.

const RULES: RedlineUpgradeRules = preload("res://data/redline/upgrades.tres")
const KMH := 3.6

## Levels clamped to what exists (LAN input and save files are untrusted).
static func sanitize(levels: Variant) -> Dictionary:
	var d: Dictionary = levels if levels is Dictionary else {}
	var out := {}
	for id in RULES.ids:
		var v: Variant = d.get(id, 0)
		out[id] = clampi(int(v), 0, RULES.max_level) if (v is int or v is float) else 0
	return out

static func maxed() -> Dictionary:
	var out := {}
	for id in RULES.ids:
		out[id] = RULES.max_level
	return out

static func _gain(levels: Dictionary, per_path: Array[float]) -> float:
	var g := 0.0
	for i in RULES.ids.size():
		g += per_path[i] * float(int(levels.get(RULES.ids[i], 0))) / float(RULES.max_level)
	return g

static func stats(spec: RedlineCarSpec, levels: Dictionary) -> RedlineStats:
	var lv := sanitize(levels)
	var s := RedlineStats.new()
	s.top_speed = spec.top_speed_kmh / KMH * (1.0 + _gain(lv, RULES.top_speed))
	s.accel_0_100 = spec.accel_0_100 * (1.0 - _gain(lv, RULES.accel))
	s.grip = spec.grip * RULES.cornering * (1.0 + _gain(lv, RULES.grip))
	s.brake_g = spec.brake_g * (1.0 + _gain(lv, RULES.brake))
	s.nitro_capacity = spec.nitro_capacity * (1.0 + _gain(lv, RULES.nitro_capacity))
	s.nitro_speed = spec.nitro_kmh / KMH * (1.0 + _gain(lv, RULES.nitro_speed))
	s.mass = spec.mass * (1.0 - _gain(lv, RULES.mass))
	s.drift = spec.drift
	s.gears = spec.gears
	s.rating = roundi(s.top_speed * KMH * RULES.rating_top_speed + 100.0 / s.accel_0_100 * RULES.rating_accel
		+ s.grip * RULES.rating_grip + s.brake_g * RULES.rating_brake + s.nitro_capacity * s.nitro_speed * KMH * RULES.rating_nitro)
	return s

## Credits to go from `level` to `level + 1` on `path` (0 = already at the top).
static func cost(spec: RedlineCarSpec, path: String, level: int) -> int:
	var i := RULES.ids.find(path)
	if i < 0 or level >= RULES.max_level:
		return 0
	var tier := RULES.tier_cost[maxi(0, RedlineCarSpec.TIERS.find(spec.tier))]
	return roundi(RULES.base_cost[i] * pow(RULES.level_cost_growth, level) * tier / 10.0) * 10
