# Native cargo physics

## Frame and units

The cargo bay defines a fixed ship frame. Positions use metres, time uses seconds and masses use kilograms. Godot advances physics at 90 Hz. Deck up is +Y and local forward is −Z. The ship has no simulated rotation or orbital acceleration in this room. The [browser experiment](ship.md) has its own planar model and timestep.

| Preset | Downward acceleration (m/s²) |
|---|---:|
| Earth | 9.81 |
| Mars | 3.71 |
| Moon | 1.62 |
| Zero gravity | 0 |

Changing the preset wakes cargo and scales each body's gravity relative to the engine default. It changes acceleration while preserving existing velocity. In zero gravity the boots approximate deck attraction at 6 m/s² with horizontal braking. They cannot attach to arbitrary walls.

## Impulses and rotation

For an isolated impulse $\mathbf J$ at displacement $\mathbf r$ from the centre of mass,

$$
\Delta\mathbf v = \mathbf J/m, \qquad
\Delta\mathbf L = \mathbf r \times \mathbf J.
$$

Rifle and pistol hits apply 8 and 4 N·s respectively at the hit point. Off-centre hits can spin a body. Godot derives inertia from mass and collision geometry. A throw applies 55 N·s centrally along the aim direction. Existing spin persists. The values below are changes in speed along the impulse axis, before other forces and contacts.

| Body | Mass | Change (m/s) |
|---|---:|---:|
| Light locker | 8 kg | 6.875 |
| Heavy locker | 32 kg | 1.71875 |
| Free pilot, opposite direction | 100 kg assumed | 0.55 |

Grounded boots absorb recoil. The controller applies opposite linear recoil when boots are released or the pilot is airborne. Ground movement can brake that recoil. The pilot has no simulated moment of inertia. Weapon kick changes aim and visual pose separately.

## Assisted handling

Grab uses a 4.5 m sight line. The target lies 2 m ahead of the eye. With displacement $\mathbf e$ from cargo to target, the applied force is

$$
\mathbf F = m[30\mathbf e + 9(\mathbf v_{pilot}-\mathbf v_{cargo}) + g\hat{\mathbf y}].
$$

The gains have units s⁻² and s⁻¹. Scaling by mass gives similar tracking across masses. The upward term compensates gravity. The hold releases beyond 4 m of error. Manual rotation changes angular velocity directly. This assisted hold supplies external force and torque, so momentum comparisons should isolate the throw itself.

## Drift and tests

With boots released at zero gravity, local thrust accelerates at 3.5 m/s². Turning changes the next thrust direction while existing velocity coasts in ship coordinates. The controller caps speed at 12 m/s. Roll rotates view and thrust axes while the capsule stays upright. A grip arrests motion and release sets outward speed to 3 m/s. These are control assists.

`game/tests/lab_test.gd` compares throws across both locker masses, gravity and boots. `game/tests/hold_test.gd` checks wall traversal, push-off and roll. Future rotational tests should compare centre and end hits on the same spar while separated from walls. Articulated restraints, pilot angular recoil and atmospheric drag remain outside the native model.

## Atrium loose props & player zero-G release (`0.7.11`)

- `game/atrium.gd` adds 5 interactive `RigidBody3D` station props (`lab.props`, collision layer 4, mask `1 | 4` so they collide with geometry and each other without blocking mask-1 sightlines) while keeping `cargo.size() == 7` unchanged for hold/checkpoint tests: Arrivals desk specimen canister (2.0 kg), field data slate (1.2 kg), copper sample case (5.5 kg), planter nutrient pod (2.5 kg), and Window Garden supply crate (6.0 kg). `grab()` uses mask `5` and `fire()`/`scan` uses mask `7`.
- Switching from non-zero gravity to `ZERO G` applies a gentle deterministic release velocity and spin to unheld `cargo` and `props` (plus lighter 0.08 damping in Zero G) so resting objects visibly lift and tumble instead of staying frozen on surfaces.
- The atrium starts with `boots = false` so tapping `GRAV` into `ZERO G` floats the player immediately (giving an initial 0.42 m/s upward lift if grounded). Cargo Lab and Hold retain `boots = true` for compatibility; pressing `Space`/`JUMP` in Zero G with boots on and empty hands disengages mag-boots and pushes off upward (1.35 m/s).

## Embodied resident & creature gravity physics (`game/resident_physics.gd`)

Residents (Pip, Anya), the juvenile skitter and Window Garden keepers (Dew, Moss) each run a `ResidentPhysics` state machine (`GROUNDED` → `FLOATING` → `FALLING` → `RECOVERING` → `GROUNDED`):

