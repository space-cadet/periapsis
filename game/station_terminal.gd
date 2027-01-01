extends CanvasLayer

const Map = preload("res://station_map.gd")
const Settings = preload("res://api_settings.gd")
const WeaponCatalog = preload("res://weapon_catalog.gd")
const ShipCatalog = preload("res://ship_catalog.gd")
const ICE := Color("80e4ed")
const WHITE := Color("e5f4f5")
const AMBER := Color("ffbd79")
const TABS := ["Profile","Map","Residents","Journal","Armory","Actions","Settings"]
var game
var state
var page := ""
var armory_mode := "weapons"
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
var section := "Graphics"
var shuttle_subtab := "handling"
var slider := -1
var drag_key := ""
var bars := {}
var readouts := {}

func _ready():
 game = get_parent()
 state = game.station
 layer = 24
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

func card(x: int,y: int,w: int,h: int,title := "",border := Color("244c5c")):
 var box := Panel.new()
 box.position = Vector2(x,y)
 box.size = Vector2(w,h)
 box.mouse_filter = Control.MOUSE_FILTER_IGNORE
 var style := StyleBoxFlat.new()
 style.bg_color = Color("0c2330")
 style.border_color = border
 style.set_border_width_all(1)
 style.set_corner_radius_all(10)
 box.add_theme_stylebox_override("panel",style)
 panel.add_child(box)
 if title!="":
  label(title,x+16,y+10,w-32,14,ICE)

func button(title: String,x: int,y: int,w: int,action: Callable,accent := false,h := 57) -> Button:
 var b := Button.new()
 panel.add_child(b)
 b.text = title
 b.position = Vector2(x,y)
 b.size = Vector2(w,h)
 b.focus_mode = Control.FOCUS_NONE
 b.add_theme_font_size_override("font_size",18 if h<56 else 19)
 var style := StyleBoxFlat.new()
 style.bg_color = AMBER if accent else Color("214452")
 style.border_color = Color("ffd59e") if accent else Color("3b6f80")
 style.set_border_width_all(1)
 style.set_corner_radius_all(9)
 b.add_theme_stylebox_override("normal",style)
 var hover := style.duplicate() as StyleBoxFlat
 hover.bg_color = Color("ffc98d") if accent else Color("2b5668")
 b.add_theme_stylebox_override("hover",hover)
 var pressed := style.duplicate() as StyleBoxFlat
 pressed.bg_color = Color("e09e54") if accent else Color("336b7f")
 b.add_theme_stylebox_override("pressed",pressed)
 var disabled := style.duplicate() as StyleBoxFlat
 disabled.bg_color = Color("132630")
 disabled.border_color = Color("243b45")
 b.add_theme_stylebox_override("disabled",disabled)
 b.add_theme_color_override("font_color",Color("0a202b") if accent else WHITE)
 b.add_theme_color_override("font_hover_color",Color("0a202b") if accent else WHITE)
 b.add_theme_color_override("font_pressed_color",Color("0a202b") if accent else WHITE)
 b.add_theme_color_override("font_disabled_color",Color("65808b"))
 b.pressed.connect(action)
 buttons.append(b)
 return b

