"""Generate high-detail articulated organic alien centerpiece (T13c / 0.9.1 First Contact):
    art/organic_hunter/organic_hunter.{blend,glb}

Distinct menacing silhouette (~2.32 m tall, forward = -Y, feet/talons flush at z = 0.0):
    - Digitigrade raptor legs with splayed ground talons & bioluminescent tendon nodes
    - Hunched armored rib-carapace torso with glowing amber/violet dorsal vents
    - Sweeping sensory crest skull with curved articulated mandibles & quad-optic glow
    - Elongated scythe-talon forearms capable of wide sweeping melee poses
    - Segmented scorpion/predator tail arching behind for counterbalance

Named articulated nodes for runtime animation:
    Pelvis -> Torso -> Head, Mandible_L, Mandible_R, Arm_L, Arm_R, Leg_L, Leg_R, Tail

Run from repository root:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/organic_hunter.py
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
    "Carapace":   ((0.11, 0.095, 0.14, 1.0), 0.28, 0.30, None, "brushed"),
    "ChitinDark": ((0.06, 0.055, 0.075, 1.0), 0.35, 0.24, None, "rubber"),
    "BioMembrane":((0.24, 0.11, 0.18, 1.0),  0.04, 0.44, None, "rubber"),
    "BoneClaw":   ((0.76, 0.70, 0.60, 1.0),  0.08, 0.28, None, None),
    "BioAmber":   ((1.0, 0.42, 0.08, 1.0),   0.0,  0.12, (1.0, 0.44, 0.08, 1.0), None),
    "BioViolet":  ((0.78, 0.22, 1.0, 1.0),   0.0,  0.14, (0.76, 0.24, 1.0, 1.0), None),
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
        bsdf.inputs["Coat Weight"].default_value = 0.45 if name in ("Carapace", "ChitinDark") else 0.0
        bsdf.inputs["Coat Roughness"].default_value = 0.20
        if e is not None:
            bsdf.inputs["Emission Color"].default_value = e
            bsdf.inputs["Emission Strength"].default_value = 5.8
    if tex_style:
        blender_audit.apply_micro_pbr_maps(mat, style=tex_style, scale=2.6, normal_strength=0.30)
    return mat


def smooth(obj):
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def loft_tube(name, sections, mat_name, segs=18, cap_ends=True):
    """Build a sculpted organic loft through list of (center_vec, rx, rz, ry_pitch_deg)."""
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    bm = bmesh.new()
    rings = []
    for c, rx, rz in sections:
        cv = Vector(c)
        ring = []
        for i in range(segs):
            a = 2.0 * pi * i / segs
            # Subtle dorsal ridge along top for alien chitin feel
            ridge = 1.12 if sin(a) > 0.72 else 1.0
            ring.append(bm.verts.new(Vector((cv.x + cos(a) * rx, cv.y, cv.z + sin(a) * rz * ridge))))
        rings.append(ring)
    for i in range(len(rings) - 1):
        a, b = rings[i], rings[i + 1]
        for j in range(segs):
            jn = (j + 1) % segs
            bm.faces.new((a[j], a[jn], b[jn], b[j]))
    if cap_ends:
        bm.faces.new(rings[0][::-1])
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(get_mat(mat_name))
    return smooth(obj)


def sphere(name, loc, scale, mat_name, rot=(0, 0, 0), segs=22, rings=14):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    obj.data.materials.append(get_mat(mat_name))
    return smooth(obj)


def curved_blade(name, points, mat_name, segs=12):
    """Tapered curved organic scythe/talon/horn along list of (vec, rx, rz)."""
    return loft_tube(name, points, mat_name, segs=segs, cap_ends=True)


def limb_seg(name, p1, p2, r1, r2, mat_name, segs=14):
    v1, v2 = Vector(p1), Vector(p2)
    delta = v2 - v1
    length = max(delta.length, 0.02)
    mid = (v1 + v2) * 0.5
    rot = Vector((0, 0, 1)).rotation_difference(delta.normalized()).to_euler()
    bpy.ops.mesh.primitive_cone_add(vertices=segs, radius1=r1, radius2=r2, depth=length, location=mid, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(get_mat(mat_name))
    return smooth(obj)


def join_parts(name: str, parts: list, pivot=None):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = name
    joined.data.name = f"{name}_Mesh"
    if pivot is not None:
        pv = Vector(pivot)
        offset = pv - joined.location
        inv = joined.matrix_world.inverted()
        local_off = inv.to_3x3() @ offset
        for v in joined.data.vertices:
            v.co -= local_off
        joined.location = pv
    bpy.ops.object.select_all(action="DESELECT")
    joined.select_set(True)
    bpy.context.view_layer.objects.active = joined
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.uv.smart_project(angle_limit=radians(66.0), island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return joined


def attach(parent, child):
    child.parent = parent
    child.matrix_parent_inverse = parent.matrix_world.inverted()


def build_organic_hunter():
    clear_scene()
    all_objs = []

    # 1. Pelvis / Hip Core (z = 1.06)
    pelvis = join_parts("Pelvis", [
        loft_tube("PelvisCore", [
            ((0.0, 0.34, 1.02), 0.14, 0.12),
            ((0.0, 0.16, 1.08), 0.22, 0.17),
            ((0.0, -0.02, 1.12), 0.19, 0.15),
        ], "ChitinDark", segs=20),
        sphere("HipCap_L", (-0.21, 0.12, 1.06), (0.095, 0.11, 0.095), "Carapace"),
        sphere("HipCap_R", (0.21, 0.12, 1.06), (0.095, 0.11, 0.095), "Carapace"),
    ], pivot=(0.0, 0.12, 1.06))
    all_objs.append(pelvis)

    # 2. Hunched Armored Rib-Carapace Torso + Dorsal Spines + Bio-Vents
    torso_parts = [
        loft_tube("TorsoCore", [
            ((0.0, 0.02, 1.14), 0.16, 0.15),
            ((0.0, -0.10, 1.38), 0.26, 0.22),
            ((0.0, -0.22, 1.62), 0.31, 0.24),
            ((0.0, -0.34, 1.82), 0.24, 0.20),
            ((0.0, -0.44, 1.92), 0.15, 0.14),
        ], "Carapace", segs=22),
        # Exposed sinewy underbelly membrane
        loft_tube("BellyMembrane", [
            ((0.0, -0.02, 1.14), 0.12, 0.10),
            ((0.0, -0.18, 1.42), 0.19, 0.14),
            ((0.0, -0.32, 1.68), 0.18, 0.12),
        ], "BioMembrane", segs=16),
    ]
    # Overlapping dorsal spine blades seated deeply inside TorsoCore carapace
    for i, (sy, sz, h) in enumerate([(-0.02, 1.24, 0.22), (-0.12, 1.46, 0.28), (-0.22, 1.68, 0.34), (-0.32, 1.84, 0.28)]):
        torso_parts.append(curved_blade(f"DorsalSpine_{i}", [
            ((0.0, sy - 0.08, sz - 0.04), 0.042, 0.048),
            ((0.0, sy + 0.08, sz + h * 0.55), 0.024, 0.028),
            ((0.0, sy + 0.20, sz + h), 0.008, 0.010),
        ], "ChitinDark", segs=10))
    # Bioluminescent rib-vent nodes on flanks
    for side in (-1, 1):
        for r_i, (ry, rz) in enumerate([(-0.18, 1.44), (-0.26, 1.58), (-0.34, 1.72)]):
            torso_parts.append(sphere(f"BioVent_{side}_{r_i}", (side * (0.24 + r_i * 0.02), ry, rz), (0.022, 0.045, 0.018), "BioViolet", segs=12, rings=8))
            torso_parts.append(curved_blade(f"RibPlate_{side}_{r_i}", [
                ((side * 0.08, ry + 0.06, rz + 0.08), 0.04, 0.03),
                ((side * (0.26 + r_i * 0.02), ry, rz), 0.038, 0.025),
                ((side * 0.16, ry - 0.10, rz - 0.08), 0.02, 0.016),
            ], "ChitinDark", segs=10))
        # Shoulder carapace pauldrons
        torso_parts.append(sphere(f"Pauldron_{side}", (side * 0.31, -0.26, 1.76), (0.14, 0.16, 0.12), "Carapace"))

    torso = join_parts("Torso", torso_parts, pivot=(0.0, 0.0, 1.12))
    attach(pelvis, torso)
    all_objs.append(torso)

    # 3. Sweeping Sensory Crest Head + Quad-Optic Bioluminescent Eyes
    head_parts = [
        loft_tube("Skull", [
            ((0.0, -0.40, 1.94), 0.12, 0.11),
            ((0.0, -0.56, 2.02), 0.14, 0.12),
            ((0.0, -0.74, 1.98), 0.095, 0.085),
            ((0.0, -0.84, 1.94), 0.055, 0.045),
        ], "Carapace", segs=20),
        # Swept predator cranial crest sweeping backwards to ~2.30 m tall
        loft_tube("Crest", [
            ((0.0, -0.52, 2.06), 0.085, 0.09),
            ((0.0, -0.34, 2.18), 0.065, 0.11),
            ((0.0, -0.14, 2.26), 0.042, 0.085),
            ((0.0, 0.02, 2.28), 0.016, 0.035),
        ], "ChitinDark", segs=16),
        # Central throat bio-sac
        sphere("ThroatGlow", (0.0, -0.58, 1.90), (0.055, 0.085, 0.045), "BioAmber"),
    ]
    for side in (-1, 1):
        # Quad glowing amber hunter eyes
        head_parts.append(sphere(f"EyeMain_{side}", (side * 0.088, -0.68, 2.01), (0.024, 0.030, 0.018), "BioAmber", segs=14, rings=10))
        head_parts.append(sphere(f"EyeAux_{side}", (side * 0.105, -0.61, 2.03), (0.016, 0.020, 0.014), "BioAmber", segs=12, rings=8))
        # Flanking sensory horns
        head_parts.append(curved_blade(f"HeadHorn_{side}", [
            ((side * 0.09, -0.52, 2.06), 0.028, 0.028),
            ((side * 0.17, -0.36, 2.16), 0.018, 0.020),
            ((side * 0.22, -0.20, 2.22), 0.008, 0.009),
        ], "BoneClaw", segs=10))

    head = join_parts("Head", head_parts, pivot=(0.0, -0.44, 1.94))
    attach(torso, head)
    all_objs.append(head)

    # 4. Articulated Left & Right Mandibles
    for side, sname in ((-1, "L"), (1, "R")):
        mand = join_parts(f"Mandible_{sname}", [
            curved_blade(f"Mand_{sname}", [
                ((side * 0.075, -0.66, 1.93), 0.028, 0.026),
                ((side * 0.135, -0.78, 1.90), 0.022, 0.020),
                ((side * 0.10, -0.90, 1.88), 0.014, 0.014),
                ((side * 0.035, -0.96, 1.89), 0.006, 0.007),
            ], "BoneClaw", segs=12),
        ], pivot=(side * 0.075, -0.66, 1.93))
        attach(head, mand)
        all_objs.append(mand)

    # 5. Elongated Scythe-Talon Forearms
    for side, sname in ((-1, "L"), (1, "R")):
        sx = side * 0.34
        arm_parts = [
            sphere(f"ShldJ_{sname}", (sx, -0.26, 1.72), (0.085, 0.085, 0.085), "ChitinDark"),
            limb_seg(f"UpperArm_{sname}", (sx, -0.26, 1.72), (side * 0.50, -0.34, 1.32), 0.068, 0.048, "Carapace"),
            sphere(f"Elbow_{sname}", (side * 0.50, -0.34, 1.32), (0.060, 0.060, 0.060), "ChitinDark"),
            limb_seg(f"ForeArm_{sname}", (side * 0.50, -0.34, 1.32), (side * 0.44, -0.68, 1.06), 0.056, 0.042, "Carapace"),
            # Bioluminescent forearm ridge node
            sphere(f"ArmGlow_{sname}", (side * 0.52, -0.44, 1.24), (0.020, 0.065, 0.018), "BioViolet", segs=12, rings=8),
            # Massive curved primary scythe blade
            curved_blade(f"Scythe_{sname}", [
                ((side * 0.44, -0.68, 1.06), 0.036, 0.048),
                ((side * 0.42, -0.92, 0.88), 0.026, 0.036),
                ((side * 0.34, -1.10, 0.64), 0.014, 0.020),
                ((side * 0.24, -1.16, 0.48), 0.005, 0.008),
            ], "BoneClaw", segs=12),
            # Secondary inner ripping claw
            curved_blade(f"Claw2_{sname}", [
                ((side * 0.41, -0.68, 1.05), 0.020, 0.022),
                ((side * 0.35, -0.82, 0.96), 0.012, 0.014),
                ((side * 0.28, -0.88, 0.88), 0.005, 0.006),
            ], "BoneClaw", segs=10),
        ]
        arm = join_parts(f"Arm_{sname}", arm_parts, pivot=(sx, -0.26, 1.72))
        attach(torso, arm)
        all_objs.append(arm)

    # 6. Digitigrade Raptor Legs (talons flush at z = 0.0)
    for side, sname in ((-1, "L"), (1, "R")):
        hx = side * 0.22
        knee = (side * 0.30, -0.10, 0.72)
        hock = (side * 0.26, 0.26, 0.42)
        ankle = (side * 0.26, 0.02, 0.08)
        leg_parts = [
            limb_seg(f"Thigh_{sname}", (hx, 0.12, 1.06), knee, 0.105, 0.068, "Carapace"),
            sphere(f"Knee_{sname}", knee, (0.068, 0.068, 0.068), "ChitinDark"),
            limb_seg(f"Shin_{sname}", knee, hock, 0.062, 0.044, "Carapace"),
            sphere(f"Hock_{sname}", hock, (0.052, 0.052, 0.052), "ChitinDark"),
            limb_seg(f"Metat_{sname}", hock, ankle, 0.042, 0.036, "ChitinDark"),
            # Foot pad & 3 splayed ground talons resting at z = 0.0
            sphere(f"FootPad_{sname}", (side * 0.26, 0.0, 0.045), (0.068, 0.085, 0.045), "ChitinDark"),
            limb_seg(f"ToeC_{sname}", (side * 0.26, -0.02, 0.04), (side * 0.26, -0.26, 0.018), 0.028, 0.008, "BoneClaw", segs=10),
            limb_seg(f"ToeL_{sname}", (side * 0.22, -0.02, 0.04), (side * 0.14, -0.20, 0.018), 0.024, 0.007, "BoneClaw", segs=10),
            limb_seg(f"ToeR_{sname}", (side * 0.30, -0.02, 0.04), (side * 0.38, -0.20, 0.018), 0.024, 0.007, "BoneClaw", segs=10),
            limb_seg(f"HeelSpur_{sname}", (side * 0.26, 0.04, 0.04), (side * 0.26, 0.19, 0.018), 0.022, 0.007, "BoneClaw", segs=10),
        ]
        leg = join_parts(f"Leg_{sname}", leg_parts, pivot=(hx, 0.12, 1.06))
        attach(pelvis, leg)
        all_objs.append(leg)

    # 7. Segmented Bladed Counterbalance Tail
    tail_parts = [
        loft_tube("TailBody", [
            ((0.0, 0.28, 1.04), 0.11, 0.10),
            ((0.0, 0.62, 1.12), 0.085, 0.080),
            ((0.0, 0.96, 1.32), 0.062, 0.058),
            ((0.0, 1.16, 1.62), 0.042, 0.040),
            ((0.0, 1.08, 1.88), 0.024, 0.024),
            ((0.0, 0.88, 2.02), 0.008, 0.010),
        ], "Carapace", segs=16),
        sphere("TailStinger", (0.0, 0.96, 1.96), (0.026, 0.036, 0.022), "BioAmber", segs=12, rings=8),
    ]
    for ty, tz in ((0.64, 1.12), (0.94, 1.32), (1.14, 1.60)):
        tail_parts.append(curved_blade(f"TailFin_{ty}", [
            ((0.0, ty - 0.02, tz - 0.04), 0.024, 0.032),
            ((0.0, ty + 0.12, tz + 0.16), 0.006, 0.010),
        ], "ChitinDark", segs=8))
    tail = join_parts("Tail", tail_parts, pivot=(0.0, 0.28, 1.04))
    attach(pelvis, tail)
    all_objs.append(tail)

    out_dir = ART_DIR / "organic_hunter"
    out_dir.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in all_objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = pelvis

    metrics = blender_audit.collect_scene_metrics(all_objs)
    metrics["nodes"] = [o.name for o in all_objs]
    bpy.ops.wm.save_as_mainfile(filepath=str(out_dir / "organic_hunter.blend"))
    glb_path = out_dir / "organic_hunter.glb"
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
    metrics["asset_id"] = "organic_hunter"
    print(f"[ORGANIC_HUNTER] organic_hunter: {glb_kb} KB | {metrics['verts']} v / {metrics['tris']} t | nodes={len(all_objs)} | size={metrics['size_m']} m | min={metrics['min_m']}")

    target = Vector(metrics["center_m"])
    sx, sy, sz = metrics["size_m"]
    radius = max(sx, sy, sz) * 0.56
    blender_audit.render_orbit_views(
        out_dir / "renders",
        target=target,
        radius=radius,
        views=[
            ("front", 0, 10, 3.3),
            ("three_quarter", 38, 14, 3.3),
            ("right", 90, 10, 3.3),
        ],
        res_x=720,
        res_y=600,
        add_floor=True,
    )
    blender_audit.write_audit_json(out_dir / "audit.json", metrics)


if __name__ == "__main__":
    build_organic_hunter()
