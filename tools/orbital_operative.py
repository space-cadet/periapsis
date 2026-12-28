"""Build a game-ready stylized hard-surface Orbital Operative player character
in Blender 4.5.3 LTS.

Matches the concept design:
- Warm ivory & slate composite spacesuit over dark charcoal ribbed underlayer
- Brushed titanium joints/collar ring, restrained copper & amber LED accents
- Rigged multi-segment retractable helmet (open/retracted by default + closed pose)
- Heavy modular kinetic rail-rifle (main weapon)
- Matching secondary pistol in a right-thigh drop-leg holster
- Humanoid armature with mechanical helmet/weapon bones
- Clean exports: .blend, .glb, and multi-angle verification renders

Run headless:
    /Applications/Blender.app/Contents/MacOS/Blender --background \
        --python tools/orbital_operative.py
"""

from __future__ import annotations

import math
import os
from pathlib import Path
from typing import Iterable, Optional

import bpy
import bmesh
from mathutils import Euler, Matrix, Vector


OUT_DIR = Path(__file__).resolve().parents[1] / "art" / "orbital_operative"
BLEND_PATH = OUT_DIR / "orbital_operative.blend"
GLB_PATH = OUT_DIR / "orbital_operative.glb"
RENDER_DIR = OUT_DIR / "renders"


# ---------------------------------------------------------------------------
# Helpers: scene, collections, materials, bmesh geometry
# ---------------------------------------------------------------------------

def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_or_create_collection(name: str, parent: Optional[bpy.types.Collection] = None) -> bpy.types.Collection:
    if name in bpy.data.collections:
        return bpy.data.collections[name]
    col = bpy.data.collections.new(name)
    if parent is None:
        bpy.context.scene.collection.children.link(col)
    else:
        parent.children.link(col)
    return col


def link_obj(obj: bpy.types.Object, col: bpy.types.Collection) -> bpy.types.Object:
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    col.objects.link(obj)
    return obj


def make_pbr_mat(
    name: str,
    base_color: tuple[float, float, float, float],
    metallic: float = 0.0,
    roughness: float = 0.5,
    emission: Optional[tuple[float, float, float, float]] = None,
    emission_strength: float = 0.0,
    alpha: float = 1.0,
    transmission: float = 0.0,
    ior: float = 1.45,
    subsurface: float = 0.0,
    ribbed_bump: bool = False,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (500, 0)

    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (180, 0)
    bsdf.inputs["Base Color"].default_value = base_color
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["IOR"].default_value = ior
    bsdf.inputs["Alpha"].default_value = alpha

    if "Transmission Weight" in bsdf.inputs:
        bsdf.inputs["Transmission Weight"].default_value = transmission
    elif "Transmission" in bsdf.inputs:
        bsdf.inputs["Transmission"].default_value = transmission

    if subsurface > 0.0 and "Subsurface Weight" in bsdf.inputs:
        bsdf.inputs["Subsurface Weight"].default_value = subsurface
        if "Subsurface Scale" in bsdf.inputs:
            bsdf.inputs["Subsurface Scale"].default_value = 0.012

    if emission is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = emission
        bsdf.inputs["Emission Strength"].default_value = emission_strength

    if ribbed_bump:
        tex_coord = nt.nodes.new("ShaderNodeTexCoord")
        tex_coord.location = (-520, -220)
        wave = nt.nodes.new("ShaderNodeTexWave")
        wave.location = (-300, -220)
        wave.wave_type = "BANDS"
        wave.bands_direction = "Z"
        wave.inputs["Scale"].default_value = 46.0
        wave.inputs["Distortion"].default_value = 0.2
        bump = nt.nodes.new("ShaderNodeBump")
        bump.location = (-70, -220)
        bump.inputs["Strength"].default_value = 0.11
        bump.inputs["Distance"].default_value = 0.003
        nt.links.new(tex_coord.outputs["Object"], wave.inputs["Vector"])
        nt.links.new(wave.outputs["Fac"], bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])

    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    if alpha < 1.0 or transmission > 0.0:
        if hasattr(mat, "blend_method"):
            mat.blend_method = "BLEND"
    return mat


def build_materials() -> dict[str, bpy.types.Material]:
    return {
        "ivory": make_pbr_mat("Mat_Ceramic_Ivory", (0.72, 0.69, 0.63, 1.0), metallic=0.05, roughness=0.36),
        "ivory_warm": make_pbr_mat("Mat_Ceramic_Ivory_Warm", (0.66, 0.62, 0.56, 1.0), metallic=0.05, roughness=0.40),
        "slate": make_pbr_mat("Mat_Armor_Slate", (0.20, 0.22, 0.25, 1.0), metallic=0.22, roughness=0.42),
        "underlayer": make_pbr_mat("Mat_Underlayer_Charcoal", (0.026, 0.030, 0.036, 1.0), metallic=0.06, roughness=0.78, ribbed_bump=True),
        "underlayer_seam": make_pbr_mat("Mat_Underlayer_Seam", (0.018, 0.020, 0.025, 1.0), metallic=0.14, roughness=0.66),
        "titanium": make_pbr_mat("Mat_Metal_Titanium", (0.56, 0.58, 0.60, 1.0), metallic=0.94, roughness=0.27),
        "gunmetal": make_pbr_mat("Mat_Metal_Gunmetal", (0.14, 0.16, 0.18, 1.0), metallic=0.90, roughness=0.34),
        "copper": make_pbr_mat("Mat_Accent_Copper", (0.68, 0.34, 0.16, 1.0), metallic=0.95, roughness=0.28),
        "amber": make_pbr_mat(
            "Mat_Emissive_Amber",
            (1.0, 0.52, 0.12, 1.0),
            metallic=0.0,
            roughness=0.20,
            emission=(1.0, 0.50, 0.10, 1.0),
            emission_strength=5.5,
        ),
        "rubber": make_pbr_mat("Mat_Rubber_Dark", (0.04, 0.042, 0.046, 1.0), metallic=0.0, roughness=0.86),
        "visor": make_pbr_mat(
            "Mat_Visor_Glass",
            (0.42, 0.58, 0.68, 1.0),
            metallic=0.10,
            roughness=0.06,
            alpha=0.32,
            transmission=0.85,
            ior=1.49,
        ),
        "optic_glass": make_pbr_mat(
            "Mat_Optic_Glass",
            (0.18, 0.38, 0.52, 1.0),
            metallic=0.20,
            roughness=0.05,
            alpha=0.45,
            transmission=0.70,
            ior=1.52,
        ),
        "skin": make_pbr_mat("Mat_Skin", (0.60, 0.38, 0.28, 1.0), metallic=0.0, roughness=0.46, subsurface=0.16),
        "lips": make_pbr_mat("Mat_Lips", (0.44, 0.22, 0.19, 1.0), metallic=0.0, roughness=0.42, subsurface=0.12),
        "hair": make_pbr_mat("Mat_Hair", (0.055, 0.040, 0.030, 1.0), metallic=0.02, roughness=0.56),
        "eye_sclera": make_pbr_mat("Mat_Eye_Sclera", (0.86, 0.82, 0.78, 1.0), metallic=0.0, roughness=0.12),
        "eye_iris": make_pbr_mat("Mat_Eye_Iris", (0.07, 0.10, 0.13, 1.0), metallic=0.05, roughness=0.06),
        "deck": make_pbr_mat("Mat_Station_Deck", (0.055, 0.060, 0.070, 1.0), metallic=0.72, roughness=0.44),
        "bulkhead": make_pbr_mat("Mat_Station_Bulkhead", (0.12, 0.135, 0.16, 1.0), metallic=0.32, roughness=0.50),
        "earth_glow": make_pbr_mat(
            "Mat_Earth_Horizon",
            (0.06, 0.24, 0.62, 1.0),
            emission=(0.10, 0.42, 0.92, 1.0),
            emission_strength=1.4,
        ),
        "earth_atmo": make_pbr_mat(
            "Mat_Earth_Atmo",
            (0.28, 0.68, 1.0, 1.0),
            emission=(0.30, 0.72, 1.0, 1.0),
            emission_strength=2.2,
            alpha=0.55,
        ),
        "space_black": make_pbr_mat("Mat_Space_Black", (0.004, 0.006, 0.012, 1.0), metallic=0.0, roughness=0.95),
        "cool_light": make_pbr_mat(
            "Mat_Station_CoolLight",
            (0.84, 0.92, 1.0, 1.0),
            emission=(0.82, 0.90, 1.0, 1.0),
            emission_strength=3.8,
        ),
    }


def set_smooth(obj: bpy.types.Object, smooth: bool = True) -> None:
    mesh = obj.data
    if isinstance(mesh, bpy.types.Mesh):
        vals = [smooth] * len(mesh.polygons)
        mesh.polygons.foreach_set("use_smooth", vals)
        mesh.update()


def finish_mesh(
    name: str,
    bm: bmesh.types.BMesh,
    mat: bpy.types.Material,
    col: bpy.types.Collection,
    smooth: bool = True,
    bevel_width: float = 0.0,
    bevel_segments: int = 2,
    subsurf_levels: int = 0,
    location: tuple[float, float, float] = (0.0, 0.0, 0.0),
    rotation: tuple[float, float, float] = (0.0, 0.0, 0.0),
) -> bpy.types.Object:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    obj.location = location
    obj.rotation_euler = rotation
    obj.matrix_world = Matrix.Translation(Vector(location)) @ Euler(rotation).to_matrix().to_4x4()
    obj.data.materials.append(mat)
    link_obj(obj, col)
    set_smooth(obj, smooth)

    if bevel_width > 0.0:
        bev = obj.modifiers.new(name="Bevel", type="BEVEL")
        bev.width = bevel_width
        bev.segments = bevel_segments
        bev.limit_method = "ANGLE"
        bev.angle_limit = math.radians(32.0)

    if subsurf_levels > 0:
        sub = obj.modifiers.new(name="Subsurf", type="SUBSURF")
        sub.levels = subsurf_levels
        sub.render_levels = subsurf_levels

    return obj


