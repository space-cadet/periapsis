extends Node3D

# All positions in this node use the residents' atrium coordinates.
const MaterialBody := preload("res://material_body.gd")
const ARCHETYPE_ORDER := ["flanker","marksman","prowler"]
const PLASMA := Color("ff3768")
const SHELL := Color("452661")
const PULSE := Color("36faff")
var residents
var game
var spawned := 0
var attackers := {}
var bolts := {}
var elapsed := 0.0
var shield := 6
var next_pulse := 2.8
var jammed_until := 0.0
var last_shot := -10.0
var sound_origin := Vector3.ZERO
var minds := {}
var prop_positions := {}
var prop_hit_at := {}
var attacker_meshes: Array = []
var archetype_meshes := {}
var last_gravity := 0
var rift_positions: Array[Vector3] = []

func vitality():
 return game.get("vitality") if game!=null else null

func actor_down(actor: Node3D) -> bool:
 var service = vitality()
 return service!=null and service.down(actor)

func mind(actor: Node3D):
 if not minds.has(actor):
  minds[actor] = preload("res://threat_response.gd").new(residents.disposition(actor))
 return minds[actor]

func describe_choices() -> String:
 var lines := PackedStringArray()
 for actor in minds:
  var i: int = residents.actors.find(actor)
  var label: String = ["Pip","Anya","Juvenile"][i] if i>=0 else str(actor.name)
  var choice = minds[actor]
  lines.append("%s    %s    stress %d%%"%[label,choice.action,roundi(choice.temperament.stress*100)])
 for alien in attackers:
  var state: Dictionary = attackers[alien]
  lines.append("Alien %d (%s)    %s"%[state.index+1,state.mind.archetype,state.mind.action])
 return "\n"+"\n".join(lines)

func _extract_scene_meshes(scene: Node) -> Array:
 var entries: Array = []
 if not scene:
  return entries
 var turn := Transform3D(Basis(Vector3.UP,PI),Vector3.ZERO)
 for node in scene.find_children("*","MeshInstance3D",true,false):
  var mi := node as MeshInstance3D
  if not mi or not mi.mesh:
   continue
  var rel := Transform3D.IDENTITY
  var cur: Node = mi
  while cur and cur!=scene:
   if cur is Node3D:
    rel = (cur as Node3D).transform*rel
   cur = cur.get_parent()
  entries.append({"mesh":mi.mesh,"transform":turn*rel,"material":mi.material_override})
 scene.free()
 return entries

func _load_attacker_meshes():
 var art = preload("res://art_model.gd")
 attacker_meshes = _extract_scene_meshes(art.load_scene("breach_attacker"))
 for kind in ARCHETYPE_ORDER:
  var entries := _extract_scene_meshes(art.load_scene("breach_attacker_"+kind))
  if not entries.is_empty():
   archetype_meshes[kind] = entries
 var hunter_entries := _extract_scene_meshes(art.load_scene("organic_hunter"))
 if not hunter_entries.is_empty():
  archetype_meshes["hunter"] = hunter_entries

func _ready():
 add_to_group(&"material_actor")
 residents = get_parent()
 game = residents.game
 last_gravity = game.gravity_index
 rift_positions = choose_rift_positions()
 _load_attacker_meshes()
 for i in rift_positions.size():
  var ring := MeshInstance3D.new()
  var torus := TorusMesh.new()
  torus.inner_radius = .89
  torus.outer_radius = 1.0
  ring.mesh = torus
  var mat := StandardMaterial3D.new()
  mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
  mat.albedo_color = PLASMA
  ring.material_override = mat
  add_child(ring)
  ring.position = rift_positions[i]
  ring.rotation.x = PI/2
  ring.scale = Vector3.ONE*.01
  var tween := ring.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
  tween.tween_interval(i*.25)
  tween.tween_property(ring,"scale",Vector3.ONE,.45)
  tween.tween_callback(spawn.bind(i))
  tween.tween_property(ring,"scale",Vector3.ONE*.01,.45)
  tween.tween_callback(ring.queue_free)

