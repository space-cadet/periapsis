extends CanvasLayer

const PROVIDERS := ["OpenRouter","OpenAI"]
const URLS := ["https://openrouter.ai/api/v1/chat/completions","https://api.openai.com/v1/chat/completions"]
static var MODELS := ["~deepseek/deepseek-flash-latest","gpt-4o-mini"]
static var jev_enabled := true
static var fast_model := "google/gemma-4-26b-a4b-it"
static var keys := ["",""]
static var active := -1
var selected := 0
var key_check: HTTPRequest
var field := LineEdit.new()
var status: Label
var tabs: Array[Button] = []
var buttons: Array[Button] = []
var panel := Panel.new()
var previous_mouse := Input.MOUSE_MODE_VISIBLE
var was_paused := false

func button(title: String,x: int,y: int,width: int,action: Callable) -> Button:
 var b := Button.new()
 panel.add_child(b)
 b.text = title
 b.position = Vector2(x,y)
 b.size = Vector2(width,60)
 b.focus_mode = Control.FOCUS_NONE
 b.add_theme_font_size_override("font_size",18)
 var style := StyleBoxFlat.new()
 style.bg_color = Color("235064") if title!="Remove key" else Color("623743")
 style.set_corner_radius_all(9)
 b.add_theme_stylebox_override("normal",style)
 b.pressed.connect(action)
 buttons.append(b)
 return b

func label_at(y: int, title: String) -> Label:
 var text := Label.new()
 panel.add_child(text)
 text.position = Vector2(24,y)
 text.text = title
 text.add_theme_font_size_override("font_size",19)
 return text

static var loaded := false
static var storage_error := false

static func vault(operation: String, slot: String, value := "") -> String:
 if OS.get_name()=="Android":
  var bridge = JavaClassWrapper.wrap("org.periapsis.asterion.StationVault")
  var runtime = Engine.get_singleton("AndroidRuntime")
  if not bridge or not runtime:
   return "ERROR"
  var result = bridge.access(runtime.getActivity(),operation,slot,value)
  return result if result is String else "ERROR"
 if OS.get_name()=="macOS":
  var helper := ProjectSettings.globalize_path("res://").path_join("../Builds/StationVault").simplify_path()
  if not FileAccess.file_exists(helper):
   return "ERROR"
  var process := OS.execute_with_pipe(helper,[operation,slot],true)
  if process.is_empty():
   return "ERROR"
  var pipe: FileAccess = process.stdio
  if operation=="save":
   pipe.store_line(value)
   pipe.flush()
  var line := pipe.get_line()
  return line
 return "ERROR"

static func load_keys():
 if loaded:
  return
 loaded = true
 storage_error = false
 var cfg := ConfigFile.new()
 if cfg.load("user://ai-provider.cfg")!=OK:
  return
 jev_enabled = cfg.get_value("ai","jev_enabled",true)
 var migrated := false
 for i in 2:
  MODELS[i] = cfg.get_value("models",PROVIDERS[i],MODELS[i])
  if cfg.get_value("ai",PROVIDERS[i],false):
   var value := vault("read",PROVIDERS[i])
   if value=="ERROR" or value.is_empty():
    storage_error = true
   else:
    keys[i] = value
 if not cfg.get_value("ai","default_v2",false) and MODELS[0]=="openai/gpt-4o-mini":
  MODELS[0] = "~deepseek/deepseek-flash-latest"
  migrated = true
 if migrated:
  cfg.set_value("models",PROVIDERS[0],MODELS[0])
  cfg.set_value("ai","default_v2",true)
  cfg.save("user://ai-provider.cfg")
 var chosen: int = cfg.get_value("ai","selected",-1)
 active = chosen if chosen in [0,1] and keys[chosen]!="" else -1

func persist():
 var cfg := ConfigFile.new()
 cfg.set_value("ai","selected",active)
 cfg.set_value("ai","jev_enabled",jev_enabled)
 cfg.set_value("ai","default_v2",true)
 for i in 2:
  cfg.set_value("models",PROVIDERS[i],MODELS[i])
  cfg.set_value("ai",PROVIDERS[i],keys[i]!="")
 if cfg.save("user://ai-provider.cfg")!=OK:
  status.text = "Could not save your provider selection."

