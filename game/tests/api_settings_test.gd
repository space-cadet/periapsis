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
 check(lab.terminal.page=="Settings","More opens unified settings")
 for b in lab.terminal.buttons:
  if b.text=="AI & voice":
   touch(b.get_global_rect().get_center())
   break
 check(panel.visible and paused and panel.field.secret,"Open masked API settings")
 panel.field.text = "invalid"
 touch(panel.buttons[4].get_global_rect().get_center())
 check(Settings.active==-1 and "Check" in panel.status.text,"Reject invalid credential")
 touch(panel.buttons[1].get_global_rect().get_center())
 check(panel.selected==1 and panel.field.text=="","Switch provider")
 touch(panel.buttons[6].get_global_rect().get_center())
 await process_frame
 await process_frame
 check(not panel.visible and paused and lab.terminal.page=="Settings","Back to settings")
 touch(lab.terminal.panel.position+Vector2(970,42))
 check(not paused,"Resume")
 print("API SETTINGS failures ",failures)
 await finish_test(int(failures>0))
