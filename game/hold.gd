extends "res://lab.gd"

var assets := {}
var hull := StaticBody3D.new()
var push_direction := Vector3.ZERO
const EXO_TOOLS := ["exo_tool_hand","exo_tool_drill","exo_tool_pincer","exo_tool_welder","exo_tool_cutter"]
const EXO_TOOL_LABELS := ["HAND","DRILL","PINCER","WELDER","CUTTER"]
const EXO_DOCK_POS := Vector3(-8.22,0.0,2.5)
const EXO_STAND_POS := Vector3(-7.68,0.0,2.5)
var exo_node: Node3D
var exo_torso: Node3D
var exo_upper_arm_l: Node3D
var exo_upper_arm_r: Node3D
var exo_forearm_l: Node3D
var exo_forearm_r: Node3D
var exo_hand_r: Node3D
var exo_leg_l: Node3D
var exo_leg_r: Node3D
var exo_tool_nodes: Array[Node3D] = []
var exo_tool_index := 0
var in_exo := false
var exo_tool_pulse := 0.0
var exo_rest_pose := {}
var exo_hud: PanelContainer
var exo_hud_label: Label
var exo_slot_labels: Array[Label] = []
var exo_hud_enter_btn: Button
var exo_hud_use_btn: Button
var exo_hud_tool_btn: Button
var exo_hud_grab_btn: Button
var exo_hud_exit_btn: Button
var exo_cockpit: Node3D
var exo_fpv_mount: Node3D
var exo_fpv_tools: Array[Node3D] = []
var exo_beacon_light: OmniLight3D
var exo_arc_light: OmniLight3D
var exo_sparks: CPUParticles3D
var exo_tool_active_time := 0.0
var exo_tool_spin := 0.0
var exo_tool_base_rot := {}
var exo_arm_pitch_smooth := 0.0
var exo_crouch_smooth := 0.0
var exo_stride_last := 0.0
var exo_welds := {}
var held_resident: Node3D = null
var held_resident_mass := 65.0
var held_resident_label := ""
var dynamic_props: Array[RigidBody3D] = []
var welder_bot_node: Node3D
var welder_head_node: Node3D
var welder_beacon_node: Node3D
var prop_clock := 0.0

# Read the Blender exports directly so a fresh checkout can start without the editor.
func model(id: String, parent: Node3D):
 if not assets.has(id):
  var doc := GLTFDocument.new()
  var state := GLTFState.new()
  var raw := "res://"+id+".bytes"
  var err := doc.append_from_buffer(FileAccess.get_file_as_bytes(raw),"res://",state) if FileAccess.file_exists(raw) else doc.append_from_file("res://"+id+".glb",state)
  if err != OK:
   push_error("Could not load "+id)
   return
  var node := doc.generate_scene(state)
  parent.add_child(node)
  assets[id] = node
 else:
  parent.add_child(assets[id].duplicate())

func block(at: Vector3, size: Vector3, tilt := 0.0):
 var proxy := CollisionShape3D.new()
 var shape := BoxShape3D.new()
 shape.size = size
 proxy.shape = shape
 hull.add_child(proxy)
 proxy.position = at
 proxy.rotation.x = tilt
 return proxy

func load_item(id: String, at: Vector3, size: Vector3, kg: float) -> RigidBody3D:
 var body := RigidBody3D.new()
 MaterialBody.configure_rigid(body, MaterialBody.KIND_CARGO, id.capitalize(), kg)
 add_child(body)
 body.position = at
 var proxy := CollisionShape3D.new()
 if id=="oxygen":
  var cylinder := CylinderShape3D.new()
  cylinder.radius = size.x/2
  cylinder.height = size.y
  proxy.shape = cylinder
 else:
  var box := BoxShape3D.new()
  box.size = size
  proxy.shape = box
 body.add_child(proxy)
 model(id,body)
 cargo.append(body)
 return body

func lettering(at: Vector3, message: String, height: int, yaw := 0.0):
 var label := Label3D.new()
 add_child(label)
 label.position = at
 label.rotation.y = yaw
 label.text = message
 label.font_size = height
 label.outline_size = 0
 label.modulate = Color("ffe9bd")

func bay():
 drill = preload("res://drill.gd").new()
 add_child(drill)
 model("hold",self)
 add_child(hull)
 block(Vector3(0,-.2,0),Vector3(18,.4,28))
 block(Vector3(0,7,0),Vector3(18,.4,28))
 for side in [-1,1]:
  block(Vector3(8.7*side,3.4,0),Vector3(.85,6.8,28))
  block(Vector3(side*6,3.4,13.8),Vector3(6,6.8,.7))
  for z in range(-12,13,4):
   block(Vector3(7.36*side,5.85,z),Vector3(2.8,.56,.52))
  block(Vector3(3.25*side,6.49,0),Vector3(.68,.72,28))
  block(Vector3(.7*side,6,0),Vector3(.42,.42,28))
 block(Vector3(0,3.4,-13.8),Vector3(18,6.8,.7))
 block(Vector3(0,5.3,13.8),Vector3(6,3,.7))
 block(Vector3(0,2.7,-13.32),Vector3(5.8,5.4,.94))
 grips.append(block(Vector3(-5,1,-9),Vector3(6,2,7)))
 for i in 10:
  var h := (i+1)*RISER
  block(Vector3(-5,h/2,-.75-i*.5),Vector3(3,h,.5))
 for x in [-6.48,-3.52]:
  block(Vector3(x,1.56,-3),Vector3(.1,1.04,5.38),atan(.38))
 for z in [-11,-7]:
  grips.append(block(Vector3(-7,2.61,z),Vector3(1.4,1.22,1.2)))
 block(Vector3(2.8,1.86,-8),Vector3(9.6,.28,2.4))
 for x in [2,6.8]:
  block(Vector3(x,.87,-8),Vector3(.42,1.74,2.24))
 for z in [-9.14,-6.86]:
  for y in [2.45,3]:
   grips.append(block(Vector3(2.8,y,z),Vector3(9.6,.09,.09)))
  for x in [-1.9,0,1.9,3.8,5.7,7.5]:
   block(Vector3(x,2.5,z),Vector3(.075,1,.075))
 block(Vector3(0,5.5,2),Vector3(16,.55,.72))
 block(Vector3(4,5.16,2),Vector3(2,.72,1.25))
 block(Vector3(4,3,2),Vector3(1.65,.34,.54))
 for x in [3.47,4.53]:
  block(Vector3(x,4,2),Vector3(.07,1.85,.07))
 # A ribbed service cabinet provides a second route up the starboard side.
 grips.append(block(Vector3(7,1.85,-3),Vector3(2,3.7,3)))
 part(self,Vector3(7,1.85,-3),Vector3(2,3.7,3),DARK)
 for z in [-4.3,-1.7]:
  part(self,Vector3(5.98,1.85,z),Vector3(.1,3.7,.1),GOLD)
 for i in 10:
  part(self,Vector3(5.97,.25+i*.36,-3),Vector3(.075,.075,2.6),STEEL)
 part(self,Vector3(5.94,3.62,-3),Vector3(.04,.04,2.5),ICE,true)
 lettering(Vector3(7,2,-1.48),"SERVICE",84)
 load_item("locker",Vector3(0,.52,6),Vector3.ONE,8)
 load_item("locker",Vector3(4,.52,2),Vector3.ONE,32)
 load_item("locker",Vector3(4,1.54,2),Vector3.ONE,32)
 load_item("oxygen",Vector3(-2,.77,4),Vector3(.66,1.5,.66),16)
 load_item("oxygen",Vector3(5,.35,5),Vector3(.66,1.5,.66),16).rotation.z = PI/2
 load_item("spar",Vector3(0,.17,1),Vector3(2.6,.31,.3),12)
 load_item("locker",Vector3(6,2.52,-8),Vector3.ONE,8)
 lettering(Vector3(0,5.88,-13.29),"ASTERION    /    04",180)
 lettering(Vector3(-5,1.36,-5.45),"TRANSFER",95)
 lettering(Vector3(0,5.49,2.39),"04    /    HEAVY LIFT      •      8 000 KG",62)
 lettering(Vector3(0,4.55,13.4),"ATRIUM    /    01",166,PI)
 for s in [-1,1]:
  for z in [-10,-2,6]:
   lettering(Vector3(s*8.34,3.2,z),"C  /  %02d" % ((10-z)/4+1),150,-s*PI/2)
 var env := Environment.new()
 env.background_mode = Environment.BG_COLOR
 env.background_color = Color("162738")
 env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
 env.ambient_light_color = Color("b0c7e4")
 env.ambient_light_energy = .46
 env.tonemap_mode = Environment.TONE_MAPPER_ACES
 camera.environment = env
 for z in [-10,-3,4,11]:
  for side in [-1,1]:
   var light := OmniLight3D.new()
   add_child(light)
   light.position = Vector3(side*3.25,5.8,z)
   light.omni_range = 10
   light.light_energy = 3.8
   light.light_color = Color("ffdfa9") if side==1 else Color("b5ddff")
   light.shadow_enabled = z==4 and side==1
 var beacon := OmniLight3D.new()
 add_child(beacon)
 beacon.position = Vector3(0,3,-11)
 beacon.light_color = Color("43ffd0")
 beacon.light_energy = 3
 beacon.omni_range = 5
 _dress_cargo_hold()

