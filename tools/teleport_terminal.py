"""Generate the Asterion two-way transporter terminal GLB (`art/teleport_terminal/teleport_terminal.glb`).

Run from repository root:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/teleport_terminal.py

Coordinate convention (Blender -> glTF Y-up Godot):
    Blender (X, Y, Z) -> Godot (X, Z, -Y)
    Open walk-on front: Blender -Y -> Godot +Z
    Up:                 Blender +Z -> Godot +Y
    Right:              Blender +X -> Godot +X

Target footprint:
    Origin at floor center (0, 0, 0)
    Width  ~2.2 m (X in [-1.1, +1.1])
    Depth  ~2.0 m (Z in [-1.0, +1.0] Godot -> Y in [-1.0, +1.0] Blender)
    Height ~2.95 m (Y in [0.0, 2.95] Godot -> Z in [0.0, 2.95] Blender)

Required nodes:
    TeleportPad (root) — chamfered circular/octagonal pad (r ~1.0 m, h 0.08 m), hazard trim, rear arch base
    PadRing            — recessed glowing cyan transporter ring(s) flush in top deck (Godot y ~0.085 m)
    EmitterCore        — curved overhead transporter arch (rear/sides, front open), emitter lenses (y ~2.75 m), vertical strips
    ScreenPanel        — right-front control podium (Godot x ~+0.96, z ~+0.45, h ~1.12 m) angled toward player

Budget: <= 350 KB GLB, 2,000 - 3,500 tris.
"""
from __future__ import annotations

from math import cos, pi, radians, sin
from pathlib import Path
import sys
import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools"))
import blender_audit

OUT_DIR = REPO_ROOT / "art" / "teleport_terminal"
BUDGET_KB = 350.0
MIN_TRIS = 2000
MAX_TRIS = 3500

