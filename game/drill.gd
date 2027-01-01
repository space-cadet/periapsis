extends Node3D

# Separate flight lanes keep the drones clear of the gantry and crane.
const MaterialBody := preload("res://material_body.gd")
const LANES := [Vector3(0,1.9,5),Vector3(-3,2.7,3),Vector3(3,3.8,4),
 Vector3(-1,3.6,-1),Vector3(3,2.2,-4),Vector3(-4,4.2,-7)]
const HOT := Color("ff651d")
const ARC := Color("77eeff")
var game
var bots := {}
var shots := 0
var hits := 0
var elapsed := 0.0
var clock := 0.0
var counter := Label.new()
var result := Label.new()
var result_timer := 0.0
var impact_marks: Array[Node3D] = []
var sounds := {}
var drone_meshes: Array = []

func _load_drone_meshes():
 var scene := preload("res://art_model.gd").load_scene("drill_drone")
 if not scene:
  return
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
  drone_meshes.append({"mesh":mi.mesh,"transform":turn*rel,"material":mi.material_override})
 scene.free()

func _ready():
 game = get_parent()
 _load_drone_meshes()
 for key in ["shot","clang","blast","motor"]:
  sounds[key] = synth(key)
 for label in [counter,result]:
  add_child(label)
  label.add_theme_constant_override("outline_size",6)
  label.add_theme_color_override("font_color",Color("ffcc83"))
 counter.position = Vector2(26,110)
 counter.add_theme_font_size_override("font_size",19)
 result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
 result.add_theme_font_size_override("font_size",26)
 for i in LANES.size():
  spawn(i)

func orb(parent: Node3D, at: Vector3, size: Vector3, tint: Color, glow := true):
 var node := MeshInstance3D.new()
 var mesh := SphereMesh.new()
 mesh.radial_segments = 12
 mesh.rings = 6
 node.mesh = mesh
 var mat := StandardMaterial3D.new()
 mat.albedo_color = tint
 if glow:
  mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
  mat.albedo_color = tint*2.4
  mat.albedo_color.a = 1
 else:
  mat.metallic = .55
 node.material_override = mat
 parent.add_child(node)
 node.position = at
 node.scale = size
 return node

func set_active(on: bool):
 set_physics_process(on)
 for bot in bots:
  if is_instance_valid(bot) and bot is RigidBody3D:
   var rb := bot as RigidBody3D
   rb.freeze = not on
   if on:
    rb.sleeping = false

func spawn(i: int):
 var bot := RigidBody3D.new()
 MaterialBody.configure_rigid(bot, MaterialBody.KIND_ROBOT, "Drill Drone", 12.0, {
  "layer": MaterialBody.LAYER_HOSTILE,
  "mask": MaterialBody.MASK_ALL,
  "weldable": false,
  "manage_damp": false,
  "no_zero_g_kick": true,
 })
 bot.can_sleep = false
 bot.axis_lock_angular_x = true
 bot.axis_lock_angular_y = true
 bot.axis_lock_angular_z = true
 bot.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
 bot.freeze = not is_physics_processing()
 add_child(bot)
 bot.position = LANES[i]
 var shape := CollisionShape3D.new()
 var sphere := SphereShape3D.new()
 sphere.radius = .285
 shape.shape = sphere
 bot.add_child(shape)
 var eye
 if not drone_meshes.is_empty():
  for entry in drone_meshes:
   var mi := MeshInstance3D.new()
   mi.mesh = entry.mesh
   mi.transform = entry.transform
   if entry.material:
    mi.material_override = entry.material
   bot.add_child(mi)
  eye = orb(bot,Vector3(0,0,-.205),Vector3(.13,.13,.04),HOT)
 else:
  orb(bot,Vector3.ZERO,Vector3(.53,.48,.48),game.DARK,false)
  orb(bot,Vector3(0,0,-.17),Vector3(.36,.36,.19),game.STEEL,false)
  eye = orb(bot,Vector3(0,0,-.24),Vector3(.235,.235,.085),HOT)
  orb(bot,Vector3(0,0,-.281),Vector3(.088,.088,.018),Color.WHITE)
  for side in [-1,1]:
   game.part(bot,Vector3(.223*side,0,0),Vector3(.105,.29,.27),game.STEEL).rotation.z = side*.21
   game.part(bot,Vector3(.225*side,.07,-.14),Vector3(.088,.035,.02),HOT,true)
   orb(bot,Vector3(.2*side,-.17,0),Vector3(.055,.108,.055),ARC)
 bots[bot] = { "index":i, "hp":3, "eye":eye, "dodge":0.0, "next":0.0, "offset":0.0, "stun_until":0.0 }

