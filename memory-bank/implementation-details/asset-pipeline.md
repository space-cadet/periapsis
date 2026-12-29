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
