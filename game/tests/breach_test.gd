extends "res://tests/lab_test.gd"

func run():
 preload("res://api_settings.gd").loaded = true
 lab = load("res://atrium.tscn").instantiate()
 var trace := "--test-observation" in OS.get_cmdline_user_args()
 if trace:
  var token := FileAccess.open("user://observe-next",FileAccess.WRITE)
  token.close()
 root.add_child(lab)
 pilot = lab.pilot
 await start_at(lab.DOCK*Vector3(0,0,12),PI)
 tap(KEY_F8)
 await ticks(25)
 if trace:
  check(lab.recorder.output!=null,"Observation started")
  check(not FileAccess.file_exists("user://observe-next"),"One-shot token consumed")
 for actor in lab.residents.actors:
  check(lab.breach.mind(actor).action=="routine","No reaction before perception")
 check_perception(lab.breach)
 check_motivation(lab.breach)
 await ticks(95)
 var b = lab.breach
 check(b!=null and b.attackers.size()==3,"Three portals")
 var juvenile: Vector3 = lab.residents.actors[2].position
 tap(KEY_F4)
 await ticks(3)
 for label in ["Anya","Juvenile","Pip","Dew","Moss","stress"]:
  check(label in lab.hud.text,"Decision readout includes "+label)
 tap(KEY_F4)
 await ticks(257)
 check(b.shield<6,"Incoming fire")
 check(b.next_pulse>3,"Pip counterfire")
 for actor in b.minds:
  check(b.mind(actor).alarm_until>0,"Each observer heard or detected danger")
 check(b.mind(lab.residents.actors[1]).trail.size()>0,"Anya found an escape")
 check(juvenile.distance_to(lab.residents.actors[2].position)>1,"Juvenile escaped")
 check(b.minds.size()==5,"Independent observers")
 var memory = b.mind(lab.residents.actors[0]).temperament
 check(memory.stress>0,"Pip registered danger")
 for alien in b.attackers.keys():
  lab.head.look_at(alien.global_position)
  for i in 2:
   lab.cooldown = 0
   lab.fire()
   lab.head.look_at(alien.global_position)
 check(lab.breach==null,"Rifle clears encounter")
 if trace:
  for g in [1,2,3,0]:
   lab.set_gravity(g)
 await ticks(5)
 tap(KEY_F8)
 if trace:
  check(lab.recorder!=null,"Capture continues into second attack")
 await ticks(95)
 check_vitality_shots(lab.breach)
 check(lab.breach.mind(lab.residents.actors[0]).temperament==memory and memory.stress>0,"Experience survives the next breach")
 await ticks(1050)
 check(lab.breach==null,"Shield depleted ends attack")
 tap(KEY_F8)
 lab.set_gravity(3)
 await ticks(120)
 check(lab.residents.phys[1].mode==1,"Zero G interrupts escape")
 tap(KEY_F8)
 await ticks(5)
 check(lab.breach==null,"Cancel")
 await ticks(160)
 if trace:
  var path: String = lab.recorder.output.get_path()
  tap(KEY_F3)
  check(lab.recorder==null,"Manual stop")
  var events := []
  var gravity := []
  for line in FileAccess.get_file_as_string(path).split("\n",false):
   var event = JSON.parse_string(line)
   events.append(event.event)
   if event.event=="gravity_change":
    gravity.append(event.gravity_name)
  check(gravity==["MARS","MOON","ZERO G","EARTH","ZERO G"],"Every gravity change saved")
  check(events.find("state")<events.find("attack_start") and events.count("attack_end")==3 and events[-1]=="end","Whole session")
  check(events.find("attack_end")<events.find("gravity_change") and events.find("gravity_change")<events.find("attack_start",events.find("attack_end")),"Zero G after combat")
 print("BREACH failures ",failures)
 await finish_test(int(failures>0))

