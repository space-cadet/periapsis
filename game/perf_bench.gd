extends CanvasLayer

signal benchmark_finished(report: Dictionary)

const SCENES := ["atrium", "hold", "orbit"]
const PRESETS := ["performance", "balanced", "high"]

var game = null
var hud_visible := false
var running := false
var fast_mode := false
var report_path := ""
var last_report := {}

var _panel: PanelContainer
var _label: Label
var _hud_accum := 0.0
var _hud_frames: Array[float] = []

var _stages: Array[Dictionary] = []
var _stage_idx := 0
var _stage_t := 0.0
var _in_warmup := true
var _warmup_s := 1.0
var _sample_s := 3.0
var _frame_ms: Array[float] = []
var _dc_sum := 0.0
var _prim_sum := 0.0
var _obj_sum := 0.0
var _sample_count := 0
var _bench_cam: Camera3D
var _saved := {}
var _results: Array[Dictionary] = []

func _ready():
	layer = 28
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_hud()
	_sync_visibility()

func _build_hud():
	_panel = PanelContainer.new()
	_panel.name = "PerfBenchHUD"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 0.0
	_panel.anchor_bottom = 0.0
	_panel.offset_left = -456.0
	_panel.offset_right = -14.0
	_panel.offset_top = 12.0
	_panel.offset_bottom = 48.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.07, 0.11, 0.78)
	style.border_color = Color(0.32, 0.85, 0.92, 0.55)
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_top = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	_panel.add_theme_stylebox_override("panel", style)
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 13)
	_label.add_theme_color_override("font_color", Color("d8f7fa"))
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label.text = "-- fps"
	_panel.add_child(_label)
	add_child(_panel)

func set_hud_visible(on: bool) -> void:
	hud_visible = on
	_sync_visibility()

func _sync_visibility() -> void:
	if _panel != null:
		_panel.visible = hud_visible or running

func _default_report_path() -> String:
	var is_test: bool = fast_mode or "--test-controls" in OS.get_cmdline_user_args() or OS.get_cmdline_args().has("--script")
	return "user://test-bench-report.json" if is_test else "user://bench-report.json"

func _percentile(sorted: Array[float], q: float) -> float:
	if sorted.is_empty():
		return 0.0
	var idx := clampi(int(round(float(sorted.size() - 1) * q)), 0, sorted.size() - 1)
	return sorted[idx]

func start(use_fast := false) -> bool:
	if running or game == null:
		return false
	running = true
	fast_mode = use_fast
	_warmup_s = 0.15 if fast_mode else 1.0
	_sample_s = 0.35 if fast_mode else 3.0
	report_path = _default_report_path()
	_results.clear()
	_stages.clear()
	for sc in SCENES:
		for pr in PRESETS:
			_stages.append({"scene": sc, "preset": pr})

	var vp := get_viewport()
	_saved = {
		"in_dock": bool(game.in_shuttle_dock()) if game.has_method("in_shuttle_dock") else false,
		"pilot_xform": game.pilot.global_transform,
		"head_rot": game.head.rotation,
		"gfx_prefs": game.graphics_prefs.duplicate(true),
		"map_enabled": bool(game.map_enabled),
		"hud_visible": hud_visible,
		"camera": vp.get_camera_3d() if vp != null else null,
		"paused": get_tree().paused,
	}
	get_tree().paused = false
	if game.terminal and game.terminal.page != "":
		game.terminal.close()
	_sync_visibility()
	_stage_idx = 0
	print("[BENCH] START stages=%d fast=%s device=%s renderer=%s" % [
		_stages.size(),
		str(fast_mode),
		RenderingServer.get_video_adapter_name(),
		ProjectSettings.get_setting("rendering/renderer/rendering_method", "unknown"),
	])
	_enter_stage(_stages[0])
	return true

func _enter_stage(stage: Dictionary) -> void:
	_stage_t = 0.0
	_in_warmup = true
	_frame_ms.clear()
	_dc_sum = 0.0
	_prim_sum = 0.0
	_obj_sum = 0.0
	_sample_count = 0

	var sc: String = stage["scene"]
	var pr: String = stage["preset"]
	game.set_graphics_preset(pr, false)
	if sc == "orbit":
		if not game.in_shuttle_dock():
			game.enter_shuttle_dock(true)
		if is_instance_valid(game.shuttle_dock):
			if not is_instance_valid(_bench_cam):
				_bench_cam = Camera3D.new()
				_bench_cam.name = "BenchOrbitCamera"
				_bench_cam.far = 3000.0
				_bench_cam.fov = 68.0
				game.shuttle_dock.add_child(_bench_cam)
			_bench_cam.current = true
	else:
		if game.in_shuttle_dock():
			game.return_from_shuttle_dock()
		if is_instance_valid(_bench_cam):
			_bench_cam.queue_free()
			_bench_cam = null
		game.camera.current = true
	_apply_camera_rig(sc, 0.0)

