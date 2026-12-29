extends "res://lab.gd"

var assets := {}
var hull := StaticBody3D.new()
var push_direction := Vector3.ZERO

# Read the Blender exports directly so a fresh checkout can start without the editor.
func model(id: String, parent: Node3D):
 if not assets.has(id):
  var doc := GLTFDocument.new()
  var state := GLTFState.new()
  var raw := "res://"+id+".bytes"
  var err := doc.append_from_buffer(FileAccess.get_file_as_bytes(raw),"res://",state) if FileAccess.file_exists(raw) else doc.append_from_file("res://"+id+".glb",state)
  if err != OK:
   push_error("Could not load "+id)
   return
  var node := doc.generate_scene(state)
  parent.add_child(node)
  assets[id] = node
 else:
  parent.add_child(assets[id].duplicate())

func block(at: Vector3, size: Vector3, tilt := 0.0):
 var proxy := CollisionShape3D.new()
 var shape := BoxShape3D.new()
 shape.size = size
 proxy.shape = shape
 hull.add_child(proxy)
 proxy.position = at
 proxy.rotation.x = tilt
 return proxy

func load_item(id: String, at: Vector3, size: Vector3, kg: float) -> RigidBody3D:
 var body := RigidBody3D.new()
 body.mass = kg
 body.continuous_cd = true
 body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
 body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
 add_child(body)
 body.position = at
 var proxy := CollisionShape3D.new()
 if id=="oxygen":
  var cylinder := CylinderShape3D.new()
  cylinder.radius = size.x/2
  cylinder.height = size.y
  proxy.shape = cylinder
 else:
  var box := BoxShape3D.new()
  box.size = size
  proxy.shape = box
 body.add_child(proxy)
 model(id,body)
 cargo.append(body)
 return body

func lettering(at: Vector3, message: String, height: int, yaw := 0.0):
 var label := Label3D.new()
 add_child(label)
 label.position = at
 label.rotation.y = yaw
 label.text = message
 label.font_size = height
 label.outline_size = 0
 label.modulate = Color("ffe9bd")

