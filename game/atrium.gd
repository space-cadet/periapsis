extends "res://hold.gd"

# The cargo bay ends at +14 m. Face the plaza away from its rear door.
const DOCK := Transform3D(Basis(Vector3.LEFT,Vector3.UP,Vector3.FORWARD),Vector3(0,0,29))

const PEARL := Color("d9d8c9")
const BLUE := Color("256078")
const COPPER := Color("ea944b")

func sign_at(at: Vector3, words: String, yaw := 0.0):
 var label := Label3D.new()
 add_child(label)
 label.position = at
 label.rotation.y = yaw
 label.font_size = 148
 label.text = words
 label.modulate = Color("fff3db")

func bay():
 super()
 var start := get_child_count()
 build_plaza()
 for i in range(start,get_child_count()):
  var node := get_child(i) as Node3D
  if node:
   node.transform = DOCK*node.transform
 camera.environment = null
 toggle_residents()

func add_prop(at: Vector3, size: Vector3, tint: Color, kg: float, is_cylinder := false, glow_strip := false) -> RigidBody3D:
 var body := RigidBody3D.new()
 body.mass = kg
 body.collision_layer = 4
 body.collision_mask = 5
 body.continuous_cd = true
 body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
 body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
 add_child(body)
 body.position = at
 var col := CollisionShape3D.new()
 var mesh := MeshInstance3D.new()
 if is_cylinder:
  var cyl := CylinderShape3D.new()
  cyl.radius = size.x*0.5
  cyl.height = size.y
  col.shape = cyl
  var cmesh := CylinderMesh.new()
  cmesh.top_radius = size.x*0.5
  cmesh.bottom_radius = size.x*0.5
  cmesh.height = size.y
  mesh.mesh = cmesh
 else:
  var box := BoxShape3D.new()
  box.size = size
  col.shape = box
  var bmesh := BoxMesh.new()
  bmesh.size = size
  mesh.mesh = bmesh
 var mat := StandardMaterial3D.new()
 mat.albedo_color = tint
 mat.metallic = 0.28
 mat.roughness = 0.48
 mesh.material_override = mat
 body.add_child(col)
 body.add_child(mesh)
 if glow_strip:
  part(body,Vector3(0,size.y*0.28 if is_cylinder else size.y*0.52,0.0 if is_cylinder else 0.0),Vector3(size.x*0.72,0.035,size.z*0.72),ICE,true)
 props.append(body)
 return body

