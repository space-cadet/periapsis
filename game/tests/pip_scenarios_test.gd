extends "res://tests/lab_test.gd"

const Settings = preload("res://api_settings.gd")
const QUESTIONS := [
 "Could you please escort me to the observation gallery?",
 "Let me know when the gravity changes.",
 "Take me to the observation gallery, but only when we reach lunar gravity."
]
const TASKS := ["guide_now","announce_change","guide_when"]

func run():
 Settings.loaded = true
 Settings.active = 0
 # Opt in with both variables. Use real time for HTTP requests.
 var live := OS.has_environment("PIP_LIVE_MODEL")
 if live:
  Settings.keys[0] = OS.get_environment("OPENROUTER_API_KEY")
  OS.unset_environment("OPENROUTER_API_KEY")
  Settings.MODELS[0] = OS.get_environment("PIP_LIVE_MODEL")
  if Settings.MODELS[0].is_empty() or Settings.keys[0].is_empty():
   await finish_test(2)
   return
 for index in QUESTIONS.size():
  var before := failures
  lab = load("res://atrium.tscn").instantiate()
  root.add_child(lab)
  pilot = lab.pilot
  await start_at(lab.DOCK*Vector3(1,0,8),PI)
  var r = lab.residents
  r.act("Y  Talk")
  check(r.talking==0,"Pip in range")
  if live:
   r.conversation = true
   r.heard("final",QUESTIONS[index])
   while r.chat.request:
    await process_frame
  else:
   var args := {"task":TASKS[index]}
   if index==2:
    args.gravity = "moon"
   var call := {"function":{"name":"assign_pip","arguments":JSON.stringify(args)}}
   check(r.pip.accept([call],0),"Validate task")
   r.start_assignment()
  print(TASKS[index]," live=",live," reply=",r.caption.text.left(150))
  if index==1:
   check(r.pip.task=="announce_change","Listening for gravity")
   lab.set_gravity(1)
   await ticks(3)
   check("MARS" in r.caption.text and "3.71" in r.caption.text and r.pip.task=="","Mars announcement")
   var reply: String = r.caption.text
   lab.set_gravity(2)
   await ticks(3)
   check(r.caption.text==reply,"Only announce once")
  else:
   if index==2:
    var origin: Vector3 = r.actors[0].position
    check(not r.guiding and r.pip.task=="guide_when" and r.pip.target==2,"Hold on Earth")
    lab.set_gravity(1)
    await ticks(45)
    check(not r.guiding and r.actors[0].position==origin,"Hold on Mars")
    lab.set_gravity(2)
    await ticks(3)
   check(r.guiding,"Guide started")
   if r.guiding:
    await ticks(350)
    check(r.waiting,"Wait for straggler")
    for i in 1150:
     pilot.position = lab.DOCK*(r.actors[0].position+Vector3(-1.6,-1.3,0))
     await ticks(1)
     if r.returning:
      break
    check(r.returning and r.actors[0].position==r.PATH[-1],"Reached gallery")
  print(TASKS[index]," failures ",failures-before)
  lab.queue_free()
  await process_frame
 Settings.keys[0] = ""
 print("SCENARIOS failures ",failures)
 await finish_test(int(failures>0))
