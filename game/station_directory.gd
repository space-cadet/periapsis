extends RefCounted

# Single source of truth for neighborhood awareness and multi-floor routing.
# Keep INF to cover all atrium regions now; tighten later for finite perception.
var neighborhood_radius := INF

const PLACES := [
 {"id":"gallery","name":"Observation Gallery","display":"the Observation Gallery","role":"upper deck overlooking the planet and moon","pos":Vector3(11.0,4.0,-10.0)},
 {"id":"arrivals","name":"Arrivals Desk","display":"the Arrivals Desk","role":"welcome counter left of the dock","pos":Vector3(-7.0,0.0,5.5)},
 {"id":"dock","name":"Dock 01","display":"Dock 01","role":"airlock doorway to the Cargo Bay and Drone Drill","pos":Vector3(0.0,0.0,9.0)},
 {"id":"planter","name":"Skitter Planter","display":"the Skitter Planter","role":"vegetation planter where the juvenile skitter lives","pos":Vector3(-5.0,0.0,0.2)},
 {"id":"window_garden","name":"Window Garden","display":"the Window Garden","role":"west-wall hydroponic bay tended by Dew and Moss","pos":Vector3(-13.2,0.0,0.5)},
 {"id":"lab","name":"Research Lab","display":"the Research Lab","role":"east-wing containment and specimen laboratory","pos":Vector3(40.0,0.0,0.0)}
]

const HUBS := [
 Vector3(1.0,0.0,6.0),     # 0 dock_front
 Vector3(0.0,0.0,2.5),     # 1 plaza_center
 Vector3(-5.5,0.0,5.0),    # 2 arrivals_front
 Vector3(-4.5,0.0,1.0),    # 3 planter_front
 Vector3(-13.2,0.0,0.5),   # 4 garden_front
 Vector3(11.0,0.0,5.5),    # 5 stair_foot
 Vector3(11.0,0.0,4.7),    # 6 stair_entry
 Vector3(11.0,0.0,4.0),    # 7 stair_bottom
 Vector3(11.0,4.0,-6.0),   # 8 stair_top
 Vector3(11.0,4.0,-7.5),   # 9 gallery_edge
 Vector3(11.0,4.0,-10.0),  # 10 gallery_view
 Vector3(18.5,0.0,9.0),    # 11 atrium_corridor_door
 Vector3(26.0,0.0,9.0),    # 12 east_corridor_mid
 Vector3(33.5,0.0,9.0),    # 13 lab_corridor_door
 Vector3(40.0,0.0,0.0),    # 14 lab_center
 Vector3(42.0,0.0,4.2),    # 15 lab_stair_bottom
 Vector3(42.0,4.0,-6.2),   # 16 lab_stair_top
 Vector3(33.5,4.0,-9.0),   # 17 lab_upper_door
 Vector3(26.0,4.0,-9.0),   # 18 upper_passage_mid
 Vector3(18.5,4.0,-9.0),   # 19 gallery_upper_door
 Vector3(34.5,0.0,0.0)     # 20 west of the lab benches
]

const EDGES := [
 [0,1],[0,2],[0,5],[1,2],[1,3],[1,5],[2,3],[3,4],[5,6],[6,7],[7,8],[8,9],[9,10],
 [0,11],[5,11],[11,12],[12,13],[13,20],[20,14],[14,15],[15,16],[16,17],[17,18],[18,19],[19,10]
]

const EDGE_DOORS := {
 "11:12": "corridor_door",
 "12:13": "lab_door",
 "18:19": "gallery_door",
}

const GRAV_LABELS := ["Earth","Mars","Moon","Zero G"]

func _gravity_label(r, actor_idx: int = -1) -> String:
 var gi: int = clampi(r.game.gravity_index,0,3)
 if actor_idx>=0 and actor_idx<r.actors.size() and r.game.has_method("gravity_index_at"):
  gi = clampi(r.game.gravity_index_at(r.actors[actor_idx].global_position),0,3)
 return GRAV_LABELS[gi]

func _phys_state_text(r, idx: int) -> String:
 if r.phys.size()<=idx or r.phys[idx]==null:
  return ""
 var p = r.phys[idx]
 if p.mode==0:
  return ""
 return p.mode_label(r.actors[idx].position,_gravity_label(r,idx))

