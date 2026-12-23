extends TestCase
## M6-05: paint, decal, horn and driver name chosen in the Garage persist to user:// and show on
## the kart in matches (practice here; over LAN: run_lan_test.sh basic checks clientA's paint).

const TMP := "user://test_garage.cfg"
const LANE_Z := 34.0
var _old_path: String

func before_each() -> void:
	_old_path = Prefs.save_path
	Prefs.save_path = TMP
	DirAccess.remove_absolute(TMP)
	Prefs.load_prefs()
	Prefs.apply_all()

func after_each() -> void:
	DirAccess.remove_absolute(TMP)
	Prefs.save_path = _old_path
	Prefs.load_prefs()
	Prefs.apply_all()

func _pick(s: Node, node: String, i: int) -> void:
	var o := s.find_child(node, true, false) as OptionButton
	o.select(i)
	o.item_selected.emit(i)

func test_choices_persist_and_show_in_a_match() -> void:
	var g: Screen = load("res://src/ui/garage.tscn").instantiate()
	add_child(g)
	await get_tree().process_frame
	var name_field := g.find_child("NameField", true, false) as LineEdit
	name_field.text = "Rustbucket"
	name_field.text_changed.emit("Rustbucket")
	_pick(g, "Paint", 2)
	_pick(g, "Decal", 3)
	_pick(g, "Horn", 1)
	var preview: KartVisual = g.get("preview")
	assert_true(preview._body_mat.albedo_color.is_equal_approx(Prefs.GARAGE.paint(2)), "preview shows the paint")
	assert_true(preview.decal != null, "preview shows the decal")
	g.queue_free()
	# Persisted to disk.
	var cfg := ConfigFile.new()
	assert_eq(cfg.load(TMP), OK, "saved to user://")
	assert_eq(cfg.get_value("profile", "name"), "Rustbucket")
	assert_eq(int(cfg.get_value("profile", "paint")), 2)
	assert_eq(int(cfg.get_value("profile", "decal")), 3)
	assert_eq(int(cfg.get_value("profile", "horn")), 1)
	Prefs.load_prefs()
	Prefs.apply_all()
	assert_eq(Net.local_name, "Rustbucket", "driver name used for LAN/practice")
	# A practice match uses them on the player's kart.
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, {"mode": "scrap_brawl", "bots": 1, "seed": 3}, {1: {"name": Net.local_name, "look": Prefs.look()}})
	var me: Kart = s.karts[s.local_kart_id]
	assert_eq(s.names[s.local_kart_id], "Rustbucket")
	assert_true(me.visual._body_mat.albedo_color.is_equal_approx(Prefs.GARAGE.paint(2)), "kart painted")
	assert_true(me.visual.decal != null and me.visual.decal.find_children("*", "Label3D", true, false).size() == 1,
		"race-number decal on the hood")
	assert_eq(int(s.looks[s.local_kart_id]["horn"]), 1)
	s.queue_free()

func test_smasher_horn_plays() -> void:
	Prefs.set_value("profile", "horn", 2)
	var s := CombatHarness.session(self, {"glass_hull": true})
	var me := s.host_add_kart(1, "Me", Vector3(10, 0, LANE_Z), PI * 0.5)
	s.looks[me] = Prefs.look()
	var b := CombatHarness.kart(s, Vector3(-8, 0, LANE_Z), PI * 0.5, "B")
	s.create_presentation(false)
	await physics_frames(3)
	s.combat.try_hit(b, me, Vector3(10, 0, LANE_Z))
	await physics_frames(1)
	assert_eq(Audio.last_sfx, Prefs.GARAGE.horn(2), "my garage horn on my smash")
	s.queue_free()

func test_bad_look_from_network_is_clamped() -> void:
	var l := Prefs.GARAGE.sanitize({"paint": 999, "decal": -4, "horn": "x"})
	assert_true(int(l["paint"]) >= 0 and int(l["paint"]) < Prefs.GARAGE.paints.size())
	assert_true(int(l["decal"]) >= 0 and int(l["decal"]) < Prefs.GARAGE.decal_names.size())
	assert_eq(int(l["horn"]), 0)

## 2.1: 29 cars are too many for a list alone: the arrows under the car step through all of them.
func test_arrows_step_through_every_car() -> void:
	var g: Screen = load("res://src/ui/garage.tscn").instantiate()
	add_child(g)
	await get_tree().process_frame
	_pick(g, "Car", 0)
	var next := g.find_child("NextCar", true, false) as Button
	var prev := g.find_child("PrevCar", true, false) as Button
	var pick := g.find_child("Car", true, false) as OptionButton
	assert_true(next != null and prev != null, "arrows on both sides of the car's name")
	if next == null or prev == null:
		return
	var seen := {}
	for i in Prefs.GARAGE.CARS.count():
		next.pressed.emit()
		var on := int(Prefs.get_value("profile", "car"))
		seen[on] = true
		assert_eq(pick.selected, on, "the name follows")
		assert_eq((g.get("preview") as KartVisual).car_index, on, "and so does the turntable")
	assert_eq(seen.size(), Prefs.GARAGE.CARS.count(), "every car comes by")
	assert_eq(int(Prefs.get_value("profile", "car")), 0, "and round again")
	prev.pressed.emit()
	assert_eq(int(Prefs.get_value("profile", "car")), Prefs.GARAGE.CARS.count() - 1, "back from the first to the last")
	g.queue_free()
