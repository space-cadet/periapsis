# Android controls and layout

## Input ownership

`game/touch.gd` draws a landscape overlay and tracks each touch by finger ID until release. A finger starts on a button, on the movement pad or in open space for look. Sliding across another button does not transfer ownership. Movement uses four direction keys with a 0.27 threshold on each normalized axis. The pad indicates displacement but speed is selected by posture and sprint.

Buttons emit the same key events as the Mac controls. Look drags call the controller directly with relative movement scaled by 1.7 and the sensitivity setting. Touch-to-mouse emulation is disabled to avoid duplicate shots. Focus loss and opening the menu release held inputs.

## Two-thumb layout

Keep the left thumb on movement. Sprint sits on the right so it can be used simultaneously. Hold is the default. Toggle mode frees the aiming thumb and releases on pause, focus loss, grabbing cargo or entering drift. Carrying changes Sprint to Turn and Fire to Throw. The flight controls expose roll and relabel Jump and Duck as Up and Down.

Orbit moves around the pilot without steering. Fire returns to aim. More pauses play and offers save, restore, light, gear and settings. The overlay continues processing input during pause.

## Preferences and editing

The canvas expands from a 1280 × 720 reference. Default right-side controls follow the right edge. Drawing and hit testing use the same centers. Edited positions are viewport fractions clamped to the visible area. The editor displays drift buttons too, reserves the upper-left status area and rejects overlap with an 8-unit gap between circles.

| Action | Effect |
|---|---|
| Look speed | 0.5× to 2× |
| Opacity | 35% to 100% |
| Cancel | Restore the positions captured on entering edit mode |
| Reset in editor | Preview the default layout |
| Done | Persist positions and resume |
| Reset all defaults | Reset layout, speed, opacity and sprint mode |

Preferences live in `user://touch-v1.cfg`. They are independent of the scene checkpoints described in [system patterns](../systemPatterns.md). Changing controls must leave the saved game intact.

Use `game/tests/layout_test.gd` with `-- --touch --test-controls` for an isolated preference file. Check movement while sprinting, release on pause, rejected drops and reload. The controls test also covers simultaneous firing and movement. Physical thumb reach still needs player feedback. Gyro aim, haptics, adjustable radii and saved layout profiles are proposals.

## Scene actions

In the [cargo drill](drone-challenge.md), FIRE starts scoring with the first shot. SWAP changes weapons and RELOAD refills the current magazine. MORE pauses the round and offers RESTART DRILL. The redesigned controls received positive feedback. Gyro tuning is deferred.

The plaza menu toggles residents or jumps to the cargo bay. In the bay it offers the atrium shortcut and drill restart. Nearby residents offer Talk or Feed. Speak starts voice mode, Done ends an utterance, Interrupt returns to listening and Leave cancels the conversation. Release held touch inputs when entering an interaction.

MORE → SETTINGS → AI & VOICE opens masked key entry, provider selection, searchable model rates and voice previews. On Mac use F2 or Esc then Settings. The settings panel preserves the previous pause and mouse state. Controls reset independently of credentials.
