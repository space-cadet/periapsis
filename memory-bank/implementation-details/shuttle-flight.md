# Shuttle Dock & 6-DOF Flight

Asterion `0.8.7–0.8.8` (builds `28`–`36`) connects the Atrium to a playable orbital Shuttle Dock (`BAY 01`) with full 6-DOF flight, coupled propulsion modes, a 6-gate tutorial course, a 6-target training range, textured Earth/Moon orbital landmarks, anti-wedge docking, and cold-resume persistence.

## Atrium ↔ Shuttle Dock Teleport (`embedded = true`)

- **Endpoints**: Atrium Dock 01 mounts `shuttle_dock_terminal` at plaza `(-6.2, 0.0, 12.0)` (`yaw = PI`, `3.0 m` prompt reach, `"SHUTTLE DOCK"` lintel sign) in `game/station_systems.gd`. The Shuttle Dock mounts a matching `ReturnTerminal` at `(0.0, 0.0, 18.2)` (`rotation.y = PI`, `2.8 m` reach, `"RETURN TO ASTERION"`) in `game/shuttle_dock.gd`.
- **Shared Asset & Walkable Pad**: Both endpoints load `art/teleport_terminal/teleport_terminal.glb` (`2.13 × 2.955 × 1.989 m`, open front `+Z`). Colliders cover only the rear arch base and right-front podium so the circular pad remains walkable. Emission pulsing targets only `PadRing` and `CyanEnergy` material surfaces on `EmitterCore`, preserving brushed-titanium/dark-slate/amber PBR materials.
- **Scene Ownership & Isolation**: `game/atrium.gd` instantiates `ShuttleDock` at `SHUTTLE_DOCK_ORIGIN = (0.0, 0.0, 500.0)` with `embedded = true` while keeping `atrium` running so the single `CharacterBody3D` pilot, `touch.gd`, `world_prompt.gd`, gravity/boots, and HUD behave identically inside the dock. On entry, `enter_shuttle_dock()` hides Atrium direct `Node3D` children (excluding `pilot`, `camera`, `plaza_sun`), swaps `plaza_env.environment` with `build_space_environment()` (`BG_SKY`, ACES tonemap, restrained glow), sets `camera.far = 3000.0`, plays a chime, and triggers a brief cyan transit flash overlay. `return_from_shuttle_dock()` restores every saved reference cleanly.

## Hangar Bay & Lighting (`game/shuttle_dock.gd`)

- **Geometry**: `18 m` wide × `48 m` long × **`5.8 m` tall** bay (raised from `4.2 m` so the `4.2 m` shuttle cannot wedge vertically), with a `12 m × 5.8 m` launch aperture at `z = -23.0` sealed by sliding `bay_door.glb` leaves scaled `5.8 / 4.2` vertically.
- **Painted Deck Floor (`HANGAR_FLOOR_SHADER`)**: Replaces the bright flat `PEARL` floor with deep slate-graphite epoxy/steel seams, recessed dark `BAY 01` mat, amber parking perimeter, dashed launch centerline, `45°` yellow/black hazard apron in front of the blast doors, side pedestrian safety walkways, and a cyan staging ring around the return teleporter pad.
- **Shadowed Lighting**: `DockSun` (`(-24°, -125°, 0°)`, `energy = 2.65`, `shadow_enabled = true`, `directional_shadow_max_distance = 70.0`) lets the hangar roof shade the deck while space outside stays crisply sunlit, paired with `EarthshineLight` (`0.44`), dimmed `ConcourseLight` (`1.15` at `y = 5.3`), and warm `BayNoseLight` (`0.85` at `y = 5.2`).

## Shuttle Hull, Cockpit, Docking & Recovery

- **Model & Cockpit**: `shuttle.glb` is rotated `PI` around Y so its nose faces `-Z` toward Bay 01's launch lane. `CockpitView` sits at `(0.0, 1.38, -0.52)` behind an animated translucent `Canopy`, inside `cockpit_interior.glb` with 3 live `Label3D` MFDs recessed at `z = 0.008` in `MfdScreen`, GLB-base-relative animated `ControlStick`/`ThrottleLever`, twin nose pulse cannons (`PulseCannon_L/R`), thruster plumes, wrapping `SpaceDust`, and cockpit audio (`air`, `lift`, `clank`).
- **Anti-Wedge Hull**: `HullCollision` uses a rounded `CapsuleShape3D(radius = 0.85, height = 4.2)` rotated along `Z` with `PhysicsMaterial(friction = 0.0, bounce = 0.25)` so contacts slide cleanly instead of jamming sharp box corners.
- **Bi-Directional Docking & Recovery**: `can_dock(home)` accepts both nose-out (`-Z`) and nose-in (`+Z`) attitudes within `18.0 m`, `2.2 m/s`, `0.45 rad/s`, and `0.61 rad`. `dock_blocker_reason(home)` reports the specific failed envelope condition. During `FREE` flight, `stuck_timer` (`0.65 s` of contact + thrust `> 0.12` + speed `< 0.25 m/s`) nudges the hull into the clear lane and zeroes spin. `ControlsPanel → RECOVER TO BAY 01` emits `recover_requested` → `recover_to_bay()`, towing the shuttle cleanly back to `DOCKED` from anywhere.

