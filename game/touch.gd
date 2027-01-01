extends Control

# Coordinates use a 720-high landscape canvas. Right-hand defaults follow the edge.
const PAD := -1
const LOOK := -2
const WHEEL_BTN := -3
const PLAY := 0
const MENU := 1
const SETTINGS := 2
const EDIT := 3
const WHEEL_INNER := 56.0
const WHEEL_OUTER := 196.0
const ICE := Color("a6e5ed")
const AMBER := Color("ffae61")
const WHITE := Color("eefaff")
const BUTTONS := [
 [PAD,"MOVE",158,551,101],
 [KEY_F,"FIRE",1160,495,65],[KEY_SPACE,"JUMP",1038,600,51],
 [KEY_E,"GRAB",1038,396,47],[KEY_Q,"GRIP",932,491,46],
 [KEY_CTRL,"DUCK",1172,635,44],[KEY_SHIFT,"SPRINT",906,620,52],
 [KEY_V,"VIEW",1196,61,38],[KEY_O,"ORBIT",1099,61,38],
 [KEY_G,"GRAV",1002,61,38],[KEY_B,"BOOTS",905,61,38],
 [KEY_NONE,"MORE",808,61,38],[KEY_X,"SWAP",1172,321,42],
 [KEY_R,"RELOAD",1172,213,42],
 [KEY_Z,"ROLL −",446,599,43],[KEY_C,"ROLL +",561,599,43],
 [WHEEL_BTN,"WHEEL",711,61,38]]
const EXTRA := [[KEY_K,"SAVE"],[KEY_P,"RESTORE"],[KEY_L,"LIGHT"],[KEY_1,"RIFLE"],[KEY_2,"PISTOL"],[KEY_3,"SCAN"]]
const PREFS := "user://touch-v1.cfg"
var preference_path := PREFS
var fingers := {}
var pad := Vector2.ZERO
var pressed := {}
var game
var return_terminal := false
var mode := PLAY
var layout := {}
var previous := {}
var sensitivity := 1.0
var opacity := .86
var toggle_sprint := false
var latched := false
var drag_id := -1
var moving := -2
var grab_offset := Vector2.ZERO
var saved_drag := Vector2.ZERO
var invalid := false
var ui_state := []
var error_text := ""
var slider_id := -1
var slider_row := -1
var wheel_open := false
var wheel_finger := -1
var wheel_hover := -1
var wheel_dragged := false

func _ready():
 game = get_parent()
 process_mode = Node.PROCESS_MODE_ALWAYS
 mouse_filter = Control.MOUSE_FILTER_IGNORE
 set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 z_index = 5
 if "--test-controls" in OS.get_cmdline_user_args():
  preference_path = "user://controls-test.cfg"
 load_layout()
 resized.connect(queue_redraw)

func load_layout():
 var cfg := ConfigFile.new()
 if cfg.load(preference_path)!=OK:
  return
 sensitivity = clampf(cfg.get_value("touch","look",1.0),.5,2)
 opacity = clampf(cfg.get_value("touch","opacity",.86),.35,1)
 toggle_sprint = cfg.get_value("touch","toggle",false)
 layout = cfg.get_value("touch","layout",{})
 queue_redraw()

func persist() -> bool:
 var cfg := ConfigFile.new()
 cfg.set_value("touch","look",sensitivity)
 cfg.set_value("touch","opacity",opacity)
 cfg.set_value("touch","toggle",toggle_sprint)
 cfg.set_value("touch","layout",layout)
 if cfg.save(preference_path)!=OK:
  error_text = "Could not save settings"
  queue_redraw()
  return false
 error_text = ""
 return true

func center(b: Array) -> Vector2:
 if layout.has(b[0]):
  return clamp_center(layout[b[0]]*size,b[4])
 return Vector2(b[2]+(size.x-1280 if b[2]>640 else 0),b[3])

func clamp_center(p: Vector2, radius: float) -> Vector2:
 var edge := Vector2.ONE*(radius+14)
 return p.clamp(edge,size-edge)

func allowed(b: Array) -> bool:
 var p := center(b)
 if p.x-b[4]<610 and p.y-b[4]<112:
  return false
 for other in BUTTONS:
  if other[0]!=b[0] and p.distance_to(center(other))<b[4]+other[4]+8:
   return false
 return true

func drifting() -> bool:
 return game.gravity_index==3 and not game.boots

