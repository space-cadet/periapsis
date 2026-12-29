extends CanvasLayer

const Map = preload("res://station_map.gd")
const Settings = preload("res://api_settings.gd")
const ICE := Color("80e4ed")
const WHITE := Color("e5f4f5")
const AMBER := Color("ffbd79")
const TABS := ["Profile","Map","Residents","Journal","Actions","Settings"]
var game
var state
var page := ""
var buttons := []
var panel := Control.new()
var previous_mouse := Input.MOUSE_MODE_VISIBLE
var health_hud := preload("res://health_hud.gd").new()
var mini := Map.new()
var marker := Label.new()
var log_offset := 0
var message_offset := 0
var return_to := ""
var startup := false
var refresh_at := 0
var section := "Display"
var slider := -1
var drag_key := ""
var bars := {}
var readouts := {}

func _ready():
 game = get_parent()
 state = game.station
 layer = 8
 process_mode = Node.PROCESS_MODE_ALWAYS
 health_hud.game = game
 add_child(health_hud)
 add_child(panel)
 mini.game = game
 mini.position = Vector2(24,153)
 mini.size = Vector2(172,138)
 add_child(mini)
 marker.position = Vector2(24,294)
 marker.add_theme_font_size_override("font_size",16)
 marker.add_theme_constant_override("outline_size",5)
 marker.modulate = AMBER
 add_child(marker)
 marker.text = "Terminal   /   Tab" if not game.touch_mode else "Terminal"
 panel.hide()

func roster() -> Array:
 var r = game.residents
 var rows := []
 if r:
  var garden = game.get_node("WindowGarden").keepers
  var i := 0
  for e in r.directory.entries(r):
   if e.kind=="place":
    continue
   var actor: Node3D = r.actors[i] if i<3 else garden.keepers[i-3].actor
   e["actor"] = actor
   e.pos = r.to_local(actor.global_position)
   e["distance"] = actor.global_position.distance_to(game.pilot.global_position)
   rows.append(e)
   i += 1
 return rows

func destinations() -> Array:
 return roster()+preload("res://station_directory.gd").PLACES

func _process(_dt):
 if return_to!="" and not game.api_settings.visible:
  var destination := return_to
  return_to = ""
  open(destination)
 var now := Time.get_ticks_msec()
 if now<refresh_at:
  return
 refresh_at = now+200
 var in_cockpit: bool = game.has_method("in_shuttle_dock") and game.in_shuttle_dock() and game.shuttle_dock.boarded
 mini.visible = not in_cockpit and game.map_enabled and page=="" and not get_tree().paused and not game.api_settings.visible and not (game.residents and game.residents.chat.visible)
 marker.visible = mini.visible
 marker.text = "Terminal" if game.touch_mode else "Terminal   /   Tab"
 if mini.visible and not state.tracked.is_empty():
  for e in destinations():
   if e.id==state.tracked:
    var delta: Vector3 = game.DOCK*e.pos-game.pilot.global_position
    marker.text = "%s   %.1f m %s"%[e.name,delta.length(),"↑" if delta.y>2 else ("↓" if delta.y< -2 else "")]
    break

func label(text: String,x: int,y: int,w: int,px := 20,color := WHITE) -> Label:
 var l := Label.new()
 panel.add_child(l)
 l.position = Vector2(x,y)
 l.size = Vector2(w,px+11)
 l.clip_text = true
 l.text = text
 l.add_theme_font_size_override("font_size",px)
 l.modulate = color
 return l

func button(title: String,x: int,y: int,w: int,action: Callable,accent := false) -> Button:
 var b := Button.new()
 panel.add_child(b)
 b.text = title
 b.position = Vector2(x,y)
 b.size = Vector2(w,57)
 b.focus_mode = Control.FOCUS_NONE
 b.add_theme_font_size_override("font_size",19)
 var style := StyleBoxFlat.new()
 style.bg_color = AMBER if accent else Color("214452")
 style.set_corner_radius_all(9)
 b.add_theme_stylebox_override("normal",style)
 b.add_theme_color_override("font_color",Color("0a202b") if accent else WHITE)
 b.pressed.connect(action)
 buttons.append(b)
 return b

