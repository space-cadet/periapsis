# Spacecraft & Weaponry Catalog and Integration Plan (T28)

*Date: 2027-01-01 | Status: `T28a`–`T28c` shipped & verified; `T28d` signed APK (`90 MB`, `81` `art/` GLBs) built & verified — physical OnePlus Nord 4 `perf_bench.gd` run remains open*

Gemini modelled the 22 human and alien spacecraft and weapon assets (T19e, commit `d4c1b8c`) with Blender 4.5.3 LTS (`BLENDER_EEVEE_NEXT`, `AgX - Punchy`), using shared PBR/export helpers in [fleet_armory_common.py](../../tools/fleet_armory_common.py) and [blender_audit.py](../../tools/blender_audit.py). All 22 GLBs passed headless Godot 4.8 verification (`FLEET_ARMORY_VERIFY total=22 passed=22 fails=0`) and multi-round visual QA (`PASS`).

## Integration Architecture (`T28`)

### Pillar 1 — Data-Driven Handheld Armory (`T28a`)
- **`game/weapon_catalog.gd` (`RefCounted`):** Single table mapping all 12 handheld/utility weapons (`rifle`, `human_shotgun`, `human_railgun`, `human_smg`, `alien_shard_carbine`, `alien_arc_lance`, `pistol`, `alien_plasma_pistol`, `alien_void_blade`, `mag_tool`, `human_grenade`, `alien_singularity_orb`) to model ID, faction, firing kind (`hitscan`, `pellet`, `pierce`, `melee`, `scanner`, `grenade`, `singularity`), mag/reserve sizes, cooldown, recoil impulse, damage, spread, VFX color, and audio pitch.
- **`game/throwable_ordnance.gd` (`Node3D`):** Manages live Jolt `RigidBody3D` throwables via `MaterialBody`: magnetic hull-latching `human_grenade` (radial blast impulse + damage) and gravity-well `alien_singularity_orb` (zeros gravity, pulls nearby `GROUP_RIGID` bodies & breach attackers inward before detonating).
- **3-Slot Mobile Belt + `Armory` Terminal Tab:** Preserves the compact 3-slot touch HUD in `game/touch.gd` while adding an `Armory` tab in `game/station_terminal.gd` to swap unlocked Primary/Secondary/Utility gear (plus backward-compatible `loadout`, `unlocked_weapons`, and `utility_ammo` fields in `game/checkpoint.gd`). Default starter belt remains `["rifle", "pistol", "mag_tool"]` with identical baseline stats (`8.0/4.0 N·s`, `10.0/6.0` resident dmg, `2.0/1.0` alien dmg).
- **Zero-G Recoil & Alien Salvage:** Every shot applies opposite Newton's-3rd-law recoil via `lab.gd::impulse()` (differentiating `human_railgun`/`human_shotgun` high kick vs `human_smg` low-recoil drift control), and downed attackers in `supplies.gd::on_alien_defeated()` progressively unlock alien weapons.

