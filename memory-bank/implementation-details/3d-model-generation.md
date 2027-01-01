# 3D model generation (Blender + cheap LLMs + MPFB2)

Research, local hardware limits, verified prototypes, and workflow playbook for generating and animating game-ready 3D assets on the development Mac using **Blender 4.5.3 LTS**, **MPFB2**, **Rigify**, and **relatively cheap cloud LLMs** (Helium, Luna, DeepSeek).

Cross-references: [asset pipeline](asset-pipeline.md), [inhabitants](inhabitants.md), [tech context](../techContext.md).

## 1. Local Hardware Envelope (Verified 2026-12-29)

| Resource | Measured | Practical Impact |
|---|---|---|
| Chip / GPU | Apple M2 (8 CPU cores, 10 GPU cores, Metal 4) | Fast headless EEVEE renders (`<1s`/frame after shader warmup) |
| Unified memory | **8 GB** | Leaves minimal headroom if running Ollama alongside Blender baking/rendering |
| Storage | 460 GiB total, **51–61 GiB free** | Avoid large local ML 3D checkpoints and ComfyUI caches |
| OS | macOS 26.7.3 (`25G342`) | Native arm64 Blender & Godot |
| Blender | **4.5.3 LTS** (`/Applications/Blender.app/Contents/MacOS/Blender`) | Includes bundled `rigify` (`addons_core/rigify`) |
| Tooling | `uv`, `node` v22.22.0, `ollama`, `docker`, `ffmpeg` (Homebrew), `miniconda3` | Supports `uvx` MCP bridges and automated MP4/GIF/contact-sheet encoding |
| Local Ollama | `Qwen3.5-4B` Q4_K_M (`3.1 GB`), `my-ai:latest` (`3.1 GB`), `nomic-embed-text` (`274 MB`) | Usable standalone for tiny `bpy` edits, **not** concurrently with heavy Blender jobs |

**Boundary conclusion:**
- **Run locally:** Blender 4.5.3 LTS procedural `bpy`/`bmesh`/Geometry Nodes, MPFB2 + Rigify, EEVEE multi-view rendering, PBR baking (`1K–2K`), Instant Meshes, and `ffmpeg` preview encoding.
- **Offload to cheap cloud LLMs:** Planning, JSON spec generation, modular `bpy` code generation, traceback repair, and multi-view VLM render critique.
- **Do not run locally on 8 GB M2:** **TRELLIS / TRELLIS.2** and **Hunyuan3D-2.1** (require `16–24 GB` VRAM/unified memory plus tens of GB of weights). **TripoSR** is technically borderline (`~8 GB`) but produces weaker geometry and eats disk with PyTorch/weights.

## 2. Installed Local Character Stack

| Component | Version / ID | Location | Size |
|---|---|---|---|
| **MPFB2** | `bl_ext.blender_org.mpfb` (build `20261010`) | `~/Library/Application Support/Blender/4.5/extensions/blender_org/mpfb` | `83M` |
| **MPFB2 CC0 system assets** | `makehuman_system_assets_cc0.zip` (temp zip deleted) | `~/Library/Application Support/Blender/4.5/extensions/.user/blender_org/mpfb/data` | `286M` |
| **MPFB2 config** | Log levels template | `~/Library/Application Support/Blender/4.5/mpfb` | `24K` |
| **Rigify** | Bundled with Blender 4.5.3 LTS | `/Applications/Blender.app/Contents/Resources/4.5/scripts/addons_core/rigify` | bundled |

`makehuman_system_assets_cc0` includes CC0: eyes + eye colors, 12 eyebrows, 4 eyelashes, 6 teeth, tongue, 10 hairstyles (`afro01`, `bob01/02`, `braid01`, `long01`, `ponytail01`, `short01–04`), 20 outfits/hats (`female_casualsuit01/02`, `female_elegantsuit01`, `female_sportsuit01`, `male_casualsuit01–04`, fedoras), and 23 skins.

Additional CC0 packs are hosted at `https://files1.makehumancommunity.org/asset_packs/`:
- `hair01/hair01_cc0.zip` (`~217 MB`)
- `skins01/skins01_cc0.zip` (`~99 MB`)
- Also indexed: `shoes01–03/`, `shirts01–03/`, `pants01–03/`, `suits01–05/`, `gloves01/`, `glasses01–02/`, `hats01–04/`, `equipment01–03/`, `poses01–05/`

