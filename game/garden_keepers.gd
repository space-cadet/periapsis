extends Node3D

# Litres. Each bed holds one litre. Vapour from both beds returns to the
# condenser, so one animal cannot draw water already carried by the other.
const Body := preload("res://skitter_body.gd")
const Phys := preload("res://physics_actor.gd")
const CAPACITY := .52
const DRY := .35
const SOURCE := 4.65
const WATER := Color("45dffb")
const STEEL := Color("263d4b")
const GRAV_SPEED := [1.0,0.92,0.85,0.62]
var reservoir := 1.1
var vapour := 0.0
var keepers: Array[Keeper] = []
var clock := 0.0
var game
var supply: MeshInstance3D

class Keeper:
 var actor: RigidBody3D
 var body := Body.new()
 var label: String
 var lane: float
 var outlet: float
 var speed: float
 var moisture: float
 var loss: float
 var water := 0.0
 var petals: Array[Node3D] = []
 var trips := 0
 var task := "rest"
 var blocked := false
 var gauge: MeshInstance3D
 var tank: MeshInstance3D
 var bead: MeshInstance3D
 var animation_dt := 0.0
 var travel := 0.0
 var phys := Phys.new()

func _ready():
 add_to_group(&"material_actor")
 game = get_parent().get_parent()
 # Two flush drinking ports share a return pipe under the deck.
 game.part(self,Vector3(-1.9,.013,SOURCE),Vector3(2.45,.01,.22),STEEL)
 supply = game.part(self,Vector3(-1.9,.021,SOURCE),Vector3(1.25,.006,.04),WATER,true)
 # Preserve a neutral copy before either body starts animating.
 var model := preload("res://art_model.gd").load_scene("skitter")
 add_keeper("Dew", -2.65, .94, .69, .19, .024, Color("ff9e32"),model.duplicate())
 add_keeper("Moss", -1.15, .39, .52, .40, .018, Color("99ed75"),model)

func add_keeper(label: String, lane: float, outlet: float, speed: float, moisture: float, loss: float, tint: Color, model: Node3D):
 var k := Keeper.new()
 keepers.append(k)
 k.label = label
 k.lane = lane
 k.outlet = outlet
 k.speed = speed
 k.moisture = moisture
 k.loss = loss
 k.phys.deck_offset = .35
 k.phys.com_height = .18
 k.phys.radius = .22
 k.phys.rest_radius = .14
 k.phys.lift_impulse = .78 if label=="Dew" else .72
 k.phys.spin_scale = 1.05
 k.phys.allow_upper_deck = true
 k.phys.seed_id = 10 + keepers.size()
 k.phys.bounds_min = Vector3(-42.6, 0.0, -2.5)
 k.phys.bounds_max = Vector3(14.4, 14.5, 82.5)
 k.phys.station_nav = game.station_nav
 k.actor = k.phys.create_body(self, label, Vector3(lane,.35,outlet+.38), "creature", label, 16.0, 0.22, 0.44, -0.13)
 k.phys.init_pos(k.actor.position,clampi(game.gravity_index,0,3))
 k.body.source = model
 k.body.deck_height = .009
 k.actor.add_child(k.body)
 k.body.time = keepers.size()*1.7

 # A dorsal cistern with two coloured retaining bands and a rising water line.
 var pack := k.body.abdomen
 game.part(pack,Vector3(0,.094,-.093),Vector3(.145,.035,.16),STEEL)
 k.tank = game.part(pack,Vector3(0,.117,-.093),Vector3(.112,.076,.125),WATER,true)
 for side in [-1,1]:
  game.part(pack,Vector3(0,.137,-.093+side*.07),Vector3(.139,.07,.017),tint)
 game.part(self,Vector3(lane,.025,SOURCE),Vector3(.29,.016,.29),tint)
 game.part(self,Vector3(lane,.037,SOURCE),Vector3(.2,.012,.2),WATER,true)
 # A ground-level inlet feeds the existing water-recovery planter.
 var height := .55 if outlet>.5 else .82
 game.part(self,Vector3(lane,height/2,outlet),Vector3(.114,height,.066),STEEL)
 game.part(self,Vector3(lane,.12,outlet+.043),Vector3(.13,.084,.052),tint)
 k.gauge = game.part(self,Vector3(lane,.26,outlet+.04),Vector3(.052,height-.2,.015),WATER,true)
 k.bead = game.part(self,Vector3.ZERO,Vector3(.036,.036,.036),WATER,true)
 k.bead.visible = false
 bloom(k)
 refresh(k)

