# Unified Game-Wide Physics Plan (T27)

*Date: 2027-01-01 | Status: `T27a` and `T27c` completed, `T27b` reopened (`T27d`–`T27e` pending)*

## 1. Goal & Core Principle

Every physical body in Periapsis—living or dead, human, robot, creature, cargo, prop, exoskeleton, and pilot—should obey one **Jolt Physics** solver (90 Hz) and one `MaterialBody` contract (mass, inertia, collisions, gravity, and Newton's-3rd-law momentum exchange), differing only by active actuator/muscle authority $u \in [0, 1]$. Desktop-grade physical parity is the canonical target; OnePlus Nord 4 scaling uses Physical LOD rather than kinematic puppets.

Tracked under top-level task **`T27`** (`T27a`–`T27e`), building on `T12d`, `T12f`, `T10e`, `T13c`, `T20`, and `T23g`.

## 2. Current 4-Regime Audit (Post-`ccbdf3c`)

1. **Native Jolt `RigidBody3D` bodies** (`cargo`, `dynamic_props`, `props`, `supplies`, Dynamics Chamber specimens) — real Jolt dynamics, still split across collision Layer 1 and Layer 4 (`atrium.gd:add_prop`, `supplies.gd:spawn_drop`).
2. **Kinematic `HitProxy` puppets** (`residents.gd`: Pip, Anya, juvenile skitter, 3 crew variants; `garden_keepers.gd`: Dew, Moss) — `Node3D`s teleported by `resident_physics.gd` raycast integration with Layer-4 `StaticBody3D` capsules (`mask = 0`), coupled to crates via approximate 1-shot velocity rewrites (`step_world_coupling`) and teleport-lerped `held_resident` grabs (`hold.gd`).
3. **Un-simulated `StaticBody3D` Layer-2 entities** — `breach.gd` attackers (ignore gravity, fake linear `vel` bounce), `drill.gd` drones (not registered in `MaterialBody`), and the exoskeleton in `hold.gd` (static when parked, massless when piloted).
4. **Infinite-mass `CharacterBody3D` pilot** (`lab.gd`) — passes through Layer-4 actors/props, pushes `RigidBody3D`s one-way without receiving momentum back, and has no angular recoil.

## 3. Verified Parity Bug Ledger (2027-01-01)

| Defect | Location / Symbol | Impact | Phase |
|---|---|---|---|
| Wrong vitality method | `game/material_body.gd` (`step_world_coupling`) calls `vitality.has_method("hurt")`; `hurt` is a signal in `game/vitality.gd` (method is `damage()`) | Crate impacts on residents and keepers deal 0 damage | `T27a` |
| Missing local-frame transform | `game/residents.gd` (`apply_world_impulse`) passes world-space impulse & hit offset into `ResidentPhysics` without `global_basis.inverse()` (unlike `garden_keepers.gd`) | Under `DOCK`, impulses shove Atrium residents along the wrong world axis | `T27a` |
| Conflicting mass & shot tables | Pip/Anya/Skitter are `[95, 62, 18]` kg in `residents.gd` vs `[85, 65, 8]` kg in `atrium.gd`; rifle/pistol apply `8/4 N·s` to `RigidBody3D`s (`lab.gd`) vs `20/12 N·s` to residents (`atrium.gd`) | Inconsistent knockback across actor vs rigid bodies | `T27a` |
| Throw recoil mismatch | Throwing `ActiveHumanoid` (`320 N·s`, `lab.gd`) or `held_resident` (`max(160, 3.8m)`, `hold.gd`) only recoils pilot by `55 N·s` | Violates Newton's 3rd law | `T27a` / `T27e` |
| Crew, prop & layer gaps | `crew_actors` (`crew_engineer`, `crew_security`, `crew_scientist`) omitted from `vitality.gd` and `atrium.gd` shot hit volumes; `vitality.gd` hooks `body_entered` only on `cargo + props` (missing `dynamic_props`, `supplies`, chamber bodies); `drill.gd` absent from `MaterialBody`; Layer-4 `HitProxy` ghosts through pilot; dead helpers (`_sync_body_gravity`, `_spawn_capsule_part`, `_add_6dof_joint`) remain in `physics_chamber.gd` | Incomplete damage, collision, and simulation coverage | `T27a` / `T27c` |
| `ActiveHumanoid` stiffness & floatiness | `game/active_humanoid.gd`: skyhook pelvis forces + `932 N·m` world-space upright torques; explicit forward-Euler PD needing `angular_damp = 10.0 * u` and `0.06×` twist damping; hand-coded `sin()` Euler targets replacing CC0 mocap clips; unused cached `_clav_l_rest`/`_clav_r_rest` | Rigid, damped marionette feel and shoulder stretching | `T27b` |

## 4. Target Architecture

### Single-Solver `MaterialBody` Contract (`T27a`)
- Maintain one authoritative per-body registry for mass, kind, collision layers, weapon impulse, throw recoil, and impact damage.
- Centralize `vitality.damage()` subscription on `GROUP_RIGID` and remove duplicate mass/impulse tables across `atrium.gd`, `residents.gd`, and `lab.gd`.
- Enforce exact Newton's-3rd-law throw recoil ($\Delta\mathbf v_{\text{pilot}} = -\mathbf J / m_{\text{pilot}}$; $m_{\text{pilot}} = 100\text{ kg}$ bare, $\sim 260\text{ kg}$ in exoskeleton).
- Unify solid bodies onto shared collision layers; move AI LOS and camera clearance onto dedicated probe masks/exclusions instead of segregating solid actors/props on Layer 4.

### Three Native `RigidBody3D` Archetypes (`T27b`–`T27c`)
- **Archetype A — Passive, Thruster & Tracked Rigid Bodies:** Cargo, props, supply drops, `WelderBot`; convert `drill.gd` drones and `breach.gd` attackers from `StaticBody3D` to `RigidBody3D` using RCS thruster/attitude controllers scaled by $u \in [0, 1]$ (sputter, fall in 1G, drift in 0G when disabled); convert Pip to a ~90 kg `RigidBody3D` with deck traction forces and real lift thrusters on stairs.
- **Archetype B — Multi-Leg Ground-Reaction Creatures:** `Skitter`, `Dew`, `Moss`, and `organic_hunter` (`T13c`) as 1–3 segment native `RigidBody3D`s driven by 6 virtual-leg spring-damper foot contacts clamped to the friction cone ($\|\mathbf F_{t,i}\| \le \mu F_{n,i}$, $F_{n,i} \ge 0$). Apply $-\mathbf F_i$ to dynamic bodies underfoot and feed exact world footholds into `skitter_body.gd` leg IK. At $u = 0$ or Zero G, leg forces vanish and the body tumbles like any 16–18 kg mass.
- **Archetype C — Articulated Active-Muscle Humanoids:** Upgrade `active_humanoid.gd` for `Anya` and the 3 crew variants:
  1. Replace skyhook forces and arbitrary `stun_timer` impulse cliffs with foot-contact-gated Ground-Reaction Forces and Capture-Point catch-stepping ($\mathbf x_{\text{CP}} = \mathbf x_{\text{CoM}} + \dot{\mathbf x}_{\text{CoM}} / \sqrt{g/h}$).
  2. Move joint tracking onto Jolt implicit angular motors/springs (or inertia-tensor-scaled drives) so `angular_damp` drops from `10.0` to `0.15–0.4`.
  3. Track existing MPFB2 CC0 mocap `AnimationPlayer` clips (`Idle`/`Walk`/`Talk`/`Float`) as reference poses plus procedural gaze/flinch/catch-step overlays and `clavicle_l`/`clavicle_r` sync.
  4. `vitality.down` simply sets $u = 0$ so incapacitation collapses naturally on geometry.

### Physical LOD for Mobile Scaling (`T27d`)
- **Tier 0 (Full Articulated):** 16-body / 15-joint rig for close-range, combat, grabbed, Zero-G, high-impulse hit, incapacitated, or Dynamics Chamber humanoids.
- **Tier 1 (Single-Body Active Capsule `RigidBody3D`):** Distant calm humanoids run a single upright `RigidBody3D` capsule with identical mass, Jolt collisions, gravity, and momentum exchange (no `StaticBody3D` `HitProxy`). Promote seamlessly to Tier 0 while preserving linear and angular momentum.

### Pilot & Exoskeleton Parity (`T27e`)
- Assign explicit dynamic mass (`100 kg` bare / `~260 kg` in exoskeleton) and add bidirectional reduced-mass collision impulse exchange between `pilot` and `RigidBody3D`s.
- Convert the parked exoskeleton into a real `RigidBody3D` (`~160 kg`, mag-clamped on dock) and optionally add Zero-G angular recoil. Optional later graduation of the pilot capsule + active arms stays scoped with `T10d`/`T10e`.

## 5. Phased Rollout & Verification Gates

| Subtask | Scope | Key Verification Gate | Status |
|---|---|---|---|
| `T27a` | `MaterialBody` single-source contract, `vitality.damage`, local-space impulses, crew wiring, solid layers, dead helper cleanup | Updated headless physics/vitality/chamber tests (`physics_chamber_test.gd` + full suite) | Completed (`0fad8c0`) |
| `T27b` | `ActiveHumanoid` v2 (GRF + Capture-Point, implicit Jolt drives, CC0 mocap tracking, clavicles) & 6-leg GRF `ActiveSkitter` in Dynamics Chamber | Headless assertions + Mac Metal & Nord 4 visual/feel inspection | The 12 cm lift regression verifies zero support until contact. Visual movement comparison with atrium residents remains open. Preserve the [deliberate zero-G launch](physics.md). |
| `T27c` | Graduate `drill.gd`, `breach.gd`, `Pip`, skitters/keepers, `Anya`, and crew onto native Jolt `RigidBody3D`s (`game/physics_actor.gd`); preserve 53-bone CC0 mocap; fix `ActiveHumanoid` inverted 6DOF limits/`WAVE`/`GUARD`/Zero-G; retire `resident_physics.gd`, `HitProxy`, `step_world_coupling`, `held_resident`; add whole-station 3-floor `StationNav`, `&"autonomous_actor"` door-opening group, and `PhysicsActor.follow_goal_world` | **20/20** headless suites (`physics_chamber_test.gd` **87/87** incl. Tests 15 & 16) + **11+6** Mac Metal visual QA frames + OnePlus Nord 4 playtest confirmed | Completed (`38c8d6b` + `948230f`, 2027-01-01) |
| `T27d` | Momentum-preserving Tier-0/Tier-1 `RigidBody3D` Physical LOD (and `organic_hunter` `T13c` hookup) | Nord 4 `perf_bench.gd` CPU frame pacing check under full population | Pending |
| `T27e` | Two-way pilot collision impulse exchange, exoskeleton mass (`~260 kg`), `RigidBody3D` parked exo, optional 0G angular recoil | Headless lab/hold/exo momentum checks + Nord 4 feel check | Pending |
