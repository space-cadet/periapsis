extends "res://tests/layout_test.gd"

func press(t, title: String):
 for b in t.buttons:
  if b.text==title:
   check(not b.disabled,title+" enabled")
   touch(b.get_global_rect().get_center())
   return
 check(false,"Missing button "+title)

func bounds(container: Control):
 var occupied := []
 for node in container.get_children():
  if not node is Button and not node is LineEdit:
   continue
  var box: Rect2 = node.get_global_rect()
  check(root.get_visible_rect().encloses(box),"Inside screen "+node.text)
  for other in occupied:
   check(not box.intersects(other),"No overlap "+node.text)
  occupied.append(box)

func run():
 preload("res://api_settings.gd").loaded = true
 var slot := "user://station-test-"+str(Time.get_ticks_usec())
 DirAccess.make_dir_absolute(ProjectSettings.globalize_path(slot))
 lab = load("res://atrium.tscn").instantiate()
 lab.checkpoint.directory = slot
 root.add_child(lab)
 pilot = lab.pilot
 await ticks(20)
 var t = lab.terminal
 t.startup = true
 t.open("Start")
 await process_frame
 bounds(t.panel)
 press(t,"Settings")
 bounds(t.panel)
 check(t.section=="Graphics","Graphics section opens by default")
 press(t,"High")
 check(str(lab.graphics_prefs.preset)=="high" and int(lab.graphics_prefs.msaa)==2,"High graphics preset applies")
 press(t,"MSAA: 4×")
 check(int(lab.graphics_prefs.msaa)==0,"MSAA cycles cleanly")
 press(t,"Reset graphics")
 check(str(lab.graphics_prefs.preset)=="balanced" and int(lab.graphics_prefs.msaa)==1,"Reset graphics restores Balanced")
 press(t,"Touch controls")
 bounds(t.panel)
 var ui = lab.touch_ui
 check(t.section=="Touch controls","Inline controls")
 check(t.page=="Settings" and paused,"Return to launch settings")
 press(t,"Shuttle flight")
 bounds(t.panel)
 check(t.section=="Shuttle flight","Shuttle flight section opens")
 var sens_bar: Rect2 = t.bars["FlightTurnSens"].get_global_rect()
 drag(sens_bar.position+Vector2(sens_bar.size.x*0.5,10.0), sens_bar.position+Vector2(sens_bar.size.x*0.15,10.0))
 var damp_bar: Rect2 = t.bars["FlightTurnDamp"].get_global_rect()
 drag(damp_bar.position+Vector2(damp_bar.size.x*0.5,10.0), damp_bar.position+Vector2(damp_bar.size.x*0.85,10.0))
 var fprefs: Dictionary = lab.flight_settings_dict()
 check(float(fprefs.rotation_scale)<0.6 and float(fprefs.rotation_damping)>0.7,"Shuttle flight sliders adjust sensitivity and damping")
 press(t,"Mode: CRUISE COUPLED")
 check(str(lab.flight_settings_dict().propulsion_mode)=="coupled","Shuttle flight mode cycles from main panel")
 press(t,"Flight assist: OFF")
 check(bool(lab.flight_settings_dict().flight_assist),"Flight assist toggles from main panel")
 press(t,"HUD view: TACTICAL")
 check(str(lab.flight_settings_dict().hud_view)=="classic","HUD view cycles from unified Settings")
 press(t,"Camera: COCKPIT")
 check(str(lab.flight_settings_dict().camera_view)=="chase","Camera view cycles from unified Settings")
 press(t,"Axes")
 bounds(t.panel)
 press(t,"Pitch: Normal")
 check(bool(lab.flight_settings_dict().invert_pitch),"Axis invert toggles from unified Settings")
 press(t,"HUD & Ship")
 bounds(t.panel)
 press(t,"Reset flight defaults")
 fprefs = lab.flight_settings_dict()
 check(is_equal_approx(float(fprefs.rotation_scale),1.0) and is_equal_approx(float(fprefs.rotation_damping),0.5) and str(fprefs.propulsion_mode)=="cruise" and str(fprefs.hud_view)=="tactical" and str(fprefs.camera_view)=="cockpit" and not bool(fprefs.flight_assist) and not bool(fprefs.invert_pitch),"Reset flight defaults restores canonical values")
 press(t,"Back")
 press(t,"New game")
 await ticks(5)
 check(not paused and FileAccess.file_exists(lab.checkpoint.filename(lab,true)),"New game starts autosave")
 var hp = t.health_hud
 check(hp.visible and hp.player_hp==100,"Player health shown")
 lab.map_enabled = false
 await ticks(3)
 check(hp.visible,"Health independent of map")
 lab.map_enabled = true
 t.open("Settings")
 press(t,"Actions")
 bounds(t.panel)
 press(t,"Scanner")
 check(not paused and lab.slot==2,"Actions release pause and select gear")
 await ticks(3)
 touch(Vector2(100,190))
 await process_frame
 check(t.page=="Map" and paused,"Open map indicator")
 bounds(t.panel)
 press(t,"Settings")
 press(t,"Sound")
 bounds(t.panel)
 press(t,"Music")
 check(lab.soundscape.levels.Music>0,"Enable score")
 press(t,"Music")
 check(lab.soundscape.levels.Music==0,"Mute score")
 press(t,"Mute all")
 check(int(lab.soundscape.levels.Station)==0,"Mute all silences Station")
 press(t,"Reset audio")
 check(int(lab.soundscape.levels.Station)==55,"Reset audio restores defaults")
 press(t,"AI & voice")
 await process_frame
 check(lab.api_settings.visible,"Provider page")
 bounds(lab.api_settings.panel)
 touch(lab.api_settings.buttons[6].get_global_rect().get_center())
 await process_frame
 await process_frame
 check(t.page=="Settings" and paused,"Return to terminal")
 press(t,"Map")
 await process_frame
 bounds(t.panel)
 press(t,"Observation Gallery")
 check(lab.station.tracked=="gallery" and not paused,"Track marker")
 await ticks(21)
 tap(KEY_TAB)
 press(t,"Residents")
 check(t.roster().size()==5,"All residents")
 press(t,"Message")
 press(t,"Request location")
 press(t,"Write message")
 var r = lab.residents
 check(r.remote==0 and r.chat.visible,"Radio from dock")
 r.chat.endpoint = "http://127.0.0.1:1/"
 r.chat.text = "Where is the gallery?"
 touch(r.chat.send_button.get_global_rect().get_center())
 for i in 100:
  await ticks(1)
  if not r.chat.busy():
   break
 check(r.remote==0 and r.nearby!=0 and lab.station.threads[0].size()==3,"Remote conversation and history")
 tap(KEY_U)
 await ticks(3)
 check(r.remote==-1,"Leave radio")
 lab.equip(0)
 lab.fire()
 lab.set_gravity(3)
 await ticks(55)
 lab.drill.bots.values()[0].hp = 1
 lab.vitality.damage(pilot,70,"test")
 await ticks(2)
 check(hp.player_hp==30,"HUD tracks damage")
 t.open("Profile")
 press(t,"First aid (2)")
 press(t,"Resume")
 lab.vitality.damage(r.actors[1],20,"test")
 lab.held = lab.props[1]
 var pos: Vector3 = pilot.position
 var resident_at: Vector3 = r.actors[1].position
 var prop_at: Vector3 = lab.props[0].position
 var water: float = lab.get_node("WindowGarden").keepers.reservoir
 lab.station.save()
 var before: float = lab.station.stats.seconds
 lab.queue_free()
 await ticks(3)
 lab = load("res://atrium.tscn").instantiate()
 lab.checkpoint.directory = slot
 root.add_child(lab)
 pilot = lab.pilot
 t = lab.terminal
 t.startup = true
 t.open("Start")
 press(t,"New game")
 check(t.page=="Confirm","Protect autosave from accidental replacement")
 press(t,"Keep current game")
 press(t,"Continue")
 check(not paused and lab.gravity_index==3 and pilot.position.distance_to(pos)<.01,"Cold resume player and gravity")
 check(lab.station.stats.seconds==before and lab.station.stats.shots==1 and lab.station.threads[0].size()==3,"Stats and messages")
 check(lab.residents.actors[1].position.distance_to(resident_at)<.01 and lab.residents.phys[1].mode==1,"Resident physics")
 check(lab.medkits==1 and lab.vitality.health(pilot)==80,"Pilot health and supplies restored")
 check(lab.vitality.health(lab.residents.actors[1])==80,"Resident health restored")
 check(lab.drill.bots.values()[0].hp==1,"Drone damage restored")
 check(lab.held==lab.props[1] and lab.props[0].position.distance_to(prop_at)<.01,"Loose and held props")
 check(is_equal_approx(water,lab.get_node("WindowGarden").keepers.reservoir),"Water balance")
 await ticks(10)
 var old = FileAccess.open(lab.checkpoint.filename(lab,true),FileAccess.READ).get_var(false)
 old.erase("station")
 var legacy := FileAccess.open(lab.checkpoint.filename(lab),FileAccess.WRITE)
 legacy.store_var(old)
 legacy.close()
 check(lab.checkpoint.restore_game(lab),"Legacy manual save accepted")
 lab.held = null
 lab.set_gravity(0)
 lab.toggle_breach()
 var entry := FileAccess.get_file_as_bytes(lab.checkpoint.filename(lab,true))
 lab.station.save()
 check(entry==FileAccess.get_file_as_bytes(lab.checkpoint.filename(lab,true)),"Combat keeps last safe checkpoint")
 lab.end_breach("Attack cancelled")
 await ticks(4)
 check(entry!=FileAccess.get_file_as_bytes(lab.checkpoint.filename(lab,true)),"Autosave after combat")
 lab.toggle_breach()
 lab.vitality.damage(pilot,100,"test")
 await process_frame
 await process_frame
 check(paused and t.page=="Recovery" and not lab.breach,"Down ends attack")
 t.back()
 check(paused and not lab.checkpoint.save_game(lab,true),"Cannot bypass recovery or overwrite save")
 press(t,"Recover at dock")
 check(not paused and lab.vitality.health(pilot)==100,"Recovered at dock")
 var anya: Node3D = lab.residents.actors[1]
 pilot.global_position = anya.global_position+Vector3.BACK*3
 pilot.rotation = Vector3.ZERO
 lab.head.rotation = Vector3.ZERO
 await ticks(4)
 check(t.health_hud.tags.any(func(row): return row.name=="Anya"),"Nearby health above Anya")
 var cover := StaticBody3D.new()
 var shape := CollisionShape3D.new()
 shape.shape = BoxShape3D.new()
 shape.shape.size = Vector3(3,4,.15)
 cover.add_child(shape)
 lab.add_child(cover)
 cover.global_position = anya.global_position+Vector3(0,1,1.5)
 await ticks(4)
 check(not t.health_hud.tags.any(func(row): return row.name=="Anya"),"Cover hides health")
 cover.queue_free()
 pilot.global_position = anya.global_position+Vector3.BACK*8
 await ticks(3)
 check(t.health_hud.tags.any(func(row): return row.name=="Anya"),"Health remains visible beyond the old 6 m cutoff")
 pilot.global_position = anya.global_position+Vector3.BACK*14
 await ticks(3)
 check(not t.health_hud.tags.any(func(row): return row.name=="Anya"),"Health hidden beyond 12 m")
 lab.vitality.damage(anya,100,"test")
 pilot.global_position = anya.global_position+Vector3.RIGHT
 t.open("Residents")
 bounds(t.panel)
 press(t,"Assist")
 check(not lab.vitality.down(anya),"Nearby assistance")
 press(t,"Resume")
 print("TERMINAL failures ",failures)
 await finish_test(int(failures>0))
