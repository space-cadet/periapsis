extends "res://tests/layout_test.gd"

func run():
 lab = load("res://hold.tscn").instantiate()
 root.add_child(lab)
 current_scene = lab
 pilot = lab.pilot
 await ticks(35)
 var drill = lab.drill
 check(drill.bots.size()==6 and drill.elapsed==0,"Ready")
 lab.head.look_at(Vector3(0,6,9.1))
 lab.fire()
 await ticks(20)
 check(drill.shots==1 and drill.hits==0,"Miss")
 var first = drill.bots.keys()[0]
 for i in 3:
  lab.head.look_at(first.to_global(Vector3(.19,0,0)))
  lab.fire()
  check(drill.bots.size()==(5 if i==2 else 6),"Body damage")
  await ticks(20)
 for bot in drill.bots.keys():
  lab.head.global_position = bot.position+Vector3.BACK*1.35
  await ticks(2)
  lab.head.look_at(bot.position)
  lab.fire()
  await ticks(20)
 check(drill.bots.is_empty() and drill.hits==8 and "89%" in drill.result.text,"Optics and score")
 var time: float = drill.elapsed
 await ticks(410)
 check(time==drill.elapsed,"Timer stopped")
 var ui = lab.touch_ui
 ui.layout.clear()
 lab.toggle_recording()
 var session = lab.recorder.session_dir
 var terminal = lab.terminal
 touch(Vector2(ui.size.x-472,61))
 check(paused and terminal.page=="Settings","More opens terminal settings")
 touch(terminal.panel.position+Vector2(800,120))
 check(terminal.page=="Actions","Open gameplay actions")
 touch(terminal.panel.position+Vector2(419,375))
 await ticks(8)
 check(not paused and current_scene.drill.shots==0 and current_scene.drill.bots.size()==6,"Retry")
 check(current_scene.recorder.output!=null and current_scene.recorder.session_dir==session,"Recording survives restart")
 ui = current_scene.touch_ui
 terminal = current_scene.terminal
 touch(Vector2(ui.size.x-472,61))
 touch(terminal.panel.position+Vector2(800,120))
 touch(terminal.panel.position+Vector2(930,375))
 await ticks(2)
 for destination in ["atrium","hold"]:
  ui = current_scene.touch_ui
  ui.layout.clear()
  touch(Vector2(ui.size.x-472,61))
  terminal = current_scene.terminal
  check(terminal.page=="Settings","More opens settings before location switch")
  touch(terminal.panel.position+Vector2(800,120))
  touch(terminal.panel.position+Vector2(163,375))
  await ticks(12)
  check(not paused and current_scene.in_atrium()==(destination=="atrium"),"Switch to "+destination)
 await create_timer(1.7,true,false,true).timeout
 print("DRILL failures ",failures)
 await finish_test(failures)
