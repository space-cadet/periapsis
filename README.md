# Periapsis · Asterion station

Double-click [Explore Asterion.command](Explore%20Asterion.command) on the Mac. Walk through arrivals to the planet window or take the stairs on the right. Turn around at the dock to walk into the cargo bay. The doorway marked **ATRIUM** behind the drill starting position leads back to the plaza. Walking preserves cargo and drill progress. **M** or the destination in **MORE** is a shortcut. The original physics lab remains available below.

### Meet the residents

All three residents appear on arrival. Press **N** or open **MORE → EMPTY ATRIUM** to clear the plaza. Use **N** or **MORE → RESIDENTS** to bring them back. Walk close enough to reveal their names. Tap the displayed choices on Android or use the following keys on Mac.

- **Pip** patrols near the entrance. Press **Y** to talk, **H** to follow the guide upstairs and **U** to dismiss it. Pip waits when you fall behind.
- **Anya** walks behind the arrivals desk. Press **Y** then **H** to ask about the skitter.
- **The skitter** lives beside the planter. Approach slowly, stand still and press **Y** to feed it.

### Voice conversation

Walk up to Pip or Anya, press **Y** to talk, then **I** to speak. On Android tap **Talk** and **Speak**. Accept the system permission prompts and try Speak again if the prompt interrupted the game. Wait for **Listening**. Pause to finish or press **I** for Done. After a spoken reply the microphone opens again. Press **I** to interrupt, **U** to leave, walk away or say “stop listening”. Say “lead the way” to Pip to start guidance.

Asterion uses on-device US English recognition on macOS and supported Android devices. Microphone audio stays on the device. Voice mode sends each final transcript and public character details to the selected text provider automatically until you leave. Charges may apply. No previous questions are included. Without a cloud provider, Mac uses local Ollama (loopback only, model `my-ai:latest`, override with `ASTERION_MODEL`). Both platforms have a handful of offline answers. **J** still opens a text field where available.

### Settings, models and voices

On Mac press **Esc** then click **Settings**, or press **F2**. On Android open **MORE → SETTINGS → AI & VOICE**. Choose OpenRouter or OpenAI, paste your own key and choose **Save and use**. The Mac launcher builds Keychain and speech helpers with Swift. Android encrypts keys with Android Keystore. **Use offline / local** disables cloud replies while retaining saved keys. **Remove key** deletes the selected credential.

**Browse models** loads public OpenRouter or models.dev prices. Search by model name or ID, then select to save the model for that provider. Rates are USD per million input and output tokens. Availability and chat endpoint compatibility depend on your account and model. The default is GPT-4o mini.

On Mac, click either voice to cycle and preview the choices. English Kokoro runs locally with George for Pip and Heart for Anya by default. On another Mac, install the optional models using `bash tools/setup-voices.sh` with uv installed. Android and Macs without Kokoro use system speech.

The optional developer test `python3 tools/test_station_ai.py` requires `OPENROUTER_API_KEY` in the environment. It sends one scripted directions question and Pip’s role to OpenRouter using GPT-4o mini and may incur a charge. The test runs separately from normal gameplay.

### Controls and saves

- **F** or left-click fires the selected weapon, scans or throws held cargo. **R** reloads. **L** switches the lamp. **Space** jumps, throws held cargo or thrusts upwards in free drift.
- **O** opens a front view. Move the mouse to orbit the pilot independently of aim. Tap **O** again to return to the shoulder camera. **V** switches first and third person.
- **K** or **F5** saves locally. **P** or **F9** restores. Each scene has one slot per device, overwritten by the next save. A save includes the pilot, gear, gravity, cargo transforms and velocities. Continuous inputs such as a grip in free drift must be held again.

### Android station and cargo hold

The native arm64 debug APK is [Builds/Asterion.apk](Builds/Asterion.apk), package `org.periapsis.asterion`. It can coexist with the browser prototype. Move with the left pad and drag the open area to look. Tap **FIRE**, **ORBIT** or **VIEW** on the right. **MORE** opens save, restore, lamp and equipment controls. Hold SPRINT on the right while steering with the left pad. When carrying cargo, hold TURN and drag to rotate it. Use GRIP to climb. In free drift, JUMP and DUCK become UP and DOWN.

Open **MORE → SETTINGS** to adjust look speed, control opacity or hold/toggle sprint. **ARRANGE CONTROLS** lets you drag the stick and buttons, including the two roll buttons that appear during free drift. A red highlight marks a blocked position. **DONE** saves on this device. **CANCEL** undoes the current edits. **RESET** inside the editor restores the default layout for review. **Reset all defaults** in Settings resets both layout and preferences. Neither action affects game saves.

Run `./Play\ Periapsis.command --headless --fixed-fps 90 --script res://tests/layout_test.gd -- --touch --test-controls` to check two-thumb sprint, layout changes and persistence using separate preferences.

Run `./build-android.sh` from the Mac with the standard Godot 4.8 app, JDK 21, the Android SDK with platform 36, Build Tools 36.1.0, command-line tools latest, platform-tools and an Android debug keystore. The first run downloads and checks the standard export archive. Temporary editor settings stay under Builds/native. The build stages the hold as the main scene and copies raw models as bytes for runtime loading. Run `./Play\ Periapsis.command --headless --fixed-fps 90 --script res://tests/controls_test.gd -- --touch` for the controller and checkpoint test.

### Pilot

Press **V** for the full pressure suit. Try moving sideways, climbing the stairs, then jumping and landing. The suit leans into changes of direction, bends on impact and adjusts each boot to the terrain. A single tap of Space jumps once. Free drift keeps continuous thrust. The first-person gloves follow the equipment or a handhold.

