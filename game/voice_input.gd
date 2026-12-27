extends Node

signal update(kind: String, text: String)
var bridge
var activity
var helper := {}
var listening := false
var buffer := ""
var deadline := 0

func start():
 cancel()
 deadline = Time.get_ticks_msec()+40000
 listening = true
 if OS.get_name()=="Android":
  if not "android.permission.RECORD_AUDIO" in OS.get_granted_permissions():
   OS.request_permission("RECORD_AUDIO")
   accept("error Allow microphone access, then tap Speak again.")
   return
  bridge = JavaClassWrapper.wrap("org.periapsis.asterion.StationVoice")
  if bridge:
   activity = Engine.get_singleton("AndroidRuntime").getActivity()
   bridge.command(activity,"start")
   return
 elif OS.get_name()=="macOS":
  var path := ProjectSettings.globalize_path("res://").path_join("../Builds/StationVoice").simplify_path()
  if FileAccess.file_exists(path):
   helper = OS.execute_with_pipe(path,[],false)
   if not helper.is_empty():
    return
 accept("error Voice input unavailable. Use the launcher or check speech settings.")

func done():
 if bridge:
  bridge.command(activity,"done")
 elif not helper.is_empty():
  helper.stdio.store_line("done")
  helper.stdio.flush()

func cancel():
 listening = false
 if bridge:
  bridge.command(activity,"cancel")
  bridge = null
 if not helper.is_empty() and OS.is_process_running(helper.pid):
  OS.kill(helper.pid)
 helper = {}
 buffer = ""

func accept(line: String):
 if not listening or line.is_empty():
  return
 var kind := line.get_slice(" ",0)
 var text := line.substr(kind.length()).strip_edges().left(220)
 if kind in ["final","error"]:
  cancel()
 update.emit(kind,text)

func _process(_dt):
 if not listening:
  return
 if Time.get_ticks_msec()>deadline:
  accept("error Listening timed out. Try again.")
 elif bridge:
  accept(bridge.poll())
 elif not helper.is_empty():
  var bytes: PackedByteArray = helper.stdio.get_buffer(8192)
  if bytes.is_empty() and not OS.is_process_running(helper.pid):
   accept("error Check microphone and Speech Recognition permissions.")
   return
  buffer += bytes.get_string_from_utf8()
  while "\n" in buffer:
   var end := buffer.find("\n")
   var line := buffer.left(end)
   buffer = buffer.substr(end+1)
   accept(line)

func _exit_tree():
 cancel()
