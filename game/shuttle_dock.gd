extends Node3D

signal return_requested
signal board_changed(is_boarded: bool)
signal save_requested

const Art := preload("res://art_model.gd")
const Flight := preload("res://shuttle_flight.gd")
const Course := preload("res://shuttle_course.gd")
const ShipCatalog := preload("res://ship_catalog.gd")
const Encounters := preload("res://orbital_encounters.gd")

const STEEL := Color("263d4b")
const DEEP := Color("101f2a")
const PEARL := Color("c5d2d6")
const CYAN := Color("69dbe6")
const AMBER := Color("f19c52")
const GREEN := Color("5ef2a8")
const PLAYER_SPEED := 4.0
const BOARD_DISTANCE := 4.2
const COCKPIT_BASE_POS := Vector3(0.0, 1.38, -0.52)

var pilot: CharacterBody3D
var view: Camera3D
var owns_pilot := false
var embedded := false
var shuttle
var course
var encounters
var pending_station_breach := false
var home_node: Node3D
var home := Transform3D.IDENTITY
var boarded := false
var touch_mode := OS.has_feature("mobile") or "--touch" in OS.get_cmdline_user_args()
var held_keys := {}
var dock_had_key_input := false
var walk_axis := Vector2.ZERO
var look_pitch := 0.0
var ui_layer: CanvasLayer
var guide_card: PanelContainer
var guide_header: Label
var status_label: Label
var buttons_box: HBoxContainer
var action_button: Button
var launch_button: Button
var exit_button: Button
var walk_pad: Control
var look_pad: Control
var touch_walk := Vector2.ZERO
var touch_look := Vector2.ZERO
var input_hint := ""

# Tier 1 + Tier 2 visual & mechanical handles
var canopy_node: Node3D
var canopy_base_pos := Vector3.ZERO
var canopy_base_rot := Vector3.ZERO
var canopy_open := 1.0
var active_ship_id := ShipCatalog.DEFAULT_SHIP
var active_turret_id := ShipCatalog.DEFAULT_TURRET
var cockpit_base_pos := COCKPIT_BASE_POS
var turret_mounts: Array[Dictionary] = []
var turret_recoil := 0.0
var cockpit_cam: Camera3D
var chase_cam: Camera3D
var dock_sun: DirectionalLight3D
var graphics_prefs := {"preset": "balanced", "msaa": 1, "render_scale": 0.90, "shadows": "orbital"}
var funnel_mats := {"amber": [], "cyan": [], "port": [], "stbd": []}
var cockpit_cam_offset := Vector3.ZERO
var cockpit_cam_roll := 0.0
var mfd_left: Label3D
var mfd_center: Label3D
var mfd_right: Label3D
var control_stick: Node3D
var control_stick_base_rot := Vector3.ZERO
var throttle_lever: Node3D
var throttle_lever_base_rot := Vector3.ZERO
var satellite_dish: Node3D
var asteroid_nodes: Array[Node3D] = []
var asteroid_speeds: Array[Vector3] = []
var plume_pivots: Array[Node3D] = []
var plume_mats: Array[StandardMaterial3D] = []
var bay_door_left: StaticBody3D
var bay_door_right: StaticBody3D
var bay_door_open := 0.0
var bay_doors_target := 0.0
var beacon_mats: Array[StandardMaterial3D] = []
var collar_light_mats: Array[StandardMaterial3D] = []
var collar_light_bases: Array[float] = []
var beacon_phase := 0.0
var space_dust: MultiMeshInstance3D
var dust_offsets: Array[Vector3] = []
var audio_clips := {}
var engine_loop: AudioStreamPlayer
var sfx_players: Array[AudioStreamPlayer] = []
var last_impact_time := -1.0
var dock_clock := 0.0
var stuck_timer := 0.0
var station_ring_node: Node3D
var voice_coach
var owns_voice_coach := false
var last_spoken_line := ""

class WalkPad extends Control:
	signal axis_changed(value: Vector2)
	var finger := -1
	var axis := Vector2.ZERO
	var tint := Color("64dce3")

	func _ready():
		mouse_filter = Control.MOUSE_FILTER_STOP
		queue_redraw()

	func _draw():
		var center := size*.5
		var radius := minf(size.x,size.y)*.42
		var bg := Color(.035,.11,.16,.68)
		draw_circle(center,radius,bg)
		draw_arc(center,radius,0.0,TAU,40,tint,.025*radius,true)
		draw_circle(center+axis*radius*.58,radius*.2,Color(tint.r,tint.g,tint.b,.92))

	func _set_axis(at: Vector2):
		var radius := minf(size.x,size.y)*.42
		axis = ((at-size*.5)/maxf(radius,1.0)).limit_length(1.0)
		axis_changed.emit(axis)
		queue_redraw()

	func _gui_input(event):
		if event is InputEventScreenTouch:
			if event.pressed and finger<0:
				finger = event.index
				_set_axis(event.position)
				accept_event()
			elif not event.pressed and finger==event.index:
				finger = -1
				_set_axis(size*.5)
				accept_event()
		elif event is InputEventScreenDrag and finger==event.index:
			_set_axis(event.position)
			accept_event()
		elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
			if event.pressed and finger<0:
				finger = -2
				_set_axis(event.position)
				accept_event()
			elif not event.pressed and finger==-2:
				finger = -1
				_set_axis(size*.5)
				accept_event()
		elif event is InputEventMouseMotion and finger==-2:
			_set_axis(event.position)

func _ready():
	name = "ShuttleDock"
	_build_environment()
	if not embedded:
		if pilot == null:
			_bind_existing_operator()
		if pilot == null:
			_create_test_operator()
		else:
			pilot.global_position = to_global(Vector3(0,0.02,16.0))
			pilot.rotation = Vector3.ZERO
			pilot.velocity = Vector3.ZERO
			pilot.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
			pilot.floor_snap_length = .18
			pilot.safe_margin = .06
			pilot.visible = true
			pilot.collision_layer = 1
			pilot.collision_mask = 1
			look_pitch = 0.0
			_sync_view()
	_build_shuttle()
	course = Course.new()
	course.name = "FlightCourse"
	add_child(course)
	course.setup(self)
	encounters = Encounters.new()
	encounters.name = "OrbitalEncounters"
	add_child(encounters)
	encounters.setup(self)
	if voice_coach == null:
		voice_coach = preload("res://station_audio.gd").new()
		voice_coach.name = "FlightVoiceCoach"
		add_child(voice_coach)
		owns_voice_coach = true
	_build_audio()
	_build_ui()
	_refresh_ui()

func _exit_tree():
	if is_instance_valid(voice_coach):
		voice_coach.stop()
	if is_instance_valid(engine_loop):
		engine_loop.stop()
	for p in sfx_players:
		if is_instance_valid(p):
			p.stop()

func _apply_material_to_subtree(node: Node, mat: Material):
	if node == null:
		return
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = mat

func speak_guide(line: String, force := false):
	var clean := line.strip_edges()
	if clean.is_empty():
		return
	if not force and clean == last_spoken_line:
		return
	last_spoken_line = clean
	var voice_on: bool = shuttle != null and bool(shuttle.control_prefs.get("voice_tutorial", true))
	if boarded and voice_on and is_instance_valid(voice_coach):
		voice_coach.speak(clean, 0)

func _on_voice_tutorial_changed(enabled: bool):
	if not enabled and is_instance_valid(voice_coach):
		voice_coach.stop()
	_refresh_ui()

func _load_planet_texture(stem: String, ext: String) -> ImageTexture:
	var path := "res://planet_%s.bytes" % stem
	if not FileAccess.file_exists(path):
		path = ProjectSettings.globalize_path("res://").path_join("../art/planets/%s.%s" % [stem, ext]).simplify_path()
	if not FileAccess.file_exists(path):
		return null
	var data := FileAccess.get_file_as_bytes(path)
	if data.is_empty():
		return null
	var img := Image.new()
	var err: int = img.load_png_from_buffer(data) if ext == "png" else img.load_jpg_from_buffer(data)
	if err != OK or img.is_empty():
		push_warning("Failed decoding planet map %s (err %d)" % [path, err])
		return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

const EARTH_SHADER := """
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
uniform vec3 sun_dir = vec3(0.74, 0.40, 0.54);
uniform float cloud_phase = 0.0;
uniform bool use_textures = false;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D clouds_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D night_tex : source_color, filter_linear_mipmap, repeat_enable;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float noise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash3(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash3(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash3(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash3(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash3(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash3(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash3(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash3(i + vec3(1.0, 1.0, 1.0));
	return mix(mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
	           mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y), f.z);
}
float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise3(p);
		p *= 2.05;
		a *= 0.5;
	}
	return v;
}
varying vec3 obj_normal;
void vertex() {
	obj_normal = normalize(NORMAL);
}
void fragment() {
	vec3 n_local = normalize(obj_normal);
	vec3 wn = normalize(NORMAL);
	vec3 view_dir = normalize(VIEW);
	vec3 sdir = normalize((VIEW_MATRIX * vec4(normalize(sun_dir), 0.0)).xyz);
	float ndl = dot(wn, sdir);
	float day = smoothstep(-0.12, 0.22, ndl);
	float rim = pow(clamp(1.0 - max(dot(wn, view_dir), 0.0), 0.0, 1.0), 3.4);

	vec3 col;
	float clouds = 0.0;
	float ocean_mask = 0.0;
	vec3 night_glow = vec3(0.0);
	float land_mask = 0.5;

	if (use_textures) {
		vec2 eq_uv = vec2(atan(n_local.x, n_local.z) / (2.0 * PI) + 0.5, asin(clamp(n_local.y, -1.0, 1.0)) / -PI + 0.5);
		vec3 surf = texture(albedo_tex, eq_uv).rgb;
		vec4 cl = texture(clouds_tex, eq_uv + vec2(TIME * 0.0025 + cloud_phase * 0.01, 0.0));
		clouds = clamp(cl.a, 0.0, 1.0);
		col = mix(surf, cl.rgb, clouds * 0.88);
		ocean_mask = clamp((surf.b - max(surf.r, surf.g) * 0.82) * 4.5, 0.0, 1.0) * (1.0 - clouds);
		land_mask = 1.0 - ocean_mask;
		vec3 lights = texture(night_tex, eq_uv).rgb;
		night_glow = lights * (1.0 - day) * (1.0 - clouds * 0.72) * 1.15;
	} else {
		float cont = fbm(n_local * 2.8 + vec3(1.4, 0.2, 3.1));
		float polar = smoothstep(0.68, 0.86, abs(n_local.y) + (cont - 0.5) * 0.22);
		land_mask = smoothstep(0.50, 0.535, cont);
		float shallow = smoothstep(0.42, 0.50, cont);
		vec3 ocean = mix(vec3(0.03, 0.14, 0.36), vec3(0.08, 0.36, 0.58), shallow);
		vec3 land = mix(vec3(0.11, 0.34, 0.14), vec3(0.48, 0.41, 0.26), smoothstep(0.56, 0.72, cont));
		vec3 surf = mix(ocean, land, land_mask);
		surf = mix(surf, vec3(0.86, 0.91, 0.95), polar);
		vec3 cp = n_local * 3.8 + vec3(cloud_phase * 0.04, 0.0, cloud_phase * 0.02);
		clouds = smoothstep(0.54, 0.74, fbm(cp));
		col = mix(surf, vec3(0.92, 0.96, 1.0), clouds * 0.72);
		ocean_mask = (1.0 - land_mask) * (1.0 - polar) * (1.0 - clouds);
		float city = smoothstep(0.56, 0.72, fbm(n_local * 14.0)) * land_mask * (1.0 - polar) * (1.0 - clouds);
		night_glow = vec3(1.0, 0.72, 0.32) * city * 0.65 * (1.0 - day);
	}

	vec3 half_v = normalize(sdir + view_dir);
	float glint = pow(max(dot(wn, half_v), 0.0), 48.0) * ocean_mask * day * 0.65;
	vec3 atmos_rim = vec3(0.24, 0.66, 1.0) * rim * (0.28 + 0.72 * max(ndl + 0.25, 0.0));

	ALBEDO = col * (0.045 + 0.955 * day);
	EMISSION = night_glow + atmos_rim + vec3(0.95, 0.92, 0.84) * glint;
	ROUGHNESS = mix(0.24, 0.86, max(land_mask, clouds));
	METALLIC = 0.02;
}
"""

const ATMOS_SHADER := """
shader_type spatial;
render_mode blend_add, cull_front, depth_draw_never, unshaded;
uniform vec3 sun_dir = vec3(0.74, 0.40, 0.54);
void fragment() {
	vec3 wn = -normalize(NORMAL);
	float ndv = clamp(dot(wn, normalize(VIEW)), 0.0, 1.0);
	float glow = pow(clamp(1.0 - ndv, 0.0, 1.0), 2.8);
	vec3 sdir = normalize((VIEW_MATRIX * vec4(normalize(sun_dir), 0.0)).xyz);
	float lit = smoothstep(-0.35, 0.45, dot(wn, sdir));
	ALBEDO = vec3(0.26, 0.68, 1.0);
	ALPHA = glow * (0.12 + 0.48 * lit);
}
"""

