extends LineEdit

# The selected provider receives only a submitted question and character facts including Pip’s current gravity mode.
const Settings = preload("res://api_settings.gd")
const Jev = preload("res://jev_agent.gd")
var jev := Jev.new()
var provider := -1
var send_button := Button.new()
var cancel_button := Button.new()
const MODEL := "my-ai:latest"
var endpoint := "http://127.0.0.1:11434/api/chat"
const FACTS := [
 "You are Pip, the station guide. The observation gallery is up the broad stairs on the right from the dock. The visitor can say “lead the way” to start guidance.",
 "You are Anya, a field biologist. A six-legged skitter lives near the planter. It approaches quiet visitors and retreats from movement."
]
const SHOT_AWARENESS_SECONDS := 12.0
var resident
var request: HTTPRequest
var pending_question := ""
var pending_actor := -1
var pending_plan := "idle"
var pending_sample = null
var pending_targets: Array[String] = []
var pip_request := false
var anya_tools_request := false
var sent_gravity := -1
var jev_stage := false
var jev_route_model := ""
var jev_disable_tools := false
var jev_unsupported := false
var retried_reasoning := false
var turn_started_ms := 0
var ambient_req: HTTPRequest
var ambient_stage := ""
var ambient_actor := -1
var ambient_obs := ""
var ambient_count := 0

func actor_name(idx: int) -> String:
 return "pip" if idx==0 else "anya"

func busy() -> bool:
 return is_instance_valid(request)

func fallback(question_text: String):
 var question := question_text.to_lower()
 var reply := ""
 if resident.talking==0:
  if "gallery" in question or "stairs" in question or "view" in question:
   reply = "The gallery is up the broad stairs on the right from the dock. Say “lead the way” and I'll show you."
  elif "anya" in question or "biologist" in question:
   reply = "Anya works at arrivals, left of the dock."
 elif resident.talking==1 and ("skitter" in question or "feed" in question or "creature" in question):
  reply = "Stand still near the planter and let the skitter approach. Press Y to feed it after we finish."
 if reply.is_empty():
  resident.say("I can only help with directions right now." if resident.talking==0 else "Ask me about the skitter.")
 else:
  resident.say(reply)
  resident.caption.text = "Offline · "+reply


func _ready():
 jev.load_memory()
 hide()
 max_length = 220
 placeholder_text = "Ask on this Mac · Enter to send · Esc to cancel"
 size = Vector2(560,50)
 text_submitted.connect(submit)
 for b in [send_button,cancel_button]:
  add_child(b)
  b.size = Vector2(116,56)
  b.focus_mode = Control.FOCUS_NONE
  b.mouse_filter = Control.MOUSE_FILTER_STOP
 send_button.pressed.connect(func(): submit(text))
 cancel_button.pressed.connect(cancel_input)
 send_button.text = "Send"
 cancel_button.text = "Cancel"
 send_button.position = Vector2(570,0)
 cancel_button.position = Vector2(696,0)

func cancel_input():
 if resident.remote>=0:
  resident.cancel()
 else:
  stop()
  resident.caption.text = "Question cancelled."

func _input(event):
 if not visible:
  return
 if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
  get_viewport().set_input_as_handled()
  cancel_input()
 elif event is InputEventScreenTouch and event.pressed:
  for b in [send_button,cancel_button]:
   if b.get_global_rect().has_point(event.position):
    get_viewport().set_input_as_handled()
    b.pressed.emit()
    return

func begin(host):
 cancel_ambient()
 resident = host
 provider = Settings.active
 var service: String = Settings.PROVIDERS[provider] if provider>=0 else "Ollama on this Mac"
 var extra := " + Jev/Gemma hybrid." if provider==0 and Settings.jev_enabled else (" including gravity." if provider==0 and host.talking==0 else ".")
 resident.caption.text = service+" receives your question and character details"+extra+(" Charges may apply." if provider>=0 else "")
 if host.bridge:
  service = "OpenRouter"
  resident.caption.text = "OpenRouter receives text, observations and saved history. Charges may apply."
 if provider<0 and OS.get_name()!="macOS" and not host.bridge:
  service = "offline replies"
  resident.caption.text = "Offline   /   Ask about the gallery or skitter."
 placeholder_text = "Ask via "+service
 position = Vector2(get_viewport_rect().size.x/2-406,180)
 resident.choices.hide()
 show()
 grab_focus()
 resident.game.set_physics_process(false)
 if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
  DisplayServer.virtual_keyboard_show("",get_global_rect(),DisplayServer.KEYBOARD_TYPE_DEFAULT,max_length)

