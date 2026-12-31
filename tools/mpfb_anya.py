"""Asterion-ready MPFB2 Anya prototype with 53-bone game_engine rig, 4 NLA clips, and lean Android GLB.

Run from repository root (omit --factory-startup so the installed MPFB2 extension loads):
    /Applications/Blender.app/Contents/MacOS/Blender -b --python-exit-code 1 -P tools/mpfb_anya.py

Outputs (leaves packaged art/anya/* untouched):
    art/mpfb_anya/mpfb_anya.blend
    art/mpfb_anya/mpfb_anya.glb     (53-bone rig, Idle/Walk/Talk/Float NLA strips, <=512px textures)
    art/mpfb_anya/renders/*.png     (4 fast EEVEE views)
    art/mpfb_anya/audit.json
"""
from math import cos, pi, radians, sin
from pathlib import Path
import sys
import bpy
from mathutils import Quaternion, Vector

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools"))
import blender_audit
from mpfb_animate_demo import (
    add_asset,
    aim_bone_world,
    apply_world_rotations,
    blend_dir,
    clear_scene,
    ensure_mpfb,
    keyframe_bones,
    reset_pose,
    roll_hand_palm_forward,
    smoothstep,
)

OUT_DIR = REPO_ROOT / "art" / "mpfb_anya"
FPS = 24
CLIP_FRAMES = 48


def _register_nla(rig, action, name):
    track = rig.animation_data.nla_tracks.new()
    track.name = name
    strip = track.strips.new(action.name, 1, action)
    strip.name = name
    rig.animation_data.action = None


def build_idle(rig):
    action = bpy.data.actions.new(name="Idle")
    rig.animation_data_create()
    rig.animation_data.action = action
    bones = ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head",
             "clavicle_l", "clavicle_r",
             "thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r",
             "upperarm_l", "lowerarm_l", "hand_l", "upperarm_r", "lowerarm_r", "hand_r"]
    pelvis_pb = rig.pose.bones.get("pelvis")
    for frame in range(1, CLIP_FRAMES + 1, 2):
        t = (frame - 1) / CLIP_FRAMES
        phase = 2.0 * pi * t
        breath = sin(phase)
        shift = sin(phase * 0.5)
        reset_pose(rig)
        if pelvis_pb is not None:
            # Subtle lateral weight shift (natural contrapposto)
            pelvis_pb.location.x = 0.014 * shift
            pelvis_pb.location.z = -0.004 * abs(shift) + 0.002 * breath
        apply_world_rotations(rig, [
            ("pelvis", (0, 1, 0), 2.4 * shift),
            ("spine_01", (0, 1, 0), -1.8 * shift),
            ("spine_02", (1, 0, 0), 2.2 * breath + 1.2),
            ("spine_03", (1, 0, 0), 1.6 * breath),
            ("clavicle_l", (0, 1, 0), 1.4 * breath - 0.8),
            ("clavicle_r", (0, 1, 0), -1.4 * breath + 0.8),
            ("neck_01", (1, 0, 0), -1.0 * breath),
            ("head", (0, 0, 1), 3.4 * sin(phase + 0.5)),
            ("head", (1, 0, 0), -1.4 * breath),
            # Soft knee micro-bend so stance isn't locked like a mannequin
            ("thigh_l", (1, 0, 0), 3.0 + 1.5 * shift),
            ("calf_l", (1, 0, 0), -5.0 - 2.0 * max(0.0, shift)),
            ("foot_l", (1, 0, 0), 2.0),
            ("thigh_r", (1, 0, 0), 3.0 - 1.5 * shift),
            ("calf_r", (1, 0, 0), -5.0 - 2.0 * max(0.0, -shift)),
            ("foot_r", (1, 0, 0), 2.0),
            # Relaxed slightly bent arms with gentle elbow softness
            ("upperarm_l", (0, 1, 0), 11.5 - 1.4 * breath),
            ("upperarm_l", (1, 0, 0), 4.0 + 1.8 * shift),
            ("lowerarm_l", (1, 0, 0), -15.0 - 2.5 * breath),
            ("hand_l", (0, 0, 1), 6.0 * breath),
            ("upperarm_r", (0, 1, 0), -11.5 + 1.4 * breath),
            ("upperarm_r", (1, 0, 0), 3.5 - 1.8 * shift),
            ("lowerarm_r", (1, 0, 0), -16.0 - 2.5 * breath),
            ("hand_r", (0, 0, 1), -6.0 * breath),
        ])
        keyframe_bones(rig, bones, frame)
        if pelvis_pb is not None:
            pelvis_pb.keyframe_insert(data_path="location", frame=frame)
    _register_nla(rig, action, "Idle")
    return action


