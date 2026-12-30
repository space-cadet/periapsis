# Proposed game architecture

Represent compartments as connected rooms. Each door joins two rooms and owns its seal and power state. Use the same state for traversal, airflow and sound transmission so enemies and the player experience consistent consequences.

Touch, gyro and desktop controls feed the same movement and weapon commands. Keep recoil and hit resolution independent of camera effects. Use baked lighting for the ship and reserve dynamic shadows for the flashlight and immediate threats.

An enemy tracks its last observation and investigates audible events. Give it no hidden access to the player position. Save room states and enemy observations by stable identifiers. Add simulation detail only when it changes a playable decision.

## Prototype boundaries

prototype/sim.js owns metre-based X/Z rectangles, movement, sight, hearing of the pump, damage and extraction. prototype/game.js builds instanced panels, controls, camera and feedback. Android only hosts the bundled page. The simulation can run under Node without a graphics context. The current pump sends the sentinel to a fixed investigation point. Four hits disable it. The scanner measures distance. Alternative histories currently appear only as the log discrepancy. Full environmental simulation remains a design proposal.

## Camera and equipment experiment

An eye transform owns the lamp and gear. Wall clearance checks the equipped model against nearby panel bounds, consoles and closed gates. Pull the model inward and lower it near obstructions. Shot tests still originate at eye level. Third person uses a swept offset and hides the articulated proxy suit at very short camera distances. Project the eye aim point at sentinel range for the third-person reticle. The belt stores two independent magazines plus scanner mode. Swap cancels reload and retains cooldown. The pistol trades cadence for reduced translational impulse.

## Native cargo lab

game/lab.gd builds a separate Godot scene. CharacterBody3D drives the pilot. RigidBody3D cargo objects receive impulses at the hit point. Holding uses a damped force towards a point two metres ahead. Throw impulse is 55 N·s. The free pilot receives the opposite impulse at an assumed 100 kg. Holding is an assisted tractor, not a closed momentum-conserving system. Gravity presets change player acceleration and crate gravity scale together. Magnetic boots approximate deck attraction. The Asterion subclass adds roll, handholds, crouching and climbing. The collision capsule stays upright. The jointed suit follows the controller. The browser build remains the reference for boarding and pressure tests.

## Native input and checkpoints

The touch overlay tracks each finger independently, sends keyboard events to the shared controller and forwards look drags directly. Orbit mode moves the camera independently of the aim transform. Firing leaves orbit. Space prioritizes held cargo, and releasing it ends that throw input.

Manual native checkpoints remain one local slot per scene under `user://`. Checkpoints store plain Godot values, with object deserialization disabled. The cargo and handhold arrays use stable construction order. Bump the checkpoint version if that order changes. The browser mission has its own simulation.

The connected station also has one shared `station-auto.save`, used by Continue across the atrium, cargo bay, and Shuttle Dock. `checkpoint.gd` stores player and cargo state together with a `station_state.gd` snapshot of station statistics, journal, radio threads, resident routines and dispositions, garden state, props, drones, health and medkits, plus optional `shuttle` (dock/flight/course state) and `settings` (`flight`, `touch`, `sound`, `display`) snapshots. Autosave is limited to safe play outside an encounter; app pause, focus loss, dock entry/return, boarding/disembarking, launch/dock, and `SAVE FLIGHT` (updating both manual and auto slots) also save, and cockpit flight ticks the 15 s autosave. `enter_shuttle_dock(from_save := true)` bypasses open-terminal guards so Start-screen `Continue` and `Load manual save` resume cleanly into the Shuttle Dock. Manual save/restore is blocked during combat, and a downed player cannot overwrite the recovery point. Settings and audio preferences still live in separate user `.cfg` files alongside their checkpoint snapshot; isolated `--script` test saves never overwrite live `user://*.cfg` files.

### Touch layout

The touch overlay uses the expanded landscape canvas and positions the right-hand controls from its right edge. Drawing and hit detection use the same centers. Custom positions are stored as viewport fractions in user://touch-v1.cfg, separately from checkpoints. The menu pauses gameplay and releases pressed keys. The editor keeps a copy for Cancel and rejects drops over another control or the top-left status area. Sprint defaults to hold. Toggle mode releases on pause, focus loss, grabbing cargo or entering free drift.

## Native subsystem guide