func _physics_process(dt):
 clock += dt
 if shots and not bots.is_empty():
  elapsed += dt
 if result_timer>0.0:
  result_timer -= dt
  if result_timer<=0.0:
   result.text = ""
 counter.text = "DRONES   %d / 6     %.1f s    %s"%[bots.size(),elapsed,("CLEAR (%d/%d)"%[hits,shots]) if (bots.is_empty() and shots>0) else ("Fire to start" if not shots else "")]
 var g_idx: int = clampi(game.gravity_index, 0, 3)
 var g_val: float = float(game.G[g_idx])
 var default_g := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
 for bot in bots:
  var b: Dictionary = bots[bot]
  var t: float = clock+b.index*1.72
  if clock>b.next:
   b.next = clock+randf_range(1.7,4.2)
   b.offset = randf_range(-.85,.85)
   if shots:
    sound("motor",bot.position,-21)
  b.dodge = move_toward(b.dodge,0,dt*1.4)
  var target: Vector3 = LANES[b.index]+Vector3(b.offset+b.dodge+.19*sin(t),.22*sin(1.6*t),.33*cos(t))
  if bot is RigidBody3D:
   var rb := bot as RigidBody3D
   rb.freeze = false
   rb.sleeping = false
   rb.gravity_scale = g_val / maxf(default_g, 0.001)
   var auth := 0.25 if clock < float(b.get("stun_until", 0.0)) else (0.72 if b.hp == 1 else 1.0)
   var f_hover := Vector3.UP * (rb.mass * g_val * auth)
   var f_nav := (rb.mass * ((target - rb.position) * 18.0 - rb.linear_velocity * 5.2) * auth).limit_length(rb.mass * 28.0 * auth)
   rb.apply_central_force(f_hover + f_nav)
  else:
   bot.position = bot.position.lerp(target,1-exp(-dt*3.2))
  var to_eye: Vector3 = game.head.global_position-bot.position
  if to_eye.cross(Vector3.UP).length_squared()>.0001:
   bot.look_at(game.head.global_position)
  bot.rotate_z(.12*sin(t*2) if b.hp>1 else .65*sin(t*7))
  b.eye.visible = b.hp==3 or sin(t*26)>-.6
  if b.hp==1 and randf()<dt*4:
   sparks(bot.position+bot.basis.x*.26,Vector3.UP,3,ARC)

func _impact_mark(at: Vector3, normal: Vector3):
 for i in range(impact_marks.size()-1,-1,-1):
  if not is_instance_valid(impact_marks[i]):
   impact_marks.remove_at(i)
 while impact_marks.size()>=16:
  var old: Node3D = impact_marks.pop_front()
  if is_instance_valid(old):
   old.queue_free()
 var mark := Node3D.new()
 add_child(mark)
 mark.position = at
 var up := Vector3.RIGHT if absf(normal.y)>.98 else Vector3.UP
 mark.look_at(at+normal,up)
 game.part(mark,Vector3.ZERO,Vector3(.14,.14,.006),Color("12161c"))
 var ember: MeshInstance3D = game.part(mark,Vector3(0,0,-.004),Vector3(.065,.065,.008),Color("ff9e38"),true)
 impact_marks.append(mark)
 var tween := mark.create_tween()
 tween.tween_property(ember,"scale",Vector3.ONE*.01,.65)
 tween.tween_interval(3.35)
 tween.tween_property(mark,"scale",Vector3.ONE*.01,.25)
 tween.tween_callback(mark.queue_free)

