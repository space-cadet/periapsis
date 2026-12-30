"""Generate sculptural civilian furnishings & landmarks for Asterion's Atrium:
    1. art/atrium_bench/atrium_bench.{blend,glb}      (2.4 m cantilevered wood/steel station bench with underglow)
    2. art/info_kiosk/info_kiosk.{blend,glb}          (freestanding holographic station directory touch kiosk)
    3. art/atrium_planter/atrium_planter.{blend,glb}  (architectural chamfered planter with sculpted flora)

Run from repository root:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/atrium_furniture_kit.py
"""
from math import cos, pi, radians, sin
from pathlib import Path
import sys
import bpy
import bmesh
from mathutils import Vector

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools"))
import blender_audit

ART_DIR = REPO_ROOT / "art"

PALETTE = {
    "PearlBody":   ((0.84, 0.83, 0.77, 1.0), 0.10, 0.36, None, "panel"),
    "SlateSteel":  ((0.15, 0.30, 0.40, 1.0), 0.72, 0.30, None, "brushed"),
    "DarkAnodized":((0.08, 0.10, 0.13, 1.0), 0.82, 0.34, None, "brushed"),
    "WarmWood":    ((0.62, 0.40, 0.22, 1.0), 0.04, 0.56, None, "brushed"),
    "CopperTrim":  ((0.86, 0.54, 0.26, 1.0), 0.90, 0.24, None, "brushed"),
    "SoilDark":    ((0.12, 0.09, 0.07, 1.0), 0.0,  0.94, None, "rubber"),
    "StemBark":    ((0.26, 0.19, 0.12, 1.0), 0.0,  0.80, None, "rubber"),
    "LeafDeep":    ((0.14, 0.46, 0.28, 1.0), 0.02, 0.52, None, None),
    "LeafLight":   ((0.28, 0.66, 0.38, 1.0), 0.02, 0.46, None, None),
    "WarmGlow":    ((1.0, 0.88, 0.64, 1.0),  0.0,  0.14, (1.0, 0.86, 0.58, 1.0), None),
    "HoloCyan":    ((0.22, 0.92, 1.0, 1.0),  0.0,  0.10, (0.24, 0.94, 1.0, 1.0), None),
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
            bsdf.inputs["Emission Strength"].default_value = 4.2
    if tex_style:
        blender_audit.apply_micro_pbr_maps(mat, style=tex_style, scale=2.4, normal_strength=0.22)
    return mat


def box(name, loc, size, mat_name, rot=(0, 0, 0), bevel=0.010):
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


def cyl(name, loc, r1, r2, depth, mat_name, rot=(0, 0, 0), verts=20):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(get_mat(mat_name))
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def torus(name, loc, major_r, minor_r, mat_name, rot=(0, 0, 0), seg=28):
    bpy.ops.mesh.primitive_torus_add(major_radius=major_r, minor_radius=minor_r, major_segments=seg, minor_segments=10, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(get_mat(mat_name))
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def make_leaf(name, origin, length, width, yaw, pitch, mat_name):
    """Curved tapered botanical leaf blade."""
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    bm = bmesh.new()
    segs = 5
    rings = []
    for i in range(segs + 1):
        t = i / float(segs)
        w = width * sin(t * pi) ** 0.78
        y = t * length
        z = sin(t * pi * 0.9) * length * 0.24 - t * t * length * 0.16
        v_l = bm.verts.new(Vector((-w * 0.5, y, z + w * 0.10)))
        v_c = bm.verts.new(Vector((0.0, y, z)))
        v_r = bm.verts.new(Vector((w * 0.5, y, z + w * 0.10)))
        rings.append((v_l, v_c, v_r))
    for i in range(segs):
        a, b = rings[i], rings[i + 1]
        bm.faces.new((a[0], a[1], b[1], b[0]))
        bm.faces.new((a[1], a[2], b[2], b[1]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    # Thicken slightly with solidify so both sides render cleanly in glTF
    sol = obj.modifiers.new("Solidify", "SOLIDIFY")
    sol.thickness = 0.012
    obj.location = origin
    obj.rotation_euler = (radians(pitch), 0.0, radians(yaw))
    obj.data.materials.append(get_mat(mat_name))
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def finalize(asset_id: str, parts: list, views):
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
    print(f"[ATRIUM_FURN] {asset_id}: {glb_kb} KB | {metrics['verts']} v / {metrics['tris']} t | size={metrics['size_m']} m | min={metrics['min_m']}")

    target = Vector(metrics["center_m"])
    sx, sy, sz = metrics["size_m"]
    radius = max(sx, sy, sz) * 0.56
    blender_audit.render_orbit_views(out_dir / "renders", target=target, radius=radius, views=views, res_x=680, res_y=540, add_floor=True)
    blender_audit.write_audit_json(out_dir / "audit.json", metrics)


def build_atrium_bench():
    """Sculptural 2.4 m warm-wood & slate-steel cantilevered Atrium bench with recessed warm underglow."""
    clear_scene()
    p = [
        # Heavy recessed plinth legs
        box("Leg_L", (-0.84, 0.0, 0.19), (0.14, 0.48, 0.38), "DarkAnodized", bevel=0.015),
        box("Leg_R", (0.84, 0.0, 0.19), (0.14, 0.48, 0.38), "DarkAnodized", bevel=0.015),
        box("LegFoot_L", (-0.84, 0.0, 0.02), (0.24, 0.58, 0.04), "SlateSteel", bevel=0.008),
        box("LegFoot_R", (0.84, 0.0, 0.02), (0.24, 0.58, 0.04), "SlateSteel", bevel=0.008),
        # Central spine beam & warm under-bench glow strip
        box("SpineBeam", (0.0, 0.0, 0.36), (2.28, 0.34, 0.09), "SlateSteel", bevel=0.012),
        box("UnderGlow", (0.0, 0.0, 0.31), (1.96, 0.14, 0.025), "WarmGlow", bevel=0.004),
    ]
    # Five curved-edge warm timber seat slats
    for si in range(5):
        sy = -0.24 + si * 0.12
        p.append(box(f"Slat_{si}", (0.0, sy, 0.45), (2.42, 0.098, 0.048), "WarmWood", bevel=0.010))
    # Copper end-caps & armrest dividers
    for ax in (-1.18, 0.0, 1.18):
        p.append(box(f"ArmFrame_{ax}", (ax, 0.02, 0.55), (0.055, 0.48, 0.18), "DarkAnodized", bevel=0.008))
        p.append(box(f"ArmCap_{ax}", (ax, 0.02, 0.645), (0.068, 0.50, 0.024), "CopperTrim", bevel=0.005))

    finalize("atrium_bench", p, views=[("three_quarter", 36, 16, 2.7), ("front", 0, 10, 2.7)])


def build_info_kiosk():
    """Freestanding holographic station directory touch kiosk (~2.25 m tall, base z = 0)."""
    clear_scene()
    p = [
        # Chamfered weighted base plinth + cyan indicator ring
        cyl("BasePlinth", (0.0, 0.0, 0.05), 0.52, 0.46, 0.10, "DarkAnodized", verts=8),
        cyl("BaseRing", (0.0, 0.0, 0.105), 0.44, 0.42, 0.024, "HoloCyan", verts=8),
        # Sculpted tapered pedestal column
        box("PedestalRear", (0.0, 0.12, 0.68), (0.42, 0.24, 1.18), "SlateSteel", bevel=0.022),
        box("PedestalPearl", (0.0, 0.02, 0.64), (0.34, 0.18, 1.06), "PearlBody", bevel=0.018),
        box("CopperAccent", (0.0, -0.075, 0.62), (0.06, 0.03, 0.88), "CopperTrim", bevel=0.006),
        # Angled dual-bezel touch console desk
        box("ConsoleBody", (0.0, -0.08, 1.18), (0.78, 0.46, 0.08), "DarkAnodized", rot=(radians(-28), 0, 0), bevel=0.012),
        box("ConsoleScreen", (0.0, -0.11, 1.225), (0.68, 0.36, 0.025), "HoloCyan", rot=(radians(-28), 0, 0), bevel=0.003),
        # Vertical glass/hologram mast rising to overhead directory ring
        box("MastL", (-0.34, 0.16, 1.56), (0.06, 0.12, 0.96), "SlateSteel", bevel=0.010),
        box("MastR", (0.34, 0.16, 1.56), (0.06, 0.12, 0.96), "SlateSteel", bevel=0.010),
        box("HeaderPanel", (0.0, 0.16, 1.98), (0.88, 0.10, 0.22), "DarkAnodized", bevel=0.014),
        box("HeaderGlow", (0.0, 0.105, 1.98), (0.74, 0.02, 0.10), "HoloCyan", bevel=0.004),
        # Floating holographic ring emblem above console
        torus("HoloRing", (0.0, 0.02, 1.66), 0.20, 0.016, "HoloCyan", rot=(radians(90), 0, 0), seg=32),
        torus("HoloInner", (0.0, 0.02, 1.66), 0.12, 0.010, "CopperTrim", rot=(radians(90), radians(25), 0), seg=24),
    ]
    finalize("info_kiosk", p, views=[("three_quarter", 34, 12, 3.0), ("front", 0, 8, 3.0)])


def build_atrium_planter():
    """Sculptural chamfered octagonal Atrium planter with layered branching alien/terrarium flora (~2.3 m tall)."""
    clear_scene()
    p = [
        # Stepped architectural planter vessel
        cyl("Plinth", (0.0, 0.0, 0.06), 1.04, 1.00, 0.12, "DarkAnodized", verts=8),
        cyl("Vessel", (0.0, 0.0, 0.44), 0.96, 1.12, 0.64, "PearlBody", verts=8),
        cyl("Rim", (0.0, 0.0, 0.78), 1.16, 1.16, 0.08, "SlateSteel", verts=8),
        cyl("CopperBand", (0.0, 0.0, 0.60), 1.07, 1.08, 0.05, "CopperTrim", verts=8),
        cyl("WarmEdgeGlow", (0.0, 0.0, 0.13), 1.01, 1.01, 0.03, "WarmGlow", verts=8),
        cyl("SoilBed", (0.0, 0.0, 0.74), 0.98, 0.98, 0.08, "SoilDark", verts=12),
    ]
    # Multi-stemmed curved botanical shrub
    for idx, (ox, oy, h, lean_x, lean_y) in enumerate([
        (0.0, 0.0, 1.18, 0.06, -0.04),
        (-0.34, 0.22, 0.88, -0.18, 0.14),
        (0.36, -0.18, 0.94, 0.18, -0.10),
    ]):
        p.append(cyl(f"Stem_{idx}", (ox, oy, 0.76 + h * 0.5), 0.065, 0.028, h, "StemBark", rot=(radians(lean_y * 65), radians(lean_x * 65), 0), verts=12))
        crown_z = 0.76 + h * 0.92
        crown_x = ox + lean_x * 0.5
        crown_y = oy + lean_y * 0.5
        for li in range(7):
            yaw = li * (360.0 / 7.0) + idx * 24.0
            pitch = 18.0 + (li % 3) * 16.0
            llen = 0.58 + (li % 2) * 0.18
            lmat = "LeafLight" if li % 2 == 0 else "LeafDeep"
            p.append(make_leaf(f"Leaf_{idx}_{li}", (crown_x, crown_y, crown_z - (li % 2) * 0.10), llen, 0.20, yaw, pitch, lmat))
    # Lower groundcover rosette leaves around base
    for li in range(10):
        yaw = li * 36.0
        p.append(make_leaf(f"BaseLeaf_{li}", (cos(radians(yaw)) * 0.42, sin(radians(yaw)) * 0.42, 0.80), 0.46, 0.17, yaw - 90.0, 26.0, "LeafDeep" if li % 2 == 0 else "LeafLight"))

    finalize("atrium_planter", p, views=[("three_quarter", 36, 18, 3.0), ("front", 0, 14, 3.0)])


def main():
    build_atrium_bench()
    build_info_kiosk()
    build_atrium_planter()


if __name__ == "__main__":
    main()