const MOON_SHADER := """
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
uniform vec3 sun_dir = vec3(0.74, 0.40, 0.54);
uniform bool use_textures = false;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D bump_tex : hint_default_black, filter_linear_mipmap, repeat_enable;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.3, 0.1, 0.5));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float noise3(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1,0,0)), f.x),
	               mix(hash3(i + vec3(0,1,0)), hash3(i + vec3(1,1,0)), f.x), f.y),
	           mix(mix(hash3(i + vec3(0,0,1)), hash3(i + vec3(1,0,1)), f.x),
	               mix(hash3(i + vec3(0,1,1)), hash3(i + vec3(1,1,1)), f.x), f.y), f.z);
}
varying vec3 obj_normal;
void vertex() {
	obj_normal = normalize(NORMAL);
}
void fragment() {
	vec3 p = normalize(obj_normal);
	vec3 wn = normalize(NORMAL);
	vec3 albedo;
	if (use_textures) {
		vec2 eq_uv = vec2(atan(p.x, p.z) / (2.0 * PI) + 0.5, asin(clamp(p.y, -1.0, 1.0)) / -PI + 0.5);
		albedo = texture(albedo_tex, eq_uv).rgb;
		vec2 eps = 1.0 / vec2(textureSize(bump_tex, 0));
		float hL = texture(bump_tex, eq_uv - vec2(eps.x, 0.0)).r;
		float hR = texture(bump_tex, eq_uv + vec2(eps.x, 0.0)).r;
		float hD = texture(bump_tex, eq_uv - vec2(0.0, eps.y)).r;
		float hU = texture(bump_tex, eq_uv + vec2(0.0, eps.y)).r;
		vec3 t_view = normalize(cross(vec3(0.0, 1.0, 0.0), wn) + vec3(0.001, 0.0, 0.0));
		vec3 b_view = normalize(cross(wn, t_view));
		wn = normalize(wn + t_view * ((hL - hR) * 2.4) + b_view * ((hU - hD) * 2.4));
		NORMAL = wn;
	} else {
		float maria = smoothstep(0.42, 0.62, noise3(p * 3.1 + vec3(2.0)) * 0.7 + noise3(p * 6.5) * 0.3);
		float craters = smoothstep(0.18, 0.28, abs(noise3(p * 11.0) - 0.5)) * 0.16;
		float micro = (noise3(p * 26.0) - 0.5) * 0.10;
		albedo = mix(vec3(0.28, 0.27, 0.26), vec3(0.72, 0.69, 0.65), maria) + vec3(craters + micro - 0.08);
	}
	vec3 sdir = normalize((VIEW_MATRIX * vec4(normalize(sun_dir), 0.0)).xyz);
	float day = smoothstep(-0.08, 0.20, dot(wn, sdir));
	ALBEDO = clamp(albedo, vec3(0.08), vec3(0.92)) * (0.04 + 0.96 * day);
	ROUGHNESS = 0.94;
	METALLIC = 0.0;
}
"""

