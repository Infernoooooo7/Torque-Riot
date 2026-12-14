extends TestCase
## SPEC §9 screen details found missing in the M6 review: lobby player cards + crew picker
## (LAN: run_lan_test.sh --scenario crewpick), animated title yard, HUD off-screen threat arrows.

const PORT := 47833

func after_each() -> void:
	Net.leave("")
	Net.settings = {"mode": "scrap_brawl", "bots": 0, "bot_takeover": false}

func test_lobby_cards_and_crew_pick() -> void:
	assert_eq(Net.host(PORT), OK)
	Net.set_setting("mode", "crew_brawl")
	var lobby: Control = load("res://src/ui/lobby.tscn").instantiate()
	add_child(lobby)
	await get_tree().process_frame
	assert_true(lobby.find_child("Card_1", true, false) != null, "a card for the host")
	assert_true(lobby.find_child("ReadyToggle", true, false) == null, "the host doesn't ready up, it starts")
	var team := lobby.find_child("TeamPick", true, false) as OptionButton
	assert_true(team != null and team.is_visible_in_tree(), "crew picker in Crew Brawl")
	team.select(1)
	team.item_selected.emit(1)
	assert_eq(int(Net.players[1]["team"]), 1, "pick stored on the player")
	var card := lobby.find_child("Card_1", true, false)
	assert_true((card.find_children("*", "Label", true, false) as Array).any(
		func(l: Node) -> bool: return (l as Label).text == CrewBrawl.TEAM_NAMES[1]), "card shows the crew")
	Net.set_setting("mode", "scrap_brawl")
	await get_tree().process_frame
	assert_false(team.is_visible_in_tree(), "no crew picker outside Crew Brawl")
	Net._apply_player_flag(1, "team", 99)
	assert_eq(int(Net.players[1]["team"]), NetConstants.MAX_TEAMS - 1, "team clamped")
	Net._apply_player_flag(1, "admin", true)
	assert_false(Net.players[1].has("admin"), "unknown flags ignored")
	lobby.queue_free()

func test_start_match_uses_crew_picks() -> void:
	assert_eq(Net.host(PORT), OK)
	Net.set_setting("mode", "crew_brawl")
	Net.set_my_flag("team", 1)
	Net.start_match()
	await get_tree().process_frame
	var s := Net.session
	assert_true(s != null and s.mode is CrewBrawl)
	assert_eq(int((s.mode as CrewBrawl).teams[s.local_kart_id]), 1, "the host plays on its picked crew")
	Net.end_match()

func test_title_yard_rains_and_orbits() -> void:
	var t: Screen = load("res://src/ui/title.tscn").instantiate()
	add_child(t)
	await get_tree().process_frame
	var yard: GreyboxArena = t.get("yard")
	assert_true(yard != null and yard.is_raining(), "the yard is behind the logo, raining")
	var cam: Camera3D = t.get("orbit_cam")
	var p0 := cam.position
	for i in 10:
		await get_tree().process_frame
	assert_gt(cam.position.distance_to(p0), 0.001, "the camera orbits")
	t.queue_free()

func test_threat_arrows_for_rivals_out_of_view() -> void:
	var s := CombatHarness.session(self)
	var me := s.host_add_kart(1, "Me", Vector3(0, 0, 20), 0.0)  # faces -Z
	var behind := CombatHarness.kart(s, Vector3(0, 0, 32), 0.0, "Behind")
	var ahead := CombatHarness.kart(s, Vector3(0, 0, 5), 0.0, "Ahead")
	var far := CombatHarness.kart(s, Vector3(0, 0, 70), 0.0, "Far")
	await physics_frames(3)
	var cam := Camera3D.new()
	add_child(cam)
	cam.global_position = Vector3(0, 3, 26)
	cam.look_at(Vector3(0, 1, 10))
	var arrows := ThreatArrows.new()
	add_child(arrows)
	arrows.setup(s)
	arrows.camera = cam
	var ids := (arrows.compute() as Array).map(func(a: Dictionary) -> int: return int(a["kart"]))
	assert_true(ids.has(behind), "rival behind me gets an arrow")
	assert_false(ids.has(ahead), "rival on screen: no arrow")
	assert_false(ids.has(far), "rival out of range: no arrow")
	assert_true(me >= 0)
	arrows.queue_free()
	cam.queue_free()
	s.queue_free()

## 0.11.7: bigger yard — an unarmed player gets a green edge arrow to the nearest active crate that is
## off screen; none when armed or when that crate is on screen. Rival range grows with the yard.
func test_crate_arrow_when_unarmed_and_crate_off_screen() -> void:
	var s := CombatHarness.session(self)
	var me := s.host_add_kart(1, "Me", Vector3(0, 0, 40), 0.0)  # faces -Z
	await physics_frames(3)
	var cam := Camera3D.new()
	add_child(cam)
	cam.global_position = Vector3(0, 3, 46)
	cam.look_at(Vector3(0, 1, 30))
	var arrows := ThreatArrows.new()
	add_child(arrows)
	arrows.setup(s)
	arrows.camera = cam
	var c: Dictionary = arrows.compute_crate()
	assert_false(c.is_empty(), "unarmed: arrow to the nearest crate")
	var nearest := -1
	var best := INF
	for cid: int in s.combat.crates:
		var d := Vector3(0, 0, 40).distance_to(s.combat.crates[cid]["pos"])
		if d < best:
			best = d
			nearest = cid
	assert_eq(int(c.get("crate", -2)), nearest, "points at the nearest active crate")
	CombatHarness.give(s, me, &"bait_crate")
	assert_true((arrows.compute_crate() as Dictionary).is_empty(), "armed: no crate arrow")
	assert_gt(ThreatArrows.range_for(s), ThreatArrows.RANGE, "rival range grows with the yard")
	arrows.queue_free()
	cam.queue_free()
	s.queue_free()
