extends "res://tests/controls_test.gd"

func touch(p: Vector2):
 finger(4,p,true)
 finger(4,p,false)

func drag(a: Vector2,b: Vector2):
 finger(2,a,true)
 var event := InputEventScreenDrag.new()
 event.index = 2
 event.position = b
 event.relative = b-a
 root.push_input(event,true)
 Input.flush_buffered_events()
 finger(2,b,false)

func run():
 if "--test-controls" not in OS.get_cmdline_user_args() or "--touch" not in OS.get_cmdline_user_args():
  quit(1)
  return
 lab = load("res://hold.tscn").instantiate()
 root.add_child(lab)
 pilot = lab.pilot
 await ticks(35)
 var ui = lab.get_child(-1)
 ui.layout.clear()
 ui.toggle_sprint = false
 var extra: float = ui.size.x-1280
 var right := Vector2(extra,0)
 var middle := right*.5
 var sprint := Vector2(906,620)+right
 var more := Vector2(808,61)+right
 var settings := Vector2(640,510)+middle
 var arrange := Vector2(640,490)+middle
 for b in ui.BUTTONS:
  check(ui.allowed(b),"Default placement "+b[1])
 finger(0,Vector2(158,470),true)
 finger(1,sprint,true)
 await ticks(35)
 check(pilot.velocity.z < -6.5,"Sprint with right thumb while moving")
 finger(1,sprint,false)
 finger(0,Vector2(158,470),false)
 touch(more)
 check(paused and ui.mode==ui.MENU,"Pause on menu")
 touch(settings)
 drag(Vector2(620,220)+middle,Vector2(922,220)+middle)
 check(ui.sensitivity>1.99,"Sensitivity slider")
 touch(Vector2(640,390)+middle)
 touch(arrange)
 check(ui.mode==ui.EDIT,"Edit mode")
 drag(sprint,Vector2(1160,495)+right)
 check(ui.center(ui.BUTTONS[6]).distance_to(sprint)<1,"Reject overlap")
 var moved := Vector2(807,330)+right
 drag(sprint,moved)
 touch(Vector2(500,52))
 check(not paused and ui.mode==ui.PLAY,"Done resumes")
 ui.layout.clear()
 ui.toggle_sprint = false
 ui.load_layout()
 check(ui.toggle_sprint and ui.center(ui.BUTTONS[6]).distance_to(moved)<1,"Persist layout and toggle")
 touch(moved)
 check(Input.is_key_pressed(KEY_SHIFT),"Toggle sprint")
 touch(more)
 check(not Input.is_key_pressed(KEY_SHIFT),"Release sprint on pause")
 touch(settings)
 touch(arrange)
 touch(Vector2(290,50))
 touch(Vector2(96,50))
 check(ui.center(ui.BUTTONS[6]).distance_to(moved)<1,"Cancel reset")
 touch(Vector2(640,575)+middle)
 touch(Vector2(897,132)+middle)
 check(ui.layout.is_empty() and not ui.toggle_sprint and not paused,"Defaults")
 DirAccess.remove_absolute(ProjectSettings.globalize_path(ui.preference_path))
 print("LAYOUT PASS" if failures==0 else "LAYOUT FAILED")
 quit(0 if failures==0 else 1)
