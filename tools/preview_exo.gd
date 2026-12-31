extends SceneTree
## Lightweight standalone visual preview for the exoskeleton + pilot assembly + all 5 FPV tools.
## Does NOT load hold.tscn, atrium.tscn, UI, audio, AI, or save menus.
## Run: /Users/deepak/Applications/Godot.app/Contents/MacOS/Godot --path game --resolution 800x520 -s ../tools/preview_exo.gd

const OUT_DIR := "/Users/deepak/.gemini/antigravity/brain/54df3c61-32a0-4cca-bd76-51760cf10a08/scratch"
const TOOL_IDS := ["exo_tool_hand", "exo_tool_drill", "exo_tool_pincer", "exo_tool_welder", "exo_tool_cutter"]
var _frames := 0
var _stage := 0
var _cam: Camera3D
var _exo: Node3D
var _pilot: Node3D
var _cockpit: Node3D
var _fpv_tools: Array[Node3D] = []

func _load_glb(id: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var path := ProjectSettings.globalize_path("res://") + "../art/" + id + "/" + id + ".glb"
	if doc.append_from_file(path, state) != OK:
		push_error("Failed to load " + path)
		return null
	return doc.generate_scene(state)

func _build_cockpit(parent: Node3D) -> Node3D:
	var frame := Node3D.new()
	parent.add_child(frame)
	var cage_mat := StandardMaterial3D.new()
	cage_mat.albedo_color = Color(0.16, 0.17, 0.19)
	cage_mat.metallic = 0.78
	cage_mat.roughness = 0.42
	var amber_mat := StandardMaterial3D.new()
	amber_mat.albedo_color = Color(0.88, 0.56, 0.10)
	amber_mat.metallic = 0.25
	amber_mat.roughness = 0.34
	var bars := [
		[Vector3(0.0, 0.31, -0.44), Vector3(0.76, 0.032, 0.035), Vector3.ZERO, cage_mat],
		[Vector3(0.0, 0.292, -0.43), Vector3(0.18, 0.016, 0.022), Vector3.ZERO, amber_mat],
		[Vector3(-0.37, 0.02, -0.42), Vector3(0.028, 0.60, 0.032), Vector3(0.0, 0.0, -0.10), cage_mat],
		[Vector3(0.37, 0.02, -0.42), Vector3(0.028, 0.60, 0.032), Vector3(0.0, 0.0, 0.10), cage_mat],
		[Vector3(0.0, -0.275, -0.40), Vector3(0.68, 0.028, 0.042), Vector3(0.18, 0.0, 0.0), cage_mat],
		[Vector3(-0.22, -0.255, -0.39), Vector3(0.09, 0.014, 0.018), Vector3(0.18, 0.0, 0.0), amber_mat],
		[Vector3(0.22, -0.255, -0.39), Vector3(0.09, 0.014, 0.018), Vector3(0.18, 0.0, 0.0), amber_mat],
	]
	for b in bars:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = b[1]
		mi.mesh = box
		mi.material_override = b[3]
		mi.position = b[0]
		mi.rotation = b[2]
		frame.add_child(mi)
	var fpv_mount := Node3D.new()
	fpv_mount.position = Vector3(0.40, -0.30, -0.52)
	fpv_mount.rotation = Vector3(-0.08, PI + 0.22, 0.0)
	frame.add_child(fpv_mount)
	for tool_id in TOOL_IDS:
		var t := _load_glb(tool_id)
		if t != null:
			t.scale = Vector3.ONE * 0.85
			t.visible = false
			fpv_mount.add_child(t)
			_fpv_tools.append(t)
	return frame

func _initialize():
	var stage_root := Node3D.new()
	root.add_child(stage_root)

	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.10, 0.14, 0.19)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.76, 0.84, 0.94)
	env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	we.environment = env
	stage_root.add_child(we)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42, 32, 0)
	key.light_energy = 2.1
	stage_root.add_child(key)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-18, -145, 0)
	fill.light_energy = 0.8
	stage_root.add_child(fill)

	var floor_mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(10, 10)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.16, 0.19, 0.24)
	fmat.roughness = 0.62
	plane.material = fmat
	floor_mi.mesh = plane
	stage_root.add_child(floor_mi)

	_exo = _load_glb("exoskeleton")
	if _exo != null:
		_exo.scale = Vector3(1.18, 1.12, 1.18)
		_exo.position = Vector3(0.0, 0.0, -0.04)
		stage_root.add_child(_exo)
		for clutter_name in ["Tool_MagGrapple", "Tool_RotaryCutter", "Tool_WelderArm", "Tool_ForearmShield"]:
			var cn := _exo.find_child(clutter_name, true, false) as Node3D
			if cn != null:
				cn.visible = false
		var hand_r := _exo.find_child("Hand_R", true, false) as Node3D
		if hand_r != null:
			hand_r.visible = false
		var forearm_r := _exo.find_child("Forearm_R", true, false) as Node3D
		var tool_hand := _load_glb("exo_tool_hand")
		if forearm_r != null and tool_hand != null:
			tool_hand.position = Vector3(0.02, -0.25, 0.19)
			tool_hand.rotation.x = 0.558
			forearm_r.add_child(tool_hand)

	_pilot = _load_glb("orbital_operative")
	if _pilot != null:
		_pilot.scale = Vector3(0.84, 0.88, 0.84)
		stage_root.add_child(_pilot)

	_cam = Camera3D.new()
	_cam.fov = 70.0
	stage_root.add_child(_cam)
	_cam.look_at_from_position(Vector3(1.25, 1.55, 2.55), Vector3(0.0, 1.05, 0.0), Vector3.UP)
	_cockpit = _build_cockpit(_cam)
	_cockpit.visible = false

func _process(_dt: float) -> bool:
	_frames += 1
	if _stage == 0 and _frames >= 4:
		var img := root.get_texture().get_image()
		img.save_png(OUT_DIR + "/exo_preview_3p.png")
		print("SAVED exo_preview_3p.png")
		if _exo != null:
			_exo.visible = false
		if _pilot != null:
			_pilot.visible = false
		_cockpit.visible = true
		_cam.position = Vector3(0.0, 1.58, 0.0)
		_cam.rotation = Vector3.ZERO
		_stage = 1
		_frames = 0
		return false
	if _stage >= 1 and _stage <= TOOL_IDS.size():
		var idx := _stage - 1
		if _frames == 1:
			for i in _fpv_tools.size():
				_fpv_tools[i].visible = (i == idx)
		if _frames >= 3:
			var label_name: String = TOOL_IDS[idx].replace("exo_tool_", "")
			root.get_texture().get_image().save_png(OUT_DIR + "/exo_fpv_" + label_name + ".png")
			print("SAVED exo_fpv_" + label_name + ".png")
			_stage += 1
			_frames = 0
		return false
	if _stage > TOOL_IDS.size():
		quit(0)
		return true
	return false
