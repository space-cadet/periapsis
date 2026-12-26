# Ship and systems plan

Dock → airlock → cargo → security → habitation → command → observation deck. Crew quarters, mess and infirmary branch off habitation. A laboratory connects to research and containment. Maintenance bypasses cargo and connects to engineering, power and the experimental drive. Use striking landmarks, worn equipment and distinct acoustic signatures for orientation.

A compartment owns its volume, gravity, pressure, gas mixture, temperature, radiation, light, equipment, occupants and optional anomalies. Connections carry seal, power and acoustic state. Test a power failure that disables a camera and fan, changes lighting and releases a latch. Make each consequence traceable to one component. Verify gas conservation across closed pairs before adding leaks, smoke or fire.

Prioritize simultaneous touch movement and aim, then gyro, lean, crouch and suit instruments. Compare pistol, rifle and shotgun handling. Give machines and organisms distinct senses and memory. Test drone reconnaissance, magnetic boots, floating recoil and rotating habitats individually. Use delayed communications, transmitted suit vibration and silence outside to build tension.

Design for readable lighting on AMOLED. Batch structural modules, bake indirect light, limit dynamic shadows, measure sustained frame times. Keep original raw art separate from imported runtime files and document asset rights.

## Boarding 0.2 • experimental assumptions

The browser advances physics at 120 Hz, accepting up to 150 ms per frame. The player stays at fixed height. Boots approach a commanded horizontal velocity (3.7 m/s maximum, response rate 14 per second). Released boots give 3 m/s² thrust and inertial coasting. The 7 m/s speed cap is for control. Wall collisions cancel the normal component. An 8 N·s shot impulse on 100 kg transfers its horizontal component in drift mode. Boots absorb recoil and camera kick decays separately.

Treat the dock and the connected rest of the ship as isothermal, well-mixed gas volumes (64 and 547.2 cubic metres). The bypass connects both sides of the pump bulkhead. Initial pressures of 60 and 100 kPa make the effect easy to test. An open hatch relaxes the pressure difference with a 1.8 second time constant while preserving the sum of pressure times volume. Closing it stops exchange. Near the hatch apply a tuned acceleration proportional to pressure difference, fading to zero at three metres. This approximates a gust. It does not resolve compressible flow, gas composition, sound or suit damage. Only the player feels it.