func shoot(hit: Dictionary, direction: Vector3, effects_only := false):
 var muzzle: Vector3 = game.equipment.to_global(Vector3(0,.016,-.46) if game.slot==0 else Vector3(0,.032,-.15))
 var end: Vector3 = hit.get("position",game.head.global_position+direction*50)
 sound("shot",muzzle,-6)
 flash(muzzle,2.8,.075)
 var flare = orb(self,muzzle+direction*.1,Vector3(.095,.095,.34),Color("ffce72"))
 flare.basis = game.head.global_basis.scaled_local(flare.scale)
 fade(flare,.06)
 var path := end-muzzle
 if path.length()>.05:
  var trace = game.part(self,muzzle+path*.5,Vector3(.014,.014,path.length()),Color("ffcf71"),true)
  trace.look_at(end,Vector3.RIGHT if absf(path.normalized().y)>.98 else Vector3.UP)
  fade(trace,.085)
 if hit:
  var surface_pos: Vector3 = end+hit.normal*.02
  sparks(surface_pos,hit.normal,16,HOT)
  flash(end+hit.normal*.08,2.4,.10)
  var puff = orb(self,surface_pos,Vector3.ONE*.15,Color("ffd980"))
  fade(puff,.11)
  var hit_body = hit.get("collider")
  if hit_body is StaticBody3D and not bots.has(hit_body) and (not game.get("breach") or not game.breach.attackers.has(hit_body)):
   _impact_mark(end+hit.normal*.008,hit.normal)
  sound("clang",end,-9)
 if effects_only:
  return
 if not bots.is_empty():
  shots += 1
 var victim = hit.get("collider")
 for bot in bots:
  if bot!=victim and Geometry3D.get_closest_point_to_segment(bot.position,game.head.global_position,end).distance_to(bot.position)<.86:
   bots[bot].dodge = [-1,1].pick_random()
 if not bots.has(victim):
  return
 hits += 1
 var b: Dictionary = bots[victim]
 var local: Vector3 = victim.to_local(end)
 var critical := local.z<0 and Vector2(local.x,local.y).length()<.118
 b.hp -= 3 if critical else 1
 game.info("OPTIC   /   KILL" if critical else ("DESTROYED" if b.hp<=0 else "HIT   /   %d remaining"%b.hp))
 if b.hp>0:
  if victim is RigidBody3D:
   var vrb := victim as RigidBody3D
   vrb.sleeping = false
   vrb.apply_impulse(direction.normalized() * MaterialBody.weapon_impulse(game.slot), end - vrb.global_position)
   b["stun_until"] = clock + 0.16
  sparks(end,hit.normal,7,ARC)
  return
 bots.erase(victim)
 victim.collision_layer = 0
 victim.queue_free()
 explode(victim.position)
 if bots.is_empty():
  display_result()

func display_result():
  result.text = "BAY CLEAR     /     %.2f s\n%d hits   •   %d shots   •   %.0f%% accuracy\n%s"%[elapsed,hits,shots,100.0*hits/shots,"MORE → ACTIONS → RESTART" if game.touch_mode else "T   /   RESTART"]
  result.size.x = get_viewport().get_visible_rect().size.x
  result.position.y = 175
  result_timer = 6.0

func fade(node: Node3D, duration: float):
 var tween := node.create_tween()
 tween.tween_property(node,"scale",node.scale*.01,duration)
 tween.tween_callback(node.queue_free)

