# Station inhabitants

## Current prototype

Pip patrols near arrivals and follows reversible Dijkstra waypoint routes across both atrium floors (`game/station_directory.gd`, 11 nodes, `neighborhood_radius = INF` pending finite perception in `T26h`). Anya uses an articulated 20-joint Blender rig (`game/anya_body.gd`), patrols reception, talks with gestures, lifts her tablet while studying, and can escort visitors anywhere in her neighborhood. The six-legged skitter approaches a quiet visitor within 5 m, retreats toward the planter when startled and folds its legs while feeding; `game/skitter_drives.gd` now runs locally on standalone Android too via `residents.can_see()`. All three residents plus Window Garden keepers Dew and Moss obey natural gravity transitions, zero-G tumbling, falls and self-righting via `game/resident_physics.gd` (see [physics](physics.md)). General obstacle avoidance beyond the waypoint graph, trust and persistent daily routines remain open.

## Individual response to an atrium breach (`0.8.2–0.8.4`)

`game/breach.gd` starts three attackers at fixed rifts. In `0.8.2`, their firing cycle and target choice were scripted; `0.8.4` replaced that scripted firing with autonomous alien perception and tactics in `game/intruder_mind.gd` and `game/breach.gd` across 3 archetypes (`flanker`, `marksman`, `prowler`), integrating `breach_attacker.glb` and `drill_drone.glb` and verified by `game/tests/intruder_test.gd`. Resident reactions instead use a separate `game/threat_response.gd` working state for each observer and a persistent `game/disposition.gd` profile. Decisions use visible attackers, heard shots, incoming bolts, cover, reachable positions, temperament and recent danger. Pip can defend when it has a clear shot, Anya can seek cover or flee, and the skitter and garden keepers can evade. Anya may regroup with the skitter when she can see it. These are local rules, not model-generated actions or a fixed response assigned to each encounter.

Stress and recent-danger weight decay during quiet periods and are saved with resident state, so one encounter can affect the next. Player fire and alien bolts can injure residents; incapacitated inhabitants stop routine activity until assisted or recovered. `game/tests/breach_test.gd` covers visibility, sound, bolt avoidance, differing dispositions, repeated-encounter memory and combat damage.

## Articulated Anya (`0.8.8-10`, live `mpfb_anya`)

As of Asterion `0.8.8-10` (`versionCode=39`), `game/residents.gd` mounts **`game/humanoid_body.gd`** driving the 53-bone MPFB2 **`art/mpfb_anya/mpfb_anya.glb`** (`2,375.9 KB`, `42,601 tris`, clothing-only decimation `suit=0.42`/`shoes=0.60` with outward `DISPLACE`, `teeth_base` removed, unused normal maps purged, `Idle`/`Walk`/`Talk`/`Float`). `humanoid_body.gd` enforces `Animation.LOOP_LINEAR` on all loaded clips and computes `_apply_gaze_overlay()` relative to `rig.get_bone_rest(...)` so head/neck tracking never compounds across frames. Verified by `anya_body_test.gd`, `humanoid_body_test.gd`, `neighborhood_gravity_test.gd`, `gravity_physics_test.gd`, and Visual QA against `HEAD` (full hairline, brows/lashes, intact glasses, zero thigh poke-through, clean shin/boot entry; minor non-blocking cuff/collar fullness and pre-existing iris/face-tone/waist stippling).

The legacy 20-joint `game/anya_body.gd` (`art/anya/anya.glb`, `239.7 KB`, `12,300 tris`) remains in the repo as fallback/reference.

## Pip’s tracks and stair flight

`game/pip_body.gd` loads the 21-part `art/pip/pip.glb`. The floor is 1.35 m below the interaction point on a level deck. The model turns smoothly, tracks a nearby speaker, raises its arm to greet visitors and pulses its rear guide light while escorting.

The reversible gallery path in `game/residents.gd` raises the actor 0.65 m before the first riser. It follows the stair slope, clears the last edge and settles on the gallery. The reverse journey uses the same waypoints. Two underside lights mark lift. This is a route-specific hover ability without simulated thrust or tread physics. The actor itself rises so proximity and line of sight follow flight. The headless round trip in `game/tests/pip_body_test.gd` measured at least 0.23 m clearance using a conservative 0.55 m horizontal footprint radius.

## Skitter expression and ground contact

`game/residents.gd` keeps actor 2 as the existing interaction and observation point. `game/skitter_body.gd` offsets its visual root to the atrium floor even when that point lowers during feeding. The head tracks nearby visible subjects and scans when idle. Independent antennae sweep and fold back when startled. Neck dips, a lowering thorax and a moving abdomen distinguish feeding and rest.

Distance travelled advances alternating leg tripods. Each leg bends its femur and shin toward a pad target using the authored knee as a bend guide. The controller keeps the pads level on a flat deck. The visual stride does not propel the animal. Uneven terrain, stance anchoring during turns, friction and load bearing remain open.

