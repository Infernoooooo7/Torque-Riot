extends TestCase
## M5-08: benchmark math and JSON structure (headless: structure only; real FPS needs a phone).

func test_summary_math() -> void:
	var ms := PackedFloat32Array()
	for i in 99:
		ms.append(16.0)
	ms.append(50.0)
	var r := Benchmark.summarize(ms)
	assert_near(float(r["avg_fps"]), 1000.0 / ((99 * 16.0 + 50.0) / 100.0), 0.01)
	assert_near(float(r["low1_fps"]), 20.0, 0.01, "1% low = slowest frame here")
	assert_near(float(r["frame_ms_p99"]), 16.0, 0.01)

func test_short_run_writes_json() -> void:
	var b: Node = load("res://src/main/benchmark.tscn").instantiate()
	b.set("duration", 1.0)
	add_child(b)
	b.set("duration", 1.0)
	var done := [false]
	b.connect("finished", func(_r: Dictionary) -> void: done[0] = true)
	var t0 := Time.get_ticks_msec()
	while not done[0] and Time.get_ticks_msec() - t0 < 30000:
		await get_tree().process_frame
	assert_true(done[0], "finished")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://benchmarks/%s.json" % str(b.get("preset")).to_lower()))
	for k in ["avg_fps", "low1_fps", "frame_ms_p99", "draw_calls_avg", "device", "preset"]:
		assert_true(data.has(k), k)
	assert_eq(int(data["karts"]), 8, "8 karts")
	assert_true(data.has("gpu_ms") and data.has("draw_cpu_ms"), "GPU and CPU time")
	assert_true(PhoneReport.build(PhoneReport.collect()).contains("Benchmark "), "repeated in the phone report")
	Benchmark.last_report = ""
	b.queue_free()
