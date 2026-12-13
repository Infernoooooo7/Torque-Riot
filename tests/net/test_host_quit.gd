extends TestCase
## M2-11 (multi-process): a real host process dies; this client returns to the menu state with a
## message saying the host left.

const PORT := 47830  # away from the LAN harness port

var _pid: int = -1

func after_each() -> void:
	if _pid > 0:
		OS.kill(_pid)
	Net.leave("")
	Net.last_message = ""

func _wait_real(seconds: float, until: Callable) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if until.call():
			return true
		await get_tree().process_frame
	return until.call()

func test_client_returns_to_menu_when_host_dies() -> void:
	var args := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--max-fps", "60", "--",
		"--lan-role=host", "--expect=99", "--duration=60", "--timeout=60", "--port=%d" % PORT, "--name=quit-host"]
	_pid = OS.create_process(OS.get_executable_path(), args)
	assert_gt(float(_pid), 0.0, "host process started")
	var joined := false
	for attempt in 10:
		Net.join("127.0.0.1", PORT)
		joined = await _wait_real(2.0, func() -> bool: return Net.state == Net.State.IN_LOBBY)
		if joined:
			break
		Net.leave("")
	assert_true(joined, "joined the host's lobby")
	if not joined:
		return
	var left := [false, ""]
	Net.host_left.connect(func(r: String) -> void:
		left[0] = true
		left[1] = r, CONNECT_ONE_SHOT)
	OS.kill(_pid)
	_pid = -1
	var t0 := Time.get_ticks_msec()
	var noticed: bool = await _wait_real(9.0, func() -> bool: return left[0])
	assert_true(noticed, "host_left signalled")
	assert_lt(float(Time.get_ticks_msec() - t0), 8000.0, "within 8 s in the lobby (ENet timeout 3-6 s; matches detect faster at app level)")
	assert_eq(Net.state, Net.State.OFFLINE, "back to offline/menu state")
	assert_true(str(left[1]).to_lower().contains("host left"), "message: " + str(left[1]))
	assert_true(Net.last_message.to_lower().contains("host left"), "menu will show the message")
