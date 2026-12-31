extends RefCounted

# Personal tendencies persist while this population is in the station.
# Caution sets flight distance, curiosity delays retreat, attachment favours company.
var caution := .5
var curiosity := .5
var attachment := 0.0
var resolve := 0.0
var stress := 0.0
var danger_weight := 0.0
var danger_at := Vector3.ZERO
var last_threat_kind := ""
var last_threat_at := -1.0
var last_update := 0.0

func _init(identity := ""):
 match identity:
  "pip":
   caution = .25
   curiosity = .55
   resolve = .95
  "anya":
   curiosity = .85
   attachment = .92
  "skitter":
   caution = .93
   curiosity = .18
   attachment = .58
  "Dew":
   caution = .81
   curiosity = .28
  "Moss":
   caution = .38
   curiosity = .76
  "crew_engineer":
   caution = .42
   curiosity = .62
   attachment = .45
   resolve = .58
  "crew_security":
   caution = .22
   curiosity = .48
   attachment = .35
   resolve = .90
  "crew_scientist":
   caution = .60
   curiosity = .92
   attachment = .40
   resolve = .38

func settle(clock: float):
 # Twenty seconds of quiet halves the effect of recent scares.
 var decay := pow(.5,maxf(0,clock-last_update)/20.0)
 stress *= decay
 danger_weight *= decay
 last_update = clock

func scare(clock: float, location: Vector3, intensity: float, kind := "danger"):
 settle(clock)
 danger_weight = intensity
 danger_at = location
 last_threat_kind = kind
 last_threat_at = clock
 stress = minf(1.0,stress+intensity)

func flight_distance() -> float:
 return 3.0+3.0*(caution-curiosity)+4.0*stress

func defence_distance() -> float:
 return 2.0+4.0*(1.0-resolve)+4.0*stress
