extends "res://tests/game_test_tree.gd"

# Drive the same scene and input events as the Mac build at 90 physics ticks/s.
var lab
var pilot: CharacterBody3D
var failures := 0

func _initialize():
 run.call_deferred()

func check(ok: bool, message: String):
 if not ok:
  failures += 1
  push_error(message)

func key(code: Key, down: bool):
 var event := InputEventKey.new()
 event.keycode = code
 event.physical_keycode = code
 event.pressed = down
 Input.parse_input_event(event)
 Input.flush_buffered_events()

func tap(code: Key):
 key(code,true)
 key(code,false)

func ticks(count: int):
 for i in count:
  await physics_frame

func start_at(feet: Vector3, yaw := 0.0):
 pilot.position = feet + Vector3.UP*0.02
 pilot.rotation = Vector3(0,yaw,0)
 pilot.velocity = Vector3.ZERO
 lab.head.rotation = Vector3.ZERO
 await ticks(35)
 check(pilot.is_on_floor(),"Failed to settle at %s" % feet)

func walk(code: Key, count: int, label: String):
 var airborne := 0
 var largest_rise := 0.0
 key(code,true)
 for i in count:
  var old_y := pilot.position.y
  await physics_frame
  if not pilot.is_on_floor():
   airborne += 1
  largest_rise = maxf(largest_rise,absf(pilot.position.y-old_y))
 key(code,false)
 check(airborne==0,"%s lost floor contact for %d ticks" % [label,airborne])
 check(largest_rise<0.06,"%s changed height by %.3f m in one tick" % [label,largest_rise])

func stairs():
 for g in 4:
  lab.set_gravity(g)
  var world: String = lab.WORLDS[g]
  await start_at(Vector3(-5,0,1))
  await walk(KEY_W,180,world+" ascent")
  check(pilot.position.z < -6 and absf(pilot.position.y-2)<0.01,
   "%s missed the landing at %s" % [world,pilot.position])
  await ticks(30)
  await walk(KEY_S,180,world+" descent")
  check(pilot.position.z > 0 and absf(pilot.position.y)<0.01,
   "%s missed the deck at %s" % [world,pilot.position])
 lab.set_gravity(0)
 await start_at(Vector3(-4,0,1),0.25)
 await walk(KEY_W,80,"Oblique approach")
 await ticks(45)
 check(pilot.is_on_floor() and pilot.position.y>0.5 and pilot.position.y<1.6,"Mid-stair stop")
 await walk(KEY_W,110,"Restart on stairs")
 check(pilot.position.z < -6 and absf(pilot.position.y-2)<0.01,"Oblique ascent")

func obstacles():
 await start_at(Vector3(-7,0,-4))
 await walk(KEY_W,60,"Platform wall")
 check(pilot.position.z > -5.15 and pilot.position.z < -5.1 and pilot.position.y<0.01,
  "Walked through the platform wall or stopped short")
 var ledge = lab.solid(Vector3(6,0.12,-1),Vector3(2,0.24,2),lab.DARK)
 await start_at(Vector3(6,0,1))
 await walk(KEY_W,60,"Tall ledge")
 check(pilot.position.z>0 and pilot.position.y<0.01,"Climbed a 24 cm ledge")
 ledge.queue_free()

func jumping():
 for floor_y in [0,2]:
  await start_at(Vector3(-5,floor_y,-6.5 if floor_y else 1))
  key(KEY_SPACE,true)
  await ticks(1)
  key(KEY_SPACE,false)
  await ticks(39)
  check(not pilot.is_on_floor() and pilot.position.y-floor_y>0.9,"Jump from %d m" % floor_y)
  await ticks(60)
  check(pilot.is_on_floor() and absf(pilot.position.y-floor_y)<0.01,"Landing at %d m" % floor_y)

func clearance():
 await start_at(Vector3(6,0,-13.45))
 var wall_z := -13.825
 var camera: Camera3D = lab.camera
 var size := root.get_visible_rect().size
 var corners := [Vector2.ZERO,Vector2(size.x,0),size,Vector2(0,size.y)]
 # At these grazing angles a single ray missed the rifle corner and the near plane.
 pilot.rotation.y = deg_to_rad(80)
 lab.head.rotation.x = deg_to_rad(45)
 await physics_frame
 for piece in lab.equipment.get_children():
  for i in 8:
   var point: Vector3 = piece.to_global(piece.get_aabb().get_endpoint(i))
   check(point.z>=wall_z,"Rifle corner crossed the wall")
 tap(KEY_V)
 lab.head.rotation.x = deg_to_rad(-55)
 await physics_frame
 check(lab.suit.visible,"Camera should still fit at a shallow angle")
 for v in corners:
  check(camera.project_position(v,camera.near).z>=wall_z,"Camera corner crossed the wall")
 await start_at(Vector3(6,0,-13.45),PI)
 check(not lab.suit.visible and camera.global_position.is_equal_approx(lab.head.global_position),
  "No room behind pilot, expected eye view")
 await start_at(Vector3(-5,0,1))
 check(lab.suit.visible and lab.equipment.scale.x==1.0,"Open space should restore camera and gear")
 await walk(KEY_W,180,"Third-person stairs")
 check(lab.suit.visible and pilot.position.y>1.99,"Third-person landing")
 tap(KEY_V)

func throws():
 for g in [3,0]:
  for locked in [true,false]:
   for index in [0,1]:
    var crate: RigidBody3D = lab.cargo[index]
    var pos := Vector3(0,0.55,6) if index==0 else Vector3(2,0.55,2)
    crate.transform = Transform3D(Basis.IDENTITY,pos)
    crate.linear_velocity = Vector3.ZERO
    crate.angular_velocity = Vector3.ZERO
    lab.set_gravity(0)
    lab.boots = true
    await start_at(pos+Vector3(0,-0.55,3))
    lab.head.rotation.x = -0.34
    tap(KEY_E)
    var label := "%s, boots %s, %.0f kg" % [lab.WORLDS[g],locked,crate.mass]
    check(lab.held==crate,"Grab "+label)
    lab.head.rotation.x = 0
    await ticks(120)
    lab.set_gravity(g)
    if not locked:
     tap(KEY_B)
    await ticks(15)
    check(crate.position.distance_to(lab.head.to_global(Vector3.FORWARD*2))<0.03,"Hold "+label)
    var before := crate.linear_velocity
    var expected_kick := 0.0 if locked else 0.55
    key(KEY_SPACE,true)
    check(not lab.held and absf(pilot.velocity.z-expected_kick)<0.001,"Release and recoil "+label)
    await ticks(1)
    check(absf((before.z-crate.linear_velocity.z)*crate.mass-55)<0.1,"Impulse "+label)
    await ticks(10)
    key(KEY_SPACE,false)
    check(absf(pilot.velocity.y)<0.01,"Throw triggered jump or thrust "+label)
    var coasting := expected_kick if g==3 else 0.0
    check(absf(pilot.velocity.z-coasting)<0.001,"Coast or brake "+label)

func run():
 lab = load("res://lab.tscn").instantiate()
 root.add_child(lab)
 pilot = lab.pilot
 await stairs()
 await obstacles()
 await jumping()
 await clearance()
 await throws()
 print("LAB REGRESSION PASS" if failures==0 else "LAB REGRESSION FAILED: %d" % failures)
 await finish_test(0 if failures==0 else 1)
