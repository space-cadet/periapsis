# Implementation & Refactoring Plans (2026-12-29)

Actionable plans derived from the read-only audit documented in:

- [design-audit-2026-12-29.md](design-audit-2026-12-29.md) — overarching design & logic themes
- [bug-ledger-2026-12-29.md](bug-ledger-2026-12-29.md) — individual verified bugs (`BUG-01`–`BUG-66`)

**30 December 2026** — Phase 1 implemented in the 0.8.5 build 26 playtest APK. The source snapshot passed 35 headless tests plus three local agent scenarios. The APK passed v2/v3 signature checks. Nord 4 playtesting and the separate Phase 2 backlog remain open.

---

## Phase 1 — Architectural Refactoring (4 Structural Pillars)

These four pillars eliminate the highest-risk classes of integration bugs at their architectural root. Implement them sequentially or in order `1 → 2 → 3 → 4` (Pillar 1 establishes the station graph and bounds consumed by Pillar 2 and Pillar 3).

### Pillar 1: Unified Station Spatial, Routing & Acoustic Graph
*Addresses: `BUG-08` (partial), `BUG-17`, `BUG-18`, `BUG-19`, `BUG-20`, `BUG-21`, `BUG-24` (acoustics).*

**Files**: `game/station_rooms.gd`, `game/station_doors.gd`, `game/station_directory.gd`, `game/residents.gd`, `game/resident_physics.gd`

1. **`game/station_rooms.gd`**
   - Add canonical `ADJACENCY` dictionary mapping each room (`"cargo"`, `"atrium"`, `"corridor"`, `"upper_passage"`, `"lab"`) to neighbors with either a door ID (`"dock_door"`, `"corridor_door"`, `"lab_door"`, `"gallery_door"`) or `null` for open archways (`upper_passage <-> lab`).
   - Add `STATION_BOUNDS_MIN` / `STATION_BOUNDS_MAX` (or `station_bounds_for(atrium_pos: Vector3)`) covering Atrium + East Wing (`min = Vector3(-18.5, 0.0, -13.5)`, `max = Vector3(46.5, 12.0, 11.2)`), avoiding teleportation back to `x = 17.5`.
2. **`game/station_doors.gd`**
   - Replace direct-pair lookup in `sound_attenuation(world_a, world_b)` with a 5-node max-product BFS/Dijkstra over `Rooms.ADJACENCY`:
     - Same room → `1.0`.
     - Open archway (`door_id == null`) → edge transmission `1.0`.
     - Door edge → `1.0` if `doors[door_id].open_amount > 0.35`, else `0.35`.
   - Expected behavior: `upper_passage <-> lab` returns `1.0`; open `atrium -> corridor -> lab` returns `1.0`; closed `corridor_door` returns `0.35` (preserves `routes_test.gd`).
3. **`game/station_directory.gd`**
   - In `_dijkstra(from_idx, to_idx, doors)`: if `dist[to_idx] == INF`, return `[]` instead of `[to_idx]`.
   - In `plan_route(start, goal, actor_idx, target_kind, doors)`: return `[]` immediately if `hub_ids.is_empty()`.
   - Document contract: `goal` is **always floor-level**; `plan_route()` adds `+1.35 m` for Pip (`actor_idx == 0`).
   - Fix Lab bench collision on edge `[13, 14]`: insert an intermediate hub west of both lab benches (e.g., `(34.5, 0.0, 0.0)` before `(40.0, 0.0, 0.0)`), verifying no edge intersects benches at `(37.5, 0, ±2.5)` or pods at `(45.2, 0, 6.5/0.5)`.
   - Expand `"resident"`/`"creature"` `final_pt.x` clamp from `[-15.5, 17.5]` to `[-15.5, 45.5]`.
