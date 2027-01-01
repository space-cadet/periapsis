extends Node

signal hurt(actor: Node3D, amount: float, cause: String)

const MAX_HEALTH := 100.0
const LANDING_THRESHOLD := 5.4
const PROP_IMPACT_THRESHOLD := 4.5
const NONPLAYER_RECOVERY_DELAY := 7.0
const Phys := preload("res://physics_actor.gd")
const MaterialBody := preload("res://material_body.gd")

var game
var health_by_id := {}
var recovery_at := {}
var contact_until := {}
var previous_prop_velocity := {}
var elapsed := 0.0
var airborne := false
var peak_fall_speed := 0.0
var previous_phys_mode := {}
var actors_by_id := {}
var forced_down_pose := {}

func _sync_rigid_monitors():
 if not is_inside_tree():
  return
 for node in get_tree().get_nodes_in_group(MaterialBody.GROUP_RIGID):
  if not is_instance_valid(node) or not (node is RigidBody3D):
   continue
  var rb := node as RigidBody3D
  if not rb.body_entered.is_connected(_body_entered.bind(rb)):
   rb.max_contacts_reported = maxi(rb.max_contacts_reported,4)
   rb.contact_monitor = true
   rb.body_entered.connect(_body_entered.bind(rb))
  previous_prop_velocity[rb.get_instance_id()] = rb.linear_velocity

func _ready():
 game = get_parent()
 _sync_rigid_monitors()
 _refresh_physics_modes()

func _process_pilot(dt: float):
 var pilot: CharacterBody3D = game.pilot
 var gravity: int = clampi(game.gravity_index,0,3)
 if gravity==3:
  airborne = false
  peak_fall_speed = 0.0
  return
 var grounded := pilot.is_on_floor()
 if not grounded:
  airborne = true
  peak_fall_speed = maxf(peak_fall_speed,maxf(0.0,-pilot.velocity.y))
 elif airborne:
  if peak_fall_speed>=LANDING_THRESHOLD:
   damage(pilot,clampf((peak_fall_speed-LANDING_THRESHOLD)*7.0,4.0,48.0),"hard landing")
  airborne = false
  peak_fall_speed = 0.0

func actor_key(actor: Node3D) -> String:
 if not is_instance_valid(actor):
  return ""
 if actor==game.pilot:
  return "pilot"
 if game.residents:
  var index: int = game.residents.actors.find(actor)
  if index>=0:
   return "resident%d" % index
  var cidx: int = game.residents.crew_actors.find(actor)
  if cidx>=0:
   return "crew%d" % cidx
 var garden = game.get_node_or_null("WindowGarden")
 if garden and garden.keepers:
  for i in garden.keepers.keepers.size():
   if garden.keepers.keepers[i].actor==actor:
    return "keeper%d" % i
 return ""

func _actor_from_key(key: String) -> Node3D:
 if key=="pilot":
  return game.pilot
 if key.begins_with("resident") and game.residents:
  var resident_index := key.trim_prefix("resident").to_int()
  if resident_index>=0 and resident_index<game.residents.actors.size():
   return game.residents.actors[resident_index]
 if key.begins_with("crew") and game.residents:
  var crew_index := key.trim_prefix("crew").to_int()
  if crew_index>=0 and crew_index<game.residents.crew_actors.size():
   return game.residents.crew_actors[crew_index]
 if key.begins_with("keeper"):
  var garden = game.get_node_or_null("WindowGarden")
  if garden and garden.keepers:
   var keeper_index := key.trim_prefix("keeper").to_int()
   if keeper_index>=0 and keeper_index<garden.keepers.keepers.size():
    return garden.keepers.keepers[keeper_index].actor
 return null

func _health_id(actor: Node3D) -> int:
 return actor.get_instance_id() if is_instance_valid(actor) else 0

func health(actor: Node3D) -> float:
 var id := _health_id(actor)
 if id==0:
  return 0.0
 return float(health_by_id.get(id,MAX_HEALTH))

func down(actor: Node3D) -> bool:
 return is_instance_valid(actor) and health(actor)<=0.0

func damage(actor: Node3D, amount: float, cause: String):
 if not is_instance_valid(actor) or not is_finite(amount) or amount<=0.0:
  return
 var old := health(actor)
 if old<=0.0:
  return
 var next := maxf(0.0,old-amount)
 var taken := old-next
 if taken<=0.0:
  return
 var id := actor.get_instance_id()
 actors_by_id[id] = actor
 health_by_id[id] = next
 if next<=0.0 and actor!=game.pilot:
  recovery_at[id] = elapsed+NONPLAYER_RECOVERY_DELAY
 hurt.emit(actor,taken,cause)

