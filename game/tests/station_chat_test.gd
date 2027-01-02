extends "res://tests/lab_test.gd"

func run():
 if "--touch" in OS.get_cmdline_user_args():
  push_error("station_chat requires desktop controls")
  await finish_test(2)
  return
 preload("res://api_settings.gd").loaded = true
 lab = load("res://atrium.tscn").instantiate()
 root.add_child(lab)
 pilot = lab.pilot
 var r = lab.residents
 await start_at(lab.DOCK*Vector3(1,0,8),PI)
 tap(KEY_Y)
 await ticks(2)
 tap(KEY_J)
 await ticks(2)
 check(r.chat.visible and not lab.is_physics_processing(),"Enter question")
 var remote := OS.has_environment("ASTERION_TEST_ENDPOINT")
 if remote:
  r.chat.endpoint = OS.get_environment("ASTERION_TEST_ENDPOINT")
 else:
  r.chat.endpoint = "http://127.0.0.1:1/"
 r.chat.submit("Where is the observation gallery?")
 var start := Time.get_ticks_msec()
 while r.chat.request and Time.get_ticks_msec()-start<37000:
  await ticks(2)
 print("Reply in ",Time.get_ticks_msec()-start," ms: ",r.caption.text)
 check("stair" in r.caption.text.to_lower() and not r.guiding and lab.is_physics_processing(),"Grounded answer")
 check(r.caption.text.begins_with("Offline") != remote,"Expected answer source")
 r.chat.endpoint = "http://127.0.0.1:11434/api/chat"
 r.chat.begin(r)
 r.chat.submit("Where is the dock?")
 r.cancel()
 check(r.chat.request==null and r.caption.text=="","Cancel")
 print("CHAT failures ",failures)
 await finish_test(int(failures>0))
