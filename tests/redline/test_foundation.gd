extends TestCase
## REDLINE (2.0) foundation: the mode runs in a MatchSession beside kart battle, with its own cars.

func _session(extra: Dictionary = {}, look: Dictionary = {}) -> MatchSession:
	var s := MatchSession.new()
	add_child(s)
	var settings := {"mode": Redline.MODE, "track": "proving_ground", "bots": 2, "seed": 7, "map": "harbor", "race_laps": 1}
	settings.merge(extra, true)
	s.setup(true, settings, {1: {"name": "Tester", "look": look}})
	return s

func test_roster_is_complete() -> void:
	assert_gt(RedlineCars.cars().size(), 19, "eight cars to start with and twelve hypercars and supercars from 2.0.3")
	var orders := {}
	for c in RedlineCars.cars():
		assert_false(orders.has(c.order), "%s: its own LAN index" % c.id)
		orders[c.order] = true
		assert_true(RedlineCarSpec.TIERS.has(c.tier), "%s: a real tier" % c.id)
		assert_true(ResourceLoader.exists("res://data/engines/%s.tres" % c.engine_voice), "%s: has an engine voice" % c.id)
	assert_eq(RedlineCars.cars()[0].price, 0, "the first car is free")

## 2.0.3: the garage row and "money buys speed" both rely on this.
func test_the_showroom_goes_up_in_class_and_price() -> void:
	var row := RedlineCars.showroom()
	assert_eq(row.size(), RedlineCars.cars().size(), "every car is in the row")
	for i in range(1, row.size()):
		assert_true(RedlineCarSpec.TIERS.find(row[i].tier) >= RedlineCarSpec.TIERS.find(row[i - 1].tier), "%s: classes in order" % row[i].id)
		assert_gt(row[i].price, row[i - 1].price, "%s: dearer than the one before" % row[i].id)
	assert_eq(str(row[-1].id), "tyrfing_vmax", "the fastest car is the last to win")
	var tops := RedlineCars.cars().map(func(c: RedlineCarSpec) -> float: return c.top_speed_kmh)
	assert_eq(float(tops.max()), RedlineCars.car("tyrfing_vmax").top_speed_kmh, "nothing has a higher top speed")

func test_every_upgrade_helps_and_costs_more_each_level() -> void:
	for c in RedlineCars.cars():
		var stock := RedlineUpgrades.stats(c, {})
		for id in RedlineUpgrades.RULES.ids:
			assert_gt(RedlineUpgrades.stats(c, {id: 5}).rating, stock.rating, "%s: %s raises the rating" % [c.id, id])
			for lv in range(1, 5):
				assert_gt(RedlineUpgrades.cost(c, id, lv), RedlineUpgrades.cost(c, id, lv - 1), "%s %s: level %d costs more" % [c.id, id, lv + 1])
			assert_eq(RedlineUpgrades.cost(c, id, 5), 0, "nothing to buy past the top")

func test_untrusted_looks_are_made_safe() -> void:
	var l := RedlineCars.sanitize_look({"car": "../../evil", "paint": "nope", "levels": {"engine": 99, "hack": 5, "tyres": "x"}})
	assert_eq(l["car"], str(RedlineCars.cars()[0].id), "unknown car: the first one")
	assert_eq(l["levels"]["engine"], 5, "levels clamped")
	assert_false((l["levels"] as Dictionary).has("hack"), "unknown paths dropped")
	assert_eq(l["levels"]["tyres"], 0, "junk is level 0")

func test_a_race_starts_with_full_size_cars() -> void:
	var s := _session({}, {RedlineCars.LOOK_KEY: {"car": "falcata_v10", "levels": {"engine": 5}}})
	assert_true(s.mode is RedlineMode, "REDLINE rules")
	assert_true(s.arena is RedlineTrack, "on a REDLINE track")
	assert_eq(s.karts.size(), 3, "player and two rivals")
	var mine := s.karts[0] as RedlineCar
	assert_eq(str(mine.spec.id), "falcata_v10", "in the car I picked")
	assert_gt(mine.stats.top_speed, mine.spec.top_speed_kmh / 3.6, "with my upgrades")
	s.queue_free()

func test_kart_battle_is_untouched() -> void:
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, {"mode": "race", "track": "riot_ring", "bots": 1, "seed": 7}, {1: {"name": "Tester"}})
	assert_false(s.karts[0] is RedlineCar, "karts, not REDLINE cars")
	s.queue_free()
