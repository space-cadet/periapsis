extends SceneTree

# At fixed FPS the simulation can finish many frames inside one audio buffer.
# Free the scenes, then let the mixer process stop requests and retire playbacks.
func finish_test(code: int = 0):
 for scene in root.get_children():
  scene.queue_free()
 await drain_audio()
 quit(code)

func drain_audio():
 await process_frame
 var deadline := Time.get_ticks_msec() + 500
 var last_mix := _last_mix_usec()
 var mixes := 0
 while mixes < 3 and Time.get_ticks_msec() < deadline:
  OS.delay_msec(1)
  await process_frame
  var current := _last_mix_usec()
  if current > last_mix + 1000:
   mixes += 1
   last_mix = current
 if mixes < 3:
  push_warning("Audio mixer did not complete three buffers before timeout")

func _last_mix_usec() -> int:
 return Time.get_ticks_usec() - int(AudioServer.get_time_since_last_mix() * 1000000)
