extends RefCounted

# A separate local slot per scene. Keep tests away from the player's slot.
var directory := "user://"

func filename(game, automatic := false) -> String:
 if automatic:
  return directory.path_join("station-auto.save")
 return directory.path_join(game.scene_file_path.get_file().get_basename()+"-v1.save")

func save_game(game, automatic := false):
 if game.get("vitality") and game.vitality.down(game.pilot):
  return false
 if game.get("breach"):
  game.info("Finish the attack before saving")
  return false
 var bodies := []
 for body in game.cargo:
  bodies.append([body.transform,body.linear_velocity,body.angular_velocity])
 var pilot_xform: Transform3D = game.pilot.transform
 var pilot_vel: Vector3 = game.pilot.velocity
 var head_xform: Transform3D = game.head.transform
 var in_dock: bool = game.has_method("in_shuttle_dock") and game.in_shuttle_dock()
 if in_dock and game.get("dock_return_state"):
  var ret: Dictionary = game.dock_return_state
  pilot_xform = ret.get("pilot_transform", pilot_xform)
  pilot_vel = Vector3.ZERO
  head_xform = Transform3D(Basis.from_euler(ret.get("head_rotation", Vector3.ZERO)), Vector3(0, 1.58, 0))
 var data := {
  "version":1,"scene":game.scene_file_path,"bodies":bodies,
  "pilot":pilot_xform,"velocity":pilot_vel,"head":head_xform,
  "gravity":game.gravity_index,"boots":game.boots,"lamp":game.lamp.visible,
  "ammo":game.ammo.duplicate(),"reserve":game.reserve.duplicate(),"slot":game.slot,"weapon":game.weapon,"cooldown":game.cooldown,
  "held":game.cargo.find(game.held),"third":game.third,"orbit":game.orbit,"angles":game.orbit_angles,
  "movement":game.movement_snapshot()
 }
 if game.has_method("weld_snapshot"):
  data["welds"] = game.weld_snapshot()
 if game.get("loadout") is Array:
  data["loadout"] = game.loadout.duplicate()
 if game.get("unlocked_weapons") is Array:
  data["unlocked_weapons"] = game.unlocked_weapons.duplicate()
 if game.get("utility_ammo") is Dictionary:
  data["utility_ammo"] = game.utility_ammo.duplicate()
 if game.get("selected_ship_id") is String:
  data["selected_ship_id"] = game.selected_ship_id
 if game.get("selected_turret_id") is String:
  data["selected_turret_id"] = game.selected_turret_id
 if in_dock and game.has_method("shuttle_save_snapshot"):
  var shuttle_snap: Dictionary = game.shuttle_save_snapshot()
  if not shuttle_snap.is_empty():
   data["shuttle"] = shuttle_snap
 if game.has_method("settings_snapshot"):
  data["settings"] = game.settings_snapshot()
 if game.get("station"):
  data["station"] = game.station.snapshot()
 var path := filename(game,automatic)
 var file := FileAccess.open(path+".tmp",FileAccess.WRITE)
 if file:
  file.store_var(data)
  file.flush()
  var error := file.get_error()
  file.close()
  if error==OK and DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),ProjectSettings.globalize_path(path))==OK:
   if not automatic:
    game.info("Game saved")
   return true
 game.info("Could not save game")
 return false