func _place_hold_prop(id: String, pos: Vector3, yaw := 0.0, col_size := Vector3.ZERO, col_offset := Vector3.ZERO) -> Node3D:
 var node: Node3D = preload("res://art_model.gd").load_scene(id)
 if node == null:
  return null
 node.position = pos
 node.rotation.y = yaw
 add_child(node)
 if col_size != Vector3.ZERO:
  block(pos + col_offset, col_size)
 return node

func _spawn_dynamic_prop(id: String, label: String, kind: String, pos: Vector3, yaw: float, col_size: Vector3, mass_kg: float) -> RigidBody3D:
 var body := RigidBody3D.new()
 body.name = label.replace(" ", "")
 MaterialBody.configure_rigid(body, kind, label, mass_kg, {"weldable": true})
 body.position = pos + Vector3(0.0, col_size.y * 0.5, 0.0)
 body.rotation.y = yaw
 var col := CollisionShape3D.new()
 var box := BoxShape3D.new()
 box.size = col_size
 col.shape = box
 body.add_child(col)
 add_child(body)
 var vis: Node3D = preload("res://art_model.gd").load_scene(id)
 if vis != null:
  vis.position = Vector3(0.0, -col_size.y * 0.5, 0.0)
  body.add_child(vis)
 dynamic_props.append(body)
 return body

func _dress_cargo_hold():
 # Minimal wall-mounted dorsal attachment rack + articulated player exoskeleton on port wall
 _place_hold_prop("exo_dock_rack",EXO_DOCK_POS,PI*0.5)
 exo_node = _place_hold_prop("exoskeleton",EXO_STAND_POS,PI*0.5)
 if exo_node:
  _attach_exo_tools()
 # Industrial Cargo Hold dynamic crate stacks (outside cargo[] to preserve checkpoint size=7)
 _spawn_dynamic_prop("cargo_crate_stack","Crate Stack A",MaterialBody.KIND_CARGO,Vector3(-6.4,0.0,8.2),0.22,Vector3(2.0,1.0,1.1),64.0)
 _spawn_dynamic_prop("cargo_crate_stack","Crate Stack B",MaterialBody.KIND_CARGO,Vector3(6.6,0.0,8.4),-0.35,Vector3(2.0,1.0,1.1),64.0)
 _place_hold_prop("pipe_manifold",Vector3(-8.22,1.65,-3.5),PI*0.5)
 _place_hold_prop("pipe_manifold",Vector3(8.22,1.65,3.5),-PI*0.5)
 _place_hold_prop("cargo_crane_hoist",Vector3(0.0,3.85,-2.5),0.0)
 # Sleek rounded welding service robot as a true heavy dynamic body (mass 85 kg, zero-G & tool parity)
 var bot_body := RigidBody3D.new()
 bot_body.name = "WelderBot"
 MaterialBody.configure_rigid(bot_body, MaterialBody.KIND_ROBOT, "Welder Bot", 85.0, {"weldable": true})
 bot_body.position = Vector3(6.8, 0.52, -0.2)
 bot_body.rotation.y = -PI * 0.75
 var bot_col := CollisionShape3D.new()
 var bot_box := BoxShape3D.new()
 bot_box.size = Vector3(0.9, 1.05, 1.1)
 bot_col.shape = bot_box
 bot_body.add_child(bot_col)
 add_child(bot_body)
 dynamic_props.append(bot_body)
 welder_bot_node = preload("res://art_model.gd").load_scene("welder_bot")
 if welder_bot_node:
  welder_bot_node.position = Vector3(0.0, -0.52, 0.0)
  bot_body.add_child(welder_bot_node)
  welder_head_node = welder_bot_node.find_child("HeadUnit",true,false) as Node3D
  welder_beacon_node = welder_bot_node.find_child("BeaconDome",true,false) as Node3D
 _build_exo_hud()

