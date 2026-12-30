"""Generate Batch 3 station props & architecture kit:
    1. art/atrium_reception_desk/atrium_reception_desk.{blend,glb}  (curved pearl/slate/copper civilian desk)
    2. art/holo_starmap_table/holo_starmap_table.{blend,glb}        (circular holographic planet/orbital table)
    3. art/cargo_crane_hoist/cargo_crane_hoist.{blend,glb}          (overhead I-beam trolley crane & hook)
    4. art/wall_signage_frame/wall_signage_frame.{blend,glb}        (sleek beveled wall wayfinding frame)
    5. art/med_bay_pod/med_bay_pod.{blend,glb}                      (sculpted medical/cryo exam bed & canopy)

Run from repository root:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/station_props_batch3.py
"""
from math import cos, pi, radians, sin
from pathlib import Path
import sys
import bpy
from mathutils import Vector

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools"))
import blender_audit

ART_DIR = REPO_ROOT / "art"

PALETTE = {
    "Pearl":       ((0.85, 0.84, 0.78, 1.0), 0.10, 0.34, None, "panel"),
    "SlateSteel":  ((0.15, 0.28, 0.38, 1.0), 0.76, 0.30, None, "brushed"),
    "Gunmetal":    ((0.18, 0.21, 0.25, 1.0), 0.84, 0.32, None, "brushed"),
    "DarkFrame":   ((0.08, 0.095, 0.115, 1.0), 0.72, 0.38, None, "brushed"),
    "Copper":      ((0.84, 0.48, 0.24, 1.0), 0.92, 0.22, None, "brushed"),
    "Chrome":      ((0.88, 0.90, 0.93, 1.0), 0.98, 0.09, None, None),
    "HazardAmber": ((0.94, 0.56, 0.10, 1.0), 0.18, 0.28, None, "panel"),
    "CushionBlue": ((0.22, 0.38, 0.50, 1.0), 0.04, 0.68, None, "rubber"),
    "CanopyGlass": ((0.55, 0.82, 0.95, 0.35), 0.10, 0.06, None, None),
    "HoloCyan":    ((0.20, 0.92, 1.0, 1.0),  0.0,  0.10, (0.22, 0.94, 1.0, 1.0), None),
    "HoloAmber":   ((1.0, 0.66, 0.18, 1.0),  0.0,  0.12, (1.0, 0.66, 0.18, 1.0), None),
    "WarmGlow":    ((1.0, 0.88, 0.64, 1.0),  0.0,  0.14, (1.0, 0.86, 0.58, 1.0), None),
    "MedGreen":    ((0.22, 0.92, 0.56, 1.0), 0.0,  0.12, (0.22, 0.92, 0.56, 1.0), None),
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
        if c[3] < 1.0:
            bsdf.inputs["Alpha"].default_value = c[3]
            if hasattr(mat, "blend_method"):
                mat.blend_method = "BLEND"
        if e is not None:
            bsdf.inputs["Emission Color"].default_value = e
            bsdf.inputs["Emission Strength"].default_value = 4.6
    if tex_style:
        blender_audit.apply_micro_pbr_maps(mat, style=tex_style, scale=2.4, normal_strength=0.22)
    return mat


def smooth(obj):
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def box(name, loc, size, mat_name, rot=(0, 0, 0), bevel=0.010):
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


def cyl(name, loc, r1, r2, depth, mat_name, rot=(0, 0, 0), verts=24):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(get_mat(mat_name))
    return smooth(obj)


def sphere(name, loc, scale, mat_name, segs=24, rings=14):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=1.0, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    obj.data.materials.append(get_mat(mat_name))
    return smooth(obj)


def torus(name, loc, major_r, minor_r, mat_name, rot=(0, 0, 0), maj_seg=32, min_seg=10):
    bpy.ops.mesh.primitive_torus_add(
        major_radius=major_r, minor_radius=minor_r,
        major_segments=maj_seg, minor_segments=min_seg,
        location=loc, rotation=rot,
    )
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(get_mat(mat_name))
    return smooth(obj)


def finalize_single(asset_id: str, parts: list, views, add_floor=True):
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
    print(f"[BATCH3] {asset_id}: {glb_kb} KB | {metrics['verts']} v / {metrics['tris']} t | size={metrics['size_m']} m | min={metrics['min_m']}")

    target = Vector(metrics["center_m"])
    sx, sy, sz = metrics["size_m"]
    radius = max(sx, sy, sz) * 0.56
    blender_audit.render_orbit_views(out_dir / "renders", target=target, radius=radius, views=views, res_x=680, res_y=540, add_floor=add_floor)
    blender_audit.write_audit_json(out_dir / "audit.json", metrics)


def build_atrium_reception_desk():
    """Curved civilian Atrium reception desk (~3.1 m wide x 1.08 m tall, base z=0)."""
    clear_scene()
    p = []
    segs = 7
    arc_r = 2.0
    for i in range(segs):
        ang = radians(-48 + i * 16)
        x = arc_r * sin(ang)
        y = arc_r * (1.0 - cos(ang)) - 0.35
        yaw = ang
        nx = sin(ang)
        ny = -cos(ang)
        # Curved toe-kick plinth + warm underglow
        p.append(box(f"Plinth_{i}", (x, y, 0.08), (0.64, 0.62, 0.16), "DarkFrame", rot=(0, 0, yaw), bevel=0.008))
        p.append(box(f"Glow_{i}", (x + nx * 0.32, y + ny * 0.32, 0.14), (0.58, 0.04, 0.04), "WarmGlow", rot=(0, 0, yaw), bevel=0.003))
        # Main pearl body panel
        p.append(box(f"Body_{i}", (x, y, 0.58), (0.64, 0.68, 0.84), "Pearl", rot=(0, 0, yaw), bevel=0.016))
        # Front copper inlay rib
        p.append(box(f"Rib_{i}", (x + nx * 0.35, y + ny * 0.35, 0.72), (0.62, 0.03, 0.055), "Copper", rot=(0, 0, yaw), bevel=0.005))
        # Sweeping slate-steel counter lip
        p.append(box(f"Top_{i}", (x + nx * 0.03, y + ny * 0.03, 1.04), (0.68, 0.82, 0.08), "SlateSteel", rot=(0, 0, yaw), bevel=0.012))
    # Dual curved holographic display terminals
    for side in (-1, 1):
        p.extend([
            cyl(f"TermStem_{side}", (side * 0.68, -0.10, 1.15), 0.032, 0.028, 0.18, "Chrome", verts=16),
            box(f"TermScreen_{side}", (side * 0.68, -0.06, 1.32), (0.48, 0.024, 0.28), "HoloCyan", rot=(radians(18), 0, radians(-side * 16)), bevel=0.004),
        ])
    finalize_single("atrium_reception_desk", p, views=[("three_quarter", 36, 18, 3.0), ("front", 0, 12, 3.0)], add_floor=True)


def build_holo_starmap_table():
    """Circular pedestal holographic star map & ringed planet projection table (~2.0 m wide, base z=0)."""
    clear_scene()
    p = [
        # Heavy stepped circular base
        cyl("BaseFoot", (0.0, 0.0, 0.06), 0.92, 0.86, 0.12, "DarkFrame", verts=40),
        cyl("Pedestal", (0.0, 0.0, 0.44), 0.56, 0.46, 0.68, "SlateSteel", verts=36),
        torus("BaseGlow", (0.0, 0.0, 0.12), 0.72, 0.016, "HoloCyan", maj_seg=36, min_seg=10),
        # Sculpted table rim ring
        cyl("TableCore", (0.0, 0.0, 0.84), 0.98, 1.02, 0.14, "Pearl", verts=40),
        torus("TableRim", (0.0, 0.0, 0.92), 0.98, 0.055, "Copper", maj_seg=40, min_seg=12),
        # Recessed projector glass lens dish
        cyl("LensDish", (0.0, 0.0, 0.915), 0.78, 0.78, 0.03, "DarkFrame", verts=36),
        torus("LensGlow", (0.0, 0.0, 0.935), 0.64, 0.014, "HoloCyan", maj_seg=36, min_seg=10),
        # Suspended holographic ringed gas giant & moons
        sphere("HoloPlanet", (0.0, 0.0, 1.48), (0.28, 0.28, 0.28), "HoloCyan", segs=32, rings=20),
        torus("HoloRing1", (0.0, 0.0, 1.48), 0.48, 0.018, "HoloAmber", rot=(radians(22), radians(-12), 0), maj_seg=40, min_seg=10),
        torus("HoloRing2", (0.0, 0.0, 1.48), 0.66, 0.010, "HoloCyan", rot=(radians(18), radians(16), 0), maj_seg=44, min_seg=8),
        torus("HoloOrbitOuter", (0.0, 0.0, 1.48), 0.84, 0.008, "HoloCyan", rot=(radians(6), radians(-8), 0), maj_seg=48, min_seg=8),
        sphere("HoloMoon1", (0.64, 0.18, 1.54), (0.048, 0.048, 0.048), "HoloAmber", segs=18, rings=12),
        sphere("HoloMoon2", (-0.78, -0.22, 1.40), (0.036, 0.036, 0.036), "HoloCyan", segs=16, rings=10),
    ]
    finalize_single("holo_starmap_table", p, views=[("three_quarter", 36, 22, 3.0), ("front", 0, 16, 3.0)], add_floor=True)


def build_cargo_crane_hoist():
    """Overhead industrial I-beam gantry trolley hoist with winch drum & hook (~3.6 m rail span)."""
    clear_scene()
    p = [
        # Overhead I-beam girder
        box("BeamWeb", (0.0, 0.0, 2.38), (3.60, 0.09, 0.26), "HazardAmber", bevel=0.008),
        box("BeamTop", (0.0, 0.0, 2.52), (3.60, 0.30, 0.06), "DarkFrame", bevel=0.006),
        box("BeamBot", (0.0, 0.0, 2.24), (3.60, 0.30, 0.06), "DarkFrame", bevel=0.006),
        # Rolling carriage trolley + winch drum
        box("TrolleyFrame", (0.0, 0.0, 2.04), (0.76, 0.44, 0.24), "Gunmetal", bevel=0.014),
        cyl("WinchDrum", (0.0, 0.0, 1.94), 0.125, 0.125, 0.38, "Copper", rot=(0, radians(90), 0), verts=24),
        # Trolley side rollers
        cyl("RollL", (-0.28, -0.17, 2.22), 0.055, 0.055, 0.08, "Chrome", rot=(radians(90), 0, 0), verts=18),
        cyl("RollR", (0.28, -0.17, 2.22), 0.055, 0.055, 0.08, "Chrome", rot=(radians(90), 0, 0), verts=18),
        cyl("RollBL", (-0.28, 0.17, 2.22), 0.055, 0.055, 0.08, "Chrome", rot=(radians(90), 0, 0), verts=18),
        cyl("RollBR", (0.28, 0.17, 2.22), 0.055, 0.055, 0.08, "Chrome", rot=(radians(90), 0, 0), verts=18),
        # Twin hoist cables descending to pulley block
        cyl("CableL", (-0.09, 0.0, 1.38), 0.014, 0.014, 1.12, "Chrome", verts=10),
        cyl("CableR", (0.09, 0.0, 1.38), 0.014, 0.014, 1.12, "Chrome", verts=10),
        # Pulley block & heavy J-hook
        box("PulleyBlock", (0.0, 0.0, 0.78), (0.30, 0.16, 0.24), "HazardAmber", bevel=0.014),
        cyl("PulleyPin", (0.0, 0.0, 0.62), 0.036, 0.036, 0.10, "DarkFrame", verts=16),
        torus("HoistHook", (0.0, 0.0, 0.44), 0.115, 0.028, "DarkFrame", rot=(radians(90), 0, 0), maj_seg=22, min_seg=10),
    ]
    finalize_single("cargo_crane_hoist", p, views=[("three_quarter", 34, 10, 3.0), ("front", 0, 6, 3.0)], add_floor=False)


def build_wall_signage_frame():
    """Sleek beveled corridor wall wayfinding sign frame (~1.6 m wide x 0.56 m tall)."""
    clear_scene()
    p = [
        box("BackChassis", (0.0, 0.06, 0.0), (1.60, 0.08, 0.56), "DarkFrame", bevel=0.012),
        box("FacePlate", (0.0, 0.01, 0.0), (1.48, 0.04, 0.44), "SlateSteel", bevel=0.008),
        box("TrimTop", (0.0, -0.015, 0.245), (1.56, 0.045, 0.045), "Copper", bevel=0.006),
        box("TrimBot", (0.0, -0.015, -0.245), (1.56, 0.045, 0.045), "Copper", bevel=0.006),
        box("StatusBar", (-0.54, -0.018, 0.0), (0.28, 0.02, 0.26), "HoloCyan", bevel=0.004),
        box("TextLine1", (0.16, -0.018, 0.07), (0.86, 0.015, 0.065), "WarmGlow", bevel=0.003),
        box("TextLine2", (0.06, -0.018, -0.08), (0.66, 0.015, 0.045), "Pearl", bevel=0.002),
    ]
    finalize_single("wall_signage_frame", p, views=[("front", 0, 6, 2.75), ("three_quarter", 34, 10, 2.75)], add_floor=False)


def build_med_bay_pod():
    """Sculpted medical/cryo examination bed with arched scanner canopy & vitals arm (~2.45 m long, base z=0)."""
    clear_scene()
    p = [
        # Heavy pedestal base & sleek tapered lower shell
        box("BaseFoot", (0.0, 0.0, 0.09), (0.94, 1.86, 0.18), "DarkFrame", bevel=0.024),
        box("BodyHull", (0.0, 0.0, 0.44), (1.06, 2.24, 0.52), "Pearl", bevel=0.050),
        box("SideAccentL", (-0.535, 0.0, 0.42), (0.03, 1.92, 0.065), "MedGreen", bevel=0.004),
        box("SideAccentR", (0.535, 0.0, 0.42), (0.03, 1.92, 0.065), "MedGreen", bevel=0.004),
        # Cushioned medical mattress pad & contoured headrest
        box("Mattress", (0.0, 0.0, 0.74), (0.90, 2.08, 0.12), "CushionBlue", bevel=0.030),
        box("Pillow", (0.0, -0.82, 0.83), (0.56, 0.34, 0.09), "Pearl", rot=(radians(10), 0, 0), bevel=0.025),
        # Arched bioluminescent medical scanner ring spanning bed
        torus("ScanArch", (0.0, -0.18, 0.82), 0.58, 0.052, "SlateSteel", rot=(radians(90), 0, 0), maj_seg=32, min_seg=12),
        torus("ScanGlow", (0.0, -0.18, 0.82), 0.54, 0.014, "HoloCyan", rot=(radians(90), 0, 0), maj_seg=32, min_seg=8),
        # Partial transparent cryo canopy hood over upper torso
        sphere("CanopyDome", (0.0, -0.62, 0.90), (0.48, 0.56, 0.34), "CanopyGlass", segs=28, rings=16),
        # Articulated vitals monitor arm on side
        cyl("MonPost", (0.58, -0.44, 0.96), 0.026, 0.024, 0.82, "Chrome", verts=16),
        box("MonArm", (0.46, -0.44, 1.36), (0.28, 0.04, 0.04), "Gunmetal", bevel=0.005),
        box("MonScreen", (0.32, -0.44, 1.38), (0.40, 0.026, 0.24), "HoloCyan", rot=(0, radians(-14), radians(-22)), bevel=0.004),
    ]
    finalize_single("med_bay_pod", p, views=[("three_quarter", 36, 18, 3.0), ("right", 90, 14, 3.0)], add_floor=True)


def main():
    build_atrium_reception_desk()
    build_holo_starmap_table()
    build_cargo_crane_hoist()
    build_wall_signage_frame()
    build_med_bay_pod()


if __name__ == "__main__":
    main()
