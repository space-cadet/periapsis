extends RefCounted

# Persistent station time advances only during play.
var stats := {"seconds":0.0,"distance":0.0,"flight":0.0,"peak":0.0,"shots":0,"hits":0,"wins":0,"attacks":0,"time":[0.0,0.0,0.0,0.0]}
var journal := []
var threads := [[],[]]
var previous := Vector3.INF
var autosave := 0.0
var live := false
var game
var tracked := ""
var last_room := ""

const BODY := "mode vel ang_vel tilt recover_elapsed recover_duration recover_start_tilt impact_speed bounces last_gravity prev_pos est_vel just_recovered initialized"
const SOCIAL := "stress danger_weight danger_at last_update"
const ROUTINE := "clock waypoint guiding returning stop_time fed direction pip_route pip_route_door_state pip_target_id anya_task anya_wait_gravity anya_target_id anya_guiding anya_returning anya_route anya_route_door_state anya_wp anya_stop_time last_gravity"
const KEEPER := "water moisture task trips"

func time_text() -> String:
 var s := int(stats.seconds)
 return "%02d:%02d:%02d"%[s/3600,(s/60)%60,s%60]

func note(text: String):
 journal.push_front(time_text()+"    "+text)
 journal.resize(mini(journal.size(),60))

func remember(i: int, line: String):
 threads[i].append(time_text()+"    "+line)
 if threads[i].size()>60:
  threads[i].pop_front()

func tick(dt: float):
 var pos: Vector3 = game.pilot.global_position
 var speed: float = game.pilot.velocity.length()
 var gravity_idx: int = game.gravity_index_at(pos) if game.has_method("gravity_index_at") else game.gravity_index
 stats.seconds += dt
 stats.time[gravity_idx] += dt
 stats.peak = maxf(stats.peak,speed)
 if previous.is_finite():
  var step := previous.distance_to(pos)
  if step<=maxf(.5,(speed+2)*dt):
   stats.distance += step
   if gravity_idx==3 and not game.boots:
    stats.flight += step
 previous = pos
 const Rooms := preload("res://station_rooms.gd")
 var room := Rooms.room_label(Rooms.room_at(game.pilot.global_position,game.DOCK))
 if room!=last_room:
  note("Entered "+room)
  last_room = room
 autosave += dt
 if autosave>=15:
  save()

func save():
 autosave = 0
 if live and not game.breach and game.is_node_ready():
  game.checkpoint.save_game(game,true)

func take(obj, fields: String) -> Dictionary:
 var row := {}
 for key in fields.split(" "):
  row[key] = obj.get(key)
 return row

func apply(obj, fields: String, row: Dictionary):
 for key in fields.split(" "):
  if not row.has(key):
   continue
  var current = obj.get(key)
  if current is Array and row[key] is Array:
   current.assign(row[key])
  elif typeof(current)==typeof(row[key]):
   obj.set(key,row[key])

func population() -> Array:
 var result := []
 var r = game.residents
 if r:
  for i in 3:
   result.append([r.actors[i],r.phys[i]])
 for k in game.get_node("WindowGarden").keepers.keepers:
  result.append([k.actor,k.phys])
 return result

func snapshot() -> Dictionary:
 var r = game.residents
 var garden = game.get_node("WindowGarden").keepers
 var data := {"stats":stats,"journal":journal,"threads":threads,"tracked":tracked,"props":[],
  "residents":r!=null,"people":[],"garden":take(garden,"reservoir vapour clock"),"keepers":[]}
 var drill = game.drill
 var drones := []
 for bot in drill.bots:
  var b: Dictionary = drill.bots[bot]
  drones.append([b.index,b.hp,bot.transform,b.dodge,b.next,b.offset])
 data["drill"] = {"shots":drill.shots,"hits":drill.hits,"clock":drill.clock,"elapsed":drill.elapsed,"drones":drones}
 for prop in game.props:
  data.props.append([prop.transform,prop.linear_velocity,prop.angular_velocity])
 data["carrying"] = game.props.find(game.held)
 for k in garden.keepers:
  data.keepers.append(take(k,KEEPER))
 if r:
  data["routine"] = take(r,ROUTINE)
  data["pip"] = take(r.pip,"task initial target target_id")
  if r.animal:
   data["animal"] = take(r.animal,"state alarm familiar target quiet")
 for pair in population():
  data.people.append([pair[0].transform,take(pair[1],BODY),take(r.disposition(pair[0]),SOCIAL) if r else {}])
 data["vitality"] = game.vitality.snapshot()
 data["medkits"] = game.medkits
 if game.get("supplies"):
  data["supplies"] = game.supplies.snapshot()
 if game.get("doors"):
  data["doors"] = game.doors.snapshot()
 if game.get("station_systems"):
  data["systems"] = game.station_systems.snapshot()
 return data

