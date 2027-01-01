# Asterion asset pipeline

## Authoring

Run from the repository root with Blender 4.5.3 LTS on the Mac.

```sh
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/hold.py
```

The script resets the Blender scene. Use a background process to protect open modelling work. Dimensions are in metres. The helper maps Godot coordinates $(x,y,z)$ to Blender $(x,-z,y)$. Boxes and cylinders share a palette of painted metal, seals, warning colours and emissive strips. Bevels catch the light. The exporter applies modifiers, joins parts and bakes transforms for each model.

| Output in game/ | Role | Contact model |
|---|---|---|
| hold.glb | Deck, bulkheads, stairs, bridge, hatch and hoist | Separate static box shapes |
| locker.glb | 8 or 32 kg freight | 1 m cube |
| oxygen.glb | 16 kg cylinder | Radius 0.33 m, height 1.5 m |
| spar.glb | 12 kg beam | 2.6 × 0.31 × 0.30 m box |

## Articulated assets

Keep one folder per new asset under `art/`. For example, `art/skitter/` contains the Blender source, preview PNG and runtime GLB. The GLB is the single exported copy. Keep generators in `tools/` and Godot controllers and tests in `game/`. Existing cargo files can stay where they are.

For the skitter preserve the 32-node hierarchy from `tools/skitter.py`, including the leg pivots. Joining meshes as for cargo would destroy articulation. Godot imports dots as underscores in these node names. The model faces positive Z and the pads touch Y = 0. The source-tree loader reads the GLB relative to the Godot project root. A packaged build needs `res://skitter.bytes`. Android stages it directly from art and verifies its presence. Blender files and previews stay outside the APK. See [inhabitants](inhabitants.md) for motion and checks.

`game/art_model.gd` loads Pip, the skitter, window garden, orbital operative and Anya from `art/<id>/<id>.glb` in a source checkout or `res://<id>.bytes` in a staged build. `tools/orbital_operative.py` writes the Blender file, export and renders to `art/orbital_operative/`. The garden generator is `tools/window_garden.py`, and `tools/anya.py` (using shared helpers in `tools/robot_parts.py`) writes the 20-joint field biologist model to `art/anya/anya.{blend,glb}` (240 KB GLB, underscore-named joints, soles at `z = 0`). The `0.7.11` package verified all 9 model entries including `assets/anya.bytes`.

## Runtime ownership

`game/hold.gd` loads each model once through GLTFDocument and duplicates the model for repeated cargo. It adds lights, signs, service cabinet and collision shapes. The third-person operative uses an imported skeleton driven by `game/suit.gd`. First-person sleeves remain procedural. See [player controller](player-controller.md).

Changing a model alone will not move its collision shapes. Match origin, dimensions and placement in both the generator and the scene builder. Register climbable shapes explicitly. Preserve cargo and handhold ordering because checkpoints store array indices. A change to that ordering requires a checkpoint migration or version change.

## Packaging and checks

Mac launches use the checked-in GLBs directly. `build-android.sh` stages the same bytes with a .bytes extension, includes them in the Android preset and selects atrium.tscn at startup. The loader reads the buffer to avoid a second editor import path. As of Asterion `0.8.8-10` (`versionCode=39`), the build verifies **36 model entries** (4 `game/` hold GLBs: `hold`, `oxygen`, `locker`, `spar`; plus 32 `art/` GLBs including `hangar_collar` and `mpfb_anya`), **5 equirectangular 2K planetary maps** staged from `art/planets/` as `planet_<stem>.bytes` (`earth_albedo`, `earth_clouds`, `earth_night`, `moon_albedo`, `moon_bump`), and the arm64 library.

The Android station build also stages seven sound assets from `game/audio/` (`air`, `breath`, `step`, `lift`, `clank`, `scuttle` and `score`) as raw `.bytes` and verifies each APK entry. They are 24 kHz PCM16; only the score is stereo. Audio preferences are runtime settings, not exported project configuration.

