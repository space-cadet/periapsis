extends "res://tests/game_test_tree.gd"

const Phys = preload("res://physics_actor.gd")

var failures := 0
var lab

func _initialize():
 run.call_deferred()

func check(ok: bool, message: String):
 if not ok:
  failures += 1
  push_error(message)

func ticks(count: int):
 for i in count:
  await physics_frame

func set_posture_state():
 lab.climb_face = lab.grips[0]
 var test_path: Array[Vector3] = [Vector3.ONE]
 lab.path = test_path
 lab.low = true
 lab.sliding = true
 lab.vault = true
 lab.consume_jump = true
 lab.gripping = true
 lab.floor_grace = 0.5
 lab.jump_buffer = 0.5
 lab.pilot.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
 lab.posture.shape.height = 1.2
 lab.posture.position.y = 0.6
 lab.head.position.y = 0.98

func posture_is_reset(label: String):
 check(lab.climb_face==null and lab.path.is_empty(),label+" clears climb and vault path")
 check(not lab.low and not lab.sliding and not lab.vault and not lab.consume_jump,label+" clears crouch, slide, vault and jump state")
 check(not lab.gripping and lab.floor_grace==0.0 and lab.jump_buffer==0.0,label+" clears grip and jump timers")
 check(lab.pilot.motion_mode==CharacterBody3D.MOTION_MODE_GROUNDED,label+" grounds pilot")
 check(is_equal_approx(lab.posture.shape.height,1.84) and is_equal_approx(lab.posture.position.y,0.92),label+" restores standing capsule")
 check(is_equal_approx(lab.head.position.y,1.58),label+" restores standing eye height")

func run():
 preload("res://api_settings.gd").loaded = true
 lab = load("res://atrium.tscn").instantiate()
 root.add_child(lab)
 await ticks(8)
 var r = lab.residents

 # Resident route calls share the door-aware route helper and floor-level target contract.
 var route: Array[Vector3] = r.route_to(1,Vector3(40.0,0.0,0.0),"place")
 check(not route.is_empty(),"Anya gets a route to the Lab while the station doors are open")
 var pip_return: Array[Vector3] = r.route_to(0,r.PATH[0],"place")
 check(not pip_return.is_empty() and is_equal_approx(pip_return[-1].y,1.35),"Pip return route applies the hover offset once")
 lab.doors.toggle_seal("corridor_door")
 lab.doors.toggle_seal("gallery_door")
 var sealed_route: Array[Vector3] = r.route_to(1,Vector3(40.0,0.0,0.0),"place")
 check(sealed_route.is_empty(),"All sealed Lab approaches return no route")
 lab.doors.toggle_seal("corridor_door")
 lab.doors.toggle_seal("gallery_door")

 # The Zero-G recovery path must re-enter free flight after a downed resident stands up.
 lab.set_gravity(3)
 await ticks(3)
 var anya: Node3D = r.actors[1]
 lab.vitality.damage(anya,100.0,"zero-g recovery test")
 lab.vitality.recover(anya)
 check(r.phys[1].mode==Phys.Mode.FLOATING,"Recovered resident resumes floating in Zero G")
 lab.set_gravity(0)

 # A single lifecycle reset is used for both recovery and room arrival.
 set_posture_state()
 lab.vitality.damage(lab.pilot,100.0,"posture reset test")
 lab.vitality.recover(lab.pilot)
 posture_is_reset("Pilot respawn")
 set_posture_state()
 lab.arrive(false)
 posture_is_reset("Atrium arrival")

 # Medkit use rejects full, empty and downed states and heals through one shared path.
 var starting_kits: int = lab.medkits
 check(not lab.use_medkit() and lab.medkits==starting_kits,"Full-health medkit use is rejected")
 lab.vitality.damage(lab.pilot,75.0,"medkit test")
 check(lab.use_medkit() and lab.medkits==starting_kits-1 and lab.vitality.health(lab.pilot)==75.0,"Medkit heals 50 HP and consumes one kit")
 lab.medkits = 0
 check(not lab.use_medkit() and lab.vitality.health(lab.pilot)==75.0,"Empty medkit use is rejected")
 lab.medkits = 2
 lab.vitality.damage(lab.pilot,100.0,"medkit down test")
 check(not lab.use_medkit() and lab.medkits==2,"Downed pilot cannot self-revive with a medkit")
 lab.vitality.recover(lab.pilot)

 # Escorts leave door and supply prompts available. Remote conversations cannot start movement tools.
 r.guiding = true
 r.anya_guiding = true
 check(not lab.world_prompt.resident_busy(),"Active escorts do not block world prompts")
 r.guiding = false
 r.anya_guiding = false
 r.chat.resident = r
 r.remote = 0
 r.talking = 0
 check("via radio (remote)" in r.directory.describe_live_state(r,"pip"),"Live state labels remote radio conversations")
 check(r.chat.refuse_remote_physical_action("assign_pip") and not r.guiding,"Radio rejects a Pip movement tool")
 r.remote = -1
 r.talking = -1

 # Both local chat and bridge prompts use current plan and recent shot awareness.
 r.talking = 0
 r.escort_paused = true
 r.pip_target_id = "lab"
 check(r.chat.current_plan_text()=="escorting to lab, paused for question","Pip plan names the selected escort destination")
 r.escort_paused = false
 r.talking = 1
 r.anya_escort_paused = true
 r.anya_target_id = "lab"
 check(r.chat.current_plan_text()=="escorting to lab, paused for question","Anya plan includes the paused escort destination")
 r.anya_escort_paused = false
 r.anya_task = "guide_when"
 r.anya_wait_gravity = 3
 check(r.chat.current_plan_text()=="guide_when lab zero","Anya gravity-wait state is shared with the bridge")
 r.anya_task = ""
 r.anya_wait_gravity = -1
 r.clock = 50.0
 r.disposition(anya).scare(r.clock,anya.position,0.4,"shot")
 check("shot" in r.chat.recent_shot_awareness("anya"),"Recent shot reaches the active resident prompt")
 r.clock += 13.0
 check(r.chat.recent_shot_awareness("anya").is_empty(),"Old shot awareness expires")
 r.talking = -1

 # Persistence validation and settings clear the live memory object as well as disk state.
 var supply_data: Dictionary = lab.supplies.snapshot()
 var malformed: Dictionary = supply_data.duplicate(true)
 malformed["lockers"]["lab_supply"]["medkits"] = 3
 check(not lab.supplies.valid(malformed),"Malformed lab_supply stock is rejected")
 var legacy: Dictionary = supply_data.duplicate(true)
 legacy["lockers"].erase("lab_supply")
 check(lab.supplies.valid(legacy),"Older saves without lab_supply remain valid")
 r.chat.jev.memory_path = "user://integration-design-memory-"+str(Time.get_ticks_usec())+".json"
 r.chat.jev.memory = r.chat.jev._blank_memory()
 r.chat.jev.remember_recent("pip","visitor","old test memory")
 lab.api_settings.clear_memories()
 check(r.chat.jev.memory["pip"]["recent"].is_empty(),"Clear memories resets the live Jev memory")

 lab.queue_free()
 await process_frame
 print("INTEGRATION DESIGN failures ",failures)
 await finish_test(int(failures>0))
