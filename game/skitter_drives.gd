extends RefCounted

# No access to the scientists' plans. React only to movement and visible company.
const HOME := Vector3(-5,.35,-1)
var state := "forage"
var alarm := 0.0
var familiar := 0.0
var previous := []
var speeds := [0.0,0.0]
var attention := 0.0
var target := HOME
var quiet := 0.0

func choose(r,dt: float,visitor: Vector3) -> Vector3:
 var pet: Vector3 = r.actors[2].position
 if not previous:
  previous = [r.actors[0].position,r.actors[1].position]
 for i in 2:
  var at: Vector3 = r.actors[i].position
  speeds[i] = lerpf(speeds[i],at.distance_to(previous[i])/dt,minf(1,dt*18))
  previous[i] = at
 alarm = maxf(0,alarm-dt)
 if r.fed>0:
  state = "eat"
  familiar = minf(1,familiar+dt*.18)
  quiet = 0
  return Vector3(pet.x,.22,pet.z)
 attention -= dt
 if attention<=0:
  attention = .10
  var sees_visitor: bool = visitor.distance_to(pet)<5 and r.visible_to_player(pet)
  var sees_guide: bool = r.encounter.sees(2,0,5.5)
  var sees_scientist: bool = r.encounter.sees(2,1,10)
  if (sees_visitor and r.game.pilot.velocity.length()>1.4+familiar) or (sees_guide and speeds[0]>1.05) or (sees_scientist and speeds[1]>1.3):
   alarm = 2.0
   quiet = 0
  if alarm>0:
   state = "hide"
   target = HOME
  elif quiet>16:
   state = "rest"
   target = HOME
   if quiet>20:
    quiet = 0
  elif sees_visitor and r.game.pilot.velocity.length()<.6:
   approach(pet,visitor,1.5-.6*familiar,"visitor")
  elif sees_scientist and speeds[1]<.25:
   approach(pet,r.actors[1].position,1.15,"anya")
  elif sees_guide and speeds[0]<.2:
   approach(pet,r.actors[0].position,1.4,"pip")
  else:
   state = "forage"
   target = HOME
 if state in ["anya","pip","visitor","rest"]:
  quiet += dt
 return target

func approach(pet: Vector3,at: Vector3,gap: float,who: String):
 state = who
 at.y = .35
 target = at.move_toward(pet,gap)
 target.x = clampf(target.x,-8.8,5.9)
 target.z = clampf(target.z,-1,5.4)