func _attach_exo_tools():
 exo_tool_nodes.clear()
 exo_rest_pose.clear()
 exo_torso = exo_node.find_child("TorsoCage",true,false) as Node3D
 exo_upper_arm_l = exo_node.find_child("UpperArm_L",true,false) as Node3D
 exo_upper_arm_r = exo_node.find_child("UpperArm_R",true,false) as Node3D
 exo_forearm_l = exo_node.find_child("Forearm_L",true,false) as Node3D
 exo_forearm_r = exo_node.find_child("Forearm_R",true,false) as Node3D
 exo_hand_r = exo_node.find_child("Hand_R",true,false) as Node3D
 exo_leg_l = exo_node.find_child("Leg_L",true,false) as Node3D
 exo_leg_r = exo_node.find_child("Leg_R",true,false) as Node3D
 for part in [exo_torso,exo_upper_arm_l,exo_upper_arm_r,exo_forearm_l,exo_forearm_r,exo_leg_l,exo_leg_r]:
  if part != null:
   exo_rest_pose[part] = part.rotation
 # Hide baked-in overlapping forearm clutter so only the active swappable tool & clean hand render
 for clutter_name in ["Tool_MagGrapple","Tool_RotaryCutter","Tool_WelderArm","Tool_ForearmShield"]:
  var cn := exo_node.find_child(clutter_name,true,false) as Node3D
  if cn != null:
   cn.visible = false
 var mount := exo_forearm_r if exo_forearm_r != null else exo_node
 for tool_id in EXO_TOOLS:
  var tool_scene: Node3D = preload("res://art_model.gd").load_scene(tool_id)
  if tool_scene:
   # Snap quick-lock wrist collar cleanly onto right forearm tip (matches 32 deg forearm shell tilt)
   tool_scene.position = Vector3(0.02,-0.25,0.19)
   tool_scene.rotation.x = 0.558
   mount.add_child(tool_scene)
   exo_tool_nodes.append(tool_scene)
   exo_tool_base_rot[tool_scene] = tool_scene.rotation
 _build_exo_fx()
 _update_exo_tool_visibility()

