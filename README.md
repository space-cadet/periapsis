# Periapsis · Godot cargo lab v0.4

Double-click [Play Periapsis.command](Play%20Periapsis.command) on the Mac or run `./Play\ Periapsis.command`. Requires the standard Godot 4.8 binary in ~/Applications/Godot.app or a GODOT environment variable pointing to the executable. Open game/project.godot to edit.

Try G three times for zero gravity. Press B to release the boots. Aim down at the nearest amber crate, press E, then click to throw. Compare the drift with a cyan crate. E also drops cargo. Space and Ctrl thrust vertically in free drift. Boots in zero gravity pull you towards the deck. WASD moves, Space jumps under gravity, mouse aims, V toggles view, F toggles light. Wheel or 1–3 selects rifle, pistol or scanner. Click to fire or measure. X swaps weapons. R refills the current weapon. T resets. Esc releases the pointer. Close the window to quit.

For the physics smoke test run `./Play\ Periapsis.command --headless --quit-after 200 -- --test` and check for LAB TEST PASS. The Mac lab is separate from the browser boarding mission. The existing APK belongs to the browser prototype.

## Browser prototype · Boarding 01

Open [the local build](Builds/assets/index.html) in Chrome after running `bash build.sh web`. No server or npm install required. Run `node prototype/test.js` to exercise both routes. Run `bash build.sh` for the offline debug APK at `Builds/Periapsis.apk`. Android build requirements are in [technical context](memory-bank/techContext.md).

Select Board Vessel. Move with WASD or the left pad. Look with the mouse or drag outside the pad. Use E near the hatch, pump, log and extraction point. F toggles the flashlight. Q measures sentinel range. Fire with click or space. R reloads. Escape pauses. Use the equivalent touch buttons in landscape.

At the pump sign turn right. Start the pump for the central route or pass behind it into the duct with your lamp off. Find the console below the planet, read the log and return to the far end of Dock 01. The sentinel detects light at nine metres and movement within four metres in darkness when it has line of sight.

[Design](memory-bank/projectbrief.md) · [Mystery](memory-bank/implementation-details/mystery.md) · [Tasks](memory-bank/tasks.md)

## v0.2 movement experiment

Reload the local page. Press B to release the magnetic boots, tap W and coast. Turn without thrust and notice that the direction of travel stays fixed. Fire to recoil or press B again to brake. Approaching the hatch with the boots engaged, stop around one metre away. Release the boots and press E. Watch dock pressure rise and the airflow push you back. Restart by refreshing to repeat with boots engaged.

## v0.3 • cameras and equipment

V switches first-person and trailing views. The camera moves in at obstacles and temporarily returns to eye level when space runs out. Use the wheel or belt arrows to cycle. Press 1 for rifle, 2 for secondary pistol and 3 for scanner. X swaps weapons. Tap any belt slot directly on touch. Fire with the scanner to measure range. Switching cancels reloading and preserves magazine and reserve counts.
