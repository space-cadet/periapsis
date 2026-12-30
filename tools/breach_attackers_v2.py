"""Generate high-detail articulated alien breach attacker variants for Asterion (T13c / 0.8.4+):
  1. art/breach_attacker_flanker/breach_attacker_flanker.{blend,glb}
  2. art/breach_attacker_marksman/breach_attacker_marksman.{blend,glb}
  3. art/breach_attacker_prowler/breach_attacker_prowler.{blend,glb}

Each model preserves forward = -Y (Blender) / +Z (Godot), body center at origin,
and exposes named articulated nodes (PlasmaEye, Mandible_L/R, WingFin_L/R, Arm_L/R, TailSegment)
so game/breach.gd can telegraph shots and animate limbs/hover motion independently.

Run from repository root:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/breach_attackers_v2.py
"""
from math import cos, pi, radians, sin
from pathlib import Path
import sys
import bpy
import bmesh
from mathutils import Vector, Matrix

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools"))
import blender_audit

ART_DIR = REPO_ROOT / "art"

PALETTES = {
    "flanker": {
        "ArmorDark":   ((0.055, 0.035, 0.085, 1.0), 0.38, 0.28, None, "rubber"),
        "ArmorMid":    ((0.26, 0.11, 0.42, 1.0),    0.48, 0.24, None, "panel"),
        "ArmorTrim":   ((0.58, 0.26, 0.72, 1.0),    0.66, 0.22, None, "brushed"),
        "JointMetal":  ((0.18, 0.16, 0.22, 1.0),    0.85, 0.30, None, "brushed"),
        "CoreGlow":    ((1.0, 0.20, 0.56, 1.0),     0.0,  0.10, (1.0, 0.18, 0.58, 1.0), None),
        "AccentGlow":  ((0.88, 0.32, 1.0, 1.0),     0.0,  0.12, (0.90, 0.30, 1.0, 1.0), None),
    },
    "marksman": {
        "ArmorDark":   ((0.04, 0.055, 0.10, 1.0),   0.46, 0.26, None, "panel"),
        "ArmorMid":    ((0.12, 0.20, 0.42, 1.0),    0.58, 0.22, None, "brushed"),
        "ArmorTrim":   ((0.36, 0.54, 0.76, 1.0),    0.78, 0.20, None, "brushed"),
        "JointMetal":  ((0.14, 0.18, 0.24, 1.0),    0.88, 0.28, None, "brushed"),
        "CoreGlow":    ((0.18, 0.92, 1.0, 1.0),     0.0,  0.08, (0.20, 0.94, 1.0, 1.0), None),
        "AccentGlow":  ((0.36, 0.58, 1.0, 1.0),     0.0,  0.12, (0.38, 0.60, 1.0, 1.0), None),
    },
    "prowler": {
        "ArmorDark":   ((0.06, 0.055, 0.05, 1.0),   0.42, 0.34, None, "rubber"),
        "ArmorMid":    ((0.24, 0.14, 0.09, 1.0),    0.52, 0.28, None, "panel"),
        "ArmorTrim":   ((0.68, 0.38, 0.16, 1.0),    0.74, 0.26, None, "brushed"),
        "JointMetal":  ((0.19, 0.17, 0.16, 1.0),    0.84, 0.32, None, "brushed"),
        "CoreGlow":    ((1.0, 0.50, 0.12, 1.0),     0.0,  0.10, (1.0, 0.46, 0.10, 1.0), None),
        "AccentGlow":  ((1.0, 0.22, 0.16, 1.0),     0.0,  0.12, (1.0, 0.20, 0.14, 1.0), None),
    },
}


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_mat(archetype: str, name: str):
    key = f"{archetype}_{name}"
    if key in bpy.data.materials:
        return bpy.data.materials[key]
    c, m, r, e, tex_style = PALETTES[archetype][name]
    mat = bpy.data.materials.new(key)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = c
        bsdf.inputs["Metallic"].default_value = m
        bsdf.inputs["Roughness"].default_value = r
        bsdf.inputs["Coat Weight"].default_value = 0.25 if e is None else 0.0
        bsdf.inputs["Coat Roughness"].default_value = 0.18
        if e is not None:
            bsdf.inputs["Emission Color"].default_value = e
            bsdf.inputs["Emission Strength"].default_value = 6.0
    if tex_style:
        blender_audit.apply_micro_pbr_maps(mat, style=tex_style, scale=3.2, normal_strength=0.28)
    return mat