func valid(data,game) -> bool:
 if not data is Dictionary or data.get("version")!=1:
  return false
 if data.get("scene")!=game.scene_file_path and not (game.get("station") and data.get("scene") in ["res://hold.tscn","res://atrium.tscn"]):
  return false
 if data.has("station") and (not game.get("station") or not game.station.valid(data.station,game)):
  return false
 if data.has("shuttle") and (not game.has_method("valid_shuttle_save") or not game.valid_shuttle_save(data.shuttle)):
  return false
 if data.has("settings") and not (data.settings is Dictionary):
  return false
 if not data.has_all(["bodies","pilot","velocity","head","gravity","boots","lamp","ammo","slot","weapon","cooldown","held","third","orbit","angles","movement"]):
  return false
 for field in ["boots","lamp","third","orbit"]:
  if not data[field] is bool:
   return false
 if not (data.cooldown is float or data.cooldown is int) or not is_finite(data.cooldown):
  return false
 for field in ["gravity","slot","weapon","held"]:
  if not data[field] is int:
   return false
 if data.has("welds") and (not game.has_method("valid_welds") or not game.valid_welds(data.welds)):
  return false
 if not data.bodies is Array or data.bodies.size()!=game.cargo.size():
  return false
 for entry in data.bodies:
  if not entry is Array or entry.size()!=3 or not entry[0] is Transform3D or not entry[1] is Vector3 or not entry[2] is Vector3:
   return false
 var wc = preload("res://weapon_catalog.gd")
 var saved_loadout: Array = wc.DEFAULT_LOADOUT
 if data.has("loadout"):
  if not (data.loadout is Array) or data.loadout.size() != 3:
   return false
  for i in 3:
   var wid = data.loadout[i]
   if not (wid is String) or not wc.has_id(wid) or int(wc.spec(wid).get("slot_group", -1)) != i:
    return false
  saved_loadout = data.loadout
 if data.has("unlocked_weapons"):
  if not (data.unlocked_weapons is Array):
   return false
  for wid in data.unlocked_weapons:
   if not (wid is String) or not wc.has_id(wid):
    return false
 if data.has("utility_ammo"):
  if not (data.utility_ammo is Dictionary):
   return false
  for k in data.utility_ammo.keys():
   var v = data.utility_ammo[k]
   if not (k is String) or not wc.has_id(k) or not (v is int) or v < 0 or v > 20:
    return false
 var sc = preload("res://ship_catalog.gd")
 if data.has("selected_ship_id") and (not (data.selected_ship_id is String) or not sc.has_ship(data.selected_ship_id)):
  return false
 if data.has("selected_turret_id") and (not (data.selected_turret_id is String) or not sc.has_turret(data.selected_turret_id)):
  return false
 if not data.ammo is Array or data.ammo.size()!=2:
  return false
 for i in 2:
  var count = data.ammo[i]
  var max_mag: int = int(wc.spec(str(saved_loadout[i])).get("mag_size", game.MAG_SIZE[i]))
  if not (count is int) or count<0 or count>max_mag:
   return false
 if data.has("reserve"):
  if not data.reserve is Array or data.reserve.size()!=2:
   return false
  for i in 2:
   var res = data.reserve[i]
   var max_res: int = int(wc.spec(str(saved_loadout[i])).get("reserve_max", game.RESERVE_MAX[i]))
   if not (res is int or (res is float and is_finite(res))) or res<0 or res>max_res:
    return false
 return data.pilot is Transform3D and data.head is Transform3D and data.velocity is Vector3 and data.angles is Vector2 and data.gravity in range(4) and data.slot in range(3) and data.weapon in range(2) and data.held in range(-1,game.cargo.size()) and data.movement is Dictionary and game.valid_movement(data.movement)

