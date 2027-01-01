extends Node3D

const Bridge = preload("res://agent_bridge.gd")
const Settings = preload("res://api_settings.gd")
const Phys = preload("res://physics_actor.gd")
const Rooms = preload("res://station_rooms.gd")

# Reversible track route. Lift before reaching the first riser and land
# beyond the top edge. The actor itself moves so perception follows Pip.
const PATH := [Vector3(1,1.35,6),Vector3(6,1.35,5.5),Vector3(11,1.35,5.5),
 Vector3(11,2,4.7),Vector3(11,2,4),Vector3(11,6,-6),
 Vector3(11,6,-6.7),Vector3(11,5.35,-7.5),Vector3(11,5.35,-10)]
const ANYA_HOME := Vector3(-7,0,5.5)
const SKITTER_APPROACH := [0.65,0.78,0.90,0.36]
const SKITTER_RETREAT := [1.80,1.95,2.10,0.70]
const ANYA_PATROL_SPEED := [0.80,0.74,0.66,0.48]
const ANYA_GUIDE_SPEED := [1.85,1.70,1.55,1.15]
const PIP_GUIDE_SPEED := [2.45,2.35,2.15,1.85]
const PIP_PATROL_SPEED := [0.85,0.80,0.72,0.60]
const NAMES := ["Pip · Station guide","Anya · Field biologist","Skitter · Juvenile"]
var game
var actors: Array[Node3D] = []
var dispositions := {}
const CREW_DEFS := [
 {"id":"crew_engineer","label":"Tarek · Systems engineer","waypoints":[Vector3(-2.6,0.0,8.6),Vector3(-3.2,0.0,8.6),Vector3(-3.2,0.0,5.2)],"yaw":PI*0.65,"speed":0.82,"pause":3.8},
 {"id":"crew_security","label":"Nora · Security officer","waypoints":[Vector3(6.8,0.0,10.2),Vector3(14.6,0.0,10.2),Vector3(14.6,0.0,7.2),Vector3(7.4,0.0,7.2)],"yaw":-PI*0.45,"speed":0.95,"pause":2.6},
 {"id":"crew_scientist","label":"Kenji · Research scientist","waypoints":[Vector3(39.8,0.0,5.2),Vector3(36.4,0.0,5.2),Vector3(39.8,0.0,2.6)],"yaw":0.0,"speed":0.70,"pause":4.4},
]
var crew_actors: Array[Node3D] = []
var crew_bodies: Array = []
var crew_phys: Array = []
var crew_wp: Array[int] = []
var crew_pause: Array[float] = []
var crew_speed: Array[float] = []
var crew_prev_pos: Array[Vector3] = []
var crew_stall: Array[float] = []
var anya_stall := 0.0
var nearby_crew := -1
var talking_crew := -1
var crew_line_idx: Array[int] = []
var crew_social_a := -1
var crew_social_b := -1
var crew_social_timer := 0.0
var crew_social_cooldown := 14.0
var crew_social_pair_idx := 0
const CREW_LINES := {
 "crew_engineer": [
  "Tarek · The starboard bus is holding steady. Tell me if the exoskeleton servos drift.",
  "Tarek · We docked the load frame on the port cargo wall — press H near it to climb in.",
  "Tarek · When gravity drops, keep your mag-boots locked or the crates will find your head first."
 ],
 "crew_security": [
  "Nora · Atrium deck is clear right now. Keep your eyes on the East Corridor seals.",
  "Nora · Those breachers hit hard from the rifts — cover and angle beat spraying ammo.",
  "Nora · If you hear the breach alarm, clear the center aisle so civilians can reach the balcony."
 ],
 "crew_scientist": [
  "Kenji · Containment pods are stable for now. The specimen reacts whenever gravity shifts.",
  "Kenji · Anya is logging the juvenile skitter's comfort distance — slow steps help.",
  "Kenji · Try dropping gravity in the East Wing console if you want to compare free-fall readings."
 ]
}
const CREW_SOCIAL_EXCHANGES := [
 [0, 1, "Tarek · Port relay checked out green.", "Nora · Copy. I'll keep the east door clear for your run."],
 [0, 1, "Tarek · Anyone test the new exo tool locks today?", "Nora · Smooth lock on the pincer. Drill still kicks a bit."],
 [1, 0, "Nora · Keep the center stair landing open.", "Tarek · Will do — stacking spares over by the cargo dock."],
 [0, 2, "Tarek · Lab power draw spiked for two seconds.", "Kenji · That was the containment field recalibrating. All good."],
]

func vitality_node():
 return game.get_node_or_null("Vitality") if game else null

func incapacitated(actor_node: Node3D) -> bool:
 var vitality = vitality_node()
 return vitality!=null and vitality.down(actor_node)

func gravity_for_actor(index: int) -> int:
 if game.has_method("gravity_index_at"):
  return game.gravity_index_at(actors[index].global_position)
 return game.gravity_index

func route_door_signature() -> int:
 var signature := 0
 var ids := ["dock_door","corridor_door","lab_door","gallery_door"]
 for i in ids.size():
  if not game.doors.is_passable(ids[i]):
   signature |= 1 << i
 return signature

func _hover_route(start: Vector3, path: Array[Vector3]) -> Array[Vector3]:
 var result: Array[Vector3] = []
 var previous := start
 for point in path:
  if absf(point.y - previous.y) > 0.5:
   # Lift before the first riser and clear the landing before descending.
   result.append(previous + Vector3.UP * 2.0)
   result.append(point + Vector3.UP * 2.0)
  result.append(point + Vector3.UP * 1.35)
  previous = point
 return result

func route_to(actor_idx: int, goal: Vector3, target_kind: String) -> Array[Vector3]:
 var floor_goal := goal
 if actor_idx==0:
  for path_point in PATH:
   var hovered: bool = absf(path_point.y-1.35)<0.05 or absf(path_point.y-5.35)<0.05
   if hovered and absf(goal.y-path_point.y)<0.05 and Vector2(goal.x,goal.z).distance_to(Vector2(path_point.x,path_point.z))<0.05:
    floor_goal.y -= 1.35
    break
 var start_floor := Vector3(actors[actor_idx].position.x, maxf(0.0, actors[actor_idx].position.y - (1.35 if actor_idx == 0 else 0.0)), actors[actor_idx].position.z)
 var route: Array[Vector3] = game.station_nav.plan_path(start_floor, floor_goal, game.doors, game.pilot)
 if target_kind in ["resident","creature"] and not route.is_empty():
  # Stop short of the other actor, along the last navigable segment.
  var previous := route[-2] if route.size()>1 else start_floor
  if is_equal_approx(previous.y, route[-1].y):
   route[-1] = route[-1].move_toward(previous, 1.8)
 if actor_idx == 0:
  route = _hover_route(start_floor, route)
 if actor_idx==0:
  pip_route_door_state = route_door_signature()
 elif actor_idx==1:
  anya_route_door_state = route_door_signature()
 return route

func step_session_physics(dt: float, visitor: Vector3) -> Array[bool]:
 var visitor_feet: Vector3 = to_local(game.pilot.global_position)
 var visitor_vel: Vector3 = global_basis.inverse()*game.pilot.velocity
 var offsets := [1.35,0.0,0.35]
 var vit = vitality_node()
 var airborne: Array[bool] = []
 for i in 3:
  var is_airborne: bool = phys[i].step(self,actors[i],dt,gravity_for_actor(i),game.G,visitor_feet+Vector3.UP*float(offsets[i]),visitor_vel,vit)
  airborne.append(is_airborne)
  if incapacitated(actors[i]):
   animate_incapacitated(i,dt)
 return airborne

func session_physics_invalid(airborne: Array[bool]) -> bool:
 for i in 3:
  if airborne[i] or incapacitated(actors[i]):
   return true
 return false

func abort_incapacitated_escorts():
 if guiding and incapacitated(actors[0]):
  guiding = false
  returning = false
  pip_route.clear()
  waypoint = 0
  escort_paused = false
  pip.task = ""
  if bridge:
   bridge.escort = false
  if talking==0:
   talking = -1
  game.info("Pip is incapacitated. The escort has ended.")
 if (anya_guiding or anya_returning) and incapacitated(actors[1]):
  anya_guiding = false
  anya_returning = false
  anya_route.clear()
  anya_wp = 0
  anya_escort_paused = false
  anya_task = ""
  anya_wait_gravity = -1
  remote = -1
  if talking==1:
   talking = -1
  game.info("Anya is incapacitated. The escort has ended.")

func animate_incapacitated(index: int,dt: float):
 var p = phys[index]
 var tilt: Quaternion = p.tilt if p.mode==3 else Quaternion(Vector3.RIGHT,1.35)
 if index==1:
  anya_body.animate(dt,0.0,false,false,Vector3.ZERO,clampi(gravity_for_actor(index),0,3),3,tilt,0.0,p.impact_speed)
 elif index==2:
  skitter_body.phys_mode = 3
  skitter_body.phys_tilt = tilt
  skitter_body.phys_recover = 0.0
  skitter_body.animate(dt,0.0,false,false,true,Vector3.ZERO,clampi(gravity_for_actor(index),0,3))

func disposition(actor_node: Node3D):
 if not dispositions.has(actor_node):
  var i := actors.find(actor_node)
  var identity: String = ["pip","anya","skitter"][i] if i>=0 else str(actor_node.name)
  dispositions[actor_node] = preload("res://disposition.gd").new(identity)
 return dispositions[actor_node]

