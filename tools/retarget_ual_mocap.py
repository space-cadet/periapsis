"""Retarget CC0 Quaternius Universal Animation Library (53-bone Rigify DEF-) clips
onto Asterion MPFB2 53-bone game_engine characters and re-export their GLBs.

Run from repository root:
    /Applications/Blender.app/Contents/MacOS/Blender -b --python-exit-code 1 -P tools/retarget_ual_mocap.py -- crew_security
"""
from pathlib import Path
import sys
import bpy
from mathutils import Matrix, Vector

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools"))
import blender_audit

UAL_GLTF = REPO_ROOT / "art" / "_mocap" / "AnimationLibrary_Godot_Standard.gltf"
ART_DIR = REPO_ROOT / "art"

# Target clip name -> UAL source animation name
CLIP_MAP = [
    ("Idle", "Idle_Loop"),
    ("Walk", "Walk_Loop"),
    ("Talk", "Idle_Talking_Loop"),
    ("Float", "Swim_Idle_Loop"),
]

# Complete 53-bone mapping: MPFB2 game_engine -> UAL Rigify DEF-
BONE_MAP = [
    ("pelvis", "DEF-hips"),
    ("spine_01", "DEF-spine.001"),
    ("spine_02", "DEF-spine.002"),
    ("spine_03", "DEF-spine.003"),
    ("neck_01", "DEF-neck"),
    ("head", "DEF-head"),
    ("clavicle_l", "DEF-shoulder.L"),
    ("upperarm_l", "DEF-upper_arm.L"),
    ("lowerarm_l", "DEF-forearm.L"),
    ("hand_l", "DEF-hand.L"),
    ("clavicle_r", "DEF-shoulder.R"),
    ("upperarm_r", "DEF-upper_arm.R"),
    ("lowerarm_r", "DEF-forearm.R"),
    ("hand_r", "DEF-hand.R"),
    ("thigh_l", "DEF-thigh.L"),
    ("calf_l", "DEF-shin.L"),
    ("foot_l", "DEF-foot.L"),
    ("ball_l", "DEF-toe.L"),
    ("thigh_r", "DEF-thigh.R"),
    ("calf_r", "DEF-shin.R"),
    ("foot_r", "DEF-foot.R"),
    ("ball_r", "DEF-toe.R"),
]
# Add fingers
for side, su in (("l", "L"), ("r", "R")):
    for src_f, tgt_f in (("f_index", "index"), ("f_middle", "middle"), ("f_ring", "ring"), ("f_pinky", "pinky"), ("thumb", "thumb")):
        for idx in ("01", "02", "03"):
            BONE_MAP.append((f"{tgt_f}_{idx}_{side}", f"DEF-{src_f}.{idx}.{su}"))


def _find_action(prefix: str):
    # Exact match or Blender numeric suffix only — never substring (so Idle_Loop != Crouch_Idle_Loop!)
    for a in bpy.data.actions:
        if a.name == prefix:
            return a
    for a in bpy.data.actions:
        if a.name.startswith(prefix + "."):
            return a
    return None


def _bone_world_dir(arm_obj, bone):
    v = arm_obj.matrix_world.to_3x3() @ (bone.tail_local - bone.head_local)
    return v.normalized() if v.length > 1e-6 else Vector((0, 0, 1))


