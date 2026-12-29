"""Headless MPFB2 + game_engine rig animation demo (Idle + Wave).

Run from repository root:
    /Applications/Blender.app/Contents/MacOS/Blender -b --python-exit-code 1 -P tools/mpfb_animate_demo.py

Outputs (leaves all existing packaged assets untouched):
    art/mpfb_anim/mpfb_anim.blend
    art/mpfb_anim/mpfb_anim.glb          (53-bone game_engine rig, Idle + Wave NLA tracks)
    art/mpfb_anim/frames/wave_XXXX.png   (60 frames @ 24 fps)
"""
from math import radians, sin, pi
from pathlib import Path
import bpy
from mathutils import Matrix, Quaternion, Vector

REPO_ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = REPO_ROOT / "art" / "mpfb_anim"
FRAMES_DIR = OUT_DIR / "frames"
FPS = 24
NUM_FRAMES = 60


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def ensure_mpfb():
    import addon_utils
    _, loaded_state = addon_utils.check("bl_ext.blender_org.mpfb")
    if not loaded_state:
        bpy.ops.preferences.addon_enable(module="bl_ext.blender_org.mpfb")


def add_asset(HumanService, AssetService, basemesh, rel_path, subdir, asset_type):
    full_path = AssetService.find_asset_absolute_path(rel_path, asset_subdir=subdir)
    if not full_path:
        print(f"[MPFB_ANIM] WARNING: asset not found: {subdir}/{rel_path}")
        return None
    obj = HumanService.add_mhclo_asset(
        full_path,
        basemesh,
        asset_type=asset_type,
        subdiv_levels=0,
        material_type="MAKESKIN",
        set_up_rigging=True,
        interpolate_weights=True,
        import_subrig=False,
        import_weights=True,
    )
    return obj


def apply_world_rotations(rig, bone_rot_list):
    """Apply sequential world-space (bone_name, axis_world, angle_deg) rotations.

    Evaluates in hierarchical order so parent bone changes propagate cleanly.
    """
    bpy.context.view_layer.update()
    # Group by bone while preserving order
    for bone_name, axis_world, angle_deg in bone_rot_list:
        pb = rig.pose.bones.get(bone_name)
        if pb is None or abs(angle_deg) < 1e-5:
            continue
        pb.rotation_mode = "QUATERNION"
        axis = Vector(axis_world).normalized()
        q_world = Quaternion(axis, radians(angle_deg))
        # Current pose bone world matrix (3x3)
        bone_world = (rig.matrix_world @ pb.matrix).to_3x3().normalized()
        # Rotate in world space: R_new = R_delta @ R_curr
        target_world = q_world.to_matrix() @ bone_world
        # Compute parent world matrix to convert back into local space
        if pb.parent:
            parent_pose_world = (rig.matrix_world @ pb.parent.matrix).to_3x3().normalized()
            parent_rest_local = (pb.parent.bone.matrix_local.to_3x3().inverted() @ pb.bone.matrix_local.to_3x3()).normalized()
            rest_from_parent = parent_pose_world @ parent_rest_local
        else:
            rest_from_parent = (rig.matrix_world.to_3x3() @ pb.bone.matrix_local.to_3x3()).normalized()
        local_mat = rest_from_parent.inverted() @ target_world
        pb.rotation_quaternion = local_mat.to_quaternion().normalized()
        bpy.context.view_layer.update()


def reset_pose(rig):
    for pb in rig.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pb.location = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)
    bpy.context.view_layer.update()


def keyframe_bones(rig, bone_names, frame):
    for name in bone_names:
        pb = rig.pose.bones.get(name)
        if pb is not None:
            pb.keyframe_insert(data_path="rotation_quaternion", frame=frame)


