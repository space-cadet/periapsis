extends "res://tests/lab_test.gd"

func finger(index: int, point: Vector2, down: bool):
 var touch := InputEventScreenTouch.new()
 touch.index = index
 touch.position = point
 touch.pressed = down
 root.push_input(touch,true)
 Input.flush_buffered_events()

func run():
 var slot := "user://test-"+str(Time.get_ticks_usec())
 DirAccess.make_dir_absolute(ProjectSettings.globalize_path(slot))
 lab = load("res://hold.tscn").instantiate()
 root.add_child(lab)
 pilot = lab.pilot
 lab.checkpoint.directory = slot
 await ticks(35)
 tap(KEY_F)
 await ticks(20)
 check(lab.ammo[0]==11 and pilot.is_on_floor(),"F fires without jumping")
 tap(KEY_O)
 await ticks(2)
 check(lab.suit.visible and lab.camera.position.z<pilot.position.z,"Front view")
 var before: Vector3 = lab.camera.position
 var aim: Basis = lab.head.global_basis
 lab.look(Vector2(190,25))
 await ticks(2)
 check(before.distance_to(lab.camera.position)>1 and lab.head.global_basis.is_equal_approx(aim),"Orbit leaves aim fixed")
 tap(KEY_O)
 tap(KEY_2)
 lab.set_gravity(3)
 lab.head.rotation.x = -.34
 tap(KEY_E)
 check(lab.held==lab.cargo[0],"Pick up before saving")
 var saved: Vector3 = lab.cargo[1].position
 tap(KEY_K)
 var path: String = lab.checkpoint.filename(lab)
 check(FileAccess.file_exists(path),"Checkpoint written")
 lab.queue_free()
 await ticks(2)
 lab = load("res://hold.tscn").instantiate()
 root.add_child(lab)
 pilot = lab.pilot
 lab.checkpoint.directory = slot
 await ticks(5)
 pilot.position.x = 4
 lab.cargo[1].position.x = 7
 tap(KEY_P)
 await ticks(2)
 check(lab.gravity_index==3 and lab.ammo[0]==11 and lab.slot==1 and lab.third,"Equipment and gravity restored")
 check(lab.held==lab.cargo[0] and lab.cargo[1].position.distance_to(saved)<.15 and absf(pilot.position.x)<.01,"Restored cargo and pilot")
 tap(KEY_E)
 if lab.touch_mode:
  finger(0,Vector2(158,466),true)
  finger(1,Vector2(1160,495),true)
  await ticks(10)
  finger(1,Vector2(1160,495),false)
  finger(0,Vector2(158,466),false)
  await ticks(5)
  check(lab.ammo[1]==7 and pilot.position.z<8.95,"Move and fire with two fingers")
 # The touch test fires just before teardown. Stop the drill from generating
 # new motor sounds and allow active WAV playback to finish in real time.
 lab.drill.set_physics_process(false)
 await create_timer(1.7,true,false,true).timeout
 DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
 DirAccess.remove_absolute(ProjectSettings.globalize_path(slot))
 print("CONTROLS PASS" if failures==0 else "CONTROLS FAILED")
 await finish_test(0 if failures==0 else 1)
