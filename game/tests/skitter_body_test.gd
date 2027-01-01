extends "res://tests/lab_test.gd"

func run():
 lab = load("res://atrium.tscn").instantiate()
 root.add_child(lab)
 pilot = lab.pilot
 await start_at(lab.DOCK*Vector3(1,0,10),PI)
 var r = lab.residents
 r.set_physics_process(false)
 var body = r.skitter_body
 var pet = r.actors[2]
 check(body.legs.size()==6 and body.feelers.size()==2,"Articulated skitter loaded")
 if failures:
  await finish_test(1)
  return
 check(body.find_children("*","MeshInstance3D",true,false).size()==32,"32 meshes")
 check(body.to_local(body.head.global_position).z>0 and pet.to_local(body.head.global_position).z<0,"Faces actor forward")
 var initial := .17 # Neutral thorax height, before settling.
 var lowest := INF
 var highest := -INF
 var level_error := 0.0
 var tripod := false
 var idle_yaw := 0.0
 var feeler_motion := 0.0
 for i in 540:
  var feeding := i>=270 and i<390
  var walking := i>=90 and i<240
  pet.position.y = .22 if feeding else .35
  var interest := Vector3(2,1,-2) if i>=390 else Vector3.ZERO
  body.animate(1.0/90,.65/90 if walking else 0.0,feeding,i<90,i>=480,interest)
  var contacts := 0
  for leg in body.legs:
   var pad: Node3D = leg.pad
   var height: float = r.to_local(pad.global_position).y-.02
   lowest = minf(lowest,height)
   highest = maxf(highest,height)
   level_error = maxf(level_error,pad.global_basis.y.distance_to(Vector3.UP))
   if absf(height)<.0001:
    contacts += 1
  if walking and contacts==3:
   tripod = true
  if i==89:
   idle_yaw = body.head.rotation.y
   check(body.thorax.position.y<initial-.02,"Settles at rest")
  if i<90:
   feeler_motion = maxf(feeler_motion,absf(body.feelers[0].rotation.x-body.feelers[1].rotation.x))
  if i==380:
   check(body.thorax.position.y<initial-.05 and body.neck.rotation.x>.5,"Lowers body and neck to feed")
  if i==475:
   check(body.head.rotation.y<-.4 and body.head.rotation.x<0 and body.head.rotation.y!=idle_yaw,"Looks towards visitor")
 check(feeler_motion>.1 and body.feelers[0].rotation.x<-.5,"Independent feelers and startle")
 check(tripod and highest>.04,"Tripod swing")
 check(lowest>-.0001 and level_error<.0001,"No sinking or tilted pads")
 print("SKITTER failures ",failures," pad clearance ",lowest," to ",highest," level error ",level_error)
 await finish_test(int(failures>0))
