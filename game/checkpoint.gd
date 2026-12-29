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
 var data := {
  "version":1,"scene":game.scene_file_path,"bodies":bodies,
  "pilot":game.pilot.transform,"velocity":game.pilot.velocity,"head":game.head.transform,
  "gravity":game.gravity_index,"boots":game.boots,"lamp":game.lamp.visible,
  "ammo":game.ammo.duplicate(),"reserve":game.reserve.duplicate(),"slot":game.slot,"weapon":game.weapon,"cooldown":game.cooldown,
  "held":game.cargo.find(game.held),"third":game.third,"orbit":game.orbit,"angles":game.orbit_angles,
  "movement":game.movement_snapshot()
 }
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
 if not data.has_all(["bodies","pilot","velocity","head","gravity","boots","lamp","ammo","slot","weapon","cooldown","held","third","orbit","angles","movement"]):
  return false
 if not data.bodies is Array or data.bodies.size()!=game.cargo.size():
  return false
 for entry in data.bodies:
  if not entry is Array or entry.size()!=3 or not entry[0] is Transform3D or not entry[1] is Vector3 or not entry[2] is Vector3:
   return false
 if not data.ammo is Array or data.ammo.size()!=2:
  return false
 for i in 2:
  var count = data.ammo[i]
  if not (count is int) or count<0 or count>game.MAG_SIZE[i]:
   return false
 if data.has("reserve"):
  if not data.reserve is Array or data.reserve.size()!=2:
   return false
  for i in 2:
   var res = data.reserve[i]
   if not (res is int or (res is float and is_finite(res))) or res<0 or res>game.RESERVE_MAX[i]:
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
 game.set_gravity(data.gravity)
 game.pilot.transform = data.pilot
 game.pilot.velocity = data.velocity
 game.head.transform = data.head
 game.boots = data.boots
 game.lamp.visible = data.lamp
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
 game.info("Game restored")
 return true