func heal(actor: Node3D, amount: float):
 if not is_instance_valid(actor) or not is_finite(amount) or amount<=0.0:
  return
 var id := actor.get_instance_id()
 actors_by_id[id] = actor
 var old := health(actor)
 var next := minf(MAX_HEALTH,old+amount)
 health_by_id[id] = next
 if next>0.0:
  recovery_at.erase(id)
  if old<=0.0:
   _release_incapacitation(actor)

func recover(actor: Node3D):
 if not is_instance_valid(actor):
  return
 var id := actor.get_instance_id()
 actors_by_id[id] = actor
 health_by_id[id] = MAX_HEALTH
 recovery_at.erase(id)
 _release_incapacitation(actor)
 if actor==game.pilot:
  _respawn_pilot()

func _release_incapacitation(actor: Node3D):
 var id := actor.get_instance_id()
 forced_down_pose.erase(id)
 var physics = _physics_for(actor)
 if physics:
  physics.reset_grounded(actor.position,clampi(game.gravity_index,0,3))
  if physics and game.gravity_index==3:
   # reset_grounded records the current gravity, so step() would otherwise miss
   # the transition that puts a recovered actor back into free flight.
   physics.on_gravity_changed(actor,0,3)
 if actor==game.pilot:
  airborne = false
  peak_fall_speed = 0.0
  game.pilot.velocity = Vector3.ZERO

func _respawn_pilot():
 var pilot: CharacterBody3D = game.pilot
 pilot.position = game.DOCK*Vector3(0,0.05,13)
 pilot.rotation = Vector3(0,PI,0)
 pilot.velocity = Vector3.ZERO
 game.reset_posture_and_traversal()
 game.boots = true
 game.head.rotation = Vector3.ZERO
 airborne = false
 peak_fall_speed = 0.0

func snapshot() -> Dictionary:
 var data := {}
 var pilot: Node3D = game.pilot
 data["pilot"] = _record(pilot)
 if game.residents:
  for i in game.residents.actors.size():
   data["resident%d" % i] = _record(game.residents.actors[i])
  for i in game.residents.crew_actors.size():
   data["crew%d" % i] = _record(game.residents.crew_actors[i])
 var garden = game.get_node_or_null("WindowGarden")
 if garden and garden.keepers:
  for i in garden.keepers.keepers.size():
   data["keeper%d" % i] = _record(garden.keepers.keepers[i].actor)
 return data

func _record(actor: Node3D) -> Dictionary:
 return {"health":health(actor),"down":down(actor)}

func restore(data: Dictionary):
 var previously_down := []
 if is_instance_valid(game.pilot) and down(game.pilot):
  previously_down.append(game.pilot)
 if game.residents:
  for actor in game.residents.actors:
   if down(actor):
    previously_down.append(actor)
  for actor in game.residents.crew_actors:
   if down(actor):
    previously_down.append(actor)
 var old_garden = game.get_node_or_null("WindowGarden")
 if old_garden and old_garden.keepers:
  for keeper in old_garden.keepers.keepers:
   if down(keeper.actor):
    previously_down.append(keeper.actor)
 health_by_id.clear()
 recovery_at.clear()
 contact_until.clear()
 previous_phys_mode.clear()
 actors_by_id.clear()
 forced_down_pose.clear()
 airborne = false
 peak_fall_speed = 0.0
 previous_prop_velocity.clear()
 _sync_rigid_monitors()
 if data.is_empty():
  for actor in previously_down:
   _release_incapacitation(actor)
  _refresh_physics_modes()
  return
 for key in data:
  if not data[key] is Dictionary or not data[key].has("health"):
   continue
  var actor := _actor_from_key(str(key))
  if not is_instance_valid(actor):
   continue
  var amount: Variant = data[key]["health"]
  if not (amount is float or amount is int) or not is_finite(float(amount)):
   continue
  var id := actor.get_instance_id()
  actors_by_id[id] = actor
  health_by_id[id] = clampf(float(amount),0.0,MAX_HEALTH)
  if health_by_id[id]<=0.0 and actor!=game.pilot:
   recovery_at[id] = elapsed+NONPLAYER_RECOVERY_DELAY
  else:
   recovery_at.erase(id)
 for actor in previously_down:
  if not down(actor):
   _release_incapacitation(actor)
 _refresh_physics_modes()