# The canopy in the GLB is one rigid mesh. Give each root zone its own
# articulated flower at the near edge of the existing bed.
func bloom(k: Keeper):
 var stem := Vector3(k.lane,1.43,.07)
 game.part(self,stem-Vector3.UP*.29,Vector3(.017,.59,.017),Color("388457"))
 var petal := SphereMesh.new()
 petal.radial_segments = 12
 petal.rings = 6
 var pigment := StandardMaterial3D.new()
 pigment.albedo_color = Color("ff7543") if k.label=="Dew" else Color("ffe1a4")
 pigment.cull_mode = BaseMaterial3D.CULL_DISABLED
 petal.material = pigment
 for i in 7:
  var pivot := Node3D.new()
  add_child(pivot)
  pivot.position = stem
  pivot.rotation.y = i*TAU/7
  var blade := MeshInstance3D.new()
  pivot.add_child(blade)
  blade.mesh = petal
  blade.position.z = .087
  blade.scale = Vector3(.085,.035,.178)
  k.petals.append(pivot)
 var heart := MeshInstance3D.new()
 heart.mesh = SphereMesh.new()
 heart.position = stem+Vector3.UP*.017
 heart.scale = Vector3(.10,.083,.10)
 var gold := StandardMaterial3D.new()
 gold.albedo_color = Color("ffb82b")
 heart.material_override = gold
 add_child(heart)

func refresh(k: Keeper):
 for pivot in k.petals:
  pivot.rotation.x = lerpf(-1.27,-.08,smoothstep(.13,.50,k.moisture))
 var fill := k.water/CAPACITY
 k.tank.visible = fill>.001
 k.tank.scale.y = maxf(.001,fill)
 k.tank.position.y = .112+.038*fill
 k.gauge.scale.y = maxf(.002,k.moisture)
 k.gauge.position.y = .18+k.moisture*(.175 if k.outlet>.5 else .31)
 k.gauge.material_override.emission = WATER if k.moisture>DRY else Color("ff712c")
 k.gauge.material_override.albedo_color = k.gauge.material_override.emission

func actor_node_for(info: Dictionary) -> Node3D:
 if info.is_empty():
  return null
 var idx := int(info.get("index", -1))
 if idx >= 0 and idx < keepers.size():
  return keepers[idx].actor
 return null

func body_info_for(collider: Node) -> Dictionary:
 var cur: Node = collider
 while cur != null:
  if cur is Node3D:
   for i in keepers.size():
    if keepers[i].actor == cur:
     return {"group": "keepers", "index": i, "kind": "creature", "mass_kg": 16.0, "label": keepers[i].label}
  cur = cur.get_parent()
 return {}

func apply_world_impulse(collider: Node, world_impulse: Vector3, world_pos: Vector3) -> Dictionary:
 var info := body_info_for(collider)
 if info.is_empty():
  return {"applied": false}
 var k: Keeper = keepers[int(info.index)]
 var local_imp := global_basis.inverse() * world_impulse
 k.phys.apply_impulse(local_imp, float(info.mass_kg), global_basis.inverse() * (world_pos - k.actor.global_position))
 k.bead.visible = false
 k.blocked = false
 if game != null and game.get("soundscape") != null:
  game.soundscape.cue("Objects", "clank", world_pos, -10.0, 1.15)
 return {"applied": true, "kind": "creature", "mass_kg": float(info.mass_kg), "label": str(info.label)}

func _avoid_bodies() -> Array:
 var list: Array = []
 for k in keepers:
  list.append(k.actor)
 if game != null and game.get("residents") != null:
  list.append_array(game.residents.actors)
  list.append_array(game.residents.crew_actors)
 return list

