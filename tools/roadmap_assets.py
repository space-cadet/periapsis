"""Generate 0.8.3 - 0.8.6 roadmap GLBs for Asterion (metric, Y-up glTF, floor Z=0, front -Y -> Godot +Z).

Run from repository root:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/roadmap_assets.py

Outputs:
  0.8.3 Loose supply drops (<30 KB each, floor Z=0):
    art/ammo_pack_rifle/ammo_pack_rifle.{blend,glb}   (~0.30 x 0.22 x 0.16 m, amber band)
    art/ammo_pack_pistol/ammo_pack_pistol.{blend,glb} (~0.24 x 0.18 x 0.14 m, cyan band)
    art/medkit_pack/medkit_pack.{blend,glb}           (~0.30 x 0.22 x 0.16 m, mint band)
  0.8.5 Research Lab interior (<150 KB each, floor Z=0):
    art/lab_bench/lab_bench.{blend,glb}               (~2.40 x 0.90 x 0.95 m)
    art/containment_pod/containment_pod.{blend,glb}   (~1.60 x 1.60 x 2.40 m, glass cylinder)
  0.8.6 Station Systems (<150 KB each, front -Y):
    art/breaker_panel/breaker_panel.{blend,glb}       (~0.70 x 0.22 x 1.10 m, back flush Y=0, StatusStrip node)
    art/gravity_console/gravity_console.{blend,glb}   (~0.80 x 0.55 x 1.30 m, floor Z=0, StatusStrip node)
"""
from math import cos, pi, radians, sin
from pathlib import Path
import sys
import bpy
from mathutils import Vector

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools"))
import blender_audit

ART_DIR = REPO_ROOT / "art"

