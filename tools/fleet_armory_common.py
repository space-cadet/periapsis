"""Shared Blender 4.5.3 LTS modeling, PBR material, articulation, and EEVEE export helpers
for the Periapsis/Asterion Spacecraft & Weaponry catalog (22 human & alien assets).

Coordinate convention (Blender -> glTF Y-up Godot):
    Blender -Y  = forward / nose / muzzle (Godot +Z; PI Y-turn maps to Godot -Z)
    Blender +Z  = up (Godot +Y)
    Blender +X  = starboard / right (Godot +X)

Do NOT run multiple Blender processes concurrently on the 8 GB M2 Mac.
"""
from math import cos, pi, radians, sin
from pathlib import Path
import sys
import bpy
import bmesh
from mathutils import Matrix, Vector

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools"))
import blender_audit

ART_DIR = REPO_ROOT / "art"

# Palette format: (BaseColorRGBA, Metallic, Roughness, EmissionRGBA, EmitStrength, MicroPBRStyle, CoatWeight, CoatRough)
PALETTES = {
    # --- Human Hard-Sci-Fi (2180-2250) ---
    "CeramicPearl":   ((0.86, 0.88, 0.90, 1.0), 0.16, 0.34, None, 0.0, "hull_trim", 0.15, 0.25),
    "SlateGraphite":  ((0.16, 0.20, 0.25, 1.0), 0.78, 0.32, None, 0.0, "hull_trim", 0.10, 0.28),
    "ObsidianArmor":  ((0.065, 0.078, 0.098, 1.0), 0.74, 0.32, None, 0.0, "panel", 0.20, 0.24),
    "GunmetalPlate":  ((0.20, 0.23, 0.28, 1.0), 0.84, 0.28, None, 0.0, "panel", 0.15, 0.26),
    "BrushedTi":      ((0.60, 0.65, 0.71, 1.0), 0.92, 0.24, None, 0.0, "brushed", 0.0, 0.2),
    "SteelBarrel":    ((0.40, 0.45, 0.51, 1.0), 0.94, 0.23, None, 0.0, "brushed", 0.0, 0.2),
    "CarbonFrame":    ((0.036, 0.042, 0.052, 1.0), 0.42, 0.48, None, 0.0, "rubber", 0.0, 0.3),
    "PolymerDark":    ((0.055, 0.066, 0.084, 1.0), 0.14, 0.56, None, 0.0, "rubber", 0.0, 0.35),
    "GripRubber":     ((0.032, 0.038, 0.048, 1.0), 0.02, 0.86, None, 0.0, "rubber", 0.0, 0.5),
    "CopperCoil":     ((0.78, 0.42, 0.18, 1.0), 0.94, 0.24, None, 0.0, "brushed", 0.0, 0.2),
    "TacticalOrange": ((0.92, 0.33, 0.08, 1.0), 0.12, 0.32, None, 0.0, None, 0.12, 0.26),
    "HazardAmber":    ((0.96, 0.62, 0.10, 1.0), 0.10, 0.34, None, 0.0, None, 0.10, 0.28),
    "RadiatorPearl":  ((0.90, 0.92, 0.95, 1.0), 0.14, 0.40, None, 0.0, None, 0.0, 0.3),
    "SolarDeepBlue":  ((0.032, 0.11, 0.32, 1.0), 0.84, 0.20, None, 0.0, "panel", 0.35, 0.14),
    "SolarGoldBus":   ((0.82, 0.60, 0.20, 1.0), 0.94, 0.22, None, 0.0, None, 0.0, 0.2),
    "SmokedCanopy":   ((0.028, 0.058, 0.092, 1.0), 0.92, 0.06, (0.02, 0.12, 0.18, 1.0), 0.35, None, 0.60, 0.05),
    "OpticGlass":     ((0.04, 0.18, 0.26, 1.0), 0.72, 0.07, (0.08, 0.56, 0.70, 1.0), 1.4, None, 0.50, 0.06),
    "IonCyan":        ((0.12, 0.86, 1.0, 1.0), 0.0, 0.14, (0.14, 0.88, 1.0, 1.0), 3.4, None, 0.0, 0.2),
    "ThrusterAmber":  ((1.0, 0.54, 0.10, 1.0), 0.0, 0.16, (1.0, 0.52, 0.08, 1.0), 3.2, None, 0.0, 0.2),
    "NavRed":         ((1.0, 0.14, 0.08, 1.0), 0.0, 0.16, (1.0, 0.12, 0.06, 1.0), 2.6, None, 0.0, 0.2),
    "NavGreen":       ((0.14, 0.96, 0.44, 1.0), 0.0, 0.16, (0.12, 0.94, 0.42, 1.0), 2.6, None, 0.0, 0.2),
    "NoseLamp":       ((0.94, 0.97, 1.0, 1.0), 0.0, 0.14, (0.94, 0.97, 1.0, 1.0), 3.5, None, 0.0, 0.2),

    # --- Alien Chitin (Organic / Predatory) ---
    "ChitinDark":     ((0.065, 0.052, 0.078, 1.0), 0.26, 0.28, None, 0.0, "rubber", 0.55, 0.18),
    "ChitinIris":     ((0.18, 0.095, 0.26, 1.0), 0.40, 0.24, None, 0.0, "panel", 0.65, 0.16),
    "CarapaceBone":   ((0.76, 0.69, 0.58, 1.0), 0.08, 0.30, None, 0.0, None, 0.20, 0.28),
    "BioMembrane":    ((0.28, 0.085, 0.14, 1.0), 0.04, 0.42, None, 0.0, "rubber", 0.25, 0.30),
    "JointChitin":    ((0.16, 0.14, 0.19, 1.0), 0.62, 0.30, None, 0.0, "brushed", 0.25, 0.22),
    "BioAmber":       ((1.0, 0.44, 0.08, 1.0), 0.0, 0.12, (1.0, 0.42, 0.06, 1.0), 3.8, None, 0.0, 0.2),
    "BioCrimson":     ((1.0, 0.14, 0.22, 1.0), 0.0, 0.12, (1.0, 0.12, 0.20, 1.0), 3.8, None, 0.0, 0.2),

    # --- Alien Hybrid Bio-Crystal ---
    "ObsidianCarapace": ((0.052, 0.062, 0.092, 1.0), 0.58, 0.22, None, 0.0, "panel", 0.50, 0.16),
    "HarmonicAlloy":  ((0.12, 0.29, 0.31, 1.0), 0.86, 0.22, None, 0.0, "brushed", 0.35, 0.18),
    "VoidCrystal":    ((0.68, 0.16, 0.96, 1.0), 0.18, 0.10, (0.64, 0.14, 0.98, 1.0), 3.2, None, 0.70, 0.06),
    "BioViolet":      ((0.76, 0.22, 1.0, 1.0), 0.0, 0.12, (0.74, 0.18, 1.0, 1.0), 4.0, None, 0.0, 0.2),
    "BioCyan":        ((0.14, 0.94, 0.86, 1.0), 0.0, 0.12, (0.12, 0.92, 0.84, 1.0), 3.8, None, 0.0, 0.2),

    # --- Alien Geometric Relic ---
    "RelicObsidian":  ((0.038, 0.042, 0.056, 1.0), 0.76, 0.18, None, 0.0, "panel", 0.75, 0.12),
    "RelicBronze":    ((0.74, 0.54, 0.24, 1.0), 0.94, 0.20, None, 0.0, "brushed", 0.15, 0.22),
    "RelicLattice":   ((0.10, 0.11, 0.14, 1.0), 0.82, 0.32, None, 0.0, "brushed", 0.0, 0.25),
    "SingularityGold": ((1.0, 0.72, 0.18, 1.0), 0.0, 0.10, (1.0, 0.68, 0.14, 1.0), 3.6, None, 0.0, 0.2),
    "RelicCyan":      ((0.16, 0.90, 1.0, 1.0), 0.0, 0.12, (0.14, 0.88, 1.0, 1.0), 3.4, None, 0.0, 0.2),
    "RelicMagenta":   ((1.0, 0.18, 0.62, 1.0), 0.0, 0.12, (1.0, 0.16, 0.60, 1.0), 3.8, None, 0.0, 0.2),
}


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_mat(name: str, pbr_scale: float = 2.0):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    color, metallic, roughness, emission, emit_strength, pbr_style, coat_w, coat_r = PALETTES[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = color
        bsdf.inputs["Metallic"].default_value = metallic
        bsdf.inputs["Roughness"].default_value = roughness
        if "Coat Weight" in bsdf.inputs:
            bsdf.inputs["Coat Weight"].default_value = coat_w
            bsdf.inputs["Coat Roughness"].default_value = coat_r
        if emission is not None:
            bsdf.inputs["Emission Color"].default_value = emission
            bsdf.inputs["Emission Strength"].default_value = emit_strength
    if pbr_style == "hull_trim":
        blender_audit.apply_orbital_hull_maps(mat, scale=pbr_scale, normal_strength=0.24, use_albedo=True)
    elif pbr_style in ("panel", "brushed", "rubber"):
        nrm = 0.26 if pbr_style == "panel" else (0.22 if pbr_style == "brushed" else 0.20)
        blender_audit.apply_micro_pbr_maps(mat, style=pbr_style, scale=pbr_scale, normal_strength=nrm)
    return mat


def set_smooth(obj, smooth: bool = True):
    for poly in obj.data.polygons:
        poly.use_smooth = smooth
    return obj


def add_bevel(obj, width: float = 0.008, segments: int = 2, angle_deg: float = 28.0):
    mod = obj.modifiers.new("Bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = radians(angle_deg)
    return obj


def add_edge_split(obj, angle_deg: float = 38.0):
    mod = obj.modifiers.new("EdgeSplit", "EDGE_SPLIT")
    mod.split_angle = radians(angle_deg)
    mod.use_edge_angle = True
    mod.use_edge_sharp = True
    return obj


def add_box(name, loc, size, mat_name, rot=(0.0, 0.0, 0.0), bevel=0.006, segments=2, pbr_scale=2.0):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0.0:
        add_bevel(obj, width=bevel, segments=segments)
    obj.data.materials.append(get_mat(mat_name, pbr_scale))
    return obj


def add_cyl(name, loc, radius, depth, mat_name, rot=(0.0, 0.0, 0.0), verts=24, bevel=0.0, smooth=True, pbr_scale=2.0):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    if bevel > 0.0:
        add_bevel(obj, width=bevel, segments=1)
    obj.data.materials.append(get_mat(mat_name, pbr_scale))
    set_smooth(obj, smooth)
    if smooth:
        add_edge_split(obj, 38.0)
    return obj


def add_cone(name, loc, r1, r2, depth, mat_name, rot=(0.0, 0.0, 0.0), verts=20, bevel=0.0, smooth=True, pbr_scale=2.0):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    if bevel > 0.0:
        add_bevel(obj, width=bevel, segments=1)
    obj.data.materials.append(get_mat(mat_name, pbr_scale))
    set_smooth(obj, smooth)
    if smooth:
        add_edge_split(obj, 38.0)
    return obj


def add_sphere(name, loc, scale, mat_name, rot=(0.0, 0.0, 0.0), segs=24, rings=14, smooth=True, pbr_scale=2.0):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    obj.data.materials.append(get_mat(mat_name, pbr_scale))
    set_smooth(obj, smooth)
    return obj


def add_icosphere(name, loc, radius, mat_name, subdivs=1, scale=(1.0, 1.0, 1.0), rot=(0.0, 0.0, 0.0), smooth=False, pbr_scale=2.0):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=subdivs, radius=radius, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    obj.data.materials.append(get_mat(mat_name, pbr_scale))
    set_smooth(obj, smooth)
    return obj


def add_torus(name, loc, major_r, minor_r, mat_name, rot=(0.0, 0.0, 0.0), maj_seg=32, min_seg=12, scale=(1.0, 1.0, 1.0), pbr_scale=2.0):
    bpy.ops.mesh.primitive_torus_add(
        major_radius=major_r,
        minor_radius=minor_r,
        major_segments=maj_seg,
        minor_segments=min_seg,
        location=loc,
        rotation=rot,
    )
    obj = bpy.context.active_object
    obj.name = name
    if scale != (1.0, 1.0, 1.0):
        obj.scale = scale
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(get_mat(mat_name, pbr_scale))
    set_smooth(obj, True)
    return obj


def add_strut(name, p0, p1, r0, r1, mat_name, verts=12, pbr_scale=2.0):
    v0, v1 = Vector(p0), Vector(p1)
    delta = v1 - v0
    length = max(delta.length, 0.005)
    mid = (v0 + v1) * 0.5
    rot = delta.normalized().to_track_quat("Z", "Y").to_euler()
    return add_cone(name, mid, r0, r1, length, mat_name, rot=rot, verts=verts, smooth=True, pbr_scale=pbr_scale)


def add_loft(name, sections, mat_name, close_ends=True, smooth=False, bevel=0.0, pbr_scale=2.0):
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
    if close_ends:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(get_mat(mat_name, pbr_scale))
    if bevel > 0.0:
        add_bevel(obj, width=bevel, segments=1)
    set_smooth(obj, smooth)
    if smooth:
        add_edge_split(obj, 42.0)
    return obj


def add_hollow_nozzle(name, loc, r_throat, r_exit, length, thickness, mat_name, axis="Y", verts=24, pbr_scale=2.0):
    """True hollow tapered exhaust bell centered at loc extending toward +axis (usually +Y aft)."""
    t_len = max(thickness, min(r_throat, r_exit) * 0.14)
    profile = [
        (r_throat, 0.0),
        (r_throat * 0.92, length * 0.22),
        (r_exit * 0.96, length * 0.65),
        (r_exit, length),
        (max(0.01, r_exit - t_len), length),
        (max(0.01, r_exit * 0.96 - t_len), length * 0.65),
        (max(0.01, r_throat * 0.92 - t_len), length * 0.22),
        (max(0.01, r_throat - t_len), 0.0),
    ]
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    bm = bmesh.new()
    cx, cy, cz = loc
    rings = []
    for r, d in profile:
        ring = []
        for i in range(verts):
            a = 2.0 * pi * i / verts
            if axis == "Y":
                ring.append(bm.verts.new(Vector((cx + r * cos(a), cy + d, cz + r * sin(a)))))
            elif axis == "-Y":
                ring.append(bm.verts.new(Vector((cx + r * cos(a), cy - d, cz + r * sin(a)))))
            else:
                ring.append(bm.verts.new(Vector((cx + r * cos(a), cy + r * sin(a), cz + d))))
        rings.append(ring)
    m = len(rings)
    for k in range(m):
        r0 = rings[k]
        r1 = rings[(k + 1) % m]
        for i in range(verts):
            inext = (i + 1) % verts
            bm.faces.new((r0[i], r0[inext], r1[inext], r1[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(get_mat(mat_name, pbr_scale))
    set_smooth(obj, True)
    add_edge_split(obj, 42.0)
    return obj


def add_curved_tube(name, sections, mat_name, segs=16, ridge=0.0, cap_ends=True, pbr_scale=2.0):
    """Organic loft through list of (center_xyz, rx, rz) with optional dorsal ridge."""
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    bm = bmesh.new()
    rings = []
    for i_s, (c, rx, rz) in enumerate(sections):
        cv = Vector(c)
        if len(sections) > 1:
            if i_s == 0:
                tangent = (Vector(sections[1][0]) - cv)
            elif i_s == len(sections) - 1:
                tangent = (cv - Vector(sections[-2][0]))
            else:
                tangent = (Vector(sections[i_s + 1][0]) - Vector(sections[i_s - 1][0]))
        else:
            tangent = Vector((0.0, 1.0, 0.0))
        if tangent.length < 1e-5:
            tangent = Vector((0.0, 1.0, 0.0))
        else:
            tangent.normalize()
        up_ref = Vector((0.0, 0.0, 1.0)) if abs(tangent.z) < 0.92 else Vector((1.0, 0.0, 0.0))
        right = tangent.cross(up_ref).normalized()
        up = right.cross(tangent).normalized()
        ring = []
        for i in range(segs):
            a = 2.0 * pi * i / segs
            s = sin(a)
            r_mod = (1.0 + ridge) if (ridge > 0.0 and s > 0.70) else 1.0
            pt = cv + right * (cos(a) * rx) + up * (s * rz * r_mod)
            ring.append(bm.verts.new(pt))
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
    obj.data.materials.append(get_mat(mat_name, pbr_scale))
    set_smooth(obj, True)
    return obj


def add_crystal_prism(name, loc, radius, length, mat_name, rot=(0.0, 0.0, 0.0), sides=6, tip_ratio=0.28, pbr_scale=2.0):
    """Double-terminated faceted crystal shard aligned along local Z."""
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    bm = bmesh.new()
    half = length * 0.5
    shoulder = max(0.01, half * (1.0 - tip_ratio))
    bot_v = bm.verts.new(Vector((0.0, 0.0, -half)))
    top_v = bm.verts.new(Vector((0.0, 0.0, half)))
    r_bot = []
    r_top = []
    for i in range(sides):
        a = 2.0 * pi * i / sides
        r_bot.append(bm.verts.new(Vector((radius * cos(a), radius * sin(a), -shoulder))))
        r_top.append(bm.verts.new(Vector((radius * 0.90 * cos(a), radius * 0.90 * sin(a), shoulder))))
    for i in range(sides):
        inext = (i + 1) % sides
        bm.faces.new((bot_v, r_bot[inext], r_bot[i]))
        bm.faces.new((r_bot[i], r_bot[inext], r_top[inext], r_top[i]))
        bm.faces.new((r_top[i], r_top[inext], top_v))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = loc
    obj.rotation_euler = rot
    obj.data.materials.append(get_mat(mat_name, pbr_scale))
    set_smooth(obj, False)
    return obj


def add_gyro_ring(name, loc, radius, width, thickness, mat_name, rot=(0.0, 0.0, 0.0), segs=36, bevel=0.0, pbr_scale=2.0):
    """Crisp faceted/beveled hollow band ring in local XY plane (axis along Z)."""
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    bm = bmesh.new()
    ri = max(0.02, radius - thickness * 0.5)
    ro = radius + thickness * 0.5
    hw = width * 0.5
    profile = [(ri, -hw), (ro, -hw), (ro, hw), (ri, hw)]
    rings = []
    for i in range(segs):
        a = 2.0 * pi * i / segs
        ca, sa = cos(a), sin(a)
        rings.append([bm.verts.new(Vector((r * ca, r * sa, z))) for r, z in profile])
    for i in range(segs):
        r0, r1 = rings[i], rings[(i + 1) % segs]
        for j in range(4):
            jn = (j + 1) % 4
            bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = loc
    obj.rotation_euler = rot
    obj.data.materials.append(get_mat(mat_name, pbr_scale))
    if bevel > 0.0:
        add_bevel(obj, width=bevel, segments=1)
    set_smooth(obj, False)
    add_edge_split(obj, 38.0)
    return obj


def chine_ring(y, rx, rz_top, rz_bot, z_mid, shoulder=0.58, chine_z=0.02):
    """Sharp stealth-fighter diamond/octagonal lifting-body cross-section along Y."""
    return [
        (0.0, y, z_mid + rz_top),
        (rx * shoulder, y, z_mid + rz_top * 0.64),
        (rx, y, z_mid + chine_z),
        (rx * 0.72, y, z_mid - rz_bot * 0.88),
        (0.0, y, z_mid - rz_bot),
        (-rx * 0.72, y, z_mid - rz_bot * 0.88),
        (-rx, y, z_mid + chine_z),
        (-rx * shoulder, y, z_mid + rz_top * 0.64),
    ]


def join_group(name: str, objs: list, origin=(0.0, 0.0, 0.0), uv_margin: float = 0.015):
    """Apply modifiers, join objs, set exact hinge pivot at origin, fix normals, smart-UV unwrap."""
    bpy.ops.object.select_all(action="DESELECT")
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
    if len(objs) > 1:
        bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = name
    joined.data.name = f"{name}_Mesh"

    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    ox, oy, oz = origin
    if (ox * ox + oy * oy + oz * oz) > 1e-10:
        joined.data.transform(Matrix.Translation((-ox, -oy, -oz)))
        joined.location = Vector((ox, oy, oz))

    bpy.ops.object.select_all(action="DESELECT")
    joined.select_set(True)
    bpy.context.view_layer.objects.active = joined
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.uv.smart_project(angle_limit=radians(66.0), island_margin=uv_margin)
    bpy.ops.object.mode_set(mode="OBJECT")
    return joined


def attach(parent, child):
    child.parent = parent
    child.matrix_parent_inverse = parent.matrix_world.inverted()


def render_views(out_dir: Path, target: Vector, radius: float, views, res_x=760, res_y=520, samples=20, add_floor=False, exposure=0.24):
    """Wrap blender_audit.setup_eevee_studio with boosted fill/rim and safe clipping for all scales."""
    out_dir.mkdir(parents=True, exist_ok=True)
    cam_obj, _ = blender_audit.setup_eevee_studio(target, radius, res_x=res_x, res_y=res_y, samples=samples, add_floor=add_floor)
    scene = bpy.context.scene
    scene.view_settings.exposure = exposure
    cam_obj.data.lens = 46.0
    cam_obj.data.clip_start = max(0.005, radius * 0.004)
    cam_obj.data.clip_end = max(1200.0, radius * 16.0)

    for obj in scene.objects:
        if obj.type == "LIGHT":
            if obj.name == "FillLight":
                obj.data.energy *= 1.45
            elif obj.name == "RimLight":
                obj.data.energy *= 1.35

    rendered = []
    for name, az_deg, el_deg, mult in views:
        dist = max(radius * mult, 0.28)
        az = radians(az_deg)
        el = radians(el_deg)
        loc = Vector((
            target.x + dist * sin(az) * cos(el),
            target.y - dist * cos(az) * cos(el),
            target.z + dist * sin(el),
        ))
        cam_obj.location = loc
        cam_obj.rotation_euler = (target - loc).to_track_quat("-Z", "Y").to_euler()
        path = out_dir / f"{name}.png"
        scene.render.filepath = str(path)
        bpy.ops.render.render(write_still=True)
        rendered.append(str(path))
    return rendered


def export_asset(asset_id: str, root_obj, child_objs: list, views, add_floor=False, extra_meta: dict = None, res_x=760, res_y=520, exposure=0.24):
    """Save .blend, export metric Y-up GLB, render 4 EEVEE views, and write audit.json."""
    out_dir = ART_DIR / asset_id
    out_dir.mkdir(parents=True, exist_ok=True)

    all_objs = [root_obj] + list(child_objs)
    bpy.context.view_layer.update()
    metrics = blender_audit.collect_scene_metrics([o for o in all_objs if o.type == "MESH"])
    sx, sy, sz = metrics["size_m"]
    metrics["asset_id"] = asset_id
    metrics["godot_size_m"] = [sx, sz, sy]
    metrics["nodes"] = [o.name for o in all_objs]
    metrics["root_node"] = root_obj.name
    if extra_meta:
        metrics.update(extra_meta)

    blend_path = out_dir / f"{asset_id}.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(blend_path))

    glb_path = out_dir / f"{asset_id}.glb"
    bpy.ops.object.select_all(action="DESELECT")
    for o in all_objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = root_obj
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
    print(f"[FLEET] {asset_id:22s} | {glb_kb:6.1f} KB | {metrics['verts']:5d} v / {metrics['tris']:5d} t | size={metrics['size_m']} m | nodes={len(all_objs)}")

    target = Vector(metrics["center_m"])
    radius = max(sx, sy, sz) * 0.56
    render_views(
        out_dir / "renders",
        target=target,
        radius=radius,
        views=views,
        res_x=res_x,
        res_y=res_y,
        samples=20,
        add_floor=add_floor,
        exposure=exposure,
    )
    blender_audit.write_audit_json(out_dir / "audit.json", metrics)
    return metrics
