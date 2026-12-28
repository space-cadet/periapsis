# Station inhabitants

## Current prototype

Pip patrols near arrivals and follows a reversible waypoint route up the stair. It waits beyond 5.5 m, stops when a visitor blocks its path and returns after dismissal or arrival. Anya walks near reception, turns and gestures. The six-legged skitter approaches a quiet visitor within 5 m, retreats toward the planter when startled and folds its legs while feeding. Anya uses a procedural model. Pip and the skitter use articulated [Blender exports](asset-pipeline.md). Pip can [wait for a gravity mode or announce a change](autonomous-agents.md). In the [optional Mac runtime](autonomous-agents.md) Anya can choose to observe the skitter under two gravity settings. Standalone Anya uses scripted actions. General obstacle avoidance, trust, physical adaptation to gravity and persistent routines remain open.

## Pip’s tracks and stair flight

`game/pip_body.gd` loads the 21-part `art/pip/pip.glb`. The floor is 1.35 m below the interaction point on a level deck. The model turns smoothly, tracks a nearby speaker, raises its arm to greet visitors and pulses its rear guide light while escorting.

The reversible gallery path in `game/residents.gd` raises the actor 0.65 m before the first riser. It follows the stair slope, clears the last edge and settles on the gallery. The reverse journey uses the same waypoints. Two underside lights mark lift. This is a route-specific hover ability without simulated thrust or tread physics. The actor itself rises so proximity and line of sight follow flight. The headless round trip in `game/tests/pip_body_test.gd` measured at least 0.23 m clearance using a conservative 0.55 m horizontal footprint radius.

## Skitter expression and ground contact

`game/residents.gd` keeps actor 2 as the existing interaction and observation point. `game/skitter_body.gd` offsets its visual root to the atrium floor even when that point lowers during feeding. The head tracks nearby visible subjects and scans when idle. Independent antennae sweep and fold back when startled. Neck dips, a lowering thorax and a moving abdomen distinguish feeding and rest.

Distance travelled advances alternating leg tripods. Each leg bends its femur and shin toward a pad target using the authored knee as a bend guide. The controller keeps the pads level on a flat deck. The visual stride does not propel the animal. Uneven terrain, stance anchoring during turns, friction and load bearing remain open.

Run `game/tests/skitter_body_test.gd` headless at 90 fixed fps. Both the source GLB and the Android package bytes passed on Mac. The test measured 46 mm peak pad lift and less than 0.04 mm pad penetration over 540 pose samples. Resident, touch, scripted agent and fieldwork checks passed. Device appearance and performance remain unverified.

## Window Garden skitters

`game/garden_keepers.gd` adds Dew (orange, 0.69 m/s) and Moss (green, 0.52 m/s) as independent bodies sharing the Blender meshes. Their deck-relative positions are local to the Window Garden. The original juvenile remains the feedable animal and the subject of Anya’s studies. The garden pair use local rules on both Mac and Android, with no inference calls.

Each tends a separate root zone. At 35% moisture the keeper leaves for its port on the common condenser, takes up to 520 ml and returns to a low irrigation inlet. A marked tank fills on its back and a bead shows water transfer. Each root gauge and a jointed flower respond to the water in that bed. The decorative canopy is unchanged. Walking into a route makes the keeper wait. The nearby caption shows its task, tank and bed moisture.

Beds dry at different accelerated rates. Evaporated water returns to the reservoir via a finite vapour pool. This is a water balance in litres, without fluid dynamics or a life cycle for the plants. Fixed lanes avoid conflicts. Keepers cannot reroute, share work or be fed. Toggling residents pauses the routine and hides the animals. Scene reload resets the garden.

`game/tests/watering_test.gd` checks independent demand, a blocked worker, contact for transfers, water conservation, flower opening and the residents toggle. Dew completed three trips and Moss two during the headless run.

## Navigation design

Start with one service robot inspecting equipment in the [atrium](station.md). Give it a home position, inspection stops and a visible sensor. It should pause, face a visitor, signal attention, guide them to a known destination, wait if they fall behind and resume its route after dismissal. Test an obstructed route, a moving player and an unreachable destination.

Use a navigation mesh for walkable paths, explicit links for lifts and local avoidance around visitors. Share perception and pathfinding with hostile actors where useful. Keep civilian choices separate from pursuit and combat. Give each actor a routine, current intent, sensory range and knowledge limited to observations and reports.

## Population experiments

- Animate a human walking, sitting, turning, looking and gesturing before adding crowds. Scientists examine samples, travellers linger by windows and officers patrol restricted doors.
- Give one creature a distinct gait, senses and response to gravity. Let it approach a quiet visitor, retreat from sudden motion, feed and rest. A companion may follow a trusted visitor.
- Try conversations between small groups. Preserve destinations and relationships while reducing distant animation and decision frequency.

Treat 6–10 humans, 3–4 robots and 2–3 creatures as a load experiment. Compare an empty plaza, one actor and incremental groups on the phone. Record frame times and thermal behaviour before adopting a population target. See [interaction rules](interactions.md).

## How the juvenile reads movement

In Mac life mode `game/skitter_drives.gd` samples visible company every 0.1 seconds. Rapid movement can send the juvenile home for two seconds. A quiet visitor can attract it. Eating increases familiarity, which raises the visitor speed it tolerates and shortens its preferred approach distance. Quiet periods also lead to rest. Familiarity belongs to this controller instance. The animal receives no experiment plan or predicted outcome.

The elongated body and six articulated legs let a change of posture signal attention. Pip's tracked base, expressive head and short assisted lift give the guide different ways to respond to the same space. The two garden keepers share the skitter form but follow a separate local watering routine.
