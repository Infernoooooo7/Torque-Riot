class_name RedlineLivery
## Liveries: a pattern in a second colour, and a finish. Part of a car's look ({"livery", "second",
## "finish"}), so it is saved per car, sent over Wi-Fi and worn by rivals like the paint is. Rules only: RedlineMaterials.dress
## puts them on (this class must not know the materials, Prefs loads it).

const RULES: RedlineLiveryRules = preload("res://data/redline/liveries.tres")

## The three keys made safe, whatever came in.
static func clean(v: Variant) -> Dictionary:
	var d: Dictionary = v if v is Dictionary else {}
	var livery := str(d.get("livery", ""))
	var second := str(d.get("second", ""))
	var finish := str(d.get("finish", ""))
	return {"livery": livery if RULES.patterns.has(livery) else RULES.patterns[0],
		"second": Color.html(second).to_html(false) if Color.html_is_valid(second) else RULES.second.to_html(false),
		"finish": finish if RULES.finishes.has(finish) else RULES.finishes[0]}

static func shader_index(livery: String) -> int:
	return RULES.pattern_shader[maxi(0, RULES.patterns.find(livery))]

## What a rival made of their car: from `seed_value`, in a second colour that stands out on `paint`.
static func rival(seed_value: int, paint: Color) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var plain := rng.randf() < RULES.rival_plain
	var pattern := rng.randi_range(1, RULES.patterns.size() - 1)
	var second := RULES.second_on_light if paint.get_luminance() > RULES.light_from else RULES.second
	return {"livery": RULES.patterns[0 if plain else pattern], "second": second.to_html(false),
		"finish": RULES.finishes[rng.randi_range(0, RULES.finishes.size() - 1)]}
