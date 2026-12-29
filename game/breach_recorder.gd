extends Node

# Local debug recording. Only capture the game viewport, never the Android display.
const TOKEN := "user://observe-next"
var output: FileAccess
var game
var started := 0
var previous := 0
var report_at := 1000
var picture_at := 1000
var sample_at := 0
var frames: Array[int] = []
var picture_count := 0
var last_action := {}
var sampled := {}
var capture_pending := false
var suspended := false
var transferring := false
var session_dir := ""

static func armed() -> bool:
 return OS.is_debug_build() and FileAccess.file_exists(TOKEN)

func begin(owner_game) -> bool:
 game = owner_game
 started = Time.get_ticks_msec()
 session_dir = "user://session-%d-%d"%[int(Time.get_unix_time_from_system()),started]
 if DirAccess.make_dir_absolute(ProjectSettings.globalize_path(session_dir))!=OK:
  return false
 output = FileAccess.open(session_dir+"/events.jsonl",FileAccess.WRITE)
 if not output:
  return false
 record({"event":"start","dir":session_dir})
 return true

func record(data: Dictionary):
 if not output:
  return
 data["ms"] = Time.get_ticks_msec()-started
 data["player_hp"] = game.vitality.health(game.pilot)
 data["gravity"] = game.gravity_index
 data["gravity_name"] = game.WORLDS[game.gravity_index]
 data["room"] = preload("res://station_rooms.gd").room_at(game.pilot.global_position,game.DOCK)
 if game.breach:
  data["simulation_s"] = snappedf(game.breach.elapsed,.001)
  data["shield"] = game.breach.shield
 var line := JSON.stringify(data)
 output.store_line(line)
 if data.event!="state":
  print("ASTERION ",line)
 if data.event not in ["state","decision","frame"]:
  output.flush()

func encounter(kind: String, reason := ""):
 last_action.clear()
 sampled.clear()
 record({"event":kind,"reason":reason})
 sample_at = 0

func gravity_changed(old: int):
 record({"event":"gravity_change","from":game.WORLDS[old],"m_s2":game.G[game.gravity_index]})
 sample_at = 0
 picture_at = Time.get_ticks_msec()-started+200

func private_screen() -> bool:
 return game.terminal.page!="" or game.api_settings.visible or (game.residents!=null and (game.residents.chat.visible or game.residents.talking>=0))

func point(v: Vector3) -> Array:
 return [snappedf(v.x,.001),snappedf(v.y,.001),snappedf(v.z,.001)]

func snapshot():
 var r = game.residents
 var people := {}
 if r:
  for i in 3:
   var tag: String = ["Pip","Anya","Juvenile"][i]
   var activity: String = "patrol"
   if i==0:
    activity = "guide" if r.guiding else ("return" if r.returning else "patrol")
   elif i==1:
    activity = "guide" if r.anya_guiding else ("return" if r.anya_returning else "patrol")
   else:
    activity = r.animal.state if r.animal else "idle"
   people[tag] = resident_state(r.actors[i],r.phys[i],activity)
  for k in game.get_node("WindowGarden").keepers.keepers:
   people[k.label] = resident_state(k.actor,k.phys,k.task)
 record({"event":"state","position":point(game.pilot.global_position),"velocity":point(game.pilot.velocity),
  "look":point(-game.head.global_basis.z),"boots":game.boots,"grounded":game.pilot.is_on_floor(),
  "medkits":game.medkits,"ammo":game.ammo.duplicate(),"reserve":game.reserve.duplicate(),
  "residents":people})

func resident_state(actor: Node3D, physics, task: String) -> Dictionary:
 if game.breach and game.breach.minds.has(actor):
  var choice = game.breach.minds[actor]
  if choice.action!="routine":
   task = choice.action
 return {"hp":game.vitality.health(actor),"position":point(actor.global_position),"task":task,"physics":physics.mode}

func _notification(what):
 if not output:
  return
 if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_PAUSED]:
  previous = 0
  output.flush()
 if what==NOTIFICATION_APPLICATION_PAUSED:
  suspended = true
 elif what==NOTIFICATION_APPLICATION_RESUMED:
  suspended = false
  previous = 0

func _process(_dt):
 if not output or suspended:
  return
 var now := Time.get_ticks_msec()
 var elapsed := now-started
 if previous:
  frames.append(now-previous)
 previous = now
 if elapsed>=sample_at:
  snapshot()
  sample_at = elapsed+250
 if game.breach:
  decisions(game.breach,elapsed)
 if elapsed>=report_at:
  report_frames()
  report_at = elapsed+1000
 if elapsed>=picture_at and not capture_pending and DisplayServer.get_name()!="headless":
  picture_at = elapsed+3000
  capture_pending = true
  RenderingServer.frame_post_draw.connect(save_frame,CONNECT_ONE_SHOT)

func decisions(raid,elapsed: int):
 for actor in raid.minds:
  var mind = raid.minds[actor]
  if mind.next_scan==0 or (last_action.get(actor)==mind.action and elapsed<sampled.get(actor,0)):
   continue
  last_action[actor] = mind.action
  sampled[actor] = elapsed+1000
  var i: int = raid.residents.actors.find(actor)
  var name_tag: String = ["Pip","Anya","Juvenile"][i] if i>=0 else str(actor.name)
  var mode: int = raid.residents.phys[i].mode if i>=0 else -1
  var data: Dictionary = mind.evidence.duplicate()
  data.merge({"event":"decision","actor":name_tag,"action":mind.action,"physics":mode,
   "at":str(raid.to_local(actor.global_position)),"stress":snappedf(mind.temperament.stress,.001)})
  record(data)
 for alien in raid.attackers:
  var state: Dictionary = raid.attackers[alien]
  var ai = state.mind
  if ai.evidence.is_empty() or (last_action.get(alien)==ai.action and elapsed<sampled.get(alien,0)):
   continue
  last_action[alien] = ai.action
  sampled[alien] = elapsed+1000
  var idata: Dictionary = ai.evidence.duplicate()
  idata.merge({"event":"intruder_decision","actor":"Alien %d"%(state.index+1),
   "at":str(alien.position)})
  record(idata)

func save_frame():
 capture_pending = false
 if not output or suspended or not is_inside_tree() or private_screen() or get_tree().paused or not get_window().has_focus():
  return
 var begin := Time.get_ticks_msec()
 var picture := get_viewport().get_texture().get_image()
 if not picture or picture.is_empty():
  return
 picture.resize(768,roundi(768.0*picture.get_height()/picture.get_width()))
 var file := "frame-%05d.jpg"%(begin-started)
 if picture.save_jpg(output.get_path().get_base_dir()+"/"+file,.78)==OK:
  picture_count += 1
  record({"event":"frame","file":file,"capture_ms":Time.get_ticks_msec()-begin})

func report_frames():
 if frames.is_empty():
  return
 var duration: int = frames.reduce(func(total,x): return total+x,0)
 frames.sort()
 record({"event":"timing","frames":frames.size(),"duration_ms":duration,
  "p95_ms":frames[ceili(.95*frames.size())-1],"max_ms":frames[-1],"hostiles":game.breach.attackers.size() if game.breach else 0})
 frames.clear()
 output.flush()

func finish(reason: String):
 if output:
  report_frames()
  record({"event":"end","reason":reason,"pictures":picture_count})
  output.close()
  output = null

func transfer():
 transferring = true
 report_frames()
 record({"event":"restarting"})
 previous = 0
 last_action.clear()
 sampled.clear()

func _exit_tree():
 if not transferring:
  finish("scene closed")
