extends RefCounted
## Single source of truth for Periapsis handheld & utility weapon definitions (T28a).
## Starter defaults (rifle, pistol, mag_tool) preserve exact legacy baseline values.

const DEFAULT_LOADOUT := ["rifle", "pistol", "mag_tool"]

const WEAPONS := {
	# --- Slot 0: Primary ---
	"rifle": {
		"id": "rifle",
		"model_id": "rifle",
		"label": "Orbital Carbine",
		"short_label": "RIFLE",
		"faction": "human",
		"slot_group": 0,
		"kind": "hitscan",
		"mag_size": 12,
		"reserve_start": 36,
		"reserve_max": 60,
		"cooldown": 0.17,
		"impulse_ns": 8.0,
		"dmg_alien": 2.0,
		"dmg_resident": 10.0,
		"recoil_rate": 2.1,
		"kick": 0.021,
		"noise": 24.0,
		"pellets": 1,
		"spread": 0.0,
		"pierce_max": 1,
		"vfx_color": Color("ffbe55"),
		"pitch": 1.0,
		"starter": true,
	},
	"human_shotgun": {
		"id": "human_shotgun",
		"model_id": "human_shotgun",
		"label": "Breacher Shotgun",
		"short_label": "SHOTGUN",
		"faction": "human",
		"slot_group": 0,
		"kind": "pellet",
		"mag_size": 6,
		"reserve_start": 18,
		"reserve_max": 30,
		"cooldown": 0.68,
		"impulse_ns": 18.0,
		"dmg_alien": 0.85,
		"dmg_resident": 3.5,
		"recoil_rate": 4.2,
		"kick": 0.048,
		"noise": 28.0,
		"pellets": 6,
		"spread": 0.075,
		"pierce_max": 1,
		"vfx_color": Color("ff8833"),
		"pitch": 0.72,
		"starter": true,
	},
	"human_railgun": {
		"id": "human_railgun",
		"model_id": "human_railgun",
		"label": "EM Rail-Marksman",
		"short_label": "RAILGUN",
		"faction": "human",
		"slot_group": 0,
		"kind": "pierce",
		"mag_size": 4,
		"reserve_start": 12,
		"reserve_max": 20,
		"cooldown": 0.95,
		"impulse_ns": 22.0,
		"dmg_alien": 4.5,
		"dmg_resident": 22.0,
		"recoil_rate": 4.8,
		"kick": 0.052,
		"noise": 30.0,
		"pellets": 1,
		"spread": 0.0,
		"pierce_max": 4,
		"vfx_color": Color("62f2ff"),
		"pitch": 1.55,
		"starter": true,
	},
	"human_smg": {
		"id": "human_smg",
		"model_id": "human_smg",
		"label": "Viper-9 Zero-G PDW",
		"short_label": "SMG",
		"faction": "human",
		"slot_group": 0,
		"kind": "hitscan",
		"mag_size": 24,
		"reserve_start": 72,
		"reserve_max": 96,
		"cooldown": 0.095,
		"impulse_ns": 2.4,
		"dmg_alien": 0.9,
		"dmg_resident": 5.0,
		"recoil_rate": 1.0,
		"kick": 0.011,
		"noise": 18.0,
		"pellets": 1,
		"spread": 0.0,
		"pierce_max": 1,
		"vfx_color": Color("ffd068"),
		"pitch": 1.35,
		"starter": true,
	},
	"alien_shard_carbine": {
		"id": "alien_shard_carbine",
		"model_id": "alien_shard_carbine",
		"label": "Shard Carbine",
		"short_label": "SHARD",
		"faction": "alien",
		"slot_group": 0,
		"kind": "pellet",
		"mag_size": 15,
		"reserve_start": 45,
		"reserve_max": 60,
		"cooldown": 0.22,
		"impulse_ns": 6.5,
		"dmg_alien": 1.1,
		"dmg_resident": 5.5,
		"recoil_rate": 1.6,
		"kick": 0.018,
		"noise": 20.0,
		"pellets": 3,
		"spread": 0.032,
		"pierce_max": 1,
		"vfx_color": Color("c84dff"),
		"pitch": 1.65,
		"starter": false,
	},
	"alien_arc_lance": {
		"id": "alien_arc_lance",
		"model_id": "alien_arc_lance",
		"label": "Arc Lance",
		"short_label": "LANCE",
		"faction": "alien",
		"slot_group": 0,
		"kind": "pierce",
		"mag_size": 6,
		"reserve_start": 18,
		"reserve_max": 24,
		"cooldown": 0.72,
		"impulse_ns": 16.0,
		"dmg_alien": 3.8,
		"dmg_resident": 18.0,
		"recoil_rate": 3.4,
		"kick": 0.036,
		"noise": 26.0,
		"pellets": 1,
		"spread": 0.0,
		"pierce_max": 4,
		"vfx_color": Color("ffba3a"),
		"pitch": 0.85,
		"starter": false,
	},
	# --- Slot 1: Secondary ---
	"pistol": {
		"id": "pistol",
		"model_id": "pistol",
		"label": "Tactical Sidearm",
		"short_label": "PISTOL",
		"faction": "human",
		"slot_group": 1,
		"kind": "hitscan",
		"mag_size": 8,
		"reserve_start": 24,
		"reserve_max": 40,
		"cooldown": 0.32,
		"impulse_ns": 4.0,
		"dmg_alien": 1.0,
		"dmg_resident": 6.0,
		"recoil_rate": 1.45,
		"kick": 0.021,
		"noise": 16.0,
		"pellets": 1,
		"spread": 0.0,
		"pierce_max": 1,
		"vfx_color": Color("ffbe55"),
		"pitch": 1.2,
		"starter": true,
	},
	"alien_plasma_pistol": {
		"id": "alien_plasma_pistol",
		"model_id": "alien_plasma_pistol",
		"label": "Bio-Pulse Sidearm",
		"short_label": "PLASMA",
		"faction": "alien",
		"slot_group": 1,
		"kind": "hitscan",
		"mag_size": 10,
		"reserve_start": 30,
		"reserve_max": 50,
		"cooldown": 0.26,
		"impulse_ns": 5.0,
		"dmg_alien": 1.6,
		"dmg_resident": 8.0,
		"recoil_rate": 1.3,
		"kick": 0.018,
		"noise": 15.0,
		"pellets": 1,
		"spread": 0.0,
		"pierce_max": 1,
		"vfx_color": Color("35f2d8"),
		"pitch": 1.75,
		"starter": false,
	},
	"alien_void_blade": {
		"id": "alien_void_blade",
		"model_id": "alien_void_blade",
		"label": "Void Blade",
		"short_label": "BLADE",
		"faction": "alien",
		"slot_group": 1,
		"kind": "melee",
		"range_m": 2.8,
		"mag_size": 0,
		"reserve_start": 0,
		"reserve_max": 0,
		"cooldown": 0.40,
		"impulse_ns": 14.0,
		"dmg_alien": 3.2,
		"dmg_resident": 14.0,
		"recoil_rate": 2.2,
		"kick": 0.014,
		"noise": 8.0,
		"pellets": 1,
		"spread": 0.0,
		"pierce_max": 1,
		"vfx_color": Color("b64aff"),
		"pitch": 1.9,
		"starter": false,
	},
	# --- Slot 2: Utility / Ordnance ---
	"mag_tool": {
		"id": "mag_tool",
		"model_id": "mag_tool",
		"label": "Mag-Tether Scanner",
		"short_label": "MAG-TOOL",
		"faction": "human",
		"slot_group": 2,
		"kind": "scanner",
		"mag_size": 0,
		"reserve_start": 0,
		"reserve_max": 0,
		"cooldown": 0.30,
		"impulse_ns": 0.0,
		"dmg_alien": 0.0,
		"dmg_resident": 0.0,
		"recoil_rate": 0.0,
		"kick": 0.0,
		"noise": 0.0,
		"vfx_color": Color("7dfaff"),
		"pitch": 1.0,
		"starter": true,
	},
	"human_grenade": {
		"id": "human_grenade",
		"model_id": "human_grenade",
		"label": "Mag-Lock Grenade",
		"short_label": "GRENADE",
		"faction": "human",
		"slot_group": 2,
		"kind": "grenade",
		"mag_size": 3,
		"reserve_start": 3,
		"reserve_max": 6,
		"cooldown": 0.75,
		"impulse_ns": 12.0,
		"dmg_alien": 4.0,
		"dmg_resident": 24.0,
		"blast_radius": 6.5,
		"blast_impulse": 140.0,
		"fuse_s": 1.6,
		"recoil_rate": 1.6,
		"kick": 0.02,
		"noise": 36.0,
		"vfx_color": Color("ff9e38"),
		"pitch": 0.65,
		"starter": true,
	},
	"alien_singularity_orb": {
		"id": "alien_singularity_orb",
		"model_id": "alien_singularity_orb",
		"label": "Singularity Orb",
		"short_label": "SINGULAR",
		"faction": "alien",
		"slot_group": 2,
		"kind": "singularity",
		"mag_size": 2,
		"reserve_start": 2,
		"reserve_max": 4,
		"cooldown": 0.95,
		"impulse_ns": 10.0,
		"dmg_alien": 3.5,
		"dmg_resident": 18.0,
		"blast_radius": 8.5,
		"blast_impulse": 65.0,
		"pull_force": 120.0,
		"fuse_s": 1.8,
		"recoil_rate": 1.4,
		"kick": 0.018,
		"noise": 32.0,
		"vfx_color": Color("c850ff"),
		"pitch": 0.55,
		"starter": false,
	},
}