func check_vitality_shots(b):
 var service = b.vitality()
 check(service!=null,"Breach can reach vitality")
 if service==null:
  return
 var origin: Vector3 = lab.head.global_position
 var direction := Vector3.FORWARD
 var best_clear := -1.0
 for i in 72:
  var angle := TAU*float(i)/72.0
  var candidate := Vector3(cos(angle),0,sin(angle))
  var wall: Dictionary = lab.ray(candidate*12.0,7)
  var clear: float = origin.distance_to(wall.position) if wall else 12.0
  if clear>best_clear:
   best_clear = clear
   direction = candidate
 check(best_clear>4.0,"Found an open firing lane for the health check")
 var side := Vector3.UP.cross(direction).normalized()
 var saved := {}
 var specs: Array[Dictionary] = b.actor_targets(false)
 for spec in specs:
  var actor: Node3D = spec.actor
  saved[actor] = actor.global_transform
  var center: Vector3 = b.to_global(spec.center)
  actor.global_position += origin+direction*2.0+side*5.0-center
 var pip: Node3D = lab.residents.actors[0]
 var anya: Node3D = lab.residents.actors[1]
 pip.global_position = origin+direction*3.0
 anya.global_position = origin+direction*4.2-Vector3.UP*.78
 var pip_before: float = service.health(pip)
 var anya_before: float = service.health(anya)
 var slot: int = lab.slot
 lab.slot = 0
 b.player_shot({},direction)
 check(service.health(pip)<pip_before,"Rifle damages the closest resident on its swept path")
 check(is_equal_approx(service.health(anya),anya_before),"A shot stops at the closest resident")
 var pip_after: float = service.health(pip)
 var clipped := {"position":origin+direction*2.5}
 b.player_shot(clipped,direction)
 check(is_equal_approx(service.health(pip),pip_after),"A wall before a resident prevents damage")
 for actor in saved:
  actor.global_transform = saved[actor]
 lab.slot = slot

func check_perception(b):
 var actor := Node3D.new()
 b.add_child(actor)
 actor.position = Vector3(0,0,-6)
 var observer = preload("res://threat_response.gd").new()
 var stranger := Node3D.new()
 b.add_child(stranger)
 stranger.position = actor.position+Vector3(0,1.5,4)
 b.attackers[stranger] = {}
 observer.decide(b,actor,"anya")
 check(observer.action=="routine","Silent contact behind observer is unseen")
 b.attackers.erase(stranger)
 stranger.free()
 for side in [-1,1]:
  b.last_shot = b.elapsed
  b.sound_origin = actor.position+Vector3(4*side,1.5,0)
  observer.next_scan = 0
  observer.decide(b,actor,"anya")
  check(observer.action=="flee" and observer.goal.x*side<0,"Escape reverses with the shot")
 var bolt := Node3D.new()
 b.add_child(bolt)
 bolt.position = actor.position+Vector3(0,1.48,-4)
 b.bolts[bolt] = Vector3.BACK*10
 observer.next_scan = 0
 observer.decide(b,actor,"anya")
 check(observer.action=="dodge" and absf(observer.goal.x)>1,"Cross the bolt path laterally")
 b.bolts.erase(bolt)
 bolt.free()
 b.last_shot = -10
 var original: float = b.elapsed
 b.elapsed += 5
 observer.decide(b,actor,"anya")
 check(observer.action=="routine","Stale threat expires")
 b.elapsed = original
 actor.free()

func check_motivation(b):
 var actor := Node3D.new()
 b.add_child(actor)
 actor.position = Vector3(0,0,-6)
 var pet: Node3D = lab.residents.actors[2]
 var original := pet.position
 pet.position = Vector3(0,.35,-10)
 var traits = preload("res://disposition.gd").new("anya")
 var mind = preload("res://threat_response.gd").new(traits)
 mind.source = Vector3(4,1.5,-6)
 mind.expires = b.elapsed+2
 mind.alarm_until = mind.expires
 mind.decide(b,actor,"anya")
 check(mind.action=="regroup" and mind.goal.z < -7,"Anya favours the visible juvenile")
 var caring_goal: Vector3 = mind.goal
 traits.attachment = 0
 mind.next_scan = 0
 mind.decide(b,actor,"anya")
 check(mind.action=="flee" and mind.goal.x < -2,"No attachment favours distance")
 traits.attachment = .92
 actor.rotation.y = PI
 mind.next_scan = 0
 mind.decide(b,actor,"anya")
 check(mind.action=="flee","No knowledge of juvenile behind her")
 actor.rotation.y = 0
 traits.scare(lab.residents.clock,caring_goal,.95)
 mind.next_scan = 0
 mind.decide(b,actor,"anya")
 check(mind.action=="flee" and mind.goal.distance_to(caring_goal)>1,"Recent scare changes route")
 traits.settle(lab.residents.clock+20)
 check(is_equal_approx(traits.stress,.475),"Quiet halves stress in twenty seconds")
 traits.settle(lab.residents.clock+160)
 mind.next_scan = 0
 mind.decide(b,actor,"anya")
 check(mind.action=="regroup","A quiet interval restores willingness to regroup")
 var dew = preload("res://disposition.gd").new("Dew")
 var moss = preload("res://disposition.gd").new("Moss")
 for profile in [dew,moss]:
  var keeper = preload("res://threat_response.gd").new(profile)
  keeper.source = actor.position+Vector3.RIGHT*3.5
  keeper.expires = b.elapsed+1
  keeper.decide(b,actor,"keeper")
  check((keeper.action=="watch")==(profile==moss),"Moss watches where Dew takes evasive action")
 pet.position = original
 actor.free()
