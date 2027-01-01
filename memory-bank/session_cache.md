<!-- GENERATED FROM events/ — DO NOT EDIT -->

# Session Cache

- **Events Applied**: 1054
- **Tasks Tracked**: 148
- **Edits Recorded**: 258
- **Unresolved Conflicts**: 0
- **Latest Session File**: [sessions/2027-01-01-afternoon.md](sessions/2027-01-01-afternoon.md)
- **Current Focus Task**: T27b
- **Latest Activity**: 2027-01-01 15:42:06 GMT+5:30 [T27a] — Completed T27a on branch feat/t27-unified-physics: added canonical MaterialBody weapon/throw/pilot/layer constants, fixed vitality.damage() crate-impact call, added dynamic GROUP_RIGID monitoring and crew0-2 vitality tracking (whitelisted in station_state.gd), fixed residents.gd local-space impulse transform and Pip/Skitter HitProxy vertical offsets, replaced fake grounded hops in resident_physics.gd with true J/m horizontal recoil slide, unified mass/shot/Newton's-3rd-law throw recoil across atrium.gd/lab.gd/hold.gd, set pilot.collision_mask = 5 with held_resident and supply-drop collision exceptions, removed dead helpers from physics_chamber.gd, and verified 12/14 headless suites (54/54 in physics_chamber_test.gd; 2 pre-existing unrelated failures in atrium_test.gd and supplies_test.gd noted).

## Session Handoff

- **Recorded**: 2027-01-01 15:42:06 GMT+5:30
- **Summary**: Completed T27a parity bugfixes on branch feat/t27-unified-physics (12/14 headless suites pass; 54/54 in physics_chamber_test.gd). Pre-existing atrium_test (holo_starmap_table) and supplies_test (crew_engineer KEY_Y prompt intercept) noted. Ready to start T27b Dynamics Chamber v2.

### Next

- Start T27b: upgrade active_humanoid.gd (foot-contact GRF + Capture-Point catch-stepping, implicit Jolt joint drives, CC0 mocap pose-tracking, clavicle sync) and build 6-leg GRF skitter specimen in Dynamics Chamber.
- Inspect and fix the two pre-existing test regressions if desired (holo_starmap_table blocking atrium_test x=0 lane; crew_engineer intercepting KEY_Y over Medical Cabinet in supplies_test).
- Continue with T27c-T27e: graduate station robots/creatures/humans onto native RigidBody3D with Tier-0/Tier-1 Physical LOD, retire resident_physics.gd/HitProxy, and add two-way pilot/exoskeleton parity.

### References

- `memory-bank/implementation-details/unified-physics-plan.md`
- `memory-bank/implementation-details/physics.md`

## Active Tasks