*Install API:* `AssetService.fix_and_extract_asset_pack_zip(zip_path, LocationService.get_user_data())` followed by `AssetService.update_all_asset_lists()` and `AssetService.rescan_pack_metadata()`.

## 3. Cheap-LLM + Blender Workflow

Cheap/fast LLMs fail when asked to emit raw vertex arrays or single-shot hero meshes. The reliable workflow splits work by model strength and uses a closed visual feedback loop:

1. **Division of labor:**
   - **DeepSeek / fast coder tier (The Scripter):** Modular `bpy`/`bmesh` scripts, Geometry Node and Shader Node wiring, modifier stacks (Bevel, Weighted Normal, Subsurf), UV/bake automation, and rapid traceback-fixing loops.
   - **Helium / Luna / multimodal fast tier (The Director & Critic):** Converting design notes or reference images into a **structured JSON spec** (metric dimensions, part hierarchy, pivot rules, poly budget, PBR zones) and critiquing multi-view EEVEE renders.
   - Keep generator scripts split into small functions (`create_torso()`, `add_bevels()`, `build_materials()`) so a critique patch only rewrites the affected function.
2. **Closed-loop visual critique:**
   1. Generate or patch modular `bpy` script.
   2. Execute headlessly: `/Applications/Blender.app/Contents/MacOS/Blender -b --python-exit-code 1 -P <script>.py` (note: omit `--factory-startup` when using installed user extensions like `mpfb`).
   3. On traceback, feed only the error back to the coder model to patch.
   4. Render 4–6 fast **EEVEE** (`BLENDER_EEVEE_NEXT`) orbit angles at `480–640 px` (not Cycles) — `~0.6–1.1s` per extra angle on M2.
   5. Pass renders (or a 2×2 contact sheet) to the VLM critic expecting structured JSON (`{"is_approved": bool, "feedback": "..."}`).
   6. Reserve **Cycles** for final beauty stills only after geometry and poses pass.
3. **Optional live bridge:** `ahujasid/mcp-for-blender` (`uvx blender-mcp`, local TCP port `9876`) exposes scene inspection, script execution, Poly Haven assets, and viewport snapshots directly to MCP clients without touching the 8 GB RAM budget with local LLM weights.

### Asset-Type Routing

| Asset Type | Best Generator | Retopo / Prep | Rig / Materials |
|---|---|---|---|
| Hard-surface props, crates, panels, corridors | LLM-authored `bpy`/`bmesh` + Geometry Nodes + Bevel / Weighted Normal | Applied transforms, separate box/`UCX_` collision | Procedural PBR nodes baked to `1K–2K` maps |
| Articulated robots / sci-fi rigs | LLM-authored `bpy` with explicit parented pivots (e.g., `tools/skitter.py`, `tools/anya.py`) | Keep moving parts separate; origin at pivot | Procedural PBR + roughness/metallic variation |
| Human / crew characters | **MPFB2** parametric mesh + CC0 system assets (ARKit face shape keys supported) | Optional `Decimate` / **Instant Meshes** (free) / **QuadRemesher** (paid) | **Rigify** (authoring) or **`game_engine`** (53-bone runtime); `skin_type="GAMEENGINE"` |
| Organic props, alien flora, irregular silhouettes | Off-device Image-to-3D (**TRELLIS.2**, **Hunyuan3D-2.1**, or light **TripoSR**) | Headless Blender: remove doubles, fill holes, Decimate / **QuadriFlow**, smart UV unwrap | Bake high-poly AI albedo/normal/roughness/metallic onto clean low-poly UVs + LOD1/LOD2 |

### Non-Negotiable LLM Prompt Guardrails

Include these constraints in every `bpy` generation prompt:
- Real-world metric scale (`1 unit = 1 m`); apply transforms (`transform_apply(location=False, rotation=True, scale=True)` or full bake per asset convention).
- Recalculate outward normals; remove doubles and loose geometry.
- Deterministic origin placement: soles/pads at ground `Y = 0` in Godot (`z = 0` in Blender), forward `+Z` in Godot (`-Y` in Blender).
- Explicit naming conventions and preserved joint hierarchies for articulated rigs.
- Automatic UV unwrap (`smart_project` with island margin) and baked PBR maps (Albedo, Normal, Roughness, Metallic) before glTF/Godot export rather than leaving Blender-only procedural shader nodes unbaked.
- Always use `MPFB2`'s `RigService.generate_rigify_rig(...)` (not raw Rigify generate) so eyes, hair, and clothes stay properly bound.