func _pip_status(r) -> String:
 if r.incapacitated(r.actors[0]):
  return "incapacitated"
 var ps := _phys_state_text(r,0)
 if not ps.is_empty():
  return ps
 if r.guiding:
  return "guiding visitor to "+target_name(r,r.pip_target_id)
 if r.returning:
  return "returning to dock"
 if r.pip.task!="":
  return "waiting ("+r.pip.task+")"
 return "patrolling near dock"

func _anya_status(r) -> String:
 if r.incapacitated(r.actors[1]):
  return "incapacitated"
 var ps := _phys_state_text(r,1)
 if not ps.is_empty():
  return ps
 if r.anya_guiding:
  return "guiding visitor to "+target_name(r,r.anya_target_id)
 if r.standalone_studying or (r.bridge and r.bridge.studying):
  return "studying skitter movement"
 if r.field and r.field.phase!="":
  return "running skitter fieldwork"
 return "patrolling arrivals"

func _skitter_status(r) -> String:
 if r.incapacitated(r.actors[2]):
  return "incapacitated"
 var ps := _phys_state_text(r,2)
 if not ps.is_empty():
  return ps
 if r.fed>0:
  return "feeding"
 if r.animal:
  return str(r.animal.state)
 return "near planter"

func entries(r) -> Array[Dictionary]:
 var list: Array[Dictionary] = []
 var pip_pos: Vector3 = r.actors[0].position-Vector3.UP*1.35
 pip_pos.y = maxf(0.0,pip_pos.y)
 list.append({"id":"pip","name":"Pip","display":"Pip","kind":"resident","role":"tracked station guide","pos":pip_pos,"status":_pip_status(r)})
 list.append({"id":"anya","name":"Anya","display":"Anya","kind":"resident","role":"field biologist","pos":r.actors[1].position,"status":_anya_status(r)})
 var sk_pos: Vector3 = Vector3(r.actors[2].position.x,0.0,r.actors[2].position.z)
 list.append({"id":"skitter","name":"Skitter","display":"the skitter","kind":"creature","role":"juvenile six-legged creature","pos":sk_pos,"status":_skitter_status(r)})
 if r.game.has_node("WindowGarden"):
  var keepers = r.game.get_node("WindowGarden").keepers.keepers
  var gname := _gravity_label(r)
  for k in keepers:
   if r.game.has_method("gravity_index_at"):
    gname = GRAV_LABELS[clampi(r.game.gravity_index_at(k.actor.global_position),0,3)]
   var kpos: Vector3 = r.to_local(k.actor.global_position)
   kpos.y = 0.0
   var kid: String = str(k.label).to_lower()
   var kstatus: String = "%s, soil %d%%" % [str(k.task),roundi(float(k.moisture)*100.0)]
   if k.phys!=null and k.phys.mode!=0:
    kstatus = k.phys.mode_label(k.actor.position,gname)+", "+kstatus
   list.append({
    "id":kid,
    "name":str(k.label),
    "display":str(k.label),
    "kind":"creature",
    "role":"Window Garden keeper skitter",
    "pos":kpos,
    "status":kstatus
   })
 for p in PLACES:
  list.append({
   "id":str(p["id"]),
   "name":str(p["name"]),
   "display":str(p["display"]),
   "kind":"place",
   "role":str(p["role"]),
   "pos":p["pos"],
   "status":"landmark"
  })
 return list

func _actor_pos(all_entries: Array[Dictionary], actor_id: String) -> Vector3:
 for e in all_entries:
  if e["id"]==actor_id:
   return e["pos"]
 return Vector3.ZERO

func neighborhood(r, actor_id: String, radius_m: float = -1.0) -> Array[Dictionary]:
 var effective := neighborhood_radius if radius_m<0.0 else radius_m
 var all_entries := entries(r)
 var origin := _actor_pos(all_entries,actor_id)
 var out: Array[Dictionary] = []
 for e in all_entries:
  if e["id"]==actor_id:
   continue
  var dist := origin.distance_to(e["pos"])
  if dist<=effective:
   var copy := e.duplicate()
   copy["distance_m"] = snappedf(dist,0.1)
   out.append(copy)
 return out

func neighborhood_ids(r, actor_id: String, radius_m: float = -1.0) -> Array[String]:
 var ids: Array[String] = []
 for e in neighborhood(r,actor_id,radius_m):
  ids.append(str(e["id"]))
 return ids

