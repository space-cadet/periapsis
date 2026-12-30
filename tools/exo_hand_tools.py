"""Generate modular quick-swap exoskeleton hand tools (wrist collar centered at origin, extending toward -Y):
    1. art/exo_tool_hand/exo_tool_hand.{blend,glb}      (articulated 5-finger heavy mechanical hand)
    2. art/exo_tool_drill/exo_tool_drill.{blend,glb}    (heavy rotary mining / breaching core drill)
    3. art/exo_tool_pincer/exo_tool_pincer.{blend,glb}  (hydraulic industrial shears / pincer claw)
    4. art/exo_tool_welder/exo_tool_welder.{blend,glb}  (precision plasma arc welder / torch)
    5. art/exo_tool_cutter/exo_tool_cutter.{blend,glb}  (rotary diamond/plasma breaching saw)

Run from repository root:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/exo_hand_tools.py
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
    "Titanium":    ((0.70, 0.73, 0.76, 1.0), 0.76, 0.26, None, "panel"),
    "Gunmetal":    ((0.18, 0.21, 0.25, 1.0), 0.86, 0.30, None, "brushed"),
    "DarkFrame":   ((0.08, 0.095, 0.115, 1.0), 0.68, 0.38, None, "brushed"),
    "Chrome":      ((0.88, 0.90, 0.93, 1.0), 0.98, 0.09, None, None),
    "Tungsten":    ((0.42, 0.44, 0.46, 1.0), 0.92, 0.24, None, "brushed"),
    "HazardAmber": ((0.94, 0.56, 0.10, 1.0), 0.18, 0.28, None, "panel"),
    "Copper":      ((0.82, 0.44, 0.22, 1.0), 0.94, 0.20, None, "brushed"),
    "Ceramic":     ((0.86, 0.84, 0.79, 1.0), 0.04, 0.32, None, None),
    "Rubber":      ((0.05, 0.055, 0.065, 1.0), 0.05, 0.76, None, "rubber"),
    "CyanGlow":    ((0.20, 0.92, 1.0, 1.0),  0.0,  0.10, (0.22, 0.94, 1.0, 1.0), None),
    "AmberGlow":   ((1.0, 0.64, 0.14, 1.0),  0.0,  0.12, (1.0, 0.62, 0.12, 1.0), None),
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
        if e is not None:
            bsdf.inputs["Emission Color"].default_value = e
            bsdf.inputs["Emission Strength"].default_value = 5.5
    if tex_style:
        blender_audit.apply_micro_pbr_maps(mat, style=tex_style, scale=2.8, normal_strength=0.22)
    return mat


def smooth(obj):
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def box(name, loc, size, mat_name, rot=(0, 0, 0), bevel=0.005):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod.limit_method = "ANGLE"
        mod.angle_limit = radians(28.0)
    obj.data.materials.append(get_mat(mat_name))
    return smooth(obj)


def cyl(name, loc, r1, r2, depth, mat_name, rot=(0, 0, 0), verts=22):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(get_mat(mat_name))
    return smooth(obj)


def sphere(name, loc, scale, mat_name, segs=18, rings=12):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=1.0, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(get_mat(mat_name))
    return smooth(obj)


def torus(name, loc, major_r, minor_r, mat_name, rot=(0, 0, 0), maj_seg=24, min_seg=10):
    bpy.ops.mesh.primitive_torus_add(
        major_radius=major_r, minor_radius=minor_r,
        major_segments=maj_seg, minor_segments=min_seg,
        location=loc, rotation=rot,
    )
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(get_mat(mat_name))
    return smooth(obj)


def wrist_collar():
    """Shared quick-lock wrist socket centered at (0, 0, 0) facing -Y so any tool snaps cleanly onto Forearm_L/R."""
    return [
        cyl("CollarBase", (0.0, 0.0, 0.0), 0.068, 0.068, 0.055, "DarkFrame", rot=(radians(90), 0, 0), verts=24),
        torus("CollarLock", (0.0, -0.022, 0.0), 0.070, 0.011, "HazardAmber", rot=(radians(90), 0, 0), maj_seg=24, min_seg=10),
        cyl("CollarPin", (0.0, -0.042, 0.0), 0.052, 0.052, 0.032, "Copper", rot=(radians(90), 0, 0), verts=20),
    ]


def build_helical_auger(name="AugerBit", y_start=-0.26, length=0.34, r_base=0.058, r_tip=0.008, turns=4.2):
    """Sculpted fluted helical mining drill bit extending from y_start toward -Y."""
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    bm = bmesh.new()
    segs_y = 32
    segs_r = 18
    rings = []
    for iy in range(segs_y + 1):
        t = iy / float(segs_y)
        y = y_start - t * length
        r_core = r_base * (1.0 - t) + r_tip * t
        ring = []
        for ir in range(segs_r):
            ang = 2.0 * pi * ir / segs_r
            flute = 0.5 + 0.5 * cos(ang * 2.0 + t * turns * 2.0 * pi)
            r = r_core * (0.64 + 0.36 * (flute ** 1.4))
            ring.append(bm.verts.new(Vector((r * cos(ang), y, r * sin(ang)))))
        rings.append(ring)
    for iy in range(segs_y):
        a, b = rings[iy], rings[iy + 1]
        for ir in range(segs_r):
            jn = (ir + 1) % segs_r
            bm.faces.new((a[ir], a[jn], b[jn], b[ir]))
    # Cap base & tip
    bm.faces.new(rings[0][::-1])
    tip_v = bm.verts.new(Vector((0.0, y_start - length - 0.012, 0.0)))
    for ir in range(segs_r):
        jn = (ir + 1) % segs_r
        bm.faces.new((rings[-1][ir], rings[-1][jn], tip_v))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(get_mat("Tungsten"))
    return smooth(obj)


def finalize_tool(asset_id: str, parts: list):
    out_dir = ART_DIR / asset_id
    out_dir.mkdir(parents=True, exist_ok=True)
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
    # Keep pivot at wrist collar (0, 0, 0)
    offset = joined.location.copy()
    for v in joined.data.vertices:
        v.co += offset
    joined.location = (0.0, 0.0, 0.0)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.uv.smart_project(angle_limit=radians(66.0), island_margin=0.02)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    metrics = blender_audit.collect_scene_metrics([joined])
    bpy.ops.wm.save_as_mainfile(filepath=str(out_dir / f"{asset_id}.blend"))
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
    print(f"[EXO_TOOLS] {asset_id}: {glb_kb} KB | {metrics['verts']} v / {metrics['tris']} t | size={metrics['size_m']} m")

    target = Vector(metrics["center_m"])
    sx, sy, sz = metrics["size_m"]
    radius = max(sx, sy, sz) * 0.62
    blender_audit.render_orbit_views(
        out_dir / "renders",
        target=target,
        radius=radius,
        views=[("three_quarter", 42, 16, 2.95), ("right", 90, 10, 2.95)],
        res_x=640,
        res_y=520,
        add_floor=False,
    )
    blender_audit.write_audit_json(out_dir / "audit.json", metrics)


def build_exo_tool_hand():
    """Articulated 5-finger heavy mechanical manipulator hand (~0.32 m long)."""
    clear_scene()
    p = wrist_collar()
    p.extend([
        # Sculpted palm housing with rubberized grip pads & dorsal armor plate
        box("PalmCore", (0.0, -0.10, 0.0), (0.125, 0.115, 0.056), "Gunmetal", bevel=0.010),
        box("PalmBackArmor", (0.0, -0.10, 0.032), (0.112, 0.095, 0.018), "Titanium", bevel=0.005),
        box("PalmGripPad", (0.0, -0.105, -0.028), (0.10, 0.088, 0.014), "Rubber", bevel=0.004),
        box("PalmLED", (0.0, -0.078, 0.042), (0.046, 0.016, 0.008), "CyanGlow", bevel=0.002),
    ])
    # 4 segmented armored fingers chained trigonometrically so every joint connects seamlessly
    finger_specs = [
        (-0.048, 0.056, 0.046, 0.036, 16),
        (-0.016, 0.066, 0.052, 0.040, 20),
        (0.016,  0.062, 0.048, 0.038, 24),
        (0.048,  0.050, 0.040, 0.032, 28),
    ]
    for idx, (fx, l1, l2, l3, curl) in enumerate(finger_specs):
        a1 = radians(curl * 0.6)
        a2 = radians(curl * 1.4)
        a3 = radians(curl * 2.2)
        p0 = Vector((fx, -0.156, 0.0))
        d1 = Vector((0.0, -cos(a1), -sin(a1)))
        d2 = Vector((0.0, -cos(a2), -sin(a2)))
        d3 = Vector((0.0, -cos(a3), -sin(a3)))
        p1 = p0 + d1 * l1
        p2 = p1 + d2 * l2
        p3 = p2 + d3 * l3
        p.append(sphere(f"Knuckle_{idx}", p0, (0.015, 0.015, 0.015), "HazardAmber", segs=14, rings=10))
        p.append(box(f"Phal1_{idx}", (p0 + p1) * 0.5, (0.022, l1 + 0.008, 0.022), "Titanium", rot=(a1, 0, 0), bevel=0.004))
        p.append(sphere(f"Joint1_{idx}", p1, (0.013, 0.013, 0.013), "DarkFrame", segs=12, rings=8))
        p.append(box(f"Phal2_{idx}", (p1 + p2) * 0.5, (0.020, l2 + 0.008, 0.020), "Gunmetal", rot=(a2, 0, 0), bevel=0.004))
        p.append(sphere(f"Joint2_{idx}", p2, (0.011, 0.011, 0.011), "DarkFrame", segs=12, rings=8))
        p.append(box(f"Phal3_{idx}", (p2 + p3) * 0.5, (0.018, l3 + 0.006, 0.018), "Rubber", rot=(a3, 0, 0), bevel=0.003))
    # Opposable articulated thumb
    t0 = Vector((-0.068, -0.105, -0.010))
    t1 = t0 + Vector((-0.030, -0.044, -0.024))
    t2 = t1 + Vector((0.010, -0.040, -0.032))
    p.extend([
        sphere("ThumbBase", t0, (0.019, 0.019, 0.019), "HazardAmber", segs=14, rings=10),
        box("ThumbSeg1", (t0 + t1) * 0.5, (0.025, (t1 - t0).length + 0.010, 0.024), "Titanium", rot=(radians(28), 0, radians(-32)), bevel=0.004),
        sphere("ThumbJoint", t1, (0.014, 0.014, 0.014), "DarkFrame", segs=12, rings=8),
        box("ThumbTip", (t1 + t2) * 0.5, (0.022, (t2 - t1).length + 0.008, 0.020), "Rubber", rot=(radians(38), 0, radians(14)), bevel=0.004),
    ])
    finalize_tool("exo_tool_hand", p)


def build_exo_tool_drill():
    """Heavy rotary mining / breaching core drill (~0.62 m long)."""
    clear_scene()
    p = wrist_collar()
    p.extend([
        # Ribbed cylindrical motor body with side exhaust louvers
        cyl("MotorBody", (0.0, -0.13, 0.0), 0.088, 0.080, 0.17, "HazardAmber", rot=(radians(90), 0, 0), verts=26),
        torus("MotorRib1", (0.0, -0.09, 0.0), 0.089, 0.010, "DarkFrame", rot=(radians(90), 0, 0), maj_seg=26, min_seg=10),
        torus("MotorRib2", (0.0, -0.15, 0.0), 0.086, 0.010, "DarkFrame", rot=(radians(90), 0, 0), maj_seg=26, min_seg=10),
        # Cooling vents / copper stator rings
        cyl("ChuckGearbox", (0.0, -0.23, 0.0), 0.072, 0.062, 0.07, "Gunmetal", rot=(radians(90), 0, 0), verts=24),
        torus("ChuckRing", (0.0, -0.255, 0.0), 0.068, 0.010, "Copper", rot=(radians(90), 0, 0), maj_seg=24, min_seg=10),
        # Side stabilizer handle bar
        box("HandleArm", (0.095, -0.13, 0.0), (0.06, 0.032, 0.032), "DarkFrame", bevel=0.004),
        cyl("HandleGrip", (0.125, -0.13, 0.0), 0.018, 0.018, 0.12, "Rubber", verts=16),
        # Status LED ring
        torus("PowerLED", (0.0, -0.055, 0.0), 0.084, 0.006, "CyanGlow", rot=(radians(90), 0, 0), maj_seg=24, min_seg=8),
        # Helical fluted tungsten drill auger
        build_helical_auger("AugerBit", y_start=-0.26, length=0.35, r_base=0.058, r_tip=0.008, turns=4.2),
    ])
    finalize_tool("exo_tool_drill", p)


def build_exo_tool_pincer():
    """Heavy hydraulic industrial shears / pincer claw (~0.46 m long)."""
    clear_scene()
    p = wrist_collar()
    p.extend([
        # Heavy yoke housing
        box("YokeBase", (0.0, -0.10, 0.0), (0.16, 0.11, 0.088), "Gunmetal", bevel=0.012),
        cyl("PivotPin", (0.0, -0.16, 0.0), 0.046, 0.046, 0.105, "Copper", verts=22),
        box("CenterGlow", (0.0, -0.09, 0.048), (0.065, 0.022, 0.010), "AmberGlow", bevel=0.002),
    ])
    for side in (-1, 1):
        p.extend([
            # Opposing curved pincer jaws
            box(f"JawBase_{side}", (side * 0.068, -0.22, 0.0), (0.040, 0.16, 0.056), "HazardAmber", rot=(0, 0, radians(-side * 16)), bevel=0.008),
            box(f"JawTip_{side}", (side * 0.062, -0.35, 0.0), (0.028, 0.16, 0.044), "Tungsten", rot=(0, 0, radians(side * 22)), bevel=0.006),
            # Serrated inner teeth
            box(f"Tooth1_{side}", (side * 0.046, -0.28, 0.0), (0.020, 0.032, 0.034), "Chrome", rot=(0, 0, radians(side * 18)), bevel=0.003),
            box(f"Tooth2_{side}", (side * 0.038, -0.34, 0.0), (0.018, 0.030, 0.030), "Chrome", rot=(0, 0, radians(side * 22)), bevel=0.003),
            # External hydraulic actuator cylinder
            cyl(f"HydBarrel_{side}", (side * 0.098, -0.12, 0.0), 0.020, 0.020, 0.11, "DarkFrame", rot=(radians(90), 0, radians(-side * 14)), verts=16),
            cyl(f"HydRod_{side}", (side * 0.102, -0.19, 0.0), 0.011, 0.011, 0.10, "Chrome", rot=(radians(90), 0, radians(-side * 14)), verts=14),
        ])
    finalize_tool("exo_tool_pincer", p)


def build_exo_tool_welder():
    """Precision industrial plasma arc welder / torch (~0.42 m long)."""
    clear_scene()
    p = wrist_collar()
    p.extend([
        cyl("TorchBody", (0.0, -0.11, 0.0), 0.056, 0.048, 0.14, "Gunmetal", rot=(radians(90), 0, 0), verts=22),
        # Side fuel canister
        cyl("GasTank", (0.068, -0.10, 0.0), 0.026, 0.026, 0.14, "HazardAmber", rot=(radians(90), 0, 0), verts=18),
        sphere("GasCap", (0.068, -0.17, 0.0), (0.026, 0.018, 0.026), "Chrome", segs=16, rings=10),
        # Ceramic insulator & copper induction coil
        cyl("CeramicShroud", (0.0, -0.22, 0.0), 0.044, 0.038, 0.10, "Ceramic", rot=(radians(90), 0, 0), verts=22),
        torus("Coil1", (0.0, -0.21, 0.0), 0.046, 0.008, "Copper", rot=(radians(90), 0, 0), maj_seg=22, min_seg=10),
        torus("Coil2", (0.0, -0.24, 0.0), 0.044, 0.008, "Copper", rot=(radians(90), 0, 0), maj_seg=22, min_seg=10),
        # Narrow plasma nozzle + glowing arc tip
        cyl("Nozzle", (0.0, -0.31, 0.0), 0.030, 0.012, 0.11, "Chrome", rot=(radians(90), 0, 0), verts=20),
        sphere("ArcTip", (0.0, -0.37, 0.0), (0.014, 0.022, 0.014), "CyanGlow", segs=16, rings=10),
        # Heat shield guard plate
        box("HeatShield", (-0.048, -0.19, 0.0), (0.016, 0.14, 0.11), "Titanium", rot=(0, 0, radians(6)), bevel=0.004),
    ])
    finalize_tool("exo_tool_welder", p)


def build_exo_tool_cutter():
    """Rotary diamond/plasma breaching saw cutter (~0.44 m long)."""
    clear_scene()
    p = wrist_collar()
    p.extend([
        # Offset drive boom arm
        box("DriveArm", (0.0, -0.13, 0.0), (0.068, 0.22, 0.088), "Gunmetal", bevel=0.010),
        cyl("DriveMotor", (0.056, -0.09, 0.0), 0.048, 0.048, 0.075, "HazardAmber", rot=(0, radians(90), 0), verts=22),
        # Large circular diamond saw blade
        cyl("SawBlade", (0.0, -0.28, 0.0), 0.155, 0.155, 0.016, "Chrome", rot=(0, radians(90), 0), verts=36),
        torus("BladeEdge", (0.0, -0.28, 0.0), 0.155, 0.005, "CyanGlow", rot=(0, radians(90), 0), maj_seg=36, min_seg=8),
        cyl("BladeHub", (0.0, -0.28, 0.0), 0.052, 0.052, 0.042, "HazardAmber", rot=(0, radians(90), 0), verts=20),
        # Upper curved protective safety cowl
        box("CowlTop", (0.0, -0.22, 0.135), (0.046, 0.22, 0.045), "Titanium", rot=(radians(-24), 0, 0), bevel=0.008),
        box("CowlBack", (0.0, -0.125, 0.065), (0.046, 0.045, 0.16), "Titanium", rot=(radians(12), 0, 0), bevel=0.008),
    ])
    finalize_tool("exo_tool_cutter", p)


def main():
    build_exo_tool_hand()
    build_exo_tool_drill()
    build_exo_tool_pincer()
    build_exo_tool_welder()
    build_exo_tool_cutter()


if __name__ == "__main__":
    main()
