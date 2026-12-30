"""Generate high-detail articulated mechanical player exoskeleton with swappable arm/leg/dorsal attachments:
    art/exoskeleton/exoskeleton.{blend,glb}

Coordinate convention:
    Feet/mag-lock soles rest at z = 0.0 (Blender) / Y = 0.0 (Godot).
    Forward = -Y (Blender) / +Z (Godot).
    Total height ~1.92 m, open-frame cockpit cage designed to wrap around a human pilot/operative.

Hierarchy / named nodes for runtime articulation & tool toggling:
    ExoRoot
      Pelvis
        Leg_L / Leg_R (HipServo, ThighTruss, HydraulicPistons, KneeCage, ShinFrame, MagLockFoot)
        SpineFrame
          TorsoCage (ChestBridge, CollarArch, PowerCore, ShoulderYoke)
          ThrusterPod_L / ThrusterPod_R
          LampMast_R
          ToolRack_L
          UpperArm_L -> Forearm_L -> Hand_L + Tool_WelderArm + Tool_ForearmShield
          UpperArm_R -> Forearm_R -> Hand_R + Tool_MagGrapple + Tool_RotaryCutter

Run from repository root:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/exoskeleton.py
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
    "Titanium":     ((0.68, 0.72, 0.74, 1.0), 0.76, 0.28, None, "panel"),
    "Gunmetal":     ((0.18, 0.21, 0.25, 1.0), 0.86, 0.34, None, "brushed"),
    "DarkFrame":    ((0.08, 0.095, 0.115, 1.0), 0.62, 0.42, None, "brushed"),
    "Chrome":       ((0.86, 0.89, 0.92, 1.0), 0.98, 0.10, None, None),
    "HazardAmber":  ((0.92, 0.56, 0.10, 1.0), 0.18, 0.30, None, "panel"),
    "Copper":       ((0.82, 0.44, 0.22, 1.0), 0.94, 0.22, None, "brushed"),
    "RubberGrip":   ((0.05, 0.055, 0.065, 1.0), 0.05, 0.72, None, "rubber"),
    "CyanCore":     ((0.20, 0.90, 1.0, 1.0),  0.0,  0.10, (0.22, 0.92, 1.0, 1.0), None),
    "AmberGlow":    ((1.0, 0.64, 0.14, 1.0),  0.0,  0.12, (1.0, 0.62, 0.12, 1.0), None),
    "WarmLamp":     ((1.0, 0.94, 0.80, 1.0),  0.0,  0.08, (1.0, 0.94, 0.82, 1.0), None),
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
        bsdf.inputs["Coat Weight"].default_value = 0.20 if e is None and name in ("Titanium", "HazardAmber") else 0.0
        bsdf.inputs["Coat Roughness"].default_value = 0.20
        if e is not None:
            bsdf.inputs["Emission Color"].default_value = e
            bsdf.inputs["Emission Strength"].default_value = 5.5
    if tex_style:
        blender_audit.apply_micro_pbr_maps(mat, style=tex_style, scale=2.6, normal_strength=0.26)
    return mat


def add_bevel(obj, width=0.006, segments=2):
    mod = obj.modifiers.new("Bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = radians(28.0)


def apply_mods(obj):
    bpy.context.view_layer.objects.active = obj
    for mod in list(obj.modifiers):
        try:
            bpy.ops.object.modifier_apply(modifier=mod.name)
        except Exception:
            pass


def box(name, loc, size, mat_name, rot=(0, 0, 0), bevel=0.006):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0:
        add_bevel(obj, width=bevel, segments=2)
    obj.data.materials.append(get_mat(mat_name))
    return obj


def cyl(name, loc, r, depth, mat_name, rot=(0, 0, 0), verts=20):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(get_mat(mat_name))
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def cone(name, loc, r1, r2, depth, mat_name, rot=(0, 0, 0), verts=22):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(get_mat(mat_name))
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def piston(name, p1, p2, outer_r=0.020, inner_r=0.011, mat_outer="Gunmetal", mat_inner="Chrome"):
    """Build a two-stage hydraulic piston connecting world points p1 and p2."""
    v1 = Vector(p1)
    v2 = Vector(p2)
    delta = v2 - v1
    length = max(delta.length, 0.02)
    mid = (v1 + v2) * 0.5
    quat = Vector((0, 0, 1)).rotation_difference(delta.normalized())
    rot = quat.to_euler()
    o_loc = v1 + delta * 0.34
    i_loc = v1 + delta * 0.68
    a = cyl(f"{name}_Barrel", o_loc, outer_r, length * 0.56, mat_outer, rot=rot, verts=16)
    b = cyl(f"{name}_Rod", i_loc, inner_r, length * 0.62, mat_inner, rot=rot, verts=14)
    c = box(f"{name}_EndA", v1, (outer_r * 2.1, outer_r * 2.1, outer_r * 1.4), "DarkFrame", rot=rot, bevel=0.003)
    d = box(f"{name}_EndB", v2, (outer_r * 1.9, outer_r * 1.9, outer_r * 1.3), "DarkFrame", rot=rot, bevel=0.003)
    return [a, b, c, d]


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


def build_exoskeleton():
    clear_scene()
    all_objs = []

    # 1. Pelvis / Hip Yoke (center z = 0.96 m)
    pelvis_parts = [
        box("PelvisRearBeam", (0.0, 0.21, 0.96), (0.52, 0.10, 0.12), "Gunmetal", bevel=0.010),
        box("PelvisRearPlate", (0.0, 0.26, 0.96), (0.34, 0.04, 0.16), "HazardAmber", bevel=0.008),
        box("PelvisBeltFront", (0.0, -0.17, 0.95), (0.50, 0.055, 0.09), "DarkFrame", bevel=0.006),
        box("PelvisBuckle", (0.0, -0.20, 0.95), (0.10, 0.03, 0.07), "HazardAmber", bevel=0.004),
    ]
    for side in (-1, 1):
        pelvis_parts.extend([
            box(f"HipArm_{side}", (side * 0.25, 0.02, 0.95), (0.06, 0.42, 0.09), "Gunmetal", bevel=0.008),
            cyl(f"HipServoDrum_{side}", (side * 0.28, 0.0, 0.94), 0.095, 0.11, "DarkFrame", rot=(0, radians(90), 0), verts=24),
            cyl(f"HipServoCap_{side}", (side * 0.34, 0.0, 0.94), 0.065, 0.025, "HazardAmber", rot=(0, radians(90), 0), verts=20),
            cyl(f"HipBolt_{side}", (side * 0.355, 0.0, 0.94), 0.024, 0.02, "Chrome", rot=(0, radians(90), 0), verts=12),
        ])
    pelvis = join_parts("Pelvis", pelvis_parts, pivot=(0.0, 0.0, 0.96))
    all_objs.append(pelvis)

    # 2. Spine & Open-Frame Torso Roll-Cage + Fusion Backpack
    spine_parts = [
        # Articulated lumbar spine column
        box("LumbarBase", (0.0, 0.22, 1.12), (0.18, 0.12, 0.24), "DarkFrame", bevel=0.008),
        box("UpperBackPlate", (0.0, 0.25, 1.40), (0.44, 0.11, 0.34), "Titanium", bevel=0.012),
        box("BackArmorCenter", (0.0, 0.32, 1.42), (0.28, 0.08, 0.28), "Gunmetal", bevel=0.010),
        # Glowing dorsal fusion power core
        cyl("PowerCoreOuter", (0.0, 0.38, 1.42), 0.085, 0.20, "DarkFrame", verts=20),
        cyl("PowerCoreGlow", (0.0, 0.385, 1.42), 0.062, 0.16, "CyanCore", verts=20),
        cyl("PowerRingTop", (0.0, 0.385, 1.50), 0.095, 0.025, "Copper", verts=20),
        cyl("PowerRingBot", (0.0, 0.385, 1.34), 0.095, 0.025, "Copper", verts=20),
        # Over-shoulder yoke arch
        box("ShoulderYokeRear", (0.0, 0.18, 1.58), (0.64, 0.12, 0.09), "Gunmetal", bevel=0.009),
        box("HeadHaloRear", (0.0, 0.20, 1.72), (0.28, 0.08, 0.14), "Titanium", bevel=0.008),
        box("HeadHaloTop", (0.0, 0.08, 1.84), (0.24, 0.26, 0.05), "DarkFrame", rot=(radians(-10), 0, 0), bevel=0.006),
        # Sternum chest harness bar (open front so pilot is visible)
        box("ChestHarnessBar", (0.0, -0.19, 1.36), (0.34, 0.06, 0.09), "HazardAmber", bevel=0.008),
        box("ChestSensor", (0.0, -0.225, 1.36), (0.08, 0.025, 0.05), "CyanCore", bevel=0.003),
    ]
    spine_parts.extend(piston("SpinePist_L", (-0.13, 0.24, 1.00), (-0.17, 0.24, 1.28), 0.022, 0.012))
    spine_parts.extend(piston("SpinePist_R", (0.13, 0.24, 1.00), (0.17, 0.24, 1.28), 0.022, 0.012))
    for side in (-1, 1):
        spine_parts.extend([
            # Curved shoulder cage bars framing pilot torso (connected cleanly from rear yoke to chest bar)
            box(f"ShoulderArch_{side}", (side * 0.24, 0.01, 1.56), (0.075, 0.42, 0.075), "Titanium", rot=(radians(6), 0, 0), bevel=0.008),
            box(f"ChestStrap_{side}", (side * 0.19, -0.19, 1.46), (0.055, 0.055, 0.24), "Gunmetal", rot=(radians(8), radians(-side * 12), 0), bevel=0.005),
            box(f"RibFrame_{side}", (side * 0.25, 0.02, 1.24), (0.05, 0.40, 0.055), "DarkFrame", bevel=0.005),
            box(f"ChestDrop_{side}", (side * 0.17, -0.19, 1.15), (0.048, 0.048, 0.42), "DarkFrame", bevel=0.005),
            # Shoulder servo turret housing
            cyl(f"ShoulderDrum_{side}", (side * 0.34, 0.02, 1.48), 0.098, 0.12, "Gunmetal", rot=(0, radians(90), 0), verts=24),
            cyl(f"ShoulderCap_{side}", (side * 0.405, 0.02, 1.48), 0.068, 0.024, "HazardAmber", rot=(0, radians(90), 0), verts=20),
            # Heavy pauldron guard
            box(f"Pauldron_{side}", (side * 0.38, 0.02, 1.59), (0.18, 0.26, 0.055), "Titanium", rot=(0, radians(side * 22), 0), bevel=0.008),
            box(f"PauldronTrim_{side}", (side * 0.43, -0.04, 1.57), (0.06, 0.16, 0.03), "HazardAmber", rot=(0, radians(side * 22), 0), bevel=0.004),
        ])
    torso = join_parts("TorsoCage", spine_parts, pivot=(0.0, 0.18, 1.04))
    attach(pelvis, torso)
    all_objs.append(torso)

    # 3. Dorsal EVA Thruster Pods (articulated left & right)
    for side, sname in ((-1, "L"), (1, "R")):
        tp = [
            box(f"ThrusterArm_{sname}", (side * 0.28, 0.34, 1.56), (0.18, 0.07, 0.07), "Gunmetal", rot=(0, radians(-side * 16), 0), bevel=0.006),
            box(f"ThrusterBody_{sname}", (side * 0.36, 0.38, 1.50), (0.14, 0.16, 0.26), "Titanium", bevel=0.008),
            cone(f"ThrusterBell_{sname}", (side * 0.36, 0.40, 1.32), 0.082, 0.042, 0.14, "DarkFrame", rot=(radians(12), 0, 0)),
            cone(f"ThrusterGlow_{sname}", (side * 0.36, 0.405, 1.29), 0.052, 0.018, 0.07, "CyanCore", rot=(radians(12), 0, 0)),
            box(f"ThrusterStripe_{sname}", (side * 0.432, 0.38, 1.54), (0.015, 0.11, 0.09), "HazardAmber", bevel=0.002),
        ]
        pod = join_parts(f"ThrusterPod_{sname}", tp, pivot=(side * 0.22, 0.32, 1.56))
        attach(torso, pod)
        all_objs.append(pod)

    # 4. Left Dorsal Tool Rack (spare canisters)
    rack_parts = [
        box("RackBracket", (-0.23, 0.35, 1.22), (0.14, 0.12, 0.05), "DarkFrame", bevel=0.005),
        cyl("Canister_1", (-0.21, 0.39, 1.28), 0.040, 0.24, "HazardAmber", verts=16),
        cyl("Canister_2", (-0.29, 0.39, 1.26), 0.036, 0.22, "Copper", verts=16),
        cyl("CanisterCap_1", (-0.21, 0.39, 1.405), 0.030, 0.025, "Chrome", verts=14),
        cyl("CanisterCap_2", (-0.29, 0.39, 1.375), 0.028, 0.025, "Chrome", verts=14),
    ]
    tool_rack = join_parts("ToolRack_L", rack_parts, pivot=(-0.20, 0.32, 1.22))
    attach(torso, tool_rack)
    all_objs.append(tool_rack)

    # 5. Right Over-Shoulder Articulated Spotlight / Lidar Mast
    lamp_parts = [
        box("LampMount", (0.26, 0.26, 1.66), (0.06, 0.08, 0.12), "DarkFrame", bevel=0.005),
        cyl("LampBoom", (0.29, 0.18, 1.80), 0.018, 0.24, "Gunmetal", rot=(radians(34), 0, 0), verts=14),
        box("LampHead", (0.29, 0.06, 1.89), (0.13, 0.11, 0.095), "Titanium", rot=(radians(-8), 0, 0), bevel=0.007),
        box("LampLens", (0.29, 0.002, 1.885), (0.09, 0.018, 0.065), "WarmLamp", rot=(radians(-8), 0, 0), bevel=0.002),
        cyl("LidarPuck", (0.22, 0.07, 1.91), 0.028, 0.045, "CyanCore", verts=16),
    ]
    lamp_mast = join_parts("LampMast_R", lamp_parts, pivot=(0.26, 0.26, 1.64))
    attach(torso, lamp_mast)
    all_objs.append(lamp_mast)

    # 6. Articulated Left & Right Arms + Attachments
    for side, sname in ((-1, "L"), (1, "R")):
        # Upper arm
        ua_parts = [
            box(f"UpperBeam_{sname}", (side * 0.42, 0.02, 1.30), (0.085, 0.10, 0.34), "Titanium", bevel=0.008),
            box(f"UpperFrame_{sname}", (side * 0.36, 0.02, 1.30), (0.045, 0.08, 0.30), "DarkFrame", bevel=0.005),
            cyl(f"ElbowDrum_{sname}", (side * 0.40, 0.02, 1.11), 0.072, 0.12, "Gunmetal", rot=(0, radians(90), 0), verts=22),
            cyl(f"ElbowCap_{sname}", (side * 0.465, 0.02, 1.11), 0.048, 0.02, "Copper", rot=(0, radians(90), 0), verts=18),
        ]
        ua_parts.extend(piston(f"BicepPist_{sname}", (side * 0.43, -0.05, 1.44), (side * 0.43, -0.06, 1.17), 0.018, 0.010))
        ua = join_parts(f"UpperArm_{sname}", ua_parts, pivot=(side * 0.38, 0.02, 1.48))
        attach(torso, ua)
        all_objs.append(ua)

        # Forearm
        fa_parts = [
            box(f"ForearmShell_{sname}", (side * 0.42, -0.08, 0.98), (0.105, 0.14, 0.24), "Titanium", rot=(radians(32), 0, 0), bevel=0.009),
            box(f"ForearmGuard_{sname}", (side * 0.48, -0.09, 0.99), (0.032, 0.10, 0.19), "HazardAmber", rot=(radians(32), 0, 0), bevel=0.005),
            cyl(f"WristCollar_{sname}", (side * 0.42, -0.17, 0.86), 0.060, 0.065, "DarkFrame", rot=(radians(32), 0, 0), verts=20),
        ]
        fa_parts.extend(piston(f"ForePist_{sname}", (side * 0.44, 0.07, 1.10), (side * 0.44, -0.06, 0.90), 0.016, 0.009))
        fa = join_parts(f"Forearm_{sname}", fa_parts, pivot=(side * 0.40, 0.02, 1.11))
        attach(ua, fa)
        all_objs.append(fa)

        # Mechanical 3-finger gauntlet hand
        h_parts = [
            box(f"Palm_{sname}", (side * 0.42, -0.22, 0.80), (0.095, 0.10, 0.085), "Gunmetal", rot=(radians(28), 0, 0), bevel=0.006),
        ]
        for fi, fx_off in enumerate((-0.032, 0.0, 0.032)):
            h_parts.append(box(f"Finger_{sname}_{fi}", (side * 0.42 + fx_off, -0.27, 0.74), (0.022, 0.032, 0.095), "RubberGrip", rot=(radians(18), 0, 0), bevel=0.003))
        h_parts.append(box(f"Thumb_{sname}", (side * 0.36, -0.23, 0.76), (0.026, 0.04, 0.075), "RubberGrip", rot=(radians(28), radians(side * 24), 0), bevel=0.003))
        hand = join_parts(f"Hand_{sname}", h_parts, pivot=(side * 0.42, -0.17, 0.86))
        attach(fa, hand)
        all_objs.append(hand)

        # Specialized arm attachments!
        if sname == "L":
            # Left Arm Attachment 1: Plasma Arc Welder / Cutter (bolted flush to forearm)
            welder = join_parts("Tool_WelderArm", [
                box("WeldMount", (-0.49, -0.09, 0.98), (0.085, 0.12, 0.10), "DarkFrame", rot=(radians(32), 0, 0), bevel=0.005),
                cyl("WeldBody", (-0.52, -0.19, 0.92), 0.036, 0.24, "Gunmetal", rot=(radians(62), 0, 0), verts=16),
                cyl("WeldCoil", (-0.52, -0.28, 0.87), 0.042, 0.065, "Copper", rot=(radians(62), 0, 0), verts=18),
                cone("WeldNozzle", (-0.52, -0.35, 0.83), 0.028, 0.010, 0.09, "Chrome", rot=(radians(62), 0, 0)),
                cyl("WeldArc", (-0.52, -0.395, 0.805), 0.012, 0.03, "CyanCore", rot=(radians(62), 0, 0), verts=12),
            ], pivot=(-0.47, -0.09, 0.99))
            attach(fa, welder)
            all_objs.append(welder)

            # Left Arm Attachment 2: Deployable Forearm Ballistic Shield Brace
            shield = join_parts("Tool_ForearmShield", [
                box("ShieldPlate", (-0.52, -0.04, 1.06), (0.032, 0.26, 0.34), "Titanium", rot=(radians(24), radians(8), 0), bevel=0.007),
                box("ShieldStripe", (-0.54, -0.04, 1.06), (0.012, 0.22, 0.075), "HazardAmber", rot=(radians(24), radians(8), 0), bevel=0.003),
                box("ShieldRibTop", (-0.535, 0.02, 1.18), (0.018, 0.20, 0.03), "Gunmetal", rot=(radians(24), radians(8), 0), bevel=0.003),
                box("ShieldRibBot", (-0.535, -0.10, 0.94), (0.018, 0.20, 0.03), "Gunmetal", rot=(radians(24), radians(8), 0), bevel=0.003),
            ], pivot=(-0.48, -0.04, 1.04))
            attach(fa, shield)
            all_objs.append(shield)
        else:
            # Right Arm Attachment 1: Tri-Prong Magnetic Grapple Clamp (bolted flush to forearm)
            grap_parts = [
                box("GrapMount", (0.49, -0.10, 0.98), (0.085, 0.12, 0.10), "DarkFrame", rot=(radians(32), 0, 0), bevel=0.005),
                cyl("GrapRing", (0.52, -0.21, 0.90), 0.056, 0.05, "Copper", rot=(radians(62), 0, 0), verts=20),
                cyl("GrapCore", (0.52, -0.22, 0.895), 0.032, 0.04, "CyanCore", rot=(radians(62), 0, 0), verts=16),
            ]
            for gi in range(3):
                ang = gi * (2.0 * pi / 3.0)
                ox = cos(ang) * 0.050
                oz = sin(ang) * 0.050
                grap_parts.append(box(f"GrapProng_{gi}", (0.52 + ox, -0.29, 0.855 + oz), (0.018, 0.14, 0.024), "Titanium", rot=(radians(32), 0, 0), bevel=0.003))
            grapple = join_parts("Tool_MagGrapple", grap_parts, pivot=(0.47, -0.09, 0.99))
            attach(fa, grapple)
            all_objs.append(grapple)

            # Right Arm Attachment 2: Industrial Rotary Breaching Cutter
            cutter = join_parts("Tool_RotaryCutter", [
                box("CutArm", (0.52, -0.05, 1.06), (0.055, 0.16, 0.08), "Gunmetal", rot=(radians(22), 0, 0), bevel=0.005),
                cyl("CutDisc", (0.56, -0.16, 1.04), 0.125, 0.018, "Chrome", rot=(0, radians(90), 0), verts=32),
                cyl("CutHub", (0.56, -0.16, 1.04), 0.048, 0.034, "HazardAmber", rot=(0, radians(90), 0), verts=20),
                box("CutGuard", (0.56, -0.10, 1.13), (0.042, 0.18, 0.09), "Titanium", rot=(radians(-28), 0, 0), bevel=0.006),
            ], pivot=(0.48, -0.06, 1.04))
            attach(fa, cutter)
            all_objs.append(cutter)

    # 7. Articulated Left & Right Mechanical Legs (feet flush at z = 0.0!)
    for side, sname in ((-1, "L"), (1, "R")):
        lx = side * 0.24
        leg_parts = [
            # Thigh outer truss & armor
            box(f"ThighBeam_{sname}", (lx + side * 0.04, 0.0, 0.72), (0.08, 0.11, 0.42), "Titanium", bevel=0.009),
            box(f"ThighGuard_{sname}", (lx + side * 0.01, -0.10, 0.74), (0.14, 0.055, 0.28), "Gunmetal", rot=(radians(6), 0, 0), bevel=0.008),
            box(f"ThighStripe_{sname}", (lx + side * 0.085, 0.0, 0.72), (0.018, 0.07, 0.24), "HazardAmber", bevel=0.003),
            # Knee servo drum & armored guard
            cyl(f"KneeDrum_{sname}", (lx + side * 0.02, -0.01, 0.50), 0.078, 0.13, "DarkFrame", rot=(0, radians(90), 0), verts=22),
            box(f"KneeGuard_{sname}", (lx, -0.115, 0.50), (0.135, 0.065, 0.145), "HazardAmber", bevel=0.008),
            cyl(f"KneeCap_{sname}", (lx + side * 0.09, -0.01, 0.50), 0.050, 0.022, "Chrome", rot=(0, radians(90), 0), verts=18),
            # Shin structural frame & calf brace
            box(f"ShinOuter_{sname}", (lx + side * 0.04, 0.02, 0.28), (0.072, 0.10, 0.40), "Titanium", bevel=0.008),
            box(f"ShinFront_{sname}", (lx, -0.09, 0.27), (0.125, 0.045, 0.34), "Gunmetal", bevel=0.007),
            box(f"ShinCalf_{sname}", (lx, 0.10, 0.30), (0.11, 0.06, 0.26), "DarkFrame", bevel=0.007),
            # Ankle universal joint
            cyl(f"AnkleDrum_{sname}", (lx, 0.0, 0.095), 0.058, 0.14, "DarkFrame", rot=(0, radians(90), 0), verts=20),
            # Heavy magnetic-lock boot frame (sole at z = 0.0)
            box(f"FootSole_{sname}", (lx, -0.05, 0.026), (0.175, 0.34, 0.052), "DarkFrame", bevel=0.007),
            box(f"FootToeGuard_{sname}", (lx, -0.16, 0.075), (0.16, 0.12, 0.065), "HazardAmber", rot=(radians(18), 0, 0), bevel=0.007),
            box(f"FootMagPadF_{sname}", (lx, -0.14, 0.004), (0.12, 0.08, 0.008), "AmberGlow", bevel=0.002),
            box(f"FootMagPadR_{sname}", (lx, 0.07, 0.004), (0.12, 0.07, 0.008), "AmberGlow", bevel=0.002),
            box(f"FootHeelBrace_{sname}", (lx, 0.10, 0.08), (0.14, 0.07, 0.08), "Titanium", bevel=0.006),
        ]
        # Dual hydraulic actuator pistons on thigh & calf
        leg_parts.extend(piston(f"ThighPist_{sname}", (lx + side * 0.06, 0.09, 0.90), (lx + side * 0.06, 0.09, 0.54), 0.022, 0.012))
        leg_parts.extend(piston(f"CalfPist_{sname}", (lx + side * 0.03, 0.12, 0.48), (lx + side * 0.03, 0.12, 0.11), 0.020, 0.011))
        leg = join_parts(f"Leg_{sname}", leg_parts, pivot=(lx, 0.0, 0.94))
        attach(pelvis, leg)
        all_objs.append(leg)

    out_dir = ART_DIR / "exoskeleton"
    out_dir.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in all_objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = pelvis

    metrics = blender_audit.collect_scene_metrics(all_objs)
    metrics["nodes"] = [o.name for o in all_objs]
    bpy.ops.wm.save_as_mainfile(filepath=str(out_dir / "exoskeleton.blend"))
    glb_path = out_dir / "exoskeleton.glb"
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
    metrics["asset_id"] = "exoskeleton"
    print(f"[EXOSKELETON] exoskeleton: {glb_kb} KB | {metrics['verts']} v / {metrics['tris']} t | nodes={len(all_objs)} | size={metrics['size_m']} m | min={metrics['min_m']}")

    target = Vector(metrics["center_m"])
    sx, sy, sz = metrics["size_m"]
    radius = max(sx, sy, sz) * 0.54
    blender_audit.render_orbit_views(
        out_dir / "renders",
        target=target,
        radius=radius,
        views=[
            ("front", 0, 8, 3.85),
            ("three_quarter", 34, 14, 3.85),
            ("right", 90, 10, 3.85),
            ("back", 180, 12, 3.85),
        ],
        res_x=760,
        res_y=640,
        add_floor=True,
    )
    blender_audit.write_audit_json(out_dir / "audit.json", metrics)


if __name__ == "__main__":
    build_exoskeleton()