func cancel_ambient():
 ambient_stage = ""
 ambient_actor = -1
 ambient_obs = ""
 if is_instance_valid(ambient_req):
  ambient_req.cancel_request()
  ambient_req.queue_free()
  ambient_req = null

func stop():
 cancel_ambient()
 pip_request = false
 anya_tools_request = false
 jev_stage = false
 jev_route_model = ""
 jev_disable_tools = false
 jev_unsupported = false
 retried_reasoning = false
 pending_question = ""
 pending_sample = null
 pending_actor = -1
 pending_plan = "idle"
 pending_targets = []
 if visible:
  hide()
  clear()
  release_focus()
  resident.choices.show()
  resident.game.set_physics_process(true)
 if is_instance_valid(request):
  request.cancel_request()
  request.queue_free()
  request = null

func current_plan_text() -> String:
 if resident.talking==0:
  if resident.escort_paused and resident.pip.task=="":
   return "escorting to "+resident.pip_target_id+", paused for question"
  if resident.pip.task!="":
   var p: String = resident.pip.task
   if p=="guide_when":
    p += " "+resident.pip.target_id+" "+resident.pip.MODES[resident.pip.target]
   return p
 elif resident.anya_escort_paused:
  return "escorting to "+resident.anya_target_id+", paused for question"
 elif resident.anya_task=="guide_when":
  return "guide_when "+resident.anya_target_id+" "+resident.pip.MODES[resident.anya_wait_gravity]
 elif resident.standalone_studying or (resident.bridge and resident.bridge.studying):
  return "studying skitter"
 return "idle"

func recent_shot_awareness(actor_id: String) -> String:
 if resident==null or actor_id not in ["pip","anya"]:
  return ""
 var idx := 0 if actor_id=="pip" else 1
 if idx>=resident.actors.size():
  return ""
 var disposition = resident.disposition(resident.actors[idx])
 if disposition.get("last_threat_kind")!="shot":
  return ""
 var age: float = float(resident.clock)-float(disposition.get("last_threat_at"))
 if age<0.0 or age>SHOT_AWARENESS_SECONDS:
  return ""
 return "Recent event: you were struck by a shot %.1f seconds ago."%age

func turn_context_text(actor_id: String) -> String:
 var context: Array[String] = []
 var shot_text := recent_shot_awareness(actor_id)
 if not shot_text.is_empty():
  context.append(shot_text)
 var radio_text := radio_context_text()
 if not radio_text.is_empty():
  context.append(radio_text)
 return "\n".join(context)

func radio_context_text() -> String:
 if resident==null or resident.remote<0:
  return ""
 return "This conversation is via radio (remote). You can answer questions, but do not start a physical action from the radio."

func append_turn_context(text: String, actor_id: String) -> String:
 var context := turn_context_text(actor_id)
 return text if context.is_empty() else text+"\n\nStation context (not visitor speech):\n- "+context.replace("\n","\n- ")

func refuse_remote_physical_action(tool_name: String) -> bool:
 if resident==null or resident.remote<0 or tool_name not in ["assign_pip","lead_to","observe"]:
  return false
 stop()
 resident.say("I can answer over the radio, but I can't start that physical action remotely.")
 return true

func submit(question: String):
 var question_text := question.strip_edges()
 stop()
 if question_text.is_empty():
  resident.caption.text = "Question cancelled."
  return
 if resident.remote>=0:
  resident.game.station.remember(resident.remote,"You    "+question_text)
 if resident.bridge:
  resident.bridge.ask(question_text)
  return
 if provider<0 and OS.get_name()!="macOS":
  fallback(question_text)
  return
 if resident.talking not in [0,1]:
  return
 pending_question = question_text
 pending_actor = resident.talking
 pending_plan = current_plan_text()
 pending_sample = null
 pending_targets = resident.directory.neighborhood_ids(resident,actor_name(pending_actor))
 sent_gravity = resident.game.gravity_index
 jev_route_model = ""
 jev_disable_tools = false
 jev_unsupported = false
 retried_reasoning = false
 if provider==0 and (Settings.active!=0 or Settings.keys[0].is_empty()):
  stop()
  fallback(question_text)
  return
 if provider==0 and Settings.jev_enabled:
  send_jev()
  return
 send_llm()