func active(b: Array) -> bool:
 return mode==EDIT or drifting() or b[0] not in [KEY_Z,KEY_C]

func send(code: int, down: bool):
 if pressed.has(code)==down:
  return
 if down:
  pressed[code] = true
 else:
  pressed.erase(code)
 var event := InputEventKey.new()
 event.keycode = code
 event.physical_keycode = code
 event.pressed = down
 Input.parse_input_event(event)
 queue_redraw()

func wheel_center() -> Vector2:
 return size*.5

func wheel_wedge_at(point: Vector2) -> int:
 var d := point-wheel_center()
 var dist := d.length()
 if dist<WHEEL_INNER or dist>WHEEL_OUTER+36.0:
  return -1
 return int(floor(fposmod(atan2(d.y,d.x)+PI*.5+PI/6.0,TAU)/(TAU/6.0)))%6

func close_wheel():
 wheel_open = false
 wheel_finger = -1
 wheel_hover = -1
 wheel_dragged = false
 queue_redraw()

func execute_wheel(index: int):
 match index:
  0: game.equip(0)
  1: game.equip(1)
  2: game.equip(2)
  3:
   game.lamp.visible = not game.lamp.visible
   game.info("Lamp " + ("on" if game.lamp.visible else "off"))
  4:
   if game.get("medkits")!=null and game.get("vitality")!=null:
    game.use_medkit()
   else:
    game.info("No medkits in cargo lab")
  5:
   game.checkpoint.save_game(game)
 close_wheel()

func release_all():
 close_wheel()
 fingers.clear()
 pad = Vector2.ZERO
 latched = false
 for code in pressed.keys():
  send(code,false)
 queue_redraw()

func stick(p: Vector2):
 pad = ((p-center(BUTTONS[0]))/92).limit_length(1)
 send(KEY_A,pad.x<-.27)
 send(KEY_D,pad.x>.27)
 send(KEY_W,pad.y<-.27)
 send(KEY_S,pad.y>.27)
 queue_redraw()

func change_mode(next: int):
 if next in [PLAY,SETTINGS] and mode==EDIT and return_terminal:
  return_terminal = false
  mode = PLAY
  game.terminal.open("Settings")
  queue_redraw()
  return
 release_all()
 mode = next
 drag_id = -1
 invalid = false
 get_tree().paused = mode!=PLAY
 queue_redraw()

func _process(_dt):
 var state := [game.held!=null,game.slot,drifting(),game.boots,game.third,game.orbit]
 if state!=ui_state:
  ui_state = state
  if latched and (game.held or drifting()):
   latched = false
   send(KEY_SHIFT,false)
  queue_redraw()

func _exit_tree():
 release_all()

func _notification(what):
 if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
  slider_id = -1
  release_all()
  if drag_id>=0:
   layout[moving] = saved_drag
   drag_id = -1
   invalid = false