func _aim_pilot_at(eye_pos: Vector3, target: Vector3, yaw_offset: float) -> void:
	game.pilot.global_position = Vector3(eye_pos.x, eye_pos.y - 1.62, eye_pos.z)
	game.pilot.velocity = Vector3.ZERO
	var to := target - eye_pos
	var base_yaw := atan2(-to.x, -to.z)
	game.pilot.rotation = Vector3(0.0, base_yaw + yaw_offset, 0.0)
	var flat := Vector2(to.x, to.z).length()
	game.head.rotation = Vector3(clampf(atan2(to.y, maxf(flat, 0.1)), -0.6, 0.6), 0.0, 0.0)

func _apply_camera_rig(sc: String, t: float) -> void:
	var sweep := deg_to_rad(10.0) * sin(t * 1.4)
	if sc == "atrium":
		var pos: Vector3 = game.DOCK * Vector3(0.0, 1.62, 10.0)
		var tgt: Vector3 = game.DOCK * Vector3(-6.0, 1.4, -2.0)
		_aim_pilot_at(pos, tgt, sweep)
	elif sc == "hold":
		var pos := Vector3(0.0, 1.62, -10.0)
		var tgt := Vector3(0.0, 2.2, 6.0)
		_aim_pilot_at(pos, tgt, sweep)
	elif sc == "orbit" and is_instance_valid(_bench_cam) and is_instance_valid(game.shuttle_dock):
		_bench_cam.position = Vector3(24.0 + sin(t * 0.8) * 14.0, 14.0, -78.0)
		var u := 0.5 + 0.5 * sin(t * 0.9)
		var tgt_local := Vector3(0.0, 3.0, -25.0).lerp(Vector3(0.0, 18.0, -210.0), u)
		_bench_cam.look_at(game.shuttle_dock.to_global(tgt_local), Vector3.UP)

func _process(dt: float) -> void:
	if game == null:
		return
	var dt_ms := maxf(dt * 1000.0, 0.001)

	if hud_visible and not running:
		_hud_frames.append(dt_ms)
		if _hud_frames.size() > 60:
			_hud_frames.pop_front()
		_hud_accum += dt
		if _hud_accum >= 0.25:
			_hud_accum = 0.0
			_update_live_hud()

	if not running:
		return

	var stage: Dictionary = _stages[_stage_idx]
	_stage_t += dt
	_apply_camera_rig(stage["scene"], _stage_t)

	if _in_warmup:
		if _stage_t >= _warmup_s:
			_in_warmup = false
			_stage_t = 0.0
		_label.text = "BENCH %d/%d · %s · %s · warmup" % [_stage_idx + 1, _stages.size(), stage["scene"], stage["preset"]]
		return

	_frame_ms.append(dt_ms)
	_dc_sum += float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	_prim_sum += float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	_obj_sum += float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME))
	_sample_count += 1
	_label.text = "BENCH %d/%d · %s · %s · %.1f fps" % [_stage_idx + 1, _stages.size(), stage["scene"], stage["preset"], 1000.0 / dt_ms]

	if _stage_t >= _sample_s and _sample_count >= 2:
		_finalize_stage(stage)
		_stage_idx += 1
		if _stage_idx >= _stages.size():
			_finish_benchmark()
		else:
			_enter_stage(_stages[_stage_idx])

func _update_live_hud() -> void:
	var sorted: Array[float] = _hud_frames.duplicate()
	sorted.sort()
	var sum_ms := 0.0
	for v in _hud_frames:
		sum_ms += v
	var avg_ms := sum_ms / maxf(float(_hud_frames.size()), 1.0)
	var fps := 1000.0 / maxf(avg_ms, 0.001)
	var p95 := _percentile(sorted, 0.95)
	var dc := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	var ktris := float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)) / 1000.0
	var vram_mb := float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / 1048576.0
	var preset := str(game.graphics_prefs.get("preset", "balanced"))
	_label.text = "%d fps · p95 %.1f ms · %d dc · %.1fk tris · %.0f MB · %s" % [roundi(fps), p95, dc, ktris, vram_mb, preset]