func open(tab := "Profile"):
 visible = true
 var in_cockpit: bool = game.has_method("in_shuttle_dock") and game.in_shuttle_dock() and game.shuttle_dock.boarded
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
 var bg := Panel.new()
 panel.add_child(bg)
 bg.size = Vector2(1096,646)
 bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
 var bg_style := StyleBoxFlat.new()
 bg_style.bg_color = Color("081b26fc")
 bg_style.border_color = Color("3c7385")
 bg_style.set_border_width_all(2)
 bg_style.set_corner_radius_all(14)
 bg.add_theme_stylebox_override("panel",bg_style)
 var hdr_tint := Panel.new()
 panel.add_child(hdr_tint)
 hdr_tint.size = Vector2(1096,78)
 hdr_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
 var hdr_style := StyleBoxFlat.new()
 hdr_style.bg_color = Color("0c2432")
 hdr_style.corner_radius_top_left = 14
 hdr_style.corner_radius_top_right = 14
 hdr_tint.add_theme_stylebox_override("panel",hdr_style)
 var hdr_line := ColorRect.new()
 panel.add_child(hdr_line)
 hdr_line.position = Vector2(2,78)
 hdr_line.size = Vector2(1092,1)
 hdr_line.color = Color("295363")
 hdr_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
 label("ASTERION    /    "+("STATION ACCESS" if startup else tab.to_upper()),32,22,700,26,ICE)
 label(state.time_text(),742,26,150,20,WHITE)
 if tab=="Recovery":
  card(32,126,1032,330,"STATUS",Color("b9772c"))
  label("Pilot incapacitated",60,178,940,36)
  label("Return to the dock with full health. Station events and injuries persist.",60,248,980)
  button("Recover at dock",60,350,340,respawn,true)
  return
 if tab=="Start":
  home()
  return
 if tab=="Confirm":
  card(32,126,1032,330,"CONFIRMATION",Color("b9772c"))
  label("Start a new game?",60,178,940,36)
  label("This replaces Continue. Your manual save will still be available.",60,248,980)
  button("Keep current game",60,350,330,open.bind("Start"))
  button("Start new game",414,350,330,start_new,true)
  return
 button("Back" if startup else "Resume",906,15,158,back,false,52)
 if startup:
  label("Settings",44,104,540,30,ICE)
  settings()
  return
 if in_cockpit and tab=="Settings":
  label("Unified Settings   ·   Shuttle Cockpit",44,104,680,26,ICE)
  settings()
  return
 for i in TABS.size():
  button(TABS[i],32+i*148,94,140,open.bind(TABS[i]),tab==TABS[i])
 match tab:
  "Profile": profile()
  "Map": chart()
  "Residents": directory()
  "Journal": journal()
  "Armory": armory()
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
 card(32,108,620,502,"ASTERION")
 label("Welcome aboard",58,158,560,46)
 label("Asterion Research Station",60,224,560,23,ICE)
 label("Continue resumes the last autosave.",60,318,560,19)
 label("An interrupted attack restarts from before contact.",60,358,560,18,Color("b7d2da"))
 label("New game replaces the autosave. Manual saves stay.",60,398,560,18,Color("b7d2da"))
 label("Tap the map during play to open your terminal." if game.touch_mode else "Press Tab during play to open your terminal.",60,540,560,18,ICE)
 card(674,108,390,502,"LAUNCH")
 button("Continue",704,164,330,load_slot.bind(true),true).disabled = not FileAccess.file_exists(game.checkpoint.filename(game,true))
 button("New game",704,244,330,open.bind("Confirm") if FileAccess.file_exists(game.checkpoint.filename(game,true)) else start_new)
 button("Load manual save",704,324,330,load_slot.bind(false)).disabled = not FileAccess.file_exists(game.checkpoint.filename(game))
 button("Settings",704,404,330,open.bind("Settings"))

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
  label("Save unavailable. Choose another slot.",60,501,560,18,AMBER)

func profile():
 var s: Dictionary = state.stats
 var hp_val: float = game.vitality.health(game.pilot)
 card(32,166,506,274,"PILOT VITALS & LOADOUT")
 label("Health   %d / 100"%ceili(hp_val),52,208,240,22)
 var hp_bar := ProgressBar.new()
 hp_bar.position = Vector2(52,244)
 hp_bar.size = Vector2(236,18)
 hp_bar.show_percentage = false
 hp_bar.value = clampf(hp_val,0.0,100.0)
 hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
 for part in ["background","fill"]:
  var st := StyleBoxFlat.new()
  st.bg_color = Color("24414d") if part=="background" else (Color("5ef2a8") if hp_val>40.0 else AMBER)
  st.set_corner_radius_all(6)
  hp_bar.add_theme_stylebox_override(part,st)
 panel.add_child(hp_bar)
 button("First aid (%d)"%game.medkits,312,212,204,first_aid,false,52).disabled = game.vitality.down(game.pilot) or game.medkits==0 or hp_val>=game.vitality.MAX_HEALTH
 label("Rifle   %d / %d"%[game.ammo[0],game.reserve[0]],52,298,210,19,AMBER)
 label("Pistol   %d / %d"%[game.ammo[1],game.reserve[1]],284,298,220,19,AMBER)
 label("Medkits   %d / %d"%[game.medkits,game.MEDKIT_MAX],52,346,210,19,ICE)
 label("Mag-boots   %s"%("ON" if game.boots else "OFF"),284,346,220,19,ICE)
 card(556,166,508,274,"SESSION TELEMETRY")
 var rows := [["Distance","%.1f m"%s.distance],["Free flight","%.1f m"%s.flight],["Peak speed","%.2f m/s"%s.peak],["Hits / shots","%d / %d"%[s.hits,s.shots]],["Defended","%d / %d"%[s.wins,s.attacks]]]
 for i in rows.size():
  label(rows[i][0],576,204+i*42,140,17,Color("b7d2da"))
  label(rows[i][1],714,204+i*42,120,17,ICE)
 for i in 4:
  label(game.WORLDS[i],852,204+i*42,100,17,Color("b7d2da"))
  label("%.1f s"%s.time[i],956,204+i*42,92,17,ICE)
 card(32,456,1032,152,"CHECKPOINTS")
 button("Save game",52,510,244,save_slot,false,54).disabled = game.breach!=null
 button("Load manual save",312,510,244,load_slot.bind(false),false,54).disabled = game.breach!=null or not FileAccess.file_exists(game.checkpoint.filename(game))
 label("Autosaves every 15 s outside combat. Combat locks manual save/load.",586,526,456,17,ICE)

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
 card(32,166,544,458)
 var map := Map.new()
 map.game = game
 map.compact = false
 map.position = Vector2(39,173)
 map.size = Vector2(530,444)
 panel.add_child(map)
 card(588,166,476,458,"WAYPOINTS")
 label("You • gold     Residents • green",604,198,444,17,Color("b7d2da"))
 var i := 0
 for e in preload("res://station_directory.gd").PLACES:
  button(e.name,604+(i%2)*224,238+(i/2)*68,214,track.bind(e.id),state.tracked==e.id,54)
  i += 1
 button("Clear marker",604,548,438,track.bind(""),false,54)