func _physics_for(actor: Node3D):
 if game.residents:
  var index: int = game.residents.actors.find(actor)
  if index>=0 and index<game.residents.phys.size():
   return game.residents.phys[index]
  var cidx: int = game.residents.crew_actors.find(actor)
  if cidx>=0 and cidx<game.residents.crew_phys.size():
   return game.residents.crew_phys[cidx]
 var garden = game.get_node_or_null("WindowGarden")
 if garden and garden.keepers:
  for keeper in garden.keepers.keepers:
   if keeper.actor==actor:
    return keeper.phys
 return null

func _refresh_physics_modes():
 if game.residents:
  for i in game.residents.actors.size():
   _track_phys(game.residents.actors[i],game.residents.phys[i])
  for i in game.residents.crew_actors.size():
   _track_phys(game.residents.crew_actors[i],game.residents.crew_phys[i])
 var garden = game.get_node_or_null("WindowGarden")
 if garden and garden.keepers:
  for keeper in garden.keepers.keepers:
   _track_phys(keeper.actor,keeper.phys)

func _track_phys(actor: Node3D, physics):
 var id := actor.get_instance_id()
 actors_by_id[id] = actor
 var mode: int = physics.mode
 var previous: int = previous_phys_mode.get(id,mode)
 if previous==1 or previous==2:
  if mode==3 and float(physics.impact_speed)>=LANDING_THRESHOLD:
   damage(actor,clampf((float(physics.impact_speed)-LANDING_THRESHOLD)*7.0,3.0,42.0),"hard landing")
 previous_phys_mode[id] = mode

func _hold_incapacitated_pose(actor: Node3D, physics):
 if not down(actor):
  return
 forced_down_pose[actor.get_instance_id()] = true
 physics.mode = Phys.Mode.RECOVERING
 physics.vel = Vector3.ZERO
 physics.ang_vel = Vector3.ZERO
 physics.recover_elapsed = 0.0
 physics.recover_duration = 1000.0
 physics.recover_start_tilt = Quaternion(Vector3.RIGHT,1.35)
 physics.tilt = physics.recover_start_tilt

func _hold_down_poses():
 if game.residents:
  for i in game.residents.actors.size():
   _hold_incapacitated_pose(game.residents.actors[i],game.residents.phys[i])
  for i in game.residents.crew_actors.size():
   _hold_incapacitated_pose(game.residents.crew_actors[i],game.residents.crew_phys[i])
 var garden = game.get_node_or_null("WindowGarden")
 if garden and garden.keepers:
  for keeper in garden.keepers.keepers:
   _hold_incapacitated_pose(keeper.actor,keeper.phys)

func _body_entered(other: Node, prop: RigidBody3D):
 if not is_instance_valid(other) or not is_instance_valid(prop) or other!=game.pilot or prop==game.held:
  return
 if prop.has_meta("active_humanoid"):
  var ah = prop.get_meta("active_humanoid")
  if ah != null and is_instance_valid(ah) and bool(ah.get("is_held")):
   return
 if prop.has_meta("physics_actor"):
  var pa = prop.get_meta("physics_actor")
  if pa != null and bool(pa.is_held):
   return
 var speed_before: Vector3 = previous_prop_velocity.get(prop.get_instance_id(),Vector3.ZERO)
 var relative_speed: float = speed_before.distance_to(game.pilot.velocity)
 if relative_speed<PROP_IMPACT_THRESHOLD:
  return
 var pair := "%d:%d" % [other.get_instance_id(),prop.get_instance_id()]
 if elapsed<contact_until.get(pair,0.0):
  return
 contact_until[pair] = elapsed+0.45
 var amount := clampf((relative_speed-PROP_IMPACT_THRESHOLD)*6.0,3.0,45.0)
 damage(game.pilot,amount,"cargo impact" if game.cargo.has(prop) else "prop impact")

func _physics_process(dt: float):
 elapsed += dt
 _process_pilot(dt)
 _refresh_physics_modes()
 _hold_down_poses()
 _sync_rigid_monitors()
 for id in recovery_at.keys():
  if elapsed>=float(recovery_at[id]):
   var actor = actors_by_id.get(id)
   if is_instance_valid(actor):
    recover(actor)
    health_by_id[id] = 35.0
   else:
    recovery_at.erase(id)