func _build_exo_cockpit():
 if exo_cockpit != null or not is_instance_valid(camera):
  return
 exo_cockpit = Node3D.new()
 exo_cockpit.name = "ExoCockpitFrame"
 camera.add_child(exo_cockpit)
 var cage_mat := StandardMaterial3D.new()
 cage_mat.albedo_color = Color(0.16, 0.17, 0.19)
 cage_mat.metallic = 0.78
 cage_mat.roughness = 0.42
 var amber_mat := StandardMaterial3D.new()
 amber_mat.albedo_color = Color(0.88, 0.56, 0.10)
 amber_mat.metallic = 0.25
 amber_mat.roughness = 0.34
 var bars := [
  # Overhead roll-cage brow + dual amber hazard tabs
  [Vector3(0.0, 0.31, -0.44), Vector3(0.76, 0.032, 0.035), Vector3.ZERO, cage_mat],
  [Vector3(0.0, 0.292, -0.43), Vector3(0.18, 0.016, 0.022), Vector3.ZERO, amber_mat],
  # Left and right angled A-pillar roll-cage bars framing periphery without blocking center view
  [Vector3(-0.37, 0.02, -0.42), Vector3(0.028, 0.60, 0.032), Vector3(0.0, 0.0, -0.10), cage_mat],
  [Vector3(0.37, 0.02, -0.42), Vector3(0.028, 0.60, 0.032), Vector3(0.0, 0.0, 0.10), cage_mat],
  # Lower instrument/chin bar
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
  mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  exo_cockpit.add_child(mi)
 exo_beacon_light = OmniLight3D.new()
 exo_beacon_light.position = Vector3(0.0, 0.36, -0.20)
 exo_beacon_light.light_color = Color(1.0, 0.62, 0.14)
 exo_beacon_light.omni_range = 3.2
 exo_beacon_light.light_energy = 0.0
 exo_cockpit.add_child(exo_beacon_light)
 # Dedicated first-person right hydraulic arm mount so the active tool is visible in FPV
 exo_fpv_mount = Node3D.new()
 exo_fpv_mount.name = "ExoFpvToolMount"
 exo_fpv_mount.position = Vector3(0.40, -0.30, -0.52)
 exo_fpv_mount.rotation = Vector3(-0.08, PI + 0.22, 0.0)
 exo_cockpit.add_child(exo_fpv_mount)
 exo_fpv_tools.clear()
 for tool_id in EXO_TOOLS:
  var fpv_tool: Node3D = preload("res://art_model.gd").load_scene(tool_id)
  if fpv_tool != null:
   fpv_tool.scale = Vector3.ONE * 0.85
   exo_fpv_mount.add_child(fpv_tool)
   exo_fpv_tools.append(fpv_tool)
 exo_cockpit.visible = false

func _build_exo_fx():
 if exo_arc_light == null:
  exo_arc_light = OmniLight3D.new()
  exo_arc_light.omni_range = 4.6
  exo_arc_light.light_energy = 0.0
  exo_arc_light.visible = false
  add_child(exo_arc_light)
 if exo_sparks == null:
  exo_sparks = CPUParticles3D.new()
  exo_sparks.emitting = false
  exo_sparks.one_shot = false
  exo_sparks.amount = 28
  exo_sparks.lifetime = 0.32
  exo_sparks.explosiveness = 0.35
  exo_sparks.direction = Vector3.UP
  exo_sparks.spread = 85.0
  exo_sparks.initial_velocity_min = 1.6
  exo_sparks.initial_velocity_max = 4.4
  exo_sparks.gravity = Vector3(0, -4.5, 0)
  var sm := SphereMesh.new()
  sm.radius = 0.018
  sm.height = 0.036
  var smat := StandardMaterial3D.new()
  smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
  smat.albedo_color = Color(1.0, 0.82, 0.38)
  smat.emission_enabled = true
  smat.emission = Color(1.0, 0.72, 0.24)
  smat.emission_energy_multiplier = 3.5
  sm.material = smat
  exo_sparks.mesh = sm
  add_child(exo_sparks)
 _build_exo_cockpit()

func _build_exo_hud():
 if exo_hud != null:
  return
 var layer := CanvasLayer.new()
 layer.layer = 12
 add_child(layer)
 exo_hud = PanelContainer.new()
 exo_hud.anchor_left = 0.5
 exo_hud.anchor_right = 0.5
 exo_hud.anchor_top = 1.0
 exo_hud.anchor_bottom = 1.0
 exo_hud.offset_left = -220
 exo_hud.offset_right = 220
 exo_hud.offset_top = -100 if not touch_mode else -168
 exo_hud.offset_bottom = -38 if not touch_mode else -96
 var style := StyleBoxFlat.new()
 style.bg_color = Color(0.03,0.07,0.12,0.88)
 style.border_color = Color(0.92,0.62,0.16,0.88)
 style.set_border_width_all(2)
 style.set_corner_radius_all(8)
 style.content_margin_left = 14
 style.content_margin_right = 14
 style.content_margin_top = 7
 style.content_margin_bottom = 7
 exo_hud.add_theme_stylebox_override("panel",style)
 layer.add_child(exo_hud)
 var vbox := VBoxContainer.new()
 vbox.add_theme_constant_override("separation",4)
 exo_hud.add_child(vbox)
 var slot_row := HBoxContainer.new()
 slot_row.alignment = BoxContainer.ALIGNMENT_CENTER
 slot_row.add_theme_constant_override("separation",14)
 vbox.add_child(slot_row)
 exo_slot_labels.clear()
 for i in EXO_TOOL_LABELS.size():
  var sl := Label.new()
  sl.text = EXO_TOOL_LABELS[i]
  sl.add_theme_font_size_override("font_size",13)
  slot_row.add_child(sl)
  exo_slot_labels.append(sl)
 exo_hud_label = Label.new()
 exo_hud_label.text = "EXO"
 exo_hud_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
 exo_hud_label.add_theme_font_size_override("font_size",12)
 exo_hud_label.add_theme_color_override("font_color",Color(0.84,0.90,0.96))
 vbox.add_child(exo_hud_label)
 var btn_row := HBoxContainer.new()
 btn_row.add_theme_constant_override("separation",8)
 btn_row.visible = touch_mode
 vbox.add_child(btn_row)
 exo_hud_enter_btn = Button.new()
 exo_hud_enter_btn.text = "ENTER EXO"
 exo_hud_enter_btn.focus_mode = Control.FOCUS_NONE
 exo_hud_enter_btn.pressed.connect(toggle_exo)
 btn_row.add_child(exo_hud_enter_btn)
 exo_hud_use_btn = Button.new()
 exo_hud_use_btn.text = "USE"
 exo_hud_use_btn.focus_mode = Control.FOCUS_NONE
 exo_hud_use_btn.pressed.connect(use_exo_tool)
 btn_row.add_child(exo_hud_use_btn)
 exo_hud_tool_btn = Button.new()
 exo_hud_tool_btn.text = "TOOL"
 exo_hud_tool_btn.focus_mode = Control.FOCUS_NONE
 exo_hud_tool_btn.pressed.connect(cycle_exo_tool)
 btn_row.add_child(exo_hud_tool_btn)
 exo_hud_grab_btn = Button.new()
 exo_hud_grab_btn.text = "GRAB"
 exo_hud_grab_btn.focus_mode = Control.FOCUS_NONE
 exo_hud_grab_btn.pressed.connect(func(): grab())
 btn_row.add_child(exo_hud_grab_btn)
 exo_hud_exit_btn = Button.new()
 exo_hud_exit_btn.text = "EXIT"
 exo_hud_exit_btn.focus_mode = Control.FOCUS_NONE
 exo_hud_exit_btn.pressed.connect(toggle_exo)
 btn_row.add_child(exo_hud_exit_btn)
 exo_hud.visible = false

func _update_exo_hud():
 if exo_hud == null:
  return
 var near := exo_node != null and pilot.global_position.distance_to(exo_node.global_position) <= 3.6
 exo_hud.visible = in_exo or near
 if not exo_hud.visible:
  return
 var state_tag := "EXO ACTIVE" if in_exo else "EXO DOCK"
 if in_exo and held != null:
  state_tag += " • CLAMPED %.0f KG" % held.mass
 elif in_exo:
  state_tag += " • [J] Use  [U] Tool  [E] Clamp  [H] Exit"
 else:
  state_tag += " • [H] Enter  [U] Tool"
 exo_hud_label.text = state_tag
 for i in exo_slot_labels.size():
  var active := (i == exo_tool_index)
  exo_slot_labels[i].text = ("[" + EXO_TOOL_LABELS[i] + "]") if active else EXO_TOOL_LABELS[i]
  exo_slot_labels[i].add_theme_color_override("font_color", Color(1.0,0.82,0.28) if active else Color(0.56,0.64,0.72))
 exo_hud_enter_btn.visible = touch_mode and not in_exo
 exo_hud_use_btn.visible = touch_mode and in_exo
 exo_hud_tool_btn.visible = touch_mode
 exo_hud_grab_btn.visible = touch_mode and in_exo
 exo_hud_exit_btn.visible = touch_mode and in_exo

func _exo_cue(cue_name: String, pos: Vector3, vol := -6.0, pitch := 1.0):
 var sc = get("soundscape")
 if sc != null:
  sc.cue("Objects", cue_name, pos, vol, pitch)

func _weld_body(body: RigidBody3D, hit_pos: Vector3):
 if exo_welds.has(body):
  info("Already welded — switch to CUTTER to release")
  return
 body.linear_velocity = Vector3.ZERO
 body.angular_velocity = Vector3.ZERO
 body.freeze = true
 var bead := MeshInstance3D.new()
 var sm := SphereMesh.new()
 sm.radius = 0.055
 sm.height = 0.08
 var mat := StandardMaterial3D.new()
 mat.albedo_color = Color(0.28, 0.92, 1.0)
 mat.emission_enabled = true
 mat.emission = Color(0.25, 0.88, 1.0)
 mat.emission_energy_multiplier = 2.8
 sm.material = mat
 bead.mesh = sm
 body.add_child(bead)
 bead.global_position = hit_pos
 exo_welds[body] = bead
 info("WELDED   /   %.0f kg locked in place (use CUTTER to free)" % body.mass)

func _cut_weld_or_push(body: RigidBody3D, hit_pos: Vector3, dir: Vector3):
 if exo_welds.has(body):
  var bead = exo_welds[body]
  if is_instance_valid(bead):
   bead.queue_free()
  exo_welds.erase(body)
  body.freeze = false
  body.apply_impulse(dir * 18.0, hit_pos - body.global_position)
  info("CUT FREE   /   %.0f kg released" % body.mass)
 else:
  body.apply_impulse(dir * 26.0, hit_pos - body.global_position)
  info("EXO CUTTER   /   Impact impulse")

func _step_exo_tool_fx(dt: float):
 var holding_use := in_exo and Input.is_key_pressed(KEY_J)
 if holding_use:
  exo_tool_active_time = maxf(exo_tool_active_time, 0.14)
 else:
  exo_tool_active_time = maxf(0.0, exo_tool_active_time - dt)
 var active := in_exo and exo_tool_active_time > 0.0
 var label: String = EXO_TOOL_LABELS[exo_tool_index]
 if active and (label == "DRILL" or label == "CUTTER"):
  exo_tool_spin += dt * (28.0 if label == "DRILL" else 22.0)
 else:
  exo_tool_spin *= exp(-dt * 6.0)
 for i in exo_tool_nodes.size():
  var tn := exo_tool_nodes[i]
  if not is_instance_valid(tn):
   continue
  var base_r: Vector3 = exo_tool_base_rot.get(tn, tn.rotation)
  if i == exo_tool_index and label == "DRILL":
   tn.rotation = Vector3(base_r.x, base_r.y, base_r.z + exo_tool_spin)
  elif i == exo_tool_index and label == "CUTTER":
   tn.rotation = Vector3(base_r.x + sin(exo_tool_spin * 1.3) * 0.03, base_r.y, base_r.z)
  else:
   tn.rotation = base_r
 for i in exo_fpv_tools.size():
  var ft := exo_fpv_tools[i]
  if not is_instance_valid(ft):
   continue
  if i == exo_tool_index and label == "DRILL":
   ft.rotation = Vector3(0.0, 0.0, exo_tool_spin)
  elif i == exo_tool_index and label == "CUTTER":
   ft.rotation = Vector3(sin(exo_tool_spin * 1.3) * 0.03, 0.0, 0.0)
  else:
   ft.rotation = Vector3.ZERO
 var show_arc := active and (label == "DRILL" or label == "WELDER" or label == "CUTTER")
 if exo_arc_light:
  exo_arc_light.visible = show_arc
  if show_arc:
   var hit := ray(Vector3.FORWARD * 3.8, 5)
   var fx_pos: Vector3 = hit.position if not hit.is_empty() else (head.global_position - head.global_basis.z * 1.55)
   exo_arc_light.global_position = fx_pos
   if label == "WELDER":
    exo_arc_light.light_color = Color(0.32, 0.88, 1.0)
    exo_arc_light.light_energy = 3.2 + randf() * 2.4
   elif label == "CUTTER":
    exo_arc_light.light_color = Color(1.0, 0.58, 0.18)
    exo_arc_light.light_energy = 2.6 + randf() * 1.8
   else:
    exo_arc_light.light_color = Color(1.0, 0.80, 0.42)
    exo_arc_light.light_energy = 1.6 + randf() * 1.0
   if exo_sparks:
    exo_sparks.global_position = fx_pos
    exo_sparks.emitting = not hit.is_empty()
    if not hit.is_empty():
     exo_sparks.direction = hit.normal
     if label == "DRILL" and hit.get("collider") is RigidBody3D:
      var rb: RigidBody3D = hit.collider
      rb.apply_central_force(-head.global_basis.z * 210.0)
  elif exo_sparks:
   exo_sparks.emitting = false
 elif exo_sparks:
  exo_sparks.emitting = false

func use_exo_tool():
 if not in_exo:
  return
 exo_tool_pulse = 0.28
 exo_tool_active_time = 0.55
 var label: String = EXO_TOOL_LABELS[exo_tool_index]
 if label == "HAND" or label == "PINCER":
  if held != null and label == "PINCER":
   var thrown := held
   held = null
   var launch_imp := -head.global_basis.z * maxf(14.0, thrown.mass * 8.5)
   thrown.apply_central_impulse(launch_imp)
   impulse(launch_imp)
   _exo_cue("clank", thrown.global_position, -4.0, 0.72)
   info("EXO PINCER   /   High-force launch (%.0f kg)" % thrown.mass)
  else:
   grab()
   info("EXO " + label + "   /   " + ("Clamped %.0f kg" % held.mass if held else "Grab ready"))
  return
 var hit := ray(Vector3.FORWARD * 3.8, 5)
 var dir := -head.global_basis.z
 if label == "DRILL":
  var res_hit := MaterialBody.apply_world_impulse_any(get_tree(), hit.get("collider"), dir * 32.0, hit.get("position", head.global_position))
  if bool(res_hit.get("applied", false)):
   info("EXO DRILL   /   Boring %s (%.0f kg %s)" % [str(res_hit.label), float(res_hit.mass_kg), str(res_hit.kind)])
  else:
   info("EXO DRILL   /   Core auger spinning")
  _exo_cue("lift", head.global_position, -7.0, 1.35)
 elif label == "WELDER":
  if hit.get("collider") is RigidBody3D:
   _weld_body(hit.collider, hit.position)
  elif not hit.is_empty() and MaterialBody.apply_world_impulse_any(get_tree(), hit.get("collider"), dir * 6.0, hit.position).get("applied", false):
   info("EXO WELDER   /   Cannot weld living/mobile actor — impulse applied")
  else:
   info("EXO WELDER   /   Aim at loose cargo or robot to tack-weld")
  _exo_cue("clank", head.global_position, -8.0, 1.8)
 elif label == "CUTTER":
  if hit.get("collider") is RigidBody3D:
   _cut_weld_or_push(hit.collider, hit.position, dir)
  else:
   var cut_hit := MaterialBody.apply_world_impulse_any(get_tree(), hit.get("collider"), dir * 26.0, hit.get("position", head.global_position))
   if bool(cut_hit.get("applied", false)):
    info("EXO CUTTER   /   Impact on %s (%.0f kg %s)" % [str(cut_hit.label), float(cut_hit.mass_kg), str(cut_hit.kind)])
   else:
    info("EXO CUTTER   /   Rotary blade engaged")
  _exo_cue("lift", head.global_position, -6.0, 1.6)

func _update_exo_tool_visibility():
 for i in exo_tool_nodes.size():
  exo_tool_nodes[i].visible = (i == exo_tool_index)
 for i in exo_fpv_tools.size():
  exo_fpv_tools[i].visible = (i == exo_tool_index)
 if exo_hand_r != null:
  exo_hand_r.visible = false

func _reset_exo_limbs():
 for part in exo_rest_pose.keys():
  if is_instance_valid(part):
   part.rotation = exo_rest_pose[part]

func _pose_exo_limbs(dt: float):
 var stride_sin := sin(suit.phase * TAU) * suit.pace
 var crouch_target := clampf((1.58 - head.position.y) / 0.6, 0.0, 1.0)
 var pitch_target := clampf(-head.rotation.x * 0.72, -0.75, 0.75)
 # Hydraulic inertia: arms & torso trail pilot aim slightly like heavy servos
 var k := 1.0 - exp(-dt * 7.5)
 exo_arm_pitch_smooth = lerpf(exo_arm_pitch_smooth, pitch_target, k)
 exo_crouch_smooth = lerpf(exo_crouch_smooth, crouch_target, k)
 exo_tool_pulse = maxf(0.0, exo_tool_pulse - dt)
 var recoil := sin(exo_tool_pulse * PI / 0.28) * 0.24 if exo_tool_pulse > 0.0 else 0.0
 # Deep metallic loader footstep clank on stride zero-crossings
 if in_exo and pilot.is_on_floor() and suit.pace > 0.25:
  if (exo_stride_last <= 0.0 and stride_sin > 0.0) or (exo_stride_last >= 0.0 and stride_sin < 0.0):
   _exo_cue("clank", pilot.global_position, -10.5, 0.56 + randf() * 0.08)
 exo_stride_last = stride_sin
 if exo_leg_l:
  var base_l: Vector3 = exo_rest_pose.get(exo_leg_l,Vector3.ZERO)
  exo_leg_l.rotation.x = base_l.x + stride_sin * 0.44 - exo_crouch_smooth * 0.34
 if exo_leg_r:
  var base_r: Vector3 = exo_rest_pose.get(exo_leg_r,Vector3.ZERO)
  exo_leg_r.rotation.x = base_r.x - stride_sin * 0.44 - exo_crouch_smooth * 0.34
 if exo_torso:
  var base_t: Vector3 = exo_rest_pose.get(exo_torso,Vector3.ZERO)
  exo_torso.rotation.x = base_t.x + exo_crouch_smooth * 0.20 + suit.lean.x * 0.35
  exo_torso.rotation.z = base_t.z + suit.lean.z * 0.30
 if exo_upper_arm_l:
  var base_ual: Vector3 = exo_rest_pose.get(exo_upper_arm_l,Vector3.ZERO)
  var lift_l := -0.62 + exo_arm_pitch_smooth * 0.55 if held != null else -stride_sin * 0.30
  exo_upper_arm_l.rotation.x = base_ual.x + lift_l
 if exo_forearm_l:
  var base_fal: Vector3 = exo_rest_pose.get(exo_forearm_l,Vector3.ZERO)
  exo_forearm_l.rotation.x = base_fal.x + (-0.48 if held != null else -0.10 - maxf(0.0, -stride_sin) * 0.18)
 if exo_upper_arm_r:
  var base_uar: Vector3 = exo_rest_pose.get(exo_upper_arm_r,Vector3.ZERO)
  exo_upper_arm_r.rotation.x = base_uar.x - (0.58 if held != null else 0.40) + exo_arm_pitch_smooth * 0.60 - recoil * 0.35
 if exo_forearm_r:
  var base_far: Vector3 = exo_rest_pose.get(exo_forearm_r,Vector3.ZERO)
  exo_forearm_r.rotation.x = base_far.x - 0.58 + exo_arm_pitch_smooth * 0.42 - recoil

func pilot_mass_kg() -> float:
 return MaterialBody.EXO_PILOT_MASS_KG if in_exo else MaterialBody.PILOT_MASS_KG

func _set_held_resident_collision(actor_node: Node3D, ignore: bool):
 if not is_instance_valid(actor_node) or not is_instance_valid(pilot):
  return
 var hp := actor_node.find_child("HitProxy", false, false)
 if hp is PhysicsBody3D:
  if ignore:
   pilot.add_collision_exception_with(hp)
  else:
   pilot.remove_collision_exception_with(hp)

func grab():
 if held:
  held = null
  return
 if held_resident != null:
  _set_held_resident_collision(held_resident, false)
  MaterialBody.apply_world_impulse_any(get_tree(), held_resident, -head.global_basis.z * 1.5, held_resident.global_position)
  info("Released " + held_resident_label)
  held_resident = null
  return
 var reach := 6.0 if in_exo else 4.5
 var hit := ray(Vector3.FORWARD * reach, 5)
 var col: Node = hit.get("collider")
 if col is RigidBody3D:
  held = col
  var lbl := str(col.get_meta("body_label", "Cargo"))
  var display_mass := float(col.get_meta("effective_grab_mass", held.mass))
  info(("EXO GRAB   " if in_exo else "") + "%s (%.0f kg)   /   Throw or drop" % [lbl, display_mass])
  return
 if col != null:
  var match_actor := MaterialBody.find_actor_for(get_tree(), col)
  if not match_actor.is_empty():
   var ainfo: Dictionary = match_actor.info
   var actor_node: Node3D = match_actor.actor
   if is_instance_valid(actor_node):
    held_resident = actor_node
    held_resident_mass = float(ainfo.get("mass_kg", 65.0))
    held_resident_label = str(ainfo.get("label", "Actor"))
    _set_held_resident_collision(held_resident, true)
    MaterialBody.apply_world_impulse_any(get_tree(), col, Vector3.UP * 1.2, actor_node.global_position)
    info(("EXO CLAMP   " if in_exo else "GRAB   ") + "%s (%.0f kg %s)   /   Fire to throw   E to release" % [held_resident_label, held_resident_mass, str(ainfo.get("kind", "human"))])
    return
 info("Aim at cargo, robot, or resident within %.1f m" % reach)

func cycle_exo_tool():
 if exo_tool_nodes.is_empty():
  return
 exo_tool_index = (exo_tool_index + 1) % exo_tool_nodes.size()
 _update_exo_tool_visibility()
 _update_exo_hud()
 info("EXO TOOL   /   " + EXO_TOOL_LABELS[exo_tool_index])

func toggle_exo():
 if exo_node == null:
  return
 if in_exo:
  in_exo = false
  exo_tool_active_time = 0.0
  if is_instance_valid(suit):
   suit.in_exo = false
   suit.scale = Vector3.ONE
  if is_instance_valid(exo_node):
   exo_node.scale = Vector3.ONE
   exo_node.visible = true
  if is_instance_valid(equipment):
   equipment.visible = true
  if exo_cockpit:
   exo_cockpit.visible = false
  _reset_exo_limbs()
  if pilot.global_position.distance_to(EXO_STAND_POS) < 4.0:
   exo_node.position = EXO_STAND_POS
   exo_node.rotation.y = PI*0.5
  _exo_cue("clank", pilot.global_position, -6.0, 0.68)
  info("Exited exoskeleton")
 else:
  if pilot.global_position.distance_to(exo_node.global_position) <= 3.6:
   in_exo = true
   # Holster handheld rifle/pistol/scanner while piloting the mechanical frame
   if is_instance_valid(equipment):
    equipment.visible = false
   _exo_cue("lift", pilot.global_position, -5.0, 0.72)
   info("Exoskeleton active   /   J   Use/Hold tool     U   Cycle tool     E   Clamp cargo     H   Exit")
  else:
   info("Move closer to the exoskeleton dock")
 _update_exo_hud()

func hands_busy() -> bool:
 return climb_face!=null or not path.is_empty() or gripping

func fire():
 if hands_busy():
  return
 if held_resident != null and is_instance_valid(held_resident):
  var direction := -head.global_basis.z
  var throw_imp := direction * maxf(160.0, held_resident_mass * 3.8)
  _set_held_resident_collision(held_resident, false)
  MaterialBody.apply_world_impulse_any(get_tree(), held_resident, throw_imp, held_resident.global_position)
  impulse(throw_imp)
  info("Threw " + held_resident_label)
  held_resident = null
  cooldown = 0.4
  return
 super.fire()

func _unhandled_input(event):
 if event is InputEventKey and event.pressed and not event.echo:
  if event.keycode==KEY_H:
   toggle_exo()
   return
  if event.keycode==KEY_U and (in_exo or (exo_node!=null and pilot.global_position.distance_to(exo_node.global_position)<=3.6)):
   cycle_exo_tool()
   return
  if event.keycode==KEY_J and in_exo:
   use_exo_tool()
   return
  if event.keycode==KEY_Q and not (gravity_index_at(pilot.global_position)==3 and not boots):
   grip_requested = true
  if event.keycode==KEY_SPACE and not held:
   reach_requested = true
  if event.keycode==KEY_E and hands_busy():
   return
 super._unhandled_input(event)

func look(delta: Vector2):
 if orbit:
  super.look(delta)
 elif held and Input.is_key_pressed(KEY_SHIFT):
  var axis := head.global_basis * Vector3(delta.y,delta.x,0)
  held.angular_velocity = (held.angular_velocity + axis*.035).limit_length(3)
 elif gravity_index_at(pilot.global_position)==3 and not boots:
  head.rotate_object_local(Vector3.UP,-delta.x*.0025)
  head.rotate_object_local(Vector3.RIGHT,-delta.y*.0025)
 else:
  super.look(delta)

func _physics_process(dt):
 prop_clock += dt
 if welder_head_node:
  welder_head_node.rotation.y = sin(prop_clock * 0.7) * 0.35
 if welder_beacon_node:
  welder_beacon_node.rotation.y += dt * 3.0
 if in_exo and exo_node:
  # Seat the exoskeleton cleanly around the pilot and keep pilot tucked inside the open roll-cage
  var back_offset := Basis(Vector3.UP, pilot.rotation.y) * Vector3(0.0, 0.0, 0.18 if not third else 0.04)
  exo_node.scale = Vector3(1.18, 1.12, 1.18)
  exo_node.position = Vector3(pilot.position.x + back_offset.x, maxf(0.0, pilot.position.y), pilot.position.z + back_offset.z)
  exo_node.rotation.y = pilot.rotation.y + PI
  if is_instance_valid(suit):
   suit.in_exo = true
   suit.scale = Vector3(0.84, 0.88, 0.84)
  if is_instance_valid(equipment):
   equipment.visible = false
  if exo_cockpit:
   exo_cockpit.visible = not third and not orbit
  # Hide the 3rd-person exo mesh in 1st-person so the yellow chest bar never blocks the camera
  exo_node.visible = third or orbit
  if exo_beacon_light:
   exo_beacon_light.light_energy = 1.6 if fmod(prop_clock, 1.1) < 0.22 else 0.0
  _pose_exo_limbs(dt)
  if held != null and not held.has_meta("active_humanoid"):
   var target_pt := head.global_position - head.global_basis.z * 1.95
   var extra := target_pt - held.global_position
   held.apply_central_force(held.mass * (extra * 26.0 + 5.5 * (pilot.velocity - held.linear_velocity)))
 elif exo_cockpit:
  exo_cockpit.visible = false
 if held_resident != null:
  if not is_instance_valid(held_resident):
   held_resident = null
  else:
   var dist := 2.1 if in_exo else 1.85
   var target_r := head.global_position - head.global_basis.z * dist
   target_r.y = maxf(0.15, target_r.y - 0.65)
   var wall_q := PhysicsRayQueryParameters3D.create(head.global_position, target_r, 1, [pilot.get_rid()])
   var wall_hit := get_world_3d().direct_space_state.intersect_ray(wall_q)
   if not wall_hit.is_empty():
    var pull_dir: Vector3 = (head.global_position - wall_hit.position).normalized()
    target_r = wall_hit.position + pull_dir * 0.45
    target_r.y = maxf(0.15, target_r.y)
   held_resident.global_position = held_resident.global_position.lerp(target_r, 1.0 - exp(-dt * 12.0))
 _step_exo_tool_fx(dt)
 _update_exo_hud()
 var free := gravity_index_at(pilot.global_position)==3 and not boots
 if free:
  var roll := int(Input.is_key_pressed(KEY_Z))-int(Input.is_key_pressed(KEY_C))
  head.rotate_object_local(Vector3.BACK,roll*dt*1.6)
  head.basis = head.basis.orthonormalized()
  if not gripping and Input.is_key_pressed(KEY_Q) and not held:
   var hit := ray(Vector3.FORWARD*1.65)
   gripping = hit.get("collider")==hull
   if gripping:
    push_direction = hit.normal
    hand_contact = hit.position
  if gripping:
   if not Input.is_key_pressed(KEY_Q):
    gripping = false
    pilot.velocity = push_direction*3
 else:
  gripping = false
  if pilot.motion_mode==CharacterBody3D.MOTION_MODE_FLOATING:
   var front := -head.global_basis.z
   pilot.rotation.y = atan2(-front.x,-front.z)
   head.rotation = Vector3(asin(clampf(front.y,-.99,.99)),0,0)
 if held and Input.is_key_pressed(KEY_SHIFT):
  held.angular_velocity *= exp(-dt*5)
 reaching = hands_busy()
 slide_pose = sliding
 if climb_face:
  hand_contact = pilot.position-outward*.4
  hand_contact.y = minf(top(climb_face),pilot.position.y+1.57)
 super._physics_process(dt)
 # lab.gd updates equipment.visible every frame; keep handheld weapons holstered while piloting the exo
 if in_exo and is_instance_valid(equipment):
  equipment.visible = false
 if in_exo and is_instance_valid(hud):
  hud.text = hud.text.replace("[ RIFLE ]", "[ EXO ]").replace("[ PISTOL ]", "[ EXO ]").replace("[ SCANNER ]", "[ EXO ]")
 grip_requested = false
 reach_requested = false
 if timer>0 and notice.text in ["Game saved","Game restored","No saved game yet","Cannot read this saved game","Could not save game"]:
  return
 if touch_mode:
  if climb_face:
   notice.text = "Jump to pull up     Grip to drop" if hanging() else "Move pad to climb"
  elif orbit:
   notice.text = "Drag to orbit     Tap ORBIT to return"
  elif timer<=0:
   notice.text = "Hold TURN and drag to rotate cargo" if held else ""
  return
 if not path.is_empty():
  notice.text = "Pulling up" if not vault else "Vaulting"
 elif climb_face:
  notice.text = ("HANGING   /   Space   Pull up" if hanging() else "CLIMB   /   W S   Up or down") + "     A D   Traverse     Q   Drop"
 elif gripping:
  notice.text = "GRIP    /    WASD   Traverse     Release Q to push off"
 elif low:
  notice.text = "Sliding" if sliding else "Crouched    /    Release Ctrl to stand when clear"
 elif held:
  notice.text = "Space or click   Throw     E   Release     Shift + mouse   Rotate"
 elif free:
  notice.text = "Space / Ctrl   Thrust     Z / C   Roll     Q   Grip     B   Boots"
 elif timer<=0:
  if in_exo:
   notice.text = ""
  elif exo_node!=null and pilot.global_position.distance_to(exo_node.global_position)<=3.6:
   notice.text = ""
  else:
   notice.text = "Ctrl   Crouch     Shift   Sprint     Q   Climb / drop     Space   Jump / vault     E   Cargo     G   Gravity     B   Boots"

var grips: Array[CollisionShape3D] = []
var climb_face: CollisionShape3D
var outward := Vector3.ZERO
var path: Array[Vector3] = []
var low := false
var sliding := false
var vault := false
var grip_requested := false
var reach_requested := false
var consume_jump := false

func reset_posture_and_traversal():
 climb_face = null
 path.clear()
 low = false
 sliding = false
 vault = false
 consume_jump = false
 floor_grace = 0.0
 jump_buffer = 0.0
 gripping = false
 if is_instance_valid(pilot):
  pilot.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
 if is_instance_valid(posture) and posture.shape is CapsuleShape3D:
  posture.shape.height = 1.84
  posture.position.y = 0.92
 if is_instance_valid(head):
  head.position.y = 1.58

func can_jump() -> bool:
 return not low and not consume_jump

func stance(dt: float, free: bool):
 var duck := not free and Input.is_key_pressed(KEY_CTRL)
 if duck and not low:
  sliding = pilot.is_on_floor() and pilot.velocity.length()>5.2
  low = true
 elif not duck and low and not pilot.test_move(pilot.global_transform,Vector3.UP*.65):
  low = false
 if not low or not pilot.is_on_floor():
  sliding = false
 var height := 1.20 if low else 1.84
 if not is_equal_approx(posture.shape.height,height):
  posture.shape.height = height
  posture.position.y = height/2

 head.position.y = move_toward(head.position.y,.98 if low else 1.58,dt*4.8)
 if in_exo:
  walk_speed = 4.6 if Input.is_key_pressed(KEY_SHIFT) else 3.2
 else:
  walk_speed = 2.2 if low else (6.8 if Input.is_key_pressed(KEY_SHIFT) and not held else 4.6)

func top(face: CollisionShape3D) -> float:
 return face.global_position.y + face.shape.size.y*.5

func hanging() -> bool:
 return pilot.position.y >= top(climb_face)-1.48

func probe(level: float) -> Dictionary:
 var start := pilot.position + Vector3.UP*level
 var query := PhysicsRayQueryParameters3D.create(start,start-pilot.basis.z*.95,1,[pilot.get_rid()])
 return get_world_3d().direct_space_state.intersect_ray(query)

func try_grip():
 for level in [1.55,1.0,.48]:
  var hit := probe(level)
  if hit.get("collider")!=hull:
   continue
  var face := hull.shape_owner_get_owner(hull.shape_find_owner(hit.shape)) as CollisionShape3D
  if not face in grips or hit.normal.dot(pilot.basis.z)<.75:
   continue
  outward = hit.normal
  var rise := top(face)-pilot.position.y
  # The two horizontal rails form one obstacle. Use the upper bar for clearance.
  if face.shape.size.y<.1:
   if not reach_requested or rise>1.3:
    continue
   begin_crossing(face,maxf(rise,1.05),true)
  elif rise<=1.35:
   begin_crossing(face,rise,false)
  elif grip_requested:
   climb_face = face
   pilot.velocity = Vector3.ZERO
  return

func begin_crossing(face: CollisionShape3D, rise: float, over: bool):
 var up := Vector3.UP*(rise+.08)
 var extent: float = face.shape.size.dot(outward.abs())*.5
 var gap := (pilot.position-face.global_position).dot(outward)-extent
 var across := -outward*(gap+(.68 if over else .52))
 var lifted := pilot.global_transform.translated(up)
 if pilot.test_move(pilot.global_transform,up) or pilot.test_move(lifted,across):
  info("No room to climb here")
  return
 hand_contact = pilot.position-outward*gap+Vector3.UP*rise
 path.assign([lifted.origin,lifted.origin+across])
 vault = over
 climb_face = null
 consume_jump = true
 pilot.velocity = Vector3.ZERO

func climb(dt: float):
 var side := Vector3.UP.cross(outward)
 var delta_x := int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A))
 var delta_y := int(Input.is_key_pressed(KEY_W))-int(Input.is_key_pressed(KEY_S))
 var offset := pilot.position-climb_face.global_position
 var limit: float = climb_face.shape.size.dot(side.abs())*.5-.25
 var along := clampf(offset.dot(side)+delta_x*dt*1.65,-limit,limit)
 var target_y := minf(pilot.position.y+delta_y*dt*2,top(climb_face)-1.46)
 var distance: float = climb_face.shape.size.dot(outward.abs())*.5+.4
 var target := climb_face.global_position+side*along+outward*distance
 target.y = target_y
 var hit := pilot.move_and_collide((target-pilot.position).limit_length(dt*3))
 if delta_y<0 and hit and hit.get_normal().y>.7:
  climb_face = null