func choose_rift_positions() -> Array[Vector3]:
 var result: Array[Vector3] = []
 if not is_instance_valid(game) or not is_instance_valid(game.pilot):
  return result
 var pilot_at: Vector3 = to_local(game.pilot.global_position)
 var deck_y := 4.0 if pilot_at.y>3.0 else 0.0
 var y := deck_y+1.65
 # Pick clear points around the visitor so a breach opened in the East Wing
 # starts there instead of sending every attacker to the central plaza.
 for radius in [5.5,7.5,9.5]:
  for step in 12:
   if result.size()>=3:
    return result
   var angle := TAU*float(step)/12.0+float(result.size())*0.72
   var candidate := pilot_at+Vector3(cos(angle)*radius,y-pilot_at.y,sin(angle)*radius)
   if candidate.x< -17.5 or candidate.x>64.0 or candidate.z< -12.5 or candidate.z>39.0:
    continue
   if not ray(pilot_at+Vector3.UP*1.0,candidate,1).is_empty():
    continue
   var clear := true
   for previous in result:
    if previous.distance_to(candidate)<3.5:
     clear = false
     break
   if clear:
    result.append(candidate)
 if result.size()<3:
  for step in 24:
   if result.size()>=3:
    break
   var angle := TAU*float(step)/24.0
   var fallback := pilot_at+Vector3(cos(angle)*3.4,y-pilot_at.y,sin(angle)*3.4)
   fallback.x = clampf(fallback.x,-17.5,64.0)
   fallback.z = clampf(fallback.z,-12.5,39.0)
   var clear := true
   for previous in result:
    if previous.distance_to(fallback)<3.5:
     clear = false
     break
   if clear:
    result.append(fallback)
 return result

func spawn(i: int):
 if not is_inside_tree() or game.get("breach")!=self or i<0 or i>=rift_positions.size():
  return
 spawned += 1
 var alien := RigidBody3D.new()
 MaterialBody.configure_rigid(alien, MaterialBody.KIND_ROBOT, "Attacker", 45.0, {
  "layer": MaterialBody.LAYER_HOSTILE,
  "mask": MaterialBody.MASK_ALL,
  "weldable": false,
  "manage_damp": false,
  "no_zero_g_kick": true,
  "max_contacts": 6,
 })
 alien.can_sleep = false
 alien.axis_lock_angular_x = true
 alien.axis_lock_angular_y = true
 alien.axis_lock_angular_z = true
 alien.add_to_group(&"autonomous_actor")
 add_child(alien)
 alien.position = rift_positions[i]
 alien.rotation.y = PI
 var col := CollisionShape3D.new()
 col.shape = SphereShape3D.new()
 col.shape.radius = .63
 alien.add_child(col)
 var fx = game.drill
 var kind: String = ARCHETYPE_ORDER[i%ARCHETYPE_ORDER.size()]
 var mesh_list: Array = archetype_meshes.get(kind, attacker_meshes)
 var eye
 if not mesh_list.is_empty():
  for entry in mesh_list:
   var mi := MeshInstance3D.new()
   mi.mesh = entry.mesh
   mi.transform = entry.transform
   if entry.material:
    mi.material_override = entry.material
   alien.add_child(mi)
  var eye_z := -0.34 if kind=="prowler" else (-0.28 if kind=="flanker" else -0.25)
  var eye_y := 0.54 if kind=="marksman" else 0.34
  var eye_col := Color("ff9428") if kind=="prowler" else (Color("2aeaff") if kind=="marksman" else PLASMA)
  eye = fx.orb(alien,Vector3(0,eye_y,eye_z),Vector3(.22,.16,.08),eye_col)
 else:
  fx.orb(alien,Vector3.ZERO,Vector3(1.05,1.32,.88),SHELL,false)
  eye = fx.orb(alien,Vector3(0,.11,-.41),Vector3(.57,.39,.18),PLASMA)
  fx.orb(alien,Vector3(0,.11,-.51),Vector3(.1,.32,.05),Color.WHITE)
  for side in [-1,1]:
   for j in 3:
    var fin = fx.orb(alien,Vector3(side*(.46+j*.075),.37-j*.37,.12),Vector3(.19,.83,.31),Color("9866bd"),false)
    fin.rotation.z = side*(-.55+j*.55)
   game.part(alien,Vector3(.29*side,-.55,0),Vector3(.07,.67,.09),PLASMA,true).rotation.z = side*.35
 var ai = preload("res://intruder_mind.gd").new(kind,i)
 attackers[alien] = {"hp":4,"index":i,"fire":elapsed+1.4+i*.55,"eye":eye,"mind":ai,"vel":Vector3.ZERO,"prev_vel":Vector3.ZERO,"stun_until":0.0,"hit_cd":{}}
 fx.sound("blast",alien.global_position,-13)
 fx.sparks(alien.global_position,Vector3.UP,10,PLASMA)