4. **`game/residents.gd` & `game/resident_physics.gd`**
   - Add helper `route_to(actor_idx: int, goal: Vector3, target_kind: String) -> Array[Vector3]` in `residents.gd` that **always** passes `game.doors` to `directory.plan_route(...)` and strips Pip's `1.35 m` hover offset if a `PATH` point (`y ≈ 1.35` or `5.35`) is supplied.
   - Replace all 17 direct `directory.plan_route(...)` calls in `residents.gd` with `route_to(...)`.
   - Handle empty `route_to(...)` in `start_guide()` / `assign_anya_guide()` by informing the player/resident that the route is sealed instead of starting a wall-clipping escort.
   - Update Pip/Anya `bounds_max.x` (`residents.gd:144-157`) and default `bounds_max.x` (`resident_physics.gd:14`) from `17.5` to `46.5`.

---

### Pillar 2: Coordinate-Frame Discipline & Unified Combat Resolution
*Addresses: `BUG-01`, `BUG-02`, `BUG-03` (ceiling), `BUG-04`, `BUG-05`, `BUG-06`, `BUG-07`, `BUG-10`, `BUG-11`, `BUG-14` (`g_idx`), `BUG-24` (resident hearing).*

**Files**: `game/breach.gd`, `game/atrium.gd`, `game/lab.gd`, `game/intruder_mind.gd`, `game/threat_response.gd`

1. **`game/breach.gd`**
   - `player_shot()`: convert world-space `direction` to Atrium-local `(global_basis.inverse() * direction).normalized()` before `mind.on_damaged()`. Remove the unreachable duplicate resident-hit branch once `atrium_shot()` unifies hit order.
   - `check_prop_impacts()`: convert `prop.linear_velocity` via `global_basis.inverse()` before `on_damaged()` and knockback; raycast `ray(nearest.position, knock_target, 1)` before applying knockback position offset so aliens are never pushed into walls.
   - `hurt_actor()`: call `residents.disposition(actor).scare(residents.clock, residents.to_local(actor.global_position), 0.4)` for **all** non-pilot actors (keep `jammed_until` specific to Pip).
   - `update()`: replace `end.length() < 40` with station bounds (`end.x > -22.0 and end.x < 50.0 and absf(end.z) < 20.0 and end.y > -2.0 and end.y < 18.0`).
   - `spawn()`: guard with `if not is_inside_tree() or game.get("breach") != self: return`.
   - `actor_targets()`: skip `game.pilot` when `actor_down(game.pilot)`.
2. **`game/atrium.gd` & `game/lab.gd`**
   - Unify shot resolution in `atrium_shot(hit, direction)`: when `breach != null`, compare closest ray distance between alien target and resident target, applying damage only to whichever is closer.
   - Keep `drill.counter.visible = false` and route shots to `atrium_shot()` whenever `get("breach") != null`, even if the player steps back across `z < 14` (Dock 01).
3. **`game/intruder_mind.gd`**
   - `_clamp_room(p, g_idx)`: allow upper-deck heights (`max_y = 6.8`) when `p.y >= 3.2` (or in upper-deck zones).
   - Pass real `raid.game.gravity_index` (not hardcoded `0`) in `on_damaged()`.
4. **`game/threat_response.gd`**
   - Multiply shot-hearing evaluation in `decide()` by `game.doors.sound_attenuation()`.
   - In `move()`: compute ray offset from `role == "anya"` (`Vector3.UP * 0.5`) instead of `pos.y < .1`.

---

### Pillar 3: Unified Actor Lifecycle, Incapacitation & Prompt Contracts
*Addresses: `BUG-22`, `BUG-34`, `BUG-38`, `BUG-42` (`resident_busy`), `BUG-54`.*

**Files**: `game/hold.gd`, `game/vitality.gd`, `game/atrium.gd`, `game/station_terminal.gd`, `game/touch.gd`, `game/residents.gd`, `game/fieldwork.gd`, `game/resident_encounter.gd`, `game/station_directory.gd`, `game/world_prompt.gd`

