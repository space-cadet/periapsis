extends "res://resident_encounter.gd"

# Anya looks for repeatable changes. Pip chooses the stimulus and predicts its effect.
var enabled := true
var ready_at := 7.0
var attempts := 0
var approach := 0.0
var completed := 0
var trial := ""
var prediction := ""
var readings := {}
var mark := Vector3.ZERO
var anchor := Vector3.ZERO
var since := 0.0
var stage := ""
var result := ""
var follow_up := ""
var agreed_speed := ""
var repeat := false
var first_motion := ""
var paused := false
var return_after_visit := false
var interrupted := false

func opportunity() -> bool:
 return enabled and attempts<3 and completed<2 and r.clock>=ready_at and (completed==0 or follow_up=="reverse") and bus.online() and r.talking<0 and not r.guiding and not r.returning and not r.anya_guiding and not r.anya_returning and not r.incapacitated(r.actors[0]) and not r.incapacitated(r.actors[1]) and not r.incapacitated(r.actors[2]) and not bus.pending and r.fed<=0

func consider():
 if not opportunity() or not sees(1,2,10):
  return
 repeat = completed>0
 phase = "notice"
 gravity = r.game.gravity_index
 start = r.clock
 origin = eye(2)
 lines.clear()
 readings = {}
 stage = ""
 trial = ""
 result = ""
 interrupted = false
 r.walk_cycle(0)

func stop():
 if phase=="":
  return
 if phase!="notice" and phase!="finish" and stage!="finish":
  interrupted = true
  bus.remember("anya",{"outcome":"study interrupted","completed_windows":readings.duplicate(true)})
 if phase!="notice":
  phase = "talk" # return Pip along the plaza
 ready_at = r.clock+12
 paused = false
 super.stop()

func suspend():
 if phase=="":
  return
 # Never carry a measurement across an interruption.
 if phase in ["notice","meet","sample"]:
  stop()
  # Leave Pip available to the visitor before he goes home.
  return_after_visit = r.returning
  r.returning = false
  return
 if request:
  bus.send({"kind":"interrupt","actor":request.actor})
  request = {}
 paused = true
 r.audio.stop()

func ask_colleague(actor: String, purpose: String, evidence: Dictionary):
 bus.serial += 1
 request = {"kind":"turn","actor":actor,"id":bus.serial,"field":purpose,
  "gravity":r.pip.MODES[gravity],"tick":r.clock,"text":lines.back() if lines else "",
  "plan":"investigate skitter","evidence":evidence}
 deadline = Time.get_ticks_msec()+39000
 bus.send(request)

func update(dt: float,visitor: Vector3):
 if paused:
  if r.talking>=0:
   return
  paused = false
 if not bus.online() or gravity!=r.game.gravity_index or r.clock-start>140 or (request and Time.get_ticks_msec()>deadline):
  stop()
  return
 if phase=="meet":
  super.update(dt,visitor)
  if phase=="talk":
   stage = "invite"
  return
 if phase=="notice":
  r.face(r.actors[1],eye(2))
  r.skitter(dt,visitor)
  if not sees(1,2,10) or r.clock-start>9:
   stop()
   return
  travel = origin.distance_to(eye(2))
  if travel>1.4 and eye(2).distance_to(eye(1))<origin.distance_to(eye(1))-1:
   approach = origin.distance_to(eye(1))-eye(2).distance_to(eye(1))
   attempts += 1
   bus.remember("anya",{"observed":"skitter moved closer while I stood still","displacement_m":travel})
   phase = "meet"
  return
 if not sees(1,0,2.5):
  stop()
  return
 if phase=="sample":
  measure(dt,visitor)
  return
 r.skitter(dt,visitor)
 if request or r.clock<next_line or r.audio.busy():
  return
 match stage:
  "invite":
   ask_colleague("anya",stage,{"approach_m":snappedf(approach,.01),"order":"moving then still" if repeat else "still then moving"})
  "predict":
   ask_colleague("pip",stage,{"agreed_speed":agreed_speed,"order":"moving then still" if repeat else "still then moving"})
  "begin":
   anchor = r.actors[0].position
   first_motion = "moving" if repeat else "still"
   begin_window(first_motion)
  "review":
   ask_colleague("anya",stage,{"windows":readings,"motion":trial,"first_window":first_motion})
  "reply":
   ask_colleague("pip","reply" if repeat else "plan",{})
  "finish":
   phase = "finish"
   stop()