When geometry changes, inspect the generated model diff and run the hold and traversal tests. Check that the standing pilot stops beneath the bridge, the crouched pilot passes and the stairs still join the landing. Test roll and rotation against the collision shapes. A valid APK alone cannot establish those interactions.

## Station connection

tools/hold.py leaves a six-metre opening in the rear wall with a 3.8 m lintel. Match the collision boxes in hold.gd and the dock in atrium.gd when changing the mesh. The connected walk test crosses both ways. Test zero-gravity wall grips beside the opening. The Android build stages the rebuilt GLB and adds compiled speech and credential helpers to a temporary debug template before signing.

## Proposed station kit

Start the [atrium](station.md) with metre-scale primitives and simple collision. Replace repeating floor bays, gallery rails, stairs, glazing and planters with modular assets once walking distances feel right. Keep robot joints and sensors independently movable. Test one rigged civilian and one creature before multiplying variants. Record licences, texture budgets, animation sources and phone frame times.

## Character sources and variants

The parallel Astra 6.3 art session produced Pip, the elongated skitter and the Window Garden. Their generators are `tools/pip_robot.py`, `tools/skitter.py` and `tools/window_garden.py`. Keep the shared robot helpers `robot_parts.py` and `robot_studio.py` alongside them. The Agy (Helium and Neon) concept studies include a separate radial disc-bodied six-leg design. That study is a reference for a possible variant.

| Operative | Generator and output | GLB SHA-256 prefix |
|---|---|---|
| Integrated v1 | `tools/orbital_operative.py` → `art/orbital_operative/` | `06910ad249c2` |
| Agy v2 | `tools/orbital_operative_v2.py` → `art/orbital_operative/v2/` | `0837e46546bb` |

