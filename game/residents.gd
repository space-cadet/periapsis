extends Node3D

const Settings = preload("res://api_settings.gd")

# A reversible route across the clear plaza and up the centre of the stair.
const PATH := [Vector3(1,1.35,6),Vector3(6,1.35,5.5),Vector3(11,1.35,5.5),
 Vector3(11,1.35,4),Vector3(11,5.35,-6),Vector3(11,5.35,-10)]
const NAMES := ["Pip · Station guide","Anya · Field biologist","Skitter · Juvenile"]
var game
var actors: Array[Node3D] = []
var limbs: Array[Node3D] = []
var feet: Array[Node3D] = []
var sensor: MeshInstance3D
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
 game.part(bot,Vector3.ZERO,Vector3(.68,.46,.5),game.PEARL)
 game.part(bot,Vector3(0,0,-.25),Vector3(.57,.31,.06),game.DARK)
 sensor = game.part(bot,Vector3(0,0,-.29),Vector3(.19,.11,.04),game.ICE,true)
 var bio := actor(Vector3(-7,0,5.5))
 game.part(bio,Vector3(0,1.13,0),Vector3(.43,.67,.29),game.PEARL)
 game.part(bio,Vector3(0,1.62,0),Vector3(.27,.31,.25),Color("ad6746"))
 game.part(bio,Vector3(0,1.77,.02),Vector3(.31,.13,.31),game.DARK)
 game.part(bio,Vector3(.1,1.3,-.16),Vector3(.11,.08,.02),game.BLUE)
 var pet := actor(Vector3(-5,.35,-1))
 game.part(pet,Vector3.ZERO,Vector3(.48,.29,.72),game.COPPER)
 game.part(pet,Vector3(0,.15,-.34),Vector3(.38,.24,.31),game.BLUE)
 for side in [-1,1]:
  game.part(bot,Vector3(.39*side,0,0),Vector3(.1,.32,.38),game.COPPER)
  limbs.append(joint(bio,Vector3(.12*side,.81,0),Vector3(.18,.8,.23),game.BLUE))
  limbs.append(joint(bio,Vector3(.3*side,1.39,0),Vector3(.14,.6,.16),game.PEARL))
  game.part(pet,Vector3(side*.1,.18,-.5),Vector3.ONE*.065,game.ICE,true)
  for i in 3:
   feet.append(joint(pet,Vector3(side*.29,0,(i-1)*.25),Vector3(.09,.34,.09),game.BLUE))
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
 for item in actions:
  if item.begins_with(OS.get_keycode_string(code)+" "):
   act(item)
   return true
 return false

func silence():
 pip.task = ""
 conversation = false
 rearm_at = 0
 mic.cancel()
 audio.stop()
 if chat:
  chat.stop()

func cancel():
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
   if talking==0 and words in ["show me the gallery","take me to the gallery","lead the way"]:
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
 offer(["U  Leave"])
 if pip.task=="announce_change":
  say("I'll call out the next gravity change.")
 elif pip.task=="guide_when" and pip.target!=game.gravity_index:
  say("I'll lead you to the gallery when gravity switches to "+game.WORLDS[pip.target]+".")
 check_assignment()

func check_assignment():
 match pip.poll(game.gravity_index):
  "guide_now","guide_when":
   act("H  Gallery")
  "announce_change":
   var i: int = game.gravity_index
   say("Gravity changed to %s. %.2f metres per second squared." % [game.WORLDS[i],game.G[i]])
   offer(options)