func bay():
 drill = preload("res://drill.gd").new()
 add_child(drill)
 model("hold",self)
 add_child(hull)
 block(Vector3(0,-.2,0),Vector3(18,.4,28))
 block(Vector3(0,7,0),Vector3(18,.4,28))
 for side in [-1,1]:
  block(Vector3(8.7*side,3.4,0),Vector3(.85,6.8,28))
  block(Vector3(side*6,3.4,13.8),Vector3(6,6.8,.7))
  for z in range(-12,13,4):
   block(Vector3(7.36*side,5.85,z),Vector3(2.8,.56,.52))
  block(Vector3(3.25*side,6.49,0),Vector3(.68,.72,28))
  block(Vector3(.7*side,6,0),Vector3(.42,.42,28))
 block(Vector3(0,3.4,-13.8),Vector3(18,6.8,.7))
 block(Vector3(0,5.3,13.8),Vector3(6,3,.7))
 block(Vector3(0,2.7,-13.32),Vector3(5.8,5.4,.94))
 grips.append(block(Vector3(-5,1,-9),Vector3(6,2,7)))
 for i in 10:
  var h := (i+1)*RISER
  block(Vector3(-5,h/2,-.75-i*.5),Vector3(3,h,.5))
 for x in [-6.48,-3.52]:
  block(Vector3(x,1.56,-3),Vector3(.1,1.04,5.38),atan(.38))
 for z in [-11,-7]:
  grips.append(block(Vector3(-7,2.61,z),Vector3(1.4,1.22,1.2)))
 block(Vector3(2.8,1.86,-8),Vector3(9.6,.28,2.4))
 for x in [2,6.8]:
  block(Vector3(x,.87,-8),Vector3(.42,1.74,2.24))
 for z in [-9.14,-6.86]:
  for y in [2.45,3]:
   grips.append(block(Vector3(2.8,y,z),Vector3(9.6,.09,.09)))
  for x in [-1.9,0,1.9,3.8,5.7,7.5]:
   block(Vector3(x,2.5,z),Vector3(.075,1,.075))
 block(Vector3(0,5.5,2),Vector3(16,.55,.72))
 block(Vector3(4,5.16,2),Vector3(2,.72,1.25))
 block(Vector3(4,3,2),Vector3(1.65,.34,.54))
 for x in [3.47,4.53]:
  block(Vector3(x,4,2),Vector3(.07,1.85,.07))
 # A ribbed service cabinet provides a second route up the starboard side.
 grips.append(block(Vector3(7,1.85,-3),Vector3(2,3.7,3)))
 part(self,Vector3(7,1.85,-3),Vector3(2,3.7,3),DARK)
 for z in [-4.3,-1.7]:
  part(self,Vector3(5.98,1.85,z),Vector3(.1,3.7,.1),GOLD)
 for i in 10:
  part(self,Vector3(5.97,.25+i*.36,-3),Vector3(.075,.075,2.6),STEEL)
 part(self,Vector3(5.94,3.62,-3),Vector3(.04,.04,2.5),ICE,true)
 lettering(Vector3(7,2,-1.48),"SERVICE",84)
 load_item("locker",Vector3(0,.52,6),Vector3.ONE,8)
 load_item("locker",Vector3(4,.52,2),Vector3.ONE,32)
 load_item("locker",Vector3(4,1.54,2),Vector3.ONE,32)
 load_item("oxygen",Vector3(-2,.77,4),Vector3(.66,1.5,.66),16)
 load_item("oxygen",Vector3(5,.35,5),Vector3(.66,1.5,.66),16).rotation.z = PI/2
 load_item("spar",Vector3(0,.17,1),Vector3(2.6,.31,.3),12)
 load_item("locker",Vector3(6,2.52,-8),Vector3.ONE,8)
 lettering(Vector3(0,5.88,-13.29),"ASTERION    /    04",180)
 lettering(Vector3(-5,1.36,-5.45),"TRANSFER",95)
 lettering(Vector3(0,5.49,2.39),"04    /    HEAVY LIFT      •      8 000 KG",62)
 lettering(Vector3(0,4.55,13.4),"ATRIUM    /    01",166,PI)
 for s in [-1,1]:
  for z in [-10,-2,6]:
   lettering(Vector3(s*8.34,3.2,z),"C  /  %02d" % ((10-z)/4+1),150,-s*PI/2)
 var env := Environment.new()
 env.background_mode = Environment.BG_COLOR
 env.background_color = Color("162738")
 env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
 env.ambient_light_color = Color("b0c7e4")
 env.ambient_light_energy = .46
 env.tonemap_mode = Environment.TONE_MAPPER_ACES
 camera.environment = env
 for z in [-10,-3,4,11]:
  for side in [-1,1]:
   var light := OmniLight3D.new()
   add_child(light)
   light.position = Vector3(side*3.25,5.8,z)
   light.omni_range = 10
   light.light_energy = 3.8
   light.light_color = Color("ffdfa9") if side==1 else Color("b5ddff")
   light.shadow_enabled = z==4 and side==1
 var beacon := OmniLight3D.new()
 add_child(beacon)
 beacon.position = Vector3(0,3,-11)
 beacon.light_color = Color("43ffd0")
 beacon.light_energy = 3
 beacon.omni_range = 5

func hands_busy() -> bool:
 return climb_face!=null or not path.is_empty() or gripping

func fire():
 if not hands_busy():
  super.fire()

func _unhandled_input(event):
 if event is InputEventKey and event.pressed and not event.echo:
  if event.keycode==KEY_Q and not (gravity_index_at(pilot.global_position)==3 and not boots):
   grip_requested = true
  if event.keycode==KEY_SPACE and not held:
   reach_requested = true
  if event.keycode==KEY_E and hands_busy():
   return
 super._unhandled_input(event)

func look(delta: Vector2):
 if orbit:
  super.look(delta)
 elif held and Input.is_key_pressed(KEY_SHIFT):
  var axis := head.global_basis * Vector3(delta.y,delta.x,0)
  held.angular_velocity = (held.angular_velocity + axis*.035).limit_length(3)
 elif gravity_index_at(pilot.global_position)==3 and not boots:
  head.rotate_object_local(Vector3.UP,-delta.x*.0025)
  head.rotate_object_local(Vector3.RIGHT,-delta.y*.0025)
 else:
  super.look(delta)

