# Proposed game architecture

Represent compartments as connected rooms. Each door joins two rooms and owns its seal and power state. Use the same state for traversal, airflow and sound transmission so enemies and the player experience consistent consequences.

Touch, gyro and desktop controls feed the same movement and weapon commands. Keep recoil and hit resolution independent of camera effects. Use baked lighting for the ship and reserve dynamic shadows for the flashlight and immediate threats.

An enemy tracks its last observation and investigates audible events. Give it no hidden access to the player position. Save room states and enemy observations by stable identifiers. Add simulation detail only when it changes a playable decision.

## Prototype boundaries

prototype/sim.js owns metre-based X/Z rectangles, movement, sight, hearing of the pump, damage and extraction. prototype/game.js builds instanced panels, controls, camera and feedback. Android only hosts the bundled page. The simulation can run under Node without a graphics context. The current pump sends the sentinel to a fixed investigation point. Four hits disable it. The scanner measures distance. Alternative histories currently appear only as the log discrepancy. Full environmental simulation remains a design proposal.

## Camera and equipment experiment

An eye transform owns the lamp and gear. Wall clearance checks the equipped model against nearby panel bounds, consoles and closed gates. Pull the model inward and lower it near obstructions. Shot tests still originate at eye level. Third person uses a swept offset and hides the articulated proxy suit at very short camera distances. Project the eye aim point at sentinel range for the third-person reticle. The belt stores two independent magazines plus scanner mode. Swap cancels reload and retains cooldown. The pistol trades cadence for reduced translational impulse.

## Native cargo lab

game/lab.gd builds a separate Godot scene. CharacterBody3D drives the pilot. Six RigidBody3D cargo objects receive impulses at the hit point. Holding uses a damped force towards a point two metres ahead. Throw impulse is 55 N·s. The free pilot receives the opposite impulse at an assumed 100 kg. Holding is an assisted tractor, not a closed momentum-conserving system. Gravity presets change player acceleration and crate gravity scale together. Magnetic boots approximate deck attraction. Free flight allows three translation axes plus pitch and yaw. Roll, true surface adhesion and atmospheric coupling remain open. The browser build remains the reference for boarding and pressure tests.
