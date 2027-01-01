extends "res://tests/lab_test.gd"

func total(g) -> float:
 var amount: float = g.reservoir+g.vapour
 for k in g.keepers:
  amount += k.water+k.moisture
 return amount

func run():
 lab = load("res://atrium.tscn").instantiate()
 root.add_child(lab)
 pilot = lab.pilot
 var g = lab.get_node("WindowGarden").keepers
 var dew = g.keepers[0]
 var moss = g.keepers[1]
 var initial := total(g)
 check(lab.residents.actors.size()==3 and g.keepers.size()==2,"Original trio plus two gardeners")
 check(dew.body.thorax!=moss.body.thorax and dew.body.thorax.mesh==moss.body.thorax.mesh,"Independent poses and shared geometry")
 await start_at(g.to_global(Vector3(dew.lane,0,2.95)),PI)
 await ticks(200)
 check(dew.blocked and dew.water==0 and "Dew" in g.describe(),"Player blocks empty keeper")
 check(moss.task=="rest" and moss.moisture>g.DRY,"Moist bed waits")
 await ticks(35)
 check(moss.task=="collect" and dew.blocked,"Independent dry threshold")
 await start_at(lab.DOCK*Vector3(1,0,10),PI)
 var loaded := false
 var opened := false
 var error := 0.0
 var bad_transfer := false
 var bad_level := false
 for i in 5600:
  var before: float = dew.water
  await physics_frame
  error = maxf(error,absf(total(g)-initial))
  loaded = loaded or dew.water>.5
  opened = opened or dew.petals[0].rotation.x>-.35
  if dew.water>before and absf(dew.actor.position.z-(g.SOURCE-.32))>.001:
   bad_transfer = true
  if dew.water<before and absf(dew.actor.position.z-(dew.outlet+.38))>.001:
   bad_transfer = true
  for k in g.keepers:
   if k.water<0 or k.water>g.CAPACITY+.00001 or k.moisture<0 or k.moisture>1:
    bad_level = true
 check(loaded and opened and not bad_transfer,"Fill at dock, water at roots and bloom")
 check(dew.trips>=2 and moss.trips>=2,"Both repeat as soil dries")
 check(not bad_level and error<.00001,"Water accounting")
 lab.toggle_residents()
 await ticks(3)
 check(not dew.actor.visible and not moss.actor.visible,"Empty plaza")
 var saved := total(g)
 await ticks(50)
 check(total(g)==saved,"No transfers during empty plaza")
 lab.toggle_residents()
 await ticks(3)
 check(dew.actor.visible and moss.actor.visible,"Keepers restored")
 print("WATER failures ",failures," trips ",dew.trips,"/",moss.trips," max error ",error)
 await finish_test(int(failures>0))
