"""Generate sculptural architectural assets for Asterion's Atrium:
    1. art/atrium_pillar/atrium_pillar.{blend,glb}              (15 m tall ribbed structural column, z=0 base)
    2. art/atrium_light_fixture/atrium_light_fixture.{blend,glb} (4.8 m suspended architectural ceiling luminaire)

Run from repository root:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/atrium_kit.py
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
    "PearlComposite": ((0.84, 0.83, 0.77, 1.0), 0.08, 0.42, None, "panel"),
    "SlateSteel":     ((0.15, 0.34, 0.44, 1.0), 0.72, 0.32, None, "brushed"),
    "DarkAnodized":   ((0.08, 0.11, 0.14, 1.0), 0.82, 0.36, None, "brushed"),
    "CopperTrim":     ((0.86, 0.54, 0.26, 1.0), 0.90, 0.24, None, "brushed"),
    "WarmDiffuser":   ((1.0, 0.95, 0.84, 1.0),  0.0,  0.14, (1.0, 0.94, 0.82, 1.0), None),
    "CoolChannel":    ((0.68, 0.92, 1.0, 1.0),  0.0,  0.16, (0.64, 0.90, 1.0, 1.0), None),
}


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_mat(name: str):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    c, m, r, e, tex_style = PALETTE[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = c
        bsdf.inputs["Metallic"].default_value = m
        bsdf.inputs["Roughness"].default_value = r
        if e is not None:
            bsdf.inputs["Emission Color"].default_value = e
            bsdf.inputs["Emission Strength"].default_value = 3.8
    if tex_style:
        blender_audit.apply_micro_pbr_maps(mat, style=tex_style, scale=2.0, normal_strength=0.22)
    return mat


def box(name, loc, size, mat_name, rot=(0, 0, 0), bevel=0.015):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod.limit_method = "ANGLE"
        mod.angle_limit = radians(28.0)
    obj.data.materials.append(get_mat(mat_name))
    return obj


def cyl(name, loc, r, depth, mat_name, rot=(0, 0, 0), verts=16):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(get_mat(mat_name))
    for poly in obj.data.polygons:
        poly.use_smooth = False
    return obj


def finalize(asset_id: str, parts: list, views, add_floor=False):
    out_dir = ART_DIR / asset_id
    out_dir.mkdir(parents=True, exist_ok=True)
    for obj in parts:
        bpy.context.view_layer.objects.active = obj
        for mod in list(obj.modifiers):
            try:
                bpy.ops.object.modifier_apply(modifier=mod.name)
            except Exception:
                pass
    bpy.ops.object.select_all(action="DESELECT")
    for obj in parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = asset_id
    joined.data.name = f"{asset_id}_Mesh"
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.uv.smart_project(angle_limit=radians(66.0), island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    metrics = blender_audit.collect_scene_metrics([joined])
    bpy.ops.wm.save_as_mainfile(filepath=str(out_dir / f"{asset_id}.blend"))
    glb_path = out_dir / f"{asset_id}.glb"
    bpy.ops.object.select_all(action="DESELECT")
    joined.select_set(True)
    bpy.context.view_layer.objects.active = joined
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
    print(f"[ATRIUM_KIT] {asset_id}: {glb_kb} KB | {metrics['verts']} v / {metrics['tris']} t | size={metrics['size_m']} m")

    target = Vector(metrics["center_m"])
    sx, sy, sz = metrics["size_m"]
    radius = max(sx, sy, sz) * 0.56
    blender_audit.render_orbit_views(out_dir / "renders", target=target, radius=radius, views=views, res_x=640, res_y=520, add_floor=add_floor)
    blender_audit.write_audit_json(out_dir / "audit.json", metrics)


def build_atrium_pillar():
    """Sculptural 15 m structural column replacing plain rectangular Atrium boxes."""
    clear_scene()
    p = [
        # Stepped chamfered plinth (base at z = 0)
        box("PlinthBase", (0, 0, 0.22), (1.16, 0.96, 0.44), "DarkAnodized", bevel=0.04),
        box("PlinthCap",  (0, 0, 0.58), (1.02, 0.84, 0.28), "SlateSteel", bevel=0.03),
        box("PlinthTrim", (0, 0, 0.76), (0.98, 0.80, 0.08), "CopperTrim", bevel=0.015),
        # Central load-bearing slate core
        box("CoreShaft", (0, 0, 7.50), (0.68, 0.54, 14.2), "SlateSteel", bevel=0.03),
        # Flared top capital meeting roof beams at z = 15.0
        box("CapitalTrim", (0, 0, 14.24), (1.00, 0.84, 0.10), "CopperTrim", bevel=0.015),
        box("CapitalMid",  (0, 0, 14.52), (1.12, 0.94, 0.46), "SlateSteel", bevel=0.03),
        box("CapitalTop",  (0, 0, 14.88), (1.28, 1.08, 0.24), "DarkAnodized", bevel=0.03),
    ]
    # Cladding vertical pearl fins + glowing recessed light channels
    for sx in (-1, 1):
        p.append(box(f"CladFin_{sx}", (sx * 0.36, 0.0, 7.50), (0.14, 0.66, 13.4), "PearlComposite", bevel=0.02))
        p.append(box(f"LightSlot_{sx}", (sx * 0.44, 0.0, 7.50), (0.04, 0.09, 12.6), "CoolChannel", bevel=0.005))
    # Horizontal structural collar bands with copper accent seams
    for cz in (4.0, 7.5, 11.0):
        p.append(box(f"Collar_{cz}", (0, 0, cz), (0.94, 0.76, 0.34), "DarkAnodized", bevel=0.025))
        p.append(box(f"CollarCopper_{cz}", (0, 0, cz), (0.97, 0.79, 0.07), "CopperTrim", bevel=0.01))
    # Chamfered front/back stiffening ribs
    for sy in (-1, 1):
        p.append(box(f"Rib_{sy}", (0.0, sy * 0.30, 7.50), (0.28, 0.14, 13.6), "DarkAnodized", bevel=0.02))

    finalize("atrium_pillar", p, views=[("three_quarter", 34, 8, 2.55), ("front", 0, 6, 2.55)], add_floor=True)


def build_atrium_light_fixture():
    """Suspended linear architectural ceiling luminaire (4.8 m x 0.74 m)."""
    clear_scene()
    p = [
        box("Housing", (0, 0, 0.08), (4.80, 0.68, 0.16), "SlateSteel", bevel=0.02),
        box("TopTrim", (0, 0, 0.17), (4.68, 0.56, 0.05), "DarkAnodized", bevel=0.01),
        box("CopperRailF", (0, -0.345, 0.08), (4.72, 0.03, 0.05), "CopperTrim", bevel=0.005),
        box("CopperRailB", (0, 0.345, 0.08), (4.72, 0.03, 0.05), "CopperTrim", bevel=0.005),
        box("Diffuser", (0, 0, -0.01), (4.48, 0.44, 0.05), "WarmDiffuser", bevel=0.01),
    ]
    # Louver baffles across diffuser
    for bx in (-1.6, -0.8, 0.0, 0.8, 1.6):
        p.append(box(f"Baffle_{bx}", (bx, 0, -0.018), (0.06, 0.56, 0.06), "DarkAnodized", bevel=0.008))
    # Suspension hanger rods
    for rx in (-1.9, 1.9):
        p.append(cyl(f"Rod_{rx}", (rx, 0, 0.42), 0.025, 0.48, "DarkAnodized", verts=12))
        p.append(cyl(f"Canopy_{rx}", (rx, 0, 0.66), 0.075, 0.04, "CopperTrim", verts=16))

    finalize("atrium_light_fixture", p, views=[("three_quarter", 36, -18, 2.35), ("side", 90, -10, 2.35)], add_floor=False)


def main():
    build_atrium_pillar()
    build_atrium_light_fixture()


if __name__ == "__main__":
    main()
