extends Node3D

var keepers := preload("res://garden_keepers.gd").new()

func barrier(at: Vector3, size: Vector3):
 var body := StaticBody3D.new()
 var shape := BoxShape3D.new()
 shape.size = size
 var collider := CollisionShape3D.new()
 collider.shape = shape
 body.add_child(collider)
 add_child(body)
 body.position = at

func _ready():
 var model := preload("res://art_model.gd").load_scene("window_garden")
 add_child(model)
 add_child(keepers)
 # Lift tile tops above the plaza seams without introducing a collision step.
 model.position.y = .006
 for label in ["Panorama","Seat","Water recovery"]:
  var module: Node3D = model.find_child(label,true,false)
  var mesh: MeshInstance3D = module.get_child(0)
  mesh.create_trimesh_collision()
 # The windows have no glass mesh. Close the space between the mullions.
 barrier(Vector3(0,2.9,-2.8),Vector3(23,5.8,.12))
 # Keep the service space behind the glazing inaccessible from either end.
 for side in [-1,1]:
  barrier(Vector3(side*11.45,2.9,-3.3),Vector3(.1,5.8,1.1))
