extends RefCounted

# One short-lived working memory per observer. All points use atrium coordinates.
var action := "routine"
var source := Vector3.ZERO
var goal := Vector3.ZERO
var expires := -1.0
var next_scan := 0.0
var target: Node3D
var alarm_until := -1.0
var trail: Array[Vector3] = []
var temperament
var heard_at := -10.0
var last_bolt := 0
var evidence := {}

func _init(profile = null):
 temperament = profile if profile else preload("res://disposition.gd").new()

# A companion can influence the route only while actually visible.
func companion(raid, role: String, eye: Vector3, forward: Vector3) -> Node3D:
 if temperament.attachment<=0 or role not in ["anya","skitter"]:
  return null
 var other: Node3D = raid.residents.actors[2 if role=="anya" else 1]
 var point: Vector3 = other.position+Vector3.UP*(1.0 if role=="skitter" else 0.0)
 if eye.distance_to(point)>9 or forward.dot(eye.direction_to(point))<.15:
  return null
 return other if raid.ray(eye,point).is_empty() else null

func actor_height(role: String) -> float:
 match role:
  "pip": return 1.35
  "anya": return 0.0
  _: return .35

func decide(raid, actor: Node3D, role: String, lane := Vector2.ZERO):
 var now: float = raid.elapsed
 if now < next_scan:
  return
 next_scan = now+.16
 temperament.settle(raid.residents.clock)
 var pos: Vector3 = raid.to_local(actor.global_position)
 var eye := pos+Vector3.UP*(1.48 if role=="anya" else 0.0)
 var forward: Vector3 = raid.global_basis.inverse()*(-actor.global_basis.z)
 var armed: bool = role=="pip" and now>=raid.jammed_until
 var sight := 18.0 if role=="pip" else (13.0 if role=="anya" else 8.0)
 target = null
 var best := sight
 var excl: Array[RID] = []
 if actor is CollisionObject3D:
  excl.append((actor as CollisionObject3D).get_rid())
 for alien in raid.attackers:
  var distance := eye.distance_to(alien.position)
  if distance>best or forward.dot(eye.direction_to(alien.position))<.15:
   continue
  if raid.ray(eye,alien.position,7,excl).get("collider")==alien:
   target = alien
   best = distance
 var shot_atten := 1.0
 if raid.game.get("doors"):
  shot_atten = raid.game.doors.sound_attenuation(raid.to_global(raid.sound_origin),actor.global_position)
 if now-raid.last_shot<.22 and eye.distance_to(raid.sound_origin)<20.0*shot_atten:
  if heard_at!=raid.last_shot:
   heard_at = raid.last_shot
   temperament.stress = minf(1,temperament.stress+.035*shot_atten)
  alarm_until = now+3.5
  if not target:
   source = raid.sound_origin
   expires = now+2
 if target:
  source = target.position
  expires = now+1.7
 # A bolt on a crossing trajectory matters more than the nearest shooter.
 var incoming := Vector3.ZERO
 for bolt in raid.bolts:
  var velocity: Vector3 = raid.bolts[bolt]
  var eta: float = (eye-bolt.position).dot(velocity)/velocity.length_squared()
  if eta>0 and eta<.75 and (bolt.position+velocity*eta).distance_to(eye)<.95 and raid.ray(eye,bolt.position,5,excl).is_empty():
   if last_bolt!=bolt.get_instance_id():
    last_bolt = bolt.get_instance_id()
    temperament.scare(raid.residents.clock,pos,.32)
   incoming = velocity.normalized()
   source = bolt.position
   alarm_until = now+3
   expires = now+1.5
   break
 if is_instance_valid(raid.game.recorder):
  evidence = {"seen":is_instance_valid(target),"heard":now-heard_at<.22,"incoming":incoming!=Vector3.ZERO,
   "source":str(source) if now<=expires else null,"flight_m":temperament.flight_distance(),
   "defend_m":temperament.defence_distance() if armed else null,"alarm":now<=alarm_until}
 if now>expires:
  action = "routine"
  return
 if now>alarm_until and pos.distance_to(source)>temperament.flight_distance():
  action = "watch"
  return
 if armed and target and incoming==Vector3.ZERO and best>temperament.defence_distance():
  action = "defend"
  return
 var low := Vector3.UP*(.88 if role=="anya" else 0.0)
 var covered: bool = not raid.ray(pos+low,source,5,excl).is_empty()
 if covered and incoming==Vector3.ZERO and (not target or best>=4.0):
  action = "hide"
  return
 # Compare reachable positions against staying put. A solid barrier is
 # worth more than extra distance. Keepers move along their own rails.
 var friend := companion(raid,role,eye,forward) if incoming==Vector3.ZERO else null
 var caution: float = temperament.caution+temperament.stress
 if not evidence.is_empty():
  evidence["companion"] = friend!=null
  evidence["hold_score"] = .35
 var score := .35
 action = "duck" if role=="anya" else "freeze"
 goal = pos
 var options: Array[Vector3] = []
 if lane!=Vector2.ZERO:
  for z in [lane.x,lane.y]:
   var point := actor.position
   point.z = z
   options.append(raid.to_local(actor.get_parent().to_global(point)))
 else:
  for i in 12:
   var direction := Vector3.FORWARD.rotated(Vector3.UP,i*TAU/12)
   options.append(pos+direction*2.4)
 for point in options:
  var direction := pos.direction_to(point)
  var height := Vector3.UP*(.5 if role=="anya" else 0.0)
  if direction.is_zero_approx() or not raid.ray(pos+height,point+height+direction*.36,5,excl).is_empty():
   continue
  var floor_hit: Dictionary = raid.ray(point+Vector3.UP*.15,point-Vector3.UP*1.65,1,excl)
  if floor_hit.is_empty() or absf(raid.to_local(floor_hit.position).y-(pos.y-actor_height(role)))>.28:
   continue
  var separation := point.distance_to(source)-pos.distance_to(source)
  var value := separation*(.7+caution)
  # Avoid the last location associated with danger, especially after a near miss.
  value -= temperament.danger_weight*maxf(0,4-point.distance_to(temperament.danger_at))
  var approach := 0.0
  if friend and point.distance_to(source)>2.5:
   var gain := pos.distance_to(friend.position)-maxf(1.4,point.distance_to(friend.position))
   approach = gain*temperament.attachment*2.1*(1-.85*temperament.stress)
   value += approach
  var barrier: bool = not raid.ray(point+low,source,5,excl).is_empty()
  if barrier:
   value += 4+3*caution
  if incoming!=Vector3.ZERO:
   value += 5*(1-absf(direction.dot(incoming)))
  if value>score:
   if not evidence.is_empty():
    evidence["choice"] = {"goal":str(point),"total":value,"attachment":approach,
     "cover":4+3*caution if barrier else 0,"distance":separation*(.7+caution),
     "avoidance":-temperament.danger_weight*maxf(0,4-point.distance_to(temperament.danger_at)),
     "dodge":5*(1-absf(direction.dot(incoming))) if incoming!=Vector3.ZERO else 0}
   score = value
   goal = point
   action = "dodge" if incoming!=Vector3.ZERO else "flee"
   if approach>1 and approach>separation:
    action = "regroup"