1. **Pilot reset contract**:
   - Add `reset_posture_and_traversal()` in `game/hold.gd` resetting `climb_face = null`, `path.clear()`, `low = false`, `sliding = false`, `vault = 0.0`, `consume_jump = false`, `floor_grace = 0.0`, `jump_buffer = 0.0`, `pilot.motion_mode = MOTION_MODE_GROUNDED`, `posture.shape.height = 1.84` (matching existing `hold.gd` standing height), `posture.position.y = 0.92`, `head.position.y = 1.58`.
   - Call `game.reset_posture_and_traversal()` from `vitality.gd:_respawn_pilot()` and `atrium.gd:arrive()`.
2. **Medkit contract**:
   - Add `use_medkit() -> bool` on `game/atrium.gd` validating `not vitality.down(pilot) and medkits > 0 and vitality.health(pilot) < vitality.MAX_HEALTH`, decrementing `medkits`, healing `50.0`, recording journal note, playing SFX + `info()`.
   - Route both `station_terminal.gd:first_aid()` and `touch.gd:execute_wheel(4)` through `game.use_medkit()`.
3. **Incapacitation & narrative-mode contracts**:
   - In `residents.gd:_physics_process()`: always step `phys[0..2]` before returning for `encounter` or `field`, and abort `encounter`/`field` if a participant is incapacitated or airborne.
   - In `fieldwork.gd:opportunity()` and `resident_encounter.gd:toggle()`: guard on `not r.anya_guiding and not r.anya_returning` and `not r.incapacitated(...)`; clear `r.pip_route` in `resident_encounter.gd:stop()`.
   - In `residents.gd`: guard `probe_ambient()` and escort/task loops against `incapacitated(...)`, aborting escorts if the guide goes down.
   - In `station_directory.gd`: report `"incapacitated"` in `_pip_status()`, `_anya_status()`, `_skitter_status()`, and `describe_live_state()` when `r.incapacitated(actor)` is true.
4. **Prompt contract**:
   - In `world_prompt.gd:resident_busy()`: stop returning `true` for `r.guiding or r.anya_guiding` so players can open/unseal doors and pick up supplies during escorts (keep blocking during `talking >= 0`, `chat.visible`, `remote >= 0`, `encounter`, `field`, or active resident action choices).

---

### Pillar 4: AI Agent, Radio Authority & Persistence Hygiene
*Addresses: `BUG-36`, `BUG-52`, `BUG-53`, `BUG-55`, `BUG-57`.*

**Files**: `game/agent_bridge.gd`, `game/station_chat.gd`, `game/station_directory.gd`, `game/residents.gd`, `game/api_settings.gd`, `game/supplies.gd`

1. **Shared plan description**:
   - Reuse `station_chat.gd:current_plan_text()` (or promote to `residents.gd`/`station_directory.gd`) from `agent_bridge.gd:ask()` so the Node backend receives accurate `pip_target_id` and Anya escort/wait-gravity state.
2. **Radio boundary**:
   - When `r.remote >= 0`, refuse physical actions (`assign_pip`, `lead_to`, `observe`) in both `station_chat.gd` and `agent_bridge.gd`, and include `"via radio (remote)"` in `station_directory.gd:describe_live_state()`.
3. **Clean cancellation**:
   - Clear `anya_task = ""` and `anya_wait_gravity = -1` in both `residents.gd:cancel()` and `agent_bridge.gd:leave()`.