func emit_sound(world_pos: Vector3, radius: float, kind := "shot"):
 var local_pos := to_local(world_pos)
 if kind in ["shot","pulse"]:
  last_shot = elapsed
  sound_origin = local_pos
 for alien in attackers:
  if is_instance_valid(alien):
   var atten := 1.0
   if game.get("doors"):
    atten = game.doors.sound_attenuation(world_pos,alien.global_position)
   attackers[alien].mind.hear(local_pos,radius*atten,kind,elapsed,alien.position)

func damage(alien, amount: float, cause := "Pip pulse"):
 if not attackers.has(alien):
  return
 var state: Dictionary = attackers[alien]
 state.hp -= amount
 game.drill.sparks(alien.global_position,Vector3.UP,7,PULSE)
 if state.hp<=0:
  var death_pos: Vector3 = alien.global_position
  game.drill.sound("blast",death_pos,-8)
  attackers.erase(alien)
  alien.collision_layer = 0
  alien.queue_free()
  if game.get("supplies"):
   game.supplies.on_alien_defeated(death_pos)
  if attackers.is_empty() and spawned==rift_positions.size():
   game.end_breach("Atrium clear")

func ray(a: Vector3,b: Vector3,mask := 5,exclude: Array[RID] = []) -> Dictionary:
 var query := PhysicsRayQueryParameters3D.create(to_global(a),to_global(b),mask,exclude)
 return get_world_3d().direct_space_state.intersect_ray(query)

func actor_targets(include_pilot := true) -> Array[Dictionary]:
 var out: Array[Dictionary] = []
 if include_pilot and is_instance_valid(game.pilot) and not actor_down(game.pilot):
  out.append({"actor":game.pilot,"kind":"actor","label":"Pilot","center":to_local(game.pilot.global_position+Vector3.UP*.92),"radius":.43})
 for i in residents.actors.size():
  var actor: Node3D = residents.actors[i]
  if not is_instance_valid(actor) or actor_down(actor):
   continue
  var label: String = ["Pip","Anya","Juvenile"][i]
  for volume in game.resident_hit_volumes(actor,i):
   out.append({"actor":actor,"kind":"actor","label":label,"center":to_local(volume.center),"radius":volume.radius})
 var garden = game.get_node_or_null("WindowGarden")
 var keeper_group = garden.get("keepers") if garden!=null else null
 if keeper_group!=null:
  for keeper in keeper_group.keepers:
   var actor: Node3D = keeper.actor
   if not is_instance_valid(actor) or actor_down(actor):
    continue
   out.append({"actor":actor,"kind":"actor","label":keeper.label,"center":to_local(actor.global_position+Vector3.UP*.18),"radius":.25})
 return out

func closest_segment_target(start: Vector3,end: Vector3,hit: Dictionary,include_actors := true,include_aliens := false,include_pilot := true) -> Dictionary:
 var delta := end-start
 var length := delta.length()
 if length<.001:
  return {}
 var direction := delta/length
 var best := {}
 var best_along := INF
 if include_actors:
  for target in actor_targets(include_pilot):
   var offset: Vector3 = start-target.center
   var along := offset.dot(direction)
   var radius: float = target.radius
   var c := offset.length_squared()-radius*radius
   var entry := 0.0
   if c>0.0:
    var discriminant := along*along-c
    if discriminant<0.0:
     continue
    entry = -along-sqrt(discriminant)
    if entry<0.0 or entry>length:
     continue
   if entry>length:
    continue
   if entry<best_along:
    best_along = entry
    best = target.duplicate()
    best["point"] = start+direction*entry
    best["entry"] = entry
 if include_pilot and hit and hit.get("collider")==game.pilot and not actor_down(game.pilot):
  var pilot_entry := minf(length,to_local(hit.position).distance_to(start))
  if pilot_entry<best_along:
   best = {"actor":game.pilot,"kind":"actor","label":"Pilot","point":end,"entry":pilot_entry}
   best_along = pilot_entry
 if include_aliens:
  var collider = hit.get("collider")
  if attackers.has(collider):
   var alien_entry := minf(length,to_local(hit.position).distance_to(start))
   if alien_entry<best_along:
    best = {"actor":collider,"kind":"alien","label":"Alien","point":end,"entry":alien_entry}
 return best

