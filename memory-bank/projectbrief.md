# Periapsis (working title)

A personal, offline, first-person space shooter for Deepak’s OnePlus Nord 4. Combine deliberate gunplay, scientific investigation and interacting ship systems. Let dread build during exploration, then deliver short bursts of intense combat. Give the player room to outthink a threat.

The proposed opening takes place aboard a research ship missing for eleven years. The ship reports a full crew. The boarding team detects no human life. The explanation remains open.

Start with one playable boarding encounter. A commercial release, multiplayer and broad device compatibility are outside the initial scope.

## Design by playing

Build the ship first. Try several possible explanations for the same unsettling observations. Keep the science and ending open while playtesting. Alternate quiet investigation with short, dangerous fights. Allow stealth, equipment and environmental changes to solve the same problem. Use original designs throughout.

T1–T6 describe playable milestones. T7–T21 organize work across systems. T22–T25 cover the station, inhabitants, interactions and voice. A prototype can explore later features ahead of a milestone. Only count a phone milestone after running it on the Nord 4.

## Playtest loop

Use Android as the primary playtest platform. Develop quickly on the Mac, keep the original physics lab available for comparison and try one meaningful change at a time in Asterion. Reproduce reported failures, keep a focused regression check and return to play. Judge reach, movement feel and readability on the Nord 4. Keep discoveries from the cargo hold separate from acceptance of the full boarding mission.

## Life between expeditions

Explore an inhabited [station](implementation-details/station.md) as a possible home between missions. Give players room to wander, meet recurring humans, robots and creatures, investigate samples and see consequences on later visits. Keep the game playable offline with authored interactions. Players can speak to a station guide and a biologist. Optional AI dialogue should help players explore the environment and ask scientific questions. Long-term relationships and shared discoveries remain design goals. The station and boarding story can develop independently.

## Inhabitants of Asterion

“Intelligence lies in form and function.” Give each inhabitant a body, a reason to act and a limited view of the world. A garden keeper can reveal its purpose by carrying water to dry roots. A scientist can learn by watching how a creature responds to movement. The long-term aim is for inhabitants to remember experiences, revise beliefs and form relationships through encounters like these. The phone game remains playable offline.

## Unified physical world

Project-wide target: every physical body—living or dead, human, robot, creature, or cargo—should obey the same physical laws (mass, inertia, collisions, momentum exchange, and gravity), differing only by active actuator or muscle authority. Do not let mobile hardware constrain the core physical simulation vision; build for full desktop-grade parity and treat phone scaling as LOD rather than a design ceiling.