func _input(event):
 if game.api_settings.visible or (game.get("terminal") and game.terminal.page!=""):
  return
 if game.has_method("in_shuttle_dock") and game.in_shuttle_dock() and game.shuttle_dock.boarded:
  return
 if game.has_method("toggle_residents") and game.residents and game.residents.chat.visible:
  return
 if event is InputEventScreenTouch:
  var id: int = event.index
  var p: Vector2 = event.position
  if mode==EDIT:
   edit_touch(id,p,event.pressed)
  elif mode!=PLAY:
   if id==slider_id and not event.pressed:
    slider_id = -1
    persist()
   elif event.pressed and slider_id<0:
    if mode==SETTINGS:
     var local_point := p-Vector2(size.x/2-346,90)
     for row in 2:
      if Rect2(292,96+row*80,352,66).has_point(local_point):
       slider_id = id
       slider_row = row
       adjust_slider(p.x)
       return
    menu_touch(p)
  elif event.pressed and wheel_open and wheel_finger==-1:
   var w := wheel_wedge_at(p)
   if w>=0:
    execute_wheel(w)
   else:
    close_wheel()
   return
  elif event.pressed and game.has_method("toggle_residents") and game.residents and game.residents.tap(p):
   release_all()
   return
  elif event.pressed and game.has_method("tap_world_prompt") and game.tap_world_prompt(p):
   release_all()
   return
  elif event.pressed:
   for b in BUTTONS:
    if active(b) and p.distance_to(center(b))<=b[4]+4:
     var code: int = b[0]
     if code==WHEEL_BTN:
      release_all()
      wheel_open = true
      wheel_finger = id
      wheel_dragged = false
      wheel_hover = -1
      queue_redraw()
      return
     if code==KEY_NONE:
      if game.get("terminal"):
       game.terminal.open("Settings")
      else:
       change_mode(MENU)
     elif code==PAD:
      if PAD not in fingers.values():
       fingers[id] = PAD
       stick(p)
     elif code==KEY_SHIFT and toggle_sprint and not game.held and not drifting():
      latched = not latched
      send(code,latched)
     else:
      fingers[id] = code
      send(code,true)
     return
   fingers[id] = LOOK
  else:
   if wheel_open and id==wheel_finger:
    if wheel_dragged:
     if wheel_hover>=0:
      execute_wheel(wheel_hover)
     else:
      close_wheel()
    else:
     wheel_finger = -1
     queue_redraw()
    return
   var code: int = fingers.get(id,LOOK)
   fingers.erase(id)
   if code==PAD:
    stick(center(BUTTONS[0]))
   elif code>0 and code not in fingers.values():
    send(code,false)
 elif event is InputEventScreenDrag:
  if mode==PLAY and wheel_open and event.index==wheel_finger:
   if event.position.distance_to(wheel_center())>=WHEEL_INNER:
    wheel_dragged = true
   wheel_hover = wheel_wedge_at(event.position)
   queue_redraw()
   return
  if mode==SETTINGS and event.index==slider_id:
   adjust_slider(event.position.x)
  elif mode==EDIT and event.index==drag_id:
   for b in BUTTONS:
    if b[0]==moving:
     layout[moving] = clamp_center(event.position+grab_offset,b[4])/size
     invalid = not allowed(b)
     queue_redraw()
     break
  elif mode==PLAY:
   var code: int = fingers.get(event.index,0)
   if code==PAD:
    stick(event.position)
   elif code==LOOK:
    game.look(event.relative*1.7*sensitivity)

func edit_touch(id: int,p: Vector2,down: bool):
 if not down:
  if id==drag_id:
   if invalid:
    layout[moving] = saved_drag
   drag_id = -1
   invalid = false
   queue_redraw()
  return
 if drag_id>=0:
  return
 if p.y<100 and p.x<604:
  if p.x<190:
   layout = previous
   change_mode(SETTINGS)
  elif p.x<392:
   layout = {}
  elif persist():
   change_mode(PLAY)
  queue_redraw()
  return
 for b in BUTTONS:
  if p.distance_to(center(b))<=b[4]+4:
   drag_id = id
   moving = b[0]
   saved_drag = center(b)/size
   grab_offset = center(b)-p
   break

func adjust_slider(x: float):
 var value := clampf((x-size.x/2+38)/320,0,1)
 if slider_row==0:
  sensitivity = snappedf(.5+1.5*value,.05)
 else:
  opacity = snappedf(.35+.65*value,.05)
 queue_redraw()

func menu_touch(point: Vector2):
 var p := point-Vector2(size.x/2-346,90)
 if Rect2(552,12,126,60).has_point(p):
  change_mode(PLAY)
  if return_terminal:
   return_terminal = false
   game.terminal.open("Settings")
  return
 if mode==MENU:
  if game.drill and Rect2(16,12,290,68).has_point(p):
   change_mode(PLAY)
   game.terminal.open()
   return
  if game.drill and OS.is_debug_build() and Rect2(326,16,210,56).has_point(p):
   change_mode(PLAY)
   game.toggle_recording()
   return
  for i in EXTRA.size():
   if menu_rect(i).has_point(p):
    change_mode(PLAY)
    send(EXTRA[i][0],true)
    send(EXTRA[i][0],false)
    return
  if game.drill and game.in_atrium() and Rect2(356,470,300,64).has_point(p):
   change_mode(PLAY)
   game.toggle_residents()
   return
  if game.drill and Rect2(36,470,300,64).has_point(p):
   change_mode(PLAY)
   game.switch_location()
   return
  if game.drill and Rect2(356,470,300,64).has_point(p):
   change_mode(PLAY)
   game.call_deferred("restart_scene")
   return
  if game.drill and game.in_atrium() and Rect2(356,380,300,86).has_point(p):
   change_mode(PLAY)
   game.toggle_breach()
   return
  if Rect2(36,380,620,86).has_point(p):
   if game.get("terminal"):
    change_mode(PLAY)
    game.terminal.open("Settings")
   else:
    change_mode(SETTINGS)
  return
 if Rect2(36,266,620,66).has_point(p):
  toggle_sprint = not toggle_sprint
  persist()
 elif Rect2(36,352,620,80).has_point(p):
  previous = layout.duplicate()
  change_mode(EDIT)
 elif Rect2(414,458,242,60).has_point(p):
  game.api_settings.open()
 elif Rect2(36,458,360,60).has_point(p):
  sensitivity = 1
  opacity = .86
  toggle_sprint = false
  layout.clear()
  persist()
 queue_redraw()

