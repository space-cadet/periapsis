"""Generate high-detail Cargo Hold industrial assets:
    1. art/exo_dock_rack/exo_dock_rack.{blend,glb}          (wall-mounted exoskeleton charging gantry & cradle)
    2. art/cargo_crate_stack/cargo_crate_stack.{blend,glb}  (strapped hard-shell freight cases with latches)
    3. art/pipe_manifold/pipe_manifold.{blend,glb}          (wall coolant pipe run with valves & pressure gauges)

Run from repository root:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/cargo_props_kit.py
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
    "SteelDark":   ((0.10, 0.12, 0.15, 1.0), 0.80, 0.38, None, "brushed"),
    "Gunmetal":    ((0.22, 0.26, 0.30, 1.0), 0.86, 0.30, None, "brushed"),
    "HullPlate":   ((0.58, 0.62, 0.64, 1.0), 0.45, 0.36, None, "panel"),
    "HazardAmber": ((0.94, 0.56, 0.10, 1.0), 0.18, 0.30, None, "panel"),
    "HazardRed":   ((0.82, 0.18, 0.14, 1.0), 0.22, 0.32, None, None),
    "Copper":      ((0.82, 0.44, 0.22, 1.0), 0.94, 0.22, None, "brushed"),
    "Chrome":      ((0.88, 0.90, 0.93, 1.0), 0.98, 0.10, None, None),
    "CrateOlive":  ((0.26, 0.30, 0.24, 1.0), 0.15, 0.46, None, "panel"),
    "CrateBlue":   ((0.18, 0.30, 0.40, 1.0), 0.18, 0.44, None, "panel"),
    "StrapBlack":  ((0.06, 0.065, 0.075, 1.0), 0.04, 0.72, None, "rubber"),
    "GlowCyan":    ((0.20, 0.92, 1.0, 1.0),  0.0,  0.10, (0.22, 0.94, 1.0, 1.0), None),
    "GlowAmber":   ((1.0, 0.64, 0.14, 1.0),  0.0,  0.12, (1.0, 0.62, 0.14, 1.0), None),
    "GlowGreen":   ((0.20, 0.92, 0.48, 1.0), 0.0,  0.12, (0.22, 0.94, 0.50, 1.0), None),
    "GaugeFace":   ((0.92, 0.90, 0.84, 1.0), 0.0,  0.22, None, None),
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
            bsdf.inputs["Emission Strength"].default_value = 4.6
    if tex_style:
        blender_audit.apply_micro_pbr_maps(mat, style=tex_style, scale=2.4, normal_strength=0.25)
    return mat


def box(name, loc, size, mat_name, rot=(0, 0, 0), bevel=0.008):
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
    return obj


def cyl(name, loc, r, depth, mat_name, rot=(0, 0, 0), verts=20):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(get_mat(mat_name))
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def torus(name, loc, major_r, minor_r, mat_name, rot=(0, 0, 0), major_seg=24, minor_seg=10):
    bpy.ops.mesh.primitive_torus_add(
        major_radius=major_r, minor_radius=minor_r,
        major_segments=major_seg, minor_segments=minor_seg,
        location=loc, rotation=rot,
    )
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(get_mat(mat_name))
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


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
    print(f"[CARGO_KIT] {asset_id}: {glb_kb} KB | {metrics['verts']} v / {metrics['tris']} t | size={metrics['size_m']} m | min={metrics['min_m']}")

    target = Vector(metrics["center_m"])
    sx, sy, sz = metrics["size_m"]
    radius = max(sx, sy, sz) * 0.56
    blender_audit.render_orbit_views(out_dir / "renders", target=target, radius=radius, views=views, res_x=680, res_y=560, add_floor=add_floor)
    blender_audit.write_audit_json(out_dir / "audit.json", metrics)


def build_exo_dock_rack():
    """Minimal wall-mounted dorsal attachment bracket to which the exoskeleton frame latches (~0.88 m wide x 0.96 m tall)."""
    clear_scene()
    p = [
        # Clean beveled wall mounting plate (back flush near y = +0.10)
        box("WallMountPlate", (0.0, 0.08, 1.44), (0.86, 0.07, 0.88), "Gunmetal", bevel=0.014),
        # Central vertical docking spine & copper charging socket
        box("DockSpine", (0.0, 0.01, 1.44), (0.34, 0.11, 0.72), "SteelDark", bevel=0.012),
        cyl("PowerSocket", (0.0, -0.05, 1.44), 0.082, 0.06, "Copper", rot=(radians(90), 0, 0), verts=22),
        cyl("PowerGlow", (0.0, -0.082, 1.44), 0.052, 0.018, "GlowCyan", rot=(radians(90), 0, 0), verts=20),
        # Slim top status bar
        box("StatusLED", (0.0, 0.035, 1.82), (0.42, 0.03, 0.045), "GlowGreen", bevel=0.004),
        # Compact upper/lower guide crossbars
        box("UpperBracket", (0.0, 0.02, 1.72), (0.68, 0.09, 0.08), "HullPlate", bevel=0.008),
        box("LowerBracket", (0.0, 0.02, 1.16), (0.68, 0.09, 0.08), "HullPlate", bevel=0.008),
    ]
    for side in (-1, 1):
        p.extend([
            # Wall anchor bolts (corners)
            cyl(f"BoltTop_{side}", (side * 0.36, 0.04, 1.80), 0.024, 0.024, "Chrome", rot=(radians(90), 0, 0), verts=12),
            cyl(f"BoltBot_{side}", (side * 0.36, 0.04, 1.08), 0.024, 0.024, "Chrome", rot=(radians(90), 0, 0), verts=12),
            # Compact yellow locking clamp prongs that grip the exoskeleton torso frame
            box(f"LatchArm_{side}", (side * 0.28, -0.10, 1.44), (0.07, 0.26, 0.11), "HazardAmber", rot=(0, 0, radians(-side * 10)), bevel=0.008),
            box(f"LatchTip_{side}", (side * 0.24, -0.23, 1.44), (0.09, 0.05, 0.12), "SteelDark", bevel=0.006),
        ])
    finalize_single("exo_dock_rack", p, views=[("three_quarter", 34, 12, 3.0), ("front", 0, 8, 3.0), ("right", 90, 8, 3.0)], add_floor=False)


def build_cargo_crate_stack():
    """Cluster of 3 strapped hard-shell industrial freight cases with latches & corner bumpers (base z = 0)."""
    clear_scene()
    p = []

    def add_case(tag, loc, size, mat_body, yaw_deg=0.0):
        cx, cy, cz = loc
        sx, sy, sz = size
        rot = (0, 0, radians(yaw_deg))
        p.append(box(f"{tag}_Body", (cx, cy, cz), (sx, sy, sz), mat_body, rot=rot, bevel=0.018))
        # Lid seam collar
        p.append(box(f"{tag}_Rim", (cx, cy, cz + sz * 0.24), (sx * 1.03, sy * 1.03, sz * 0.08), "SteelDark", rot=rot, bevel=0.008))
        # Dual tie-down straps
        for off in (-sx * 0.28, sx * 0.28):
            ox = cx + off * cos(radians(yaw_deg))
            oy = cy + off * sin(radians(yaw_deg))
            p.append(box(f"{tag}_Strap_{off:.2f}", (ox, oy, cz), (0.06, sy * 1.05, sz * 1.03), "StrapBlack", rot=rot, bevel=0.004))
        # Corner latches
        for side in (-1, 1):
            ox = cx + side * sx * 0.30 * cos(radians(yaw_deg)) - (sy * 0.52) * sin(radians(yaw_deg))
            oy = cy + side * sx * 0.30 * sin(radians(yaw_deg)) - (sy * 0.52) * cos(radians(yaw_deg))
            p.append(box(f"{tag}_Latch_{side}", (ox, oy, cz + sz * 0.20), (0.08, 0.04, 0.12), "Chrome", rot=rot, bevel=0.004))
        # Hazard badge on front face
        bx = cx - (sy * 0.515) * sin(radians(yaw_deg))
        by = cy - (sy * 0.515) * cos(radians(yaw_deg))
        p.append(box(f"{tag}_Badge", (bx, by, cz - sz * 0.06), (sx * 0.28, 0.02, sz * 0.18), "HazardAmber", rot=rot, bevel=0.003))

    add_case("BaseBig", (0.0, 0.0, 0.32), (1.36, 0.86, 0.64), "CrateOlive", 0.0)
    add_case("TopSmall", (-0.22, -0.02, 0.84), (0.76, 0.62, 0.40), "CrateBlue", 6.0)
    add_case("SideCase", (0.98, 0.12, 0.24), (0.58, 0.72, 0.48), "HullPlate", -14.0)
    # Loose pressure canister tucked beside cases
    p.append(cyl("Canister", (0.92, -0.44, 0.22), 0.11, 0.44, "HazardAmber", verts=18))
    p.append(cyl("CanValve", (0.92, -0.44, 0.46), 0.055, 0.07, "Chrome", verts=14))

    finalize_single("cargo_crate_stack", p, views=[("three_quarter", 36, 18, 2.75), ("front", 0, 10, 2.75)], add_floor=True)


def build_pipe_manifold():
    """Wall-mounted industrial coolant/pressurant pipe run with flanged valves & pressure gauges (~3.6 m wide)."""
    clear_scene()
    p = [
        # Heavy mounting backplate brackets
        box("BackRailTop", (0.0, 0.14, 0.72), (3.40, 0.06, 0.14), "SteelDark", bevel=0.008),
        box("BackRailBot", (0.0, 0.14, 0.22), (3.40, 0.06, 0.14), "SteelDark", bevel=0.008),
        # Three parallel horizontal pipes (thick main coolant, medium copper line, slim amber line)
        cyl("MainPipe", (0.0, 0.0, 0.68), 0.095, 3.60, "HullPlate", rot=(0, radians(90), 0), verts=24),
        cyl("CopperPipe", (0.0, 0.0, 0.40), 0.058, 3.60, "Copper", rot=(0, radians(90), 0), verts=20),
        cyl("ReturnPipe", (0.0, 0.0, 0.18), 0.042, 3.60, "HazardAmber", rot=(0, radians(90), 0), verts=18),
    ]
    # Vertical flanged clamp collars along pipe run
    for cx in (-1.45, -0.50, 0.50, 1.45):
        p.append(box(f"Clamp_{cx}", (cx, 0.04, 0.44), (0.10, 0.24, 0.80), "Gunmetal", bevel=0.008))
        p.append(cyl(f"FlangeMain_{cx}", (cx, 0.0, 0.68), 0.135, 0.06, "SteelDark", rot=(0, radians(90), 0), verts=20))
    # Two red handwheel gate valves
    for vx, vz in ((-0.92, 0.68), (0.86, 0.40)):
        p.append(cyl(f"ValveStem_{vx}", (vx, -0.14, vz), 0.025, 0.18, "Chrome", rot=(radians(90), 0, 0), verts=14))
        p.append(torus(f"ValveWheel_{vx}", (vx, -0.22, vz), 0.125, 0.022, "HazardRed", rot=(radians(90), 0, 0), major_seg=24, minor_seg=10))
        p.append(box(f"ValveSpokeH_{vx}", (vx, -0.22, vz), (0.24, 0.022, 0.022), "HazardRed", bevel=0.003))
        p.append(box(f"ValveSpokeV_{vx}", (vx, -0.22, vz), (0.022, 0.022, 0.24), "HazardRed", bevel=0.003))
    # Analog pressure gauges mounted on top pipe
    for gx in (-0.18, 0.18):
        p.append(cyl(f"GaugeStem_{gx}", (gx, -0.02, 0.80), 0.018, 0.14, "Chrome", verts=12))
        p.append(cyl(f"GaugeBody_{gx}", (gx, -0.04, 0.91), 0.095, 0.06, "Gunmetal", rot=(radians(90), 0, 0), verts=22))
        p.append(cyl(f"GaugeFace_{gx}", (gx, -0.072, 0.91), 0.076, 0.012, "GaugeFace", rot=(radians(90), 0, 0), verts=20))
        p.append(box(f"GaugeNeedle_{gx}", (gx + 0.018, -0.08, 0.925), (0.055, 0.006, 0.010), "HazardRed", rot=(0, radians(38 if gx < 0 else -25), 0), bevel=0.001))

    finalize_single("pipe_manifold", p, views=[("front", 0, 8, 2.55), ("three_quarter", 34, 14, 2.55)], add_floor=False)


def main():
    build_exo_dock_rack()
    build_cargo_crate_stack()
    build_pipe_manifold()


if __name__ == "__main__":
    main()