func valid(data, host) -> bool:
 if not data is Dictionary or not data.has_all(["stats","journal","threads","tracked","props","carrying","residents","people","garden","keepers"]):
  return false
 if not data.get("vitality",{}) is Dictionary or data.get("medkits",2) not in range(5):
  return false
 if data.has("supplies") and host.get("supplies") and not host.supplies.valid(data.supplies):
  return false
 if data.has("doors") and host.get("doors") and not host.doors.valid(data.doors):
  return false
 if data.has("systems") and host.get("station_systems") and not host.station_systems.valid(data.systems):
  return false
 for id in data.get("vitality",{}):
  var record = data.vitality[id]
  if id not in ["pilot","resident0","resident1","resident2","crew0","crew1","crew2","keeper0","keeper1"] or not record is Dictionary:
   return false
  var hp = record.get("health")
  if not (hp is float or hp is int) or not is_finite(hp) or hp<0 or hp>100 or (id=="pilot" and hp==0):
   return false
 if data.has("drill"):
  var saved = data.drill
  if not saved is Dictionary or not saved.get("drones") is Array or saved.drones.size()>6:
   return false
  for row in saved.drones:
   if not row is Array or row.size()!=6 or row[0] not in range(6) or row[1] not in range(1,4) or not row[2] is Transform3D:
    return false
 if not data.stats is Dictionary or not data.stats.has_all(stats.keys()) or not data.stats.time is Array or data.stats.time.size()!=4:
  return false
 for key in stats:
  if typeof(data.stats[key])!=typeof(stats[key]):
   return false
 if not data.threads is Array or data.threads.size()!=2 or not data.journal is Array or not data.tracked is String:
  return false
 for history in data.threads:
  if not history is Array:
   return false
  for line in history:
   if not line is String:
    return false
 for line in data.journal:
  if not line is String:
   return false
 for seconds in data.stats.time:
  if not seconds is float:
   return false
 if not data.garden is Dictionary or not data.keepers is Array or data.keepers.size()!=2 or not data.residents is bool:
  return false
 for row in data.keepers:
  if not row is Dictionary:
   return false
 if not data.get("pip",{}) is Dictionary or not data.get("animal",{}) is Dictionary:
  return false
 if data.residents and not data.get("routine") is Dictionary:
  return false
 if not data.people is Array or data.people.size()!=(5 if data.residents else 2):
  return false
 for row in data.people:
  if not row is Array or row.size()!=3 or not row[0] is Transform3D or not row[1] is Dictionary or not row[2] is Dictionary or row[1].get("mode") not in range(4):
   return false
 if not data.props is Array or data.props.size()!=host.props.size() or data.carrying not in range(-1,host.props.size()):
  return false
 for row in data.props:
  if not row is Array or row.size()!=3 or not row[0] is Transform3D or not row[1] is Vector3 or not row[2] is Vector3:
   return false
 return true

func restore(data: Dictionary):
 previous = Vector3.INF
 stats = data.stats
 journal = data.journal
 threads = data.threads
 tracked = data.tracked
 if (game.residents!=null)!=data.residents:
  game.toggle_residents()
 var r = game.residents
 if r:
  r.cancel()
  apply(r,ROUTINE,data.routine)
  apply(r.pip,"task initial target target_id",data.get("pip",{}))
  if r.animal and data.has("animal"):
   apply(r.animal,"state alarm familiar target quiet",data.animal)
 var garden = game.get_node("WindowGarden").keepers
 apply(garden,"reservoir vapour clock",data.garden)
 for i in garden.keepers.size():
  apply(garden.keepers[i],KEEPER,data.keepers[i])
 var pairs := population()
 for i in pairs.size():
  var row = data.people[i]
  pairs[i][0].transform = row[0]
  apply(pairs[i][1],BODY,row[1])
  if r:
   apply(r.disposition(pairs[i][0]),SOCIAL,row[2])
 if r:
  r.anya_prev_pos = r.actors[1].position
 game.medkits = clampi(int(data.get("medkits",2)),0,game.MEDKIT_MAX)
 game.vitality.restore(data.get("vitality",{}))
 if game.get("supplies"):
  game.supplies.restore(data.get("supplies",{}))
 if game.get("station_systems"):
  game.station_systems.restore(data.get("systems", {}))
 if game.get("doors"):
  game.doors.restore(data.get("doors",{}))
 for i in game.props.size():
  var p = game.props[i]
  p.transform = data.props[i][0]
  p.linear_velocity = data.props[i][1]
  p.angular_velocity = data.props[i][2]
  p.sleeping = false
 if data.carrying>=0:
  game._set_held(game.props[data.carrying])
 if data.has("drill"):
  var drill = game.drill
  apply(drill,"shots hits clock elapsed",data.drill)
  for bot in drill.bots:
   bot.collision_layer = 0
   bot.queue_free()
  drill.bots.clear()
  for row in data.drill.drones:
   drill.spawn(row[0])
   var bot = drill.bots.keys().back()
   var b = drill.bots[bot]
   b.hp = row[1]
   bot.transform = row[2]
   if bot is RigidBody3D:
    bot.linear_velocity = Vector3.ZERO
    bot.angular_velocity = Vector3.ZERO
   b.dodge = row[3]
   b.next = row[4]
   b.offset = row[5]
  drill.result.text = ""
  drill.result_timer = 0.0
 note("Restored station")