func menu_rect(i: int) -> Rect2:
 return Rect2(36+(i%3)*210,112+floori(i/3.0)*123,198,103)

func text_at(p: Vector2,caption: String,px: int,color: Color):
 draw_string(ThemeDB.fallback_font,p+Vector2(-150,px*.35),caption,HORIZONTAL_ALIGNMENT_CENTER,300,px,color)

func tile(rect: Rect2,caption: String,highlight := false):
 var panel := StyleBoxFlat.new()
 panel.bg_color = AMBER if highlight else Color("203c4d")
 panel.set_corner_radius_all(13)
 draw_style_box(panel,rect)
 text_at(rect.get_center(),caption,21,Color("101c28") if highlight else WHITE)

func draw_menu():
 draw_rect(Rect2(Vector2.ZERO,size),Color("030b14bd"))
 draw_set_transform(Vector2(size.x/2-346,90))
 var panel := StyleBoxFlat.new()
 panel.bg_color = Color("101f2dfc")
 panel.set_corner_radius_all(24)
 panel.set_border_width_all(2)
 panel.border_color = Color("427384")
 draw_style_box(panel,Rect2(0,0,692,540))
 if mode==MENU and game.drill:
  tile(Rect2(24,16,282,56),"STATION TERMINAL")
 else:
  text_at(Vector2(155,46),"ASTERION" if mode==MENU else "TOUCH SETTINGS",24,ICE)
 tile(Rect2(552,16,115,56),"BACK" if return_terminal else "RESUME")
 if mode==MENU:
  if game.drill and OS.is_debug_build():
   tile(Rect2(326,16,210,56),"STOP REC" if game.recorder else "RECORD")
  for i in EXTRA.size():
   tile(menu_rect(i),EXTRA[i][1])
  if game.drill and game.in_atrium():
   tile(Rect2(36,380,300,86),"SETTINGS",true)
   tile(Rect2(356,380,300,86),"END ATTACK" if game.breach else "ALIEN ATTACK")
  else:
   tile(Rect2(36,380,620,86),"SETTINGS",true)
  if game.drill and not game.in_atrium():
   tile(Rect2(36,470,300,64),"ATRIUM")
   tile(Rect2(356,470,300,64),"RESTART DRILL")
  elif game.drill:
   tile(Rect2(36,470,300,64),"CARGO BAY DRILL")
   tile(Rect2(356,470,300,64),"EMPTY ATRIUM" if game.residents else "RESIDENTS")
 else:
  for i in 2:
   var y := 129+i*80
   var value := (sensitivity-.5)/1.5 if i==0 else (opacity-.35)/.65
   var label := "Look speed   %.2f×"%sensitivity if i==0 else "Opacity   %d%%"%roundi(opacity*100)
   text_at(Vector2(150,y),label,20,WHITE)
   draw_line(Vector2(308,y),Vector2(628,y),Color("345363"),8)
   var knob := Vector2(308+320*value,y)
   draw_line(Vector2(308,y),knob,ICE,8)
   draw_circle(knob,16,AMBER)
  tile(Rect2(36,266,620,66),"Sprint    /    Tap to toggle" if toggle_sprint else "Sprint    /    Hold")
  tile(Rect2(36,352,620,80),"ARRANGE CONTROLS",true)
  tile(Rect2(36,458,360,60),"Reset controls")
  tile(Rect2(414,458,242,60),"AI & VOICE")
 if error_text!="":
  text_at(Vector2(346,522),error_text,16,AMBER)