var skitter_body := preload("res://skitter_body.gd").new()
var pip_body := preload("res://pip_body.gd").new()
var anya_body := preload("res://humanoid_body.gd").new()
var phys: Array = []
var anya_speed := 0.0
var anya_prev_pos := Vector3.ZERO
var clock := 0.0
var waypoint := 0
var guiding := false
var returning := false
var waiting := false
var stop_time := 0.0
var nearby := -1
var talking := -1
var remote := -1
var fed := 0.0
var stride := 0.0
var direction := 1
var caption := Label.new()
var choices := HBoxContainer.new()
var actions: Array = []
var mic := preload("res://voice_input.gd").new()
var audio
var conversation := false
var rearm_at := 0
var voice_ready := false
var options := []
var chat
var bridge
var encounter
var field
var animal
var pip := preload("res://pip_agent.gd").new()
var directory := preload("res://station_directory.gd").new()
var pip_route: Array[Vector3] = []
var pip_route_door_state := -1
var pip_target_id := "gallery"
var anya_task := ""
var anya_wait_gravity := -1
var anya_target_id := ""
var anya_guiding := false
var anya_returning := false
var anya_waiting := false
var anya_escort_paused := false
var anya_route: Array[Vector3] = []
var anya_route_door_state := -1
var anya_wp := 0
var anya_stop_time := 0.0
var last_gravity := 0
var escort_paused := false
var standalone_studying := false
var study_samples := 0
var study_prev_mode := -1
var study_cond := -1
var study_elapsed := -1.0
var study_origin := Vector3.ZERO
var ambient_cooldown := 12.0
var fed_noticed := false
var garden_noticed := false
var ambient_caption := ""
var ambient_caption_until := 0.0

func actor(at: Vector3) -> Node3D:
 var body := Node3D.new()
 add_child(body)
 actors.append(body)
 body.position = at
 return body

func joint(body: Node3D, at: Vector3, size: Vector3, tint: Color) -> Node3D:
 var pivot := Node3D.new()
 body.add_child(pivot)
 pivot.position = at
 game.part(pivot,Vector3.DOWN*size.y/2,size,tint)
 return pivot

func _all_actor_bodies() -> Array:
 var list: Array = []
 list.append_array(actors)
 list.append_array(crew_actors)
 return list

func _on_actor_impact(actor_node: Node3D, world_pos: Vector3, dv_mag: float, info_kind: String, info_label: String):
 var d = disposition(actor_node)
 if d != null and d.has_method("scare"):
  d.scare(clock, world_pos, clampf(dv_mag * 0.45, 0.12, 0.95), "impact")
 if clock >= ambient_caption_until - 1.5:
  var react := "Whoa — watch that!"
  if info_kind == "robot":
   react = "Warning: physical impact detected."
  elif info_kind == "creature":
   react = "*startled chirp*"
  elif dv_mag > 0.35:
   react = "Hey! Easy with the rig!"
  ambient_caption = info_label + " · " + react
  ambient_caption_until = clock + 3.2
 if game != null and game.get("soundscape") != null:
  var pitch := 1.05 if info_kind == "robot" else 0.72
  game.soundscape.cue("Objects", "clank", world_pos, -8.0, pitch)

func _ready():
 game = get_parent()
 audio = game.api_settings.audio
 add_child(mic)
 mic.update.connect(heard)
 var p_pip := Phys.new()
 p_pip.deck_offset = 1.35
 p_pip.com_height = 0.68
 p_pip.radius = 0.34
 p_pip.rest_radius = 0.34
 p_pip.lift_impulse = 0.42
 p_pip.spin_scale = 0.40
 p_pip.allow_upper_deck = true
 p_pip.seed_id = 1
 p_pip.bounds_min = Rooms.STATION_BOUNDS_MIN
 p_pip.bounds_max = Rooms.STATION_BOUNDS_MAX
 p_pip.station_nav = game.station_nav
 var bot := p_pip.create_body(self, "Pip", PATH[0], "robot", NAMES[0], 95.0, 0.34, 1.34, -0.68)
 p_pip.on_impact_cb = func(wp: Vector3, dvm: float): _on_actor_impact(bot, wp, dvm, "robot", NAMES[0])
 p_pip.init_pos(bot.position,clampi(game.gravity_index,0,3))
 actors.append(bot)
 bot.add_child(pip_body)

 var p_anya := Phys.new()
 p_anya.deck_offset = 0.0
 p_anya.com_height = 0.92
 p_anya.radius = 0.30
 p_anya.rest_radius = 0.30
 p_anya.lift_impulse = 0.56
 p_anya.spin_scale = 0.55
 p_anya.allow_upper_deck = true
 p_anya.seed_id = 2
 p_anya.bounds_min = Rooms.STATION_BOUNDS_MIN
 p_anya.bounds_max = Rooms.STATION_BOUNDS_MAX
 p_anya.station_nav = game.station_nav
 var bio := p_anya.create_body(self, "Anya", Vector3(-7,0,5.5), "human", NAMES[1], 62.0, 0.30, 1.66, 0.83)
 p_anya.on_impact_cb = func(wp: Vector3, dvm: float): _on_actor_impact(bio, wp, dvm, "human", NAMES[1])
 p_anya.init_pos(bio.position,clampi(game.gravity_index,0,3))
 actors.append(bio)
 bio.add_child(anya_body)
 anya_prev_pos = bio.position

 var p_skit := Phys.new()
 p_skit.deck_offset = 0.35
 p_skit.com_height = 0.18
 p_skit.radius = 0.24
 p_skit.rest_radius = 0.14
 p_skit.lift_impulse = 0.85
 p_skit.spin_scale = 1.05
 p_skit.allow_upper_deck = true
 p_skit.seed_id = 3
 p_skit.bounds_min = Rooms.STATION_BOUNDS_MIN
 p_skit.bounds_max = Rooms.STATION_BOUNDS_MAX
 p_skit.station_nav = game.station_nav
 var pet := p_skit.create_body(self, "Skitter", Vector3(-5,.35,-1), "creature", NAMES[2], 18.0, 0.24, 0.48, -0.11)
 p_skit.on_impact_cb = func(wp: Vector3, dvm: float): _on_actor_impact(pet, wp, dvm, "creature", NAMES[2])
 p_skit.init_pos(pet.position,clampi(game.gravity_index,0,3))
 actors.append(pet)
 pet.add_child(skitter_body)

 phys = [p_pip,p_anya,p_skit]
 _init_crew_variants()
 add_to_group(&"material_actor")
 var layer := CanvasLayer.new()
 add_child(layer)
 layer.add_child(caption)
 layer.add_child(choices)
 caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
 caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 caption.add_theme_constant_override("outline_size",7)
 caption.add_theme_font_size_override("font_size",21)
 choices.add_theme_constant_override("separation",10)
 chat = preload("res://station_chat.gd").new()
 layer.add_child(chat)
 if OS.get_name()=="macOS" and (Bridge.endpoint!="" or OS.has_environment("ASTERION_BRIDGE")):
  bridge = Bridge.new(self)
  encounter = preload("res://resident_encounter.gd").new(self,bridge)
  if OS.get_environment("ASTERION_LIFE")=="1":
   field = preload("res://fieldwork.gd").new(self,bridge)
   animal = preload("res://skitter_drives.gd").new()
 else:
  animal = preload("res://skitter_drives.gd").new()

func offer(items: Array):
 if items==actions:
  return
 actions = items
 for child in choices.get_children():
  choices.remove_child(child)
  child.queue_free()
 for item in items:
  var button := Button.new()
  button.text = item
  button.custom_minimum_size = Vector2(158,58)
  button.focus_mode = Control.FOCUS_NONE
  button.mouse_filter = Control.MOUSE_FILTER_IGNORE
  choices.add_child(button)
 choices.reset_size()

func tap(point: Vector2) -> bool:
 for button in choices.get_children():
  if button.get_global_rect().has_point(point):
   act(button.text)
   return true
 return false

func handle_key(code: int) -> bool:
 if field and code==KEY_F7:
  field.enabled = not field.enabled
  if not field.enabled:
   field.stop()
  game.info("Fieldwork enabled" if field.enabled else "Fieldwork paused")
  return true
 if field and field.phase!="" and code==KEY_F6 and talking<0:
  field.stop()
  return true
 if encounter and code==KEY_F6:
  encounter.toggle()
  return true
 for item in actions:
  if item.begins_with(OS.get_keycode_string(code)+" "):
   act(item)
   return true
 return false

func silence():
 if bridge:
  bridge.interrupt()
 else:
  pip.task = ""
 conversation = false
 rearm_at = 0
 mic.cancel()
 audio.stop()
 if chat:
  chat.stop()

func cancel():
 talking_crew = -1
 remote = -1
 anya_task = ""
 anya_wait_gravity = -1
 if field and field.return_after_visit:
  field.return_after_visit = false
  returning = true
  waypoint = 0
 if encounter and encounter.phase!="":
  encounter.stop()
 if bridge:
  if bridge.escort:
   returning = true
   guiding = false
   if not pip_route.is_empty():
    pip_route = route_to(0,PATH[0],"place")
    waypoint = 0
   else:
    waypoint = maxi(0,waypoint-1)
  bridge.leave()
 elif escort_paused:
  escort_paused = false
  returning = true
  guiding = false
  if not pip_route.is_empty():
   pip_route = route_to(0,PATH[0],"place")
   waypoint = 0
  else:
   waypoint = maxi(0,waypoint-1)
 if anya_escort_paused:
  anya_escort_paused = false
  anya_guiding = false
  anya_route = route_to(1,ANYA_HOME,"place")
  anya_wp = 0
  anya_returning = true
 standalone_studying = false
 silence()
 talking = -1
 caption.text = ""
 offer([])