func _ready():
 process_mode = Node.PROCESS_MODE_ALWAYS
 layer = 30
 hide()
 var shade := ColorRect.new()
 add_child(shade)
 shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 shade.color = Color(0,0,0,.8)
 add_child(panel)
 panel.size = Vector2(1136,644)
 var skin := StyleBoxFlat.new()
 skin.bg_color = Color("0b202c")
 skin.set_corner_radius_all(16)
 panel.add_theme_stylebox_override("panel",skin)
 label_at(24,"AI & VOICE").add_theme_font_size_override("font_size",24)
 var rule := ColorRect.new()
 panel.add_child(rule)
 rule.color = Color("295363")
 rule.position = Vector2(600,102)
 rule.size = Vector2(2,492)
 label_at(105,"01    CONNECTION").modulate = Color("80e4ed")
 for i in 2:
  tabs.append(button(PROVIDERS[i],24+186*i,149,176,select.bind(i)))
 button("Offline",396,149,176,use_local)
 panel.add_child(field)
 field.position = Vector2(24,231)
 field.size = Vector2(427,58)
 field.secret = true
 field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD
 field.max_length = 512
 field.context_menu_enabled = false
 field.text_submitted.connect(func(_value): apply_key())
 button("Paste",463,230,109,paste_key)
 status = label_at(403,"")
 status.size = Vector2(548,80)
 status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 status.modulate = Color("ffbd79")
 var note := label_at(497,"Cloud providers receive your messages and character details. Charges may apply. Removing a key deletes the saved credential.")
 note.size = Vector2(548,120)
 note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 note.modulate = Color("aecad2")
 button("Save and use",24,313,267,apply_key)
 button("Remove key",304,313,268,remove_key)
 button("Back",939,16,170,close)
 setup_options()

func open():
 if visible:
  return
 if get_parent() != null and get_parent().get("touch_ui") != null:
  get_parent().touch_ui.release_all()
 load_keys()
 was_paused = get_tree().paused
 previous_mouse = Input.mouse_mode
 get_tree().paused = true
 Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
 panel.position = (get_viewport().get_visible_rect().size-panel.size)*.5
 show()
 select(maxi(0,active))

func close():
 cancel_key_check()
 audio.stop()
 chooser.hide()
 if fetch:
  fetch.cancel_request()
  fetch.queue_free()
  fetch = null
 field.release_focus()
 field.clear()
 hide()
 Input.mouse_mode = previous_mouse
 get_tree().paused = was_paused

func refresh():
 update_model()
 for i in 2:
  tabs[i].text = ("> " if selected==i else "")+PROVIDERS[i]+("  •" if keys[i]!="" else "")
 field.placeholder_text = "Enter "+PROVIDERS[selected]+" key" if keys[selected]=="" else "Key set · enter a replacement or leave blank"
 status.text = "Using "+PROVIDERS[active]+(" · Jev + Gemma hybrid" if active==0 and jev_enabled else "") if active>=0 else "Cloud replies off"
 if is_instance_valid(jev_button):
  jev_button.disabled = selected!=0
  jev_button.text = "Jev + Gemma hybrid   /   "+("ON" if jev_enabled else "OFF")
 if storage_error:
  status.text = "Could not read a saved key. Replace it or remove it."

func select(index: int):
 cancel_key_check()
 selected = index
 field.clear()
 refresh()

func paste_key():
 field.text = DisplayServer.clipboard_get().strip_edges()

func apply_key():
 cancel_key_check()
 var value := field.text.strip_edges()
 if value=="":
  value = keys[selected]
 var prefix := "sk-or-" if selected==0 else "sk-"
 if not value.begins_with(prefix) or (selected==1 and value.begins_with("sk-or-")) or value.length()<16 or not valid_token(value):
  status.text = "Check the key for "+PROVIDERS[selected]+"."
  return
 if vault("save",PROVIDERS[selected],value)!="OK":
  status.text = "Secure storage unavailable. Key was not saved."
  return
 storage_error = false
 keys[selected] = value
 active = selected
 field.clear()
 field.release_focus()
 refresh()
 persist()

 if selected==0:
  verify_openrouter()

func cancel_key_check():
 if key_check:
  key_check.cancel_request()
  key_check.queue_free()
  key_check = null

