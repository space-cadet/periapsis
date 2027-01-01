extends "res://tests/lab_test.gd"

func run():
 lab = load("res://atrium.tscn").instantiate()
 root.add_child(lab)
 pilot = lab.pilot
 await start_at(lab.DOCK*Vector3(1,0,8),PI)
 var r = lab.residents
 var pip = r.pip_body
 var bot = r.actors[0]
 var chassis = pip.find_child("Chassis",true,false)
 var parts = chassis.find_children("*","MeshInstance3D",true,false)
 parts.erase(pip.beacon)
 check(parts.size()==20 and pip.eyes.name=="Binoculars","Complete Pip model")
 check(not pip.airborne and absf(r.to_local(pip.global_position).y)<.005,"Tracks on deck")
 tap(KEY_Y)
 await ticks(28)
 check(pip.arms[1].rotation.x<-.3,"Greeting")
 tap(KEY_H)
 var minimum := INF
 var trips := [false,false]
 var landed := false
 for i in 3400:
  var p: Vector3 = bot.position
  pilot.position = lab.DOCK*(p+Vector3(-1.6,-1.3,0))
  if p.x>10 and p.z<4.55 and p.z> -6.55:
   # Bound the full swept track footprint including rotation.
   var highest := clampf(ceil((4.55-p.z)/.5)*.2,0,4)
   minimum = minf(minimum,p.y-pip.HEIGHT-highest)
   if pip.airborne and pip.jets[0].visible:
    trips[int(r.returning)] = true
  if r.returning and p==r.PATH[-1] and not pip.airborne:
   landed = true
  if not r.guiding and not r.returning:
   break
  await ticks(1)
 check(trips==[true,true] and minimum>.1,"Clear stairs in both directions")
 check(landed and bot.position==r.PATH[0] and not pip.airborne,"Land on gallery and return to floor")
 print("PIP BODY failures ",failures," minimum clearance ",minimum)
 await finish_test(int(failures>0))
