# Station inhabitants

## Current prototype

Pip patrols near arrivals and follows a reversible waypoint route up the stair. It waits beyond 5.5 m, stops when a visitor blocks its path and returns after dismissal or arrival. Anya walks near reception, turns and gestures. The six-legged skitter approaches a quiet visitor within 5 m, retreats toward the planter when startled and folds its legs while feeding. These are procedural models with scripted movement. Pip can [wait for a gravity mode or announce a change](autonomous-agents.md). Anya has no model-controlled actions. General obstacle avoidance, trust, physical adaptation to gravity and persistent routines remain open.

## Navigation design

Start with one service robot inspecting equipment in the [atrium](station.md). Give it a home position, inspection stops and a visible sensor. It should pause, face a visitor, signal attention, guide them to a known destination, wait if they fall behind and resume its route after dismissal. Test an obstructed route, a moving player and an unreachable destination.

Use a navigation mesh for walkable paths, explicit links for lifts and local avoidance around visitors. Share perception and pathfinding with hostile actors where useful. Keep civilian choices separate from pursuit and combat. Give each actor a routine, current intent, sensory range and knowledge limited to observations and reports.

## Population experiments

- Animate a human walking, sitting, turning, looking and gesturing before adding crowds. Scientists examine samples, travellers linger by windows and officers patrol restricted doors.
- Give one creature a distinct gait, senses and response to gravity. Let it approach a quiet visitor, retreat from sudden motion, feed and rest. A companion may follow a trusted visitor.
- Try conversations between small groups. Preserve destinations and relationships while reducing distant animation and decision frequency.

Treat 6–10 humans, 3–4 robots and 2–3 creatures as a load experiment. Compare an empty plaza, one actor and incremental groups on the phone. Record frame times and thermal behaviour before adopting a population target. See [interaction rules](interactions.md).
