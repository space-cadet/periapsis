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

## Station profiling on Mac

Run from the repository root with the normal renderer. The script uses a separate checkpoint directory. Keep the window focused as the game suspends rendering in the background.

```sh
./Play\ Periapsis.command --resolution 960x540 --fixed-fps 90 --script "$PWD/tools/profile_station.gd" -- --test-controls > /tmp/peri-profile.log 2>&1
grep -E 'PROFILE|ENTRY_MS|ERROR|ObjectDB' /tmp/peri-profile.log
```

Each of six cycles saves, resets the chamber, visits and leaves the dock, starts and cancels an attack, and restores the checkpoint. Entry time measures synchronous construction on the calling thread. It excludes the first rendered frame. The physics samples are snapshots, not a frame-time distribution.

On 2027-01-02, Apple M2 Metal, Godot 4.8, the first run imported the default turret six times per entry. The atrium now selects ship and turret before mounting the dock. The dock builds the chosen ship once and duplicates the turret hierarchy while sharing geometry. Both mounts retain independent transforms.

| Measurement | Initial run | After changes | Repeat |
| --- | ---: | ---: | ---: |
| First entry (ms) | 1469 | 923 | 753 |
| Median of remaining five (ms) | 1120 | 687 | 623 |
| Godot video memory in dock (MiB) | 1164 | 1036 | 1036 |
| Rigid bodies after each return | 50 | 50 | 50 |
| Orphan nodes at each sample | 0 | 0 | 0 |

Regression runs overlapped profiling, so timing varies with load. Static memory rose from about 196 MiB to 298 MiB on the first round trip and then levelled off. Process RSS peaks sampled once per second were 601 and 677 MiB in the first two runs. The video memory improvement does not establish a reduction in total process memory. Dock construction still blocks for over half a second.

## Regression and asset notes

Run the chamber test separately for its 80 ms navigation bake check. The bake uses one pair of coordinate transforms for the whole grid. Keep the threshold intact. Run the live public catalogue at normal speed on desktop. Use `--fixture-catalog` after the argument separator to test parsing and display without network access. Agent, encounter and fieldwork tests require a running bridge. The latter also needs `ASTERION_LIFE=1`.

The existing Asterion APK contained the 81 model entries listed by `build-android.sh`. Each matched its local GLB by ZIP CRC. Together they occupied 54.7 MiB compressed. No test directory, Blender source, Python source or duplicate payload over 10 KB was found in the asset inventory. The three breach attacker IDs are assembled at runtime. Outside the package, `mpfb_anim` and `scanner` are desktop fallbacks, while `mpfb_test` and `pip_v2` are authoring experiments. Preserve these sources. `Asterion-f88f52c.apk` (`org.periapsis.asterion` 0.8.8-10, version code 39, ~90 MB, v2/v3 signed) was replacement-installed on the OnePlus Nord 4 (CPH2661) on 2027-01-02 at 09:55:17 IST with matching SHA-256; post-install gameplay and device performance verification are still pending. This maintenance pass (`d654e48`–`f88f52c`) was performed by Astra 6.3, with follow-up review guards (`atrium.gd`, `hold.gd`, `active_humanoid.gd`) and this doc update made by Gemini Helium.
