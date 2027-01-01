extends "res://tests/lab_test.gd"
const Settings = preload("res://api_settings.gd")

func run():
 Settings.loaded = true
 lab = load("res://atrium.tscn").instantiate()
 root.add_child(lab)
 pilot = lab.pilot
 var r = lab.residents
 r.chat.endpoint = "http://127.0.0.1:1/"
 for actor in 2:
  await start_at(lab.DOCK*Vector3(1 if actor==0 else -7,0,8 if actor==0 else 4),PI)
  tap(KEY_Y)
  await ticks(3)
  check(r.talking==actor and "I  Speak" in r.actions,"Voice offered")
  r.conversation = true
  r.mic.listening = true
  r.mic.accept("partial Where")
  check("Where" in r.caption.text and "I  Done" in r.actions,"Partial transcript")
  r.mic.accept("final Where is the observation gallery?" if actor==0 else "final Tell me about the skitter.")
  while r.chat.request:
   await process_frame
  check(r.rearm_at>0 and ("stairs" if actor==0 else "planter") in r.caption.text,"Spoken fallback and next turn")
  tap(KEY_U)
  await ticks(2)
  r.mic.accept("final Where is the dock?")
  check(not r.conversation and r.talking<0 and not r.chat.request,"Cancel stale transcript")
 print("VOICE failures ",failures)
 await finish_test(int(failures>0))
