extends TestCase
## 0.8 car roster (owner request): six road cars in the style of famous car classes + the meme
## "Let's Go Convertible" + the original scrap kart. Looks only: same hitbox and handling for all.
## The meme car shouts "Let's go!" (original synth, swappable for the player's own file) on every
## smash and respawn. LAN: run_lan_test.sh basic checks clientA's car reaches the others.

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5
const TMP := "user://test_cars.cfg"
var _old_path: String

func before_each() -> void:
	_old_path = Prefs.save_path
	Prefs.save_path = TMP
	DirAccess.remove_absolute(TMP)
	Prefs.load_prefs()
	Prefs.apply_all()

func after_each() -> void:
	Audio.set_custom_lets_go("")
	DirAccess.remove_absolute(TMP)
	Prefs.save_path = _old_path
	Prefs.load_prefs()
	Prefs.apply_all()

func test_roster_and_models() -> void:
	var cars := Prefs.GARAGE.CARS
	assert_eq(cars.built_for_riot().size(), 9, "scrap kart + 6 road cars + meme car + the Bulldog (1.0.27)")
	var lets_go := 0
	for i in cars.built_for_riot():  # REDLINE's cars (2.1): test_redline_cars_in_riot.gd
		var scene: PackedScene = load(cars.models[i])
		assert_true(scene != null, cars.ids[i] + " model loads")
		var root := scene.instantiate()
		for n in ["WheelFL", "WheelFR", "WheelRL", "WheelRR", "HullPlateL", "HullPlateR"]:
			assert_true(root.find_child(n, true, false) != null, "%s has %s" % [cars.ids[i], n])
		var painted := false
		for mi in root.find_children("*", "MeshInstance3D", true, false):
			for s in (mi as MeshInstance3D).mesh.get_surface_count():
				painted = painted or (mi as MeshInstance3D).mesh.surface_get_name(s) == "paint"
		assert_true(painted, cars.ids[i] + " has a paintable surface")
		root.free()
		if cars.lets_go[i]:
			lets_go += 1
	assert_eq(lets_go, 1, "one meme car")
	for n in cars.names:
		for brand in ["Koenigsegg", "Bugatti", "Lamborghini", "Pagani", "McLaren", "Ferrari", "DaBaby",
				"Ford", "Mustang", "Shelby", "Dodge", "Charger", "Challenger", "Chevrolet", "Camaro", "Hemi", "Pontiac"]:
			assert_false(n.contains(brand), "no real brand or person in car names: " + n)

## Until 2.14 every car was built as a scrap kart first and thrown away again: 40 % of its loading time.
func test_a_car_is_built_once_as_what_it_is() -> void:
	var s := CombatHarness.session(self)
	var bodies: Array[Node] = []
	var seen := func(n: Node) -> void:
		if n.name == &"Body" and n.get_parent() is KartVisual:
			bodies.append(n)
	get_tree().node_added.connect(seen)
	s._spawn_local(7, MatchSession.BOT_OWNER, "Rival", Vector3(20, 0, LANE_Z), FACE_WEST, false, {"paint": 1, "decal": 0, "horn": 0, "car": 2, "finish": 1})
	var v: KartVisual = (s.karts[7] as Kart).visual
	get_tree().node_added.disconnect(seen)
	assert_eq(v.car_index, 2)
	assert_eq(bodies.size(), 1, "one body")

## A half-finished paint on a body makes the phone compile a shader nobody ever sees.
func test_paint_is_finished_before_a_body_wears_it() -> void:
	for car in [0, 2]:
		for finish in Prefs.GARAGE.finish_names.size():
			var v := KartVisual.new()
			add_child(v)
			v.look = {"paint": 1, "decal": 0, "horn": 0, "car": car, "finish": finish}
			v.setup_preview()
			var worn := ShaderLook.key(ShaderLook.of(v._body_mat))
			v.apply_look(v.look, 0)
			assert_eq(ShaderLook.key(ShaderLook.of(v._body_mat)), worn, "%s, %s" % [Prefs.GARAGE.CARS.ids[car], Prefs.GARAGE.finish_names[finish]])
			v.queue_free()

func test_every_car_drives_exactly_the_same() -> void:
	var finals: Array = []
	for car in [0, 2, 4, 7]:
		var s := CombatHarness.session(self)
		var k := CombatHarness.kart(s, Vector3(20, 0, LANE_Z), FACE_WEST, "K")
		s.looks[k] = {"paint": 0, "decal": 0, "horn": 0, "car": car}
		(s.karts[k] as Kart).visual.apply_look(s.looks[k], k)
		var kart: Kart = s.karts[k]
		assert_eq(kart.visual.car_index, car, "body swapped")
		var f := InputFrame.make(1.0)
		f.steer = 0.4
		await CombatHarness.frames(self, s, k, f, 90)
		finals.append(kart.get_kart_position())
		s.queue_free()
		await get_tree().process_frame
	for p: Vector3 in finals:
		assert_lt(p.distance_to(finals[0]), 0.01, "same inputs, same path for every car (%s vs %s)" % [p, finals[0]])