func _physics_process(dt):
 var free := gravity_index_at(pilot.global_position)==3 and not boots
 if free:
  var roll := int(Input.is_key_pressed(KEY_Z))-int(Input.is_key_pressed(KEY_C))
  head.rotate_object_local(Vector3.BACK,roll*dt*1.6)
  head.basis = head.basis.orthonormalized()
  if not gripping and Input.is_key_pressed(KEY_Q) and not held:
   var hit := ray(Vector3.FORWARD*1.65)
   gripping = hit.get("collider")==hull
   if gripping:
    push_direction = hit.normal
    hand_contact = hit.position
  if gripping:
   if not Input.is_key_pressed(KEY_Q):
    gripping = false
    pilot.velocity = push_direction*3
 else:
  gripping = false
  if pilot.motion_mode==CharacterBody3D.MOTION_MODE_FLOATING:
   var front := -head.global_basis.z
   pilot.rotation.y = atan2(-front.x,-front.z)
   head.rotation = Vector3(asin(clampf(front.y,-.99,.99)),0,0)
 if held and Input.is_key_pressed(KEY_SHIFT):
  held.angular_velocity *= exp(-dt*5)
 reaching = hands_busy()
 slide_pose = sliding
 if climb_face:
  hand_contact = pilot.position-outward*.4
  hand_contact.y = minf(top(climb_face),pilot.position.y+1.57)
 super._physics_process(dt)
 grip_requested = false
 reach_requested = false
 if timer>0 and notice.text in ["Game saved","Game restored","No saved game yet","Cannot read this saved game","Could not save game"]:
  return
 if touch_mode:
  if climb_face:
   notice.text = "Jump to pull up     Grip to drop" if hanging() else "Move pad to climb"
  elif orbit:
   notice.text = "Drag to orbit     Tap ORBIT to return"
  elif timer<=0:
   notice.text = "Hold TURN and drag to rotate cargo" if held else ""
  return
 if not path.is_empty():
  notice.text = "Pulling up" if not vault else "Vaulting"
 elif climb_face:
  notice.text = ("HANGING   /   Space   Pull up" if hanging() else "CLIMB   /   W S   Up or down") + "     A D   Traverse     Q   Drop"
 elif gripping:
  notice.text = "GRIP    /    WASD   Traverse     Release Q to push off"
 elif low:
  notice.text = "Sliding" if sliding else "Crouched    /    Release Ctrl to stand when clear"
 elif held:
  notice.text = "Space or click   Throw     E   Release     Shift + mouse   Rotate"
 elif free:
  notice.text = "Space / Ctrl   Thrust     Z / C   Roll     Q   Grip     B   Boots"
 elif timer<=0:
  notice.text = "Ctrl   Crouch     Shift   Sprint     Q   Climb / drop     Space   Jump / vault     E   Cargo     G   Gravity     B   Boots"

var grips: Array[CollisionShape3D] = []
var climb_face: CollisionShape3D
var outward := Vector3.ZERO
var path: Array[Vector3] = []
var low := false
var sliding := false
var vault := false
var grip_requested := false
var reach_requested := false
var consume_jump := false

func reset_posture_and_traversal():
 climb_face = null
 path.clear()
 low = false
 sliding = false
 vault = false
 consume_jump = false
 floor_grace = 0.0
 jump_buffer = 0.0
 gripping = false
 if is_instance_valid(pilot):
  pilot.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
 if is_instance_valid(posture) and posture.shape is CapsuleShape3D:
  posture.shape.height = 1.84
  posture.position.y = 0.92
 if is_instance_valid(head):
  head.position.y = 1.58

func can_jump() -> bool:
 return not low and not consume_jump

func stance(dt: float, free: bool):
 var duck := not free and Input.is_key_pressed(KEY_CTRL)
 if duck and not low:
  sliding = pilot.is_on_floor() and pilot.velocity.length()>5.2
  low = true
 elif not duck and low and not pilot.test_move(pilot.global_transform,Vector3.UP*.65):
  low = false
 if not low or not pilot.is_on_floor():
  sliding = false
 var height := 1.20 if low else 1.84
 if not is_equal_approx(posture.shape.height,height):
  posture.shape.height = height
  posture.position.y = height/2

 head.position.y = move_toward(head.position.y,.98 if low else 1.58,dt*4.8)
 walk_speed = 2.2 if low else (6.8 if Input.is_key_pressed(KEY_SHIFT) and not held else 4.6)

func top(face: CollisionShape3D) -> float:
 return face.global_position.y + face.shape.size.y*.5

func hanging() -> bool:
 return pilot.position.y >= top(climb_face)-1.48

func probe(level: float) -> Dictionary:
 var start := pilot.position + Vector3.UP*level
 var query := PhysicsRayQueryParameters3D.create(start,start-pilot.basis.z*.95,1,[pilot.get_rid()])
 return get_world_3d().direct_space_state.intersect_ray(query)

func try_grip():
 for level in [1.55,1.0,.48]:
  var hit := probe(level)
  if hit.get("collider")!=hull:
   continue
  var face := hull.shape_owner_get_owner(hull.shape_find_owner(hit.shape)) as CollisionShape3D
  if not face in grips or hit.normal.dot(pilot.basis.z)<.75:
   continue
  outward = hit.normal
  var rise := top(face)-pilot.position.y
  # The two horizontal rails form one obstacle. Use the upper bar for clearance.
  if face.shape.size.y<.1:
   if not reach_requested or rise>1.3:
    continue
   begin_crossing(face,maxf(rise,1.05),true)
  elif rise<=1.35:
   begin_crossing(face,rise,false)
  elif grip_requested:
   climb_face = face
   pilot.velocity = Vector3.ZERO
  return