func verify_openrouter():
 status.text = "Saved. Checking OpenRouter key…"
 key_check = HTTPRequest.new()
 add_child(key_check)
 key_check.timeout = 10
 key_check.max_redirects = 0
 key_check.body_size_limit = 65536
 key_check.request_completed.connect(key_checked.bind(key_check))
 if key_check.request("https://openrouter.ai/api/v1/key",["Authorization: Bearer "+keys[0]])!=OK:
  cancel_key_check()
  status.text = "Saved. Could not reach OpenRouter to check the key."

func key_checked(result,code,_headers,_body,source):
 if source!=key_check:
  return
 key_check.queue_free()
 key_check = null
 if result==HTTPRequest.RESULT_SUCCESS and code==200:
  status.text = "OpenRouter accepted the key."
 elif code==401:
  status.text = "OpenRouter rejected the saved key. Replace it."
 else:
  status.text = "Key saved but unverified. OpenRouter HTTP %d."%code

func valid_token(value: String) -> bool:
 for i in value.length():
  var c := value.unicode_at(i)
  if not (c in [45,95,46] or c>=48 and c<=57 or c>=65 and c<=90 or c>=97 and c<=122):
   return false
 return true

func remove_key():
 if vault("remove",PROVIDERS[selected])!="OK":
  status.text = "Could not delete the saved key."
  return
 storage_error = false
 keys[selected] = ""
 if active==selected:
  active = -1
 select(selected)
 persist()

func use_local():
 active = -1
 select(selected)
 persist()

func _input(event):
 if not visible:
  return
 if event is InputEventKey and event.pressed and event.keycode in [KEY_ESCAPE,KEY_F2]:
  get_viewport().set_input_as_handled()
  close()
 elif chooser.visible and event is InputEventScreenDrag:
  row_touch = -1
  results.get_v_scroll_bar().value -= event.relative.y
 elif event is InputEventScreenTouch:
  get_viewport().set_input_as_handled()
  if chooser.visible:
   if not event.pressed:
    if event.index==row_touch and results.get_global_rect().has_point(event.position):
     pick_model(results.get_item_at_position(event.position-results.global_position,true))
    row_touch = -1
   else:
    if search.get_global_rect().has_point(event.position):
     search.grab_focus()
     DisplayServer.virtual_keyboard_show(search.text,search.get_global_rect())
    elif results.get_global_rect().has_point(event.position):
     row_touch = event.index
    else:
     chooser.hide()
   return
  if event.pressed:
   if field.get_global_rect().has_point(event.position):
    field.grab_focus()
    if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
     DisplayServer.virtual_keyboard_show(field.text,field.get_global_rect(),DisplayServer.KEYBOARD_TYPE_PASSWORD,512)
   else:
    field.release_focus()
    for b in buttons:
     if not b.disabled and b.get_global_rect().has_point(event.position):
      b.pressed.emit()
      return

const Catalog = preload("res://model_catalog.gd")
var audio := preload("res://station_audio.gd").new()
var voice_buttons := []
var model_label: Label
var model_price: Label
var models := [[],[]]
var chooser := Panel.new()
var row_touch := -1
var search := LineEdit.new()
var results := ItemList.new()
var fetch: HTTPRequest
var launcher := Button.new()
var jev_button: Button
var clear_mem_button: Button

func setup_options():
 add_child(audio)
 var models_title := label_at(105,"02    MODEL")
 models_title.position.x = 630
 models_title.modulate = Color("80e4ed")
 model_label = label_at(149,"")
 model_label.position.x = 630
 model_label.size.x = 478
 model_label.clip_text = true
 model_price = label_at(183,"")
 model_price.position.x = 630
 model_price.size.x = 478
 model_price.clip_text = true
 model_price.add_theme_font_size_override("font_size",16)
 button("Browse models",630,226,233,browse)
 clear_mem_button = button("Clear memories",875,226,233,clear_memories)
 jev_button = button("",630,301,478,toggle_jev)
 var title := label_at(396,"03    VOICES" if audio.enabled else "03    VOICES    /    System English")
 title.position.x = 630
 title.modulate = Color("80e4ed")
 for i in 2:
  var y := 440+i*77
  voice_buttons.append(button("",630,y,318,change_voice.bind(i)))
  voice_buttons[i].disabled = not audio.enabled
  button("Preview",960,y,148,preview.bind(i))
  voice_label(i)
 panel.add_child(chooser)
 chooser.size = panel.size
 chooser.hide()
 var heading := Label.new()
 heading.text = "Chat models     /     USD per million tokens"
 heading.position = Vector2(22,20)
 chooser.add_child(heading)
 chooser.add_child(search)
 search.position = Vector2(20,62)
 search.size = Vector2(1096,50)
 search.placeholder_text = "Search model name or ID"
 search.text_changed.connect(filter_models)
 chooser.add_child(results)
 results.position = Vector2(20,123)
 results.size = Vector2(1096,428)
 results.item_selected.connect(pick_model)
 var back := Button.new()
 chooser.add_child(back)
 back.position = Vector2(20,568)
 back.size = Vector2(1096,54)
 back.text = "Back to settings"
 back.pressed.connect(chooser.hide)
 if get_parent().get("touch_mode")==false:
  get_parent().add_child(launcher)
  launcher.text = "Settings   F2"
  launcher.set_anchors_preset(Control.PRESET_TOP_RIGHT)
  launcher.position = Vector2(get_viewport().get_visible_rect().size.x-174,16)
  launcher.size = Vector2(150,44)
  launcher.pressed.connect(func():
   if get_parent().get("terminal"):
    get_parent().terminal.open("Settings")
   else:
    open())
  launcher.hide()
 else:
  launcher.free()