def bm_add_box(bm: bmesh.types.BMesh, size: tuple[float, float, float], center: tuple[float, float, float] = (0, 0, 0)) -> None:
    mat = Matrix.Translation(Vector(center)) @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    bmesh.ops.create_cube(bm, size=1.0, matrix=mat)


def make_beveled_box(
    name: str,
    size: tuple[float, float, float],
    mat: bpy.types.Material,
    col: bpy.types.Collection,
    location: tuple[float, float, float] = (0, 0, 0),
    rotation: tuple[float, float, float] = (0, 0, 0),
    bevel: float = 0.008,
    segments: int = 2,
    smooth: bool = True,
) -> bpy.types.Object:
    bm = bmesh.new()
    bm_add_box(bm, size)
    return finish_mesh(name, bm, mat, col, smooth=smooth, bevel_width=bevel, bevel_segments=segments, location=location, rotation=rotation)


def make_cylinder(
    name: str,
    radius: float,
    depth: float,
    mat: bpy.types.Material,
    col: bpy.types.Collection,
    location: tuple[float, float, float] = (0, 0, 0),
    rotation: tuple[float, float, float] = (0, 0, 0),
    segments: int = 24,
    bevel: float = 0.002,
    smooth: bool = True,
    radius2: Optional[float] = None,
) -> bpy.types.Object:
    bm = bmesh.new()
    r2 = radius if radius2 is None else radius2
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=segments,
        radius1=radius,
        radius2=r2,
        depth=depth,
    )
    return finish_mesh(name, bm, mat, col, smooth=smooth, bevel_width=bevel, bevel_segments=2, location=location, rotation=rotation)


def make_loft_tube(
    name: str,
    rings: list[tuple[Vector, float, float]],
    mat: bpy.types.Material,
    col: bpy.types.Collection,
    segments: int = 24,
    cap_ends: bool = True,
    smooth: bool = True,
    axis: str = "Z",
    subsurf: int = 0,
    tilt_y: float = 0.0,
) -> bpy.types.Object:
    """Create a smooth elliptical loft along a sequence of (center, rx, ry)."""
    bm = bmesh.new()
    ring_verts = []
    for center, rx, ry in rings:
        verts = []
        for i in range(segments):
            ang = 2.0 * math.pi * i / segments
            ca, sa = math.cos(ang), math.sin(ang)
            if axis == "Z":
                p = Vector((center.x + rx * ca, center.y + ry * sa, center.z))
            elif axis == "X":
                p = Vector((center.x, center.y + rx * ca, center.z + ry * sa))
            else:
                p = Vector((center.x + rx * ca, center.y, center.z + ry * sa))
            if tilt_y != 0.0:
                p.z += (p.y - center.y) * tilt_y
            verts.append(bm.verts.new(p))
        ring_verts.append(verts)

    for r_i in range(len(ring_verts) - 1):
        a = ring_verts[r_i]
        b = ring_verts[r_i + 1]
        for i in range(segments):
            ni = (i + 1) % segments
            bm.faces.new((a[i], a[ni], b[ni], b[i]))

    if cap_ends and ring_verts:
        bm.faces.new(list(reversed(ring_verts[0])))
        bm.faces.new(ring_verts[-1])

    return finish_mesh(name, bm, mat, col, smooth=smooth, subsurf_levels=subsurf)


def make_curved_shell_arc(
    name: str,
    radius_x: float,
    radius_y: float,
    z_low: float,
    z_high: float,
    ang_start: float,
    ang_end: float,
    thickness: float,
    mat: bpy.types.Material,
    col: bpy.types.Collection,
    center: tuple[float, float, float] = (0, 0, 0),
    u_segs: int = 24,
    v_segs: int = 8,
    dome_factor: float = 0.0,
    solid_top: bool = False,
) -> bpy.types.Object:
    """Create a thick curved visor or armor shell arc centered at `center`."""
    bm = bmesh.new()
    grid_outer = []
    grid_inner = []
    cx, cy, cz = center

    for iv in range(v_segs + 1):
        t = iv / v_segs
        z = z_low + (z_high - z_low) * t
        # Optional dome narrowing near top
        scale = 1.0 - dome_factor * (t ** 1.8)
        if solid_top and iv == v_segs:
            scale = 0.04
        row_o = []
        row_i = []
        for iu in range(u_segs + 1):
            s = iu / u_segs
            ang = ang_start + (ang_end - ang_start) * s
            ca, sa = math.cos(ang), math.sin(ang)
            xo = cx + radius_x * scale * ca
            yo = cy + radius_y * scale * sa
            xi = cx + max(0.005, (radius_x * scale - thickness)) * ca
            yi = cy + max(0.005, (radius_y * scale - thickness)) * sa
            row_o.append(bm.verts.new((xo, yo, cz + z)))
            row_i.append(bm.verts.new((xi, yi, cz + z)))
        grid_outer.append(row_o)
        grid_inner.append(row_i)

    # Outer & inner faces
    for iv in range(v_segs):
        for iu in range(u_segs):
            bm.faces.new((grid_outer[iv][iu], grid_outer[iv][iu + 1], grid_outer[iv + 1][iu + 1], grid_outer[iv + 1][iu]))
            bm.faces.new((grid_inner[iv][iu + 1], grid_inner[iv][iu], grid_inner[iv + 1][iu], grid_inner[iv + 1][iu + 1]))

    # Side caps
    for iv in range(v_segs):
        bm.faces.new((grid_inner[iv][0], grid_outer[iv][0], grid_outer[iv + 1][0], grid_inner[iv + 1][0]))
        bm.faces.new((grid_outer[iv][-1], grid_inner[iv][-1], grid_inner[iv + 1][-1], grid_outer[iv + 1][-1]))

    # Bottom and top caps
    for iu in range(u_segs):
        bm.faces.new((grid_inner[0][iu], grid_inner[0][iu + 1], grid_outer[0][iu + 1], grid_outer[0][iu]))
        bm.faces.new((grid_outer[-1][iu], grid_outer[-1][iu + 1], grid_inner[-1][iu + 1], grid_inner[-1][iu]))

    return finish_mesh(name, bm, mat, col, smooth=True, bevel_width=0.0015, bevel_segments=1)