func test_garage_car_pick_persists_and_shows_in_match() -> void:
	var g: Screen = load("res://src/ui/garage.tscn").instantiate()
	add_child(g)
	await get_tree().process_frame
	var o := g.find_child("Car", true, false) as OptionButton
	o.select(3)
	o.item_selected.emit(3)
	assert_eq((g.get("preview") as KartVisual).car_index, 3, "turntable shows the car")
	assert_false((g.find_child("LetsGoRow", true, false) as Control).visible, "sound buttons only for the meme car")
	o.select(7)
	o.item_selected.emit(7)
	assert_true((g.find_child("LetsGoRow", true, false) as Control).visible)
	g.queue_free()
	Prefs.load_prefs()
	assert_eq(int(Prefs.get_value("profile", "car")), 7, "saved")
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, {"mode": "scrap_brawl", "bots": 1, "seed": 3}, {1: {"name": "Me", "look": Prefs.look()}})
	assert_eq((s.karts[s.local_kart_id] as Kart).visual.car_index, 7, "my kart is the meme car")
	var vis := (s.karts[s.local_kart_id] as Kart).visual
	var uses_paint := false
	for node in vis.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not (mi.mesh is ArrayMesh):
			continue  # primitive meshes (roof turret) have no named surfaces
		for i in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_name(i) == "paint" and mi.get_surface_override_material(i) == vis._body_mat:
				uses_paint = true
	assert_true(uses_paint, "the garage paint is really on the body (found in 0.8: it never was)")
	s.queue_free()

func test_lets_go_on_smash_and_respawn_only_for_the_meme_car() -> void:
	var s := CombatHarness.session(self, {"glass_hull": true})
	var meme := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "Meme")
	var plain := CombatHarness.kart(s, Vector3(-8, 0, LANE_Z), FACE_WEST, "Plain")
	s.looks[meme] = {"paint": 6, "decal": 0, "horn": 0, "car": 7}
	s.looks[plain] = {"paint": 1, "decal": 0, "horn": 1, "car": 2}
	s.create_presentation(false)
	await physics_frames(3)
	s.combat.try_hit(plain, meme, Vector3(10, 0, LANE_Z))
	await physics_frames(1)
	assert_eq(Audio.last_sfx, "lets_go", "meme car smash: LET'S GO!")
	s.combat.try_hit(meme, plain, Vector3(-8, 0, LANE_Z))
	await physics_frames(1)
	assert_ne(Audio.last_sfx, "lets_go", "the plain car honks its horn")
	await physics_frames(int(s.mode.def.respawn_time * 60.0) + 5)
	assert_eq(Audio.last_sfx, "lets_go", "meme car respawn: LET'S GO!")
	s.queue_free()

func test_builtin_shout_is_original_audio() -> void:
	var w := SfxSynth.lets_go()
	assert_gt(w.get_length(), 0.6, "a proper shout, not a click")
	assert_true(w.get_length() < 1.5)

func test_custom_sound_file_replaces_the_shout() -> void:
	var src := "user://test_my_shout.wav"
	var wav := SfxSynth.get_stream("count")
	assert_eq(wav.save_to_wav(src), OK)
	assert_eq(Audio.set_custom_lets_go(ProjectSettings.globalize_path(src)), OK)
	assert_true(Audio.has_custom_lets_go(), "player's file is used")
	Audio.reload_custom_lets_go()
	assert_true(Audio.custom_lets_go != null, "survives a restart (copied into user://)")
	assert_eq(Audio.set_custom_lets_go("/nope/file.txt"), ERR_FILE_UNRECOGNIZED, "only sound files")
	Audio.set_custom_lets_go("")
	assert_false(Audio.has_custom_lets_go(), "back to the built-in shout")
	DirAccess.remove_absolute(src)

## 0.11 car rework (owner: sharp, realistic cars within the phone's budget): every car stays under a
## per-car triangle budget, keeps the node/surface contract (paint, plates, wheels, lights) and is
## smooth-shaded (lofted bodies), and the hitbox is still the kart's ball.
const CAR_TRI_BUDGET := 12000