def add_bevel(obj, width=0.009, segments=2):
    mod = obj.modifiers.new("Bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = radians(26.0)


def add_subsurf(obj, levels=1):
    mod = obj.modifiers.new("Subsurf", "SUBSURF")
    mod.levels = levels
    mod.render_levels = levels


def apply_mods(obj):
    bpy.context.view_layer.objects.active = obj
    for mod in list(obj.modifiers):
        try:
            bpy.ops.object.modifier_apply(modifier=mod.name)
        except Exception:
            pass


def uv_unwrap(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.uv.smart_project(angle_limit=radians(66.0), island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")


def join_parts(name: str, parts: list, pivot=None):
    for obj in parts:
        apply_mods(obj)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = name
    joined.data.name = f"{name}_Mesh"
    if pivot is not None:
        # Move origin to pivot while preserving world vertex positions
        pv = Vector(pivot)
        offset = pv - joined.location
        inv = joined.matrix_world.inverted()
        local_off = inv.to_3x3() @ offset
        for v in joined.data.vertices:
            v.co -= local_off
        joined.location = pv
    uv_unwrap(joined)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return joined


def make_loft(arch, name, sections, mat_name, smooth=True, bevel=0.008, close_caps=True):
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
    if close_caps:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(get_mat(arch, mat_name))
    if bevel > 0:
        add_bevel(obj, width=bevel, segments=2)
    for poly in obj.data.polygons:
        poly.use_smooth = smooth
    return obj


def make_sphere(arch, name, loc, scale, mat_name, segs=24, rings=16):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=1.0, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(get_mat(arch, mat_name))
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def make_cyl(arch, name, loc, r1, r2, depth, mat_name, rot=(0, 0, 0), verts=20):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(get_mat(arch, mat_name))
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def make_box(arch, name, loc, size, mat_name, rot=(0, 0, 0), bevel=0.008):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0:
        add_bevel(obj, width=bevel, segments=2)
    obj.data.materials.append(get_mat(arch, mat_name))
    return obj


def oct_ring(z, rx, ry, y_off=0.0, pinch=0.0):
    """8-vertex sculpted carapace cross-section with optional ventral keel pinch."""
    pts = []
    for k in range(8):
        a = -pi * 0.5 + k * (2.0 * pi / 8.0)
        x = sin(a) * rx
        y = y_off - cos(a) * ry
        if cos(a) > 0.2:
            y -= pinch * cos(a)
        pts.append((x, y, z))
    return pts


def blade_loft(arch, name, root_pts, mid_pts, tip_pts, mat_name, bevel=0.005):
    return make_loft(arch, name, [root_pts, mid_pts, tip_pts], mat_name, smooth=False, bevel=bevel)


def build_common_eye(arch, loc, scale, ring_scale, slit=False):
    parts = [
        make_sphere(arch, f"{arch}_EyeCore", loc, scale, "CoreGlow", segs=24, rings=16),
        make_cyl(arch, f"{arch}_EyeSocket", (loc[0], loc[1] + 0.03, loc[2]), ring_scale[0], ring_scale[1], 0.08, "JointMetal", rot=(radians(90), 0, 0), verts=24),
    ]
    if slit:
        parts.append(make_box(arch, f"{arch}_EyeSlit", (loc[0], loc[1] - scale[1] * 0.85, loc[2]), (scale[0] * 0.28, 0.02, scale[2] * 1.45), "AccentGlow", bevel=0.002))
    return join_parts("PlasmaEye", parts, pivot=loc)


def finalize_variant(asset_id: str, root: bpy.types.Object, all_objs: list):
    out_dir = ART_DIR / asset_id
    out_dir.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in all_objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = root

    metrics = blender_audit.collect_scene_metrics([o for o in all_objs if o.type == "MESH"])
    metrics["nodes"] = [o.name for o in all_objs]
    bpy.ops.wm.save_as_mainfile(filepath=str(out_dir / f"{asset_id}.blend"))
    glb_path = out_dir / f"{asset_id}.glb"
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
    print(f"[ATTACKERS_V2] {asset_id}: {glb_kb} KB | {metrics['verts']} v / {metrics['tris']} t | nodes={len(all_objs)} | size={metrics['size_m']} m")

    target = Vector(metrics["center_m"])
    sx, sy, sz = metrics["size_m"]
    radius = max(sx, sy, sz) * 0.56
    blender_audit.render_orbit_views(
        out_dir / "renders",
        target=target,
        radius=radius,
        views=[
            ("front", 0, 8, 3.85),
            ("three_quarter", 36, 16, 3.85),
            ("right", 90, 8, 3.85),
            ("back", 180, 14, 3.85),
        ],
        res_x=720,
        res_y=580,
        add_floor=False,
    )
    blender_audit.write_audit_json(out_dir / "audit.json", metrics)


def attach(parent, child):
    child.parent = parent
    child.matrix_parent_inverse = parent.matrix_world.inverted()


def build_flanker():
    """Agile razor-wing striker (~1.68 m tall, swept twin blades, scythe forearms, flared crest)."""
    clear_scene()
    arch = "flanker"
    body_parts = []

    # Sculpted tapered biomechanical torso
    torso_s = [
        oct_ring(-0.56, 0.06, 0.07, 0.08, 0.02),
        oct_ring(-0.30, 0.16, 0.15, 0.03, 0.04),
        oct_ring(0.02,  0.29, 0.23, -0.02, 0.06),
        oct_ring(0.32,  0.34, 0.26, -0.04, 0.05),
        oct_ring(0.56,  0.24, 0.22, 0.02, 0.03),
        oct_ring(0.76,  0.10, 0.11, 0.08, 0.0),
    ]
    body_parts.append(make_loft(arch, "Torso", torso_s, "ArmorDark", smooth=True, bevel=0.01))

    # Layered dorsal overlapping carapace shells
    for k, (z0, rx, ry, y0) in enumerate([(0.12, 0.31, 0.21, 0.10), (0.36, 0.36, 0.23, 0.12), (0.58, 0.28, 0.19, 0.14)]):
        shell = make_loft(arch, f"DorsalShell_{k}", [
            oct_ring(z0 - 0.14, rx * 0.85, ry * 0.82, y0 + 0.02),
            oct_ring(z0,        rx,        ry,        y0),
            oct_ring(z0 + 0.16, rx * 0.58, ry * 0.56, y0 + 0.08),
        ], "ArmorMid", smooth=True, bevel=0.008)
        body_parts.append(shell)

    # Flared head crest & cheek plates
    for side in (-1, 1):
        crest_r = [(side * 0.08, 0.0, 0.62), (side * 0.08, 0.16, 0.58), (side * 0.04, 0.16, 0.48), (side * 0.04, 0.0, 0.52)]
        crest_m = [(side * 0.22, 0.08, 0.84), (side * 0.22, 0.22, 0.80), (side * 0.14, 0.20, 0.68), (side * 0.14, 0.08, 0.72)]
        crest_t = [(side * 0.30, 0.26, 1.02), (side * 0.30, 0.34, 0.96), (side * 0.25, 0.32, 0.88), (side * 0.25, 0.24, 0.92)]
        if side < 0:
            crest_r, crest_m, crest_t = list(reversed(crest_r)), list(reversed(crest_m)), list(reversed(crest_t))
        body_parts.append(blade_loft(arch, f"Crest_{side}", crest_r, crest_m, crest_t, "ArmorTrim"))
        # Ventral glowing gill slits
        for gi in range(3):
            gz = 0.04 - gi * 0.12
            body_parts.append(make_box(arch, f"Gill_{side}_{gi}", (side * (0.19 - gi * 0.03), -0.17 + gi * 0.02, gz), (0.09, 0.025, 0.025), "AccentGlow", rot=(0, radians(side * 18), radians(side * 22)), bevel=0.002))

    # Central glowing sternum core
    body_parts.append(make_sphere(arch, "ChestCore", (0.0, -0.22, -0.02), (0.08, 0.055, 0.13), "CoreGlow"))
    body_parts.append(make_cyl(arch, "RearThruster", (0.0, 0.24, -0.14), 0.11, 0.07, 0.20, "JointMetal", rot=(radians(18), 0, 0)))
    body_parts.append(make_sphere(arch, "RearGlow", (0.0, 0.26, -0.24), (0.07, 0.05, 0.06), "AccentGlow"))

    root = join_parts("Body", body_parts, pivot=(0, 0, 0))
    all_objs = [root]

    # Separate glowing eye node (clear of torso front curvature)
    eye = build_common_eye(arch, (0.0, -0.295, 0.34), (0.14, 0.085, 0.095), (0.16, 0.17), slit=True)
    attach(root, eye)
    all_objs.append(eye)

    # Articulated twin mandibles
    for side, sname in ((-1, "L"), (1, "R")):
        m_parts = [
            make_cyl(arch, f"MandBase_{sname}", (side * 0.14, -0.19, 0.18), 0.045, 0.035, 0.14, "JointMetal", rot=(radians(65), 0, radians(side * 20))),
            make_cyl(arch, f"MandTip_{sname}", (side * 0.11, -0.32, 0.12), 0.036, 0.008, 0.20, "ArmorTrim", rot=(radians(72), 0, radians(-side * 26))),
        ]
        mand = join_parts(f"Mandible_{sname}", m_parts, pivot=(side * 0.14, -0.18, 0.20))
        attach(root, mand)
        all_objs.append(mand)

    # Swept razor wing fins (separate articulated nodes)
    for side, sname in ((-1, "L"), (1, "R")):
        w_parts = []
        for idx, (z0, span, sweep_z, y0, mat) in enumerate([
            (0.42, 0.96, 0.44, 0.10, "ArmorMid"),
            (0.18, 0.80, -0.18, 0.16, "ArmorTrim"),
        ]):
            r = [(side * 0.28, y0 - 0.08, z0 + 0.08), (side * 0.28, y0 + 0.16, z0 + 0.05), (side * 0.28, y0 + 0.12, z0 - 0.09), (side * 0.28, y0 - 0.10, z0 - 0.05)]
            m = [(side * span * 0.62, y0 + 0.08, z0 + sweep_z * 0.55 + 0.05), (side * span * 0.62, y0 + 0.26, z0 + sweep_z * 0.55), (side * span * 0.62, y0 + 0.22, z0 + sweep_z * 0.55 - 0.06), (side * span * 0.62, y0 + 0.04, z0 + sweep_z * 0.55 - 0.02)]
            t = [(side * span, y0 + 0.28, z0 + sweep_z + 0.02), (side * span, y0 + 0.36, z0 + sweep_z), (side * span, y0 + 0.34, z0 + sweep_z - 0.03), (side * span, y0 + 0.26, z0 + sweep_z - 0.01)]
            if side < 0:
                r, m, t = list(reversed(r)), list(reversed(m)), list(reversed(t))
            w_parts.append(blade_loft(arch, f"Wing_{sname}_{idx}", r, m, t, mat))
            # Leading glowing plasma edge vein
            w_parts.append(make_cyl(arch, f"WingGlow_{sname}_{idx}", (side * (0.28 + span * 0.45), y0 + 0.04, z0 + sweep_z * 0.48), 0.016, 0.008, span * 0.62, "AccentGlow", rot=(radians(-10), radians(side * (90 - sweep_z * 32)), radians(-side * 16))))
        w_parts.append(make_sphere(arch, f"WingPivot_{sname}", (side * 0.28, 0.08, 0.36), (0.09, 0.09, 0.09), "JointMetal"))
        wing = join_parts(f"WingFin_{sname}", w_parts, pivot=(side * 0.28, 0.08, 0.36))
        attach(root, wing)
        all_objs.append(wing)

    # Articulated scythe forearms
    for side, sname in ((-1, "L"), (1, "R")):
        a_parts = [
            make_sphere(arch, f"Shoulder_{sname}", (side * 0.34, -0.02, 0.20), (0.08, 0.08, 0.08), "JointMetal"),
            make_cyl(arch, f"UpperArm_{sname}", (side * 0.42, -0.10, 0.04), 0.055, 0.042, 0.34, "ArmorDark", rot=(radians(18), radians(-side * 24), 0)),
            make_sphere(arch, f"Elbow_{sname}", (side * 0.47, -0.18, -0.11), (0.058, 0.058, 0.058), "JointMetal"),
            make_cyl(arch, f"Scythe_{sname}", (side * 0.43, -0.32, -0.26), 0.050, 0.009, 0.46, "ArmorTrim", rot=(radians(42), radians(side * 16), 0)),
        ]
        arm = join_parts(f"Arm_{sname}", a_parts, pivot=(side * 0.34, -0.02, 0.20))
        attach(root, arm)
        all_objs.append(arm)

    # Segmented floating tail spine
    t_parts = []
    for ti in range(4):
        tz = -0.58 - ti * 0.14
        ty = 0.08 + ti * 0.04
        sr = 0.075 - ti * 0.014
        t_parts.append(make_sphere(arch, f"TailSeg_{ti}", (0.0, ty, tz), (sr, sr * 0.9, 0.08), "ArmorMid" if ti % 2 == 0 else "ArmorDark"))
    t_parts.append(make_cyl(arch, "TailBlade", (0.0, 0.26, -1.16), 0.04, 0.005, 0.24, "CoreGlow", rot=(radians(160), 0, 0)))
    tail = join_parts("TailSegment", t_parts, pivot=(0.0, 0.08, -0.54))
    attach(root, tail)
    all_objs.append(tail)

    finalize_variant("breach_attacker_flanker", root, all_objs)


def build_marksman():
    """Tall slender indigo/cyan rail-sniper (~1.92 m tall, split rail-horn crown, vertical optic, stabilizer fins)."""
    clear_scene()
    arch = "marksman"
    body_parts = []

    torso_s = [
        oct_ring(-0.62, 0.05, 0.06, 0.08, 0.01),
        oct_ring(-0.28, 0.13, 0.13, 0.04, 0.02),
        oct_ring(0.10,  0.22, 0.20, 0.0,  0.04),
        oct_ring(0.46,  0.25, 0.22, -0.02, 0.05),
        oct_ring(0.76,  0.16, 0.17, 0.02, 0.02),
        oct_ring(0.96,  0.08, 0.09, 0.06, 0.0),
    ]
    body_parts.append(make_loft(arch, "Torso", torso_s, "ArmorDark", smooth=True, bevel=0.009))

    # High collar & sleek layered railgun shoulders
    body_parts.append(make_loft(arch, "Collar", [
        oct_ring(0.42, 0.26, 0.22, 0.06),
        oct_ring(0.72, 0.29, 0.21, 0.10),
        oct_ring(0.92, 0.20, 0.14, 0.14),
    ], "ArmorMid", smooth=True, bevel=0.008))

    # Twin elongated split rail-horns rising above head (signature sniper silhouette)
    for side in (-1, 1):
        body_parts.append(make_box(arch, f"RailHorn_{side}", (side * 0.12, -0.04, 1.06), (0.045, 0.11, 0.56), "ArmorTrim", rot=(radians(8), radians(side * 6), 0), bevel=0.006))
        body_parts.append(make_box(arch, f"RailGlow_{side}", (side * 0.085, -0.07, 1.08), (0.018, 0.025, 0.48), "CoreGlow", rot=(radians(8), radians(side * 6), 0), bevel=0.002))

    # Glowing chest capacitor array
    for ci in range(3):
        body_parts.append(make_box(arch, f"Cap_{ci}", (0.0, -0.22 + ci * 0.02, 0.16 - ci * 0.14), (0.07, 0.04, 0.07), "AccentGlow", bevel=0.004))

    body_parts.append(make_cyl(arch, "BackReactor", (0.0, 0.24, 0.18), 0.10, 0.08, 0.42, "JointMetal"))
    body_parts.append(make_cyl(arch, "BackGlowRing", (0.0, 0.26, 0.18), 0.11, 0.11, 0.06, "CoreGlow"))

    root = join_parts("Body", body_parts, pivot=(0, 0, 0))
    all_objs = [root]

    eye = build_common_eye(arch, (0.0, -0.265, 0.54), (0.10, 0.075, 0.16), (0.15, 0.16), slit=True)
    attach(root, eye)
    all_objs.append(eye)

    # Articulated sensor mandibles flanking optic
    for side, sname in ((-1, "L"), (1, "R")):
        m_parts = [
            make_box(arch, f"SensorCheek_{sname}", (side * 0.16, -0.21, 0.44), (0.05, 0.22, 0.10), "ArmorMid", rot=(radians(12), 0, radians(-side * 12)), bevel=0.005),
            make_cyl(arch, f"LaserTip_{sname}", (side * 0.14, -0.34, 0.41), 0.022, 0.010, 0.14, "CoreGlow", rot=(radians(82), 0, 0)),
        ]
        mand = join_parts(f"Mandible_{sname}", m_parts, pivot=(side * 0.16, -0.14, 0.45))
        attach(root, mand)
        all_objs.append(mand)

    # Tall vertical stabilizer fins
    for side, sname in ((-1, "L"), (1, "R")):
        w_parts = [
            make_box(arch, f"FinMount_{sname}", (side * 0.28, 0.12, 0.36), (0.14, 0.08, 0.10), "JointMetal", bevel=0.006),
            make_box(arch, f"FinUpper_{sname}", (side * 0.42, 0.16, 0.56), (0.04, 0.24, 0.68), "ArmorMid", rot=(radians(12), radians(side * 14), radians(-side * 10)), bevel=0.006),
            make_box(arch, f"FinLower_{sname}", (side * 0.44, 0.18, -0.12), (0.035, 0.18, 0.54), "ArmorTrim", rot=(radians(-10), radians(-side * 16), 0), bevel=0.005),
            make_box(arch, f"FinGlow_{sname}", (side * 0.46, 0.08, 0.54), (0.015, 0.025, 0.52), "CoreGlow", rot=(radians(12), radians(side * 14), radians(-side * 10)), bevel=0.002),
        ]
        wing = join_parts(f"WingFin_{sname}", w_parts, pivot=(side * 0.26, 0.12, 0.36))
        attach(root, wing)
        all_objs.append(wing)

    # Articulated right-arm rail-lance & left-arm stabilizer claw
    r_arm = join_parts("Arm_R", [
        make_sphere(arch, "RShld", (0.28, -0.02, 0.30), (0.075, 0.075, 0.075), "JointMetal"),
        make_cyl(arch, "RUpper", (0.35, -0.12, 0.18), 0.048, 0.040, 0.28, "ArmorDark", rot=(radians(48), radians(-18), 0)),
        make_box(arch, "RailBarrel", (0.34, -0.44, 0.14), (0.075, 0.68, 0.11), "ArmorTrim", bevel=0.006),
        make_box(arch, "RailCore", (0.34, -0.46, 0.14), (0.024, 0.64, 0.035), "CoreGlow", bevel=0.002),
    ], pivot=(0.28, -0.02, 0.30))
    l_arm = join_parts("Arm_L", [
        make_sphere(arch, "LShld", (-0.28, -0.02, 0.30), (0.075, 0.075, 0.075), "JointMetal"),
        make_cyl(arch, "LUpper", (-0.34, -0.14, 0.16), 0.046, 0.034, 0.30, "ArmorDark", rot=(radians(52), radians(16), 0)),
        make_cyl(arch, "LClaw", (-0.30, -0.32, 0.08), 0.035, 0.012, 0.26, "ArmorMid", rot=(radians(74), 0, radians(-14))),
    ], pivot=(-0.28, -0.02, 0.30))
    attach(root, r_arm)
    attach(root, l_arm)
    all_objs.extend([r_arm, l_arm])

    # Long slender floating sensor tail
    t_parts = []
    for ti in range(5):
        tz = -0.66 - ti * 0.16
        r = 0.062 - ti * 0.009
        t_parts.append(make_cyl(arch, f"TailS_{ti}", (0.0, 0.08 + ti * 0.02, tz), r, r * 0.78, 0.13, "ArmorMid" if ti % 2 == 0 else "JointMetal"))
    t_parts.append(make_sphere(arch, "TailNode", (0.0, 0.16, -1.46), (0.045, 0.045, 0.08), "CoreGlow"))
    tail = join_parts("TailSegment", t_parts, pivot=(0.0, 0.08, -0.60))
    attach(root, tail)
    all_objs.append(tail)

    finalize_variant("breach_attacker_marksman", root, all_objs)


def build_prowler():
    """Heavy broad-shouldered obsidian/amber brawler (~1.58 m tall, bulky pauldrons, pincer mandibles, triple spines)."""
    clear_scene()
    arch = "prowler"
    body_parts = []

    torso_s = [
        oct_ring(-0.52, 0.16, 0.16, 0.08, 0.02),
        oct_ring(-0.24, 0.34, 0.29, 0.03, 0.05),
        oct_ring(0.08,  0.46, 0.36, -0.02, 0.07),
        oct_ring(0.38,  0.48, 0.35, -0.04, 0.05),
        oct_ring(0.62,  0.32, 0.28, 0.04, 0.02),
        oct_ring(0.76,  0.16, 0.16, 0.10, 0.0),
    ]
    body_parts.append(make_loft(arch, "Torso", torso_s, "ArmorDark", smooth=True, bevel=0.012))

    # Heavy brow ridge & triple dorsal armor spines
    body_parts.append(make_loft(arch, "BrowHood", [
        oct_ring(0.36, 0.44, 0.32, 0.08),
        oct_ring(0.62, 0.46, 0.30, 0.12),
        oct_ring(0.80, 0.22, 0.18, 0.16),
    ], "ArmorMid", smooth=True, bevel=0.012))
    for sx in (-0.20, 0.0, 0.20):
        body_parts.append(make_cyl(arch, f"Spine_{sx}", (sx, 0.26, 0.78 + (0.10 if sx == 0 else 0.0)), 0.065, 0.014, 0.34 + (0.10 if sx == 0 else 0.0), "ArmorTrim", rot=(radians(-24), radians(sx * 42), 0)))

    # Chest furnace core
    body_parts.append(make_sphere(arch, "FurnaceCore", (0.0, -0.35, 0.02), (0.15, 0.08, 0.14), "CoreGlow"))
    for side in (-1, 1):
        body_parts.append(make_box(arch, f"ChestRib_{side}", (side * 0.22, -0.33, 0.04), (0.07, 0.08, 0.26), "ArmorTrim", rot=(0, radians(side * 16), 0), bevel=0.008))
        # Twin rear thruster bells
        body_parts.append(make_cyl(arch, f"Thruster_{side}", (side * 0.22, 0.34, -0.22), 0.12, 0.08, 0.24, "JointMetal", rot=(radians(18), 0, 0)))
        body_parts.append(make_sphere(arch, f"ThrusterGlow_{side}", (side * 0.22, 0.36, -0.33), (0.075, 0.075, 0.055), "AccentGlow"))

    root = join_parts("Body", body_parts, pivot=(0, 0, 0))
    all_objs = [root]

    eye = build_common_eye(arch, (0.0, -0.395, 0.34), (0.16, 0.09, 0.095), (0.19, 0.21), slit=False)
    attach(root, eye)
    all_objs.append(eye)

    # Heavy serrated pincer mandibles
    for side, sname in ((-1, "L"), (1, "R")):
        m_parts = [
            make_box(arch, f"JawBase_{sname}", (side * 0.22, -0.28, 0.14), (0.10, 0.22, 0.12), "ArmorMid", rot=(radians(10), 0, radians(-side * 18)), bevel=0.008),
            make_cyl(arch, f"JawFang_{sname}", (side * 0.22, -0.44, 0.10), 0.06, 0.014, 0.28, "ArmorTrim", rot=(radians(74), 0, radians(-side * 38))),
            make_box(arch, f"JawEdge_{sname}", (side * 0.16, -0.40, 0.11), (0.02, 0.16, 0.03), "CoreGlow", rot=(radians(12), 0, radians(-side * 28)), bevel=0.002),
        ]
        mand = join_parts(f"Mandible_{sname}", m_parts, pivot=(side * 0.20, -0.22, 0.16))
        attach(root, mand)
        all_objs.append(mand)

    # Bulky armored pauldron wing shields
    for side, sname in ((-1, "L"), (1, "R")):
        w_parts = [
            make_loft(arch, f"Pauldron_{sname}", [
                oct_ring(0.18, 0.20, 0.22, 0.0),
                oct_ring(0.42, 0.26, 0.28, 0.02),
                oct_ring(0.64, 0.16, 0.18, 0.06),
            ], "ArmorMid", smooth=True, bevel=0.010),
            make_box(arch, f"ShieldTrim_{sname}", (0.08 * side, -0.18, 0.42), (0.08, 0.08, 0.34), "ArmorTrim", rot=(0, radians(side * 14), 0), bevel=0.008),
            make_box(arch, f"ShieldGlow_{sname}", (0.0, -0.22, 0.42), (0.025, 0.025, 0.28), "CoreGlow", bevel=0.003),
        ]
        for wp in w_parts:
            wp.location.x += side * 0.56
        wing = join_parts(f"WingFin_{sname}", w_parts, pivot=(side * 0.42, 0.0, 0.38))
        attach(root, wing)
        all_objs.append(wing)

    # Heavy knuckle-crusher forearms
    for side, sname in ((-1, "L"), (1, "R")):
        a_parts = [
            make_sphere(arch, f"PShld_{sname}", (side * 0.54, -0.02, 0.16), (0.11, 0.11, 0.11), "JointMetal"),
            make_cyl(arch, f"PUpper_{sname}", (side * 0.62, -0.12, -0.04), 0.085, 0.072, 0.34, "ArmorDark", rot=(radians(22), radians(-side * 14), 0)),
            make_box(arch, f"PGauntlet_{sname}", (side * 0.58, -0.28, -0.26), (0.18, 0.24, 0.32), "ArmorMid", rot=(radians(20), radians(side * 10), 0), bevel=0.012),
            make_cyl(arch, f"PClaw1_{sname}", (side * 0.54, -0.44, -0.34), 0.045, 0.012, 0.20, "ArmorTrim", rot=(radians(68), 0, radians(-side * 16))),
            make_cyl(arch, f"PClaw2_{sname}", (side * 0.64, -0.44, -0.34), 0.045, 0.012, 0.20, "ArmorTrim", rot=(radians(68), 0, radians(side * 12))),
        ]
        arm = join_parts(f"Arm_{sname}", a_parts, pivot=(side * 0.54, -0.02, 0.16))
        attach(root, arm)
        all_objs.append(arm)

    # Short armored thruster tail
    tail = join_parts("TailSegment", [
        make_cyl(arch, "TailBase", (0.0, 0.10, -0.58), 0.14, 0.10, 0.22, "ArmorDark", rot=(radians(18), 0, 0)),
        make_cyl(arch, "TailCap", (0.0, 0.16, -0.74), 0.09, 0.04, 0.18, "ArmorTrim", rot=(radians(22), 0, 0)),
    ], pivot=(0.0, 0.08, -0.50))
    attach(root, tail)
    all_objs.append(tail)

    finalize_variant("breach_attacker_prowler", root, all_objs)


def main():
    build_flanker()
    build_marksman()
    build_prowler()


if __name__ == "__main__":
    main()
