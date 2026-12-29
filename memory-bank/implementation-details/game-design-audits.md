# Game Design & Logic Audits (`META-1`)

*Established: 2026-12-29 19:57:34 GMT+5:30*

This document defines the recurring, read-only audit process tracked under **`META-1`** (*Periodic game design and logic audits*). Its purpose is to catch cross-module architectural drift, coordinate-frame bugs, stale invariants, and runtime parity gaps before they compound across roadmap releases.

---

## 1. Purpose & Scope

- **Scope:** `game/*.gd`, `game/*.tscn`, `agents/*.ts` (`agents/server.ts`, `agents/runtime.ts`), and companion design docs under `memory-bank/`.
- **Strict read-only rule:** An audit pass **never** edits gameplay code or mixes fixes into the review. It produces verified evidence, architectural themes, and a phased remediation plan; fixes execute under a dedicated remediation task (e.g., `T21g`) after user go-ahead.
- **Keep `META-1` ongoing:** `META-1` stays `in_progress` as the permanent umbrella task for periodic audits. Individual remediation waves spawn or link concrete tasks.

---

## 2. Cadence & Triggers

Run a full audit when any of the following holds:
1. After a multi-milestone feature wave (typically every **2–3 roadmap iterations**, or any major spatial, AI, combat, or audio expansion).
2. Before a stabilization release or major asset/architecture swap.
3. After device playtests (e.g., OnePlus Nord 4) expose cross-module regressions that point to broken invariants rather than isolated typos.

---

## 3. Four-Track Audit Methodology

Split each audit into four parallel or sequential read-only tracks:

1. **Track 1 — Player Controller, Supplies, Vitality, UI & Saves**
   - Movement/Zero-G/grip/climb boundaries, weapon slots, finite ammo/reload/drops, vitality/incapacitation/recovery, HUD/touch overlay, and checkpoint/autosave backward compatibility.
2. **Track 2 — Encounters, Combat, Intruder AI, Threat Response & Telemetry**
   - Raycast/projectile range and hit ordering, impulse and knockback math, alien perception and archetype tactics, resident threat reactions/dispositions, and `breach_recorder.gd` telemetry consistency.
3. **Track 3 — Station World, Routing, Inhabitants, Physics, Garden & Fieldwork**
   - Canonical room/door/acoustic graph, Dijkstra routing and hover offsets, room bounds and elevation ceilings, gravity/shot physics, Window Garden water conservation, and autonomous routines.
4. **Track 4 — AI Agents, Chat, Voice, Audio & Runtime Parity**
   - `station_chat.gd`, `agent_bridge.gd`, `jev_agent.gd`, voice synthesis pipelines, categorized audio, and parity between standalone Android execution and the optional Mac WebSocket bridge (`agents/`).

---

## 4. Recurring Invariants & Seams Checklist

Check these high-risk seams in every audit:
- **Unified spatial & acoustic graph:** Room bounds, projectile lifetime bounds, minimap framing, door sealing, sound attenuation, and route planning all derive from `station_rooms.gd`, `station_doors.gd`, and `station_directory.gd`—no stale Atrium-only or Cargo-Bay-only literals.
- **Coordinate-frame discipline (`DOCK` boundary):** `atrium.gd` attaches the Atrium, residents, and East Wing under `DOCK` (180° Y-rotation + 29 m Z offset). External boundaries and telemetry must agree on world space, internal local helpers must convert positions and directions explicitly on entry, and routing goals must stay strictly floor-level (hover offsets applied at motion/render time only).
- **Actor lifecycle & preserved runtime invariants:** Incapacitation/recovery respects current gravity (including Zero G), shot/hit detection covers full character geometry across poses, and core scene invariants remain intact unless deliberately migrated:
  - `lab.get_child(-1) == touch_ui`
  - `cargo.size() == 7`
  - `props.size() == 5`
  - `equipment.get_children()` contains only `MeshInstance3D` nodes
  - Backward compatibility with prior station/manual save versions
- **Standalone Android vs. Mac bridge parity:** Provider routing, live-state grounding (including HP/threat facts), voice fallback, and audio preferences stay coherent across both execution paths.

---

## 5. Standard Deliverables per Audit

Each audit writes a **dated triad** under `memory-bank/implementation-details/` and logs the pass on `META-1`:

1. `design-audit-YYYY-MM-DD.md` — Executive summary and overarching architectural/design themes.
2. `bug-ledger-YYYY-MM-DD.md` — Verified line-level defects (`BUG-XX`), severities (`Critical`, `High`, `Medium`, `Low`), reproduction/impact notes, and mapping to structural pillars or standalone slices.
3. `refactor-plan-YYYY-MM-DD.md` — Phased remediation plan (structural refactoring pillars, standalone fix slices, and integration test targets).
4. **Remediation handoff:** Create or link a dedicated execution task (e.g., `T21g`) referencing the triad, and append a row to the Audit History table below.

---

## 6. Audit History

| Date | Target Build / Range | Findings Summary | Remediation Task | Artifacts |
|---|---|---|---|---|
| 2026-12-29 | Asterion `0.8.2–0.8.5` (build `25`) | 5 architectural themes; **66 verified bugs** (`3` Critical, `25` High, `30` Medium, `8` Low); Phase 1 (4 pillars) + Phase 2 (`2A–2E`) | `T21g` | [design-audit-2026-12-29.md](design-audit-2026-12-29.md), [bug-ledger-2026-12-29.md](bug-ledger-2026-12-29.md), [refactor-plan-2026-12-29.md](refactor-plan-2026-12-29.md) |
