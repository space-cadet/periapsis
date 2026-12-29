"""Generate modular 4 m metre-grid station architecture & supply kit GLBs for Asterion (0.8.3 - 0.8.5).

Run from repository root:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/station_kit.py

Outputs:
    art/corridor_bay/corridor_bay.{blend,glb}      (4 m x 3.6 m x 3.6 m modular corridor segment)
    art/airlock_door/airlock_door.{blend,glb}      (4 m bulkhead frame + separate DoorLeaf_L / DoorLeaf_R)
    art/supply_cabinet/supply_cabinet.{blend,glb}  (0.8.3 interactive ammo & med replenishment station)
"""
from math import radians
from pathlib import Path
import sys
import bpy
from mathutils import Vector

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools"))
import blender_audit

ART_DIR = REPO_ROOT / "art"

PALETTE = {
    "HullWhite": ((0.70, 0.74, 0.76, 1.0), 0.16, 0.42, None),
    "WallSlate": ((0.20, 0.24, 0.29, 1.0), 0.58, 0.44, None),
    "DeckDark": ((0.09, 0.11, 0.14, 1.0), 0.48, 0.62, None),
    "TrimSteel": ((0.38, 0.43, 0.48, 1.0), 0.85, 0.30, None),
    "HazardOrange": ((0.92, 0.36, 0.11, 1.0), 0.08, 0.36, None),
    "MedGreen": ((0.16, 0.86, 0.48, 1.0), 0.0, 0.22, (0.18, 0.92, 0.52, 1.0)),
    "LightStrip": ((0.72, 0.92, 1.0, 1.0), 0.0, 0.18, (0.76, 0.94, 1.0, 1.0)),
    "WarnAmber": ((0.98, 0.68, 0.16, 1.0), 0.0, 0.20, (1.0, 0.70, 0.18, 1.0)),
}


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_mat(name: str):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    c, m, r, e = PALETTE[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = c
        bsdf.inputs["Metallic"].default_value = m
        bsdf.inputs["Roughness"].default_value = r
        if e is not None:
            bsdf.inputs["Emission Color"].default_value = e
            bsdf.inputs["Emission Strength"].default_value = 3.2
    return mat


def add_box(name, loc, size, mat_name, rot=(0, 0, 0), bevel=0.012):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 1
        mod.limit_method = "ANGLE"
        mod.angle_limit = radians(30.0)
    obj.data.materials.append(get_mat(mat_name))
    return obj


def join_group(name: str, objs: list):
    for obj in objs:
        bpy.context.view_layer.objects.active = obj
        for mod in list(obj.modifiers):
            try:
                bpy.ops.object.modifier_apply(modifier=mod.name)
            except Exception:
                pass
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = name
    joined.data.name = f"{name}_Mesh"
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.uv.smart_project(angle_limit=radians(66.0), island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return joined


def export_kit(asset_id: str, objects: list, views=None, add_floor=False):
    out_dir = ART_DIR / asset_id
    out_dir.mkdir(parents=True, exist_ok=True)
    metrics = blender_audit.collect_scene_metrics(objects)
    metrics["nodes"] = [o.name for o in objects]
    bpy.ops.wm.save_as_mainfile(filepath=str(out_dir / f"{asset_id}.blend"))
    glb_path = out_dir / f"{asset_id}.glb"
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.export_scene.gltf(
        filepath=str(glb_path),
        use_selection=True,
        export_format="GLB",
        export_apply=True,
        export_yup=True,
        export_normals=True,
        export_materials="EXPORT",
    )
    glb_kb = round(glb_path.stat().st_size / 1024.0, 1)
    metrics["glb_kb"] = glb_kb
    metrics["asset_id"] = asset_id
    print(f"[STATION_KIT] {asset_id}: {glb_kb} KB | {metrics['verts']} v / {metrics['tris']} t | size={metrics['size_m']} m")

    target = Vector(metrics["center_m"])
    sx, sy, sz = metrics["size_m"]
    radius = max(sx, sy, sz) * 0.56
    if views is None:
        views = [
            ("three_quarter", 36, 14, 2.35),
            ("front", 0, 8, 2.35),
            ("right", 90, 8, 2.55),
        ]
    blender_audit.render_orbit_views(out_dir / "renders", target=target, radius=radius, views=views, res_x=640, res_y=460, add_floor=add_floor)
    blender_audit.write_audit_json(out_dir / "audit.json", metrics)


def build_corridor_bay():
    """Modular 4 m straight corridor bay (width 3.6 m, clear height 3.2 m, floor top at z=0)."""
    clear_scene()
    p = []
    # Deck floor slab (top surface z = 0.0)
    p.append(add_box("FloorSlab", (0, 0, -0.10), (3.6, 4.0, 0.20), "DeckDark", bevel=0.01))
    # Subtle side guide strips
    for side in (-1, 1):
        p.append(add_box(f"FloorRail_{side}", (side * 1.48, 0, 0.01), (0.14, 4.0, 0.02), "TrimSteel", bevel=0.004))
        p.append(add_box(f"FloorStrip_{side}", (side * 1.38, 0, 0.012), (0.04, 3.84, 0.015), "HazardOrange", bevel=0.002))
        # Outer wall panel + structural ribs
        p.append(add_box(f"Wall_{side}", (side * 1.80, 0, 1.60), (0.18, 4.0, 3.20), "HullWhite", bevel=0.01))
        p.append(add_box(f"Dado_{side}", (side * 1.70, 0, 0.56), (0.06, 3.92, 1.04), "WallSlate", bevel=0.01))
        for ry in (-1.85, -0.0, 1.85):
            p.append(add_box(f"Rib_{side}_{ry}", (side * 1.65, ry, 1.60), (0.20, 0.22, 3.20), "WallSlate", bevel=0.016))
        # Overhead light cove
        p.append(add_box(f"CeilingLight_{side}", (side * 1.15, 0, 3.12), (0.16, 3.40, 0.06), "LightStrip", bevel=0.004))
    # Chamfered ceiling deck + cross beam
    p.append(add_box("Ceiling", (0, 0, 3.28), (3.8, 4.0, 0.18), "WallSlate", bevel=0.01))
    for ry in (-1.85, 1.85):
        p.append(add_box(f"Beam_{ry}", (0, ry, 3.10), (3.5, 0.24, 0.20), "DeckDark", bevel=0.014))

    bay = join_group("CorridorBay", p)
    export_kit("corridor_bay", [bay], views=[("interior_34", 18, 6, 1.9), ("three_quarter", 38, 20, 2.65)])


def build_airlock_door():
    """Modular 4 m bulkhead frame + separate sliding DoorLeaf_L / DoorLeaf_R nodes."""
    clear_scene()
    frame_parts = [
        add_box("FrameLeft", (-1.42, 0, 1.60), (0.96, 0.42, 3.20), "WallSlate", bevel=0.02),
        add_box("FrameRight", (1.42, 0, 1.60), (0.96, 0.42, 3.20), "WallSlate", bevel=0.02),
        add_box("FrameLintel", (0, 0, 2.86), (2.00, 0.44, 0.68), "WallSlate", bevel=0.02),
        add_box("Threshold", (0, 0, 0.03), (2.00, 0.46, 0.06), "TrimSteel", bevel=0.008),
        add_box("HazardBarL", (-0.98, -0.22, 1.28), (0.08, 0.04, 2.40), "HazardOrange", bevel=0.004),
        add_box("HazardBarR", (0.98, -0.22, 1.28), (0.08, 0.04, 2.40), "HazardOrange", bevel=0.004),
        add_box("StatusBeacon", (0, -0.23, 2.74), (0.48, 0.05, 0.09), "MedGreen", bevel=0.006),
        add_box("Keypad", (1.18, -0.23, 1.26), (0.16, 0.06, 0.24), "DeckDark", bevel=0.008),
        add_box("KeypadScreen", (1.18, -0.262, 1.29), (0.10, 0.01, 0.11), "LightStrip", bevel=0.002),
    ]
    frame = join_group("AirlockFrame", frame_parts)

    leaf_l = join_group("DoorLeaf_L", [
        add_box("LeafLBody", (-0.48, 0, 1.29), (0.94, 0.14, 2.46), "HullWhite", bevel=0.015),
        add_box("LeafLTrim", (-0.12, -0.078, 1.29), (0.12, 0.025, 2.28), "HazardOrange", bevel=0.004),
        add_box("LeafLGlass", (-0.46, -0.078, 1.62), (0.34, 0.02, 0.46), "DeckDark", bevel=0.005),
    ])
    leaf_r = join_group("DoorLeaf_R", [
        add_box("LeafRBody", (0.48, 0, 1.29), (0.94, 0.14, 2.46), "HullWhite", bevel=0.015),
        add_box("LeafRTrim", (0.12, -0.078, 1.29), (0.12, 0.025, 2.28), "HazardOrange", bevel=0.004),
        add_box("LeafRGlass", (0.46, -0.078, 1.62), (0.34, 0.02, 0.46), "DeckDark", bevel=0.005),
    ])
    for leaf in (leaf_l, leaf_r):
        leaf.parent = frame
        leaf.matrix_parent_inverse = frame.matrix_world.inverted()

    export_kit("airlock_door", [frame, leaf_l, leaf_r], views=[("front", 0, 8, 2.5), ("three_quarter", 34, 14, 2.5)], add_floor=True)


def build_supply_cabinet():
    """0.8.3 interactive ammo & medkit replenishment cabinet (1.3 m wide x 1.9 m tall)."""
    clear_scene()
    p = [
        add_box("Body", (0, 0, 0.95), (1.28, 0.46, 1.90), "WallSlate", bevel=0.02),
        add_box("BasePlinth", (0, -0.02, 0.08), (1.32, 0.50, 0.16), "DeckDark", bevel=0.01),
        add_box("Header", (0, -0.04, 1.84), (1.32, 0.52, 0.18), "HullWhite", bevel=0.014),
        # Left bay: Medkit dispenser (green status bar)
        add_box("MedDoor", (-0.31, -0.23, 1.02), (0.56, 0.05, 1.18), "HullWhite", bevel=0.012),
        add_box("MedStrip", (-0.31, -0.26, 1.50), (0.42, 0.02, 0.06), "MedGreen", bevel=0.004),
        add_box("MedCrossH", (-0.31, -0.262, 1.12), (0.20, 0.02, 0.06), "MedGreen", bevel=0.003),
        add_box("MedCrossV", (-0.31, -0.262, 1.12), (0.06, 0.02, 0.20), "MedGreen", bevel=0.003),
        # Right bay: Ammo locker (amber status bar)
        add_box("AmmoDoor", (0.31, -0.23, 1.02), (0.56, 0.05, 1.18), "DeckDark", bevel=0.012),
        add_box("AmmoStrip", (0.31, -0.26, 1.50), (0.42, 0.02, 0.06), "WarnAmber", bevel=0.004),
        add_box("AmmoLatch", (0.12, -0.265, 1.02), (0.05, 0.04, 0.22), "TrimSteel", bevel=0.005),
        add_box("HazardBase", (0, -0.245, 0.30), (1.16, 0.03, 0.10), "HazardOrange", bevel=0.004),
    ]
    cab = join_group("SupplyCabinet", p)
    export_kit("supply_cabinet", [cab], views=[("front", 0, 8, 2.55), ("three_quarter", 34, 14, 2.55)], add_floor=True)


def main():
    build_corridor_bay()
    build_airlock_door()
    build_supply_cabinet()


if __name__ == "__main__":
    main()