func say(line: String):
 if remote>=0:
  game.station.remember(remote,["Pip","Anya"][remote]+"    "+line)
  game.station.note("Radio reply from "+["Pip","Anya"][remote])
  if talking<0:
   remote = -1
 caption.text = line
 if talking!=2:
  audio.speak(line,maxi(0,talking))
 if conversation:
  offer(["I  Interrupt","U  Leave"])
  rearm_at = Time.get_ticks_msec()+850
  voice_ready = false

func listen():
 if talking not in [0,1]:
  return
 silence()
 conversation = true
 caption.text = "Starting microphone…"
 offer(["U  Leave"])
 mic.start()

func heard(kind: String,text: String):
 if not conversation or talking not in [0,1]:
  return
 match kind:
  "ready","partial":
   caption.text = "Listening… "+text
   offer(["I  Done","U  Leave"])
  "error":
   conversation = false
   caption.text = text
   offer(options)
  "final":
   if text.is_empty():
    heard("error","No speech detected. Try again.")
    return
   var words := text.to_lower().strip_edges().trim_suffix(".")
   if words in ["goodbye","stop listening","bye"]:
    cancel()
    return
   if not bridge and talking==0 and words in ["show me the gallery","take me to the gallery","lead the way"]:
    act("H  Gallery")
    return
   offer(["I  Interrupt","U  Leave"])
   chat.resident = self
   chat.provider = Settings.active
   chat.submit(text)
   if chat.request:
    caption.text = "You · "+text.left(110)+"  …"

func start_standalone_study():
 standalone_studying = true
 study_samples = 0
 study_prev_mode = -1
 study_cond = -1
 study_elapsed = -1.0
 conversation = false
 rearm_at = 0
 mic.cancel()
 audio.stop()
 say("I'll watch the skitter's movement for a second.")
 offer(options)

func show_ambient(actor_idx: int, line: String):
 ambient_caption = ["Pip","Anya"][actor_idx]+" · "+line
 ambient_caption_until = clock+5.5
 game.station.remember(actor_idx,ambient_caption)
 game.station.note("Incoming message from "+["Pip","Anya"][actor_idx])
 if to_local(game.head.global_position).distance_to(actors[actor_idx].position)<=10.0:
  audio.speak(line,actor_idx)

func start_guide(actor_idx: int, target_id: String):
 var self_id := "pip" if actor_idx==0 else "anya"
 var target := directory.find_target(self,self_id,target_id)
 if target.is_empty():
  say("I don't know where that is nearby.")
  return
 if field:
  field.stop()
  field.return_after_visit = false
 if actor_idx==0:
  var direct_gallery: bool = target_id=="gallery" and actors[0].position.distance_to(PATH[0])<1.5
  var planned: Array[Vector3] = []
  if not direct_gallery:
   planned = route_to(0,target["pos"],str(target["kind"]))
  if not direct_gallery and planned.is_empty():
   say("That route is sealed. I can't guide you there right now.")
   return
  escort_paused = false
  pip.task = ""
  pip_target_id = target_id
  guiding = true
  returning = false
  stop_time = 0.0
  if direct_gallery:
   pip_route.clear()
   waypoint = 1
   say("Follow my blue light. I'll wait if you fall behind.")
  else:
   pip_route = planned
   waypoint = 0
   say("Follow my blue light to "+directory.target_name(self,target_id)+". I'll wait if you fall behind.")
  if bridge:
   bridge.escort = true
  talking = -1
  offer(["U  Dismiss"])
 else:
  var planned: Array[Vector3] = route_to(1,target["pos"],str(target["kind"]))
  if planned.is_empty():
   say("That route is sealed. I can't guide you there right now.")
   return
  anya_escort_paused = false
  anya_task = ""
  anya_target_id = target_id
  anya_guiding = true
  anya_returning = false
  anya_stop_time = 0.0
  standalone_studying = false
  anya_route = planned
  anya_wp = 0
  say("Follow me to "+directory.target_name(self,target_id)+". I'll wait if you fall behind.")
  talking = -1
  offer(["U  Dismiss"])

func assign_anya_guide(target_id: String, when_gravity: int = -1):
 var target := directory.find_target(self,"anya",target_id)
 if target.is_empty():
  say("I don't know where that is nearby.")
  return
 var planned: Array[Vector3] = route_to(1,target["pos"],str(target["kind"]))
 if planned.is_empty():
  say("That route is sealed. I can't guide you there right now.")
  return
 if when_gravity<0 or when_gravity==game.gravity_index:
  start_guide(1,target_id)
  return
 anya_task = "guide_when"
 anya_wait_gravity = when_gravity
 anya_target_id = target_id
 conversation = false
 rearm_at = 0
 mic.cancel()
 audio.stop()
 say("I'll walk you to %s when gravity switches to %s." % [directory.target_name(self,target_id),game.WORLDS[when_gravity]])
 offer(options if bridge else ["U  Leave"])

func cancel_anya_guide():
 anya_task = ""
 anya_wait_gravity = -1
 if anya_guiding or anya_escort_paused:
  anya_escort_paused = false
  anya_guiding = false
  anya_route = route_to(1,ANYA_HOME,"place")
  anya_wp = 0
  anya_returning = true
  talking = -1
  say("Okay, I'll head back to arrivals.")
  offer([])
 else:
  say("Cancelled.")

func start_assignment():
 # Stop the microphone while waiting. No network polling or new voice turns.
 conversation = false
 rearm_at = 0
 mic.cancel()
 audio.stop()
 offer(options if bridge else ["U  Leave"])
 if pip.task=="cancel":
  pip.task = ""
  if guiding or escort_paused or (bridge and bridge.escort):
   escort_paused = false
   guiding = false
   returning = true
   if not pip_route.is_empty():
    pip_route = route_to(0,PATH[0],"place")
    waypoint = 0
   else:
    waypoint = maxi(0,waypoint-1)
   if bridge:
    bridge.escort = false
   talking = -1
   say("Escort cancelled.")
   offer([])
  else:
   say("Cancelled.")
  return
 if pip.task=="announce_change":
  say("I'll call out the next gravity change.")
 elif pip.task=="guide_when" and pip.target!=game.gravity_index:
  var dest := directory.target_name(self,pip.target_id)
  say("I'll lead you to %s when gravity switches to %s." % [dest,game.WORLDS[pip.target]])
 check_assignment()

func check_assignment():
 var task: String = pip.poll(game.gravity_index)
 if bridge and task!="":
  bridge.remember("pip",{"trigger":task,"gravity":pip.MODES[game.gravity_index]})
 match task:
  "guide_now","guide_when":
   if escort_paused and pip.target_id==pip_target_id:
    act("H  Gallery")
   else:
    start_guide(0,pip.target_id)
  "announce_change":
   var i: int = game.gravity_index
   say("Gravity changed to %s. %.2f metres per second squared." % [game.WORLDS[i],game.G[i]])
   offer(options)