func build_plaza():
 var sun := DirectionalLight3D.new()
 sun.rotation_degrees = Vector3(-38,-32,0)
 sun.light_color = Color("fff2d6")
 sun.light_energy = 1.65
 sun.shadow_enabled = true
 sun.directional_shadow_max_distance = 55
 add_child(sun)
 var sky := WorldEnvironment.new()
 sky.environment = Environment.new()
 sky.environment.background_mode = Environment.BG_COLOR
 sky.environment.background_color = Color("071830")
 sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
 sky.environment.ambient_light_color = Color("ccdeff")
 sky.environment.ambient_light_energy = .84
 add_child(sky)
 solid(Vector3(0,-.2,0),Vector3(40,.4,30),PEARL)
 solid(Vector3(0,9.4,15),Vector3(40,11.2,.4),BLUE)
 sign_at(Vector3(0,3.25,14.3),"CARGO   /   DRONE DRILL",PI)
 solid(Vector3(0,3.25,14.15),Vector3(6,.78,.15),BLUE)
 for side in [-1,1]:
  solid(Vector3(side*11.5,1.9,15),Vector3(17,3.8,.4),BLUE)
  if side==1:
   solid(Vector3(20,7.5,0),Vector3(.4,15,30),PEARL)
  else:
   solid(Vector3(-20,10.25,0),Vector3(.4,9.5,30),PEARL)
   for end in [-1,1]:
    solid(Vector3(-20,2.75,end*13.25),Vector3(.4,5.5,3.5),PEARL)
   var garden := preload("res://window_garden.gd").new()
   garden.name = "WindowGarden"
   garden.position = Vector3(-16.9,0,0)
   garden.rotation.y = PI/2
   add_child(garden)
  solid(Vector3(side*4,2,12),Vector3(.5,4,6),BLUE)
  part(self,Vector3(side*3.71,2,9),Vector3(.08,3.8,.12),ICE,true)
  for z in range(-12,15,6):
   if side==1 or abs(z)==12:
    solid(Vector3(side*19.4,7.5,z),Vector3(.8,15,.6),BLUE)
 solid(Vector3(0,4,12),Vector3(8,.4,6),BLUE)
 sign_at(Vector3(0,4.7,8.7),"DOCK  01",PI)
 for x in range(-18,20,6):
  part(self,Vector3(x,15,0),Vector3(.6,.6,30),BLUE)
  part(self,Vector3(x,.002,0),Vector3(.025,.003,30),BLUE)
 for z in range(-12,15,6):
  part(self,Vector3(0,.002,z),Vector3(40,.003,.025),BLUE)
 # Skylight and panorama retain collision during low-gravity flight.
 solid(Vector3(0,15.4,0),Vector3(40,.4,30),ICE).get_child(1).hide()
 solid(Vector3(0,7.5,-15),Vector3(40,15,.4),ICE).get_child(1).hide()
 for x in range(-20,21,8):
  solid(Vector3(x,7.5,-14.6),Vector3(.35,15,.4),BLUE)
 solid(Vector3(0,.36,-14.6),Vector3(40,.72,.5),BLUE)
 var globe := MeshInstance3D.new()
 globe.mesh = SphereMesh.new()
 globe.scale = Vector3.ONE*54
 globe.position = Vector3(-15,-12,-75)
 var ocean := StandardMaterial3D.new()
 ocean.albedo_color = Color("3886cb")
 ocean.emission_enabled = true
 ocean.emission = Color("164779")
 globe.material_override = ocean
 add_child(globe)
 var moon := MeshInstance3D.new()
 moon.mesh = SphereMesh.new()
 moon.scale = Vector3.ONE*60
 moon.position = Vector3(-90,-19,-14)
 var stone := StandardMaterial3D.new()
 stone.albedo_color = Color("bd997a")
 stone.roughness = 1
 moon.material_override = stone
 add_child(moon)
 # Twenty half-metre treads meet a four-metre gallery at z = -6.
 for i in 20:
  var h := (i+1)*RISER
  solid(Vector3(11,h/2,3.75-i*.5),Vector3(6,h,.5),PEARL)
  part(self,Vector3(11,h-.034,4-i*.5),Vector3(6,.065,.016),COPPER)
 for x in [8,14]:
  solid(Vector3(x,2.44,-1),Vector3(.15,1.1,10.77),BLUE).rotation.x = atan(.4)
 solid(Vector3(12.5,1.95,-10),Vector3(15,3.9,8),BLUE)
 solid(Vector3(12.5,3.95,-10),Vector3(15,.1,8),PEARL)
 for x in [6.5,17]:
  solid(Vector3(x,4.55,-6),Vector3(3 if x<8 else 6,1.1,.18),BLUE)
 solid(Vector3(5,4.55,-10),Vector3(.18,1.1,8),BLUE)
 solid(Vector3(12.5,4.55,-14),Vector3(15,1.1,.18),BLUE)
 sign_at(Vector3(11,6,-13.6),"OBSERVATION   /   02")
 solid(Vector3(11,5.7,-13.95),Vector3(7,1.4,.15),BLUE)
 solid(Vector3(-7,.58,7),Vector3(5,1.16,1.4),COPPER)
 sign_at(Vector3(-7,1.8,7),"ARRIVALS",PI)
 solid(Vector3(-9,.45,-3),Vector3(5,.9,3),BLUE)
 solid(Vector3(-9,.24,-1.15),Vector3(5,.48,.7),COPPER)
 for i in 9:
  var leaf = part(self,Vector3(-11+i*.5,1.48,-3),Vector3(.45,1.6+i%3*.42,.65),Color("459978"))
  leaf.rotation.z = sin(i*2.7)*.55
 # Loose interactive station props (layer 4 so they collide with world/props without blocking LOS rays).
 add_prop(Vector3(-5.8,1.36,7.0),Vector3(0.24,0.40,0.24),PEARL,2.0,true,true)
 add_prop(Vector3(-8.0,1.21,6.8),Vector3(0.42,0.05,0.28),DARK,1.2,false,true)
 add_prop(Vector3(-9.7,0.24,6.4),Vector3(0.56,0.48,0.46),COPPER,5.5,false,false)
 add_prop(Vector3(-7.6,0.68,-1.15),Vector3(0.26,0.40,0.26),BLUE,2.5,true,true)
 add_prop(Vector3(-12.2,0.25,5.2),Vector3(0.62,0.50,0.52),BLUE,6.0,false,true)