- **META-1** (in_progress): Periodic game design and logic audits
- **T10** (in_progress): First-person player controller
- **T10a** (in_progress): Wire keyboard, mouse and touch movement to collision
- **T10b** (in_progress): Calibrate gyro, sensitivity and touchscreen layout on device
- **T10c** (in_progress): Add sprint, crouch, lean and first-person arms
- **T10d** (in_progress): Weapon clearance and full-body camera
- **T10e** (in_progress): Procedural character animation and inverse kinematics
- **T10f** (in_progress): Climbing, mantling, vaulting and traversal mechanics
- **T11** (in_progress): Weapons and combat
- **T11b** (pending): Compare aimed pistol, rifle and shotgun handling
- **T11c** (pending): Test penetration, hit zones and equipment damage
- **T12** (in_progress): Environmental physics simulation
- **T12b** (in_progress): Model pressure, oxygen, temperature, fire and smoke
- **T12c** (in_progress): Test gravity transitions, boots and recoil
- **T12d** (in_progress): Rigid-body interaction and rotational dynamics
- **T12e** (in_progress): Six-degree-of-freedom flight and magnetic adhesion
- **T12f** (in_progress): Embodied character and creature gravity physics, impact recovery and self-righting
- **T13** (in_progress): Enemy intelligence and behaviour
- **T13b** (pending): Compare sound investigation, search and cover
- **T13c** (in_progress): Prototype a distinct organic hunter
- **T14** (pending): Scientific anomalies and spacetime geometry
- **T14a** (pending): Build a corridor with switchable endpoints
- **T14b** (pending): Compare two room histories using a marked object
- **T14c** (pending): Measure local gravity and material anomalies with instruments
- **T15** (in_progress): Space environment and celestial rendering
- **T15b** (pending): Add orbital motion, stars and an unidentified transit
- **T15c** (pending): Test rotating viewpoints and exterior scale
- **T16** (in_progress): Audio and acoustics
- **T16b** (pending): Localize machinery, footsteps and contacts through hatches
- **T16c** (pending): Compare suit conduction and exterior silence
- **T17** (in_progress): Interactive terminals, HUD and equipment
- **T17b** (in_progress): Add suit oxygen, inventory and wrist instruments
- **T17c** (pending): Interact with cameras, power and inspection drone
- **T17d** (in_progress): Cycling belt and secondary pistol
- **T18** (in_progress): Narrative and environmental storytelling
- **T18b** (pending): Place personal evidence and lab records along both routes
- **T18c** (pending): Prototype containment, rescue and contact outcomes
- **T19** (in_progress): Asset creation and management
- **T19b** (in_progress): Generate modular Blender kit and collision proxies
- **T19c** (pending): Track import budgets, textures and animation sources
- **T19d** (in_progress): Character modelling, spacesuit and equipment assets
- **T19e** (in_progress): Blender, LLM and MPFB2 3D model generation pipeline
- **T2** (in_progress): Android development environment
- **T20** (pending): Android performance and optimization
- **T20a** (in_progress): Record cold launch, touch latency and frame times
- **T20b** (pending): Compare quality presets over thirty minutes
- **T20c** (pending): Tune resolution, memory and thermal response
- **T21** (in_progress): Integration, testing and playable builds
- **T21c** (pending): Verify offline device launch, controls and both routes
- **T21d** (in_progress): Native Godot cargo lab
- **T21f** (pending): Add startup splash screen
- **T21g** (in_progress): Asterion 0.8.5 architectural refactor and 66-bug stabilization pass
- **T22** (in_progress): Space station and atrium
- **T22a** (in_progress): Build a spacious walkable atrium
- **T22b** (in_progress): Add observation windows, a planet and exterior activity
- **T22c** (in_progress): Connect balconies, stairs, lifts and corridors
- **T22d** (in_progress): Develop furniture, vegetation, signage and civilian interiors
- **T22e** (in_progress): Establish distinct station facilities and functional areas
- **T22f** (in_progress): Connect the station to spacecraft and mission departures
- **T23** (in_progress): Inhabitants and autonomous behaviour
- **T23a** (in_progress): Implement navigation, pathfinding and obstacle avoidance
- **T23b** (in_progress): Build an autonomous service robot
- **T23c** (in_progress): Model and animate human characters
- **T23d** (in_progress): Prototype alien locomotion and behaviour
- **T23e** (in_progress): Simulate daily routines, social groups and environmental responses
- **T23f** (pending): Model perception, personality and emotion
- **T23g** (pending): Measure and optimise distant actors and crowds
- **T24** (in_progress): Character interaction and relationships
- **T24a** (in_progress): Offer context-sensitive actions
- **T24b** (in_progress): Write branching dialogue and offline responses
- **T24c** (in_progress): Animate gestures, gaze, expressions and body language
- **T24d** (in_progress): Persist character identity, knowledge and memory
- **T24e** (pending): Track trust, familiarity and relationships
- **T24f** (in_progress): Support requests, assistance, trade and missions
- **T24g** (in_progress): Explore creature interaction, feeding and companionship
- **T25** (in_progress): AI-powered voice conversations
- **T25b** (in_progress): Develop a Godot Android speech plugin
- **T25c** (in_progress): Test English recognition and synthesis
- **T25d** (in_progress): Handle turn-taking, cancellation and interruption
- **T25e** (in_progress): Integrate interchangeable language model providers
- **T25f** (in_progress): Ground conversations in character knowledge and game state
- **T25g** (in_progress): Validate spoken requests against game actions
- **T25h** (pending): Add spatial voice playback and lip synchronisation
- **T25i** (in_progress): Benchmark Mac-hosted and on-device inference
- **T25j** (in_progress): Implement offline fallback, privacy controls and conversation persistence
- **T25k** (pending): Give Pip the original A voice
- **T25l** (pending): Connect character reactions to damage and motion
- **T25m** (pending): Prototype offline Kokoro speech on Android
- **T26** (in_progress): Autonomous embodied agents
- **T26a** (in_progress): Agent framework research and architectural design
- **T26b** (in_progress): Reusable agent engine and game integration
- **T26c** (in_progress): Environmental awareness and physical interaction
- **T26d** (in_progress): Character identity, personality and memory
- **T26e** (in_progress): Autonomous reasoning, planning and learning
- **T26f** (in_progress): Inter-agent communication and social behaviour
- **T26g** (in_progress): Automated testing and performance evaluation
- **T26h** (pending): Finite perception boundaries and spatial neighborhood scoping
- **T26i** (in_progress): System-One decision routing and live world-model grounding
- **T27** (in_progress): Unified game-wide physics
- **T27b** (pending): Dynamics Chamber v2 active-muscle humanoid and 6-leg GRF creature
- **T27c** (pending): Graduate station robots, creatures, and humans to native RigidBody3D
- **T27d** (pending): Tier-0/Tier-1 RigidBody3D Physical LOD and Nord 4 CPU profiling
- **T27e** (pending): Two-way pilot and exoskeleton momentum and mass parity
- **T3** (in_progress): First playable boarding
- **T3a** (in_progress): Block out the boarding route
- **T3b** (in_progress): Movement and aiming
- **T3c** (in_progress): Rifle and flashlight
- **T3d** (pending): Art and performance pass
- **T4** (in_progress): First encounter
- **T4a** (in_progress): Hunter perception
- **T4b** (in_progress): Pump diversion and combat
- **T4c** (in_progress): Checkpoint recovery
- **T5** (pending): Ship physics experiments
- **T5a** (pending): Pressure and sound
- **T5b** (in_progress): Zero gravity
- **T6** (pending): Complete the mission
- **T6a** (pending): Scientific mystery
- **T6b** (pending): Mission acceptance
- **T7** (in_progress): Game design and scientific foundations
- **T7b** (pending): Track contradictions and physical assumptions after each playtest
- **T7c** (pending): Review the first encounter for tension and agency
- **T8** (in_progress): Procedural spacecraft architecture
- **T8b** (pending): Connect cargo, security, maintenance and habitation
- **T8c** (pending): Extend to lab, containment, drive, bridge and observation deck
- **T9** (in_progress): Rendering, materials and lighting
- **T9b** (pending): Create worn PBR materials and baked indirect lighting
- **T9c** (pending): Profile shadows, smoke and reflections