func act(item: String):
 if item=="I  Done":
  mic.done()
  caption.text = "Finishing…"
  offer(["U  Leave"])
  return
 if item in ["I  Speak","I  Interrupt"]:
  listen()
  return
 silence()
 match item:
  "Y  Talk":
   talking = nearby
   options = ["H  Gallery" if talking==0 else "H  Skitter"]
   Settings.load_keys()
   if Settings.active>=0:
    options.append("J  Ask "+Settings.PROVIDERS[Settings.active])
   elif OS.get_name()=="macOS" and not game.touch_mode:
    options.append("J  Ask locally")
   options.append("I  Speak")
   options.append("U  Leave")
   offer(options)
   say("Going up? I can show you the observation gallery." if talking==0 else "Have you met the little six-legged fellow near the planter?")
   var service: String = Settings.PROVIDERS[Settings.active] if Settings.active>=0 else "local"
   caption.text += "\nSpeak · "+service+" text · listens after replies until you leave"
  "Y  Feed":
   talking = 2
   fed = 5
   say("The skitter folds its legs and nibbles the pellet.")
   offer(["U  Leave"])
  "H  Skitter":
   say("Walk slowly. Sudden movement scares it back to the planter.")
  "H  Gallery":
   waypoint = 1
   guiding = true
   returning = false
   stop_time = 0
   say("Follow my blue light. I'll wait if you fall behind.")
   talking = -1
   offer(["U  Dismiss"])
  "J  Ask locally","J  Ask OpenRouter","J  Ask OpenAI":
   chat.begin(self)
  "U  Dismiss":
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
 sensor.scale.x = 1.4+.3*sin(clock*7) if nearby==0 or waiting else 1.0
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
 var swing := 0.0
 if nearby==1:
  face(bio,visitor)
 else:
  var goal := Vector3(-7+direction*2,0,5.5)
  face(bio,goal)
  bio.position = bio.position.move_toward(goal,dt*.8)
  stride += dt*4
  swing = sin(stride)*.35
  if bio.position==goal:
   direction *= -1
 for i in 4:
  limbs[i].rotation.x = swing*(1 if i in [0,3] else -1)
 if talking==1:
  limbs[1].rotation.x = 1.1+.2*sin(clock*4)

func skitter(dt: float, visitor: Vector3):
 var pet := actors[2]
 fed = maxf(0,fed-dt)
 var goal := Vector3(-5,.35,-1)
 var speed := 1.8
 if fed>0:
  goal = pet.position
  goal.y = .22
 elif visitor.distance_to(pet.position)<5 and game.pilot.velocity.length()<1.2 and visible_to_player(pet.position):
  goal = visitor
  goal.y = .35
  goal = goal.move_toward(pet.position,1.1)
  goal.x = clampf(goal.x,-5.7,-1)
  goal.z = clampf(goal.z,-5,4)
  speed = .65
 face(pet,goal)
 pet.position = pet.position.move_toward(goal,speed*dt)
 for i in 6:
  feet[i].rotation.x = 1.0 if fed>0 else (sin(clock*12+i*PI)*.5 if goal!=pet.position else 0.0)

func _physics_process(dt):
 clock += dt
 var visitor := to_local(game.head.global_position)
 var center := get_viewport().get_visible_rect().size.x/2
 caption.position = Vector2(center-300,125)
 caption.size = Vector2(600,82)
 choices.position = Vector2(center-choices.size.x/2,212)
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
 if talking==0 and not pip.task.is_empty():
  check_assignment()
 if conversation and rearm_at>0 and Time.get_ticks_msec()>=rearm_at and not audio.busy():
  if voice_ready:
   listen()
  else:
   voice_ready = true
   rearm_at = Time.get_ticks_msec()+300
 robot(dt,visitor)
 scientist(dt,visitor)
 skitter(dt,visitor)
 if guiding:
  offer(["U  Dismiss"])
  caption.text = "Pip is waiting for you." if waiting else "Follow Pip to the gallery."
 elif returning and stop_time>0:
  pass
 elif talking<0:
  if nearby>=0:
   caption.text = NAMES[nearby]
   offer(["Y  Feed" if nearby==2 else "Y  Talk"])
  else:
   caption.text = ""
   offer([])

func _notification(what):
 if what in [NOTIFICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT] and is_node_ready():
  cancel()


func _exit_tree():
 if is_instance_valid(audio):
  audio.stop()