PALETTE = {
    "HullWhite": ((0.74, 0.78, 0.79, 1.0), 0.16, 0.40, None),
    "SlateMetal": ((0.18, 0.22, 0.27, 1.0), 0.68, 0.38, None),
    "DeckDark": ((0.06, 0.08, 0.10, 1.0), 0.32, 0.62, None),
    "Steel": ((0.40, 0.45, 0.50, 1.0), 0.90, 0.26, None),
    "HazardOrange": ((0.92, 0.36, 0.11, 1.0), 0.08, 0.34, None),
    "AmberGlow": ((1.0, 0.68, 0.14, 1.0), 0.0, 0.20, (1.0, 0.70, 0.16, 1.0)),
    "CyanGlow": ((0.18, 0.92, 1.0, 1.0), 0.0, 0.18, (0.22, 0.94, 1.0, 1.0)),
    "MintGlow": ((0.16, 0.92, 0.56, 1.0), 0.0, 0.20, (0.18, 0.96, 0.58, 1.0)),
    "PodGlass": ((0.08, 0.32, 0.38, 1.0), 0.15, 0.06, (0.10, 0.48, 0.58, 1.0)),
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
            bsdf.inputs["Emission Strength"].default_value = 0.45 if name == "PodGlass" else 3.4
        if name == "PodGlass":
            bsdf.inputs["Alpha"].default_value = 0.34
            mat.blend_method = "BLEND" if hasattr(mat, "blend_method") else "OPAQUE"
    return mat


def add_box(name, loc, size, mat_name, rot=(0, 0, 0), bevel=0.0):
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


def add_cyl(name, loc, radius, depth, mat_name, rot=(0, 0, 0), verts=16, bevel=0.0):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    if bevel > 0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 1
        mod.limit_method = "ANGLE"
        mod.angle_limit = radians(30.0)
    obj.data.materials.append(get_mat(mat_name))
    for poly in obj.data.polygons:
        poly.use_smooth = True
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


def export_asset(asset_id: str, objs: list, views=None, add_floor=True):
    out_dir = ART_DIR / asset_id
    out_dir.mkdir(parents=True, exist_ok=True)
    metrics = blender_audit.collect_scene_metrics(objs)
    metrics["nodes"] = [o.name for o in objs]
    bpy.ops.wm.save_as_mainfile(filepath=str(out_dir / f"{asset_id}.blend"))
    glb_path = out_dir / f"{asset_id}.glb"
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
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
    print(f"[ROADMAP] {asset_id}: {glb_kb} KB | {metrics['verts']} v / {metrics['tris']} t | size={metrics['size_m']} m | min={metrics['min_m']}")

    target = Vector(metrics["center_m"])
    sx, sy, sz = metrics["size_m"]
    radius = max(sx, sy, sz) * 0.58
    if views is None:
        views = [("three_quarter", 36, 18, 2.75)]
    blender_audit.render_orbit_views(out_dir / "renders", target=target, radius=radius, views=views, res_x=560, res_y=420, add_floor=add_floor)
    blender_audit.write_audit_json(out_dir / "audit.json", metrics)


# --- 0.8.3 Loose Supply Drops (<30 KB each, floor Z=0) ---

def build_supply_pack(asset_id: str, w: float, d: float, h: float, body_mat: str, lid_mat: str, glow_mat: str, cross: bool = False):
    clear_scene()
    p = [
        add_box("Base", (0, 0, h * 0.42), (w, d, h * 0.84), body_mat, bevel=0.006),
        add_box("Lid", (0, 0, h * 0.88), (w * 0.96, d * 0.94, h * 0.24), lid_mat, bevel=0.005),
        # Continuous distinct emissive band wrapping pack sides
        add_box("GlowBand", (0, 0, h * 0.52), (w + 0.006, d + 0.006, h * 0.14), glow_mat),
        add_box("Handle", (0, d * 0.34, h * 0.96), (w * 0.38, 0.022, 0.022), "Steel"),
    ]
    if cross:
        p.append(add_box("CrossH", (0, 0, h + 0.002), (0.095, 0.028, 0.008), glow_mat))
        p.append(add_box("CrossV", (0, 0, h + 0.002), (0.028, 0.095, 0.008), glow_mat))
    else:
        for side in (-1, 1):
            p.append(add_box(f"Latch_{side}", (side * w * 0.34, -d * 0.505, h * 0.62), (0.028, 0.012, h * 0.34), "Steel"))
    pack = join_group(asset_id, p)
    export_asset(asset_id, [pack])


# --- 0.8.5 Research Lab Interior ---

def build_lab_bench():
    clear_scene()
    p = [
        # Dark chemical-resistant bench top (2.40 x 0.90 m, top at z = 0.95)
        add_box("Top", (0, 0, 0.915), (2.40, 0.90, 0.07), "DeckDark", bevel=0.008),
        add_box("TopEdge", (0, -0.452, 0.915), (2.40, 0.012, 0.036), "HazardOrange"),
        # Four heavy steel legs (resting at z = 0.0)
        add_box("LegFL", (-1.08, -0.36, 0.44), (0.09, 0.09, 0.88), "SlateMetal"),
        add_box("LegFR", (1.08, -0.36, 0.44), (0.09, 0.09, 0.88), "SlateMetal"),
        add_box("LegBL", (-1.08, 0.36, 0.44), (0.09, 0.09, 0.88), "SlateMetal"),
        add_box("LegBR", (1.08, 0.36, 0.44), (0.09, 0.09, 0.88), "SlateMetal"),
        # Lower shelf + drawer cabinet
        add_box("Shelf", (0, 0, 0.24), (2.22, 0.72, 0.04), "SlateMetal"),
        add_box("Cabinet", (-0.68, 0.0, 0.64), (0.72, 0.72, 0.48), "HullWhite", bevel=0.008),
        add_box("DrawerHandle", (-0.68, -0.37, 0.72), (0.28, 0.024, 0.028), "Steel"),
        # Tabletop sample rack + tilted console pad
        add_box("SampleRack", (0.76, 0.14, 0.99), (0.48, 0.22, 0.08), "SlateMetal"),
        add_cyl("Vial1", (0.64, 0.14, 1.09), 0.028, 0.16, "PodGlass", verts=10),
        add_cyl("Vial2", (0.76, 0.14, 1.09), 0.028, 0.16, "MintGlow", verts=10),
        add_cyl("Vial3", (0.88, 0.14, 1.09), 0.028, 0.16, "CyanGlow", verts=10),
        add_box("PadStand", (0.05, 0.18, 1.03), (0.14, 0.14, 0.16), "SlateMetal"),
        add_box("PadScreen", (0.05, 0.12, 1.14), (0.42, 0.03, 0.26), "CyanGlow", rot=(radians(24), 0, 0)),
    ]
    bench = join_group("LabBench", p)
    export_asset("lab_bench", [bench], views=[("three_quarter", 36, 18, 2.55)])


def build_containment_pod():
    clear_scene()
    p = [
        # Octagonal armored base (floor z = 0.0, diameter 1.60 m)
        add_cyl("BasePlinth", (0, 0, 0.14), 0.80, 0.28, "SlateMetal", verts=8, bevel=0.015),
        add_cyl("BaseRing", (0, 0, 0.30), 0.68, 0.06, "HazardOrange", verts=12),
        add_cyl("InnerStage", (0, 0, 0.38), 0.42, 0.10, "DeckDark", verts=12),
        add_cyl("InnerGlow", (0, 0, 0.435), 0.32, 0.02, "CyanGlow", verts=12),
        # Transparent specimen cylinder
        add_cyl("GlassTube", (0, 0, 1.24), 0.56, 1.62, "PodGlass", verts=18),
        # Top crown manifold (top z = 2.40 m)
        add_cyl("TopRing", (0, 0, 2.08), 0.70, 0.12, "HullWhite", verts=12),
        add_cyl("TopCap", (0, 0, 2.26), 0.78, 0.28, "SlateMetal", verts=8, bevel=0.015),
        add_cyl("TopBeacon", (0, 0, 2.40), 0.22, 0.03, "MintGlow", verts=12),
    ]
    # 4 vertical structural ribs around the glass cylinder
    for k in range(4):
        a = radians(k * 90 + 45)
        p.append(add_box(f"Rib_{k}", (0.62 * cos(a), 0.62 * sin(a), 1.22), (0.09, 0.09, 1.84), "DeckDark", rot=(0, 0, a)))
    pod = join_group("ContainmentPod", p)
    export_asset("containment_pod", [pod], views=[("three_quarter", 36, 14, 2.75)])


# --- 0.8.6 Station Systems ---

def build_breaker_panel():
    """Wall-mounted power circuit box (~0.70 x 0.22 x 1.10 m), BACK flush at Blender Y=0, FRONT facing -Y."""
    clear_scene()
    body_parts = [
        # Back plate flush at y = 0.0; box depth 0.20 extends to y = -0.20
        add_box("Chassis", (0, -0.10, 0.55), (0.70, 0.20, 1.10), "SlateMetal", bevel=0.012),
        add_box("DoorFace", (0, -0.205, 0.51), (0.62, 0.025, 0.88), "HullWhite", bevel=0.008),
        add_box("HeaderTrim", (0, -0.205, 1.02), (0.64, 0.028, 0.12), "HazardOrange"),
        add_box("Handle", (0.24, -0.225, 0.52), (0.04, 0.028, 0.18), "Steel"),
        # Breaker lever bank
        add_box("Lever1", (-0.12, -0.225, 0.56), (0.07, 0.025, 0.11), "DeckDark"),
        add_box("Lever2", (0.0, -0.225, 0.56), (0.07, 0.025, 0.11), "DeckDark"),
        add_box("Lever3", (0.12, -0.225, 0.56), (0.07, 0.025, 0.11), "DeckDark"),
        # Top conduit collar
        add_cyl("Conduit", (-0.18, -0.10, 1.13), 0.055, 0.08, "Steel", verts=10),
    ]
    panel = join_group("breaker_panel", body_parts)
    # Separate named child node for live power state coloring
    status = add_box("StatusStrip", (0, -0.222, 0.88), (0.48, 0.018, 0.065), "AmberGlow")
    status.parent = panel
    status.matrix_parent_inverse = panel.matrix_world.inverted()
    export_asset("breaker_panel", [panel, status], views=[("three_quarter", 32, 12, 2.75)], add_floor=False)


def build_gravity_console():
    """Floor pedestal local-gravity controller (~0.80 x 0.55 x 1.30 m), floor Z=0, front -Y."""
    clear_scene()
    body_parts = [
        # Armored floor plinth + pedestal column
        add_box("Plinth", (0, 0, 0.07), (0.80, 0.55, 0.14), "DeckDark", bevel=0.012),
        add_box("Column", (0, 0.04, 0.56), (0.58, 0.36, 0.88), "SlateMetal", bevel=0.014),
        add_box("FrontArmor", (0, -0.15, 0.52), (0.46, 0.05, 0.62), "HullWhite", bevel=0.008),
        add_box("HazardBase", (0, -0.276, 0.07), (0.72, 0.016, 0.06), "HazardOrange"),
        # Angled control desk (front faces -Y upward)
        add_box("Deck", (0, -0.02, 1.06), (0.76, 0.50, 0.14), "HullWhite", rot=(radians(24), 0, 0), bevel=0.012),
        add_box("ScreenBezel", (0, -0.01, 1.13), (0.54, 0.30, 0.03), "DeckDark", rot=(radians(24), 0, 0)),
        add_box("ControlLever", (0.28, -0.10, 1.14), (0.04, 0.04, 0.12), "HazardOrange", rot=(radians(-12), 0, 0)),
        # Rear stabilizer fin
        add_box("BackFin", (0, 0.24, 0.68), (0.34, 0.12, 0.92), "DeckDark"),
    ]
    console = join_group("gravity_console", body_parts)
    # Separate named child node for live gravity mode indicator
    status = add_box("StatusStrip", (0, -0.01, 1.152), (0.48, 0.22, 0.018), "CyanGlow", rot=(radians(24), 0, 0))
    status.parent = console
    status.matrix_parent_inverse = console.matrix_world.inverted()
    export_asset("gravity_console", [console, status], views=[("three_quarter", 36, 18, 2.75)], add_floor=True)


def main():
    build_supply_pack("ammo_pack_rifle", 0.30, 0.22, 0.16, "SlateMetal", "DeckDark", "AmberGlow", cross=False)
    build_supply_pack("ammo_pack_pistol", 0.24, 0.18, 0.14, "SlateMetal", "DeckDark", "CyanGlow", cross=False)
    build_supply_pack("medkit_pack", 0.30, 0.22, 0.16, "HullWhite", "SlateMetal", "MintGlow", cross=True)
    build_lab_bench()
    build_containment_pod()
    build_breaker_panel()
    build_gravity_console()


if __name__ == "__main__":
    main()
