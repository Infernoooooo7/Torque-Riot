class_name RedlineField
## Rivals' cars for a race: pure functions of a rating and a seed (same field on every device).

const LEVEL_STEPS_MAX := 40  ## 8 paths x 5 levels
const STOCK_SLACK := 0.03  ## a stock car this much above the wanted rating still fits

static func rating_of(look: Dictionary) -> int:
	var l := RedlineCars.sanitize_look(look)
	return RedlineUpgrades.stats(RedlineCars.car(l["car"]), l["levels"]).rating

static func shifted(rating: int, difficulty: String) -> int:
	var d := RedlineCareer.DEF
	var i := d.difficulty_ids.find(difficulty)
	return roundi(rating * (1.0 + (d.difficulty_shift[i] if i >= 0 else 0.0)))

## `count` looks round `rating`: evenly spread with a little jitter, different cars where possible,
## upgrades chosen until each car reaches its share. `max_tier` "" = any car.
static func build(rating: int, count: int, seed_value: int, max_tier: String = "") -> Array[Dictionary]:
	var d := RedlineCareer.DEF
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, rating, count, max_tier])
	var used := {}
	var paints := d.paints.duplicate()
	var out: Array[Dictionary] = []
	for i in count:
		var at := 0.0 if count == 1 else lerpf(-1.0, 1.0, float(i) / float(count - 1))
		var want := rating * (1.0 + d.spread * at + rng.randf_range(-d.jitter, d.jitter))
		var spec := _pick_car(want, max_tier, used, rng)
		used[spec.id] = int(used.get(spec.id, 0)) + 1
		var paint := spec.default_paint
		if not paints.is_empty():
			paint = paints.pop_at(rng.randi_range(0, paints.size() - 1))
		var look := {"car": str(spec.id), "paint": paint.to_html(false), "levels": _levels(spec, want, rng)}
		look.merge(RedlineLivery.rival(hash([seed_value, i, "livery"]), paint))
		out.append(look)
	for i in range(out.size() - 1, 0, -1):  # shuffled, so the grid is not in order of strength
		var j := rng.randi_range(0, i)
		var tmp := out[i]
		out[i] = out[j]
		out[j] = tmp
	return out

static func _pick_car(want: float, max_tier: String, used: Dictionary, rng: RandomNumberGenerator) -> RedlineCarSpec:
	var best: RedlineCarSpec = null
	var best_score := INF
	var top := RedlineCarSpec.TIERS.find(max_tier) if not max_tier.is_empty() else RedlineCarSpec.TIERS.size()
	for c in RedlineCars.cars():
		if RedlineCarSpec.TIERS.find(c.tier) > top:
			continue
		var lo := RedlineUpgrades.stats(c, {}).rating * (1.0 - STOCK_SLACK)
		var hi := float(RedlineUpgrades.stats(c, RedlineUpgrades.maxed()).rating)
		var off := maxf(0.0, maxf(lo - want, want - hi)) / want  # 0 = this car can reach the rating
		var score := off * 1000.0 + int(used.get(c.id, 0)) + rng.randf() * 0.5
		if score < best_score:
			best_score = score
			best = c
	return best

static func _levels(spec: RedlineCarSpec, want: float, rng: RandomNumberGenerator) -> Dictionary:
	var lv := RedlineUpgrades.sanitize({})
	var now := RedlineUpgrades.stats(spec, lv).rating
	for n in LEVEL_STEPS_MAX:
		var open: Array = lv.keys().filter(func(k: String) -> bool: return int(lv[k]) < RedlineUpgrades.RULES.max_level)
		if open.is_empty():
			break
		var path: String = open[rng.randi_range(0, open.size() - 1)]
		var next := lv.duplicate()
		next[path] = int(lv[path]) + 1
		var r := RedlineUpgrades.stats(spec, next).rating
		if absf(r - want) >= absf(now - want):
			break  # any further step moves away from the wanted rating
		lv = next
		now = r
	return lv

# ------------------------------------------------------------------ LAN

## "Equal cars": the same car at the same level for everybody; only the paint stays personal.
static func equal_look(look: Dictionary) -> Dictionary:
	var d := RedlineCareer.DEF
	var levels := {}
	for id in RedlineUpgrades.RULES.ids:
		levels[id] = d.equal_level
	var out := RedlineCars.sanitize_look(look)
	out["car"] = d.equal_car
	out["levels"] = levels
	return out

## A player's (sanitized) look as the host spawns it.
static func race_look(settings: Dictionary, look: Dictionary) -> Dictionary:
	if bool(settings.get("redline_equal", false)):
		look[RedlineCars.LOOK_KEY] = equal_look(look.get(RedlineCars.LOOK_KEY, {}))
	return look

## Host, before the grid is built: rivals matched to the players' cars when the hub gave no field,
## and Equal cars. `looks` = the human players' REDLINE looks. Returns the rivals' looks.
static func for_host(settings: Dictionary, looks: Array) -> Array:
	var field: Array = settings.get("redline_field", [])
	if field.is_empty():
		var sum := 0
		for l: Dictionary in looks:
			sum += rating_of(l)
		var avg := roundi(float(sum) / looks.size()) if not looks.is_empty() else RedlineUpgrades.stats(RedlineCars.cars()[0], {}).rating
		field = build(shifted(avg, str(settings.get("bot_difficulty", "normal"))), int(settings.get("bots", 0)), int(settings.get("seed", 0)))
	if bool(settings.get("redline_equal", false)):
		field = field.map(func(l: Dictionary) -> Dictionary: return equal_look(l))
	return field