def build_walk(rig):
    action = bpy.data.actions.new(name="Walk")
    rig.animation_data_create()
    rig.animation_data.action = action
    bones = ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head",
             "clavicle_l", "clavicle_r",
             "thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r",
             "upperarm_l", "lowerarm_l", "hand_l", "upperarm_r", "lowerarm_r", "hand_r"]
    pelvis_pb = rig.pose.bones.get("pelvis")
    for frame in range(1, CLIP_FRAMES + 1, 2):
        t = (frame - 1) / CLIP_FRAMES
        ph = 2.0 * pi * t
        sw = sin(ph)
        double_bob = -cos(2.0 * ph)
        l_swing = max(0.0, cos(ph))
        r_swing = max(0.0, cos(ph + pi))
        reset_pose(rig)
        if pelvis_pb is not None:
            # Real human double-frequency vertical bob + lateral hip shift over stance leg
            pelvis_pb.location.z = 0.022 * double_bob
            pelvis_pb.location.x = 0.024 * sw
        apply_world_rotations(rig, [
            # Hip twist & pelvic drop (list) + counter-rotating torso
            ("pelvis", (0, 0, 1), 7.5 * sw),
            ("pelvis", (0, 1, 0), 3.2 * cos(ph)),
            ("spine_01", (1, 0, 0), 4.2 + 1.2 * double_bob),
            ("spine_01", (0, 0, 1), -4.5 * sw),
            ("spine_02", (0, 0, 1), -5.0 * sw),
            ("spine_02", (0, 1, 0), -2.4 * cos(ph)),
            ("spine_03", (1, 0, 0), 1.5),
            ("clavicle_l", (0, 0, 1), -3.0 * sw),
            ("clavicle_r", (0, 0, 1), -3.0 * sw),
            # Head stabilizes against torso twist
            ("neck_01", (0, 0, 1), 2.5 * sw),
            ("head", (1, 0, 0), -2.0 * double_bob),
            # Left leg with heel-strike & toe-off ankle roll
            ("thigh_l", (1, 0, 0), 29.0 * sw),
            ("calf_l", (1, 0, 0), -(5.0 + 40.0 * l_swing)),
            ("foot_l", (1, 0, 0), 14.0 * max(0.0, sw) - 16.0 * max(0.0, -sw) - 6.0 * l_swing),
            # Right leg (180 deg offset)
            ("thigh_r", (1, 0, 0), -29.0 * sw),
            ("calf_r", (1, 0, 0), -(5.0 + 40.0 * r_swing)),
            ("foot_r", (1, 0, 0), 14.0 * max(0.0, -sw) - 16.0 * max(0.0, sw) - 6.0 * r_swing),
            # Natural relaxed counter-swinging arms with trailing elbow bend
            ("upperarm_l", (0, 1, 0), 11.0),
            ("upperarm_l", (1, 0, 0), -24.0 * sw + 2.0),
            ("lowerarm_l", (1, 0, 0), -18.0 - 18.0 * max(0.0, -sw)),
            ("hand_l", (1, 0, 0), -6.0 * sin(ph - 0.5)),
            ("upperarm_r", (0, 1, 0), -11.0),
            ("upperarm_r", (1, 0, 0), 24.0 * sw + 2.0),
            ("lowerarm_r", (1, 0, 0), -18.0 - 18.0 * max(0.0, sw)),
            ("hand_r", (1, 0, 0), 6.0 * sin(ph - 0.5)),
        ])
        keyframe_bones(rig, bones, frame)
        if pelvis_pb is not None:
            pelvis_pb.keyframe_insert(data_path="location", frame=frame)
    _register_nla(rig, action, "Walk")
    return action


