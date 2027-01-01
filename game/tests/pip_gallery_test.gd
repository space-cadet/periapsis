extends "res://tests/lab_test.gd"

func run():
 preload("res://api_settings.gd").loaded = true
 lab = load("res://atrium.tscn").instantiate()
 root.add_child(lab)
 pilot = lab.pilot
 var r = lab.residents
 await ticks(8)
 # Start away from the dock so Pip must plan a route instead of using the patrol.
 var bot = r.actors[0]
 bot.position = Vector3(1,1.35,2.5)
 r.phys[0].reset_grounded(bot.position,0)
 r.start_guide(0,"gallery")
 check(r.guiding and not r.pip_route.is_empty(),"Pip plans a gallery escort")
 for i in 2000:
  pilot.position = lab.DOCK*(bot.position+Vector3(0,-1.3,1.7))
  pilot.velocity = Vector3.ZERO
  await ticks(1)
  if not r.guiding:
   break
 check(not r.guiding and bot.position.distance_to(Vector3(11,5.35,-10))<0.4,"Pip clears the stairs and arrives at hover height")
 print("PIP GALLERY failures ",failures)
 await finish_test(int(failures>0))