func submit_sample(sample: Dictionary):
 stop()
 provider = Settings.active
 if provider!=0 or Settings.keys[0].is_empty():
  resident.say("Skitter moved %.2f metres in %.1f seconds." % [float(sample.get("displacement_m",0.0)),float(sample.get("seconds",1.0))])
  return
 pending_actor = 1
 pending_plan = "studying skitter"
 pending_sample = sample
 pending_question = ""
 sent_gravity = resident.game.gravity_index
 jev_route_model = Settings.MODELS[0]
 jev_disable_tools = true
 retried_reasoning = false
 send_llm()

func send_jev():
 jev_stage = true
 turn_started_ms = Time.get_ticks_msec()
 request = HTTPRequest.new()
 add_child(request)
 request.timeout = 12
 request.max_redirects = 0
 request.body_size_limit = 32768
 request.request_completed.connect(finish_jev.bind(request))
 var headers := PackedStringArray(["Content-Type: application/json","Authorization: Bearer "+Settings.keys[0]])
 var neighbors: Array = resident.directory.neighborhood(resident,actor_name(pending_actor))
 var payload := jev.build_turn_payload(actor_name(pending_actor),resident.pip.MODES[sent_gravity],pending_plan,pending_question,neighbors,turn_context_text(actor_name(pending_actor)))
 resident.caption.text = "Thinking…   U to leave"
 if request.request(Jev.DECISIONS_URL,headers,HTTPClient.METHOD_POST,JSON.stringify(payload))!=OK:
  request.queue_free()
  request = null
  jev_stage = false
  send_llm()

func finish_jev(result, status, _headers, bytes, source):
 if source!=request:
  return
 source.queue_free()
 request = null
 jev_stage = false
 var elapsed := Time.get_ticks_msec()-turn_started_ms
 var parser := JSON.new()
 if resident.talking!=pending_actor or Settings.active!=0:
  stop()
  return
 if sent_gravity!=resident.game.gravity_index:
  stop()
  resident.say("Gravity changed while I was thinking. Ask me again?")
  return
 if result==HTTPRequest.RESULT_SUCCESS and status==200 and parser.parse(bytes.get_string_from_utf8())==OK:
  var allowed: Array = pending_targets
  var parsed := jev.parse_turn(actor_name(pending_actor),pending_plan,parser.data,Settings.MODELS[0],Settings.fast_model,allowed)
  print("[JEV] actor=%s ms=%d tool=%s args=%s route=%s rem=%.2f" % [actor_name(pending_actor),elapsed,str(parsed.get("tool","")),JSON.stringify(parsed.get("args",{})),str(parsed.get("model","")),float(parsed.get("remember_prob",0.0))])
  if parsed.get("ok",false):
   var who := actor_name(pending_actor)
   if parsed.get("remember",false):
    jev.remember_durable(who,"Visitor said: "+pending_question)
   jev.remember_recent(who,"visitor",pending_question)
   var tool_name: String = parsed.get("tool","")
   var tool_args: Dictionary = parsed.get("args",{})
   if refuse_remote_physical_action(tool_name):
    return
   if tool_name=="assign_pip" and resident.talking==0:
    var call := {"function":{"name":"assign_pip","arguments":JSON.stringify(tool_args)}}
    stop()
    if resident.pip.accept([call],sent_gravity,allowed):
     resident.start_assignment()
    else:
     resident.say("I couldn't work out that task. Can you rephrase it?")
    return
   if tool_name=="observe" and resident.talking==1 and not resident.standalone_studying:
    stop()
    resident.start_standalone_study()
    return
   if tool_name=="lead_to" and resident.talking==1:
    var dest: String = str(tool_args.get("target",""))
    var when_g: String = str(tool_args.get("when_gravity",""))
    var when_idx: int = resident.pip.MODES.find(when_g) if not when_g.is_empty() else -1
    stop()
    resident.assign_anya_guide(dest,when_idx)
    return
   if tool_name=="cancel_guide" and resident.talking==1:
    stop()
    resident.cancel_anya_guide()
    return
   jev_unsupported = bool(parsed.get("unsupported",false))
   if jev_unsupported:
    jev_route_model = Settings.MODELS[0]
    jev_disable_tools = true
   else:
    jev_route_model = str(parsed.get("model",Settings.MODELS[0]))
    var action_prob: float = float(parsed.get("action_prob",0.0))
    jev_disable_tools = (jev_route_model==Settings.fast_model) or (action_prob<0.30)
   send_llm()
   return
 else:
  print("[JEV] fallback HTTP=%d ms=%d" % [status,elapsed])
 send_llm()