def build_talk(rig):
    action = bpy.data.actions.new(name="Talk")
    rig.animation_data_create()
    rig.animation_data.action = action
    bones = ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head",
             "thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r",
             "clavicle_l", "upperarm_l", "lowerarm_l", "hand_l",
             "upperarm_r", "lowerarm_r"]
    upper_rest = (0.58, -0.02, -0.81)
    upper_talk = (0.48, -0.58, -0.66)
    lower_rest = (0.48, -0.14, -0.87)
    for frame in range(1, CLIP_FRAMES + 1, 3):
        t = (frame - 1) / (CLIP_FRAMES - 1)
        ph = 2.0 * pi * t
        env = smoothstep(min(t / 0.18, (1.0 - t) / 0.18, 1.0))
        gest = sin(ph * 2.0) * env
        reset_pose(rig)
        apply_world_rotations(rig, [
            ("spine_02", (0, 0, 1), -3.5 * env),
            ("head", (1, 0, 0), 3.0 * sin(ph)),
            ("head", (0, 0, 1), 4.0 * cos(ph * 0.5) * env),
            ("upperarm_r", (0, 1, 0), -9.0),
        ])
        lower_talk = (0.18 + 0.14 * gest, -0.88, 0.34 + 0.16 * gest)
        aim_bone_world(rig, "upperarm_l", blend_dir(upper_rest, upper_talk, env))
        aim_bone_world(rig, "lowerarm_l", blend_dir(lower_rest, lower_talk, env))
        if env > 0.05:
            roll_hand_palm_forward(rig, "lowerarm_l", amount=0.5 * env)
            roll_hand_palm_forward(rig, "hand_l", amount=0.7 * env)
        keyframe_bones(rig, bones, frame)
    _register_nla(rig, action, "Talk")
    return action


def build_float(rig):
    action = bpy.data.actions.new(name="Float")
    rig.animation_data_create()
    rig.animation_data.action = action
    bones = ["spine_01", "spine_02", "head",
             "thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r",
             "upperarm_l", "lowerarm_l", "upperarm_r", "lowerarm_r"]
    for frame in range(1, CLIP_FRAMES + 1, 4):
        t = (frame - 1) / CLIP_FRAMES
        ph = 2.0 * pi * t
        s0 = sin(ph)
        s1 = sin(ph + 1.8)
        reset_pose(rig)
        apply_world_rotations(rig, [
            ("spine_01", (1, 0, 0), 6.0 + 2.5 * s0),
            ("spine_02", (0, 0, 1), 3.0 * s1),
            ("head", (1, 0, 0), -4.0 + 2.0 * s1),
            # Neutral-body weightless posture
            ("thigh_l", (1, 0, 0), 22.0 + 5.0 * s0),
            ("calf_l", (1, 0, 0), -34.0 - 6.0 * s0),
            ("foot_l", (1, 0, 0), 16.0 + 4.0 * s0),
            ("thigh_r", (1, 0, 0), 22.0 + 5.0 * s1),
            ("calf_r", (1, 0, 0), -34.0 - 6.0 * s1),
            ("foot_r", (1, 0, 0), 16.0 + 4.0 * s1),
            ("upperarm_l", (0, 1, 0), -18.0 - 5.0 * s0),
            ("upperarm_l", (1, 0, 0), 20.0 + 7.0 * s0),
            ("lowerarm_l", (1, 0, 0), -34.0 - 8.0 * s0),
            ("upperarm_r", (0, 1, 0), 18.0 + 5.0 * s1),
            ("upperarm_r", (1, 0, 0), 20.0 + 7.0 * s1),
            ("lowerarm_r", (1, 0, 0), -34.0 - 8.0 * s1),
        ])
        keyframe_bones(rig, bones, frame)
    _register_nla(rig, action, "Float")
    return action