func hurt_actor(actor: Node3D,amount: float,cause: String):
 var service = vitality()
 if service==null or actor_down(actor):
  return
 service.damage(actor,amount,cause)
 if actor!=game.pilot:
  residents.disposition(actor).scare(residents.clock,residents.to_local(actor.global_position),.4,"shot" if cause in ["rifle fire","secondary fire"] else "danger")
 if actor==residents.actors[0]:
  jammed_until = elapsed+1.7

func resolve_bolt_segment(start: Vector3,end: Vector3,hit: Dictionary) -> Dictionary:
 var target := closest_segment_target(start,end,hit,true,false)
 if target.is_empty():
  return {}
 var actor: Node3D = target.actor
 var position: Vector3 = target.get("point",end)
 if actor==game.pilot:
  shield -= 1
  hurt_actor(actor,8.0,"alien bolt")
  game.info("Plasma hit   /   Shield %d"%shield)
  if shield<=0:
   game.end_breach("Shield down · breach lost")
   return {"kind":"end"}
 else:
  hurt_actor(actor,8.0,"alien bolt")
 game.drill.sparks(to_global(position),Vector3.UP,4,PLASMA)
 return target

func player_shot(hit: Dictionary,direction: Vector3):
 var start := to_local(game.head.global_position)
 var end := to_local(hit.position) if hit else to_local(game.head.global_position+direction.normalized()*50.0)
 var target := closest_segment_target(start,end,hit,true,true,false)
 if target.is_empty():
  return
 var wspec: Dictionary = game.active_weapon_spec(game.slot) if game.has_method("active_weapon_spec") else {}
 var alien_dmg := float(wspec.get("dmg_alien", 2.0 if game.slot==0 else 1.0))
 var imp_ns := float(wspec.get("impulse_ns", MaterialBody.weapon_impulse(game.slot)))
 var cause := "rifle fire" if game.slot==0 else "secondary fire"
 if target.kind=="alien":
  if attackers.has(target.actor):
   attackers[target.actor].mind.on_damaged((global_basis.inverse()*direction).normalized(),elapsed,target.actor.position,game.gravity_index)
  damage(target.actor,alien_dmg,cause)
  if is_instance_valid(target.actor) and attackers.has(target.actor) and target.actor is RigidBody3D:
   var rb_al: RigidBody3D = target.actor
   rb_al.sleeping = false
   rb_al.apply_impulse(direction.normalized() * imp_ns, to_global(target.point) - rb_al.global_position)
   attackers[rb_al]["stun_until"] = maxf(float(attackers[rb_al].get("stun_until", 0.0)), elapsed + 0.14)
  var station = game.get("station")
  if station!=null:
   station.stats.hits += 1
 else:
  game.apply_resident_shot(target.actor,to_global(target.point),direction)

func actor_node_for(info: Dictionary) -> Node3D:
 var node = info.get("node")
 return node if is_instance_valid(node) and node is Node3D else null

func body_info_for(collider: Node) -> Dictionary:
 if collider != null and attackers.has(collider) and is_instance_valid(collider):
  var st: Dictionary = attackers[collider]
  return {"group": "breach", "index": int(st.get("index", 0)), "node": collider, "kind": "robot", "mass_kg": 45.0, "label": "Attacker"}
 return {}

func apply_world_impulse(collider: Node, world_impulse: Vector3, _world_pos: Vector3) -> Dictionary:
 if not attackers.has(collider) or not is_instance_valid(collider):
  return {"applied": false}
 var state: Dictionary = attackers[collider]
 var local_imp := (global_basis.inverse() * world_impulse)
 var dv := local_imp / 45.0
 if collider is RigidBody3D:
  var rb := collider as RigidBody3D
  rb.sleeping = false
  rb.linear_velocity = (rb.linear_velocity + world_impulse / maxf(rb.mass, 1.0)).limit_length(9.0)
  state["vel"] = global_basis.inverse() * rb.linear_velocity
  state["prev_vel"] = rb.linear_velocity
 else:
  var cur_vel: Vector3 = state.get("vel", Vector3.ZERO)
  state["vel"] = (cur_vel + dv).limit_length(9.0)
 state["stun_until"] = maxf(float(state.get("stun_until", 0.0)), elapsed + clampf(dv.length() * 0.25, 0.25, 1.1))
 if dv.length_squared() > 0.001:
  state.mind.on_damaged(dv.normalized(), elapsed, (collider as Node3D).position, game.gravity_index)
 if world_impulse.length() > 35.0:
  damage(collider, clampf(world_impulse.length() * 0.03, 0.6, 4.0), "impact")
 return {"applied": true, "kind": "robot", "mass_kg": 45.0, "label": "Attacker"}

