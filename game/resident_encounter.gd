extends RefCounted

# A bounded field exercise. Only the speaker's observations cross the bridge.
const NAMES := ["pip","anya"]
var r
var bus
var phase := ""
var start := 0.0
var origin := Vector3.ZERO
var travel := 0.0
var lines: Array[String] = []
var request := {}
var deadline := 0
var next_line := 0.0
var gravity := 0

func _init(host, connection):
 r = host
 bus = connection

func eye(i: int) -> Vector3:
 return r.actors[i].position + Vector3.UP*(1.55 if i==1 else 0.0)

func sees(a: int, b: int, radius: float) -> bool:
 if eye(a).distance_to(eye(b))>radius:
  return false
 var ray := PhysicsRayQueryParameters3D.create(r.to_global(eye(a)),r.to_global(eye(b)),1)
 return r.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func toggle():
 if phase!="":
  stop()
 elif bus.online() and r.talking<0 and not r.guiding and not r.returning and not r.anya_guiding and not r.anya_returning and not r.incapacitated(r.actors[0]) and not r.incapacitated(r.actors[1]) and not r.incapacitated(r.actors[2]) and r.fed<=0:
  lines.clear()
  phase = "watch"
  start = r.clock
  gravity = r.game.gravity_index
  origin = eye(2)
  travel = 0.0
  r.offer(["F6  Cancel encounter"])
  r.caption.text = "Anya is watching the skitter."

func stop():
 r.audio.stop()
 r.pip_route.clear()
 if request:
  bus.send({"kind":"interrupt","actor":request.actor})
  request = {}
 if phase in ["meet","talk"]:
  r.returning = true
  r.waypoint = 0
  r.stop_time = 0
 phase = ""
 r.caption.text = ""
 r.offer([])

func update(dt: float, visitor: Vector3):
 if not bus.online() or gravity!=r.game.gravity_index or r.clock-start>145:
  stop()
  return
 match phase:
  "watch":
   if not sees(1,2,10) or r.clock-start>18:
    stop()
    return
   r.face(r.actors[1],eye(2))
   r.skitter(dt,visitor,true)
   travel = origin.distance_to(eye(2))
   if eye(2).distance_to(r.actors[1].position)<1.35:
    bus.remember("anya",{"observed":"skitter approached me","displacement_m":travel})
    phase = "meet"
    r.caption.text = "Anya is looking for Pip."
  "meet":
   r.skitter(dt,visitor)
   if r.clock-start>35:
    stop()
    return
   if not sees(1,0,16):
    return
   for i in 2:
    var body: Node3D = r.actors[i]
    var goal := eye(1-i)
    goal.y = body.position.y
    r.face(body,goal)
    if body.position.distance_to(goal)>2.1:
     var candidate := body.position.move_toward(goal,dt*(1.6 if i==0 else 1.1))
     if Vector2(candidate.x-visitor.x,candidate.z-visitor.z).length()>.8:
      body.position = candidate
   r.walk_cycle(dt)
   if sees(1,0,2.3):
    phase = "talk"
    next_line = r.clock
    r.walk_cycle(0)
  "talk":
   r.skitter(dt,visitor)
   if not sees(1,0,2.5) or (request and Time.get_ticks_msec()>deadline):
    stop()
    return
   if not request and r.clock>=next_line and not r.audio.busy():
    if lines.size()==3:
     stop()
     return
    var speaker := 1-lines.size()%2
    bus.serial += 1
    request = {"kind":"turn","actor":NAMES[speaker],"id":bus.serial,
     "gravity":r.pip.MODES[gravity],"social":lines.size()+1,"text":lines.back() if lines else "",
     "plan":"discuss skitter","tick":r.clock}
    if not lines:
     request.observed_m = snappedf(travel,0.01)
    deadline = Time.get_ticks_msec()+39000
    bus.send(request)

func receive(reply: Dictionary):
 if not request or reply.get("id")!=request.id:
  return
 if not sees(1,0,2.5) or gravity!=r.game.gravity_index or reply.size()!=2 or not reply.get("speech") is String:
  stop()
  return
 var speaker: String = request.actor
 var listener := "pip" if speaker=="anya" else "anya"
 var line: String = reply.speech.strip_edges()
 if line.is_empty():
  stop()
  return
 request = {}
 lines.append(line)
 var index := NAMES.find(speaker)
 if r.to_local(r.game.head.global_position).distance_to(eye(index))<=10:
  r.audio.speak(line,index)
 bus.remember(speaker,{"said":line,"to":listener})
 bus.remember(listener,{"heard":line,"from":speaker})
 next_line = r.clock+clampf(line.length()/22.0,2.5,8.0)