def add_glasses(rig, basemesh):
    """Build crisp thin-rim sci-fi glasses positioned directly from the head bone & front eye surface."""
    head_pb = rig.pose.bones.get("head")
    if head_pb is None:
        return None
    bpy.context.view_layer.update()
    head_pos = (rig.matrix_world @ head_pb.head)
    # Compute exact eye center directly from the actual eye mesh vertices (low-poly)
    eye_obj = next((o for o in bpy.data.objects if "low-poly" in o.name.lower()), None)
    if eye_obj is not None and eye_obj.type == "MESH":
        eye_pts = [eye_obj.matrix_world @ v.co for v in eye_obj.data.vertices]
        eye_z = sum(p.z for p in eye_pts) / len(eye_pts)
        front_y = min(p.y for p in eye_pts) - 0.016
    else:
        eye_z = head_pos.z + 0.055
        front_y = head_pos.y - 0.115

    def _mat(name, rgba, metallic=0.7, rough=0.25, alpha=1.0, emit=None):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        b = m.node_tree.nodes.get("Principled BSDF")
        if b:
            b.inputs["Base Color"].default_value = rgba
            b.inputs["Metallic"].default_value = metallic
            b.inputs["Roughness"].default_value = rough
            if alpha < 1.0:
                b.inputs["Alpha"].default_value = alpha
            if emit is not None:
                b.inputs["Emission Color"].default_value = emit
                b.inputs["Emission Strength"].default_value = 0.35
        return m

    frame_mat = _mat("Anya_GlassFrame", (0.03, 0.04, 0.055, 1.0), metallic=0.88, rough=0.22)
    lens_mat = _mat("Anya_GlassLens", (0.72, 0.90, 0.95, 1.0), metallic=0.05, rough=0.03, alpha=0.14, emit=None)
    if hasattr(lens_mat, "blend_method"):
        lens_mat.blend_method = "BLEND"

    parts = []
    def _box(loc, size, mat):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
        o = bpy.context.active_object
        o.scale = size
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        o.data.materials.append(mat)
        parts.append(o)

    # Sleek thin rims (left & right), nose bridge, subtle side temples, and clear lenses
    for side in (-1, 1):
        cx = side * 0.032
        _box((cx, front_y, eye_z + 0.015), (0.045, 0.004, 0.0032), frame_mat)   # top
        _box((cx, front_y, eye_z - 0.014), (0.043, 0.004, 0.0028), frame_mat)   # bottom
        _box((cx + side * 0.022, front_y, eye_z), (0.0032, 0.004, 0.031), frame_mat)  # outer
        _box((cx - side * 0.021, front_y, eye_z), (0.0030, 0.004, 0.029), frame_mat)  # inner
        _box((cx + side * 0.025, front_y + 0.048, eye_z + 0.009), (0.0028, 0.094, 0.0028), frame_mat)  # temple
        _box((cx, front_y + 0.001, eye_z), (0.040, 0.0012, 0.025), lens_mat)    # clear lens
    _box((0.0, front_y, eye_z + 0.005), (0.022, 0.004, 0.0028), frame_mat)      # bridge

    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    glasses = bpy.context.active_object
    glasses.name = "Anya_Glasses"
    glasses.data.name = "Anya_Glasses_Mesh"

    # Parent rigidly to head bone using Blender's keep_transform so glasses lock onto her exact eye line
    bpy.ops.object.select_all(action="DESELECT")
    glasses.select_set(True)
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    rig.data.bones.active = rig.data.bones["head"]
    bpy.ops.object.parent_set(type="BONE", keep_transform=True)
    return glasses