func track(id: String):
 state.tracked = id
 close()

func directory():
 var rows := roster()
 card(32,166,1032,454,"ATRIUM  /  %d INHABITANTS"%rows.size())
 for i in rows.size():
  var row = rows[i]
  var y := 214+76*i
  label(row.name,50,y,156,22)
  label("%.1f m"%row.distance,210,y,100,19,AMBER)
  var down: bool = game.vitality.down(row.actor)
  label("%d HP"%ceili(game.vitality.health(row.actor)),314,y,86,18,AMBER if down else ICE)
  label("Incapacitated" if down else row.status,404,y,300,18)
  button("Locate",718,y-9,140,track.bind(row.id),false,52)
  if down:
   button("Assist" if row.distance<=3 else "Within 3 m",872,y-9,172,assist.bind(row.actor),false,52).disabled = row.distance>3
  elif i<2:
   button("Message",872,y-9,172,read_thread.bind(row.name,0),false,52).disabled = game.breach!=null
 if rows.is_empty():
  button("Bring residents back",50,248,340,restore_population)
 elif game.breach:
  label("Radio unavailable during combat",50,582,700,17,AMBER)

func restore_population():
 game.toggle_residents()
 open("Residents")

func read_thread(title: String, offset: int):
 message_offset = offset
 open(title)

func messages(i: int):
 var thread: Array = state.threads[i]
 card(32,166,1032,454,"RADIO  /  "+page.to_upper())
 if thread.is_empty():
  label("No messages yet.",50,247,800)
 button("Newer",726,180,154,read_thread.bind(page,message_offset-3),false,48).disabled = message_offset==0
 button("Older",890,180,154,read_thread.bind(page,message_offset+3),false,48).disabled = message_offset+3>=thread.size()
 for j in mini(thread.size()-message_offset,3):
  var l := label(thread[thread.size()-1-j-message_offset],50,242+j*74,990,18)
  l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
  l.size.y = 68
 label("Send through the configured chat provider. Cloud charges may apply.",50,486,990,17,AMBER)
 button("Write message",50,542,306,message.bind(i),true,54)
 button("Request location",374,542,306,location.bind(i),false,54)
 button("Residents",698,542,306,open.bind("Residents"),false,54)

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
 card(32,166,1032,454,"STATION LOG")
 if log_offset>=state.journal.size():
  log_offset = 0
 for i in mini(8,state.journal.size()-log_offset):
  label(state.journal[log_offset+i],50,204+40*i,994,19,ICE if i%2==0 else WHITE)
 button("Newer",50,548,200,flip.bind(-8),false,52).disabled = log_offset==0
 button("Older",266,548,200,flip.bind(8),false,52).disabled = log_offset+8>=state.journal.size()

func flip(delta: int):
 log_offset += delta
 open("Journal")

func armory():
 if armory_mode == "fleet":
  _armory_fleet()
  return
 var titles := ["PRIMARY  ·  SLOT 1", "SECONDARY  ·  SLOT 2", "UTILITY / ORDNANCE  ·  SLOT 3"]
 var slot_ys := [160, 344, 466]
 var slot_hs := [174, 112, 112]
 for s in 3:
  card(32, slot_ys[s], 1032, slot_hs[s], titles[s])
  var ids := WeaponCatalog.ids_for_slot(s)
  var active_id: String = game.active_weapon_id(s) if game.has_method("active_weapon_id") else WeaponCatalog.DEFAULT_LOADOUT[s]
  var cols := 3
  for i in ids.size():
   var wid := ids[i]
   var sp := WeaponCatalog.spec(wid)
   var unlocked: bool = wid in game.unlocked_weapons if game.get("unlocked_weapons") is Array else bool(sp.get("starter", false))
   var r := i / cols
   var c := i % cols
   var caption := str(sp.get("label", wid))
   if not unlocked:
    caption += " [LOCKED]"
   elif str(sp.get("faction", "human")) == "alien":
    caption += " *"
   var btn := button(caption, 48 + c * 336, slot_ys[s] + 40 + r * 60, 322, _equip_armory_weapon.bind(s, wid), active_id == wid and unlocked, 48)
   btn.disabled = not unlocked
 var locked_left := false
 for aid in WeaponCatalog.alien_ids():
  if not (aid in game.unlocked_weapons):
   locked_left = true
   break
 button("Unlock all alien salvage" if locked_left else "All alien salvage unlocked", 32, 588, 320, _unlock_all_alien, false, 44).disabled = not locked_left
 button("Bay 01 Fleet & Turrets", 368, 588, 270, _set_armory_mode.bind("fleet"), false, 44)
 label("Select 3-slot belt gear or Bay 01 ship/turret.", 654, 598, 410, 14, Color("96b8c4"))

