# Native cargo physics

## Frame and units

The cargo bay defines a fixed ship frame. Positions use metres, time uses seconds and masses use kilograms. Godot 4.8 advances physics at 90 Hz on **Jolt Physics** (`3d/physics_engine="Jolt Physics"` in `game/project.godot`, with a `+0.02 m` buffer on `gear_probe.shape` in `game/lab.gd` for Jolt box corner rounding). Deck up is +Y and local forward is −Z. The ship has no simulated rotation or orbital acceleration in this room. The [browser experiment](ship.md) has its own planar model and timestep.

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

## Unified material-body physics & Jolt Dynamics Chamber (2027-01-01)

- **Project-wide principle:** Every physical body—living or dead—should obey identical laws (mass, inertia, collisions, momentum exchange, gravity), differing only by active actuator/muscle authority $u \in [0, 1]$. Mobile hardware is treated as LOD rather than a design ceiling; full desktop physical parity is the canonical target.
- **Factory + scene-group contract (`game/material_body.gd`):**
  - `configure_rigid(...)` registers dynamic `RigidBody3D`s into `GROUP_RIGID` (`&"material_rigid"`, Layer 1 / Mask 7) across `game/lab.gd`, `game/hold.gd` (`load_item`, `_spawn_dynamic_prop`, `welder_bot`), `game/atrium.gd` (`add_prop`, keeping `cargo.size() == 7`), `game/supplies.gd` (`spawn_drop`), and `game/physics_chamber.gd`.
  - `sync_body_gravity` / `sync_all_gravity` centralize gravity synchronization (removing duplicate loops in `game/station_systems.gd` and `game/supplies.gd`).
  - `GROUP_ACTOR` (`&"material_actor"`), `find_actor_for`, `apply_world_impulse_any`, and reduced-mass `step_world_coupling` couple solid impacts across `game/residents.gd` (with `_ensure_all_hit_proxies()` called in `_ready()` so Layer-4 `HitProxy` capsules exist in normal play), `game/garden_keepers.gd` (`16 kg` `HitProxy` capsules on Dew & Moss), and `game/breach.gd` (legacy `check_prop_impacts()` skips `contact_monitor` props).
  - `game/hold.gd` and `game/lab.gd` add `held_resident` AI yield, wall ray-clamping, throwing (`on_thrown`), and horizontal pilot-vs-`RigidBody3D` push after `move_and_slide()`. `game/resident_physics.gd` tunes grounded knockback vs. stumble thresholds.
- **East Wing Dynamics Chamber & active-muscle humanoid (`game/physics_chamber.gd`, `game/active_humanoid.gd`):**
  - Isolated `18 × 20 × 7.4 m` chamber (`05 / DYNAMICS CHAMBER`, `x = 48..66`, behind Research Lab `03`) with Layer-1/Mask-7 specimens (`8/32/64 kg` cargo, `35 kg` RCS thruster drone, `18 kg` hopper creature, and `ActiveHumanoid`) and a doorway console (`Y` gravity, `K` muscle authority `100%/35%/0%`, `M` motion `IDLE`/`WALK`/`WAVE`/`CROUCH`/`GUARD`, `O` drone RCS, `P` reset).
  - `ActiveHumanoid` is a 16-body (~72.6 kg), 15-joint (`Generic6DOFJoint3D`) Jolt active-muscle rig driving the live 53-bone skinned MPFB2 `Skeleton3D` (`crew_scientist`, fallback `mpfb_anya`) with Newton's-3rd-law PD torques, smoothed pose/pelvis/yaw transitions, 2-bone leg flexion IK, pose-aligned vestibular spine torques, head stabilization, reflexes (gaze, threat flinch, airborne brace, coherent Zero-G NASA Neutral Body Posture, get-up, 0% ragdoll), grab yield (`is_held`, `effective_grab_mass`, `55%/45%` lift split), and contact-monitored stagger/knockdown (`stun_timer`/`stagger_timer`).
- **90 Hz PD stability invariants:** Explicit `kd` exceeding $I/\Delta t$ and unattenuated axial twist on thin `CapsuleShape3D` limbs ($I_{\text{axial}} \approx 0.0018\text{–}0.0068\text{ kg}\cdot\text{m}^2$) drive limbs to Jolt's `47.12 rad/s` cap. Relying on implicit Jolt `angular_damp`, attenuating axial twist (`0.06×`), scaling distal box torques (`0.28×`), guarding `in_getup` with upright checks (preventing false triggers during `CROUCH`), and applying coherent whole-body Zero-G lift reduced peak limb speed to `3.36 rad/s`.
- **Dynamics Chamber v2 (`T27b`, 2027-01-01):**
  - `game/active_humanoid.gd` (v2) replaced explicit PD torques (`angular_damp = 10.0 * u`) and skyhook torso torques with Jolt implicit `Generic6DOFJoint3D` angular motor servos (`PARAM_ANGULAR_DRIVE_TORQUE_LIMIT`, verified sign `target = -w_cmd`, `angular_damp = 0.35` active / `0.90` Zero G), a mesh-stripped CC0 mocap reference `Skeleton3D`/`AnimationPlayer` (`Idle`/`Walk`/`Float`, softening the rest-to-clip thoracic hunch), active clavicle sync (`clavicle_l`/`clavicle_r`, `0.32×` slerp capped at `0.42 rad`), foot-contact-gated GRF clamped to the Coulomb friction cone (`0.85 * f_y`, applying `-F` to dynamic supports underfoot), and velocity-excess Capture-Point balance & catch-stepping (`p_up = 0.93–1.00` across all 8 transitions, `3.03 rad/s` Zero-G peak, `18 N·s` push recovers upright without stun, `8 kg` / `55 N·s` box still knocks down).
  - `game/active_skitter.gd` replaced the primitive hopping sphere with an `18 kg` native Jolt `RigidBody3D` mounting `skitter.glb` driven by 6 virtual-leg spring-damper GRF contacts (`STANCE_FRAC = 0.55`, friction cone `0.95 * f_n`, Newton's-3rd-law reaction on dynamic supports, world-space 2-bone leg IK, ground-contact-gated self-righting, `0` grounded legs in Zero G or at `0%` muscle).
- **Verification & open work:** `T27a` (single-solver `MaterialBody` parity bugfixes, `pilot.collision_mask = 5`, `crew0`–`crew2` vitality/shot parity, Newton's-3rd-law throw recoil) and `T27b` pass **17/17** headless suites (`physics_chamber_test.gd` 67/67, including fixed `atrium_test.gd` and `supplies_test.gd`). Ready for Mac Metal / Nord 4 playtest of Dynamics Chamber `05` before `T27c` station-wide graduation (see [unified-physics-plan.md](unified-physics-plan.md)).