func find_target(r, actor_id: String, target_id: String, radius_m: float = -1.0) -> Dictionary:
 for e in neighborhood(r,actor_id,radius_m):
  if e["id"]==target_id:
   return e
 return {}

func target_name(r, target_id: String) -> String:
 match target_id:
  "pip": return "Pip"
  "anya": return "Anya"
  "skitter": return "the skitter"
  "dew": return "Dew"
  "moss": return "Moss"
 for p in PLACES:
  if str(p["id"])==target_id:
   return str(p["display"])
 if r!=null and r.game.has_node("WindowGarden"):
  for k in r.game.get_node("WindowGarden").keepers.keepers:
   if str(k.label).to_lower()==target_id:
    return str(k.label)
 return target_id

func describe_live_state(r, actor_id: String) -> String:
 var gi: int = clampi(r.game.gravity_index,0,3)
 var actor_idx: int = 0 if actor_id=="pip" else 1
 if r.game.has_method("gravity_index_at"):
  gi = clampi(r.game.gravity_index_at(r.actors[actor_idx].global_position),0,3)
 var g_name: String = GRAV_LABELS[gi]
 var g_val: float = float(r.game.G[gi])
 var idx := 0 if actor_id=="pip" else 1
 var actor_node: Node3D = r.actors[idx]
 var down: bool = r.incapacitated(actor_node)
 var state_txt := "incapacitated" if down else "grounded on deck"
 var spd := 0.0
 if not down and r.phys.size()>idx and r.phys[idx]!=null:
  var p = r.phys[idx]
  state_txt = p.mode_label(actor_node.position,g_name)
  spd = p.est_vel.length() if p.mode==0 else p.vel.length()
 var task_txt := "incapacitated" if down else "patrolling"
 if idx==0:
  if r.guiding:
   task_txt = "guiding visitor to "+target_name(r,r.pip_target_id)
  elif r.returning:
   task_txt = "returning to dock"
  elif r.pip.task!="":
   task_txt = "waiting ("+r.pip.task+")"
 else:
  if r.anya_guiding:
   task_txt = "guiding visitor to "+target_name(r,r.anya_target_id)
  elif r.anya_returning:
   task_txt = "returning to arrivals"
  elif r.anya_task!="":
   task_txt = "waiting ("+r.anya_task+")"
  elif r.standalone_studying or (r.bridge and r.bridge.studying):
   task_txt = "studying skitter"
 var vpos: Vector3 = r.to_local(r.game.pilot.global_position)
 var vdist: float = r.actors[idx].position.distance_to(vpos)
 var vstate := "floating in zero gravity" if (gi==3 and not r.game.boots) else "standing on deck"
 if r.game.held!=null:
  vstate += ", carrying an object"
 if down:
  task_txt = "incapacitated"
 var caps := ""
 if idx==0:
  caps = "Capabilities: You can ONLY escort to a listed neighborhood target (assign_pip), announce the next gravity change, or cancel an escort. You CANNOT spin, move in circles, dance, jump, flip, or change gravity. Never claim or roleplay doing an action you cannot perform."
 else:
  caps = "Capabilities: You can ONLY start a skitter gravity study (observe), walk the visitor to a listed neighborhood target (lead_to), or cancel an escort (cancel_guide). You CANNOT spin, move in circles, dance, flip, or change gravity. Never claim or roleplay doing an action you cannot perform."
 var live_lines := [
  "CURRENT LIVE STATE (overrides all older memories and prior turns):",
  "- Gravity: %s (%.2f m/s²)" % [g_name,g_val],
  "- Your physical state: %s, speed %.2f m/s" % [state_txt,spd],
  "- Your current task: %s" % task_txt,
  "- Visitor: %.1f m away, %s" % [vdist,vstate],
  caps,
  "Speak naturally in 1-2 short spoken sentences only — never copy, echo, or append raw status lines or bullet labels."
 ]
 if r.remote>=0:
  live_lines.insert(1,"- Conversation: via radio (remote)")
 return "\n".join(live_lines)

