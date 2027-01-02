extends "res://tests/lab_test.gd"

func run():
 if not OS.has_environment("ASTERION_BRIDGE"):
  push_error("encounter requires the test encounter bridge")
  await finish_test(2)
  return
 preload("res://api_settings.gd").loaded = true
 lab = load("res://atrium.tscn").instantiate()
 root.add_child(lab)
 pilot = lab.pilot
 await start_at(lab.DOCK*Vector3(1,0,10),PI)
 var r = lab.residents
 var e = r.encounter
 check(not e.sees(1,0,2.5),"Initially out of earshot")
 tap(KEY_F6)
 await ticks(10)
 check(e.phase=="watch","watching")
 tap(KEY_F6)
 check(e.phase=="" and not e.request,"cancel")
 tap(KEY_F6)
 var initial: Vector3 = r.actors[1].position
 while e.phase!="":
  await ticks(1)
  if e.request:
   check(e.sees(1,0,2.5),"speaker in range")
 print("Travel ",e.travel," dialogue ",e.lines)
 check(e.travel>4 and initial.distance_to(r.actors[1].position)>1,"observed and met")
 check(e.lines.size()==3,"three utterances")
 if e.lines.size()==3:
  check("?" in e.lines[1],"Pip asks question")
  check(("to "+str(snappedf(e.travel,0.01))) not in e.lines[0],"displacement versus separation")
  check(str(snappedf(e.travel,0.01)) in e.lines[0],"actual distance")
 print("ENCOUNTER failures ",failures)
 await finish_test(int(failures>0))
