extends "res://tests/game_test_tree.gd"
func _initialize():
 run.call_deferred()

func run():
 var audio = preload("res://station_audio.gd").new()
 root.add_child(audio)
 audio.test_audio = true
 for i in 2:
  audio.speak("The gallery is upstairs." if i==0 else "The skitter likes quiet visitors.",i)
  while audio.pending!="":
   await process_frame
  if not audio.player.stream or audio.player.stream.data.size()<5000:
   push_error("No audio")
   await finish_test(1)
   return
  print(audio.choices[i]," ",audio.player.stream.get_length()," seconds")
  audio.stop()
  audio.player.stream = null
 await finish_test()