func test_reworked_cars_fit_the_phone_budget_and_contract() -> void:
	var roster := Prefs.GARAGE.CARS
	for i in roster.built_for_riot():
		if roster.ids[i] == "scrap_kart":
			continue
		var root := (load(roster.models[i]) as PackedScene).instantiate() as Node3D
		var tris := 0
		var surfaces: Array = []
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			for s in mi.mesh.get_surface_count():
				var arr := mi.mesh.surface_get_arrays(s)
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
				tris += (idx.size() if idx.size() > 0 else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
				surfaces.append(mi.mesh.surface_get_name(s))
		assert_lt(float(tris), float(CAR_TRI_BUDGET), "%s: %d triangles" % [roster.ids[i], tris])
		for need in ["paint", "headlight", "taillight", "plate"]:
			assert_true(surfaces.has(need), "%s keeps the %s surface" % [roster.ids[i], need])
		for w in ["WheelFL", "WheelFR", "WheelRL", "WheelRR", "HullPlateL", "HullPlateR"]:
			assert_true(root.find_child(w, true, false) != null, "%s keeps %s" % [roster.ids[i], w])
		root.free()

## 1.0.27: a ninth car, the Bulldog: an American-style muscle coupe with a chrome supercharger blower
## through its long bonnet, a fastback roof and twin chrome pipes, a supercharged engine with a whine
## and rivals who drive it. Looks only, like every car: same wheels and ball, inside the footprint of
## the rest of the roster.
func _verts(root: Node, surface: String) -> PackedVector3Array:
	var out := PackedVector3Array()
	var body := root.find_child("Body", true, false) as MeshInstance3D
	for s in body.mesh.get_surface_count():
		if KartVisual.surface_kind(body.mesh.surface_get_name(s)) == surface:
			out.append_array(body.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
	return out

## The whole model's bounds, model space.
func _bounds(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var xf := Transform3D()
		var n: Node = mi
		while n != root:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var bb := xf * mi.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	return box

func test_bulldog_is_a_blown_muscle_coupe() -> void:
	var cars := Prefs.GARAGE.CARS
	var i := cars.index_of("bulldog")
	assert_true(i >= 0, "the Bulldog is in the roster")
	if i < 0:
		return
	assert_eq(cars.names[i], "Bulldog")
	assert_false(cars.lets_go[i], "not a meme car")
	assert_true(cars.exhaust_pairs[i], "twin pipes")
	var root := (load(cars.models[i]) as PackedScene).instantiate() as Node3D
	var blower := 0
	for p in _verts(root, "chrome"):
		if absf(p.x) < 0.15 and p.z > -0.85 and p.z < -0.35 and p.y > 0.58:
			blower += 1
	assert_gt(float(blower), 50.0, "a chrome blower stands up out of the bonnet (%d)" % blower)
	var bonnet := 0.0
	for p in _verts(root, "paint"):
		if absf(p.x) < 0.15 and p.z > -0.85 and p.z < -0.35:
			bonnet = maxf(bonnet, p.y)
	assert_lt(bonnet, 0.56, "through a low bonnet, not under a bulge (%.2f)" % bonnet)
	var tip: Vector3 = cars.exhausts[i]
	for side in [-1.0, 1.0]:
		var back := -INF
		for p in _verts(root, "chrome"):
			if p.z > 1.0 and absf(p.y - tip.y) < 0.06 and absf(p.x - side * tip.x) < 0.06:
				back = maxf(back, p.z)
		assert_near(back, tip.z, 0.03, "a chrome pipe at the measured tip (side %+.0f)" % side)
	var rear_glass := 0
	for p in _verts(root, "glass"):
		rear_glass += 1 if p.z > 0.8 else 0
	assert_gt(float(rear_glass), 20.0, "fastback: the glass runs down to the tail")
	var own := _bounds(root)
	var roster := AABB()
	var first := true
	for j in cars.built_for_riot():
		if j == i or cars.ids[j] == "scrap_kart":
			continue
		var other := (load(cars.models[j]) as PackedScene).instantiate() as Node3D
		roster = _bounds(other) if first else roster.merge(_bounds(other))
		first = false
		other.free()
	assert_true(roster.grow(0.02).encloses(own), "inside the roster's footprint (%s vs %s)" % [own, roster])
	root.free()
	var v := EngineSound.voice_for(i)
	assert_gt(v.supercharger, 0.0, "a supercharged engine (%s)" % v.display_name)
	assert_true(RivalRoster.get_roster().cars.has("bulldog"), "a rival drives one")

func test_bulldog_in_the_garage_and_the_lineup() -> void:
	var i := Prefs.GARAGE.CARS.index_of("bulldog")
	var g: Screen = load("res://src/ui/garage.tscn").instantiate()
	add_child(g)
	await get_tree().process_frame
	var o := g.find_child("Car", true, false) as OptionButton
	assert_eq(o.item_count, Prefs.GARAGE.CARS.count(), "every car in the picker")
	assert_true(i >= 0 and o.get_item_text(i) == "Bulldog", "the Bulldog in the car picker")
	o.select(i)
	o.item_selected.emit(i)
	assert_eq((g.get("preview") as KartVisual).car_index, i, "turntable shows the Bulldog")
	var tag := g.find_child("Tagline", true, false) as Label
	assert_true(tag.text.contains(EngineSound.voice_for(i).display_name), tag.text)
	g.queue_free()
	await get_tree().process_frame
	var lineup: Node3D = load("res://tools/models/car_lineup.tscn").instantiate()
	add_child(lineup)
	await get_tree().process_frame
	var cam := get_viewport().get_camera_3d()
	var shown := {}
	for node in lineup.find_children("*", "KartVisual", true, false):
		var v := node as KartVisual
		var inside := true
		for corner in 8:  # the car's box, front to back, wheels to roof
			var c := Vector3(0.8 if corner & 1 else -0.8, 0.9 if corner & 2 else 0.0, 1.25 if corner & 4 else -1.25)
			inside = inside and cam.is_position_in_frustum(v.global_transform * c)
		if inside:
			shown[v.car_index] = true
	assert_eq(shown.size(), Prefs.GARAGE.CARS.count(), "the review line-up frames every car (%s)" % str(shown.keys()))
	lineup.queue_free()
