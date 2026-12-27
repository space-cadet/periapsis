extends "res://tests/layout_test.gd"
const Settings = preload("res://api_settings.gd")

func run():
 Settings.loaded = true
 lab = load("res://atrium.tscn").instantiate()
 root.add_child(lab)
 pilot = lab.pilot
 var ui = lab.get_child(-1)
 var panel = lab.api_settings
 await ticks(5)
 var mid := Vector2(ui.size.x/2,0)
 touch(mid+Vector2(ui.size.x/2-472,61))
 touch(mid+Vector2(0,510))
 touch(mid+Vector2(190,576))
 check(panel.visible and paused and panel.field.secret,"Open masked API settings")
 panel.field.text = "invalid"
 touch(panel.buttons[4].get_global_rect().get_center())
 check(Settings.active==-1 and "Check" in panel.status.text,"Reject invalid credential")
 touch(panel.buttons[1].get_global_rect().get_center())
 check(panel.selected==1 and panel.field.text=="","Switch provider")
 touch(panel.buttons[6].get_global_rect().get_center())
 check(not panel.visible and paused and ui.mode==ui.SETTINGS,"Back to settings")
 touch(mid+Vector2(261,130))
 check(not paused,"Resume")
 print("API SETTINGS failures ",failures)
 quit(int(failures>0))