## 4. Verified Local Prototypes & Benchmarks

Session disk total across MPFB2 + assets + demos: **`461 MB`** (`~38M` of `*.blend1` backups and `art/mpfb_anim/frames/` are disposable intermediates).

### `tools/mpfb_test.py` — Static Detailed Human + Rigify
- Run: `/Applications/Blender.app/Contents/MacOS/Blender -b -P tools/mpfb_test.py`
- Config: `scale=0.1`, `feet_on_ground=True`, `rigify.human` (`MPFB_Rig`, `930` bones; `export_def_bones=True`), `young_asian_female` (`skin_type="GAMEENGINE"`, `material_instances=False`), `low-poly` eyes, `eyebrow002`, `eyelashes01`, `teeth_base`, `bob02` hair, `female_sportsuit01`.
- Outputs: `art/mpfb_test/mpfb_test.blend` (`14M`), `mpfb_test.glb` (`12M`), 5 EEVEE `640×640` renders (`front`, `right`, `back`, `three_quarter`, `portrait`).
- Measured (8 GB M2): **`17s` total** (`0.81s` GLB export, `~0.8–1.1s`/angle after first shader compile), **`209 MB` peak RAM**, `1.607 m` tall, `7` parts, `26,946` verts, `25,254` faces.

### `tools/mpfb_animate_demo.py` — 53-Bone `game_engine` Rig + `Idle` & `Wave`
- Run: `/Applications/Blender.app/Contents/MacOS/Blender -b --python-exit-code 1 -P tools/mpfb_animate_demo.py`
- Config: MPFB2 `game_engine` rig (`53` standard humanoid bones: `Root`, `pelvis`, `spine_01..03`, `neck_01`, `head`, `clavicle_l/r`, `upperarm_l/r`, `lowerarm_l/r`, `hand_l/r`, `thigh_l/r`, `calf_l/r`, `foot_l/r`, `ball_l/r`, full fingers), `ponytail01` (keeps both eyes unobstructed).
- Outputs: `art/mpfb_anim/mpfb_anim.blend` (`10M`), `mpfb_anim.glb` (`13M`, both `Idle` and `Wave` NLA tracks, `export_force_sampling=True`), `frames/wave_0001..0060.png` (`15M`), `wave.mp4` (`24K` H.264), `wave.gif` (`354K`), `wave_contact_sheet.png` (`477K`, frames 1/16/26/36).
- Measured (8 GB M2): **`27s` total**, **`182 MB` peak RAM** across full build, GLB export, and 60 EEVEE `480×480` frames.
- **Twist bug & fix (important pattern for procedural `bpy` animation):**
  - Initial stacked Euler rotations left `lowerarm_l` tilted forward (`dir.y = -0.52`), putting the palm edge-on and twisted relative to the upper arm; an initial `22°` idle tuck also pushed the hands across the hips.
  - Fix: replaced Euler arm posing with **`aim_bone_world(rig, bone_name, target_dir)`** (shortest-arc world-space alignment), **`roll_hand_palm_forward(rig, bone_name, amount)`** (projects `index_01_l → pinky_01_l` against world `+X` and splits pronation/supination twist `65%` forearm / `100%` remaining wrist so the palm faces `-Y`), and relaxed rest tuck to `8°`.

## 5. Animation Options for Godot 4 / Asterion

1. **Free mocap + retargeting (fastest for realistic motion):** Export with MPFB2's `mixamo` or `game_engine` skeleton (`rig.mixamo.json` / `rig.game_engine.json`), grab free Mixamo `.fbx` clips (`Idle`, `Walk`, `Run`, `Wave`), and retarget once in Godot 4 via **`SkeletonProfileHumanoid`** (reusable across all MPFB2 crew characters).
2. **Manual Rigify keyframing:** Open `mpfb_test.blend` → `MPFB_Rig` Pose Mode → keyframe IK/FK handles into NLA strips → export with `export_def_bones=True`, `export_nla_strips=True`, `export_force_sampling=True`.
3. **LLM-scripted `bpy` keyframes:** Best for cyclic/simple gestures (breathing, sway, wave, nod, look-around) using world-space aiming helpers and a 2×2 EEVEE contact sheet for visual verification.
4. **Hybrid Godot 4 runtime (best fit for Asterion):** Use the lightweight 53-bone `game_engine` skeleton; layer baked `AnimationPlayer` / `AnimationTree` base clips under procedural `LookAtModifier3D` gaze, `SkeletonIK3D` hand/foot targets, and Zero-G/self-righting physics (`game/resident_physics.gd`). Preserve expression/viseme shape keys with `export_morph=True` for future lip sync (**T25h**).

