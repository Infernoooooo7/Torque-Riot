extends TestCase
## The owner's login: key check, salted slow hash, lockout, and an owner garage that never touches
## the earned career. Keys and passwords here are random, made for each test.

var clock: float = 1000.0

func before_each() -> void:
	RedlineCareerHarness.fresh()

func after_each() -> void:
	RedlineCareerHarness.restore()

func test_password_hash_matches_the_published_vectors() -> void:
	# PBKDF2-HMAC-SHA256 with the RFC 6070 inputs.
	var p := "password".to_utf8_buffer()
	var s := "salt".to_utf8_buffer()
	assert_eq(RedlineAdmin.pbkdf2(p, s, 1).hex_encode(), "120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b")
	assert_eq(RedlineAdmin.pbkdf2(p, s, 2).hex_encode(), "ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43")
	assert_eq(RedlineAdmin.pbkdf2(p, s, 4096).hex_encode(), "c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a")

func test_the_key_ignores_dashes_case_and_spaces() -> void:
	var key := RedlineCareerHarness.make_key()
	assert_true(RedlineAdmin.key_ok(key))
	assert_true(RedlineAdmin.key_ok(" " + key.to_lower().replace("-", " ") + "\n"))
	assert_false(RedlineAdmin.key_ok(key.left(-1)))
	assert_false(RedlineAdmin.key_ok(""))
	RedlineAdmin.key_hash = RedlineAdmin.KEY_HASH
	assert_false(RedlineAdmin.key_ok(key), "a made-up key does not open the real one")

func test_set_up_sign_out_and_sign_in() -> void:
	var key := RedlineCareerHarness.make_key()
	var pw := RedlineCareerHarness.make_password()
	assert_false(RedlineAdmin.is_set_up())
	assert_eq(await RedlineAdmin.set_up(key, "Owner", pw.left(7), pw.left(7)), RedlineAdmin.SHORT_PASSWORD % 8)
	assert_eq(await RedlineAdmin.set_up(key, "Owner", pw, pw + "x"), RedlineAdmin.DIFFERENT)
	assert_eq(await RedlineAdmin.set_up(key, "  ", pw, pw), RedlineAdmin.NEEDS_NAME)
	assert_eq(await RedlineAdmin.set_up("wrong", "Owner", pw, pw), RedlineAdmin.WRONG_KEY)
	assert_false(RedlineAdmin.signed_in())
	assert_eq(await RedlineAdmin.set_up(key, "Owner", pw, pw), "")
	assert_true(RedlineAdmin.signed_in() and RedlineAdmin.is_set_up())
	RedlineCareerHarness.reopen()
	assert_false(RedlineAdmin.signed_in(), "signed out after a restart")
	assert_true(RedlineAdmin.is_set_up(), "but the login is kept")
	assert_eq(await RedlineAdmin.sign_in("Owner", pw + "x"), RedlineAdmin.WRONG_LOGIN)
	assert_eq(await RedlineAdmin.sign_in("Other", pw), RedlineAdmin.WRONG_LOGIN)
	assert_eq(await RedlineAdmin.sign_in(" owner ", pw), "", "the login name ignores case and spaces")
	assert_true(RedlineAdmin.signed_in())

func test_nothing_readable_is_stored() -> void:
	var key := RedlineCareerHarness.make_key()
	var pw := RedlineCareerHarness.make_password()
	await RedlineAdmin.set_up(key, "Boss-Name", pw, pw)
	var text := FileAccess.get_file_as_string(RedlineCareerHarness.LOGIN).to_lower()
	for secret: String in [key.to_lower(), RedlineAdmin.normalize_key(key).to_lower(), pw, "boss-name"]:
		assert_false(text.contains(secret))
	var salt_a: String = RedlineSave.read_json(RedlineCareerHarness.LOGIN)["salt"]
	await RedlineAdmin.set_up(key, "Boss-Name", pw, pw)
	assert_ne(RedlineSave.read_json(RedlineCareerHarness.LOGIN)["salt"], salt_a, "a new salt each time")
	assert_false(PhoneReport.build(PhoneReport.collect()).to_lower().contains("owner"), "not in the phone report")

func test_five_wrong_tries_wait_thirty_seconds_even_after_a_restart() -> void:
	RedlineAdmin.now = func() -> float: return clock
	var key := RedlineCareerHarness.make_key()
	var pw := RedlineCareerHarness.make_password()
	await RedlineAdmin.set_up(key, "Owner", pw, pw)
	RedlineAdmin.sign_out()
	for i in 4:
		assert_eq(await RedlineAdmin.sign_in("Owner", "wrong"), RedlineAdmin.WRONG_LOGIN)
	assert_true((await RedlineAdmin.sign_in("Owner", "wrong")).begins_with("Too many"), "the fifth locks")
	assert_true((await RedlineAdmin.sign_in("Owner", pw)).begins_with("Too many"), "even the right one waits")
	RedlineCareerHarness.reopen()
	RedlineAdmin.now = func() -> float: return clock
	clock += 20.0
	assert_near(RedlineAdmin.wait_left(), 10.0, 0.5, "the wait survives a restart")
	assert_true((await RedlineAdmin.set_up("wrong", "Owner", pw, pw)).begins_with("Too many"), "the key form waits too")
	clock += 11.0
	assert_eq(await RedlineAdmin.sign_in("Owner", pw), "", "then the right one works")
	assert_eq(RedlineAdmin.wait_left(), 0.0)

