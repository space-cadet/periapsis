extends Control

const RANGE_M := 12.0
const BACK := Color("071923ef")
const INK := Color("eefaff")
const PLAYER := Rect2(24,18,190,88)
var game
var tags := []
var player_hp := 100
var medkits := 2
var max_medkits := 4
var active_slot := 0
var mag := 12
var res := 36

func _ready():
 mouse_filter = MOUSE_FILTER_IGNORE
 set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 hide()

func _physics_process(_dt):
 visible = game.terminal.page=="" and not get_tree().paused and not game.api_settings.visible and not (game.residents and game.residents.chat.visible)
 if not visible:
  return
 player_hp = ceili(game.vitality.health(game.pilot))
 medkits = game.medkits
 max_medkits = game.MEDKIT_MAX
 active_slot = game.slot
 if active_slot<2:
  mag = game.ammo[active_slot]
  res = game.reserve[active_slot]
 tags.clear()
 if game.residents:
  for i in game.residents.actors.size():
   resident(game.residents.actors[i],["Pip","Anya","Juvenile"][i],[.67,1.99,.58][i])
  for keeper in game.get_node("WindowGarden").keepers.keepers:
   resident(keeper.actor,keeper.label,.57)
 if game.breach:
  for alien in game.breach.attackers:
   tag(alien,"Alien",.96,game.breach.attackers[alien].hp/4.0,true)
 queue_redraw()

func resident(actor: Node3D, title: String, height: float):
 var hp: float = game.vitality.health(actor)
 tag(actor,title,minf(height,.58) if hp<=0 else height,hp/100.0,false)

func tag(actor: Node3D,title: String,height: float,fraction: float,hostile: bool):
 var at := actor.global_position
 if at.distance_squared_to(game.pilot.global_position)>RANGE_M*RANGE_M:
  return
 var camera: Camera3D = game.camera
 var anchor := at+Vector3.UP*height
 if camera.is_position_behind(anchor):
  return
 var screen := camera.unproject_position(anchor)
 if not get_viewport_rect().has_point(screen):
  return
 var query := PhysicsRayQueryParameters3D.create(camera.global_position,anchor-Vector3.UP*.26,5,[game.pilot.get_rid()])
 if not camera.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
  return
 var box := Rect2(Vector2(clampf(screen.x-76,0,size.x-152),maxf(0,screen.y-47)),Vector2(152,44))
 for other in tags:
  if box.intersects(other.box):
   box.position.y = maxf(0,other.box.position.y-46)
 tags.append({"box":box,"name":title,"fraction":fraction,"hostile":hostile})

func meter(box: Rect2, fraction: float, hostile := false):
 var tint := Color("ff776a") if hostile or fraction<=.25 else (Color("ffbd79") if fraction<=.5 else Color("61e5bd"))
 draw_rect(box,Color("415360"))
 draw_rect(Rect2(box.position,Vector2(box.size.x*fraction,box.size.y)),tint)

func _draw():
 var font := ThemeDB.fallback_font
 draw_rect(PLAYER,BACK)
 draw_rect(Rect2(37,37,18,6),INK)
 draw_rect(Rect2(43,31,6,18),INK)
 draw_string(font,Vector2(65,48),"%d / 100 HP"%player_hp,HORIZONTAL_ALIGNMENT_LEFT,-1,21,INK)
 meter(Rect2(37,59,164,10),player_hp/100.0)
 var med_tint := Color("61e5bd") if medkits>0 else Color("ff776a")
 draw_string(font,Vector2(37,95),"MED %d/%d"%[medkits,max_medkits],HORIZONTAL_ALIGNMENT_LEFT,-1,14,med_tint)
 var gear_text := "SCAN" if active_slot==2 else "%s %d/%d"%["RFL" if active_slot==0 else "PST",mag,res]
 var ammo_tint := INK if active_slot==2 or res>0 else (Color("ff776a") if mag==0 else Color("ffbd79"))
 draw_string(font,Vector2(37,95),gear_text,HORIZONTAL_ALIGNMENT_RIGHT,164,14,ammo_tint)
 for row in tags:
  var box: Rect2 = row.box
  draw_rect(box,BACK)
  var hp := "%d%%"%ceili(row.fraction*100.0) if row.fraction>0 else "DOWN"
  draw_string(font,box.position+Vector2(8,22),row.name,HORIZONTAL_ALIGNMENT_LEFT,-1,17,INK)
  draw_string(font,box.position+Vector2(8,22),hp,HORIZONTAL_ALIGNMENT_RIGHT,136,16,INK)
  meter(Rect2(box.position+Vector2(8,30),Vector2(136,7)),row.fraction,row.hostile)
