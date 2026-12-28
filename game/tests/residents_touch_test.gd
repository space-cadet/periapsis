extends "res://tests/layout_test.gd"

func run():
 preload("res://api_settings.gd").loaded = true
 lab = load("res://atrium.tscn").instantiate()
 root.add_child(lab)
 pilot = lab.pilot
 var ui = lab.get_child(-1)
 ui.layout.clear()
 await start_at(lab.DOCK*Vector3(1,0,8),PI)
 touch(Vector2(ui.size.x-472,61))
 touch(Vector2(ui.size.x/2+160,591))
 await ticks(5)
 check(lab.residents==null,"Clear residents")
 touch(Vector2(ui.size.x-472,61))
 touch(Vector2(ui.size.x/2+160,591))
 await ticks(5)
 var r = lab.residents
 check(r.nearby==0 and not paused,"Residents menu")
 touch(r.choices.get_child(0).get_global_rect().get_center())
 await ticks(6)
 check(r.talking==0 and ui.fingers.is_empty(),"Tap to talk")
 touch(r.choices.get_child(0).get_global_rect().get_center())
 await ticks(6)
 check(r.guiding,"Start guidance")
 touch(Vector2(ui.size.x-472,61))
 touch(Vector2(ui.size.x/2+265,130))
 await ticks(6)
 check(not paused and r.guiding and r.actions==["U  Dismiss"],"Resume guidance")
 touch(r.choices.get_child(0).get_global_rect().get_center())
 await ticks(5)
 check(not r.guiding,"Dismiss")
 print("TOUCH RESIDENTS failures ",failures)
 quit(int(failures>0))
