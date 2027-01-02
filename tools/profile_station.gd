extends "res://tests/lab_test.gd"

# Run with the Mac renderer. Fixed FPS makes the simulation workload repeatable,
# while elapsed time around dock construction is measured on the wall clock.
func sample(label: String):
 print("PROFILE ", JSON.stringify({
  "phase": label,
  "objects": Performance.get_monitor(Performance.OBJECT_COUNT),
  "nodes": get_node_count(),
  "orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
  "resources": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
  "bodies": root.find_children("*", "RigidBody3D", true, false).size(),
  "static_mib": OS.get_static_memory_usage() / 1048576.0,
  "video_mib": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
  "physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
 }))

func run():
 preload("res://api_settings.gd").loaded = true
 lab = load("res://atrium.tscn").instantiate()
 lab.checkpoint.directory = "user://station-profile"
 DirAccess.make_dir_recursive_absolute(lab.checkpoint.directory)
 root.add_child(lab)
 pilot = lab.pilot
 await ticks(100)
 sample("initial")
 var entries := []
 for i in 6:
  check(lab.checkpoint.save_game(lab), "Save checkpoint")
  lab.physics_chamber.reset_chamber()
  await ticks(30)
  var start := Time.get_ticks_msec()
  check(lab.enter_shuttle_dock(), "Enter dock")
  entries.append(Time.get_ticks_msec() - start)
  await ticks(100)
  sample("dock-%d" % i)
  check(lab.return_from_shuttle_dock(), "Return to station")
  await ticks(20)
  lab.toggle_breach()
  await ticks(130)
  check(lab.breach != null, "Start breach")
  lab.end_breach("Attack cancelled")
  await ticks(10)
  check(lab.checkpoint.restore_game(lab), "Restore checkpoint")
  await ticks(110)
  sample("return-%d" % i)
 print("ENTRY_MS ", entries)
 print("PROFILE failures ", failures)
 await finish_test(failures)