func glyph(code: int,c: Vector2,col: Color):
 match code:
  KEY_F:
   draw_arc(c,14,0,TAU,32,col,2,true)
   draw_circle(c,3,col)
   for i in 4:
    var d := Vector2.RIGHT.rotated(i*PI/2)
    draw_line(c+d*9,c+d*21,col,2,true)
  KEY_SPACE,KEY_SHIFT,KEY_CTRL:
   var direction := Vector2.RIGHT if code==KEY_SHIFT else (Vector2.UP if code==KEY_SPACE else Vector2.DOWN)
   var side := direction.orthogonal()*10
   for k in [-1,1]:
    var a: Vector2 = c+direction*k*5
    draw_polyline(PackedVector2Array([a+side-direction*4,a+direction*4,a-side-direction*4]),col,3,true)
  KEY_V:
   draw_arc(c+Vector2(0,7),16,-2.62,-.52,20,col,2,true)
   draw_arc(c-Vector2(0,7),16,.52,2.62,20,col,2,true)
   draw_circle(c,4,col)
  KEY_X:
   for s in [-1,1]:
    var a: Vector2 = Vector2(11,5)*s
    draw_line(c+Vector2(-a.x,a.y),c+a,col,2,true)
    draw_line(c+a,c+a-Vector2(5,5)*s,col,2,true)
  KEY_G:
   draw_arc(c,9,0,TAU,32,col,2,true)
   draw_line(c+Vector2(-14,6),c+Vector2(14,-6),col,2,true)
  KEY_B:
   for s in [-1,1]:
    draw_rect(Rect2(c+Vector2(6*s-3,-9),Vector2(6,13)),col)
    draw_rect(Rect2(c+Vector2(6*s-3,6),Vector2(6,4)),col)
  KEY_NONE:
   for i in [-1,0,1]:
    draw_circle(c+Vector2(i*10,0),3,col)
  WHEEL_BTN:
   draw_arc(c,14,0,TAU,24,col,2,true)
   draw_circle(c,4,col)
   for i in 6:
    var d := Vector2.RIGHT.rotated(i*TAU/6.0-PI*.5)
    draw_line(c+d*6,c+d*14,col,1.5,true)
  KEY_E,KEY_Q:
   for k in [-1,1]:
    var d := Vector2(12*k,0)
    draw_polyline(PackedVector2Array([c+d*.5+Vector2.UP*9,c+d+Vector2.UP*9,c+d+Vector2.DOWN*9,c+d*.5+Vector2.DOWN*9]),col,2,true)
   draw_circle(c,5,col)
  _:
   draw_arc(c,10,-PI*.85,PI*.75,24,col,2,true)
   draw_circle(c,3,col)

func draw_wheel():
 var c := wheel_center()
 draw_rect(Rect2(Vector2.ZERO,size),Color("040e17a6"))
 var has_med: bool = game.get("medkits")!=null
 var med_sub := "%d/%d"%[game.medkits,game.MEDKIT_MAX] if has_med else "N/A"
 var save_sub := "LOCKED" if game.get("breach")!=null else "SLOT"
 var sp0: Dictionary = game.active_weapon_spec(0) if game.has_method("active_weapon_spec") else {}
 var sp1: Dictionary = game.active_weapon_spec(1) if game.has_method("active_weapon_spec") else {}
 var sp2: Dictionary = game.active_weapon_spec(2) if game.has_method("active_weapon_spec") else {}
 var lbl0: String = str(sp0.get("short_label", "RIFLE"))
 var lbl1: String = str(sp1.get("short_label", "PISTOL"))
 var lbl2: String = str(sp2.get("short_label", "SCANNER"))
 var sub1 := "READY" if int(sp1.get("mag_size", 8)) == 0 else ("%d/%d" % [game.ammo[1], game.reserve[1]])
 var k2 := str(sp2.get("kind", "scanner"))
 var sub2 := ("%d LEFT" % int(game.utility_ammo.get(str(sp2.get("id", "")), 0))) if k2 in ["grenade", "singularity"] else "MAG-TOOL"
 var items := [
  [lbl0,"%d/%d"%[game.ammo[0],game.reserve[0]],game.slot==0],
  [lbl1,sub1,game.slot==1],
  [lbl2,sub2,game.slot==2],
  ["LIGHT","ON" if game.lamp.visible else "OFF",game.lamp.visible],
  ["FIRST AID",med_sub,has_med and game.medkits>0 and game.vitality.health(game.pilot)<100.0],
  ["SAVE",save_sub,false]]
 for i in 6:
  var mid := -PI*.5+i*TAU/6.0
  var a0 := mid-PI/6.0+0.025
  var a1 := mid+PI/6.0-0.025
  var pts := PackedVector2Array()
  for s in 11:
   var ang := lerpf(a0,a1,float(s)/10.0)
   pts.append(c+Vector2(cos(ang),sin(ang))*WHEEL_OUTER)
  for s in 11:
   var ang := lerpf(a1,a0,float(s)/10.0)
   pts.append(c+Vector2(cos(ang),sin(ang))*WHEEL_INNER)
  var hovered := wheel_hover==i
  var lit: bool = items[i][2]
  var fill := Color("f49e38c8") if hovered else (Color("245968dc") if lit else Color("0e2330d8"))
  draw_colored_polygon(pts,fill)
  var rim := WHITE if hovered else (AMBER if lit else Color(ICE,.55))
  draw_arc(c,WHEEL_OUTER,a0,a1,16,rim,2.5 if hovered else 1.5,true)
  draw_arc(c,WHEEL_INNER,a0,a1,12,rim,1.5,true)
  var tx := c+Vector2(cos(mid),sin(mid))*((WHEEL_INNER+WHEEL_OUTER)*.5)
  var title_col := Color("081922") if hovered else WHITE
  var sub_col := Color("102a36") if hovered else (AMBER if lit else ICE)
  text_at(tx-Vector2(0,9),items[i][0],17,title_col)
  text_at(tx+Vector2(0,13),items[i][1],13,sub_col)
 draw_circle(c,WHEEL_INNER-4.0,Color("0b1e29eb"))
 draw_arc(c,WHEEL_INNER-4.0,0,TAU,32,Color(ICE,.65),2,true)
 text_at(c,("CANCEL"),14,ICE)