const SLOT_ORDER := [
	["rifle", "human_shotgun", "human_railgun", "human_smg", "alien_shard_carbine", "alien_arc_lance"],
	["pistol", "alien_plasma_pistol", "alien_void_blade"],
	["mag_tool", "human_grenade", "alien_singularity_orb"],
]

static func has_id(id: String) -> bool:
	return WEAPONS.has(id)

static func spec(id: String) -> Dictionary:
	if WEAPONS.has(id):
		return WEAPONS[id]
	return WEAPONS["rifle"]

static func ids_for_slot(slot_idx: int) -> Array[String]:
	var out: Array[String] = []
	if slot_idx < 0 or slot_idx >= SLOT_ORDER.size():
		return out
	for wid in SLOT_ORDER[slot_idx]:
		out.append(str(wid))
	return out

static func default_loadout() -> Array[String]:
	var out: Array[String] = []
	for wid in DEFAULT_LOADOUT:
		out.append(str(wid))
	return out

static func starter_unlocked() -> Array[String]:
	var out: Array[String] = []
	for slot_list in SLOT_ORDER:
		for wid in slot_list:
			if bool(WEAPONS[wid].get("starter", false)):
				out.append(str(wid))
	return out

static func alien_ids() -> Array[String]:
	var out: Array[String] = []
	for slot_list in SLOT_ORDER:
		for wid in slot_list:
			if str(WEAPONS[wid].get("faction", "human")) == "alien":
				out.append(str(wid))
	return out

static func all_ids() -> Array[String]:
	var out: Array[String] = []
	for slot_list in SLOT_ORDER:
		for wid in slot_list:
			out.append(str(wid))
	return out

static func starter_utility_ammo() -> Dictionary:
	var ammo := {}
	for id in SLOT_ORDER[2]:
		if spec(id).kind in ["grenade", "singularity"]:
			ammo[id] = spec(id).reserve_start
	return ammo