Run `game/tests/skitter_body_test.gd` headless at 90 fixed fps. Both the source GLB and the Android package bytes passed on Mac. The `0.8.8-10` decimated `skitter.glb` (`10,824 tris`, `215.7 KB`, 32 meshes intact, dorsal diamond gaps fixed) passed with `46 mm` peak pad lift and `< 0.04 mm` pad penetration over 540 pose samples.

## Window Garden skitters

`game/garden_keepers.gd` adds Dew (orange, 0.69 m/s) and Moss (green, 0.52 m/s) as independent bodies sharing the Blender meshes. Their deck-relative positions are local to the Window Garden. The original juvenile remains the feedable animal and the subject of Anya’s studies. The garden pair use local rules on both Mac and Android, with no inference calls.

Each tends a separate root zone. At 35% moisture the keeper leaves for its port on the common condenser, takes up to 520 ml and returns to a low irrigation inlet. A marked tank fills on its back and a bead shows water transfer. Each root gauge and a jointed flower respond to the water in that bed. The decorative canopy is unchanged. Walking into a route makes the keeper wait. The nearby caption shows its task, tank and bed moisture. Under zero gravity both keepers lift, drift and tumble via `game/resident_physics.gd` with water transfers paused (`bead.visible = false`) to preserve exact water conservation; once gravity returns they fall, right themselves and walk back laterally to their lane before resuming delivery.

Beds dry at different accelerated rates. Evaporated water returns to the reservoir via a finite vapour pool. This is a water balance in litres, without fluid dynamics or a life cycle for the plants. Fixed lanes avoid conflicts. Keepers cannot reroute, share work or be fed. Toggling residents pauses the routine and hides the animals. Scene reload resets the garden.

`game/tests/watering_test.gd` checks independent demand, a blocked worker, contact for transfers, water conservation, flower opening and the residents toggle. Dew completed three trips and Moss two during the headless run.

## Navigation design

Start with one service robot inspecting equipment in the [atrium](station.md). Give it a home position, inspection stops and a visible sensor. It should pause, face a visitor, signal attention, guide them to a known destination, wait if they fall behind and resume its route after dismissal. Test an obstructed route, a moving player and an unreachable destination.

Use a navigation mesh for walkable paths, explicit links for lifts and local avoidance around visitors. Share perception and pathfinding with hostile actors where useful. Keep civilian choices separate from pursuit and combat. Give each actor a routine, current intent, sensory range and knowledge limited to observations and reports.

## Population experiments

- Animate a human walking, sitting, turning, looking and gesturing before adding crowds. Scientists examine samples, travellers linger by windows and officers patrol restricted doors.
- Give one creature a distinct gait, senses and response to gravity. Let it approach a quiet visitor, retreat from sudden motion, feed and rest. A companion may follow a trusted visitor.
- Try conversations between small groups. Preserve destinations and relationships while reducing distant animation and decision frequency.

Treat 6–10 humans, 3–4 robots and 2–3 creatures as a load experiment. Compare an empty plaza, one actor and incremental groups on the phone. Record frame times and thermal behaviour before adopting a population target. See [interaction rules](interactions.md).

## How the juvenile reads movement

`game/skitter_drives.gd` runs both in Mac life mode and standalone (using `residents.can_see()` when no encounter bridge exists), sampling visible company every 0.1 seconds. Rapid movement can send the juvenile home for two seconds. A quiet visitor can attract it. Eating increases familiarity, which raises the visitor speed it tolerates and shortens its preferred approach distance. Quiet periods also lead to rest. Familiarity belongs to this controller instance. The animal receives no experiment plan or predicted outcome.

The elongated body and six articulated legs let a change of posture signal attention. Pip's tracked base, expressive head and short assisted lift give the guide different ways to respond to the same space. The two garden keepers share the skitter form but follow a separate local watering routine.

## Crew Variants & Organic Hunter Status (2026-12-31)

