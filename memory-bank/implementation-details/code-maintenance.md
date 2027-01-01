# Code hygiene and maintenance (META-2)

META-1 records read-only audits. META-2 owns implementation and regression testing of maintenance findings across the existing game. Keep feature-specific physics and navigation decisions in T27b and T23a.

## Review practice

Trace scene resources, string-based calls, tests and tool entry points before removing code. Check saved games from earlier versions. Keep deliberate asset sources and separate local Blender backups from commits. Run affected Godot suites headlessly at 90 Hz and check the logs for script errors as well as exit codes.

## Where shared behaviour belongs

- `game/art_model.gd` extracts meshes relative to the imported root. Callers supply any orientation or centring transform and free the source scene afterwards. The same module prepares MPFB materials, applies subtree overrides and duplicates cyan emission materials for independent animation. Only the active humanoid requests extra culling margin.
- `game/shuttle_flight.gd` creates a fresh dictionary of control defaults for startup, reset and the atrium settings panel. `game/shuttle_dock.gd` uses one model attachment function for initial construction and ship changes.
- `game/weapon_catalog.gd` owns the starter loadout and utility ammunition. Supply lockers top grenades up to the catalogue starting amount. Checkpoint restoration starts with fresh defaults and overlays saved counts.
- `game/station_directory.gd` describes neighbours and destinations. `game/station_nav.gd` computes paths across decks and sealed doors. Residents adapt these paths for approach distance and hover clearance. Pip retains his authored patrol. See [inhabitants](inhabitants.md).

## Checkpoint compatibility

Keep the Godot project name stable because it determines the default user data directory. The window title can change independently. Version 1 retains the original cargo array. Optional `welds` maps body indices to a local transform and a body-local bead position. The order is cargo, dynamic hold props, station props, chamber crates and chamber drone. Preserve that order or migrate indices when changing these lists.

Validate before applying a save. Clear transient ordnance and release existing welds before reconstructing saved welds. A missing weld field means no welds. Resetting the chamber releases its own specimens only. Eligibility comes from `MaterialBody.can_weld`. See [physics](physics.md) for support forces.

## Regression checks

Run a suite from the repository root with `./Play\ Periapsis.command --headless --fixed-fps 90 --script res://tests/maintenance_test.gd -- --touch`. Use a separate save directory in tests that write checkpoints. The dock suite expects touch controls.

| Area | Suites | Behaviour to preserve |
| --- | --- | --- |
| Save and load | maintenance, controls, terminal, supplies | Old saves, malformed fields, weld eligibility, bead placement and release |
| Dynamics | physics_chamber | No support throughout a 12 cm fall, normal recovery and intentional zero-G launch |
| Navigation | routes, routing_design, neighborhood_gravity, pip_gallery | Alternate passage, sealed entrances, gallery ascent and hover height |
| Assets and equipment | humanoid_body, anya_body, fleet_hardpoints, weapon_armory, shuttle_dock_integration | Character rig, equipment selection, ship changes and dock transitions |

## Audio lifetime and ObjectDB warnings

Godot 4.8 processes audio on a separate clock. At fixed FPS, a scene test can stop its players and quit before the mixer releases the last WAV playback references. In a one-player probe a weak reference survived for 13–19 ms after stopping and queuing the player for deletion. The armory test previously reported 40 playback objects and seven WAV resources.

Tests that instantiate game scenes inherit `game/tests/game_test_tree.gd` directly or through `lab_test.gd`. End them with `await finish_test(exit_code)`. This frees the scenes and waits for three observed mixer updates, with a 500 ms timeout and warning. Counting simulation frames alone is unreliable. Production audio and game exit remain unchanged.

Run `audio_lifetime_test.gd` with `--verbose` to check repeated atrium loads. It uses weak references to the scene, soundscape, clips and active playbacks. Check for zero retained objects on each cycle and inspect the log after the pass message for ObjectDB warnings. The same test can run with Metal and CoreAudio by omitting `--headless`. A separate direct Mac quit with ambience playing also exited cleanly.
