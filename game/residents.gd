extends Node3D

const Bridge = preload("res://agent_bridge.gd")
const Settings = preload("res://api_settings.gd")

# Reversible track route. Lift before reaching the first riser and land
# beyond the top edge. The actor itself moves so perception follows Pip.
const PATH := [Vector3(1,1.35,6),Vector3(6,1.35,5.5),Vector3(11,1.35,5.5),
 Vector3(11,2,4.7),Vector3(11,2,4),Vector3(11,6,-6),
 Vector3(11,6,-6.7),Vector3(11,5.35,-7.5),Vector3(11,5.35,-10)]
const NAMES := ["Pip · Station guide","Anya · Field biologist","Skitter · Juvenile"]
var game
var actors: Array[Node3D] = []
var limbs: Array[Node3D] = []
var skitter_body := preload("res://skitter_body.gd").new()
var pip_body := preload("res://pip_body.gd").new()
var clock := 0.0
var waypoint := 0
var guiding := false
var returning := false
var waiting := false
var stop_time := 0.0
var nearby := -1
var talking := -1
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

func _ready():
 game = get_parent()
 audio = game.api_settings.audio
 add_child(mic)
 mic.update.connect(heard)
 var bot := actor(PATH[0])
 bot.add_child(pip_body)
 var bio := actor(Vector3(-7,0,5.5))
 game.part(bio,Vector3(0,1.13,0),Vector3(.43,.67,.29),game.PEARL)
 game.part(bio,Vector3(0,1.62,0),Vector3(.27,.31,.25),Color("ad6746"))
 game.part(bio,Vector3(0,1.77,.02),Vector3(.31,.13,.31),game.DARK)
 game.part(bio,Vector3(.1,1.3,-.16),Vector3(.11,.08,.02),game.BLUE)
 var pet := actor(Vector3(-5,.35,-1))
 pet.add_child(skitter_body)
 for side in [-1,1]:
  limbs.append(joint(bio,Vector3(.12*side,.81,0),Vector3(.18,.8,.23),game.BLUE))
  limbs.append(joint(bio,Vector3(.3*side,1.39,0),Vector3(.14,.6,.16),game.PEARL))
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
   waypoint = maxi(0,waypoint-1)
  bridge.leave()
 silence()
 talking = -1
 caption.text = ""
 offer([])

func say(line: String):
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

func start_assignment():
 # Stop the microphone while waiting. No network polling or new voice turns.
 conversation = false
 rearm_at = 0
 mic.cancel()
 audio.stop()
 offer(options if bridge else ["U  Leave"])
 if pip.task=="announce_change":
  say("I'll call out the next gravity change.")
 elif pip.task=="guide_when" and pip.target!=game.gravity_index:
  say("I'll lead you to the gallery when gravity switches to "+game.WORLDS[pip.target]+".")
 check_assignment()

func check_assignment():
 var task: String = pip.poll(game.gravity_index)
 if bridge and task!="":
  bridge.remember("pip",{"trigger":task,"gravity":pip.MODES[game.gravity_index]})
 match task:
  "guide_now","guide_when":
   act("H  Gallery")
  "announce_change":
   var i: int = game.gravity_index
   say("Gravity changed to %s. %.2f metres per second squared." % [game.WORLDS[i],game.G[i]])
   offer(options)

func act(item: String):
 if field and field.phase!="" and item in ["Y  Talk","Y  Feed"]:
  field.suspend()
 if field and item=="H  Gallery":
  field.stop()
  field.return_after_visit = false
 if item=="F6  Cancel encounter":
  encounter.stop()
  return
 if item=="I  Done":
  mic.done()
  caption.text = "Finishing…"
  offer(["U  Leave"])
  return
 if bridge and guiding and (item.begins_with("J ") or item=="I  Speak") and nearby==0:
  talking = 0
  guiding = false
  offer(options)
 if item in ["I  Speak","I  Interrupt"]:
  listen()
  return
 silence()
 match item:
  "Y  Talk":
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
   if not bridge or not bridge.escort:
    waypoint = 1
   if bridge:
    bridge.escort = true
    pip.task = ""
   guiding = true
   returning = false
   stop_time = 0
   say("Follow my blue light. I'll wait if you fall behind.")
   talking = -1
   offer(["U  Dismiss"])
  "J  Ask agent","J  Ask locally","J  Ask OpenRouter","J  Ask OpenAI":
   chat.begin(self)
  "U  Dismiss":
   if bridge:
    cancel()
    return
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

func face(body: Node3D, to: Vector3):
 to.y = body.position.y
 if body.position.distance_to(to)>.02:
  body.look_at(to_global(to))

func robot(dt: float, visitor: Vector3):
 var bot := actors[0]
 var distance := bot.position.distance_to(visitor)
 waiting = guiding and distance>5.5
 if talking==0 or waiting or (not guiding and not returning and nearby==0):
  face(bot,visitor)
  return
 stop_time -= dt
 if stop_time>0:
  return
 var target: Vector3 = PATH[waypoint]
 var next := bot.position.move_toward(target,dt*(2.45 if guiding or returning else .85))
 face(bot,target)
 if next.distance_to(visitor)<.85 and next.distance_to(visitor)<distance:
  return
 bot.position = next
 if bot.position!=target:
  return
 if guiding:
  if waypoint==PATH.size()-1:
   if bridge:
    bridge.escort = false
    bridge.remember("pip",{"outcome":"arrived at gallery"})
   guiding = false
   returning = true
   stop_time = 5
   offer([])
   say("Here we are. The best view on the station.")
  else:
   waypoint += 1
 elif returning:
  if waypoint==0:
   returning = false
   stop_time = 3
  else:
   waypoint -= 1
 else:
  waypoint = 1-waypoint
  stop_time = 3

