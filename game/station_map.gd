extends Control

const ICE := Color("85e7ee")
const AMBER := Color("ffc078")
const FLOOR := Color("1b3d4b")
var game
var compact := true
var origin: Vector2
var metres: float
var countdown := 0.0

func _ready():
 mouse_filter = MOUSE_FILTER_IGNORE
 clip_contents = true

func _process(dt):
 countdown -= dt
 if countdown<=0:
  countdown = .12
  queue_redraw()

func project(point: Vector3) -> Vector2:
 return origin+Vector2(point.x,point.z)*metres

func room(x: float,z: float,w: float,h: float,tint: Color):
 var box := Rect2(project(Vector3(x,0,z)),Vector2(w,h)*metres)
 draw_rect(box,tint)
 draw_rect(box,Color("6294a2"),false,1.5)

func mark(at: Vector3, word: String, tint: Color, selected := false):
 var p := project(at)
 draw_circle(p,3 if compact else 5,tint)
 if selected:
  draw_arc(p,9,0,TAU,24,AMBER,2)
 if not compact:
  draw_string(ThemeDB.fallback_font,p+Vector2(8,5),word,HORIZONTAL_ALIGNMENT_LEFT,-1,15,tint)

func _draw():
 if not game or not game.is_node_ready():
  return
 draw_rect(Rect2(Vector2.ZERO,size),Color("071923df"))
 var plaza: bool = game.in_atrium()
 metres = minf(size.x/44,size.y/(34 if compact else 62))
 if not compact:
  metres = minf(size.x/74,size.y/62)
 origin = size*.5-Vector2(0 if compact else 14,(0 if plaza else 29) if compact else 14)*metres
 room(-20,-15,40,30,FLOOR)
 room(20,7.2,12,3.6,Color("294e5c"))
 room(20,-10.8,12,3.6,Color("3c5968"))
 room(32,-12,16,24,Color("244a59"))
 room(32,-12,12,6,Color("345363"))
 room(-9,15,18,28,FLOOR)
 room(-3,12,6,6,FLOOR)
 room(5,-14,15,8,Color("345363"))
 room(8,-6,6,10,Color("305361"))
 room(-20,-11,5,22,Color("245948"))
 room(-11.5,-4.5,5,3,Color("348367"))
 room(-9.5,6.3,5,1.4,Color("ab6946"))
 if game.get("doors"):
  for id in game.doors.doors:
   var d: Dictionary = game.doors.doors[id]
   var dp := project(game.DOCK.affine_inverse()*d.root.global_position)
   var dcol := AMBER if d.manual_seal else (Color("5be5b5") if d.open_amount>0.6 else Color("6be8ff"))
   draw_rect(Rect2(dp-Vector2(3,3),Vector2(6,6)),dcol)
 for place in preload("res://station_directory.gd").PLACES:
  if not compact or game.station.tracked==place.id:
   mark(place.pos,place.name,ICE,game.station.tracked==place.id)
 if not compact:
  mark(Vector3(-5,0,31),"Cargo bay",ICE)
  var med_pt := project(Vector3(-4.55,0,11.5))
  draw_rect(Rect2(med_pt-Vector2(3,3),Vector2(6,6)),Color("5be5b5"))
  draw_string(ThemeDB.fallback_font,med_pt+Vector2(7,4),"Medical",HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("5be5b5"))
  var arm_pt := project(game.DOCK.affine_inverse()*Vector3(-7.98,0,9.0))
  draw_rect(Rect2(arm_pt-Vector2(3,3),Vector2(6,6)),AMBER)
  draw_string(ThemeDB.fallback_font,arm_pt+Vector2(7,4),"Armory",HORIZONTAL_ALIGNMENT_LEFT,-1,12,AMBER)
  var lab_pt := project(Vector3(35.5,0,11.4))
  draw_rect(Rect2(lab_pt-Vector2(3,3),Vector2(6,6)),Color("5be5b5"))
  draw_string(ThemeDB.fallback_font,lab_pt+Vector2(7,4),"Lab",HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("5be5b5"))
 for entry in game.terminal.roster():
  mark(entry.pos,entry.name if game.station.tracked==entry.id else "",Color("b0fa9e"),game.station.tracked==entry.id)
 if game.breach:
  for alien in game.breach.attackers:
   mark(alien.position,"",Color("ff627c"))
 var p := project(game.DOCK.affine_inverse()*game.pilot.global_position)
 var f: Vector3 = game.DOCK.basis.inverse()*-game.pilot.global_basis.z
 var d := Vector2(f.x,f.z).normalized()
 draw_colored_polygon(PackedVector2Array([p+d*11,p-d*7+d.orthogonal()*6,p-d*3,p-d*7-d.orthogonal()*6]),AMBER)
 if compact and not game.station.tracked.is_empty():
  for e in game.terminal.destinations():
   if e.id!=game.station.tracked:
    continue
   var end := project(e.pos)
   var target := end.clamp(Vector2.ONE*8,size-Vector2.ONE*8)
   draw_dashed_line(p,target,AMBER,1.5,4)
   draw_arc(target,6,0,TAU,16,AMBER,2)
 draw_rect(Rect2(Vector2.ZERO,size),Color("508492"),false,2)