var soundscape := preload("res://station_sound.gd").new()
var station := preload("res://station_state.gd").new()
var terminal := preload("res://station_terminal.gd").new()
var touch_ui
var map_enabled := true
static var restarting := false
static var carried_profile

var vitality = preload("res://vitality.gd").new()
var medkits := 2

func on_hurt(actor: Node3D, amount: float, cause: String):
 if recorder:
  recorder.record({"event":"injury","actor":vitality.actor_key(actor),"amount":amount,"cause":cause,"hp":vitality.health(actor)})
 if actor==pilot:
  station.note("Lost %.1f HP    %s"%[amount,cause])
  if vitality.down(pilot):
   show_recovery.call_deferred()

func show_recovery():
 if not is_inside_tree() or not vitality.down(pilot):
  return
 end_breach("Pilot incapacitated")
 held = null
 gripping = false
 orbit = false
 if residents:
  residents.cancel()
 terminal.open("Recovery")

func _ready():
 station.game = self
 if carried_profile:
  station.stats = carried_profile.stats
  station.threads = carried_profile.threads
  station.journal = carried_profile.journal
  station.tracked = carried_profile.tracked
  carried_profile = null
 if scene_file_path=="res://atrium.tscn":
  boots = false
 super()
 if scene_file_path=="res://atrium.tscn":
  arrive(true)
 else:
  info("Turn around and walk through the dock to reach the atrium.")

 if touch_mode:
  touch_ui = get_child(-1)
  hud.add_theme_font_size_override("font_size",16)
 hud.position.x = 230
 var prefs := ConfigFile.new()
 if prefs.load("user://station-display.cfg")==OK:
  map_enabled = prefs.get_value("hud","map",true)
 vitality.name = "Vitality"
 vitality.hurt.connect(on_hurt)
 add_child(vitality)
 move_child(vitality,0)
 add_child(soundscape)
 move_child(soundscape,0)
 add_child(terminal)
 move_child(terminal,0)
 if not test_mode and not OS.get_cmdline_args().has("--script") and not restarting:
  terminal.startup = true
  terminal.open("Start")
 else:
  station.live = restarting and not OS.get_cmdline_args().has("--script")
 restarting = false
 if carried_recorder:
  recorder = carried_recorder
  carried_recorder = null
  recorder.game = self
  recorder.transferring = false
  add_child(recorder)
  recorder.record({"event":"scene_restart"})
 elif Recorder.armed() and DirAccess.remove_absolute(ProjectSettings.globalize_path(Recorder.TOKEN))==OK:
  toggle_recording()

const Recorder = preload("res://breach_recorder.gd")
var recorder
static var carried_recorder

func toggle_recording():
 if recorder:
  recorder.finish("manual stop")
  recorder.queue_free()
  recorder = null
  info("Recording saved")
 elif OS.is_debug_build():
  var capture := Recorder.new()
  if not capture.begin(self):
   capture.free()
   info("Cannot open recording")
   return
  recorder = capture
  add_child(recorder)
  info("Recording gameplay")
  if breach:
   recorder.encounter("attack_in_progress")

func set_gravity(index: int):
 var old := gravity_index
 super(index)
 if gravity_index!=old:
  station.note("Gravity changed to "+WORLDS[gravity_index])
 if recorder and gravity_index!=old:
  recorder.gravity_changed(old)

func in_atrium() -> bool:
 return pilot.position.z>=14

func arrive(plaza: bool):
 pilot.position = DOCK*Vector3(0,.05,13) if plaza else Vector3(0,.05,9)
 pilot.rotation = Vector3(0,PI if plaza else 0.0,0)
 pilot.velocity = Vector3.ZERO
 head.rotation = Vector3.ZERO
 orbit = false
 equip(2 if plaza else 0)
 info("Pip is ahead. Look left for Anya and the skitter by the planter." if plaza and residents else "Walk through the dock to change rooms.")

func switch_location():
 if held or hands_busy():
  info("Release your grip before using the shortcut.")
  return
 arrive(not in_atrium())

func _notification(what):
 if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_CLOSE_REQUEST] and is_node_ready():
  station.save()

func restart_scene():
 station.save()
 restarting = true
 carried_profile = station
 if recorder:
  if breach:
   recorder.encounter("attack_end","restart")
  recorder.transfer()
  carried_recorder = recorder
  remove_child(recorder)
  recorder = null
 if not in_atrium():
  get_tree().change_scene_to_file("res://hold.tscn")
 else:
  get_tree().reload_current_scene()

