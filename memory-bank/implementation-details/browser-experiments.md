# Asterion browser experiments

Godot remains the main game and Android remains the primary playtest target. Use small WebGL 2 experiments to find out which parts of Asterion run well in a browser on the OnePlus Nord 4. No port is scheduled. All workloads and performance targets below are proposals. No browser limits have been measured yet.

## First experiment

Use the existing Three.js prototype in `prototype/` to check browser timing, touch input and loading on the phone. Then reproduce one small cargo scene in both Godot and WebGL with the same GLBs, camera path, lights and render resolution. Walk past the crates, throw one, switch to zero gravity, release a second crate and return to the starting point. Replay the same timed inputs. Check the resulting trajectories and collisions before comparing frame times. The prototype alone supplies a browser baseline and cannot establish parity with the station.

## Increase one load at a time

| Stage | Workload | What to examine |
|---|---|---|
| 1. Cargo | Start with the matched scene. Step through 10, 30, 100 and 300 awake bodies. Repeat with most bodies asleep. | Physics tick cost, contact stability and missed collisions |
| 2. Station | Walk the same Atrium to lab route. Add rooms, animated bodies, lights and shadows in separate runs. | Visible geometry, draw calls, GPU time where available and memory |
| 3. Station systems | Seal the corridor during an escort, cut East Wing power, use the emergency release and restore a save. | Route changes, sound attenuation, local gravity, input response and state fidelity |
| 4. Shuttle and EVA | Fly the six-marker course, fire at targets, coast, save, reload and dock. As EVA develops, add 10, 100 and 1,000 orbiting objects separately from visible spacecraft. | Drift against a reference trajectory, frame pacing, docking accuracy and save continuity |
| 5. Resident lives | Increase active inhabitants from 5 to 10, 25, 50 and 100. Compare dispersed residents with a crowded room. Replay recorded or synthetic decisions offline. | Perception queries, route planning, animation, decision latency and missed reactions |
| 6. First Contact | Combine the actual playable encounter with a power loss, an evacuation and combat. Repeat a complete station and shuttle trip for 20–30 minutes. | Sustained responsiveness, memory growth, thermal slowdown and recovery after interruption |

Run each stage when its gameplay exists. Stop increasing a load once performance or simulation quality breaks down. Refine the interval between the last passing and first failing cases. Change one factor and repeat to identify the cause. Use the combined scenario to check whether individual results hold together.

## Make comparisons reproducible

- Record the commit, device, OS, browser or Godot version, renderer, actual pixel dimensions, display refresh rate, battery mode, initial thermal conditions, scene seed and workload counts.
- Start with the game's 90 Hz physics step. Record any changes to simulation rate, visual quality or AI update frequency as separate trials. Check that simulated time keeps up with elapsed time.
- For short tests, warm up for 30 seconds, measure for two minutes and repeat three times. Alternate native and browser order and let the phone cool between runs. Measure cold startup separately.
- Record median, p95 and p99 frame intervals, frames over 50 ms, input-to-visible-response latency, physics and AI time, and memory where measurable. Note unavailable metrics. Compare the first and last five minutes of sustained runs.
- Aim for 60 FPS. Use a provisional minimum of p95 frame intervals at or below 33.3 ms in each run, with no lost controls, broken physics, corrupted saves or browser reloads. Review visible stutter and control feel on the phone even when timing passes.
- Keep a Godot web export using the Compatibility renderer separate from a purpose-built WebGL test. If an export struggles, isolate the same workload in the prototype before drawing conclusions about the browser.

## Keep a port practical

Prefer reusable GLBs, explicit units and coordinate frames, versioned save data, and repeatable scenarios. Keep simulation rules separate from rendering and platform services where practical. When adding native dependencies such as voice, storage or device APIs, note what a browser equivalent would need. Avoid maintaining a second gameplay implementation just for possible future use.

## Results log

For each run, link the raw measurements and record the scenario, build, device, settings, observed behaviour, last passing load, first failing load and next question. Revisit a port only when the measured results and the benefits of browser access justify the work.

No runs recorded yet.