func _process(_dt):
 if is_instance_valid(launcher) and launcher.is_inside_tree():
  launcher.visible = not visible and not get_tree().paused and Input.mouse_mode==Input.MOUSE_MODE_VISIBLE
  launcher.position.x = get_viewport().get_visible_rect().size.x-174

func voice_label(i: int):
 voice_buttons[i].text = ("Pip     /     " if i==0 else "Anya     /     ")+audio.VOICES[audio.choices[i]]

func change_voice(i: int):
 audio.change(i)
 voice_label(i)
 preview(i)

func preview(i: int):
 audio.speak("Welcome aboard. Shall I show you the gallery?" if i==0 else "Hello, I'm Anya. Have you met the little skitter?",i)

func update_model():
 model_label.text = MODELS[selected]
 model_price.text = "Browse for current rates in USD per million tokens"
 for row in models[selected]:
  if row.id==MODELS[selected]:
   model_label.text = row.name
   model_price.text = row.rates+"   /   1M tokens"
   break

func browse():
 if fetch:
  return
 status.text = "Loading "+("OpenRouter" if selected==0 else "models.dev")+" prices…"
 fetch = HTTPRequest.new()
 add_child(fetch)
 fetch.timeout = 20
 fetch.body_size_limit = 24000000
 fetch.request_completed.connect(receive.bind(selected))
 if fetch.request(Catalog.URLS[selected])!=OK:
  receive(-1,0,[],PackedByteArray(),selected)

func receive(result,code,_headers,body,provider):
 fetch.queue_free()
 fetch = null
 var parser := JSON.new()
 if result==HTTPRequest.RESULT_SUCCESS and code==200 and parser.parse(body.get_string_from_utf8())==OK:
  models[provider] = Catalog.parse(provider,parser.data)
 if selected!=provider or not visible:
  return
 refresh()
 if models[provider].is_empty():
  status.text = "Model list unavailable. Your selection is unchanged."
  return
 chooser.show()
 search.clear()
 filter_models("")
 search.grab_focus()

func filter_models(query: String):
 results.clear()
 for row in models[selected]:
  if query.is_empty() or (row.name+" "+row.id).findn(query)>=0:
   var idx := results.add_item(row.name+"     "+row.rates)
   results.set_item_metadata(idx,row.id)
   results.set_item_tooltip(idx,row.id)

func toggle_jev():
 jev_enabled = not jev_enabled
 refresh()
 persist()

func clear_memories():
 var game = get_parent()
 var residents = game.get("residents") if is_instance_valid(game) else null
 if is_instance_valid(residents):
  var chat = residents.get("chat")
  var live_jev = chat.get("jev") if is_instance_valid(chat) else null
  if is_instance_valid(live_jev):
   live_jev.clear_memory()
   status.text = "Resident memories cleared."
  else:
   status.text = "Resident chat is still starting. Try again shortly."
 else:
  preload("res://jev_agent.gd").new().clear_memory()
  status.text = "Resident memories cleared."

func pick_model(index: int):
 if index<0:
  return
 MODELS[selected] = results.get_item_metadata(index)
 chooser.hide()
 update_model()
 persist()