func step(k: Keeper,dt: float,visitor: Vector3):
 var gmode: int = clampi(game.gravity_index,0,3)
 var g_val: float = float(game.G[gmode])
 var vitality = game.get_node_or_null("Vitality")
 var evaporated := minf(k.moisture,k.loss*dt)
 k.moisture -= evaporated
 vapour += evaporated
 if k.task=="rest" and k.moisture<=DRY:
  k.task = "collect"
 if game != null and game.get("held") == k.actor:
  k.phys.mode = Phys.Mode.FLOATING if gmode == 3 else Phys.Mode.FALLING
  k.phys.vel = Vector3.ZERO
  k.phys.prev_pos = k.actor.position
  k.bead.visible = false
  k.blocked = false
  k.body.phys_mode = k.phys.mode
  k.body.phys_tilt = k.phys.tilt
  k.body.phys_recover = 0.0
  k.body.animate(dt,0.0,false,false,true,Vector3.ZERO,gmode)
  refresh(k)
  return
 if k.phys.step(self,k.actor,dt,gmode,game.G,visitor,Vector3.ZERO,vitality):
  k.bead.visible = false
  k.blocked = false
  k.body.phys_mode = k.phys.mode
  k.body.phys_tilt = k.phys.tilt
  k.body.phys_recover = k.phys.recover_progress()
  k.body.animate(dt,0.0,false,false,k.phys.mode==Phys.Mode.FALLING,Vector3.ZERO,gmode)
  refresh(k)
  return
 k.body.phys_mode = 0
 k.body.phys_tilt = Quaternion.IDENTITY
 k.body.phys_recover = 0.0
 if vitality and vitality.down(k.actor):
  k.phys.drive_grounded(Vector3.ZERO,dt,g_val)
  k.bead.visible = false
  k.blocked = false
  k.body.phys_mode = 3
  k.body.phys_tilt = k.phys.tilt if k.phys.mode==3 else Quaternion(Vector3.RIGHT,1.35)
  k.body.phys_recover = 0.0
  k.body.animate(dt,0.0,false,false,true,Vector3.ZERO,gmode)
  refresh(k)
  return
 if game.breach:
  var choice = game.breach.mind(k.actor)
  choice.decide(game.breach,k.actor,"keeper",Vector2(k.outlet+.38,SOURCE))
  if choice.action!="routine":
   var dz := 0.0
   if choice.action in ["dodge","flee"]:
    var goal := to_local(game.breach.to_global(choice.goal))
    dz = goal.z - k.actor.position.z
    if absf(dz) > 0.08:
     k.phys.drive_grounded(Vector3(0.0,0.0,signf(dz)*k.speed*3.0*GRAV_SPEED[gmode]),dt,g_val)
     k.actor.rotation.y = PI if dz>0.0 else 0.0
    else:
     k.phys.drive_grounded(Vector3.ZERO,dt,g_val)
   else:
    k.phys.drive_grounded(Vector3.ZERO,dt,g_val)
   k.bead.visible = false
   k.body.animate(dt,Vector2(k.phys.vel.x,k.phys.vel.z).length()*dt,false,false,true,Vector3.ZERO,gmode)
   refresh(k)
   return
 var in_garden := k.actor.position.x >= -3.9 and k.actor.position.x <= 0.2 and k.actor.position.z >= 0.2 and k.actor.position.z <= 5.4 and k.actor.position.y < 1.5
 if not in_garden:
  var entry_world := to_global(Vector3(k.lane, 0.0, SOURCE - 0.35))
  var res: Dictionary = k.phys.follow_goal_world(game.station_nav, entry_world, k.speed * 1.65 * GRAV_SPEED[gmode], dt, g_val, game.doors, game.pilot, _avoid_bodies(), visitor, false, 0.0, 0.35)
  if res.steer.length_squared() > 0.01:
   k.actor.rotation.y = lerp_angle(k.actor.rotation.y, atan2(-res.steer.x, -res.steer.z), 1.0 - exp(-dt * 6.0))
  k.bead.visible = false
  k.blocked = false
  k.animation_dt += dt
  k.travel += Vector2(k.phys.vel.x, k.phys.vel.z).length() * dt
  var d_ret := visitor.distance_to(k.actor.position)
  if d_ret < 9 or k.animation_dt > .09:
   k.body.animate(k.animation_dt, k.travel, false, false, false, Vector3.ZERO, gmode)
   k.travel = 0
   k.animation_dt = 0
   refresh(k)
  return
 if not k.phys.nav_path.is_empty():
  k.phys.clear_nav()
 var old_x := k.actor.position.x
 var old := k.actor.position.z
 if absf(old_x-k.lane)>0.04:
  var dx := k.lane - old_x
  k.actor.rotation.y = PI/2 if dx>0.0 else -PI/2
  k.phys.drive_grounded(Vector3(signf(dx)*k.speed*GRAV_SPEED[gmode],0.0,0.0),dt,g_val)
  k.blocked = false
  k.bead.visible = false
  k.animation_dt += dt
  k.travel += Vector2(k.phys.vel.x,k.phys.vel.z).length()*dt
  var d_lane := visitor.distance_to(k.actor.position)
  if d_lane<9 or k.animation_dt>.09:
   k.body.animate(k.animation_dt,k.travel,false,false,false,Vector3.ZERO,gmode)
   k.travel = 0
   k.animation_dt = 0
   refresh(k)
  return
 var collecting := k.task in ["collect","fill"]
 var destination := SOURCE-.32 if collecting else k.outlet+.38
 var dz_dest := destination - old
 k.blocked = false
 var contact := false
 if absf(dz_dest) <= 0.06:
  k.actor.position.x = k.lane
  k.actor.position.z = destination
  if k.actor is RigidBody3D:
   k.actor.linear_velocity = Vector3(0.0, k.actor.linear_velocity.y, 0.0)
  k.phys.drive_grounded(Vector3.ZERO,dt,g_val)
  contact = true
 else:
  var dir_z := signf(dz_dest)
  k.actor.rotation.y = PI if collecting else 0.0
  var probe_z := old + dir_z * 0.25
  var offset := Vector2(visitor.x-k.lane,visitor.z-probe_z)
  k.blocked = absf(visitor.y)<1.1 and offset.length()<.85 and (visitor.z-old)*dir_z>0
  if k.blocked:
   k.phys.drive_grounded(Vector3.ZERO,dt,g_val)
  else:
   var lane_corr := clampf((k.lane - k.actor.position.x) * 4.0, -0.5, 0.5)
   k.phys.drive_grounded(Vector3(lane_corr, 0.0, dir_z * k.speed * GRAV_SPEED[gmode]), dt, g_val)
 var transfer := 0.0
 if contact and k.task=="collect":
  k.task = "fill"
 elif contact and k.task=="deliver":
  k.task = "water"
 if contact and k.task=="fill":
  transfer = minf(.22*dt,minf(reservoir,CAPACITY-k.water))
  reservoir -= transfer
  k.water += transfer
  if k.water>=CAPACITY-.00001:
   k.task = "deliver"
 elif contact and k.task=="water":
  transfer = minf(.15*dt,minf(k.water,1.0-k.moisture))
  k.water -= transfer
  k.moisture += transfer
  if k.water<=.00001:
   k.task = "rest"
   k.trips += 1
 k.bead.visible = transfer>0
 if transfer>0:
  var mouth := to_local(k.body.head.global_position)
  var port := Vector3(k.lane,.045,SOURCE) if collecting else Vector3(k.lane,.12,k.outlet+.07)
  var t := fposmod(clock*3.5,1.0)
  var u := 1-t if collecting else t
  var arc := Vector3(.03*sin(u*TAU),.045*sin(u*PI),0) if gmode==3 else Vector3.ZERO
  k.bead.position = mouth.lerp(port,u)+arc
  k.bead.scale = Vector3.ONE*(1.35 if gmode==3 else 1.0)
 k.animation_dt += dt
 k.travel += Vector2(k.phys.vel.x,k.phys.vel.z).length()*dt
 var distance := visitor.distance_to(k.actor.position)
 if distance<9 or k.animation_dt>.09:
  k.body.animate(k.animation_dt,k.travel,transfer>0,k.task=="rest",k.blocked,visitor-k.actor.position if k.blocked else Vector3.ZERO,gmode)
  k.travel = 0
  k.animation_dt = 0
  refresh(k)

func _physics_process(dt: float):
 var active: bool = game.residents!=null
 for k in keepers:
  k.actor.visible = active
  if not active:
   k.bead.visible = false
 if not active:
  return
 clock += dt
 var recovered := minf(vapour,.065*dt)
 reservoir += recovered
 vapour -= recovered
 var visitor := to_local(game.pilot.global_position)
 for k in keepers:
  step(k,dt,visitor)
 supply.scale.x = clampf(reservoir/1.1,.001,1)

func describe() -> String:
 var visitor := to_local(game.pilot.global_position)
 var closest := 3.25
 var text := ""
 for k in keepers:
  var distance := k.actor.position.distance_to(visitor)
  if distance>=closest:
   continue
  closest = distance
  var verb: String = {"collect":"Fetching water","fill":"Refilling","deliver":"Carrying water","water":"Watering roots","rest":"Resting"}[k.task]
  if k.task=="fill" and reservoir<=0:
   verb = "Waiting for condensate"
  if k.blocked:
   verb = "Waiting for a clear path"
  text = "%s · %s · %d ml aboard · Soil %d%%" % [k.label,verb,roundi(k.water*1000),roundi(k.moisture*100)]
 return text