func check_prop_impacts():
 for prop in game.props:
  if not is_instance_valid(prop) or not prop is RigidBody3D or prop.contact_monitor:
   continue
  var here := to_local(prop.global_position)
  var before: Vector3 = prop_positions.get(prop,here)
  prop_positions[prop] = here
  var speed: float = prop.linear_velocity.length()
  if speed<7.5 or before.distance_squared_to(here)<.0001:
   continue
  var nearest = null
  var nearest_along := INF
  for alien in attackers:
   var point: Vector3 = alien.position
   var near := Geometry3D.get_closest_point_to_segment(point,before,here)
   if near.distance_to(point)<.88:
    var along := before.distance_to(near)
    if along<nearest_along:
     nearest = alien
     nearest_along = along
  if nearest==null or elapsed-float(prop_hit_at.get(prop,-10.0))<.6:
   continue
  prop_hit_at[prop] = elapsed
  var incoming: Vector3 = (global_basis.inverse()*prop.linear_velocity.normalized()).normalized()
  if attackers.has(nearest):
   attackers[nearest].mind.on_damaged(incoming,elapsed,nearest.position,game.gravity_index)
   var knock_target: Vector3 = attackers[nearest].mind._clamp_room(nearest.position+incoming*.65,game.gravity_index)
   if ray(nearest.position,knock_target,1).is_empty():
    nearest.position = knock_target
  emit_sound(prop.global_position,14.0,"impact")
  var impact: float = clampf(prop.mass*speed*.018,1.0,4.0)
  damage(nearest,impact,"fast prop impact")

func pace(g: int) -> float:
 return [1.0,.9,.75,0.0][g]

func respond():
 var pip: Node3D = residents.actors[0]
 var choice = mind(pip)
 if actor_down(pip) or choice.action!="defend" or residents.phys[0].mode!=0 or elapsed<maxf(next_pulse,jammed_until):
  return
 var alien = choice.target
 var excl: Array[RID] = []
 if pip is CollisionObject3D:
  excl.append((pip as CollisionObject3D).get_rid())
 if not is_instance_valid(alien) or not attackers.has(alien) or ray(pip.position,alien.position,7,excl).get("collider")!=alien:
  return
 next_pulse = elapsed+2.6
 var delta: Vector3 = alien.position-pip.position
 var beam = game.part(self,pip.position+delta*.5,Vector3(.045,.045,delta.length()),PULSE,true)
 beam.look_at(alien.global_position)
 game.drill.fade(beam,.18)
 game.drill.sound("shot",pip.global_position,-14)
 emit_sound(pip.global_position,20.0,"pulse")
 damage(alien,1)

func _line_blocked_by_sibling(shooter: Node3D, aim_point: Vector3) -> bool:
 for other in attackers:
  if other==shooter or not is_instance_valid(other):
   continue
  var near := Geometry3D.get_closest_point_to_segment(other.position,shooter.position,aim_point)
  if near.distance_to(other.position)<.70:
   return true
 return false

