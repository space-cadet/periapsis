"""Build an upgraded, high-detail stylized hard-surface Orbital Operative
player character in Blender 4.5.3 LTS.

Upgrades over v1:
- Parametric sculpted anatomical head (recessed eye sockets, eyelids, integrated
  nose & nostrils, sculpted lips & crease, angular jaw/cheekbones, contoured ears)
- Layered short hair from 34 tapered curved ribbon strands + fitted scalp cap
- Low-profile angled aerospace neck collar & retracted curved bubble visor dome
  with occipital clamshell hood & working HelmetClosed rig pose
- Double-curved wrap-around armor shells (chest cuirass, dome pauldrons,
  forearm vambraces, thigh cuisses, shin greaves) + accordion flex bellows
- Articulated gloved hands (palm, knuckle guard, 4 curved multi-segment fingers + thumb)
- Heavy modular kinetic rail-rifle (extruded polygonal receiver, 18-slot rail,
  10 exposed copper/titanium coils, hooded reflex optic, skeletonized stock)
- Matching chamfered sci-fi sidearm in contoured right-thigh drop-leg holster
- Procedural AO/pointiness-wear/roughness-breakup PBR shaders (Cycles + GLB)
- Atmospheric octagonal orbital corridor stage with procedural Earth + clouds

Run headless:
    /Applications/Blender.app/Contents/MacOS/Blender --background \
        --python-exit-code 1 \
        --python tools/orbital_operative_v2.py
"""

from __future__ import annotations

import math
import os
from pathlib import Path
from typing import Callable, Optional

import bpy
import bmesh
from mathutils import Euler, Matrix, Vector


OUT_DIR = Path(__file__).resolve().parents[1] / "art" / "orbital_operative" / "v2"
BLEND_PATH = OUT_DIR / "orbital_operative.blend"
GLB_PATH = OUT_DIR / "orbital_operative.glb"
RENDER_DIR = OUT_DIR / "renders"


# ---------------------------------------------------------------------------
# Scene, collection & parenting helpers
# ---------------------------------------------------------------------------

def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_or_create_collection(name: str) -> bpy.types.Collection:
    if name in bpy.data.collections:
        return bpy.data.collections[name]
    col = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(col)
    return col


def link_obj(obj: bpy.types.Object, col: bpy.types.Collection) -> bpy.types.Object:
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    col.objects.link(obj)
    return obj


def set_smooth(obj: bpy.types.Object, smooth: bool = True) -> None:
    mesh = obj.data
    if isinstance(mesh, bpy.types.Mesh) and len(mesh.polygons) > 0:
        mesh.polygons.foreach_set("use_smooth", [smooth] * len(mesh.polygons))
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
    extra_mats: Optional[list[bpy.types.Material]] = None,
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
    if extra_mats:
        for em in extra_mats:
            obj.data.materials.append(em)
    link_obj(obj, col)
    set_smooth(obj, smooth)

    if bevel_width > 0.0:
        bev = obj.modifiers.new(name="Bevel", type="BEVEL")
        bev.width = bevel_width
        bev.segments = bevel_segments
        bev.limit_method = "ANGLE"
        bev.angle_limit = math.radians(30.0)

    if subsurf_levels > 0:
        sub = obj.modifiers.new(name="Subsurf", type="SUBSURF")
        sub.levels = subsurf_levels
        sub.render_levels = subsurf_levels

    return obj


def make_bone_parented(obj: bpy.types.Object, armature: bpy.types.Object, bone_name: str) -> None:
    """Rigidly parent a hard-surface object to a bone, preserving exact world transform."""
    bpy.context.view_layer.update()
    world = obj.matrix_world.copy()
    bone = armature.data.bones[bone_name]
    tail_mat = Matrix.Translation(bone.tail_local) @ bone.matrix_local.to_3x3().to_4x4()
    obj.parent = armature
    obj.parent_type = "BONE"
    obj.parent_bone = bone_name
    obj.matrix_parent_inverse = (armature.matrix_world @ tail_mat).inverted()
    obj.matrix_world = world
    bpy.context.view_layer.update()


# ---------------------------------------------------------------------------
# Procedural PBR Material Library (Cycles rich detail + GLB Principled fallback)
# ---------------------------------------------------------------------------

def _add_ao_pointiness_wear(
    nt: bpy.types.NodeTree,
    bsdf: bpy.types.Node,
    base_col: tuple[float, float, float, float],
    crevice_col: tuple[float, float, float, float],
    edge_col: tuple[float, float, float, float],
    r_min: float,
    r_max: float,
    noise_scale: float = 18.0,
    bump_strength: float = 0.035,
    bump_scale: float = 65.0,
    aniso_z: float = 1.0,
    edge_amount: float = 0.25,
) -> None:
    tex = nt.nodes.new("ShaderNodeTexCoord")
    tex.location = (-1080, 0)

    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.location = (-890, -180)
    mapping.inputs["Scale"].default_value = (1.0, 1.0, aniso_z)
    nt.links.new(tex.outputs["Object"], mapping.inputs["Vector"])

    # Macro roughness breakup noise
    n_macro = nt.nodes.new("ShaderNodeTexNoise")
    n_macro.location = (-680, -80)
    n_macro.inputs["Scale"].default_value = noise_scale
    n_macro.inputs["Detail"].default_value = 6.0
    n_macro.inputs["Roughness"].default_value = 0.6
    nt.links.new(mapping.outputs["Vector"], n_macro.inputs["Vector"])

    # Micro-scratch bump noise
    n_micro = nt.nodes.new("ShaderNodeTexNoise")
    n_micro.location = (-680, -320)
    n_micro.inputs["Scale"].default_value = bump_scale
    n_micro.inputs["Detail"].default_value = 8.0
    n_micro.inputs["Roughness"].default_value = 0.72
    nt.links.new(mapping.outputs["Vector"], n_micro.inputs["Vector"])

    # AO crevice darkening (4 samples keeps Cycles fast while denoised cleanly)
    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.location = (-680, 260)
    ao.samples = 4
    ao.inputs["Distance"].default_value = 0.08

    ao_ramp = nt.nodes.new("ShaderNodeValToRGB")
    ao_ramp.location = (-440, 260)
    ao_ramp.color_ramp.elements[0].position = 0.22
    ao_ramp.color_ramp.elements[0].color = crevice_col
    ao_ramp.color_ramp.elements[1].position = 0.85
    ao_ramp.color_ramp.elements[1].color = base_col
    nt.links.new(ao.outputs["AO"], ao_ramp.inputs["Fac"])

    # Pointiness edge wear
    geom = nt.nodes.new("ShaderNodeNewGeometry")
    geom.location = (-680, 480)
    pt_ramp = nt.nodes.new("ShaderNodeValToRGB")
    pt_ramp.location = (-440, 480)
    pt_ramp.color_ramp.elements[0].position = 0.515
    pt_ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    pt_ramp.color_ramp.elements[1].position = 0.585
    pt_ramp.color_ramp.elements[1].color = (edge_amount, edge_amount, edge_amount, 1.0)
    nt.links.new(geom.outputs["Pointiness"], pt_ramp.inputs["Fac"])

    mix_col = nt.nodes.new("ShaderNodeMix")
    mix_col.data_type = "RGBA"
    mix_col.location = (-160, 300)
    mix_col.inputs["B"].default_value = edge_col
    nt.links.new(pt_ramp.outputs["Color"], mix_col.inputs["Factor"])
    nt.links.new(ao_ramp.outputs["Color"], mix_col.inputs["A"])
    nt.links.new(mix_col.outputs["Result"], bsdf.inputs["Base Color"])

    # Roughness map
    r_map = nt.nodes.new("ShaderNodeMapRange")
    r_map.location = (-360, -80)
    r_map.inputs["From Min"].default_value = 0.25
    r_map.inputs["From Max"].default_value = 0.78
    r_map.inputs["To Min"].default_value = r_min
    r_map.inputs["To Max"].default_value = r_max
    nt.links.new(n_macro.outputs["Fac"], r_map.inputs["Value"])
    nt.links.new(r_map.outputs["Result"], bsdf.inputs["Roughness"])

    # Bump
    if bump_strength > 0.0:
        bump = nt.nodes.new("ShaderNodeBump")
        bump.location = (-160, -300)
        bump.inputs["Strength"].default_value = bump_strength
        bump.inputs["Distance"].default_value = 0.0025
        nt.links.new(n_micro.outputs["Fac"], bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])