func verify():
 await get_tree().physics_frame
 assert(cargo.size()==7 and residents!=null)
 get_tree().quit()

var residents

var breach
var show_decisions := false

func toggle_breach():
 if breach:
  end_breach("Attack cancelled")
  return
 if not in_atrium() or not residents or held or hands_busy() or residents.chat.visible:
  info("Enter the populated atrium with hands free")
  return
 station.save()
 station.stats.attacks += 1
 station.note("Alien attack in the atrium")
 residents.cancel()
 breach = preload("res://breach.gd").new()
 residents.add_child(breach)
 if recorder:
  recorder.encounter("attack_start")
 if slot==2:
  equip(0)
 info("Breach!   Unknown contacts   /   Take cover or fire")

func end_breach(message: String):
 if not breach:
  return
 var trail: Array[Vector3] = breach.mind(residents.actors[1]).trail
 if not trail.is_empty():
  trail.reverse()
  residents.anya_route = trail + residents.anya_route.slice(residents.anya_wp)
  residents.anya_wp = 0
  residents.anya_returning = not residents.anya_guiding
 residents.caption.text = ""
 if recorder:
  recorder.encounter("attack_end",message)
 breach.queue_free()
 breach = null
 if message=="Atrium clear":
  station.stats.wins += 1
 station.note(message)
 station.autosave = 15
 info(message)

func atrium_shot(hit: Dictionary, direction: Vector3):
 if breach:
  drill.shoot(hit,direction,true)
  breach.player_shot(hit,direction)

func toggle_residents():
 end_breach("Attack cancelled")
 if residents:
  residents.cancel()
  residents.queue_free()
  residents = null
  info("Empty atrium")
 else:
  residents = preload("res://residents.gd").new()
  residents.transform = DOCK
  add_child(residents)
  info("Meet Pip by the dock, Anya at arrivals and the skitter near the planter.")

func _unhandled_input(event):
 if terminal.page!="":
  return
 if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_TAB and not (residents and residents.chat.visible):
  terminal.open()
  return
 if residents and residents.chat and residents.chat.visible:
  return
 if event is InputEventKey and event.pressed and not event.echo:
  if event.keycode==KEY_F2:
   terminal.open("Settings")
   return
  if event.keycode==KEY_F3:
   toggle_recording()
   return
  if event.keycode==KEY_F4 and breach:
   show_decisions = not show_decisions
   return
  if event.keycode==KEY_F8:
   toggle_breach()
   return
  if event.keycode==KEY_T:
   call_deferred("restart_scene")
   return
  if event.keycode==KEY_N:
   toggle_residents()
   return
  if residents and not breach and residents.handle_key(event.keycode):
   return
 super(event)

func _physics_process(dt):
 if vitality.down(pilot):
  return
 super(dt)
 station.tick(dt)
 if recorder:
  hud.text = "REC    "+hud.text
 var plaza := in_atrium()
 if breach:
  if plaza:
   breach.update(dt)
  else:
   end_breach("Retreated to cargo bay")
 if not plaza and not drill.counter.visible and slot==2:
  info("Cargo bay drill     Choose a weapon in MORE → Actions to start." if touch_mode else "Cargo bay drill     1   Rifle     2   Pistol     Fire to start")
 drill.counter.visible = not plaza
 drill.result.visible = not plaza
 if not plaza:
  if not touch_mode and timer<=0 and not held and not hands_busy():
   notice.text = "Atrium through rear door     M   Atrium shortcut     T   Restart drill     F2   Settings"
  return
 hud.text = hud.text.replace("04   /   CARGO LAB","01   /   ATRIUM")
 if breach:
  hud.text += "\nBREACH    Shield %d/6    Hostiles %d    Pip %s"%[breach.shield,breach.attackers.size(),"offline" if breach.elapsed<breach.jammed_until else breach.mind(residents.actors[0]).action]
  if show_decisions:
   hud.text += breach.describe_choices()
  if timer<=0:
   notice.text = "MORE → Actions → End attack" if touch_mode else "F4   Decisions     F8   End attack"
  return
 if not touch_mode and timer<=0:
  notice.text = "F8   Attack     F2   Settings     N   Toggle residents     M   Cargo bay drill     V   View     Esc   Release mouse"
  if residents and residents.field:
   var state := "Pause" if residents.field.enabled else "Enable"
   notice.text = "F8   Attack     F7   "+state+" fieldwork     F6   Encounter     F2   Settings     M   Cargo bay     Esc   Release mouse"
