<!-- GENERATED FROM events/ — DO NOT EDIT -->

# Session 2027-01-01 - Afternoon

*Created: 2027-01-01 15:05:13 GMT+5:30*
*Last Updated: 2027-01-01 15:55:10 GMT+5:30*

## Focus Task
T27c: Graduate station robots, creatures, and humans to native RigidBody3D

## Work Completed
- **2027-01-01 15:05:13 GMT+5:30** [T12d]: Switched project to Jolt Physics and established project-wide desktop-first unified-physics parity; added isolated East Wing Dynamics Chamber (05 / DYNAMICS CHAMBER) with a 16-body, 15-joint active-muscle MPFB2 humanoid (active_humanoid.gd), 35 kg RCS drone, and 18 kg hopper; refactored all dynamic bodies and station actors onto MaterialBody factory + material_rigid/material_actor scene groups with Layer-1/Mask-7 coupling, reduced-mass contact momentum exchange, startup HitProxy init across residents/keepers, and held_resident grab/throw AI yield; stabilized 90 Hz PD limb motion and transitions (47.12 -> 3.36 rad/s Zero-G peak); verified 11/11 headless suites (45 assertions in physics_chamber_test.gd), rebuilt/installed Asterion.apk (0.8.8-10, code 39, 76 MB) on Nord 4, and updated knowledge docs.
  - Created: `game/active_humanoid.gd`
  - Created: `game/physics_chamber.gd`
  - Created: `game/tests/physics_chamber_test.gd`
  - Modified: `game/project.godot`
  - Modified: `game/material_body.gd`
  - Modified: `game/lab.gd`
  - Modified: `game/hold.gd`
  - Modified: `game/atrium.gd`
  - Modified: `game/residents.gd`
  - Modified: `game/garden_keepers.gd`
  - Modified: `game/breach.gd`
  - Modified: `game/resident_physics.gd`
  - Modified: `game/station_rooms.gd`
  - Modified: `game/station_systems.gd`
  - Modified: `game/supplies.gd`
  - Modified: `game/world_prompt.gd`
  - Modified: `memory-bank/projectbrief.md`
  - Modified: `memory-bank/techContext.md`
  - Modified: `memory-bank/systemPatterns.md`
  - Modified: `memory-bank/implementation-details/physics.md`
  - Modified: `memory-bank/implementation-details/station.md`
  - Modified: `memory-bank/implementation-details/inhabitants.md`
- **2027-01-01 15:30:02 GMT+5:30** [T27]: Completed post-ccbdf3c unified-physics audit, created game-wide top-level task T27 with subtasks T27a-T27e, authored memory-bank/implementation-details/unified-physics-plan.md, and linked physics.md, inhabitants.md, and player-controller.md.
  - Created: `memory-bank/implementation-details/unified-physics-plan.md`
  - Modified: `memory-bank/implementation-details/physics.md`
  - Modified: `memory-bank/implementation-details/inhabitants.md`
  - Modified: `memory-bank/implementation-details/player-controller.md`
- **2027-01-01 15:42:06 GMT+5:30** [T27a]: Completed T27a on branch feat/t27-unified-physics: added canonical MaterialBody weapon/throw/pilot/layer constants, fixed vitality.damage() crate-impact call, added dynamic GROUP_RIGID monitoring and crew0-2 vitality tracking (whitelisted in station_state.gd), fixed residents.gd local-space impulse transform and Pip/Skitter HitProxy vertical offsets, replaced fake grounded hops in resident_physics.gd with true J/m horizontal recoil slide, unified mass/shot/Newton's-3rd-law throw recoil across atrium.gd/lab.gd/hold.gd, set pilot.collision_mask = 5 with held_resident and supply-drop collision exceptions, removed dead helpers from physics_chamber.gd, and verified 12/14 headless suites (54/54 in physics_chamber_test.gd; 2 pre-existing unrelated failures in atrium_test.gd and supplies_test.gd noted).
  - Modified: `game/material_body.gd`
  - Modified: `game/vitality.gd`
  - Modified: `game/residents.gd`
  - Modified: `game/resident_physics.gd`
  - Modified: `game/atrium.gd`
  - Modified: `game/lab.gd`
  - Modified: `game/hold.gd`
  - Modified: `game/supplies.gd`
  - Modified: `game/physics_chamber.gd`
  - Modified: `game/station_state.gd`
  - Modified: `game/tests/combat_design_test.gd`
  - Modified: `game/tests/physics_chamber_test.gd`