func flash(at: Vector3, radius: float, duration: float):
 var light := OmniLight3D.new()
 add_child(light)
 light.position = at
 light.light_color = Color("ffab55")
 light.omni_range = radius
 light.light_energy = radius*3
 var tween := light.create_tween()
 tween.tween_property(light,"light_energy",0.0,duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
 tween.tween_callback(light.queue_free)

func sparks(at: Vector3, normal: Vector3, count: int, tint: Color):
 var spray := CPUParticles3D.new()
 spray.amount = count
 spray.one_shot = true
 spray.explosiveness = 1
 spray.lifetime = .48
 spray.direction = normal
 spray.spread = 180 if count>10 else 78
 spray.initial_velocity_min = 2
 spray.initial_velocity_max = 8
 spray.gravity = Vector3.DOWN*float(game.G[game.gravity_index])
 spray.mesh = BoxMesh.new()
 spray.mesh.size = Vector3(.024,.12,.024)
 spray.particle_flag_align_y = true
 var mat := StandardMaterial3D.new()
 mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
 mat.albedo_color = tint
 spray.mesh.material = mat
 spray.finished.connect(spray.queue_free)
 add_child(spray)
 spray.position = at
 spray.emitting = true

func explode(at: Vector3):
 sound("blast",at,0)
 flash(at,6,.42)
 sparks(at,Vector3.UP,55,HOT)
 sparks(at,Vector3.UP,23,ARC)
 for i in 7:
  var axis := Vector3.RIGHT.rotated(Vector3.UP,i*2.4)+Vector3.UP*randf_range(-1,1)
  var ball = orb(self,at+axis*.14,Vector3.ONE*.15,Color("ffb644") if i else Color.WHITE)
  var tween := ball.create_tween()
  tween.tween_property(ball,"scale",Vector3.ONE*randf_range(.52,.98),.085)
  tween.parallel().tween_property(ball,"position",at+axis*.45,.13)
  tween.tween_property(ball,"scale",Vector3.ONE*.01,.21)
  tween.tween_callback(ball.queue_free)
  var smoke = orb(self,at,Vector3.ONE*.1,Color("485261"),false)
  smoke.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
  var puff := smoke.create_tween().set_parallel()
  puff.tween_property(smoke,"position",at+axis*.85+Vector3.UP*.38,1.1)
  puff.tween_property(smoke,"scale",Vector3.ONE*1.2,1.1)
  puff.tween_property(smoke.material_override,"albedo_color:a",0.0,1.1)
  puff.chain().tween_callback(smoke.queue_free)
  var shard := RigidBody3D.new()
  shard.collision_layer = 0
  shard.gravity_scale = game.G[game.gravity_index]/9.81
  shard.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
  shard.physics_material_override = PhysicsMaterial.new()
  shard.physics_material_override.bounce = .55
  var collider := CollisionShape3D.new()
  collider.shape = BoxShape3D.new()
  collider.shape.size = Vector3(.095,.045,.14)
  shard.add_child(collider)
  game.part(shard,Vector3.ZERO,collider.shape.size,game.STEEL)
  add_child(shard)
  shard.position = at
  shard.linear_velocity = axis*randf_range(2,5)
  shard.angular_velocity = axis.cross(Vector3.UP)*12
  shard.create_tween().tween_interval(4).finished.connect(shard.queue_free)
 for body in game.cargo:
  var delta: Vector3 = body.position-at
  if delta.length()<2.5:
   body.apply_central_impulse(delta.normalized()*5*(2.5-delta.length()))

# Short mono samples, generated once per round. Pitch variation is per voice.
func synth(key: String) -> AudioStreamWAV:
 var clip := AudioStreamWAV.new()
 clip.mix_rate = 22050
 clip.format = AudioStreamWAV.FORMAT_16_BITS
 var data := PackedByteArray()
 var length: float = {"shot":.48,"blast":1.45,"clang":.38,"motor":.32}[key]
 data.resize(int(length*clip.mix_rate)*2)
 var low := 0.0
 for i in int(data.size()/2):
  var t := float(i)/clip.mix_rate
  var noise := randf_range(-1,1)
  low = lerpf(low,noise,.085)
  var sample := 0.0
  match key:
   "shot": sample = noise*exp(-65*t)+.72*sin(TAU*(86*t-1.6*exp(-110*t)))*exp(-23*t)+low*exp(-8*t)
   "blast": sample = noise*exp(-24*t)+3.6*low*exp(-3.7*t)+.65*sin(TAU*(42*t-3*exp(-20*t)))*exp(-6*t)
   "clang": sample = noise*exp(-100*t)+(.42*sin(10933*t)+.27*sin(17341*t)+.21*sin(6541*t))*exp(-14*t)
   "motor": sample = sin(TAU*(440*t+340*t*t))*sin(PI*t/length)*.33
  data.encode_s16(i*2,int(30000*tanh(sample)*minf(1,(length-t)*60)))
 clip.data = data
 return clip

func sound(key: String, at: Vector3, db: float):
 if key=="motor" and not counter.visible:
  return
 if game.get("soundscape"):
  if not game.soundscape.levels.Combat:
   return
  db += game.soundscape.gain("Combat")
 var voice := AudioStreamPlayer3D.new()
 voice.stream = sounds[key]
 voice.volume_db = db
 voice.unit_size = 5
 voice.pitch_scale = randf_range(.91,1.08)
 voice.finished.connect(voice.queue_free)
 add_child(voice)
 voice.position = at
 voice.play()
