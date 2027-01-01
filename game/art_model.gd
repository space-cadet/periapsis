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

static func extract_meshes(scene: Node, offset := Transform3D.IDENTITY) -> Array:
 var entries := []
 for node in scene.find_children("*", "MeshInstance3D", true, false):
  var mi := node as MeshInstance3D
  if not mi.mesh:
   continue
  var rel := Transform3D.IDENTITY
  var cur: Node = mi
  while cur and cur != scene:
   if cur is Node3D:
    rel = (cur as Node3D).transform * rel
   cur = cur.get_parent()
  entries.append({"mesh":mi.mesh,"transform":offset * rel,"material":mi.material_override})
 return entries

static func apply_material_to_subtree(node: Node, mat: Material):
 if node == null:
  return
 if node is MeshInstance3D:
  (node as MeshInstance3D).material_override = mat
 for mi in node.find_children("*", "MeshInstance3D", true, false):
  (mi as MeshInstance3D).material_override = mat

static func collect_cyan_materials(node: Node, out: Array[StandardMaterial3D]):
 if node == null:
  return
 var meshes := node.find_children("*", "MeshInstance3D", true, false)
 if node is MeshInstance3D:
  meshes.append(node)
 for child in meshes:
  var mi := child as MeshInstance3D
  if not mi.mesh:
   continue
  for i in mi.mesh.get_surface_count():
   var mat := mi.get_active_material(i) as StandardMaterial3D
   if mat and (mat.resource_name.contains("CyanEnergy") or node.name == "PadRing"):
    var copy := mat.duplicate() as StandardMaterial3D
    copy.emission_enabled = true
    copy.albedo_color = Color("5ef2ff")
    copy.emission = Color("4ce4f6")
    mi.set_surface_override_material(i, copy)
    out.append(copy)

static func prepare_humanoid(node: Node, margin := 0.0):
 # MPFB2 glTF exports set alphaMode=BLEND + doubleSided=true on skin/clothes/eyes,
 # which disables depth write on faces so backfaces/skull/sockets bleed through.
 for child in node.find_children("*", "MeshInstance3D", true, false):
  var mi := child as MeshInstance3D
  if mi == null or mi.mesh == null:
   continue
  if margin > 0.0:
   mi.extra_cull_margin = margin
  for s in mi.mesh.get_surface_count():
   var mat := mi.get_active_material(s)
   if mat == null or not (mat is BaseMaterial3D):
    continue
   var bm := mat.duplicate() as BaseMaterial3D
   var mname := (bm.resource_name + " " + mi.name).to_lower()
   if "toigo_female_suit" in mname:
    bm.albedo_color = Color(0.68, 0.67, 0.62, 1.0)
    bm.roughness = 0.72
   if "glasses" in mname:
    bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    bm.cull_mode = BaseMaterial3D.CULL_BACK
   elif "eyebrow" in mname or "eyelash" in mname or "ponytail" in mname or "braid" in mname or "short0" in mname or "hair" in mname:
    bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
    bm.alpha_scissor_threshold = 0.45
    bm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
    bm.cull_mode = BaseMaterial3D.CULL_DISABLED
   else:
    # Skin (.body), eyes (low-poly), clothes, shoes -> strictly opaque with depth write & backface culling
    bm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
    bm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
    bm.cull_mode = BaseMaterial3D.CULL_BACK
   mi.set_surface_override_material(s, bm)
