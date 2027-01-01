extends RefCounted

# Single source of truth for neighborhood awareness.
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