func _set_armory_mode(mode: String):
 armory_mode = mode
 open("Armory")

func _armory_fleet():
 var in_dock: bool = game.has_method("in_shuttle_dock") and game.in_shuttle_dock()
 var ship_locked: bool = in_dock and game.shuttle_dock.shuttle != null and game.shuttle_dock.shuttle.flight_mode == 1
 var cur_ship: String = str(game.get("selected_ship_id")) if game.get("selected_ship_id") != null else ShipCatalog.DEFAULT_SHIP
 var cur_turret: String = str(game.get("selected_turret_id")) if game.get("selected_turret_id") != null else ShipCatalog.DEFAULT_TURRET
 card(32, 166, 1032, 198, "BAY 01 FLYABLE CRAFT")
 var sids := ShipCatalog.ship_ids()
 for i in sids.size():
  var sid := sids[i]
  var sp := ShipCatalog.ship_spec(sid)
  var r := i / 2
  var c := i % 2
  var btn := button(str(sp.get("label", sid)), 48 + c * 504, 212 + r * 72, 488, _select_bay_ship.bind(sid), cur_ship == sid, 56)
  btn.disabled = ship_locked
 card(32, 380, 1032, 146, "SHIP HARDPOINT TURRETS")
 var tids := ShipCatalog.turret_ids()
 for i in tids.size():
  var tid := tids[i]
  var tp := ShipCatalog.turret_spec(tid)
  button(str(tp.get("label", tid)), 48 + i * 336, 428, 322, _select_bay_turret.bind(tid), cur_turret == tid, 58)
 button("Handheld Weapons", 32, 588, 260, _set_armory_mode.bind("weapons"), false, 44)
 if in_dock and is_instance_valid(game.shuttle_dock.encounters):
  button("Launch Orbital Skirmish", 312, 588, 280, _launch_orbital_skirmish, false, 44)
  label("Dock in Bay 01 to swap ships." if ship_locked else "Craft & hardpoint turrets apply in Bay 01.", 610, 598, 450, 14, Color("96b8c4"))
 else:
  var status_msg := "Dock in Bay 01 to swap ships." if ship_locked else "Craft & hardpoint turrets apply in Bay 01."
  label(status_msg, 312, 598, 740, 14, Color("96b8c4"))

func _launch_orbital_skirmish():
 close()
 if game.has_method("in_shuttle_dock") and game.in_shuttle_dock() and is_instance_valid(game.shuttle_dock.encounters):
  game.shuttle_dock.encounters.start_wave(1)

func _select_bay_ship(sid: String):
 if game.get("selected_ship_id") != null:
  game.selected_ship_id = sid
 if game.has_method("in_shuttle_dock") and game.in_shuttle_dock():
  game.shuttle_dock.select_ship(sid, false)
 game.info("Selected craft: %s" % str(ShipCatalog.ship_spec(sid).get("label", sid)))
 open("Armory")

func _select_bay_turret(tid: String):
 if game.get("selected_turret_id") != null:
  game.selected_turret_id = tid
 if game.has_method("in_shuttle_dock") and game.in_shuttle_dock():
  game.shuttle_dock.select_turret(tid)
 game.info("Mounted turret: %s" % str(ShipCatalog.turret_spec(tid).get("label", tid)))
 open("Armory")

func _equip_armory_weapon(slot_idx: int, wid: String):
 if game.has_method("set_slot_weapon") and game.set_slot_weapon(slot_idx, wid, true):
  game.equip(slot_idx)
  var sp := WeaponCatalog.spec(wid)
  game.info("Equipped %s" % str(sp.get("label", wid)))
 open("Armory")

func _unlock_all_alien():
 if game.has_method("unlock_weapon"):
  for aid in WeaponCatalog.alien_ids():
   game.unlock_weapon(aid)
  game.info("All alien salvage unlocked in Armory")
 open("Armory")