**Mobile optimization note:** The initial prototype GLBs are `12–13M` primarily due to uncompressed embedded PNG skin/cloth textures (`2K`, `11.76 MB` of `13.29 MB` in `mpfb_anim.glb`). Downscaling images to `<=512px` and re-encoding opaque color maps as JPEG via `tools/blender_audit.py` reduced `mpfb_anya.glb` (with 4 NLA clips) to **`3.19 MB` (`76%` reduction)**.

## 6. Quantitative GLB Audit & Adapted Asterion Assets (2026-12-29)

Measured directly from GLB binary headers and exported `audit.json` files:

| Asset | GLB Size | Embedded Images | Verts / Tris | Mats | Joints | Animations |
|---|---:|---:|---:|---:|---:|---|
| `art/anya/anya.glb` (packaged) | `239.7 KB` | `0 KB` (0) | 6,344 / 12,300 | 12 | 0 (20 pivots) | none |
| `art/orbital_operative/orbital_operative.glb` (v1, packaged) | `427.5 KB` | `0 KB` (0) | 8,292 / 15,756 | 17 | 28 | HelmetClosed, LowReady, Rest_Pose |
| `art/orbital_operative/v2/orbital_operative.glb` | `2,041.7 KB` | `0 KB` (0) | 54,682 / 101,156 | 18 | 28 | HelmetClosed, LowReady, Rest_Pose |
| `art/mpfb_test/mpfb_test.glb` | `12,592.6 KB` | `11,234.5 KB` (8) | 21,222 / 36,428 | 7 | 181 | none |
| `art/mpfb_anim/mpfb_anim.glb` | `13,289.1 KB` | `11,759.0 KB` (8) | 23,436 / 39,532 | 7 | 53 | Idle, Wave |
| `art/mpfb_anya/mpfb_anya.glb` (prototype) | `3,821.1 KB` | `<=512px` opt (11) | 46,470 / 87,630 | 9 | 53 | Idle, Walk, Talk, Float |
| `art/rifle/rifle.glb` (slot 0) | `810.5 KB` | `256px` PBR | 3,128 / 6,036 | 9 | 0 | static (`0.094 × 0.749 × 0.305 m`) |
| `art/pistol/pistol.glb` (slot 1) | `686.1 KB` | `256px` PBR | 2,139 / 4,126 | 8 | 0 | static (`0.262 m`) |
| `art/mag_tool/mag_tool.glb` (slot 2, replaces `scanner`) | `565.4 KB` | `256px` PBR | 1,360 / 2,632 | - | 0 | static (Zero-G tether emitter) |

Key visual-critique fixes verified via closed-loop EEVEE renders:
- `tools/blender_audit.py` now renders `AgX - Punchy` studio reflections, and hero/combat GLBs embed `256px` PBR maps (`art/_textures/`). See `art/lookdev_compare.png` and the 20-asset `art/asset_sheet.png`.
- `art/mpfb_anya/mpfb_anya.glb` now wears CC0 `toigo_female_suit`, `kwnet_at_optical_glasses`, and `shoes01` (matching `art/mpfb_anya/audit.json`: `46,470` verts / `87,630` tris, `9` materials, `53` bones, `3,821.1 KB`).
- On `rifle`, `pistol`, and `scanner`, Blender `+X` rotation tilts `-Z` grip bottoms toward `+Y` (rearward), and flush magazine baseplates must share both the angle and projected offset of the magazine/grip axis.
- On `mpfb_anya`, clips that only animate the upper body (`Idle`, `Talk`) must still keyframe leg rest poses and call `reset_pose(rig)` before preview rendering so a prior `Float` action cannot bleed bent legs into `Talk`.
- Reusable Godot 4 controller `game/humanoid_body.gd` verified headless (`HUMANOID_BODY failures 0 bones 53 clips 4`).

## 7. Reference Repositories & Docs

