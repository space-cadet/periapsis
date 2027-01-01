extends "res://tests/lab_test.gd"

func run():
 lab = load("res://atrium.tscn").instantiate()
 root.add_child(lab)
 pilot = lab.pilot
 await ticks(25)
 check(lab.residents!=null,"Residents on arrival")
 await walk(KEY_S,115,"Dock to cargo")
 check(pilot.position.z<12 and not lab.in_atrium(),"Enter cargo bay "+str(pilot.position))
 var locker = lab.cargo[0]
 var drill = lab.drill
 lab.equip(0)
 lab.fire()
 check(drill.shots==1,"Start drill from bay")
 await walk(KEY_W,165,"Cargo to dock")
 check(pilot.position.z>15 and lab.in_atrium(),"Return to dock "+str(pilot.position))
 check(lab.cargo[0]==locker and lab.drill==drill and drill.shots==1,"Crossing preserved drill and cargo")
 check(not drill.counter.visible,"Drill HUD hidden in atrium")
 await walk(KEY_W,720,"Dock to glass")
 check(pilot.position.z > 42.8 and pilot.position.z < 43.8,"Window "+str(pilot.position))
 await start_at(lab.DOCK*Vector3(11,0,5),PI)
 await walk(KEY_W,320,"Gallery ascent")
 check(absf(pilot.position.y-4)<.01,"Gallery "+str(pilot.position))
 await walk(KEY_S,365,"Gallery return")
 check(pilot.position.z<25 and pilot.position.y<.01,"Return "+str(pilot.position))
 await start_at(lab.DOCK*Vector3(6,4,-9),PI)
 await walk(KEY_A,60,"Rail")
 check(pilot.position.x< -5.3 and pilot.position.x> -5.6,"Rail "+str(pilot.position))
 await create_timer(1.7,true,false,true).timeout
 print("Atrium failures ",failures)
 await finish_test(int(failures>0))
