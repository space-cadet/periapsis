extends "res://tests/game_test_tree.gd"

var failures := 0
var lab
var hits := []

func _initialize():
 run.call_deferred()

func check(ok: bool,message: String):
 if not ok:
  failures += 1
  push_error(message)

func ticks(count: int):
 for i in count:
  await physics_frame

func run():
 lab = load("res://atrium.tscn").instantiate()
 lab.test_mode = true
 root.add_child(lab)
 await ticks(3)
 var vitality = lab.get_node("Vitality")
 check(vitality.health(lab.pilot)==100.0,"Pilot starts healthy")
 vitality.hurt.connect(func(actor,amount,cause): hits.append([actor,amount,cause]))
 vitality.damage(lab.pilot,25.0,"test hit")
 check(vitality.health(lab.pilot)==75.0 and not vitality.down(lab.pilot),"Damage lowers health")
 check(hits.size()==1 and hits[0][0]==lab.pilot and hits[0][2]=="test hit","Damage signal reports the hit")
 vitality.heal(lab.pilot,50.0)
 check(vitality.health(lab.pilot)==100.0,"Healing caps at max health")

 var residents = lab.residents
 var anya: Node3D = residents.actors[1]
 vitality.damage(anya,100.0,"test knockdown")
 check(vitality.down(anya),"Zero health incapacitates a resident")
 vitality.heal(anya,10.0)
 check(vitality.health(anya)==10.0 and not vitality.down(anya),"First aid revives an incapacitated resident")
 var saved: Dictionary = vitality.snapshot()
 check(saved.has("pilot") and saved.has("resident1") and saved.has("keeper0"),"Snapshot uses stable actor keys")
 vitality.recover(anya)
 check(not vitality.down(anya) and vitality.health(anya)==100.0,"Resident can recover")
 vitality.damage(anya,30.0,"test save")
 saved = vitality.snapshot()
 vitality.damage(anya,20.0,"temporary hit")
 vitality.restore(saved)
 check(vitality.health(anya)==70.0,"Restore applies saved health")
 vitality.restore({})
 check(vitality.health(anya)==100.0 and not vitality.down(anya),"Empty restore clears health state")

 vitality.damage(lab.pilot,100.0,"test down")
 vitality.recover(lab.pilot)
 var dock: Vector3 = lab.DOCK*Vector3(0,0.05,13)
 check(not vitality.down(lab.pilot) and lab.pilot.position.is_equal_approx(dock),"Pilot recovery returns to the safe dock")
 check(lab.pilot.velocity.is_zero_approx(),"Pilot recovery clears velocity")

 lab.set_gravity(3)
 lab.boots = false
 lab.pilot.position = Vector3(0,4,0)
 lab.pilot.velocity = Vector3.ZERO
 await ticks(30)
 check(vitality.health(lab.pilot)==100.0,"Zero gravity does not cause fall damage")
 lab.set_gravity(0)
 lab.boots = true
 lab.pilot.position = Vector3(0,5,0)
 lab.pilot.velocity = Vector3.ZERO
 await ticks(120)
 check(vitality.health(lab.pilot)<100.0,"A hard landing causes fall damage")

 print("VITALITY PASS" if failures==0 else "VITALITY FAILED")
 await finish_test(0 if failures==0 else 1)