func anya_tools(targets: Array[String]) -> Array:
 var list: Array = [{"type":"function","function":{
  "name":"observe",
  "description":"Begin a two-condition skitter motion study here. Wait for observations before interpreting.",
  "parameters":{"type":"object","properties":{},"additionalProperties":false}}}]
 if not targets.is_empty():
  list.append({"type":"function","function":{
   "name":"lead_to",
   "description":"Walk the visitor to a resident, creature, or place in your neighborhood. Include when_gravity only if they asked to wait for a specific gravity.",
   "parameters":{"type":"object","properties":{
    "target":{"type":"string","enum":targets},
    "when_gravity":{"type":"string","enum":["earth","mars","moon","zero"]}},
    "required":["target"],"additionalProperties":false}}})
  list.append({"type":"function","function":{
   "name":"cancel_guide",
   "description":"Cancel your current escort or waiting guide task.",
   "parameters":{"type":"object","properties":{},"additionalProperties":false}}})
 return list

func send_llm():
 pip_request = false
 anya_tools_request = false
 turn_started_ms = Time.get_ticks_msec()
 request = HTTPRequest.new()
 add_child(request)
 request.timeout = 35
 request.max_redirects = 0
 request.body_size_limit = 32768
 request.request_completed.connect(finish.bind(request))
 var target := endpoint
 var headers := PackedStringArray(["Content-Type: application/json"])
 var sys_text: String = FACTS[pending_actor]+" Answer in 1-2 short English sentences. Speak only about these facts. Never claim to perform an action."
 var user_text: String = pending_question
 var payload := {"model":OS.get_environment("ASTERION_MODEL") if OS.has_environment("ASTERION_MODEL") else MODEL,
  "stream":false,"think":false,"options":{"num_predict":64,"num_ctx":2048},
  "messages":[{"role":"system","content":sys_text},{"role":"user","content":user_text}]}
 if provider>=0:
  if Settings.active!=provider or Settings.keys[provider].is_empty():
   stop()
   fallback(pending_question)
   return
  target = Settings.URLS[provider]
  headers.append("Authorization: Bearer "+Settings.keys[provider])
  var chosen_model: String = jev_route_model if (provider==0 and not jev_route_model.is_empty()) else Settings.MODELS[provider]
  var mem_text := ""
  var hood_text := ""
  var live_state := ""
  if provider==0:
   mem_text = jev.memory_summary(actor_name(pending_actor))
   hood_text = resident.directory.describe_neighborhood(resident,actor_name(pending_actor))
   live_state = resident.directory.describe_live_state(resident,actor_name(pending_actor))
  if pending_sample!=null and provider==0:
   sys_text = "You are Anya, a careful field biologist studying skitter motion. Reply ONLY in plain spoken English (1-2 short sentences, no tools or markup). For sample 1 report the distance and ask the visitor to change gravity. For sample 2 compare both measured distances numerically naming both gravity modes, give a tentative interpretation, and state a limitation."
   if not mem_text.is_empty():
    sys_text += "\n\n"+mem_text
   user_text = live_state+"\n\nCurrent gravity: %s. New measurement: %s" % [resident.pip.MODES[sent_gravity],JSON.stringify(pending_sample)]
   payload = {"model":chosen_model,"max_tokens":512,"messages":[{"role":"system","content":sys_text},{"role":"user","content":user_text}]}
  else:
   var use_tools: bool = (provider==0 and not jev_disable_tools and resident.remote<0)
   if provider==0 and pending_actor==0:
    pip_request = use_tools
    sys_text = resident.pip.prompt(sent_gravity,"")+(" Current plan: "+pending_plan+"." if pending_plan!="idle" else "")
   elif provider==0 and pending_actor==1:
    anya_tools_request = use_tools
    sys_text = "You are Anya, a curious, cautious field biologist studying the juvenile skitter near the planter. Answer naturally in 1-2 short sentences of plain English. Use observe to begin a gravity study, lead_to to walk the visitor to someone or somewhere in your neighborhood, or cancel_guide to stop an escort. Report ONLY the live gravity and physical state in CURRENT LIVE STATE. Never pretend or roleplay movements you cannot perform. Only know your own memory and observations below."
    if pending_plan!="idle":
     sys_text += "\nCurrent plan: "+pending_plan+"."
   if not mem_text.is_empty():
    sys_text += "\n\n"+mem_text
   if provider==0:
    var u_parts: Array[String] = [live_state]
    if not hood_text.is_empty():
     u_parts.append(hood_text)
    if jev_unsupported:
     u_parts.append("The visitor asked for a movement or control you cannot perform. Politely decline in 1-2 short sentences, be truthful about your actual current gravity and physical state above, and mention what you can do.")
    u_parts.append("Visitor says: "+pending_question)
    user_text = "\n\n".join(u_parts)
   payload = {"model":chosen_model,"max_completion_tokens" if provider==1 else "max_tokens":1024 if use_tools else 512,
    "messages":[{"role":"system","content":sys_text},{"role":"user","content":user_text}]}
   if use_tools:
    payload.tools = [resident.pip.tool_for(pending_targets)] if pending_actor==0 else anya_tools(pending_targets)
  sys_text = append_turn_context(sys_text,actor_name(pending_actor))
  payload.messages[0].content = sys_text
  if provider==0 and not retried_reasoning:
   payload.reasoning = {"effort":"none"}
 resident.caption.text = "Waiting for a reply…   U to leave"
 if request.request(target,headers,HTTPClient.METHOD_POST,JSON.stringify(payload))!=OK:
  stop()
  fallback(pending_question)

