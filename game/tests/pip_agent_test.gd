extends "res://tests/lab_test.gd"
const Settings = preload("res://api_settings.gd")

func run():
 var live := OS.has_environment("PIP_LIVE_MODEL")
 if live:
  Settings.load_keys()
  if Settings.active!=0:
   await finish_test(2)
   return
  Settings.MODELS[0] = OS.get_environment("PIP_LIVE_MODEL")
 else:
  Settings.loaded = true
  Settings.active = 0
 lab = load("res://atrium.tscn").instantiate()
 root.add_child(lab)
 pilot = lab.pilot
 var r = lab.residents
 await start_at(lab.DOCK*Vector3(1,0,8),PI)
 tap(KEY_Y)
 await ticks(2)
 var call := {"function":{"name":"assign_pip","arguments":'{"task":"guide_when","gravity":"moon"}'}}
 check(not r.pip.accept([call,call],0),"Reject multiple actions")
 check(not r.pip.accept([{"function":{"name":"other","arguments":"{}"}}],0),"Reject unknown tool")
 check(not r.pip.accept([{"function":{"name":"assign_pip","arguments":"{}"}}],0),"Reject missing task")
 if live:
  r.chat.begin(r)
  r.chat.submit("Please take me up to the gallery, but wait until we have lunar gravity before setting off.")
  while r.chat.request:
   await process_frame
  print(Settings.MODELS[0]," ",r.caption.text)
 else:
  r.chat.resident = r
  r.chat.provider = 0
  r.chat.pip_request = true
  r.chat.sent_gravity = 0
  r.chat.request = HTTPRequest.new()
  r.chat.add_child(r.chat.request)
  var body := {"choices":[{"message":{"tool_calls":[call]}}]}
  r.chat.finish(0,200,[],JSON.stringify(body).to_utf8_buffer(),r.chat.request)
 check(r.pip.task=="guide_when" and r.pip.target==2,"Wait for Moon")
 lab.set_gravity(1)
 await ticks(4)
 check(not r.guiding and r.pip.task=="guide_when","Ignore Mars")
 lab.set_gravity(2)
 await ticks(6)
 check(r.guiding and r.pip.task=="" and r.talking==-1,"Start on Moon")
 await ticks(350)
 check(r.waiting,"Wait for visitor")
 r.act("U  Dismiss")
 check(not r.guiding and r.returning,"Dismiss")
 if not live:
  r.returning = false
  r.talking = 0
  call.function.arguments = '{"task":"announce_change"}'
  check(r.pip.accept([call],2),"Accept watch")
  r.start_assignment()
  lab.set_gravity(3)
  r.check_assignment()
  check("ZERO G" in r.caption.text and r.pip.task=="","Announce once")
  r.pip.accept([call],3)
  r.start_assignment()
  r.cancel()
  check(r.pip.poll(0)=="","Cancel pending task")
 print("PIP failures ",failures)
 await finish_test(int(failures>0))
