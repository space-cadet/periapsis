extends LineEdit

# The selected provider receives only a submitted question and character facts including Pip’s current gravity mode.
const Settings = preload("res://api_settings.gd")
var provider := -1
var send_button := Button.new()
var cancel_button := Button.new()
const MODEL := "my-ai:latest"
var endpoint := "http://127.0.0.1:11434/api/chat"
const FACTS := [
 "You are Pip, the station guide. The observation gallery is up the broad stairs on the right from the dock. The visitor can say “lead the way” to start guidance.",
 "You are Anya, a field biologist. A six-legged skitter lives near the planter. It approaches quiet visitors and retreats from movement."
]
var resident
var request: HTTPRequest
var pending_question := ""
var pip_request := false
var sent_gravity := -1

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
 hide()
 max_length = 220
 placeholder_text = "Ask on this Mac · Enter to send · Esc to cancel"
 size = Vector2(560,50)
 text_submitted.connect(submit)
 for b in [send_button,cancel_button]:
  add_child(b)
  b.size = Vector2(116,56)
  b.focus_mode = Control.FOCUS_NONE
  b.mouse_filter = Control.MOUSE_FILTER_IGNORE
 send_button.text = "Send"
 cancel_button.text = "Cancel"
 send_button.position = Vector2(570,0)
 cancel_button.position = Vector2(696,0)

func begin(host):
 resident = host
 provider = Settings.active
 var service: String = Settings.PROVIDERS[provider] if provider>=0 else "Ollama on this Mac"
 resident.caption.text = service+" receives your question and character details"+(" including gravity." if provider==0 and host.talking==0 else ".")+(" Charges may apply." if provider>=0 else "")
 if host.bridge:
  service = "OpenRouter"
  resident.caption.text = "OpenRouter receives text, observations and saved history. Charges may apply."
 placeholder_text = "Ask via "+service
 position = Vector2(get_viewport_rect().size.x/2-406,180)
 resident.choices.hide()
 show()
 grab_focus()
 resident.game.set_physics_process(false)
 if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
  DisplayServer.virtual_keyboard_show("",get_global_rect(),DisplayServer.KEYBOARD_TYPE_DEFAULT,max_length)

func _input(event):
 if visible and event is InputEventScreenTouch:
  get_viewport().set_input_as_handled()
  if event.pressed:
   if send_button.get_global_rect().has_point(event.position):
    submit(text)
   elif cancel_button.get_global_rect().has_point(event.position):
    stop()
    resident.caption.text = "Question cancelled."
  return
 if visible and event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
  get_viewport().set_input_as_handled()
  stop()
  resident.caption.text = "Question cancelled."

func stop():
 pip_request = false
 pending_question = ""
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

func submit(question: String):
 var question_text := question.strip_edges()
 stop()
 if question_text.is_empty():
  resident.caption.text = "Question cancelled."
  return
 if resident.bridge:
  resident.bridge.ask(question_text)
  return
 if provider<0 and OS.get_name()!="macOS":
  fallback(question_text)
  return
 pending_question = question_text
 request = HTTPRequest.new()
 add_child(request)
 request.timeout = 35
 request.max_redirects = 0
 request.body_size_limit = 32768
 request.request_completed.connect(finish.bind(request))
 var payload := {"model":OS.get_environment("ASTERION_MODEL") if OS.has_environment("ASTERION_MODEL") else MODEL,
  "stream":false,"think":false,"options":{"num_predict":64,"num_ctx":2048},
  "messages":[{"role":"system","content":FACTS[resident.talking]+" Answer in one short English sentence. Speak only about these facts. Never claim to perform an action."},
   {"role":"user","content":question_text}]}
 var target := endpoint
 var headers := PackedStringArray(["Content-Type: application/json"])
 if provider>=0:
  if Settings.active!=provider or Settings.keys[provider].is_empty():
   stop()
   fallback(question_text)
   return
  target = Settings.URLS[provider]
  headers.append("Authorization: Bearer "+Settings.keys[provider])
  payload = {"model":Settings.MODELS[provider],"max_completion_tokens" if provider==1 else "max_tokens":192,"messages":payload.messages}
  if provider==0 and resident.talking==0:
   pip_request = true
   sent_gravity = resident.game.gravity_index
   payload.messages[0].content = resident.pip.prompt(sent_gravity)
   payload.tools = [resident.pip.TOOL]
   payload.max_tokens = 512
 resident.caption.text = "Waiting for a reply…   U to leave"
 if request.request(target,headers,HTTPClient.METHOD_POST,JSON.stringify(payload))!=OK:
  stop()
  fallback(question_text)

func finish(result, status, _headers, bytes, source):
 if source!=request:
  return
 var was_pip := pip_request
 var question_text := pending_question
 stop()
 if was_pip and (result!=HTTPRequest.RESULT_SUCCESS or status!=200):
  var reason := "OpenRouter unavailable" if status==0 else "OpenRouter HTTP %d"%status
  if status==401:
   reason = "OpenRouter rejected the key. Check Settings"
  resident.say(reason+". You can still use Gallery.")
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
    if resident.pip.accept(data.message.tool_calls,sent_gravity):
     resident.start_assignment()
    else:
     resident.say("I couldn't work out that task. Can you rephrase it?")
    return
  var reply = data.message.get("content")
  if reply is String and not reply.strip_edges().is_empty():
   resident.say(reply.strip_edges().left(180))
   return
 fallback(question_text)
