extends "res://tests/lab_test.gd"

const Settings = preload("res://api_settings.gd")
var r
var frames := 0
var gaps: Array[int] = []

func settle():
 var start := Time.get_ticks_msec()
 while r.bridge.pending and Time.get_ticks_msec()-start<41000:
  frames += 1
  var before := Time.get_ticks_usec()
  await process_frame
  gaps.append(Time.get_ticks_usec()-before)
 print("reply ",r.caption.text," ms ",Time.get_ticks_msec()-start)
 check(not r.bridge.pending,"timeout")

func ask(text: String):
 r.act("J  Ask agent")
 r.chat.submit(text)
 await settle()

func run():
 if not OS.has_environment("ASTERION_BRIDGE"):
  push_error("agents requires the test agent bridge")
  await finish_test(2)
  return
 Settings.loaded = true
 lab = load("res://atrium.tscn").instantiate()
 root.add_child(lab)
 pilot = lab.pilot
 r = lab.residents
 await start_at(lab.DOCK*Vector3(1,0,8),PI)
 r.act("Y  Talk")
 if OS.has_environment("RECALL_ONLY"):
  await ask("What name did I ask you to use for me last time?")
  check("cedar" in r.caption.text.to_lower() and not r.guiding,"recall after restart")
  print("RECALL failures ",failures)
  await finish_test(int(failures>0))
  return
 # Synthetic packets never invoke a provider.
 var b = r.bridge
 b.pending = {"actor":"pip","gravity":"earth"}
 var old := {"id":0,"tool":"assign_pip","args":{"task":"guide_now"}}
 b.receive({"id":0,"tool":"observe","args":{}})
 check(not b.studying,"Pip cannot observe for Anya")
 b.receive(old)
 check(not r.guiding,"consumed ID cannot start escort")
 b.pending = {"actor":"pip","gravity":"earth"}
 b.interrupt()
 b.receive(old)
 check(not r.guiding,"late answer after interrupt")
 b.pending = {"actor":"pip","gravity":"moon"}
 b.receive(old)
 check(not r.guiding,"stale gravity")
 await ask("Call me Cedar. Where is the observation gallery?")
 check("stair" in r.caption.text.to_lower() or "up" in r.caption.text.to_lower(),"directions")
 await ask("Take me there.")
 check(r.guiding,"resolve there")
 await ticks(22)
 var position: Vector3 = r.actors[0].position
 check(position!=r.PATH[0],"physically moving")
 await ask("Wait! Only continue when we reach lunar gravity.")
 b.receive({"id":b.serial,"tool":"assign_pip","args":{"task":"guide_now"}})
 check(r.pip.task=="guide_when" and r.pip.target==2 and not r.guiding,"revision")
 await ask("What name did I ask you to use for me?")
 check("cedar" in r.caption.text.to_lower(),"recall")
 lab.set_gravity(1)
 await ticks(15)
 check(r.actors[0].position.distance_to(position)<0.001,"stationary on Mars")
 lab.set_gravity(2)
 await ticks(15)
 check(r.guiding and r.pip.task=="" and r.actors[0].position!=position,"resumed")
 await ask("Cancel the escort completely.")
 check(r.returning and not r.guiding,"cancelled")
 r.cancel()
 lab.set_gravity(0)
 # Put the observer beside the path. Move a quiet visitor into range only during sampling.
 r.actors[1].position = Vector3(-4.7,0,5.5)
 await start_at(lab.DOCK*Vector3(-4.7,0,6.7),PI)
 r.act("Y  Talk")
 check(r.talking==1,"Anya in range")
 if r.talking==1:
  await ask("What private nickname have I told you? If none, just say unknown.")
  check("cedar" not in r.caption.text.to_lower(),"Anya cannot recall Pip conversation")
  await ask("Investigate how the skitter moves under different gravity conditions. Begin observing now, and ask me for help.")
  await measure()
  await settle()
  check(r.bridge.distance>0.5,"motion on Earth")
  check(r.bridge.samples==1,"first measurement")
  check("grav" in r.caption.text.to_lower(),"requests assistance")
  lab.set_gravity(2)
  await measure()
  await settle()
  check(r.bridge.distance>0.5,"motion on Moon")
  check(r.bridge.samples==2 and not r.bridge.studying,"second measurement")
  var report: String = r.caption.text.to_lower()
  check("earth" in report and ("moon" in report or "lunar" in report) and ("0.65" in report or "0.66" in report),"compares measured distances")
  check("cedar" not in r.caption.text.to_lower(),"private history")
 gaps.sort()
 if gaps:
  print("process frame p95 us ",gaps[int(gaps.size()*0.95)]," max ",gaps[-1])
 print("AGENTS failures ",failures," inference frames ",frames)
 await finish_test(int(failures>0))

func measure():
 r.bridge.elapsed = -1
 r.actors[2].position = Vector3(-5,.35,-1)
 pilot.position = lab.DOCK*Vector3(-5.7,0,3.45)
 pilot.velocity = Vector3.ZERO
 await ticks(100)
 print("displacement ",r.bridge.distance)
 pilot.position = lab.DOCK*Vector3(-4.7,0,6.7)
