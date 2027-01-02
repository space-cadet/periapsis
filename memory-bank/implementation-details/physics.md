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

## Embodied resident & creature gravity physics (`game/resident_physics.gd`, superseded in `T27c` by `game/physics_actor.gd`)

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
  - `sync_body_gravity` keeps the previous gravity index on the rigid body. New bodies start without a transition impulse, and deleting a body removes its history. Station restoration clears the metadata on live members of the rigid-body group.
  - `MaterialBody.apply_world_impulse_any` applies impulses directly to rigid bodies. For other colliders it asks handlers in `material_actor` to identify the actor and apply the impulse.
  - `lab.gd` owns the grip. Use `_set_held` and `_release_held` to keep pilot collision exceptions and resident steering in sync, including during checkpoint restoration. Ordinary throws and the exoskeleton pincer use `_throw_held`. It releases the grip, dispatches the impulse to a humanoid, resident or loose body and applies recoil to the pilot unless grounded with boots engaged.
  - Resident motion still uses speed caps and an upward knockback component in `physics_actor.gd`. These gameplay controls can change momentum. Do not use resident collisions as a quantitative conservation test.
- **East Wing Dynamics Chamber & active-muscle humanoid (`game/physics_chamber.gd`, `game/active_humanoid.gd`):**
  - Isolated `18 × 20 × 7.4 m` chamber (`05 / DYNAMICS CHAMBER`, `x = 48..66`, behind Research Lab `03`) with Layer-1/Mask-7 specimens (`8/32/64 kg` cargo, `35 kg` RCS thruster drone, `18 kg` hopper creature, and `ActiveHumanoid`) and a doorway console (`Y` gravity, `K` muscle authority `100%/35%/0%`, `M` motion `IDLE`/`WALK`/`WAVE`/`CROUCH`/`GUARD`, `O` drone RCS, `P` reset).
  - `ActiveHumanoid` is a 16-body (~72.6 kg), 15-joint (`Generic6DOFJoint3D`) Jolt active-muscle rig driving the live 53-bone skinned MPFB2 `Skeleton3D` (`crew_scientist`, fallback `mpfb_anya`) with Newton's-3rd-law PD torques, smoothed pose/pelvis/yaw transitions, 2-bone leg flexion IK, pose-aligned vestibular spine torques, head stabilization, reflexes (gaze, threat flinch, airborne brace, coherent Zero-G NASA Neutral Body Posture, get-up, 0% ragdoll), grab yield (`is_held`, `effective_grab_mass`, `55%/45%` lift split), and contact-monitored stagger/knockdown (`stun_timer`/`stagger_timer`).
