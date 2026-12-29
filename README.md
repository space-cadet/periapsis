# Periapsis · Asterion station

Double-click [Explore Asterion.command](Explore%20Asterion.command) on the Mac. Walk through arrivals to the planet window or take the stairs on the right. Turn around at the dock to walk into the cargo bay. The doorway marked **ATRIUM** behind the drill starting position leads back to the plaza. Walking preserves cargo and drill progress. **M** or the destination in **MORE** is a shortcut. The original physics lab remains available below.

### Station terminal and startup

Choose **Continue** to restore the last automatic save or **Load manual save** to restore your own checkpoint. **New game** starts a fresh station and asks before replacing an existing autosave. Keys and control preferences are stored separately. Older manual saves still restore their original player and cargo data.

Open the terminal with **Tab** on Mac or **MORE** on Android. Select the minimap to open Map directly. The station pauses while you browse.

- **Profile** shows time aboard, travel and free-flight distances, peak speed, shooting, encounters, gear and time in each gravity mode.
- **Map** shows the atrium, cargo bay, deck connection, landmarks, residents and active hostiles. Track a landmark or use **Residents → Locate** to follow a moving resident. Gold marks your heading and selected destination.
- **Residents** lists the five atrium inhabitants when present. Use **Message** for Pip or Anya, then **Request location** for a local status reading or **Write message** to use the configured chat service. Cloud charges may apply. The latest 60 messages per contact are stored locally in the game save.
- **Journal** records recent events in station time. Time advances during play only.
- **Settings** controls the map and opens AI, voice and Android touch preferences.

The game saves automatically every 15 seconds outside combat, on loss of focus and just before an attack. Leaving during an attack resumes from before the encounter. Station saves include resident motion and routes, loose props, the garden, drone damage, stats, journal and radio history. Active chat requests, voice sessions and experiments do not resume.

### Injury and recovery

Your health bar stays at the upper left during play. Approach within twelve metres to see health above visible residents and aliens. Each new game starts with two first-aid kits. Use **Profile → First aid** or the **First aid** wheel action to restore up to 50 HP. Both preserve your kit if you are already at full health or down. If you go down, **Recover at dock** ends the attack and returns you with full health. To help someone else, approach within three metres and choose **Residents → Assist** on their row.

### Finding your way to the lab

Ask Pip or Anya in person to lead you to the Research Lab. Sealing the east corridor sends the guide through the upper passage. If both routes are sealed, reopen one before requesting an escort. You can use doors and collect supplies while following a guide. Radio conversations let you ask for directions, but escorts and field studies start in person.

### East Wing power and gravity

Look for the breaker on the Atrium side of the east corridor entrance. Use **Y** or tap the prompt to cut power. The corridor, lab and upper passage share one circuit. Lights dim, gravity drops to zero and the automatic doors stop. At an unsealed door, choose **Emergency release** to get through. Return to the breaker to restore power.

The gravity console near the foot of the Atrium stairs cycles the East Wing through Earth, Mars, Moon and zero gravity. Choose **Follow station gravity** to clear the override. The breaker and gravity settings persist in your save.

The [playtest roadmap](ROADMAP.md) describes the shuttle dock and free flight stages.

### Record a play session

In a debug build, use **MORE → Actions → Record** or **F3** to start. **REC** appears on the HUD. Recording continues through combat, room changes and drill restarts. Use **MORE → Actions → Stop recording** or **F3** to finish. Each recording stays in its own app-private `user://session-*` directory.

The recorder writes gravity transitions immediately, samples player movement and resident activity about four times per second, and logs attack decisions and frame timing in `events.jsonl`. Game images are sampled every three seconds and shortly after gravity changes. Screenshots skip conversation and settings screens. No audio is recorded. Screen capture can affect frame timing.

### Defend the atrium

Press **F8** or choose **MORE → Actions → Attack** in the populated atrium. Three aliens teleport into the plaza. Their eyes widen before firing. Dodge the pink bolts or use the arrivals desk for cover. Residents react to visible contacts, nearby gunfire and approaching bolts. Pip can return fire in cyan, but a hit briefly disables its weapon. Anya and the skitters weigh cover and escape distance as the shooting moves. Switch gravity mid-attack to interrupt a dash.

Press **F4** during an attack on Mac to see each resident’s current choice and stress level. Anya and the juvenile may try to regroup when they can see each other. Near misses make residents wary of the spot where they happened. Stress halves every 20 seconds of quiet and carries over between attacks until the residents are removed or the scene restarts.

The scanner switches to the rifle automatically. Each alien takes two rifle hits or four pistol hits at full strength. Clear all three before your shield takes six hits. Press **F8** again, choose **END ATTACK**, or retreat to the cargo bay to end the encounter.

### Meet the residents

All three residents appear on arrival. Press **N** or open **MORE → Actions → Residents off** to clear the plaza. Use **N** or **MORE → Actions → Residents on** to bring them back. Walk close enough to reveal their names. Tap the displayed choices on Android or use the following keys on Mac.

