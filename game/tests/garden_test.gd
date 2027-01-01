extends "res://tests/lab_test.gd"

func cast(a: Vector3,b: Vector3) -> Dictionary:
 var garden = lab.get_node("WindowGarden")
 var ray := PhysicsRayQueryParameters3D.create(garden.to_global(a),garden.to_global(b),1,[pilot.get_rid()])
 return pilot.get_world_3d().direct_space_state.intersect_ray(ray)

func run():
 lab = load("res://atrium.tscn").instantiate()
 root.add_child(lab)
 pilot = lab.pilot
 await ticks(25)
 var garden: Node3D = lab.get_node("WindowGarden")
 check(garden.get_child(0).find_children("*","MeshInstance3D",true,false).size()==5,"Five garden modules")
 for pair in [[Vector3(1.26,1.7,-.625),.5],[Vector3(-2,1.7,-.5),.85],[Vector3(4,1,2),0.0]]:
  var hit := cast(pair[0],pair[0]+Vector3.DOWN*2)
  check(not hit.is_empty() and absf(hit.position.y-pair[1])<.04,"Seat, planter and clear aisle "+str(hit.get("position")))
 var glass := cast(Vector3(4,1.5,0),Vector3(4,1.5,-5))
 check(not glass.is_empty() and absf(garden.to_local(glass.position).z+2.74)<.01,"Window prevents exit")
 check(not cast(Vector3(3,4,1),Vector3(3,7,1)).is_empty(),"Overhead collision")
 await start_at(garden.to_global(Vector3(4,0,4)),PI/2)
 tap(KEY_V)
 await ticks(4)
 var rig: Skeleton3D = lab.suit.rig
 check(rig.get_bone_count()==28 and not rig.get_node("Rifle_Attach").visible,"Operative and single weapon")
 var boot: Node3D = rig.get_node("Foot_L")
 var origin := boot.position
 var movement := 0.0
 key(KEY_W,true)
 for i in 70:
  await physics_frame
  movement = maxf(movement,origin.distance_to(boot.position))
 key(KEY_W,false)
 check(movement>.1,"Boot attachment follows stride")
 check(lab.suit.visible and pilot.is_on_floor(),"Third-person garden walk")
 print("GARDEN failures ",failures," boot movement ",movement)
 await finish_test(int(failures>0))