def smoothstep(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def build_idle_action(rig):
    action = bpy.data.actions.new(name="Idle")
    rig.animation_data_create()
    rig.animation_data.action = action
    animated = ["spine_01", "spine_02", "spine_03", "neck_01", "head",
                "upperarm_l", "lowerarm_l", "upperarm_r", "lowerarm_r"]

    for frame in range(1, NUM_FRAMES + 1, 3):
        t = (frame - 1) / NUM_FRAMES
        phase = 2.0 * pi * t
        breath = sin(phase)
        sway = sin(phase * 0.5)
        reset_pose(rig)
        apply_world_rotations(rig, [
            ("spine_01", (0, 1, 0), 1.4 * sway),
            ("spine_02", (1, 0, 0), 2.2 * breath),
            ("spine_03", (1, 0, 0), 1.5 * breath),
            ("head", (0, 0, 1), 3.0 * sin(phase)),
            ("head", (1, 0, 0), -1.5 * breath),
            # Relax arms closer to body from A-pose (outside hips)
            ("upperarm_l", (0, 1, 0), 8.0 - 1.5 * breath),
            ("lowerarm_l", (0, 1, 0), 0.0),
            ("upperarm_r", (0, 1, 0), -8.0 + 1.5 * breath),
            ("lowerarm_r", (0, 1, 0), 0.0),
        ])
        keyframe_bones(rig, animated, frame)

    # Close the loop cleanly at frame NUM_FRAMES
    reset_pose(rig)
    apply_world_rotations(rig, [
        ("upperarm_l", (0, 1, 0), 8.0),
        ("lowerarm_l", (0, 1, 0), 0.0),
        ("upperarm_r", (0, 1, 0), -8.0),
        ("lowerarm_r", (0, 1, 0), 0.0),
    ])
    keyframe_bones(rig, animated, NUM_FRAMES)

    track = rig.animation_data.nla_tracks.new()
    track.name = "Idle"
    strip = track.strips.new(action.name, 1, action)
    strip.name = "Idle"
    rig.animation_data.action = None
    return action


def blend_dir(d0, d1, t):
    return (Vector(d0).lerp(Vector(d1), t)).normalized()


def aim_bone_world(rig, bone_name, target_dir):
    """Rotate bone by the shortest arc so its world length axis aligns with target_dir."""
    bpy.context.view_layer.update()
    pb = rig.pose.bones.get(bone_name)
    if pb is None:
        return
    pb.rotation_mode = "QUATERNION"
    m_world = (rig.matrix_world @ pb.matrix).to_3x3().normalized()
    cur_dir = m_world.col[1].normalized()
    tgt_dir = Vector(target_dir).normalized()
    q_delta = cur_dir.rotation_difference(tgt_dir)
    target_world = q_delta.to_matrix() @ m_world
    if pb.parent:
        parent_pose_world = (rig.matrix_world @ pb.parent.matrix).to_3x3().normalized()
        parent_rest_local = (pb.parent.bone.matrix_local.to_3x3().inverted() @ pb.bone.matrix_local.to_3x3()).normalized()
        rest_from_parent = parent_pose_world @ parent_rest_local
    else:
        rest_from_parent = (rig.matrix_world.to_3x3() @ pb.bone.matrix_local.to_3x3()).normalized()
    pb.rotation_quaternion = (rest_from_parent.inverted() @ target_world).to_quaternion().normalized()
    bpy.context.view_layer.update()


def roll_hand_palm_forward(rig, bone_name, forearm_axis_bone="lowerarm_l", amount=1.0):
    """Twist forearm/hand around its length axis so thumb points inward (-X) and pinky outward (+X).

    For the left hand facing -Y (+Z up), (index -> pinky) pointing +X places the palm facing -Y (forward).
    """
    bpy.context.view_layer.update()
    pb = rig.pose.bones.get(bone_name)
    pb_idx = rig.pose.bones.get("index_01_l")
    pb_pnk = rig.pose.bones.get("pinky_01_l")
    if not (pb and pb_idx and pb_pnk):
        return
    axis = (rig.matrix_world @ pb.matrix).to_3x3().col[1].normalized()
    p_idx = (rig.matrix_world @ pb_idx.matrix).translation
    p_pnk = (rig.matrix_world @ pb_pnk.matrix).translation
    cur_side = (p_pnk - p_idx)
    # Project onto plane perpendicular to bone axis
    cur_proj = (cur_side - axis * cur_side.dot(axis))
    tgt_side = Vector((1.0, 0.0, 0.0))
    tgt_proj = (tgt_side - axis * tgt_side.dot(axis))
    if cur_proj.length < 1e-5 or tgt_proj.length < 1e-5:
        return
    cur_proj.normalize()
    tgt_proj.normalize()
    angle = cur_proj.angle(tgt_proj)
    if cur_proj.cross(tgt_proj).dot(axis) < 0.0:
        angle = -angle
    q_twist = Quaternion(axis, angle * amount)
    m_world = (rig.matrix_world @ pb.matrix).to_3x3().normalized()
    target_world = q_twist.to_matrix() @ m_world
    if pb.parent:
        parent_pose_world = (rig.matrix_world @ pb.parent.matrix).to_3x3().normalized()
        parent_rest_local = (pb.parent.bone.matrix_local.to_3x3().inverted() @ pb.bone.matrix_local.to_3x3()).normalized()
        rest_from_parent = parent_pose_world @ parent_rest_local
    else:
        rest_from_parent = (rig.matrix_world.to_3x3() @ pb.bone.matrix_local.to_3x3()).normalized()
    pb.rotation_quaternion = (rest_from_parent.inverted() @ target_world).to_quaternion().normalized()
    bpy.context.view_layer.update()


def build_wave_action(rig):
    action = bpy.data.actions.new(name="Wave")
    rig.animation_data_create()
    rig.animation_data.action = action
    animated = ["spine_01", "spine_02", "spine_03", "neck_01", "head",
                "clavicle_l", "upperarm_l", "lowerarm_l", "hand_l",
                "upperarm_r", "lowerarm_r"]

    # Clean relaxed start/end directions and raised wave directions (world space, -Y forward, +Z up)
    upper_rest = (0.58, -0.02, -0.81)
    upper_wave = (0.92, -0.18, 0.34)
    lower_rest = (0.48, -0.14, -0.87)

    for frame in range(1, NUM_FRAMES + 1, 2):
        t = (frame - 1) / (NUM_FRAMES - 1)
        if t < 0.22:
            raise_amt = smoothstep(t / 0.22)
        elif t > 0.78:
            raise_amt = smoothstep((1.0 - t) / 0.22)
        else:
            raise_amt = 1.0

        if 0.18 < t < 0.82:
            w_t = (t - 0.18) / 0.64
            wave_osc = sin(w_t * 3.0 * 2.0 * pi) * raise_amt
        else:
            wave_osc = 0.0

        breath = sin(t * 2.0 * pi)
        reset_pose(rig)
        apply_world_rotations(rig, [
            ("spine_01", (0, 1, 0), -2.0 * raise_amt),
            ("spine_02", (1, 0, 0), 1.8 * breath),
            ("spine_03", (0, 1, 0), -1.8 * raise_amt),
            ("head", (0, 1, 0), -4.5 * raise_amt),
            ("head", (0, 0, 1), 6.0 * raise_amt + 1.8 * wave_osc),
            ("clavicle_l", (0, 1, 0), -7.0 * raise_amt),
            # Right arm stays relaxed outside the hip
            ("upperarm_r", (0, 1, 0), -8.0 + 1.5 * breath),
            ("lowerarm_r", (0, 1, 0), 0.0),
        ])

        # Aim left arm cleanly in world space (eliminates forearm/wrist twist)
        lower_wave = (0.24 * wave_osc, -0.12, 0.96)
        hand_wave = (0.36 * wave_osc, -0.06, 0.93)
        aim_bone_world(rig, "upperarm_l", blend_dir(upper_rest, upper_wave, raise_amt))
        aim_bone_world(rig, "lowerarm_l", blend_dir(lower_rest, lower_wave, raise_amt))
        if raise_amt > 0.05:
            aim_bone_world(rig, "hand_l", blend_dir(lower_rest, hand_wave, raise_amt))
            # Distribute pronation/supination twist naturally between forearm (65%) and wrist (100% remaining)
            roll_hand_palm_forward(rig, "lowerarm_l", amount=0.65 * raise_amt)
            roll_hand_palm_forward(rig, "hand_l", amount=1.0 * raise_amt)

        keyframe_bones(rig, animated, frame)

    track = rig.animation_data.nla_tracks.new()
    track.name = "Wave"
    strip = track.strips.new(action.name, 1, action)
    strip.name = "Wave"
    rig.animation_data.action = None
    return action


def setup_studio(scene, target_center, height):
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.eevee.taa_render_samples = 16
    scene.render.resolution_x = 480
    scene.render.resolution_y = 480
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.fps = FPS
    scene.frame_start = 1
    scene.frame_end = NUM_FRAMES

    world = bpy.data.worlds.new("StudioWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.09, 0.11, 0.14, 1.0)
        bg.inputs["Strength"].default_value = 1.0

    lights = [
        ("KeyLight", "AREA", (2.0, -2.6, height * 1.25), 160.0, 2.2, (1.0, 0.96, 0.90)),
        ("FillLight", "AREA", (-2.6, -1.8, height * 0.9), 75.0, 2.6, (0.78, 0.88, 1.0)),
        ("RimLight", "AREA", (0.0, 2.6, height * 1.3), 120.0, 1.8, (0.85, 0.95, 1.0)),
    ]
    for name, ltype, loc, energy, size, color in lights:
        ldata = bpy.data.lights.new(name, type=ltype)
        ldata.energy = energy
        ldata.color = color
        if hasattr(ldata, "size"):
            ldata.size = size
        lobj = bpy.data.objects.new(name, ldata)
        scene.collection.objects.link(lobj)
        lobj.location = loc
        lobj.rotation_euler = (target_center - lobj.location).to_track_quat("-Z", "Y").to_euler()

    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=1.2, depth=0.02, location=(0.0, 0.0, -0.01))
    floor = bpy.context.active_object
    floor.name = "PreviewFloor"
    fmat = bpy.data.materials.new("PreviewFloorMat")
    fmat.use_nodes = True
    fbsdf = fmat.node_tree.nodes.get("Principled BSDF")
    if fbsdf:
        fbsdf.inputs["Base Color"].default_value = (0.16, 0.19, 0.23, 1.0)
        fbsdf.inputs["Roughness"].default_value = 0.85
    floor.data.materials.append(fmat)

    cam_data = bpy.data.cameras.new("PreviewCamera")
    cam_data.lens = 45.0
    cam_obj = bpy.data.objects.new("PreviewCamera", cam_data)
    scene.collection.objects.link(cam_obj)
    # Front-3/4 angle so raised arm and face are both super clear
    cam_obj.location = Vector((0.85, -2.75, target_center.z + 0.18))
    cam_obj.rotation_euler = (target_center - cam_obj.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam_obj
    return cam_obj


def main():
    clear_scene()
    ensure_mpfb()

    from bl_ext.blender_org.mpfb.services.assetservice import AssetService
    from bl_ext.blender_org.mpfb.services.humanservice import HumanService
    from bl_ext.blender_org.mpfb.services.targetservice import TargetService

    macro = TargetService.get_default_macro_info_dict()
    macro["gender"] = 0.20
    macro["age"] = 0.45
    macro["muscle"] = 0.52
    macro["weight"] = 0.45
    macro["height"] = 0.55

    basemesh = HumanService.create_human(
        mask_helpers=True,
        detailed_helpers=True,
        extra_vertex_groups=True,
        feet_on_ground=True,
        scale=0.1,
        macro_detail_dict=macro,
    )
    basemesh.name = "MPFB_Human"

    # Lightweight 53-bone game_engine skeleton (ideal for Godot 4 / Android)
    rig = HumanService.add_builtin_rig(basemesh, "game_engine", import_weights=True)
    rig.name = "MPFB_GameRig"

    skin_path = AssetService.find_asset_absolute_path(
        "young_asian_female/young_asian_female.mhmat", asset_subdir="skins"
    )
    if skin_path:
        HumanService.set_character_skin(
            skin_path, basemesh, skin_type="GAMEENGINE", material_instances=False
        )

    attached = []
    for rel, subdir, atype in [
        ("low-poly/low-poly.mhclo", "eyes", "Eyes"),
        ("eyebrow002/eyebrow002.mhclo", "eyebrows", "Eyebrows"),
        ("eyelashes01/eyelashes01.mhclo", "eyelashes", "Eyelashes"),
        ("teeth_base/teeth_base.mhclo", "teeth", "Teeth"),
        ("ponytail01/ponytail01.mhclo", "hair", "Hair"),
        ("female_sportsuit01/female_sportsuit01.mhclo", "clothes", "Clothes"),
    ]:
        obj = add_asset(HumanService, AssetService, basemesh, rel, subdir, atype)
        if obj is not None:
            attached.append(obj)

    idle_action = build_idle_action(rig)
    wave_action = build_wave_action(rig)

    # Set Wave as the active preview action for rendering
    rig.animation_data.action = wave_action
    for track in rig.animation_data.nla_tracks:
        track.mute = True

    bbox_world = [basemesh.matrix_world @ Vector(corner) for corner in basemesh.bound_box]
    min_z = min(v.z for v in bbox_world)
    max_z = max(v.z for v in bbox_world)
    height = max(max_z - min_z, 1.0)
    center = Vector((0.12, 0.0, min_z + height * 0.56))

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    blend_path = OUT_DIR / "mpfb_anim.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(blend_path))
    print(f"[MPFB_ANIM] Saved {blend_path}")

    # Export GLB with both NLA tracks enabled
    rig.animation_data.action = None
    for track in rig.animation_data.nla_tracks:
        track.mute = False

    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    basemesh.select_set(True)
    for obj in attached:
        if obj.name in bpy.data.objects:
            obj.select_set(True)
    bpy.context.view_layer.objects.active = rig

    glb_path = OUT_DIR / "mpfb_anim.glb"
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
    print(f"[MPFB_ANIM] Exported {glb_path}")

    # Render Wave frames using fast EEVEE
    for track in rig.animation_data.nla_tracks:
        track.mute = True
    rig.animation_data.action = wave_action

    scene = bpy.context.scene
    setup_studio(scene, center, height)
    FRAMES_DIR.mkdir(parents=True, exist_ok=True)
    scene.render.filepath = str(FRAMES_DIR / "wave_")
    bpy.ops.render.render(animation=True)
    print(f"[MPFB_ANIM] Rendered {NUM_FRAMES} frames to {FRAMES_DIR}")


if __name__ == "__main__":
    main()