- **Pip** patrols near the entrance. Press **Y** to talk, **H** to follow the guide upstairs and **U** to dismiss it. Pip waits when you fall behind.
- **Anya** walks behind the arrivals desk. Press **Y** then **H** to ask about the skitter.
- **The skitter** lives beside the planter. Approach slowly, stand still and press **Y** to feed it.

### Voice conversation

Walk up to Pip or Anya, press **Y** to talk, then **I** to speak. On Android tap **Talk** and **Speak**. Accept the system permission prompts and try Speak again if the prompt interrupted the game. Wait for **Listening**. Pause to finish or press **I** for Done. After a spoken reply the microphone opens again. Press **I** to interrupt, **U** to leave, walk away or say “stop listening”. Say “lead the way” to Pip to start guidance.

Asterion uses on-device US English recognition on macOS and supported Android devices. Microphone audio stays on the device. Voice mode sends each final transcript and public character details to the selected text provider automatically until you leave. Charges may apply. No previous questions are included. Without a cloud provider, Mac uses local Ollama (loopback only, model `my-ai:latest`, override with `ASTERION_MODEL`). Both platforms have a handful of offline answers. **J** still opens a text field where available.

### Settings, models and voices

Under **Settings → Sound**, tap a category to mute or restore it, or drag its level. Music starts off. Levels are stored locally.

On Mac press **Esc** then click **Settings**, or press **F2**, then **AI & voice**. On Android open **MORE → AI & VOICE**. Choose OpenRouter or OpenAI, paste your own key and choose **Save and use**. The Mac launcher builds Keychain and speech helpers with Swift. Android encrypts keys with Android Keystore. **Offline** disables cloud replies while retaining saved keys. **Remove key** deletes the selected credential.

**Browse models** loads public OpenRouter or models.dev prices. Search by model name or ID, then select to save the model for that provider. Rates are USD per million input and output tokens. Availability and chat endpoint compatibility depend on your account and model.

On Mac, click either voice to cycle and preview the choices. English Kokoro runs locally with George for Pip and Heart for Anya by default. On another Mac, install the optional models using `bash tools/setup-voices.sh` with uv installed. Android and Macs without Kokoro use system speech.

The optional developer test `python3 tools/test_station_ai.py` requires `OPENROUTER_API_KEY` in the environment. It sends one scripted directions question and Pip’s role to OpenRouter using GPT-4o mini and may incur a charge. The test runs separately from normal gameplay.

### Controls and saves

- **F** or left-click fires the selected weapon, scans or throws held cargo. **R** reloads. **L** switches the lamp. **Space** jumps, throws held cargo or thrusts upwards in free drift.
- **O** opens a front view. Move the mouse to orbit the pilot independently of aim. Tap **O** again to return to the shoulder camera. **V** switches first and third person.
- **K** or **F5** saves locally. **P** or **F9** restores. Each scene has one slot per device, overwritten by the next save. A save includes the pilot, gear, gravity, cargo transforms and velocities. Continuous inputs such as a grip in free drift must be held again.

### Android station and cargo hold

The native arm64 debug APK is [Builds/Asterion.apk](Builds/Asterion.apk), package `org.periapsis.asterion`. It can coexist with the browser prototype. Move with the left pad and drag the open area to look. Tap **FIRE**, **ORBIT** or **VIEW** on the right. **MORE** opens Settings. Choose **Actions** in the same terminal for saves, equipment and encounters. Hold SPRINT on the right while steering with the left pad. When carrying cargo, hold TURN and drag to rotate it. Use GRIP to climb. In free drift, JUMP and DUCK become UP and DOWN.

Open **MORE → Touch controls** to adjust look speed, control opacity or hold/toggle sprint. **ARRANGE CONTROLS** lets you drag the stick and buttons, including the two roll buttons that appear during free drift. A red highlight marks a blocked position. **DONE** saves on this device. **CANCEL** undoes the current edits. **RESET** inside the editor restores the default layout for review. **Reset controls** in Settings resets both layout and preferences. Neither action affects game saves.

Run `./Play\ Periapsis.command --headless --fixed-fps 90 --script res://tests/layout_test.gd -- --touch --test-controls` to check two-thumb sprint, layout changes and persistence using separate preferences.

Run `./build-android.sh` from the Mac with the standard Godot 4.8 app, JDK 21, the Android SDK with platform 36, Build Tools 36.1.0, command-line tools latest, platform-tools and an Android debug keystore. The first run downloads and checks the standard export archive. Temporary editor settings stay under Builds/native. The build stages the atrium as the main scene and copies raw models as bytes for runtime loading. Run `./Play\ Periapsis.command --headless --fixed-fps 90 --script res://tests/controls_test.gd -- --touch` for the controller and checkpoint test.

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
