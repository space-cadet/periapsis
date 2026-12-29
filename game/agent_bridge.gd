extends RefCounted

static var endpoint := ""
var socket := WebSocketPeer.new()
var greeted := false
var r
var serial := 0
var pending := {}
var deadline := 0
var escort := false
var studying := false
var samples := 0
var previous := -1
var elapsed := -1.0
var distance := 0.0
var origin := Vector3.ZERO
var condition := -1

func _init(host):
 r = host
 if endpoint=="":
  endpoint = OS.get_environment("ASTERION_BRIDGE")
  OS.unset_environment("ASTERION_BRIDGE")
 socket.connect_to_url(endpoint)

func online() -> bool:
 return socket.get_ready_state()==WebSocketPeer.STATE_OPEN

func send(data: Dictionary):
 if online():
  socket.send_text(JSON.stringify(data))

func remember(actor: String, fact: Dictionary):
 send({"kind":"memory","actor":actor,"tick":r.clock,"fact":fact})

func interrupt():
 if pending:
  send({"kind":"interrupt","actor":pending.actor})
  pending = {}

func leave():
 interrupt()
 if escort or r.pip.task!="":
  remember("pip",{"outcome":"cancelled"})
 if studying:
  remember("anya",{"outcome":"study stopped"})
 studying = false
 escort = false
 r.pip.task = ""
 r.anya_task = ""
 r.anya_wait_gravity = -1

func ask(text: String, sample = null):
 interrupt()
 if not online():
  r.say("Agent host unavailable.")
  r.offer(r.options)
  return
 serial += 1
 var plan: String = r.chat.current_plan_text()
 var actor_id := "pip" if r.talking==0 else "anya"
 pending = {"kind":"turn","actor":actor_id,"id":serial,
  "gravity":r.pip.MODES[r.game.gravity_index],"plan":plan,"text":text.left(500),"tick":r.clock}
 if sample!=null:
  pending.sample = sample
 else:
  pending.neighborhood = r.directory.neighborhood(r,actor_id)
  pending.live_state = r.directory.describe_live_state(r,actor_id)
  var context: String = r.chat.recent_shot_awareness(actor_id)
  if not context.is_empty():
   pending.live_state += "\n- "+context
  if r.remote>=0:
   pending.live_state += "\n- This conversation is via radio (remote); do not start a physical action."
 deadline = Time.get_ticks_msec()+39000
 send(pending)
 r.caption.text = "Thinking…"
 r.offer(["I  Interrupt","U  Leave"])

func receive(reply):
 if not reply is Dictionary or not pending or reply.get("id")!=serial:
  return
 var turn := pending
 pending = {}
 if r.talking not in [0,1] or (r.nearby!=r.talking and r.remote!=r.talking) or turn.actor!=("pip" if r.talking==0 else "anya"):
  return
 r.offer(r.options)
 if turn.gravity!=r.pip.MODES[r.game.gravity_index] or reply.has("error"):
  r.say("Conditions changed or the request failed. Please ask again.")
  return
 if reply.get("speech") is String and reply.size()==2 and reply.speech.length() in range(1,501):
  remember(turn.actor,{"perception":turn,"said":reply.speech})
  r.say(reply.speech)
  return
 if turn.has("sample") or reply.size()!=3:
  r.say("Invalid action.")
  return
 if r.remote>=0 and str(reply.get("tool","")) in ["assign_pip","lead_to","observe"]:
  if r.chat:
   r.chat.refuse_remote_physical_action(str(reply.get("tool","")))
  else:
   r.say("I can answer over the radio, but I can't start that physical action remotely.")
  return
 var args = reply.get("args")
 if r.talking==1 and reply.get("tool")=="observe" and args=={} and not studying:
  studying = true
  samples = 0
  elapsed = -1
  previous = -1
  remember("anya",{"perception":turn,"accepted":"observe"})
  r.conversation = false
  r.say("I'll watch its movement for a second.")
  return
 if r.talking==1 and reply.get("tool")=="lead_to" and args is Dictionary and args.get("target") is String:
  var allowed_a: Array = r.directory.neighborhood_ids(r,"anya")
  var dest_a: String = str(args["target"])
  if dest_a in allowed_a:
   var wg := -1
   if args.has("when_gravity"):
    wg = r.pip.MODES.find(str(args["when_gravity"]))
    if wg<0:
     r.say("I can't do that here.")
     return
   remember("anya",{"perception":turn,"accepted":args})
   r.assign_anya_guide(dest_a,wg)
   return
 if r.talking==1 and reply.get("tool")=="cancel_guide" and args=={}:
  remember("anya",{"perception":turn,"accepted":"cancel_guide"})
  r.cancel_anya_guide()
  return
 if r.talking==0 and reply.get("tool")=="assign_pip":
  if args=={"task":"cancel"}:
   remember("pip",{"perception":turn,"accepted":"cancel"})
   r.pip.task = ""
   if escort:
    r.act("U  Dismiss")
   else:
    r.say("Cancelled.")
   return
  var call := {"function":{"name":"assign_pip","arguments":JSON.stringify(args)}}
  if r.pip.accept([call],r.game.gravity_index,r.directory.neighborhood_ids(r,"pip")):
   remember("pip",{"perception":turn,"accepted":args})
   r.start_assignment()
   return
 r.say("I can't do that here.")

func update(dt: float):
 socket.poll()
 if not online():
  greeted = false
 elif not greeted:
  greeted = true
  send({"kind":"hello"})
 if pending and pending.gravity!=r.pip.MODES[r.game.gravity_index]:
  interrupt()
  r.offer(r.options)
  r.say("Gravity changed. Please ask again.")
 if pending and (not online() or Time.get_ticks_msec()>deadline):
  interrupt()
  r.offer(r.options)
  r.say("Agent connection timed out.")
 while socket.get_available_packet_count()>0:
  var reply = JSON.parse_string(socket.get_packet().get_string_from_utf8())
  if r.field and r.field.request and reply is Dictionary and reply.get("id")==r.field.request.id:
   r.field.receive(reply)
  elif r.encounter and r.encounter.phase!="" and reply is Dictionary:
   r.encounter.receive(reply)
  else:
   receive(reply)
 if not studying or r.talking!=1 or pending or r.chat.visible or r.conversation:
  elapsed = -1
  return
 var mode: int = r.game.gravity_index
 if mode==previous:
  elapsed = -1
  return
 var at: Vector3 = r.actors[2].global_position
 var eye: Vector3 = r.actors[1].global_position+Vector3.UP*1.6
 var ray := PhysicsRayQueryParameters3D.create(eye,at,1)
 if eye.distance_to(at)>10 or not r.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
  elapsed = -1
  return
 if condition!=mode or elapsed<0:
  condition = mode
  origin = at
  elapsed = 0
  return
 elapsed += dt
 if elapsed>=1:
  samples += 1
  previous = mode
  studying = samples<2
  distance = origin.distance_to(at)
  var sample := {"seconds":elapsed,"displacement_m":distance,"sample_number":samples}
  remember("anya",{"measured":sample,"gravity":r.pip.MODES[mode]})
  ask("",sample)
  elapsed = -1