func open(tab := "Profile"):
 if page=="":
  previous_mouse = Input.mouse_mode
  Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
  if game.touch_mode:
   game.touch_ui.release_all()
  get_tree().paused = true
 health_hud.hide()
 page = tab
 mini.hide()
 marker.hide()
 panel.show()
 panel.position = (get_viewport().get_visible_rect().size-Vector2(1096,646))*.5
 slider = -1
 bars.clear()
 readouts.clear()
 buttons.clear()
 for node in panel.get_children():
  panel.remove_child(node)
  node.queue_free()
 var bg := ColorRect.new()
 panel.add_child(bg)
 bg.color = Color("081b26fb")
 bg.size = Vector2(1096,646)
 label("ASTERION    /    "+("STATION ACCESS" if startup else tab.to_upper()),32,20,700,26,ICE)
 label(state.time_text(),742,24,150,21,WHITE)
 if tab=="Recovery":
  label("Pilot incapacitated",60,168,940,36)
  label("Return to the dock with full health. Station events and injuries persist.",60,243,980)
  button("Recover at dock",60,364,340,respawn,true)
  return
 if tab=="Start":
  home()
  return
 if tab=="Confirm":
  label("Start a new game?",60,168,940,36)
  label("This replaces Continue. Your manual save will still be available.",60,243,980)
  button("Keep current game",60,364,330,open.bind("Start"))
  button("Start new game",414,364,330,start_new,true)
  return
 button("Back" if startup else "Resume",906,15,158,back)
 if startup:
  label("Settings",44,102,540,32)
  settings()
  return
 for i in TABS.size():
  button(TABS[i],32+i*173,94,163,open.bind(TABS[i]),tab==TABS[i])
 match tab:
  "Profile": profile()
  "Map": chart()
  "Residents": directory()
  "Journal": journal()
  "Actions": actions()
  "Settings": settings()
  "Pip","Anya": messages(0 if tab=="Pip" else 1)

func close():
 page = ""
 panel.hide()
 buttons.clear()
 get_tree().paused = false
 if game.has_method("in_shuttle_dock") and game.in_shuttle_dock() and game.shuttle_dock.boarded:
  Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
  health_hud.hide()
  mini.hide()
  marker.hide()
  visible = false
 else:
  Input.mouse_mode = previous_mouse
 refresh_at = 0

func respawn():
 game.vitality.recover(game.pilot)
 if game.ammo[0]==0 and game.ammo[1]==0 and game.reserve[0]==0 and game.reserve[1]==0:
  game.ammo[1] = game.MAG_SIZE[1]
  state.note("Emergency pistol magazine issued")
 state.previous = Vector3.INF
 state.note("Recovered at dock")
 close()
 state.save()

func back():
 if page=="Recovery":
  return
 if startup:
  open("Start")
 else:
  close()

func home():
 label("Welcome aboard",54,135,650,46)
 label("Asterion Research Station",56,208,600,23,ICE)
 label("Continue resumes the last autosave.",56,324,560)
 label("An interrupted attack restarts from before contact.",56,364,600,18)
 label("New game replaces the autosave. Manual saves stay.",56,404,620,18)
 button("Continue",706,142,330,load_slot.bind(true),true).disabled = not FileAccess.file_exists(game.checkpoint.filename(game,true))
 button("New game",706,223,330,open.bind("Confirm") if FileAccess.file_exists(game.checkpoint.filename(game,true)) else start_new)
 button("Load manual save",706,304,330,load_slot.bind(false)).disabled = not FileAccess.file_exists(game.checkpoint.filename(game))
 button("Settings",706,385,330,open.bind("Settings"))
 label("Tap the map during play to open your terminal." if game.touch_mode else "Press Tab during play to open your terminal.",56,550,910,19,ICE)

func start_new():
 startup = false
 if game.get("supplies"):
  game.supplies.restore({})
  game.supplies.spawn_initial_drops()
 close()
 state.live = true
 state.save()

func load_slot(auto_slot: bool):
 if game.checkpoint.restore_game(game,auto_slot):
  startup = false
  close()
  state.live = not OS.get_cmdline_args().has("--script") or game.checkpoint.directory!="user://"
  if not auto_slot:
   state.save()
 else:
  label("Save unavailable. Choose another slot.",60,501,630,18,AMBER)

