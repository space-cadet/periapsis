"""Generate a sleek, menacing single-pilot stealth orbital shuttle GLB for Asterion (0.8.7 / 0.8.8).

Run from repository root:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/shuttle.py

Coordinate convention:
- Blender: -Y is nose/forward, +Z is up, +X is starboard (right).
- Landing gear pads rest cleanly at z = 0.0 (Godot Y = 0.0).
- Overall: ~5.45 m long x 3.92 m span x 1.78 m low-profile stealth height.
- Separate articulated nodes preserved on export: Hull, Canopy, DockingHatch.

Outputs:
    art/shuttle/shuttle.blend
    art/shuttle/shuttle.glb
    art/shuttle/renders/*.png
    art/shuttle/audit.json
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

OUT_DIR = REPO_ROOT / "art" / "shuttle"

PALETTE = {
    "ObsidianArmor": ((0.065, 0.078, 0.095, 1.0), 0.72, 0.34, None),
    "GunmetalPlate": ((0.16, 0.19, 0.23, 1.0), 0.82, 0.30, None),
    "CarbonFrame": ((0.032, 0.038, 0.048, 1.0), 0.45, 0.48, None),
    "TitaniumNozzle": ((0.30, 0.34, 0.39, 1.0), 0.94, 0.24, None),
    "TacticalOrange": ((0.92, 0.33, 0.09, 1.0), 0.12, 0.32, None),
    "SmokedCanopy": ((0.025, 0.055, 0.085, 1.0), 0.92, 0.05, (0.02, 0.10, 0.15, 1.0)),
    "IonCore": ((0.18, 0.88, 1.0, 1.0), 0.0, 0.12, (0.20, 0.92, 1.0, 1.0)),
    "NavRed": ((0.98, 0.14, 0.10, 1.0), 0.0, 0.18, (1.0, 0.16, 0.10, 1.0)),
    "NavCyan": ((0.18, 0.94, 0.82, 1.0), 0.0, 0.18, (0.22, 0.98, 0.86, 1.0)),
    "NoseLamp": ((0.95, 0.98, 1.0, 1.0), 0.0, 0.15, (0.95, 0.98, 1.0, 1.0)),
}


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_mat(name: str, emit_strength: float = 5.5):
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
            bsdf.inputs["Emission Strength"].default_value = 0.25 if name == "SmokedCanopy" else emit_strength
    if name in ("ObsidianArmor", "GunmetalPlate"):
        blender_audit.apply_micro_pbr_maps(mat, style="panel", scale=2.2, normal_strength=0.30)
    elif name == "TitaniumNozzle":
        blender_audit.apply_micro_pbr_maps(mat, style="brushed", scale=3.0, normal_strength=0.25)
    elif name == "CarbonFrame":
        blender_audit.apply_micro_pbr_maps(mat, style="rubber", scale=3.5, normal_strength=0.18)
    return mat


def add_bevel(obj, width=0.010, segments=2):
    mod = obj.modifiers.new("Bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = radians(28.0)


def make_smooth(obj, smooth=True):
    for poly in obj.data.polygons:
        poly.use_smooth = smooth


def add_box(name, loc, size, mat_name, rot=(0.0, 0.0, 0.0), bevel=0.008, segments=2):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0:
        add_bevel(obj, width=bevel, segments=segments)
    obj.data.materials.append(get_mat(mat_name))
    return obj


def add_cyl(name, loc, radius, depth, mat_name, rot=(0.0, 0.0, 0.0), verts=24, bevel=0.003):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    if bevel > 0:
        add_bevel(obj, width=bevel, segments=1)
    obj.data.materials.append(get_mat(mat_name))
    make_smooth(obj)
    return obj


def add_loft(name, sections, mat_name, close_ends=True, smooth=False, bevel=0.0):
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
    if close_ends:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(get_mat(mat_name))
    if bevel > 0:
        add_bevel(obj, width=bevel, segments=1)
    make_smooth(obj, smooth)
    return obj


def add_hollow_nozzle(name, center_x, y_front, y_back, z, r_throat, r_exit, thickness, mat_name, verts=28):
    """Build a true hollow tapered exhaust nozzle so the glowing plasma core shines straight out."""
    profile = [
        (r_throat, y_front),
        (r_throat * 0.92, y_front + (y_back - y_front) * 0.22),
        (r_exit * 0.96, y_front + (y_back - y_front) * 0.65),
        (r_exit, y_back),
        (r_exit - thickness, y_back),
        (r_exit * 0.96 - thickness, y_front + (y_back - y_front) * 0.65),
        (r_throat * 0.92 - thickness, y_front + (y_back - y_front) * 0.22),
        (r_throat - thickness, y_front),
    ]
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    bm = bmesh.new()
    rings = []
    for r, y in profile:
        ring = []
        for i in range(verts):
            a = 2.0 * pi * i / verts
            ring.append(bm.verts.new(Vector((center_x + r * cos(a), y, z + r * sin(a)))))
        rings.append(ring)
    m = len(rings)
    for k in range(m):
        r0 = rings[k]
        r1 = rings[(k + 1) % m]
        for i in range(verts):
            inext = (i + 1) % verts
            bm.faces.new((r0[i], r0[inext], r1[inext], r1[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(get_mat(mat_name))
    make_smooth(obj, True)
    return obj


def chine_ring(y, rx, rz_top, rz_bot, z_mid, shoulder=0.58, chine_z=0.02):
    """Sharp stealth-fighter diamond/hex lifting-body cross-section."""
    return [
        (0.0, y, z_mid + rz_top),
        (rx * shoulder, y, z_mid + rz_top * 0.64),
        (rx, y, z_mid + chine_z),
        (rx * 0.72, y, z_mid - rz_bot * 0.88),
        (0.0, y, z_mid - rz_bot),
        (-rx * 0.72, y, z_mid - rz_bot * 0.88),
        (-rx, y, z_mid + chine_z),
        (-rx * shoulder, y, z_mid + rz_top * 0.64),
    ]


def build_hull():
    parts = []
    # Long aggressive wedge fuselage (nose y = -2.85 -> aft transom y = +1.92)
    stations = [
        (-2.85, 0.11, 0.055, 0.045, 0.60, 0.50, 0.0),
        (-2.30, 0.38, 0.16,  0.10,  0.65, 0.54, 0.0),
        (-1.60, 0.68, 0.28,  0.16,  0.72, 0.56, 0.02),
        (-0.85, 0.90, 0.38,  0.22,  0.78, 0.58, 0.03),
        (0.05,  1.06, 0.46,  0.26,  0.82, 0.60, 0.04),
        (1.05,  1.10, 0.46,  0.26,  0.84, 0.60, 0.04),
        (1.92,  0.92, 0.36,  0.22,  0.84, 0.56, 0.02),
    ]
    hull = add_loft("StealthFuselage", [chine_ring(*s) for s in stations], "ObsidianArmor", smooth=False, bevel=0.014)
    parts.append(hull)

    # Dorsal armor spine plates (lighter gunmetal contrast for crisp read in dark space)
    parts.append(add_box("NoseSpinePlate", (0.0, -1.78, 0.84), (0.34, 0.92, 0.05), "GunmetalPlate", rot=(radians(11), 0, 0), bevel=0.008))
    parts.append(add_box("AftSpinePlate", (0.0, 1.02, 1.24), (0.64, 1.56, 0.16), "GunmetalPlate", bevel=0.018))
    parts.append(add_box("AftSpineVent", (0.0, 1.48, 1.33), (0.38, 0.52, 0.06), "CarbonFrame", bevel=0.008))

    # Nose pitot / sensor splitter + stealth headlamps
    parts.append(add_box("NoseSplitter", (0.0, -2.55, 0.55), (0.28, 0.62, 0.035), "CarbonFrame", bevel=0.006))
    for side in (-1, 1):
        parts.append(add_box(f"NoseAccent_{side}", (side * 0.24, -2.18, 0.67), (0.035, 0.46, 0.024), "TacticalOrange", rot=(0, 0, radians(side * 20)), bevel=0.004))
        parts.append(add_box(f"Headlamp_{side}", (side * 0.22, -2.42, 0.58), (0.09, 0.04, 0.028), "NoseLamp", bevel=0.003))

        # Aggressive angled intake nacelles hugging the fuselage shoulders
        nac_s = [
            chine_ring(-0.82, 0.22, 0.16, 0.13, 0.88, 0.60, 0.0),
            chine_ring(-0.15, 0.27, 0.21, 0.16, 0.90, 0.62, 0.0),
            chine_ring(1.48,  0.26, 0.21, 0.16, 0.90, 0.62, 0.0),
            chine_ring(1.86,  0.21, 0.16, 0.13, 0.89, 0.60, 0.0),
        ]
        # Shift nacelle x
        nac_s = [[(pt[0] + side * 0.86, pt[1], pt[2]) for pt in ring] for ring in nac_s]
        parts.append(add_loft(f"IntakeNacelle_{side}", nac_s, "GunmetalPlate", smooth=False, bevel=0.012))
        # Dark recessed intake mouth + orange lip
        parts.append(add_box(f"IntakeMouth_{side}", (side * 0.86, -0.80, 0.88), (0.32, 0.06, 0.19), "CarbonFrame", bevel=0.006))
        parts.append(add_box(f"IntakeStrip_{side}", (side * 1.07, 0.35, 0.93), (0.03, 1.32, 0.042), "TacticalOrange", bevel=0.005))

        # Razor-swept delta wings
        w_root = [
            (side * 0.92, -0.58, 0.83),
            (side * 0.92, 1.66, 0.86),
            (side * 0.92, 1.66, 0.74),
            (side * 0.92, -0.58, 0.77),
        ]
        w_tip = [
            (side * 1.94, 1.04, 0.76),
            (side * 1.94, 1.82, 0.78),
            (side * 1.94, 1.82, 0.72),
            (side * 1.94, 1.04, 0.72),
        ]
        if side < 0:
            w_root = list(reversed(w_root))
            w_tip = list(reversed(w_tip))
        parts.append(add_loft(f"DeltaWing_{side}", [w_root, w_tip], "ObsidianArmor", smooth=False, bevel=0.008))

        # Canted outward twin vertical tail fins (stealth F-22/Y-wing hybrid vibe)
        f_root = [
            (side * 1.18, 0.76, 0.92),
            (side * 1.18, 1.84, 0.94),
            (side * 1.25, 1.84, 0.94),
            (side * 1.25, 0.76, 0.92),
        ]
        f_tip = [
            (side * 1.56, 1.48, 1.72),
            (side * 1.56, 2.02, 1.72),
            (side * 1.60, 2.02, 1.72),
            (side * 1.60, 1.48, 1.72),
        ]
        if side < 0:
            f_root = list(reversed(f_root))
            f_tip = list(reversed(f_tip))
        parts.append(add_loft(f"TailFin_{side}", [f_root, f_tip], "GunmetalPlate", smooth=False, bevel=0.006))
        parts.append(add_box(f"FinStripe_{side}", (side * 1.52, 1.70, 1.58), (0.045, 0.38, 0.048), "TacticalOrange", rot=(0, radians(side * 26), 0), bevel=0.004))

        # Wingtip nav lights & forward RCS vents
        nav_mat = "NavRed" if side < 0 else "NavCyan"
        parts.append(add_box(f"WingNav_{side}", (side * 1.95, 1.38, 0.76), (0.035, 0.16, 0.032), nav_mat, bevel=0.004))
        parts.append(add_box(f"RCSBlock_{side}", (side * 0.72, -1.28, 0.78), (0.12, 0.22, 0.09), "CarbonFrame", bevel=0.008))

    # Aft engine transom housing
    parts.append(add_box("EngineTransom", (0.0, 1.88, 0.84), (1.42, 0.24, 0.56), "CarbonFrame", bevel=0.018))

    # Twin hollow vectored ion/plasma thruster bells + deep glowing cores
    for side in (-1, 1):
        cx = side * 0.39
        parts.append(add_cyl(f"NozzleRing_{side}", (cx, 1.98, 0.84), 0.25, 0.12, "GunmetalPlate", rot=(radians(90), 0, 0), verts=24))
        parts.append(add_hollow_nozzle(f"ThrusterBell_{side}", cx, 2.00, 2.48, 0.84, 0.24, 0.31, 0.032, "TitaniumNozzle", verts=28))
        # Outer petal armor shroud strips
        for k in range(6):
            a = radians(k * 60 + 30)
            px = cx + 0.285 * cos(a)
            pz = 0.84 + 0.285 * sin(a)
            parts.append(add_box(f"NozzlePetal_{side}_{k}", (px, 2.26, pz), (0.08, 0.26, 0.025), "ObsidianArmor", rot=(0, a + pi * 0.5, 0), bevel=0.003))
        # Deep glowing plasma core recessed cleanly inside hollow bell
        parts.append(add_cyl(f"PlasmaCore_{side}", (cx, 2.16, 0.84), 0.19, 0.06, "IonCore", rot=(radians(90), 0, 0), verts=20, bevel=0.0))

    # Low-slung angular landing skids resting cleanly at z = 0.0
    for side in (-1, 1):
        parts.append(add_box(f"SkidBeam_{side}", (side * 0.78, 0.26, 0.032), (0.12, 2.05, 0.064), "CarbonFrame", bevel=0.010))
        parts.append(add_box(f"SkidBlade_{side}", (side * 0.78, -0.82, 0.056), (0.12, 0.26, 0.052), "TacticalOrange", rot=(radians(-22), 0, 0), bevel=0.008))
        for y_s, z_top in [(-0.42, 0.58), (0.94, 0.58)]:
            p0 = Vector((side * 0.78, y_s, 0.05))
            p1 = Vector((side * 0.52, y_s, z_top))
            mid = (p0 + p1) * 0.5
            vec = p1 - p0
            rot = vec.to_track_quat("Z", "Y").to_euler()
            parts.append(add_box(f"SkidStrut_{side}_{y_s:.1f}", mid, (0.065, 0.11, vec.length), "GunmetalPlate", rot=rot, bevel=0.006))

    # Interior cockpit seat visible through smoked glass
    parts.append(add_box("CockpitTub", (0.0, -0.62, 1.06), (0.76, 1.05, 0.14), "CarbonFrame", bevel=0.015))
    parts.append(add_box("SeatBack", (0.0, -0.18, 1.24), (0.38, 0.12, 0.38), "TacticalOrange", rot=(radians(-22), 0, 0), bevel=0.018))
    parts.append(add_box("Headrest", (0.0, -0.09, 1.44), (0.22, 0.10, 0.14), "CarbonFrame", rot=(radians(-15), 0, 0), bevel=0.015))

    return join_group("Hull", parts)


def build_canopy():
    """Separate articulated node so boarding animation can lift the smoked stealth canopy."""
    parts = []
    def facet_arch(y, rx, rz, z0):
        return [
            (0.0, y, z0 + rz),
            (rx * 0.52, y, z0 + rz * 0.74),
            (rx, y, z0),
            (-rx, y, z0),
            (-rx * 0.52, y, z0 + rz * 0.74),
        ]
    canopy_stations = [
        facet_arch(-1.48, 0.24, 0.08, 1.02),
        facet_arch(-1.02, 0.44, 0.28, 1.12),
        facet_arch(-0.48, 0.52, 0.40, 1.18),
        facet_arch(0.18,  0.48, 0.36, 1.22),
        facet_arch(0.42,  0.38, 0.24, 1.22),
    ]
    parts.append(add_loft("CanopyGlass", canopy_stations, "SmokedCanopy", smooth=False, bevel=0.008))
    # Flush side rails hugging the hull/canopy seam
    for side in (-1, 1):
        parts.append(add_box(f"CanopyRail_{side}", (side * 0.48, -0.45, 1.15), (0.045, 1.24, 0.045), "CarbonFrame", bevel=0.006))
    return join_group("Canopy", parts)


def build_docking_hatch():
    """Separate articulated dorsal docking hatch collar."""
    parts = [
        add_cyl("DockCollar", (0.0, 0.88, 1.36), 0.36, 0.12, "GunmetalPlate", verts=24, bevel=0.010),
        add_cyl("DockSeal", (0.0, 0.88, 1.425), 0.33, 0.025, "TacticalOrange", verts=24, bevel=0.003),
        add_cyl("DockLid", (0.0, 0.88, 1.445), 0.28, 0.038, "ObsidianArmor", verts=24, bevel=0.006),
        add_box("DockBar", (0.0, 0.88, 1.47), (0.36, 0.06, 0.025), "TitaniumNozzle", bevel=0.004),
    ]
    return join_group("DockingHatch", parts)


def join_group(name, objs):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        bpy.context.view_layer.objects.active = obj
        for mod in list(obj.modifiers):
            try:
                bpy.ops.object.modifier_apply(modifier=mod.name)
            except Exception:
                pass
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = name
    joined.data.name = f"{name}_Mesh"
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.uv.smart_project(angle_limit=radians(66.0), island_margin=0.015)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return joined


def main():
    clear_scene()
    hull = build_hull()
    canopy = build_canopy()
    hatch = build_docking_hatch()

    # Keep Canopy & DockingHatch parented cleanly under Hull
    for child in (canopy, hatch):
        child.parent = hull
        child.matrix_parent_inverse = hull.matrix_world.inverted()

    all_objs = [hull, canopy, hatch]
    metrics = blender_audit.collect_scene_metrics(all_objs)
    metrics["nodes"] = [o.name for o in all_objs]

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    blend_path = OUT_DIR / "shuttle.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(blend_path))

    glb_path = OUT_DIR / "shuttle.glb"
    bpy.ops.object.select_all(action="DESELECT")
    for o in all_objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = hull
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
    metrics["asset_id"] = "shuttle"
    print(f"[SHUTTLE] Exported {glb_path} ({glb_kb} KB) | {metrics['verts']} v / {metrics['tris']} t | size={metrics['size_m']} m | min={metrics['min_m']}")

    target = Vector(metrics["center_m"])
    sx, sy, sz = metrics["size_m"]
    radius = max(sx, sy, sz) * 0.56
    blender_audit.render_orbit_views(
        OUT_DIR / "renders",
        target=target,
        radius=radius,
        views=[
            ("three_quarter_front", 38, 16, 2.85),
            ("side_profile", 90, 7, 2.85),
            ("rear_engines", 146, 14, 2.85),
            ("top_three_quarter", 32, 46, 2.95),
        ],
        res_x=760,
        res_y=500,
        add_floor=True,
    )
    blender_audit.write_audit_json(OUT_DIR / "audit.json", metrics)


if __name__ == "__main__":
    main()