func act(item: String):
 if talking_crew >= 0 and item == "U  Leave":
  talking_crew = -1
  offer([])
  return
 if item in ["Y  Talk", "Y  Next"] and nearby < 0 and (nearby_crew >= 0 or talking_crew >= 0):
  var ci := talking_crew if talking_crew >= 0 else nearby_crew
  if ci >= 0 and ci < crew_actors.size():
   talking_crew = ci
   crew_social_a = -1
   crew_social_b = -1
   var cid: String = CREW_DEFS[ci].id
   var lines: Array = CREW_LINES.get(cid, ["Standing by."])
   var lidx: int = crew_line_idx[ci] % lines.size()
   crew_line_idx[ci] = (lidx + 1) % lines.size()
   if item == "Y  Talk":
    game.station.note("Spoke with " + str(CREW_DEFS[ci].label))
   caption.text = str(lines[lidx])
   offer(["Y  Next", "U  Leave"])
   return
 if field and field.phase!="" and item in ["Y  Talk","Y  Feed"]:
  field.suspend()
 if field and item=="H  Gallery":
  field.stop()
  field.return_after_visit = false
 if item=="U  End radio":
  cancel()
  return
 if item=="F6  Cancel encounter":
  encounter.stop()
  return
 if item=="I  Done":
  mic.done()
  caption.text = "Finishing…"
  offer(["U  Leave"])
  return
 if (bridge or Settings.active>=0) and guiding and (item.begins_with("J ") or item=="I  Speak") and nearby==0:
  talking = 0
  guiding = false
  escort_paused = true
  if options.is_empty():
   options = ["H  Gallery","J  Ask agent" if bridge else "J  Ask "+Settings.PROVIDERS[Settings.active],"I  Speak","U  Leave"]
  offer(options)
 if (bridge or Settings.active>=0) and anya_guiding and (item.begins_with("J ") or item=="I  Speak") and nearby==1:
  talking = 1
  anya_guiding = false
  anya_escort_paused = true
  if options.is_empty():
   options = ["H  Skitter","J  Ask agent" if bridge else "J  Ask "+Settings.PROVIDERS[Settings.active],"I  Speak","U  Leave"]
  offer(options)
 if item in ["I  Speak","I  Interrupt"]:
  listen()
  return
 silence()
 match item:
  "Y  Talk":
   game.station.note("Spoke with "+["Pip","Anya"][nearby])
   talking = nearby
   options = ["H  Gallery" if talking==0 else "H  Skitter"]
   if not bridge:
    Settings.load_keys()
   if bridge:
    options.append("J  Ask agent")
   elif Settings.active>=0:
    options.append("J  Ask "+Settings.PROVIDERS[Settings.active])
   elif OS.get_name()=="macOS" and not game.touch_mode:
    options.append("J  Ask locally")
   options.append("I  Speak")
   options.append("U  Leave")
   offer(options)
   say("Going up? I can show you the observation gallery." if talking==0 else "Have you met the little six-legged fellow near the planter?")
   var service: String = Settings.PROVIDERS[Settings.active] if Settings.active>=0 else "local"
   if bridge:
    caption.text += "\nOpenRouter receives text, observations and saved personal history."
    return
   caption.text += "\nSpeak · "+service+" text · listens after replies until you leave"
  "Y  Feed":
   talking = 2
   fed = 5
   say("The skitter folds its legs and nibbles the pellet.")
   offer(["U  Leave"])
  "H  Skitter":
   say("Walk slowly. Sudden movement scares it back to the planter.")
  "H  Gallery":
   if not escort_paused and (not bridge or not bridge.escort):
    pip_route.clear()
    pip_target_id = "gallery"
    waypoint = 1
   escort_paused = false
   if bridge:
    bridge.escort = true
    pip.task = ""
   guiding = true
   returning = false
   stop_time = 0
   say("Follow my blue light. I'll wait if you fall behind." if pip_target_id=="gallery" else "Follow my blue light to "+directory.target_name(self,pip_target_id)+". I'll wait if you fall behind.")
   talking = -1
   offer(["U  Dismiss"])
  "J  Ask agent","J  Ask locally","J  Ask OpenRouter","J  Ask OpenAI":
   chat.begin(self)
  "U  Dismiss":
   escort_paused = false
   if anya_guiding or anya_escort_paused:
    anya_escort_paused = false
    anya_guiding = false
    anya_route = route_to(1,ANYA_HOME,"place")
    anya_wp = 0
    anya_returning = true
    cancel()
    return
   if bridge:
    cancel()
    return
   if not pip_route.is_empty():
    pip_route = route_to(0,PATH[0],"place")
    waypoint = 0
   else:
    waypoint = maxi(0,waypoint-1)
   guiding = false
   returning = true
   cancel()
  "U  Leave":
   cancel()

func visible_to_player(at: Vector3) -> bool:
 var origin: Vector3 = game.head.global_position
 var query := PhysicsRayQueryParameters3D.create(origin,to_global(at),1,[game.pilot.get_rid()])
 return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func can_see(a: int, b: int, radius: float) -> bool:
 if encounter!=null:
  return encounter.sees(a,b,radius)
 var eye_a := actors[a].position+Vector3.UP*(1.55 if a==1 else 0.0)
 var eye_b := actors[b].position+Vector3.UP*(1.55 if b==1 else 0.0)
 if eye_a.distance_to(eye_b)>radius:
  return false
 var ray := PhysicsRayQueryParameters3D.create(to_global(eye_a),to_global(eye_b),1)
 return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func face(body: Node3D, to: Vector3):
 to.y = body.position.y
 if body.position.distance_to(to)>.02:
  body.look_at(to_global(to))

func robot(dt: float, visitor: Vector3):
 var bot := actors[0]
 var gmode: int = clampi(gravity_for_actor(0),0,3)
 var g_val: float = float(game.G[gmode])
 var distance := bot.position.distance_to(visitor)
 waiting = guiding and distance>5.5
 if talking==0 or waiting or escort_paused or (not guiding and not returning and nearby==0):
  phys[0].drive_grounded(Vector3.ZERO,dt,g_val,bot.position.y>1.45,bot.position.y)
  face(bot,visitor)
  return
 stop_time -= dt
 if stop_time>0:
  phys[0].drive_grounded(Vector3.ZERO,dt,g_val,bot.position.y>1.45,bot.position.y)
  return
 if guiding and not pip_route.is_empty() and route_door_signature()!=pip_route_door_state:
  var live_target: Dictionary = directory.find_target(self,"pip",pip_target_id)
  if live_target.is_empty():
   guiding = false
   returning = true
   pip_route.clear()
   game.info("Pip lost the destination. He is heading back.")
  else:
   var refreshed: Array[Vector3] = route_to(0,live_target["pos"],str(live_target["kind"]))
   if refreshed.is_empty():
    guiding = false
    returning = true
    pip_route.clear()
    game.info("Pip's route is sealed. The escort has ended.")
   else:
    pip_route = refreshed
    waypoint = 0
 if returning and (not pip_route.is_empty() or pip_target_id!="gallery"):
  if pip_route.is_empty() or route_door_signature()!=pip_route_door_state:
   var home_route: Array[Vector3] = route_to(0,PATH[0],"place")
   if home_route.is_empty():
    phys[0].drive_grounded(Vector3.ZERO,dt,g_val,bot.position.y>1.45,bot.position.y)
    face(bot,visitor)
    return
   pip_route = home_route
   waypoint = 0
 var using_custom: bool = not pip_route.is_empty()
 var route: Array = pip_route if using_custom else PATH
 waypoint = clampi(waypoint,0,maxi(0,route.size()-1))
 var target: Vector3 = route[waypoint]
 var spd: float = PIP_GUIDE_SPEED[gmode] if (guiding or returning) else PIP_PATROL_SPEED[gmode]
 var to_t := target - bot.position
 var dist_3d := to_t.length()
 if dist_3d > 0.22:
  face(bot,target)
  var flat_to := Vector3(to_t.x, 0.0, to_t.z)
  var flat_dist := flat_to.length()
  var to_v := visitor - bot.position
  if bot.position.distance_to(visitor)<.85 and to_t.dot(to_v)>0.0:
   phys[0].drive_grounded(Vector3.ZERO,dt,g_val,true,bot.position.y)
   return
  var steer := Vector3.ZERO
  if flat_dist > 0.01:
   var flat_dir := flat_to / flat_dist
   var is_last_wp: bool = (waypoint == route.size() - 1) if (guiding or using_custom) else (waypoint == 0)
   var move_spd := minf(spd, maxf(0.35, flat_dist * 4.5)) if is_last_wp else spd
   var on_flat := absf(to_t.y) < 0.20 and (absf(target.y - 1.35) < 0.25 or absf(target.y - 5.35) < 0.25)
   if on_flat:
    var res_p: Dictionary = phys[0].follow_goal(game.station_nav, self, Vector3(target.x, target.y - 1.35, target.z), move_spd, dt, g_val, game.doors, game.pilot, _all_actor_bodies(), to_local(game.pilot.global_position), true, target.y, 0.20)
    if not res_p.arrived:
     return
   else:
    steer = flat_dir
    var prev_idx: int = maxi(0, waypoint - 1) if (guiding or using_custom) else mini(route.size() - 1, waypoint + 1)
    var prev_pt: Vector3 = route[prev_idx]
    var seg_xz := Vector2(target.x - prev_pt.x, target.z - prev_pt.z)
    var bot_xz := Vector2(bot.position.x - prev_pt.x, bot.position.z - prev_pt.z)
    var seg_len := maxf(seg_xz.length(), 0.001)
    var u := clampf(bot_xz.dot(seg_xz) / maxf(seg_xz.length_squared(), 0.001), 0.0, 1.0)
    var desired_y := lerpf(prev_pt.y, target.y, u)
    var desired_vy := ((target.y - prev_pt.y) / seg_len) * move_spd
    phys[0].drive_grounded(steer * move_spd, dt, g_val, true, desired_y, desired_vy)
    return
  else:
   var move_spd := minf(spd, maxf(0.35, flat_dist * 4.5))
   phys[0].drive_grounded(steer * move_spd, dt, g_val, true, target.y)
   return
 var crowded := false
 for other in _all_actor_bodies():
  if other != null and is_instance_valid(other) and other != bot and Vector2(other.position.x - target.x, other.position.z - target.z).length() < 0.85 and absf(other.position.y - (target.y - 1.35)) < 1.8:
   crowded = true
   break
 if not crowded:
  bot.position = target
 if bot is RigidBody3D:
  bot.linear_velocity = Vector3.ZERO
 phys[0].drive_grounded(Vector3.ZERO,dt,g_val,target.y>1.45,target.y)
 if guiding:
  if waypoint==route.size()-1:
   escort_paused = false
   if bridge:
    bridge.escort = false
    bridge.remember("pip",{"outcome":"arrived at "+pip_target_id})
   guiding = false
   stop_time = 5
   offer([])
   say("Here we are. The best view on the station." if pip_target_id=="gallery" else "Here is "+directory.target_name(self,pip_target_id)+".")
   if using_custom:
    pip_route = route_to(0,PATH[0],"place")
    waypoint = 0
    returning = pip_route.size()>1 or bot.position.distance_to(PATH[0])>0.15
    if not returning:
     pip_route.clear()
     pip_target_id = "gallery"
   else:
    returning = true
  else:
   waypoint += 1
 elif returning:
  if using_custom:
   if waypoint>=route.size()-1:
    returning = false
    pip_route.clear()
    pip_target_id = "gallery"
    waypoint = 0
    stop_time = 3
   else:
    waypoint += 1
  elif waypoint==0:
   returning = false
   stop_time = 3
  else:
   waypoint -= 1
 else:
  waypoint = 1-waypoint
  stop_time = 3

