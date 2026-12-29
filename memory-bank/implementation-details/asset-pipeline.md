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

Mac launches use the checked-in GLBs directly. `build-android.sh` stages the same bytes with a .bytes extension, includes them in the Android preset and selects atrium.tscn at startup. The loader reads the buffer to avoid a second editor import path. The build verifies nine model entries (`hold`, `oxygen`, `locker`, `spar`, `pip`, `skitter`, `window_garden`, `orbital_operative`, `anya`) and the arm64 library.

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

13 of the 18 generated assets below are wired into `game/` and `build-android.sh` (**18 models total packaged** in Asterion 0.8.5: `rifle`, `pistol`, `mag_tool`, `supply_cabinet`, `ammo_pack_rifle`, `ammo_pack_pistol`, `medkit_pack`, `drill_drone`, `breach_attacker`, `corridor_bay`, `airlock_door`, `lab_bench`, `containment_pod`, alongside existing packaged models). **5 remain unintegrated** awaiting swap or milestone: `mpfb_anya`, `pip_v2`, `breaker_panel`, `gravity_console`, and `shuttle`.

Lookdev and hero PBR quality were upgraded with `AgX - Punchy` studio lighting in `tools/blender_audit.py` and embedded `256px` brushed-metal, panel-seam, and grip-grain maps under `art/_textures/`. Side-by-side comparison is saved in `art/lookdev_compare.png` and the 20-asset catalog in `art/asset_sheet.png`.

| Asset | Generator | Output GLB | Size | Geometry | Rig / Anims |
|---|---|---|---|---|---|
| `mpfb_anya` | `tools/mpfb_anya.py` | `art/mpfb_anya/mpfb_anya.glb` | **3,821.1 KB** (`<=512px` JPEG/PNG textures; down from 13.3 MB) | 46,470 v / 87,630 t | 53-bone `game_engine`; CC0 `toigo_female_suit` + `kwnet_at_optical_glasses` + `shoes01`; `Idle`, `Walk`, `Talk`, `Float` |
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
