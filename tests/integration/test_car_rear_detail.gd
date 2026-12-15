extends TestCase
## 1.0.10: the parts of a car you stare at all race from the chase camera: louvred engine covers on the
## supercars' rear decks, vertical diffuser fins under the rear bumper, exhaust tips with a dark bore.
## Carbon / trim surfaces only (no extra draws), the 12k triangle budget still holds (test_cars).

const SUPERCARS := ["nordvind", "monarque", "fulmine", "vento_arte", "albion"]
const MIN_DECK := 100  ## carbon vertices on the rear deck (the louvres; there were 0-24)
const MIN_FINS := 80  ## carbon vertices low behind the rear axle (the diffuser fins; there were 0-12)

func _count(root: Node, surface: String, test: Callable) -> int:
	var n := 0
	var body := root.find_child("Body", true, false) as MeshInstance3D
	for s in body.mesh.get_surface_count():
		if KartVisual.surface_kind(body.mesh.surface_get_name(s)) != surface:
			continue
		for p: Vector3 in body.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			if test.call(p):
				n += 1
	return n

func test_supercars_have_louvres_and_diffuser_fins() -> void:
	var cars := Prefs.GARAGE.CARS
	for i in cars.count():
		if not SUPERCARS.has(cars.ids[i]):
			continue
		var root: Node = (load(cars.models[i]) as PackedScene).instantiate()
		var deck := _count(root, "carbon", func(p: Vector3) -> bool: return p.z > 0.6 and p.z < 1.0 and p.y > 0.47 and absf(p.x) < 0.35)
		var fins := _count(root, "carbon", func(p: Vector3) -> bool: return p.z > 1.0 and p.y < 0.32 and absf(p.x) < 0.45)
		assert_gt(float(deck), float(MIN_DECK), "%s: louvred engine cover (%d)" % [cars.ids[i], deck])
		assert_gt(float(fins), float(MIN_FINS), "%s: diffuser fins (%d)" % [cars.ids[i], fins])
		root.free()
