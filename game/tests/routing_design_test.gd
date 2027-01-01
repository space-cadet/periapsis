extends "res://tests/lab_test.gd"

const Rooms := preload("res://station_rooms.gd")

func run():
 preload("res://api_settings.gd").loaded = true
 lab = load("res://atrium.tscn").instantiate()
 root.add_child(lab)
 pilot = lab.pilot
 var r = lab.residents
 await ticks(5)

 # Door-aware routing and Pip hover normalization.
 var return_route: Array[Vector3] = r.route_to(0,r.PATH[0],"place")
 check(not return_route.is_empty() and absf(return_route[-1].y-1.35)<0.05,"Pip route_to removes a supplied hover offset exactly once")
 var lab_target: Dictionary = r.directory.find_target(r,"pip","lab")
 var anya_route: Array[Vector3] = r.route_to(1,lab_target.pos,str(lab_target.kind))
 check(not anya_route.is_empty() and anya_route.any(func(point): return point.x>34.0 and point.y<1.0),"Anya receives a door-aware route into the East Wing")

 # Acoustic transmission uses the best route through station rooms and open archways.
 var doors = lab.doors
 doors.doors["corridor_door"].open_amount = 1.0
 doors.doors["lab_door"].open_amount = 1.0
 doors.doors["gallery_door"].open_amount = 0.0
 var upper: Vector3 = lab.DOCK*Vector3(25.0,5.0,-9.0)
 var research: Vector3 = lab.DOCK*Vector3(38.0,1.0,0.0)
 var atrium: Vector3 = lab.DOCK*Vector3(15.0,1.0,9.0)
 check(is_equal_approx(doors.sound_attenuation(upper,research),1.0),"Open upper passage to lab has full acoustic transmission")
 check(is_equal_approx(doors.sound_attenuation(atrium,research),1.0),"Open corridor and lab doors have full acoustic transmission")
 doors.doors["corridor_door"].open_amount = 0.0
 check(is_equal_approx(doors.sound_attenuation(atrium,research),0.35),"Closed corridor door attenuates the best cross-room route")

 # Seal both Lab entrances and verify no route is invented through a wall.
 doors.doors["corridor_door"].manual_seal = true
 doors.doors["gallery_door"].manual_seal = true
 var sealed_pip: Array[Vector3] = r.route_to(0,lab_target.pos,str(lab_target.kind))
 check(sealed_pip.is_empty(),"Pip route is empty when both Lab entrances are sealed")
 r.start_guide(0,"lab")
 check(not r.guiding and r.caption.text.to_lower().contains("sealed"),"Pip reports the sealed route instead of starting an escort")
 var anya_lab: Dictionary = r.directory.find_target(r,"anya","lab")
 check(r.route_to(1,anya_lab.pos,str(anya_lab.kind)).is_empty(),"Anya route is empty when both Lab entrances are sealed")
 r.assign_anya_guide("lab",2)
 check(r.anya_task.is_empty() and not r.anya_guiding,"Anya rejects a scheduled escort with no available route")

 # A live escort notices a door change and stops or reroutes before clipping a wall.
 doors.doors["corridor_door"].manual_seal = false
 doors.doors["gallery_door"].manual_seal = false
 r.start_guide(0,"lab")
 check(r.guiding,"Pip starts the Lab escort while a route is available")
 doors.doors["corridor_door"].manual_seal = true
 doors.doors["gallery_door"].manual_seal = true
 var before: Vector3 = r.actors[0].position
 r.robot(1.0/90.0,r.actors[0].position+Vector3.FORWARD)
 check(not r.guiding and (r.actors[0].position.is_equal_approx(before) or r.actors[0].position.distance_to(before)<0.1),"Pip stops the escort when all live routes become sealed")

 # East Wing physics bounds and escort prompt availability.
 r.actors[0].position = Vector3(40.0,1.35,0.0)
 r.phys[0]._clamp_and_bounce(r.actors[0],0.0)
 check(r.actors[0].position.x>17.5 and is_equal_approx(r.actors[0].position.x,40.0),"Resident physics keeps East Wing residents beyond the Atrium-only bound")
 r.nearby = -1
 r.talking = -1
 r.remote = -1
 r.actions.clear()
 r.guiding = true
 r.anya_guiding = true
 check(not lab.world_prompt.resident_busy(),"Door and supply prompts remain available during escorts")
 r.chat.visible = true
 check(lab.world_prompt.resident_busy(),"Resident conversation still blocks world prompts")
 r.chat.visible = false

 print("ROUTING DESIGN failures ",failures)
 await finish_test(int(failures>0))