func move_pilot(dt: float):
 var free := gravity_index_at(pilot.global_position)==3 and not boots
 if not Input.is_key_pressed(KEY_SPACE):
  consume_jump = false
 if free:
  climb_face = null
  path.clear()
 if climb_face and grip_requested:
  climb_face = null
  pilot.velocity = Vector3.ZERO
  return
 if not climb_face and path.is_empty():
  stance(dt,free)
  if not free and not held and not low and (grip_requested or reach_requested):
   try_grip()
 if climb_face and reach_requested and hanging():
  begin_crossing(climb_face,top(climb_face)-pilot.position.y,false)
 if not path.is_empty():
  var step := pilot.position.move_toward(path[0],dt*(5.2 if vault else 3.8))
  if pilot.move_and_collide(step-pilot.position):
   path.clear()
  elif pilot.position.distance_to(path[0])<.001:
   path.pop_front()
 elif climb_face:
  climb(dt)
 elif sliding:
  pilot.velocity = pilot.velocity.move_toward(Vector3.ZERO,dt*6)
  pilot.velocity.y = -.1
  pilot.move_and_slide()
  sliding = pilot.velocity.length()>2.3
 elif gripping and free:
  var direction := Vector3.ZERO
  direction.x = int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A))
  direction.y = int(Input.is_key_pressed(KEY_W))-int(Input.is_key_pressed(KEY_S))
  var motion := (head.global_basis*direction).slide(push_direction).limit_length(1)*dt*1.6
  var query := PhysicsRayQueryParameters3D.create(head.global_position+motion,head.global_position+motion-push_direction*1.7,1,[pilot.get_rid()])
  if get_world_3d().direct_space_state.intersect_ray(query).get("collider")==hull:
   pilot.move_and_collide(motion)
   hand_contact += motion
 else:
  super.move_pilot(dt)

func movement_snapshot() -> Dictionary:
 return {"low":low,"face":grips.find(climb_face),"normal":outward,"path":path,"vault":vault,"contact":hand_contact}

func valid_movement(data: Dictionary) -> bool:
 return data.has_all(["low","face","normal","path","vault","contact"]) and data.face in range(-1,grips.size()) and data.path is Array and data.normal is Vector3 and data.contact is Vector3

func restore_movement(data: Dictionary):
 low = data.low
 posture.shape.height = 1.2 if low else 1.84
 posture.position.y = posture.shape.height/2
 climb_face = grips[data.face] if data.face>=0 else null
 outward = data.normal
 hand_contact = data.contact
 path.assign(data.path)
 vault = data.vault
 sliding = false
 grip_requested = false
 reach_requested = false
 consume_jump = false
