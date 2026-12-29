# Character interactions

The closest visible resident within 3.25 m offers Talk or Feed. Y interacts, H selects authored help, I handles voice, J opens a text question where available and U leaves. Pip accepts “lead the way”, “show me the gallery” and “take me to the gallery” through the same guidance action as H. Anya offers skitter advice and can now start a standalone `observe` study, walk visitors to any neighborhood target (`lead_to`), or cancel an escort (`cancel_guide`). Moving out of reach cancels dialogue. Both Pip and Anya retain isolated per-actor memory in standalone mode (`user://resident-memory-v1.json`) and in the Mac host. Nearby visitors can use J or I to interrupt a moving escort for either Pip or Anya.

Pip also accepts [OpenRouter assignments](autonomous-agents.md) through Speak or Ask (`guide_now` with optional neighborhood `target`, `guide_when`, `announce_change`, `cancel`). Stay in reach while waiting for a condition. Leave cancels it. Once guidance starts, follow the guide or use Dismiss. A gravity announcement restores the interaction choices.

## Station terminal interactions (`0.8.2`)

The Residents page lists the three atrium residents and two garden keepers when present, with health and distance. Locate tracks a resident on the station map. For Pip or Anya, Request location writes a local status report to that contact's radio history; Write message opens a text exchange through the configured chat provider, including when the contact is out of reach. Leaving radio ends that exchange. Up to 60 lines per contact persist in the station save. Cloud messages can incur provider charges.

The same page offers Assist for an incapacitated resident within 3 m. The Profile page spends a first-aid kit to restore up to 50 player HP. These actions share the vitality system described in [physics](physics.md).

## Design goals

Offer one contextual action when an actor is in reach and visible. Show the name and role. Approach a robot to talk, a scientist to ask about a specimen or an enclosure to scan or feed its occupant. Keep walk-away, cancel and repeat available. Restore movement and release any held input on exit.

Start with authored replies and choices. For directions, let the robot point to the gallery, offer to guide the player and physically lead the way. A failed route should produce an explanation and another option. Check [voice](voice-conversations.md) and typed requests against the same route.

## Consequences and memory

Identify actors and places by stable IDs. Separate durable facts (identity, role, access, knowledge, promises, trust and familiarity) from current activity, mood, gaze and gestures. Persist important shared events so a scientist can recognise a returned sample across visits. Keep private information specific to each actor.

Map requests such as follow, inspect, trade, grant access or accept a mission to explicit game actions. Check the actor's capabilities, authority, inventory, range and route before committing a change. Record the outcome once and let the character describe what actually happened. A creature can express the same choices through movement and posture.

## Interrupting fieldwork

In Mac life mode Y to talk or feed suspends an active investigation. H to request the gallery ends it and clears the return after a visit. F7 disables fieldwork and stops the current attempt. A change of gravity or loss of visual contact between colleagues invalidates a pending reply. Feeding can change the juvenile's later approach distance, so record visitor involvement when interpreting repeated trials.
