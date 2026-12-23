class_name RedlineRewards
## Pure reward maths: a finished race -> credits, line by line. No saves, no scenes.

const ECONOMY: RedlineEconomy = preload("res://data/redline/economy.tres")
const ROUND_TO := 10

static func round_credits(v: float) -> int:
	return roundi(v / ROUND_TO) * ROUND_TO

## Prize for winning a Quick Race (or a LAN race).
static func quick_prize(field_rating: float, laps: int, difficulty: String) -> int:
	var e := ECONOMY
	var length := clampf(float(laps) / e.quick_laps, e.quick_laps_min, e.quick_laps_max)
	return round_credits(e.quick_prize * pow(maxf(1.0, field_rating) / e.quick_rating, e.quick_power) * length * e.difficulty(difficulty))

## [[label, credits], ...] for `result` in a race whose winner earns `prize`. `new_stars` = stars won
## for the first time, `first_win` = this event was never won before.
static func lines(result: Dictionary, prize: int, new_stars: int = 0, first_win: bool = false) -> Array:
	var e := ECONOMY
	var out: Array = []
	var place := maxi(1, int(result.get("place", e.place_share.size())))
	var finished := bool(result.get("finished", true))
	var share := e.place_share[mini(place, e.place_share.size()) - 1] if finished else e.dnf_share
	_add(out, str(result.get("place_label", ordinal(place) + " place")) if finished else "Not finished", prize * share)
	if finished and first_win and place == 1:
		_add(out, "First win", prize * e.first_win_share)
	if new_stars > 0:
		_add(out, "%d new star%s" % [new_stars, "" if new_stars == 1 else "s"], prize * e.star_share * new_stars)
	if finished and bool(result.get("clean", false)):
		_add(out, "Clean race", prize * e.clean_share)
	var drift := maxf(0.0, float(result.get("drift_m", 0.0)))
	_add(out, "Drift %d m" % roundi(drift), prize * minf(e.drift_share_max, drift / 100.0 * e.drift_share_per_100m))
	var near := maxi(0, int(result.get("near_misses", 0)))
	_add(out, "%d near miss%s" % [near, "" if near == 1 else "es"], prize * minf(e.near_miss_share_max, near * e.near_miss_share))
	return out

static func total(p_lines: Array) -> int:
	var t := 0
	for l: Array in p_lines:
		t += int(l[1])
	return t

static func ordinal(n: int) -> String:
	return ["1st", "2nd", "3rd"][n - 1] if n >= 1 and n <= 3 else "%dth" % n

static func _add(out: Array, label: String, amount: float) -> void:
	var a := round_credits(amount)
	if a > 0:
		out.append([label, a])

## 12500 -> "12,500".
static func money(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(-3)
	return ("-" if n < 0 else "") + s + out
