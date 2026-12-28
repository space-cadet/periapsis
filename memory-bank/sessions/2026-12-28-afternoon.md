<!-- GENERATED FROM events/ — DO NOT EDIT -->

# Session 2026-12-28 - Afternoon

*Created: 2026-12-28 16:28:50 GMT+5:30*
*Last Updated: 2026-12-28 16:28:51 GMT+5:30*

## Focus Task
T26h: Finite perception boundaries and spatial neighborhood scoping

## Work Completed
- **2026-12-28 16:28:50 GMT+5:30** [T26h]: Created subtask to tighten station_directory.gd neighborhood_radius from INF to finite perception boundaries later.
  - Created: `game/station_directory.gd`
- **2026-12-28 16:28:50 GMT+5:30** [T26i]: Added Jev System-One routing, Gemma 4 simple-reply tier, DeepSeek Flash reasoning:none default, HTTP 400 fallback, bounded 1-retry, CURRENT LIVE STATE injection after memory, and unsupported_action refusal gate across Mac and Android.
  - Created: `game/jev_agent.gd`
  - Modified: `game/station_chat.gd`
  - Modified: `game/pip_agent.gd`
  - Modified: `game/agent_bridge.gd`
  - Modified: `agents/runtime.ts`
  - Modified: `agents/server.ts`
  - Modified: `game/api_settings.gd`
  - Created: `game/tests/jev_agent_test.gd`
  - Created: `agents/test_grounding.mjs`
- **2026-12-28 16:28:51 GMT+5:30** [T12f]: Implemented reusable ResidentPhysics state machine wired into Pip, Anya, juvenile skitter (with standalone skitter_drives.gd), Dew & Moss (with paused airborne water transfer and lane return), 5 Atrium layer-4 props, and bootless Atrium arrival with Space mag-boot release.
  - Created: `game/resident_physics.gd`
  - Modified: `game/residents.gd`
  - Modified: `game/pip_body.gd`
  - Modified: `game/skitter_body.gd`
  - Modified: `game/skitter_drives.gd`
  - Modified: `game/garden_keepers.gd`
  - Modified: `game/lab.gd`
  - Modified: `game/atrium.gd`
  - Created: `game/tests/gravity_physics_test.gd`
  - Modified: `game/tests/residents_test.gd`
- **2026-12-28 16:28:51 GMT+5:30** [T23c]: Replaced primitive box Anya with a 20-joint Blender rig (tools/anya.py -> art/anya/anya.glb) and game/anya_body.gd covering walk, talk, study, float, fall, and self-righting poses; bundled assets/anya.bytes in build-android.sh.
  - Created: `tools/anya.py`
  - Created: `art/anya/anya.blend`
  - Created: `art/anya/anya.glb`
  - Created: `game/anya_body.gd`
  - Created: `game/tests/anya_body_test.gd`
  - Modified: `build-android.sh`
- **2026-12-28 16:28:51 GMT+5:30** [T24d]: Added isolated per-actor persistent memory (user://resident-memory-v1.json, 12 durable + 8 recent) with Clear memories UI control and durable retention past 16 rows in agents/runtime.ts.
  - Created: `game/jev_agent.gd`
  - Modified: `game/api_settings.gd`
  - Modified: `game/station_chat.gd`
  - Modified: `agents/runtime.ts`
- **2026-12-28 16:28:51 GMT+5:30** [T26g]: Ran 9-model OpenRouter LLM benchmark plus TypeSafe Jev / ScaleDown CDM / jev-router sweep; updated metrics.mjs, fixed fieldwork.gd digit regex and residents_touch_test.gd Keychain guard, and documented results in model-benchmarks.md.
  - Created: `agents/bench.mjs`
  - Created: `agents/bench_decisions.mjs`
  - Modified: `agents/metrics.mjs`
  - Modified: `game/fieldwork.gd`
  - Modified: `game/tests/residents_touch_test.gd`
  - Created: `memory-bank/implementation-details/model-benchmarks.md`
- **2026-12-28 16:28:51 GMT+5:30** [T26c]: Added station_directory.gd single-source neighborhood registry (INF radius), 11-node Dijkstra multi-floor router, dynamic guiding for Pip and Anya, and neighborhood_gravity_test.gd.
  - Created: `game/station_directory.gd`
  - Created: `game/tests/neighborhood_gravity_test.gd`
- **2026-12-28 16:28:51 GMT+5:30** [T21d]: Built, verified (24/24 deterministic + 7/7 live grounding + live agents bridge), and deployed Asterion 0.7.11 (code 15) to OnePlus Nord 4 (PID 354, Vulkan 1.3.128 / Adreno 732, clean logcat).
  - Modified: `game/export_presets.cfg`
  - Modified: `build-android.sh`

## Session Summary
- Asterion 0.7.11 (code 15) is deployed and running cleanly on OnePlus Nord 4 with articulated Anya, natural gravity physics + self-righting across residents/creatures/props/player, and grounded Jev+DeepSeek+Gemma hybrid AI. OpenRouter key usage: $0.065643 ($1.934357 remaining of $2.00).

## Next Steps
- Gather Nord 4 playtest feedback on Anya articulation, Zero-G float/fall/self-righting feel, and grounded dialogue.
- Implement T26h: tighten station_directory.gd neighborhood_radius from INF to finite per-actor perception and sightline bounds.
- Measure sustained Android frame pacing and thermals with 3 articulated skitters, articulated Anya, Pip, and 5 loose Atrium props (T20a).

## References
- `memory-bank/implementation-details/model-benchmarks.md`
- `memory-bank/implementation-details/autonomous-agents.md`
- `memory-bank/implementation-details/inhabitants.md`
- `memory-bank/implementation-details/physics.md`
- `memory-bank/implementation-details/asset-pipeline.md`
- `memory-bank/implementation-details/interactions.md`
- `memory-bank/implementation-details/voice-conversations.md`
- `memory-bank/implementation-details/station.md`
- `memory-bank/techContext.md`
- `memory-bank/systemPatterns.md`