def make_pbr_mat(
    name: str,
    base_color: tuple[float, float, float, float],
    metallic: float = 0.0,
    roughness: float = 0.45,
    emission: Optional[tuple[float, float, float, float]] = None,
    emission_strength: float = 0.0,
    alpha: float = 1.0,
    transmission: float = 0.0,
    ior: float = 1.46,
    subsurface: float = 0.0,
    coat_weight: float = 0.0,
    sheen_weight: float = 0.0,
    ribbed_bump: bool = False,
    grate_bump: bool = False,
    wear_cfg: Optional[dict] = None,
    skin_detail: bool = False,
    hair_detail: bool = False,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (540, 0)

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

    if "Coat Weight" in bsdf.inputs and coat_weight > 0.0:
        bsdf.inputs["Coat Weight"].default_value = coat_weight
        if "Coat Roughness" in bsdf.inputs:
            bsdf.inputs["Coat Roughness"].default_value = 0.14

    if "Sheen Weight" in bsdf.inputs and sheen_weight > 0.0:
        bsdf.inputs["Sheen Weight"].default_value = sheen_weight

    if subsurface > 0.0 and "Subsurface Weight" in bsdf.inputs:
        bsdf.inputs["Subsurface Weight"].default_value = subsurface
        if "Subsurface Scale" in bsdf.inputs:
            bsdf.inputs["Subsurface Scale"].default_value = 0.005
        if "Subsurface Radius" in bsdf.inputs:
            bsdf.inputs["Subsurface Radius"].default_value = (1.0, 0.38, 0.22)

    if emission is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = emission
        bsdf.inputs["Emission Strength"].default_value = emission_strength

    if wear_cfg is not None:
        _add_ao_pointiness_wear(nt, bsdf, **wear_cfg)
    elif ribbed_bump:
        tex = nt.nodes.new("ShaderNodeTexCoord")
        tex.location = (-720, -220)
        wave = nt.nodes.new("ShaderNodeTexWave")
        wave.location = (-480, -140)
        wave.wave_type = "BANDS"
        wave.bands_direction = "Z"
        wave.inputs["Scale"].default_value = 54.0
        wave.inputs["Distortion"].default_value = 0.15
        weave = nt.nodes.new("ShaderNodeTexNoise")
        weave.location = (-480, -360)
        weave.inputs["Scale"].default_value = 180.0
        weave.inputs["Detail"].default_value = 5.0
        mix = nt.nodes.new("ShaderNodeMath")
        mix.operation = "MULTIPLY_ADD"
        mix.location = (-260, -220)
        mix.inputs[1].default_value = 0.7
        bump = nt.nodes.new("ShaderNodeBump")
        bump.location = (-60, -220)
        bump.inputs["Strength"].default_value = 0.18
        bump.inputs["Distance"].default_value = 0.0025
        nt.links.new(tex.outputs["Object"], wave.inputs["Vector"])
        nt.links.new(tex.outputs["Object"], weave.inputs["Vector"])
        nt.links.new(wave.outputs["Fac"], mix.inputs[0])
        nt.links.new(weave.outputs["Fac"], mix.inputs[2])
        nt.links.new(mix.outputs["Value"], bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    elif grate_bump:
        tex = nt.nodes.new("ShaderNodeTexCoord")
        tex.location = (-720, -220)
        brick = nt.nodes.new("ShaderNodeTexBrick")
        brick.location = (-440, -220)
        brick.offset = 0.0
        brick.inputs["Scale"].default_value = 18.0
        brick.inputs["Mortar Size"].default_value = 0.12
        brick.inputs["Mortar Smooth"].default_value = 0.15
        brick.inputs["Brick Width"].default_value = 0.35
        brick.inputs["Row Height"].default_value = 0.14
        brick.inputs["Color1"].default_value = (0.045, 0.050, 0.058, 1.0)
        brick.inputs["Color2"].default_value = (0.060, 0.066, 0.078, 1.0)
        brick.inputs["Mortar"].default_value = (0.012, 0.014, 0.018, 1.0)
        bump = nt.nodes.new("ShaderNodeBump")
        bump.location = (-120, -240)
        bump.inputs["Strength"].default_value = 0.55
        bump.inputs["Distance"].default_value = 0.008
        nt.links.new(tex.outputs["Object"], brick.inputs["Vector"])
        nt.links.new(brick.outputs["Color"], bsdf.inputs["Base Color"])
        nt.links.new(brick.outputs["Fac"], bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    elif skin_detail:
        tex = nt.nodes.new("ShaderNodeTexCoord")
        tex.location = (-760, -80)
        n_tone = nt.nodes.new("ShaderNodeTexNoise")
        n_tone.location = (-520, 120)
        n_tone.inputs["Scale"].default_value = 18.0
        n_tone.inputs["Detail"].default_value = 5.0
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.location = (-280, 120)
        ramp.color_ramp.elements[0].position = 0.25
        ramp.color_ramp.elements[0].color = (base_color[0] * 0.88, base_color[1] * 0.82, base_color[2] * 0.80, 1.0)
        ramp.color_ramp.elements[1].position = 0.78
        ramp.color_ramp.elements[1].color = (base_color[0] * 1.06, base_color[1] * 1.03, base_color[2] * 1.00, 1.0)
        n_pore = nt.nodes.new("ShaderNodeTexNoise")
        n_pore.location = (-520, -180)
        n_pore.inputs["Scale"].default_value = 210.0
        n_pore.inputs["Detail"].default_value = 6.0
        r_map = nt.nodes.new("ShaderNodeMapRange")
        r_map.location = (-260, -40)
        r_map.inputs["To Min"].default_value = 0.42
        r_map.inputs["To Max"].default_value = 0.56
        bump = nt.nodes.new("ShaderNodeBump")
        bump.location = (-60, -220)
        bump.inputs["Strength"].default_value = 0.04
        bump.inputs["Distance"].default_value = 0.0012
        nt.links.new(tex.outputs["Object"], n_tone.inputs["Vector"])
        nt.links.new(n_tone.outputs["Fac"], ramp.inputs["Fac"])
        # Smooth procedural elliptical lip tint + dark parting line (zero jagged/floating geometry!)
        lip_sub = nt.nodes.new("ShaderNodeVectorMath")
        lip_sub.name = "Lip_Center"
        lip_sub.operation = "SUBTRACT"
        lip_sub.location = (-520, 340)
        lip_sub.inputs[1].default_value = (0.0, -0.082, 1.618)
        lip_sc = nt.nodes.new("ShaderNodeVectorMath")
        lip_sc.operation = "MULTIPLY"
        lip_sc.location = (-340, 340)
        lip_sc.inputs[1].default_value = (44.0, 22.0, 120.0)
        lip_len = nt.nodes.new("ShaderNodeVectorMath")
        lip_len.operation = "LENGTH"
        lip_len.location = (-160, 340)
        lip_ramp = nt.nodes.new("ShaderNodeValToRGB")
        lip_ramp.location = (-20, 340)
        lip_ramp.color_ramp.elements[0].position = 0.45
        lip_ramp.color_ramp.elements[0].color = (0.85, 0.85, 0.85, 1.0)
        lip_ramp.color_ramp.elements[1].position = 0.95
        lip_ramp.color_ramp.elements[1].color = (0.0, 0.0, 0.0, 1.0)
        lip_mix = nt.nodes.new("ShaderNodeMix")
        lip_mix.data_type = "RGBA"
        lip_mix.location = (-20, 130)
        lip_mix.inputs["B"].default_value = (0.32, 0.14, 0.13, 1.0)
        nt.links.new(tex.outputs["Object"], lip_sub.inputs[0])
        nt.links.new(lip_sub.outputs["Vector"], lip_sc.inputs[0])
        nt.links.new(lip_sc.outputs["Vector"], lip_len.inputs[0])
        nt.links.new(lip_len.outputs["Value"], lip_ramp.inputs["Fac"])
        nt.links.new(lip_ramp.outputs["Color"], lip_mix.inputs["Factor"])
        nt.links.new(ramp.outputs["Color"], lip_mix.inputs["A"])

        part_sub = nt.nodes.new("ShaderNodeVectorMath")
        part_sub.name = "Mouth_Part_Center"
        part_sub.operation = "SUBTRACT"
        part_sub.location = (-520, 560)
        part_sub.inputs[1].default_value = (0.0, -0.082, 1.618)
        part_sc = nt.nodes.new("ShaderNodeVectorMath")
        part_sc.operation = "MULTIPLY"
        part_sc.location = (-340, 560)
        part_sc.inputs[1].default_value = (50.0, 26.0, 460.0)
        part_len = nt.nodes.new("ShaderNodeVectorMath")
        part_len.operation = "LENGTH"
        part_len.location = (-160, 560)
        part_ramp = nt.nodes.new("ShaderNodeValToRGB")
        part_ramp.location = (-20, 560)
        part_ramp.color_ramp.elements[0].position = 0.45
        part_ramp.color_ramp.elements[0].color = (0.78, 0.78, 0.78, 1.0)
        part_ramp.color_ramp.elements[1].position = 0.95
        part_ramp.color_ramp.elements[1].color = (0.0, 0.0, 0.0, 1.0)
        part_mix = nt.nodes.new("ShaderNodeMix")
        part_mix.data_type = "RGBA"
        part_mix.location = (80, 220)
        part_mix.inputs["B"].default_value = (0.14, 0.06, 0.055, 1.0)
        nt.links.new(tex.outputs["Object"], part_sub.inputs[0])
        nt.links.new(part_sub.outputs["Vector"], part_sc.inputs[0])
        nt.links.new(part_sc.outputs["Vector"], part_len.inputs[0])
        nt.links.new(part_len.outputs["Value"], part_ramp.inputs["Fac"])
        nt.links.new(part_ramp.outputs["Color"], part_mix.inputs["Factor"])
        nt.links.new(lip_mix.outputs["Result"], part_mix.inputs["A"])
        nt.links.new(part_mix.outputs["Result"], bsdf.inputs["Base Color"])
        nt.links.new(tex.outputs["Object"], n_pore.inputs["Vector"])
        nt.links.new(n_pore.outputs["Fac"], r_map.inputs["Value"])
        nt.links.new(r_map.outputs["Result"], bsdf.inputs["Roughness"])
        nt.links.new(n_pore.outputs["Fac"], bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    elif hair_detail:
        tex = nt.nodes.new("ShaderNodeTexCoord")
        tex.location = (-740, -160)
        mapping = nt.nodes.new("ShaderNodeMapping")
        mapping.location = (-540, -160)
        mapping.inputs["Scale"].default_value = (14.0, 2.5, 2.5)
        n_str = nt.nodes.new("ShaderNodeTexNoise")
        n_str.location = (-320, -160)
        n_str.inputs["Scale"].default_value = 26.0
        n_str.inputs["Detail"].default_value = 7.0
        bump = nt.nodes.new("ShaderNodeBump")
        bump.location = (-80, -200)
        bump.inputs["Strength"].default_value = 0.16
        bump.inputs["Distance"].default_value = 0.002
        r_map = nt.nodes.new("ShaderNodeMapRange")
        r_map.location = (-100, -40)
        r_map.inputs["To Min"].default_value = 0.44
        r_map.inputs["To Max"].default_value = 0.62
        nt.links.new(tex.outputs["Object"], mapping.inputs["Vector"])
        nt.links.new(mapping.outputs["Vector"], n_str.inputs["Vector"])
        nt.links.new(n_str.outputs["Fac"], bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
        nt.links.new(n_str.outputs["Fac"], r_map.inputs["Value"])
        nt.links.new(r_map.outputs["Result"], bsdf.inputs["Roughness"])

    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    if alpha < 1.0 or transmission > 0.0:
        if hasattr(mat, "blend_method"):
            mat.blend_method = "BLEND"
    return mat


def make_earth_material() -> bpy.types.Material:
    mat = bpy.data.materials.new("Mat_Earth_Procedural")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (620, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (280, 0)
    bsdf.inputs["Roughness"].default_value = 0.85
    bsdf.inputs["Emission Strength"].default_value = 1.65

    tex = nt.nodes.new("ShaderNodeTexCoord")
    tex.location = (-840, 0)
    n1 = nt.nodes.new("ShaderNodeTexNoise")
    n1.location = (-580, 140)
    n1.inputs["Scale"].default_value = 2.6
    n1.inputs["Detail"].default_value = 9.0
    n1.inputs["Roughness"].default_value = 0.62
    n1.inputs["Distortion"].default_value = 0.55

    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.location = (-280, 140)
    e0 = ramp.color_ramp.elements[0]
    e0.position = 0.34
    e0.color = (0.018, 0.085, 0.32, 1.0)
    e1 = ramp.color_ramp.elements[1]
    e1.position = 0.58
    e1.color = (0.08, 0.32, 0.68, 1.0)
    e2 = ramp.color_ramp.elements.new(0.72)
    e2.color = (0.82, 0.90, 0.98, 1.0)

    # Slight Fresnel cyan rim into Emission
    lw = nt.nodes.new("ShaderNodeLayerWeight")
    lw.location = (-560, -180)
    lw.inputs["Blend"].default_value = 0.38
    mix_em = nt.nodes.new("ShaderNodeMix")
    mix_em.data_type = "RGBA"
    mix_em.location = (-20, 40)
    mix_em.inputs["B"].default_value = (0.28, 0.72, 1.0, 1.0)

    nt.links.new(tex.outputs["Object"], n1.inputs["Vector"])
    nt.links.new(n1.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], mix_em.inputs["A"])
    nt.links.new(lw.outputs["Facing"], mix_em.inputs["Factor"])
    nt.links.new(mix_em.outputs["Result"], bsdf.inputs["Base Color"])
    nt.links.new(mix_em.outputs["Result"], bsdf.inputs["Emission Color"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def make_earth_atmo_material() -> bpy.types.Material:
    mat = bpy.data.materials.new("Mat_Earth_Atmo")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (520, 0)
    mix = nt.nodes.new("ShaderNodeMixShader")
    mix.location = (280, 0)
    transp = nt.nodes.new("ShaderNodeBsdfTransparent")
    transp.location = (0, 80)
    emis = nt.nodes.new("ShaderNodeEmission")
    emis.location = (0, -80)
    emis.inputs["Color"].default_value = (0.26, 0.68, 1.0, 1.0)
    emis.inputs["Strength"].default_value = 2.6

    lw = nt.nodes.new("ShaderNodeLayerWeight")
    lw.location = (-480, 40)
    lw.inputs["Blend"].default_value = 0.25
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.location = (-240, 40)
    ramp.color_ramp.elements[0].position = 0.18
    ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    ramp.color_ramp.elements[1].position = 0.72
    ramp.color_ramp.elements[1].color = (0.78, 0.78, 0.78, 1.0)

    nt.links.new(lw.outputs["Fresnel"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], mix.inputs["Fac"])
    nt.links.new(transp.outputs["BSDF"], mix.inputs[1])
    nt.links.new(emis.outputs["Emission"], mix.inputs[2])
    nt.links.new(mix.outputs["Shader"], out.inputs["Surface"])
    return mat


def make_earth_cloud_material() -> bpy.types.Material:
    mat = bpy.data.materials.new("Mat_Earth_Clouds")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (540, 0)
    mix = nt.nodes.new("ShaderNodeMixShader")
    mix.location = (300, 0)
    transp = nt.nodes.new("ShaderNodeBsdfTransparent")
    transp.location = (20, 90)
    emis = nt.nodes.new("ShaderNodeEmission")
    emis.location = (20, -90)
    emis.inputs["Color"].default_value = (0.90, 0.94, 1.0, 1.0)
    emis.inputs["Strength"].default_value = 1.15

    tex = nt.nodes.new("ShaderNodeTexCoord")
    tex.location = (-560, 40)
    n = nt.nodes.new("ShaderNodeTexNoise")
    n.location = (-340, 40)
    n.inputs["Scale"].default_value = 3.8
    n.inputs["Detail"].default_value = 8.0
    n.inputs["Distortion"].default_value = 0.85
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.location = (-100, 40)
    ramp.color_ramp.elements[0].position = 0.50
    ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    ramp.color_ramp.elements[1].position = 0.78
    ramp.color_ramp.elements[1].color = (0.72, 0.72, 0.72, 1.0)

    nt.links.new(tex.outputs["Object"], n.inputs["Vector"])
    nt.links.new(n.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], mix.inputs["Fac"])
    nt.links.new(transp.outputs["BSDF"], mix.inputs[1])
    nt.links.new(emis.outputs["Emission"], mix.inputs[2])
    nt.links.new(mix.outputs["Shader"], out.inputs["Surface"])
    return mat


def build_materials() -> dict[str, bpy.types.Material]:
    return {
        "ivory": make_pbr_mat(
            "Mat_Ceramic_Ivory",
            (0.68, 0.65, 0.59, 1.0),
            metallic=0.06,
            roughness=0.34,
            coat_weight=0.14,
            wear_cfg={
                "base_col": (0.70, 0.67, 0.60, 1.0),
                "crevice_col": (0.30, 0.28, 0.25, 1.0),
                "edge_col": (0.50, 0.48, 0.44, 1.0),
                "r_min": 0.26,
                "r_max": 0.46,
                "noise_scale": 16.0,
                "bump_strength": 0.035,
                "bump_scale": 75.0,
                "edge_amount": 0.28,
            },
        ),
        "ivory_warm": make_pbr_mat(
            "Mat_Ceramic_Ivory_Warm",
            (0.60, 0.57, 0.51, 1.0),
            metallic=0.08,
            roughness=0.38,
            coat_weight=0.10,
            wear_cfg={
                "base_col": (0.61, 0.58, 0.52, 1.0),
                "crevice_col": (0.26, 0.24, 0.22, 1.0),
                "edge_col": (0.44, 0.42, 0.39, 1.0),
                "r_min": 0.30,
                "r_max": 0.48,
                "noise_scale": 18.0,
                "bump_strength": 0.04,
                "bump_scale": 80.0,
                "edge_amount": 0.26,
            },
        ),
        "slate": make_pbr_mat(
            "Mat_Armor_Slate",
            (0.18, 0.20, 0.23, 1.0),
            metallic=0.28,
            roughness=0.40,
            wear_cfg={
                "base_col": (0.19, 0.21, 0.24, 1.0),
                "crevice_col": (0.06, 0.07, 0.08, 1.0),
                "edge_col": (0.34, 0.36, 0.40, 1.0),
                "r_min": 0.30,
                "r_max": 0.50,
                "noise_scale": 20.0,
                "bump_strength": 0.045,
                "bump_scale": 90.0,
                "edge_amount": 0.35,
            },
        ),
        "underlayer": make_pbr_mat(
            "Mat_Underlayer_Charcoal",
            (0.022, 0.025, 0.031, 1.0),
            metallic=0.05,
            roughness=0.78,
            sheen_weight=0.28,
            ribbed_bump=True,
        ),
        "underlayer_seam": make_pbr_mat(
            "Mat_Underlayer_Seam",
            (0.015, 0.017, 0.022, 1.0),
            metallic=0.14,
            roughness=0.62,
        ),
        "titanium": make_pbr_mat(
            "Mat_Metal_Titanium",
            (0.54, 0.56, 0.59, 1.0),
            metallic=0.95,
            roughness=0.24,
            wear_cfg={
                "base_col": (0.56, 0.58, 0.61, 1.0),
                "crevice_col": (0.20, 0.21, 0.23, 1.0),
                "edge_col": (0.72, 0.74, 0.77, 1.0),
                "r_min": 0.18,
                "r_max": 0.34,
                "noise_scale": 24.0,
                "bump_strength": 0.03,
                "bump_scale": 120.0,
                "aniso_z": 6.0,
                "edge_amount": 0.32,
            },
        ),
        "gunmetal": make_pbr_mat(
            "Mat_Metal_Gunmetal",
            (0.11, 0.125, 0.145, 1.0),
            metallic=0.92,
            roughness=0.32,
            wear_cfg={
                "base_col": (0.12, 0.135, 0.155, 1.0),
                "crevice_col": (0.04, 0.045, 0.055, 1.0),
                "edge_col": (0.34, 0.37, 0.42, 1.0),
                "r_min": 0.22,
                "r_max": 0.42,
                "noise_scale": 26.0,
                "bump_strength": 0.04,
                "bump_scale": 110.0,
                "aniso_z": 4.0,
                "edge_amount": 0.40,
            },
        ),
        "copper": make_pbr_mat(
            "Mat_Accent_Copper",
            (0.68, 0.34, 0.16, 1.0),
            metallic=0.96,
            roughness=0.25,
            wear_cfg={
                "base_col": (0.70, 0.35, 0.17, 1.0),
                "crevice_col": (0.28, 0.12, 0.06, 1.0),
                "edge_col": (0.85, 0.50, 0.28, 1.0),
                "r_min": 0.18,
                "r_max": 0.34,
                "noise_scale": 28.0,
                "bump_strength": 0.03,
                "bump_scale": 130.0,
                "aniso_z": 5.0,
                "edge_amount": 0.28,
            },
        ),
        "amber": make_pbr_mat(
            "Mat_Emissive_Amber",
            (1.0, 0.54, 0.14, 1.0),
            metallic=0.0,
            roughness=0.18,
            emission=(1.0, 0.50, 0.10, 1.0),
            emission_strength=6.0,
        ),
        "rubber": make_pbr_mat("Mat_Rubber_Dark", (0.030, 0.032, 0.036, 1.0), metallic=0.02, roughness=0.86),
        "conduit_yellow": make_pbr_mat("Mat_Conduit_Yellow", (0.58, 0.42, 0.12, 1.0), metallic=0.15, roughness=0.52),
        "visor": make_pbr_mat(
            "Mat_Visor_Glass",
            (0.48, 0.64, 0.76, 1.0),
            metallic=0.08,
            roughness=0.04,
            alpha=0.28,
            transmission=0.88,
            ior=1.49,
            coat_weight=0.5,
        ),
        "optic_glass": make_pbr_mat(
            "Mat_Optic_Glass",
            (0.16, 0.44, 0.68, 1.0),
            metallic=0.20,
            roughness=0.04,
            alpha=0.45,
            transmission=0.76,
            ior=1.52,
        ),
        "skin": make_pbr_mat(
            "Mat_Skin",
            (0.56, 0.35, 0.26, 1.0),
            metallic=0.0,
            roughness=0.48,
            subsurface=0.06,
            skin_detail=True,
        ),
        "lips": make_pbr_mat(
            "Mat_Lips",
            (0.38, 0.19, 0.16, 1.0),
            metallic=0.0,
            roughness=0.40,
            subsurface=0.14,
        ),
        "hair": make_pbr_mat(
            "Mat_Hair",
            (0.020, 0.014, 0.010, 1.0),
            metallic=0.02,
            roughness=0.52,
            sheen_weight=0.18,
            hair_detail=True,
        ),
        "lash": make_pbr_mat("Mat_Eyelash", (0.032, 0.022, 0.018, 1.0), metallic=0.0, roughness=0.65),
        "eye_sclera": make_pbr_mat("Mat_Eye_Sclera", (0.82, 0.79, 0.75, 1.0), metallic=0.0, roughness=0.10, coat_weight=0.8),
        "eye_iris": make_pbr_mat("Mat_Eye_Iris", (0.06, 0.09, 0.13, 1.0), metallic=0.05, roughness=0.06, coat_weight=0.9),
        "eye_pupil": make_pbr_mat("Mat_Eye_Pupil", (0.008, 0.008, 0.010, 1.0), metallic=0.0, roughness=0.04),
        "deck": make_pbr_mat("Mat_Station_Deck", (0.050, 0.055, 0.064, 1.0), metallic=0.74, roughness=0.42, grate_bump=True),
        "bulkhead": make_pbr_mat(
            "Mat_Station_Bulkhead",
            (0.18, 0.20, 0.23, 1.0),
            metallic=0.30,
            roughness=0.46,
            wear_cfg={
                "base_col": (0.20, 0.22, 0.25, 1.0),
                "crevice_col": (0.06, 0.07, 0.08, 1.0),
                "edge_col": (0.34, 0.36, 0.40, 1.0),
                "r_min": 0.34,
                "r_max": 0.56,
                "noise_scale": 6.0,
                "bump_strength": 0.03,
                "bump_scale": 25.0,
                "edge_amount": 0.22,
            },
        ),
        "space_black": make_pbr_mat("Mat_Space_Black", (0.002, 0.003, 0.008, 1.0), metallic=0.0, roughness=0.98),
        "earth": make_earth_material(),
        "earth_clouds": make_earth_cloud_material(),
        "earth_atmo": make_earth_atmo_material(),
        "cool_light": make_pbr_mat(
            "Mat_Station_CoolLight",
            (0.84, 0.92, 1.0, 1.0),
            emission=(0.82, 0.90, 1.0, 1.0),
            emission_strength=4.2,
        ),
        "star": make_pbr_mat("Mat_Star", (1.0, 0.98, 0.95, 1.0), emission=(1.0, 0.98, 0.95, 1.0), emission_strength=4.0),
    }


# ---------------------------------------------------------------------------
# Hard-Surface Geometry Helpers
# ---------------------------------------------------------------------------

def make_profile_extrude(
    name: str,
    pts_2d: list[tuple[float, float]],
    thickness: float,
    mat: bpy.types.Material,
    col: bpy.types.Collection,
    plane: str = "YZ",
    location: tuple[float, float, float] = (0.0, 0.0, 0.0),
    rotation: tuple[float, float, float] = (0.0, 0.0, 0.0),
    bevel: float = 0.004,
    bevel_segments: int = 2,
    smooth: bool = True,
) -> bpy.types.Object:
    """Extrude a closed 2D polygon symmetrically by `thickness` along the normal axis."""
    bm = bmesh.new()
    h = thickness * 0.5
    front_v = []
    back_v = []
    for a, b in pts_2d:
        if plane == "YZ":
            front_v.append(bm.verts.new((-h, a, b)))
            back_v.append(bm.verts.new((h, a, b)))
        elif plane == "XZ":
            front_v.append(bm.verts.new((a, -h, b)))
            back_v.append(bm.verts.new((a, h, b)))
        else:  # XY
            front_v.append(bm.verts.new((a, b, -h)))
            back_v.append(bm.verts.new((a, b, h)))

    n = len(pts_2d)
    bm.faces.new(front_v)
    bm.faces.new(list(reversed(back_v)))
    for i in range(n):
        ni = (i + 1) % n
        bm.faces.new((front_v[i], back_v[i], back_v[ni], front_v[ni]))

    return finish_mesh(
        name,
        bm,
        mat,
        col,
        smooth=smooth,
        bevel_width=bevel,
        bevel_segments=bevel_segments,
        location=location,
        rotation=rotation,
    )


def make_beveled_box(
    name: str,
    size: tuple[float, float, float],
    mat: bpy.types.Material,
    col: bpy.types.Collection,
    location: tuple[float, float, float] = (0, 0, 0),
    rotation: tuple[float, float, float] = (0, 0, 0),
    bevel: float = 0.006,
    segments: int = 2,
    smooth: bool = True,
) -> bpy.types.Object:
    bm = bmesh.new()
    m = Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    bmesh.ops.create_cube(bm, size=1.0, matrix=m)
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


def make_bolt_head(
    name: str,
    radius: float,
    height: float,
    mat: bpy.types.Material,
    col: bpy.types.Collection,
    location: tuple[float, float, float],
    rotation: tuple[float, float, float] = (0, 0, 0),
) -> bpy.types.Object:
    return make_cylinder(name, radius, height, mat, col, location=location, rotation=rotation, segments=6, bevel=radius * 0.16, smooth=False)


def make_curved_shell(
    name: str,
    eval_fn: Callable[[float, float], Vector],
    thickness: float,
    mat: bpy.types.Material,
    col: bpy.types.Collection,
    u_segs: int = 24,
    v_segs: int = 12,
    bevel: float = 0.002,
    inward_sign: float = -1.0,
    location: tuple[float, float, float] = (0, 0, 0),
    rotation: tuple[float, float, float] = (0, 0, 0),
) -> bpy.types.Object:
    """Build a solid double-curved shell by offsetting a parametric surface along vertex normals."""
    bm = bmesh.new()
    eps = 0.005
    grid_o = []
    grid_i = []
    for iv in range(v_segs + 1):
        v = iv / v_segs
        row_o = []
        row_i = []
        for iu in range(u_segs + 1):
            u = iu / u_segs
            p = eval_fn(u, v)
            du = eval_fn(min(1.0, u + eps), v) - eval_fn(max(0.0, u - eps), v)
            dv = eval_fn(u, min(1.0, v + eps)) - eval_fn(u, max(0.0, v - eps))
            nrm = du.cross(dv)
            if nrm.length > 1e-8:
                nrm.normalize()
            else:
                nrm = Vector((0, 0, 1))
            row_o.append(bm.verts.new(p))
            row_i.append(bm.verts.new(p + nrm * (thickness * inward_sign)))
        grid_o.append(row_o)
        grid_i.append(row_i)

    for iv in range(v_segs):
        for iu in range(u_segs):
            bm.faces.new((grid_o[iv][iu], grid_o[iv][iu + 1], grid_o[iv + 1][iu + 1], grid_o[iv + 1][iu]))
            bm.faces.new((grid_i[iv][iu + 1], grid_i[iv][iu], grid_i[iv + 1][iu], grid_i[iv + 1][iu + 1]))

    for iv in range(v_segs):
        bm.faces.new((grid_i[iv][0], grid_o[iv][0], grid_o[iv + 1][0], grid_i[iv + 1][0]))
        bm.faces.new((grid_o[iv][-1], grid_i[iv][-1], grid_i[iv + 1][-1], grid_o[iv + 1][-1]))

    for iu in range(u_segs):
        bm.faces.new((grid_i[0][iu], grid_i[0][iu + 1], grid_o[0][iu + 1], grid_o[0][iu]))
        bm.faces.new((grid_o[-1][iu], grid_o[-1][iu + 1], grid_i[-1][iu + 1], grid_i[-1][iu]))

    return finish_mesh(name, bm, mat, col, smooth=True, bevel_width=bevel, bevel_segments=1, location=location, rotation=rotation)


def make_loft_tube(
    name: str,
    rings: list[tuple[Vector, float, float]],
    mat: bpy.types.Material,
    col: bpy.types.Collection,
    segments: int = 24,
    cap_ends: bool = True,
    smooth: bool = True,
    subsurf: int = 0,
) -> bpy.types.Object:
    bm = bmesh.new()
    ring_verts = []
    for center, rx, ry in rings:
        verts = []
        for i in range(segments):
            ang = 2.0 * math.pi * i / segments
            verts.append(bm.verts.new(Vector((center.x + rx * math.cos(ang), center.y + ry * math.sin(ang), center.z))))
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


def make_bellows(
    name: str,
    p_start: Vector,
    p_end: Vector,
    r_outer: float,
    r_inner: float,
    ribs: int,
    mat: bpy.types.Material,
    col: bpy.types.Collection,
    segments: int = 24,
) -> bpy.types.Object:
    """Create an accordion flex-joint bellows between two 3D points."""
    axis = (p_end - p_start)
    length = axis.length
    z_dir = axis.normalized()
    up_hint = Vector((0, 1, 0)) if abs(z_dir.y) < 0.9 else Vector((1, 0, 0))
    x_dir = up_hint.cross(z_dir).normalized()
    y_dir = z_dir.cross(x_dir).normalized()

    bm = bmesh.new()
    steps = ribs * 2 + 1
    ring_verts = []
    for s_i in range(steps):
        t = s_i / (steps - 1)
        c = p_start + z_dir * (length * t)
        r = r_inner if s_i % 2 == 0 else r_outer
        row = []
        for i in range(segments):
            ang = 2.0 * math.pi * i / segments
            pt = c + x_dir * (r * math.cos(ang)) + y_dir * (r * math.sin(ang))
            row.append(bm.verts.new(pt))
        ring_verts.append(row)

    for r_i in range(len(ring_verts) - 1):
        a = ring_verts[r_i]
        b = ring_verts[r_i + 1]
        for i in range(segments):
            ni = (i + 1) % segments
            bm.faces.new((a[i], a[ni], b[ni], b[i]))
    bm.faces.new(list(reversed(ring_verts[0])))
    bm.faces.new(ring_verts[-1])
    return finish_mesh(name, bm, mat, col, smooth=True)


def make_tube_curve(
    name: str,
    points: list[tuple[float, float, float]],
    radius: float,
    mat: bpy.types.Material,
    col: bpy.types.Collection,
    bevel_res: int = 8,
    taper_end: float = 1.0,
) -> bpy.types.Object:
    curve = bpy.data.curves.new(name=name + "_Curve", type="CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = radius
    curve.bevel_resolution = bevel_res
    spline = curve.splines.new("NURBS")
    spline.points.add(len(points) - 1)
    for idx, p in enumerate(points):
        spline.points[idx].co = (p[0], p[1], p[2], 1.0)
        if taper_end != 1.0:
            t = idx / max(1, len(points) - 1)
            spline.points[idx].radius = 1.0 - (1.0 - taper_end) * (t ** 1.4)
    spline.use_endpoint_u = True
    spline.resolution_u = 16

    obj = bpy.data.objects.new(name, curve)
    obj.data.materials.append(mat)
    link_obj(obj, col)

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.convert(target="MESH")
    set_smooth(obj, True)
    return obj


# ---------------------------------------------------------------------------
# Armature (Rest Pose: athletic grounded A-pose, Z-up, -Y forward)
# ---------------------------------------------------------------------------

def build_armature(col: bpy.types.Collection) -> bpy.types.Object:
    arm_data = bpy.data.armatures.new("Operative_Armature")
    arm_obj = bpy.data.objects.new("Operative_Rig", arm_data)
    link_obj(arm_obj, col)

    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    def add_bone(
        name: str,
        head: tuple[float, float, float],
        tail: tuple[float, float, float],
        parent: Optional[str] = None,
        connect: bool = False,
        roll: Optional[float] = None,
    ):
        b = eb.new(name)
        b.head = Vector(head)
        b.tail = Vector(tail)
        if parent:
            b.parent = eb[parent]
            b.use_connect = connect
        if roll is not None:
            b.roll = roll
        return b

    add_bone("Root", (0, 0, 0), (0, -0.25, 0))
    add_bone("Pelvis", (0, 0, 0.94), (0, 0, 1.08), "Root")
    add_bone("Spine_01", (0, 0, 1.08), (0, 0, 1.24), "Pelvis", True)
    add_bone("Chest", (0, 0, 1.24), (0, 0, 1.50), "Spine_01", True)
    add_bone("Neck", (0, 0.006, 1.50), (0, -0.004, 1.585), "Chest", True)
    add_bone("Head", (0, -0.004, 1.585), (0, -0.010, 1.83), "Neck", True)

    # Retractable helmet mechanical pivot bones — roll=0 so local X aligns cleanly with world X!
    add_bone("Helmet_Pivot", (0, 0.012, 1.662), (0, 0.140, 1.662), "Chest", roll=0.0)
    add_bone("Visor_Outer", (0, 0.012, 1.662), (0, 0.155, 1.720), "Chest", roll=0.0)
    add_bone("Visor_Inner", (0, 0.012, 1.662), (0, 0.150, 1.610), "Chest", roll=0.0)
    add_bone("Backpack", (0, 0.155, 1.35), (0, 0.30, 1.35), "Chest")

    for side, s in (("L", 1.0), ("R", -1.0)):
        add_bone(f"Clavicle.{side}", (s * 0.05, 0.0, 1.46), (s * 0.215, 0.008, 1.45), "Chest")
        add_bone(f"UpperArm.{side}", (s * 0.215, 0.008, 1.45), (s * 0.325, 0.02, 1.16), f"Clavicle.{side}", True)
        add_bone(f"Forearm.{side}", (s * 0.325, 0.02, 1.16), (s * 0.390, -0.02, 0.90), f"UpperArm.{side}", True)
        add_bone(f"Hand.{side}", (s * 0.390, -0.02, 0.90), (s * 0.410, -0.03, 0.79), f"Forearm.{side}", True)

    add_bone("Rifle_Attach", (-0.410, -0.03, 0.84), (-0.410, -0.35, 0.84), "Hand.R")

    # Athletic grounded stance (~0.32 m between ankle centers)
    for side, s in (("L", 1.0), ("R", -1.0)):
        add_bone(f"Thigh.{side}", (s * 0.118, 0.0, 0.93), (s * 0.145, -0.008, 0.51), "Pelvis")
        add_bone(f"Shin.{side}", (s * 0.145, -0.008, 0.51), (s * 0.160, 0.015, 0.11), f"Thigh.{side}", True)
        add_bone(f"Foot.{side}", (s * 0.160, 0.015, 0.11), (s * 0.160, -0.15, 0.03), f"Shin.{side}", True)
        add_bone(f"Toe.{side}", (s * 0.160, -0.15, 0.03), (s * 0.160, -0.23, 0.025), f"Foot.{side}", True)

    add_bone("Holster_R", (-0.230, -0.005, 0.76), (-0.255, -0.005, 0.62), "Thigh.R")

    bpy.ops.object.mode_set(mode="OBJECT")
    return arm_obj


# ---------------------------------------------------------------------------
# Parametric Sculpted Anatomical Head & Layered Short Hair
# ---------------------------------------------------------------------------

def _gauss(x: float, mu: float, sigma: float) -> float:
    return math.exp(-0.5 * ((x - mu) / sigma) ** 2)


def _gauss2(x: float, y: float, mx: float, my: float, sx: float, sy: float) -> float:
    return math.exp(-0.5 * (((x - mx) / sx) ** 2 + ((y - my) / sy) ** 2))


def build_head(arm: bpy.types.Object, mats: dict, col: bpy.types.Collection) -> None:
    # Neck seal (deep charcoal pressure collar) + anatomical skin upper neck
    neck_seal = make_loft_tube(
        "Neck_Seal",
        [
            (Vector((0, 0.006, 1.48)), 0.072, 0.074),
            (Vector((0, 0.003, 1.535)), 0.064, 0.066),
            (Vector((0, 0.002, 1.560)), 0.060, 0.062),
        ],
        mats["underlayer"],
        col,
        segments=28,
    )
    make_bone_parented(neck_seal, arm, "Neck")

    neck_skin = make_loft_tube(
        "Neck_Skin",
        [
            (Vector((0, 0.016, 1.540)), 0.047, 0.049),
            (Vector((0, 0.014, 1.585)), 0.045, 0.047),
            (Vector((0, 0.010, 1.612)), 0.044, 0.046),
        ],
        mats["skin"],
        col,
        segments=24,
        subsurf=1,
    )
    make_bone_parented(neck_skin, arm, "Neck")

    # High-density parametric sculpted head (integrated sockets, brow, nose, nostrils, lips, jaw!)
    bm = bmesh.new()
    u_segs = 44  # around azimuth
    v_segs = 32  # vertical latitude from chin to crown
    z_center = 1.698
    z_bottom = 1.576
    z_top = 1.822
    rx_base = 0.079
    ry_base = 0.098

    rings_v = []
    lip_face_indices = []
    for iv in range(v_segs + 1):
        t = iv / v_segs  # 0 bottom/chin, 1 crown
        theta = -0.5 * math.pi + math.pi * t
        ct = math.cos(theta)
        st = math.sin(theta)
        z = z_center + (0.122 if st > 0 else 0.120) * st

        # Anatomical silhouette envelope (tapered jaw, fuller cranium)
        jaw_taper = 1.0 - 0.16 * max(0.0, -st) ** 1.4
        width_bulge = 1.0 + 0.055 * _gauss(z, 1.725, 0.045) - 0.06 * _gauss(z, 1.615, 0.025)
        rx = rx_base * ct * jaw_taper * width_bulge
        ry = ry_base * ct * (0.98 + 0.05 * _gauss(z, 1.73, 0.04))

        row = []
        for iu in range(u_segs):
            phi = 2.0 * math.pi * iu / u_segs  # 0 = -Y (straight front face!)
            sp = math.sin(phi)
            cp = math.cos(phi)  # +1 = front (-Y), -1 = back (+Y)

            x = rx * sp
            y = -ry * cp

            # Slightly flatten sides of head / temples
            temple_flat = _gauss(abs(sp), 0.96, 0.18) * _gauss(z, 1.715, 0.055)
            x *= (1.0 - 0.06 * temple_flat)

            # Occiput fullness at back of skull
            if cp < 0:
                y -= 0.008 * (-cp) ** 1.5 * _gauss(z, 1.725, 0.055)

            # Front-face anatomical sculpting
            if cp > 0.15:
                # Angle from front midline (signed radians approx)
                ax = x  # ~ -0.075..+0.075
                front_w = min(1.0, (cp - 0.15) / 0.55)

                # Defined angular chin forward projection
                chin = 0.014 * _gauss2(ax, z, 0.0, 1.592, 0.024, 0.018)
                # Slightly defined jawline corner
                jaw_corner = 0.007 * (
                    _gauss2(ax, z, 0.048, 1.618, 0.020, 0.020)
                    + _gauss2(ax, z, -0.048, 1.618, 0.020, 0.020)
                )
                # Cheekbones
                cheek = 0.008 * (
                    _gauss2(ax, z, 0.043, 1.656, 0.018, 0.016)
                    + _gauss2(ax, z, -0.043, 1.656, 0.018, 0.016)
                )
                # Subtle hollow under cheekbones
                hollow = -0.0055 * (
                    _gauss2(ax, z, 0.040, 1.630, 0.018, 0.016)
                    + _gauss2(ax, z, -0.040, 1.630, 0.018, 0.016)
                )
                # Brow ridge & slight glabella dip
                brow = 0.0075 * _gauss(z, 1.703, 0.010) * _gauss(ax, 0.0, 0.048)
                glabella = -0.004 * _gauss2(ax, z, 0.0, 1.693, 0.010, 0.008)
                # Deep recessed orbital eye sockets!
                socket = -0.0135 * (
                    _gauss2(ax, z, 0.029, 1.678, 0.017, 0.0125)
                    + _gauss2(ax, z, -0.029, 1.678, 0.017, 0.0125)
                )
                # Integrated sculpted nose (sharper bridge -> tip -> nostril wings -> septum dip)
                nose_bridge = 0.023 * _gauss(ax, 0.0, 0.0072 + 0.003 * max(0.0, 1.688 - z) / 0.04) * (
                    _gauss(z, 1.668, 0.022)
                )
                nose_tip = 0.017 * _gauss2(ax, z, 0.0, 1.650, 0.0085, 0.0085)
                nostrils = 0.010 * (
                    _gauss2(ax, z, 0.0125, 1.646, 0.006, 0.0052)
                    + _gauss2(ax, z, -0.0125, 1.646, 0.006, 0.0052)
                )
                nostril_pits = -0.005 * (
                    _gauss2(ax, z, 0.009, 1.641, 0.0042, 0.0035)
                    + _gauss2(ax, z, -0.009, 1.641, 0.0042, 0.0035)
                )
                # Philtrum vertical groove
                philtrum = -0.0035 * _gauss2(ax, z, 0.0, 1.633, 0.0045, 0.0075)
                # Sculpted upper & lower lips + parting crease + chin dip
                up_lip = 0.0105 * _gauss2(ax, z, 0.0, 1.6235, 0.020, 0.0040)
                mouth_crease = -0.0105 * _gauss2(ax, z, 0.0, 1.618, 0.025, 0.0024)
                low_lip = 0.0110 * _gauss2(ax, z, 0.0, 1.612, 0.018, 0.0046)
                chin_crease = -0.0055 * _gauss2(ax, z, 0.0, 1.602, 0.022, 0.0045)

                dy = front_w * (
                    chin + cheek + hollow + brow + glabella + socket
                    + nose_bridge + nose_tip + nostrils + nostril_pits
                    + philtrum + up_lip + mouth_crease + low_lip + chin_crease
                )
                y -= dy  # push forward (-Y)
                x += math.copysign(1.0, ax) * jaw_corner * front_w

                # Gently bring jaw/underchin up slightly below z=1.595
                if z < 1.590:
                    z += 0.004 * (1.0 - _gauss(ax, 0.0, 0.028))

            row.append(bm.verts.new(Vector((x, y, z))))
        rings_v.append(row)

    for iv in range(v_segs):
        a = rings_v[iv]
        b = rings_v[iv + 1]
        for iu in range(u_segs):
            niu = (iu + 1) % u_segs
            bm.faces.new((a[iu], a[niu], b[niu], b[iu]))

    # Cap bottom & top poles
    bm.faces.new(list(reversed(rings_v[0])))
    bm.faces.new(rings_v[-1])

    head = finish_mesh(
        "Head_Sculpted",
        bm,
        mats["skin"],
        col,
        smooth=True,
        subsurf_levels=1,
    )
    make_bone_parented(head, arm, "Head")

    # Dynamically align lip & mouth-parting shader masks to the actual front mouth vertices
    mouth_verts = [v.co.y for v in head.data.vertices if abs(v.co.x) < 0.012 and 1.612 < v.co.z < 1.624]
    mouth_y = min(mouth_verts) if mouth_verts else -0.082
    print(f"MOUTH_Y_DETECTED={mouth_y:.4f} (samples={len(mouth_verts)})")
    for nname in ("Lip_Center", "Mouth_Part_Center"):
        node = mats["skin"].node_tree.nodes.get(nname)
        if node is not None:
            node.inputs[1].default_value = (0.0, mouth_y, 1.618)

    # Recessed eyeballs (sclera + iris + pupil) + hooded upper lashline & subtle lower lid + eyebrows
    for side, s in (("L", 1.0), ("R", -1.0)):
        ex, ey, ez = s * 0.029, -0.0835, 1.678

        bm_scl = bmesh.new()
        bmesh.ops.create_uvsphere(bm_scl, u_segments=20, v_segments=14, radius=0.0114)
        sclera = finish_mesh(f"Eye_Sclera.{side}", bm_scl, mats["eye_sclera"], col, location=(ex, ey, ez))
        make_bone_parented(sclera, arm, "Head")

        iris = make_cylinder(
            f"Eye_Iris.{side}",
            0.0063,
            0.003,
            mats["eye_iris"],
            col,
            location=(ex + s * 0.0004, ey - 0.0102, ez + 0.0002),
            rotation=(math.radians(90), 0, s * math.radians(-4)),
            segments=20,
            bevel=0.0008,
        )
        make_bone_parented(iris, arm, "Head")

        pupil = make_cylinder(
            f"Eye_Pupil.{side}",
            0.0032,
            0.0025,
            mats["eye_pupil"],
            col,
            location=(ex + s * 0.0004, ey - 0.0112, ez + 0.0002),
            rotation=(math.radians(90), 0, s * math.radians(-4)),
            segments=16,
            bevel=0.0004,
        )
        make_bone_parented(pupil, arm, "Head")

        # Confident hooded upper lashline hugging upper eyeball tightly
        lid_u = make_tube_curve(
            f"Eyelid_Upper.{side}",
            [
                (ex - s * 0.012, ey - 0.003, ez + 0.0005),
                (ex - s * 0.005, ey - 0.0114, ez + 0.0046),
                (ex + s * 0.005, ey - 0.0114, ez + 0.0045),
                (ex + s * 0.012, ey - 0.003, ez + 0.0004),
            ],
            0.0024,
            mats["lash"],
            col,
            bevel_res=6,
            taper_end=0.70,
        )
        make_bone_parented(lid_u, arm, "Head")

        # Subtle lower skin eyelid rim (tucked snugly to eliminate eye-bag ridge)
        lid_l = make_tube_curve(
            f"Eyelid_Lower.{side}",
            [
                (ex - s * 0.011, ey - 0.001, ez - 0.001),
                (ex - s * 0.004, ey - 0.0082, ez - 0.0050),
                (ex + s * 0.005, ey - 0.0082, ez - 0.0048),
                (ex + s * 0.011, ey - 0.001, ez - 0.001),
            ],
            0.0011,
            mats["skin"],
            col,
            bevel_res=6,
            taper_end=0.72,
        )
        make_bone_parented(lid_l, arm, "Head")

        # Tapered curved eyebrow arch hugging the brow ridge cleanly
        eb = make_tube_curve(
            f"Eyebrow.{side}",
            [
                (s * 0.013, -0.0955, 1.693),
                (s * 0.025, -0.0972, 1.697),
                (s * 0.038, -0.0930, 1.696),
                (s * 0.048, -0.0850, 1.692),
            ],
            0.0044,
            mats["hair"],
            col,
            bevel_res=6,
            taper_end=0.42,
        )
        make_bone_parented(eb, arm, "Head")

        # Contoured anatomical ear (helix rim + inner lobe)
        ear_rim = make_tube_curve(
            f"Ear_Helix.{side}",
            [
                (s * 0.075, -0.002, 1.644),
                (s * 0.083, 0.004, 1.658),
                (s * 0.085, 0.010, 1.682),
                (s * 0.079, 0.008, 1.698),
                (s * 0.072, -0.002, 1.690),
            ],
            0.0065,
            mats["skin"],
            col,
            bevel_res=6,
        )
        make_bone_parented(ear_rim, arm, "Head")

        ear_concha = make_beveled_box(
            f"Ear_Concha.{side}",
            (0.010, 0.022, 0.038),
            mats["skin"],
            col,
            location=(s * 0.076, 0.005, 1.670),
            rotation=(0, s * math.radians(10), 0),
            bevel=0.004,
        )
        make_bone_parented(ear_concha, arm, "Head")

    # Fitted dark scalp cap hugging cranium cleanly (smoothly tapered hairline!)
    scalp_rings = [
        (Vector((0, 0.018, 1.686)), 0.077, 0.084),
        (Vector((0, 0.010, 1.720)), 0.082, 0.098),
        (Vector((0, 0.004, 1.758)), 0.081, 0.100),
        (Vector((0, 0.006, 1.792)), 0.071, 0.088),
        (Vector((0, 0.008, 1.816)), 0.044, 0.056),
    ]
    scalp = make_loft_tube("Hair_ScalpCap", scalp_rings, mats["hair"], col, segments=28, subsurf=1)
    make_bone_parented(scalp, arm, "Head")

    # 34 layered, tapered, curved hair strands hugging skull contour cleanly (zero floating fringe!)
    strand_idx = 0
    for row in range(14):
        frac = row / 13.0
        y_base = -0.050 + frac * 0.122
        z_crown = 1.812 - 0.020 * ((y_base - 0.006) / 0.08) ** 2
        r_strand = 0.0115 if frac < 0.65 else 0.0105
        pts = [
            (-0.028, y_base, z_crown - 0.005),
            (0.010, y_base - 0.014 * (1.0 - frac), z_crown + 0.008 - 0.006 * frac),
            (0.048, y_base - 0.016 * (1.0 - frac), z_crown - 0.010 - 0.008 * frac),
            (0.070, y_base - 0.008 * (1.0 - frac), z_crown - 0.048 - 0.016 * frac),
        ]
        st = make_tube_curve(f"Hair_Top_{strand_idx:02d}", pts, r_strand, mats["hair"], col, bevel_res=5, taper_end=0.45)
        make_bone_parented(st, arm, "Head")
        strand_idx += 1

    # Right-side (-X) swept back strands hugging temple cleanly
    for row in range(9):
        frac = row / 8.0
        y_base = -0.044 + frac * 0.112
        z_crown = 1.808 - 0.018 * ((y_base - 0.006) / 0.08) ** 2
        pts = [
            (-0.024, y_base, z_crown - 0.006),
            (-0.054, y_base + 0.004, z_crown - 0.016),
            (-0.074, y_base + 0.016, z_crown - 0.050),
            (-0.078, y_base + 0.026, z_crown - 0.086),
        ]
        st = make_tube_curve(f"Hair_SideR_{strand_idx:02d}", pts, 0.0105, mats["hair"], col, bevel_res=5, taper_end=0.42)
        make_bone_parented(st, arm, "Head")
        strand_idx += 1

    # Short tapered back nape & temple fade strands
    for i in range(11):
        ang = math.radians(115 + i * 13)  # wrap around back (+Y)
        ca, sa = math.cos(ang), math.sin(ang)
        pts = [
            (0.078 * sa, -0.092 * ca, 1.735),
            (0.080 * sa, -0.095 * ca + 0.006, 1.695),
            (0.072 * sa, -0.085 * ca + 0.008, 1.648),
        ]
        st = make_tube_curve(f"Hair_Nape_{strand_idx:02d}", pts, 0.0115, mats["hair"], col, bevel_res=5, taper_end=0.38)
        make_bone_parented(st, arm, "Head")
        strand_idx += 1


# ---------------------------------------------------------------------------
# Torso, Underlayer, Contoured Curved Armor, Utility Belt & Backpack
# ---------------------------------------------------------------------------

def build_torso_and_armor(
    arm: bpy.types.Object,
    mats: dict,
    col_under: bpy.types.Collection,
    col_armor: bpy.types.Collection,
) -> None:
    # Continuous deep charcoal ribbed pressure suit underlayer (athletic V-taper, zero gaps)
    pelvis = make_loft_tube(
        "Pelvis_Under",
        [
            (Vector((0, 0.0, 0.85)), 0.156, 0.106),
            (Vector((0, 0.0, 0.96)), 0.172, 0.118),
            (Vector((0, 0.0, 1.10)), 0.152, 0.110),
        ],
        mats["underlayer"],
        col_under,
        segments=32,
        subsurf=1,
    )
    make_bone_parented(pelvis, arm, "Pelvis")

    spine = make_loft_tube(
        "Spine_Under",
        [
            (Vector((0, 0.0, 1.02)), 0.154, 0.110),
            (Vector((0, 0.0, 1.15)), 0.150, 0.108),
            (Vector((0, 0.0, 1.29)), 0.176, 0.122),
        ],
        mats["underlayer"],
        col_under,
        segments=32,
        subsurf=1,
    )
    make_bone_parented(spine, arm, "Spine_01")

    chest_u = make_loft_tube(
        "Chest_Under",
        [
            (Vector((0, 0.0, 1.20)), 0.168, 0.120),
            (Vector((0, -0.004, 1.35)), 0.204, 0.136),
            (Vector((0, 0.004, 1.45)), 0.198, 0.126),
            (Vector((0, 0.008, 1.52)), 0.122, 0.098),
        ],
        mats["underlayer"],
        col_under,
        segments=32,
        subsurf=1,
    )
    make_bone_parented(chest_u, arm, "Chest")

    # Side waist flex bellows
    for side, s in (("L", 1.0), ("R", -1.0)):
        wb = make_bellows(
            f"Waist_Bellows.{side}",
            Vector((s * 0.132, 0.0, 1.09)),
            Vector((s * 0.145, 0.0, 1.22)),
            0.046,
            0.038,
            5,
            mats["underlayer_seam"],
            col_under,
            segments=18,
        )
        make_bone_parented(wb, arm, "Spine_01")

    # Double-curved sculpted front Ivory Chest Cuirass
    def chest_shell_fn(u: float, v: float) -> Vector:
        ang = math.radians(-58 + u * 116)  # wraps smoothly front (-Y)
        z = 1.255 + v * 0.205
        taper = 0.86 + 0.20 * math.sin(v * math.pi * 0.72)
        rx = 0.202 * taper
        ry = 0.148 * (0.94 + 0.12 * math.sin(v * math.pi * 0.85))
        # Subtle pectoral ridge & central sternum crease
        pect = 0.012 * _gauss(v, 0.56, 0.24) * (1.0 - _gauss(u, 0.5, 0.12))
        x = rx * math.sin(ang)
        y = -(ry + pect) * math.cos(ang) - 0.006
        return Vector((x, y, z))

    chest_shell = make_curved_shell("Armor_Chest_Cuirass", chest_shell_fn, 0.018, mats["ivory"], col_armor, u_segs=28, v_segs=14, bevel=0.003)
    make_bone_parented(chest_shell, arm, "Chest")

    # Angled recessed slate sternum rig + copper telemetry pins + amber bar
    sternum = make_profile_extrude(
        "Armor_Chest_Sternum",
        [(-0.046, 0.068), (0.046, 0.068), (0.062, 0.015), (0.036, -0.068), (-0.036, -0.068), (-0.062, 0.015)],
        0.028,
        mats["slate"],
        col_armor,
        plane="XZ",
        location=(0, -0.156, 1.362),
        rotation=(math.radians(8), 0, 0),
        bevel=0.005,
    )
    make_bone_parented(sternum, arm, "Chest")

    # Tiny recessed telemetry light bar
    c_led = make_beveled_box(
        "Armor_Chest_LED",
        (0.056, 0.010, 0.007),
        mats["amber"],
        col_armor,
        location=(0.0, -0.172, 1.384),
        rotation=(math.radians(8), 0, 0),
        bevel=0.0015,
    )
    make_bone_parented(c_led, arm, "Chest")

    # Clavicle harness yoke straps, titanium clasps, copper pins & hex bolts
    for side, s in (("L", 1.0), ("R", -1.0)):
        strap = make_curved_shell(
            f"Armor_ShoulderYoke.{side}",
            lambda u, v, s=s: Vector((
                s * (0.095 + (u if s > 0 else 1.0 - u) * 0.088),
                -0.118 + v * 0.240,
                1.448 + 0.042 * math.sin(v * math.pi) - 0.028 * (u if s > 0 else 1.0 - u),
            )),
            0.020,
            mats["ivory_warm"],
            col_armor,
            u_segs=8,
            v_segs=14,
            bevel=0.0025,
            inward_sign=-1.0,
        )
        make_bone_parented(strap, arm, "Chest")

        clasp = make_beveled_box(
            f"Armor_ChestLatch.{side}",
            (0.042, 0.024, 0.048),
            mats["titanium"],
            col_armor,
            location=(s * 0.112, -0.145, 1.432),
            rotation=(math.radians(-14), 0, 0),
            bevel=0.004,
        )
        make_bone_parented(clasp, arm, "Chest")

        pin = make_cylinder(
            f"Armor_CopperPin.{side}",
            0.0065,
            0.014,
            mats["copper"],
            col_armor,
            location=(s * 0.112, -0.156, 1.432),
            rotation=(math.radians(90), 0, 0),
        )
        make_bone_parented(pin, arm, "Chest")

        bolt = make_bolt_head(
            f"Armor_ChestBolt.{side}",
            0.007,
            0.008,
            mats["titanium"],
            col_armor,
            location=(s * 0.142, -0.128, 1.312),
            rotation=(math.radians(78), 0, s * math.radians(-24)),
        )
        make_bone_parented(bolt, arm, "Chest")

    # Segmented curved V-tapered abdomen plates
    for idx, (z0, z1, width_deg, mkey) in enumerate((
        (1.192, 1.258, 44, "slate"),
        (1.116, 1.184, 38, "ivory_warm"),
    )):
        ab = make_curved_shell(
            f"Armor_Ab_{idx}",
            lambda u, v, z0=z0, z1=z1, wd=width_deg: Vector((
                (0.160 + 0.012 * v) * math.sin(math.radians(-wd + u * 2 * wd)),
                -(0.122 + 0.008 * v) * math.cos(math.radians(-wd + u * 2 * wd)) - 0.008,
                z0 + (z1 - z0) * v,
            )),
            0.015,
            mats[mkey],
            col_armor,
            u_segs=18,
            v_segs=5,
            bevel=0.0025,
        )
        make_bone_parented(ab, arm, "Spine_01")

    # Back armor shell beneath life-support pack
    back_shell = make_curved_shell(
        "Armor_Back_Plate",
        lambda u, v: Vector((
            0.188 * math.sin(math.radians(126 + u * 108)),
            -0.132 * math.cos(math.radians(126 + u * 108)) + 0.012,
            1.245 + v * 0.225,
        )),
        0.016,
        mats["slate"],
        col_armor,
        u_segs=20,
        v_segs=10,
        bevel=0.003,
    )
    make_bone_parented(back_shell, arm, "Chest")

    # Tactical Utility Belt & Pouches
    belt = make_loft_tube(
        "Belt_Main",
        [
            (Vector((0, 0, 1.008)), 0.176, 0.126),
            (Vector((0, 0, 1.060)), 0.174, 0.124),
        ],
        mats["underlayer_seam"],
        col_armor,
        segments=32,
    )
    make_bone_parented(belt, arm, "Pelvis")

    buckle = make_profile_extrude(
        "Belt_Buckle",
        [(-0.044, 0.025), (0.044, 0.025), (0.036, -0.025), (-0.036, -0.025)],
        0.024,
        mats["titanium"],
        col_armor,
        plane="XZ",
        location=(0, -0.132, 1.034),
        bevel=0.004,
    )
    make_bone_parented(buckle, arm, "Pelvis")

    # Pelvic armor front codpiece plate + harness straps
    cod = make_profile_extrude(
        "Armor_Pelvis_Front",
        [(-0.058, 0.062), (0.058, 0.062), (0.042, -0.062), (-0.042, -0.062)],
        0.024,
        mats["slate"],
        col_armor,
        plane="XZ",
        location=(0, -0.120, 0.945),
        rotation=(math.radians(-10), 0, 0),
        bevel=0.005,
    )
    make_bone_parented(cod, arm, "Pelvis")

    for side, s in (("L", 1.0), ("R", -1.0)):
        pouch = make_beveled_box(
            f"Belt_Pouch.{side}",
            (0.054, 0.088, 0.078),
            mats["slate"],
            col_armor,
            location=(s * 0.180, -0.018, 1.032),
            bevel=0.009,
        )
        make_bone_parented(pouch, arm, "Pelvis")
        flap = make_beveled_box(
            f"Belt_PouchFlap.{side}",
            (0.058, 0.092, 0.028),
            mats["ivory_warm"],
            col_armor,
            location=(s * 0.182, -0.018, 1.062),
            bevel=0.005,
        )
        make_bone_parented(flap, arm, "Pelvis")

        # Diagonal leg harness strap
        hs = make_tube_curve(
            f"Harness_Strap.{side}",
            [
                (s * 0.070, -0.122, 1.015),
                (s * 0.125, -0.105, 0.935),
                (s * 0.165, -0.022, 0.895),
            ],
            0.009,
            mats["underlayer_seam"],
            col_armor,
        )
        make_bone_parented(hs, arm, "Pelvis")

    # Compact chamfered Life-Support Backpack
    pack_profile = [
        (-0.02, 0.145),
        (0.088, 0.125),
        (0.115, 0.045),
        (0.106, -0.115),
        (0.068, -0.155),
        (-0.02, -0.155),
    ]
    pack_main = make_profile_extrude(
        "Backpack_Main",
        pack_profile,
        0.245,
        mats["ivory"],
        col_armor,
        plane="YZ",
        location=(0, 0.165, 1.352),
        bevel=0.014,
        bevel_segments=3,
    )
    make_bone_parented(pack_main, arm, "Backpack")

    pack_core = make_beveled_box(
        "Backpack_Core",
        (0.150, 0.046, 0.215),
        mats["slate"],
        col_armor,
        location=(0, 0.268, 1.350),
        bevel=0.008,
    )
    make_bone_parented(pack_core, arm, "Backpack")

    # Recessed cooling louver ribs on backpack
    for r_i in range(4):
        rib = make_beveled_box(
            f"Backpack_Vent_{r_i}",
            (0.108, 0.016, 0.010),
            mats["gunmetal"],
            col_armor,
            location=(0, 0.292, 1.292 + r_i * 0.026),
            bevel=0.002,
        )
        make_bone_parented(rib, arm, "Backpack")

    pack_led = make_beveled_box(
        "Backpack_LED",
        (0.078, 0.010, 0.009),
        mats["amber"],
        col_armor,
        location=(0, 0.292, 1.430),
        bevel=0.002,
    )
    make_bone_parented(pack_led, arm, "Backpack")

    for side, s in (("L", 1.0), ("R", -1.0)):
        thruster = make_cylinder(
            f"Backpack_Thruster.{side}",
            0.026,
            0.072,
            mats["gunmetal"],
            col_armor,
            location=(s * 0.088, 0.238, 1.488),
            rotation=(math.radians(-18), s * math.radians(10), 0),
            radius2=0.018,
        )
        make_bone_parented(thruster, arm, "Backpack")

        hose = make_tube_curve(
            f"Backpack_Hose.{side}",
            [
                (s * 0.095, 0.190, 1.225),
                (s * 0.172, 0.160, 1.190),
                (s * 0.184, 0.072, 1.192),
                (s * 0.156, 0.012, 1.220),
            ],
            0.011,
            mats["copper"] if side == "R" else mats["gunmetal"],
            col_armor,
        )
        make_bone_parented(hose, arm, "Backpack")


# ---------------------------------------------------------------------------
# Sleek Angled Retractable Helmet (Low-Profile Tracks + Bubble Visor Dome)
# ---------------------------------------------------------------------------

def build_retractable_helmet(arm: bpy.types.Object, mats: dict, col: bpy.types.Collection) -> None:
    tilt = math.radians(10)  # tilted subtly forward at clavicles
    ring_loc = (0.0, 0.002, 1.515)

    # Low-profile brushed titanium & slate rotary neck ring
    ring_outer = make_cylinder(
        "Helmet_NeckRing_Outer",
        0.132,
        0.042,
        mats["titanium"],
        col,
        location=ring_loc,
        rotation=(tilt, 0, 0),
        segments=40,
        bevel=0.004,
    )
    make_bone_parented(ring_outer, arm, "Chest")

    ring_slate = make_cylinder(
        "Helmet_NeckRing_Slate",
        0.140,
        0.024,
        mats["slate"],
        col,
        location=(0.0, 0.005, 1.498),
        rotation=(tilt, 0, 0),
        segments=40,
        bevel=0.003,
    )
    make_bone_parented(ring_slate, arm, "Chest")

    ring_seal = make_cylinder(
        "Helmet_NeckRing_Seal",
        0.112,
        0.050,
        mats["rubber"],
        col,
        location=(0.0, 0.002, 1.518),
        rotation=(tilt, 0, 0),
        segments=40,
        bevel=0.004,
    )
    make_bone_parented(ring_seal, arm, "Chest")

    # Tiny lock latches & subtle amber front indicator bars on neck ring
    for i in range(6):
        ang = math.radians(i * 60 + 30)
        latch = make_beveled_box(
            f"Helmet_CollarLatch_{i}",
            (0.018, 0.012, 0.020),
            mats["gunmetal"],
            col,
            location=(0.137 * math.sin(ang), 0.002 - 0.137 * math.cos(ang), 1.510),
            rotation=(tilt, 0, ang),
            bevel=0.002,
        )
        make_bone_parented(latch, arm, "Chest")

    for side, s in (("L", 1.0), ("R", -1.0)):
        c_led = make_beveled_box(
            f"Helmet_CollarLED.{side}",
            (0.020, 0.007, 0.005),
            mats["amber"],
            col,
            location=(s * 0.068, -0.132, 1.500),
            rotation=(tilt, 0, s * math.radians(28)),
            bevel=0.001,
        )
        make_bone_parented(c_led, arm, "Chest")

        # Low-profile curved rear-side track arms hugging collar rim behind the ears (NO tall goalposts!)
        track = make_tube_curve(
            f"Helmet_TrackArm.{side}",
            [
                (s * 0.122, 0.048, 1.528),
                (s * 0.130, 0.056, 1.588),
                (s * 0.124, 0.028, 1.652),
            ],
            0.013,
            mats["slate"],
            col,
            bevel_res=6,
        )
        make_bone_parented(track, arm, "Chest")

        hub = make_cylinder(
            f"Helmet_PivotHub.{side}",
            0.021,
            0.018,
            mats["titanium"],
            col,
            location=(s * 0.124, 0.024, 1.658),
            rotation=(0, math.radians(90), 0),
        )
        make_bone_parented(hub, arm, "Chest")

    # Pivot center matching bone heads
    pc = Vector((0.0, 0.012, 1.662))

    # 1) Retracted ivory occipital clamshell hood cradling the back of the head
    def hood_fn(u: float, v: float) -> Vector:
        # u: azimuth across rear (+Y), v: bottom-rear neck -> upper crown
        az = math.radians(-78 + u * 156)  # +Y back center = 0°
        el = math.radians(-42 + v * 116)
        rx, ry, rz = 0.126, 0.134, 0.140
        x = rx * math.cos(el) * math.sin(az)
        y = ry * math.cos(el) * math.cos(az)
        z = rz * math.sin(el)
        return pc + Vector((x, y, z))

    hood = make_curved_shell("Helmet_OccipitalShell", hood_fn, 0.014, mats["ivory"], col, u_segs=26, v_segs=14, bevel=0.0025, inward_sign=-1.0)
    make_bone_parented(hood, arm, "Helmet_Pivot")

    # Slate reinforcing spine ridge along back of hood
    hood_trim = make_curved_shell(
        "Helmet_OccipitalTrim",
        lambda u, v: pc + Vector((
            0.132 * math.cos(math.radians(-30 + v * 106)) * math.sin(math.radians(-28 + u * 56)),
            0.140 * math.cos(math.radians(-30 + v * 106)) * math.cos(math.radians(-28 + u * 56)),
            0.146 * math.sin(math.radians(-30 + v * 106)),
        )),
        0.009,
        mats["slate"],
        col,
        u_segs=10,
        v_segs=12,
        bevel=0.002,
        inward_sign=-1.0,
    )
    make_bone_parented(hood_trim, arm, "Helmet_Pivot")

    # 2) Retracted double-curved clear smoked-polycarbonate bubble visor tucked behind crown
    def visor_fn(u: float, v: float) -> Vector:
        az = math.radians(-86 + u * 172)
        el = math.radians(-30 + v * 112)
        rx, ry, rz = 0.120, 0.126, 0.132
        x = rx * math.cos(el) * math.sin(az)
        y = ry * math.cos(el) * math.cos(az)
        z = rz * math.sin(el)
        return pc + Vector((x, y, z))

    visor = make_curved_shell("Helmet_BubbleVisor", visor_fn, 0.0045, mats["visor"], col, u_segs=30, v_segs=14, bevel=0.001, inward_sign=-1.0)
    make_bone_parented(visor, arm, "Visor_Outer")

    # Thin brushed-titanium visor seal arch on front edge of visor
    visor_lip = make_curved_shell(
        "Helmet_VisorArch",
        lambda u, v: pc + Vector((
            0.122 * math.cos(math.radians(-32 + v * 8)) * math.sin(math.radians(-88 + u * 176)),
            0.128 * math.cos(math.radians(-32 + v * 8)) * math.cos(math.radians(-88 + u * 176)),
            0.134 * math.sin(math.radians(-32 + v * 8)),
        )),
        0.008,
        mats["titanium"],
        col,
        u_segs=28,
        v_segs=3,
        bevel=0.0015,
        inward_sign=-1.0,
    )
    make_bone_parented(visor_lip, arm, "Visor_Outer")

    # 3) Lower retracting chin-guard arc (tucked inside rear hood collar, swings under chin when closed)
    def chin_fn(u: float, v: float) -> Vector:
        az = math.radians(-82 + u * 164)
        el = math.radians(-58 + v * 32)
        rx, ry, rz = 0.118, 0.124, 0.130
        x = rx * math.cos(el) * math.sin(az)
        y = ry * math.cos(el) * math.cos(az)
        z = rz * math.sin(el)
        return pc + Vector((x, y, z))

    chin_arc = make_curved_shell("Helmet_ChinGuard", chin_fn, 0.011, mats["slate"], col, u_segs=24, v_segs=6, bevel=0.002, inward_sign=-1.0)
    make_bone_parented(chin_arc, arm, "Visor_Inner")


# ---------------------------------------------------------------------------
# Limbs: Contoured Curved Armor, Flex Bellows, Articulated Gloved Hands & Boots
# ---------------------------------------------------------------------------

def build_limbs(
    arm: bpy.types.Object,
    mats: dict,
    col_under: bpy.types.Collection,
    col_armor: bpy.types.Collection,
) -> None:
    for side, s in (("L", 1.0), ("R", -1.0)):
        # --- ARMS ---
        sh = Vector((s * 0.215, 0.008, 1.45))
        el = Vector((s * 0.325, 0.020, 1.16))
        wr = Vector((s * 0.390, -0.020, 0.90))

        ua = make_loft_tube(
            f"UpperArm_Under.{side}",
            [
                (sh, 0.070, 0.074),
                (sh.lerp(el, 0.35), 0.062, 0.066),
                (sh.lerp(el, 0.72), 0.056, 0.060),
                (el, 0.050, 0.054),
            ],
            mats["underlayer"],
            col_under,
            segments=24,
        )
        make_bone_parented(ua, arm, f"UpperArm.{side}")

        # Curved spherical-cap Pauldron hugging deltoid and clavicle seam cleanly
        def pld_fn(u: float, v: float, sh=sh, s=s) -> Vector:
            az = math.radians(-70 + u * 140)
            el_a = math.radians(-26 + v * 106)
            r = 0.096
            x = sh.x - s * 0.006 + s * (r * math.cos(el_a) * math.cos(az))
            y = sh.y + r * math.cos(el_a) * math.sin(az) * 1.06
            z = sh.z - 0.020 + r * math.sin(el_a) * 0.94
            return Vector((x, y, z))

        pauldron = make_curved_shell(
            f"Armor_Pauldron.{side}",
            pld_fn,
            0.015,
            mats["ivory"],
            col_armor,
            u_segs=18,
            v_segs=10,
            bevel=0.0025,
            inward_sign=-1.0 if s > 0 else 1.0,
        )
        make_bone_parented(pauldron, arm, f"UpperArm.{side}")

        p_trim = make_curved_shell(
            f"Armor_PauldronTrim.{side}",
            lambda u, v, sh=sh, s=s: Vector((
                sh.x - s * 0.006 + s * (0.100 * math.cos(math.radians(-28 + v * 12)) * math.cos(math.radians(-68 + u * 136))),
                sh.y + 0.106 * math.cos(math.radians(-28 + v * 12)) * math.sin(math.radians(-68 + u * 136)),
                sh.z - 0.020 + 0.094 * math.sin(math.radians(-28 + v * 12)),
            )),
            0.010,
            mats["slate"],
            col_armor,
            u_segs=16,
            v_segs=3,
            bevel=0.002,
            inward_sign=-1.0 if s > 0 else 1.0,
        )
        make_bone_parented(p_trim, arm, f"UpperArm.{side}")

        # Dark shoulder joint cup prevents hollow gap during forward arm poses
        bm_sc = bmesh.new()
        bmesh.ops.create_uvsphere(bm_sc, u_segments=20, v_segments=14, radius=0.072)
        scup = finish_mesh(f"Shoulder_JointCup.{side}", bm_sc, mats["underlayer_seam"], col_under, location=(sh.x, sh.y, sh.z))
        make_bone_parented(scup, arm, f"Clavicle.{side}")

        p_led = make_beveled_box(
            f"Armor_PauldronLED.{side}",
            (0.008, 0.036, 0.006),
            mats["amber"],
            col_armor,
            location=(sh.x + s * 0.088, sh.y - 0.014, sh.z - 0.032),
            rotation=(0, s * math.radians(-16), 0),
            bevel=0.0015,
        )
        make_bone_parented(p_led, arm, f"UpperArm.{side}")

        # Elbow accordion flex bellows + slate cap
        elb_b = make_bellows(
            f"Elbow_Bellows.{side}",
            sh.lerp(el, 0.86),
            el.lerp(wr, 0.16),
            0.055,
            0.047,
            4,
            mats["underlayer_seam"],
            col_under,
            segments=20,
        )
        make_bone_parented(elb_b, arm, f"Forearm.{side}")

        elb_pad = make_profile_extrude(
            f"Armor_Elbow.{side}",
            [(-0.034, 0.036), (0.034, 0.036), (0.042, 0.0), (0.028, -0.036), (-0.028, -0.036), (-0.042, 0.0)],
            0.030,
            mats["slate"],
            col_armor,
            plane="XZ",
            location=(el.x + s * 0.018, el.y + 0.036, el.z),
            rotation=(0, s * math.radians(-18), 0),
            bevel=0.006,
        )
        make_bone_parented(elb_pad, arm, f"Forearm.{side}")

        # Forearm underlayer
        fa = make_loft_tube(
            f"Forearm_Under.{side}",
            [
                (el, 0.052, 0.054),
                (el.lerp(wr, 0.5), 0.047, 0.050),
                (wr, 0.038, 0.041),
            ],
            mats["underlayer"],
            col_under,
            segments=22,
        )
        make_bone_parented(fa, arm, f"Forearm.{side}")

        # Curved wrap-around Forearm Vambrace shell
        def vam_fn(u: float, v: float, el=el, wr=wr, s=s) -> Vector:
            p = el.lerp(wr, 0.18 + v * 0.70)
            r = 0.058 - 0.010 * v
            az = math.radians(-92 + u * 184)
            return Vector((
                p.x + s * (0.006 + r * math.cos(az)),
                p.y + r * math.sin(az) * 1.04,
                p.z,
            ))

        vam = make_curved_shell(
            f"Armor_Forearm.{side}",
            vam_fn,
            0.012,
            mats["ivory"],
            col_armor,
            u_segs=16,
            v_segs=8,
            bevel=0.002,
            inward_sign=-1.0 if s > 0 else 1.0,
        )
        make_bone_parented(vam, arm, f"Forearm.{side}")

        # Rotary brushed-titanium wrist seal ring + copper accent ring
        wring = make_cylinder(
            f"Wrist_Ring.{side}",
            0.044,
            0.022,
            mats["titanium"],
            col_armor,
            location=(wr.x, wr.y, wr.z + 0.010),
            rotation=(math.radians(8), s * math.radians(-14), 0),
        )
        make_bone_parented(wring, arm, f"Forearm.{side}")

        cring = make_cylinder(
            f"Wrist_CopperRing.{side}",
            0.045,
            0.005,
            mats["copper"],
            col_armor,
            location=(wr.x, wr.y, wr.z + 0.022),
            rotation=(math.radians(8), s * math.radians(-14), 0),
        )
        make_bone_parented(cring, arm, f"Forearm.{side}")

        # Articulated gloved hand: palm, dorsal knuckle armor, 4 curled fingers, opposable thumb
        palm = make_beveled_box(
            f"Glove_Palm.{side}",
            (0.036, 0.076, 0.078),
            mats["underlayer"],
            col_under,
            location=(wr.x + s * 0.008, wr.y - 0.002, wr.z - 0.042),
            rotation=(math.radians(6), s * math.radians(-12), 0),
            bevel=0.011,
        )
        make_bone_parented(palm, arm, f"Hand.{side}")

        knuckle = make_beveled_box(
            f"Glove_Knuckle.{side}",
            (0.016, 0.072, 0.040),
            mats["ivory_warm"],
            col_armor,
            location=(wr.x + s * 0.027, wr.y - 0.002, wr.z - 0.040),
            rotation=(math.radians(6), s * math.radians(-12), 0),
            bevel=0.006,
        )
        make_bone_parented(knuckle, arm, f"Hand.{side}")

        for f_i in range(4):
            fy = wr.y - 0.028 + f_i * 0.0185
            flen = 0.056 if f_i in (1, 2) else 0.048
            # Curl inward around weapon grip
            finger = make_tube_curve(
                f"Glove_Finger.{side}_{f_i}",
                [
                    (wr.x + s * 0.012, fy, wr.z - 0.074),
                    (wr.x + s * 0.002, fy, wr.z - 0.074 - flen * 0.55),
                    (wr.x - s * 0.024, fy, wr.z - 0.074 - flen * 0.72),
                ],
                0.0088,
                mats["slate"] if f_i == 0 else mats["underlayer_seam"],
                col_under,
                bevel_res=5,
                taper_end=0.80,
            )
            make_bone_parented(finger, arm, f"Hand.{side}")

        thumb = make_tube_curve(
            f"Glove_Thumb.{side}",
            [
                (wr.x - s * 0.008, wr.y - 0.036, wr.z - 0.042),
                (wr.x - s * 0.020, wr.y - 0.056, wr.z - 0.068),
                (wr.x - s * 0.030, wr.y - 0.050, wr.z - 0.088),
            ],
            0.010,
            mats["underlayer_seam"],
            col_under,
            bevel_res=5,
            taper_end=0.82,
        )
        make_bone_parented(thumb, arm, f"Hand.{side}")

        # --- LEGS ---
        hp = Vector((s * 0.118, 0.0, 0.93))
        kn = Vector((s * 0.145, -0.008, 0.51))
        an = Vector((s * 0.160, 0.015, 0.11))

        thigh_u = make_loft_tube(
            f"Thigh_Under.{side}",
            [
                (hp, 0.092, 0.094),
                (hp.lerp(kn, 0.45), 0.084, 0.088),
                (kn, 0.068, 0.072),
            ],
            mats["underlayer"],
            col_under,
            segments=28,
        )
        make_bone_parented(thigh_u, arm, f"Thigh.{side}")

        # Curved wrap-around Ivory Thigh Cuisse (clean clearance for right thigh holster!)
        def cuisse_fn(u: float, v: float, hp=hp, kn=kn, s=s) -> Vector:
            p = hp.lerp(kn, 0.16 + v * 0.66)
            az_deg = -46 + u * 82 if s > 0 else -36 + u * 82
            az = math.radians(az_deg)
            rx = 0.098 - 0.016 * v
            ry = 0.104 - 0.014 * v
            return Vector((
                p.x + rx * math.sin(az),
                p.y - ry * math.cos(az),
                p.z,
            ))

        cuisse = make_curved_shell(
            f"Armor_Thigh.{side}",
            cuisse_fn,
            0.015,
            mats["ivory"],
            col_armor,
            u_segs=16,
            v_segs=10,
            bevel=0.0025,
            inward_sign=-1.0,
        )
        make_bone_parented(cuisse, arm, f"Thigh.{side}")

        # Knee flex bellows + multi-facet knee guard + side titanium hinge bolts
        kn_b = make_bellows(
            f"Knee_Bellows.{side}",
            hp.lerp(kn, 0.88),
            kn.lerp(an, 0.14),
            0.074,
            0.064,
            5,
            mats["underlayer_seam"],
            col_under,
            segments=22,
        )
        make_bone_parented(kn_b, arm, f"Shin.{side}")

        knee_cap = make_profile_extrude(
            f"Armor_Knee.{side}",
            [(-0.044, 0.056), (0.044, 0.056), (0.056, 0.012), (0.040, -0.054), (-0.040, -0.054), (-0.056, 0.012)],
            0.036,
            mats["ivory_warm"],
            col_armor,
            plane="XZ",
            location=(kn.x, kn.y - 0.078, kn.z + 0.004),
            bevel=0.008,
            bevel_segments=3,
        )
        make_bone_parented(knee_cap, arm, f"Shin.{side}")

        knee_trim = make_beveled_box(
            f"Armor_KneeTrim.{side}",
            (0.114, 0.038, 0.022),
            mats["slate"],
            col_armor,
            location=(kn.x, kn.y - 0.080, kn.z + 0.004),
            bevel=0.004,
        )
        make_bone_parented(knee_trim, arm, f"Shin.{side}")

        for hs in (-1.0, 1.0):
            hb = make_bolt_head(
                f"Knee_Bolt.{side}_{'O' if hs==s else 'I'}",
                0.010,
                0.012,
                mats["titanium"],
                col_armor,
                location=(kn.x + hs * 0.070, kn.y - 0.018, kn.z + 0.004),
                rotation=(0, math.radians(90), 0),
            )
            make_bone_parented(hb, arm, f"Shin.{side}")

        # Shin underlayer
        shin_u = make_loft_tube(
            f"Shin_Under.{side}",
            [
                (kn, 0.070, 0.074),
                (kn.lerp(an, 0.42), 0.072, 0.080),
                (an, 0.056, 0.062),
            ],
            mats["underlayer"],
            col_under,
            segments=26,
        )
        make_bone_parented(shin_u, arm, f"Shin.{side}")

        # Curved tapered wrap-around Shin Greave
        def greave_fn(u: float, v: float, kn=kn, an=an) -> Vector:
            p = kn.lerp(an, 0.16 + v * 0.72)
            az = math.radians(-58 + u * 116)
            rx = 0.082 - 0.012 * v
            ry = 0.088 - 0.014 * v
            ridge = 0.010 * (1.0 - abs(u - 0.5) * 2.0) ** 1.4
            return Vector((
                p.x + rx * math.sin(az),
                p.y - (ry + ridge) * math.cos(az),
                p.z,
            ))

        greave = make_curved_shell(
            f"Armor_Shin.{side}",
            greave_fn,
            0.015,
            mats["ivory"],
            col_armor,
            u_segs=18,
            v_segs=10,
            bevel=0.0025,
            inward_sign=-1.0,
        )
        make_bone_parented(greave, arm, f"Shin.{side}")

        # Slate upper shin cuff band
        s_mid = kn.lerp(an, 0.24)
        g_trim = make_beveled_box(
            f"Armor_ShinTrim.{side}",
            (0.118, 0.032, 0.024),
            mats["slate"],
            col_armor,
            location=(s_mid.x, s_mid.y - 0.082, s_mid.z),
            bevel=0.005,
        )
        make_bone_parented(g_trim, arm, f"Shin.{side}")

        # Ankle brushed-titanium rotary collar
        ac = make_cylinder(
            f"Ankle_Ring.{side}",
            0.036,
            0.136,
            mats["titanium"],
            col_armor,
            location=(an.x, an.y + 0.006, an.z + 0.016),
            rotation=(0, math.radians(90), 0),
        )
        make_bone_parented(ac, arm, f"Foot.{side}")

        # Heavy sculpted EVA Mag-Boot flush at Z = 0.00
        sole_prof = [
            (-0.062, -0.214),
            (0.062, -0.214),
            (0.068, -0.115),
            (0.064, 0.058),
            (-0.064, 0.058),
            (-0.068, -0.115),
        ]
        boot_sole = make_profile_extrude(
            f"Boot_Sole.{side}",
            sole_prof,
            0.036,
            mats["rubber"],
            col_armor,
            plane="XY",
            location=(an.x, 0.0, 0.018),
            bevel=0.005,
        )
        make_bone_parented(boot_sole, arm, f"Foot.{side}")

        # Chunky tread lugs on sole bottom edges
        for ty in (-0.180, -0.125, -0.068, -0.005, 0.042):
            lug = make_beveled_box(
                f"Boot_Lug.{side}_{ty:+.2f}",
                (0.136, 0.024, 0.014),
                mats["rubber"],
                col_armor,
                location=(an.x, ty, 0.007),
                bevel=0.002,
            )
            make_bone_parented(lug, arm, f"Foot.{side}")

        boot_upper = make_profile_extrude(
            f"Boot_Upper.{side}",
            [(-0.200, 0.034), (0.054, 0.034), (0.062, 0.125), (-0.015, 0.132), (-0.098, 0.098), (-0.195, 0.072)],
            0.116,
            mats["slate"],
            col_armor,
            plane="YZ",
            location=(an.x, 0.0, 0.0),
            bevel=0.010,
        )
        make_bone_parented(boot_upper, arm, f"Foot.{side}")

        boot_toe = make_beveled_box(
            f"Boot_ToeCap.{side}",
            (0.110, 0.098, 0.060),
            mats["ivory_warm"],
            col_armor,
            location=(an.x, -0.155, 0.062),
            rotation=(math.radians(16), 0, 0),
            bevel=0.014,
            segments=3,
        )
        make_bone_parented(boot_toe, arm, f"Toe.{side}")

        boot_clamp = make_beveled_box(
            f"Boot_Clamp.{side}",
            (0.124, 0.036, 0.052),
            mats["titanium"],
            col_armor,
            location=(an.x, -0.088, 0.088),
            rotation=(math.radians(-12), 0, 0),
            bevel=0.005,
        )
        make_bone_parented(boot_clamp, arm, f"Foot.{side}")


# ---------------------------------------------------------------------------
# Primary Big Weapon: Heavy Modular Kinetic Rail-Rifle (~0.88 m)
# ---------------------------------------------------------------------------

def build_rail_rifle(arm: bpy.types.Object, mats: dict, col: bpy.types.Collection) -> None:
    origin = Vector((-0.410, -0.03, 0.84))
    objs: list[bpy.types.Object] = []

    def add(o: bpy.types.Object) -> None:
        objs.append(o)

    # Polygonal machined receiver
    rec_prof = [
        (0.068, 0.022),
        (0.055, 0.098),
        (-0.245, 0.098),
        (-0.285, 0.072),
        (-0.270, 0.018),
        (-0.082, 0.014),
        (-0.052, 0.028),
    ]
    add(make_profile_extrude("Rifle_Receiver", rec_prof, 0.062, mats["gunmetal"], col, plane="YZ", bevel=0.004))

    # Chamfered ivory upper receiver shroud
    shroud_prof = [
        (0.062, 0.096),
        (0.048, 0.136),
        (-0.345, 0.136),
        (-0.378, 0.114),
        (-0.365, 0.092),
        (0.052, 0.092),
    ]
    add(make_profile_extrude("Rifle_Shroud_Upper", shroud_prof, 0.070, mats["ivory"], col, plane="YZ", bevel=0.005))

    # Top rail base + 18 machined picatinny lugs
    add(make_beveled_box("Rifle_TopRail", (0.034, 0.480, 0.010), mats["titanium"], col, location=(0, -0.175, 0.140), bevel=0.002))
    for i in range(18):
        ry = 0.048 - i * 0.0255
        add(make_beveled_box(f"Rifle_RailSlot_{i:02d}", (0.034, 0.012, 0.008), mats["gunmetal"], col, location=(0, ry, 0.147), bevel=0.001, smooth=False))

    # Heavy vented twin-rail barrel shroud
    add(make_beveled_box("Rifle_Forend_Top", (0.062, 0.285, 0.024), mats["slate"], col, location=(0, -0.405, 0.114), bevel=0.004))
    add(make_beveled_box("Rifle_Forend_Bot", (0.058, 0.275, 0.024), mats["slate"], col, location=(0, -0.400, 0.036), bevel=0.004))
    for s in (-1.0, 1.0):
        add(make_beveled_box(f"Rifle_SideRail_{'L' if s>0 else 'R'}", (0.014, 0.280, 0.018), mats["ivory_warm"], col, location=(s * 0.034, -0.405, 0.096), bevel=0.0025))
        add(make_beveled_box(f"Rifle_LowRail_{'L' if s>0 else 'R'}", (0.012, 0.230, 0.014), mats["titanium"], col, location=(s * 0.032, -0.395, 0.054), bevel=0.002))

    # 10 exposed copper & titanium electromagnetic accelerator coils!
    for i in range(10):
        cy = -0.282 - i * 0.0245
        m_coil = mats["copper"] if i % 2 == 0 else mats["titanium"]
        add(make_cylinder(f"Rifle_Coil_{i:02d}", 0.025, 0.013, m_coil, col, location=(0, cy, 0.075), rotation=(math.radians(90), 0, 0), bevel=0.0015))

    # Inner rail barrel & multi-port chamfered muzzle brake
    add(make_cylinder("Rifle_Barrel", 0.0145, 0.360, mats["gunmetal"], col, location=(0, -0.445, 0.075), rotation=(math.radians(90), 0, 0)))
    add(make_beveled_box("Rifle_MuzzleBrake", (0.034, 0.068, 0.042), mats["gunmetal"], col, location=(0, -0.618, 0.075), bevel=0.004))
    add(make_cylinder("Rifle_MuzzlePort", 0.018, 0.018, mats["titanium"], col, location=(0, -0.654, 0.075), rotation=(math.radians(90), 0, 0)))

    # Chunky angled magazine / power cell + segmented amber ammo charge bar
    add(make_beveled_box("Rifle_Mag", (0.046, 0.106, 0.168), mats["slate"], col, location=(0, -0.172, -0.058), rotation=(math.radians(-10), 0, 0), bevel=0.005))
    add(make_beveled_box("Rifle_MagBase", (0.054, 0.114, 0.022), mats["rubber"], col, location=(0, -0.186, -0.144), rotation=(math.radians(-10), 0, 0), bevel=0.004))
    for k in range(3):
        add(make_beveled_box(f"Rifle_AmmoLED_{k}", (0.006, 0.016, 0.008), mats["amber"], col, location=(-0.036, -0.092 - k * 0.022, 0.108), bevel=0.001))

    # Pistol grip, trigger guard & trigger
    add(make_beveled_box("Rifle_Grip", (0.040, 0.056, 0.122), mats["rubber"], col, location=(0, 0.014, -0.032), rotation=(math.radians(18), 0, 0), bevel=0.007))
    add(make_beveled_box("Rifle_TriggerGuard", (0.022, 0.082, 0.012), mats["gunmetal"], col, location=(0, -0.046, -0.004), bevel=0.002))
    add(make_beveled_box("Rifle_Trigger", (0.010, 0.012, 0.032), mats["titanium"], col, location=(0, -0.032, 0.010), rotation=(math.radians(-14), 0, 0), bevel=0.002))

    # Angled ribbed foregrip
    add(make_beveled_box("Rifle_Foregrip", (0.040, 0.052, 0.098), mats["rubber"], col, location=(0, -0.352, -0.018), rotation=(math.radians(-16), 0, 0), bevel=0.007))

    # Skeletonized telescoping stock + cheek riser + rubber buttpad
    add(make_beveled_box("Rifle_StockTop", (0.038, 0.215, 0.024), mats["slate"], col, location=(0, 0.155, 0.082), bevel=0.004))
    add(make_beveled_box("Rifle_StockBot", (0.034, 0.195, 0.020), mats["gunmetal"], col, location=(0, 0.155, 0.024), rotation=(math.radians(-6), 0, 0), bevel=0.003))
    add(make_beveled_box("Rifle_StockCheek", (0.048, 0.130, 0.030), mats["ivory_warm"], col, location=(0, 0.155, 0.104), bevel=0.006))
    add(make_beveled_box("Rifle_Buttpad", (0.050, 0.028, 0.132), mats["rubber"], col, location=(0, 0.264, 0.046), bevel=0.006))

    # Hooded reflex optic with windage dials & blue-coated glass lens
    add(make_beveled_box("Rifle_OpticBase", (0.042, 0.102, 0.022), mats["gunmetal"], col, location=(0, -0.095, 0.160), bevel=0.003))
    add(make_profile_extrude(
        "Rifle_OpticHood",
        [(-0.026, -0.022), (0.026, -0.022), (0.030, 0.016), (0.018, 0.028), (-0.018, 0.028), (-0.030, 0.016)],
        0.088,
        mats["slate"],
        col,
        plane="XZ",
        location=(0, -0.095, 0.192),
        bevel=0.003,
    ))
    add(make_cylinder("Rifle_OpticLens", 0.018, 0.092, mats["optic_glass"], col, location=(0, -0.095, 0.192), rotation=(math.radians(90), 0, 0)))
    add(make_cylinder("Rifle_OpticDial", 0.009, 0.014, mats["titanium"], col, location=(-0.032, -0.095, 0.192), rotation=(0, math.radians(90), 0)))

    bpy.context.view_layer.update()
    trans_m = Matrix.Translation(origin)
    for o in objs:
        o.matrix_world = trans_m @ o.matrix_world
        make_bone_parented(o, arm, "Rifle_Attach")


# ---------------------------------------------------------------------------
# Secondary Sidearm & Contoured Right-Thigh Drop-Leg Holster
# ---------------------------------------------------------------------------

def build_sidearm_and_holster(arm: bpy.types.Object, mats: dict, col: bpy.types.Collection) -> None:
    hx, hy, hz = -0.236, -0.004, 0.728

    # Dual curved wrap-around retention straps hugging Thigh.R cleanly
    for dz in (0.056, -0.044):
        strap = make_cylinder(
            f"Holster_Strap_{'U' if dz > 0 else 'L'}",
            0.091,
            0.026,
            mats["underlayer_seam"],
            col,
            location=(-0.130, -0.002, hz + dz),
            segments=32,
            bevel=0.002,
        )
        make_bone_parented(strap, arm, "Thigh.R")

    # Contoured holster plate & molded outer shell
    holster_back = make_profile_extrude(
        "Holster_Backplate",
        [(-0.058, 0.095), (0.058, 0.095), (0.048, -0.085), (-0.048, -0.085)],
        0.022,
        mats["gunmetal"],
        col,
        plane="YZ",
        location=(hx + 0.024, hy, hz + 0.002),
        rotation=(math.radians(6), math.radians(-4), 0),
        bevel=0.004,
    )
    make_bone_parented(holster_back, arm, "Holster_R")

    holster_shell = make_profile_extrude(
        "Holster_Shell",
        [(-0.050, 0.072), (0.052, 0.072), (0.036, -0.082), (-0.038, -0.082)],
        0.046,
        mats["slate"],
        col,
        plane="YZ",
        location=(hx, hy - 0.004, hz - 0.012),
        rotation=(math.radians(6), math.radians(-4), 0),
        bevel=0.006,
    )
    make_bone_parented(holster_shell, arm, "Holster_R")

    # Detailed matching sci-fi sidearm seated cleanly inside holster
    px, py, pz = hx - 0.003, hy - 0.002, hz + 0.050
    p_slide = make_beveled_box(
        "Sidearm_Slide",
        (0.030, 0.044, 0.188),
        mats["ivory"],
        col,
        location=(px, py - 0.010, pz - 0.024),
        rotation=(math.radians(6), math.radians(-4), 0),
        bevel=0.005,
    )
    make_bone_parented(p_slide, arm, "Holster_R")

    # Slide rear serrations
    for k in range(3):
        ser = make_beveled_box(
            f"Sidearm_Serr_{k}",
            (0.034, 0.030, 0.006),
            mats["gunmetal"],
            col,
            location=(px, py - 0.008, pz + 0.030 + k * 0.011),
            rotation=(math.radians(6), math.radians(-4), 0),
            bevel=0.001,
        )
        make_bone_parented(ser, arm, "Holster_R")

    p_frame = make_beveled_box(
        "Sidearm_Frame",
        (0.026, 0.038, 0.148),
        mats["gunmetal"],
        col,
        location=(px, py + 0.006, pz + 0.020),
        rotation=(math.radians(6), math.radians(-4), 0),
        bevel=0.004,
    )
    make_bone_parented(p_frame, arm, "Holster_R")

    p_grip = make_beveled_box(
        "Sidearm_Grip",
        (0.028, 0.098, 0.044),
        mats["rubber"],
        col,
        location=(px, py + 0.048, pz + 0.068),
        rotation=(math.radians(-18), math.radians(-4), 0),
        bevel=0.006,
    )
    make_bone_parented(p_grip, arm, "Holster_R")

    # Twin amber rear sight dots
    for dy in (-0.008, 0.004):
        dot = make_beveled_box(
            f"Sidearm_Sight_{dy:+.3f}",
            (0.007, 0.005, 0.006),
            mats["amber"],
            col,
            location=(px - 0.015, py - 0.010 + dy, pz + 0.064),
            bevel=0.001,
        )
        make_bone_parented(dot, arm, "Holster_R")


# ---------------------------------------------------------------------------
# Poses & Actions: LowReady (default hero), HelmetClosed, Rest_Pose
# ---------------------------------------------------------------------------

def clear_pose(arm: bpy.types.Object) -> None:
    for pb in arm.pose.bones:
        pb.rotation_mode = "XYZ"
        pb.rotation_euler = (0, 0, 0)
        pb.location = (0, 0, 0)


def aim_bone_world(arm: bpy.types.Object, bone_name: str, target_pos: Vector) -> None:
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

    # Relaxed athletic weight shift & confident torso turn
    pb["Spine_01"].rotation_euler = (math.radians(2), 0, math.radians(-4))
    pb["Chest"].rotation_euler = (math.radians(2), 0, math.radians(-8))
    pb["Head"].rotation_euler = (math.radians(-2), 0, math.radians(11))
    bpy.context.view_layer.update()

    # Right hand grips pistol grip close to chest, left hand cradles foregrip lower-forward (~10 deg down)
    grip_r_world = Vector((-0.075, -0.225, 1.195))
    foregrip_l_world = Vector((0.205, -0.300, 1.130))

    aim_bone_world(arm, "UpperArm.R", Vector((-0.295, -0.055, 1.195)))
    aim_bone_world(arm, "Forearm.R", grip_r_world)
    aim_bone_world(arm, "Hand.R", grip_r_world + Vector((0.06, -0.055, -0.02)))

    aim_bone_world(arm, "UpperArm.L", Vector((0.300, -0.065, 1.195)))
    aim_bone_world(arm, "Forearm.L", foregrip_l_world)
    aim_bone_world(arm, "Hand.L", foregrip_l_world + Vector((0.02, -0.07, 0.00)))

    # Orient Rifle_Attach bone directly along Hand.R -> Hand.L line (bone +Y = barrel forward)
    bpy.context.view_layer.update()
    p_grip = arm.matrix_world @ pb["Forearm.R"].tail
    p_fore = arm.matrix_world @ pb["Forearm.L"].tail
    rifle_dir = (p_fore - p_grip).normalized()
    y_axis = rifle_dir
    z_hint = Vector((0.0, 0.0, 1.0))
    x_axis = y_axis.cross(z_hint).normalized()
    z_axis = x_axis.cross(y_axis).normalized()
    rot_world = Matrix((x_axis, y_axis, z_axis)).transposed()
    arm_rot_inv = arm.matrix_world.to_3x3().inverted()
    mat_arm = Matrix.LocRotScale(
        arm.matrix_world.inverted() @ (p_grip + Vector((0.0, -0.008, -0.012))),
        (arm_rot_inv @ rot_world).to_quaternion(),
        Vector((1, 1, 1)),
    )
    pb["Rifle_Attach"].matrix = mat_arm
    pb["Rifle_Attach"].rotation_mode = "XYZ"

    # Shoulder-width athletic grounded leg stance using exact world-space aiming!
    aim_bone_world(arm, "Thigh.L", Vector((0.168, -0.052, 0.51)))
    aim_bone_world(arm, "Shin.L", Vector((0.185, -0.025, 0.11)))
    aim_bone_world(arm, "Foot.L", Vector((0.198, -0.190, 0.03)))

    aim_bone_world(arm, "Thigh.R", Vector((-0.175, -0.015, 0.51)))
    aim_bone_world(arm, "Shin.R", Vector((-0.198, 0.025, 0.11)))
    aim_bone_world(arm, "Foot.R", Vector((-0.242, -0.135, 0.03)))

    bpy.context.view_layer.update()


def apply_helmet_closed_pose(arm: bpy.types.Object) -> None:
    apply_low_ready_pose(arm)
    pb = arm.pose.bones
    # With roll=0 on +Y-oriented pivot bones: check direction — rotate forward over crown!
    # Right-hand rule around +X swings +Y UP (+Z) and forward (-Y) for POSITIVE X rotation!
    pb["Helmet_Pivot"].rotation_euler = (math.radians(52), 0, 0)
    pb["Visor_Outer"].rotation_euler = (math.radians(118), 0, 0)
    pb["Visor_Inner"].rotation_euler = (math.radians(-115), 0, 0)
    bpy.context.view_layer.update()


def store_pose_actions(arm: bpy.types.Object) -> None:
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
# Atmospheric Orbital Corridor Backdrop (excluded from GLB)
# ---------------------------------------------------------------------------

def build_studio_and_lights(mats: dict, col_stage: bpy.types.Collection) -> None:
    # Procedural grated deck floor
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=12, y_segments=12, size=7.0)
    finish_mesh("Station_Floor", bm, mats["deck"], col_stage, smooth=False, location=(0, 0, 0))

    # Recessed amber floor guide strips
    for x in (-1.38, 1.38):
        make_beveled_box(f"Deck_Strip_{'L' if x > 0 else 'R'}", (0.045, 5.6, 0.012), mats["amber"], col_stage, location=(x, 0.4, 0.006), bevel=0.002)

    # Octagonal chamfered corridor bulkheads framing angular viewport
    make_beveled_box("Station_BackWall_L", (3.2, 0.28, 4.6), mats["bulkhead"], col_stage, location=(-2.75, 2.55, 2.15), bevel=0.03)
    make_beveled_box("Station_BackWall_R", (3.2, 0.28, 4.6), mats["bulkhead"], col_stage, location=(2.75, 2.55, 2.15), bevel=0.03)
    make_beveled_box("Station_WallLow", (2.6, 0.28, 0.90), mats["bulkhead"], col_stage, location=(0.0, 2.55, 0.44), bevel=0.03)
    make_beveled_box("Station_WallHigh", (2.6, 0.28, 1.30), mats["bulkhead"], col_stage, location=(0.0, 2.55, 3.68), bevel=0.03)

    # Beveled angled viewport corner ribs
    for sx in (-1.0, 1.0):
        make_beveled_box(f"Viewport_CornerTop_{'L' if sx>0 else 'R'}", (0.72, 0.34, 0.24), mats["slate"], col_stage, location=(sx * 1.10, 2.48, 2.92), rotation=(0, sx * math.radians(40), 0), bevel=0.02)
        make_beveled_box(f"Viewport_CornerBot_{'L' if sx>0 else 'R'}", (0.72, 0.34, 0.24), mats["slate"], col_stage, location=(sx * 1.10, 2.48, 0.98), rotation=(0, sx * math.radians(-40), 0), bevel=0.02)

    # Corridor ribs + routed yellow/graphite conduit bundles
    for x in (-2.25, -1.22, 1.22, 2.25):
        make_beveled_box(f"Wall_Rib_{x:+.2f}", (0.18, 0.40, 4.6), mats["slate"], col_stage, location=(x, 2.34, 2.15), bevel=0.02)
    for idx, (cx, mat_k) in enumerate(((-1.38, "conduit_yellow"), (-1.43, "gunmetal"), (1.38, "conduit_yellow"), (1.43, "gunmetal"))):
        pipe = make_cylinder(f"Wall_Conduit_{idx}", 0.022, 3.8, mats[mat_k], col_stage, location=(cx, 2.28, 2.0), segments=16, bevel=0.002)

    # Deep space backdrop & procedural Earth safely OUTSIDE the viewport wall (y = 2.55)!
    make_beveled_box("Space_Backdrop", (14.0, 0.1, 10.0), mats["space_black"], col_stage, location=(0.0, 14.5, 2.2), bevel=0.0)
    star_coords = [
        (-2.2, 13.8, 3.8), (-1.4, 13.8, 4.4), (-0.4, 13.8, 4.1), (0.8, 13.8, 4.5),
        (1.9, 13.8, 3.9), (2.3, 13.8, 3.2), (-2.0, 13.8, 2.9), (0.25, 13.8, 3.5),
        (1.2, 13.8, 2.9), (-0.85, 13.8, 3.2),
    ]
    for si, sc in enumerate(star_coords):
        bm_s = bmesh.new()
        bmesh.ops.create_uvsphere(bm_s, u_segments=8, v_segments=6, radius=0.018)
        finish_mesh(f"Star_{si}", bm_s, mats["star"], col_stage, location=sc)

    # Front surface of Earth sits at y = 8.8 - 4.4 = 4.4 (nearly 2m OUTSIDE viewport y=2.55!)
    earth_center = (0.95, 8.80, -2.55)
    bm_e = bmesh.new()
    bmesh.ops.create_uvsphere(bm_e, u_segments=64, v_segments=40, radius=4.40)
    finish_mesh("Earth_Sphere", bm_e, mats["earth"], col_stage, location=earth_center)

    bm_c = bmesh.new()
    bmesh.ops.create_uvsphere(bm_c, u_segments=64, v_segments=40, radius=4.45)
    finish_mesh("Earth_Clouds", bm_c, mats["earth_clouds"], col_stage, location=earth_center)

    bm_a = bmesh.new()
    bmesh.ops.create_uvsphere(bm_a, u_segments=64, v_segments=40, radius=4.58)
    finish_mesh("Earth_AtmoHalo", bm_a, mats["earth_atmo"], col_stage, location=earth_center)

    # Connected orbital station truss outside viewport (no floating struts!)
    for idx, tz in enumerate((2.58, 2.76)):
        make_beveled_box(f"Orbital_Truss_{idx}", (3.8, 0.04, 0.036), mats["gunmetal"], col_stage, location=(0.45, 3.85, tz), bevel=0.003)
    for k in range(9):
        cx = -1.15 + k * 0.40
        ang = math.radians(38 if k % 2 == 0 else -38)
        make_beveled_box(f"Orbital_Strut_{k}", (0.022, 0.022, 0.24), mats["slate"], col_stage, location=(cx, 3.85, 2.67), rotation=(0, ang, 0), bevel=0.002)

    # Overhead practical strip light
    make_beveled_box("Ceiling_LightBar", (2.8, 0.18, 0.04), mats["cool_light"], col_stage, location=(0, -0.35, 3.30), bevel=0.004)

    world = bpy.data.worlds.new("Station_World")
    bpy.context.scene.world = world
    world.use_nodes = True
    bg_node = world.node_tree.nodes.get("Background")
    if bg_node:
        bg_node.inputs["Color"].default_value = (0.045, 0.062, 0.095, 1.0)
        bg_node.inputs["Strength"].default_value = 0.72

    def add_area_light(name: str, loc: tuple[float, float, float], target: tuple[float, float, float], power: float, size: float, color: tuple[float, float, float]):
        ldata = bpy.data.lights.new(name=name, type="AREA")
        ldata.energy = power
        ldata.size = size
        ldata.color = color
        lobj = bpy.data.objects.new(name, ldata)
        lobj.location = loc
        lobj.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        link_obj(lobj, col_stage)

    # Dramatic studio key (warm front-left), subtle fill, cool Earth-bounce viewport rim
    add_area_light("Key_Light", (-2.05, -2.55, 2.65), (0, 0, 1.20), 285.0, 2.0, (1.0, 0.95, 0.90))
    add_area_light("Fill_Light", (2.55, -1.75, 1.55), (0, 0, 1.05), 95.0, 2.8, (0.72, 0.85, 1.0))
    add_area_light("Rim_Light", (0.75, 1.95, 2.30), (0, 0, 1.28), 260.0, 1.7, (0.58, 0.82, 1.0))
    add_area_light("Head_Accent", (-0.65, -1.15, 2.08), (0, 0, 1.66), 28.0, 0.75, (1.0, 0.94, 0.88))


# ---------------------------------------------------------------------------
# Rendering & GLB Export
# ---------------------------------------------------------------------------

def configure_render() -> None:
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 36
    scene.cycles.use_denoising = True
    try:
        scene.cycles.denoiser = "OPENIMAGEDENOISE"
    except Exception:
        scene.cycles.use_denoising = False

    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"


def render_camera(
    name: str,
    loc: tuple[float, float, float],
    target: tuple[float, float, float],
    lens: float,
    out_file: Path,
    res_x: int,
    res_y: int,
    samples: int = 36,
) -> None:
    cdata = bpy.data.cameras.new(name)
    cdata.lens = lens
    cobj = bpy.data.objects.new(name, cdata)
    cobj.location = loc
    cobj.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(cobj)
    bpy.context.scene.camera = cobj
    bpy.context.scene.render.resolution_x = res_x
    bpy.context.scene.render.resolution_y = res_y
    bpy.context.scene.cycles.samples = samples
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
    col_head = get_or_create_collection("Head_Sculpted")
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

    raw_views = os.environ.get("RENDER_VIEWS", "").strip()
    enabled_views = {v.strip() for v in raw_views.split(",") if v.strip()} if raw_views else {"hero", "head", "weapons", "back", "helmet_closed"}

    # Ensure Cam_Hero always exists for default .blend scene camera
    arm.animation_data.action = bpy.data.actions["LowReady"]
    bpy.context.scene.frame_set(1)
    if "hero" in enabled_views:
        # 1. Hero Front 3/4 (LowReady, Helmet Retracted)
        render_camera(
            "Cam_Hero",
            (-1.42, -3.15, 1.32),
            (0.0, 0.0, 0.96),
            46.0,
            RENDER_DIR / "preview_hero_front_34.png",
            960,
            1200,
            samples=32,
        )
    else:
        cdata = bpy.data.cameras.new("Cam_Hero")
        cdata.lens = 46.0
        cobj = bpy.data.objects.new("Cam_Hero", cdata)
        cobj.location = (-1.42, -3.15, 1.32)
        cobj.rotation_euler = (Vector((0.0, 0.0, 0.96)) - Vector((-1.42, -3.15, 1.32))).to_track_quat("-Z", "Y").to_euler()
        bpy.context.scene.collection.objects.link(cobj)

    if "head" in enabled_views:
        # 2. Close-up Head, Hair & Retracted Bubble Visor
        render_camera(
            "Cam_Head",
            (-0.50, -0.96, 1.69),
            (0.0, 0.0, 1.655),
            62.0,
            RENDER_DIR / "preview_closeup_head.png",
            864,
            864,
            samples=28,
        )

    if "weapons" in enabled_views:
        # 3. Close-up Weapons (Rail-Rifle Coils, Hands & Right-Thigh Sidearm)
        render_camera(
            "Cam_Weapons",
            (-1.02, -1.68, 1.02),
            (0.0, -0.14, 0.98),
            52.0,
            RENDER_DIR / "preview_closeup_weapons.png",
            864,
            864,
            samples=24,
        )

    if "back" in enabled_views:
        # 4. Rear 3/4 (Backpack, Vents, Conduits, Retracted Occipital Hood)
        render_camera(
            "Cam_Back",
            (1.62, 2.02, 1.44),
            (0.0, 0.02, 1.08),
            48.0,
            RENDER_DIR / "preview_back_34.png",
            864,
            1080,
            samples=24,
        )

    if "helmet_closed" in enabled_views:
        # 5. Helmet Closed Pose Demonstration
        arm.animation_data.action = bpy.data.actions["HelmetClosed"]
        bpy.context.scene.frame_set(1)
        render_camera(
            "Cam_HelmetClosed",
            (-0.54, -1.04, 1.67),
            (0.0, 0.0, 1.645),
            60.0,
            RENDER_DIR / "preview_helmet_closed.png",
            768,
            768,
            samples=24,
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