- [Player controller](implementation-details/player-controller.md) — lab.gd owns shared motion and camera behavior. The hold.gd subclass adds traversal. suit.gd poses the pilot after movement.
- [Physics](implementation-details/physics.md) — ship coordinates, cargo forces, impulse checks and the limits of assisted motion.
- [Mobile controls](implementation-details/mobile-controls.md) — touch.gd owns finger tracking, paused menus and persistent layout preferences. checkpoint.gd owns scene saves.
- [Shuttle flight & dock](implementation-details/shuttle-flight.md) — embedded Shuttle Dock teleport, 5.8 m shadowed hangar with `hangar_collar.glb` + asymmetric funnel, 6-DOF flight/coupled propulsion modes, 3 HUD views, Chase camera, Approach Auto-Dock, tutorial course, orbital landmarks, and anti-wedge docking.
- [Asset pipeline](implementation-details/asset-pipeline.md) — Blender generators (`tools/`), glTF `baseColorFactor` trim-sheet contract, collision matching, and `build-android.sh` staging (35 models + 5 2K planet maps + 7 audio clips).

## Connected station

Both station entry scenes use atrium.gd, which extends hold.gd and lab.gd. The [dock](implementation-details/station.md) connects both spaces inside one physics world. Keep the original lab separate. Crossing the doorway preserves the player, cargo and drone state. Restarting a scene rebuilds them. `station_terminal.gd` (`layer = 24`) is the single **Unified Settings** UI for both on-foot station and Shuttle cockpit (`Graphics`, `Sound`, `Touch controls`, `Shuttle flight`, `AI & voice`, opening `api_settings.gd` at `layer = 30`); `station_state.gd` owns saved station data; `vitality.gd` owns damage and recovery; `station_sound.gd` owns categorized audio and its preferences; and the debug `breach_recorder.gd` owns session capture. Residents keep their local attack responses in `threat_response.gd` and persistent dispositions in `disposition.gd`. Newer Asterion `0.8.3–0.8.5` modules add `supplies.gd` (lockers, finite ammo/medkit drops), `world_prompt.gd` (contextual `Y`/`H` prompts), `intruder_mind.gd` (autonomous alien perception and 3-archetype tactics), `station_doors.gd` (4 animated/sealable sliding doors), and `station_rooms.gd` (shared room registry); `humanoid_body.gd` is a reusable 53-bone MPFB2 controller awaiting swap approval. Asterion `0.8.6–0.8.8` adds `station_systems.gd` (East Wing power/local gravity & Dock 01 teleport terminal), `shuttle_dock.gd` (embedded hangar, hero orbital exterior, textured Earth/Moon shaders), `shuttle_flight.gd` (6-DOF rigid-body shuttle, coupled propulsion modes, `FlightLayoutEditor`, bi-directional docking/recovery), and `shuttle_course.gd` (6-gate tutorial course, 6-target training range, pulse cannons).

[Residents](implementation-details/inhabitants.md) own routines and contextual [actions](implementation-details/interactions.md). `game/station_directory.gd` is the single source of truth for neighborhood awareness, live physical-state snapshots (`CURRENT LIVE STATE`) and 11-node Dijkstra multi-floor routing. `game/resident_physics.gd` drives natural zero-G drift/tumble, gravity-scaled falls, self-righting recovery and task resumption for embodied characters and creatures. Speech capture, text generation and playback are separate components. Both standalone and the optional Mac WebSocket host run a two-stage hybrid: `~typesafe/jev-latest` handles fast System-One routing, salience gating and unsupported-action refusal checks, while `~deepseek/deepseek-flash-latest` and `google/gemma-4-26b-a4b-it` generate grounded natural speech or validated tool proposals. Godot validates every action, monitors conditions and executes movement. Dialogue text has no authority to change the world. [Settings](implementation-details/voice-conversations.md) keep provider choices separate from credentials. Scene saves never need API keys.

## Choosing where behaviour lives

Use local rules for frequent physical decisions such as placing feet, self-righting, taking cover or servicing a dry planter. Use the System-One decision layer (`~typesafe/jev-latest`) for cheap (~345 ms, ~\$0.000009) structured triage—intent routing, unsupported-action refusal gating, memory retention and ambient salience. Reserve LLM calls for decisions that benefit from language or scientific interpretation, such as predicting an outcome or explaining live state. Keep the stimulus and the response independent. Pip can choose a sweep, the juvenile reacts to visible motion, and Godot measures the result. A test must allow the prediction to fail. See [fieldwork](implementation-details/autonomous-agents.md#self-initiated-fieldwork) and [benchmarks](implementation-details/model-benchmarks.md).