func actions():
 var plaza: bool = game.in_atrium()
 var active: bool = game.breach!=null
 card(32,166,1032,122,"EQUIPMENT & SUIT")
 var l0: String = str(game.active_weapon_spec(0).get("short_label","Rifle")).capitalize() if game.has_method("active_weapon_spec") else "Rifle"
 var l1: String = str(game.active_weapon_spec(1).get("short_label","Pistol")).capitalize() if game.has_method("active_weapon_spec") else "Pistol"
 var l2: String = "Scanner" if (game.has_method("active_weapon_id") and game.active_weapon_id(2)=="mag_tool") else (str(game.active_weapon_spec(2).get("short_label","Scanner")).capitalize() if game.has_method("active_weapon_spec") else "Scanner")
 var gear := [[l0,KEY_1,game.slot==0],[l1,KEY_2,game.slot==1],[l2,KEY_3,game.slot==2],["Light",KEY_L,game.lamp.visible],["Mag-boots: "+("ON" if game.boots else "OFF"),KEY_B,game.boots]]
 for i in gear.size():
  button(gear[i][0],46+i*202,212,192,perform.bind(gear[i][1]),gear[i][2],54)
 card(32,300,1032,136,"STATION & SCENARIOS")
 label("LOCATION",46,328,236,12,Color("96b8c4"))
 label("SIMULATION",300,328,490,12,Color("96b8c4"))
 button("Cargo bay" if plaza else "Atrium",46,352,236,perform.bind(KEY_M),false,54)
 if plaza:
  button("Attack" if not active else "End attack",300,352,236,perform.bind(KEY_F8),false,54).disabled = not game.residents
  button("Residents off" if game.residents else "Residents on",554,352,236,perform.bind(KEY_N),false,54)
 else:
  button("Restart",300,352,236,perform.bind(KEY_T),false,54)
 if OS.is_debug_build():
  button("Stop recording" if game.recorder else "Record",808,352,240,perform.bind(KEY_F3),false,54)
 card(32,452,1032,156,"MANUAL CHECKPOINT")
 button("Save",46,506,236,save_slot,false,54).disabled = active
 button("Restore",300,506,236,load_slot.bind(false),false,54).disabled = active or not FileAccess.file_exists(game.checkpoint.filename(game))
 label("Finish the active attack before saving or restoring." if active else "Manual slot is kept separate from the 15 s autosave.",564,520,476,17,AMBER if active else Color("96b8c4"))

func perform(code: Key):
 close()
 var event := InputEventKey.new()
 event.keycode = code
 event.pressed = true
 game._unhandled_input(event)