func move(raid, actor: Node3D, speed: float, dt: float) -> float:
 var pos: Vector3 = raid.to_local(actor.global_position)
 if action not in ["dodge","flee","regroup"]:
  if action in ["watch","defend"]:
   raid.residents.face(actor,source)
  return 0
 var step := pos.move_toward(goal,speed*dt)
 var index: int = raid.residents.actors.find(actor)
 var role: String = ["pip","anya","skitter"][index] if index>=0 and index<3 else ""
 var offset := Vector3.UP*(.5 if role=="anya" else 0.0)
 var excl: Array[RID] = []
 if actor is CollisionObject3D:
  excl.append((actor as CollisionObject3D).get_rid())
 if raid.ray(pos+offset,step+offset+pos.direction_to(goal)*.3,5,excl):
  next_scan = 0
  return 0
 if actor==raid.residents.actors[1] and (trail.is_empty() or trail[-1].distance_to(pos)>.55):
  trail.append(pos)
 raid.residents.face(actor,goal)
 if actor is RigidBody3D and actor.has_meta("physics_actor"):
  var pa = actor.get_meta("physics_actor")
  var g_idx: int = clampi(raid.game.gravity_index_at(actor.global_position) if raid.game.has_method("gravity_index_at") else raid.game.gravity_index, 0, 3)
  var g_val: float = float(raid.game.G[g_idx])
  var dir_to := (goal - pos)
  dir_to.y = 0.0
  var dir_n := dir_to.normalized() if dir_to.length_squared() > 0.0001 else Vector3.ZERO
  pa.drive_grounded(dir_n * speed, dt, g_val, role == "pip", actor.position.y)
  return Vector2(pa.vel.x, pa.vel.z).length() * dt
 actor.global_position = raid.to_global(step)
 return pos.distance_to(step)
