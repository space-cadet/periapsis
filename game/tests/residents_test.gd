extends "res://tests/lab_test.gd"

func run():
 lab = load("res://atrium.tscn").instantiate()
 root.add_child(lab)
 pilot = lab.pilot
 var r = lab.residents
 await start_at(lab.DOCK*Vector3(1,0,8),PI)
 check(r.nearby==0,"Guide in reach")
 tap(KEY_Y)
 await ticks(2)
 check(r.talking==0,"Talk to guide")
 tap(KEY_H)
 await ticks(350)
 check(r.waiting,"Wait for visitor")
 for i in 1150:
  var at: Vector3 = r.actors[0].position
  pilot.position = lab.DOCK*(at+Vector3(-1.6,-1.3,0))
  await ticks(1)
  if r.returning:
   break
 check(r.returning and r.actors[0].position==r.PATH[-1],"Arrival")
 await start_at(lab.DOCK*Vector3(-7,0,4),PI)
 await ticks(1450)
 check(not r.returning,"Return home")
 r.actors[1].position.x = -7
 await ticks(2)
 tap(KEY_Y)
 await ticks(2)
 check(r.talking==1,"Meet biologist")
 r.actors[2].position = Vector3(-5,.35,-1)
 if r.animal:
  r.animal.alarm = 0.0
  r.animal.quiet = 0.0
  r.animal.attention = 0.0
  r.animal.state = "forage"
  r.animal.speeds = [0.0,0.0]
  r.animal.previous = []
 await start_at(lab.DOCK*Vector3(-3,0,-1),PI)
 check(r.talking==-1 and r.nearby==2,"Walk away to skitter")
 var x: float = r.actors[2].position.x
 await ticks(30)
 check(r.actors[2].position.x>x,"Approach")
 tap(KEY_Y)
 await ticks(10)
 check(r.fed>0,"Feed")
 lab.toggle_residents()
 await ticks(2)
 check(lab.residents==null,"Empty plaza")
 print("RESIDENTS failures ",failures)
 await finish_test(int(failures>0))
