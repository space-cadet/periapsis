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

## Runtime ownership

`game/hold.gd` loads each model once through GLTFDocument and duplicates the model for repeated cargo. It adds lights, signs, service cabinet and collision shapes. The pilot is built separately in `game/suit.gd` from reusable geometry and materials so joint transforms can change at runtime. See [player controller](player-controller.md).

Changing a model alone will not move its collision shapes. Match origin, dimensions and placement in both the generator and the scene builder. Register climbable shapes explicitly. Preserve cargo and handhold ordering because checkpoints store array indices. A change to that ordering requires a checkpoint migration or version change.

## Packaging and checks

Mac launches use the checked-in GLBs directly. `build-android.sh` stages the same bytes with a .bytes extension, includes them in the Android preset and selects hold.tscn at startup. The loader reads the buffer to avoid a second editor import path. The build verifies four model entries and the arm64 library.

When geometry changes, inspect the generated model diff and run the hold and traversal tests. Check that the standing pilot stops beneath the bridge, the crouched pilot passes and the stairs still join the landing. Test roll and rotation against the collision shapes. A valid APK alone cannot establish those interactions.

## Station connection

tools/hold.py leaves a six-metre opening in the rear wall with a 3.8 m lintel. Match the collision boxes in hold.gd and the dock in atrium.gd when changing the mesh. The connected walk test crosses both ways. Test zero-gravity wall grips beside the opening. The Android build stages the rebuilt GLB and adds compiled speech and credential helpers to a temporary debug template before signing.

## Proposed station kit

Start the [atrium](station.md) with metre-scale primitives and simple collision. Replace repeating floor bays, gallery rails, stairs, glazing and planters with modular assets once walking distances feel right. Keep robot joints and sensors independently movable. Test one rigged civilian and one creature before multiplying variants. Record licences, texture budgets, animation sources and phone frame times.
