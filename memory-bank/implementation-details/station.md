# Station atrium

The cargo hold felt cramped. Open a short entrance onto a sunlit plaza where the player can see across several storeys, pick out a destination and walk there. A planet framed by the observation window gives a sense of scale. Keep a clear diagonal sightline from the entrance to the window.

## Connected layout

The 40 × 30 m plaza has a 15 m ceiling, planet window, reception, planted seating and a 20-step stair to a 4 m gallery. The DOCK transform reverses local X and Z and offsets Z by 29 m. The plaza entrance meets the rear bay wall at world Z = 14 m. Transform local resident positions to world space for sight checks. Use the same coordinates in traversal tests.

Both entry scenes build both rooms. Walk through the doorway or use M or MORE for a shortcut. Residents appear by default. N or the plaza menu toggles them for comparison. The [drill](drone-challenge.md) stays in the cargo bay. The atrium starts with magnetic boots off (`boots = false`) and places 5 interactive `RigidBody3D` props (specimen canister and data slate on Arrivals desk, copper sample case, planter nutrient pod, and Window Garden supply crate) configured via `MaterialBody.configure_rigid` on Layer 1 / Mask 7 so they collide with world geometry, actors, and each other while lifting, drifting, tumbling, and falling with gravity changes.

Asterion `0.8.3` adds finite-magazine replenishment via `med_bay`, `cargo_armory`, and (in `0.8.5`) `lab_supply` lockers (`supply_cabinet.glb`), physics-simulated random drops (`ammo_pack_rifle`, `ammo_pack_pistol`, `medkit_pack`) in `game/supplies.gd`, and contextual `Y`/`H` prompts (`game/world_prompt.gd`). Asterion `0.8.5` expands the East Wing with the East Service Corridor, Research Lab (benches, containment pods, mezzanine, 20-step stair, `lab_supply` locker), Upper Gallery Passage, 4 animated/sealable sliding doors (`game/station_doors.gd`), shared room registry (`game/station_rooms.gd`), and updated `station_directory.gd`/`station_map.gd` routing for `Research Lab`. Verified by `game/tests/supplies_test.gd` and `game/tests/routes_test.gd`.

## Station terminal and saved state

`game/station_terminal.gd` owns the paused Profile, Map, Residents, Journal, Actions and Settings pages. Tab opens it on Mac; MORE opens it on Android. The startup page offers Continue from the station autosave, a confirmed New game, and a manual save. The map tracks landmarks and residents. The resident directory can request a local location report or open a radio message to Pip or Anya.

`game/station_state.gd` keeps station time, travel and combat statistics, up to 60 journal entries and 60 radio lines per contact. Its snapshot also stores resident routes and physical state, each resident's threat disposition, the Window Garden and keepers, loose props, cargo-bay drone state, health, medkits, East Wing systems, and the tracked destination. `game/checkpoint.gd` stores that snapshot with the pilot, cargo, equipment, ammunition, gravity, and (as of `0.8.8`) optional `shuttle` dock/flight/course and `settings` snapshots. The shared `station-auto.save` crosses between the atrium, cargo bay, and Shuttle Dock; manual checkpoints remain one slot per scene. Autosave runs every 15 seconds during play (including cockpit flight), on focus loss or app pause, on Shuttle Dock transitions, and before an attack. An active attack cannot overwrite or restore a checkpoint, so Continue resumes from before contact.

## Station systems & Shuttle Dock link (0.8.6–0.8.8)

Asterion `0.8.6` adds `game/station_systems.gd` with the East Wing `breaker_panel.glb` (toggles wing power and emergency door overrides) and `gravity_console.glb` (local East Wing gravity override), verified by `game/tests/station_systems_test.gd`. Asterion `0.8.7–0.8.8` adds `shuttle_dock_terminal` (`teleport_terminal.glb` at plaza `(-11.5, 0.0, 13.6)`, `Y` / touch prompt) connecting the Atrium to the embedded Shuttle Dock (`BAY 01`). See [shuttle-flight](shuttle-flight.md) for the hangar, 6-DOF flight, coupled propulsion modes, tutorial course, orbital landmarks, and docking recovery mechanics.

- **Dynamics Chamber (`05 / DYNAMICS CHAMBER`, `2027-01-01`):** `game/physics_chamber.gd` mounts an isolated `18 × 20 × 7.4 m` Jolt physics test chamber (`x = 48..66`) behind a doorway cut into the Research Lab east wall at `x = 48.0, z = -5.5`, registered in `game/station_rooms.gd` with local gravity delegated through `game/station_systems.gd` and doorway console prompts wired via `game/world_prompt.gd`. Invariants updated (`948230f`): `STATION_BOUNDS_MIN/MAX` expanded to `(-19.4, 0.0, -14.4)..(65.6, 14.5, 42.6)` and `"chamber"` added to `station_rooms.gd` `ADJACENCY` so displaced creatures, residents, and enemies can autonomously navigate to and from Dynamics Chamber `05` and Cargo Bay via `game.station_nav`, while `cargo.size() == 7` remains intact. See [physics](physics.md) for specimens and active-muscle rig details.

## Sound and session recording

`game/station_sound.gd` plays station ambience, footsteps, objects, creature movement, falls, breathing, combat cues and an optional score. Their levels are independent preferences in `user://station-sound.cfg`; music starts muted. The Android build stages the seven PCM sound clips as `.bytes` assets.

The debug-only `game/breach_recorder.gd` stores each observation in its own `user://session-*` directory. It records station and encounter events, gravity, health and sampled resident activity across room changes and scene restarts. Images are sampled periodically and after gravity changes. It does not record audio.