func settings():
 var sections := ["Graphics","Sound"]
 if game.touch_mode:
  sections.append("Touch controls")
 sections.append("Shuttle flight")
 if section=="Display":
  section = "Graphics"
 if section not in sections:
  section = "Graphics"
 card(24,172,264,444)
 for i in sections.size():
  var title: String = sections[i]
  button(title,34,188+i*76,244,select_section.bind(title),section==title,54)
 button("AI & voice",34,188+sections.size()*76,244,provider,false,54)
 var in_cockpit: bool = game.has_method("in_shuttle_dock") and game.in_shuttle_dock() and game.shuttle_dock.boarded
 match section:
  "Graphics":
   var gp: Dictionary = game.graphics_prefs if game.get("graphics_prefs") is Dictionary else {"preset":"balanced","msaa":1,"render_scale":0.9,"shadows":"orbital"}
   var preset: String = str(gp.get("preset","balanced"))
   var msaa := int(gp.get("msaa",1))
   var msaa_txt := "Off" if msaa==0 else ("2×" if msaa==1 else "4×")
   var rscale := roundi(float(gp.get("render_scale",0.9))*100.0)
   var sh: String = str(gp.get("shadows","orbital"))
   var sh_txt := "Off" if sh=="off" else ("Standard" if sh=="standard" else "Orbital 4-Split")
   card(304,172,756,276,"GRAPHICS QUALITY")
   button("Performance",326,210,228,set_gfx_preset.bind("performance"),preset=="performance",48)
   button("Balanced",568,210,228,set_gfx_preset.bind("balanced"),preset=="balanced",48)
   button("High",810,210,228,set_gfx_preset.bind("high"),preset=="high",48)
   button("MSAA: "+msaa_txt,326,274,348,cycle_msaa,false,50)
   button("Render scale: %d%%"%rscale,690,274,348,cycle_render_scale,false,50)
   button("Shadows: "+sh_txt,326,340,348,cycle_shadows,false,50)
   button("Reset graphics",690,340,348,set_gfx_preset.bind("balanced"),false,50)
   label("2×/4× MSAA and Orbital 4-Split shadows sharpen external trusses, bays, and ships.",326,404,708,15,Color("96b8c4"))
   card(304,460,756,156,"HUD, MINIMAP & BENCHMARK")
   button("Hide map" if game.map_enabled else "Show map",326,496,210,toggle_map,false,48)
   var p_on: bool = bool(game.get("perf_hud_enabled"))
   button("Perf HUD: ON" if p_on else "Perf HUD: OFF",552,496,224,toggle_perf_hud,p_on,48)
   button("Run benchmark",792,496,246,start_benchmark,false,48)
   var bench_txt: String = str(game.get("last_bench_summary")) if game.get("last_bench_summary") != null else ""
   var status_txt := "Map: "+("VISIBLE" if game.map_enabled else "HIDDEN")+("  ·  "+bench_txt if bench_txt!="" else "  ·  Open Settings via MORE / Tab / F2 / O")
   label(status_txt,326,562,712,15,ICE if game.map_enabled else AMBER)
  "Sound":
   card(304,172,756,444,"AUDIO MIXER")
   label("Tap a channel to mute or restore  ·  Drag bars to adjust",510,182,530,15,Color("96b8c4"))
   var i := 0
   for key in game.soundscape.levels:
    var x := 324+(i%2)*366
    var y := 236+(i/2)*78
    button(key,x,y,166,mute.bind(key),false,50)
    add_bar(key,x+178,y-2,168)
    i += 1
   var any_on := false
   for key in game.soundscape.levels:
    if int(game.soundscape.levels[key])>0:
     any_on = true
     break
   button("Mute all" if any_on else "Unmute all",324,544,210,toggle_mute_all,false,50)
   button("Reset audio",550,544,210,reset_audio,false,50)
  "Touch controls":
   var ui = game.touch_ui
   card(304,172,756,168,"AIM & HUD APPEARANCE")
   label("Look speed",330,211,270)
   add_bar("Look",622,190,398)
   label("Control opacity",330,285,270)
   add_bar("Opacity",622,264,398)
   card(304,350,756,266,"MOVEMENT & LAYOUT")
   button("Sprint    /    Tap to toggle" if ui.toggle_sprint else "Sprint    /    Hold",329,386,692,sprint,false,52)
   button("Arrange controls",329,460,336,controls,true,54)
   button("Reset controls",685,460,336,reset_controls,false,54)
   label(ui.error_text,330,540,682,18,AMBER)
  "Shuttle flight":
   var fp: Dictionary = game.flight_settings_dict() if game.has_method("flight_settings_dict") else {}
   button("Handling",304,172,244,select_shuttle_subtab.bind("handling"),shuttle_subtab=="handling",44)
   button("Axes",560,172,244,select_shuttle_subtab.bind("axes"),shuttle_subtab=="axes",44)
   button("HUD & Ship",816,172,244,select_shuttle_subtab.bind("hud"),shuttle_subtab=="hud",44)
   if shuttle_subtab=="handling":
    var pmode: String = str(fp.get("propulsion_mode","cruise"))
    var pmode_label := "Mode: CRUISE COUPLED" if pmode=="cruise" else ("Mode: FULL COUPLED" if pmode=="coupled" else "Mode: NEWTONIAN")
    var assist_on := bool(fp.get("flight_assist",false))
    var hv: String = str(fp.get("hud_view","tactical"))
    var hv_label := "HUD view: "+("TACTICAL" if hv=="tactical" else ("CLASSIC" if hv=="classic" else "MINIMAL"))
    var cv: String = str(fp.get("camera_view","cockpit"))
    var cv_label := "Camera: "+("CHASE" if cv=="chase" else "COCKPIT")
    card(304,228,756,208,"ORIENTATION & THRUST")
    label("Turn sensitivity",326,274,228,19)
    add_bar("FlightTurnSens",572,256,456)
    label("Turn damping",326,330,228,19)
    add_bar("FlightTurnDamp",572,312,456)
    label("Thrust power",326,386,228,19)
    add_bar("FlightThrust",572,368,456)
    card(304,448,756,168,"MODE, HUD VIEW & CAMERA")
    button(pmode_label,324,486,352,cycle_flight_mode,pmode=="cruise",48)
    button("Flight assist: "+("ON" if assist_on else "OFF"),690,486,348,toggle_flight_assist_setting,assist_on,48)
    button(hv_label,324,548,352,cycle_flight_hud_setting,hv=="tactical",48)
    button(cv_label,690,548,348,cycle_flight_cam_setting,cv=="chase",48)
   elif shuttle_subtab=="axes":
    card(304,228,370,304,"ROTATION AXES",Color("66502b"))
    var r_axes := [["invert_pitch","Pitch"],["invert_yaw","Yaw"],["invert_roll","Roll"]]
    for ai in r_axes.size():
     var key: String = r_axes[ai][0]
     var inv := bool(fp.get(key,false))
     button("%s: %s"%[r_axes[ai][1],"Inverted" if inv else "Normal"],324,276+ai*76,330,toggle_flight_axis.bind(key),inv,52)
    card(690,228,370,304,"THRUST AXES",Color("255d4a"))
    var t_axes := [["invert_forward","Forward / Back"],["invert_strafe","Strafe L / R"],["invert_vertical","Vertical U / D"]]
    for ai in t_axes.size():
     var key: String = t_axes[ai][0]
     var inv := bool(fp.get(key,false))
     button("%s: %s"%[t_axes[ai][1],"Inverted" if inv else "Normal"],710,276+ai*76,330,toggle_flight_axis.bind(key),inv,52)
    button("Reset flight defaults",304,552,340,reset_flight_defaults,false,52)
    label("Changes apply immediately and sync with checkpoints.",662,566,398,15,Color("96b8c4"))
   else:
    var voice_on := bool(fp.get("voice_tutorial",true))
    var swapped := false
    if game.has_method("in_shuttle_dock") and game.in_shuttle_dock() and game.shuttle_dock.shuttle != null:
     swapped = bool(game.shuttle_dock.shuttle.swap_pads)
    else:
     var fcfg := ConfigFile.new()
     if fcfg.load(game._flight_prefs_path()) == OK:
      swapped = bool(fcfg.get_value("flight","swap_pads",false))
    card(304,228,756,184,"COCKPIT HUD & COACH")
    button("Swap flight pads (SWAPPED)" if swapped else "Swap flight pads",324,268,348,swap_shuttle_pads,swapped,50)
    button("Arrange flight HUD",688,268,350,arrange_shuttle_hud,false,50).disabled = not (in_cockpit and game.touch_mode)
    button("Reset flight layout",324,336,348,reset_shuttle_layout,false,50)
    button("Voice coach: "+("ON" if voice_on else "TEXT ONLY"),688,336,350,toggle_flight_voice_setting,voice_on,50)
    card(304,426,756,190,"SHIP RECOVERY & DEFAULTS",Color("b9772c"))
    label("Tow the shuttle safely back to Bay 01 if wedged or far off course. Reset restores default flight prefs.",324,464,714,16,Color("d8c4a6"))
    var can_rec: bool = game.has_method("in_shuttle_dock") and game.in_shuttle_dock()
    button("Recover to Bay 01",324,520,348,recover_shuttle_from_panel,can_rec,52).disabled = not can_rec
    button("Reset flight defaults",688,520,350,reset_flight_defaults,false,52)