- **MPFB2:** `https://github.com/makehumancommunity/mpfb2` | Docs: `http://static.makehumancommunity.org/mpfb/index.html` | Rigify guide: `http://static.makehumancommunity.org/mpfb/docs/rigging_posing/rigify.html`
- **Blender MCP:** `https://github.com/ahujasid/mcp-for-blender`
- **Procedural `bpy` / scene synthesis:**
  - `https://github.com/princeton-vl/infinigen` (pure procedural Blender Python library — mine patterns rather than running heavy full scenes on 8 GB RAM)
  - `https://github.com/BrendanParmer/NodeToPython` (convert Geometry/Shader Node trees into clean `bpy` scripts for cheap LLMs)
  - SceneCraft (`https://arxiv.org/abs/2403.01248`) — LLM writes modular `bpy` → executes → VLM critiques renders → refines
  - `https://github.com/TheIrumStudio/blender-procedural` — agent-friendly `bpy` hard-surface GLB generation
  - `https://github.com/DIYer22/bpycv` — headless multi-view rendering / annotation helpers

## 8. High-Quality Batches 1–3 & Quality-First Direction (2026-12-31)

User direction: prioritize visual quality over aggressive decimation on the OnePlus Nord 4 (Adreno 732 runs Genshin Impact; APK grew to `63 MB` with all assets staged). Revisit optimization only if live device performance regresses.

New/refined Blender generator scripts under `tools/` (contact sheets: `art/new_figures_sheet.png`, `art/batch2_assets_sheet.png`, `art/batch3_tools_sheet.png`, `art/batch3_world_crew_sheet.png`, `art/batch3_fixes_sheet.png`):

| Script | Generated Asset(s) | Specs / Notes |
|---|---|---|
| `tools/generate_station_surfaces.py` | `art/_textures/{atrium_floor,atrium_wall,bulkhead_rib,deck_grate}_{albedo.jpg,norm.png,rough.jpg}` | 12 seamless `1024×1024` PBR maps + `station_surfaces_audit.json` |
| `tools/breach_attackers_v2.py` | `breach_attacker_{flanker,marksman,prowler}` | 9 articulated nodes each (`Body`, `PlasmaEye`, `Mandible_L/R`, `WingFin_L/R`, `Arm_L/R`, `TailSegment`); `622–1,019 KB`, `6.8–13.4k tris` |
| `tools/exoskeleton.py` | `exoskeleton` | `1,602.3 KB`, `16,132 tris`, 18 hierarchical nodes, open-front cockpit, dorsal fusion core, `Forearm_R` tool socket |
| `tools/atrium_kit.py` | `atrium_pillar`, `atrium_light_fixture` | `459.4 KB` / `2,052 tris` & `245.1 KB` / `1,288 tris` |
| `tools/cargo_props_kit.py` | `exo_dock_rack` (simplified), `cargo_crate_stack`, `pipe_manifold` | `exo_dock_rack` simplified to minimal wall attachment bracket (`403.1 KB`, `1,308 tris`); crate stack `733.6 KB`; manifold `483.8 KB` |
| `tools/atrium_furniture_kit.py` | `atrium_bench`, `info_kiosk`, `atrium_planter` | `287.4 KB` / `422.2 KB` / `679.6 KB` |
| `tools/welder_bot.py` | `welder_bot` (refined) | Rebuilt non-boxy rounded aerospace dome chassis, teardrop head, pill battery pod, stadium rubber tracks (`1,194.4 KB`, `21,380 tris`, 6 nodes) |
| `tools/exo_hand_tools.py` | `exo_tool_{hand,drill,pincer,welder,cutter}` | 5 modular quick-lock wrist tools (collar at `(0,0,0)`, extending `-Y`); `383.6–743.4 KB`, `1.8–5.4k tris`; chained finger joints |
| `tools/organic_hunter.py` | `organic_hunter` | `843.6 KB`, `13,868 tris`, 10 articulated nodes (`Pelvis`, `Torso`, `Head`, `Mandible_L/R`, `Arm_L/R`, `Leg_L/R`, `Tail`), ~2.4 m tall |
| `tools/station_props_batch3.py` | `atrium_reception_desk`, `holo_starmap_table`, `cargo_crane_hoist`, `wall_signage_frame`, `med_bay_pod` | `346.0–665.7 KB`, `756–7,164 tris`; fixed reception desk arc tangent & copper rib normal sign |
| `tools/mpfb_crew_variants.py` | `crew_{engineer,security,scientist}` | 53-bone `game_engine` rig, 4 NLA clips (`Idle`, `Walk`, `Talk`, `Float`), `1024px` skin maps, `0.90` garment ratio (`2.84–3.21 MB`, `49–58k tris`) |