def add_lab_coat(rig, basemesh):
    """Build a sleek open-front field biologist lab coat derived from basemesh torso/hips and rigged via DataTransfer."""
    import bmesh
    bpy.context.view_layer.update()

    # Duplicate basemesh and remove MASK modifiers (MPFB2 hides torso/legs under clothes!)
    coat = basemesh.copy()
    coat.data = basemesh.data.copy()
    coat.name = "Anya_LabCoat"
    bpy.context.scene.collection.objects.link(coat)
    for mod in list(coat.modifiers):
        if mod.type != "ARMATURE":
            coat.modifiers.remove(mod)

    # Clear existing materials so coat owns clean off-white + teal trim palette
    coat.data.materials.clear()
    def _cmat(name, rgba, metal=0.04, rough=0.58, emit=None):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        b = m.node_tree.nodes.get("Principled BSDF")
        if b:
            b.inputs["Base Color"].default_value = rgba
            b.inputs["Metallic"].default_value = metal
            b.inputs["Roughness"].default_value = rough
            if emit is not None:
                b.inputs["Emission Color"].default_value = emit
                b.inputs["Emission Strength"].default_value = 3.2
        return m

    coat_mat = _cmat("Anya_CoatWhite", (0.80, 0.78, 0.70, 1.0), metal=0.04, rough=0.60)
    trim_mat = _cmat("Anya_CoatTeal", (0.08, 0.24, 0.32, 1.0), metal=0.12, rough=0.52)
    coat.data.materials.append(coat_mat)
    coat.data.materials.append(trim_mat)

    bm = bmesh.new()
    bm.from_mesh(coat.data)
    mw = coat.matrix_world
    to_del = []
    for f in bm.faces:
        c = mw @ f.calc_center_median()
        # Keep from upper thighs (0.64 m) to shoulders/base of neck (1.35 m)
        keep_z = 0.64 <= c.z <= 1.355
        # Keep torso width + short upper-sleeve coverage (exclude forearms/hands)
        keep_x = abs(c.x) <= 0.28
        # Clean continuous open front gap so dark teal undershirt shows cleanly down centerline
        open_front = (c.y < -0.02 and abs(c.x) < 0.068 and c.z < 1.34)
        if not (keep_z and keep_x) or open_front:
            to_del.append(f)
    bmesh.ops.delete(bm, geom=to_del, context="FACES")

    # Clean tailored off-white lab coat body (no jagged polygon-border zig-zags)
    for f in bm.faces:
        f.material_index = 0

    bm.to_mesh(coat.data)
    bm.free()

    # Tailored close drape over teal uniform + subtle Smooth pass so borders read clean
    disp = coat.modifiers.new("CoatOffset", "DISPLACE")
    disp.strength = 0.011
    disp.mid_level = 0.0
    smooth = coat.modifiers.new("CoatSmooth", "SMOOTH")
    smooth.factor = 0.6
    smooth.iterations = 6
    solid = coat.modifiers.new("CoatThick", "SOLIDIFY")
    solid.thickness = 0.0045
    solid.offset = 1.0

    # Clear copied shape keys on the coat shell so Displace/Smooth/Solidify can apply cleanly
    bpy.ops.object.select_all(action="DESELECT")
    coat.select_set(True)
    bpy.context.view_layer.objects.active = coat
    if coat.data.shape_keys is not None:
        coat.shape_key_clear()
    for mod in (disp, smooth, solid):
        bpy.ops.object.modifier_apply(modifier=mod.name)

    # Smooth normals for crisp tailored drape
    for poly in coat.data.polygons:
        poly.use_smooth = True

    # Ensure Armature modifier points to Anya's 53-bone game_engine rig (inherits basemesh weights!)
    has_arm = any(m.type == "ARMATURE" for m in coat.modifiers)
    if not has_arm:
        am = coat.modifiers.new("Armature", "ARMATURE")
        am.object = rig
    coat.parent = rig
    return coat


def override_material_solid(obj, rgba, metal=0.04, rough=0.68, clear_normal=False):
    """Replace noisy graphic logo texture on clothing/hair/shoes with clean Asterion palette color."""
    if obj is None or obj.type != "MESH":
        return
    for mat in obj.data.materials:
        if not mat or not mat.use_nodes:
            continue
        nt = mat.node_tree
        bsdf = nt.nodes.get("Principled BSDF")
        if bsdf is None:
            continue
        for link in list(bsdf.inputs["Base Color"].links):
            nt.links.remove(link)
        if clear_normal:
            for link in list(bsdf.inputs["Normal"].links):
                nt.links.remove(link)
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Metallic"].default_value = metal
        bsdf.inputs["Roughness"].default_value = rough
        if "Alpha" in bsdf.inputs:
            for link in list(bsdf.inputs["Alpha"].links):
                nt.links.remove(link)
            bsdf.inputs["Alpha"].default_value = 1.0
        if hasattr(mat, "blend_method"):
            mat.blend_method = "OPAQUE"


