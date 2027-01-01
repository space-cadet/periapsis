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

Asterion `0.8.3` adds a 6-wedge radial action wheel (`game/touch.gd`), three equipped weapon slots, and a contextual `Y`/`H` world prompt (`game/world_prompt.gd`) for supply lockers and dropped packs. SWAP cycles the three equipped slots. The Armory tab changes which unlocked weapon occupies each slot from the [12-weapon catalog](spacecraft-and-weaponry.md).

## Unified Settings & Graphics Controls (0.8.8-9)

`game/station_terminal.gd` (`layer = 24`, `api_settings.gd` `layer = 30`) is the **single unified Settings UI** for both on-foot station and Shuttle cockpit (`external_settings_handler = true`, opens as `Unified Settings · Shuttle Cockpit` and closes on `Resume`/`Esc`/`Tab`/`O`). Sidebar sections (preserving `Touch controls` at index `2`, `y=340..394`):
- **`Graphics`**: `Performance`/`Balanced`/`High` presets, `MSAA` (`Off`/`2×`/`4×`), `Render scale` (`75–100%`), `Shadows` (`Off`/`Standard`/`Orbital 4-Split`), `Reset graphics`, plus `HUD, MINIMAP & BENCHMARK` (`Hide/Show map`, **`Perf HUD: ON/OFF`**, **`Run benchmark`** via `game/perf_bench.gd` `layer = 28`, 9-stage `atrium`/`hold`/`orbit` × 3 presets sweep saving `user://bench-report.json` or triggered via `tools/run_android_bench.sh`). Stored via `atrium.gd` `graphics_prefs` (`user://test-station-display.cfg` in tests) and applied live to `Viewport` and `DockSun`.
- **`Sound`**: Per-channel sliders/mutes plus `Mute all` / `Reset audio`.
- **`Touch controls`**: On-foot layout/sensitivity/opacity editor.
- **`Shuttle flight`**: 3 sub-tabs (`Handling`, `Axes`, `HUD & Ship`) including `Turn Sensitivity` (`0.20–1.50×`), `Turn Damping` (`0–100%`), `Propulsion Mode`, `Flight Assist`, `HUD view` (`TACTICAL`/`CLASSIC`/`MINIMAL`), `Camera` (`COCKPIT`/`CHASE`), and `Reset flight defaults`.
- **`AI & voice`**: Opens `api_settings.gd` masked provider/key/voice configuration.

`touch.gd` releases held inputs on `_exit_tree()` and when `api_settings.open()` runs. Standalone `ShuttleDock` retains the 3-tab `ControlsPanel` fallback.

As of Asterion `0.8.8-9` (`versionCode=38`), `checkpoint.gd` stores a synchronized `settings` snapshot (`flight`, `touch`, `sound`, `display` including `graphics_prefs`, `hud_view`, `camera_view`) inside checkpoints alongside standalone `user://*.cfg` files. Isolated `--script` tests keep `persist_to_cfg = false`.