Note: `blender_audit.render_orbit_views()` does **not** accept a `samples=` keyword argument. Run Blender scripts sequentially on the 8 GB M2.

## 9. CC0 Mocap Retargeting & `suits05_cc0` (2026-12-31)

- **CC0 Quaternius Universal Animation Library (`art/_mocap/`)**: `AnimationLibrary_Godot_Standard.{gltf,bin}` + `LICENSE_CC0.txt` (`4.0 MB`, **46 humanoid clips** on a 53-bone Rigify `DEF-` rig mapping 1-to-1 to MPFB2's 53-bone `game_engine` skeleton).
- **MPFB2 `suits05_cc0` pack installed**: `culturalibre_heroine_suit_{1,3,4}` extracted into MPFB2 local user data (`~/Library/Application Support/Blender/4.5/extensions/.user/blender_org/mpfb/data/clothes/`).
- **Retargeter (`tools/retarget_ual_mocap.py`)**: Fast in-memory topological bone-delta retargeter baking `Idle <- Idle_Loop`, `Walk <- Walk_Loop`, `Talk <- Idle_Talking_Loop`, and `Float <- Swim_Idle_Loop` across `mpfb_anya` and `crew_{engineer,security,scientist}`:
  - Purges all pre-existing actions before baking so no `.001` duplicate clips survive.
  - Uses exact action matching (`_find_action`) — never substring matching (avoids `Idle_Loop` resolving to `Crouch_Idle_Loop`).
  - Excludes temporary `_Audit*` / `Cylinder*` render floors before exporting GLBs.
  - Keeps `hand_l/r` and finger joints relaxed in their parent forearm rest frame to avoid Rigify→MPFB2 wrist roll twist.
  - Quality settings in `tools/mpfb_anya.py` and `tools/mpfb_crew_variants.py`: preserved clothing/shoe normal maps (`clear_normal=False`), `0.95–0.96` garment geometry ratios, `1024px` skin/garment textures, and `blend_method = "OPAQUE"` with stripped `Alpha` links in `override_material_solid()`.

## 10. Spacecraft & Weaponry Suite (`T19e` / `T28`, 2027-01-01)

7 new scripts under `tools/` produce the 22-model catalog documented in [spacecraft-and-weaponry.md](spacecraft-and-weaponry.md):
- `tools/fleet_armory_common.py` — shared Human + 3 Alien PBR palettes (`Chitin`, `Hybrid Bio-Crystal`, `Geometric Relic`), `add_hollow_nozzle`, `add_curved_tube`, `add_crystal_prism`, `add_gyro_ring`, exact-pivot `join_group`, and safe multi-scale EEVEE `render_views`.
- `tools/human_spacecraft.py` — `human_interceptor`, `human_freighter`, `human_corvette`, `human_recon_drone` (smooth `_superellipse_ring` / `_capsule_tank` loft helpers for rounded aerospace fuselages and `_concave_dish` multi-ring parabolic bowls with tripod feeds).
- `tools/alien_spacecraft.py` — `alien_dart`, `alien_weaver`, `alien_monolith`, `alien_sentinel_pod`.
- `tools/human_weapons.py` — `human_shotgun`, `human_railgun`, `human_smg`, `human_grenade`, `ship_autocannon`, `ship_rail_turret`, `ship_missile_pod`.
- `tools/alien_weapons.py` — `alien_shard_carbine`, `alien_plasma_pistol`, `alien_arc_lance`, `alien_void_blade`, `alien_singularity_orb`, `alien_beam_emitter`, `alien_plasma_mortar`.
- `tools/make_fleet_armory_sheets.py` — dual-angle contact sheets (`art/spacecraft_fleet_sheet.png`, `art/weaponry_armory_sheet.png`).
- `tools/verify_fleet_armory.gd` — standalone Godot 4.8 `--verify` node/AABB checker (`_relative_xform()` avoids `is_inside_tree()` warnings) and `--render` Metal 4.0 studio lineups (matte slate pedestals, `AgX`, `glow_hdr_threshold = 1.45` prevent specular/bloom blowout).

Key lookdev lessons: keep narrow corner-pillar frames on side-profile reflex optics so `right` views read hollow; loft curved petals/armored sepals without end-cap pinch; ensure canopies/radomes sit strictly proud of interpolated parent loft radii; and always remove stray `.blend1` backups inside newly created asset folders.