func select_section(title: String):
 section = title
 open("Settings")

func select_shuttle_subtab(tab_id: String):
 shuttle_subtab = tab_id
 open("Settings")

func set_gfx_preset(preset: String):
 if game.has_method("set_graphics_preset"):
  game.set_graphics_preset(preset,true)
 open("Settings")

func cycle_msaa():
 if not game.has_method("set_graphics_option"):
  return
 var cur := int(game.graphics_prefs.get("msaa",1))
 game.set_graphics_option("msaa",(cur+1)%3,true)
 open("Settings")

func cycle_render_scale():
 if not game.has_method("set_graphics_option"):
  return
 var steps := [0.75,0.85,0.90,1.00]
 var cur := float(game.graphics_prefs.get("render_scale",0.90))
 var nxt := 0.75
 for i in steps.size():
  if absf(cur-steps[i])<0.03:
   nxt = steps[(i+1)%steps.size()]
   break
 game.set_graphics_option("render_scale",nxt,true)
 open("Settings")

func cycle_shadows():
 if not game.has_method("set_graphics_option"):
  return
 var cur: String = str(game.graphics_prefs.get("shadows","orbital"))
 var nxt := "standard" if cur=="off" else ("orbital" if cur=="standard" else "off")
 game.set_graphics_option("shadows",nxt,true)
 open("Settings")

func cycle_flight_hud_setting():
 if not game.has_method("flight_settings_dict"):
  return
 var cur: String = str(game.flight_settings_dict().get("hud_view","tactical"))
 var nxt := "classic" if cur=="tactical" else ("minimal" if cur=="classic" else "tactical")
 game.set_flight_setting("hud_view",nxt,true)
 open("Settings")

func cycle_flight_cam_setting():
 if not game.has_method("flight_settings_dict"):
  return
 var cur: String = str(game.flight_settings_dict().get("camera_view","cockpit"))
 var nxt := "chase" if cur=="cockpit" else "cockpit"
 game.set_flight_setting("camera_view",nxt,true)
 open("Settings")

func toggle_flight_axis(key: String):
 if not game.has_method("flight_settings_dict"):
  return
 var cur := bool(game.flight_settings_dict().get(key,false))
 game.set_flight_setting(key,not cur,true)
 open("Settings")

func swap_shuttle_pads():
 if game.has_method("in_shuttle_dock") and game.in_shuttle_dock() and game.shuttle_dock.shuttle != null:
  game.shuttle_dock.shuttle.swap_flight_pads()
 else:
  var cfg := ConfigFile.new()
  var path: String = game._flight_prefs_path()
  cfg.load(path)
  cfg.set_value("flight","swap_pads",not bool(cfg.get_value("flight","swap_pads",false)))
  cfg.save(path)
 open("Settings")

func arrange_shuttle_hud():
 if game.has_method("in_shuttle_dock") and game.in_shuttle_dock() and game.shuttle_dock.shuttle != null:
  close()
  game.shuttle_dock.shuttle.enter_layout_edit()

func reset_shuttle_layout():
 if game.has_method("in_shuttle_dock") and game.in_shuttle_dock() and game.shuttle_dock.shuttle != null:
  game.shuttle_dock.shuttle.reset_layout()
 else:
  var cfg := ConfigFile.new()
  var path: String = game._flight_prefs_path()
  cfg.load(path)
  cfg.set_value("flight","swap_pads",false)
  if cfg.has_section("layout"):
   cfg.erase_section("layout")
  cfg.save(path)
 open("Settings")

