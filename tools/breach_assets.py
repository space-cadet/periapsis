"""Generate high-detail models replacing primitive combat actors in Asterion:
  1. art/breach_attacker/breach_attacker.{blend,glb}  (hovering alien intruder from breach.gd)
  2. art/drill_drone/drill_drone.{blend,glb}          (cargo-bay target/defense drone from drill.gd)

Run from repository root:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/breach_assets.py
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
    "CarapaceDark": ((0.06, 0.04, 0.09, 1.0), 0.35, 0.34, None),
    "CarapaceViolet": ((0.28, 0.14, 0.42, 1.0), 0.42, 0.28, None),
    "CarapaceEdge": ((0.48, 0.28, 0.64, 1.0), 0.55, 0.30, None),
    "PlasmaCore": ((0.88, 0.22, 1.0, 1.0), 0.0, 0.12, (0.92, 0.26, 1.0, 1.0)),
    "DroneArmor": ((0.14, 0.18, 0.22, 1.0), 0.78, 0.34, None),
    "DroneShell": ((0.64, 0.68, 0.70, 1.0), 0.25, 0.38, None),
    "DroneSteel": ((0.38, 0.43, 0.49, 1.0), 0.90, 0.26, None),
    "DroneDark": ((0.04, 0.05, 0.07, 1.0), 0.35, 0.55, None),
    "OpticRed": ((1.0, 0.24, 0.14, 1.0), 0.0, 0.15, (1.0, 0.22, 0.12, 1.0)),
    "ThrusterArc": ((0.22, 0.90, 1.0, 1.0), 0.0, 0.15, (0.26, 0.92, 1.0, 1.0)),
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
            bsdf.inputs["Emission Strength"].default_value = 4.6
    if name in ("CarapaceDark", "CarapaceViolet", "CarapaceEdge"):
        blender_audit.apply_micro_pbr_maps(mat, style="rubber", scale=3.0, normal_strength=0.22)
    elif name in ("DroneArmor", "DroneSteel"):
        blender_audit.apply_micro_pbr_maps(mat, style="brushed", scale=2.5, normal_strength=0.24)
    elif name == "DroneShell":
        blender_audit.apply_micro_pbr_maps(mat, style="panel", scale=2.0, normal_strength=0.26)
    return mat


def add_bevel(obj, width=0.008, segments=2):
    mod = obj.modifiers.new("Bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = radians(28.0)


def add_box(name, loc, size, mat_name, rot=(0, 0, 0), bevel=0.006):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0:
        add_bevel(obj, width=bevel, segments=2)
    obj.data.materials.append(get_mat(mat_name))
    return obj


def add_cyl(name, loc, radius, depth, mat_name, rot=(0, 0, 0), verts=20, bevel=0.002):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    if bevel > 0:
        add_bevel(obj, width=bevel, segments=1)
    obj.data.materials.append(get_mat(mat_name))
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def add_sphere(name, loc, scale, mat_name, segs=20, rings=14):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=1.0, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(get_mat(mat_name))
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def add_loft(name, sections, mat_name, smooth=False, bevel=0.006):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    bm = bmesh.new()
    rings = [[bm.verts.new(Vector(pt)) for pt in loop] for loop in sections]
    n = len(rings[0])
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for j in range(n):
            jn = (j + 1) % n
            bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(get_mat(mat_name))
    if bevel > 0:
        add_bevel(obj, width=bevel, segments=1)
    for poly in obj.data.polygons:
        poly.use_smooth = smooth
    return obj


def finalize(asset_id: str, parts: list, add_floor: bool = False):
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
    print(f"[BREACH_ASSETS] {asset_id}: {glb_kb} KB | {metrics['verts']} v / {metrics['tris']} t | size={metrics['size_m']} m")

    target = Vector(metrics["center_m"])
    sx, sy, sz = metrics["size_m"]
    radius = max(sx, sy, sz) * 0.56
    blender_audit.render_orbit_views(
        out_dir / "renders",
        target=target,
        radius=radius,
        views=[
            ("front", 0, 8, 3.35),
            ("three_quarter", 36, 16, 3.35),
            ("right", 90, 8, 3.35),
            ("back", 180, 14, 3.35),
        ],
        res_x=640,
        res_y=520,
        add_floor=add_floor,
    )
    blender_audit.write_audit_json(out_dir / "audit.json", metrics)


def build_breach_attacker():
    """Menacing hovering alien intruder (~1.65 m tall, origin at body center matching breach.gd)."""
    clear_scene()
    p = []

    def hex_ring(z, rx, ry, y_off=0.0):
        return [
            (0.0, y_off - ry, z),
            (rx, y_off - ry * 0.35, z),
            (rx * 0.78, y_off + ry * 0.72, z),
            (0.0, y_off + ry, z),
            (-rx * 0.78, y_off + ry * 0.72, z),
            (-rx, y_off - ry * 0.35, z),
        ]

    # Angular armored carapace torso tapering sharply downward
    body_s = [
        hex_ring(-0.46, 0.08, 0.08, 0.06),
        hex_ring(-0.18, 0.22, 0.18, 0.02),
        hex_ring(0.18,  0.34, 0.26, -0.02),
        hex_ring(0.50,  0.26, 0.24, 0.02),
        hex_ring(0.74,  0.11, 0.12, 0.08),
    ]
    p.append(add_loft("CarapaceTorso", body_s, "CarapaceDark", smooth=False, bevel=0.012))

    # Raised dorsal crown mantle; keep PlasmaEye as a separate named child node for fire telegraphing
    crown_s = [
        hex_ring(0.28, 0.30, 0.22, 0.04),
        hex_ring(0.58, 0.36, 0.24, 0.08),
        hex_ring(0.84, 0.14, 0.12, 0.14),
    ]
    p.append(add_loft("CrownMantle", crown_s, "CarapaceViolet", smooth=False, bevel=0.010))
    plasma_eye = add_sphere("PlasmaEye", (0.0, -0.25, 0.24), (0.12, 0.07, 0.095), "PlasmaCore")
    p.append(add_sphere("ChestCore", (0.0, -0.21, -0.04), (0.075, 0.05, 0.11), "PlasmaCore"))

    # Swept razor blade fins (upper & lower pairs) + shoulder armor blades
    for side in (-1, 1):
        for idx, (z0, span, sweep_z, y0, mat) in enumerate([
            (0.46, 0.78, 0.42, 0.08, "CarapaceViolet"),
            (0.12, 0.66, -0.34, 0.14, "CarapaceEdge"),
        ]):
            fin_root = [
                (side * 0.24, y0 - 0.10, z0 + 0.08),
                (side * 0.24, y0 + 0.18, z0 + 0.06),
                (side * 0.24, y0 + 0.14, z0 - 0.10),
                (side * 0.24, y0 - 0.12, z0 - 0.06),
            ]
            fin_tip = [
                (side * span, y0 + 0.22, z0 + sweep_z + 0.04),
                (side * span, y0 + 0.36, z0 + sweep_z),
                (side * span, y0 + 0.32, z0 + sweep_z - 0.06),
                (side * span, y0 + 0.18, z0 + sweep_z - 0.02),
            ]
            if side < 0:
                fin_root = list(reversed(fin_root))
                fin_tip = list(reversed(fin_tip))
            p.append(add_loft(f"WingFin_{side}_{idx}", [fin_root, fin_tip], mat, smooth=False, bevel=0.006))

        # Hanging articulated energy-tipped tendrils / mandibles (welded joint)
        p.append(add_box(f"TendrilUpper_{side}", (side * 0.18, -0.06, -0.42), (0.048, 0.06, 0.40), "CarapaceDark", rot=(radians(-12), radians(side * -12), 0), bevel=0.006))
        p.append(add_box(f"TendrilTip_{side}", (side * 0.22, -0.10, -0.71), (0.032, 0.042, 0.30), "PlasmaCore", rot=(radians(12), radians(side * 8), 0), bevel=0.004))

    # Join body parts, keep PlasmaEye as a separate named child node
    out_dir = ART_DIR / "breach_attacker"
    out_dir.mkdir(parents=True, exist_ok=True)
    for obj in p:
        bpy.context.view_layer.objects.active = obj
        for mod in list(obj.modifiers):
            try:
                bpy.ops.object.modifier_apply(modifier=mod.name)
            except Exception:
                pass
    bpy.ops.object.select_all(action="DESELECT")
    for obj in p:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = p[0]
    bpy.ops.object.join()
    body = bpy.context.active_object
    body.name = "breach_attacker"
    body.data.name = "breach_attacker_Mesh"
    for obj in (body, plasma_eye):
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.normals_make_consistent(inside=False)
        bpy.ops.uv.smart_project(angle_limit=radians(66.0), island_margin=0.02)
        bpy.ops.object.mode_set(mode="OBJECT")
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    plasma_eye.parent = body
    plasma_eye.matrix_parent_inverse = body.matrix_world.inverted()

    all_objs = [body, plasma_eye]
    metrics = blender_audit.collect_scene_metrics(all_objs)
    metrics["nodes"] = [o.name for o in all_objs]
    bpy.ops.wm.save_as_mainfile(filepath=str(out_dir / "breach_attacker.blend"))
    glb_path = out_dir / "breach_attacker.glb"
    bpy.ops.object.select_all(action="DESELECT")
    for o in all_objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = body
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
    metrics["asset_id"] = "breach_attacker"
    print(f"[BREACH_ASSETS] breach_attacker: {glb_kb} KB | {metrics['verts']} v / {metrics['tris']} t | nodes={metrics['nodes']} | size={metrics['size_m']} m")

    target = Vector(metrics["center_m"])
    sx, sy, sz = metrics["size_m"]
    radius = max(sx, sy, sz) * 0.56
    blender_audit.render_orbit_views(
        out_dir / "renders",
        target=target,
        radius=radius,
        views=[
            ("front", 0, 8, 3.35),
            ("three_quarter", 36, 16, 3.35),
        ],
        res_x=640,
        res_y=520,
        add_floor=False,
    )
    blender_audit.write_audit_json(out_dir / "audit.json", metrics)


def build_drill_drone():
    """Sleek armored cargo-bay combat drone (~0.72 m wide, origin at center matching drill.gd)."""
    clear_scene()
    p = []

    # Octagonal armored core hull
    p.append(add_cyl("CoreHull", (0, 0, 0), 0.21, 0.28, "DroneShell", rot=(radians(90), 0, 0), verts=8, bevel=0.015))
    p.append(add_cyl("FrontRing", (0, -0.14, 0), 0.19, 0.06, "DroneArmor", rot=(radians(90), 0, 0), verts=8, bevel=0.008))
    p.append(add_cyl("RearVent", (0, 0.15, 0), 0.14, 0.05, "DroneDark", rot=(radians(90), 0, 0), verts=12, bevel=0.006))

    # Forward recessed optical eye aperture
    p.append(add_cyl("EyeBezel", (0, -0.175, 0), 0.088, 0.045, "DroneDark", rot=(radians(90), 0, 0), verts=18, bevel=0.004))
    p.append(add_sphere("EyeCore", (0, -0.192, 0), (0.062, 0.028, 0.062), "OpticRed"))
    p.append(add_box("TopSensorRail", (0, -0.02, 0.205), (0.14, 0.24, 0.04), "DroneArmor", bevel=0.006))

    # Dual side ducted thruster nacelles with glowing cyan arc cores
    for side in (-1, 1):
        p.append(add_box(f"Boom_{side}", (side * 0.22, 0.02, 0.0), (0.14, 0.12, 0.08), "DroneSteel", bevel=0.006))
        p.append(add_cyl(f"Shroud_{side}", (side * 0.30, 0.02, 0.0), 0.095, 0.24, "DroneArmor", verts=16, bevel=0.008))
        p.append(add_cyl(f"FanCore_{side}", (side * 0.30, 0.02, 0.0), 0.058, 0.14, "ThrusterArc", verts=16, bevel=0.0))
        p.append(add_box(f"BumperFin_{side}", (side * 0.30, -0.12, 0.04), (0.045, 0.09, 0.16), "DroneShell", rot=(0, radians(side * 12), 0), bevel=0.006))
        p.append(add_box(f"LedStrip_{side}", (side * 0.30, -0.165, 0.04), (0.024, 0.014, 0.11), "OpticRed", bevel=0.002))

    # Lower recoil stabilizer prongs
    for side in (-1, 1):
        p.append(add_box(f"LowerSkid_{side}", (side * 0.14, 0.0, -0.20), (0.032, 0.20, 0.045), "DroneSteel", bevel=0.005))

    finalize("drill_drone", p, add_floor=False)


def main():
    targets = set(sys.argv[sys.argv.index("--") + 1:]) if "--" in sys.argv else {"breach_attacker", "drill_drone"}
    if "breach_attacker" in targets:
        build_breach_attacker()
    if "drill_drone" in targets:
        build_drill_drone()


if __name__ == "__main__":
    main()
