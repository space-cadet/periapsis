extends "res://tests/lab_test.gd"

func run():
 preload("res://api_settings.gd").loaded = true
 for cycle in 3:
  lab = load("res://atrium.tscn").instantiate()
  lab.checkpoint.directory = "user://audio-lifetime-test"
  DirAccess.make_dir_recursive_absolute(lab.checkpoint.directory)
  root.add_child(lab)
  lab.soundscape.levels["Station"] = 55
  lab.soundscape.levels["Objects"] = 80
  await ticks(5)
  lab.soundscape.cue("Objects", "clank", lab.head.global_position, -12.0)
  await ticks(2)
  var refs: Array[WeakRef] = [weakref(lab), weakref(lab.soundscape)]
  for clip in lab.soundscape.clips.values():
   refs.append(weakref(clip))
  var playing := 0
  for player in lab.soundscape.loops.values() + lab.soundscape.voices:
   if player.playing:
    refs.append(weakref(player.get_stream_playback()))
    playing += 1
  check(playing >= 2, "Exercise active station audio before unloading")
  lab.queue_free()
  await drain_audio()
  var retained := refs.filter(func(ref): return ref.get_ref() != null)
  print("Cycle ", cycle + 1, " retained ", retained.size(), " of ", refs.size())
  check(retained.is_empty(), "Station clips and playback objects released after unloading")
 print("AUDIO LIFETIME failures ", failures)
 await finish_test(int(failures > 0))