- **90 Hz PD stability invariants:** Explicit `kd` exceeding $I/\Delta t$ and unattenuated axial twist on thin `CapsuleShape3D` limbs ($I_{\text{axial}} \approx 0.0018\text{–}0.0068\text{ kg}\cdot\text{m}^2$) drive limbs to Jolt's `47.12 rad/s` cap. Relying on implicit Jolt `angular_damp`, attenuating axial twist (`0.06×`), scaling distal box torques (`0.28×`), guarding `in_getup` with upright checks (preventing false triggers during `CROUCH`), and applying coherent whole-body Zero-G lift reduced peak limb speed to `3.36 rad/s`.
- **Dynamics Chamber v2 (`T27b`, 2027-01-01):**
  - `game/active_humanoid.gd` (v2) replaced explicit PD torques (`angular_damp = 10.0 * u`) with Jolt implicit `Generic6DOFJoint3D` angular motor servos (`PARAM_ANGULAR_DRIVE_TORQUE_LIMIT`, verified sign `target = -w_cmd`, `angular_damp = 0.35` active / `0.90` Zero G), a mesh-stripped CC0 mocap reference `Skeleton3D`/`AnimationPlayer` (`Idle`/`Walk`/`Float`, softening the rest-to-clip thoracic hunch), active clavicle sync (`clavicle_l`/`clavicle_r`, `0.32×` slerp capped at `0.42 rad`), pelvis support estimated from foot proximity and collisions, with horizontal force clamped to the Coulomb friction cone (`0.85 * f_y`, applying `-F` to dynamic supports underfoot), and velocity-excess Capture-Point balance & catch-stepping (`p_up = 0.93–1.00` across all 8 transitions, `3.03 rad/s` Zero-G peak, `18 N·s` push recovers upright without stun, `8 kg` / `55 N·s` box still knocks down).
  - **Zero-G demonstration.** The chamber deliberately launches occupants when gravity switches off so drift and rotation are visible. For an unheld humanoid, the controller adds `(0.06, 0.42, -0.05)` m/s to each segment and spins the pelvis, abdomen and chest. Preserve this stimulus. For momentum tests, measure from immediately after launch or disable the stimulus in the test setup.
  - **Standing under gravity.** Support requires an external Jolt contact whose normal has an upward component of at least 0.5. Feet supply standing support. The pelvis, abdomen, chest and hands can provide support during get-up. This replaces the 22 cm foot and 35 cm pelvis rays that permitted forces before contact. The 12 cm lift regression samples after each controller update until landing.
  - `game/active_skitter.gd` replaced the primitive hopping sphere with an `18 kg` native Jolt `RigidBody3D` mounting `skitter.glb` driven by 6 virtual-leg spring-damper GRF contacts (`STANCE_FRAC = 0.55`, friction cone `0.95 * f_n`, Newton's-3rd-law reaction on dynamic supports, world-space 2-bone leg IK, ground-contact-gated self-righting, `0` grounded legs in Zero G or at `0%` muscle).
- **Verification & open work:** `T27a` (single-solver `MaterialBody` parity bugfixes, `pilot.collision_mask = 5`, `crew0`–`crew2` vitality/shot parity, Newton's-3rd-law throw recoil) and `T27b` passed **17/17** headless suites (`physics_chamber_test.gd` 67/67).

## Station-wide native `RigidBody3D` graduation & `ActiveHumanoid` Jolt fix (`T27c`, 2027-01-01)

- **Root-cause fix in `game/active_humanoid.gd`:** Godot 4.8 Jolt `Generic6DOFJoint3D` angular limits use the negated sign convention (`angle = -child_rot_rel_parent`), matching the verified motor sign (`-w_cmd`). Negating and swapping `ang_min_deg`/`ang_max_deg` inside `_add_joint()` unlocked real knee flexion during `Walk` (from `7°–8°` locked straight up to `73.7°` peak, stance tracking `0.3°–2.8°`), widened `KneeL/R` Y limits to `±18°`, stopped the stiff 2-bone leg override during `IDLE`/`WAVE`, fixed `WAVE` (`q_uar = (-1.18, 0, -0.78 + 0.08*wv)`, `q_far = (-1.42, 0, 0.30*wv)`, pelvis counter-lean `(-0.07, -0.05)`) and `GUARD` (FK-solved `q_ual = (-0.50, -1.00, -0.10)`, `q_fal = (-1.30, -0.35, 0)` mirrored), strengthened pelvis balance (`420 N·m`), and raised Zero-G release lift (`0.42 m/s`, `angular_damp = 1.25`, `2.79 rad/s` peak limb speed).
- **Native Jolt `RigidBody3D` actor controller (`game/physics_actor.gd`):** Replaced `game/resident_physics.gd` with real Jolt `RigidBody3D` actors (`layer = 4, mask = 7`, `can_sleep = false`, angular axes locked on the Tier-1 walking capsule while visual rigs apply CoM tilt). Provides Coulomb-clamped deck traction (`maxf(g * 1.35, 7.5)` m/s² for mag-sole / tarsal grip), `0.26 m` stair step-up probing (clears `0.20 m` risers while blocked by furniture/walls), Pip vertical PD hover thrusters, dual-height mask-5 obstacle/pilot steering (`steer_around`), exact Jolt rigid-body momentum-exchange collision detection (`dv_world` + `v_close_est` knockdown & `vitality.damage()` with `was_grounded` knock-hop guard), Zero-G drift/tumble, falls, and self-righting recovery.
- **Full population & combat migration:**
  - `game/residents.gd` & `game/garden_keepers.gd`: All 8 station actors (`Pip` `95 kg`, `Anya` `62 kg`, `Skitter` `18 kg`, `Tarek`/`Nora`/`Kenji` `68 kg`, `Dew`/`Moss` `16 kg`) are native `RigidBody3D`s preserving crisp 53-bone CC0 mocap (`game/humanoid_body.gd`) velocity-locked to real horizontal rigid-body velocity. Fixed `atrium_reception_desk` (`(-11.2, 0, 2.2)` → `(-9.6, 0, 2.2)`) after real physics exposed it blocking Dew's lane, widened `holo_starmap_table` collider (`2.0 → 2.55 m`) to match its flared black base plinth, and adjusted Tarek's waypoint 1 (`(-4.2, 0, 8.6)`).
  - `game/drill.gd` (`12 kg`, `layer = 2, mask = 7`, `FREEZE_MODE_STATIC` via `set_active()` when paused in Atrium/Shuttle Dock) & `game/breach.gd` + `game/intruder_mind.gd` (`45 kg`, `layer = 2, mask = 7`): Native Jolt `RigidBody3D` RCS thruster bodies scaled by stun/damage authority $u \in [0, 1]$, with real weapon impulses and rigid-body prop impacts. `game/station_state.gd` zeroes restored drone velocities.
  - `game/lab.gd`, `game/hold.gd`, `game/atrium.gd`, `game/material_body.gd`, `game/vitality.gd`, `game/threat_response.gd`: Unified grab/throw onto `held: RigidBody3D` (`_set_held`/`_release_held`, preventing double shot impulse on managed actors/drones/attackers), extended `resolve_resident_shot` past capsule surface hit, excluded actor self-RIDs in `threat_response.gd`, and retired `game/resident_physics.gd`, `HitProxy`, `held_resident`, and `MaterialBody.step_world_coupling` / `step_contact_coupling`.
- **Verification:** **19/19** headless suites pass (`physics_chamber_test.gd` 73/73 incl. Test 15 anti-clipping against `holo_starmap_table`, dynamic 32 kg locker collision with Tarek, 8/8 native actors with 0 `HitProxy`, 6/6 drill RBs, 3/3 breach RBs, `73.7°` `WALK` knee flexion; `neighborhood_gravity_test.gd`, `watering_test.gd`, `gravity_physics_test.gd`, `residents_test.gd`, `breach_test.gd`, `intruder_test.gd`, `drill_test.gd -- --touch`, etc.) plus **Mac Metal visual QA** across 11 unoccluded frames (`WALK` knee flexion, `WAVE`, `CROUCH`, `GUARD`, `ZERO G`, `Anya` vs `holo_starmap_table` zero boot clipping, `Dew` garden grounding). Open next: `T27d` (Tier-0/Tier-1 Physical LOD + Nord 4 `perf_bench.gd`) and `T27e` (two-way pilot impulse exchange + parked `RigidBody3D` exo).

## Whole-station autonomous navigability (`T27c` follow-up, 2027-01-01)

- **Shared 3-floor Jolt-baked navigator (`game/station_nav.gd`):** Mounted on `atrium.gd` (`game.station_nav.setup(self, DOCK)`) so every room, creature, resident, and enemy shares one world-space service even when `residents` is toggled off. Bakes 3 indoor-rect-filtered `AStarGrid2D` decks (`CELL = 0.50 m`, `BoxShape3D` clearance `0.836 × 1.30 × 0.836 m`, `< 80 ms`): Floor `0` (`y = 0.0`, Window Garden + Atrium + Cargo Bay + East Corridor + Research Lab + Dynamics Chamber `05`), Floor `1` (`y = 4.0`, Atrium Gallery + Upper Passage + Lab Mezzanine), and Floor `2` (`y = 2.0`, Cargo Bay Mezzanine & Catwalk). Uses supercover Bresenham visibility string-pulling, ray-checked `_nearest_walkable` (prevents snapping across walls/sealed doors), wall-plane door pocket blocking (forces center-throat paths clear of retracted `col_l`/`col_r` leaves), and an 8-node bidirectional Portal-Graph Dijkstra across all 3 staircases (`Atrium`, `Lab`, `Cargo`) supporting sealed-door alternate routes (e.g., Atrium → Upper Passage → Lab when `corridor_door` is sealed). Also exports `is_walkable_surface(world_hit_pos, allow_upper_deck)` so falling actors land on floors/mezzanines/stairs while sliding off `0.5–1.5 m` desks/counters/planters.
- **Universal autonomous-actor door & navigation contract (`game/station_doors.gd`, `game/physics_actor.gd`):** `PhysicsActor.create_body()` and `breach.gd:spawn()` register bodies in group `&"autonomous_actor"`. `station_doors.gd:_someone_near()` checks `pilot` plus all visible, non-incapacitated nodes in `&"autonomous_actor"` (covering all 8 current inhabitants/keepers, breach attackers, and all future creatures/enemies automatically). `open_door_rids()` keeps retracted leaves solid to whisker rays while `is_waiting_for_door()` pauses actors approaching passable doors until `open_amount >= 0.82`. `PhysicsActor` now defaults to outer-shell bounds (`STATION_BOUNDS_MIN = (-19.4, 0, -14.4)`, `STATION_BOUNDS_MAX = (65.6, 14.5, 42.6)` in `game/station_rooms.gd`), `allow_upper_deck = true`, `12.0 m/s` depenetration velocity ceiling, `0.28 m` stair step-up probe (`rise` cap `2.6 m/s`), vertical velocity feedforward (`desired_local_vy`) on hover PD tracking (canceling steady-state stair lag), dynamic right-hand tangent passing in `steer_around()`, and `follow_goal_world()` with occupied-waypoint lookahead skip.
- **Cross-room / cross-floor return & enemies:** `residents.gd` (`Pip`, `Anya`, `Skitter`, `Tarek`, `Nora`, `Kenji` — Tarek waypoint 1 widened to `(-3.2, 0, 8.6)`), `garden_keepers.gd` (`Dew`, `Moss` in `WindowGarden` local frame switching seamlessly between `follow_goal_world` return and precision lane watering), and `breach.gd` / `intruder_mind.gd` (expanded station bounds + `StationNav` routing capped at `1.55 m` hover through doorways on `search`/`investigate`/`flank`/`patrol`) all share the same contract; future additions (including `organic_hunter` `T13c`) inherit it automatically via `&"autonomous_actor"` + `game.station_nav`.