func update(dt: float):
 elapsed += dt
 if game.gravity_index!=last_gravity:
  last_gravity = game.gravity_index
  for alien in attackers:
   attackers[alien].mind.hover_wobble = 0.65
 check_prop_impacts()
 if game.get("breach")!=self:
  return
 for alien in attackers.keys():
  if not attackers.has(alien) or not is_instance_valid(alien):
   continue
  var state: Dictionary = attackers[alien]
  var ai = state.mind
  if alien is RigidBody3D:
   var rb_a := alien as RigidBody3D
   var prev_v: Vector3 = state.get("prev_vel", rb_a.linear_velocity)
   var dv_w := rb_a.linear_velocity - prev_v
   var hit_cd: Dictionary = state.get("hit_cd", {})
   for key in hit_cd.keys():
    var rem := float(hit_cd[key]) - dt
    if rem <= 0.0: hit_cd.erase(key)
    else: hit_cd[key] = rem
   if rb_a.contact_monitor and dv_w.length() >= 0.45:
    for col in rb_a.get_colliding_bodies():
     if not (col is RigidBody3D) or attackers.has(col):
      continue
     var cid := col.get_instance_id()
     if hit_cd.has(cid):
      continue
     var col_m := maxf(0.1, (col as RigidBody3D).mass)
     var v_close := dv_w.length() * (rb_a.mass + col_m) / maxf(1.12 * col_m, 0.01)
     if v_close >= 4.5:
      hit_cd[cid] = 0.55
      var incoming_local: Vector3 = (global_basis.inverse() * (-dv_w)).normalized()
      ai.on_damaged(incoming_local, elapsed, rb_a.position, game.gravity_index)
      state["stun_until"] = maxf(float(state.get("stun_until", 0.0)), elapsed + 0.55)
      emit_sound(col.global_position, 14.0, "impact")
      damage(rb_a, clampf(col_m * v_close * 0.018, 1.0, 4.0), "fast prop impact")
      break
   if not attackers.has(alien) or not is_instance_valid(alien):
    continue
   state["prev_vel"] = rb_a.linear_velocity
   state["vel"] = global_basis.inverse() * rb_a.linear_velocity
   state["hit_cd"] = hit_cd
   ai.decide(self,alien,elapsed)
   var auth := 0.20 if elapsed < float(state.get("stun_until", 0.0)) else 1.0
   ai.step(self,alien,dt,game.gravity_index,auth)
  else:
   var vel: Vector3 = state.get("vel", Vector3.ZERO)
   if vel.length_squared() > 0.0025:
    var step_to: Vector3 = alien.position + vel * dt
    var wall_hit := ray(alien.position, step_to, 1)
    if not wall_hit.is_empty():
     var n_local: Vector3 = (global_basis.inverse() * wall_hit.normal).normalized()
     vel = vel.bounce(n_local) * 0.45
    else:
     alien.position = step_to
    vel *= exp(-dt * 2.4)
    state["vel"] = vel
   ai.decide(self,alien,elapsed)
   if elapsed >= float(state.get("stun_until", 0.0)):
    ai.step(self,alien,dt,game.gravity_index)
  var engaging: bool = ai.action=="engage" and is_instance_valid(ai.target)
  var base_eye: Vector3 = Vector3(.22,.16,.08) if not attacker_meshes.is_empty() else Vector3(.57,.39,.18)
  if engaging and state.fire-elapsed<.45:
   state.eye.scale = Vector3(base_eye.x*1.36,base_eye.y*1.72,base_eye.z)
  else:
   state.eye.scale = base_eye
  if engaging and elapsed>=state.fire:
   var lead: float = clampf(alien.position.distance_to(ai.target_pos)/10.0,0.0,1.2)*0.35
   var aim_point: Vector3 = ai.target_pos+ai.target_vel*lead
   var shot_hit: Dictionary = ray(alien.position,aim_point,1)
   if (not shot_hit.is_empty() and shot_hit.get("collider")!=ai.target) or _line_blocked_by_sibling(alien,aim_point):
    continue
   var aim: Vector3 = alien.position.direction_to(aim_point)
   state.fire = elapsed+float(ai.cfg.cadence)
   var bolt = game.drill.orb(self,alien.position,Vector3(.22,.22,.22),PLASMA)
   bolts[bolt] = aim*10
   emit_sound(alien.global_position,22.0,"shot")
   game.drill.sound("shot",alien.global_position,-12)
 for bolt in bolts.keys():
  var start: Vector3 = bolt.position
  var end: Vector3 = start+bolts[bolt]*dt
  var hit := ray(start,end)
  if hit:
   end = to_local(hit.position)
  var struck := resolve_bolt_segment(start,end,hit)
  if struck.get("kind")=="end":
   return
  if hit.is_empty() and struck.is_empty() and end.x> -22.0 and end.x<68.0 and end.z> -18.0 and end.z<45.0 and end.y> -2.0 and end.y<18.0:
   bolt.position = end
   continue
  if struck.is_empty():
   game.drill.sparks(to_global(end),Vector3.UP,4,PLASMA)
  bolts.erase(bolt)
  bolt.queue_free()
 respond()