The character uses a procedural rig in `game/suit.gd`. Its joint positions follow the movement controller. The upright physics capsule still determines passage clearance. Run `./Play\ Periapsis.command --headless --fixed-fps 90 --script res://tests/pilot_test.gd` for the pilot checks.

### Movement in the hold

- **Ctrl** crouches. Walk under the bridge between its supports. You stay low until you have room to stand. **Shift** sprints with empty hands. Press **Ctrl** at speed to slide.
- **Q** starts a climb while facing the transfer platform or the ribbed service cabinet on the right, within about a metre. **W/S** climb up or down. **A/D** move sideways. Release the movement keys to hang. At the lip, tap **Space** to pull up. Tap **Q** again to drop.
- **Space** at a low console pulls you onto it. Face the bridge railing at close range and tap **Space** to vault over it. Clear your hands first. Space takes priority as a throw when carrying cargo.
- In free drift, hold **Q** to grip fixed structure and use **WASD** to move along it. Release **Q** to push off. Ctrl is downward thrust in this mode.

Run `./Play\ Periapsis.command --headless --fixed-fps 90 --script res://tests/traversal_test.gd` for the movement checks.

Walk left to the orange handrails, climb the stairs and turn right onto the transfer bridge. The loading hatch beyond the bridge is sealed. On the deck, try carrying the long spar under the bridge. Aim at it and press E, then hold Shift and drag to turn it. Keep Shift held with the mouse still to damp its spin. Press Space or click to throw, or press E to release. Release Space and press it again to jump or thrust upward.

Press G three times and B once to drift. Use Space and Ctrl for vertical thrust, Z and C to roll. Aim at fixed structure within 1.65 m and hold Q to brace. Release Q to push away perpendicular to the contact. Engaging the boots restores an upright view. The flight controls rotate your view and thrust axes while the collision capsule stays upright.

The checked-in GLB models run without Blender. Rebuild them from the repository root with `/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/hold.py`. The collision shapes live in `game/hold.gd`. Run `./Play\ Periapsis.command --headless --fixed-fps 90 --script res://tests/hold_test.gd` to check the route and flight controls.

## Original Godot cargo lab v0.4

Double-click [Play Periapsis.command](Play%20Periapsis.command) on the Mac or run `./Play\ Periapsis.command`. Requires the standard Godot 4.8 binary in ~/Applications/Godot.app or a GODOT environment variable pointing to the executable. Open game/project.godot to edit.

Try G three times for zero gravity. Press B to release the boots. Aim down at the nearest amber crate, press E, then press Space or click to throw. Compare the drift with a cyan crate. E also drops cargo. Space and Ctrl thrust vertically in free drift. Boots in zero gravity pull you towards the deck. WASD moves, Space jumps under gravity, mouse aims, V toggles view, L toggles light. Wheel or 1–3 selects rifle, pistol or scanner. Click to fire or measure. X swaps weapons. R refills the current weapon. T resets. Esc releases the pointer. Close the window to quit.

To try the stairs, move left from spawn and line up with the steps to the raised cargo platform. Hold W to walk up, stop halfway, then use S to back down. Try V near a wall to see the trailing camera move in and return to eye level.

The Mac lab is separate from the browser boarding mission. The separate Periapsis.apk belongs to the browser prototype.

### Mac physics checks

- Run `./Play\ Periapsis.command --headless --quit-after 200 -- --test` for the short smoke test. Look for `LAB TEST PASS`.
- Run `./Play\ Periapsis.command --headless --fixed-fps 90 --script res://tests/lab_test.gd` for stair traversal, jumps, walls, camera clearance and cargo throws. Look for `LAB REGRESSION PASS`.

## Browser prototype · Boarding 01

Open [the local build](Builds/assets/index.html) in Chrome after running `bash build.sh web`. No server or npm install required. Run `node prototype/test.js` to exercise both routes. Run `bash build.sh` for the offline debug APK at `Builds/Periapsis.apk`. Android build requirements are in [technical context](memory-bank/techContext.md).

Select Board Vessel. Move with WASD or the left pad. Look with the mouse or drag outside the pad. Use E near the hatch, pump, log and extraction point. F toggles the flashlight. Q measures sentinel range. Fire with click or space. R reloads. Escape pauses. Use the equivalent touch buttons in landscape.

At the pump sign turn right. Start the pump for the central route or pass behind it into the duct with your lamp off. Find the console below the planet, read the log and return to the far end of Dock 01. The sentinel detects light at nine metres and movement within four metres in darkness when it has line of sight.

[Design](memory-bank/projectbrief.md) · [Mystery](memory-bank/implementation-details/mystery.md) · [Tasks](memory-bank/tasks.md)

## v0.2 movement experiment

Reload the local page. Press B to release the magnetic boots, tap W and coast. Turn without thrust and notice that the direction of travel stays fixed. Fire to recoil or press B again to brake. Approaching the hatch with the boots engaged, stop around one metre away. Release the boots and press E. Watch dock pressure rise and the airflow push you back. Restart by refreshing to repeat with boots engaged.

## v0.3 • cameras and equipment

V switches first-person and trailing views. The camera moves in at obstacles and temporarily returns to eye level when space runs out. Use the wheel or belt arrows to cycle. Press 1 for rifle, 2 for secondary pistol and 3 for scanner. X swaps weapons. Tap any belt slot directly on touch. Fire with the scanner to measure range. Switching cancels reloading and preserves magazine and reserve counts.