def make_tube_curve(
    name: str,
    points: list[tuple[float, float, float]],
    radius: float,
    mat: bpy.types.Material,
    col: bpy.types.Collection,
    bevel_res: int = 8,
) -> bpy.types.Object:
    curve = bpy.data.curves.new(name=name + "_Curve", type="CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = radius
    curve.bevel_resolution = bevel_res
    spline = curve.splines.new("NURBS")
    spline.points.add(len(points) - 1)
    for idx, p in enumerate(points):
        spline.points[idx].co = (p[0], p[1], p[2], 1.0)
    spline.use_endpoint_u = True
    spline.resolution_u = 16

    obj = bpy.data.objects.new(name, curve)
    obj.data.materials.append(mat)
    link_obj(obj, col)

    # Convert to mesh so GLB export keeps clean geometry
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.convert(target="MESH")
    set_smooth(obj, True)
    return obj


def make_bone_parented(obj: bpy.types.Object, armature: bpy.types.Object, bone_name: str) -> None:
    """Rigidly parent a hard-surface object to an armature bone while preserving world transform."""
    bpy.context.view_layer.update()
    world = obj.matrix_world.copy()
    bone = armature.data.bones[bone_name]
    bone_tail_world = armature.matrix_world @ Matrix.Translation(bone.tail_local) @ bone.matrix_local.to_3x3().to_4x4()
    obj.parent = armature
    obj.parent_type = "BONE"
    obj.parent_bone = bone_name
    obj.matrix_parent_inverse = bone_tail_world.inverted()
    obj.matrix_world = world
    bpy.context.view_layer.update()


# ---------------------------------------------------------------------------
# Build Armature (Rest Pose: clean symmetric relaxed A-pose, Z-up, -Y forward)
# ---------------------------------------------------------------------------

def build_armature(col: bpy.types.Collection) -> bpy.types.Object:
    arm_data = bpy.data.armatures.new("Operative_Armature")
    arm_obj = bpy.data.objects.new("Operative_Rig", arm_data)
    link_obj(arm_obj, col)

    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    def add_bone(name: str, head: tuple[float, float, float], tail: tuple[float, float, float], parent: Optional[str] = None, connect: bool = False):
        b = eb.new(name)
        b.head = Vector(head)
        b.tail = Vector(tail)
        if parent:
            b.parent = eb[parent]
            b.use_connect = connect
        return b

    # Core spine
    add_bone("Root", (0, 0, 0), (0, -0.25, 0))
    add_bone("Pelvis", (0, 0, 0.94), (0, 0, 1.07), "Root")
    add_bone("Spine_01", (0, 0, 1.07), (0, 0, 1.22), "Pelvis", True)
    add_bone("Chest", (0, 0, 1.22), (0, 0, 1.48), "Spine_01", True)
    add_bone("Neck", (0, 0.005, 1.48), (0, -0.005, 1.56), "Chest", True)
    add_bone("Head", (0, -0.005, 1.56), (0, -0.015, 1.80), "Neck", True)

    # Retractable helmet & backpack mechanical bones
    # Pivot centered near ear/temple axis so rotating X closes helmet cleanly over face!
    add_bone("Helmet_Pivot", (0, 0.005, 1.655), (0, 0.14, 1.655), "Chest")
    add_bone("Visor_Outer", (0, 0.005, 1.655), (0, 0.16, 1.75), "Helmet_Pivot")
    add_bone("Visor_Inner", (0, 0.005, 1.655), (0, 0.12, 1.79), "Helmet_Pivot")
    add_bone("Backpack", (0, 0.15, 1.32), (0, 0.30, 1.32), "Chest")

    # Arms (symmetric slight A-pose ~24 degrees out from vertical)
    for side, s in (("L", 1.0), ("R", -1.0)):
        add_bone(f"Clavicle.{side}", (s * 0.04, 0.0, 1.44), (s * 0.20, 0.01, 1.43), "Chest")
        add_bone(f"UpperArm.{side}", (s * 0.20, 0.01, 1.43), (s * 0.31, 0.02, 1.15), f"Clavicle.{side}", True)
        add_bone(f"Forearm.{side}", (s * 0.31, 0.02, 1.15), (s * 0.38, -0.02, 0.89), f"UpperArm.{side}", True)
        add_bone(f"Hand.{side}", (s * 0.38, -0.02, 0.89), (s * 0.405, -0.03, 0.77), f"Forearm.{side}", True)

    # Weapon attachment bones
    add_bone("Rifle_Attach", (-0.40, -0.03, 0.82), (-0.40, -0.35, 0.82), "Hand.R")

    # Legs (clean shoulder-width grounded stance)
    for side, s in (("L", 1.0), ("R", -1.0)):
        add_bone(f"Thigh.{side}", (s * 0.118, 0.0, 0.93), (s * 0.135, -0.005, 0.51), "Pelvis")
        add_bone(f"Shin.{side}", (s * 0.135, -0.005, 0.51), (s * 0.145, 0.02, 0.11), f"Thigh.{side}", True)
        add_bone(f"Foot.{side}", (s * 0.145, 0.02, 0.11), (s * 0.145, -0.15, 0.03), f"Shin.{side}", True)
        add_bone(f"Toe.{side}", (s * 0.145, -0.15, 0.03), (s * 0.145, -0.23, 0.025), f"Foot.{side}", True)

    # Right thigh sidearm holster bone
    add_bone("Holster_R", (-0.215, -0.005, 0.75), (-0.245, -0.005, 0.62), "Thigh.R")

    bpy.ops.object.mode_set(mode="OBJECT")
    arm_obj.show_in_front = False
    return arm_obj


# ---------------------------------------------------------------------------
# Head & Stylized Human Features
# ---------------------------------------------------------------------------

def build_head(arm: bpy.types.Object, mats: dict, col: bpy.types.Collection) -> None:
    # Neck seal underlayer
    neck = make_loft_tube(
        "Neck_Seal",
        [
            (Vector((0, 0.005, 1.47)), 0.072, 0.074),
            (Vector((0, 0.002, 1.52)), 0.062, 0.064),
            (Vector((0, 0.0, 1.57)), 0.056, 0.058),
        ],
        mats["underlayer"],
        col,
        segments=24,
    )
    make_bone_parented(neck, arm, "Neck")

    # Head skin base — carefully shaped anatomical ovoid (chin taper + cheekbones + cranium)
    rings = [
        (Vector((0, -0.042, 1.565)), 0.036, 0.042),  # chin
        (Vector((0, -0.025, 1.592)), 0.060, 0.076),  # jaw
        (Vector((0, -0.015, 1.625)), 0.072, 0.090),  # mouth / cheeks
        (Vector((0, -0.012, 1.662)), 0.078, 0.096),  # cheekbones / eye line
        (Vector((0, -0.010, 1.700)), 0.079, 0.098),  # brow / temples
        (Vector((0, -0.006, 1.745)), 0.077, 0.096),  # forehead
        (Vector((0, 0.000, 1.780)), 0.062, 0.078),   # upper cranium
        (Vector((0, 0.004, 1.800)), 0.030, 0.038),   # crown
    ]
    head = make_loft_tube("Head_Base", rings, mats["skin"], col, segments=28, subsurf=1)
    make_bone_parented(head, arm, "Head")

    # Nose bridge & tip
    bm_nose = bmesh.new()
    bmesh.ops.create_cone(bm_nose, cap_ends=True, segments=12, radius1=0.014, radius2=0.007, depth=0.048)
    nose = finish_mesh(
        "Head_Nose",
        bm_nose,
        mats["skin"],
        col,
        location=(0, -0.106, 1.652),
        rotation=(math.radians(-22), 0, 0),
        subsurf_levels=1,
    )
    make_bone_parented(nose, arm, "Head")

    # Subtle lips
    lips = make_beveled_box(
        "Head_Lips",
        (0.038, 0.014, 0.010),
        mats["lips"],
        col,
        location=(0, -0.096, 1.615),
        bevel=0.004,
        segments=2,
    )
    make_bone_parented(lips, arm, "Head")

    # Subtle brow contour (recessed naturally into forehead, never a shelf!)
    brow = make_beveled_box(
        "Head_Brow",
        (0.098, 0.016, 0.016),
        mats["skin"],
        col,
        location=(0, -0.092, 1.688),
        bevel=0.007,
        segments=2,
    )
    make_bone_parented(brow, arm, "Head")

    # Eyes (sclera + iris) + dark sculpted eyebrows
    for side, s in (("L", 1.0), ("R", -1.0)):
        bm_eye = bmesh.new()
        bmesh.ops.create_uvsphere(bm_eye, u_segments=18, v_segments=12, radius=0.012)
        eye = finish_mesh(f"Eye_Sclera.{side}", bm_eye, mats["eye_sclera"], col, location=(s * 0.030, -0.089, 1.673))
        make_bone_parented(eye, arm, "Head")

        bm_ir = bmesh.new()
        bmesh.ops.create_uvsphere(bm_ir, u_segments=16, v_segments=10, radius=0.0068)
        iris = finish_mesh(f"Eye_Iris.{side}", bm_ir, mats["eye_iris"], col, location=(s * 0.030, -0.0975, 1.673))
        make_bone_parented(iris, arm, "Head")

        eb = make_beveled_box(
            f"Eyebrow.{side}",
            (0.036, 0.010, 0.007),
            mats["hair"],
            col,
            location=(s * 0.031, -0.100, 1.693),
            rotation=(0, s * math.radians(-7), s * math.radians(-6)),
            bevel=0.003,
        )
        make_bone_parented(eb, arm, "Head")

        ear = make_beveled_box(
            f"Ear.{side}",
            (0.016, 0.030, 0.052),
            mats["skin"],
            col,
            location=(s * 0.080, 0.002, 1.662),
            rotation=(0, s * math.radians(8), 0),
            bevel=0.007,
            segments=2,
        )
        make_bone_parented(ear, arm, "Head")

    # Styled short dark hair cap + swept front volume
    hair_rings = [
        (Vector((0, 0.012, 1.692)), 0.083, 0.096),
        (Vector((0, 0.004, 1.725)), 0.086, 0.104),
        (Vector((0, -0.002, 1.762)), 0.085, 0.105),
        (Vector((0, 0.002, 1.792)), 0.072, 0.090),
        (Vector((0, 0.006, 1.812)), 0.040, 0.050),
    ]
    hair_cap = make_loft_tube("Hair_Cap", hair_rings, mats["hair"], col, segments=26, subsurf=1)
    make_bone_parented(hair_cap, arm, "Head")

    # Swept front crest blended cleanly across forehead hairline
    hair_front = make_beveled_box(
        "Hair_FrontSweep",
        (0.148, 0.096, 0.044),
        mats["hair"],
        col,
        location=(0.006, -0.048, 1.766),
        rotation=(math.radians(-14), math.radians(-5), math.radians(6)),
        bevel=0.020,
        segments=3,
    )
    make_bone_parented(hair_front, arm, "Head")

    # Subtle side taper locks
    for side, s in (("L", 1.0), ("R", -1.0)):
        lock = make_beveled_box(
            f"Hair_Side.{side}",
            (0.020, 0.072, 0.056),
            mats["hair"],
            col,
            location=(s * 0.076, 0.004, 1.714),
            rotation=(0, s * math.radians(-6), 0),
            bevel=0.009,
            segments=2,
        )
        make_bone_parented(lock, arm, "Head")


# ---------------------------------------------------------------------------
# Torso, Underlayer, Hard-Shell Armor, Belt, Backpack
# ---------------------------------------------------------------------------

def build_torso_and_armor(arm: bpy.types.Object, mats: dict, col_under: bpy.types.Collection, col_armor: bpy.types.Collection) -> None:
    # Pelvis underlayer (overlaps Spine smoothly with zero gap)
    pelvis = make_loft_tube(
        "Pelvis_Under",
        [
            (Vector((0, 0.0, 0.85)), 0.152, 0.106),
            (Vector((0, 0.0, 0.96)), 0.172, 0.118),
            (Vector((0, 0.0, 1.09)), 0.154, 0.112),
        ],
        mats["underlayer"],
        col_under,
        segments=28,
        subsurf=1,
    )
    make_bone_parented(pelvis, arm, "Pelvis")

    # Abdomen / waist underlayer
    spine = make_loft_tube(
        "Spine_Under",
        [
            (Vector((0, 0.0, 1.01)), 0.154, 0.112),
            (Vector((0, 0.0, 1.14)), 0.150, 0.110),
            (Vector((0, 0.0, 1.28)), 0.168, 0.120),
        ],
        mats["underlayer"],
        col_under,
        segments=28,
        subsurf=1,
    )
    make_bone_parented(spine, arm, "Spine_01")

    # Chest core underlayer
    chest_u = make_loft_tube(
        "Chest_Under",
        [
            (Vector((0, 0.0, 1.19)), 0.164, 0.118),
            (Vector((0, 0.0, 1.34)), 0.194, 0.132),
            (Vector((0, 0.005, 1.44)), 0.188, 0.125),
            (Vector((0, 0.008, 1.50)), 0.122, 0.098),
        ],
        mats["underlayer"],
        col_under,
        segments=28,
        subsurf=1,
    )
    make_bone_parented(chest_u, arm, "Chest")

    # Sculpted Front Ivory Chest Cuirass
    chest_plate = make_beveled_box(
        "Armor_Chest_Front",
        (0.320, 0.095, 0.215),
        mats["ivory"],
        col_armor,
        location=(0, -0.098, 1.355),
        rotation=(math.radians(8), 0, 0),
        bevel=0.024,
        segments=3,
    )
    make_bone_parented(chest_plate, arm, "Chest")

    # Chest center sternum recessed plate (slate)
    sternum = make_beveled_box(
        "Armor_Chest_Sternum",
        (0.118, 0.036, 0.110),
        mats["slate"],
        col_armor,
        location=(0, -0.138, 1.345),
        rotation=(math.radians(8), 0, 0),
        bevel=0.008,
        segments=2,
    )
    make_bone_parented(sternum, arm, "Chest")

    # Tiny amber telemetry strip on chest plate
    led = make_beveled_box(
        "Armor_Chest_LED",
        (0.052, 0.010, 0.008),
        mats["amber"],
        col_armor,
        location=(0.0, -0.155, 1.375),
        bevel=0.002,
    )
    make_bone_parented(led, arm, "Chest")

    # Side pectoral beveled accent blocks + shoulder yoke latches
    for side, s in (("L", 1.0), ("R", -1.0)):
        strap = make_beveled_box(
            f"Armor_ShoulderStrap.{side}",
            (0.068, 0.150, 0.048),
            mats["ivory_warm"],
            col_armor,
            location=(s * 0.125, -0.015, 1.468),
            rotation=(math.radians(-6), s * math.radians(-14), 0),
            bevel=0.010,
            segments=2,
        )
        make_bone_parented(strap, arm, "Chest")

        clasp = make_beveled_box(
            f"Armor_ChestLatch.{side}",
            (0.042, 0.028, 0.046),
            mats["titanium"],
            col_armor,
            location=(s * 0.108, -0.126, 1.430),
            rotation=(math.radians(-18), 0, 0),
            bevel=0.005,
        )
        make_bone_parented(clasp, arm, "Chest")

        copper_pin = make_cylinder(
            f"Armor_CopperPin.{side}",
            0.007,
            0.016,
            mats["copper"],
            col_armor,
            location=(s * 0.108, -0.138, 1.430),
            rotation=(math.radians(90), 0, 0),
        )
        make_bone_parented(copper_pin, arm, "Chest")

    # Segmented abdomen plates (slate & ivory)
    ab_top = make_beveled_box(
        "Armor_Ab_Upper",
        (0.240, 0.060, 0.072),
        mats["slate"],
        col_armor,
        location=(0, -0.098, 1.215),
        bevel=0.014,
    )
    make_bone_parented(ab_top, arm, "Spine_01")

    ab_low = make_beveled_box(
        "Armor_Ab_Lower",
        (0.215, 0.056, 0.062),
        mats["ivory_warm"],
        col_armor,
        location=(0, -0.094, 1.135),
        bevel=0.014,
    )
    make_bone_parented(ab_low, arm, "Spine_01")

    # Back armor shell beneath backpack
    back_plate = make_beveled_box(
        "Armor_Back_Plate",
        (0.295, 0.075, 0.245),
        mats["slate"],
        col_armor,
        location=(0, 0.098, 1.355),
        bevel=0.020,
    )
    make_bone_parented(back_plate, arm, "Chest")

    # Tactical Utility Belt & Pouches
    belt = make_loft_tube(
        "Belt_Main",
        [
            (Vector((0, 0, 1.005)), 0.172, 0.128),
            (Vector((0, 0, 1.055)), 0.170, 0.126),
        ],
        mats["underlayer_seam"],
        col_armor,
        segments=28,
    )
    make_bone_parented(belt, arm, "Pelvis")

    buckle = make_beveled_box(
        "Belt_Buckle",
        (0.088, 0.028, 0.052),
        mats["titanium"],
        col_armor,
        location=(0, -0.130, 1.030),
        bevel=0.006,
    )
    make_bone_parented(buckle, arm, "Pelvis")

    for side, s in (("L", 1.0), ("R", -1.0)):
        pouch = make_beveled_box(
            f"Belt_Pouch.{side}",
            (0.058, 0.082, 0.078),
            mats["slate"],
            col_armor,
            location=(s * 0.175, -0.030, 1.028),
            bevel=0.010,
        )
        make_bone_parented(pouch, arm, "Pelvis")

        # Hip drop-strap from belt toward thigh
        hstrap = make_beveled_box(
            f"Belt_DropStrap.{side}",
            (0.026, 0.018, 0.145),
            mats["underlayer_seam"],
            col_armor,
            location=(s * 0.155, -0.048, 0.945),
            rotation=(math.radians(8), s * math.radians(-10), 0),
            bevel=0.004,
        )
        make_bone_parented(hstrap, arm, "Pelvis")

    # Compact Life-Support Backpack
    pack_main = make_beveled_box(
        "Backpack_Main",
        (0.245, 0.135, 0.305),
        mats["ivory"],
        col_armor,
        location=(0, 0.186, 1.335),
        bevel=0.024,
        segments=3,
    )
    make_bone_parented(pack_main, arm, "Backpack")

    pack_core = make_beveled_box(
        "Backpack_Core",
        (0.152, 0.045, 0.210),
        mats["slate"],
        col_armor,
        location=(0, 0.248, 1.335),
        bevel=0.010,
    )
    make_bone_parented(pack_core, arm, "Backpack")

    pack_led = make_beveled_box(
        "Backpack_LED",
        (0.072, 0.010, 0.010),
        mats["amber"],
        col_armor,
        location=(0, 0.270, 1.415),
        bevel=0.002,
    )
    make_bone_parented(pack_led, arm, "Backpack")

    for side, s in (("L", 1.0), ("R", -1.0)):
        # Small RCS thruster pods
        thruster = make_cylinder(
            f"Backpack_Thruster.{side}",
            0.028,
            0.068,
            mats["gunmetal"],
            col_armor,
            location=(s * 0.088, 0.232, 1.475),
            rotation=(math.radians(-18), s * math.radians(10), 0),
            radius2=0.020,
        )
        make_bone_parented(thruster, arm, "Backpack")

        # Lower conduit hose curving to waist/chest
        hose = make_tube_curve(
            f"Backpack_Hose.{side}",
            [
                (s * 0.095, 0.175, 1.215),
                (s * 0.165, 0.145, 1.180),
                (s * 0.175, 0.065, 1.180),
                (s * 0.148, 0.020, 1.210),
            ],
            0.011,
            mats["copper"] if side == "R" else mats["gunmetal"],
            col_armor,
        )
        make_bone_parented(hose, arm, "Backpack")


# ---------------------------------------------------------------------------
# Retractable Helmet (Functional Rigged Pivot: open/retracted default, closes!)
# ---------------------------------------------------------------------------

def build_retractable_helmet(arm: bpy.types.Object, mats: dict, col: bpy.types.Collection) -> None:
    # Armored rotary neck ring sitting atop the chest yoke
    ring_outer = make_cylinder(
        "Helmet_NeckRing_Outer",
        0.132,
        0.044,
        mats["titanium"],
        col,
        location=(0, 0.002, 1.505),
        segments=36,
        bevel=0.004,
    )
    make_bone_parented(ring_outer, arm, "Chest")

    ring_inner = make_cylinder(
        "Helmet_NeckRing_Seal",
        0.114,
        0.052,
        mats["rubber"],
        col,
        location=(0, 0.002, 1.508),
        segments=36,
        bevel=0.004,
    )
    make_bone_parented(ring_inner, arm, "Chest")

    ring_accent = make_cylinder(
        "Helmet_NeckRing_Slate",
        0.138,
        0.022,
        mats["slate"],
        col,
        location=(0, 0.002, 1.490),
        segments=36,
        bevel=0.003,
    )
    make_bone_parented(ring_accent, arm, "Chest")

    # Tiny front collar indicator LEDs
    for side, s in (("L", 1.0), ("R", -1.0)):
        c_led = make_beveled_box(
            f"Helmet_CollarLED.{side}",
            (0.018, 0.008, 0.006),
            mats["amber"],
            col,
            location=(s * 0.068, -0.132, 1.496),
            rotation=(0, 0, s * math.radians(28)),
            bevel=0.001,
        )
        make_bone_parented(c_led, arm, "Chest")

    # Pivot side hinges sitting at ear level on the collar arms
    for side, s in (("L", 1.0), ("R", -1.0)):
        hinge = make_cylinder(
            f"Helmet_PivotHub.{side}",
            0.026,
            0.024,
            mats["titanium"],
            col,
            location=(s * 0.128, 0.008, 1.655),
            rotation=(0, math.radians(90), 0),
        )
        make_bone_parented(hinge, arm, "Chest")

        # Vertical strut linking neck ring up to pivot hub
        strut = make_beveled_box(
            f"Helmet_SideRail.{side}",
            (0.020, 0.036, 0.165),
            mats["slate"],
            col,
            location=(s * 0.124, 0.018, 1.578),
            rotation=(math.radians(-6), s * math.radians(4), 0),
            bevel=0.005,
        )
        make_bone_parented(strut, arm, "Chest")

    # Retractable OUTER ivory clamshell hood (built in CLOSED orientation around head,
    # then rotated back cleanly in Pose Mode via Helmet_Pivot!)
    # Wait: building it directly in RETRACTED position in Rest Pose looks amazing on open
    # AND rotating Helmet_Pivot forward closes it over the face! Let's build it cleanly
    # centered at (0, 0.005, 1.655) facing +Y (retracted behind head in rest? Better:
    # build in RETRACTED rest position behind head so Rest Pose also looks heroic, and
    # forward X rotation closes it smoothly!).
    pivot = (0.0, 0.005, 1.655)

    # Outer ivory shell arc positioned behind/around head (widely open in front!)
    hood = make_curved_shell_arc(
        "Helmet_OuterHood",
        radius_x=0.128,
        radius_y=0.142,
        z_low=-0.105,
        z_high=0.140,
        ang_start=math.radians(24),
        ang_end=math.radians(156),
        thickness=0.015,
        mat=mats["ivory"],
        col=col,
        center=pivot,
        u_segs=28,
        v_segs=10,
        dome_factor=0.35,
    )
    make_bone_parented(hood, arm, "Helmet_Pivot")

    # Secondary dark slate edge trim arch
    hood_trim = make_curved_shell_arc(
        "Helmet_HoodTrim",
        radius_x=0.133,
        radius_y=0.147,
        z_low=-0.015,
        z_high=0.146,
        ang_start=math.radians(22),
        ang_end=math.radians(158),
        thickness=0.008,
        mat=mats["slate"],
        col=col,
        center=pivot,
        u_segs=28,
        v_segs=4,
        dome_factor=0.35,
    )
    make_bone_parented(hood_trim, arm, "Helmet_Pivot")

    # Transparent curved polycarbonate visor shell nested just ahead of the ivory hood
    visor_outer = make_curved_shell_arc(
        "Helmet_Visor_Outer",
        radius_x=0.120,
        radius_y=0.132,
        z_low=-0.095,
        z_high=0.132,
        ang_start=math.radians(8),
        ang_end=math.radians(172),
        thickness=0.005,
        mat=mats["visor"],
        col=col,
        center=pivot,
        u_segs=30,
        v_segs=10,
        dome_factor=0.30,
    )
    make_bone_parented(visor_outer, arm, "Visor_Outer")

    # Thin titanium visor lip frame
    visor_rim = make_curved_shell_arc(
        "Helmet_Visor_Rim",
        radius_x=0.122,
        radius_y=0.134,
        z_low=-0.098,
        z_high=-0.082,
        ang_start=math.radians(6),
        ang_end=math.radians(174),
        thickness=0.007,
        mat=mats["titanium"],
        col=col,
        center=pivot,
        u_segs=30,
        v_segs=2,
        dome_factor=0.0,
    )
    make_bone_parented(visor_rim, arm, "Visor_Outer")

    # Inner visor leaf (sits slightly offset inside for multi-segment look)
    visor_inner = make_curved_shell_arc(
        "Helmet_Visor_Inner",
        radius_x=0.114,
        radius_y=0.126,
        z_low=-0.075,
        z_high=0.128,
        ang_start=math.radians(14),
        ang_end=math.radians(166),
        thickness=0.004,
        mat=mats["visor"],
        col=col,
        center=pivot,
        u_segs=26,
        v_segs=8,
        dome_factor=0.28,
    )
    make_bone_parented(visor_inner, arm, "Visor_Inner")


# ---------------------------------------------------------------------------
# Arms, Hands & Legs
# ---------------------------------------------------------------------------

def build_limbs(arm: bpy.types.Object, mats: dict, col_under: bpy.types.Collection, col_armor: bpy.types.Collection) -> None:
    for side, s in (("L", 1.0), ("R", -1.0)):
        # --- ARMS ---
        sh = Vector((s * 0.20, 0.01, 1.43))
        el = Vector((s * 0.31, 0.02, 1.15))
        wr = Vector((s * 0.38, -0.02, 0.89))

        # Upper arm underlayer
        u_pts = []
        for t, r in ((0.0, 0.068), (0.3, 0.062), (0.7, 0.056), (1.0, 0.050)):
            u_pts.append((sh.lerp(el, t), r, r * 1.05))
        ua = make_loft_tube(f"UpperArm_Under.{side}", u_pts, mats["underlayer"], col_under, segments=22)
        make_bone_parented(ua, arm, f"UpperArm.{side}")

        # Curved Pauldron shell
        pauldron = make_beveled_box(
            f"Armor_Pauldron.{side}",
            (0.118, 0.146, 0.128),
            mats["ivory"],
            col_armor,
            location=(s * 0.238, 0.010, 1.418),
            rotation=(0, s * math.radians(-22), 0),
            bevel=0.026,
            segments=3,
        )
        make_bone_parented(pauldron, arm, f"UpperArm.{side}")

        p_trim = make_beveled_box(
            f"Armor_PauldronTrim.{side}",
            (0.124, 0.120, 0.024),
            mats["slate"],
            col_armor,
            location=(s * 0.258, 0.010, 1.368),
            rotation=(0, s * math.radians(-22), 0),
            bevel=0.005,
        )
        make_bone_parented(p_trim, arm, f"UpperArm.{side}")

        p_led = make_beveled_box(
            f"Armor_PauldronLED.{side}",
            (0.010, 0.032, 0.008),
            mats["amber"],
            col_armor,
            location=(s * 0.305, -0.020, 1.402),
            rotation=(0, s * math.radians(-22), 0),
            bevel=0.002,
        )
        make_bone_parented(p_led, arm, f"UpperArm.{side}")

        # Elbow flex pad
        elb = make_beveled_box(
            f"Armor_Elbow.{side}",
            (0.068, 0.072, 0.068),
            mats["slate"],
            col_armor,
            location=(el.x + s * 0.015, el.y + 0.030, el.z),
            rotation=(0, s * math.radians(-20), 0),
            bevel=0.018,
            segments=2,
        )
        make_bone_parented(elb, arm, f"Forearm.{side}")

        # Forearm underlayer
        f_pts = []
        for t, r in ((0.0, 0.052), (0.5, 0.048), (1.0, 0.040)):
            f_pts.append((el.lerp(wr, t), r, r * 1.02))
        fa = make_loft_tube(f"Forearm_Under.{side}", f_pts, mats["underlayer"], col_under, segments=22)
        make_bone_parented(fa, arm, f"Forearm.{side}")

        # Forearm ivory vambrace
        f_mid = el.lerp(wr, 0.52)
        vambrace = make_beveled_box(
            f"Armor_Forearm.{side}",
            (0.088, 0.092, 0.175),
            mats["ivory"],
            col_armor,
            location=(f_mid.x + s * 0.010, f_mid.y - 0.005, f_mid.z),
            rotation=(math.radians(8), s * math.radians(-15), 0),
            bevel=0.018,
            segments=3,
        )
        make_bone_parented(vambrace, arm, f"Forearm.{side}")

        # Titanium wrist rotary ring
        wring = make_cylinder(
            f"Wrist_Ring.{side}",
            0.046,
            0.022,
            mats["titanium"],
            col_armor,
            location=(wr.x, wr.y, wr.z + 0.012),
            rotation=(math.radians(8), s * math.radians(-15), 0),
        )
        make_bone_parented(wring, arm, f"Forearm.{side}")

        # Armored glove hand
        palm = make_beveled_box(
            f"Glove_Palm.{side}",
            (0.050, 0.082, 0.092),
            mats["underlayer"],
            col_under,
            location=(wr.x + s * 0.012, wr.y - 0.004, wr.z - 0.045),
            rotation=(math.radians(6), s * math.radians(-12), 0),
            bevel=0.014,
            segments=2,
        )
        make_bone_parented(palm, arm, f"Hand.{side}")

        knuckle = make_beveled_box(
            f"Glove_Knuckle.{side}",
            (0.022, 0.072, 0.056),
            mats["ivory_warm"],
            col_armor,
            location=(wr.x + s * 0.036, wr.y - 0.004, wr.z - 0.038),
            rotation=(math.radians(6), s * math.radians(-12), 0),
            bevel=0.008,
        )
        make_bone_parented(knuckle, arm, f"Hand.{side}")

        # Simplified curled glove fingers for strong silhouette
        fingers = make_beveled_box(
            f"Glove_Fingers.{side}",
            (0.042, 0.068, 0.060),
            mats["slate"],
            col_under,
            location=(wr.x + s * 0.006, wr.y - 0.014, wr.z - 0.105),
            rotation=(math.radians(10), s * math.radians(-18), 0),
            bevel=0.014,
        )
        make_bone_parented(fingers, arm, f"Hand.{side}")

        thumb = make_beveled_box(
            f"Glove_Thumb.{side}",
            (0.028, 0.032, 0.052),
            mats["underlayer_seam"],
            col_under,
            location=(wr.x - s * 0.012, wr.y - 0.045, wr.z - 0.068),
            rotation=(math.radians(24), s * math.radians(10), 0),
            bevel=0.009,
        )
        make_bone_parented(thumb, arm, f"Hand.{side}")

        # --- LEGS ---
        hp = Vector((s * 0.118, 0.0, 0.93))
        kn = Vector((s * 0.135, -0.005, 0.51))
        an = Vector((s * 0.145, 0.02, 0.11))

        # Thigh underlayer
        th_pts = [
            (hp, 0.088, 0.092),
            (hp.lerp(kn, 0.45), 0.082, 0.086),
            (kn, 0.066, 0.070),
        ]
        thigh_u = make_loft_tube(f"Thigh_Under.{side}", th_pts, mats["underlayer"], col_under, segments=24)
        make_bone_parented(thigh_u, arm, f"Thigh.{side}")

        # Front/outer angled ivory thigh plate (clear of thigh straps/holster)
        t_mid = hp.lerp(kn, 0.48)
        t_plate = make_beveled_box(
            f"Armor_Thigh.{side}",
            (0.116, 0.098, 0.250),
            mats["ivory"],
            col_armor,
            location=(t_mid.x + s * 0.014, t_mid.y - 0.056, t_mid.z),
            rotation=(math.radians(-4), s * math.radians(4), s * math.radians(-10)),
            bevel=0.020,
            segments=3,
        )
        make_bone_parented(t_plate, arm, f"Thigh.{side}")

        # Knee guard
        knee_cap = make_beveled_box(
            f"Armor_Knee.{side}",
            (0.102, 0.068, 0.115),
            mats["ivory_warm"],
            col_armor,
            location=(kn.x, kn.y - 0.065, kn.z + 0.006),
            bevel=0.018,
            segments=2,
        )
        make_bone_parented(knee_cap, arm, f"Shin.{side}")

        knee_trim = make_beveled_box(
            f"Armor_KneeTrim.{side}",
            (0.112, 0.048, 0.032),
            mats["slate"],
            col_armor,
            location=(kn.x, kn.y - 0.060, kn.z + 0.006),
            bevel=0.006,
        )
        make_bone_parented(knee_trim, arm, f"Shin.{side}")

        # Shin underlayer
        sh_pts = [
            (kn, 0.068, 0.072),
            (kn.lerp(an, 0.42), 0.070, 0.078),
            (an, 0.056, 0.062),
        ]
        shin_u = make_loft_tube(f"Shin_Under.{side}", sh_pts, mats["underlayer"], col_under, segments=24)
        make_bone_parented(shin_u, arm, f"Shin.{side}")

        # Tapered front shin greave
        s_mid = kn.lerp(an, 0.46)
        greave = make_beveled_box(
            f"Armor_Shin.{side}",
            (0.116, 0.108, 0.295),
            mats["ivory"],
            col_armor,
            location=(s_mid.x, s_mid.y - 0.038, s_mid.z),
            rotation=(math.radians(-4), 0, 0),
            bevel=0.020,
            segments=3,
        )
        make_bone_parented(greave, arm, f"Shin.{side}")

        greave_trim = make_beveled_box(
            f"Armor_ShinTrim.{side}",
            (0.122, 0.035, 0.026),
            mats["slate"],
            col_armor,
            location=(s_mid.x, s_mid.y - 0.088, s_mid.z + 0.098),
            bevel=0.005,
        )
        make_bone_parented(greave_trim, arm, f"Shin.{side}")

        # Ankle titanium rotary collar
        ac = make_cylinder(
            f"Ankle_Ring.{side}",
            0.034,
            0.132,
            mats["titanium"],
            col_armor,
            location=(an.x, an.y + 0.006, an.z + 0.015),
            rotation=(0, math.radians(90), 0),
        )
        make_bone_parented(ac, arm, f"Foot.{side}")

        # Heavy magnetic boot (flush at Z = 0.00)
        boot_sole = make_beveled_box(
            f"Boot_Sole.{side}",
            (0.122, 0.278, 0.044),
            mats["rubber"],
            col_armor,
            location=(an.x, -0.072, 0.022),
            bevel=0.009,
            segments=2,
        )
        make_bone_parented(boot_sole, arm, f"Foot.{side}")

        boot_upper = make_beveled_box(
            f"Boot_Upper.{side}",
            (0.114, 0.242, 0.086),
            mats["slate"],
            col_armor,
            location=(an.x, -0.058, 0.078),
            bevel=0.018,
            segments=2,
        )
        make_bone_parented(boot_upper, arm, f"Foot.{side}")

        boot_toe = make_beveled_box(
            f"Boot_ToeCap.{side}",
            (0.108, 0.110, 0.068),
            mats["ivory_warm"],
            col_armor,
            location=(an.x, -0.145, 0.068),
            rotation=(math.radians(14), 0, 0),
            bevel=0.016,
            segments=2,
        )
        make_bone_parented(boot_toe, arm, f"Toe.{side}")

        boot_strap = make_beveled_box(
            f"Boot_Clamp.{side}",
            (0.122, 0.036, 0.060),
            mats["titanium"],
            col_armor,
            location=(an.x, -0.082, 0.088),
            bevel=0.006,
        )
        make_bone_parented(boot_strap, arm, f"Foot.{side}")


# ---------------------------------------------------------------------------
# Primary Big Weapon: Heavy Modular Kinetic Rail-Rifle
# ---------------------------------------------------------------------------

def build_rail_rifle(arm: bpy.types.Object, mats: dict, col: bpy.types.Collection) -> None:
    # Build in local space oriented along -Y (barrel pointing forward -Y), origin at pistol grip!
    # Then place relative to Rifle_Attach bone so pose mode cleanly aims it across chest.
    origin = Vector((-0.40, -0.03, 0.82))
    objs: list[bpy.types.Object] = []

    def add(o: bpy.types.Object) -> None:
        objs.append(o)

    # Lower receiver & machined frame
    add(make_beveled_box("Rifle_Receiver", (0.064, 0.340, 0.095), mats["gunmetal"], col, location=(0, -0.10, 0.06), bevel=0.008))
    # Upper ivory composite shroud
    add(make_beveled_box("Rifle_Shroud_Upper", (0.072, 0.420, 0.056), mats["ivory"], col, location=(0, -0.16, 0.108), bevel=0.010))
    # Top picatinny-style rail
    add(make_beveled_box("Rifle_TopRail", (0.036, 0.460, 0.016), mats["titanium"], col, location=(0, -0.17, 0.140), bevel=0.003))
    # Heavy barrel jacket & twin magnetic rail guides
    add(make_beveled_box("Rifle_Forend", (0.070, 0.295, 0.092), mats["slate"], col, location=(0, -0.37, 0.075), bevel=0.009))
    for s in (-1.0, 1.0):
        add(make_beveled_box(f"Rifle_RailBar_{'L' if s>0 else 'R'}", (0.016, 0.285, 0.022), mats["ivory_warm"], col, location=(s * 0.034, -0.39, 0.096), bevel=0.003))
    # Exposed coil rings along barrel
    for i in range(6):
        y = -0.275 - i * 0.036
        add(make_cylinder(f"Rifle_Coil_{i}", 0.026, 0.016, mats["copper"] if i == 0 else mats["titanium"], col, location=(0, y, 0.074), rotation=(math.radians(90), 0, 0)))
    # Barrel bore + muzzle brake
    add(make_cylinder("Rifle_Barrel", 0.016, 0.340, mats["gunmetal"], col, location=(0, -0.44, 0.074), rotation=(math.radians(90), 0, 0)))
    add(make_beveled_box("Rifle_MuzzleBrake", (0.036, 0.068, 0.044), mats["gunmetal"], col, location=(0, -0.60, 0.074), bevel=0.005))

    # Detachable heavy magazine / power cell
    add(make_beveled_box("Rifle_Mag", (0.048, 0.105, 0.165), mats["slate"], col, location=(0, -0.17, -0.055), rotation=(math.radians(-8), 0, 0), bevel=0.006))
    add(make_beveled_box("Rifle_MagBase", (0.054, 0.112, 0.022), mats["rubber"], col, location=(0, -0.18, -0.138), rotation=(math.radians(-8), 0, 0), bevel=0.004))
    # Amber ammo/charge bar on outer side of receiver
    add(make_beveled_box("Rifle_AmmoLED", (0.008, 0.068, 0.010), mats["amber"], col, location=(-0.036, -0.09, 0.095), bevel=0.001))

    # Pistol grip & trigger guard
    add(make_beveled_box("Rifle_Grip", (0.042, 0.058, 0.125), mats["rubber"], col, location=(0, 0.015, -0.035), rotation=(math.radians(18), 0, 0), bevel=0.008))
    add(make_beveled_box("Rifle_TriggerGuard", (0.024, 0.078, 0.014), mats["gunmetal"], col, location=(0, -0.048, -0.004), bevel=0.003))
    # Angled foregrip
    add(make_beveled_box("Rifle_Foregrip", (0.040, 0.048, 0.098), mats["rubber"], col, location=(0, -0.355, -0.010), rotation=(math.radians(-14), 0, 0), bevel=0.007))

    # Heavy modular stock + rubber buttpad
    add(make_beveled_box("Rifle_StockBeam", (0.044, 0.220, 0.056), mats["slate"], col, location=(0, 0.145, 0.065), bevel=0.007))
    add(make_beveled_box("Rifle_StockCheek", (0.052, 0.140, 0.038), mats["ivory_warm"], col, location=(0, 0.150, 0.098), bevel=0.008))
    add(make_beveled_box("Rifle_Buttpad", (0.054, 0.028, 0.128), mats["rubber"], col, location=(0, 0.258, 0.046), bevel=0.007))

    # Compact top holo/reflex optic
    add(make_beveled_box("Rifle_OpticBase", (0.044, 0.105, 0.028), mats["gunmetal"], col, location=(0, -0.095, 0.160), bevel=0.004))
    add(make_beveled_box("Rifle_OpticHood", (0.050, 0.092, 0.050), mats["slate"], col, location=(0, -0.095, 0.192), bevel=0.007))
    add(make_cylinder("Rifle_OpticLens", 0.019, 0.096, mats["optic_glass"], col, location=(0, -0.095, 0.194), rotation=(math.radians(90), 0, 0)))

    # Position at Rifle_Attach and parent rigidly
    bpy.context.view_layer.update()
    trans_m = Matrix.Translation(origin)
    for o in objs:
        o.matrix_world = trans_m @ o.matrix_world
        make_bone_parented(o, arm, "Rifle_Attach")


# ---------------------------------------------------------------------------
# Secondary Side Weapon: Compact Sci-Fi Pistol in Right-Thigh Holster
# ---------------------------------------------------------------------------

def build_sidearm_and_holster(arm: bpy.types.Object, mats: dict, col: bpy.types.Collection) -> None:
    # Right outer thigh holster position (clean clearance outside thigh plate)
    hx, hy, hz = -0.232, -0.005, 0.725

    # Thigh wrap straps around Thigh.R
    for dz in (0.052, -0.042):
        strap = make_cylinder(
            f"Holster_Strap_{'U' if dz>0 else 'L'}",
            0.091,
            0.026,
            mats["underlayer_seam"],
            col,
            location=(-0.128, -0.002, hz + dz),
            segments=28,
            bevel=0.002,
        )
        make_bone_parented(strap, arm, "Thigh.R")

    # Hard-shell holster housing
    holster_body = make_beveled_box(
        "Holster_Shell",
        (0.052, 0.105, 0.165),
        mats["slate"],
        col,
        location=(hx, hy - 0.004, hz - 0.012),
        rotation=(math.radians(6), math.radians(-4), 0),
        bevel=0.009,
    )
    make_bone_parented(holster_body, arm, "Holster_R")

    holster_plate = make_beveled_box(
        "Holster_Backplate",
        (0.024, 0.115, 0.185),
        mats["gunmetal"],
        col,
        location=(hx + 0.026, hy, hz + 0.002),
        rotation=(math.radians(6), math.radians(-4), 0),
        bevel=0.005,
    )
    make_bone_parented(holster_plate, arm, "Holster_R")

    # Secondary Pistol seated cleanly pointing downward inside holster
    px, py, pz = hx - 0.002, hy - 0.002, hz + 0.048
    p_slide = make_beveled_box(
        "Sidearm_Slide",
        (0.030, 0.042, 0.185),
        mats["ivory"],
        col,
        location=(px, py - 0.010, pz - 0.022),
        rotation=(math.radians(6), math.radians(-4), 0),
        bevel=0.005,
    )
    make_bone_parented(p_slide, arm, "Holster_R")

    p_frame = make_beveled_box(
        "Sidearm_Frame",
        (0.026, 0.038, 0.145),
        mats["gunmetal"],
        col,
        location=(px, py + 0.006, pz + 0.018),
        rotation=(math.radians(6), math.radians(-4), 0),
        bevel=0.004,
    )
    make_bone_parented(p_frame, arm, "Holster_R")

    p_grip = make_beveled_box(
        "Sidearm_Grip",
        (0.028, 0.095, 0.044),
        mats["rubber"],
        col,
        location=(px, py + 0.046, pz + 0.068),
        rotation=(math.radians(-18), math.radians(-4), 0),
        bevel=0.006,
    )
    make_bone_parented(p_grip, arm, "Holster_R")

    p_led = make_beveled_box(
        "Sidearm_AmberSight",
        (0.014, 0.010, 0.008),
        mats["amber"],
        col,
        location=(px - 0.014, py - 0.008, pz + 0.066),
        bevel=0.001,
    )
    make_bone_parented(p_led, arm, "Holster_R")


# ---------------------------------------------------------------------------
# Poses (LowReady hero pose + HelmetClosed demonstration pose)
# ---------------------------------------------------------------------------

def clear_pose(arm: bpy.types.Object) -> None:
    for pb in arm.pose.bones:
        pb.rotation_mode = "XYZ"
        pb.rotation_euler = (0, 0, 0)
        pb.location = (0, 0, 0)


def aim_bone_world(arm: bpy.types.Object, bone_name: str, target_pos: Vector) -> None:
    """Rotate pose bone so its tail axis points directly at world-space `target_pos`."""
    bpy.context.view_layer.update()
    pb = arm.pose.bones[bone_name]
    head_w = arm.matrix_world @ pb.head
    cur_dir = (arm.matrix_world @ pb.tail - head_w).normalized()
    tgt_dir = (target_pos - head_w).normalized()
    rot_delta = cur_dir.rotation_difference(tgt_dir).to_matrix().to_4x4()
    mw = pb.matrix.copy()
    new_rot = (rot_delta @ mw.to_3x3().to_4x4()).to_3x3()
    pb.matrix = Matrix.LocRotScale(mw.to_translation(), new_rot.to_quaternion(), mw.to_scale())
    pb.rotation_mode = "XYZ"
    bpy.context.view_layer.update()


def apply_low_ready_pose(arm: bpy.types.Object) -> None:
    clear_pose(arm)
    pb = arm.pose.bones

    # Subtle confident weight shift & torso twist facing slightly toward front-right camera
    pb["Chest"].rotation_euler = (math.radians(2), 0, math.radians(-8))
    pb["Head"].rotation_euler = (math.radians(-2), 0, math.radians(10))
    bpy.context.view_layer.update()

    # Exact world-space arm targets so both hands meet the rail-rifle across the torso!
    grip_r_world = Vector((-0.07, -0.22, 1.18))
    foregrip_l_world = Vector((0.20, -0.29, 1.10))

    # Right arm: elbow out-back, forearm forward to pistol grip
    aim_bone_world(arm, "UpperArm.R", Vector((-0.27, -0.05, 1.17)))
    aim_bone_world(arm, "Forearm.R", grip_r_world)
    aim_bone_world(arm, "Hand.R", grip_r_world + Vector((0.06, -0.06, -0.02)))

    # Left arm: elbow down-side, forearm sweeping forward to support heavy forend
    aim_bone_world(arm, "UpperArm.L", Vector((0.28, -0.06, 1.18)))
    aim_bone_world(arm, "Forearm.L", foregrip_l_world)
    aim_bone_world(arm, "Hand.L", foregrip_l_world + Vector((0.02, -0.07, 0.01)))

    # Orient Rifle_Attach bone directly along the line from Hand.R (grip) toward Hand.L (forend)!
    bpy.context.view_layer.update()
    p_grip = arm.matrix_world @ pb["Forearm.R"].tail
    p_fore = arm.matrix_world @ pb["Forearm.L"].tail
    rifle_dir = (p_fore - p_grip).normalized()
    # Bone +Y points from head to tail (-Y in rest pose = barrel forward!).
    # So map bone +Y -> rifle_dir (grip toward forend), bone +Z -> world up.
    y_axis = rifle_dir
    z_hint = Vector((0.0, 0.0, 1.0))
    x_axis = y_axis.cross(z_hint).normalized()
    z_axis = x_axis.cross(y_axis).normalized()
    rot_world = Matrix((x_axis, y_axis, z_axis)).transposed()
    arm_rot_inv = arm.matrix_world.to_3x3().inverted()
    mat_arm = Matrix.LocRotScale(arm.matrix_world.inverted() @ (p_grip + Vector((0, 0, -0.01))), (arm_rot_inv @ rot_world).to_quaternion(), Vector((1, 1, 1)))
    pb["Rifle_Attach"].matrix = mat_arm
    pb["Rifle_Attach"].rotation_mode = "XYZ"

    # Subtle athletic wide stance (feet flat, zero knee crossover!)
    pb["Thigh.L"].rotation_euler = (math.radians(-4), math.radians(0), math.radians(2))
    pb["Thigh.R"].rotation_euler = (math.radians(3), math.radians(0), math.radians(-2))
    pb["Shin.L"].rotation_euler = (math.radians(4), 0, 0)
    pb["Shin.R"].rotation_euler = (math.radians(-2), 0, 0)
    bpy.context.view_layer.update()


def apply_helmet_closed_pose(arm: bpy.types.Object) -> None:
    apply_low_ready_pose(arm)
    pb = arm.pose.bones
    # Rotate retracted helmet hood and nested visor arcs cleanly forward over face!
    # Helmet_Pivot points +Y in rest; rotating local X around +128° swings +Y up (+Z) and forward (-Y)!
    pb["Helmet_Pivot"].rotation_euler = (math.radians(-125), 0, 0)
    pb["Visor_Outer"].rotation_euler = (math.radians(-42), 0, 0)
    pb["Visor_Inner"].rotation_euler = (math.radians(-22), 0, 0)
    bpy.context.view_layer.update()


def store_pose_actions(arm: bpy.types.Object) -> None:
    """Save LowReady and HelmetClosed as named Blender Actions."""
    arm.animation_data_create()

    def record_action(name: str, pose_fn) -> bpy.types.Action:
        act = bpy.data.actions.new(name=name)
        arm.animation_data.action = act
        pose_fn(arm)
        for pb in arm.pose.bones:
            pb.keyframe_insert(data_path="rotation_euler", frame=1)
            pb.keyframe_insert(data_path="location", frame=1)
        return act

    record_action("Rest_Pose", clear_pose)
    record_action("HelmetClosed", apply_helmet_closed_pose)
    low_ready = record_action("LowReady", apply_low_ready_pose)
    arm.animation_data.action = low_ready
    bpy.context.scene.frame_set(1)


# ---------------------------------------------------------------------------
# Studio Stage & Lighting (excluded from GLB export)
# ---------------------------------------------------------------------------

def build_studio_and_lights(mats: dict, col_stage: bpy.types.Collection) -> None:
    # Grated dark station floor
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=10, y_segments=10, size=6.0)
    finish_mesh("Station_Floor", bm, mats["deck"], col_stage, smooth=False, location=(0, 0, 0))

    # Subtle deck rib strips & warm amber safety accent lights
    for x in (-1.35, 1.35):
        make_beveled_box(f"Deck_Strip_{'L' if x>0 else 'R'}", (0.04, 5.2, 0.012), mats["amber"], col_stage, location=(x, 0.3, 0.006), bevel=0.002)

    # Station back wall with dark recessed orbital viewport & glowing Earth limb
    make_beveled_box("Station_BackWall_L", (3.0, 0.25, 4.4), mats["bulkhead"], col_stage, location=(-2.55, 2.55, 2.1), bevel=0.02)
    make_beveled_box("Station_BackWall_R", (3.0, 0.25, 4.4), mats["bulkhead"], col_stage, location=(2.55, 2.55, 2.1), bevel=0.02)
    make_beveled_box("Station_WallLow", (2.5, 0.25, 0.95), mats["bulkhead"], col_stage, location=(0.0, 2.55, 0.45), bevel=0.02)
    make_beveled_box("Station_WallHigh", (2.5, 0.25, 1.35), mats["bulkhead"], col_stage, location=(0.0, 2.55, 3.62), bevel=0.02)
    # Deep space panel & layered glowing blue Earth horizon behind viewport
    make_beveled_box("Space_Backdrop", (4.5, 0.1, 3.8), mats["space_black"], col_stage, location=(0.0, 3.55, 2.1), bevel=0.0)
    make_cylinder("Earth_AtmoHalo", 2.48, 0.16, mats["earth_atmo"], col_stage, location=(0.55, 3.30, -0.82), rotation=(math.radians(90), 0, 0), segments=48, bevel=0.02)
    make_cylinder("Earth_HorizonArc", 2.38, 0.24, mats["earth_glow"], col_stage, location=(0.55, 3.22, -0.82), rotation=(math.radians(90), 0, 0), segments=48, bevel=0.02)
    for x in (-2.2, -1.12, 1.12, 2.2):
        make_beveled_box(f"Wall_Rib_{x:+.1f}", (0.18, 0.36, 4.4), mats["slate"], col_stage, location=(x, 2.38, 2.1), bevel=0.02)

    # Overhead practical strip light
    make_beveled_box("Ceiling_LightBar", (2.6, 0.16, 0.04), mats["cool_light"], col_stage, location=(0, -0.35, 3.25), bevel=0.004)

    # World ambient subtle cool dark space-station interior
    world = bpy.data.worlds.new("Station_World")
    bpy.context.scene.world = world
    world.use_nodes = True
    bg_node = world.node_tree.nodes.get("Background")
    if bg_node:
        bg_node.inputs["Color"].default_value = (0.06, 0.08, 0.11, 1.0)
        bg_node.inputs["Strength"].default_value = 0.85

    def add_area_light(name: str, loc: tuple[float, float, float], target: tuple[float, float, float], power: float, size: float, color: tuple[float, float, float]):
        ldata = bpy.data.lights.new(name=name, type="AREA")
        ldata.energy = power
        ldata.size = size
        ldata.color = color
        lobj = bpy.data.objects.new(name, ldata)
        lobj.location = loc
        direction = Vector(target) - Vector(loc)
        lobj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        link_obj(lobj, col_stage)

    # Soft studio key (upper front-left), cool rim from behind viewport, subtle warm bounce fill
    add_area_light("Key_Light", (-2.1, -2.5, 2.7), (0, 0, 1.15), 260.0, 2.2, (1.0, 0.96, 0.92))
    add_area_light("Fill_Light", (2.6, -1.8, 1.6), (0, 0, 1.05), 110.0, 2.6, (0.72, 0.85, 1.0))
    add_area_light("Rim_Light", (0.8, 1.9, 2.4), (0, 0, 1.25), 220.0, 1.8, (0.68, 0.86, 1.0))