func _finalize_stage(stage: Dictionary) -> void:
	var sorted: Array[float] = _frame_ms.duplicate()
	sorted.sort()
	var total_ms := 0.0
	var drops_60 := 0
	var drops_30 := 0
	for ms in _frame_ms:
		total_ms += ms
		if ms > 16.7:
			drops_60 += 1
		if ms > 33.4:
			drops_30 += 1
	var count := maxi(_sample_count, 1)
	var avg_ms := total_ms / float(maxi(_frame_ms.size(), 1))
	var p50 := _percentile(sorted, 0.50)
	var p95 := _percentile(sorted, 0.95)
	var p99 := _percentile(sorted, 0.99)
	var max_ms := sorted[sorted.size() - 1] if not sorted.is_empty() else 0.0
	var vram_mb := float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / 1048576.0
	var tex_mb := float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)) / 1048576.0
	var buf_mb := float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)) / 1048576.0
	var static_mb := float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1048576.0
	var vp := get_viewport()
	var vp_size := vp.get_visible_rect().size if vp != null else Vector2.ZERO
	var rscale := float(game.graphics_prefs.get("render_scale", 0.9))
	var row := {
		"scene": stage["scene"],
		"preset": stage["preset"],
		"frames": _frame_ms.size(),
		"avg_fps": snappedf(1000.0 / maxf(avg_ms, 0.001), 0.1),
		"p50_ms": snappedf(p50, 0.01),
		"p95_ms": snappedf(p95, 0.01),
		"p99_ms": snappedf(p99, 0.01),
		"max_ms": snappedf(max_ms, 0.01),
		"low_1pct_fps": snappedf(1000.0 / maxf(p99, 0.001), 0.1),
		"drops_60": drops_60,
		"drops_30": drops_30,
		"draw_calls_avg": roundi(_dc_sum / float(count)),
		"primitives_avg": roundi(_prim_sum / float(count)),
		"objects_avg": roundi(_obj_sum / float(count)),
		"vram_mb": snappedf(vram_mb, 0.1),
		"tex_mb": snappedf(tex_mb, 0.1),
		"buf_mb": snappedf(buf_mb, 0.1),
		"static_ram_mb": snappedf(static_mb, 0.1),
		"msaa": int(game.graphics_prefs.get("msaa", 1)),
		"render_scale": rscale,
		"shadows": str(game.graphics_prefs.get("shadows", "orbital")),
		"internal_res": "%dx%d" % [roundi(vp_size.x * rscale), roundi(vp_size.y * rscale)],
	}
	_results.append(row)
	print("[BENCH] %s/%s: fps=%.1f p50=%.2f p95=%.2f p99=%.2f dc=%d tris=%d vram=%.1fMB res=%s" % [
		row["scene"], row["preset"], row["avg_fps"], row["p50_ms"], row["p95_ms"], row["p99_ms"],
		row["draw_calls_avg"], row["primitives_avg"], row["vram_mb"], row["internal_res"],
	])

func _finish_benchmark() -> void:
	running = false
	if is_instance_valid(_bench_cam):
		_bench_cam.queue_free()
		_bench_cam = null
	var was_in_dock := bool(_saved.get("in_dock", false))
	if was_in_dock and not game.in_shuttle_dock():
		game.enter_shuttle_dock(true)
	elif not was_in_dock and game.in_shuttle_dock():
		game.return_from_shuttle_dock()
	game.pilot.global_transform = _saved.get("pilot_xform", game.pilot.global_transform)
	game.head.rotation = _saved.get("head_rot", Vector3.ZERO)
	game.graphics_prefs = (_saved.get("gfx_prefs", game._default_graphics_prefs()) as Dictionary).duplicate(true)
	game.apply_graphics_settings()
	game.map_enabled = bool(_saved.get("map_enabled", true))
	var saved_cam: Camera3D = _saved.get("camera")
	if is_instance_valid(saved_cam):
		saved_cam.current = true
	else:
		game.camera.current = true
	get_tree().paused = bool(_saved.get("paused", false))
	hud_visible = bool(_saved.get("hud_visible", false))
	_sync_visibility()

	var version_name := str(ProjectSettings.get_setting("application/config/version", "0.8.8"))
	var report := {
		"timestamp_unix": int(Time.get_unix_time_from_system()),
		"version": version_name,
		"os": OS.get_name(),
		"model": OS.get_model_name(),
		"gpu": RenderingServer.get_video_adapter_name(),
		"gpu_vendor": RenderingServer.get_video_adapter_vendor(),
		"renderer": str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "unknown")),
		"fast_mode": fast_mode,
		"stages": _results.duplicate(true),
	}
	last_report = report
	var bal := {}
	for r in _results:
		if r["preset"] == "balanced":
			bal[r["scene"]] = r["avg_fps"]
	game.last_bench_summary = "Last (Balanced): Atr %.0f · Hold %.0f · Orb %.0f fps" % [
		float(bal.get("atrium", 0.0)),
		float(bal.get("hold", 0.0)),
		float(bal.get("orbit", 0.0)),
	]
	var abs_path := ProjectSettings.globalize_path(report_path)
	var f := FileAccess.open(report_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(report, "\t"))
		f.close()
	print("[BENCH] COMPLETE path=%s stages=%d" % [abs_path, _results.size()])
	benchmark_finished.emit(report)
