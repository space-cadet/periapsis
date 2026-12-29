extends Node

# All clips are 24 kHz signed PCM16. Only the score is stereo.
const DEFAULTS := {"Station":55,"Footsteps":75,"Objects":80,"Creatures":85,"Falls":80,"Breathing":50,"Combat":85,"Music":0}
const LOOPS := {"Station":"air","Breathing":"breath","Music":"score"}
const BASE := {"Station":-21.0,"Breathing":-10.0,"Music":-12.0}
var levels := DEFAULTS.duplicate()
var prefs := "user://station-sound.cfg"
var game
var clips := {}
var loops := {}
var steps := {}
var positions := {}
var modes := {}
var speeds := {}
var contacts := {}
var last_held
var previous_y := 0.0
var exertion := 0.0
var elapsed := 0.0
var voices := []
signal played(category: String, clip: String)

func _ready():
 game = get_parent()
 if "--test-controls" in OS.get_cmdline_user_args():
  prefs = "user://test-station-sound.cfg"
 load_levels()
 for key in ["air","breath","step","lift","clank","scuttle","score"]:
  var data := FileAccess.get_file_as_bytes("res://audio/"+key+".bytes")
  if data.is_empty():
   push_error("Missing station sound "+key)
   continue
  var clip := AudioStreamWAV.new()
  clip.stereo = key=="score"
  clip.format = AudioStreamWAV.FORMAT_16_BITS
  clip.mix_rate = 24000
  clip.data = data
  if key in LOOPS.values():
   clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
   clip.loop_end = data.size()/(4 if clip.stereo else 2)
  clips[key] = clip
 for category in LOOPS:
  var player := AudioStreamPlayer.new()
  add_child(player)
  player.stream = clips[LOOPS[category]]
  loops[category] = player
 for i in 14:
  var voice := AudioStreamPlayer3D.new()
  voice.unit_size = 3.5
  voice.max_distance = 24
  voice.max_db = 0
  add_child(voice)
  voices.append(voice)
 for body in game.cargo+game.props:
  body.max_contacts_reported = 4
  body.contact_monitor = true
  body.body_entered.connect(impact.bind(body))

func load_levels():
 var cfg := ConfigFile.new()
 if cfg.load(prefs)==OK:
  for key in levels:
   levels[key] = clampi(cfg.get_value("volume",key,DEFAULTS[key]),0,100)

func change(key: String, level: int):
 levels[key] = clampi(level,0,100)
 var cfg := ConfigFile.new()
 for group in levels:
  cfg.set_value("volume",group,levels[group])
 if cfg.save(prefs)!=OK:
  game.info("Could not save sound preferences")
 if key in loops:
  refresh_loop(key)
 for v in voices:
  if v.playing and v.get_meta("category","")==key:
   v.stop()

func gain(category: String) -> float:
 return linear_to_db(maxf(.0001,levels[category]/100.0))

func refresh_loop(category: String):
 var player: AudioStreamPlayer = loops[category]
 if not levels[category]:
  if player.playing:
   player.stop()
  return
 var db: float = BASE[category]+gain(category)
 if category=="Breathing":
  player.pitch_scale = .98+exertion*.45
  db += exertion*7
 elif category=="Music" and game.residents and game.residents.talking>=0:
  db -= 9
 player.volume_db = db
 if not player.playing:
  player.play()

func cue(category: String,key: String,at: Vector3,db: float,pitch := 1.0):
 if not levels[category] or not clips.has(key) or at.distance_to(game.head.global_position)>24:
  return
 for voice in voices:
  if voice.playing:
   continue
  voice.set_meta("category",category)
  voice.global_position = at
  voice.stream = clips[key]
  voice.volume_db = db+gain(category)
  voice.pitch_scale = pitch*randf_range(.93,1.07)
  voice.play()
  played.emit(category,key)
  return

func impact(other: Node, body: RigidBody3D):
 if elapsed<.45 or body==game.held or elapsed<contacts.get(body,0.0):
  return
 var speed: float = speeds.get(body,Vector3.ZERO).length()
 if other is RigidBody3D:
  speed = (speeds.get(body,Vector3.ZERO)-speeds.get(other,Vector3.ZERO)).length()
  if elapsed<contacts.get(other,0.0):
   return
  contacts[other] = elapsed+.15
 if speed<.65:
  return
 contacts[body] = elapsed+.15
 cue("Objects","clank",body.global_position,clampf(-15+speed*2,-14,0),clampf(1.25-body.mass*.03,.62,1.2))

func stride(actor: Node3D,grounded: bool,creature: bool,mode: int):
 var id := actor.get_instance_id()
 var pos := actor.global_position
 var diff: Vector3 = pos-positions.get(id,pos)
 positions[id] = pos
 if modes.get(id,0)==2 and mode in [0,3]:
  cue("Falls","step",pos,-4,.72 if not creature else 1.6)
 modes[id] = mode
 if not grounded or diff.length()>.75:
  steps[id] = 0.0
  return
 var distance: float = steps.get(id,0.0)+Vector2(diff.x,diff.z).length()
 var spacing := .52 if creature else (1.52 if actor==game.pilot else .8)
 if distance>=spacing:
  distance -= spacing
  if creature:
   cue("Creatures","scuttle",pos,-1,1.18)
  else:
   cue("Footsteps","step",pos,-5 if actor==game.pilot else -9)
 steps[id] = distance

func _physics_process(dt: float):
 elapsed += dt
 var pilot: CharacterBody3D = game.pilot
 var grounded: bool = pilot.is_on_floor() and (game.gravity_index!=3 or game.boots)
 var effort := clampf(pilot.velocity.length()/7,0,1) if grounded else 0.0
 exertion = move_toward(exertion,effort,dt*(.48 if effort>exertion else .12))
 for category in loops:
  refresh_loop(category)
 if grounded and previous_y< -1.6:
  cue("Falls","step",pilot.global_position,minf(0,-10-previous_y*1.5),.68)
 previous_y = pilot.velocity.y
 stride(pilot,grounded,false,0)
 if last_held!=game.held:
  if game.held:
   cue("Objects","lift",game.held.global_position,-2)
  elif is_instance_valid(last_held):
   cue("Objects","lift",last_held.global_position,-9,.72)
  last_held = game.held
 for body in game.cargo+game.props:
  speeds[body] = body.linear_velocity
 var r = game.residents
 if not r:
  return
 for i in [1,2]:
  stride(r.actors[i],r.phys[i].mode==0,i==2,r.phys[i].mode)
 for k in game.get_node("WindowGarden").keepers.keepers:
  stride(k.actor,k.phys.mode==0,true,k.phys.mode)

func _exit_tree():
 for voice in voices+loops.values():
  voice.stop()