- **MPFB2 crew variants (`crew_engineer`, `crew_security`, `crew_scientist`)**: Now wired live into `game/residents.gd` via separate `crew_actors`, `crew_bodies`, and `crew_phys` arrays (keeping `actors[0..2]` untouched for Pip/Anya/Skitter and `station_state.gd` checkpoints). Each character uses `humanoid_body.gd` (53-bone `game_engine` skeleton, exact CC0 mocap `Idle`/`Walk`/`Talk`/`Float` clips, `1024px` skin maps, preserved garment normal maps), `disposition.gd` profiles (`crew_engineer`, `crew_security`, `crew_scientist`), `resident_physics.gd`, 5-ray obstacle steering (`_steer_crew`) + static-prop ray checks (`_hits_static_prop`) + soft separation, stair-clear waypoints for `crew_security` (`(6.8,0,10.2) -> (14.6,0,10.2) -> (14.6,0,7.2) -> (7.4,0,7.2)`), offline Crew ↔ Player `Y  Talk` / `Y  Next` / `U  Leave` dialogue, and ambient `7.6 s` Crew ↔ Crew proximity exchanges (`26 s` cooldown). `crew_security`'s `female_sportsuit01` crop-top was replaced with `toigo_female_double-breasted_suit`. Static duplicate spawns were removed from `game/atrium.gd`.
- **MPFB2 alpha & motion fixes (`game/humanoid_body.gd`)**: `_fix_material_alpha()` forces `TRANSPARENCY_DISABLED` / `DEPTH_DRAW_OPAQUE_ONLY` / `CULL_BACK` on skin (`.body`), eyes (`low-poly`), clothes, and shoes (fixing glTF `alphaMode=BLEND` skull/socket bleed-through), `TRANSPARENCY_ALPHA_SCISSOR` on brows/lashes/hair, and tones down `toigo_female_suit` (`(0.68, 0.67, 0.62)`, roughness `0.72`). Added exponential speed smoothing + `Idle`↔`Walk` hysteresis (`>0.14` / `<0.06`, immediate `Talk` when `talking and speed < 0.05`), `0.38 s` clip blends, damped gaze overlay, phase offsets, and subtle grounded `spine_02` breathing.
- **Articulated breach attackers & `organic_hunter`**: `game/breach.gd` loads `breach_attacker_{flanker,marksman,prowler}` (9 articulated nodes each) via `_extract_scene_meshes()` into `archetype_meshes` (falling back to legacy `breach_attacker`) with per-archetype plasma eye position and color. `art/organic_hunter/organic_hunter.glb` (10 articulated nodes, ~2.4 m tall) is also preloaded into `archetype_meshes["hunter"]` pending spawn/AI behavior integration (`T13c`).

## Unified actor physics graduation (`T27c`, 2027-01-01)

- `game/residents.gd` (`Pip` `95 kg`, `Anya` `62 kg`, `Skitter` `18 kg`, `Tarek`/`Nora`/`Kenji` `68 kg`), `game/garden_keepers.gd` (`Dew`/`Moss` `16 kg`), `game/drill.gd` (`12 kg`), and `game/breach.gd` (`45 kg`) now run as native solid Jolt **`RigidBody3D`** bodies via `game/physics_actor.gd` (retiring `game/resident_physics.gd`, `HitProxy` `StaticBody3D` capsules, `held_resident`, and `MaterialBody.step_world_coupling`). All humans preserve crisp 53-bone CC0 mocap (`game/humanoid_body.gd`) velocity-locked to real rigid-body velocity while upright/grounded; `atrium_reception_desk` moved to `(-9.6, 0, 2.2)` to clear Dew's lane and `holo_starmap_table` collider widened to `2.55 m` to match its flared plinth.
- `game/active_humanoid.gd` fixed inverted Godot 4.8 Jolt `Generic6DOFJoint3D` angular limits (`-ang_max`/`-ang_min`), restored CC0 `Idle` legs, and fixed `WAVE`/`GUARD`/Zero-G silhouettes (verified by Mac Metal visual QA and 73/73 `physics_chamber_test.gd`).
- **Unified whole-station autonomous navigation (`2027-01-01`):** Retired legacy per-room `bounds_min`/`bounds_max` cages and `allow_upper_deck = false` locks on `Skitter`, crew variants, and Window Garden keepers (`Dew`/`Moss`). Every inhabitant, keeper, and breach attacker (plus all future creatures and enemies such as `organic_hunter` `T13c`) registers in group `&"autonomous_actor"` (auto-opening powered unsealed doors in `game/station_doors.gd`) and queries the shared 3-floor Jolt-baked `game.station_nav` (`game/station_nav.gd`) via `PhysicsActor.follow_goal_world(...)` (with opening-door courtesy wait, dynamic right-hand tangent passing, occupied-waypoint lookahead skip, center-throat door clearance, and stair Portal-Graph Dijkstra). Dropping any creature or resident anywhere in the connected station (Cargo Bay, Cargo Mezzanine, Atrium, Window Garden, Upper Gallery, East Corridor, Upper Passage, Research Lab, Dynamics Chamber `05`) lets them land on walkable decks/stairs and autonomously route home around furniture, through doors, and up/down stairs without snapping or clamping. `Dew`/`Moss` keep precision lane-docked watering while inside the Window Garden and switch to `game.station_nav.plan_path_world(...)` return whenever displaced outside it. `residents.gd` zeros Anya's `walk_cycle` speed below `0.05 m/s` (no walking in place) and adds vertical velocity feedforward to Pip's stair hover PD loop.
- **Remaining roadmap (`T27d`–`T27e`):** Tracked in [unified-physics-plan.md](unified-physics-plan.md), `T27d` adds momentum-preserving Tier-0/Tier-1 Physical LOD (promoting Anya/crew from single-body capsules to the 16-body `ActiveHumanoid` rig on knockdown/grab/Zero-G/combat) plus Nord 4 `perf_bench.gd` pacing; `T27e` adds bidirectional pilot collision impulses and a `RigidBody3D` parked exoskeleton. `organic_hunter` (`T13c`) remains ready to mount as a native `RigidBody3D` creature inheriting `&"autonomous_actor"` + `game.station_nav` when its AI is integrated.
