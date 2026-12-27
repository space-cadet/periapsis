<!-- GENERATED FROM events/ — DO NOT EDIT -->

# Session 2026-12-27 - Afternoon

*Created: 2026-12-27 12:01:59 GMT+5:30*
*Last Updated: 2026-12-27 13:01:31 GMT+5:30*

## Focus Task
T10b: Calibrate gyro, sensitivity and touchscreen layout on device

## Work Completed
- **2026-12-27 12:01:59 GMT+5:30** [T10c]: Asterion now supports crouch and slide beneath the unchanged 1.72 m bridge, sprint, climb, hang, sideways movement, pull-up, drop and rail vault. Added hand-over-hand travel in free drift. Space throws held cargo. Godot traversal, hold, original lab and Metal smoke checks passed. Reviewed crouch and hanging frames.
  - Modified: `game/lab.gd`
  - Modified: `game/hold.gd`
  - Modified: `game/tests/hold_test.gd`
  - Modified: `game/tests/lab_test.gd`
  - Created: `game/tests/traversal_test.gd`
  - Modified: `README.md`
- **2026-12-27 12:13:10 GMT+5:30** [T10c]: Replaced the box pilot with a jointed pressure suit, two-segment limb solver, boot probes, automatic lean, landing compression and first-person gloves. Normalized acceleration and buffered single jumps. Pilot, traversal, hold and original lab tests pass. Reviewed Mac renders of standing, running, crouching and hanging.
  - Created: `game/suit.gd`
  - Created: `game/tests/pilot_test.gd`
  - Modified: `game/lab.gd`
  - Modified: `game/hold.gd`
  - Modified: `README.md`
- **2026-12-27 12:35:48 GMT+5:30** [T2b]: Configured native arm64 Godot export and verified the signed Asterion APK, runtime, application ID and four packaged models.
  - Created: `build-android.sh`
  - Created: `game/export_presets.cfg`
  - Created: `game/asterion.svg`
  - Modified: `game/project.godot`
  - Modified: `memory-bank/techContext.md`
- **2026-12-27 12:36:59 GMT+5:30** [T10d]: O and touch ORBIT start at the front of the pilot. Mouse or drag rotates around the pilot independently from aim. Verified front view under Metal.
  - Modified: `game/lab.gd`
  - Modified: `game/hold.gd`
- **2026-12-27 12:37:00 GMT+5:30** [T10a]: F fires or uses equipment. L switches the lamp. Added multitouch controls with simultaneous look, movement and fire. Keyboard and two-finger simulation passed.
  - Modified: `game/lab.gd`
  - Created: `game/touch.gd`
  - Created: `game/tests/controls_test.gd`
- **2026-12-27 12:37:00 GMT+5:30** [T4c]: Added one persistent checkpoint per native scene. Tested held cargo, pilot, equipment, ammo and gravity across a fresh scene. Boarding hatch and hunter remain outside the native lab.
  - Created: `game/checkpoint.gd`
  - Modified: `game/hold.gd`
  - Modified: `README.md`
  - Modified: `memory-bank/systemPatterns.md`
- **2026-12-27 12:38:15 GMT+5:30** [T2c]: Installed and launched org.periapsis.asterion 0.5.0 (1) on the OnePlus Nord 4 CPH2661. Android cold launch 1019 ms. Verified live cargo scene, touch overlay, movement and changed ammunition. Short sample of 125 presentation intervals averaged 45.1 fps, median 22.17 ms. The current 16:9 layout leaves black side margins.
- **2026-12-27 12:54:06 GMT+5:30** [T10b]: Installed Asterion 0.5.1 (2) on CPH2661. Right-side sprint with optional toggle, wide canvas, redesigned controls, paused menu, look speed and opacity settings and persistent drag layout. Simulated touch worked at 16:9 and Nord aspect ratio. Confirmed Android version and main loop.
  - Modified: `game/touch.gd`
  - Created: `game/tests/layout_test.gd`
  - Modified: `game/project.godot`
  - Modified: `game/export_presets.cfg`
  - Modified: `README.md`
  - Modified: `memory-bank/systemPatterns.md`
- **2026-12-27 13:01:30 GMT+5:30** [T10e]: Joint solver, boot probes, automatic lean, compression and near-field sleeves implemented. Check foot slip and hand placement in play.
  - Created: `game/suit.gd`
  - Created: `game/tests/pilot_test.gd`
  - Created: `memory-bank/implementation-details/player-controller.md`
- **2026-12-27 13:01:30 GMT+5:30** [T10f]: Implemented climb, hang, sideways movement, drop, mantle, vault and low passage. Traversal tests passed. Assess new geometry and control transitions.
  - Created: `game/hold.gd`
  - Created: `game/tests/traversal_test.gd`
  - Modified: `memory-bank/implementation-details/ship.md`