## Propulsion Modes & Flight Controls (`game/shuttle_flight.gd`)

- **Persisted Config**: `user://flight-controls-v1.cfg` (`user://test-flight-controls.cfg` under `--script`/`--test-controls`) stores 6 axis sense inversions, `thrust_scale`/`rotation_scale` (`0.5–1.5×`), `voice_tutorial`, `flight_assist`, `swap_pads`, `control_layout`, and `propulsion_mode`.
- **Propulsion Modes** (`ControlsPanel → PropulsionModeButton` + `FlightReticle` readout):
  - **`cruise`** (default): Move-pad axial deadzone (`< 0.14` cross-axis when pushing `> 0.22`) plus per-axis local RCS counter-braking (`14.0 m/s²`) on X and Y when released so strafe/vertical inputs produce bounded displacements while forward/back coasts.
  - **`coupled`**: Auto-brakes X, Y (`14.0 m/s²`), and Z (`10.0 m/s²`) on release.
  - **`newtonian`**: Pure 6-DOF drift with no automatic translational damping.
- **Layout Editor**: `FlightLayoutEditor` supports dragging 15 movable flight controls (rejecting overlap and the top-left telemetry area), tap-two-controls slot reassignment, `SWAP PADS`, `CANCEL`, `RESET`, and `DONE`. Opening `ControlsPanel` or layout edit clears held touch inputs.

## Orbital Layout, Planets, Course & Range (`game/shuttle_course.gd`)

- **Space-Scale Clearances** (`far = 3000.0`, `StarField` at `720–880 m`):
  - `AsterionExteriorRing` (`asterion_exterior.glb` v2) centered at `(0, 18, -210)` (`r ~ 43.41 m` ring, `47.1 m` solar tip).
  - `NavBuoy_1/2` at `(±28, 4, -52)`, `CommSatellite` (`comm_satellite.glb`, sweeping `Dish`, pulsing `StatusBeacon`, `3.2 m` collider) at `(92, 52, -118)`, `AsteroidCluster` (`asteroid_cluster.glb`, 5 tumbling rocks with `[5.4, 4.1, 3.2, 2.6, 2.2] m` sphere colliders) at `(-115, 62, -275)`.
  - `Earth` (`r = 180`) + `EarthAtmosphere` (`r = 189`) at `(-280, -160, -480)` and `Moon` (`r = 48`) at `(420, 145, -660)`, rendered via equirectangular `EARTH_SHADER`/`MOON_SHADER` loading `res://planet_<stem>.bytes` (`earth_albedo`, RGBA drifting `earth_clouds`, `earth_night`, `moon_albedo`, finite-difference `moon_bump`) with procedural shader fallback.
- **Tutorial Course & Training Range**: 6 gates (`1.35×` `orbital_gate.glb`, `GATE_CLEAR_DIST = 10.5`, progressive active+next visibility, `>= 50 m` clear of Asterion ring, `>= 20 m` pairwise across all obstacles/targets/landmarks) and 6 bobbing destructible `range_target.glb` drones (auto-respawning `5 s` after clear, twin pulse cannons with `2.6 m` aim assist). `GuideChevrons` hide within `28 m` and space at fixed `12 m` intervals starting `18 m` ahead. `FlightReticle` draws a `92 px` center-ring steering arrow whenever the target gate or `BAY 01` is `> 12°` off-axis (including behind). `GuideCard` prepends `_direction_cue_to()` turn cues (`TURN AROUND ↺`, `◀ TURN LEFT`, `TURN RIGHT ▶`, `CLIMB ▲`, `DESCEND ▼`) and uses Pip's `api_settings.audio` TTS coach (`VOICE ON` / `TEXT ONLY` toggle). While the course is active and uncompleted, `tutorial_limiter` caps normal speed at `18.0 m/s` (`28.0 m/s` boost), spin at `1.05 rad/s`, and scales thrust `0.68×` / turn `0.62×` (defaults `false` on standalone `ShuttleFlight`).

## Cold-Resume Persistence & Verification

- `game/checkpoint.gd` and `game/atrium.gd` persist both `shuttle` (`in_dock`, `boarded`, `dock_pilot_local_pos/yaw`, `dock_head_rot`, `flight`, `flight_assist`, `bay_door_open`, `course`) and `settings` (`flight`, `touch`, `sound`, `display`).
- `enter_shuttle_dock(from_save := true)` bypasses open-terminal guards so Start-screen `Continue` and `Load manual save` restore straight into the Shuttle Dock (on foot or mid-flight). Entry saves occur *after* entering, `SAVE FLIGHT` writes both manual and `station-auto.save` slots, cockpit `_physics_process` ticks the 15 s autosave, and `station_terminal.gd` keeps the Atrium terminal/minimap hidden and cursor visible when resuming into the cockpit. Resuming a `FREE`-flight shuttle pinned outside the safe bay interior auto-relocates it into the clear lane.
- Isolated `--script` tests pass `persist_to_cfg = (directory == "user://")` so player `.cfg` files are never overwritten.
- Verification suites (`--fixed-fps 90 --script`): `shuttle_dock_test.gd -- --touch`, `shuttle_flight_test.gd`, and `shuttle_dock_integration_test.gd` (touch & desktop).