func profile():
 var s: Dictionary = state.stats
 var rows := [["Distance","%.1f m"%s.distance],["Free flight","%.1f m"%s.flight],["Peak speed","%.2f m/s"%s.peak],["Shots on target","%d / %d"%[s.hits,s.shots]],["Atrium defended","%d / %d"%[s.wins,s.attacks]]]
 for i in rows.size():
  label(rows[i][0],46,194+i*53,265)
  label(rows[i][1],322,194+i*53,185,21,ICE)
 for i in 4:
  label(game.WORLDS[i],570,194+i*53,185)
  label("%.1f s"%s.time[i],828,194+i*53,200,21,ICE)
 label("Health   %d / 100"%ceili(game.vitality.health(game.pilot)),570,406,240)
 button("First aid (%d)"%game.medkits,828,393,200,first_aid).disabled = game.vitality.down(game.pilot) or game.medkits==0 or game.vitality.health(game.pilot)>=game.vitality.MAX_HEALTH
 label("Gear    /    Rifle   %d/%d       Pistol   %d/%d       Medkits   %d/%d       Mag-boots   %s"%[game.ammo[0],game.reserve[0],game.ammo[1],game.reserve[1],game.medkits,game.MEDKIT_MAX,"on" if game.boots else "off"],46,478,990,21,AMBER)
 button("Save game",46,549,244,save_slot).disabled = game.breach!=null
 button("Load manual save",302,549,244,load_slot.bind(false)).disabled = game.breach!=null or not FileAccess.file_exists(game.checkpoint.filename(game))
 label("Autosave every 15 s outside combat",580,565,465,18,ICE)

func first_aid():
 if game.use_medkit():
  open("Profile")

func assist(actor: Node3D):
 game.vitality.recover(actor)
 open("Residents")

func save_slot():
 game.checkpoint.save_game(game)
 close()

func chart():
 var map := Map.new()
 map.game = game
 map.compact = false
 map.position = Vector2(36,171)
 map.size = Vector2(530,452)
 panel.add_child(map)
 label("You   •   gold      Residents   •   green",592,180,474,18,ICE)
 var i := 0
 for e in preload("res://station_directory.gd").PLACES:
  button(e.name,592+(i%2)*230,224+(i/2)*72,218,track.bind(e.id),state.tracked==e.id)
  i += 1
 button("Clear marker",592,550,448,track.bind(""))

func track(id: String):
 state.tracked = id
 close()

func directory():
 var rows := roster()
 label("Atrium   /   %d inhabitants"%rows.size(),42,171,990,20,ICE)
 for i in rows.size():
  var row = rows[i]
  var y := 223+78*i
  label(row.name,42,y,162,23)
  label("%.1f m"%row.distance,210,y,105,19,AMBER)
  var down: bool = game.vitality.down(row.actor)
  label("%d HP"%ceili(game.vitality.health(row.actor)),318,y,86,18,AMBER if down else ICE)
  label("Incapacitated" if down else row.status,408,y,305,18)
  button("Locate",728,y-9,140,track.bind(row.id))
  if down:
   button("Assist" if row.distance<=3 else "Within 3 m",882,y-9,168,assist.bind(row.actor)).disabled = row.distance>3
  elif i<2:
   button("Message",882,y-9,168,read_thread.bind(row.name,0)).disabled = game.breach!=null
 if rows.is_empty():
  button("Bring residents back",42,280,340,restore_population)
 elif game.breach:
  label("Radio unavailable during combat",42,602,700,17,AMBER)

func restore_population():
 game.toggle_residents()
 open("Residents")

func read_thread(title: String, offset: int):
 message_offset = offset
 open(title)

func messages(i: int):
 var thread: Array = state.threads[i]
 label("Radio    /    "+page,40,178,470,22,ICE)
 if thread.is_empty():
  label("No messages yet.",40,247,800)
 button("Newer",730,163,155,read_thread.bind(page,message_offset-3)).disabled = message_offset==0
 button("Older",896,163,155,read_thread.bind(page,message_offset+3)).disabled = message_offset+3>=thread.size()
 for j in mini(thread.size()-message_offset,3):
  var l := label(thread[thread.size()-1-j-message_offset],40,235+j*74,1000,18)
  l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
  l.size.y = 68
 label("Send through the configured chat provider. Cloud charges may apply.",40,476,990,18,AMBER)
 button("Write message",40,546,310,message.bind(i),true)
 button("Request location",368,546,310,location.bind(i))
 button("Residents",696,546,310,open.bind("Residents"))