# Asterion interior/dock palette: brushed titanium, dark slate, subtle amber hazard trim, cyan energy accents.
# (BaseColorRGBA, Metallic, Roughness, EmissionRGBA, EmitStrength, UsePanelPBR)
PALETTE = {
    "BrushedTi":     ((0.58, 0.64, 0.70, 1.0), 0.90, 0.25, None, 0.0, True),
    "CeramicTrim":   ((0.80, 0.84, 0.87, 1.0), 0.20, 0.34, None, 0.0, True),
    "DarkSlate":     ((0.10, 0.13, 0.17, 1.0), 0.74, 0.36, None, 0.0, True),
    "GraphiteCore":  ((0.045, 0.055, 0.070, 1.0), 0.48, 0.48, None, 0.0, False),
    "HazardAmber":   ((0.95, 0.56, 0.08, 1.0), 0.12, 0.34, None, 0.0, False),
    "AmberGlow":     ((1.00, 0.52, 0.06, 1.0), 0.00, 0.18, (1.00, 0.50, 0.05, 1.0), 2.1, False),
    "CyanEnergy":    ((0.08, 0.88, 1.00, 1.0), 0.00, 0.14, (0.06, 0.86, 1.00, 1.0), 2.6, False),
    "ScreenGlass":   ((0.02, 0.14, 0.19, 1.0), 0.15, 0.12, (0.05, 0.48, 0.60, 1.0), 1.45, False),
}


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_mat(name: str, pbr_scale: float = 2.0):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    color, metallic, roughness, emission, emit_strength, use_panel = PALETTE[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = color
        bsdf.inputs["Metallic"].default_value = metallic
        bsdf.inputs["Roughness"].default_value = roughness
        if emission is not None:
            bsdf.inputs["Emission Color"].default_value = emission
            bsdf.inputs["Emission Strength"].default_value = emit_strength
    if use_panel:
        blender_audit.apply_micro_pbr_maps(mat, style="panel", scale=pbr_scale, normal_strength=0.28)
    return mat


def add_bevel(obj, width=0.010, segments=1, angle_deg=30.0):
    mod = obj.modifiers.new("Bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = radians(angle_deg)


def set_smooth(obj, smooth=True):
    for poly in obj.data.polygons:
        poly.use_smooth = smooth


def add_box(name, loc, size, mat_name, rot=(0.0, 0.0, 0.0), bevel=0.0, segments=1):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0.0:
        add_bevel(obj, width=bevel, segments=segments)
    obj.data.materials.append(get_mat(mat_name))
    return obj


def add_cyl(name, loc, radius, depth, mat_name, rot=(0.0, 0.0, 0.0), verts=16, bevel=0.0, smooth=False):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    if bevel > 0.0:
        add_bevel(obj, width=bevel, segments=1)
    obj.data.materials.append(get_mat(mat_name))
    set_smooth(obj, smooth)
    return obj


def add_cone(name, loc, r1, r2, depth, mat_name, rot=(0.0, 0.0, 0.0), verts=16, smooth=False):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(get_mat(mat_name))
    set_smooth(obj, smooth)
    return obj


def add_strut(name, p0, p1, w, h, mat_name, bevel=0.0):
    v0 = Vector(p0)
    v1 = Vector(p1)
    mid = (v0 + v1) * 0.5
    vec = v1 - v0
    rot = vec.to_track_quat("Z", "Y").to_euler()
    return add_box(name, mid, (w, h, vec.length), mat_name, rot=rot, bevel=bevel)


def add_revolved_profile(name, profile_rz, mat_name, segs=24, smooth=False, offset=(0.0, 0.0, 0.0)):
    """Revolve a closed 2D (radius, z) profile around the Z axis."""
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    bm = bmesh.new()
    ox, oy, oz = offset
    rings = []
    for i in range(segs):
        a = 2.0 * pi * i / segs
        ca, sa = cos(a), sin(a)
        rings.append([bm.verts.new(Vector((ox + r * ca, oy + r * sa, oz + z))) for r, z in profile_rz])
    m = len(profile_rz)
    for i in range(segs):
        r0 = rings[i]
        r1 = rings[(i + 1) % segs]
        for j in range(m):
            jn = (j + 1) % m
            bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(get_mat(mat_name))
    set_smooth(obj, smooth)
    return obj


def add_swept_arch_loft(name, spine_pts, cross_section, mat_name, smooth=False):
    """Sweep a closed 2D (local_radial_x, local_depth_y) profile along a 3D arch centerline."""
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    bm = bmesh.new()
    rings = []
    n_pts = len(spine_pts)
    for idx, (pt, half_w, half_d) in enumerate(spine_pts):
        p = Vector(pt)
        if idx == 0:
            tangent = (Vector(spine_pts[1][0]) - p).normalized()
        elif idx == n_pts - 1:
            tangent = (p - Vector(spine_pts[-2][0])).normalized()
        else:
            tangent = (Vector(spine_pts[idx + 1][0]) - Vector(spine_pts[idx - 1][0])).normalized()
        # Keep local depth axis aligned toward world Y so arch wraps cleanly along X-Z plane!
        binorm = Vector((0.0, 1.0, 0.0))
        norm = tangent.cross(binorm).normalized()
        ring = []
        for lx, ly in cross_section:
            wp = p + norm * (lx * half_w) + binorm * (ly * half_d)
            ring.append(bm.verts.new(wp))
        rings.append(ring)
    m = len(cross_section)
    for i in range(n_pts - 1):
        r0, r1 = rings[i], rings[i + 1]
        for j in range(m):
            jn = (j + 1) % m
            bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(get_mat(mat_name))
    set_smooth(obj, smooth)
    return obj


def join_group(name: str, objs: list, origin=(0.0, 0.0, 0.0)):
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

    ox, oy, oz = origin
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if Vector((ox, oy, oz)).length_squared > 1e-10:
        joined.data.transform(Matrix.Translation((-ox, -oy, -oz)))
        joined.location = Vector((ox, oy, oz))

    bpy.ops.object.select_all(action="DESELECT")
    joined.select_set(True)
    bpy.context.view_layer.objects.active = joined
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.uv.smart_project(angle_limit=radians(66.0), island_margin=0.015)
    bpy.ops.object.mode_set(mode="OBJECT")
    return joined


def build_teleport_pad():
    """Root node: raised chamfered pad (r ~1.0 m, h = 0.08 m), amber perimeter hazard trim, rear arch base."""
    parts = []

    # Main chamfered circular/16-sided raised deck resting squarely at z = 0.0, top surface at z = 0.08 m.
    pad_profile = [
        (0.01, 0.000),
        (0.99, 0.000),
        (0.99, 0.025),
        (0.93, 0.080),
        (0.79, 0.080),
        (0.77, 0.072),
        (0.70, 0.072),
        (0.68, 0.080),
        (0.49, 0.080),
        (0.47, 0.073),
        (0.40, 0.073),
        (0.38, 0.080),
        (0.01, 0.080),
    ]
    parts.append(add_revolved_profile("PadMainDeck", pad_profile, "DarkSlate", segs=16, smooth=False))

    # Brushed titanium outer bevel armor segments (8 chamfered lugs clamping the pad deck).
    for i in range(8):
        ang = radians(i * 45.0 + 22.5)
        ca, sa = cos(ang), sin(ang)
        parts.append(add_box(
            f"PadClamp_{i}", (0.945 * ca, 0.945 * sa, 0.036),
            (0.11, 0.34, 0.072), "BrushedTi", rot=(0.0, 0.0, ang),
        ))
        if i in (0, 3, 4, 7):
            parts.append(add_box(
                f"PadHazard_{i}", (0.975 * ca, 0.975 * sa, 0.038),
                (0.028, 0.22, 0.044), "HazardAmber", rot=(0.0, 0.0, ang),
            ))

    # Flush center metallic alignment disc inside inner glowing ring.
    parts.append(add_cyl("PadCenterDisc", (0.0, 0.0, 0.081), 0.24, 0.008, "BrushedTi", verts=16))
    parts.append(add_cyl("PadCenterHub", (0.0, 0.0, 0.084), 0.11, 0.006, "GraphiteCore", verts=8))

    # Subtle radial floor seam ribs leading toward the 8 facets (flush ~0.083 m).
    for i in range(8):
        ang = radians(i * 45.0)
        ca, sa = cos(ang), sin(ang)
        parts.append(add_box(
            f"PadSpoke_{i}", (0.56 * ca, 0.56 * sa, 0.079),
            (0.24, 0.036, 0.008), "BrushedTi", rot=(0.0, 0.0, ang),
        ))

    # Front walk-on entry bevel threshold plate resting squarely at z >= 0.0 (Blender -Y = Godot +Z).
    parts.append(add_box("FrontThreshold", (0.0, -0.94, 0.032), (0.68, 0.11, 0.042), "BrushedTi", rot=(radians(-18), 0.0, 0.0)))
    for sx in (-1, 1):
        parts.append(add_box(f"FrontWarn_{sx}", (sx * 0.26, -0.955, 0.038), (0.14, 0.038, 0.022), "HazardAmber"))

    # Rear curved structural arch anchor plinth wrapping behind pad (+Y Blender = -Z Godot, max Y <= +0.99 m!).
    parts.append(add_box("RearPlinth", (0.0, 0.78, 0.13), (1.36, 0.36, 0.26), "DarkSlate", bevel=0.014))
    parts.append(add_box("RearPlinthCap", (0.0, 0.76, 0.27), (1.12, 0.24, 0.045), "BrushedTi"))
    for sx in (-1, 1):
        parts.append(add_box(f"PillarBase_{sx}", (sx * 0.89, 0.24, 0.16), (0.28, 0.44, 0.32), "DarkSlate", bevel=0.012))
        parts.append(add_box(f"PillarCollar_{sx}", (sx * 0.89, 0.24, 0.33), (0.25, 0.40, 0.05), "BrushedTi"))
        parts.append(add_box(f"PillarHazard_{sx}", (sx * 0.99, 0.14, 0.18), (0.06, 0.24, 0.05), "HazardAmber"))
        parts.append(add_strut(f"RearGusset_{sx}", (sx * 0.62, 0.74, 0.16), (sx * 0.88, 0.38, 0.26), 0.12, 0.16, "GraphiteCore"))

    # Subtle cable conduit channel connecting right pillar base cleanly to right-front podium foot.
    parts.append(add_strut("PodiumConduit", (0.88, 0.05, 0.055), (0.93, -0.34, 0.055), 0.085, 0.075, "GraphiteCore"))

    return join_group("TeleportPad", parts, origin=(0.0, 0.0, 0.0))


def build_pad_ring():
    """Separate emissive node: recessed glowing cyan rings flush in top deck (Godot y ~0.085 m)."""
    parts = []
    # 16-segment rings align seamlessly with the 16-sided chamfered pad deck!
    outer_prof = [(0.705, 0.075), (0.765, 0.075), (0.765, 0.086), (0.705, 0.086)]
    parts.append(add_revolved_profile("OuterPadRing", outer_prof, "CyanEnergy", segs=16, smooth=False))
    inner_prof = [(0.405, 0.075), (0.465, 0.075), (0.465, 0.086), (0.405, 0.086)]
    parts.append(add_revolved_profile("InnerPadRing", inner_prof, "CyanEnergy", segs=16, smooth=False))
    core_prof = [(0.135, 0.079), (0.165, 0.079), (0.165, 0.087), (0.135, 0.087)]
    parts.append(add_revolved_profile("CenterCoreRing", core_prof, "CyanEnergy", segs=12, smooth=False))
    for i in range(4):
        ang = radians(i * 90.0 + 45.0)
        ca, sa = cos(ang), sin(ang)
        parts.append(add_box(
            f"RingTick_{i}", (0.585 * ca, 0.585 * sa, 0.084),
            (0.16, 0.028, 0.008), "CyanEnergy", rot=(0.0, 0.0, ang),
        ))
    return join_group("PadRing", parts, origin=(0.0, 0.0, 0.0))


def build_emitter_core():
    """Curved overhead transporter arch rising from rear/sides (front wide open!) to Z ~2.95 m."""
    parts = []

    # Chamfered hexagonal cross-section keeps sleek beveled aerospace look while cutting tris cleanly.
    arch_sec = [
        (-1.00, -0.58),
        (-0.55, -1.00),
        (0.55,  -1.00),
        (1.00,  -0.58),
        (1.00,   0.58),
        (0.55,   1.00),
        (-0.55,  1.00),
        (-1.00,  0.58),
    ]

    # 9-station smooth curved arch (arch Y strictly in [+0.18, +0.28], leaving ENTIRE front wide open!).
    spine_pts = [
        ((-0.89, 0.24, 0.30), 0.115, 0.165),
        ((-0.96, 0.26, 0.96), 0.105, 0.155),
        ((-0.96, 0.28, 1.66), 0.100, 0.145),
        ((-0.74, 0.26, 2.38), 0.095, 0.140),
        ((0.00,  0.18, 2.84), 0.105, 0.155),
        ((0.74,  0.26, 2.38), 0.095, 0.140),
        ((0.96,  0.28, 1.66), 0.100, 0.145),
        ((0.96,  0.26, 0.96), 0.105, 0.155),
        ((0.89,  0.24, 0.30), 0.115, 0.165),
    ]
    parts.append(add_swept_arch_loft("MainArchFrame", spine_pts, arch_sec, "BrushedTi", smooth=False))

    inner_pts = [
        ((-0.78, 0.24, 0.34), 0.048, 0.095),
        ((-0.84, 0.26, 0.96), 0.045, 0.092),
        ((-0.84, 0.28, 1.64), 0.044, 0.088),
        ((-0.64, 0.26, 2.29), 0.044, 0.086),
        ((0.00,  0.18, 2.71), 0.048, 0.095),
        ((0.64,  0.26, 2.29), 0.044, 0.086),
        ((0.84,  0.28, 1.64), 0.044, 0.088),
        ((0.84,  0.26, 0.96), 0.045, 0.092),
        ((0.78,  0.24, 0.34), 0.048, 0.095),
    ]
    parts.append(add_swept_arch_loft("InnerArchTrim", inner_pts, arch_sec, "DarkSlate", smooth=False))

    # Rear curved stabilizing pylon arms anchoring arch shoulders down into RearPlinth.
    for sx in (-1, 1):
        parts.append(add_strut(f"RearPylonLow_{sx}", (sx * 0.42, 0.78, 0.24), (sx * 0.72, 0.62, 1.38), 0.09, 0.11, "DarkSlate"))
        parts.append(add_strut(f"RearPylonHi_{sx}", (sx * 0.72, 0.62, 1.38), (sx * 0.80, 0.32, 2.18), 0.08, 0.095, "BrushedTi"))
        parts.append(add_strut(f"PylonTie_{sx}", (sx * 0.72, 0.62, 1.38), (sx * 0.94, 0.28, 1.42), 0.07, 0.07, "GraphiteCore"))

        # Vertical recessed glowing cyan side status strips nested cleanly into InnerArchTrim!
        parts.append(add_box(f"SideStripFrame_{sx}", (sx * 0.815, 0.25, 1.18), (0.045, 0.09, 1.24), "GraphiteCore"))
        parts.append(add_box(f"SideStripGlow_{sx}", (sx * 0.790, 0.24, 1.18), (0.022, 0.048, 1.14), "CyanEnergy"))
        # Flush amber safety collar hugging outer pillar cleanly.
        parts.append(add_box(f"PillarAmberCollar_{sx}", (sx * 0.93, 0.25, 0.62), (0.22, 0.33, 0.055), "HazardAmber"))

    # Subtle curved rear dorsal crest capping total height cleanly at Z = 2.95 m!
    parts.append(add_box("ApexCrest", (0.0, 0.18, 2.91), (0.64, 0.30, 0.08), "DarkSlate"))
    parts.append(add_box("ApexAccent", (0.0, 0.025, 2.905), (0.34, 0.025, 0.028), "AmberGlow"))

    # Overhead circular transporter emitter canopy centered over pad (0.0, 0.0, 2.75 m)!
    parts.append(add_strut("CanopyBridge", (0.0, 0.18, 2.82), (0.0, 0.0, 2.82), 0.42, 0.14, "DarkSlate"))
    canopy_prof = [
        (0.01, 2.885),
        (0.32, 2.885),
        (0.46, 2.815),
        (0.48, 2.735),
        (0.40, 2.715),
        (0.35, 2.750),
        (0.24, 2.750),
        (0.20, 2.725),
        (0.01, 2.725),
    ]
    parts.append(add_revolved_profile("OverheadCrown", canopy_prof, "DarkSlate", segs=16, smooth=False))
    parts.append(add_revolved_profile(
        "CrownTrimRing",
        [(0.455, 2.742), (0.495, 2.742), (0.495, 2.790), (0.455, 2.790)],
        "BrushedTi", segs=16, smooth=False,
    ))
    lens_outer = [(0.245, 2.746), (0.345, 2.746), (0.345, 2.730), (0.245, 2.730)]
    parts.append(add_revolved_profile("EmitterLensRing", lens_outer, "CyanEnergy", segs=16, smooth=False))
    parts.append(add_cyl("EmitterCenterLens", (0.0, 0.0, 2.724), 0.135, 0.020, "CyanEnergy", verts=12))

    # 3 slim radial emitter louver fins framing the glowing ceiling lenses.
    for i in range(6):
        ang = radians(i * 60.0)
        ca, sa = cos(ang), sin(ang)
        parts.append(add_box(f"EmitterFin_{i}", (0.30 * ca, 0.30 * sa, 2.738), (0.14, 0.026, 0.032), "BrushedTi", rot=(0.0, 0.0, ang)))

    return join_group("EmitterCore", parts, origin=(0.0, 0.0, 0.0))


def build_screen_panel():
    """Integrated right-front control podium: Godot (x ~+0.96, z ~+0.45, h ~1.12 m) angled toward player."""
    base_parts = []
    # Grounded chamfered pedestal foot resting squarely at z = 0.0.
    base_parts.append(add_box("PodiumFoot", (0.0, 0.0, 0.045), (0.30, 0.28, 0.09), "DarkSlate"))
    base_parts.append(add_box("PodiumTrim", (0.0, 0.0, 0.098), (0.24, 0.22, 0.028), "HazardAmber"))
    base_parts.append(add_strut("PodiumStem", (0.0, 0.02, 0.09), (0.0, -0.02, 0.88), 0.14, 0.16, "BrushedTi"))
    base_parts.append(add_box("PodiumCollar", (0.0, -0.02, 0.86), (0.20, 0.20, 0.06), "DarkSlate"))

    # Build console head STRICTLY in flat local coordinates, then rotate+translate together as ONE flush assembly!
    head_parts = []
    head_parts.append(add_box("ConsoleBody", (0.0, 0.0, 0.0), (0.30, 0.068, 0.34), "DarkSlate"))
    head_parts.append(add_box("ConsoleHoodTop", (0.0, -0.036, 0.156), (0.30, 0.032, 0.028), "BrushedTi"))
    head_parts.append(add_box("ConsoleHoodBot", (0.0, -0.036, -0.156), (0.30, 0.032, 0.028), "BrushedTi"))
    for sx in (-1, 1):
        head_parts.append(add_box(f"ConsoleHoodSide_{sx}", (sx * 0.138, -0.036, 0.0), (0.024, 0.032, 0.284), "BrushedTi"))
    # Recessed glowing cyan screen glass facing -Y (front) + header bar + tactile keys.
    head_parts.append(add_box("DisplayScreen", (0.0, -0.036, 0.020), (0.246, 0.010, 0.215), "ScreenGlass"))
    head_parts.append(add_box("ScreenHeaderBar", (0.0, -0.042, 0.098), (0.196, 0.006, 0.018), "CyanEnergy"))
    for k in range(3):
        kx = (k - 1) * 0.072
        mat = "AmberGlow" if k == 2 else "BrushedTi"
        head_parts.append(add_box(f"PadKey_{k}", (kx, -0.044, -0.114), (0.044, 0.016, 0.026), mat))

    head_xform = Matrix.Translation((0.0, -0.02, 0.99)) @ Euler((radians(-52.0), 0.0, 0.0), "XYZ").to_matrix().to_4x4()
    for hp in head_parts:
        hp.matrix_world = head_xform @ hp.matrix_world

    podium = join_group("ScreenPanel", base_parts + head_parts, origin=(0.0, 0.0, 0.0))
    # Godot (x ~+0.96, z ~+0.45) -> Blender (+0.93, -0.45, 0.0); yaw -28 deg angles screen toward approaching player.
    podium.location = Vector((0.93, -0.45, 0.0))
    podium.rotation_euler = Euler((0.0, 0.0, radians(-28.0)), "XYZ")
    return podium


def render_views(out_dir: Path, target: Vector, radius: float):
    out_dir.mkdir(parents=True, exist_ok=True)
    cam_obj, _ = blender_audit.setup_eevee_studio(target, radius, res_x=760, res_y=560, samples=24, add_floor=True)
    scene = bpy.context.scene
    scene.view_settings.exposure = 0.26
    cam_obj.data.lens = 40.0
    cam_obj.data.clip_start = 0.02
    cam_obj.data.clip_end = 120.0
    views = [
        ("front", 0, 12, 3.65),
        ("three_quarter", 36, 18, 3.70),
        ("side", 86, 10, 3.60),
        ("back_three_quarter", 148, 20, 3.75),
    ]
    rendered = []
    for name, az_deg, el_deg, mult in views:
        dist = radius * mult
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


def main():
    clear_scene()
    pad = build_teleport_pad()
    ring = build_pad_ring()
    emitter = build_emitter_core()
    screen = build_screen_panel()

    children = [ring, emitter, screen]
    for ch in children:
        ch.parent = pad
        ch.matrix_parent_inverse = pad.matrix_world.inverted()

    all_objs = [pad] + children
    metrics = blender_audit.collect_scene_metrics(all_objs)
    sx, sy, sz = metrics["size_m"]
    metrics["asset_id"] = "teleport_terminal"
    metrics["godot_size_m"] = [sx, sz, sy]
    metrics["nodes"] = [o.name for o in all_objs]
    metrics["root_node"] = pad.name
    metrics["articulated_nodes"] = ["PadRing", "EmitterCore", "ScreenPanel"]
    metrics["budget_kb"] = BUDGET_KB
    metrics["tris_budget"] = [MIN_TRIS, MAX_TRIS]
    metrics["open_front_godot"] = "+Z (Blender -Y)"

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT_DIR / "teleport_terminal.blend"))

    glb_path = OUT_DIR / "teleport_terminal.glb"
    bpy.ops.object.select_all(action="DESELECT")
    for o in all_objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = pad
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
    metrics["budget_ok"] = (glb_kb <= BUDGET_KB) and (MIN_TRIS <= metrics["tris"] <= MAX_TRIS)

    print(
        f"[TELEPORT] {glb_kb} / {BUDGET_KB:.0f} KB | "
        f"{metrics['verts']} v / {metrics['tris']} t (target {MIN_TRIS}-{MAX_TRIS}) | "
        f"godot={metrics['godot_size_m']} m | min={metrics['min_m']} max={metrics['max_m']} | "
        f"nodes={metrics['nodes']}"
    )

    target = Vector(metrics["center_m"])
    radius = max(sx, sy, sz) * 0.58
    render_views(OUT_DIR / "renders", target, radius)
    blender_audit.write_audit_json(OUT_DIR / "audit.json", metrics)

    if not metrics["budget_ok"]:
        print(f"[TELEPORT] WARNING: Outside target budget! kb={glb_kb}, tris={metrics['tris']}", file=sys.stderr)


if __name__ == "__main__":
    main()