func describe_neighborhood(r, actor_id: String, radius_m: float = -1.0) -> String:
 var items := neighborhood(r,actor_id,radius_m)
 if items.is_empty():
  return ""
 var lines: Array[String] = ["In your neighborhood (you can guide the visitor to any of these):"]
 for e in items:
  var extra := ", "+str(e["status"]) if e["kind"]!="place" else ""
  lines.append("- %s (id: %s): %s, %.1f m away%s." % [str(e["name"]),str(e["id"]),str(e["role"]),float(e["distance_m"]),extra])
 return "\n".join(lines)

func _nearest_hub(pos: Vector3) -> int:
 var indices: Array = ([16,17,18,19] if pos.x>18.0 else [8,9,10]) if pos.y>2.0 else ([12,13,20,14,15] if pos.x>21.0 else [0,1,2,3,4,5,6,7,11])
 var best: int = int(indices[0])
 var best_d := INF
 for idx in indices:
  var i: int = int(idx)
  var d: float = pos.distance_to(HUBS[i])
  if d<best_d:
   best_d = d
   best = i
 return best

func _dijkstra(from_idx: int, to_idx: int, doors = null) -> Array[int]:
 var n := HUBS.size()
 var dist: Array[float] = []
 var prev: Array[int] = []
 var used: Array[bool] = []
 for i in n:
  dist.append(INF)
  prev.append(-1)
  used.append(false)
 dist[from_idx] = 0.0
 for _step in n:
  var u := -1
  var best := INF
  for i in n:
   if not used[i] and dist[i]<best:
    best = dist[i]
    u = i
  if u<0 or u==to_idx:
   break
  used[u] = true
  for edge in EDGES:
   var a: int = edge[0]
   var b: int = edge[1]
   var v := b if a==u else (a if b==u else -1)
   if v<0 or used[v]:
    continue
   var key := "%d:%d"%[mini(a,b),maxi(a,b)]
   if doors!=null and EDGE_DOORS.has(key) and not doors.is_passable(EDGE_DOORS[key]):
    continue
   var w: float = HUBS[u].distance_to(HUBS[v])
   if dist[u]+w<dist[v]:
    dist[v] = dist[u]+w
    prev[v] = u
 if dist[to_idx] == INF:
  return []
 var path: Array[int] = []
 var cur := to_idx
 while cur>=0:
  path.push_front(cur)
  if cur==from_idx:
   break
  cur = prev[cur]
 return path

# `goal` is always floor-level. Pip's 1.35 m hover offset is added to route points here.
func plan_route(start: Vector3, goal: Vector3, actor_idx: int, target_kind: String, doors = null) -> Array[Vector3]:
 if HUBS.is_empty():
  return []
 var floor_start := Vector3(start.x,start.y-(1.35 if actor_idx==0 else 0.0),start.z)
 floor_start.y = 4.0 if floor_start.y>2.0 else 0.0
 var s_hub := _nearest_hub(floor_start)
 var g_hub := _nearest_hub(goal)
 var hub_ids := _dijkstra(s_hub,g_hub,doors)
 if hub_ids.is_empty():
  return []
 var raw: Array[Vector3] = []
 for i in hub_ids.size():
  var id := hub_ids[i]
  var pt: Vector3 = HUBS[id]
  if actor_idx==0:
   pt += Vector3.UP*1.35
   if id in [6,7,8]:
    pt += Vector3.UP*0.65
   # Add Pip's pre-land edge clearance when crossing top of stairs.
   if i>0 and ((hub_ids[i-1]==8 and id==9) or (hub_ids[i-1]==9 and id==8)):
    if hub_ids[i-1]==8:
     raw.append(Vector3(11.0,6.0,-6.7))
    else:
     raw.append(Vector3(11.0,6.0,-6.7))
  raw.append(pt)
 var final_pt := goal
 if target_kind in ["resident","creature"]:
  var last_hub: Vector3 = HUBS[g_hub]
  if goal.distance_to(last_hub)>=0.1:
   final_pt = goal.move_toward(last_hub,1.8)
  else:
   final_pt = last_hub
  final_pt.y = goal.y
  final_pt.x = clampf(final_pt.x,-15.5,45.5)
  final_pt.z = clampf(final_pt.z,-13.0,11.5)
 if actor_idx==0:
  final_pt += Vector3.UP*1.35
 raw.append(final_pt)
 var clean: Array[Vector3] = []
 for pt in raw:
  if clean.is_empty() or clean[-1].distance_to(pt)>=0.15:
   clean.append(pt)
 return clean
