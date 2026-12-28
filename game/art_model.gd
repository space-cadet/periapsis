extends RefCounted

# Keep authoring files outside res://. Android carries only the exported GLB bytes.
static func load_scene(id: String) -> Node3D:
 var path := "res://"+id+".bytes"
 if not FileAccess.file_exists(path):
  path = ProjectSettings.globalize_path("res://").path_join("../art/%s/%s.glb" % [id,id]).simplify_path()
 var doc := GLTFDocument.new()
 var state := GLTFState.new()
 if doc.append_from_buffer(FileAccess.get_file_as_bytes(path),"res://",state)!=OK:
  push_error("Cannot load "+path)
  return null
 return doc.generate_scene(state)