func scientist(dt: float, visitor: Vector3):
 var bio := actors[1]
 var gmode: int = clampi(gravity_for_actor(1),0,3)
 var g_val: float = float(game.G[gmode])
 if anya_guiding or anya_returning:
  if anya_guiding and (anya_route.is_empty() or route_door_signature()!=anya_route_door_state):
   var live_target: Dictionary = directory.find_target(self,"anya",anya_target_id)
   if live_target.is_empty():
    anya_guiding = false
    anya_returning = true
    anya_route.clear()
    game.info("Anya lost the destination. She is heading back.")
   else:
    var refreshed: Array[Vector3] = route_to(1,live_target["pos"],str(live_target["kind"]))
    if refreshed.is_empty():
     anya_guiding = false
     anya_returning = true
     anya_route.clear()
     game.info("Anya's route is sealed. The escort has ended.")
    else:
     anya_route = refreshed
     anya_wp = 0
  if anya_returning and (anya_route.is_empty() or route_door_signature()!=anya_route_door_state):
   var home_route: Array[Vector3] = route_to(1,ANYA_HOME,"place")
   if home_route.is_empty():
    phys[1].drive_grounded(Vector3.ZERO,dt,g_val)
    face(bio,visitor)
    walk_cycle(0)
    return
   anya_route = home_route
   anya_wp = 0
  anya_waiting = anya_guiding and bio.position.distance_to(visitor)>5.5
  if talking==1 or anya_waiting or anya_escort_paused:
   phys[1].drive_grounded(Vector3.ZERO,dt,g_val)
   face(bio,visitor)
   walk_cycle(0)
   return
  anya_stop_time -= dt
  if anya_stop_time>0:
   phys[1].drive_grounded(Vector3.ZERO,dt,g_val)
   walk_cycle(0)
   return
  if anya_route.is_empty():
   anya_guiding = false
   anya_returning = false
   phys[1].drive_grounded(Vector3.ZERO,dt,g_val)
   walk_cycle(0)
   return
  anya_wp = clampi(anya_wp,0,anya_route.size()-1)
  var goal_pt: Vector3 = anya_route[anya_wp]
  var flat_g := Vector3(goal_pt.x-bio.position.x,0.0,goal_pt.z-bio.position.z)
  var dist_g := flat_g.length()
  var is_last := anya_wp >= anya_route.size() - 1
  var arr_r := 0.30 if is_last else 0.65
  if dist_g > arr_r or absf(goal_pt.y-bio.position.y)>0.65:
   var flat_dir := flat_g / maxf(dist_g, 0.001)
   var on_stairs := absf(goal_pt.y-bio.position.y) > 0.22
   var spd_g: float = minf(ANYA_GUIDE_SPEED[gmode], maxf(0.45, dist_g * 2.5)) if (is_last and not on_stairs) else ANYA_GUIDE_SPEED[gmode]
   var steer := flat_dir
   if on_stairs:
    phys[1].drive_grounded(steer * spd_g, dt, g_val)
   else:
    var res_a: Dictionary = phys[1].follow_goal(game.station_nav, self, goal_pt, spd_g, dt, g_val, game.doors, game.pilot, _all_actor_bodies(), to_local(game.pilot.global_position), false, 0.0, arr_r)
    steer = res_a.steer
   if steer.length_squared() > 0.01:
    bio.rotation.y = lerp_angle(bio.rotation.y, atan2(-steer.x,-steer.z), 1.0 - exp(-dt * 5.0))
   walk_cycle(dt)
   return
  phys[1].drive_grounded(Vector3.ZERO,dt,g_val)
  walk_cycle(dt)
  if anya_wp<anya_route.size()-1:
   anya_wp += 1
  elif anya_guiding:
   anya_guiding = false
   anya_stop_time = 4.0
   offer([])
   say("Here is "+directory.target_name(self,anya_target_id)+".")
   anya_route = route_to(1,ANYA_HOME,"place")
   anya_wp = 0
   anya_returning = anya_route.size()>1 or bio.position.distance_to(ANYA_HOME)>0.15
   if not anya_returning:
    anya_route.clear()
  else:
   anya_returning = false
   anya_route.clear()
   anya_wp = 0
   anya_stop_time = 1.5
  return
 anya_waiting = false
 var walking := nearby!=1
 if nearby==1:
  anya_stall = 0.0
  phys[1].drive_grounded(Vector3.ZERO,dt,g_val)
  var df := visitor - bio.position
  if df.length_squared() > 0.01:
   bio.rotation.y = lerp_angle(bio.rotation.y, atan2(-df.x,-df.z), 1.0 - exp(-dt * 4.5))
 else:
  var goal := Vector3(-7+direction*2,0,5.5)
  var res_p: Dictionary = phys[1].follow_goal(game.station_nav, self, goal, ANYA_PATROL_SPEED[gmode], dt, g_val, game.doors, game.pilot, _all_actor_bodies(), to_local(game.pilot.global_position), false, 0.0, 0.25)
  if res_p.arrived:
   direction *= -1
   anya_stall = 0.0
  else:
   if res_p.steer.length_squared() > 0.01:
    bio.rotation.y = lerp_angle(bio.rotation.y, atan2(-res_p.steer.x,-res_p.steer.z), 1.0 - exp(-dt * 4.2))
   if not res_p.waiting_door and absf(bio.position.y) < 0.4 and res_p.stuck > 1.8:
    direction *= -1
    anya_stall = 0.0
   else:
    anya_stall = res_p.stuck
 walk_cycle(dt if walking else 0)

func walk_cycle(dt: float):
 var bio := actors[1]
 var raw_speed := 0.0
 if dt>0.0:
  var v_h := Vector2(phys[1].vel.x,phys[1].vel.z).length() if phys.size()>1 else 0.0
  raw_speed = 0.0 if v_h < 0.05 else v_h
 anya_speed = lerpf(anya_speed, raw_speed, 1.0 - exp(-maxf(dt,0.016) * 7.0))
 anya_prev_pos = bio.position
 var focus_local := Vector3.ZERO
 if talking==1 or nearby==1:
  focus_local = bio.to_local(game.head.global_position)
 elif standalone_studying or (bridge and bridge.studying) or (field and field.phase!=""):
  focus_local = bio.to_local(actors[2].global_position)
 var pmode: int = phys[1].mode if phys.size()>1 else 0
 var ptilt: Quaternion = phys[1].tilt if phys.size()>1 else Quaternion.IDENTITY
 var precov: float = phys[1].recover_progress() if phys.size()>1 else 0.0
 var pimp: float = phys[1].impact_speed if phys.size()>1 else 0.0
 anya_body.animate(dt if dt>0.0 else 0.016,anya_speed,talking==1,standalone_studying or (bridge and bridge.studying),focus_local,clampi(gravity_for_actor(1),0,3),pmode,ptilt,precov,pimp)

func skitter(dt: float, visitor: Vector3, curious := false):
 var pet := actors[2]
 var gmode: int = clampi(gravity_for_actor(2),0,3)
 var g_val: float = float(game.G[gmode])
 fed = maxf(0,fed-dt)
 var goal := Vector3(-5,.35,-1)
 var speed: float = SKITTER_RETREAT[gmode]
 var active_drive: bool = animal!=null and (encounter==null or encounter.phase=="")
 if active_drive:
  goal = animal.choose(self,dt,visitor)
  speed = SKITTER_RETREAT[gmode] if animal.state in ["hide","forage","rest"] else SKITTER_APPROACH[gmode]
 elif fed>0:
  goal = pet.position
  goal.y = .22
 elif curious:
  goal = actors[1].position
  goal.y = .35
  goal = goal.move_toward(pet.position,1.1)
  speed = SKITTER_APPROACH[gmode]
 elif visitor.distance_to(pet.position)<5 and game.pilot.velocity.length()<1.2 and visible_to_player(pet.position):
  goal = visitor
  goal.y = .35
  goal = goal.move_toward(pet.position,1.1)
  goal.x = clampf(goal.x,-5.7,-1)
  goal.z = clampf(goal.z,-5,4)
  speed = SKITTER_APPROACH[gmode]
 if fed<=0:
  var res_s: Dictionary = phys[2].follow_goal(game.station_nav, self, Vector3(goal.x, maxf(0.0, goal.y - 0.35), goal.z), speed, dt, g_val, game.doors, game.pilot, _all_actor_bodies(), to_local(game.pilot.global_position), false, 0.0, 0.14)
  if res_s.steer.length_squared() > 0.01:
   face(pet, pet.position + res_s.steer)
  else:
   face(pet, goal)
 else:
  face(pet, goal)
  phys[2].drive_grounded(Vector3.ZERO, dt, g_val)
 var travel := Vector2(phys[2].vel.x,phys[2].vel.z).length()*dt
 var mode: String = animal.state if active_drive else ""
 var focus := Vector3.ZERO
 if curious or mode=="anya":
  focus = actors[1].position+Vector3.UP*1.3-pet.position
 elif mode=="pip":
  focus = actors[0].position-pet.position
 elif visitor.distance_to(pet.position)<5 and visible_to_player(pet.position):
  focus = visitor-pet.position
 var alarm: bool = mode=="hide" or (focus!=Vector3.ZERO and mode=="" and not curious and game.pilot.velocity.length()>=1.2)
 skitter_body.phys_mode = 0
 skitter_body.phys_tilt = Quaternion.IDENTITY
 skitter_body.phys_recover = 0.0
 skitter_body.animate(dt,travel,fed>0,mode=="rest" or (travel<0.0005 and focus==Vector3.ZERO),alarm,focus,gmode)