func finish(result, status, _headers, bytes, source):
 if source!=request:
  return
 var elapsed := Time.get_ticks_msec()-turn_started_ms
 if provider==0 and status==400 and not retried_reasoning and Settings.active==0 and Settings.keys[0]!="":
  var saved_actor := pending_actor
  var saved_plan := pending_plan
  var saved_q := pending_question
  var saved_sample = pending_sample
  var saved_grav := sent_gravity
  var saved_model := jev_route_model
  var saved_no_tools := jev_disable_tools
  var saved_unsupported := jev_unsupported
  var saved_targets: Array[String] = pending_targets.duplicate()
  source.queue_free()
  request = null
  pending_actor = saved_actor
  pending_plan = saved_plan
  pending_question = saved_q
  pending_sample = saved_sample
  sent_gravity = saved_grav
  jev_route_model = saved_model
  jev_disable_tools = saved_no_tools
  jev_unsupported = saved_unsupported
  pending_targets = saved_targets
  retried_reasoning = true
  print("[LLM] retry without reasoning HTTP=400 ms=%d" % elapsed)
  send_llm()
  return
 var was_pip := pip_request
 var was_anya_tools := anya_tools_request
 var was_sample: bool = pending_sample!=null
 var was_actor := pending_actor
 var question_text := pending_question
 var saved_allowed: Array = pending_targets.duplicate()
 var used_model: String = jev_route_model if not jev_route_model.is_empty() else (Settings.MODELS[provider] if provider>=0 else MODEL)
 stop()
 if (was_pip or was_sample) and (result!=HTTPRequest.RESULT_SUCCESS or status!=200):
  var reason := "OpenRouter unavailable" if status==0 else "OpenRouter HTTP %d"%status
  if status==401:
   reason = "OpenRouter rejected the key. Check Settings"
  resident.say(reason+". You can still use Gallery." if was_pip else reason+".")
  return
 var parser := JSON.new()
 if result!=HTTPRequest.RESULT_SUCCESS or status!=200 or parser.parse(bytes.get_string_from_utf8())!=OK:
  fallback(question_text)
  return
 var data = parser.data
 if provider>=0 and data is Dictionary and data.get("choices") is Array and not data.choices.is_empty():
  data = data.choices[0]
 if data is Dictionary and data.get("message") is Dictionary:
  if was_pip:
   if resident.talking!=0 or Settings.active!=0:
    return
   if sent_gravity!=resident.game.gravity_index:
    resident.say("Gravity changed while I was thinking. Ask me again?")
    return
   if data.message.get("tool_calls")!=null and data.message.tool_calls!=[]:
    if refuse_remote_physical_action("assign_pip"):
     return
    if resident.pip.accept(data.message.tool_calls,sent_gravity,saved_allowed):
     resident.start_assignment()
    else:
     resident.say("I couldn't work out that task. Can you rephrase it?")
    return
  if was_anya_tools and data.message.get("tool_calls")!=null and data.message.tool_calls!=[]:
   if resident.talking!=1 or Settings.active!=0:
    return
   if sent_gravity!=resident.game.gravity_index:
    resident.say("Gravity changed while I was thinking. Ask me again?")
    return
   var calls = data.message.tool_calls
   if calls is Array and calls.size()==1 and calls[0] is Dictionary and calls[0].get("function") is Dictionary:
    var fn: Dictionary = calls[0]["function"]
    var fname: String = str(fn.get("name",""))
    var fargs = JSON.parse_string(str(fn.get("arguments","{}")))
    if refuse_remote_physical_action(fname):
     return
    if fname=="observe" and fargs is Dictionary and fargs.is_empty() and not resident.standalone_studying:
     resident.start_standalone_study()
     return
    if fname=="lead_to" and fargs is Dictionary and fargs.get("target") is String:
     var dest: String = str(fargs["target"])
     if dest in saved_allowed:
      var wg := -1
      if fargs.has("when_gravity"):
       wg = resident.pip.MODES.find(str(fargs["when_gravity"]))
       if wg<0:
        resident.say("I couldn't work out that gravity condition.")
        return
      resident.assign_anya_guide(dest,wg)
      return
    if fname=="cancel_guide" and fargs is Dictionary and fargs.is_empty():
     resident.cancel_anya_guide()
     return
   resident.say("I can't do that here.")
   return
  var reply = data.message.get("content")
  if reply is String and not reply.strip_edges().is_empty():
   var clean: String = reply.strip_edges().left(240)
   if provider==0 and was_actor in [0,1]:
    jev.remember_recent(actor_name(was_actor),"self",clean)
   print("[LLM] model=%s ms=%d" % [used_model,elapsed])
   resident.say(clean)
   return
 fallback(question_text)