### Pillar 2 — Bay 01 Playable Fleet, Ship Hardpoints & Orbital Landmarks (`T28b`)
- **`game/ship_catalog.gd` (`RefCounted`):** Defines flyable hull profiles (`shuttle`, `human_interceptor`, `human_freighter`, `human_recon_drone` — all clearing Bay 01's `12 × 5.8 m` aperture) with mass, thrust/turn authority, cockpit/chase camera offsets, capsule collision bounds, and weapon hardpoints.
- **Modular Turret Hardpoints:** Replace procedural box `PulseCannon_L/R` in `game/shuttle_dock.gd` with articulated `ship_autocannon`, `ship_rail_turret`, and `ship_missile_pod` turrets rotating `YawTurret`/`BarrelAssembly` toward the aim point.
- **External Orbital Landmarks (`game/shuttle_course.gd`):** Moor `human_corvette` (`26.2 m`) as an external dockable/boardable sister-ship landmark, deploy blooming `alien_sentinel_pod` mines around `AsteroidCluster`, loop ambient `human_freighter`/`human_recon_drone` traffic, and place the `29.1 m` counter-rotating `alien_monolith` at sector edge (`T15b`).

### Pillar 3 — Active Jolt Orbital Combat & Breach Dropships (`T28c`)
- **`game/orbital_encounters.gd`:** Run active Jolt `RigidBody3D` `alien_dart` swarm interceptors and `alien_weaver` breach dropships armed with `alien_beam_emitter` and `alien_plasma_mortar` (articulating `CoreRing`, `WingFin_L/R`, `CarapacePetal_L/R`, `Tendril_L/R`, `GimbalCore`, `MandibleBarrel`), connecting orbital interception to interior `game/breach.gd` raids.

### Pillar 4 — Android Staging & Nord 4 Profiling (`T28d`)
- Stage active GLBs lazily into `build-android.sh` (`~18.7 MB` combined for all 22 models; `art_model.gd` only loads models on spawn), retain lightweight Jolt capsule/sphere collision proxies, add headless regression tests per phase, and profile on OnePlus Nord 4 via `perf_bench.gd`.

## Phased Rollout & Verification Gates

| Subtask | Scope | Key Verification Gate | Status |
|---|---|---|---|
| `T28a` | `weapon_catalog.gd`, `throwable_ordnance.gd`, `lab.gd`/`atrium.gd`/`breach.gd`/`supplies.gd`/`touch.gd`/`station_terminal.gd`/`checkpoint.gd` wiring | `weapon_armory_test.gd` + full existing combat/supplies/terminal/controls/atrium/hold/lab suites pass | Completed (9/9 sequential pass; `pull_force` tuned to `120.0`) |
| `T28b` | `ship_catalog.gd`, Bay 01 ship & turret swapper in `shuttle_dock.gd`, external `human_corvette`/`alien_monolith`/`alien_sentinel_pod` landmarks in `shuttle_course.gd` | Shuttle dock/flight/integration tests + headless landmark assertions + Metal QA | Completed (7/7 sequential pass; Metal visual QA pending) |
| `T28c` | `orbital_encounters.gd` active Jolt `alien_dart` & `alien_weaver` armed with `alien_beam_emitter`/`alien_plasma_mortar` | Orbital combat headless test + Metal visual QA + breach handoff check | Completed (5/5 sequential pass; Metal visual QA pending) |
| `T28d` | `build-android.sh` staging, APK verification, and OnePlus Nord 4 `perf_bench.gd` check | Signed APK entries verified + Nord 4 launch & frame-pacing baseline | In progress (`90M` APK signed & all 22 entries verified; no Nord 4 attached via `adb`) |

## Contact Sheets & Godot 4.8 Metal Lineups

- [art/spacecraft_fleet_sheet.png](../../art/spacecraft_fleet_sheet.png) — 8 new spacecraft + `shuttle` reference
- [art/weaponry_armory_sheet.png](../../art/weaponry_armory_sheet.png) — 14 new handheld & ship-mounted weapons
- [art/godot_spacecraft_lineup.png](../../art/godot_spacecraft_lineup.png) — Godot 4.8 Metal 4.0 showcase (`AgX`, matte slate pedestals)
- [art/godot_weapons_lineup.png](../../art/godot_weapons_lineup.png) — Godot 4.8 Metal 4.0 showcase (`AgX`, matte slate pedestals)

## Shared Coordinate & Export Contracts

- **Orientation (Blender → glTF Y-up Godot):** Blender `-Y` forward/nose/muzzle exports to Godot `+Z` (matching `tools/weapons.py` and `tools/shuttle.py`; applying the standard `PI` rotation around `+Y` in `game/lab.gd` / `game/shuttle_dock.gd` aims forward along `-Z`). Blender `+Z` is Godot `+Y` (up); Blender `+X` is starboard/right.
- **Origins & Grounding:**
  - Spacecraft with landing gear (`human_interceptor`, `human_freighter`): skids/pads rest cleanly at `z = 0.0` (`Godot Y = 0.0`). Hovering/relic craft clear `z >= 0.0`.
  - Handheld weapons: origin near grip/receiver center, grip tilted rearward (`+X` rotation tilts `-Z` grip bottom toward `+Y` rearward).
  - Ship-mounted turrets/emitters: mounting flange sits flush at `z = 0.0` (`Godot Y = 0.0`), barrels/emitters aim toward `-Y`.
- **Materials:**
  - Human hull plates use `apply_orbital_hull_maps()` (`Factor = 1.0` `MULTIPLY` preserving glTF `baseColorFactor`).
  - Metals, grips, chitin, carapace, and obsidian use `apply_micro_pbr_maps()` (`panel` / `brushed` / `rubber`).
  - No `BLEND` alpha on solid parts; smoked canopies and optics use metallic low-roughness surfaces for clean Godot Forward Mobile rendering.
  - Emissive strengths tuned (`2.6–4.0`) under `AgX` to preserve hue saturation.

## Spacecraft Roster (8 Models)

Generator scripts: [tools/human_spacecraft.py](../../tools/human_spacecraft.py), [tools/alien_spacecraft.py](../../tools/alien_spacecraft.py).

| Asset ID | Faction | Aesthetic Tag | GLB (KB) | Verts / Tris | Godot Size (W × H × L m) | Articulated Nodes |
|---|---|---|---:|---:|---|---|
| `human_interceptor` | human | Hard-SciFi Escort | 1,318.4 | 4,918 / 8,088 | 6.44 × 2.09 × 8.63 | `Hull`, `Canopy`, `WeaponPod_L`, `WeaponPod_R`, `LandingGear` |
| `human_freighter` | human | Hard-SciFi Utility | 1,639.3 | 14,876 / 25,736 | 7.42 × 3.74 × 14.73 | `Hull`, `DockingCollar`, `CargoPod_L`, `CargoPod_R`, `GrappleArm_L`, `GrappleArm_R` |
| `human_corvette` | human | Hard-SciFi Expedition | 1,167.2 | 6,977 / 10,518 | 15.06 × 11.34 × 26.20 | `Hull`, `Bridge`, `Turret_Dorsal`, `Turret_Ventral`, `RadiatorWings`, `DockingBay` |
| `human_recon_drone` | human | Hard-SciFi Recon UAV | 790.5 | 3,742 / 5,908 | 3.48 × 1.14 × 2.91 | `Hull`, `SensorTurret`, `SolarWing_L`, `SolarWing_R`, `CommDish` |
| `alien_dart` | alien | Alien Hybrid | 772.2 | 2,871 / 5,036 | 5.97 × 1.56 × 6.53 | `Hull`, `CoreRing`, `WingFin_L`, `WingFin_R`, `Mandible_L`, `Mandible_R` |
| `alien_weaver` | alien | Alien Chitin | 954.8 | 6,656 / 13,116 | 7.64 × 5.37 × 11.44 | `Hull`, `CoreOrb`, `CarapacePetal_L`, `CarapacePetal_R`, `Tendril_L`, `Tendril_R` |
| `alien_monolith` | alien | Alien Geometric Relic | 629.4 | 3,220 / 5,208 | 14.60 × 14.60 × 29.08 | `Hull`, `OuterRing`, `InnerRing`, `SingularityCore`, `ProwSpire` |
| `alien_sentinel_pod` | alien | Alien Relic-Organic | 485.6 | 2,362 / 4,036 | 2.00 × 2.17 × 2.00 | `CoreBody`, `PlasmaEye`, `Petal_0`, `Petal_1`, `Petal_2`, `Petal_3` |

## Weaponry Roster (14 Models)

Generator scripts: [tools/human_weapons.py](../../tools/human_weapons.py), [tools/alien_weapons.py](../../tools/alien_weapons.py).

| Asset ID | Faction | Role / Aesthetic Tag | GLB (KB) | Verts / Tris | Godot Size (W × H × L m) | Articulated Nodes |
|---|---|---|---:|---:|---|---|
| `human_shotgun` | human | Handheld · Human Kinetic | 1,045.6 | 2,228 / 3,684 | 0.10 × 0.26 × 0.79 | `human_shotgun` |
| `human_railgun` | human | Handheld · Human EM Rail | 1,038.8 | 1,982 / 3,460 | 0.07 × 0.27 × 1.07 | `human_railgun` |
| `human_smg` | human | Handheld · Human CQB PDW | 981.4 | 1,518 / 2,636 | 0.07 × 0.28 × 0.56 | `human_smg` |
| `human_grenade` | human | Throwable · Human Tactical | 617.0 | 1,416 / 1,664 | 0.12 × 0.14 × 0.09 | `human_grenade` |
| `ship_autocannon` | human | Ship Mount · Human Ship Kinetic | 744.6 | 3,340 / 4,612 | 1.35 × 0.91 × 2.37 | `MountBase`, `YawTurret`, `BarrelAssembly` |
| `ship_rail_turret` | human | Ship Mount · Human Ship EM | 701.6 | 1,395 / 2,322 | 1.75 × 1.13 × 3.43 | `MountBase`, `YawTurret`, `BarrelAssembly` |
| `ship_missile_pod` | human | Ship Mount · Human Ship Ordnance | 1,034.1 | 4,502 / 5,724 | 1.21 × 1.26 × 1.70 | `MountPylon`, `PodHousing` |
| `alien_shard_carbine` | alien | Handheld · Alien Hybrid | 713.3 | 1,320 / 2,548 | 0.13 × 0.29 × 0.87 | `alien_shard_carbine` |
| `alien_plasma_pistol` | alien | Handheld · Alien Chitin | 666.1 | 1,164 / 2,280 | 0.09 × 0.20 × 0.30 | `alien_plasma_pistol` |
| `alien_arc_lance` | alien | Handheld · Alien Hybrid Heavy | 706.9 | 1,568 / 2,848 | 0.24 × 0.23 × 1.06 | `alien_arc_lance` |
| `alien_void_blade` | alien | Melee · Alien Hybrid Melee | 616.5 | 646 / 1,056 | 0.06 × 0.18 × 0.79 | `alien_void_blade` |
| `alien_singularity_orb` | alien | Throwable · Alien Geometric Relic | 387.5 | 898 / 1,376 | 0.12 × 0.12 × 0.12 | `alien_singularity_orb` |
| `alien_beam_emitter` | alien | Ship Mount · Alien Relic Emitter | 453.1 | 1,854 / 2,660 | 1.35 × 1.63 × 2.54 | `MountBase`, `GimbalCore`, `FocusPetals` |
| `alien_plasma_mortar` | alien | Ship Mount · Alien Chitin Cannon | 711.1 | 2,656 / 4,484 | 1.56 × 1.41 × 2.76 | `MountBase`, `BioTurret`, `MandibleBarrel` |

## Regeneration & Verification Commands

Run Blender suites **sequentially** on the 8 GB M2 Mac (never in parallel):

```sh
BLENDER=/Applications/Blender.app/Contents/MacOS/Blender
$BLENDER -b --factory-startup --python-exit-code 1 -P tools/human_spacecraft.py
$BLENDER -b --factory-startup --python-exit-code 1 -P tools/alien_spacecraft.py
$BLENDER -b --factory-startup --python-exit-code 1 -P tools/human_weapons.py
$BLENDER -b --factory-startup --python-exit-code 1 -P tools/alien_weapons.py

# Selective rebuild example:
$BLENDER -b --factory-startup --python-exit-code 1 -P tools/alien_spacecraft.py -- alien_sentinel_pod

# Contact sheets & standalone Godot 4.8 verification / Metal showcase:
/opt/homebrew/bin/python3 tools/make_fleet_armory_sheets.py
/Users/deepak/Applications/Godot.app/Contents/MacOS/Godot --headless --path game -s ../tools/verify_fleet_armory.gd -- --verify
/Users/deepak/Applications/Godot.app/Contents/MacOS/Godot --path game --resolution 1280x720 -s ../tools/verify_fleet_armory.gd -- --render
```

## Future Runtime Integration Recipes

### 1. Stage into `build-android.sh`
Append desired IDs to the `models=(...)` array in `build-android.sh`:

```bash
human_interceptor human_freighter human_corvette human_recon_drone \
alien_dart alien_weaver alien_monolith alien_sentinel_pod \
human_shotgun human_railgun human_smg human_grenade \
ship_autocannon ship_rail_turret ship_missile_pod \
alien_shard_carbine alien_plasma_pistol alien_arc_lance alien_void_blade \
alien_singularity_orb alien_beam_emitter alien_plasma_mortar
```

### 2. Equip Handheld Weapons in `game/lab.gd`
`game/lab.gd::_load_weapon_meshes()` loads GLBs via `art_model.gd` and rotates `PI` around `+Y` (`turn := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)`). Because every handheld weapon follows `tools/weapons.py` (`-Y` muzzle → Godot `+Z`, then `PI` Y-turn → `-Z`), any ID (`"human_shotgun"`, `"human_railgun"`, `"human_smg"`, `"alien_shard_carbine"`, `"alien_plasma_pistol"`, `"alien_arc_lance"`, `"alien_void_blade"`) slots in directly.

### 3. Spawn Orbital Craft & Turrets in `game/shuttle_course.gd` / `game/shuttle_dock.gd`
Load via `preload("res://art_model.gd").load_scene(id)` and rotate `PI` around `Y` to face `-Z` down the hangar launch lane. Rotate articulated sub-nodes (`CoreRing`, `OuterRing`, `InnerRing`, `SingularityCore`, `Petal_0..3`, `YawTurret`/`BarrelAssembly`, `GimbalCore`/`FocusPetals`) directly by node name around their pre-centered hinge pivots.