func begin_crossing(face: CollisionShape3D, rise: float, over: bool):
 var up := Vector3.UP*(rise+.08)
 var extent: float = face.shape.size.dot(outward.abs())*.5
 var gap := (pilot.position-face.global_position).dot(outward)-extent
 var across := -outward*(gap+(.68 if over else .52))
 var lifted := pilot.global_transform.translated(up)
 if pilot.test_move(pilot.global_transform,up) or pilot.test_move(lifted,across):
  info("No room to climb here")
  return
 hand_contact = pilot.position-outward*gap+Vector3.UP*rise
 path.assign([lifted.origin,lifted.origin+across])
 vault = over
 climb_face = null
 consume_jump = true
 pilot.velocity = Vector3.ZERO

func climb(dt: float):
 var side := Vector3.UP.cross(outward)
 var delta_x := int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A))
 var delta_y := int(Input.is_key_pressed(KEY_W))-int(Input.is_key_pressed(KEY_S))
 var offset := pilot.position-climb_face.global_position
 var limit: float = climb_face.shape.size.dot(side.abs())*.5-.25
 var along := clampf(offset.dot(side)+delta_x*dt*1.65,-limit,limit)
 var target_y := minf(pilot.position.y+delta_y*dt*2,top(climb_face)-1.46)
 var distance: float = climb_face.shape.size.dot(outward.abs())*.5+.4
 var target := climb_face.global_position+side*along+outward*distance
 target.y = target_y
 var hit := pilot.move_and_collide((target-pilot.position).limit_length(dt*3))
 if delta_y<0 and hit and hit.get_normal().y>.7:
  climb_face = null

func move_pilot(dt: float):
 var free := gravity_index_at(pilot.global_position)==3 and not boots
 if not Input.is_key_pressed(KEY_SPACE):
  consume_jump = false
 if free:
  climb_face = null
  path.clear()
 if climb_face and grip_requested:
  climb_face = null
  pilot.velocity = Vector3.ZERO
  return
 if not climb_face and path.is_empty():
  stance(dt,free)
  if not free and not held and not low and (grip_requested or reach_requested):
   try_grip()
 if climb_face and reach_requested and hanging():
  begin_crossing(climb_face,top(climb_face)-pilot.position.y,false)
 if not path.is_empty():
  var step := pilot.position.move_toward(path[0],dt*(5.2 if vault else 3.8))
  if pilot.move_and_collide(step-pilot.position):
   path.clear()
  elif pilot.position.distance_to(path[0])<.001:
   path.pop_front()
 elif climb_face:
  climb(dt)
 elif sliding:
  pilot.velocity = pilot.velocity.move_toward(Vector3.ZERO,dt*6)
  pilot.velocity.y = -.1
  pilot.move_and_slide()
  sliding = pilot.velocity.length()>2.3
 elif gripping and free:
  var direction := Vector3.ZERO
  direction.x = int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A))
  direction.y = int(Input.is_key_pressed(KEY_W))-int(Input.is_key_pressed(KEY_S))
  var motion := (head.global_basis*direction).slide(push_direction).limit_length(1)*dt*1.6
  var query := PhysicsRayQueryParameters3D.create(head.global_position+motion,head.global_position+motion-push_direction*1.7,1,[pilot.get_rid()])
  if get_world_3d().direct_space_state.intersect_ray(query).get("collider")==hull:
   pilot.move_and_collide(motion)
   hand_contact += motion
 else:
  super.move_pilot(dt)

func movement_snapshot() -> Dictionary:
 return {"low":low,"face":grips.find(climb_face),"normal":outward,"path":path,"vault":vault,"contact":hand_contact}

func valid_movement(data: Dictionary) -> bool:
 return data.has_all(["low","face","normal","path","vault","contact"]) and data.face in range(-1,grips.size()) and data.path is Array and data.normal is Vector3 and data.contact is Vector3

func restore_movement(data: Dictionary):
 low = data.low
 posture.shape.height = 1.2 if low else 1.84
 posture.position.y = posture.shape.height/2
 climb_face = grips[data.face] if data.face>=0 else null
 outward = data.normal
 hand_contact = data.contact
 path.assign(data.path)
 vault = data.vault
 sliding = false
 grip_requested = false
 reach_requested = false
 consume_jump = false