func recover_shuttle_from_panel():
 if game.has_method("in_shuttle_dock") and game.in_shuttle_dock():
  close()
  game.shuttle_dock.recover_to_bay()

var unmuted := {}

func mute(key: String):
 var level: int = game.soundscape.levels[key]
 if level>0:
  unmuted[key] = level
 game.soundscape.change(key,0 if level>0 else unmuted.get(key,50))
 refresh_bar(key)

func toggle_mute_all():
 var any_on := false
 for key in game.soundscape.levels:
  if int(game.soundscape.levels[key])>0:
   any_on = true
   break
 if any_on:
  for key in game.soundscape.levels:
   var lv: int = int(game.soundscape.levels[key])
   if lv>0:
    unmuted[key] = lv
   game.soundscape.change(key,0)
 else:
  var defaults: Dictionary = game.soundscape.DEFAULTS
  for key in game.soundscape.levels:
   game.soundscape.change(key,int(unmuted.get(key,defaults.get(key,50))))
 open("Settings")

func reset_audio():
 unmuted.clear()
 var defaults: Dictionary = game.soundscape.DEFAULTS
 for key in game.soundscape.levels:
  game.soundscape.change(key,int(defaults.get(key,50)))
 open("Settings")

func cycle_flight_mode():
 if not game.has_method("flight_settings_dict"):
  return
 var cur: String = str(game.flight_settings_dict().get("propulsion_mode","cruise"))
 var nxt := "coupled" if cur=="cruise" else ("newtonian" if cur=="coupled" else "cruise")
 game.set_flight_setting("propulsion_mode",nxt,true)
 open("Settings")

func toggle_flight_assist_setting():
 if not game.has_method("flight_settings_dict"):
  return
 var cur := bool(game.flight_settings_dict().get("flight_assist",false))
 game.set_flight_setting("flight_assist",not cur,true)
 open("Settings")

func toggle_flight_voice_setting():
 if not game.has_method("flight_settings_dict"):
  return
 var cur := bool(game.flight_settings_dict().get("voice_tutorial",true))
 game.set_flight_setting("voice_tutorial",not cur,true)
 open("Settings")

func reset_flight_defaults():
 if not game.has_method("reset_flight_settings"):
  return
 game.reset_flight_settings()
 open("Settings")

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
  readouts[key].text = "%.2f×"%game.touch_ui.sensitivity
 elif key=="Opacity":
  amount = (game.touch_ui.opacity-.35)/.65*100
  readouts[key].text = "%d%%"%roundi(game.touch_ui.opacity*100)
 elif key=="FlightTurnSens":
  var rs := float(game.flight_settings_dict().get("rotation_scale",1.0)) if game.has_method("flight_settings_dict") else 1.0
  amount = (rs-.20)/1.30*100.0
  readouts[key].text = "%.2f×"%rs
 elif key=="FlightTurnDamp":
  var rd := float(game.flight_settings_dict().get("rotation_damping",.5)) if game.has_method("flight_settings_dict") else .5
  amount = rd*100.0
  readouts[key].text = "0% (Free)" if rd<.01 else "%d%%"%roundi(rd*100.0)
 elif key=="FlightThrust":
  var ts := float(game.flight_settings_dict().get("thrust_scale",1.0)) if game.has_method("flight_settings_dict") else 1.0
  amount = (ts-.50)/1.00*100.0
  readouts[key].text = "%.2f×"%ts
 else:
  amount = game.soundscape.levels[key]
  readouts[key].text = "Off" if amount==0 else "%d%%"%roundi(amount)
 bars[key].value = amount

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
 elif drag_key=="FlightTurnSens" or drag_key=="FlightTurnDamp" or drag_key=="FlightThrust":
  if game.has_method("set_flight_setting"):
   if drag_key=="FlightTurnSens":
    game.set_flight_setting("rotation_scale",snappedf(.20+fraction*1.30,.05),save)
   elif drag_key=="FlightTurnDamp":
    game.set_flight_setting("rotation_damping",snappedf(fraction,.05),save)
   else:
    game.set_flight_setting("thrust_scale",snappedf(.50+fraction*1.00,.05),save)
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
 if game.has_method("save_display_prefs"):
  game.save_display_prefs()
 else:
  var cfg := ConfigFile.new()
  cfg.set_value("hud","map",game.map_enabled)
  cfg.save("user://station-display.cfg")
 open("Settings")

func toggle_perf_hud():
 if game.has_method("toggle_perf_hud"):
  game.toggle_perf_hud()
 open("Settings")

func start_benchmark():
 close()
 if game.has_method("run_graphics_benchmark"):
  game.run_graphics_benchmark(false)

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
  var in_cockpit_settings: bool = page=="Settings" and game.has_method("in_shuttle_dock") and game.in_shuttle_dock() and game.shuttle_dock.boarded
  if event.keycode in [KEY_ESCAPE,KEY_TAB] or (in_cockpit_settings and event.keycode==KEY_O):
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