def configure_render() -> None:
    scene = bpy.context.scene
    # CYCLES CPU produces clean refraction on the polycarbonate visor glass headlessly
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = True
    try:
        scene.cycles.denoiser = "OPENIMAGEDENOISE"
    except Exception:
        scene.cycles.use_denoising = False

    scene.render.resolution_x = 1024
    scene.render.resolution_y = 1280
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"


def render_camera(
    name: str,
    loc: tuple[float, float, float],
    target: tuple[float, float, float],
    lens: float,
    out_file: Path,
    res_x: int = 1024,
    res_y: int = 1280,
) -> None:
    cdata = bpy.data.cameras.new(name)
    cdata.lens = lens
    cobj = bpy.data.objects.new(name, cdata)
    cobj.location = loc
    direction = Vector(target) - Vector(loc)
    cobj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(cobj)
    bpy.context.scene.camera = cobj
    bpy.context.scene.render.resolution_x = res_x
    bpy.context.scene.render.resolution_y = res_y
    bpy.context.scene.render.filepath = str(out_file)
    bpy.ops.render.render(write_still=True)


def export_glb(char_collections: list[bpy.types.Collection]) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    for c in char_collections:
        for obj in c.all_objects:
            obj.select_set(True)

    bpy.ops.export_scene.gltf(
        filepath=str(GLB_PATH),
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_yup=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_animations=True,
        export_frame_range=False,
    )


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    RENDER_DIR.mkdir(parents=True, exist_ok=True)

    clear_scene()
    mats = build_materials()

    col_rig = get_or_create_collection("Operative_Rig")
    col_head = get_or_create_collection("Head_Stylized")
    col_under = get_or_create_collection("Suit_Underlayer")
    col_armor = get_or_create_collection("Suit_Armor")
    col_helmet = get_or_create_collection("Retractable_Helmet")
    col_rifle = get_or_create_collection("Weapon_RailRifle")
    col_sidearm = get_or_create_collection("Weapon_Sidearm")
    col_stage = get_or_create_collection("Studio_Environment")

    arm = build_armature(col_rig)
    build_head(arm, mats, col_head)
    build_torso_and_armor(arm, mats, col_under, col_armor)
    build_retractable_helmet(arm, mats, col_helmet)
    build_limbs(arm, mats, col_under, col_armor)
    build_rail_rifle(arm, mats, col_rifle)
    build_sidearm_and_holster(arm, mats, col_sidearm)

    store_pose_actions(arm)
    build_studio_and_lights(mats, col_stage)
    configure_render()

    # Render Hero Front 3/4 (LowReady, Helmet Retracted)
    arm.animation_data.action = bpy.data.actions["LowReady"]
    bpy.context.scene.frame_set(1)
    render_camera(
        "Cam_Hero",
        (-1.42, -3.10, 1.32),
        (0.0, 0.0, 0.94),
        46.0,
        RENDER_DIR / "preview_hero_front_34.png",
        864,
        1080,
    )

    # Render Helmet & Face Close-up (Retracted)
    render_camera(
        "Cam_Helmet",
        (-0.52, -1.02, 1.66),
        (0.0, 0.0, 1.64),
        60.0,
        RENDER_DIR / "preview_closeup_helmet.png",
        768,
        768,
    )

    # Render Back 3/4 (Backpack, Conduits, Retracted Hood)
    render_camera(
        "Cam_Back",
        (1.62, 2.05, 1.44),
        (0.0, 0.02, 1.06),
        48.0,
        RENDER_DIR / "preview_back_34.png",
        768,
        960,
    )

    # Render Helmet Closed Pose demonstration (switch active Action so render doesn't revert it!)
    arm.animation_data.action = bpy.data.actions["HelmetClosed"]
    bpy.context.scene.frame_set(1)
    render_camera(
        "Cam_HelmetClosed",
        (-0.56, -1.06, 1.66),
        (0.0, 0.0, 1.64),
        60.0,
        RENDER_DIR / "preview_helmet_closed.png",
        768,
        768,
    )

    # Restore default hero LowReady pose before saving .blend & exporting .glb
    arm.animation_data.action = bpy.data.actions["LowReady"]
    bpy.context.scene.frame_set(1)
    bpy.context.scene.camera = bpy.data.objects["Cam_Hero"]

    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_PATH))
    export_glb([col_rig, col_head, col_under, col_armor, col_helmet, col_rifle, col_sidearm])
    print("DONE:", BLEND_PATH, GLB_PATH)


if __name__ == "__main__":
    main()