func react_to_attack(dt: float):
 var raid = game.breach
 var feet := to_local(game.pilot.global_position)
 var velocity: Vector3 = global_basis.inverse()*game.pilot.velocity
 var vit = vitality_node()
 for i in 3:
  var g: int = gravity_for_actor(i)
  var g_val: float = float(game.G[g])
  var offset: float = [1.35,0.0,.35][i]
  var airborne: bool = phys[i].step(self,actors[i],dt,g,game.G,feet+Vector3.UP*offset,velocity,vit)
  if incapacitated(actors[i]):
   animate_incapacitated(i,dt)
   continue
  var choice = raid.mind(actors[i])
  choice.decide(raid,actors[i],["pip","anya","skitter"][i])
  if airborne:
   choice.trail.clear()
  elif choice.action=="routine" and choice.trail.is_empty():
   var visitor := to_local(game.head.global_position)
   match i:
    0: robot(dt,visitor)
    1: scientist(dt,visitor)
    2: skitter(dt,visitor)
   continue
  elif choice.action=="routine":
   var last: Vector3 = choice.trail[-1]
   var to_last := last - actors[i].position
   face(actors[i],last)
   if to_last.length() <= 0.25:
    choice.trail.pop_back()
    phys[i].drive_grounded(Vector3.ZERO,dt,g_val,i==0,actors[i].position.y)
   else:
    var flat_l := Vector3(to_last.x,0.0,to_last.z)
    var dir_l := flat_l.normalized() if flat_l.length_squared()>0.0001 else Vector3.ZERO
    phys[i].drive_grounded(dir_l*1.6*raid.pace(g),dt,g_val,i==0,last.y)
   walk_cycle(dt)
   continue
  var speed: float = [2.8,3.4,3.8][i]
  var travel: float = 0 if airborne else choice.move(raid,actors[i],speed*raid.pace(g),dt)
  if i==1:
   if airborne or choice.action not in ["duck","hide"]:
    walk_cycle(dt)
   else:
    anya_body.animate(dt,0,false,false,Vector3.ZERO,g,anya_body.MODE_RECOVERING,Quaternion.IDENTITY,0,6)
   anya_prev_pos = actors[i].position
  elif i==2:
   skitter_body.phys_mode = phys[i].mode
   skitter_body.phys_tilt = phys[i].tilt
   skitter_body.phys_recover = phys[i].recover_progress()
   skitter_body.animate(dt,travel,false,false,true,Vector3.ZERO,g)

func _physics_process(dt):
 clock += dt
 var visitor := to_local(game.head.global_position)
 var center := get_viewport().get_visible_rect().size.x/2
 caption.position = Vector2(center-300,125)
 caption.size = Vector2(600,82)
 var top := 212.0
 if field and field.phase=="talk" and talking<0:
  top = maxf(top,caption.position.y+caption.get_combined_minimum_size().y+6)
 choices.position = Vector2(center-choices.size.x/2,top)
 nearby = -1
 var best := 3.25
 for i in 3:
  if incapacitated(actors[i]):
   continue
  var point := actors[i].position+Vector3.UP*(1.4 if i==1 else 0.0)
  var distance := visitor.distance_to(point)
  if distance<best and visible_to_player(point) and (i!=0 or not returning):
   best = distance
   nearby = i
 if remote>=0 and talking<0:
  remote = -1
 abort_incapacitated_escorts()
 if talking>=0 and nearby!=talking and remote<0:
  cancel()
 if game.breach:
  nearby = -1
  react_to_attack(dt)
  _step_crew_variants(dt,visitor)
  return
 if bridge:
  bridge.update(dt)
 if encounter and encounter.phase!="":
  var encounter_airborne: Array[bool] = step_session_physics(dt,visitor)
  if session_physics_invalid(encounter_airborne):
   encounter.stop()
   walk_cycle(0)
   return
  encounter.update(dt,visitor)
  if encounter.phase=="talk" and encounter.lines:
   var index: int = encounter.lines.size()%2
   caption.text = (["Pip","Anya"][index]+" · "+encounter.lines.back()) if visitor.distance_to(encounter.eye(index))<=10 else ""
  return
 if field and talking<0 and not guiding and not anya_guiding:
  if field.phase=="":
   field.consider()
  if field.phase!="":
   var field_airborne: Array[bool] = step_session_physics(dt,visitor)
   if session_physics_invalid(field_airborne):
    field.stop()
    walk_cycle(0)
    return
   field.update(dt,visitor)
   if field.phase!="":
    offer(["Y  Feed" if nearby==2 else "Y  Talk"] if nearby>=0 else [])
    caption.text = NAMES[nearby] if nearby>=0 else ""
    if field.lines and field.phase=="talk":
     var speaker: int = field.lines.size()%2
     if visitor.distance_to(field.eye(speaker))<=10:
      caption.text = ["Pip","Anya"][speaker]+" · "+field.lines.back()
   return
 if talking==0 and not incapacitated(actors[0]) and not pip.task.is_empty() and (not bridge or (not bridge.pending and not chat.visible and not conversation)):
  check_assignment()
 if talking==1 and not incapacitated(actors[1]) and anya_task=="guide_when" and anya_wait_gravity==game.gravity_index and (not bridge or (not bridge.pending and not chat.visible and not conversation)):
  anya_task = ""
  anya_wait_gravity = -1
  start_guide(1,anya_target_id)
 if not bridge and standalone_studying and talking==1 and not chat.visible and not chat.busy() and not conversation:
  var smode: int = game.gravity_index
  if smode==study_prev_mode:
   study_elapsed = -1.0
  else:
   var sat: Vector3 = actors[2].global_position
   var seye: Vector3 = actors[1].global_position+Vector3.UP*1.6
   var sray := PhysicsRayQueryParameters3D.create(seye,sat,1)
   if seye.distance_to(sat)>10 or not get_world_3d().direct_space_state.intersect_ray(sray).is_empty():
    study_elapsed = -1.0
   elif study_cond!=smode or study_elapsed<0:
    study_cond = smode
    study_origin = sat
    study_elapsed = 0.0
   else:
    study_elapsed += dt
    if study_elapsed>=1.0:
     study_samples += 1
     study_prev_mode = smode
     standalone_studying = study_samples<2
     var sdist := study_origin.distance_to(sat)
     var sample := {"seconds":snappedf(study_elapsed,0.01),"displacement_m":snappedf(sdist,0.001),"sample_number":study_samples}
     chat.jev.remember_durable("anya","Sample %d (%s gravity): skitter moved %.3f m in %.2f s." % [study_samples,pip.MODES[smode],sdist,study_elapsed])
     chat.submit_sample(sample)
     study_elapsed = -1.0
 if not bridge and Settings.active==0 and Settings.jev_enabled and talking<0 and not guiding and not anya_guiding and not incapacitated(actors[0]) and not incapacitated(actors[1]):
  ambient_cooldown = maxf(0.0,ambient_cooldown-dt)
  if game.gravity_index!=last_gravity:
   last_gravity = game.gravity_index
   if ambient_cooldown<=0.0 and not chat.busy() and not chat.visible:
    ambient_cooldown = 25.0
    chat.probe_ambient(0,"Station gravity just changed to %s (%.2f m/s^2)." % [game.WORLDS[last_gravity],game.G[last_gravity]])
  if fed>0 and not fed_noticed and actors[1].position.distance_to(actors[2].position)<10.0:
   fed_noticed = true
  if ambient_cooldown<=0.0 and not chat.busy() and not chat.visible:
   if fed_noticed and fed<=0.0:
    fed_noticed = false
    ambient_cooldown = 28.0
    chat.probe_ambient(1,"The visitor just fed the juvenile skitter near the planter while I was watching.")
   elif not garden_noticed:
    var wg = game.get_node("WindowGarden")
    var gdesc: String = wg.keepers.describe()
    var dry := false
    for k in wg.keepers.keepers:
     if k.moisture<0.35 or (k.task=="fill" and wg.keepers.reservoir<=0.0):
      dry = true
    if not gdesc.is_empty() and dry:
     garden_noticed = true
     ambient_cooldown = 35.0
     chat.probe_ambient(0,"Window Garden status: "+gdesc)
 if conversation and rearm_at>0 and Time.get_ticks_msec()>=rearm_at and not audio.busy():
  if voice_ready:
   listen()
  else:
   voice_ready = true
   rearm_at = Time.get_ticks_msec()+300
 if field and field.paused:
  walk_cycle(0)
 else:
  var visitor_feet := to_local(game.pilot.global_position)
  var visitor_vel: Vector3 = global_basis.inverse()*game.pilot.velocity
  var held_res = game.get("held")
  var vit = vitality_node()
  var pip_held: bool = (held_res == actors[0])
  var pip_air := false
  if pip_held:
   var g0h := clampi(gravity_for_actor(0),0,3)
   phys[0].mode = Phys.Mode.FLOATING if g0h == 3 else Phys.Mode.FALLING
   phys[0].vel = Vector3.ZERO
   phys[0].prev_pos = actors[0].position
   pip_air = true
  else:
   pip_air = phys[0].step(self,actors[0],dt,gravity_for_actor(0),game.G,visitor_feet+Vector3.UP*1.35,visitor_vel,vit)
  if phys[0].just_recovered:
   if guiding:
    var t0: Dictionary = directory.find_target(self,"pip",pip_target_id)
    var g0: Vector3 = t0.get("pos",PATH[-1])
    pip_route = route_to(0,g0,str(t0.get("kind","place")))
    waypoint = 0
   elif returning:
    pip_route = route_to(0,PATH[0],"place")
    waypoint = 0
   elif actors[0].position.distance_to(PATH[0])>1.2:
    pip_route = route_to(0,PATH[0],"place")
    waypoint = 0
    returning = true
  if not pip_air and not incapacitated(actors[0]):
   robot(dt,visitor)
  var anya_held: bool = (held_res == actors[1])
  var anya_air := false
  if anya_held:
   var g1h := clampi(gravity_for_actor(1),0,3)
   phys[1].mode = Phys.Mode.FLOATING if g1h == 3 else Phys.Mode.FALLING
   phys[1].vel = Vector3.ZERO
   phys[1].prev_pos = actors[1].position
   anya_air = true
  else:
   anya_air = phys[1].step(self,actors[1],dt,gravity_for_actor(1),game.G,visitor_feet,visitor_vel,vit)
  if phys[1].just_recovered:
   anya_prev_pos = actors[1].position
   if anya_guiding:
    var t1: Dictionary = directory.find_target(self,"anya",anya_target_id)
    var g1: Vector3 = t1.get("pos",ANYA_HOME)
    anya_route = route_to(1,g1,str(t1.get("kind","place")))
    anya_wp = 0
   elif anya_returning:
    anya_route = route_to(1,ANYA_HOME,"place")
    anya_wp = 0
   elif actors[1].position.distance_to(ANYA_HOME)>2.5 or actors[1].position.y>0.5:
    anya_route = route_to(1,ANYA_HOME,"place")
    anya_wp = 0
    anya_returning = true
  if incapacitated(actors[1]):
   animate_incapacitated(1,dt)
   anya_prev_pos = actors[1].position
  elif not anya_air:
   scientist(dt,visitor)
  else:
   var f_local := actors[1].to_local(game.head.global_position) if visitor.distance_to(actors[1].position)<6.0 else Vector3.ZERO
   anya_body.animate(dt,0.0,talking==1,standalone_studying,f_local,clampi(gravity_for_actor(1),0,3),phys[1].mode,phys[1].tilt,phys[1].recover_progress(),phys[1].impact_speed)
   anya_prev_pos = actors[1].position
 var skit_visitor_feet := to_local(game.pilot.global_position)
 var skit_visitor_vel: Vector3 = global_basis.inverse()*game.pilot.velocity
 var skit_held: bool = (game.get("held") == actors[2])
 var skit_air := false
 if skit_held:
  var g2h := clampi(gravity_for_actor(2),0,3)
  phys[2].mode = Phys.Mode.FLOATING if g2h == 3 else Phys.Mode.FALLING
  phys[2].vel = Vector3.ZERO
  phys[2].prev_pos = actors[2].position
  skit_air = true
 else:
  skit_air = phys[2].step(self,actors[2],dt,gravity_for_actor(2),game.G,skit_visitor_feet+Vector3.UP*0.35,skit_visitor_vel,vitality_node())
 if incapacitated(actors[2]):
  fed = maxf(0,fed-dt)
  animate_incapacitated(2,dt)
 elif skit_air:
  fed = maxf(0,fed-dt)
  skitter_body.phys_mode = phys[2].mode
  skitter_body.phys_tilt = phys[2].tilt
  skitter_body.phys_recover = phys[2].recover_progress()
  skitter_body.animate(dt,0.0,false,false,phys[2].mode==Phys.Mode.FALLING,Vector3.ZERO,clampi(gravity_for_actor(2),0,3))
 else:
  skitter(dt,visitor)
 _step_crew_variants(dt,visitor)
 if guiding:
  if bridge and nearby==0:
   offer(["J  Ask agent","I  Speak","U  Dismiss"])
  elif not bridge and Settings.active>=0 and nearby==0:
   offer(["J  Ask "+Settings.PROVIDERS[Settings.active],"I  Speak","U  Dismiss"])
  else:
   offer(["U  Dismiss"])
  var gname: String = "the gallery" if pip_target_id=="gallery" else directory.target_name(self,pip_target_id)
  caption.text = "Pip is waiting for you." if waiting else "Follow Pip to "+gname+"."
 elif anya_guiding:
  if bridge and nearby==1:
   offer(["J  Ask agent","I  Speak","U  Dismiss"])
  elif not bridge and Settings.active>=0 and nearby==1:
   offer(["J  Ask "+Settings.PROVIDERS[Settings.active],"I  Speak","U  Dismiss"])
  else:
   offer(["U  Dismiss"])
  caption.text = "Anya is waiting for you." if anya_waiting else "Follow Anya to "+directory.target_name(self,anya_target_id)+"."
 elif (returning and stop_time>0) or (anya_returning and anya_stop_time>0):
  pass
 elif talking<0:
  if talking_crew >= 0:
   if talking_crew >= crew_actors.size() or visitor.distance_to(crew_actors[talking_crew].position) > 3.8:
    talking_crew = -1
    offer([])
  elif nearby>=0:
   caption.text = NAMES[nearby]
   offer(["Y  Feed" if nearby==2 else "Y  Talk"])
  elif nearby_crew >= 0:
   caption.text = str(CREW_DEFS[nearby_crew].label)
   offer(["Y  Talk"])
  else:
   var keeper_text: String = game.get_node("WindowGarden").keepers.describe()
   caption.text = keeper_text if not keeper_text.is_empty() else (ambient_caption if clock<ambient_caption_until else "")
   offer([])