4. **Live memory clearing**:
   - In `api_settings.gd:clear_memories()`: call `clear_memory()` on the live `residents.chat.jev` instance when available (falling back to a fresh `jev_agent.gd` only when residents aren't loaded).
5. **Persistence schema parity**:
   - In `supplies.gd:valid()`: validate `"lab_supply"` with the same schema checks as `"med_bay"` and `"cargo_armory"` (keeping older saves without `"lab_supply"` valid).

---

### Phase 1 Verification Plan

1. **Existing headless suite** via `/Users/deepak/Applications/Godot.app/Contents/MacOS/Godot --headless --fixed-fps 90 --path game --script res://tests/<test>.gd`:
   - `routes_test.gd`, `vitality_test.gd`, `supplies_test.gd`, `breach_test.gd`, `intruder_test.gd`, `residents_test.gd`, `fieldwork_test.gd`, `encounter_test.gd`, `agents_test.gd`, `pip_agent_test.gd`, `terminal_test.gd`, `traversal_test.gd`.
   Use the full `--script` flag so the startup menu does not pause the simulation. Append `-- --touch` for supplies and terminal tests. For the three bridge scenarios, run `npm test`, `ENCOUNTER=1 npm test` and `FIELDWORK=1 npm test` from `agents/`. These commands launch the local WebSocket fixture and Godot together.

2. **Regression tests** in `game/tests/routing_design_test.gd`, `game/tests/combat_design_test.gd` and `game/tests/integration_design_test.gd` covering:
   - Door-aware `residents.route_to(...)`, empty result when all Lab routes are sealed, and Pip return route not double-applying `+1.35 m`.
   - `sound_attenuation()` returning `1.0` across open `upper_passage <-> lab` and open `atrium -> corridor -> lab`, and `0.35` across a closed door.
   - Zero-G East Wing resident physics not clamping `x` back to `17.5`.
   - Breach `player_shot()` / `check_prop_impacts()` Atrium-local direction conversion, closest-hit order when resident stands behind alien, and bolt survival at `x = 40`.
   - `reset_posture_and_traversal()` clearing crouch/climb/vault on respawn, `use_medkit()` rejecting downed/full/empty states, `world_prompt` visible while guiding, and `supplies.valid()` rejecting malformed `lab_supply`.
   - Remote radio (`r.remote >= 0`) refusing physical escorts, and `clear_memories()` clearing live `jev.memory` in RAM.

---

## Phase 2 — Standalone Bug-Fix Backlog (Grouped by Slice)

Small, independently testable follow-up slices covering the remaining open bugs in `bug-ledger-2026-12-29.md`:

### Slice 2A: Touch, HUD & Desktop Input Parity
*Bugs: `BUG-35`, `BUG-37`, `BUG-40`, `BUG-41`, `BUG-42` (mouse click), `BUG-50`, `BUG-51`.*
- Store explicit `touch_ui` reference in `lab.gd`/`atrium.gd` instead of `get_child(-1)`.
- Call `touch_ui.release_all()` in `api_settings.open()`, `residents.chat.begin()`, and `touch.gd:_exit_tree()`; reset `touch_ui.mode` in `show_recovery()`; clear `latched` when `game.low` or `game.climb_face`.
- Align `MORE` button target and `"MORE → Actions"` hints; add a fallback terminal trigger when minimap is hidden; adjust narrow-viewport button anchoring (<1050 px).
- Move Garden Keepers loop outside `if game.residents:` in `health_hud.gd`.
- Allow desktop click on `world_prompt.gd` when mouse is visible; add desktop medkit hotkey; add Zero-G `KEY_B` detach kick/`info()`; restore previous camera mode on `KEY_O` exit; guard `suit.gd` GLB load; stop `reload()` from affecting Scanner or climbing hands.

### Slice 2B: Traversal, Vitality & Supplies Polish
*Bugs: `BUG-39`, `BUG-43`, `BUG-44`, `BUG-45`, `BUG-46`, `BUG-47`, `BUG-48`, `BUG-49`.*
- Allow Zero-G `Q` grip on station `StaticBody3D` walls (not only `hull`).
- Unblock Zero-G upward thrust in `can_jump()` when crouched; block `reload()`/`equip()` when `hands_busy()`.
- Reset `peak_fall_speed` on climb/vault entry; handle Zero-G mag-boot fall damage; add mass/prop-speed check to `_body_entered()`.
- Preserve leftover rounds on partial supply drop pickup; add LOS check to auto-pickup; use `lockers[id].title` for `lab_supply` messages; persist held supply drops (or mark drops ungrabbable); unify manual save slot key across `atrium.tscn`/`hold.tscn`.

### Slice 2C: Inhabitant Physics, Animation & Minimap Polish
*Bugs: `BUG-08` (Pip trail), `BUG-23`, `BUG-25`, `BUG-26`, `BUG-27`, `BUG-28`, `BUG-29`, `BUG-30`, `BUG-31`, `BUG-32`, `BUG-33`.*
- Scale/pan compact minimap (`station_map.gd`) to include the East Wing.
- Tighten `resident_physics.gd` `walkable` surface filter, add downward ray/gravity in `RECOVERING`, and apply wall collision *before* horizontal `slide`.
- Add downed visual pose for Pip (`pip_body.gd`/`residents.gd`); guard `react_to_attack()` return-trail animation per actor index; pass explicit speaker index `1` for Anya's arrival/cancel voice lines.
- Save/reset `skitter_drives.gd` `previous`/`speeds` and clamp away from planter bench; clamp keeper breach flee to lane; validate keeper `task` keys and refresh visuals on restore; remove dead Zero-G bead arc; null-check GLB loads; exclude downed actors from `station_doors._someone_near()`; collide-check `fieldwork.measure()`.

### Slice 2D: Combat Edge Cases & Telemetry Normalization
*Bugs: `BUG-03` (nav), `BUG-12`, `BUG-13`, `BUG-14`, `BUG-15`, `BUG-16`, `BUG-09`.*
- Add simple doorway-hub navigation for `intruder_mind.gd` into East Corridor / Lab.
- Reset `prev_target_pos` on target loss; shrink crouched pilot hit sphere; check `not actor_down(ai.target)` in `breach.update()`; call `on_damaged()` from Pip's `respond()`; include `game.cargo` in `check_prop_impacts()`; clear active `guiding`/`anya_guiding` on `toggle_breach()`.
- Check `actor_down(other)` in `threat_response.companion()`; switch bolt/companion LOS rays to layer `1` (world only).
- Use `maxf()` in `disposition.scare()`; move Keeper dispositions out of `residents.dispositions`.
- Normalize `breach_recorder.gd` to world-space `[x, y, z]` arrays across all event types, log Keeper `phys.mode` accurately, report real actor activities, suppress flush/stdout on `"intruder_decision"`, and add missing combat/door/encounter events.

### Slice 2E: AI Provider, Validation & Audio Parity
*Bugs: `BUG-56`, `BUG-58`, `BUG-59`, `BUG-60`, `BUG-61`, `BUG-62`, `BUG-63`, `BUG-64`, `BUG-65`, `BUG-66`.*
- Enable tools, live state, neighborhood, memory, and sample analysis for OpenAI (`provider == 1`) with clean capability flags.
- Harmonize `lead_to` validation (`when_gravity: null/""` + reject unknown keys) and validate default `"gallery"` against `allowed_targets` in `pip_agent.gd`.
- Align standalone vs. bridge: gravity check on Anya text/sample replies, surface Anya HTTP errors, store visitor questions in `recent` memory regardless of Jev status, add HTTP 400 reasoning retry in `finish_ambient()`, separate Jev triage budget from spoken-turn `callLimit`, add `.catch(() => ({}))` in `agents/runtime.ts:infer()`, and skip Ollama when `"Offline"` is selected on macOS.
- Guard `api_settings.gd:receive()` with `source != fetch`; null-guard nested JSON dicts in `model_catalog.gd:parse()`; add timeout or async handling for macOS Keychain `pipe.get_line()`.
- Route TTS through a dedicated `"Voice"` bus with volume control, duck `"Station"`/`"Breathing"`/SFX during TTS and mic capture, add cancellation tokens to `tools/voice_worker.py`, guard missing `.bytes` loops and `has_node("WindowGarden")` in `station_sound.gd`.

---

## Re-Plan Triggers (for future execution)

Before implementing Phase 1, confirm:
1. Whether any existing tests intentionally assert Atrium-only bolt expiry (`end.length() >= 40`) or hidden `world_prompt` during escorts.
2. Whether `HUBS`/`EDGES` adjustments in `station_directory.gd` affect hardcoded hub indices in `routes_test.gd` or `pip_scenarios_test.gd`.
3. Whether `atrium_shot()` / `breach.player_shot()` collision-layer masks need tuning between layer-2 `StaticBody3D` aliens and `lab.gd` hit rays.