## Window Garden

The five-module garden occupies the left wall as seen from arrivals. Its local origin is at (-16.9, 0, 0) in plaza coordinates, turned 90 degrees about Y. The plaza supplies the walkable floor under the decorative deck. Panorama, seating and water recovery use static triangle collision. The window has a separate transparent barrier, with end closures. The canopy is decorative. A distant sphere gives the window an exterior view. The main walkway and stair remain clear.

Two [garden skitters](inhabitants.md#window-garden-skitters) move between the floor-level refill strip and the planter. Keep the aisle in front of the planter clear for them.

Use `game/tests/garden_test.gd` to check the deck, seat, planter, glazing, canopy structure and third-person movement. `atrium_test.gd` covers the dock crossing and gallery.

## Original first-walk brief

Try a 40 × 30 m footprint and 15 m height. Use simple meshes, daylight, a broad stair to one upper gallery and a few unmistakable landmarks. Put reception beside the entrance and a planter with seating off the main path. A placeholder exterior is enough. Leave open floor for a robot to pass a walking player. Defer crowds, detailed interiors and speech until the space feels right.

On the Nord 4, walk from the dock to the window, climb to the gallery and find the way back without prompts. Check railings, collision, camera clearance, long views and frame times. Compare the sense of openness from both levels. Keep the cargo drill independently playable.

## Expansion

Add curved balconies, lifts and an observation gallery. Cluster transit and medical services near arrivals, shops and a café above the plaza, and labs and offices farther up. Use signs, planted areas, footsteps, machinery and occasional announcements to distinguish places. Add passing ships and orbital motion after measuring the static view.

A possible home between expeditions lets the player deliver a specimen to a scientist and discover changes on a later visit. Keep this possibility independent of the missing ship's explanation.

## Designing around a daily activity

The Window Garden combines glazing, planting, seats and architectural lights in a repeatable side-wall section. Its watering routes give the player a way to see a resource cycle at work. Keep the refill point, routes and root zones legible from the seating area. When refining foliage and lighting, check that a passing keeper remains visible and that player collision still matches the wall and planters. Fixed lanes simplify this first experiment. A shared reservoir alone demonstrates no negotiation between keepers.

## Atrium, Research Lab & Cargo Hold Dressing + Exoskeleton Dock (2026-12-31)

- **Atrium & Research Lab (`game/atrium.gd`)**:
  - Applies world-triplanar `1024px` PBR surface textures (`atrium_floor`, `atrium_wall`, `bulkhead_rib`, `deck_grate`) to plain `PEARL`, `BLUE`, and `DARK` architectural meshes.
  - Mounts 7 `atrium_pillar` columns and 6 `atrium_light_fixture` ceiling luminaires.
  - `_dress_atrium_props()` places `holo_starmap_table` (`(3.6, 0, -2.5)`, `2.55 m` collider), `atrium_reception_desk` (`(-9.6, 0, 2.2)`, clear of Arrivals desk and Dew's Window Garden lane), `atrium_bench` (×2), `info_kiosk` (×2), `atrium_planter` (×2), `wall_signage_frame` (×2), and `med_bay_pod` (×2 in Research Lab); `crew_{engineer,security,scientist}` moved from static spawns to live `PhysicsActor` crew in `game/residents.gd`.
- **Cargo Hold & Exoskeleton Wall Dock (`game/hold.gd`)**:
  - Mounts minimal `exo_dock_rack` on the port wall (`(-8.22, 0, 2.5)`) with `exoskeleton` docked at `(-7.68, 0, 2.5)` and all 5 modular tools (`exo_tool_{hand,drill,pincer,welder,cutter}`) attached to `Forearm_R`.
  - Places `cargo_crate_stack` (×2), `pipe_manifold` (×2), `cargo_crane_hoist`, and rounded `welder_bot` (`(6.8, 0, -0.2)`, clear of loose cargo) with animated `HeadUnit` scan and rotating `BeaconDome`.
  - **Input contract:** `KEY_X` remains reserved for **`SWAP`** (Rifle / Pistol / Scanner in `lab.gd` / `touch.gd`). Exoskeleton controls use **`KEY_H`** (enter/exit), **`KEY_U`** (cycle tool), and **`KEY_J`** (use tool). Entering the exo holsters `equipment`, displays a bottom-center touch **Exo HUD** (`ENTER EXO`, `USE`, `TOOL`, `GRAB`, `EXIT`), and `atrium.gd` suppresses its Cargo Hold `notice.text` override when near/in the exo.
  - **Limb binding, tool alignment & grab physics (`2026-12-31`):** `hold.gd` binds `TorsoCage`, `UpperArm_L/R`, `Forearm_L/R`, `Hand_R`, and `Leg_L/R` with saved rest poses (`_reset_exo_limbs()` on exit). `_pose_exo_limbs(dt)` drives alternating leg swing from `suit.phase`/`suit.pace`, crouch/lean, left arm carry pose, and right arm tool aiming tracking `head.rotation.x` with tool recoil pulse. All 5 quick-lock wrist tools snap to `Vector3(0.02, -0.25, 0.19)` at `rotation.x = 0.558` (matching the 32° `Forearm_R` shell tilt) with static `Hand_R` hidden. `grab()` extends reach to `6.0 m` in exo (`4.5 m` unsuited) and adds boosted lift/damping force (`14.0` spring, `4.0` damping) toward `2.4 m` ahead of the camera.