def retarget_character(char_id: str, render_check: bool = False):
    char_dir = ART_DIR / char_id
    blend_path = char_dir / f"{char_id}.blend"
    glb_path = char_dir / f"{char_id}.glb"
    if not blend_path.exists():
        print(f"[RETARGET] Missing {blend_path}")
        return False

    bpy.ops.wm.open_mainfile(filepath=str(blend_path))
    tgt_rig = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    if tgt_rig is None:
        print(f"[RETARGET] No target armature in {char_id}")
        return False

    # Clear old synthetic NLA tracks AND purge old actions so new CC0 clips get exact names (no .001!)
    tgt_rig.animation_data_create()
    tgt_rig.animation_data.action = None
    for tr in list(tgt_rig.animation_data.nla_tracks):
        tgt_rig.animation_data.nla_tracks.remove(tr)
    for old_act in list(bpy.data.actions):
        bpy.data.actions.remove(old_act, do_unlink=True)

    # Remove any leftover audit floor Cylinder saved by a previous preview run
    for o in list(bpy.data.objects):
        dname = o.data.name if o.data else ""
        if o.name.startswith(("_Audit", "Cylinder")) or dname.startswith(("_Audit", "Cylinder")):
            bpy.data.objects.remove(o, do_unlink=True)

    # Record existing objects so we can cleanly delete UAL import afterwards
    existing_objs = set(bpy.data.objects)
    existing_actions = set(bpy.data.actions)

    bpy.ops.import_scene.gltf(filepath=str(UAL_GLTF))
    new_objs = [o for o in bpy.data.objects if o not in existing_objs]
    src_rig = next((o for o in new_objs if o.type == "ARMATURE"), None)
    if src_rig is None:
        print("[RETARGET] Failed to import UAL armature")
        return False

    # Reset both rigs to rest pose and precompute world rest matrices & direction alignment
    bpy.context.view_layer.update()
    src_rest_w = {}
    tgt_rest_w = {}
    align_w = {}
    valid_map = []
    for tb, sb in BONE_MAP:
        if tb in tgt_rig.data.bones and sb in src_rig.data.bones:
            s_bone = src_rig.data.bones[sb]
            t_bone = tgt_rig.data.bones[tb]
            sr = (src_rig.matrix_world @ s_bone.matrix_local).to_3x3().normalized()
            tr = (tgt_rig.matrix_world @ t_bone.matrix_local).to_3x3().normalized()
            src_rest_w[sb] = sr
            tgt_rest_w[tb] = tr
            # Align target bone rest direction onto source rest direction (handles T-pose vs A-pose!)
            if tb.startswith(("upperarm_", "lowerarm_", "hand_", "thigh_", "calf_", "foot_")):
                s_dir = _bone_world_dir(src_rig, s_bone)
                t_dir = _bone_world_dir(tgt_rig, t_bone)
                align_w[tb] = t_dir.rotation_difference(s_dir).to_matrix()
            else:
                align_w[tb] = Matrix.Identity(3)
            valid_map.append((tb, sb))

    # Height ratio for pelvis bob/sway scaling
    s_hip_z = (src_rig.matrix_world @ src_rig.data.bones["DEF-hips"].head_local).z
    t_hip_z = (tgt_rig.matrix_world @ tgt_rig.data.bones["pelvis"].head_local).z
    hip_scale = (t_hip_z / s_hip_z) if s_hip_z > 0.1 else 1.0
    s_hip_rest_pos = src_rig.matrix_world @ src_rig.data.bones["DEF-hips"].head_local
    t_hip_rest_pos = tgt_rig.matrix_world @ tgt_rig.data.bones["pelvis"].head_local
    t_mw_inv_3 = tgt_rig.matrix_world.to_3x3().inverted()
    t_mw_inv = tgt_rig.matrix_world.inverted()

    baked_names = []
    baked_actions = set()
    preview_walk_action = None

    for tgt_name, src_name in CLIP_MAP:
        src_act = _find_action(src_name)
        if src_act is None:
            print(f"[RETARGET] Warning: UAL clip '{src_name}' not found")
            continue
        src_rig.animation_data_create()
        src_rig.animation_data.action = src_act
        f_start = int(round(src_act.frame_range[0]))
        f_end = int(round(src_act.frame_range[1]))
        step = 1 if (f_end - f_start) <= 48 else 2

        new_act = bpy.data.actions.new(name=tgt_name)
        tgt_rig.animation_data.action = new_act

        for f in range(f_start, f_end + 1, step):
            bpy.context.scene.frame_set(f)

            # Transfer hip bob/sway position delta in world space
            s_hip_pos = src_rig.matrix_world @ src_rig.pose.bones["DEF-hips"].head
            hip_delta = (s_hip_pos - s_hip_rest_pos) * hip_scale
            t_hip_target_pos = t_hip_rest_pos + hip_delta

            # Transfer each bone rotation in topological order (track computed world poses in-memory)
            computed_pose_3 = {}
            for tb, sb in valid_map:
                spb = src_rig.pose.bones[sb]
                tpb = tgt_rig.pose.bones[tb]
                # Keep wrists/fingers relaxed in forearm space to prevent Rigify->MPFB2 roll twist
                if tb in ("hand_l", "hand_r") or tb.startswith(("index_", "middle_", "ring_", "pinky_", "thumb_")):
                    pname = tpb.parent.name if tpb.parent else ""
                    if pname in computed_pose_3:
                        t_pose_3 = computed_pose_3[pname] @ tgt_rest_w[pname].inverted() @ tgt_rest_w[tb]
                    else:
                        s_pose_3 = (src_rig.matrix_world @ spb.matrix).to_3x3().normalized()
                        delta_w = s_pose_3 @ src_rest_w[sb].inverted()
                        t_pose_3 = t_mw_inv_3 @ (delta_w @ align_w[tb] @ tgt_rest_w[tb])
                else:
                    s_pose_3 = (src_rig.matrix_world @ spb.matrix).to_3x3().normalized()
                    delta_w = s_pose_3 @ src_rest_w[sb].inverted()
                    t_target_3 = delta_w @ align_w[tb] @ tgt_rest_w[tb]
                    t_pose_3 = t_mw_inv_3 @ t_target_3
                computed_pose_3[tb] = t_pose_3
                if tb == "pelvis":
                    mat = t_pose_3.to_4x4()
                    mat.translation = t_mw_inv @ t_hip_target_pos
                    tpb.matrix = mat
                    tpb.keyframe_insert(data_path="location", frame=f)
                else:
                    # Convert desired armature-space rotation directly to local bone quaternion
                    if tpb.parent:
                        pname = tpb.parent.name
                        parent_pose_3 = computed_pose_3.get(pname, tpb.parent.matrix.to_3x3())
                        rest_rel_3 = tpb.bone.parent.matrix_local.to_3x3().inverted() @ tpb.bone.matrix_local.to_3x3()
                        local_3 = rest_rel_3.inverted() @ parent_pose_3.inverted() @ t_pose_3
                    else:
                        local_3 = tpb.bone.matrix_local.to_3x3().inverted() @ t_pose_3
                    tpb.rotation_quaternion = local_3.to_quaternion()
                tpb.keyframe_insert(data_path="rotation_quaternion", frame=f)

        track = tgt_rig.animation_data.nla_tracks.new()
        track.name = tgt_name
        strip = track.strips.new(new_act.name, f_start, new_act)
        strip.name = tgt_name
        tgt_rig.animation_data.action = None
        baked_names.append(tgt_name)
        baked_actions.add(new_act)
        if tgt_name == "Walk":
            preview_walk_action = new_act
        print(f"[RETARGET] {char_id}: baked {tgt_name} <- {src_act.name} ({f_start}..{f_end}, step={step})")

    # Delete temporary UAL objects & actions
    for o in new_objs:
        if o.name in bpy.data.objects:
            bpy.data.objects.remove(o, do_unlink=True)
    for a in list(bpy.data.actions):
        if a not in existing_actions and a not in baked_actions:
            bpy.data.actions.remove(a)

    # Ensure opaque non-BLEND setting for solid materials before glTF export
    for mat in bpy.data.materials:
        lname = mat.name.lower()
        if any(k in lname for k in ("body", "suit", "shoes", "low-poly")):
            if mat.use_nodes:
                bsdf = mat.node_tree.nodes.get("Principled BSDF")
                if bsdf and "Alpha" in bsdf.inputs:
                    for lk in list(bsdf.inputs["Alpha"].links):
                        mat.node_tree.links.remove(lk)
                    bsdf.inputs["Alpha"].default_value = 1.0
            if hasattr(mat, "blend_method"):
                mat.blend_method = "OPAQUE"

    # Collect character objects BEFORE optional audit floor rendering so _Audit/Cylinder is never exported
    export_objs = [
        o for o in bpy.data.objects
        if o.type in ("ARMATURE", "MESH")
        and not o.name.startswith(("_Audit", "Cylinder"))
        and not (o.data and o.data.name.startswith(("_Audit", "Cylinder")))
    ]

    # Save clean blend file BEFORE adding temporary render_check floor
    bpy.ops.wm.save_as_mainfile(filepath=str(blend_path))

    # Optional visual check of Walk mid-stride (front + right side!)
    if render_check and preview_walk_action is not None:
        for tr in tgt_rig.animation_data.nla_tracks:
            tr.mute = True
        tgt_rig.animation_data.action = preview_walk_action
        mid_f = int((preview_walk_action.frame_range[0] + preview_walk_action.frame_range[1]) * 0.25)
        bpy.context.scene.frame_set(mid_f)
        bpy.context.view_layer.update()
        blender_audit.render_orbit_views(
            char_dir / "renders",
            target=Vector((0.0, 0.0, 0.90)),
            radius=0.95,
            views=[("walk_front", 0, 6, 3.0), ("walk_side", 90, 4, 3.0)],
            res_x=520,
            res_y=520,
            add_floor=True,
        )
        tgt_rig.animation_data.action = None
        for tr in tgt_rig.animation_data.nla_tracks:
            tr.mute = False

    # Select only character objects & export GLB
    bpy.ops.object.select_all(action="DESELECT")
    for o in export_objs:
        if o.name in bpy.data.objects:
            o.select_set(True)
    bpy.context.view_layer.objects.active = tgt_rig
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
    print(f"[RETARGET] Exported {glb_path.name} ({round(glb_path.stat().st_size/1024.0, 1)} KB) | clips={baked_names}")
    return True


def main():
    argv = sys.argv
    targets = argv[argv.index("--") + 1:] if "--" in argv else ["mpfb_anya", "crew_engineer", "crew_security", "crew_scientist"]
    for i, cid in enumerate(targets):
        retarget_character(cid, render_check=(i == 0))


if __name__ == "__main__":
    main()