func scientist(dt: float, visitor: Vector3):
 var bio := actors[1]
 var walking := nearby!=1
 if nearby==1:
  face(bio,visitor)
 else:
  var goal := Vector3(-7+direction*2,0,5.5)
  face(bio,goal)
  bio.position = bio.position.move_toward(goal,dt*.8)
  if bio.position==goal:
   direction *= -1
 walk_cycle(dt if walking else 0)

func walk_cycle(dt: float):
 stride += dt*4
 var swing := sin(stride)*.35 if dt>0 else 0.0
 for i in 4:
  limbs[i].rotation.x = swing*(1 if i in [0,3] else -1)
 if talking==1:
  limbs[1].rotation.x = 1.1+.2*sin(clock*4)

func skitter(dt: float, visitor: Vector3, curious := false):
 var pet := actors[2]
 fed = maxf(0,fed-dt)
 var goal := Vector3(-5,.35,-1)
 var speed := 1.8
 if animal and encounter.phase=="":
  goal = animal.choose(self,dt,visitor)
  speed = 1.8 if animal.state in ["hide","forage","rest"] else .65
 elif fed>0:
  goal = pet.position
  goal.y = .22
 elif curious:
  goal = actors[1].position
  goal.y = .35
  goal = goal.move_toward(pet.position,1.1)
  speed = .65
 elif visitor.distance_to(pet.position)<5 and game.pilot.velocity.length()<1.2 and visible_to_player(pet.position):
  goal = visitor
  goal.y = .35
  goal = goal.move_toward(pet.position,1.1)
  goal.x = clampf(goal.x,-5.7,-1)
  goal.z = clampf(goal.z,-5,4)
  speed = .65
 var before := pet.position
 face(pet,goal)
 pet.position = pet.position.move_toward(goal,speed*dt)
 var travel := Vector2(pet.position.x-before.x,pet.position.z-before.z).length()
 var mode: String = animal.state if animal and encounter.phase=="" else ""
 var focus := Vector3.ZERO
 if curious or mode=="anya":
  focus = actors[1].position+Vector3.UP*1.3-pet.position
 elif mode=="pip":
  focus = actors[0].position-pet.position
 elif visitor.distance_to(pet.position)<5 and visible_to_player(pet.position):
  focus = visitor-pet.position
 var alarm: bool = mode=="hide" or (focus!=Vector3.ZERO and mode=="" and not curious and game.pilot.velocity.length()>=1.2)
 skitter_body.animate(dt,travel,fed>0,mode=="rest" or (travel==0 and focus==Vector3.ZERO),alarm,focus)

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
  var point := actors[i].position+Vector3.UP*(1.4 if i==1 else 0.0)
  var distance := visitor.distance_to(point)
  if distance<best and visible_to_player(point) and (i!=0 or not returning):
   best = distance
   nearby = i
 if talking>=0 and nearby!=talking:
  cancel()
 if bridge:
  bridge.update(dt)
 if encounter and encounter.phase!="":
  encounter.update(dt,visitor)
  if encounter.phase=="talk" and encounter.lines:
   var index: int = encounter.lines.size()%2
   caption.text = (["Pip","Anya"][index]+" · "+encounter.lines.back()) if visitor.distance_to(encounter.eye(index))<=10 else ""
  return
 if field and talking<0 and not guiding:
  if field.phase=="":
   field.consider()
  if field.phase!="":
   field.update(dt,visitor)
   if field.phase!="":
    offer(["Y  Feed" if nearby==2 else "Y  Talk"] if nearby>=0 else [])
    caption.text = NAMES[nearby] if nearby>=0 else ""
    if field.lines and field.phase=="talk":
     var speaker: int = field.lines.size()%2
     if visitor.distance_to(field.eye(speaker))<=10:
      caption.text = ["Pip","Anya"][speaker]+" · "+field.lines.back()
    return
 if talking==0 and not pip.task.is_empty() and (not bridge or (not bridge.pending and not chat.visible and not conversation)):
  check_assignment()
 if conversation and rearm_at>0 and Time.get_ticks_msec()>=rearm_at and not audio.busy():
  if voice_ready:
   listen()
  else:
   voice_ready = true
   rearm_at = Time.get_ticks_msec()+300
 if field and field.paused:
  walk_cycle(0)
 else:
  robot(dt,visitor)
  scientist(dt,visitor)
 skitter(dt,visitor)
 if guiding:
  offer(["J  Ask agent","I  Speak","U  Dismiss"] if bridge and nearby==0 else ["U  Dismiss"])
  caption.text = "Pip is waiting for you." if waiting else "Follow Pip to the gallery."
 elif returning and stop_time>0:
  pass
 elif talking<0:
  if nearby>=0:
   caption.text = NAMES[nearby]
   offer(["Y  Feed" if nearby==2 else "Y  Talk"])
  else:
   caption.text = game.get_node("WindowGarden").keepers.describe()
   offer([])

func _notification(what):
 if what in [NOTIFICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT] and is_node_ready():
  if field:
   field.stop()
  cancel()


func _exit_tree():
 if is_instance_valid(audio):
  audio.stop()
