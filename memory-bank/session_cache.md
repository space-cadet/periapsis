<!-- GENERATED FROM events/ — DO NOT EDIT -->

# Session Cache

- **Events Applied**: 1004
- **Tasks Tracked**: 142
- **Edits Recorded**: 251
- **Unresolved Conflicts**: 0
- **Latest Session File**: [sessions/2026-12-30-night.md](sessions/2026-12-30-night.md)
- **Current Focus Task**: T19e
- **Latest Activity**: 2026-12-30 16:27:43 GMT+5:30 [T19e] — Ship Asterion 0.8.8-10 (versionCode 39): add 9-stage on-device graphics benchmark + Perf HUD (perf_bench.gd, tools/run_android_bench.sh), decimate skitter.glb (26,464 -> 10,824 tris, 446.6 -> 215.7 KB, 32 meshes intact, dorsal gaps fixed), decimate mpfb_anya.glb clothing-only (67,254 -> 42,601 tris, 3,821.1 -> 2,375.9 KB, 53 bones, 4 looping clips), swap Anya onto humanoid_body.gd (LOOP_LINEAR + rest-relative gaze), pass 20/20 headless tests + Visual QA, and A/B benchmark on Nord 4 (hold jumped 30.0 -> 45.2 fps; discovered 1,119-1,138 DC / 1.64M tris CPU bottleneck in hold vs 2ms GPU 99th percentile).

## Session Handoff

- **Recorded**: 2026-12-30 16:27:43 GMT+5:30
- **Summary**: Asterion 0.8.8-10 (versionCode 39, 43M) installed and benchmarked on OnePlus Nord 4 (Adreno 732). Hold improved 30.0 -> 45.2 fps (+50%); atrium Balanced 527->520 DC / 796k->775k tris; mpfb_anya live with 53 bones and 4 looping clips; skitter reduced 59% tris with 32 meshes intact.

### Next

- High-impact follow-up revealed by Nord 4 benchmark: optimize game/hold.glb (currently 1,119-1,138 DC and 1.30-1.64M tris/frame in Cargo Hold vs 2ms GPU 99th percentile — CPU/draw-call bound via unbatched meshes and shadow passes).
- Optional visual polish: close skitter front/rear equatorial shell pole cutouts (inherited from HEAD lo=-1.49/hi=1.49), soften mpfb_anya cuff/collar outward offset and pre-existing iris/face/waist shading, and consider pip_v2 swap or decimation.
- Playtest Asterion 0.8.8-10 on Nord 4, then advance to 0.8.9-0 (EVA & orbital motion), T21g Phase 2 slices, or T25k/T25l Pip voice integration.

### References

- `memory-bank/implementation-details/asset-pipeline.md`
- `memory-bank/implementation-details/inhabitants.md`
- `memory-bank/implementation-details/mobile-controls.md`
- `memory-bank/systemPatterns.md`
- `memory-bank/techContext.md`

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
- **T13c** (pending): Prototype a distinct organic hunter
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