- **2027-01-01 15:55:10 GMT+5:30** [T27b]: Completed T27b Dynamics Chamber v2 on branch feat/t27-unified-physics: upgraded active_humanoid.gd with Jolt implicit Generic6DOFJoint3D angular motor servos (angular_damp 0.35 active / 0.90 Zero G, elbow Y/Z limits widened to +-28 deg), mesh-stripped CC0 mocap reference rig (Idle/Walk/Float), active clavicle sync, foot-contact-gated Coulomb GRF (with Newton's-3rd-law reaction on dynamic supports), and velocity-excess Capture-Point balance & catch-stepping; added native 18 kg 6-leg GRF active_skitter.gd wired into physics_chamber.gd; expanded physics_chamber_test.gd (67/67 pass) and verified 17/17 headless suites passing (including fixed atrium_test and supplies_test).
  - Modified: `game/active_humanoid.gd`
  - Created: `game/active_skitter.gd`
  - Modified: `game/physics_chamber.gd`
  - Modified: `game/tests/physics_chamber_test.gd`
  - Modified: `memory-bank/implementation-details/physics.md`

## Session Summary
- Jolt Physics, East Wing Dynamics Chamber + 16-body active-muscle MPFB2 humanoid, unified MaterialBody group physics, and knowledge-doc updates are complete and pass 11/11 headless suites; Nord 4 playtest showed humanoid motion, balance, and physical feel still need deeper work. All 16 game files and Memory Bank updates are uncommitted.
- Created top-level task T27 (Unified game-wide physics, subtasks T27a-T27e) and multi-session plan unified-physics-plan.md (ccbdf3c already committed). Ready to start T27a parity bugfixes.
- Completed T27a parity bugfixes on branch feat/t27-unified-physics (12/14 headless suites pass; 54/54 in physics_chamber_test.gd). Pre-existing atrium_test (holo_starmap_table) and supplies_test (crew_engineer KEY_Y prompt intercept) noted. Ready to start T27b Dynamics Chamber v2.
- Completed T27b Dynamics Chamber v2 on branch feat/t27-unified-physics (17/17 headless suites passing, 67/67 in physics_chamber_test.gd, including fixed atrium_test and supplies_test). Ready for Mac Metal / Nord 4 playtest of ActiveHumanoid v2 and 6-leg GRF ActiveSkitter before starting T27c station-wide graduation.

## Next Steps
- Visually inspect (Mac Metal + Nord 4) and refine game/active_humanoid.gd motion quality, stepping/foot-ground contact, balance, and transition rigidity.
- Once chamber specimens feel solid, decide whether to graduate station inhabitants (residents.gd, garden_keepers.gd, breach.gd) from HitProxy kinematic actors to native RigidBody3D bodies.
- Review and commit the uncommitted working tree once verified.
- Start T27a: fix vitality.damage impact call, residents.gd local-space impulse transform, unified mass/gun/throw-recoil tables, crew vitality/shot wiring, and solid collision layers.
- Start T27b: upgrade active_humanoid.gd (foot-contact GRF + Capture-Point catch-stepping, implicit Jolt drives, CC0 mocap pose-tracking, clavicles) and build 6-leg GRF skitter specimen in Dynamics Chamber.
- Follow with T27c-T27e: graduate station robots/creatures/humans onto native RigidBody3D with Tier-0/Tier-1 Physical LOD, retire resident_physics.gd/HitProxy, and add two-way pilot/exoskeleton parity.
- Start T27b: upgrade active_humanoid.gd (foot-contact GRF + Capture-Point catch-stepping, implicit Jolt joint drives, CC0 mocap pose-tracking, clavicle sync) and build 6-leg GRF skitter specimen in Dynamics Chamber.
- Inspect and fix the two pre-existing test regressions if desired (holo_starmap_table blocking atrium_test x=0 lane; crew_engineer intercepting KEY_Y over Medical Cabinet in supplies_test).
- Continue with T27c-T27e: graduate station robots/creatures/humans onto native RigidBody3D with Tier-0/Tier-1 Physical LOD, retire resident_physics.gd/HitProxy, and add two-way pilot/exoskeleton parity.
- Playtest Dynamics Chamber 05 on Mac Metal (./Explore Asterion.command) or rebuild/install Nord 4 APK to judge ActiveHumanoid v2 motion, balance, clavicles, and 6-leg GRF ActiveSkitter feel.
- Start T27c: graduate drill.gd drones, breach.gd attackers, Pip, skitters/keepers, organic_hunter (T13c), Anya, and crew variants to native RigidBody3D archetypes and retire resident_physics.gd, HitProxy, step_world_coupling, and held_resident.
- Continue with T27d (Tier-0/Tier-1 Physical LOD + Nord 4 perf_bench.gd) and T27e (two-way pilot and exoskeleton momentum/mass parity).

## References
- `memory-bank/projectbrief.md`
- `memory-bank/techContext.md`
- `memory-bank/systemPatterns.md`
- `memory-bank/implementation-details/physics.md`
- `memory-bank/implementation-details/station.md`
- `memory-bank/implementation-details/inhabitants.md`
- `memory-bank/implementation-details/unified-physics-plan.md`
- `memory-bank/implementation-details/player-controller.md`
