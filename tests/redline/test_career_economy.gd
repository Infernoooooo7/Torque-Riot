extends TestCase
## The REDLINE economy, played by a simulated average driver: the second car after 4 to 6 races, a
## steady stream of upgrades, an S car as the long-term goal, never stuck.

const RACES := 260
const SEEDS := 12
const UPGRADE_SHARE := 0.35  ## of every prize

func before_each() -> void:
	RedlineCareerHarness.fresh()

func after_each() -> void:
	RedlineCareerHarness.restore()

## Finishing place of an average driver: 3rd in an equal car, better with a faster one, plus luck.
static func _place(rng: RandomNumberGenerator, mine: int, field: int, cars: int) -> int:
	var edge := (float(mine) / field - 1.0) * 22.0
	return clampi(roundi(2.7 - edge + rng.randfn(0.0, 1.1)), 1, cars)

static func _best_car(max_tier: String) -> String:
	var best := ""
	var top := -1
	for id in RedlineProfile.owned:
		var spec := RedlineCars.car(id)
		if not max_tier.is_empty() and RedlineCarSpec.TIERS.find(spec.tier) > RedlineCarSpec.TIERS.find(max_tier):
			continue
		if RedlineProfile.stats(id).rating > top:
			top = RedlineProfile.stats(id).rating
			best = id
	return best

## The car to save for: the second car first, then one tier up at a time.
static func _goal() -> RedlineCarSpec:
	if RedlineProfile.owned.size() == 1:
		return RedlineProfile.next_car()
	var top: int = RedlineProfile.owned.map(func(id: String) -> int: return RedlineCarSpec.TIERS.find(RedlineCars.car(id).tier)).max()
	for c in RedlineCars.cars():
		if not RedlineProfile.owns(str(c.id)) and RedlineCarSpec.TIERS.find(c.tier) > top:
			return c
	return null

## One player: races the next event, spends a third of each prize on upgrades and saves the rest for
## the next car. Returns {"second_car", "first_s", "career_done", "bought_at": [races with an upgrade]}.
func _play(seed_value: int) -> Dictionary:
	RedlineCareerHarness.fresh()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out := {"second_car": -1, "first_s": -1, "bought_at": [], "career_done": -1, "log": []}
	var budget := 0.0
	for n in range(1, RACES + 1):
		var e := RedlineCareer.next_event(RedlineProfile.progress())
		RedlineProfile.select(_best_car(e.max_tier))
		var mine := RedlineProfile.stats(RedlineProfile.selected).rating
		var field := RedlineCareer.field_rating(e, mine)
		var place := _place(rng, mine, field, e.bots + 1)
		var skill := rng.randf() < 0.4  # the event's own goal: met in two races out of five
		var receipt := RedlineProfile.award({"event": e.id, "prize": e.prize, "place": place, "finished": true, "rating": mine,
			"time": 1.0 if skill else 9999.0, "top_speed": 999.0 if skill else 1.0, "clean": skill and e.goal_kind == "clean" or rng.randf() < 0.2,
			"drift_m": e.goal_value if skill and e.goal_kind == "drift" else 60.0, "near_misses": int(e.goal_value) if skill and e.goal_kind == "near_miss" else 2})
		var car := _goal()
		if car != null and RedlineProfile.buy(str(car.id)):
			if out["second_car"] == -1:
				out["second_car"] = n
			if car.tier == "S" and out["first_s"] == -1:
				out["first_s"] = n
			(out["log"] as Array).append("%d:%s" % [n, car.id])
		budget = minf(budget + int(receipt["total"]) * UPGRADE_SHARE, RedlineProfile.credits)
		var bought := false
		if RedlineProfile.owned.size() > 2:  # money goes into the newest class, raced once it is the faster car
			var ids := RedlineProfile.owned.duplicate()
			ids.sort_custom(func(a: String, b: String) -> bool: return RedlineCars.car(a).price > RedlineCars.car(b).price)
			RedlineProfile.select(ids[0])
		while true:
			var s := RedlineProfile.suggest_upgrade()
			if s.is_empty() or int(s["cost"]) > budget:
				break
			RedlineProfile.upgrade(RedlineProfile.selected, s["path"])
			budget -= int(s["cost"])
			bought = true
		if bought:
			(out["bought_at"] as Array).append(n)
		if out["career_done"] == -1 and RedlineCareer.DEF.events.all(func(x: RedlineEvent) -> bool: return RedlineCareer.passed(RedlineProfile.progress(), x)):
			out["career_done"] = n
	return out

static func _median(a: Array) -> int:
	a.sort()
	return a[a.size() / 2]

func test_an_average_player_gets_on_at_a_good_pace() -> void:
	var second: Array = []
	var first_s: Array = []
	var gaps: Array = []
	var done: Array = []
	for i in SEEDS:
		var r := _play(100 + i)
		second.append(r["second_car"])
		first_s.append(r["first_s"] if r["first_s"] > 0 else 999)
		done.append(r["career_done"] if r["career_done"] > 0 else 999)
		var at: Array = r["bought_at"]
		var last := 0
		var worst := 0
		for n: int in at:
			if n > 60:
				break
			worst = maxi(worst, n - last)
			last = n
		gaps.append(worst)
		if i == 0:
			print("ECONOMY player 0: ", ", ".join(r["log"]), " upgrades after races ", at.slice(0, 25))
	print("ECONOMY second car ", second, " first S ", first_s, " career done ", done, " longest wait for an upgrade ", gaps)
	assert_true(_median(second) >= 4 and _median(second) <= 6, "second car after 4 to 6 races (median %d)" % _median(second))
	assert_true(_median(first_s) >= 45 and _median(first_s) <= 110, "an S car is a long-term goal (median %d races)" % _median(first_s))
	assert_true(_median(gaps) <= 5, "never long without an upgrade (median longest wait %d races)" % _median(gaps))
	assert_lt(float(_median(done)), float(RACES), "the whole career can be finished")

func test_quick_races_pay_like_the_career_and_cannot_be_farmed() -> void:
	var easy := RedlineRewards.quick_prize(800, 2, "easy")
	var hard := RedlineRewards.quick_prize(800, 2, "hard")
	assert_gt(hard, easy, "hard rivals pay more")
	assert_gt(RedlineRewards.quick_prize(1600, 2, "normal"), RedlineRewards.quick_prize(800, 2, "normal") * 4, "faster fields pay more")
	assert_eq(RedlineRewards.quick_prize(800, 9, "normal"), RedlineRewards.quick_prize(800, 4, "normal"), "long races are capped")
	for c in 5:
		var e := RedlineCareer.events(c)[2]
		var q := RedlineRewards.quick_prize(e.rating, e.laps, "normal")
		assert_true(q < e.prize and q > e.prize * 0.25, "chapter %d: quick %d, career %d" % [c + 1, q, e.prize])
