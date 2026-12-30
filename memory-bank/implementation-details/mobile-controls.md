# Android controls and layout

## Input ownership

`game/touch.gd` draws a landscape overlay and tracks each touch by finger ID until release. A finger starts on a button, on the movement pad or in open space for look. Sliding across another button does not transfer ownership. Movement uses four direction keys with a 0.27 threshold on each normalized axis. The pad indicates displacement but speed is selected by posture and sprint.

Buttons emit the same key events as the Mac controls. Look drags call the controller directly with relative movement scaled by 1.7 and the sensitivity setting. Touch-to-mouse emulation is disabled to avoid duplicate shots. Focus loss and opening the menu release held inputs.

## Two-thumb layout

Keep the left thumb on movement. Sprint sits on the right so it can be used simultaneously. Hold is the default. Toggle mode frees the aiming thumb and releases on pause, focus loss, grabbing cargo or entering drift. Carrying changes Sprint to Turn and Fire to Throw. The flight controls expose roll and relabel Jump and Duck as Up and Down.

Orbit moves around the pilot without steering. Fire returns to aim. MORE pauses play and opens the unified station terminal. Actions contains equipment, room shortcuts, resident toggles, attack controls and debug recording; manual save and restore are there as well. Settings contains display, sound, touch controls on Android and AI & voice. The overlay continues processing input during pause.

## Preferences and editing

The canvas expands from a 1280 × 720 reference. Default right-side controls follow the right edge. Drawing and hit testing use the same centers. Edited positions are viewport fractions clamped to the visible area. The editor displays drift buttons too, reserves the upper-left status area and rejects overlap with an 8-unit gap between circles.

| Action | Effect |
|---|---|
| Look speed | 0.5× to 2× |
| Opacity | 35% to 100% |
| Cancel | Restore the positions captured on entering edit mode |
| Reset in editor | Preview the default layout |
| Done | Persist positions and resume |
| Reset controls | Reset layout, speed, opacity and sprint mode |

Preferences live in `user://touch-v1.cfg`. They are independent of the scene checkpoints described in [system patterns](../systemPatterns.md). Changing controls must leave the saved game intact.

Use `game/tests/layout_test.gd` with `-- --touch --test-controls` for an isolated preference file. Check movement while sprinting, release on pause, rejected drops and reload. The controls test also covers simultaneous firing and movement. Physical thumb reach still needs player feedback. Gyro aim, haptics, adjustable radii and saved layout profiles are proposals.

## Scene actions

In the [cargo drill](drone-challenge.md), FIRE starts scoring with the first shot. SWAP changes weapons and RELOAD refills the current magazine. MORE opens the terminal; Actions offers RESTART. The redesigned controls received positive feedback. Gyro tuning is deferred.

The terminal's Actions page toggles residents, starts or ends an atrium attack, switches equipment and travels between the atrium and cargo bay. In the bay it also offers drill restart. Nearby residents offer Talk or Feed. Speak starts voice mode, Done ends an utterance, Interrupt returns to listening and Leave cancels the conversation. Release held touch inputs when entering an interaction.

MORE → Settings → AI & voice opens masked key entry, provider selection, searchable model rates and voice previews. Sound settings provide separate sliders and mute toggles for station ambience, footsteps, objects, creatures, falls, breathing, combat and music. On Mac use F2 or Esc then Settings. The provider panel returns to the terminal; touch preferences, audio levels and credentials remain separate from checkpoint saves.

Asterion `0.8.3` adds a 6-wedge radial action wheel (`game/touch.gd`), 3-slot weapon cycling (`rifle`, `pistol`, `mag_tool`), and a contextual `Y`/`H` world prompt (`game/world_prompt.gd`) for supply lockers and dropped packs.

## Flight controls & checkpoint sync (0.8.8)

Inside the Shuttle cockpit (`game/shuttle_flight.gd`), `SETTINGS` (node `CONTROLS`, `KEY_O`) opens the 3-tab `ControlsPanel` (**Handling**: `Turn Sensitivity` `0.20–1.50×`, `Turn Damping` `0–100%` with `8%` deadzone/`1.65` expo curve, `Thrust Power` `0.50–1.50×`, `PropulsionModeButton` [`CRUISE COUPLED` / `FULL COUPLED` / `NEWTONIAN`], and `FlightAssistButton`; **Axes**: 6 axis inversions; **HUD & Ship**: `SWAP PADS`, `ARRANGE & REASSIGN HUD`, `RESET HUD LAYOUT`, `VOICE COACH`, and `RECOVER TO BAY 01`). Preferences persist in `user://flight-controls-v1.cfg` (`user://test-flight-controls.cfg` under `--script`/`--test-controls`) and sync live with the main terminal's **`Settings → Shuttle flight`** section.

The main station terminal (`game/station_terminal.gd`) uses framed cards across `Start`, `Profile` (with health bar and loadout grid), `Map`, `Residents`, `Journal`, `Actions` (5-item Equipment row including `Mag-boots`, Station/Simulation, Manual checkpoint), and `Settings` (`Display`, `Sound` with `Mute all` / `Reset audio`, `Touch controls`, `Shuttle flight`, and `AI & voice`). `touch.gd` also releases held inputs on `_exit_tree()` and when `api_settings.open()` runs.

As of Asterion `0.8.8` build `35`, `checkpoint.gd` also stores a synchronized `settings` snapshot (`flight`, `touch`, `sound`, `display`) inside checkpoints alongside the standalone `user://*.cfg` files so `Continue` and `Load manual save` restore control settings with the game state. Isolated `--script` tests keep `persist_to_cfg = false` so live player `.cfg` files remain untouched.
