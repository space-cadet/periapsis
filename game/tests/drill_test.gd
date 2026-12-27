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
 var ui = lab.get_child(-1)
 ui.layout.clear()
 touch(Vector2(ui.size.x-472,61))
 check(paused,"Menu pauses round")
 touch(Vector2(ui.size.x/2+160,591))
 await ticks(8)
 check(not paused and current_scene.drill.shots==0 and current_scene.drill.bots.size()==6,"Retry")
 for destination in ["atrium","hold"]:
  ui = current_scene.get_child(-1)
  ui.layout.clear()
  touch(Vector2(ui.size.x-472,61))
  touch(Vector2(ui.size.x/2-160,591))
  await ticks(12)
  check(not paused and current_scene.in_atrium()==(destination=="atrium"),"Switch to "+destination)
 await create_timer(1.7,true,false,true).timeout
 print("DRILL failures ",failures)
 quit(failures)