func test_change_password_needs_the_old_one() -> void:
	var key := RedlineCareerHarness.make_key()
	var pw := RedlineCareerHarness.make_password()
	var pw2 := RedlineCareerHarness.make_password()
	await RedlineAdmin.set_up(key, "Owner", pw, pw)
	assert_eq(await RedlineAdmin.change_password("Owner", pw2, pw2, pw2), RedlineAdmin.WRONG_LOGIN)
	assert_eq(await RedlineAdmin.change_password("Owner", pw, pw2, pw2), "")
	RedlineAdmin.sign_out()
	assert_eq(await RedlineAdmin.sign_in("Owner", pw), RedlineAdmin.WRONG_LOGIN)
	assert_eq(await RedlineAdmin.sign_in("Owner", pw2), "")

func test_a_damaged_login_file_asks_for_the_key_again() -> void:
	for text: String in ["junk", "{\"salt\": 4, \"hash\": [], \"rounds\": 1e99}", "{\"salt\": \"%s\", \"hash\": \"%s\", \"rounds\": 99999999}" % ["ab".repeat(16), "cd".repeat(32)]]:
		var f := FileAccess.open(RedlineCareerHarness.LOGIN, FileAccess.WRITE)
		f.store_string(text)
		f.close()
		assert_false(RedlineAdmin.is_set_up())
		assert_eq(await RedlineAdmin.sign_in("Owner", "whatever1"), RedlineAdmin.WRONG_LOGIN)
		assert_false(RedlineAdmin.signed_in())

func test_the_real_hash_is_slow_but_not_too_slow() -> void:
	var t := Time.get_ticks_msec()
	RedlineAdmin.pbkdf2("a".to_utf8_buffer(), "b".to_utf8_buffer(), RedlineAdmin.ITERATIONS)
	var ms := Time.get_ticks_msec() - t
	print("PBKDF2 %d rounds: %d ms" % [RedlineAdmin.ITERATIONS, ms])
	assert_true(ms > 50 and ms < 3000, "%d ms" % ms)

func test_owner_mode_opens_everything_and_signing_out_brings_the_career_back() -> void:
	RedlineCareerHarness.give(1234)
	RedlineProfile.set_paint("brisk_rs", Color("abcdef"))
	var before := FileAccess.get_file_as_string(RedlineCareerHarness.CAREER)
	var pw := RedlineCareerHarness.make_password()
	await RedlineAdmin.set_up(RedlineCareerHarness.make_key(), "Owner", pw, pw)
	assert_eq(RedlineProfile.owned.size(), RedlineCars.cars().size(), "every car")
	assert_eq(RedlineProfile.upgrade_cost("solenne_w16", "engine"), 0, "free upgrades")
	assert_true(RedlineProfile.select("solenne_w16"))
	RedlineProfile.set_all_levels("solenne_w16", 5)
	RedlineProfile.set_level("solenne_w16", "engine", 2)
	assert_eq(int(RedlineProfile.player_look()["levels"]["engine"]), 2, "any level")
	for e in RedlineCareer.DEF.events:
		assert_true(RedlineProfile.event_open(e), "every event")
	RedlineProfile.set_credits(500000)
	RedlineProfile.award({"event": "c1_1", "prize": 2000, "place": 1, "finished": true})
	RedlineAdmin.sign_out()
	assert_eq(RedlineProfile.credits, 1234, "exactly what was earned")
	assert_eq(RedlineProfile.owned.size(), 1)
	assert_eq(RedlineProfile.selected, "brisk_rs")
	assert_true(RedlineProfile.progress().is_empty())
	assert_eq(FileAccess.get_file_as_string(RedlineCareerHarness.CAREER), before, "the career file was not written")
	RedlineProfile.set_level("brisk_rs", "engine", 5)
	RedlineProfile.set_credits(99999)
	assert_eq(int(RedlineProfile.levels("brisk_rs")["engine"]), 0, "owner tools do nothing when signed out")
	assert_eq(RedlineProfile.credits, 1234)

func test_owner_can_play_as_a_normal_player_and_reset_the_career() -> void:
	RedlineCareerHarness.give(4321)
	RedlineProfile.select("brisk_rs")
	var pw := RedlineCareerHarness.make_password()
	await RedlineAdmin.set_up(RedlineCareerHarness.make_key(), "Owner", pw, pw)
	RedlineProfile.select("nocturne_x")
	RedlineProfile.set_unlocked(false)
	assert_false(RedlineProfile.owns("nocturne_x"), "locked again to test buying")
	assert_eq(RedlineProfile.selected, "brisk_rs", "never drives a car that is not owned")
	assert_gt(RedlineProfile.upgrade_cost("brisk_rs", "engine"), 0)
	RedlineProfile.reset_career()
	RedlineAdmin.sign_out()
	assert_eq(RedlineProfile.credits, RedlineRewards.ECONOMY.start_credits, "the career starts again")
