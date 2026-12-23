extends TestCase
## The 3D paths of REDLINE must leave every kart circuit exactly as it was: fingerprints of the
## centrelines (positions, directions, radii, `closest`) taken from TrackPath before 2.0.

const BEFORE := {"canopy_run": 7444549692, "crater_rim": 8147079884, "dock_hairpins": 1274119165, "dune_sprint": 6055464513, "dune_sprint_reverse": 5829778912, "ember_speedway": 2269325465, "frost_run": 633494987, "glacier_sweep": 4407225795, "jungle_switchback": 6962151062, "neon_hook": 3974808297, "orbit_ring": 6696190519, "petal_esses": 3144623109, "reef_run": 819989991, "riot_ring": 4036932722, "riot_ring_reverse": 8447509221, "scrap_alley": 4198116675}
## Made after 2.0 (Redline Cup): an older layout driven the other way round.
const NEW := {"bay_hook": "neon_hook", "coast_road": "petal_esses", "ice_descent": "glacier_sweep", "skyline_rim": "crater_rim"}

static func fingerprint(p: RefCounted, d: TrackDef) -> int:
	var parts: Array = [p.length, p.positions, p.dirs, p.dists]
	for i in range(0, p.positions.size(), 7):
		var q: Vector3 = p.positions[i] + p.right_at(i) * 3.0 + Vector3.UP * 2.0
		parts.append_array([p.radius_at(i), p.closest(q), p.closest(q, posmod(i - 3, p.positions.size())), p.lateral(q, i), p.pos_at(i * 1.7), p.heading_at(i * 1.7)])
	return hash(parts) + hash(d.id)

func test_kart_circuits_are_untouched() -> void:
	var seen := 0
	for f: String in ResourceLoader.list_directory("res://data/tracks"):
		if not f.ends_with(".tres"):
			continue
		var d := load("res://data/tracks/" + f) as TrackDef
		var p := TrackPath.new(d)
		assert_false(p.is_3d, "%s stays flat" % d.id)
		if NEW.has(str(d.id)):
			var from := TrackPath.new(load("res://data/tracks/%s.tres" % NEW[str(d.id)]) as TrackDef)
			assert_near(p.length, from.length, 1.0, "%s: %s, reversed" % [d.id, NEW[str(d.id)]])
			assert_lt(p.dir_at(0.0).dot(from.dir_at(0.0)), -0.9, "%s: the other way round" % d.id)
		else:
			assert_eq(fingerprint(p, d), BEFORE.get(str(d.id), 0), "%s: the same centreline as before" % d.id)
		assert_eq(p.up_at(5), Vector3.UP, "level")
		assert_eq(p.width_at(5), d.road_width, "even width")
		seen += 1
	assert_eq(seen, BEFORE.size() + NEW.size(), "every kart circuit checked")
