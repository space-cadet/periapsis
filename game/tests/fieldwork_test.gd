extends "res://tests/lab_test.gd"

func run():
 if not OS.has_environment("ASTERION_BRIDGE") or OS.get_environment("ASTERION_LIFE") != "1":
  push_error("fieldwork requires the fieldwork bridge and ASTERION_LIFE=1")
  await finish_test(2)
  return
 preload("res://api_settings.gd").loaded = true
 lab = load("res://atrium.tscn").instantiate()
 root.add_child(lab)
 pilot = lab.pilot
 await start_at(lab.DOCK*Vector3(1,0,10),PI)
 var r = lab.residents
 var f = r.field
 var last := ""
 var count := 0
 var cancelled := false
 var scripted := OS.has_environment("CHECK_INTERRUPTION")
 if scripted:
  tap(KEY_F7)
  check(not f.enabled,"F7 disables studies")
  tap(KEY_F7)
  check(f.enabled,"F7 enables studies")
 while r.clock<195:
  await ticks(1)
  var now: String = f.phase+" "+f.stage
  if now!=last:
   print("TIME ",snappedf(r.clock,.01)," ",now," ",r.animal.state)
   last = now
  if f.lines.is_empty():
   count = 0
  if f.lines.size()>count:
   print("LINE ",f.lines.back())
   count = f.lines.size()
  if scripted and not cancelled and f.phase=="sample":
   pilot.position = lab.DOCK*(r.actors[0].position+Vector3(1.5,-1.34,0))
   await ticks(3)
   tap(KEY_Y)
   await ticks(3)
   check(r.talking==0,"Pip yields to visitor")
   tap(KEY_U)
   pilot.position = lab.DOCK*Vector3(1,.02,10)
   await ticks(3)
   check(f.phase=="" and f.interrupted and f.readings.is_empty(),"discard interrupted sample")
   cancelled = true
   count = 0
  if f.completed and f.phase=="" and (f.completed==2 or f.follow_up=="rest"):
   break
 check((f.completed==2 or (f.completed==1 and f.follow_up=="rest")) and f.lines.size()==4,"completed exchange")
 check(f.readings.size()==2 and f.trial in ["slow","brisk"],"two windows")
 for window in f.readings:
  var sample = f.readings[window]
  check(absf(sample.end_m-sample.start_m-sample.range_change_m)<.001,"range arithmetic")
  check(f.report_window(window).to_lower() in f.result.to_lower(),"reported observed change")
 if f.completed==2:
  check(f.first_motion=="moving" and f.trial==f.agreed_speed,"counterbalanced replication")
 check(not f.opportunity(),"no immediate repeat")
 check(not scripted or cancelled,"interrupted")
 if scripted:
  # Independent feeding fixture. The earlier study may have left the skitter anywhere.
  r.animal = preload("res://skitter_drives.gd").new()
  r.actors[2].position = r.animal.HOME
  await start_at(lab.DOCK*Vector3(-5,0,1),PI)
  check(r.nearby==2,"skitter available")
  var distance_before: float = r.animal.target.distance_to(Vector3(-5,.35,1))
  tap(KEY_Y)
  await ticks(150)
  check(r.animal.state=="eat","feeding")
  tap(KEY_U)
  await ticks(370)
  check(r.animal.familiar>.8 and r.animal.state=="visitor","recognises feeder")
  check(r.animal.target.distance_to(Vector3(-5,.35,1))<distance_before-.3,"shorter approach gap")
 print("FIELD ",f.trial," ",f.readings," failures ",failures)
 await finish_test(int(failures>0))
