extends RefCounted
## Single source of truth for Bay 01 playable spacecraft hulls and ship hardpoint turrets (T28b).
## Default shuttle + ship_autocannon preserve exact legacy handling and node invariants.

const DEFAULT_SHIP := "shuttle"
const DEFAULT_TURRET := "ship_autocannon"

const SHIP_ORDER := [
	"shuttle",
	"human_interceptor",
	"human_freighter",
	"human_recon_drone",
]

const TURRET_ORDER := [
	"ship_autocannon",
	"ship_rail_turret",
	"ship_missile_pod",
]

const SHIPS := {
	"shuttle": {
		"id": "shuttle",
		"label": "Orbital Utility Shuttle",
		"short_label": "SHUTTLE",
		"model_id": "shuttle",
		"mass": 1800.0,
		"thrust_mult": 1.0,
		"turn_mult": 1.0,
		"hull_hp": 100.0,
		"capsule_radius": 0.85,
		"capsule_height": 4.2,
		"hull_y": 0.88,
		"cockpit_pos": Vector3(0.0, 1.38, -0.52),
		"chase_pos": Vector3(0.0, 3.2, 8.2),
		"hardpoints": [Vector3(-0.52, 0.56, -2.05), Vector3(0.52, 0.56, -2.05)],
		"turret_scale": 0.24,
	},
	"human_interceptor": {
		"id": "human_interceptor",
		"label": "Valkyrie Interceptor",
		"short_label": "INTERCEPTOR",
		"model_id": "human_interceptor",
		"mass": 1350.0,
		"thrust_mult": 1.35,
		"turn_mult": 1.30,
		"hull_hp": 90.0,
		"capsule_radius": 0.90,
		"capsule_height": 5.4,
		"hull_y": 0.98,
		"cockpit_pos": Vector3(0.0, 1.48, -1.25),
		"chase_pos": Vector3(0.0, 3.6, 10.5),
		"hardpoints": [Vector3(-1.45, 0.82, -1.85), Vector3(1.45, 0.82, -1.85)],
		"turret_scale": 0.34,
	},
	"human_freighter": {
		"id": "human_freighter",
		"label": "Atlas Cargo Freighter",
		"short_label": "FREIGHTER",
		"model_id": "human_freighter",
		"mass": 3600.0,
		"thrust_mult": 0.72,
		"turn_mult": 0.68,
		"hull_hp": 165.0,
		"capsule_radius": 1.35,
		"capsule_height": 8.6,
		"hull_y": 1.55,
		"cockpit_pos": Vector3(0.0, 2.35, -4.65),
		"chase_pos": Vector3(0.0, 5.4, 16.5),
		"hardpoints": [Vector3(-1.85, 1.15, -3.4), Vector3(1.85, 1.15, -3.4)],
		"turret_scale": 0.42,
	},
	"human_recon_drone": {
		"id": "human_recon_drone",
		"label": "Kestrel Recon UAV",
		"short_label": "RECON UAV",
		"model_id": "human_recon_drone",
		"mass": 720.0,
		"thrust_mult": 1.45,
		"turn_mult": 1.55,
		"hull_hp": 65.0,
		"capsule_radius": 0.62,
		"capsule_height": 2.6,
		"hull_y": 0.68,
		"cockpit_pos": Vector3(0.0, 0.95, -0.75),
		"chase_pos": Vector3(0.0, 2.4, 6.2),
		"hardpoints": [Vector3(-0.78, 0.46, -0.72), Vector3(0.78, 0.46, -0.72)],
		"turret_scale": 0.22,
	},
}

const TURRETS := {
	"ship_autocannon": {
		"id": "ship_autocannon",
		"label": "Twin Autocannon",
		"short_label": "AUTOCANNON",
		"model_id": "ship_autocannon",
		"kind": "rapid",
		"cooldown": 0.22,
		"dmg": 1,
		"core_dmg": 2,
		"range_m": 260.0,
		"bolt_color": Color("7cf2ff"),
		"pitch": 1.85,
		"splash_radius": 0.0,
	},
	"ship_rail_turret": {
		"id": "ship_rail_turret",
		"label": "EM Rail Turret",
		"short_label": "RAIL TURRET",
		"model_id": "ship_rail_turret",
		"kind": "rail",
		"cooldown": 0.55,
		"dmg": 2,
		"core_dmg": 4,
		"range_m": 360.0,
		"bolt_color": Color("62f2ff"),
		"pitch": 1.35,
		"splash_radius": 0.0,
	},
	"ship_missile_pod": {
		"id": "ship_missile_pod",
		"label": "Micro-Missile Pod",
		"short_label": "MISSILE POD",
		"model_id": "ship_missile_pod",
		"kind": "missile",
		"cooldown": 0.80,
		"dmg": 3,
		"core_dmg": 4,
		"range_m": 300.0,
		"bolt_color": Color("ff9e38"),
		"pitch": 0.78,
		"splash_radius": 9.0,
	},
}

static func has_ship(id: String) -> bool:
	return SHIPS.has(id)

static func ship_spec(id: String) -> Dictionary:
	if SHIPS.has(id):
		return SHIPS[id]
	return SHIPS[DEFAULT_SHIP]

static func ship_ids() -> Array[String]:
	var out: Array[String] = []
	for sid in SHIP_ORDER:
		out.append(str(sid))
	return out

static func has_turret(id: String) -> bool:
	return TURRETS.has(id)

static func turret_spec(id: String) -> Dictionary:
	if TURRETS.has(id):
		return TURRETS[id]
	return TURRETS[DEFAULT_TURRET]

static func turret_ids() -> Array[String]:
	var out: Array[String] = []
	for tid in TURRET_ORDER:
		out.append(str(tid))
	return out
