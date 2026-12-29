# Game Logic & Design Audit Report (2026-12-29)

- **Scope audited**: `game/*.gd`, `game/*.tscn`, `agents/server.ts`, `agents/runtime.ts`, and companion design docs under `memory-bank/`.
- **Method**: Read-only four-track static audit across (1) player controller / supplies / vitality / UI, (2) encounters / combat / threat response / telemetry, (3) station world / routing / inhabitants / physics / garden / fieldwork, and (4) AI agents / chat / voice / audio / Node.js backend.
- **Companion documents**:
  - Individual defects & line-level evidence: [bug-ledger-2026-12-29.md](bug-ledger-2026-12-29.md)
  - Phased refactoring & fix plans: [refactor-plan-2026-12-29.md](refactor-plan-2026-12-29.md)
- **Important**: No code fixes were applied as part of this audit.

---

## Executive Summary

The station codebase already reflects strong modular intent (`station_rooms.gd`, `station_doors.gd`, `station_directory.gd`, `resident_physics.gd`, `vitality.gd`, `supplies.gd`, `threat_response.gd`, `intruder_mind.gd`, `station_chat.gd`, `agent_bridge.gd`). Most defects uncovered are **not isolated coding typos**—they emerge from five recurring architectural seams where rapid feature growth (particularly the 0.8.2–0.8.5 East Wing, doors, vitality, supplies, and hybrid AI bridge) outpaced the invariants of earlier single-room prototypes.

---

## The Five Overarching Design & Logic Themes

### 1. Spatial & Acoustic Fragmentation (East Wing Expansion vs. Atrium-Only Assumptions)

**Architectural tension**: The playable world now spans Cargo Bay 04 (`z < 14` world), the Atrium (`x ∈ [-20, 20]`), East Corridor (`x ∈ [20, 32], y < 3.4`), Upper Passage (`x ∈ [20, 32], y ≥ 3.4`), and Research Lab (`x ∈ [32, 48]`). However, multiple subsystems still bake in Atrium-only bounds, single-deck ceilings, or Cargo-Bay-only collider references.