func restore_game(game, automatic := false):
 if game.get("breach"):
  game.info("Finish the attack before loading")
  return false
 var file := FileAccess.open(filename(game,automatic),FileAccess.READ)
 if not file:
  game.info("No saved game yet")
  return false
 var data = file.get_var(false)
 file.close()
 if not valid(data,game):
  game.info("Cannot read this saved game")
  return false
 if game.has_method("in_shuttle_dock") and game.in_shuttle_dock() and not data.has("shuttle"):
  game.return_from_shuttle_dock()
 if game.get("ordnance"):
  game.ordnance.clear_all()
 if game.has_method("restore_welds"):
  game.restore_welds(data.get("welds", {}))
 game.set_gravity(data.gravity)
 game.pilot.transform = data.pilot
 game.pilot.velocity = data.velocity
 game.head.transform = data.head
 game.boots = data.boots
 game.lamp.visible = data.lamp
 var wc = preload("res://weapon_catalog.gd")
 if game.get("unlocked_weapons") is Array:
  game.unlocked_weapons.clear()
  if data.has("unlocked_weapons"):
   for wid in data.unlocked_weapons:
    game.unlocked_weapons.append(str(wid))
  else:
   for wid in wc.starter_unlocked():
    game.unlocked_weapons.append(wid)
 if game.get("loadout") is Array:
  var loaded_lo: Array = data.get("loadout", wc.DEFAULT_LOADOUT)
  for i in 3:
   game.loadout[i] = str(loaded_lo[i])
   if not (game.loadout[i] in game.unlocked_weapons):
    game.unlocked_weapons.append(game.loadout[i])
 if game.get("utility_ammo") is Dictionary:
  if data.has("utility_ammo"):
   for k in data.utility_ammo.keys():
    game.utility_ammo[str(k)] = int(data.utility_ammo[k])
  else:
   game.utility_ammo["human_grenade"] = 3
   game.utility_ammo["alien_singularity_orb"] = 2
 var sc = preload("res://ship_catalog.gd")
 if game.get("selected_ship_id") is String:
  var ssid := str(data.get("selected_ship_id", sc.DEFAULT_SHIP))
  if sc.has_ship(ssid):
   game.selected_ship_id = ssid
 if game.get("selected_turret_id") is String:
  var stid := str(data.get("selected_turret_id", sc.DEFAULT_TURRET))
  if sc.has_turret(stid):
   game.selected_turret_id = stid
 game.ammo = [int(data.ammo[0]),int(data.ammo[1])]
 if data.has("reserve"):
  game.reserve = [int(data.reserve[0]),int(data.reserve[1])]
 else:
  game.reserve = game.RESERVE_START.duplicate()
 game.weapon = data.weapon
 game.equip(data.slot)
 game.cooldown = data.cooldown
 game.third = data.third
 game.orbit = data.orbit
 game.orbit_angles = data.angles
 game.gripping = false
 game.jump_buffer = 0.0
 game.floor_grace = 0.0
 game.suit.recoil = 0.0
 game.suit.recoil_rate = 0.0
 for i in game.cargo.size():
  var body: RigidBody3D = game.cargo[i]
  body.transform = data.bodies[i][0]
  body.linear_velocity = data.bodies[i][1]
  body.angular_velocity = data.bodies[i][2]
  body.sleeping = false
 game.held = game.cargo[data.held] if data.held>=0 else null
 game.restore_movement(data.movement)
 if data.has("station"):
  game.station.restore(data.station)
 elif game.get("vitality"):
  game.vitality.restore({})
  game.medkits = 2
  if game.get("supplies"):
   game.supplies.restore({})
 if data.has("settings") and game.has_method("restore_settings"):
  game.restore_settings(data.settings, directory == "user://")
 if data.has("shuttle") and game.has_method("restore_shuttle_save"):
  if not game.restore_shuttle_save(data.shuttle):
   game.info("Could not restore Shuttle Dock state")
   return false
  if data.has("settings") and data.settings is Dictionary and data.settings.has("flight") and game.has_method("in_shuttle_dock") and game.in_shuttle_dock() and game.shuttle_dock.shuttle != null:
   game.shuttle_dock.shuttle.apply_control_settings(data.settings.flight, directory == "user://")
   if data.shuttle.has("flight_assist"):
    game.shuttle_dock.shuttle.flight_assist = bool(data.shuttle.flight_assist)
    game.shuttle_dock.shuttle.control_prefs["flight_assist"] = bool(data.shuttle.flight_assist)
    game.shuttle_dock.shuttle._refresh_readout()
 game.info("Game restored")
 return true