func begin_window(name: String):
 stage = name
 phase = "sample"
 since = r.clock
 mark = eye(2)

func measure(dt: float,visitor: Vector3):
 if not sees(1,2,10):
  stop()
  return
 var elapsed: float = r.clock-since
 var bot = r.actors[0]
 if stage=="moving":
  # Two seconds out and back, returning to the same observation line.
  var amplitude := .65 if trial=="brisk" else .19
  var next := anchor+Vector3.FORWARD*amplitude*sin(PI*minf(elapsed,2))
  if next.distance_to(visitor)<.85:
   stop()
   return
  bot.position = next
 r.face(r.actors[1],eye(2))
 r.skitter(dt,visitor)
 if elapsed<2:
  return
 var end := eye(2)
 var observer := eye(1)
 var sample := {"start_m":snappedf(mark.distance_to(observer),.01),"end_m":snappedf(end.distance_to(observer),.01),
  "displacement_m":snappedf(mark.distance_to(end),.01),"seconds":snappedf(elapsed,.01)}
 sample.range_change_m = snappedf(sample.end_m-sample.start_m,.01)
 readings[stage] = sample
 bus.remember("anya",{"measured":sample,"pip_motion":"still" if stage=="still" else trial})
 if readings.size()==1:
  begin_window("still" if stage=="moving" else "moving")
 else:
  phase = "talk"
  stage = "review"

func report_window(name: String) -> String:
 var change: float = readings[name].range_change_m
 var cue := "you held still" if name=="still" else "you moved"
 if absf(change)<.01:
  return "no change while "+cue
 return "%.2f m %s while %s" % [absf(change),"closer" if change<0 else "farther",cue]

func receive(reply: Dictionary):
 if not request or reply.get("id")!=request.id:
  return
 if not sees(1,0,2.5) or gravity!=r.game.gravity_index:
  stop()
  return
 var speaker: String = request.actor
 var line = reply.get("speech")
 if stage=="reply" and not repeat:
  var choice = reply.get("args")
  if reply.get("tool")!="follow_up" or not choice is Dictionary or (choice.size()!=1+int(choice.has("speech"))) or choice.get("next") not in ["reverse","rest"]:
   stop()
   return
  line = choice.get("speech","Let’s try it in reverse." if choice.next=="reverse" else "Let’s give it a rest.")
  follow_up = choice.next
  agreed_speed = trial
  bus.remember("pip",{"follow_up":follow_up,"speed":trial})
 if stage=="predict":
  var args = reply.get("args")
  if reply.get("tool")!="probe" or not args is Dictionary or (args.size()!=2+int(args.has("speech"))) or args.get("motion") not in ["slow","brisk"] or args.get("expect") not in ["closer","farther","unchanged"]:
   stop()
   return
  line = args.get("speech","I’ll try a %s sweep. My prediction for the distance from you is %s." % [args.motion,args.expect])
  trial = args.motion
  if repeat and trial!=agreed_speed:
   stop()
   return
  prediction = args.expect
  bus.remember("pip",{"prediction":prediction,"chosen_motion":trial})
 if not line is String or line.strip_edges().is_empty() or line.length()>500:
  stop()
  return
 if stage=="review":
  var second := "still" if first_motion=="moving" else "moving"
  var report := report_window(first_motion)+", then "+report_window(second)+"."
  # The spoken figures come directly from the range readings.
  var rx := RegEx.new()
  rx.compile("(?i)\\d+\\.\\d+|\\b\\d+\\s*(?:m|cm|metres?|meters?)\\b")
  var thought: String = line.strip_edges()
  line = report.substr(0,1).to_upper()+report.substr(1)+(" "+thought if not thought.is_empty() and not rx.search(thought) else "")
 var listener := "anya" if speaker=="pip" else "pip"
 request = {}
 lines.append(line)
 var index := NAMES.find(speaker)
 if r.to_local(r.game.head.global_position).distance_to(eye(index))<=10:
  r.audio.speak(line,index)
 bus.remember(speaker,{"said":line,"to":listener})
 bus.remember(listener,{"heard":line,"from":speaker})
 next_line = r.clock+clampf(line.length()/24.0,2.5,7.0)
 match stage:
  "invite": stage = "predict"
  "predict": stage = "begin"
  "review":
   result = line
   bus.remember("anya",{"interpretation":line,"evidence":readings,"condition":trial})
   stage = "reply"
  "reply":
   completed += 1
   stage = "finish"
