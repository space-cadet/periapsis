extends "res://tests/lab_test.gd"

func run():
 lab = load("res://hold.tscn").instantiate()
 root.add_child(lab)
 pilot = lab.pilot
 await start_at(Vector3(-3,0,9))
 check(lab.suit.sleeves.visible and not lab.suit.visible,"First-person sleeves")
 tap(KEY_V)
 key(KEY_D,true)
 key(KEY_W,true)
 await ticks(8)
 var speed := pilot.velocity.length()
 check(absf(speed-22.0*8/90)<.05,"Diagonal acceleration")
 check(lab.suit.visible and not lab.suit.sleeves.visible,"Third-person rig")
 key(KEY_D,false)
 key(KEY_W,false)
 await ticks(25)
 key(KEY_SPACE,true)
 await ticks(42)
 check(not pilot.is_on_floor(),"Jump")
 await ticks(44)
 check(pilot.is_on_floor() and lab.suit.compression>.015,"Landing response")
 await ticks(35)
 check(pilot.is_on_floor(),"Holding Space must not jump again")
 key(KEY_SPACE,false)
 for limb in lab.suit.limbs:
  var rig: Skeleton3D = lab.suit.rig
  var boot := rig.get_bone_global_pose(limb.Foot).origin
  var knee := rig.get_bone_global_pose(limb.Shin).origin
  check(absf(boot.y-.11)<.02,"Boot placement")
  check(absf(knee.distance_to(boot)-rig.get_bone_rest(limb.Foot).origin.length())<.001,"Shin length")
 print("PILOT PASS" if failures==0 else "PILOT FAILED")
 await finish_test(0 if failures==0 else 1)