- **Floating (`ZERO G`):** Preserves recent velocity, adds a deterministic gentle lift impulse and non-yaw tumble angular velocity around the body's center of mass (`COM_Y`: Anya 0.92 m, Pip 0.68 m, skitters 0.18 m), bounces softly off mask-1 geometry with tangential spin, clamps inside room bounds, and reacts to player bumps.
- **Falling (gravity ON):** Integrates `vel.y -= G[gravity_index] * dt` with air drag and horizontal ray checks. Performs one small damped rebound on impacts above 2.6 m/s. Landing on an unwalkable elevated surface (e.g. desk/planter outside the stair/gallery zone) slides the actor off the edge instead of stranding it.
- **Recovering & resuming:** Slerps orientation back upright over 0.55–1.50 s scaled by tilt angle and impact speed, keeping ground clearance matched to tilt while bodies animate their recovery poses. On completion (`just_recovered`), Pip and Anya re-plan active escort or return routes from their landing spot, the skitter resumes foraging/approaching, and Dew/Moss walk back laterally to their watering lanes.

Verified end-to-end by `game/tests/gravity_physics_test.gd` (Zero-G lift/tumble, Earth vs Moon fall speed, recovery without deck sinking, water conservation, task resumption, and live-state reporting).

Asterion `0.8.3` adds physics-simulated random supply drops (`ammo_pack_rifle`, `ammo_pack_pistol`, `medkit_pack`) in `game/supplies.gd`. Asterion `0.8.5` adds shot impulses on residents (`game/resident_physics.gd`, `game/atrium.gd`).

## Health, injury and recovery (`0.8.2`)

`game/vitality.gd` keeps health from 0 to 100 for the pilot, three atrium residents and two Window Garden keepers. It applies player and resident fall damage when landing speed reaches 5.4 m/s. Cargo or loose-prop contact can injure the pilot when relative impact speed reaches 4.5 m/s. Combat hits, including player shots that strike residents, use the same damage service. Zero gravity does not count as a hard landing.

The terminal's Profile page spends one of the two starting first-aid kits to restore up to 50 HP. Incapacitated residents and keepers remain down until helped or until their seven-second recovery timer expires; the automatic recovery returns them at 35 HP. Residents → Assist is available within 3 m and restores full health. A downed pilot is taken to the Recovery page; Recover at dock restores full health and resets movement at the dock.

Health uses stable actor keys in the station snapshot and resumes with the rest of station state. Save and restore are blocked during an attack, and a downed pilot cannot overwrite the autosave. Old manual saves without station data continue to load with full health and two kits.

**Diagnosed Nord 4 playtest issues (2026-12-29, pending fix in [bug-ledger-2026-12-29](bug-ledger-2026-12-29.md)):** (1) `game/atrium.gd` uses a single upright sphere per resident (missing Anya's head/legs, offset above Skitter's origin, ignoring Zero-G tilt) and `game/health_hud.gd` hides HP tags past `6 m`; (2) `mag = 8.0/4.0` N·s on `65–85 kg` yields `~0.1 m/s` delta-v yet forces every grounded hit into `FALLING -> RECOVERING`; and (3) `game/vitality.gd` `_release_incapacitation()` calls `reset_grounded(pos, gravity_index)` with `last_gravity = 3`, preventing `on_gravity_changed()` from firing so recovered residents stay grounded in Zero G.

## Unified material-body contract (2026-12-31, partial)

- Added `game/material_body.gd` defining a shared interface (`kind_of`, `mass_of`, `can_weld`, `apply_impulse`) across `RigidBody3D` (`cargo`, `robot`, `prop`) and `residents.gd` actors (`human`, `robot`, `creature`).
- In `game/hold.gd`, `welder_bot` (`85 kg`, `robot`) and both `cargo_crate_stack` props (`64 kg`, `cargo`) were converted from static `hull` boxes into dynamic `RigidBody3D`s (kept outside `cargo[]` to preserve the `cargo.size() == 7` checkpoint/test invariant). Exo `DRILL`, `WELDER`, and `CUTTER` route through `MaterialBody.apply_impulse(...)`.
- In `game/residents.gd`, added `body_info_for(collider)` (guarded with `cur is Node3D`), `apply_world_impulse(collider, world_impulse, world_pos)` (routing into `resident_physics.gd` + `disposition.scare(..., "impact")` + cooldown-throttled ambient captions + pitch-matched `clank` audio), and lightweight `HitProxy` `StaticBody3D` capsules on **collision layer `4`** (`collision_mask = 0`) for Pip (`95 kg`), Anya (`62 kg`), Skitter (`18 kg`), and all 3 crew variants (`68 kg`).
- **Known architectural gap (next session target):** Because `HitProxy` sits on layer `4` with `collision_mask = 0` and drones (`breach.gd`, `garden_keepers.gd`) lack physics bodies, thrown cargo `RigidBody3D`s still pass through humans and drones, and `residents.gd` patrol steering overwrites `held_resident.global_position`. Completing parity requires: (1) layer-1 collision coupling, (2) `RigidBody3D` contact-monitored impulse/momentum exchange, (3) AI physics-ownership yield (`is_held` / `is_airborne()` / `stun_time > 0`), and (4) thruster-driven drone physics.