**How it manifests**:
- **Physics clamps teleport East Wing residents back to the Atrium**: `resident_physics.gd` (`bounds_max.x = 17.5`) and `residents.gd` lines 144–157 hardcode Atrium limits for Pip and Anya, and `station_directory.gd:plan_route()` clamps `"resident"`/`"creature"` target `x` to `[-15.5, 17.5]`. Entering Zero G or taking weapon knockback in the East Corridor or Research Lab snaps actors up to 30 m through solid walls.
- **Combat range & elevation ceilings fail outside the lower Atrium**: `breach.gd` destroys bolts when `end.length() >= 40` (shorter than the Research Lab's ~49.5 m diagonal distance), and `intruder_mind.gd:_clamp_room()` caps non-Zero-G `max_y = 3.6`, below the Observation Gallery, Upper Passage, and Lab mezzanine (`y = 4.0`).
- **Traversal capabilities disappear across room boundaries**: `hold.gd` restricts Zero-G wall-gripping (`Q`) and climbing/vaulting strictly to `collider == hull` (the Cargo Bay mesh). In the Atrium, corridors, and Research Lab, walls are separate `StaticBody3D` nodes, so advertised Zero-G grip/climb actions silently do nothing.
- **HUD framing breaks in the East Wing**: `station_map.gd` compact minimap centers on the Atrium (`x ∈ [-22, +22]`), clipping the player and East Wing rooms once `x > 22`.

**Design takeaway**: Room geometry, walkable/physics bounds, projectile lifetime bounds, and minimap framing should derive from one canonical station-space definition in `station_rooms.gd` rather than duplicated per-module literals.

---

### 2. Coordinate-Frame Discipline (`DOCK` 180° Y-Rotation Boundary)

**Architectural tension**: `atrium.gd` attaches the Atrium, residents, and East Wing under `DOCK := Transform3D(Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD), Vector3(0, 0, 29))`—a 180° rotation around Y plus a 29 m Z translation relative to world space. Different modules treat positions and directional vectors as either world-space or Atrium-local without enforcing the conversion at module boundaries.

**How it manifests**:
- **Inverted intruder reactions & prop knockback**: `breach.gd:player_shot()` passes world-space `direction` into Atrium-local `intruder_mind.on_damaged()`. `breach.gd:check_prop_impacts()` passes world-space `prop.linear_velocity.normalized()` into both `on_damaged()` and local `nearest.position += incoming * 0.65` (without a wall raycast). Because of the 180° rotation, shot intruders look/investigate away from the shooter, and thrown props shove aliens *toward* the thrower.
- **Mixed-frame, mixed-type telemetry**: `breach_recorder.gd` logs `state` positions as world-space numeric arrays `[x, y, z]` while `decision`/`intruder_decision` events emit Atrium-local stringified `"(x, y, z)"` vectors. Analysis scripts must invert transforms and parse strings differently depending on event type.
- **Implicit height-offset conventions in routing**: `station_directory.gd:plan_route()` assumes floor-level `goal` and adds `+1.35 m` for Pip (`actor_idx == 0`), while `residents.gd:PATH` already embeds `+1.35 m`. Callers passing `PATH[0]` double-apply the offset, leaving Pip hovering at `2.70 m` (or `6.70 m`).

**Design takeaway**: Establish strict coordinate-frame contracts at every module boundary—e.g., world-space everywhere external (including telemetry), Atrium-local only inside internal helpers with explicit `to_local`/`local_dir` conversion on entry, and floor-level-only route goals with actor hover offsets applied exclusively at render/motion time.

---

### 3. Unwired Room, Door & Sound Graph

**Architectural tension**: `station_doors.gd` and `station_directory.gd` were designed to enforce door seals, multi-floor routing, and room-to-room acoustics consistently across player, residents, and intruders (`systemPatterns.md`). In practice, the graph is only partially wired.

**How it manifests**:
- **Residents bypass door state entirely**: `station_directory.gd:_dijkstra()` accepts a `doors` parameter and checks `doors.is_passable(EDGE_DOORS[key])`, but all 17 call sites in `residents.gd` omit `game.doors`. Since Pip and Anya move via `move_toward()` without collision checks, they clip straight through sealed airlocks.
- **Unreachable graph targets fail silently into wall-clipping**: When all paths to a destination are sealed (`dist[to_idx] == INF`), `_dijkstra()` still reconstructs `[to_idx]`, emitting a straight-line segment through walls and floors.
- **Graph geometry out of sync with placed props**: Lab routing edge `[13, 14]` runs directly through the south lab bench collider (`x ∈ [36.3, 38.7], z ∈ [2.045, 2.955]`).
- **Acoustic propagation is single-hop and bypassed**: `station_doors.gd:sound_attenuation()` only checks direct door pairs. Open doorless archways (`upper_passage <-> lab`) and multi-room open paths (`atrium -> open corridor_door -> open lab_door -> lab`) fall through to `0.35`, penalizing sound by 65% where air flows freely. Meanwhile, `threat_response.gd` ignores `sound_attenuation()` entirely and reads `raid.last_shot`/`sound_origin` with a hardcoded 20 m radius.
- **Intruders lack graph navigation**: `intruder_mind.gd` uses straight-line steering with strafe-sign flips on wall hits; it cannot traverse doorways into the East Wing and oscillates against the `x = 20` wall.

**Design takeaway**: Centralize adjacency (`ROOMS` + `ADJACENCY` with `null` for open archways and door IDs for gated portals) in `station_rooms.gd`. Let both `station_doors.gd` (max-transmission path acoustics) and `station_directory.gd` (reachability-safe routing through a mandatory `residents.route_to()` wrapper) consume that single graph.

---

### 4. Fragmented Actor Lifecycle, Incapacitation & UI Contracts

**Architectural tension**: State transitions affecting *who is able to act*—downed, climbing, vaulting, crouched, guiding, inside an encounter/fieldwork phase, or across the Dock 01 breach boundary—are checked ad hoc in each caller instead of flowing through shared state-transition helpers.

**How it manifests**:
- **Partial resets on respawn/teleport**: `vitality.gd:_respawn_pilot()` and `atrium.gd:arrive()` reset `CharacterBody3D` transform and `boots`, but omit `hold.gd`'s posture and traversal state (`climb_face`, `path`, `low`, `sliding`, `vault`, `consume_jump`, `posture.shape.height`). Recovering after dying mid-climb or crouched immediately pulls the pilot back toward the stale wall/vault target or leaves them stuck shrunk.
- **Duplicated item & recovery rules**: Medkit consumption exists separately in `station_terminal.gd:first_aid()` (no full/empty/downed guard, no sound/info) and `touch.gd:execute_wheel(4)` (no `down()` guard), while desktop players lack any non-pausing hotkey. `MEDKIT_MAX := 4` is duplicated in `atrium.gd` and `supplies.gd`, and hardcoded as `range(5)` in `station_state.gd`.
- **Early returns sever physics from narrative modes**: `residents.gd:_physics_process()` returns early during active `encounter` and `field` phases before stepping `phys[0..2]` or checking `incapacitated()`. Residents freeze mid-air or animate normally while downed, and neither mode guards against `anya_guiding`/`anya_returning`.
- **Incomplete incapacitation propagation**: Downed residents still trigger ambient LLM turns, remain stuck in escort HUD text, are reported as healthy/patrolling to LLMs in `station_directory.gd`, hold automatic doors open (`station_doors.gd:_someone_near()`), and (for Pip) have no downed visual pose.
- **Split encounter & weapon routing**: Leaving the Atrium during a breach turns `drill.counter.visible` back on, redirecting `lab.fire()` from `atrium_shot()` to `drill.shoot()`. Inside the Atrium, `atrium_shot()` evaluates `resolve_resident_shot()` up to wall distance *before* checking aliens—so a resident standing behind an intruder intercepts the shot.
- **Over-broad UI locking & fragile input lifecycles**: `world_prompt.gd:resident_busy()` blocks door and supply prompts during `guiding`/`anya_guiding`, preventing an escorted player from opening a door along the route. `touch.gd` drops key-up events when `chat`/`api_settings` open and has no `_exit_tree()` cleanup, leaving synthetic keys stuck. `atrium.gd` discovers `touch_ui` via `get_child(-1)`.

**Design takeaway**: Own each invariant in one place: `hold.gd:reset_posture_and_traversal()`, `atrium.gd:use_medkit()`, a single `atrium_shot()` closest-hit ray resolver that stays active whenever `breach != null`, unconditional `phys.step()` before narrative branches, and explicit node references instead of child-index lookups.

---

### 5. Standalone vs. Mac Bridge, Provider & Audio Drift

**Architectural tension**: The game supports three dialogue paths (OpenRouter standalone, OpenAI standalone, and the optional Mac WebSocket bridge to `agents/runtime.ts`), plus local Ollama fallback and two TTS paths (Python Kokoro worker and OS TTS). Because state formatting, tool schemas, authority checks, and error handling are duplicated across each path, they have drifted out of parity.

**How it manifests**:
- **World-authority & safety boundary leak**: Radio calls (`r.remote >= 0`) reuse the same tool acceptance paths as in-person talks, letting a player trigger physical escorts (`assign_pip`, `lead_to`) or skitter studies (`observe`) from across the station or inside the Cargo Bay—without telling the LLM the conversation is remote.
- **Divergent state payloads**: `agent_bridge.gd:ask()` builds its own `plan` string (hardcoding `"escorting to gallery"` for Pip and omitting Anya's escort/wait-gravity states) instead of reusing `station_chat.gd:current_plan_text()`.
- **Memory & provider asymmetry**: `api_settings.gd:clear_memories()` deletes the JSON file through a throwaway `jev_agent.gd` instance while leaving live `residents.chat.jev.memory` in RAM (next turn writes it straight back). OpenAI (`provider == 1`) is silently stripped of tools, live state, neighborhood context, memory, and sample analysis in `station_chat.gd`.
- **Behavioral/error drift**: Anya's OpenRouter HTTP errors silently fall back to canned text; `finish_ambient()` omits the HTTP 400 reasoning-effort retry; `lead_to` validation rejects `when_gravity: null/""` and allows unknown keys in two of three paths; `agents/runtime.ts` shares a single `callLimit` across Jev triage and LLM turns and lacks `.catch()` on `infer()` JSON parsing.
- **Audio bus & interruption coupling**: TTS plays on `"Master"` (or OS TTS) with no Voice volume slider, only `"Music"` ducks during active `talking >= 0` (not during `audio.busy()`, mic capture, fieldwork, or ambient lines), and `tools/voice_worker.py` queues interrupted Kokoro utterances serially instead of cancelling them.

**Design takeaway**: Treat `station_directory.gd` + `station_chat.gd:current_plan_text()` as the single source of state truth for both standalone and bridge paths, enforce physical-presence and argument validation rules in one shared Godot gate before executing any tool, and keep provider capabilities explicit and symmetrical.

---

## Priority Overview

| Priority | Theme | Primary Risk | Recommended Phase |
|---|---|---|---|
| **P0** | Coordinate-Frame Discipline (`breach.gd`, `intruder_mind.gd`) | Inverted combat AI & knockback physics | Refactor Plan — Pillar 2 |
| **P0** | Unwired Room/Door Graph (`station_directory.gd`, `residents.gd`) | Residents clip through sealed doors & unreachable walls | Refactor Plan — Pillar 1 |
| **P0** | East Wing Bounds (`resident_physics.gd`, `residents.gd`, `breach.gd`) | Up-to-30 m teleportation & dead bolts in Research Lab | Refactor Plan — Pillars 1 & 2 |
| **P1** | Lifecycle & Prompt Contracts (`hold.gd`, `vitality.gd`, `world_prompt.gd`, `residents.gd`) | Stuck crouch/climb on respawn, blocked doors during escort, frozen physics in encounters | Refactor Plan — Pillar 3 |
| **P1** | Radio Authority, Live State & Save Validation (`agent_bridge.gd`, `station_chat.gd`, `api_settings.gd`, `supplies.gd`) | Remote escort triggers, zombie memories, malformed `lab_supply` save crashes | Refactor Plan — Pillar 4 |
| **P2** | Remaining standalone bugs & parity polish (`touch.gd`, `health_hud.gd`, `breach_recorder.gd`, `station_audio.gd`, `station_map.gd`, etc.) | UX friction, telemetry drift, provider/audio edge cases | Refactor Plan — Phase 2 Backlog |

---

## Related Documents

- Full line-level defect list: [bug-ledger-2026-12-29.md](bug-ledger-2026-12-29.md)
- Detailed refactoring & follow-up plans: [refactor-plan-2026-12-29.md](refactor-plan-2026-12-29.md)