func probe_ambient(actor_idx: int, observation: String):
 if resident==null or resident.bridge!=null or Settings.active!=0 or not Settings.jev_enabled or Settings.keys[0].is_empty():
  return
 if ambient_count>=6 or is_instance_valid(ambient_req) or is_instance_valid(request) or visible:
  return
 ambient_count += 1
 ambient_stage = "jev"
 ambient_actor = actor_idx
 ambient_obs = observation
 ambient_req = HTTPRequest.new()
 add_child(ambient_req)
 ambient_req.timeout = 10
 ambient_req.max_redirects = 0
 ambient_req.body_size_limit = 32768
 ambient_req.request_completed.connect(finish_ambient.bind(ambient_req))
 var headers := PackedStringArray(["Content-Type: application/json","Authorization: Bearer "+Settings.keys[0]])
 var payload := jev.build_ambient_payload(actor_name(actor_idx),observation)
 if ambient_req.request(Jev.DECISIONS_URL,headers,HTTPClient.METHOD_POST,JSON.stringify(payload))!=OK:
  cancel_ambient()

func finish_ambient(result, status, _headers, bytes, source):
 if source!=ambient_req:
  return
 source.queue_free()
 ambient_req = null
 if resident.talking>=0 or resident.guiding or visible or Settings.active!=0 or not Settings.jev_enabled:
  cancel_ambient()
  return
 var parser := JSON.new()
 if result!=HTTPRequest.RESULT_SUCCESS or status!=200 or parser.parse(bytes.get_string_from_utf8())!=OK:
  cancel_ambient()
  return
 if ambient_stage=="jev":
  var parsed := jev.parse_ambient(parser.data)
  if not parsed.get("ok",false) or not parsed.get("should_react",false):
   cancel_ambient()
   return
  ambient_stage = "llm"
  ambient_req = HTTPRequest.new()
  add_child(ambient_req)
  ambient_req.timeout = 15
  ambient_req.max_redirects = 0
  ambient_req.body_size_limit = 32768
  ambient_req.request_completed.connect(finish_ambient.bind(ambient_req))
  var headers := PackedStringArray(["Content-Type: application/json","Authorization: Bearer "+Settings.keys[0]])
  var who := "Pip, a cheerful station guide" if ambient_actor==0 else "Anya, a curious field biologist"
  var payload := {
   "model": Settings.fast_model,
   "max_tokens": 128,
   "reasoning": {"effort": "none"},
   "messages": [
    {"role":"system","content":"You are "+who+". React to one brief ambient station event in ONE short natural spoken sentence under 110 characters. Plain English only."},
    {"role":"user","content":ambient_obs}
   ]
  }
  if ambient_req.request(Settings.URLS[0],headers,HTTPClient.METHOD_POST,JSON.stringify(payload))!=OK:
   cancel_ambient()
  return
 var data = parser.data
 if data is Dictionary and data.get("choices") is Array and not data.choices.is_empty():
  var msg = data.choices[0].get("message",{})
  var text = msg.get("content") if msg is Dictionary else null
  if text is String and not text.strip_edges().is_empty():
   var idx := ambient_actor
   cancel_ambient()
   resident.show_ambient(idx,text.strip_edges().left(140))
   return
 cancel_ambient()