Run the v2 generator from the repository root. It writes the Blender source, GLB and previews under `art/orbital_operative/v2/`, leaving the packaged v1 files untouched. Five Cycles previews are stored in `v2/renders/`. Agy used `RENDER_VIEWS` for selective renders. Compare the [pilot rig](player-controller.md#operative-compatibility) and phone performance before changing the packaged GLB.

## MPFB2 character prototyping

Blender 4.5.3 LTS also has the official **MPFB2** extension (`bl_ext.blender_org.mpfb`, build `20261010`, `83M`) and the CC0 `makehuman_system_assets_cc0` pack (`286M` extracted under `~/Library/Application Support/Blender/4.5/extensions/.user/blender_org/mpfb/data`) providing eyes, eyebrows, eyelashes, teeth, tongue, 10 hairstyles, 20 outfits/hats, and 23 skins. **Rigify** is bundled with Blender (`addons_core/rigify`).

Two standalone headless prototype generators sit alongside the existing scripts without touching packaged assets:

| Script | Rig | Outputs | Measured (8 GB M2) |
|---|---|---|---|
| `tools/mpfb_test.py` | Rigify `rigify.human` (`MPFB_Rig`, 930 bones; `export_def_bones=True`) | `art/mpfb_test/mpfb_test.{blend,glb}` + 5 EEVEE orbit/portrait PNGs | 17s total, `209 MB` peak RAM, `12M` GLB |
| `tools/mpfb_animate_demo.py` | MPFB2 `game_engine` (53-bone humanoid skeleton) | `art/mpfb_anim/mpfb_anim.{blend,glb}` (`Idle` + `Wave` NLA tracks) + `wave.{mp4,gif}` + `wave_contact_sheet.png` | 27s total, `182 MB` peak RAM, `13M` GLB |

Notes for runtime integration:
- Use `skin_type="GAMEENGINE"` for glTF-compatible `Principled BSDF` textures and MPFB2's `game_engine` skeleton (`rig.game_engine.json`) for Godot 4 / Android skinning budgets.
- For procedural bone animation in Blender, use world-space aiming (`aim_bone_world`) plus distributed pronation/supination roll (`roll_hand_palm_forward`) to keep palms oriented cleanly without Euler twist.
- Embedded PNG textures account for most of the `12–13M` GLB size; downscale to `512–1024px` (or compress) before staging any MPFB2 character into the APK.
- Local hardware limit (8 GB M2, ~51–61 GiB free disk): keep heavy ML 3D generators (TRELLIS.2, Hunyuan3D-2.1) off-device and pair local Blender/MPFB2/EEVEE rendering with cheap cloud LLMs for scripting and visual critique.

See [3d-model-generation](3d-model-generation.md) for the full LLM + Blender + MPFB2 playbook, prompt guardrails, animation options, twist-fix math, and reference repositories.

## Asterion-adapted assets & integration status (2026-12-29)

13 of the 18 generated assets below were wired into `game/` and `build-android.sh` in Asterion 0.8.5 (`rifle`, `pistol`, `mag_tool`, `supply_cabinet`, `ammo_pack_rifle`, `ammo_pack_pistol`, `medkit_pack`, `drill_drone`, `breach_attacker`, `corridor_bay`, `airlock_door`, `lab_bench`, `containment_pod`, alongside existing packaged models). `breaker_panel` and `gravity_console` were integrated in `0.8.6` (`station_systems.gd`), `shuttle` in `0.8.7–0.8.8` (`shuttle_dock.gd`), and **`mpfb_anya` in `0.8.8-10`** (`residents.gd` → `humanoid_body.gd`). **Only 1 remains unintegrated** awaiting swap approval: `pip_v2`.

Lookdev and hero PBR quality were upgraded with `AgX - Punchy` studio lighting in `tools/blender_audit.py` and embedded `256px` brushed-metal, panel-seam, and grip-grain maps under `art/_textures/`. Side-by-side comparison is saved in `art/lookdev_compare.png` and the 20-asset catalog in `art/asset_sheet.png`.

| Asset | Generator | Output GLB | Size | Geometry | Rig / Anims |
|---|---|---|---|---|---|
| `mpfb_anya` | `tools/mpfb_anya.py` | `art/mpfb_anya/mpfb_anya.glb` | **2,375.9 KB** (`teeth_base` dropped, unused normal maps purged, `<=512px` textures; down from `3,821.1 KB`) | 24,951 v / **42,601 t** (clothing-only decimation: `suit=0.42`, `shoes=0.60` + outward `DISPLACE`; down from `67,254 t`) | 53-bone `game_engine`; `Idle`, `Walk`, `Talk`, `Float` (`LOOP_LINEAR`); live in `residents.gd` (`0.8.8-10`) |
| `pip_v2` | `tools/pip_v2.py` | `art/pip_v2/pip_v2.glb` | **1,407.9 KB** | 12,527 v / 24,164 t | Identical 21-joint hierarchy to packaged `pip.glb`; upgraded porcelain/graphite/titanium/bronze + `256px` PBR maps |
| `shuttle` | `tools/shuttle.py` | `art/shuttle/shuttle.glb` | **1,031.4 KB** | 3,941 v / 7,642 t | Articulated nodes: `Hull`, `Canopy`, `DockingHatch` (`256px` panel/brushed/rubber PBR maps) |
| `rifle` | `tools/weapons.py` | `art/rifle/rifle.glb` | **810.5 KB** | 3,128 v / 6,036 t | Static single-mesh, `0.094 × 0.749 × 0.305 m` (`256px` brushed/rubber PBR maps) |
| `pistol` | `tools/weapons.py` | `art/pistol/pistol.glb` | **686.1 KB** | 2,139 v / 4,126 t | Chamfered slide, MRDS optic, comp, `0.262 m` (`256px` brushed/rubber PBR maps) |
| `mag_tool` | `tools/weapons.py` | `art/mag_tool/mag_tool.glb` | **565.4 KB** | 1,360 v / 2,632 t | Slot-2 Zero-G tether emitter (`256px` brushed/rubber PBR maps) |
| `breach_attacker` | `tools/breach_assets.py` | `art/breach_attacker/breach_attacker.glb` | **345.8 KB** | 976 v / 1,904 t | Separate `PlasmaEye` node (`256px` carapace micro-PBR maps) |
| `drill_drone` | `tools/breach_assets.py` | `art/drill_drone/drill_drone.glb` | **431.6 KB** | 1,198 v / 2,324 t | Armored dual-ducted drone (`256px` panel/brushed PBR maps) |
| `corridor_bay` | `tools/station_kit.py` | `art/corridor_bay/corridor_bay.glb` | **69.2 KB** | 480 v / 880 t | Modular `4.0 × 3.8 × 3.57 m` station corridor segment |
| `airlock_door` | `tools/station_kit.py` | `art/airlock_door/airlock_door.glb` | **56.4 KB** | 360 v / 660 t | `AirlockFrame` + separate sliding `DoorLeaf_L`, `DoorLeaf_R` |
| `supply_cabinet` | `tools/station_kit.py` | `art/supply_cabinet/supply_cabinet.glb` | **41.2 KB** | 264 v / 484 t | `0.8.3` interactive med/ammo replenishment cabinet |
| `ammo_pack_rifle` | `tools/roadmap_assets.py` | `art/ammo_pack_rifle/ammo_pack_rifle.glb` | **13.6 KB** | 80 v / 136 t | `0.306 × 0.230 × 0.165 m`, amber emissive band, floor `Y = 0` |
| `ammo_pack_pistol` | `tools/roadmap_assets.py` | `art/ammo_pack_pistol/ammo_pack_pistol.glb` | **13.6 KB** | 80 v / 136 t | `0.246 × 0.190 × 0.145 m`, cyan emissive band, floor `Y = 0` |
| `medkit_pack` | `tools/roadmap_assets.py` | `art/medkit_pack/medkit_pack.glb` | **13.6 KB** | 80 v / 136 t | `0.306 × 0.226 × 0.166 m`, mint emissive band + cross, floor `Y = 0` |
| `lab_bench` | `tools/roadmap_assets.py` | `art/lab_bench/lab_bench.glb` | **27.4 KB** | 188 v / 316 t | `2.40 × 0.908 × 1.265 m`, floor `Y = 0`, vials + tilted pad |
| `containment_pod` | `tools/roadmap_assets.py` | `art/containment_pod/containment_pod.glb` | **31.0 KB** | 284 v / 520 t | `1.59 × 1.59 × 2.42 m`, translucent specimen glass cylinder |
| `breaker_panel` | `tools/roadmap_assets.py` | `art/breaker_panel/breaker_panel.glb` | **18.7 KB** | 116 v / 196 t | `0.70 × 0.239 × 1.17 m`, back flush `Y = 0`, separate `StatusStrip` node |
| `gravity_console` | `tools/roadmap_assets.py` | `art/gravity_console/gravity_console.glb` | **22.5 KB** | 136 v / 236 t | `0.80 × 0.584 × 1.22 m`, floor `Y = 0`, separate `StatusStrip` node |

- Shared helper `tools/blender_audit.py` provides metric bounding/poly/bone audits, embedded texture downscaling + JPEG re-encoding, and fast EEVEE multi-view orbit rendering.
- Reusable Godot 4 controller `game/humanoid_body.gd` wraps any 53-bone MPFB2 `game_engine` GLB with `AnimationPlayer` clip switching (`Idle`, `Walk`, `Talk`, `Float`), procedural `neck_01`/`head` gaze overlay, CoM pivot & tilt physics modes, and `BoneAttachment3D` prop sockets. Verified headless with `/Users/deepak/Applications/Godot.app/Contents/MacOS/Godot --headless --path game -s res://tests/humanoid_body_test.gd` (`HUMANOID_BODY failures 0 bones 53 clips 4`).

## Phase B Hero Orbital Assets, Hangar Collar & 2K Planets (2026-12-30)

In Asterion `0.8.8-9` (`versionCode=38`), the 3 hero orbital GLBs and 5 planetary maps were upgraded, a new `hangar_collar.glb` was added (**35 model `.bytes` + 5 2K `planet_*.bytes` total**), and a shared decal-free `1024×1024` hull trim sheet was introduced (`art/hero_v3_sheet.png`).

- **glTF `baseColorFactor` contract (`tools/blender_audit.py`)**: `apply_orbital_hull_maps()` wires `ShaderNodeMix` (`RGBA`, `MULTIPLY`) with `Factor = 1.0`, `a_tex -> A`, and `base_col -> B` (Blender's glTF 2.0 exporter drops `baseColorFactor` to `None` if `Factor != 1.0`, washing dark metals out to light gray in Godot). Confirmed present on `CeramicPearl`, `SlateGraphite`, `BrushedTi`, and `ObsidianArmor` across all 3 hull-trimmed GLBs.
- **Shared 1K hull trim sheet (`tools/generate_hull_trim.py` → `art/_textures/`)**: Decal-free rectilinear plates/seams/rivets (`orbital_hull_albedo.jpg` `66.4 KB`, `seam_rms=0.026`; `orbital_hull_norm.png` `48.7 KB`, `seam_rms=0.0`; `orbital_hull_rough.png` `48.7 KB`, `seam_rms=0.0`; `normal_strength=0.24`), eliminating box-projected hazard stripes.

| Asset | Generator | Output | Size | Geometry / Resolution | Key Nodes / Notes |
|---|---|---|---|---|---|
| `asterion_exterior` (v3) | `tools/orbital_assets.py` | `art/asterion_exterior/asterion_exterior.glb` | **2,087.7 KB** | 15,810 v / 27,260 t | `StationHub`, `StationRing`; `94.2 × 87.18 × 32.95 m`, `36`-vert hub cylinders, cleared Bay 01 gussets, clean solar backplates |
| `orbital_gate` (v2) | `tools/orbital_assets.py` | `art/orbital_gate/orbital_gate.glb` | **1,007.2 KB** | 6,304 v / 10,880 t | `GateFrame`, `GateLight`; `15.83 × 15.83 × 3.03 m`, `12.08 m` clear opening |
| `comm_satellite` (v2) | `tools/hero_orbital_assets.py` | `art/comm_satellite/comm_satellite.glb` | **637.8 KB** | 2,852 v / 5,100 t | `SatelliteBus`, `Dish`, `StatusBeacon`; `6.0 m` span, crinkled Kapton foil |
| `hangar_collar` (v1) | `tools/orbital_assets.py` | `art/hangar_collar/hangar_collar.glb` | **462.9 KB** | 1,824 v / 3,132 t | `HangarCollar`, `CollarLights`; `22.9 × 8.55 × 6.03 m`, `12.6 × 5.8 m` clear aperture; mounted at `rotation.y = PI` (CYAN top gantry UP, AMBER floor apron/chevrons DOWN, RED port / GREEN stbd jambs, 4 rear ribs) |
| `range_target` | `tools/orbital_assets.py` | `art/range_target/range_target.glb` | **446.7 KB** | 938 v / 1,752 t | `TargetFrame`, `Core`, `HaloRing`; `4.8 × 4.78 × 1.56 m` |
| `nav_buoy` | `tools/orbital_assets.py` | `art/nav_buoy/nav_buoy.glb` | **501.0 KB** | 1,486 v / 2,792 t | `BuoyBody`, `BeaconOrb`; `2.96 × 3.18 × 2.8 m` |
| `bay_door` | `tools/orbital_assets.py` | `art/bay_door/bay_door.glb` | **255.9 KB** | 816 v / 1,308 t | `BayDoorLeaf`, `ViewportGlass`; `6.0 × 4.2 × 0.45 m` (scaled `5.8/4.2` vertically) |
| `cockpit_interior` | `tools/hero_orbital_assets.py` | `art/cockpit_interior/cockpit_interior.glb` | **438.0 KB** | 2,042 v / 3,604 t | `CockpitDash`, `MFD_Left/Center/Right`, `ControlStick`, `ThrottleLever` |
| `asteroid_cluster` | `tools/hero_orbital_assets.py` | `art/asteroid_cluster/asteroid_cluster.glb` | **226.8 KB** | 450 v / 880 t | `AsteroidCluster`, `Asteroid_01..05` (`4.3–11.6 m` spans) |
| `teleport_terminal` | `tools/teleport_terminal.py` | `art/teleport_terminal/teleport_terminal.glb` | **337.0 KB** | 1,504 v / 2,696 t | `TeleportPad`, `PadRing`, `EmitterCore`, `ScreenPanel`; `2.13 × 2.96 × 1.99 m`, open front `+Z` |
| `planets` (5 maps) | `tools/generate_planet_textures.py` | `art/planets/{earth_albedo,earth_night,moon_albedo,moon_bump}.jpg`, `earth_clouds.png` | **1,322.9 KB** total | `2048×1024` seamless equirectangular | Rodrigues-rotated clouds (`seam_rms=1.681`), Antarctica night-light mask (`~56°S`), `moon_bump` sampled via `textureSize(bump_tex, 0)` |

Minor visual QA follow-ups (non-blocking): `asterion_exterior` hub cylinders remain `smooth=False` up close (`dock_closeup`), EEVEE 24-sample bevel/shoulder stipple noise appears in offline renders, and `earth_preview.png` `yaw=-62°` points the night hemisphere over open ocean (`earth_night.jpg` itself is verified clean).

## Character Optimization & Benchmark (`0.8.8-10`, 2026-12-30)

- **`skitter.glb`** (`tools/robot_parts.py`, `tools/skitter.py`): reduced from **`26,464 → 10,824 tris`** (**`446.6 → 215.7 KB`**, `-59%` tris, saving `~47k` tris across 3 Atrium skitters) while preserving all `32` articulated nodes (`simple=True` `n=10` bearings, `n=10` rounded ceramic leg casings, `n=14/10` shells with `lip=0.95` over `.89` inner Graphite core eliminating dorsal 4-way diamond seam gaps). Non-blocking note: original `HEAD` `lo=-1.49/hi=1.49` front/rear pole cutouts remain visible as dark sockets on the front thorax and rear abdomen.
- **`mpfb_anya.glb`** (`tools/mpfb_anya.py`): visual QA against `HEAD` proved decimating `basemesh`/`ponytail01`/`kwnet_at_optical_glasses` or manually applying `MASK` modifiers broke hairline, brows/lashes, glasses, skirt, and boots. Switching to **clothing-only decimation** (`suit=0.42`, `shoes=0.60` with `3.5 mm` / `2 mm` outward `DISPLACE`), dropping `teeth_base` (`7,120 tris`), and clearing/purging unused normal maps (`shoes01_normal`, `324 KB`) passed Visual QA cleanly at **`2,375.9 KB` / `42,601 tris`** (`53` bones, `4` clips).
- **Primary perf finding (Nord 4 benchmark)**: `game/hold.glb` (`51,976 tris`, unbatched draw calls + shadows) produces **`1,119–1,138 DC` and `1.30–1.64M tris/frame`** inside the Cargo Hold (vs `286 DC / 242k tris` in `orbit` and `520 DC / 775k tris` in `atrium`), while `gfxinfo` GPU 99th percentile is only **`2 ms`**. Future optimization should prioritize `hold.glb` batching/decimation and shadow-caster culling rather than character textures.

## Batch 1–3 Asset Staging Update (2026-12-31)

`build-android.sh` now stages and verifies **all Batch 1–3 assets** into the signed APK (`Builds/Asterion.apk`, **`63 MB`**, `org.periapsis.asterion` `0.8.8-10` / `versionCode=39`):

- **12 seamless `1024px` PBR surface textures** (`art/_textures/` → `surface_<stem>.bytes`): `atrium_floor`, `atrium_wall`, `bulkhead_rib`, `deck_grate` (`_albedo.jpg`, `_norm.png`, `_rough.jpg`).
- **26 additional GLBs staged in `models=(...)`**: `breach_attacker_{flanker,marksman,prowler}`, `organic_hunter`, `exoskeleton`, `exo_dock_rack`, `exo_tool_{hand,drill,pincer,welder,cutter}`, `cargo_crate_stack`, `pipe_manifold`, `cargo_crane_hoist`, `atrium_pillar`, `atrium_light_fixture`, `atrium_bench`, `info_kiosk`, `atrium_planter`, `atrium_reception_desk`, `holo_starmap_table`, `wall_signage_frame`, `med_bay_pod`, `welder_bot`, and `crew_{engineer,security,scientist}`.
- **Godot load verification:** All 22 newly wired GLBs, required sockets (`exoskeleton.Forearm_R`, `welder_bot.HeadUnit`/`BeaconDome`), and `AnimationPlayer` nodes (`crew_*`) passed headless load checks (`VERIFY_WIRED total=22 fails=0`). See [3d-model-generation.md](3d-model-generation.md#8-high-quality-batches-13--quality-first-direction-2026-12-31) for full specs.
- **2026-12-31 MPFB2 mocap & quality update:** Re-baked all 4 human GLBs with exact CC0 Quaternius UAL clips (`['Float', 'Idle', 'Talk', 'Walk']`, no `.001` duplicates, no audit `Cylinder`), `1024px` textures, and preserved garment normals: `mpfb_anya.glb` (`4,213.1 KB`), `crew_security.glb` (`5,741.9 KB`, `toigo_female_double-breasted_suit`), `crew_scientist.glb` (`6,200.1 KB`), and `crew_engineer.glb` (`9,356.2 KB`, candidate for normal-map downscale before next Android APK build). `Builds/Asterion.apk` (`Dec 31 03:27`) has **not** yet been rebuilt with these updates.
- **2026-12-31 QA polish & isolated Godot preview:**
  - `asterion_exterior` (`tools/orbital_assets.py`): hub cylinders, docking collars, caps, and cupola switched to `smooth=True` with a `38°` `EDGE_SPLIT` modifier (`2042.2 KB`, `18,274 v / 27,612 t`).
  - `skitter` (`tools/skitter.py`, `tools/robot_parts.py`): extended thorax/abdomen shells to exact poles (`±1.5708`) and disabled edge `lip` shrink at closed poles to remove dark pole cutouts.
  - `earth_preview.png` (`tools/generate_planet_textures.py`): night-side preview yaw adjusted from `-62°` (open ocean) to `-150°` (continental city lights).
  - Added standalone isolated Metal preview script `tools/preview_exo.gd` (~2s runtime, no `hold.tscn`/`atrium.tscn`/welcome screen) for verifying exoskeleton + pilot seating and all 5 FPV tool mounts.
  - Look-dev policy: prioritize visual polish and `1024px` textures first; revisit APK/VRAM compression later (`hold.glb` draw calls remain the primary runtime perf bottleneck).

## Spacecraft & Weaponry Catalog (22 Models, Staged in `T28d`, 2027-01-01)

Generated 22 standalone Human & Alien GLBs (`~18.7 MB` combined; `387.5–1,639.3 KB` each, `.blend1` backups cleaned) under `art/<id>/` via `tools/fleet_armory_common.py` and four suite scripts (`human_spacecraft.py`, `alien_spacecraft.py`, `human_weapons.py`, `alien_weapons.py`). Verified headless in Godot 4.8 (`FLEET_ARMORY_VERIFY total=22 passed=22 fails=0`) and visually QA'd (`PASS`, including redesigned smooth `human_freighter` and stealth UAV `human_recon_drone`).

- **T28d APK Staging:** Appended all 22 IDs to `models=(...)` in `build-android.sh` (**`81` unique `art/` GLBs**, **`85` total `.bytes` models** including `hold`, `oxygen`, `locker`, `spar`, plus `5` planet maps, `12` surface textures, and `7` audio clips). Built and v2/v3-verified signed `Builds/Asterion.apk` (`org.periapsis.asterion`, `0.8.8-10` / `versionCode=39`, **`90M`**) with all 22 new `assets/<id>.bytes` entries confirmed present. On-device OnePlus Nord 4 `perf_bench.gd` profiling (`tools/run_android_bench.sh`) remains open (no device attached over `adb`). See [spacecraft-and-weaponry.md](spacecraft-and-weaponry.md).