func location(i: int):
 var row = roster()[i]
 var response := "%s    %.1f m away, %s"%[row.name,row.distance,row.status]
 state.remember(i,response)
 state.tracked = row.id
 read_thread(page,0)

func message(i: int):
 close()
 var r = game.residents
 r.cancel()
 Settings.load_keys()
 r.remote = i
 r.talking = i
 r.options = ["U  End radio"]
 r.offer(r.options)
 r.chat.begin(r)

func journal():
 if log_offset>=state.journal.size():
  log_offset = 0
 for i in mini(8,state.journal.size()-log_offset):
  label(state.journal[log_offset+i],42,183+42*i,1010,20,ICE if i%2==0 else WHITE)
 button("Newer",44,552,200,flip.bind(-8)).disabled = log_offset==0
 button("Older",260,552,200,flip.bind(8)).disabled = log_offset+8>=state.journal.size()

func flip(delta: int):
 log_offset += delta
 open("Journal")

func actions():
 var plaza: bool = game.in_atrium()
 var active: bool = game.breach!=null
 label("Equipment",42,178,660,22,ICE)
 for i in 4:
  button(["Rifle","Pistol","Scanner","Light"][i],42+256*i,223,242,perform.bind([KEY_1,KEY_2,KEY_3,KEY_L][i]),game.slot==i or (i==3 and game.lamp.visible))
 label("Station",42,305,660,22,ICE)
 button("Cargo bay" if plaza else "Atrium",42,348,242,perform.bind(KEY_M))
 if plaza:
  button("Attack" if not active else "End attack",298,348,242,perform.bind(KEY_F8)).disabled = not game.residents
  button("Residents off" if game.residents else "Residents on",554,348,242,perform.bind(KEY_N))
 else:
  button("Restart",298,348,242,perform.bind(KEY_T))
 if OS.is_debug_build():
  button("Stop recording" if game.recorder else "Record",810,348,242,perform.bind(KEY_F3))
 label("Manual checkpoint",42,431,660,22,ICE)
 button("Save",42,475,242,save_slot).disabled = active
 button("Restore",298,475,242,load_slot.bind(false)).disabled = active or not FileAccess.file_exists(game.checkpoint.filename(game))

func perform(code: Key):
 close()
 var event := InputEventKey.new()
 event.keycode = code
 event.pressed = true
 game._unhandled_input(event)

func settings():
 var sections := ["Display","Sound"]
 if game.touch_mode:
  sections.append("Touch controls")
 for i in sections.size():
  var title: String = sections[i]
  button(title,34,188+i*76,248,select_section.bind(title),section==title)
 button("AI & voice",34,188+sections.size()*76,248,provider)
 match section:
  "Display":
   label("Station map",328,193,600,26,ICE)
   label("Tap the minimap to open the full station map." if game.touch_mode else "Click the minimap with the cursor released to open the map.",328,258,713,20)
   button("Hide map" if game.map_enabled else "Show map",328,334,240,toggle_map)
  "Sound":
   label("Sound levels",326,176,396,24,ICE)
   label("Tap a name to mute or restore",717,181,360,17)
   var i := 0
   for key in game.soundscape.levels:
    var x := 326+(i%2)*374
    var y := 230+(i/2)*99
    button(key,x,y,185,mute.bind(key))
    add_bar(key,x+202,y+5,145)
    i += 1
  "Touch controls":
   var ui = game.touch_ui
   label("Look speed",330,211,270)
   add_bar("Look",622,190,398)
   label("Control opacity",330,295,270)
   add_bar("Opacity",622,274,398)
   button("Sprint    /    Tap to toggle" if ui.toggle_sprint else "Sprint    /    Hold",329,369,692,sprint)
   button("Arrange controls",329,460,336,controls,true)
   button("Reset controls",685,460,336,reset_controls)
   label(ui.error_text,330,553,682,18,AMBER)

func select_section(title: String):
 section = title
 open("Settings")

var unmuted := {}

func mute(key: String):
 var level: int = game.soundscape.levels[key]
 if level>0:
  unmuted[key] = level
 game.soundscape.change(key,0 if level>0 else unmuted.get(key,50))
 refresh_bar(key)

