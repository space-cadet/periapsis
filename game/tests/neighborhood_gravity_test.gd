extends "res://tests/lab_test.gd"

const Jev = preload("res://jev_agent.gd")
const PipAgent = preload("res://pip_agent.gd")
const PRIMARY := "~deepseek/deepseek-flash-latest"
const FAST := "google/gemma-4-26b-a4b-it"

func run():
 preload("res://api_settings.gd").loaded = true
 lab = load("res://atrium.tscn").instantiate()
 root.add_child(lab)
 pilot = lab.pilot
 var r = lab.residents
 await start_at(lab.DOCK*Vector3(1,0,10),PI)

 # 1. Neighborhood directory: every resident, keeper, and place is reachable at INF.
 var pip_ids: Array[String] = r.directory.neighborhood_ids(r,"pip")
 var anya_ids: Array[String] = r.directory.neighborhood_ids(r,"anya")
 var pip_expected: Array[String] = ["anya","skitter","dew","moss","gallery","arrivals","dock","planter","window_garden","lab"]
 var anya_expected: Array[String] = ["pip","skitter","dew","moss","gallery","arrivals","dock","planter","window_garden","lab"]
 pip_ids.sort()
 anya_ids.sort()
 pip_expected.sort()
 anya_expected.sort()
 check(pip_ids==pip_expected,"Pip sees exactly all other residents, keepers, and six places including Research Lab")
 check(anya_ids==anya_expected,"Anya sees exactly all other residents, keepers, and six places including Research Lab")
 var near_pip: Array[String] = r.directory.neighborhood_ids(r,"pip",6.0)
 check("dock" in near_pip and "window_garden" not in near_pip,"Finite radius restricts distant targets")
 check(r.directory.find_target(r,"pip","window_garden",6.0).is_empty(),"find_target obeys radius")
 check("Dew" in r.directory.describe_neighborhood(r,"pip"),"Neighborhood description includes Dew")

 # 2. Multi-floor route planning
 var r_pip_anya: Array[Vector3] = r.directory.plan_route(r.actors[0].position,r.actors[1].position,0,"resident")
 var r_pip_wg: Array[Vector3] = r.directory.plan_route(r.actors[0].position,Vector3(-13.2,0,0.5),0,"place")
 var r_anya_gal: Array[Vector3] = r.directory.plan_route(r.actors[1].position,Vector3(11,4,-10),1,"place")
 check(not r_pip_anya.is_empty() and r_pip_anya[-1].distance_to(r.actors[1].position+Vector3.UP*1.35)<3.0,"Route Pip->Anya")
 check(not r_pip_wg.is_empty() and r_pip_wg[-1].x<-12.0,"Route Pip->Window Garden")
 check(r_anya_gal.size()>=4 and r_anya_gal[-1].y>3.5,"Route Anya->Gallery upstairs")

 # 3. Dynamic tool validation & Jev parsing
 var pip_tool: Dictionary = PipAgent.tool_for(pip_ids)
 check("window_garden" in pip_tool.function.parameters.properties.target.enum,"Dynamic Pip tool includes window_garden")
 var pa := PipAgent.new()
 check(pa.accept([{"function":{"name":"assign_pip","arguments":'{"task":"guide_now","target":"anya"}'}}],0,pip_ids) and pa.target_id=="anya","Pip accepts target=anya")
 check(not pa.accept([{"function":{"name":"assign_pip","arguments":'{"task":"guide_now","target":"unknown_room"}'}}],0,pip_ids),"Pip rejects out-of-neighborhood target")
 check(pa.accept([{"function":{"name":"assign_pip","arguments":'{"task":"guide_when","target":"dew","gravity":"moon"}'}}],0,pip_ids) and pa.target_id=="dew" and pa.target==2,"Pip accepts conditional target=dew")

 var jev := Jev.new()
 var jp := jev.build_turn_payload("anya","earth","idle","Walk me to Pip.",r.directory.neighborhood(r,"anya"))
 check(jp.questions.target.criteria.has("pip") and jp.questions.target.criteria.has("gallery"),"Jev Anya payload includes live neighbors")
 var a_lead := jev.parse_turn("anya","idle",{"answers":{
  "needs_action":{"noul":0.99},
  "action":{"choice":"guide_now","confidence":0.99},
  "target":{"choice":"pip","confidence":0.99},
  "gravity":{"choice":"none","confidence":0.99},
  "remember":{"noul":0.0},
  "reply_complexity":{"choice":"simple","confidence":0.9}
 }},PRIMARY,FAST,anya_ids)
 check(a_lead.tool=="lead_to" and a_lead.args=={"target":"pip"},"Jev routes Anya lead_to pip")
 var a_when := jev.parse_turn("anya","idle",{"answers":{
  "needs_action":{"noul":0.98},
  "action":{"choice":"guide_when","confidence":0.98},
  "target":{"choice":"gallery","confidence":0.99},
  "gravity":{"choice":"moon","confidence":0.97},
  "remember":{"noul":0.0},
  "reply_complexity":{"choice":"simple","confidence":0.9}
 }},PRIMARY,FAST,anya_ids)
 check(a_when.tool=="lead_to" and a_when.args=={"target":"gallery","when_gravity":"moon"},"Jev routes Anya conditional gallery")
 var a_bad := jev.parse_turn("anya","idle",{"answers":{
  "needs_action":{"noul":0.99},
  "action":{"choice":"guide_now","confidence":0.99},
  "target":{"choice":"mars_base","confidence":0.99},
  "gravity":{"choice":"none","confidence":0.99},
  "remember":{"noul":0.0},
  "reply_complexity":{"choice":"simple","confidence":0.9}
 }},PRIMARY,FAST,anya_ids)
 check(a_bad.tool=="","Jev rejects out-of-neighborhood target")
 var a_cancel := jev.parse_turn("anya","escorting",{"answers":{
  "needs_action":{"noul":0.99},
  "action":{"choice":"cancel","confidence":0.99},
  "target":{"choice":"none","confidence":0.99},
  "gravity":{"choice":"none","confidence":0.99},
  "remember":{"noul":0.0},
  "reply_complexity":{"choice":"simple","confidence":0.9}
 }},PRIMARY,FAST,anya_ids)
 check(a_cancel.tool=="cancel_guide","Jev routes Anya cancel_guide")

 # 4. Physical escort: Pip guides to Anya; Anya guides upstairs to Gallery and returns home.
 r.start_guide(0,"anya")
 check(r.guiding and r.pip_target_id=="anya","Pip begins escort to Anya")
 for _i in 650:
  var p_off := Vector3(0,-1.3,-1.5) if (r.actors[0].position.x < -3.5 and r.actors[0].position.z > 4.0) else Vector3(0,-1.3,1.5)
  pilot.position = lab.DOCK*(r.actors[0].position+p_off)
  pilot.velocity = Vector3.ZERO
  await ticks(1)
  if not r.guiding:
   break
 check(not r.guiding and r.actors[0].position.distance_to(r.actors[1].position+Vector3.UP*1.35)<3.2,"Pip arrived near Anya")
 r.returning = false
 r.pip_route.clear()
 r.actors[0].position = r.PATH[0]
 r.phys[0].reset_grounded(r.PATH[0], 0)

 r.assign_anya_guide("gallery",2)
 check(r.anya_task=="guide_when" and not r.anya_guiding,"Anya holds on Earth")
 lab.set_gravity(2)
 r.talking = 1
 await ticks(3)
 check(r.anya_guiding and r.anya_target_id=="gallery","Anya starts gallery escort on Moon")
 r.talking = -1
 for _i in 3600:
  var a_off := Vector3(0,0.05,-1.5) if (r.actors[1].position.x < -3.5 and r.actors[1].position.z > 4.0 and r.actors[1].position.y < 1.0) else Vector3(0,0.05,1.5)
  pilot.position = lab.DOCK*(r.actors[1].position+a_off)
  pilot.velocity = Vector3.ZERO
  await ticks(1)
  if not r.anya_guiding:
   break
 check(not r.anya_guiding and r.actors[1].position.y>3.5,"Anya reached upper gallery")
 for _i in 3600:
  pilot.velocity = Vector3.ZERO
  if not r.anya_returning:
   break
  await ticks(1)
 check(not r.anya_returning and r.actors[1].position.distance_to(r.ANYA_HOME)<2.5,"Anya returned to arrivals")

 # 5. Gravity responses across all 4 resident types (natural physics + articulated Anya)
 lab.set_gravity(0)
 r.actors[0].position = r.PATH[0]
 r.actors[1].position = r.ANYA_HOME
 r.phys[0].reset_grounded(r.PATH[0],0)
 r.phys[1].reset_grounded(r.ANYA_HOME,0)
 r.phys[2].reset_grounded(Vector3(-5,.35,-1),0)
 await start_at(lab.DOCK*Vector3(-5,0,2.5),PI)
 await ticks(20)
 check(not r.pip_body.airborne and r.phys[0].mode==0,"Pip grounded on Earth")
 check(r.anya_body.rig != null and r.anya_body.rig.get_bone_count()==53 and r.phys[1].mode==0,"Articulated Anya grounded on Earth")

 # Skitter approach distance on Earth vs Moon (Zero G floats naturally via ResidentPhysics)
 var d_earth := 0.0
 var d_moon := 0.0
 for pair in [[0,"earth"],[2,"moon"]]:
  lab.set_gravity(pair[0])
  r.actors[2].position = Vector3(-5,.35,-1)
  r.phys[2].reset_grounded(Vector3(-5,.35,-1),pair[0])
  if r.animal:
   r.animal.alarm = 0.0
   r.animal.quiet = 0.0
   r.animal.attention = 0.0
   r.animal.state = "forage"
  var before: Vector3 = r.actors[2].position
  pilot.position = lab.DOCK*Vector3(-5,0,3.2)
  pilot.velocity = Vector3.ZERO
  await ticks(45)
  var dist: float = before.distance_to(r.actors[2].position)
  if pair[0]==0: d_earth = dist
  else: d_moon = dist
 print("SKITTER 0.5s travel earth=",d_earth," moon=",d_moon)
 check(d_moon>d_earth+0.05,"Skitter moves faster in Moon than Earth")

 # Zero G lifts skitter, Pip, Anya, and Window Garden keepers naturally via ResidentPhysics
 lab.set_gravity(3)
 await ticks(45)
 check(r.phys[2].mode==1 and r.phys[2].height_above_deck(r.actors[2].position)>0.15,"Skitter floats naturally in Zero G")
 check(r.phys[0].mode==1 and r.pip_body.airborne,"Pip floats naturally in Zero G")
 check(r.phys[1].mode==1 and r.anya_body.position.y>0.5,"Anya floats naturally around CoM in Zero G")
 var wg = lab.get_node("WindowGarden").keepers
 var dew = wg.keepers[0]
 check(dew.phys.mode==1 and dew.phys.height_above_deck(dew.actor.position)>0.15,"Keeper Dew floats naturally in Zero G")
 lab.set_gravity(0)
 await ticks(200)
 check(r.phys[0].mode==0 and r.phys[1].mode==0 and r.phys[2].mode==0,"Residents fall and upright themselves on Earth")

 print("NEIGHBORHOOD_GRAVITY failures ",failures)
 quit(int(failures>0))
