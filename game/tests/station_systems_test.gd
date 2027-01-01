extends "res://tests/lab_test.gd"

func run():
 preload("res://api_settings.gd").loaded = true
 lab = load("res://atrium.tscn").instantiate()
 root.add_child(lab)
 pilot = lab.pilot
 await ticks(5)
 var systems = lab.station_systems
 check(systems!=null,"Station systems are installed in the Atrium")
 check(systems.east_powered and systems.east_gravity==-1,"East Wing starts powered and follows station gravity")

 # The console changes only the East Wing's effective gravity.
 lab.gravity_index = 0
 systems.east_powered = true
 systems.east_gravity = 3
 var east: Vector3 = lab.DOCK*Vector3(25.0,0.05,9.0)
 var atrium: Vector3 = lab.DOCK*Vector3(15.0,0.05,9.0)
 check(lab.gravity_index_at(east)==3 and lab.gravity_index_at(atrium)==0,"East Wing can use local Zero G while the Atrium stays Earth-normal")
 lab.pilot.global_position = east
 lab.pilot.velocity = Vector3.ZERO
 lab.boots = false
 lab.move_pilot(1.0/90.0)
 check(lab.pilot.motion_mode==CharacterBody3D.MOTION_MODE_FLOATING,"Local Zero G gives the pilot free movement")
 systems.follow_station_gravity()
 check(lab.gravity_index_at(east)==0,"Local gravity can return to station control")

 # A thrown body picks up local gravity when it crosses the East Wing boundary.
 var crate: RigidBody3D = lab.cargo[0]
 crate.global_position = lab.DOCK*Vector3(15.0,0.55,9.0)
 crate.linear_velocity = Vector3.ZERO
 systems._sync_body(crate)
 check(crate.gravity_scale>0.9,"A body in the Atrium keeps station gravity")
 systems.east_gravity = 3
 crate.global_position = lab.DOCK*Vector3(26.0,0.55,9.0)
 systems._sync_body(crate)
 check(is_zero_approx(crate.gravity_scale) and crate.linear_velocity.y>0.0,"A thrown body enters local Zero G with a small release impulse")
 lab.held = crate
 crate.global_position = atrium+Vector3.UP*0.5
 crate.linear_velocity = Vector3.ZERO
 systems._sync_body(crate)
 crate.global_position = lab.DOCK*Vector3(26.0,0.55,9.0)
 systems._sync_body(crate)
 check(is_zero_approx(crate.gravity_scale) and is_zero_approx(crate.linear_velocity.y),"A held body follows local gravity without an extra release kick")
 lab.held = null

 # Power failure locks powered doors and forces Zero G; the emergency release restores access.
 systems.east_powered = false
 check(lab.gravity_index_at(east)==3 and not lab.doors.is_passable("corridor_door"),"East Wing power failure cuts gravity and blocks powered doors")
 var corridor: Dictionary = lab.doors.doors["corridor_door"]
 corridor.manual_seal = false
 corridor.manual_override = false
 corridor.open_amount = 0.0
 check(lab.doors.toggle_open("corridor_door"),"Unpowered door offers emergency release")
 await ticks(30)
 check(lab.doors.is_passable("corridor_door"),"Emergency release opens an unpowered corridor door")
 systems.toggle_east_power()
 check(systems.east_powered and not corridor.manual_override,"Restoring power clears the emergency door override")

 # World prompts expose both controls, including to touch builds.
 var breaker: Dictionary = systems.controls.breaker_panel
 lab.pilot.global_position = breaker.root.global_position+breaker.root.global_basis.z*1.6
 await ticks(2)
 var panel_prompt: Dictionary = systems.best_prompt()
 check(not panel_prompt.is_empty() and str(panel_prompt.title).contains("Breaker"),"Breaker panel appears as a world prompt")
 var gravity_control: Dictionary = systems.controls.gravity_console
 lab.pilot.global_position = gravity_control.root.global_position+gravity_control.root.global_basis.z*1.6
 await ticks(2)
 var console_prompt: Dictionary = systems.best_prompt()
 check(not console_prompt.is_empty() and str(console_prompt.title).contains("Gravity Console"),"Gravity console appears as a world prompt")

 # System state survives station saves, and an older station save clears a previous outage.
 var saved: Dictionary = lab.station.snapshot()
 check(saved.has("systems") and systems.valid(saved.systems),"Station saves include a valid power and gravity record")
 check(lab.station.valid(saved,lab),"Station accepts its systems save")
 var legacy := saved.duplicate(true)
 legacy.erase("systems")
 systems.east_powered = false
 systems.east_gravity = 2
 lab.station.restore(legacy)
 check(systems.east_powered and systems.east_gravity==-1,"Legacy station restore resets power and local gravity to defaults")

 print("STATION SYSTEMS failures ",failures)
 await finish_test(int(failures>0))
