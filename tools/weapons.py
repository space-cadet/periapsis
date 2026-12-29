"""Generate sleek, high-detail sci-fi weapons & tools GLBs for Asterion.

Run from repository root:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/weapons.py

Outputs:
    art/rifle/rifle.{blend,glb}       (slot 0: Orbital Carbine, ~0.75 m)
    art/pistol/pistol.{blend,glb}     (slot 1: Tactical Orbital Sidearm, ~0.25 m)
    art/mag_tool/mag_tool.{blend,glb} (slot 2: Zero-G Mag-Tether / Impulse Tool, ~0.24 m)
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
    "PolymerDark": ((0.052, 0.064, 0.082, 1.0), 0.14, 0.58, None),
    "ReceiverSlate": ((0.16, 0.19, 0.24, 1.0), 0.72, 0.34, None),
    "SteelBarrel": ((0.38, 0.43, 0.49, 1.0), 0.92, 0.25, None),
    "GripRubber": ((0.032, 0.038, 0.048, 1.0), 0.02, 0.88, None),
    "SuitShell": ((0.72, 0.76, 0.77, 1.0), 0.20, 0.36, None),
    "HazardOrange": ((0.92, 0.35, 0.10, 1.0), 0.10, 0.34, None),
    "CopperCoil": ((0.72, 0.36, 0.16, 1.0), 0.94, 0.28, None),
    "OpticGlass": ((0.05, 0.18, 0.25, 1.0), 0.65, 0.07, (0.10, 0.55, 0.65, 1.0)),
    "EmissiveCyan": ((0.22, 0.94, 0.98, 1.0), 0.0, 0.16, (0.26, 0.96, 1.0, 1.0)),
    "EmissiveAmber": ((0.98, 0.72, 0.18, 1.0), 0.0, 0.18, (1.0, 0.74, 0.20, 1.0)),
}


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_material(name: str):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    color, metallic, roughness, emission = PALETTE[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = color
        bsdf.inputs["Metallic"].default_value = metallic
        bsdf.inputs["Roughness"].default_value = roughness
        if emission is not None:
            bsdf.inputs["Emission Color"].default_value = emission
            bsdf.inputs["Emission Strength"].default_value = 3.8
    if name in ("ReceiverSlate", "SteelBarrel", "CopperCoil"):
        blender_audit.apply_micro_pbr_maps(mat, style="brushed", scale=2.5, normal_strength=0.24)
    elif name in ("PolymerDark", "GripRubber"):
        blender_audit.apply_micro_pbr_maps(mat, style="rubber", scale=4.0, normal_strength=0.22)
    return mat


def add_bevel(obj, width=0.0025, segments=2):
    mod = obj.modifiers.new("Bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = radians(28.0)


def add_box(name, loc, size, mat_name, rot=(0.0, 0.0, 0.0), bevel=0.0025, segments=2):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0.0:
        add_bevel(obj, width=bevel, segments=segments)
    obj.data.materials.append(get_material(mat_name))
    return obj


def add_cyl(name, loc, radius, depth, mat_name, rot=(0.0, 0.0, 0.0), verts=20, bevel=0.001):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    if bevel > 0.0:
        add_bevel(obj, width=bevel, segments=1)
    obj.data.materials.append(get_material(mat_name))
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def add_loft(name, sections, mat_name, smooth=False, bevel=0.002):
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
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(get_material(mat_name))
    if bevel > 0:
        add_bevel(obj, width=bevel, segments=1)
    for poly in obj.data.polygons:
        poly.use_smooth = smooth
    return obj


def finalize_and_export(asset_id: str, parts: list):
    out_dir = ART_DIR / asset_id
    out_dir.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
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
    joined.name = asset_id
    joined.data.name = f"{asset_id}_Mesh"

    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.uv.smart_project(angle_limit=radians(66.0), island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    metrics = blender_audit.collect_scene_metrics([joined])
    blend_path = out_dir / f"{asset_id}.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(blend_path))

    glb_path = out_dir / f"{asset_id}.glb"
    bpy.ops.object.select_all(action="DESELECT")
    joined.select_set(True)
    bpy.context.view_layer.objects.active = joined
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
    metrics["asset_id"] = asset_id
    print(f"[WEAPONS] {asset_id}: {glb_kb} KB | {metrics['verts']} v / {metrics['tris']} t | size={metrics['size_m']} m")

    target = Vector(metrics["center_m"])
    sx, sy, sz = metrics["size_m"]
    radius = max(sx, sy, sz) * 0.56
    blender_audit.render_orbit_views(
        out_dir / "renders",
        target=target,
        radius=radius,
        views=[
            ("right", 90, 6, 3.05),
            ("three_quarter", 46, 16, 3.15),
            ("front_muzzle", 10, 10, 3.25),
            ("back_sight", 170, 12, 3.05),
        ],
        res_x=640,
        res_y=420,
        add_floor=False,
    )
    blender_audit.write_audit_json(out_dir / "audit.json", metrics)


def build_rifle():
    """Slot 0: Orbital Carbine (~0.75 m, approved baseline)."""
    clear_scene()
    p = []
    p.append(add_box("UpperReceiver", (0, -0.02, 0.018), (0.064, 0.34, 0.064), "ReceiverSlate", bevel=0.004))
    p.append(add_box("UpperShroudTrim", (0, -0.01, 0.042), (0.068, 0.28, 0.018), "SuitShell", bevel=0.003))
    p.append(add_box("HazardStripe", (0, 0.095, 0.042), (0.070, 0.022, 0.019), "HazardOrange", bevel=0.0015))
    p.append(add_box("LowerReceiver", (0, 0.04, -0.024), (0.056, 0.24, 0.038), "PolymerDark", bevel=0.003))
    p.append(add_box("Handguard", (0, -0.225, 0.004), (0.062, 0.21, 0.068), "PolymerDark", bevel=0.004))
    for side in (-1, 1):
        p.append(add_box(f"HandguardPanel_{side}", (side * 0.033, -0.225, 0.006), (0.008, 0.16, 0.036), "ReceiverSlate", bevel=0.0015))
        for i in range(3):
            p.append(add_box(f"SlotAccent_{side}_{i}", (side * 0.037, -0.175 - i * 0.048, 0.006), (0.003, 0.024, 0.010), "GripRubber", bevel=0.0005))
    p.append(add_cyl("Barrel", (0, -0.355, 0.016), 0.010, 0.20, "SteelBarrel", rot=(radians(90), 0, 0), verts=20))
    p.append(add_box("GasBlock", (0, -0.335, 0.028), (0.028, 0.032, 0.036), "ReceiverSlate", bevel=0.002))
    p.append(add_cyl("MuzzleBrake", (0, -0.425, 0.016), 0.0155, 0.052, "PolymerDark", rot=(radians(90), 0, 0), verts=16))
    p.append(add_box("MuzzlePort", (0, -0.425, 0.016), (0.033, 0.022, 0.012), "SteelBarrel", bevel=0.001))
    p.append(add_box("TopRailBase", (0, -0.09, 0.056), (0.026, 0.42, 0.010), "SteelBarrel", bevel=0.001))
    for i in range(14):
        p.append(add_box(f"RailRib_{i}", (0, 0.10 - i * 0.029, 0.064), (0.028, 0.012, 0.008), "PolymerDark", bevel=0.0008))
    p.append(add_box("OpticBase", (0, 0.03, 0.073), (0.038, 0.078, 0.016), "ReceiverSlate", bevel=0.002))
    for side in (-1, 1):
        p.append(add_box(f"OpticHoodSide_{side}", (side * 0.020, 0.03, 0.098), (0.007, 0.064, 0.038), "PolymerDark", bevel=0.0015))
    p.append(add_box("OpticHoodTop", (0, 0.03, 0.116), (0.047, 0.064, 0.007), "PolymerDark", bevel=0.0015))
    p.append(add_box("OpticLens", (0, 0.03, 0.098), (0.034, 0.004, 0.028), "OpticGlass", bevel=0.0005))
    p.append(add_box("OpticBatteryDot", (0.024, 0.045, 0.074), (0.004, 0.010, 0.006), "EmissiveCyan", bevel=0.0003))
    p.append(add_box("FrontSightBase", (0, -0.30, 0.072), (0.026, 0.024, 0.014), "ReceiverSlate", bevel=0.001))
    p.append(add_box("FrontSightPost", (0, -0.30, 0.090), (0.005, 0.008, 0.028), "PolymerDark", bevel=0.0005))
    p.append(add_box("FrontSightDot", (0, -0.296, 0.099), (0.004, 0.003, 0.004), "EmissiveAmber", bevel=0.0002))
    p.append(add_box("Grip", (0, 0.128, -0.092), (0.034, 0.046, 0.112), "GripRubber", rot=(radians(18), 0, 0), bevel=0.004))
    p.append(add_box("TriggerGuardBottom", (0, 0.055, -0.062), (0.018, 0.072, 0.008), "PolymerDark", bevel=0.001))
    p.append(add_box("TriggerGuardFront", (0, 0.018, -0.046), (0.018, 0.010, 0.036), "PolymerDark", bevel=0.001))
    p.append(add_box("Trigger", (0, 0.058, -0.048), (0.008, 0.011, 0.022), "HazardOrange", rot=(radians(14), 0, 0), bevel=0.0008))
    p.append(add_box("MagWell", (0, -0.035, -0.048), (0.038, 0.064, 0.026), "ReceiverSlate", bevel=0.002))
    p.append(add_box("Magazine", (0, -0.048, -0.112), (0.028, 0.056, 0.124), "PolymerDark", rot=(radians(-10), 0, 0), bevel=0.0025))
    p.append(add_box("MagBaseplate", (0, -0.059, -0.175), (0.032, 0.060, 0.012), "HazardOrange", rot=(radians(-10), 0, 0), bevel=0.0015))
    p.append(add_box("StockTube", (0, 0.21, 0.014), (0.032, 0.15, 0.034), "ReceiverSlate", bevel=0.003))
    p.append(add_box("CheekRiser", (0, 0.22, 0.038), (0.040, 0.11, 0.022), "PolymerDark", bevel=0.003))
    p.append(add_box("ButtPad", (0, 0.282, -0.004), (0.042, 0.024, 0.108), "GripRubber", bevel=0.004))
    p.append(add_box("ForeGrip", (0, -0.20, -0.042), (0.028, 0.086, 0.026), "GripRubber", rot=(radians(-12), 0, 0), bevel=0.003))
    p.append(add_cyl("TacLightBody", (0.043, -0.26, -0.002), 0.012, 0.072, "SteelBarrel", rot=(radians(90), 0, 0), verts=16))
    p.append(add_cyl("TacLightLens", (0.043, -0.296, -0.002), 0.010, 0.006, "EmissiveCyan", rot=(radians(90), 0, 0), verts=16))
    p.append(add_box("ChargingHandle", (0.040, 0.055, 0.022), (0.022, 0.016, 0.012), "SteelBarrel", bevel=0.0015))
    finalize_and_export("rifle", p)


def build_pistol():
    """Slot 1: Redesigned sleek tactical orbital sidearm (~0.255 m, sculpted chamfered slide & frame)."""
    clear_scene()
    p = []

    def slide_ring(y, half_w, z_bot, z_top, top_w_frac=0.68):
        return [
            (0.0, y, z_top),
            (half_w * top_w_frac, y, z_top),
            (half_w, y, z_top - 0.009),
            (half_w, y, z_bot),
            (-half_w, y, z_bot),
            (-half_w, y, z_top - 0.009),
            (-half_w * top_w_frac, y, z_top),
        ]

    # Chamfered sleek tactical slide (tapers slightly toward muzzle)
    slide_s = [
        slide_ring(-0.125, 0.0145, 0.016, 0.045, 0.62),
        slide_ring(-0.040, 0.0165, 0.016, 0.047, 0.66),
        slide_ring(0.095,  0.0165, 0.016, 0.047, 0.66),
    ]
    p.append(add_loft("SculptedSlide", slide_s, "ReceiverSlate", smooth=False, bevel=0.0015))

    # Brushed steel recoil barrel + compensator crown
    p.append(add_cyl("Barrel", (0, -0.130, 0.032), 0.0072, 0.036, "SteelBarrel", rot=(radians(90), 0, 0), verts=18))
    p.append(add_box("CompShroud", (0, -0.134, 0.022), (0.026, 0.032, 0.034), "PolymerDark", bevel=0.003))
    p.append(add_box("CompSlot", (0, -0.134, 0.040), (0.014, 0.018, 0.006), "SteelBarrel", bevel=0.001))

    # Ejection port recess + slide serrations (front & rear) + top hazard marker
    p.append(add_box("EjectionPort", (0.011, 0.008, 0.037), (0.013, 0.038, 0.014), "SteelBarrel", bevel=0.001))
    for base_y in (0.056, -0.096):
        for i in range(4):
            p.append(add_box(f"SlideCut_{base_y}_{i}", (0, base_y + i * 0.0075, 0.031), (0.0345, 0.0028, 0.018), "PolymerDark", bevel=0.0004))
    p.append(add_box("SlideStripe", (0, 0.042, 0.0465), (0.020, 0.014, 0.004), "HazardOrange", bevel=0.0006))

    # Micro reflex red-dot optic on rear slide deck
    p.append(add_box("MRDSBase", (0, 0.068, 0.051), (0.024, 0.038, 0.008), "PolymerDark", bevel=0.001))
    for side in (-1, 1):
        p.append(add_box(f"MRDSSide_{side}", (side * 0.010, 0.072, 0.063), (0.004, 0.026, 0.018), "PolymerDark", bevel=0.0008))
    p.append(add_box("MRDSTop", (0, 0.072, 0.072), (0.024, 0.026, 0.004), "PolymerDark", bevel=0.0008))
    p.append(add_box("MRDSLens", (0, 0.072, 0.062), (0.016, 0.003, 0.014), "OpticGlass", bevel=0.0004))

    # Front sight blade with amber tritium dot
    p.append(add_box("FrontSight", (0, -0.114, 0.051), (0.006, 0.012, 0.010), "PolymerDark", bevel=0.0008))
    p.append(add_box("FrontDot", (0, -0.109, 0.053), (0.0035, 0.0025, 0.0035), "EmissiveAmber", bevel=0.0002))

    # Sculpted polymer lower frame with beaver tail
    frame_s = [
        slide_ring(-0.118, 0.0135, -0.004, 0.017, 0.88),
        slide_ring(-0.020, 0.0165, -0.005, 0.017, 0.90),
        slide_ring(0.088,  0.0165, -0.004, 0.017, 0.88),
        slide_ring(0.112,  0.0125, 0.004,  0.017, 0.80),
    ]
    p.append(add_loft("SculptedFrame", frame_s, "PolymerDark", smooth=False, bevel=0.0018))

    # Tactical levers (slide catch + mag release + takedown pin)
    p.append(add_box("SlideCatch", (-0.018, 0.032, 0.015), (0.005, 0.026, 0.007), "SteelBarrel", bevel=0.0008))
    p.append(add_box("TakedownPin", (0, -0.032, 0.007), (0.036, 0.009, 0.008), "SteelBarrel", bevel=0.0008))
    p.append(add_box("MagRelease", (-0.018, 0.030, -0.016), (0.006, 0.012, 0.009), "HazardOrange", bevel=0.0008))

    # Ergonomic angled grip + flared magwell + flush baseplate
    p.append(add_box("Grip", (0, 0.062, -0.056), (0.030, 0.050, 0.116), "PolymerDark", rot=(radians(18), 0, 0), bevel=0.005))
    for side in (-1, 1):
        p.append(add_box(f"GripInsert_{side}", (side * 0.0155, 0.062, -0.056), (0.0035, 0.038, 0.088), "GripRubber", rot=(radians(18), 0, 0), bevel=0.0012))
    # Backstrap ridge & flared magwell
    p.append(add_box("Backstrap", (0, 0.086, -0.058), (0.026, 0.016, 0.106), "GripRubber", rot=(radians(20), 0, 0), bevel=0.004))
    p.append(add_box("MagWell", (0, 0.079, -0.106), (0.034, 0.058, 0.014), "ReceiverSlate", rot=(radians(18), 0, 0), bevel=0.002))
    p.append(add_box("MagPlate", (0, 0.083, -0.117), (0.031, 0.054, 0.010), "HazardOrange", rot=(radians(18), 0, 0), bevel=0.0015))

    # Undercut trigger guard + crisp trigger
    p.append(add_box("GuardBottom", (0, -0.006, -0.034), (0.015, 0.068, 0.0065), "PolymerDark", bevel=0.0012))
    p.append(add_box("GuardFront", (0, -0.038, -0.018), (0.015, 0.0075, 0.032), "PolymerDark", rot=(radians(-8), 0, 0), bevel=0.0012))
    p.append(add_box("Trigger", (0, 0.008, -0.020), (0.007, 0.010, 0.022), "HazardOrange", rot=(radians(15), 0, 0), bevel=0.0008))

    # Sleek under-rail tactical weapon light
    p.append(add_box("LightClamp", (0, -0.072, -0.009), (0.028, 0.044, 0.010), "ReceiverSlate", bevel=0.0012))
    p.append(add_box("LightBody", (0, -0.082, -0.023), (0.025, 0.054, 0.020), "PolymerDark", bevel=0.003))
    p.append(add_cyl("LightBezel", (0, -0.110, -0.023), 0.010, 0.009, "SteelBarrel", rot=(radians(90), 0, 0), verts=18))
    p.append(add_cyl("LightLens", (0, -0.114, -0.023), 0.0075, 0.003, "EmissiveCyan", rot=(radians(90), 0, 0), verts=18, bevel=0.0))

    finalize_and_export("pistol", p)


def build_mag_tool():
    """Slot 2: Zero-G Mag-Tether / Impulse Emitter Tool (~0.26 m, distinctive sci-fi prongs & copper coil)."""
    clear_scene()
    p = []

    # Sculpted rear power-pack chassis
    def body_ring(y, rx, rz, z0):
        return [
            (rx * 0.6, y, z0 + rz),
            (rx, y, z0 + rz * 0.35),
            (rx, y, z0 - rz * 0.35),
            (rx * 0.6, y, z0 - rz),
            (-rx * 0.6, y, z0 - rz),
            (-rx, y, z0 - rz * 0.35),
            (-rx, y, z0 + rz * 0.35),
            (-rx * 0.6, y, z0 + rz),
        ]
    body_s = [
        body_ring(-0.045, 0.036, 0.030, 0.016),
        body_ring(0.015,  0.040, 0.034, 0.016),
        body_ring(0.082,  0.034, 0.028, 0.016),
    ]
    p.append(add_loft("Chassis", body_s, "SuitShell", smooth=False, bevel=0.003))
    p.append(add_box("TopSpine", (0, 0.020, 0.048), (0.044, 0.112, 0.014), "ReceiverSlate", bevel=0.002))
    p.append(add_box("StatusBar", (0, 0.032, 0.056), (0.024, 0.056, 0.005), "EmissiveCyan", bevel=0.0008))
    p.append(add_box("HazardCollar", (0, -0.040, 0.016), (0.078, 0.016, 0.062), "HazardOrange", bevel=0.002))

    # Glowing induction core + wrapped copper heat-sink coil rings
    p.append(add_cyl("InductionCore", (0, -0.088, 0.016), 0.018, 0.088, "EmissiveCyan", rot=(radians(90), 0, 0), verts=20, bevel=0.0))
    for i in range(4):
        p.append(add_cyl(f"CopperRing_{i}", (0, -0.060 - i * 0.019, 0.016), 0.025, 0.009, "CopperCoil", rot=(radians(90), 0, 0), verts=22, bevel=0.001))

    # Three radial angled magnetic-tether emitter jaws (signature sci-fi silhouette!)
    for k in range(3):
        a = radians(k * 120 + 90)
        ux, uz = cos(a), sin(a)
        # Base knuckle
        p.append(add_box(f"JawBase_{k}", (ux * 0.036, -0.058, 0.016 + uz * 0.036), (0.016, 0.048, 0.018), "ReceiverSlate", rot=(0, a + pi * 0.5, 0), bevel=0.002))
        # Forward tapered claw prong
        p.append(add_box(f"JawProng_{k}", (ux * 0.044, -0.118, 0.016 + uz * 0.044), (0.011, 0.086, 0.014), "SteelBarrel", rot=(0, a + pi * 0.5, 0), bevel=0.0015))
        # Glowing emitter tip
        p.append(add_box(f"JawTip_{k}", (ux * 0.040, -0.160, 0.016 + uz * 0.040), (0.009, 0.012, 0.012), "EmissiveCyan", rot=(0, a + pi * 0.5, 0), bevel=0.0008))

    # Ergonomic backward-angled grip + trigger + rear battery cap
    p.append(add_box("Grip", (0, 0.052, -0.056), (0.034, 0.050, 0.104), "GripRubber", rot=(radians(18), 0, 0), bevel=0.004))
    p.append(add_box("GripCap", (0, 0.070, -0.108), (0.036, 0.054, 0.012), "HazardOrange", rot=(radians(18), 0, 0), bevel=0.0015))
    p.append(add_box("Trigger", (0, 0.006, -0.022), (0.010, 0.012, 0.024), "EmissiveCyan", rot=(radians(14), 0, 0), bevel=0.001))
    p.append(add_cyl("RearCell", (0, 0.088, 0.016), 0.022, 0.026, "PolymerDark", rot=(radians(90), 0, 0), verts=16))

    finalize_and_export("mag_tool", p)


def main():
    targets = set(sys.argv[sys.argv.index("--") + 1:]) if "--" in sys.argv else {"pistol", "mag_tool"}
    if "rifle" in targets:
        build_rifle()
    if "pistol" in targets:
        build_pistol()
    if "mag_tool" in targets:
        build_mag_tool()


if __name__ == "__main__":
    main()