func _notification(what):
 if what in [NOTIFICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT] and is_node_ready():
  if field:
   field.stop()
  cancel()


func _exit_tree():
 if is_instance_valid(audio):
  audio.stop()

func actor_node_for(info: Dictionary) -> Node3D:
 if info.is_empty():
  return null
 var idx := int(info.get("index", -1))
 if info.get("group") == "actors" and idx >= 0 and idx < actors.size():
  return actors[idx]
 if info.get("group") == "crew" and idx >= 0 and idx < crew_actors.size():
  return crew_actors[idx]
 return null

func body_info_for(collider: Node) -> Dictionary:
 var cur: Node = collider
 while cur != null:
  if cur is Node3D:
   var idx := actors.find(cur)
   if idx >= 0:
    var kinds := ["robot", "human", "creature"]
    var masses := [95.0, 62.0, 18.0]
    return {"group": "actors", "index": idx, "kind": kinds[idx], "mass_kg": masses[idx], "label": NAMES[idx]}
   var cidx := crew_actors.find(cur)
   if cidx >= 0:
    return {"group": "crew", "index": cidx, "kind": "human", "mass_kg": 68.0, "label": str(CREW_DEFS[cidx].label)}
  cur = cur.get_parent()
 return {}

func apply_world_impulse(collider: Node, world_impulse: Vector3, world_pos: Vector3) -> Dictionary:
 var info := body_info_for(collider)
 if info.is_empty():
  return {"applied": false}
 var idx: int = int(info.index)
 var mass_kg: float = float(info.mass_kg)
 var actor_node: Node3D = actors[idx] if info.group == "actors" else crew_actors[idx]
 var p = phys[idx] if (info.group == "actors" and idx < phys.size()) else (crew_phys[idx] if (info.group == "crew" and idx < crew_phys.size()) else null)
 if p != null and p.has_method("apply_impulse"):
  var local_imp: Vector3 = global_basis.inverse() * world_impulse
  var local_off: Vector3 = global_basis.inverse() * (world_pos - actor_node.global_position)
  p.apply_impulse(local_imp, mass_kg, local_off)
  var dv_mag := world_impulse.length() / maxf(mass_kg, 1.0)
  var intensity := clampf(dv_mag * 0.45, 0.12, 0.95)
  var d = disposition(actor_node)
  if d != null and d.has_method("scare"):
   d.scare(clock, world_pos, intensity, "impact")
  if clock >= ambient_caption_until - 1.5:
   var kind_str := str(info.kind)
   var react := "Whoa — watch that!"
   if kind_str == "robot":
    react = "Warning: physical impact detected."
   elif kind_str == "creature":
    react = "*startled chirp*"
   elif dv_mag > 0.35:
    react = "Hey! Easy with the rig!"
   ambient_caption = str(info.label) + " · " + react
   ambient_caption_until = clock + 3.2
  if game != null and game.get("soundscape") != null:
   var pitch := 1.05 if str(info.kind) == "robot" else 0.72
   game.soundscape.cue("Objects", "clank", world_pos, -8.0, pitch)
  return {"applied": true, "kind": str(info.kind), "mass_kg": mass_kg, "label": str(info.label), "stress": float(d.stress) if d != null else 0.0}
 return {"applied": false}

