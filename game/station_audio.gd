extends Node

const VOICES := {"bm_george":"George · UK","bf_emma":"Emma · UK","bm_fable":"Fable · UK","af_heart":"Heart · US","af_bella":"Bella · US","am_michael":"Michael · US","system":"System English"}
var choices := ["bm_george","af_heart"]
var player := AudioStreamPlayer.new()
var worker := {}
var buffer := ""
var serial := 0
var pending := ""
var speaker := 0
var deadline := 0
var base := ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
var enabled := false
var test_audio := false

func _ready():
 process_mode = Node.PROCESS_MODE_ALWAYS
 add_child(player)
 enabled = OS.get_name()=="macOS" and FileAccess.file_exists(base+"/Builds/voices/env/bin/python") and FileAccess.file_exists(base+"/Builds/voices/voices-v1.0.bin")
 var config := ConfigFile.new()
 config.load("user://station-voices.cfg")
 for i in 2:
  var key: String = config.get_value("voices",str(i),choices[i])
  choices[i] = key if enabled and VOICES.has(key) else "system"

func change(i: int):
 var names := VOICES.keys()
 choices[i] = names[(names.find(choices[i])+1)%names.size()] if enabled else "system"
 var config := ConfigFile.new()
 for j in 2:
  config.set_value("voices",str(j),choices[j])
 config.save("user://station-voices.cfg")

func stop():
 serial += 1
 pending = ""
 player.stop()
 if DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
  DisplayServer.tts_stop()

func busy() -> bool:
 return pending!="" or player.playing or (DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH) and DisplayServer.tts_is_speaking())

func system_voice(line: String):
 pending = ""
 if not DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
  return
 var voices := DisplayServer.tts_get_voices_for_language("en")
 if voices.is_empty():
  return
 var preferred := "Daniel" if speaker==0 else "Samantha"
 var chosen := voices[0]
 for id in voices:
  if preferred in id:
   chosen = id
   break
 DisplayServer.tts_speak(line,chosen,90,1.0,1.0,0,true)

func speak(line: String,i: int):
 stop()
 if DisplayServer.get_name()=="headless" and not test_audio:
  return
 speaker = i
 if choices[i]=="system" or not enabled:
  system_voice(line)
  return
 if worker.is_empty():
  worker = OS.execute_with_pipe(base+"/Builds/voices/env/bin/python",["-u",base+"/tools/voice_worker.py"],false)
  buffer = ""
 if worker.is_empty():
  system_voice(line)
  return
 pending = line
 deadline = Time.get_ticks_msec()+30000
 worker.stdio.store_line(JSON.stringify({"voice":choices[i],"text":line,"id":serial}))
 worker.stdio.flush()

func _process(_dt):
 if worker.is_empty():
  return
 for i in 16:
  var bytes: PackedByteArray = worker.stdio.get_buffer(65536)
  if bytes.is_empty():
   break
  buffer += bytes.get_string_from_ascii()
  while "\n" in buffer:
   var end := buffer.find("\n")
   var fields := buffer.left(end).split(" ",false,2)
   buffer = buffer.substr(end+1)
   if fields.size()!=3 or int(fields[0])!=serial or pending.is_empty():
    continue
   if int(fields[1])<=0:
    system_voice(pending)
    continue
   var sample := AudioStreamWAV.new()
   sample.format = AudioStreamWAV.FORMAT_16_BITS
   sample.mix_rate = int(fields[1])
   sample.data = Marshalls.base64_to_raw(fields[2])
   pending = ""
   player.stream = sample
   player.play()
 if not OS.is_process_running(worker.pid) or (pending!="" and Time.get_ticks_msec()>deadline):
  shutdown()
  if pending!="":
   system_voice(pending)

func shutdown():
 if not worker.is_empty() and OS.is_process_running(worker.pid):
  OS.kill(worker.pid)
 worker = {}

func _exit_tree():
 shutdown()