const HULL_EXTERIOR_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform vec3 base_tint = vec3(0.20, 0.27, 0.34);
varying vec3 world_pos;
varying vec3 world_nrm;
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 an = abs(world_nrm);
	vec2 uv = (an.x > an.y && an.x > an.z) ? world_pos.zy : ((an.y > an.z) ? world_pos.xz : world_pos.xy);
	vec2 p_big = uv / 3.0;
	vec2 g_big = abs(fract(p_big - 0.5) - 0.5) / max(fwidth(p_big), vec2(0.002));
	float seam_big = 1.0 - smoothstep(0.5, 1.8, min(g_big.x, g_big.y));
	vec2 p_sub = uv / 1.0;
	vec2 g_sub = abs(fract(p_sub - 0.5) - 0.5) / max(fwidth(p_sub), vec2(0.002));
	float seam_sub = 1.0 - smoothstep(0.4, 1.5, min(g_sub.x, g_sub.y));
	float id = hash21(floor(p_big));
	vec3 col = base_tint * (0.86 + 0.28 * id);
	col = mix(col, base_tint * 0.42, max(seam_big * 0.85, seam_sub * 0.38));
	float rivet = 1.0 - smoothstep(0.06, 0.14, length(fract(uv * 2.0) - 0.5));
	col *= 1.0 - rivet * 0.06;
	ALBEDO = col;
	METALLIC = 0.54 + 0.12 * id;
	ROUGHNESS = clamp(0.42 - 0.12 * id + seam_big * 0.22, 0.24, 0.72);
}
"""

func apply_graphics_settings(gfx: Dictionary) -> void:
	graphics_prefs = gfx.duplicate(true)
	_sync_dock_sun()

func _sync_dock_sun() -> void:
	if not is_instance_valid(dock_sun):
		return
	var sh: String = str(graphics_prefs.get("shadows", "orbital"))
	if sh == "off":
		dock_sun.shadow_enabled = false
		return
	dock_sun.shadow_enabled = true
	var is_free: bool = shuttle != null and shuttle.flight_mode == Flight.FlightMode.FREE
	if sh == "orbital":
		dock_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		dock_sun.directional_shadow_max_distance = 380.0 if is_free else 75.0
	else:
		dock_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		dock_sun.directional_shadow_max_distance = 70.0

func _hull_mat(tint: Color) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = HULL_EXTERIOR_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("base_tint", Vector3(tint.r, tint.g, tint.b))
	return m

func _apply_hull_shader(node: Node, tint: Color):
	if node == null:
		return
	var mat := _hull_mat(tint)
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for child in node.get_children():
		if child is MeshInstance3D:
			(child as MeshInstance3D).material_override = mat

func build_space_environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color("02050c")
	mat.sky_horizon_color = Color("08162a")
	mat.ground_horizon_color = Color("071324")
	mat.ground_bottom_color = Color("02050b")
	mat.sun_angle_max = 1.6
	mat.sun_curve = 0.08
	sky.sky_material = mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.55
	env.ambient_light_color = Color("5a8db8")
	env.ambient_light_energy = 0.24
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.12
	env.glow_hdr_threshold = 1.15
	return env

const HANGAR_FLOOR_SHADER := """
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
varying vec3 local_pos;
void vertex() {
	local_pos = VERTEX;
}
void fragment() {
	float x = local_pos.x;
	float z_w = local_pos.z + 1.0;

	// Deep industrial slate-graphite epoxy/steel deck with subtle panel seams & anti-slip grit.
	vec3 base = vec3(0.085, 0.120, 0.155);
	vec2 tile = fract(vec2(x, z_w) * 0.5);
	float seam = smoothstep(0.018, 0.0, min(tile.x, 1.0 - tile.x)) + smoothstep(0.018, 0.0, min(tile.y, 1.0 - tile.y));
	seam = clamp(seam, 0.0, 1.0);
	float grit = fract(sin(dot(floor(vec2(x, z_w) * 28.0), vec2(12.9898, 78.233))) * 43758.5453) * 0.018;
	vec3 col = base * (1.0 - seam * 0.35) + vec3(grit);
	float rough = 0.60 + seam * 0.15;
	float metal = 0.26 * (1.0 - seam * 0.5);

	// Darker recessed landing mat inside BAY 01 parking box.
	if (abs(x) < 4.3 && z_w > -14.2 && z_w < -2.8) {
		col = mix(vec3(0.055, 0.072, 0.088), col, 0.22);
		float grid = smoothstep(0.03, 0.0, abs(fract(x * 1.0) - 0.5)) + smoothstep(0.03, 0.0, abs(fract(z_w * 1.0) - 0.5));
		col *= 1.0 - clamp(grid, 0.0, 1.0) * 0.22;
		rough = 0.72;
		metal = 0.18;
	}

	// Painted side pedestrian safety walkways with amber edge stripes.
	if (abs(x) > 5.4 && abs(x) < 7.6 && z_w > -18.0 && z_w < 17.5) {
		col = vec3(0.115, 0.165, 0.195);
		rough = 0.70;
		metal = 0.14;
		if (abs(x) < 5.56 || abs(x) > 7.44) {
			col = vec3(0.76, 0.52, 0.14);
			rough = 0.72;
			metal = 0.05;
		}
	}

	// Bold yellow/black diagonal 45-degree hazard apron in front of Bay 01 blast doors.
	if (z_w > -22.6 && z_w < -19.8 && abs(x) < 6.4) {
		float stripe = step(0.5, fract((x + z_w) * 0.85));
		col = mix(vec3(0.06, 0.06, 0.065), vec3(0.84, 0.56, 0.12), stripe);
		rough = 0.72;
		metal = 0.05;
	}

	// Amber-framed BAY 01 shuttle parking perimeter line.
	float on_pad_x = step(abs(abs(x) - 4.35), 0.12) * step(-14.37, z_w) * step(z_w, -2.63);
	float on_pad_z = step(abs(z_w + 14.25), 0.12) * step(abs(x), 4.47) + step(abs(z_w + 2.75), 0.12) * step(abs(x), 4.47);
	float pad_line = clamp(on_pad_x + on_pad_z, 0.0, 1.0);

	// Dashed launch centerline leading from BAY 01 to blast doors.
	float dash = step(0.45, fract(z_w * 0.65));
	float center_line = step(abs(x), 0.16) * step(-19.6, z_w) * step(z_w, -14.4) * dash;

	float paint_amber = clamp(pad_line + center_line, 0.0, 1.0);
	col = mix(col, vec3(0.86, 0.58, 0.14), paint_amber);
	rough = mix(rough, 0.72, paint_amber);
	metal = mix(metal, 0.04, paint_amber);

	// Painted cyan/slate circular staging ring around return teleporter pad at (0, 18.2).
	float tr = length(vec2(x, z_w - 18.2));
	if (tr > 1.35 && tr < 1.55) {
		col = vec3(0.18, 0.68, 0.76);
		rough = 0.58;
		metal = 0.10;
	} else if (tr >= 1.55 && tr < 1.72) {
		col = vec3(0.11, 0.16, 0.21);
		rough = 0.72;
		metal = 0.12;
	}

	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
}
"""

func _collect_cyan_materials(node: Node, out: Array[StandardMaterial3D]):
	if node == null:
		return
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var mesh_inst := mi as MeshInstance3D
		if mesh_inst.mesh == null:
			continue
		for si in mesh_inst.mesh.get_surface_count():
			var mat := mesh_inst.get_active_material(si) as StandardMaterial3D
			if mat != null and (mat.resource_name.contains("CyanEnergy") or String(node.name) == "PadRing"):
				var dup := mat.duplicate() as StandardMaterial3D
				dup.emission_enabled = true
				dup.albedo_color = Color("5ef2ff")
				dup.emission = Color("4ce4f6")
				mesh_inst.set_surface_override_material(si, dup)
				out.append(dup)
	if node is MeshInstance3D:
		var self_mi := node as MeshInstance3D
		if self_mi.mesh != null:
			for si in self_mi.mesh.get_surface_count():
				var mat := self_mi.get_active_material(si) as StandardMaterial3D
				if mat != null and (mat.resource_name.contains("CyanEnergy") or String(node.name) == "PadRing"):
					var dup := mat.duplicate() as StandardMaterial3D
					dup.emission_enabled = true
					dup.albedo_color = Color("5ef2ff")
					dup.emission = Color("4ce4f6")
					self_mi.set_surface_override_material(si, dup)
					out.append(dup)

func _build_return_terminal():
	var term := Node3D.new()
	term.name = "ReturnTerminal"
	term.position = Vector3(0.0, 0.0, 18.2)
	term.rotation.y = PI
	var model: Node3D = Art.load_scene("teleport_terminal")
	if model != null:
		term.add_child(model)
		_collect_cyan_materials(model.find_child("PadRing", true, false), beacon_mats)
		_collect_cyan_materials(model.find_child("EmitterCore", true, false), beacon_mats)
	else:
		for side in [-1, 1]:
			_box("StationEntry", Vector3(side * 2.55, 1.8, 18.8), Vector3(.28, 3.6, .5), CYAN, true, true)
		_box("StationEntryHeader", Vector3(0, 3.65, 18.8), Vector3(5.4, .28, .5), CYAN, true, true)
	# Rear arch and side podium colliders leave the circular pad open to step onto.
	for spec in [[Vector3(0.0, 1.45, -0.80), Vector3(1.9, 2.9, 0.34)], [Vector3(0.93, 0.60, 0.45), Vector3(0.42, 1.2, 0.42)]]:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 1
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = spec[1]
		col.shape = box
		col.position = spec[0]
		body.add_child(col)
		term.add_child(body)
	add_child(term)

func _build_environment():
	var existing_envs := get_tree().root.find_children("*","WorldEnvironment",true,false)
	if existing_envs.is_empty():
		var world := WorldEnvironment.new()
		world.name = "DockEnvironment"
		world.environment = build_space_environment()
		add_child(world)

	# Dedicated raking sunlight + subtle Earthshine fill for sharp metallic form contrast.
	var sun := DirectionalLight3D.new()
	sun.name = "DockSun"
	sun.rotation_degrees = Vector3(-24.0, -125.0, 0.0)
	sun.light_color = Color("fff6e6")
	sun.light_energy = 2.65
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 75.0
	add_child(sun)
	dock_sun = sun

	var earth_fill := DirectionalLight3D.new()
	earth_fill.name = "EarthshineLight"
	earth_fill.rotation_degrees = Vector3(28.0, 35.0, 0.0)
	earth_fill.light_color = Color("5cb2ff")
	earth_fill.light_energy = 0.44
	earth_fill.shadow_enabled = false
	add_child(earth_fill)

	for z in [11.0, 0.0, -11.0]:
		var light := OmniLight3D.new()
		light.name = "ConcourseLight"
		light.position = Vector3(0.0, 5.3, z)
		light.omni_range = 16.0
		light.light_color = Color("bddff2")
		light.light_energy = 1.15
		add_child(light)
	var bay_nose_light := OmniLight3D.new()
	bay_nose_light.name = "BayNoseLight"
	bay_nose_light.position = Vector3(0.0, 5.2, -14.5)
	bay_nose_light.omni_range = 14.0
	bay_nose_light.light_color = Color("ffd8a8")
	bay_nose_light.light_energy = 0.85
	add_child(bay_nose_light)

	var floor_body := _box("ConcourseFloor",Vector3(0,-0.22,1),Vector3(18,0.44,48),Color("1b252e"),true)
	var floor_mesh: MeshInstance3D = null
	for child in floor_body.get_children():
		if child is MeshInstance3D:
			floor_mesh = child as MeshInstance3D
			break
	if floor_mesh != null:
		var fl_sh := Shader.new()
		fl_sh.code = HANGAR_FLOOR_SHADER
		var fl_mat := ShaderMaterial.new()
		fl_mat.shader = fl_sh
		floor_mesh.material_override = fl_mat
	_apply_hull_shader(_box("LeftBulkhead",Vector3(-9,2.9,1),Vector3(.35,5.8,48),STEEL,true), Color("243642"))
	_apply_hull_shader(_box("RightBulkhead",Vector3(9,2.9,1),Vector3(.35,5.8,48),STEEL,true), Color("243642"))
	_apply_hull_shader(_box("Ceiling",Vector3(0,5.95,1),Vector3(18,.30,48),DEEP,true), Color("162430"))
	_build_return_terminal()

	# Fixed left/right piers leave a 12 m wide, 5.8 m tall launch aperture at z = -23.
	for side in [-1,1]:
		_apply_hull_shader(_box("BayPier",Vector3(side*7.5,2.9,-23.0),Vector3(3.0,5.8,0.5),STEEL,true), Color("2c414f"))
		var glass_mat := StandardMaterial3D.new()
		glass_mat.albedo_color = Color(.16,.65,.78,.16)
		glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass_mat.metallic = .15
		glass_mat.roughness = .14
		var pane := MeshInstance3D.new()
		pane.name = "ObservationGlass"
		var glass := BoxMesh.new()
		glass.size = Vector3(2.2,2.8,.08)
		pane.mesh = glass
		pane.position = Vector3(side*7.35,2.2,-22.68)
		pane.material_override = glass_mat
		add_child(pane)
		_box("WindowMullion",Vector3(side*6.05,2.9,-22.65),Vector3(.24,5.8,.56),CYAN,false,true)
	_box("BayHeader",Vector3(0,5.68,-22.65),Vector3(12.6,.26,.56),CYAN,false,true)

	# Unmistakable exterior docking collar & asymmetric "UP" architecture (authored hangar_collar GLB with procedural fallback).
	var collar_model: Node3D = Art.load_scene("hangar_collar")
	collar_light_mats.clear()
	collar_light_bases.clear()
	var ext_sign := Label3D.new()
	ext_sign.name = "BayExteriorSign"
	ext_sign.text = "BAY 01  ▲  UP"
	ext_sign.font_size = 140
	ext_sign.pixel_size = 0.012
	ext_sign.modulate = Color("86f4ff")
	ext_sign.rotation.y = PI
	if collar_model != null:
		collar_model.name = "BayHangarCollar"
		collar_model.position = Vector3(0.0, 2.9, -25.15)
		collar_model.rotation.y = PI
		add_child(collar_model)
		ext_sign.position = Vector3(0.0, 7.62, -29.18)
		add_child(ext_sign)
		var cl_node := collar_model.find_child("CollarLights", true, false)
		if cl_node != null:
			var seen_mats := {}
			var queue: Array[Node] = [cl_node]
			while not queue.is_empty():
				var n: Node = queue.pop_back()
				if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
					var mi := n as MeshInstance3D
					if mi.material_override is StandardMaterial3D:
						var src := mi.material_override as StandardMaterial3D
						if not seen_mats.has(src):
							var dup := src.duplicate() as StandardMaterial3D
							seen_mats[src] = dup
							if dup.emission_enabled:
								collar_light_mats.append(dup)
								collar_light_bases.append(dup.emission_energy_multiplier)
						mi.material_override = seen_mats[src]
					else:
						for si in mi.mesh.get_surface_count():
							var sm := mi.get_active_material(si)
							if sm is StandardMaterial3D:
								if not seen_mats.has(sm):
									var dup := (sm as StandardMaterial3D).duplicate() as StandardMaterial3D
									seen_mats[sm] = dup
									if dup.emission_enabled:
										collar_light_mats.append(dup)
										collar_light_bases.append(dup.emission_energy_multiplier)
								mi.set_surface_override_material(si, seen_mats[sm])
				for ch in n.get_children():
					queue.append(ch)
	else:
		_apply_hull_shader(_box("BayExteriorGantry", Vector3(0.0, 6.78, -23.8), Vector3(19.0, 1.05, 2.2), STEEL, false), Color("2a3e4d"))
		ext_sign.position = Vector3(0.0, 7.35, -24.95)
		add_child(ext_sign)
		for side in [-1, 1]:
			_box("BayCrownBeacon", Vector3(side * 5.8, 7.15, -24.7), Vector3(0.8, 0.45, 0.45), CYAN, false, true)
		# Projecting lower floor apron lip breaks top/bottom symmetry from far outside.
		_apply_hull_shader(_box("BayApronDeck", Vector3(0.0, -0.25, -26.25), Vector3(18.0, 0.35, 6.5), DEEP, false), Color("23303a"))
		_box("BayApronLip", Vector3(0.0, -0.04, -29.45), Vector3(17.8, 0.14, 0.32), AMBER, false, true)
	# Color-coded exterior portal frame rim: CYAN top (UP), AMBER floor (DOWN), RED port, GREEN starboard.
	_box("PortalRimTop", Vector3(0.0, 5.85, -23.38), Vector3(12.6, 0.32, 0.35), CYAN, false, true)
	_box("PortalRimBottom", Vector3(0.0, 0.08, -23.38), Vector3(12.6, 0.24, 0.35), AMBER, false, true)
	_box("PortalRimPort", Vector3(-6.18, 2.95, -23.38), Vector3(0.32, 5.9, 0.35), Color("ff4b42"), false, true)
	_box("PortalRimStbd", Vector3(6.18, 2.95, -23.38), Vector3(0.32, 5.9, 0.35), GREEN, false, true)

	# Sliding armored hangar blast doors with built-in viewports and hazard stripes.
	bay_door_left = _build_bay_door("BayDoorLeft", -3.0)
	bay_door_right = _build_bay_door("BayDoorRight", 3.0)

	# Floor strips lead through the concourse to the shuttle's side hatch.
	for side in [-1,1]:
		_box("GuideLight",Vector3(side*7.3,.018,1),Vector3(.12,.04,43),CYAN,false,true)
		for z in range(-18,19,4):
			_box("DeckMarker",Vector3(side*3.8,.025,float(z)),Vector3(.85,.05,.12),AMBER,false,true)
		_box("Handrail",Vector3(side*4.65,1.0,-6.0),Vector3(.09,.09,8.0),AMBER,false,true)
		_box("RailPost",Vector3(side*4.65,.5,-9.8),Vector3(.10,1.0,.10),STEEL,false,true)
		_box("RailPost",Vector3(side*4.65,.5,-2.2),Vector3(.10,1.0,.10),STEEL,false,true)

	# Asymmetric 42 m illuminated approach funnel (zero colliders): AMBER floor + arrows, CYAN top arches, RED port / GREEN starboard strobes.
	funnel_mats = {"amber": [], "cyan": [], "port": [], "stbd": []}
	for i in 5:
		var z := -31.0 - float(i) * 9.5
		var span := 5.6 + float(i) * 0.45
		var a_mat := StandardMaterial3D.new()
		a_mat.albedo_color = AMBER
		a_mat.emission_enabled = true
		a_mat.emission = AMBER
		a_mat.emission_energy_multiplier = 1.6
		funnel_mats.amber.append(a_mat)
		var c_mat := StandardMaterial3D.new()
		c_mat.albedo_color = CYAN
		c_mat.emission_enabled = true
		c_mat.emission = CYAN
		c_mat.emission_energy_multiplier = 1.5
		funnel_mats.cyan.append(c_mat)
		var p_mat := StandardMaterial3D.new()
		p_mat.albedo_color = Color("ff4b42")
		p_mat.emission_enabled = true
		p_mat.emission = Color("ff4b42")
		p_mat.emission_energy_multiplier = 1.7
		funnel_mats.port.append(p_mat)
		var s_mat := StandardMaterial3D.new()
		s_mat.albedo_color = GREEN
		s_mat.emission_enabled = true
		s_mat.emission = GREEN
		s_mat.emission_energy_multiplier = 1.7
		funnel_mats.stbd.append(s_mat)

		# Floor AMBER runway strip + inward chevron pointing toward Bay 01 (+Z).
		for side in [-1, 1]:
			var rstrip := MeshInstance3D.new()
			rstrip.name = "ApproachRunwayAmber"
			var rm := BoxMesh.new()
			rm.size = Vector3(1.1, 0.14, 2.2)
			rstrip.mesh = rm
			rstrip.position = Vector3(side * (span * 0.68), 0.08, z)
			rstrip.material_override = a_mat
			add_child(rstrip)
			var chev := MeshInstance3D.new()
			chev.name = "ApproachRunwayChevron"
			var cm := BoxMesh.new()
			cm.size = Vector3(2.2, 0.12, 0.30)
			chev.mesh = cm
			chev.position = Vector3(side * 0.85, 0.08, z + 0.55)
			chev.rotation.y = side * -0.58
			chev.material_override = a_mat
			add_child(chev)
		# Ceiling-only CYAN overhead arch (clearly differentiates UP from DOWN).
		var arch := MeshInstance3D.new()
		arch.name = "ApproachArchCyan"
		var am := BoxMesh.new()
		am.size = Vector3(span * 1.9, 0.24, 0.42)
		arch.mesh = am
		arch.position = Vector3(0.0, 6.05 + float(i) * 0.20, z)
		arch.material_override = c_mat
		add_child(arch)
		for side in [-1, 1]:
			var drop := MeshInstance3D.new()
			drop.name = "ApproachArchDrop"
			var dm := BoxMesh.new()
			dm.size = Vector3(0.22, 1.15, 0.34)
			drop.mesh = dm
			drop.position = Vector3(side * span * 0.95, 5.5 + float(i) * 0.20, z)
			drop.material_override = c_mat
			add_child(drop)
		# Port (RED) and Starboard (GREEN) aviation edge strobes.
		var port_b := MeshInstance3D.new()
		port_b.name = "ApproachNavPort"
		var pbm := BoxMesh.new()
		pbm.size = Vector3(0.38, 0.38, 1.6)
		port_b.mesh = pbm
		port_b.position = Vector3(-span - 0.8, 2.95, z)
		port_b.material_override = p_mat
		add_child(port_b)
		var stbd_b := MeshInstance3D.new()
		stbd_b.name = "ApproachNavStbd"
		stbd_b.mesh = pbm
		stbd_b.position = Vector3(span + 0.8, 2.95, z)
		stbd_b.material_override = s_mat
		add_child(stbd_b)

	var station_sign := Label3D.new()
	station_sign.name = "DockSign"
	station_sign.text = "SHUTTLE DOCK  /  BAY 01"
	station_sign.font_size = 82
	station_sign.modulate = Color("a5eff1")
	station_sign.position = Vector3(0,3.15,12.5)
	add_child(station_sign)
	var view_sign := Label3D.new()
	view_sign.text = "LAUNCH BAY 01  /  EARTH ORBIT"
	view_sign.font_size = 58
	view_sign.modulate = Color("e7a968")
	view_sign.position = Vector3(0,5.1,-21.95)
	view_sign.rotation.y = PI
	add_child(view_sign)
	var entry_sign := Label3D.new()
	entry_sign.text = "RETURN TO ASTERION"
	entry_sign.font_size = 58
	entry_sign.modulate = Color("b7eced")
	entry_sign.position = Vector3(0,2.75,17.9)
	add_child(entry_sign)
	_build_station_exterior()

func _build_bay_door(label: String, x_pos: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = 1
	body.collision_mask = 1
	body.position = Vector3(x_pos, 2.9, -23.0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6.0, 5.8, 0.45)
	shape.shape = box
	body.add_child(shape)

	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.16, 0.62, 0.76, 0.22)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.metallic = 0.2
	glass_mat.roughness = 0.1
	glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var door_model: Node3D = Art.load_scene("bay_door")
	if door_model != null:
		door_model.name = "BayDoorModel"
		door_model.scale = Vector3(1.0, 5.8 / 4.2, 1.0)
		if x_pos > 0.0:
			door_model.rotation.y = PI
		var vp := door_model.find_child("ViewportGlass", true, false)
		if vp != null:
			_apply_material_to_subtree(vp, glass_mat)
		body.add_child(door_model)
		add_child(body)
		return body

	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color("1f323e")
	steel_mat.metallic = 0.55
	steel_mat.roughness = 0.42
	var stripe_mat := StandardMaterial3D.new()
	stripe_mat.albedo_color = AMBER
	stripe_mat.emission_enabled = true
	stripe_mat.emission = AMBER
	stripe_mat.emission_energy_multiplier = 0.9

	# Upper/lower/outer panels around a central clear observation viewport (fallback only).
	for row in [
		[Vector3(0.0, -1.55, 0.0), Vector3(6.0, 1.1, 0.40), steel_mat],
		[Vector3(0.0, 1.65, 0.0), Vector3(6.0, 0.9, 0.40), steel_mat],
		[Vector3(-2.45 if x_pos < 0.0 else 2.45, 0.1, 0.0), Vector3(1.1, 2.2, 0.40), steel_mat],
		[Vector3(2.8 if x_pos < 0.0 else -2.8, 0.1, 0.0), Vector3(0.4, 2.2, 0.40), steel_mat],
		[Vector3(0.35 if x_pos < 0.0 else -0.35, 0.1, 0.0), Vector3(4.5, 2.2, 0.08), glass_mat],
		[Vector3(2.9 if x_pos < 0.0 else -2.9, 0.0, 0.22), Vector3(0.16, 3.6, 0.05), stripe_mat],
		[Vector3(0.0, -1.02, 0.22), Vector3(5.8, 0.10, 0.05), stripe_mat],
	]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = row[1]
		mi.mesh = bm
		mi.position = row[0]
		mi.material_override = row[2]
		body.add_child(mi)
	add_child(body)
	return body

func _build_station_exterior():
	# Deterministic starfield dome with a subtle tilted galactic plane for roll/yaw cues.
	var rng := RandomNumberGenerator.new()
	rng.seed = 8088
	var star_count := 1400
	var star_mm := MultiMesh.new()
	star_mm.transform_format = MultiMesh.TRANSFORM_3D
	star_mm.use_colors = true
	var star_mesh := BoxMesh.new()
	star_mesh.size = Vector3(1.15, 1.15, 1.15)
	var star_mat := StandardMaterial3D.new()
	star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	star_mat.vertex_color_use_as_albedo = true
	star_mesh.material = star_mat
	star_mm.mesh = star_mesh
	star_mm.instance_count = star_count
	var band_tilt := Basis.from_euler(Vector3(0.42, 0.25, -0.55))
	for i in star_count:
		var dir: Vector3
		if i < int(star_count * 0.35):
			var ang := rng.randf_range(0.0, TAU)
			var elev := rng.randfn(0.0, 0.14)
			dir = (band_tilt * Vector3(cos(ang), elev, sin(ang))).normalized()
		else:
			dir = Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
		if dir.length_squared() < 0.1:
			dir = Vector3.FORWARD
		var dist := rng.randf_range(720.0, 880.0)
		var sc := rng.randf_range(0.45, 1.35)
		var t := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sc), dir * dist)
		star_mm.set_instance_transform(i, t)
		var warmth := rng.randf()
		var col := Color(0.90, 0.95, 1.0) if warmth > 0.35 else (Color(1.0, 0.87, 0.70) if warmth > 0.15 else Color(0.70, 0.85, 1.0))
		col = col * rng.randf_range(0.42, 1.0)
		star_mm.set_instance_color(i, col)
	var star_field := MultiMeshInstance3D.new()
	star_field.name = "StarField"
	star_field.multimesh = star_mm
	add_child(star_field)

	# Wrapping parallax dust motes shown only in FREE flight so drift and speed are readable.
	var dust_count := 96
	var dust_mm := MultiMesh.new()
	dust_mm.transform_format = MultiMesh.TRANSFORM_3D
	var dust_mesh := BoxMesh.new()
	dust_mesh.size = Vector3(0.08, 0.08, 0.22)
	var dust_mat := StandardMaterial3D.new()
	dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dust_mat.albedo_color = Color(0.72, 0.94, 1.0, 0.55)
	dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dust_mesh.material = dust_mat
	dust_mm.mesh = dust_mesh
	dust_mm.instance_count = dust_count
	dust_offsets.clear()
	for i in dust_count:
		var off := Vector3(rng.randf_range(-18.0, 18.0), rng.randf_range(-18.0, 18.0), rng.randf_range(-18.0, 18.0))
		dust_offsets.append(off)
		dust_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, off))
	space_dust = MultiMeshInstance3D.new()
	space_dust.name = "SpaceDust"
	space_dust.multimesh = dust_mm
	space_dust.visible = false
	add_child(space_dust)

	# Monumental flyable Asterion Exterior Station v2 centered at (0, 18, -210).
	var st_center := Vector3(0.0, 18.0, -210.0)
	var hub_mat := StandardMaterial3D.new()
	hub_mat.albedo_color = Color("aabcc2")
	hub_mat.metallic = 0.58
	hub_mat.roughness = 0.42

	var ext_model: Node3D = Art.load_scene("asterion_exterior")
	var using_ext_model := ext_model != null
	if using_ext_model:
		ext_model.name = "AsterionExteriorRing"
		ext_model.position = st_center
		add_child(ext_model)
		station_ring_node = ext_model.find_child("StationRing", true, false) as Node3D
	else:
		var ring := MeshInstance3D.new()
		ring.name = "AsterionExteriorRing"
		var torus := TorusMesh.new()
		torus.inner_radius = 39.0
		torus.outer_radius = 42.0
		torus.rings = 64
		torus.ring_segments = 16
		ring.mesh = torus
		ring.position = st_center
		ring.rotation.x = PI * 0.5
		var ring_mat := StandardMaterial3D.new()
		ring_mat.albedo_color = Color("7d9aa6")
		ring_mat.metallic = 0.72
		ring_mat.roughness = 0.36
		ring.material_override = ring_mat
		add_child(ring)

	var win_mat := StandardMaterial3D.new()
	win_mat.albedo_color = Color("72e9f5")
	win_mat.emission_enabled = true
	win_mat.emission = Color("5ee0f0")
	win_mat.emission_energy_multiplier = 1.6
	var solar_mat := StandardMaterial3D.new()
	solar_mat.albedo_color = Color("173052")
	solar_mat.metallic = 0.82
	solar_mat.roughness = 0.22

	var hub_body := StaticBody3D.new()
	hub_body.name = "StationHubBody"
	hub_body.collision_layer = 1
	hub_body.collision_mask = 5
	hub_body.position = st_center
	var hub_col := CollisionShape3D.new()
	var hub_shape := CylinderShape3D.new()
	hub_shape.radius = 5.5
	hub_shape.height = 34.0
	hub_col.shape = hub_shape
	hub_body.add_child(hub_col)
	if not using_ext_model:
		var hub := MeshInstance3D.new()
		hub.name = "StationHub"
		var hub_mesh := CylinderMesh.new()
		hub_mesh.top_radius = 5.5
		hub_mesh.bottom_radius = 5.5
		hub_mesh.height = 34.0
		hub.mesh = hub_mesh
		hub.material_override = hub_mat
		hub_body.add_child(hub)
	add_child(hub_body)

	if not using_ext_model:
		var spoke_mat := StandardMaterial3D.new()
		spoke_mat.albedo_color = Color("7d9aa6")
		spoke_mat.metallic = 0.72
		spoke_mat.roughness = 0.36
		for i in 4:
			var spoke := MeshInstance3D.new()
			spoke.name = "StationSpoke"
			var sm := BoxMesh.new()
			sm.size = Vector3(80.0, 2.2, 2.6)
			spoke.mesh = sm
			spoke.position = st_center
			spoke.rotation.z = float(i) * PI * 0.25
			spoke.material_override = spoke_mat
			add_child(spoke)

	for i in 8:
		var angle := TAU * float(i) / 8.0
		var pod_pos := st_center + Vector3(cos(angle) * 40.5, sin(angle) * 40.5, 0.0)
		var pod_body := StaticBody3D.new()
		pod_body.name = "StationModule"
		pod_body.collision_layer = 1
		pod_body.collision_mask = 5
		pod_body.position = pod_pos
		pod_body.rotation.z = -angle
		var pcol := CollisionShape3D.new()
		var pshape := BoxShape3D.new()
		pshape.size = Vector3(7.2, 5.0, 8.0)
		pcol.shape = pshape
		pod_body.add_child(pcol)
		if not using_ext_model:
			var pod := MeshInstance3D.new()
			var mesh := BoxMesh.new()
			mesh.size = Vector3(7.2, 5.0, 8.0)
			pod.mesh = mesh
			pod.material_override = hub_mat
			pod_body.add_child(pod)
			var strip := MeshInstance3D.new()
			var wm := BoxMesh.new()
			wm.size = Vector3(5.6, 0.65, 8.2)
			strip.mesh = wm
			strip.material_override = win_mat
			pod_body.add_child(strip)
		add_child(pod_body)

	if not using_ext_model:
		for side in [-1, 1]:
			var wing := MeshInstance3D.new()
			wing.name = "SolarArray"
			var wm := BoxMesh.new()
			wm.size = Vector3(44.0, 0.35, 11.0)
			wing.mesh = wm
			wing.position = st_center + Vector3(side * 28.0, 19.0, 0.0)
			wing.material_override = solar_mat
			add_child(wing)

	# Equirectangular-textured Earth with drifting clouds, city lights, ocean glint & atmosphere rim.
	var sun_world_dir := (Basis.from_euler(Vector3(deg_to_rad(-24.0), deg_to_rad(-125.0), 0.0)) * Vector3.BACK).normalized()
	var planet := MeshInstance3D.new()
	planet.name = "Earth"
	var globe := SphereMesh.new()
	globe.radius = 180.0
	globe.height = 360.0
	globe.radial_segments = 64
	globe.rings = 32
	planet.mesh = globe
	planet.position = Vector3(-280.0, -160.0, -480.0)
	var earth_sh := Shader.new()
	earth_sh.code = EARTH_SHADER
	var earth_mat := ShaderMaterial.new()
	earth_mat.shader = earth_sh
	earth_mat.set_shader_parameter("sun_dir", sun_world_dir)
	var earth_albedo := _load_planet_texture("earth_albedo", "jpg")
	var earth_clouds := _load_planet_texture("earth_clouds", "png")
	var earth_night := _load_planet_texture("earth_night", "jpg")
	if earth_albedo != null and earth_clouds != null and earth_night != null:
		earth_mat.set_shader_parameter("use_textures", true)
		earth_mat.set_shader_parameter("albedo_tex", earth_albedo)
		earth_mat.set_shader_parameter("clouds_tex", earth_clouds)
		earth_mat.set_shader_parameter("night_tex", earth_night)
	else:
		earth_mat.set_shader_parameter("use_textures", false)
	planet.material_override = earth_mat
	add_child(planet)

	var atmo := MeshInstance3D.new()
	atmo.name = "EarthAtmosphere"
	var amesh := SphereMesh.new()
	amesh.radius = 189.0
	amesh.height = 378.0
	amesh.radial_segments = 48
	amesh.rings = 24
	atmo.mesh = amesh
	atmo.position = planet.position
	var atmo_sh := Shader.new()
	atmo_sh.code = ATMOS_SHADER
	var amat := ShaderMaterial.new()
	amat.shader = atmo_sh
	amat.set_shader_parameter("sun_dir", sun_world_dir)
	atmo.material_override = amat
	add_child(atmo)

	# Textured & bump-mapped cratered Moon pushed farther out for true macro scale.
	var moon := MeshInstance3D.new()
	moon.name = "Moon"
	var mmesh := SphereMesh.new()
	mmesh.radius = 48.0
	mmesh.height = 96.0
	mmesh.radial_segments = 48
	mmesh.rings = 24
	moon.mesh = mmesh
	moon.position = Vector3(420.0, 145.0, -660.0)
	var moon_sh := Shader.new()
	moon_sh.code = MOON_SHADER
	var moon_mat := ShaderMaterial.new()
	moon_mat.shader = moon_sh
	moon_mat.set_shader_parameter("sun_dir", sun_world_dir)
	var moon_albedo := _load_planet_texture("moon_albedo", "jpg")
	var moon_bump := _load_planet_texture("moon_bump", "jpg")
	if moon_albedo != null and moon_bump != null:
		moon_mat.set_shader_parameter("use_textures", true)
		moon_mat.set_shader_parameter("albedo_tex", moon_albedo)
		moon_mat.set_shader_parameter("bump_tex", moon_bump)
	else:
		moon_mat.set_shader_parameter("use_textures", false)
	moon.material_override = moon_mat
	add_child(moon)

	# Blinking orbital navigation beacon buoys clear of Bay 01 launch lane and Gate 1/2.
	var buoy_tpl: Node3D = Art.load_scene("nav_buoy")
	for row in [["NavBuoy_1", Vector3(-28.0, 4.0, -52.0)], ["NavBuoy_2", Vector3(28.0, 4.0, -52.0)]]:
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = AMBER
		bmat.emission_enabled = true
		bmat.emission = AMBER
		bmat.emission_energy_multiplier = 2.0
		beacon_mats.append(bmat)
		if buoy_tpl != null:
			var buoy := buoy_tpl.duplicate() as Node3D
			buoy.name = str(row[0])
			buoy.position = row[1]
			var orb_node := buoy.find_child("BeaconOrb", true, false)
			if orb_node != null:
				_apply_material_to_subtree(orb_node, bmat)
			add_child(buoy)
		else:
			var buoy := Node3D.new()
			buoy.name = str(row[0])
			buoy.position = row[1]
			var body := MeshInstance3D.new()
			var bm := CylinderMesh.new()
			bm.top_radius = 0.45
			bm.bottom_radius = 0.65
			bm.height = 2.6
			body.mesh = bm
			body.material_override = hub_mat
			buoy.add_child(body)
			var orb := MeshInstance3D.new()
			var om := SphereMesh.new()
			om.radius = 0.42
			om.height = 0.84
			orb.mesh = om
			orb.position.y = 1.6
			orb.material_override = bmat
			buoy.add_child(orb)
			add_child(buoy)
	if buoy_tpl != null:
		buoy_tpl.free()

	# Communications relay satellite landmark east-high of the launch corridor.
	var sat_model: Node3D = Art.load_scene("comm_satellite")
	if sat_model != null:
		sat_model.name = "CommSatellite"
		sat_model.position = Vector3(92.0, 52.0, -118.0)
		var sat_body := StaticBody3D.new()
		sat_body.name = "CommSatelliteBody"
		sat_body.collision_layer = 1
		sat_body.collision_mask = 5
		var sat_col := CollisionShape3D.new()
		var sat_shape := SphereShape3D.new()
		sat_shape.radius = 3.2
		sat_col.shape = sat_shape
		sat_body.add_child(sat_col)
		sat_model.add_child(sat_body)
		satellite_dish = sat_model.find_child("Dish", true, false) as Node3D
		var sat_beacon := sat_model.find_child("StatusBeacon", true, false)
		if sat_beacon != null:
			var sb_mat := StandardMaterial3D.new()
			sb_mat.albedo_color = AMBER
			sb_mat.emission_enabled = true
			sb_mat.emission = AMBER
			sb_mat.emission_energy_multiplier = 2.0
			beacon_mats.append(sb_mat)
			_apply_material_to_subtree(sat_beacon, sb_mat)
		add_child(sat_model)

	# Drifting asteroid cluster landmark past the northwest flank of Asterion.
	asteroid_nodes.clear()
	asteroid_speeds.clear()
	var rock_model: Node3D = Art.load_scene("asteroid_cluster")
	if rock_model != null:
		rock_model.name = "AsteroidCluster"
		rock_model.position = Vector3(-115.0, 62.0, -275.0)
		var rock_radii := [5.4, 4.1, 3.2, 2.6, 2.2]
		var rock_spins := [
			Vector3(0.03, 0.04, 0.015),
			Vector3(-0.025, 0.05, -0.02),
			Vector3(0.045, -0.03, 0.025),
			Vector3(-0.035, -0.045, 0.03),
			Vector3(0.05, 0.025, -0.04),
		]
		for i in 5:
			var rnode := rock_model.find_child("Asteroid_%02d" % (i + 1), true, false) as Node3D
			if rnode == null:
				continue
			var rbody := StaticBody3D.new()
			rbody.name = "AsteroidBody_%02d" % (i + 1)
			rbody.collision_layer = 1
			rbody.collision_mask = 5
			var rcol := CollisionShape3D.new()
			var rshape := SphereShape3D.new()
			rshape.radius = rock_radii[i]
			rcol.shape = rshape
			rbody.add_child(rcol)
			rnode.add_child(rbody)
			asteroid_nodes.append(rnode)
			asteroid_speeds.append(rock_spins[i])
		add_child(rock_model)

func _box(label: String, at: Vector3, size: Vector3, tint: Color, collision := false, glow := false) -> Node3D:
	var parent: Node3D
	if collision:
		var body := StaticBody3D.new()
		body.name = label
		body.collision_layer = 1
		body.collision_mask = 1
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		body.add_child(shape)
		parent = body
	else:
		var mesh_node := MeshInstance3D.new()
		mesh_node.name = label
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh_node.mesh = mesh
		parent = mesh_node
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.metallic = .25
	mat.roughness = .55
	if glow:
		mat.emission_enabled = true
		mat.emission = tint
		mat.emission_energy_multiplier = .65
	if parent is MeshInstance3D:
		(parent as MeshInstance3D).material_override = mat
	else:
		var mesh_node := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh_node.mesh = mesh
		mesh_node.material_override = mat
		(parent as StaticBody3D).add_child(mesh_node)
	parent.position = at
	add_child(parent)
	return parent

func _build_shuttle():
	home_node = Node3D.new()
	home_node.name = "Home"
	add_child(home_node)
	home_node.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.02, -8.5))
	home = home_node.global_transform
	shuttle = Flight.new()
	shuttle.name = "Shuttle"
	shuttle.mass = 1800.0
	shuttle.collision_layer = 4
	shuttle.collision_mask = 1
	shuttle.global_transform = home
	var pmat := PhysicsMaterial.new()
	pmat.friction = 0.0
	pmat.bounce = 0.25
	shuttle.physics_material_override = pmat
	var hull := CollisionShape3D.new()
	hull.name = "HullCollision"
	var hull_cap := CapsuleShape3D.new()
	hull_cap.radius = 0.85
	hull_cap.height = 4.2
	hull.shape = hull_cap
	hull.rotation.x = PI * 0.5
	hull.position = Vector3(0.0, 0.88, 0.05)
	shuttle.add_child(hull)

	var model: Node3D = Art.load_scene("shuttle")
	if model:
		model.name = "ShuttleModel"
		# Blender -Y nose exports to Godot +Z; flip PI so nose faces -Z toward Bay 01 launch lane.
		model.rotation.y = PI
		shuttle.add_child(model)
		_setup_canopy(model)
	else:
		var fallback := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(3.2, 1.4, 5.0)
		fallback.mesh = mesh
		fallback.position.y = 0.72
		fallback.name = "ShuttleFallback"
		shuttle.add_child(fallback)

	_build_cockpit_interior()
	_build_pulse_cannons()
	_build_thruster_plumes()

	cockpit_cam = Camera3D.new()
	cockpit_cam.name = "CockpitView"
	cockpit_cam.position = COCKPIT_BASE_POS
	cockpit_cam.rotation = Vector3.ZERO
	cockpit_cam.fov = 78.0
	cockpit_cam.near = 0.05
	cockpit_cam.far = 3000.0
	cockpit_cam.current = false
	shuttle.add_child(cockpit_cam)

	chase_cam = Camera3D.new()
	chase_cam.name = "ChaseView"
	chase_cam.position = Vector3(0.0, 3.2, 8.2)
	chase_cam.look_at_from_position(Vector3(0.0, 3.2, 8.2), Vector3(0.0, 1.0, -8.0), Vector3.UP)
	chase_cam.fov = 72.0
	chase_cam.near = 0.05
	chase_cam.far = 3000.0
	chase_cam.current = false
	shuttle.add_child(chase_cam)

	shuttle.set_home_transform(home)
	shuttle.set_launch_enabled(true)
	shuttle.apply_ship_profile(ShipCatalog.ship_spec(active_ship_id))
	shuttle.apply_turret_profile(ShipCatalog.turret_spec(active_turret_id))
	add_child(shuttle)
	shuttle.global_transform = home
	if shuttle.touch_layer:
		shuttle.touch_layer.visible = false
	if shuttle.has_signal("launch_requested"):
		shuttle.launch_requested.connect(_on_launch_pressed)
	if shuttle.has_signal("dock_requested"):
		shuttle.dock_requested.connect(_on_dock_requested)
	if shuttle.has_signal("save_requested"):
		shuttle.save_requested.connect(_on_save_requested)
	if shuttle.has_signal("recover_requested"):
		shuttle.recover_requested.connect(_on_recover_requested)
	if shuttle.has_signal("fire_requested"):
		shuttle.fire_requested.connect(_on_fire_requested)
	if shuttle.has_signal("course_toggle_requested"):
		shuttle.course_toggle_requested.connect(_on_course_toggle_requested)
	if shuttle.has_signal("voice_tutorial_changed"):
		shuttle.voice_tutorial_changed.connect(_on_voice_tutorial_changed)
	if shuttle.has_signal("camera_view_changed"):
		shuttle.camera_view_changed.connect(_on_camera_view_changed)
	if shuttle.has_signal("auto_dock_changed"):
		shuttle.auto_dock_changed.connect(_on_auto_dock_changed)
	if shuttle.has_signal("body_entered"):
		shuttle.body_entered.connect(_on_shuttle_impact)

func select_ship(ship_id: String, force := false) -> bool:
	if not ShipCatalog.has_ship(ship_id):
		return false
	if shuttle != null and shuttle.flight_mode == Flight.FlightMode.FREE and not force:
		input_hint = "Dock in Bay 01 before swapping spacecraft."
		_refresh_ui()
		return false
	var spec := ShipCatalog.ship_spec(ship_id)
	active_ship_id = ship_id
	if shuttle == null:
		return true
	var old_model: Node = shuttle.get_node_or_null("ShuttleModel")
	if old_model != null:
		shuttle.remove_child(old_model)
		old_model.queue_free()
	var old_fb: Node = shuttle.get_node_or_null("ShuttleFallback")
	if old_fb != null:
		shuttle.remove_child(old_fb)
		old_fb.queue_free()
	canopy_node = null
	var model: Node3D = Art.load_scene(str(spec.get("model_id", ship_id)))
	if model != null:
		model.name = "ShuttleModel"
		model.rotation.y = PI
		shuttle.add_child(model)
		_setup_canopy(model)
	else:
		var fallback := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(3.2, 1.4, 5.0)
		fallback.mesh = mesh
		fallback.position.y = 0.72
		fallback.name = "ShuttleFallback"
		shuttle.add_child(fallback)
	var hull_col := shuttle.get_node_or_null("HullCollision") as CollisionShape3D
	if hull_col != null and hull_col.shape is CapsuleShape3D:
		var cap := hull_col.shape as CapsuleShape3D
		cap.radius = float(spec.get("capsule_radius", 0.85))
		cap.height = float(spec.get("capsule_height", 4.2))
		hull_col.position = Vector3(0.0, float(spec.get("hull_y", 0.88)), 0.05)
	cockpit_base_pos = spec.get("cockpit_pos", COCKPIT_BASE_POS)
	if is_instance_valid(cockpit_cam):
		cockpit_cam.position = cockpit_base_pos
	if is_instance_valid(chase_cam):
		var cp: Vector3 = spec.get("chase_pos", Vector3(0.0, 3.2, 8.2))
		chase_cam.position = cp
		chase_cam.look_at_from_position(cp, Vector3(0.0, 1.0, -8.0), Vector3.UP)
	var ci := shuttle.get_node_or_null("CockpitInterior") as Node3D
	if ci != null:
		ci.visible = (ship_id == ShipCatalog.DEFAULT_SHIP)
	shuttle.apply_ship_profile(spec)
	_rebuild_turrets()
	return true

func select_turret(turret_id: String) -> bool:
	if not ShipCatalog.has_turret(turret_id):
		return false
	active_turret_id = turret_id
	if shuttle == null:
		return true
	shuttle.apply_turret_profile(ShipCatalog.turret_spec(turret_id))
	_rebuild_turrets()
	return true

func _rebuild_turrets():
	if shuttle == null:
		return
	for nm in ["PulseCannon_L", "PulseCannon_R"]:
		var existing: Node = shuttle.get_node_or_null(nm)
		if existing != null:
			shuttle.remove_child(existing)
			existing.queue_free()
	turret_mounts.clear()
	var sspec := ShipCatalog.ship_spec(active_ship_id)
	var tspec := ShipCatalog.turret_spec(active_turret_id)
	var hps: Array = sspec.get("hardpoints", [Vector3(-0.52, 0.56, -2.05), Vector3(0.52, 0.56, -2.05)])
	var tscale := float(sspec.get("turret_scale", 0.24))
	var model_id := str(tspec.get("model_id", active_turret_id))
	var bolt_col: Color = tspec.get("bolt_color", Color("70f0ff"))
	var names := ["PulseCannon_L", "PulseCannon_R"]
	for i in mini(2, hps.size()):
		var pod := Node3D.new()
		pod.name = names[i]
		pod.position = hps[i]
		var model: Node3D = Art.load_scene(model_id)
		var yaw_node: Node3D = null
		var barrel_node: Node3D = null
		var muzzle_local := Vector3(0.0, 0.16, -0.52)
		if model != null:
			model.name = "TurretModel"
			model.rotation.y = PI
			model.scale = Vector3.ONE * tscale
			pod.add_child(model)
			yaw_node = model.find_child("YawTurret", true, false) as Node3D
			barrel_node = model.find_child("BarrelAssembly", true, false) as Node3D
			if barrel_node == null:
				barrel_node = model.find_child("PodHousing", true, false) as Node3D
			muzzle_local = Vector3(0.0, 0.55 * tscale, -2.1 * tscale)
		else:
			var barrel_mat := StandardMaterial3D.new()
			barrel_mat.albedo_color = Color("1f2c36")
			barrel_mat.metallic = 0.85
			barrel_mat.roughness = 0.28
			var tip_mat := StandardMaterial3D.new()
			tip_mat.albedo_color = bolt_col
			tip_mat.emission_enabled = true
			tip_mat.emission = bolt_col
			tip_mat.emission_energy_multiplier = 2.0
			var barrel := MeshInstance3D.new()
			var bm := CylinderMesh.new()
			bm.top_radius = 0.042
			bm.bottom_radius = 0.056
			bm.height = 0.62
			barrel.mesh = bm
			barrel.rotation.x = PI * 0.5
			barrel.material_override = barrel_mat
			pod.add_child(barrel)
			var tip := MeshInstance3D.new()
			var tm := CylinderMesh.new()
			tm.top_radius = 0.032
			tm.bottom_radius = 0.036
			tm.height = 0.06
			tip.mesh = tm
			tip.rotation.x = PI * 0.5
			tip.position.z = -0.31
			tip.material_override = tip_mat
			pod.add_child(tip)
			muzzle_local = Vector3(0.0, 0.0, -0.34)
		shuttle.add_child(pod)
		turret_mounts.append({
			"pod": pod,
			"yaw": yaw_node,
			"barrel": barrel_node,
			"barrel_base_pos": barrel_node.position if barrel_node != null else Vector3.ZERO,
			"muzzle_local": muzzle_local,
		})

func get_turret_muzzle_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for m in turret_mounts:
		var pod: Node3D = m.pod
		if is_instance_valid(pod):
			out.append(pod.to_global(m.muzzle_local))
	if out.is_empty() and shuttle != null:
		out.append(shuttle.to_global(Vector3(-0.52, 0.56, -2.35)))
		out.append(shuttle.to_global(Vector3(0.52, 0.56, -2.35)))
	return out

func kick_turret_recoil() -> void:
	turret_recoil = 1.0

func _update_turret_tracking(dt: float) -> void:
	turret_recoil = maxf(0.0, turret_recoil - dt * 6.5)
	var yaw_target := 0.0
	if boarded and shuttle != null and shuttle.flight_mode == Flight.FlightMode.FREE:
		var r_in: Vector3 = shuttle.control_rotation + Vector3(-shuttle.touch_rotation.y, shuttle.touch_rotation.x, 0.0)
		yaw_target = clampf(-r_in.y * 0.22, -0.24, 0.24)
	for m in turret_mounts:
		var yn: Node3D = m.get("yaw")
		if is_instance_valid(yn):
			yn.rotation.y = lerpf(yn.rotation.y, yaw_target, minf(1.0, dt * 8.0))
		var bn: Node3D = m.get("barrel")
		if is_instance_valid(bn):
			var base_p: Vector3 = m.get("barrel_base_pos", Vector3.ZERO)
			# Model faces -Y inside its own glTF-turned frame (+Z in turned parent = aft kick)
			bn.position = base_p + Vector3(0.0, 0.0, -0.18 * turret_recoil)

func _build_pulse_cannons():
	_rebuild_turrets()

func _setup_canopy(model: Node3D):
	var found := model.find_child("Canopy", true, false) as Node3D
	if found == null:
		return
	canopy_node = found
	canopy_base_pos = canopy_node.position
	canopy_base_rot = canopy_node.rotation
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.07, 0.24, 0.30, 0.22)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.metallic = 0.25
	glass_mat.roughness = 0.08
	glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if canopy_node is MeshInstance3D:
		(canopy_node as MeshInstance3D).material_override = glass_mat
	for mi in canopy_node.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = glass_mat
	_apply_canopy_pose()

func _apply_canopy_pose():
	if not is_instance_valid(canopy_node):
		return
	canopy_node.position = canopy_base_pos + Vector3(0.0, 0.34 * canopy_open, -0.14 * canopy_open)
	canopy_node.rotation = canopy_base_rot + Vector3(-0.22 * canopy_open, 0.0, 0.0)

func _build_cockpit_interior():
	var dash_model: Node3D = Art.load_scene("cockpit_interior")
	if dash_model != null:
		dash_model.name = "CockpitInterior"
		shuttle.add_child(dash_model)
		var mfd_defs := [
			["MFD_Left", Color("8ef0ff")],
			["MFD_Center", Color("5ef2a8")],
			["MFD_Right", Color("f4b068")],
		]
		for i in mfd_defs.size():
			var def: Array = mfd_defs[i]
			var panel := dash_model.find_child(str(def[0]), true, false) as Node3D
			if panel == null:
				continue
			var lbl := Label3D.new()
			lbl.font_size = 22
			lbl.pixel_size = 0.0011
			lbl.modulate = def[1]
			lbl.position = Vector3(0.0, 0.0, 0.008)
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			lbl.outline_size = 0
			panel.add_child(lbl)
			if i == 0:
				mfd_left = lbl
			elif i == 1:
				mfd_center = lbl
			else:
				mfd_right = lbl
		control_stick = dash_model.find_child("ControlStick", true, false) as Node3D
		if is_instance_valid(control_stick):
			control_stick_base_rot = control_stick.rotation
		throttle_lever = dash_model.find_child("ThrottleLever", true, false) as Node3D
		if is_instance_valid(throttle_lever):
			throttle_lever_base_rot = throttle_lever.rotation
		var glb_light := OmniLight3D.new()
		glb_light.name = "CockpitLight"
		glb_light.position = Vector3(0.0, 1.28, -0.84)
		glb_light.omni_range = 2.2
		glb_light.light_color = Color("9beeff")
		glb_light.light_energy = 0.65
		dash_model.add_child(glb_light)
		return

	var interior := Node3D.new()
	interior.name = "CockpitInterior"
	shuttle.add_child(interior)

	var carbon_mat := StandardMaterial3D.new()
	carbon_mat.albedo_color = Color("0d141a")
	carbon_mat.metallic = 0.35
	carbon_mat.roughness = 0.58
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color("1f323e")
	trim_mat.metallic = 0.65
	trim_mat.roughness = 0.38
	var screen_mat := StandardMaterial3D.new()
	screen_mat.albedo_color = Color("061e26")
	screen_mat.emission_enabled = true
	screen_mat.emission = Color("0b3642")
	screen_mat.emission_energy_multiplier = 0.85

	# Sleek low-profile glare shield + instrument dash + side console ledges.
	for row in [
		[Vector3(0.0, 1.04, -1.24), Vector3(0.90, 0.036, 0.24), Vector3(-0.08, 0.0, 0.0), carbon_mat],
		[Vector3(0.0, 0.96, -1.16), Vector3(0.88, 0.13, 0.22), Vector3(-0.26, 0.0, 0.0), trim_mat],
		[Vector3(-0.46, 0.94, -0.78), Vector3(0.12, 0.10, 0.68), Vector3.ZERO, carbon_mat],
		[Vector3(0.46, 0.94, -0.78), Vector3(0.12, 0.10, 0.68), Vector3.ZERO, carbon_mat],
		# Canopy A-pillar bow struts framing the pilot view without blocking center sightline.
		[Vector3(-0.42, 1.36, -1.04), Vector3(0.030, 0.56, 0.034), Vector3(0.55, 0.0, -0.22), carbon_mat],
		[Vector3(0.42, 1.36, -1.04), Vector3(0.030, 0.56, 0.034), Vector3(0.55, 0.0, 0.22), carbon_mat],
		[Vector3(0.0, 1.57, -0.82), Vector3(0.74, 0.024, 0.032), Vector3.ZERO, carbon_mat],
	]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = row[1]
		mi.mesh = bm
		mi.position = row[0]
		mi.rotation = row[2]
		mi.material_override = row[3]
		interior.add_child(mi)

	# Three tilted glowing MFD panels clearly visible above the dash rim.
	var mfd_specs := [
		["LeftMFD", Vector3(-0.26, 1.11, -1.10), Vector3(-0.35, 0.22, 0.0), Color("8ef0ff")],
		["CenterMFD", Vector3(0.0, 1.11, -1.12), Vector3(-0.35, 0.0, 0.0), Color("5ef2a8")],
		["RightMFD", Vector3(0.26, 1.11, -1.10), Vector3(-0.35, -0.22, 0.0), Color("f4b068")],
	]
	for i in mfd_specs.size():
		var spec: Array = mfd_specs[i]
		var panel := Node3D.new()
		panel.name = str(spec[0])
		panel.position = spec[1]
		panel.rotation = spec[2]
		var screen := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.24, 0.14, 0.014)
		screen.mesh = sm
		screen.material_override = screen_mat
		panel.add_child(screen)
		var lbl := Label3D.new()
		lbl.font_size = 24
		lbl.pixel_size = 0.0012
		lbl.modulate = spec[3]
		lbl.position = Vector3(0.0, 0.0, 0.011)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.outline_size = 0
		panel.add_child(lbl)
		interior.add_child(panel)
		if i == 0:
			mfd_left = lbl
		elif i == 1:
			mfd_center = lbl
		else:
			mfd_right = lbl

	# Sleek low-profile graphite fighter grip & subtle amber trigger pip.
	control_stick = Node3D.new()
	control_stick.name = "ControlStick"
	control_stick.position = Vector3(0.24, 0.86, -0.82)
	var stick_shaft := MeshInstance3D.new()
	var ssm := CylinderMesh.new()
	ssm.top_radius = 0.014
	ssm.bottom_radius = 0.020
	ssm.height = 0.20
	stick_shaft.mesh = ssm
	stick_shaft.position.y = 0.10
	stick_shaft.material_override = carbon_mat
	control_stick.add_child(stick_shaft)
	var stick_cap := MeshInstance3D.new()
	var scm := BoxMesh.new()
	scm.size = Vector3(0.032, 0.042, 0.038)
	stick_cap.mesh = scm
	stick_cap.position.y = 0.20
	stick_cap.material_override = trim_mat
	control_stick.add_child(stick_cap)
	var trigger_pip := MeshInstance3D.new()
	var tpm := BoxMesh.new()
	tpm.size = Vector3(0.010, 0.010, 0.010)
	trigger_pip.mesh = tpm
	trigger_pip.position = Vector3(0.0, 0.215, 0.016)
	var pip_mat := StandardMaterial3D.new()
	pip_mat.albedo_color = AMBER
	pip_mat.emission_enabled = true
	pip_mat.emission = AMBER
	pip_mat.emission_energy_multiplier = 0.9
	trigger_pip.material_override = pip_mat
	control_stick.add_child(trigger_pip)
	control_stick_base_rot = control_stick.rotation
	interior.add_child(control_stick)

	throttle_lever = Node3D.new()
	throttle_lever.name = "ThrottleLever"
	throttle_lever.position = Vector3(-0.32, 1.06, -0.80)
	var th_arm := MeshInstance3D.new()
	var tam := BoxMesh.new()
	tam.size = Vector3(0.022, 0.11, 0.022)
	th_arm.mesh = tam
	th_arm.position.y = 0.055
	th_arm.material_override = trim_mat
	throttle_lever.add_child(th_arm)
	var th_grip := MeshInstance3D.new()
	var tgm := BoxMesh.new()
	tgm.size = Vector3(0.09, 0.032, 0.044)
	th_grip.mesh = tgm
	th_grip.position.y = 0.11
	th_grip.material_override = carbon_mat
	throttle_lever.add_child(th_grip)
	throttle_lever_base_rot = throttle_lever.rotation
	interior.add_child(throttle_lever)

	var dash_light := OmniLight3D.new()
	dash_light.name = "CockpitLight"
	dash_light.position = Vector3(0.0, 1.28, -0.84)
	dash_light.omni_range = 2.2
	dash_light.light_color = Color("9beeff")
	dash_light.light_energy = 0.65
	interior.add_child(dash_light)

func _build_thruster_plumes():
	plume_pivots.clear()
	plume_mats.clear()
	for side in [-1, 1]:
		var pivot := Node3D.new()
		pivot.name = "ThrusterPlume_L" if side < 0 else "ThrusterPlume_R"
		pivot.position = Vector3(side * 0.39, 0.84, 2.44)
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.02
		cm.bottom_radius = 0.21
		cm.height = 1.45
		cm.radial_segments = 16
		cone.mesh = cm
		cone.rotation.x = PI * 0.5
		cone.position.z = 0.72
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.24, 0.90, 1.0, 0.0)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		cone.material_override = mat
		pivot.add_child(cone)
		pivot.scale = Vector3(1.0, 1.0, 0.1)
		pivot.visible = false
		shuttle.add_child(pivot)
		plume_pivots.append(pivot)
		plume_mats.append(mat)

func _build_audio():
	for key in ["air", "lift", "clank"]:
		var path := "res://audio/%s.bytes" % key
		if not FileAccess.file_exists(path):
			continue
		var data := FileAccess.get_file_as_bytes(path)
		if data.is_empty():
			continue
		var clip := AudioStreamWAV.new()
		clip.stereo = false
		clip.format = AudioStreamWAV.FORMAT_16_BITS
		clip.mix_rate = 24000
		clip.data = data
		if key == "air":
			clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
			clip.loop_end = data.size() / 2
		audio_clips[key] = clip
	if audio_clips.has("air"):
		engine_loop = AudioStreamPlayer.new()
		engine_loop.stream = audio_clips["air"]
		engine_loop.volume_db = -26.0
		engine_loop.pitch_scale = 0.55
		add_child(engine_loop)
	for i in 4:
		var p := AudioStreamPlayer.new()
		add_child(p)
		sfx_players.append(p)

func _play_sfx(key: String, db := -8.0, pitch := 1.0):
	if not audio_clips.has(key):
		return
	for p in sfx_players:
		if p.playing:
			continue
		p.stream = audio_clips[key]
		p.volume_db = db
		p.pitch_scale = pitch
		p.play()
		return

func _on_shuttle_impact(_body: Node):
	if dock_clock - last_impact_time < 0.25:
		return
	last_impact_time = dock_clock
	if boarded and shuttle and shuttle.flight_mode == Flight.FlightMode.FREE:
		_play_sfx("clank", -10.0, 0.72)

func _bind_existing_operator():
	var host := get_parent()
	if host == null:
		return
	var maybe_pilot: Variant = host.get("pilot")
	var maybe_view: Variant = host.get("camera")
	if maybe_pilot is CharacterBody3D:
		pilot = maybe_pilot
		view = maybe_view if maybe_view is Camera3D else pilot.get_node_or_null("Head/Camera") as Camera3D
		owns_pilot = false

func _create_test_operator():
	owns_pilot = true
	pilot = CharacterBody3D.new()
	pilot.name = "DockOperator"
	pilot.collision_layer = 1
	pilot.collision_mask = 1
	var capsule := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = .34
	shape.height = 1.84
	capsule.shape = shape
	capsule.position.y = .92
	pilot.add_child(capsule)
	add_child(pilot)
	pilot.position = Vector3(0,0.02,16.0)
	view = Camera3D.new()
	view.name = "WalkView"
	view.position = Vector3(0,1.58,0)
	view.far = 3000.0
	view.current = true
	pilot.add_child(view)
	pilot.floor_snap_length = .18
	pilot.safe_margin = .06
	pilot.velocity = Vector3.ZERO

func bind_operator(actor: CharacterBody3D, camera: Camera3D) -> void:
	if actor == null or camera == null:
		return
	pilot = actor
	view = camera
	owns_pilot = false

func _sync_view():
	if not is_instance_valid(view) or not is_instance_valid(pilot):
		return
	if view.get_parent() == pilot:
		view.rotation.x = look_pitch
	else:
		view.global_position = pilot.global_position + Vector3(0.0, 1.58, 0.0)
		view.global_basis = pilot.global_basis.orthonormalized() * Basis(Vector3.RIGHT, look_pitch)

func _build_ui():
	ui_layer = CanvasLayer.new()
	ui_layer.name = "DockHUD"
	ui_layer.layer = 22
	add_child(ui_layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(root)
	guide_card = PanelContainer.new()
	guide_card.name = "GuideCard"
	guide_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	guide_card.anchor_left = .5
	guide_card.anchor_right = .5
	guide_card.anchor_top = .145
	guide_card.anchor_bottom = .145
	guide_card.offset_left = -360
	guide_card.offset_right = 360
	guide_card.offset_top = -34
	guide_card.offset_bottom = 34
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.025, 0.085, 0.13, 0.82)
	card_style.border_color = Color("5fd9eb")
	card_style.set_border_width_all(1)
	card_style.border_width_left = 4
	card_style.set_corner_radius_all(10)
	card_style.content_margin_left = 14
	card_style.content_margin_right = 14
	card_style.content_margin_top = 6
	card_style.content_margin_bottom = 8
	guide_card.add_theme_stylebox_override("panel", card_style)
	var card_vbox := VBoxContainer.new()
	card_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vbox.add_theme_constant_override("separation", 2)
	guide_card.add_child(card_vbox)
	guide_header = Label.new()
	guide_header.name = "GuideHeader"
	guide_header.text = "PIP · FLIGHT CONTROL   [VOICE ON]"
	guide_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	guide_header.add_theme_font_size_override("font_size", 12)
	guide_header.add_theme_color_override("font_color", Color("6be8ff"))
	card_vbox.add_child(guide_header)
	status_label = Label.new()
	status_label.name = "DockStatus"
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_font_size_override("font_size",16)
	status_label.add_theme_color_override("font_color",Color("e6f8f8"))
	status_label.add_theme_constant_override("outline_size",3)
	card_vbox.add_child(status_label)
	root.add_child(guide_card)
	buttons_box = HBoxContainer.new()
	buttons_box.name = "DockActions"
	buttons_box.anchor_left = .5
	buttons_box.anchor_right = .5
	buttons_box.anchor_top = .89
	buttons_box.anchor_bottom = .89
	buttons_box.offset_left = -310
	buttons_box.offset_right = 310
	buttons_box.offset_top = -28
	buttons_box.offset_bottom = 28
	buttons_box.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons_box.add_theme_constant_override("separation",10)
	root.add_child(buttons_box)
	walk_pad = WalkPad.new()
	walk_pad.name = "WalkJoystick"
	walk_pad.custom_minimum_size = Vector2(152,152)
	walk_pad.anchor_left = 0.025
	walk_pad.anchor_right = 0.025
	walk_pad.anchor_top = 1.0
	walk_pad.anchor_bottom = 1.0
	walk_pad.offset_left = 18
	walk_pad.offset_right = 170
	walk_pad.offset_top = -184
	walk_pad.offset_bottom = -32
	root.add_child(walk_pad)
	walk_pad.axis_changed.connect(func(value: Vector2):
		touch_walk = value
		_update_walk_axis()
	)
	look_pad = WalkPad.new()
	look_pad.name = "LookJoystick"
	look_pad.tint = Color("f0a65c")
	look_pad.custom_minimum_size = Vector2(152,152)
	look_pad.anchor_left = 1.0
	look_pad.anchor_right = 1.0
	look_pad.anchor_top = 1.0
	look_pad.anchor_bottom = 1.0
	look_pad.offset_left = -170
	look_pad.offset_right = -18
	look_pad.offset_top = -184
	look_pad.offset_bottom = -32
	root.add_child(look_pad)
	look_pad.axis_changed.connect(func(value: Vector2): touch_look = value)
	action_button = _action("BOARD SHUTTLE",_on_action_pressed)
	launch_button = _action("LAUNCH",_on_launch_pressed)
	exit_button = _action("EXIT SHUTTLE",_on_exit_pressed)
	for button in [action_button,launch_button,exit_button]:
		buttons_box.add_child(button)
	if embedded or not touch_mode:
		buttons_box.hide()
		walk_pad.hide()
		look_pad.hide()
	if embedded:
		guide_card.hide()

func _action(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(168,48)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	return button

func _input(event):
	if embedded and not boarded:
		return
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.echo:
			return
		held_keys[key_event.keycode] = key_event.pressed
		if key_event.pressed:
			if key_event.keycode == KEY_E and not embedded:
				_on_action_pressed()
			elif key_event.keycode == KEY_F7 and boarded and shuttle != null and shuttle.flight_mode == Flight.FlightMode.FREE and is_instance_valid(encounters):
				encounters.start_wave(1)
			elif key_event.keycode == KEY_ESCAPE and boarded:
				_on_exit_pressed()
			_update_walk_axis()
	elif not embedded and event is InputEventMouseMotion and is_instance_valid(pilot) and not boarded and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		pilot.rotation.y -= event.relative.x * .0025
		look_pitch = clampf(look_pitch-event.relative.y*.0025,-1.35,1.35)
		_sync_view()

func _update_walk_axis():
	walk_axis = Vector2(
		float(held_keys.get(KEY_D,false))-float(held_keys.get(KEY_A,false))+touch_walk.x,
		float(held_keys.get(KEY_S,false))-float(held_keys.get(KEY_W,false))+touch_walk.y
	).limit_length(1.0)

func _physics_process(dt: float):
	dock_clock += dt
	beacon_phase += dt
	if not embedded and not boarded and is_instance_valid(pilot):
		if touch_mode:
			pilot.rotation.y -= touch_look.x*1.8*dt
			look_pitch = clampf(look_pitch-touch_look.y*1.5*dt,-1.35,1.35)
		var forward := -pilot.global_basis.z
		var right := pilot.global_basis.x
		forward.y = 0.0
		right.y = 0.0
		var move := (right*walk_axis.x + forward*(-walk_axis.y)).normalized()
		pilot.velocity.x = move.x*PLAYER_SPEED
		pilot.velocity.z = move.z*PLAYER_SPEED
		pilot.velocity.y -= 9.81*dt
		pilot.move_and_slide()
		_sync_view()
	if boarded and shuttle:
		var thrust := Vector3.ZERO
		var rotation := Vector3.ZERO
		thrust.z = float(held_keys.get(KEY_W,false))-float(held_keys.get(KEY_S,false))
		thrust.x = float(held_keys.get(KEY_D,false))-float(held_keys.get(KEY_A,false))
		thrust.y = float(held_keys.get(KEY_SPACE,false))-float(held_keys.get(KEY_CTRL,false))
		rotation.x = float(held_keys.get(KEY_UP,false))-float(held_keys.get(KEY_DOWN,false))
		rotation.y = float(held_keys.get(KEY_RIGHT,false))-float(held_keys.get(KEY_LEFT,false))
		rotation.z = float(held_keys.get(KEY_C,false))-float(held_keys.get(KEY_Z,false))
		var brake_key := bool(held_keys.get(KEY_X,false))
		var boost_key := bool(held_keys.get(KEY_SHIFT,false))
		var any_key := thrust.length_squared() > 0.0001 or rotation.length_squared() > 0.0001 or brake_key or boost_key
		if any_key:
			dock_had_key_input = true
			shuttle.set_control(thrust,rotation,brake_key,boost_key)
		elif dock_had_key_input:
			dock_had_key_input = false
			shuttle.set_control(Vector3.ZERO,Vector3.ZERO,false,false)

	# Smoothly animate canopy & hangar bay blast doors.
	var canopy_target := 0.0 if boarded else 1.0
	if not is_equal_approx(canopy_open, canopy_target):
		canopy_open = move_toward(canopy_open, canopy_target, dt * 1.8)
		_apply_canopy_pose()

	if shuttle and shuttle.flight_mode == Flight.FlightMode.FREE:
		bay_doors_target = 1.0
	if not is_equal_approx(bay_door_open, bay_doors_target):
		bay_door_open = move_toward(bay_door_open, bay_doors_target, dt * 1.0)
	_apply_bay_doors()

	# Pulse approach beacons & orbital buoys and animate chasing inward wave along the Bay 01 funnel.
	var pulse := 0.55 + 0.95 * (0.5 + 0.5 * sin(beacon_phase * 3.0))
	for i in beacon_mats.size():
		beacon_mats[i].emission_energy_multiplier = pulse * 1.15
	var collar_pulse := 0.85 + 0.35 * (0.5 + 0.5 * sin(beacon_phase * 2.6))
	for i in collar_light_mats.size():
		collar_light_mats[i].emission_energy_multiplier = collar_light_bases[i] * collar_pulse
	for ch_key in ["amber", "cyan", "port", "stbd"]:
		var arr: Array = funnel_mats.get(ch_key, [])
		var n := arr.size()
		for i in n:
			var wave := 0.45 + 1.85 * pow(0.5 + 0.5 * sin(beacon_phase * 4.5 + float(i) * 1.05), 2.0)
			(arr[i] as StandardMaterial3D).emission_energy_multiplier = wave
	if shuttle and bool(shuttle.auto_dock_active):
		bay_doors_target = 1.0
	_sync_dock_sun()
	if is_instance_valid(station_ring_node):
		station_ring_node.rotation.z += dt * 0.05
	if is_instance_valid(satellite_dish):
		satellite_dish.rotation.y = sin(dock_clock * 0.45) * 0.55
	for i in asteroid_nodes.size():
		var rnode := asteroid_nodes[i]
		if is_instance_valid(rnode):
			rnode.rotation += asteroid_speeds[i] * dt

	if shuttle:
		shuttle.tutorial_limiter = (is_instance_valid(course) and course.course_active and not course.course_completed)
	if boarded and shuttle and shuttle.flight_mode == Flight.FlightMode.FREE:
		if shuttle.get_contact_count() > 0 and float(shuttle.last_thrust_level) > 0.12 and shuttle.linear_velocity.length() < 0.25:
			stuck_timer += dt
			if stuck_timer >= 0.65:
				stuck_timer = 0.0
				var lp: Vector3 = to_local(shuttle.global_position)
				if lp.z > -25.0 and lp.z < 24.0:
					shuttle.global_position = to_global(Vector3(clampf(lp.x, -4.0, 4.0), clampf(lp.y, 1.2, 4.2), minf(lp.z, 12.0)))
					shuttle.linear_velocity = Vector3(0.0, 0.0, -2.0)
				else:
					var to_home: Vector3 = (home.origin - shuttle.global_position).normalized()
					shuttle.global_position += to_home * 1.8
					shuttle.linear_velocity = to_home * 1.5
				shuttle.angular_velocity = Vector3.ZERO
				input_hint = "Hull cleared — thrusters free"
				_play_sfx("clank", -8.0, 0.9)
		else:
			stuck_timer = maxf(0.0, stuck_timer - dt * 2.0)
	else:
		stuck_timer = 0.0
	_update_plumes_and_audio(dt)
	_update_cockpit_camera(dt)
	_update_turret_tracking(dt)
	_update_space_dust()
	if shuttle and is_instance_valid(course):
		shuttle.hud_course_state = course.get_hud_state()
	_refresh_cockpit_mfds()
	_refresh_ui()

func _apply_bay_doors():
	if is_instance_valid(bay_door_left):
		bay_door_left.position.x = lerpf(-3.0, -9.1, bay_door_open)
		var solid_now: bool = bay_door_open <= 0.15 and (shuttle == null or shuttle.flight_mode == Flight.FlightMode.DOCKED)
		bay_door_left.collision_layer = 1 if solid_now else 0
	if is_instance_valid(bay_door_right):
		bay_door_right.position.x = lerpf(3.0, 9.1, bay_door_open)
		var solid_now: bool = bay_door_open <= 0.15 and (shuttle == null or shuttle.flight_mode == Flight.FlightMode.DOCKED)
		bay_door_right.collision_layer = 1 if solid_now else 0

func _update_plumes_and_audio(dt: float):
	var level := 0.0
	if shuttle and shuttle.flight_mode == Flight.FlightMode.FREE:
		level = clampf(float(shuttle.last_thrust_level), 0.0, 1.5)
	for i in plume_pivots.size():
		var pivot := plume_pivots[i]
		var mat := plume_mats[i]
		pivot.visible = level > 0.04
		if pivot.visible:
			var flicker := 0.90 + 0.18 * sin(dock_clock * 48.0 + float(i) * 1.7)
			pivot.scale = Vector3(0.85 + level * 0.25, 0.85 + level * 0.25, (0.45 + level * 1.15) * flicker)
			mat.albedo_color = Color(0.26, 0.92, 1.0, clampf(0.28 + level * 0.42, 0.0, 0.88))
	if is_instance_valid(engine_loop):
		if boarded:
			if not engine_loop.playing:
				engine_loop.play()
			var target_pitch := 0.55 + level * 0.48
			var target_db := -24.0 + level * 8.0
			engine_loop.pitch_scale = move_toward(engine_loop.pitch_scale, target_pitch, dt * 1.6)
			engine_loop.volume_db = move_toward(engine_loop.volume_db, target_db, dt * 12.0)
		elif engine_loop.playing:
			engine_loop.stop()

func _update_cockpit_camera(dt: float):
	if not is_instance_valid(cockpit_cam) or shuttle == null:
		return
	var target_off := Vector3.ZERO
	var target_roll := 0.0
	if boarded and shuttle.flight_mode == Flight.FlightMode.FREE:
		var t: Vector3 = shuttle.control_thrust + Vector3(shuttle.touch_translation.x, 0.0, shuttle.touch_translation.y)
		var r: Vector3 = shuttle.control_rotation + Vector3(-shuttle.touch_rotation.y, shuttle.touch_rotation.x, 0.0)
		target_off = Vector3(-t.x * 0.025, -t.y * 0.02, t.z * 0.032)
		target_roll = clampf(-r.y * 0.045, -0.06, 0.06)
	cockpit_cam_offset = cockpit_cam_offset.lerp(target_off, minf(1.0, dt * 7.0))
	cockpit_cam_roll = lerpf(cockpit_cam_roll, target_roll, minf(1.0, dt * 7.0))
	cockpit_cam.position = cockpit_base_pos + cockpit_cam_offset
	cockpit_cam.rotation = Vector3(0.0, 0.0, cockpit_cam_roll)
	if is_instance_valid(control_stick):
		var rot_in: Vector3 = shuttle.control_rotation + Vector3(-shuttle.touch_rotation.y, shuttle.touch_rotation.x, 0.0)
		control_stick.rotation = control_stick_base_rot + Vector3(clampf(-rot_in.x * 0.28, -0.32, 0.32), 0.0, clampf(-rot_in.y * 0.28, -0.32, 0.32))
	if is_instance_valid(throttle_lever):
		throttle_lever.rotation.x = throttle_lever_base_rot.x - clampf(float(shuttle.last_thrust_level) * 0.45, 0.0, 0.65)

func _update_space_dust():
	if not is_instance_valid(space_dust) or shuttle == null:
		return
	var active: bool = shuttle.flight_mode == Flight.FlightMode.FREE
	space_dust.visible = active
	if not active:
		return
	var center: Vector3 = shuttle.global_position
	var mm := space_dust.multimesh
	for i in dust_offsets.size():
		var off := dust_offsets[i]
		var wx := center.x + fposmod(off.x - center.x + 18.0, 36.0) - 18.0
		var wy := center.y + fposmod(off.y - center.y + 18.0, 36.0) - 18.0
		var wz := center.z + fposmod(off.z - center.z + 18.0, 36.0) - 18.0
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, to_local(Vector3(wx, wy, wz))))

func _refresh_cockpit_mfds():
	if shuttle == null or mfd_left == null:
		return
	var state: Dictionary = shuttle.flight_readout(home)
	var bay_txt := "OPEN" if bay_door_open > 0.5 else "SEALED"
	var assist_txt := "ON" if shuttle.flight_assist else "OFF"
	mfd_left.text = "SYS ONLINE\nBAY %s\nASSIST %s\nHULL %.0f%%" % [bay_txt, assist_txt, float(shuttle.hull_health)]
	var mode_txt := "DOCK READY" if bool(state.dock_ready) else ("FREE" if shuttle.flight_mode == Flight.FlightMode.FREE else "DOCKED")
	mfd_center.text = "%s\nSPD %.1f m/s\nHOME %.0f m" % [mode_txt, float(state.speed_mps), float(state.home_distance_m)]
	var rv: Vector3 = state.relative_velocity
	var r_txt := ""
	if is_instance_valid(course):
		r_txt = "\nRNG %d/%d" % [course.range_cleared, course.RANGE_SPECS.size()]
	mfd_right.text = "BRG %+03.0f / %+03.0f\nVEL %+.1f %+.1f %+.1f%s" % [float(state.bearing_yaw_deg), float(state.bearing_pitch_deg), rv.x, rv.y, rv.z, r_txt]

func can_board() -> bool:
	if boarded or not is_instance_valid(pilot) or shuttle == null or shuttle.flight_mode != Flight.FlightMode.DOCKED:
		return false
	var hatch_at: Vector3 = home_node.to_global(Vector3(2.65, 0.0, 0.0))
	return pilot.global_position.distance_to(hatch_at) <= BOARD_DISTANCE

func board() -> bool:
	if not can_board():
		return false
	_enter_cockpit_view()
	_play_sfx("lift", -9.0, 0.85)
	speak_guide("Flight Control online. Tap Launch to open Bay One blast doors and enter free flight. Tap Controls anytime to flip axes or rearrange pads.", true)
	return true

func board_from_save() -> void:
	if shuttle == null:
		return
	if shuttle.flight_mode == Flight.FlightMode.FREE:
		bay_doors_target = 1.0
		bay_door_open = 1.0
		_apply_bay_doors()
	_enter_cockpit_view()

func _enter_cockpit_view():
	boarded = true
	if is_instance_valid(pilot):
		pilot.visible = false
		pilot.collision_layer = 0
		pilot.collision_mask = 0
		pilot.velocity = Vector3.ZERO
	if view:
		view.current = false
	if is_instance_valid(cockpit_cam) and is_instance_valid(chase_cam):
		var use_chase := shuttle != null and str(shuttle.control_prefs.get("camera_view", "cockpit")) == "chase"
		cockpit_cam.current = not use_chase
		chase_cam.current = use_chase
	elif is_instance_valid(cockpit_cam):
		cockpit_cam.current = true
	if shuttle.get("touch_layer"):
		shuttle.touch_layer.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	input_hint = ""
	board_changed.emit(true)
	_refresh_ui()

func launch() -> bool:
	if not boarded or shuttle == null or not shuttle.launch_enabled or shuttle.flight_mode != Flight.FlightMode.DOCKED:
		return false
	bay_doors_target = 1.0
	if is_instance_valid(bay_door_left):
		bay_door_left.collision_layer = 0
	if is_instance_valid(bay_door_right):
		bay_door_right.collision_layer = 0
	var launch_vel: Vector3 = -shuttle.global_basis.z * 3.5 + Vector3(0.0, 0.25, 0.0)
	if not shuttle.undock(launch_vel):
		return false
	_play_sfx("lift", -5.0, 0.65)
	_play_sfx("clank", -9.0, 0.82)
	input_hint = ""
	if is_instance_valid(course):
		course.announce_current_gate(true)
	_refresh_ui()
	return true

func exit_shuttle() -> bool:
	if not boarded or shuttle == null:
		return false
	if shuttle.flight_mode == Flight.FlightMode.FREE:
		if not shuttle.can_dock(home):
			var reason: String = shuttle.dock_blocker_reason(home)
			input_hint = reason if not reason.is_empty() else "Return within 18 m, under 2.2 m/s and align with Bay 01 to dock."
			_refresh_ui()
			return false
		shuttle.dock(home)
		bay_doors_target = 0.0
		_play_sfx("clank", -7.0, 0.72)
	boarded = false
	if shuttle.get("touch_layer"):
		shuttle.touch_layer.visible = false
	if is_instance_valid(pilot):
		pilot.visible = true
		pilot.collision_layer = 1
		pilot.collision_mask = 1
		pilot.global_position = home_node.to_global(Vector3(3.3, 0.05, -0.4))
		pilot.velocity = Vector3.ZERO
	if not embedded:
		_sync_view()
	if view:
		view.current = true
	if is_instance_valid(cockpit_cam):
		cockpit_cam.current = false
	if is_instance_valid(chase_cam):
		chase_cam.current = false
	if not touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if is_instance_valid(voice_coach):
		voice_coach.stop()
	_play_sfx("lift", -10.0, 1.15)
	input_hint = ""
	board_changed.emit(false)
	_refresh_ui()
	return true

func _on_action_pressed():
	if boarded:
		_on_exit_pressed()
	elif can_board():
		board()
	elif near_station_entry():
		return_requested.emit()
	else:
		input_hint = "Walk to the shuttle or return arch."
		_refresh_ui()

func _on_launch_pressed():
	launch()

func _on_exit_pressed():
	exit_shuttle()

func _on_dock_requested():
	if shuttle.can_dock(home):
		shuttle.dock(home)
		if is_instance_valid(encounters):
			encounters.clear_wave()
		bay_doors_target = 0.0
		_play_sfx("clank", -6.0, 0.68)
		input_hint = "Docked in Bay 01 · Tap EXIT SHUTTLE to disembark"
		speak_guide("Magnetic clamps locked. Bay One sealed. Tap Exit Shuttle to return to the concourse.", true)
	else:
		var reason: String = shuttle.dock_blocker_reason(home)
		input_hint = "%s (or CONTROLS → RECOVER TO BAY 01)" % (reason if not reason.is_empty() else "Approach within 18 m, under 2.2 m/s and align with Bay 01")
	_refresh_ui()

func recover_to_bay() -> bool:
	if shuttle == null:
		return false
	shuttle.global_transform = Transform3D(home.basis.orthonormalized(), home.origin)
	shuttle.linear_velocity = Vector3.ZERO
	shuttle.angular_velocity = Vector3.ZERO
	shuttle.control_thrust = Vector3.ZERO
	shuttle.control_rotation = Vector3.ZERO
	shuttle.clear_touch_inputs()
	shuttle.freeze = true
	shuttle.flight_mode = Flight.FlightMode.DOCKED
	shuttle.flight_mode_changed.emit(shuttle.flight_mode)
	stuck_timer = 0.0
	bay_doors_target = 0.0
	if is_instance_valid(encounters):
		encounters.clear_wave()
	_play_sfx("clank", -6.0, 0.72)
	input_hint = "Recovered to Bay 01 · Tap LAUNCH or EXIT SHUTTLE"
	speak_guide("Emergency tow complete. Clamped in Bay One.", true)
	_refresh_ui()
	return true

func _on_recover_requested():
	recover_to_bay()

func _on_save_requested():
	save_requested.emit()
	if input_hint.is_empty():
		input_hint = "Flight state is ready to save."
	_refresh_ui()

func _on_fire_requested() -> Dictionary:
	if not boarded or not is_instance_valid(course):
		return {"fired": false, "hit": false, "destroyed": false, "target_hit": false}
	var res: Dictionary = course.fire_cannons()
	_refresh_ui()
	return res

func _on_camera_view_changed(view_mode: String):
	if not boarded:
		return
	var use_chase := (view_mode == "chase")
	if is_instance_valid(cockpit_cam):
		cockpit_cam.current = not use_chase
	if is_instance_valid(chase_cam):
		chase_cam.current = use_chase

func _on_auto_dock_changed(active: bool):
	if active:
		bay_doors_target = 1.0
		input_hint = "Auto-dock engaged — aligning with Bay 01"
		speak_guide("Auto-dock engaged — guiding to Bay One.", true)
	else:
		if shuttle != null and shuttle.flight_mode == Flight.FlightMode.FREE:
			input_hint = "Manual control active"
	_refresh_ui()

func _on_course_toggle_requested():
	if not is_instance_valid(course):
		return
	var active: bool = course.toggle_course()
	input_hint = "Flight course active · Fly through Gate %d" % (course.current_gate + 1) if active else "Flight course hidden · Tap COURSE to show"
	_refresh_ui()

func _direction_cue_to(world_target: Vector3) -> String:
	if shuttle == null:
		return ""
	var local: Vector3 = shuttle.global_transform.affine_inverse() * world_target
	if local.length_squared() < 0.01:
		return ""
	var off_ang: float = Vector3.FORWARD.angle_to(local.normalized())
	if off_ang <= deg_to_rad(15.0):
		return ""
	if off_ang > deg_to_rad(110.0):
		return "TURN AROUND ↺ · "
	if absf(local.x) >= absf(local.y):
		return "◀ TURN LEFT · " if local.x < 0.0 else "TURN RIGHT ▶ · "
	return "CLIMB ▲ · " if local.y > 0.0 else "DESCEND ▼ · "

func _refresh_ui():
	if status_label == null:
		return
	var is_free: bool = shuttle != null and shuttle.flight_mode == Flight.FlightMode.FREE
	var can_exit: bool = boarded and not is_free
	if buttons_box:
		# Place cockpit action bar below top-right HUD buttons so nothing overlaps.
		if boarded:
			buttons_box.anchor_top = 0.095
			buttons_box.anchor_bottom = 0.095
			buttons_box.offset_top = 0
			buttons_box.offset_bottom = 48
		else:
			buttons_box.anchor_top = 0.89
			buttons_box.anchor_bottom = 0.89
			buttons_box.offset_top = -28
			buttons_box.offset_bottom = 28

	var course_prompt := ""
	if is_free and is_instance_valid(course) and course.course_active and not course.course_completed and course.current_gate < course.gates.size():
		course_prompt = _direction_cue_to(course.gates[course.current_gate].global_position) + str(course.GATE_SPECS[course.current_gate].prompt)
	var voice_on: bool = shuttle != null and bool(shuttle.control_prefs.get("voice_tutorial", true))
	if is_instance_valid(guide_header):
		guide_header.visible = boarded
		guide_header.text = "PIP · FLIGHT CONTROL   [VOICE ON]" if voice_on else "PIP · FLIGHT CONTROL   [TEXT ONLY]"

	if embedded:
		var msg := input_hint if not input_hint.is_empty() else course_prompt
		if is_instance_valid(guide_card):
			guide_card.visible = boarded and not msg.is_empty()
		if not msg.is_empty():
			status_label.text = msg
		if buttons_box:
			buttons_box.visible = boarded
			action_button.visible = false
			launch_button.visible = boarded and not is_free and not touch_mode
			exit_button.visible = can_exit
			walk_pad.hide()
			look_pad.hide()
		return

	if not input_hint.is_empty():
		status_label.text = input_hint
	elif boarded and not course_prompt.is_empty():
		status_label.text = course_prompt
	elif boarded:
		status_label.text = "FREE FLIGHT  /  F Launch · T Dock · J/Click Fire · O Controls · G Course · V Assist · K Save" if is_free else "DOCKED  /  F or LAUNCH to undock · ESC to exit"
	elif near_station_entry():
		status_label.text = "Return to Atrium  /  Tap RETURN TO STATION" if touch_mode else "Return to Atrium  /  Press E"
	else:
		var distance := pilot.global_position.distance_to(home_node.to_global(Vector3(2.65,0,0))) if is_instance_valid(pilot) else INF
		status_label.text = "Dock 01  /  Shuttle bay" if distance<=BOARD_DISTANCE else "Walk along the lit concourse to the shuttle"
	if is_instance_valid(guide_card):
		guide_card.visible = true
	if buttons_box:
		buttons_box.visible = touch_mode or boarded
		action_button.text = "RETURN TO STATION" if near_station_entry() and not boarded else "BOARD SHUTTLE"
		action_button.visible = (can_board() or near_station_entry()) and not boarded
		launch_button.visible = boarded and not is_free and not touch_mode
		exit_button.visible = can_exit
		if boarded:
			walk_pad.hide()
			look_pad.hide()
		else:
			walk_pad.visible = touch_mode
			look_pad.visible = touch_mode

func near_station_entry() -> bool:
	return is_instance_valid(pilot) and pilot.global_position.distance_to(to_global(Vector3(0,0.0,18.2))) <= 2.8

func best_prompt() -> Dictionary:
	if not embedded or boarded or not is_instance_valid(pilot):
		return {}
	if near_station_entry():
		return {
			"title": "Return to Atrium",
			"actions": [{"key": KEY_Y, "label": "Y  Return to Atrium", "action": func(): return_requested.emit()}],
			"distance": pilot.global_position.distance_to(to_global(Vector3(0.0, 0.0, 18.2)))
		}
	if can_board():
		return {
			"title": "Shuttle · BAY 01",
			"actions": [{"key": KEY_Y, "label": "Y  Board shuttle", "action": board}],
			"distance": pilot.global_position.distance_to(home_node.to_global(Vector3(2.65, 0.0, 0.0)))
		}
	return {}

func get_flight_readout() -> Dictionary:
	return shuttle.flight_readout(home) if shuttle else {}