func add_bar(key: String,x: int,y: int,w: int):
 var track := ProgressBar.new()
 panel.add_child(track)
 track.position = Vector2(x,y+16)
 track.size = Vector2(w,20)
 track.show_percentage = false
 track.mouse_filter = Control.MOUSE_FILTER_IGNORE
 for part in ["background","fill"]:
  var style := StyleBoxFlat.new()
  style.bg_color = Color("315461") if part=="background" else ICE
  style.set_corner_radius_all(6)
  track.add_theme_stylebox_override(part,style)
 bars[key] = track
 readouts[key] = label("",x,y+37,w,16,AMBER)
 refresh_bar(key)

func refresh_bar(key: String):
 var amount: float
 if key=="Look":
  amount = (game.touch_ui.sensitivity-.5)/1.5*100
 elif key=="Opacity":
  amount = (game.touch_ui.opacity-.35)/.65*100
 else:
  amount = game.soundscape.levels[key]
 bars[key].value = amount
 readouts[key].text = "%.2f×"%game.touch_ui.sensitivity if key=="Look" else ("%d%%"%roundi(game.touch_ui.opacity*100) if key=="Opacity" else ("Off" if amount==0 else "%d%%"%roundi(amount)))

func adjust(x: float, save: bool):
 var bar = bars[drag_key]
 var fraction := clampf((x-bar.global_position.x)/bar.size.x,0,1)
 if drag_key=="Look" or drag_key=="Opacity":
  if drag_key=="Look":
   game.touch_ui.sensitivity = snappedf(.5+fraction*1.5,.05)
  else:
   game.touch_ui.opacity = snappedf(.35+fraction*.65,.05)
  if save:
   game.touch_ui.persist()
   game.touch_ui.queue_redraw()
 elif save:
  game.soundscape.change(drag_key,roundi(fraction*100))
 else:
  bars[drag_key].value = fraction*100
  readouts[drag_key].text = "%d%%"%roundi(fraction*100)
  return
 refresh_bar(drag_key)

func sprint():
 game.touch_ui.toggle_sprint = not game.touch_ui.toggle_sprint
 game.touch_ui.persist()
 open("Settings")

func reset_controls():
 var ui = game.touch_ui
 ui.sensitivity = 1.0
 ui.opacity = .86
 ui.toggle_sprint = false
 ui.layout.clear()
 ui.persist()
 ui.queue_redraw()
 open("Settings")

func toggle_map():
 game.map_enabled = not game.map_enabled
 var cfg := ConfigFile.new()
 cfg.set_value("hud","map",game.map_enabled)
 cfg.save("user://station-display.cfg")
 open("Settings")

func controls():
 return_to = ""
 close()
 game.touch_ui.previous = game.touch_ui.layout.duplicate()
 game.touch_ui.change_mode(game.touch_ui.EDIT)
 game.touch_ui.return_terminal = true

func provider():
 close()
 return_to = "Settings"
 game.api_settings.open()

func _input(event):
 if game.api_settings.visible:
  return
 if page=="":
  if get_tree().paused or game.residents and game.residents.chat.visible:
   return
  var pointer: bool = event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED)
  if pointer and event.pressed and mini.visible and mini.get_global_rect().has_point(event.position):
   get_viewport().set_input_as_handled()
   open("Map")
  return
 if event is InputEventKey and event.pressed and not event.echo:
  if event.keycode in [KEY_ESCAPE,KEY_TAB]:
   if page!="Start":
    back()
  elif event.keycode==KEY_ENTER and page=="Start":
   if not buttons[0].disabled:
    load_slot(true)
   elif buttons[2].disabled:
    start_new()
  get_viewport().set_input_as_handled()
 if slider!=-1 and ((event is InputEventScreenDrag and event.index==slider) or (event is InputEventMouseMotion and slider==-2)):
  get_viewport().set_input_as_handled()
  adjust(event.position.x,false)
  return
 if event is InputEventScreenTouch or event is InputEventMouseButton:
  get_viewport().set_input_as_handled()
  var finger: int = event.index if event is InputEventScreenTouch else -2
  if slider!=-1:
   if not event.pressed and finger==slider:
    adjust(event.position.x,true)
    slider = -1
   return
  if event.pressed and (event is InputEventScreenTouch or event.button_index==MOUSE_BUTTON_LEFT):
   for key in bars:
    if bars[key].get_global_rect().grow(14).has_point(event.position):
     drag_key = key
     slider = finger
     adjust(event.position.x,false)
     return
   for b in buttons:
    if b.is_visible_in_tree() and not b.disabled and b.get_global_rect().has_point(event.position):
     b.pressed.emit()
     return