func _init_crew_variants():
 crew_actors.clear()
 crew_bodies.clear()
 crew_phys.clear()
 crew_wp.clear()
 crew_pause.clear()
 crew_speed.clear()
 crew_prev_pos.clear()
 crew_stall.clear()
 crew_line_idx.clear()
 nearby_crew = -1
 talking_crew = -1
 crew_social_a = -1
 crew_social_b = -1
 crew_social_timer = 0.0
 crew_social_cooldown = 14.0
 var Humanoid := preload("res://humanoid_body.gd")
 var Disposition := preload("res://disposition.gd")
 for i in CREW_DEFS.size():
  var spec: Dictionary = CREW_DEFS[i]
  var start: Vector3 = spec.waypoints[0]
  var p := Phys.new()
  p.deck_offset = 0.0
  p.com_height = 0.92
  p.radius = 0.30
  p.rest_radius = 0.30
  p.lift_impulse = 0.54
  p.spin_scale = 0.50
  p.allow_upper_deck = true
  p.seed_id = 10 + i
  p.bounds_min = Rooms.STATION_BOUNDS_MIN
  p.bounds_max = Rooms.STATION_BOUNDS_MAX
  p.station_nav = game.station_nav
  var node := p.create_body(self, str(spec.id), start, "human", str(spec.label), 68.0, 0.30, 1.66, 0.83)
  var lbl := str(spec.label)
  p.on_impact_cb = func(wp: Vector3, dvm: float): _on_actor_impact(node, wp, dvm, "human", lbl)
  node.rotation.y = spec.yaw
  var body = Humanoid.new()
  body.model_id = spec.id
  body.fallback_id = ""
  node.add_child(body)
  p.init_pos(start,clampi(game.gravity_index,0,3))
  crew_actors.append(node)
  crew_bodies.append(body)
  crew_phys.append(p)
  crew_wp.append(1 % spec.waypoints.size())
  crew_pause.append(float(i) * 1.1)
  crew_speed.append(0.0)
  crew_prev_pos.append(start)
  crew_stall.append(0.0)
  crew_line_idx.append(0)
  dispositions[node] = Disposition.new(spec.id)

func _step_crew_variants(dt: float, visitor: Vector3):
 if crew_actors.is_empty():
  return
 # Find closest visible crew member for Crew <-> Player Y Talk prompt
 nearby_crew = -1
 var best_c := 3.25
 for i in crew_actors.size():
  if incapacitated(crew_actors[i]):
   continue
  var c_point := crew_actors[i].position + Vector3.UP * 1.4
  var c_dist := visitor.distance_to(c_point)
  if c_dist < best_c and visible_to_player(c_point):
   best_c = c_dist
   nearby_crew = i
 # Update ambient Crew <-> Crew proximity social exchanges
 crew_social_cooldown = maxf(0.0, crew_social_cooldown - dt)
 if crew_social_a >= 0:
  crew_social_timer -= dt
  if crew_social_timer <= 0.0 or incapacitated(crew_actors[crew_social_a]) or incapacitated(crew_actors[crew_social_b]):
   crew_social_a = -1
   crew_social_b = -1
   crew_social_cooldown = 26.0
 elif crew_social_cooldown <= 0.0 and talking_crew < 0:
  for i in crew_actors.size():
   for j in range(i + 1, crew_actors.size()):
    if incapacitated(crew_actors[i]) or incapacitated(crew_actors[j]):
     continue
    if crew_actors[i].position.distance_to(crew_actors[j].position) < 3.6:
     crew_social_a = i
     crew_social_b = j
     crew_social_timer = 7.6
     crew_social_pair_idx = (crew_social_pair_idx + 1) % CREW_SOCIAL_EXCHANGES.size()
     var ex: Array = CREW_SOCIAL_EXCHANGES[crew_social_pair_idx]
     var mid := (crew_actors[i].position + crew_actors[j].position) * 0.5
     if visitor.distance_to(mid) < 9.5:
      ambient_caption = str(ex[2])
      ambient_caption_until = clock + 3.8
     break
   if crew_social_a >= 0:
    break
 # Halfway through social exchange, swap line to the second crew member
 if crew_social_a >= 0 and crew_social_timer < 3.8 and crew_social_timer + dt >= 3.8:
  var ex2: Array = CREW_SOCIAL_EXCHANGES[crew_social_pair_idx]
  var mid2 := (crew_actors[crew_social_a].position + crew_actors[crew_social_b].position) * 0.5
  if visitor.distance_to(mid2) < 9.5:
   ambient_caption = str(ex2[3])
   ambient_caption_until = clock + 3.8
 var visitor_feet: Vector3 = to_local(game.pilot.global_position)
 var visitor_vel: Vector3 = global_basis.inverse()*game.pilot.velocity
 var vit = vitality_node()
 var others := _all_actor_bodies()
 for i in crew_actors.size():
  var spec: Dictionary = CREW_DEFS[i]
  var node: Node3D = crew_actors[i]
  var body = crew_bodies[i]
  var p = crew_phys[i]
  var g: int = gravity_for_actor(0) if not game.has_method("gravity_index_at") else game.gravity_index_at(node.global_position)
  var g_clamped := clampi(g,0,3)
  var g_val: float = float(game.G[g_clamped])
  var crew_held: bool = (game.get("held") == node)
  var airborne := false
  if crew_held:
   p.mode = Phys.Mode.FLOATING if g_clamped == 3 else Phys.Mode.FALLING
   p.vel = Vector3.ZERO
   p.prev_pos = node.position
   airborne = true
  else:
   airborne = p.step(self,node,dt,g,game.G,visitor_feet,visitor_vel,vit)
  var speed := 0.0
  var is_talking := false
  var focus_local := Vector3.ZERO
  var in_social := (i == crew_social_a or i == crew_social_b)
  if not airborne and not incapacitated(node):
   var target_speed := 0.0
   var drive_vec := Vector3.ZERO
   var drove_via_nav := false
   if i == talking_crew:
    is_talking = true
    var df := visitor_feet - node.position
    if df.length_squared() > 0.01:
     node.rotation.y = lerp_angle(node.rotation.y, atan2(-df.x,-df.z), 1.0 - exp(-dt * 4.5))
    focus_local = node.to_local(game.head.global_position)
    crew_stall[i] = 0.0
   elif in_social:
    var partner_idx := crew_social_b if i == crew_social_a else crew_social_a
    var partner: Node3D = crew_actors[partner_idx]
    var dp_vec := partner.position - node.position
    if dp_vec.length_squared() > 0.01:
     node.rotation.y = lerp_angle(node.rotation.y, atan2(-dp_vec.x,-dp_vec.z), 1.0 - exp(-dt * 4.2))
    focus_local = node.to_local(partner.global_position + Vector3.UP * 1.55)
    is_talking = (i == crew_social_a and crew_social_timer >= 3.8) or (i == crew_social_b and crew_social_timer < 3.8)
    crew_stall[i] = 0.0
   elif crew_pause[i] > 0.0:
    crew_pause[i] = maxf(0.0,crew_pause[i]-dt)
    crew_stall[i] = 0.0
   else:
    var wps: Array = spec.waypoints
    var target: Vector3 = wps[crew_wp[i]]
    var flat := Vector3(target.x-node.position.x,0.0,target.z-node.position.z)
    var dist := flat.length()
    var pace_mult: float = 0.62 if g_clamped==3 else (0.86 if g_clamped==2 else 1.0)
    var arrive_ease := clampf(dist / 0.85, 0.28, 1.0) if (p.nav_path.size() <= 1 and absf(target.y - node.position.y) < 0.35) else 1.0
    target_speed = float(spec.speed) * pace_mult * arrive_ease
    var res_c: Dictionary = p.follow_goal(game.station_nav, self, target, target_speed, dt, g_val, game.doors, game.pilot, others, visitor_feet, false, 0.0, 0.28)
    drove_via_nav = true
    if res_c.arrived:
     crew_wp[i] = (crew_wp[i] + 1) % wps.size()
     crew_pause[i] = spec.pause
     crew_stall[i] = 0.0
    else:
     if res_c.steer.length_squared() > 0.01:
      var desired_yaw := atan2(-res_c.steer.x,-res_c.steer.z)
      node.rotation.y = lerp_angle(node.rotation.y,desired_yaw,1.0-exp(-dt*3.8))
     if not res_c.waiting_door and absf(target.y - node.position.y) < 0.4 and res_c.stuck > 2.2:
      crew_wp[i] = (crew_wp[i] + 1) % wps.size()
      crew_pause[i] = 1.2
      crew_stall[i] = 0.0
     else:
      crew_stall[i] = res_c.stuck
   if not drove_via_nav:
    p.drive_grounded(drive_vec, dt, g_val)
   var real_spd := Vector2(p.vel.x, p.vel.z).length()
   crew_speed[i] = lerpf(crew_speed[i], real_spd, 1.0 - exp(-dt * 6.5))
   speed = crew_speed[i]
  else:
   crew_speed[i] = 0.0
  if focus_local == Vector3.ZERO and visitor.distance_to(node.position) < 5.5:
   focus_local = node.to_local(game.head.global_position)
  body.animate(dt,speed,is_talking,false,focus_local,g_clamped,p.mode,p.tilt,p.recover_progress(),p.impact_speed)
  crew_prev_pos[i] = node.position