def decimate_skinned_mesh(obj, ratio: float, outward_offset: float = 0.0):
    """Collapse clothing geometry with optional outward offset while preserving vertex groups, UVs, and ARMATURE."""
    if obj is None or obj.type != "MESH":
        return
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    if obj.data.shape_keys is not None:
        obj.shape_key_clear()
    arm_idx = next((i for i, m in enumerate(obj.modifiers) if m.type == "ARMATURE"), -1)
    if outward_offset > 0.0:
        disp = obj.modifiers.new("ClothOffset", "DISPLACE")
        disp.strength = outward_offset
        disp.mid_level = 0.0
        if arm_idx >= 0:
            while list(obj.modifiers).index(disp) > arm_idx:
                bpy.ops.object.modifier_move_up(modifier=disp.name)
        bpy.ops.object.modifier_apply(modifier=disp.name)
        arm_idx = next((i for i, m in enumerate(obj.modifiers) if m.type == "ARMATURE"), -1)
    dec = obj.modifiers.new("DecimateOpt", "DECIMATE")
    dec.decimate_type = "COLLAPSE"
    dec.ratio = ratio
    dec.use_collapse_triangulate = False
    if arm_idx >= 0:
        while list(obj.modifiers).index(dec) > arm_idx:
            bpy.ops.object.modifier_move_up(modifier=dec.name)
    bpy.ops.object.modifier_apply(modifier=dec.name)


