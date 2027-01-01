extends "res://tests/lab_test.gd"

func run():
	preload("res://api_settings.gd").loaded = true
	var slot := "user://bench-test-" + str(Time.get_ticks_usec())
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path(slot))
	lab = load("res://atrium.tscn").instantiate()
	lab.checkpoint.directory = slot
	root.add_child(lab)
	pilot = lab.pilot
	await ticks(12)

	check(lab.perf_bench != null, "PerfBench harness mounted in Atrium")
	check(not lab.perf_hud_enabled, "Perf HUD defaults OFF")
	lab.toggle_perf_hud()
	check(lab.perf_hud_enabled and lab.perf_bench.hud_visible, "Perf HUD toggles ON")
	lab.toggle_perf_hud()
	check(not lab.perf_hud_enabled and not lab.perf_bench.hud_visible, "Perf HUD toggles OFF")

	var orig_pos: Vector3 = pilot.global_position
	var orig_preset: String = str(lab.graphics_prefs.preset)
	check(lab.run_graphics_benchmark(true), "Benchmark starts in fast_mode")
	var waited := 0
	while lab.perf_bench.running and waited < 600:
		await process_frame
		waited += 1
	check(not lab.perf_bench.running, "Benchmark completed all 9 stages")
	var rep: Dictionary = lab.perf_bench.last_report
	var stages: Array = rep.get("stages", [])
	check(stages.size() == 9, "Report contains 9 scene x preset stages (got %d)" % stages.size())
	var seen_scenes := {}
	var seen_presets := {}
	for s in stages:
		seen_scenes[s["scene"]] = true
		seen_presets[s["preset"]] = true
		check(int(s["frames"]) >= 2 and float(s["avg_fps"]) > 0.0, "Valid FPS for %s/%s" % [s["scene"], s["preset"]])
		check(s.has("draw_calls_avg") and s.has("primitives_avg") and s.has("vram_mb"), "Metrics recorded for %s/%s" % [s["scene"], s["preset"]])
	check(seen_scenes.size() == 3 and seen_presets.size() == 3, "All 3 scenes and 3 presets covered")
	check(not lab.in_shuttle_dock(), "Exited dock cleanly after orbit benchmark")
	check(str(lab.graphics_prefs.preset) == orig_preset, "Original graphics preset restored")
	check(pilot.global_position.distance_to(orig_pos) < 0.05, "Original pilot position restored")
	check(FileAccess.file_exists("user://test-bench-report.json"), "Test benchmark JSON saved")
	print("PERF_BENCH failures ", failures, " summary=", lab.last_bench_summary)
	await finish_test(int(failures > 0))