func _draw():
 if mode in [MENU,SETTINGS]:
  draw_menu()
  return
 if mode==EDIT:
  draw_rect(Rect2(Vector2.ZERO,size),Color("051523bf"))
  for i in 3:
   tile(Rect2(18+i*194,18,181,70),["CANCEL","RESET","DONE"][i],i==2)
  text_at(Vector2(size.x/2,305),"Drag controls to move",22,ICE)
  if invalid:
   text_at(Vector2(size.x/2,345),"Leave space between controls",18,AMBER)
 for b in BUTTONS:
  if not active(b):
   continue
  var code: int = b[0]
  var c := center(b)
  var radius: float = b[4]
  var caption: String = b[1]
  var lit: bool = pressed.has(code) or (code==KEY_O and game.orbit) or (code==KEY_V and game.third) or (code==KEY_B and game.boots) or (code==WHEEL_BTN and wheel_open)
  var accent := AMBER if code in [KEY_F,KEY_SHIFT] else ICE
  if mode==EDIT and drag_id>=0 and moving==code:
   accent = Color("ff564e") if invalid else WHITE
  accent.a = opacity if mode==PLAY else 1.0
  var base := Color("0d2130")
  base.a = accent.a*.78
  draw_circle(c,radius,base)
  draw_arc(c,radius-1,0,TAU,64,Color(accent,accent.a*.56),2,true)
  draw_arc(c,radius-4,-2.16,-.98,24,accent,3,true)
  if code==PAD:
   for i in 4:
    var d := Vector2.RIGHT.rotated(i*PI/2)
    draw_line(c+d*78,c+d*90,accent,3,true)
   draw_circle(c+pad*62,36,Color(accent,accent.a*.56))
   draw_arc(c+pad*62,34,0,TAU,48,accent,2,true)
   continue
  if lit:
   draw_circle(c,radius-5,Color(accent,.3))
   draw_arc(c,radius-3,0,TAU,64,accent,3,true)
  if code==KEY_SPACE:
   caption = "THROW" if game.held else ("UP" if drifting() else "JUMP")
  if code==KEY_CTRL and drifting():
   caption = "DOWN"
  if code==KEY_E and game.held:
   caption = "DROP"
  if code==KEY_SHIFT and game.held:
   caption = "TURN"
  if code==KEY_F:
   var skind := str(game.active_weapon_spec(game.slot).get("kind", "hitscan")) if game.has_method("active_weapon_spec") else "hitscan"
   caption = "THROW" if (game.held or skind in ["grenade", "singularity"]) else ("SLASH" if skind == "melee" else ("SCAN" if game.slot == 2 else "FIRE"))
  glyph(code,c-Vector2(0,radius*.21),accent)
  text_at(c+Vector2(0,radius*.36),caption,19 if radius>=50 else 15,Color(WHITE,accent.a))
 if wheel_open and mode==PLAY:
  draw_wheel()