def main():
    clear_scene()
    ensure_mpfb()

    from bl_ext.blender_org.mpfb.services.assetservice import AssetService
    from bl_ext.blender_org.mpfb.services.humanservice import HumanService
    from bl_ext.blender_org.mpfb.services.targetservice import TargetService

    macro = TargetService.get_default_macro_info_dict()
    macro["gender"] = 0.15
    macro["age"] = 0.48
    macro["muscle"] = 0.48
    macro["weight"] = 0.44
    macro["height"] = 0.56

    basemesh = HumanService.create_human(
        mask_helpers=True,
        detailed_helpers=True,
        extra_vertex_groups=True,
        feet_on_ground=True,
        scale=0.1,
        macro_detail_dict=macro,
    )
    basemesh.name = "Anya_Human"

    rig = HumanService.add_builtin_rig(basemesh, "game_engine", import_weights=True)
    rig.name = "Anya_GameRig"

    skin_path = AssetService.find_asset_absolute_path(
        "young_asian_female/young_asian_female.mhmat", asset_subdir="skins"
    )
    if skin_path:
        HumanService.set_character_skin(
            skin_path, basemesh, skin_type="GAMEENGINE", material_instances=False
        )

    attached = []
    hair_obj = suit_obj = shoes_obj = glasses_obj = None
    for rel, subdir, atype in [
        ("low-poly/low-poly.mhclo", "eyes", "Eyes"),
        ("eyebrow002/eyebrow002.mhclo", "eyebrows", "Eyebrows"),
        ("eyelashes01/eyelashes01.mhclo", "eyelashes", "Eyelashes"),
        ("ponytail01/ponytail01.mhclo", "hair", "Hair"),
        ("toigo_female_suit/toigo_female_suit.mhclo", "clothes", "Clothes"),
        ("kwnet_at_optical_glasses/kwnet_at_optical_glasses.mhclo", "clothes", "Clothes"),
        ("shoes01/shoes01.mhclo", "clothes", "Shoes"),
    ]:
        obj = add_asset(HumanService, AssetService, basemesh, rel, subdir, atype)
        if obj is not None:
            attached.append(obj)
            if atype == "Hair":
                hair_obj = obj
            elif "toigo_female_suit" in rel:
                suit_obj = obj
            elif "glasses" in rel:
                glasses_obj = obj
            elif atype == "Shoes":
                shoes_obj = obj

    # Match Asterion field-biologist palette on real CC0 weight-painted garments (preserve fabric/leather normal maps!)
    override_material_solid(hair_obj, (0.045, 0.032, 0.030, 1.0), metal=0.05, rough=0.52, clear_normal=True)
    override_material_solid(suit_obj, (0.83, 0.81, 0.74, 1.0), metal=0.03, rough=0.58, clear_normal=False)
    override_material_solid(shoes_obj, (0.04, 0.048, 0.06, 1.0), metal=0.22, rough=0.48, clear_normal=False)

    # Quality-first clothing geometry with slight outward offset so suit/shoes never clip basemesh.
    # Leave basemesh (and its MASK modifiers), eyes, brows, lashes, hair, and glasses 100% undecimated.
    decimate_skinned_mesh(suit_obj, 0.95, outward_offset=0.0025)
    decimate_skinned_mesh(shoes_obj, 0.96, outward_offset=0.0015)

    # Purge orphaned images disconnected by override_material_solid before packing/scaling
    for img in list(bpy.data.images):
        if img.users == 0:
            bpy.data.images.remove(img)

    # Keep crisp 1024px skin/garment textures (quality-first direction)
    img_stats = blender_audit.ensure_blender_image_scale(max_size=1024, jpeg_quality=88, use_jpeg_for_opaque=True)
    print(f"[MPFB_ANYA] Optimized {len(img_stats)} images to <=1024px")

    idle_a = build_idle(rig)
    build_walk(rig)
    talk_a = build_talk(rig)
    build_float(rig)

    all_objs = [rig, basemesh] + [o for o in attached if o.name in bpy.data.objects]
    metrics = blender_audit.collect_scene_metrics(all_objs)

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    blend_path = OUT_DIR / "mpfb_anya.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(blend_path))

    # Export GLB with all 4 NLA tracks enabled
    rig.animation_data.action = None
    for track in rig.animation_data.nla_tracks:
        track.mute = False

    bpy.ops.object.select_all(action="DESELECT")
    for o in all_objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = rig

    glb_path = OUT_DIR / "mpfb_anya.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(glb_path),
        use_selection=True,
        export_format="GLB",
        export_animations=True,
        export_nla_strips=True,
        export_force_sampling=True,
        export_apply=True,
        export_yup=True,
    )
    glb_kb = round(glb_path.stat().st_size / 1024.0, 1)
    metrics["glb_kb"] = glb_kb
    metrics["asset_id"] = "mpfb_anya"
    metrics["animations"] = [t.name for t in rig.animation_data.nla_tracks]
    metrics["images_optimized"] = len(img_stats)
    print(f"[MPFB_ANYA] Exported {glb_path} ({glb_kb} KB) | {metrics['verts']} v / {metrics['tris']} t | anims={metrics['animations']}")

    # Render fast EEVEE preview stills using Talk pose (reset bones first so Float doesn't bleed into legs)
    for track in rig.animation_data.nla_tracks:
        track.mute = True
    reset_pose(rig)
    rig.animation_data.action = talk_a
    bpy.context.scene.frame_set(24)

    height = max(metrics["size_m"][2], 1.5)
    target = Vector((0.0, 0.0, height * 0.52))
    blender_audit.render_orbit_views(
        OUT_DIR / "renders",
        target=target,
        radius=height * 0.55,
        views=[
            ("front", 0, 6, 2.95),
            ("three_quarter", 34, 12, 2.95),
            ("right", 90, 6, 2.95),
            ("back", 180, 10, 2.95),
        ],
        res_x=560,
        res_y=560,
        add_floor=True,
    )
    # Close-up portrait framing head & shoulders
    blender_audit.render_orbit_views(
        OUT_DIR / "renders",
        target=Vector((0.0, -0.02, height * 0.87)),
        radius=0.22,
        views=[("portrait", 18, 6, 2.8)],
        res_x=560,
        res_y=560,
        add_floor=False,
    )
    blender_audit.write_audit_json(OUT_DIR / "audit.json", metrics)


if __name__ == "__main__":
    main()
