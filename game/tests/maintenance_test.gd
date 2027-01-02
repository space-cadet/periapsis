extends "res://tests/lab_test.gd"

func run():
 lab = load("res://hold.tscn").instantiate()
 root.add_child(lab)
 lab.checkpoint.directory = "user://maintenance-test"
 DirAccess.make_dir_recursive_absolute(lab.checkpoint.directory)
 await ticks(3)
 var body = lab.cargo[0]
 lab._set_held(body)
 check(lab.checkpoint.save_game(lab),"Save held cargo")
 lab._release_held()
 check(lab.checkpoint.restore_game(lab) and body in lab.pilot.get_collision_exceptions(),"Restore held collision exception")
 lab.in_exo = true
 lab.exo_tool_index = lab.EXO_TOOL_LABELS.find("PINCER")
 lab.use_exo_tool()
 check(lab.held == null and body not in lab.pilot.get_collision_exceptions(),"Pincer launch restores pilot collisions")
 lab.in_exo = false
 body.set_meta("weldable", false)
 lab._weld_body(body, body.global_position)
 check(not body.freeze, "Rejected non-weldable body")
 body.set_meta("weldable", true)
 check(lab.checkpoint.save_game(lab), "Save loose body")
 var file := FileAccess.open(lab.checkpoint.filename(lab), FileAccess.READ)
 var data = file.get_var()
 file.close()
 data.erase("welds")
 check(lab.checkpoint.valid(data,lab), "Legacy save")
 for field in ["boots","lamp","third","orbit","cooldown","welds"]:
  var bad = data.duplicate(true)
  bad[field] = "invalid"
  check(not lab.checkpoint.valid(bad,lab), "Reject malformed " + field)
 lab._weld_body(body,body.global_position)
 lab._set_held(lab.residents.actors[1])
 check(lab.checkpoint.restore_game(lab) and not body.freeze and lab.exo_welds.is_empty(),"Restore loose cargo")
 check(not lab.residents.phys[1].is_held and lab.residents.actors[1] not in lab.pilot.get_collision_exceptions(),"Loading clears actor grip")
 var bot = lab.dynamic_props.back()
 var specimens = [body, bot, lab.props[0], lab.physics_chamber.cargo_bodies[0], lab.physics_chamber.drone_body]
 for item in specimens:
  lab._weld_body(item,item.to_global(Vector3.UP))
 check(lab.checkpoint.save_game(lab),"Save welds")
 for item in specimens:
  lab._release_weld(item)
 check(lab.checkpoint.restore_game(lab),"Restore welds")
 for item in specimens:
  check(item.freeze and lab.exo_welds[item].position.is_equal_approx(Vector3.UP),"Restore bead and freeze")
 lab.physics_chamber.reset_chamber()
 check(lab.exo_welds.size()==3,"Chamber reset releases only specimen welds")
 print("Maintenance failures ",failures)
 await finish_test(int(failures>0))
