"""Generate sleek, rounded articulated industrial maintenance & welding service robot:
    art/welder_bot/welder_bot.{blend,glb}

Sculpted aerospace silhouette (rounded domed chassis, teardrop optical head with gimbal visor ring,
pill-shaped rear battery pod, curved fender cowls, sculpted limb fairings, smooth rubber oval tracks).

Named articulated nodes for runtime animation:
    Chassis -> HeadUnit, BeaconDome, Arm_L (Welder), Arm_R (Clamp), BatteryPack

Run from repository root:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/welder_bot.py
"""
from math import radians
from pathlib import Path
import sys
import bpy
from mathutils import Vector

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools"))
import blender_audit

ART_DIR = REPO_ROOT / "art"

PALETTE = {
    "SafetyAmber": ((0.94, 0.60, 0.10, 1.0), 0.18, 0.26, None, "panel"),
    "Gunmetal":    ((0.18, 0.21, 0.25, 1.0), 0.86, 0.28, None, "brushed"),
    "DarkFrame":   ((0.08, 0.095, 0.115, 1.0), 0.70, 0.36, None, "brushed"),
    "Titanium":    ((0.76, 0.78, 0.80, 1.0), 0.62, 0.24, None, "panel"),
    "Copper":      ((0.82, 0.44, 0.22, 1.0), 0.94, 0.20, None, "brushed"),
    "Chrome":      ((0.88, 0.90, 0.93, 1.0), 0.98, 0.09, None, None),
    "Rubber":      ((0.05, 0.055, 0.065, 1.0), 0.04, 0.74, None, "rubber"),
    "EyeCyan":     ((0.20, 0.92, 1.0, 1.0),  0.0,  0.10, (0.22, 0.94, 1.0, 1.0), None),
    "BeaconAmber": ((1.0, 0.56, 0.08, 1.0),  0.0,  0.14, (1.0, 0.58, 0.10, 1.0), None),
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
        bsdf.inputs["Coat Weight"].default_value = 0.28 if e is None and name in ("SafetyAmber", "Titanium") else 0.0
        bsdf.inputs["Coat Roughness"].default_value = 0.16
        if e is not None:
            bsdf.inputs["Emission Color"].default_value = e
            bsdf.inputs["Emission Strength"].default_value = 5.4
    if tex_style:
        blender_audit.apply_micro_pbr_maps(mat, style=tex_style, scale=2.6, normal_strength=0.20)
    return mat


def smooth(obj):
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def capsule_x(name, loc, radius, length, mat_name, rot=(0, 0, 0), segs=24, rings=14):
    """Smooth rounded capsule/pill aligned along Y by default (use rot to orient)."""
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=1.0, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = (radius, length * 0.5, radius)
    obj.rotation_euler = rot
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    obj.data.materials.append(get_mat(mat_name))
    return smooth(obj)


def rounded_box(name, loc, size, mat_name, rot=(0, 0, 0), bevel=0.055, segs=4):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = segs
        mod.limit_method = "NONE"
    obj.data.materials.append(get_mat(mat_name))
    return smooth(obj)


def cyl(name, loc, r1, r2, depth, mat_name, rot=(0, 0, 0), verts=24):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(get_mat(mat_name))
    return smooth(obj)


def sphere(name, loc, scale, mat_name, rot=(0, 0, 0), segs=28, rings=18):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    obj.data.materials.append(get_mat(mat_name))
    return smooth(obj)


def torus(name, loc, major_r, minor_r, mat_name, rot=(0, 0, 0), maj_seg=28, min_seg=12):
    bpy.ops.mesh.primitive_torus_add(
        major_radius=major_r, minor_radius=minor_r,
        major_segments=maj_seg, minor_segments=min_seg,
        location=loc, rotation=rot,
    )
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(get_mat(mat_name))
    return smooth(obj)


def track_pod(side):
    """Smooth stadium-shaped rubber track pod (bottom flush at z = 0.0) with curved fender & road wheels."""
    tx = side * 0.35
    parts = [
        # Stadium rubber belt built from rounded box + front/rear drive drum cylinders
        rounded_box(f"TrackBeltMid_{side}", (tx, 0.0, 0.14), (0.155, 0.56, 0.28), "Rubber", bevel=0.042, segs=3),
        cyl(f"TrackEndF_{side}", (tx, -0.26, 0.14), 0.14, 0.14, 0.155, "Rubber", rot=(0, radians(90), 0), verts=26),
        cyl(f"TrackEndR_{side}", (tx, 0.26, 0.14), 0.14, 0.14, 0.155, "Rubber", rot=(0, radians(90), 0), verts=26),
        # Sculpted curved aerospace fender shell over top half
        sphere(f"TrackFender_{side}", (tx, 0.0, 0.23), (0.115, 0.44, 0.105), "Gunmetal", segs=24, rings=14),
        # Outer hub bar linking axles smoothly
        rounded_box(f"AxleRail_{side}", (tx + side * 0.072, 0.0, 0.14), (0.042, 0.58, 0.09), "DarkFrame", bevel=0.018, segs=3),
    ]
    for wy, r_w in ((-0.26, 0.108), (0.0, 0.096), (0.26, 0.108)):
        parts.append(cyl(f"Wheel_{side}_{wy}", (tx + side * 0.068, wy, 0.14), r_w, r_w, 0.062, "Titanium", rot=(0, radians(90), 0), verts=22))
        parts.append(cyl(f"Hub_{side}_{wy}", (tx + side * 0.102, wy, 0.14), r_w * 0.42, r_w * 0.42, 0.022, "SafetyAmber", rot=(0, radians(90), 0), verts=18))
    return parts


def join_parts(name: str, parts: list, pivot=None):
    for obj in parts:
        bpy.context.view_layer.objects.active = obj
        for mod in list(obj.modifiers):
            try:
                bpy.ops.object.modifier_apply(modifier=mod.name)
            except Exception:
                pass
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


def build_welder_bot():
    """Sleek rounded tracked industrial maintenance & welding robot (~1.12 m tall, treads flush at z = 0)."""
    clear_scene()
    all_objs = []

    chassis_parts = [
        # Smooth contoured lower belly pan
        sphere("LowerHull", (0.0, 0.0, 0.27), (0.31, 0.39, 0.14), "Gunmetal", segs=28, rings=16),
        # Tubular curved front bumper bar
        torus("FrontBumper", (0.0, -0.25, 0.23), 0.22, 0.036, "SafetyAmber", rot=(0, 0, 0), maj_seg=28, min_seg=12),
        # Sculpted egg/domed aerospace torso shell (distinctly non-boxy!)
        sphere("TorsoCore", (0.0, -0.01, 0.52), (0.29, 0.27, 0.25), "SafetyAmber", segs=32, rings=20),
        # Dark equatorial waist collar ring
        torus("WaistRing", (0.0, -0.01, 0.40), 0.26, 0.034, "DarkFrame", maj_seg=32, min_seg=12),
        # Curved titanium chest cowling dome & circular vent badge
        sphere("ChestCowl", (0.0, -0.17, 0.53), (0.20, 0.13, 0.15), "Titanium", segs=28, rings=16),
        torus("ChestRing", (0.0, -0.285, 0.52), 0.072, 0.014, "DarkFrame", rot=(radians(90), 0, 0), maj_seg=24, min_seg=10),
        cyl("ChestCoreGlow", (0.0, -0.29, 0.52), 0.052, 0.052, 0.025, "EyeCyan", rot=(radians(90), 0, 0), verts=22),
        # Smooth shoulder socket cowls flanking torso
        sphere("ShldCowl_L", (-0.27, -0.03, 0.57), (0.095, 0.105, 0.098), "Titanium", segs=22, rings=14),
        sphere("ShldCowl_R", (0.27, -0.03, 0.57), (0.095, 0.105, 0.098), "Titanium", segs=22, rings=14),
    ]
    for side in (-1, 1):
        chassis_parts.extend(track_pod(side))

    chassis = join_parts("Chassis", chassis_parts, pivot=(0.0, 0.0, 0.0))
    all_objs.append(chassis)

    # Rounded teardrop optical sensor head with gimbal ring
    head = join_parts("HeadUnit", [
        cyl("Neck", (0.0, -0.01, 0.75), 0.088, 0.068, 0.11, "DarkFrame", verts=24),
        torus("NeckCollar", (0.0, -0.01, 0.79), 0.082, 0.016, "Copper", maj_seg=24, min_seg=10),
        # Sculpted oval helmet dome
        sphere("HeadDome", (0.0, -0.03, 0.90), (0.185, 0.165, 0.125), "Titanium", segs=30, rings=18),
        # Dark recessed visor strip wrapping smoothly around front
        sphere("HeadVisor", (0.0, -0.105, 0.90), (0.148, 0.11, 0.068), "DarkFrame", segs=26, rings=14),
        # Dual gimbal camera eyes with metallic bezel rings
        torus("MainBezel", (-0.055, -0.20, 0.905), 0.044, 0.010, "Chrome", rot=(radians(90), 0, 0), maj_seg=24, min_seg=10),
        sphere("MainLens", (-0.055, -0.205, 0.905), (0.038, 0.022, 0.038), "EyeCyan", segs=20, rings=12),
        torus("AuxBezel", (0.072, -0.192, 0.905), 0.028, 0.008, "Chrome", rot=(radians(90), 0, radians(-12)), maj_seg=20, min_seg=8),
        sphere("AuxLens", (0.072, -0.197, 0.905), (0.022, 0.015, 0.022), "EyeCyan", segs=18, rings=10),
        # Swept whip antenna
        cyl("AntennaBase", (0.12, 0.06, 1.00), 0.018, 0.012, 0.04, "DarkFrame", verts=14),
        cyl("Antenna", (0.13, 0.08, 1.11), 0.009, 0.004, 0.22, "Chrome", rot=(radians(-10), radians(8), 0), verts=12),
        sphere("AntTip", (0.145, 0.10, 1.215), (0.012, 0.012, 0.012), "BeaconAmber", segs=12, rings=8),
    ], pivot=(0.0, -0.01, 0.75))
    attach(chassis, head)
    all_objs.append(head)

    # Streamlined teardrop amber warning beacon dome
    beacon = join_parts("BeaconDome", [
        cyl("BeaconBase", (0.0, 0.19, 0.74), 0.068, 0.056, 0.055, "DarkFrame", verts=22),
        sphere("BeaconGlass", (0.0, 0.19, 0.805), (0.052, 0.052, 0.072), "BeaconAmber", segs=22, rings=14),
    ], pivot=(0.0, 0.19, 0.73))
    attach(chassis, beacon)
    all_objs.append(beacon)

    # Rounded pill-shaped rear power cell pod
    battery = join_parts("BatteryPack", [
        sphere("BatPod", (0.0, 0.28, 0.52), (0.185, 0.135, 0.165), "DarkFrame", segs=26, rings=16),
        cyl("BatCell_L", (-0.082, 0.36, 0.52), 0.052, 0.052, 0.20, "Copper", verts=20),
        cyl("BatCell_R", (0.082, 0.36, 0.52), 0.052, 0.052, 0.20, "Copper", verts=20),
        sphere("BatCap_L", (-0.082, 0.36, 0.62), (0.052, 0.052, 0.032), "Chrome", segs=18, rings=10),
        sphere("BatCap_R", (0.082, 0.36, 0.62), (0.052, 0.052, 0.032), "Chrome", segs=18, rings=10),
        sphere("BatGlow", (0.0, 0.415, 0.57), (0.042, 0.015, 0.020), "EyeCyan", segs=16, rings=10),
    ], pivot=(0.0, 0.22, 0.52))
    attach(chassis, battery)
    all_objs.append(battery)

    # Left articulated curved welding arm
    arm_l = join_parts("Arm_L", [
        sphere("LShld", (-0.31, -0.05, 0.57), (0.068, 0.068, 0.068), "DarkFrame", segs=20, rings=12),
        capsule_x("LUpper", (-0.34, -0.17, 0.54), 0.044, 0.28, "Titanium", rot=(radians(-14), 0, radians(-14))),
        sphere("LElbow", (-0.36, -0.29, 0.51), (0.050, 0.050, 0.050), "SafetyAmber", segs=20, rings=12),
        cyl("LTorch", (-0.34, -0.42, 0.49), 0.034, 0.015, 0.27, "Copper", rot=(radians(82), 0, radians(-10)), verts=20),
        torus("LTorchRing", (-0.35, -0.35, 0.50), 0.036, 0.008, "Chrome", rot=(radians(82), 0, radians(-10)), maj_seg=20, min_seg=8),
        cyl("LArcTip", (-0.318, -0.56, 0.47), 0.013, 0.006, 0.045, "EyeCyan", rot=(radians(82), 0, radians(-10)), verts=14),
    ], pivot=(-0.31, -0.05, 0.57))
    attach(chassis, arm_l)
    all_objs.append(arm_l)

    # Right articulated curved clamp/grapple arm
    arm_r = join_parts("Arm_R", [
        sphere("RShld", (0.31, -0.05, 0.57), (0.068, 0.068, 0.068), "DarkFrame", segs=20, rings=12),
        capsule_x("RUpper", (0.34, -0.17, 0.54), 0.044, 0.28, "Titanium", rot=(radians(-14), 0, radians(14))),
        sphere("RElbow", (0.36, -0.29, 0.51), (0.050, 0.050, 0.050), "SafetyAmber", segs=20, rings=12),
        capsule_x("RFore", (0.35, -0.40, 0.49), 0.040, 0.24, "Gunmetal", rot=(radians(-8), 0, radians(6))),
        cyl("RWrist", (0.34, -0.49, 0.48), 0.038, 0.042, 0.045, "Copper", rot=(radians(84), 0, radians(6)), verts=20),
        # Curved opposing pincer jaws
        capsule_x("RJawL", (0.305, -0.56, 0.48), 0.018, 0.14, "DarkFrame", rot=(0, 0, radians(-20))),
        capsule_x("RJawR", (0.375, -0.56, 0.48), 0.018, 0.14, "DarkFrame", rot=(0, 0, radians(20))),
    ], pivot=(0.31, -0.05, 0.57))
    attach(chassis, arm_r)
    all_objs.append(arm_r)

    out_dir = ART_DIR / "welder_bot"
    out_dir.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in all_objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = chassis

    metrics = blender_audit.collect_scene_metrics(all_objs)
    metrics["nodes"] = [o.name for o in all_objs]
    bpy.ops.wm.save_as_mainfile(filepath=str(out_dir / "welder_bot.blend"))
    glb_path = out_dir / "welder_bot.glb"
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
    metrics["asset_id"] = "welder_bot"
    print(f"[WELDER_BOT] welder_bot: {glb_kb} KB | {metrics['verts']} v / {metrics['tris']} t | nodes={len(all_objs)} | size={metrics['size_m']} m | min={metrics['min_m']}")

    target = Vector(metrics["center_m"])
    sx, sy, sz = metrics["size_m"]
    radius = max(sx, sy, sz) * 0.56
    blender_audit.render_orbit_views(
        out_dir / "renders",
        target=target,
        radius=radius,
        views=[
            ("front", 0, 12, 3.0),
            ("three_quarter", 36, 16, 3.0),
            ("back", 180, 16, 3.0),
        ],
        res_x=700,
        res_y=560,
        add_floor=True,
    )
    blender_audit.write_audit_json(out_dir / "audit.json", metrics)


if __name__ == "__main__":
    build_welder_bot()