- **2026-12-27 13:01:30 GMT+5:30** [T12d]: Implemented rigid cargo, offset hit impulses, central throws and assisted rotation. Both locker masses tested. Quantitative angular response and restraints remain open.
  - Modified: `game/lab.gd`
  - Created: `game/tests/lab_test.gd`
  - Created: `memory-bank/implementation-details/physics.md`
- **2026-12-27 13:01:30 GMT+5:30** [T12e]: Local thrust, pitch, yaw, roll, grip traversal and push-off implemented. True wall adhesion and pilot angular inertia remain open. T5b retains gameplay comparison.
  - Created: `game/hold.gd`
  - Created: `game/tests/hold_test.gd`
- **2026-12-27 13:01:30 GMT+5:30** [T17e]: Added sensitivity, opacity, sprint mode, drag placement, overlap checks, cancel and reset. Layout tests passed at two aspect ratios.
  - Created: `game/touch.gd`
  - Created: `game/tests/layout_test.gd`
  - Created: `memory-bank/implementation-details/mobile-controls.md`
- **2026-12-27 13:01:30 GMT+5:30** [T19d]: Built articulated suit geometry, helmet, pack, pressure bottles, boots and gloves. Reviewed Mac renders. Refine equipment and profile on device.
  - Created: `game/suit.gd`
  - Modified: `game/lab.gd`
  - Created: `memory-bank/implementation-details/asset-pipeline.md`
- **2026-12-27 13:01:30 GMT+5:30** [T2]: T2a through T2c complete. Native Asterion built, installed and launched on CPH2661. Confirm a cold launch with networking disabled before closing the offline milestone.
  - Modified: `memory-bank/techContext.md`
- **2026-12-27 13:01:31 GMT+5:30** [T20a]: CPH2661 baseline from T2c. Version 0.5.0 cold launch 1019 ms, 125 intervals at 45.1 fps average and 22.17 ms median. Version 0.5.1 cold launch 1353 ms. Measure current frame pacing and touch latency. Sustained comparison belongs to T20b.
  - Modified: `memory-bank/techContext.md`
- **2026-12-27 13:01:31 GMT+5:30** [T21d]: The original lab remains a Mac reference. Asterion now provides a playable compartment with a bridge, alternate traversal, varied cargo and an articulated pilot. Android 0.5.1 launched on CPH2661. The browser mission remains separate.
  - Created: `Explore Asterion.command`
  - Created: `game/hold.tscn`
  - Modified: `memory-bank/projectbrief.md`
  - Modified: `memory-bank/systemPatterns.md`
- **2026-12-27 13:01:31 GMT+5:30** [T10b]: Player praised the redesigned 0.5.1 controls. Earlier play confirmed climbing, throwing and releasing felt good. Confirm right-thumb sprint comfort and custom layout use on the phone. Gyro aiming and haptics remain proposals.
  - Created: `game/touch.gd`
  - Created: `game/tests/layout_test.gd`
  - Modified: `README.md`

## Session Summary
- Mac traversal ready for playtesting. Climbable geometry is selected manually. Third-person poses are basic. Lean and first-person arms remain open.
- New procedural pilot ready to play in both views. The collision capsule remains upright. Lean follows acceleration. Manual peeking is still open.
- Native Android installed. F fires, O orbits, K saves and P restores on desktop. Phone uses FIRE, ORBIT and MORE. Headless checks passed including fresh scene restore. Device touch comfort and sustained performance remain open.
- 0.5.1 installed. Physical thumb comfort and gyro calibration still open.
- Asterion 0.5.1 installed on Nord 4 with positive feedback. Android is the main playtest platform. Six new subsystem tasks are in progress.

## Next Steps
- Assess movement feel. Consider contrast beneath the bridge, weapon brightness and hand placement.
- Assess foot placement, first-person handling and suit motion in free drift during play.
- Use playtest feedback to tune the phone layout, touch sensitivity and performance. Check restore on device without overwriting a player save.
- Assess right-side sprint and custom layout comfort on the Nord 4.
- Assess right-side sprint and custom layout comfort on the Nord 4. Discuss gyro aiming before tuning it.
- Verify offline cold launch for T2 and measure current frame pacing and touch latency for T20a.

## References
- `README.md`
- `memory-bank/techContext.md`
- `memory-bank/systemPatterns.md`
- `memory-bank/projectbrief.md`
- `memory-bank/implementation-details/ship.md`
- `memory-bank/implementation-details/player-controller.md`
- `memory-bank/implementation-details/physics.md`
- `memory-bank/implementation-details/mobile-controls.md`
- `memory-bank/implementation-details/asset-pipeline.md`
