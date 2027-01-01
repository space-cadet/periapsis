"""Generate 4 polished original hard-sci-fi Human Spacecraft GLBs for Periapsis/Asterion.

Run from repository root (sequentially on 8 GB M2):
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/human_spacecraft.py
"""
from math import cos, pi, radians, sin
from pathlib import Path
import sys
from mathutils import Vector

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools"))
import fleet_armory_common as fc


def _concave_dish(name, center, outer_r, depth, thickness, mat_name, rot=(0, 0, 0), segs=28):
    """True concave parabolic dish bowl centered at `center`, facing local +Z."""
    import bpy, bmesh
    from math import sqrt
    profile = []
    steps = 6
    for i in range(steps + 1):
        u = i / float(steps)
        r = max(0.03, outer_r * u)
        z = depth * (u * u)
        profile.append((r, z))
    for i in range(steps, -1, -1):
        u = i / float(steps)
        r = max(0.03, outer_r * u)
        z = depth * (u * u) - thickness
        profile.append((r, z))
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    bm = bmesh.new()
    rings = [[bm.verts.new(Vector((r * cos(2 * pi * k / segs), r * sin(2 * pi * k / segs), z))) for k in range(segs)] for r, z in profile]
    m = len(rings)
    for j in range(m):
        r0, r1 = rings[j], rings[(j + 1) % m]
        for k in range(segs):
            kn = (k + 1) % segs
            bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = center
    obj.rotation_euler = rot
    obj.data.materials.append(fc.get_mat(mat_name))
    fc.set_smooth(obj, True)
    fc.add_edge_split(obj, 42.0)
    return obj


def build_human_interceptor():
    """Fast stealth escort fighter (~8.4 m long x 6.3 m span, skids flush at z=0)."""
    fc.clear_scene()
    sc = 1.6
    hull_parts = []

    stations = [
        (-4.10, 0.08, 0.05, 0.04, 0.88, 0.48, 0.0),
        (-3.20, 0.34, 0.16, 0.10, 0.90, 0.54, 0.0),
        (-2.15, 0.62, 0.29, 0.17, 0.96, 0.58, 0.02),
        (-0.95, 0.88, 0.40, 0.24, 1.02, 0.60, 0.04),
        (0.45,  1.04, 0.46, 0.28, 1.05, 0.62, 0.05),
        (1.90,  1.12, 0.45, 0.28, 1.05, 0.60, 0.04),
        (3.15,  0.94, 0.36, 0.24, 1.04, 0.56, 0.02),
    ]
    hull_parts.append(fc.add_loft("Fuselage", [fc.chine_ring(*s) for s in stations], "CeramicPearl", bevel=0.018, pbr_scale=sc))
    hull_parts.append(fc.add_cyl("NoseProbe", (0.0, -4.48, 0.88), 0.022, 0.82, "BrushedTi", rot=(radians(90), 0, 0), verts=12))
    hull_parts.append(fc.add_box("NoseSplitter", (0.0, -3.55, 0.80), (0.36, 0.88, 0.04), "SlateGraphite", bevel=0.008, pbr_scale=sc))
    hull_parts.append(fc.add_box("BellyKeel", (0.0, -0.35, 0.72), (0.76, 4.20, 0.12), "ObsidianArmor", bevel=0.018, pbr_scale=sc))
    hull_parts.append(fc.add_box("DorsalSpine", (0.0, 1.50, 1.52), (0.58, 2.55, 0.18), "SlateGraphite", bevel=0.020, pbr_scale=sc))
    for k in range(5):
        hull_parts.append(fc.add_box(f"SpineVent_{k}", (0.0, 0.72 + k * 0.40, 1.62), (0.36, 0.22, 0.04), "CarbonFrame", bevel=0.005))
    hull_parts.append(fc.add_box("DorsalStripe", (0.0, -2.55, 1.08), (0.18, 0.85, 0.03), "TacticalOrange", rot=(radians(11), 0, 0), bevel=0.004))

    for side in (-1, 1):
        c_root = [(side * 0.54, -2.42, 0.96), (side * 0.54, -1.68, 0.98), (side * 0.54, -1.68, 0.91), (side * 0.54, -2.42, 0.91)]
        c_tip = [(side * 1.48, -2.68, 0.95), (side * 1.48, -2.22, 0.96), (side * 1.48, -2.22, 0.92), (side * 1.48, -2.68, 0.92)]
        if side < 0:
            c_root, c_tip = c_root[::-1], c_tip[::-1]
        hull_parts.append(fc.add_loft(f"Canard_{side}", [c_root, c_tip], "SlateGraphite", bevel=0.008, pbr_scale=sc))

        nac_s = [
            [(x + side * 0.96, y, z) for x, y, z in fc.chine_ring(-1.10, 0.26, 0.19, 0.15, 1.06, 0.62, 0.0)],
            [(x + side * 0.98, y, z) for x, y, z in fc.chine_ring(0.10, 0.31, 0.23, 0.18, 1.07, 0.62, 0.0)],
            [(x + side * 0.96, y, z) for x, y, z in fc.chine_ring(2.70, 0.29, 0.22, 0.17, 1.06, 0.60, 0.0)],
            [(x + side * 0.90, y, z) for x, y, z in fc.chine_ring(3.18, 0.22, 0.17, 0.14, 1.05, 0.58, 0.0)],
        ]
        hull_parts.append(fc.add_loft(f"Nacelle_{side}", nac_s, "ObsidianArmor", bevel=0.012, pbr_scale=sc))
        hull_parts.append(fc.add_box(f"IntakeLip_{side}", (side * 0.96, -1.08, 1.06), (0.38, 0.08, 0.22), "CarbonFrame", bevel=0.006))
        hull_parts.append(fc.add_box(f"IntakeTrim_{side}", (side * 1.24, 0.85, 1.12), (0.04, 2.15, 0.055), "TacticalOrange", bevel=0.005))

        w_root = [(side * 1.08, -0.52, 1.04), (side * 1.08, 2.86, 1.08), (side * 1.08, 2.86, 0.92), (side * 1.08, -0.52, 0.95)]
        w_mid = [(side * 2.45, 1.15, 0.98), (side * 2.45, 2.98, 1.01), (side * 2.45, 2.98, 0.91), (side * 2.45, 1.15, 0.92)]
        w_tip = [(side * 3.08, 1.98, 0.93), (side * 3.08, 3.02, 0.95), (side * 3.08, 3.02, 0.89), (side * 3.08, 1.98, 0.89)]
        if side < 0:
            w_root, w_mid, w_tip = w_root[::-1], w_mid[::-1], w_tip[::-1]
        hull_parts.append(fc.add_loft(f"MainWing_{side}", [w_root, w_mid, w_tip], "CeramicPearl", bevel=0.010, pbr_scale=sc))
        hull_parts.append(fc.add_box(f"WingTrim_{side}", (side * 2.10, 1.95, 1.01), (0.68, 0.22, 0.03), "TacticalOrange", rot=(0, 0, radians(side * -34)), bevel=0.004))

        f_root = [(side * 1.24, 1.20, 1.14), (side * 1.24, 2.96, 1.16), (side * 1.32, 2.96, 1.16), (side * 1.32, 1.20, 1.14)]
        f_tip = [(side * 1.72, 2.18, 2.08), (side * 1.72, 3.16, 2.08), (side * 1.77, 3.16, 2.08), (side * 1.77, 2.18, 2.08)]
        if side < 0:
            f_root, f_tip = f_root[::-1], f_tip[::-1]
        hull_parts.append(fc.add_loft(f"TailFin_{side}", [f_root, f_tip], "SlateGraphite", bevel=0.008, pbr_scale=sc))
        hull_parts.append(fc.add_box(f"FinTip_{side}", (side * 1.66, 2.68, 1.92), (0.06, 0.65, 0.055), "TacticalOrange", rot=(0, radians(side * 28), 0), bevel=0.004))

        # Tapered beveled swept wingtip stabilizer blade (replaces boxy slab)
        wl_root = [(side * 3.04, 2.06, 0.92), (side * 3.04, 2.96, 0.92), (side * 3.10, 2.96, 0.92), (side * 3.10, 2.06, 0.92)]
        wl_tip = [(side * 3.18, 2.50, 0.48), (side * 3.18, 3.04, 0.48), (side * 3.22, 3.04, 0.48), (side * 3.22, 2.50, 0.48)]
        if side < 0:
            wl_root, wl_tip = wl_root[::-1], wl_tip[::-1]
        hull_parts.append(fc.add_loft(f"Winglet_{side}", [wl_root, wl_tip], "ObsidianArmor", bevel=0.006))
        hull_parts.append(fc.add_box(f"NavLight_{side}", (side * 3.10, 2.48, 0.92), (0.04, 0.22, 0.04), "NavRed" if side < 0 else "NavGreen", bevel=0.004))
        hull_parts.append(fc.add_box(f"NoseLamp_{side}", (side * 0.28, -3.26, 0.84), (0.10, 0.05, 0.035), "NoseLamp", bevel=0.003))

        cx = side * 0.44
        hull_parts.append(fc.add_cyl(f"NozzleCollar_{side}", (cx, 3.16, 1.04), 0.30, 0.16, "GunmetalPlate", rot=(radians(90), 0, 0), verts=24))
        hull_parts.append(fc.add_hollow_nozzle(f"ThrusterBell_{side}", (cx, 3.18, 1.04), 0.29, 0.37, 0.56, 0.042, "BrushedTi", axis="Y", verts=28))
        for k in range(6):
            a = radians(k * 60 + 30)
            hull_parts.append(fc.add_box(f"Petal_{side}_{k}", (cx + 0.34 * cos(a), 3.48, 1.04 + 0.34 * sin(a)), (0.10, 0.32, 0.032), "ObsidianArmor", rot=(0, a + pi * 0.5, 0), bevel=0.004))
        hull_parts.append(fc.add_cyl(f"IonCore_{side}", (cx, 3.36, 1.04), 0.22, 0.08, "IonCyan", rot=(radians(90), 0, 0), verts=20))

    hull_parts.append(fc.add_box("CockpitTub", (0.0, -0.95, 1.32), (0.80, 1.35, 0.16), "CarbonFrame", bevel=0.015))
    hull_parts.append(fc.add_box("PilotSeat", (0.0, -0.45, 1.54), (0.42, 0.14, 0.44), "TacticalOrange", rot=(radians(-24), 0, 0), bevel=0.016))
    hull = fc.join_group("Hull", hull_parts, origin=(0.0, 0.0, 0.0))

    def arch(y, rx, rz, z0):
        return [(0.0, y, z0 + rz), (rx * 0.54, y, z0 + rz * 0.72), (rx, y, z0), (-rx, y, z0), (-rx * 0.54, y, z0 + rz * 0.72)]
    canopy_parts = [
        fc.add_loft("CanopyGlass", [
            arch(-2.02, 0.24, 0.09, 1.24),
            arch(-1.45, 0.46, 0.31, 1.34),
            arch(-0.75, 0.54, 0.44, 1.40),
            arch(0.15,  0.48, 0.38, 1.42),
            arch(0.45,  0.34, 0.22, 1.42),
        ], "SmokedCanopy", bevel=0.010),
        fc.add_box("CanopyFrameBow", (0.0, -1.28, 1.66), (0.58, 0.07, 0.06), "CarbonFrame", bevel=0.006),
        fc.add_box("CanopyRailL", (-0.50, -0.78, 1.38), (0.055, 1.55, 0.055), "CarbonFrame", bevel=0.006),
        fc.add_box("CanopyRailR", (0.50, -0.78, 1.38), (0.055, 1.55, 0.055), "CarbonFrame", bevel=0.006),
    ]
    canopy = fc.join_group("Canopy", canopy_parts, origin=(0.0, 0.38, 1.42))
    fc.attach(hull, canopy)

    # Weapon pods pushed slightly outward (±1.78) so landing skids/struts never bisect them
    pods = []
    for side, tag in ((-1, "WeaponPod_L"), (1, "WeaponPod_R")):
        px = side * 1.78
        wparts = [
            fc.add_box(f"{tag}_Pylon", (px, 0.90, 0.88), (0.10, 0.72, 0.16), "SlateGraphite", bevel=0.008),
            fc.add_box(f"{tag}_Fairing", (px, 0.75, 0.68), (0.28, 1.35, 0.24), "ObsidianArmor", bevel=0.018),
            fc.add_box(f"{tag}_Stripe", (px, 0.50, 0.78), (0.30, 0.28, 0.04), "HazardAmber", bevel=0.004),
            fc.add_cyl(f"{tag}_BarrelA", (px - 0.055, -0.22, 0.68), 0.032, 0.78, "SteelBarrel", rot=(radians(90), 0, 0), verts=14),
            fc.add_cyl(f"{tag}_BarrelB", (px + 0.055, -0.22, 0.68), 0.032, 0.78, "SteelBarrel", rot=(radians(90), 0, 0), verts=14),
            fc.add_cyl(f"{tag}_MuzzleClamp", (px, -0.48, 0.68), 0.085, 0.07, "GunmetalPlate", rot=(radians(90), 0, 0), verts=16),
        ]
        pod = fc.join_group(tag, wparts, origin=(px, 0.90, 0.88))
        fc.attach(hull, pod)
        pods.append(pod)

    # Landing skids flush at z=0.0, cleanly inboard of weapon pods
    lg_parts = []
    for side in (-1, 1):
        lg_parts.append(fc.add_box(f"Skid_{side}", (side * 0.84, 0.45, 0.045), (0.16, 2.75, 0.09), "CarbonFrame", bevel=0.012))
        lg_parts.append(fc.add_box(f"SkidToe_{side}", (side * 0.84, -1.00, 0.09), (0.16, 0.34, 0.07), "TacticalOrange", rot=(radians(-24), 0, 0), bevel=0.008))
        for ys in (-0.52, 1.32):
            lg_parts.append(fc.add_strut(f"Strut_{side}_{ys:.1f}", (side * 0.84, ys, 0.08), (side * 0.54, ys, 0.78), 0.052, 0.068, "BrushedTi", verts=12))
    lg_parts.append(fc.add_box("NosePad", (0.0, -2.55, 0.045), (0.28, 0.42, 0.09), "CarbonFrame", bevel=0.012))
    lg_parts.append(fc.add_strut("NoseStrut", (0.0, -2.55, 0.08), (0.0, -2.25, 0.80), 0.05, 0.068, "BrushedTi", verts=12))
    gear = fc.join_group("LandingGear", lg_parts, origin=(0.0, 0.0, 0.75))
    fc.attach(hull, gear)

    return fc.export_asset(
        "human_interceptor", hull, [canopy] + pods + [gear],
        views=[("three_quarter", 36, 18, 2.85), ("side", 90, 8, 2.95), ("rear", 150, 16, 2.90), ("top_front", 28, 46, 3.00)],
        add_floor=True,
        extra_meta={"category": "spacecraft", "faction": "human", "style_tag": "Hard-SciFi Escort"},
    )


def _superellipse_ring(y, rx, rz, z_mid, segs=24, exp_p=0.78, flatten_bot=1.0):
    """Smooth rounded aerospace cross-section along Y (zero sharp diamond chine edges)."""
    pts = []
    for i in range(segs):
        a = 2.0 * pi * i / segs
        ca, sa = cos(a), sin(a)
        sx = 1.0 if ca >= 0.0 else -1.0
        sz = 1.0 if sa >= 0.0 else -1.0
        x = sx * (abs(ca) ** exp_p) * rx
        z_off = sz * (abs(sa) ** exp_p) * rz * (flatten_bot if sa < 0.0 else 1.0)
        pts.append((x, y, z_mid + z_off))
    return pts


def _capsule_tank(name, cx, y0, y1, radius, z, mat_name, segs=32):
    """Smooth pressurized cylindrical cargo/fuel canister with hemispherical dome caps."""
    length = y1 - y0
    ym = (y0 + y1) * 0.5
    return [
        fc.add_cyl(f"{name}_Cyl", (cx, ym, z), radius, length, mat_name, rot=(radians(90), 0, 0), verts=segs, smooth=True),
        fc.add_sphere(f"{name}_CapF", (cx, y0, z), (radius, radius * 0.82, radius), mat_name, segs=segs, rings=14, smooth=True),
        fc.add_sphere(f"{name}_CapB", (cx, y1, z), (radius, radius * 0.82, radius), mat_name, segs=segs, rings=14, smooth=True),
    ]


def build_human_freighter():
    """Smooth muscular 2200s orbital heavy cargo ship (~15 m long x 8.4 m span, pads flush at z=0)."""
    fc.clear_scene()
    sc = 1.3
    hull_parts = []

    # Continuous smooth rounded central pressure fuselage (zero sharp wedges or boxy truss plates!)
    spine_s = [
        _superellipse_ring(-6.60, 0.92, 0.58, 2.18, segs=24, exp_p=0.82),
        _superellipse_ring(-5.70, 1.56, 0.94, 2.28, segs=24, exp_p=0.80),
        _superellipse_ring(-4.10, 1.88, 1.12, 2.34, segs=24, exp_p=0.78),
        _superellipse_ring(-1.60, 1.52, 0.98, 2.32, segs=24, exp_p=0.78),
        _superellipse_ring(1.80,  1.52, 0.98, 2.32, segs=24, exp_p=0.78),
        _superellipse_ring(4.10,  1.92, 1.12, 2.34, segs=24, exp_p=0.80),
        _superellipse_ring(5.75,  1.72, 0.98, 2.30, segs=24, exp_p=0.82),
        _superellipse_ring(6.35,  1.18, 0.68, 2.26, segs=24, exp_p=0.86),
    ]
    hull_parts.append(fc.add_loft("MainHull", spine_s, "CeramicPearl", smooth=True, pbr_scale=sc))

    # Smooth contoured belly fairing & dorsal spine cowling
    belly_s = [
        _superellipse_ring(-5.20, 1.24, 0.34, 1.56, segs=20, exp_p=0.86),
        _superellipse_ring(-1.60, 1.16, 0.32, 1.54, segs=20, exp_p=0.86),
        _superellipse_ring(2.20,  1.16, 0.32, 1.54, segs=20, exp_p=0.86),
        _superellipse_ring(5.10,  1.32, 0.34, 1.58, segs=20, exp_p=0.88),
    ]
    hull_parts.append(fc.add_loft("BellyKeel", belly_s, "SlateGraphite", smooth=True, pbr_scale=sc))
    dorsal_s = [
        _superellipse_ring(-3.90, 0.88, 0.30, 3.30, segs=20, exp_p=0.86),
        _superellipse_ring(0.20,  0.74, 0.26, 3.24, segs=20, exp_p=0.86),
        _superellipse_ring(4.10,  0.96, 0.38, 3.36, segs=20, exp_p=0.86),
        _superellipse_ring(5.30,  0.72, 0.24, 3.22, segs=20, exp_p=0.88),
    ]
    hull_parts.append(fc.add_loft("DorsalFairing", dorsal_s, "SlateGraphite", smooth=True, pbr_scale=sc))
    hull_parts.append(fc.add_box("DorsalTrim", (0.0, -3.20, 3.55), (0.34, 1.95, 0.06), "TacticalOrange", bevel=0.015))

    # Smooth wrap-around panoramic cockpit visor band proud of MainHull curve (zero breakthrough!)
    visor_s = [
        _superellipse_ring(-6.34, 1.22, 0.34, 2.58, segs=24, exp_p=0.80),
        _superellipse_ring(-5.70, 1.66, 0.46, 2.86, segs=24, exp_p=0.80),
        _superellipse_ring(-4.95, 1.82, 0.44, 2.94, segs=24, exp_p=0.80),
    ]
    hull_parts.append(fc.add_loft("PanoramaCanopy", visor_s, "SmokedCanopy", smooth=True))
    hull_parts.append(fc.add_torus("CanopyTrim", (0.0, -5.72, 2.86), 1.66, 0.042, "IonCyan", rot=(radians(90), 0, 0), maj_seg=32, min_seg=10, scale=(1.01, 0.27, 0.55)))
    # Recessed aft center engineering louver/hatch between twin thruster pods
    hull_parts.append(fc.add_box("AftServiceFrame", (0.0, 6.32, 2.26), (1.06, 0.16, 1.02), "ObsidianArmor", bevel=0.025))
    for lz in (1.92, 2.15, 2.38, 2.61):
        hull_parts.append(fc.add_box(f"AftLouver_{lz:.2f}", (0.0, 6.40, lz), (0.82, 0.05, 0.10), "SlateGraphite", bevel=0.008))
    hull_parts.append(fc.add_box("AftBeacon", (0.0, 6.40, 2.84), (0.42, 0.06, 0.06), "HazardAmber", bevel=0.006))

    # Smooth faired cheek floodlight blisters & curved nav strips
    for side in (-1, 1):
        hull_parts.append(fc.add_sphere(f"LampFairing_{side}", (side * 1.42, -5.58, 2.28), (0.24, 0.42, 0.16), "ObsidianArmor", segs=18, rings=10, smooth=True))
        hull_parts.append(fc.add_sphere(f"NoseLamp_{side}", (side * 1.42, -5.94, 2.28), (0.14, 0.09, 0.09), "NoseLamp", segs=14, rings=8, smooth=True))
        hull_parts.append(fc.add_sphere(f"BridgeNav_{side}", (side * 1.88, -4.10, 2.34), (0.09, 0.28, 0.08), "NavRed" if side < 0 else "NavGreen", segs=14, rings=8, smooth=True))

    # Aft propulsion: rounded twin engine nacelles + spherical fuel tanks (ZERO flat radiator planks!)
    for side in (-1, 1):
        nx = side * 1.62
        hull_parts.extend(_capsule_tank(f"FuelTank_{side}", side * 1.24, 3.60, 4.95, 0.44, 3.24, "BrushedTi", segs=24))
        hull_parts.append(fc.add_torus(f"FuelBand_{side}", (side * 1.24, 4.25, 3.24), 0.455, 0.036, "TacticalOrange", rot=(radians(90), 0, 0), maj_seg=28, min_seg=10))
        # Sculpted rounded thruster pod cowling enclosing twin bells per side
        nac_s = [
            [(x + nx, y, z) for x, y, z in _superellipse_ring(3.60, 0.62, 0.88, 2.26, segs=22, exp_p=0.82)],
            [(x + nx, y, z) for x, y, z in _superellipse_ring(5.05, 0.86, 1.06, 2.26, segs=22, exp_p=0.82)],
            [(x + nx, y, z) for x, y, z in _superellipse_ring(6.35, 0.78, 0.96, 2.26, segs=22, exp_p=0.84)],
        ]
        hull_parts.append(fc.add_loft(f"ThrusterPod_{side}", nac_s, "ObsidianArmor", smooth=True, pbr_scale=sc))
        hull_parts.append(fc.add_torus(f"PodTrim_{side}", (nx, 5.15, 2.26), 0.90, 0.038, "TacticalOrange", rot=(radians(90), 0, 0), maj_seg=28, min_seg=10, scale=(0.94, 1.15, 1.0)))
        for sz in (1.82, 2.70):
            hull_parts.append(fc.add_hollow_nozzle(f"EngBell_{side}_{sz:.1f}", (nx, 6.28, sz), 0.36, 0.46, 0.92, 0.048, "BrushedTi", axis="Y", verts=28))
            hull_parts.append(fc.add_cyl(f"EngCore_{side}_{sz:.1f}", (nx, 6.56, sz), 0.27, 0.09, "ThrusterAmber", rot=(radians(90), 0, 0), verts=22))

    # 4 rounded hydraulic landing shock-pods resting cleanly at z=0.0
    for sx in (-1.62, 1.62):
        for yy in (-4.25, 4.95):
            hull_parts.append(fc.add_cyl(f"Pad_{sx}_{yy}", (sx, yy, 0.09), 0.50, 0.18, "CarbonFrame", verts=24, bevel=0.04, smooth=True))
            hull_parts.append(fc.add_torus(f"PadRing_{sx}_{yy}", (sx, yy, 0.14), 0.46, 0.032, "HazardAmber", maj_seg=24, min_seg=8))
            hull_parts.append(fc.add_strut(f"PadLeg_{sx}_{yy}", (sx, yy, 0.16), (sx * 0.68, yy, 1.68), 0.13, 0.16, "BrushedTi", verts=16))

    hull = fc.join_group("Hull", hull_parts, origin=(0.0, 0.0, 0.0))

    # Streamlined circular forward DockingCollar with concentric hatch wheel
    dc_parts = [
        fc.add_hollow_nozzle("CollarSleeve", (0.0, -6.48, 2.04), 0.62, 0.64, 0.44, 0.09, "BrushedTi", axis="-Y", verts=32),
        fc.add_torus("CollarSeal", (0.0, -6.92, 2.04), 0.58, 0.048, "TacticalOrange", rot=(radians(90), 0, 0), maj_seg=32, min_seg=12),
        fc.add_cyl("CollarHatch", (0.0, -6.78, 2.04), 0.52, 0.08, "ObsidianArmor", rot=(radians(90), 0, 0), verts=28),
        fc.add_torus("HatchWheel", (0.0, -6.84, 2.04), 0.26, 0.030, "HazardAmber", rot=(radians(90), 0, 0), maj_seg=24, min_seg=10),
        fc.add_box("HatchCrossA", (0.0, -6.84, 2.04), (0.52, 0.05, 0.055), "BrushedTi", bevel=0.012),
        fc.add_box("HatchCrossB", (0.0, -6.84, 2.04), (0.055, 0.05, 0.52), "BrushedTi", bevel=0.012),
    ]
    dock_collar = fc.join_group("DockingCollar", dc_parts, origin=(0.0, -6.48, 2.04))
    fc.attach(hull, dock_collar)

    # Smooth pressurized cylindrical CargoPod_L / CargoPod_R (NO protruding square radiator ribs!)
    children = [dock_collar]
    for side, tag in ((-1, "CargoPod_L"), (1, "CargoPod_R")):
        cx = side * 2.52
        pod_parts = _capsule_tank(tag, cx, -1.95, 2.45, 1.12, 2.28, "CeramicPearl", segs=32)
        # Only 2 sleek flush circumferential clamp rings + 1 thin HazardAmber ID stripe
        for ry in (-0.95, 1.45):
            pod_parts.append(fc.add_torus(f"{tag}_Band_{ry:.1f}", (cx, ry, 2.28), 1.135, 0.055, "SlateGraphite", rot=(radians(90), 0, 0), maj_seg=32, min_seg=12))
        pod_parts.append(fc.add_torus(f"{tag}_Stripe", (cx, -1.55, 2.28), 1.13, 0.036, "HazardAmber", rot=(radians(90), 0, 0), maj_seg=32, min_seg=10))
        # Curved top handling rail & smooth airfoil anchor pylon into central hull
        pod_parts.append(fc.add_curved_tube(f"{tag}_Rail", [
            ((cx, -1.05, 3.38), 0.045, 0.045),
            ((cx, -0.85, 3.54), 0.045, 0.045),
            ((cx, 1.35,  3.54), 0.045, 0.045),
            ((cx, 1.55,  3.38), 0.045, 0.045),
        ], "BrushedTi", segs=12))
        pod_parts.append(fc.add_loft(f"{tag}_Pylon", [
            [(x + side * 1.46, y, z) for x, y, z in _superellipse_ring(-0.85, 0.42, 0.48, 2.28, segs=18, exp_p=0.85)],
            [(x + side * 1.46, y, z) for x, y, z in _superellipse_ring(1.35,  0.42, 0.48, 2.28, segs=18, exp_p=0.85)],
        ], "GunmetalPlate", smooth=True))
        pod = fc.join_group(tag, pod_parts, origin=(side * 1.25, 0.25, 2.28))
        fc.attach(hull, pod)
        children.append(pod)

    # Smooth curved hydraulic industrial GrappleArm_L / GrappleArm_R
    for side, tag in ((-1, "GrappleArm_L"), (1, "GrappleArm_R")):
        gx = side * 1.52
        g_parts = [
            fc.add_sphere(f"{tag}_Shoulder", (gx, -4.90, 1.50), (0.28, 0.28, 0.26), "GunmetalPlate", segs=20, rings=12),
            fc.add_curved_tube(f"{tag}_Boom", [
                ((gx, -4.90, 1.50), 0.13, 0.13),
                ((gx + side * 0.44, -5.95, 1.18), 0.12, 0.12),
                ((gx + side * 0.20, -6.92, 1.28), 0.09, 0.09),
            ], "HazardAmber", segs=16),
            fc.add_sphere(f"{tag}_Wrist", (gx + side * 0.20, -6.92, 1.28), (0.14, 0.14, 0.14), "BrushedTi", segs=16, rings=10),
            fc.add_curved_tube(f"{tag}_JawA", [
                ((gx + side * 0.14, -6.96, 1.28), 0.05, 0.08),
                ((gx + side * 0.02, -7.28, 1.28), 0.04, 0.06),
                ((gx + side * 0.10, -7.52, 1.28), 0.02, 0.03),
            ], "ObsidianArmor", segs=12),
            fc.add_curved_tube(f"{tag}_JawB", [
                ((gx + side * 0.26, -6.96, 1.28), 0.05, 0.08),
                ((gx + side * 0.38, -7.28, 1.28), 0.04, 0.06),
                ((gx + side * 0.30, -7.52, 1.28), 0.02, 0.03),
            ], "ObsidianArmor", segs=12),
        ]
        arm = fc.join_group(tag, g_parts, origin=(gx, -4.90, 1.50))
        fc.attach(hull, arm)
        children.append(arm)

    return fc.export_asset(
        "human_freighter", hull, children,
        views=[("three_quarter", 38, 18, 2.90), ("side", 90, 9, 3.00), ("rear", 148, 18, 2.95), ("front_low", 18, 8, 2.95)],
        add_floor=True,
        extra_meta={"category": "spacecraft", "faction": "human", "style_tag": "Hard-SciFi Utility"},
    )


def build_human_corvette():
    """Sleek multi-hull deep-space expedition corvette (~26 m long, non-boxy wedge profile)."""
    fc.clear_scene()
    sc = 1.2
    hull_parts = []

    # Sleek tapered stealth-corvette fuselage inspired by Shuttle chine lines
    f_stations = [
        (-13.0, 0.52, 0.32, 0.26, 3.60, 0.58, 0.02),
        (-10.8, 1.55, 0.90, 0.65, 3.60, 0.62, 0.04),
        (-7.6,  2.65, 1.45, 1.05, 3.62, 0.62, 0.05),
        (-4.0,  3.15, 1.72, 1.28, 3.64, 0.60, 0.05),
        (1.8,   3.05, 1.65, 1.22, 3.62, 0.60, 0.04),
        (6.8,   2.35, 1.32, 1.05, 3.60, 0.58, 0.02),
        (10.8,  2.95, 1.62, 1.38, 3.60, 0.60, 0.02),
    ]
    hull_parts.append(fc.add_loft("MainSpine", [fc.chine_ring(*s) for s in f_stations], "CeramicPearl", bevel=0.06, pbr_scale=sc))

    # Swept forward chine armor sponsons & dorsal fairing
    for side in (-1, 1):
        s_root = [(side * 2.55, -8.8, 3.92), (side * 2.55, 2.2, 4.10), (side * 2.55, 2.2, 2.95), (side * 2.55, -8.8, 3.25)]
        s_tip = [(side * 3.85, -4.4, 3.72), (side * 3.85, 1.6, 3.82), (side * 3.85, 1.6, 3.18), (side * 3.85, -4.4, 3.38)]
        if side < 0:
            s_root, s_tip = s_root[::-1], s_tip[::-1]
        hull_parts.append(fc.add_loft(f"ChineSponson_{side}", [s_root, s_tip], "SlateGraphite", bevel=0.04, pbr_scale=sc))
        hull_parts.append(fc.add_box(f"HullStripe_{side}", (side * 3.55, -3.5, 3.66), (0.14, 4.80, 0.24), "TacticalOrange", bevel=0.012))
        hull_parts.append(fc.add_box(f"NavBand_{side}", (side * 3.62, -6.5, 3.64), (0.12, 0.90, 0.16), "NavRed" if side < 0 else "NavGreen", bevel=0.01))

    # Smooth beveled dorsal & ventral keels
    hull_parts.append(fc.add_loft("DorsalFairing", [
        fc.chine_ring(-10.2, 1.10, 0.35, 0.08, 4.85, 0.62, 0.0),
        fc.chine_ring(-4.2,  1.95, 0.56, 0.10, 5.20, 0.62, 0.0),
        fc.chine_ring(5.8,   1.65, 0.48, 0.10, 5.10, 0.60, 0.0),
    ], "SlateGraphite", bevel=0.04, pbr_scale=sc))
    hull_parts.append(fc.add_loft("VentralKeel", [
        fc.chine_ring(-10.4, 0.85, 0.08, 0.38, 2.65, 0.62, 0.0),
        fc.chine_ring(-4.2,  1.65, 0.10, 0.58, 2.28, 0.60, 0.0),
        fc.chine_ring(5.8,   1.35, 0.10, 0.48, 2.40, 0.60, 0.0),
    ], "ObsidianArmor", bevel=0.04, pbr_scale=sc))

    # Sleek continuous chamfered centrifuge habitat ring (smooth hollow torus-section, not blocky prism bricks)
    hull_parts.append(fc.add_gyro_ring("HabRingOuter", (0.0, -0.8, 3.62), 4.85, 2.55, 1.25, "CeramicPearl", rot=(radians(90), 0, 0), segs=32, bevel=0.05, pbr_scale=sc))
    hull_parts.append(fc.add_gyro_ring("HabRingTrim", (0.0, -0.8, 3.62), 5.52, 0.72, 0.18, "SlateGraphite", rot=(radians(90), 0, 0), segs=32, bevel=0.02))
    for i in range(8):
        a = 2.0 * pi * i / 8.0
        wx = 5.60 * cos(a)
        wz = 3.62 + 5.60 * sin(a)
        hull_parts.append(fc.add_box(f"HabWin_{i}", (wx, -0.8, wz), (0.14, 1.45, 0.28), "OpticGlass", rot=(0, -a, 0), bevel=0.01))
    for side in (-1, 1):
        hull_parts.append(fc.add_box(f"HabSpokeH_{side}", (side * 3.4, -0.8, 3.62), (2.4, 1.35, 0.85), "GunmetalPlate", bevel=0.03))
    hull_parts.append(fc.add_box("HabSpokeTop", (0.0, -0.8, 6.2), (1.25, 1.35, 2.6), "GunmetalPlate", bevel=0.03))

    # Tri-cluster nuclear-thermal aft propulsion bells
    for idx, (ex, ey, ez) in enumerate([(0.0, 10.9, 4.35), (-1.45, 10.9, 2.95), (1.45, 10.9, 2.95)]):
        hull_parts.append(fc.add_cyl(f"NTRCollar_{idx}", (ex, ey, ez), 0.92, 0.55, "GunmetalPlate", rot=(radians(90), 0, 0), verts=26))
        hull_parts.append(fc.add_hollow_nozzle(f"NTRBell_{idx}", (ex, ey + 0.15, ez), 0.88, 1.24, 2.15, 0.10, "BrushedTi", axis="Y", verts=28))
        hull_parts.append(fc.add_cyl(f"NTRCore_{idx}", (ex, ey + 0.65, ez), 0.68, 0.16, "IonCyan", rot=(radians(90), 0, 0), verts=22))
    hull = fc.join_group("Hull", hull_parts, origin=(0.0, 0.0, 0.0))

    # Sloped aerodynamic Bridge + true concave parabolic SensorDish with front tripod feed
    br_parts = [
        fc.add_loft("BridgeShell", [
            fc.chine_ring(-10.1, 0.95, 0.42, 0.18, 5.45, 0.68, 0.0),
            fc.chine_ring(-8.6,  1.52, 0.68, 0.24, 5.55, 0.68, 0.0),
            fc.chine_ring(-6.4,  1.38, 0.62, 0.24, 5.52, 0.64, 0.0),
        ], "CeramicPearl", bevel=0.04, pbr_scale=sc),
        fc.add_box("BridgeSlit", (0.0, -9.92, 5.66), (1.62, 0.28, 0.28), "IonCyan", rot=(radians(-24), 0, 0), bevel=0.012),
        fc.add_box("BridgeBrow", (0.0, -8.50, 6.26), (1.95, 2.85, 0.24), "ObsidianArmor", bevel=0.03),
        fc.add_cyl("SensorMast", (0.0, -7.8, 7.15), 0.16, 1.65, "BrushedTi", verts=16),
        fc.add_box("DishGimbal", (0.0, -7.95, 8.05), (0.42, 0.48, 0.36), "GunmetalPlate", bevel=0.02),
        _concave_dish("SensorDish", (0.0, -8.25, 8.20), 0.98, 0.34, 0.08, "RadiatorPearl", rot=(radians(102), 0, 0), segs=28),
        fc.add_sphere("FeedHorn", (0.0, -8.88, 8.34), (0.09, 0.14, 0.09), "CopperCoil", segs=12, rings=8),
    ]
    for k in range(3):
        a = radians(k * 120 + 90)
        br_parts.append(fc.add_strut(f"DishStrut_{k}", (0.78 * cos(a), -8.38, 8.22 + 0.78 * sin(a)), (0.0, -8.86, 8.34), 0.024, 0.018, "BrushedTi", verts=8))
    bridge = fc.join_group("Bridge", br_parts, origin=(0.0, -8.4, 5.20))
    fc.attach(hull, bridge)

    # Enlarged detailed dorsal & ventral twin-barrel turrets
    turrets = []
    for tag, ty, tz, sign in (("Turret_Dorsal", -4.6, 5.76, 1.0), ("Turret_Ventral", -5.8, 1.72, -1.0)):
        t_parts = [
            fc.add_cyl(f"{tag}_Base", (0.0, ty, tz), 0.88, 0.38, "GunmetalPlate", verts=20),
            fc.add_loft(f"{tag}_Head", [
                fc.chine_ring(ty - 0.58, 0.66, 0.34, 0.24, tz + sign * 0.42, 0.68, 0.0),
                fc.chine_ring(ty + 0.68, 0.76, 0.38, 0.26, tz + sign * 0.44, 0.68, 0.0),
            ], "SlateGraphite", bevel=0.03),
            fc.add_cyl(f"{tag}_BarL", (-0.28, ty - 1.38, tz + sign * 0.42), 0.095, 2.05, "SteelBarrel", rot=(radians(90), 0, 0), verts=14),
            fc.add_cyl(f"{tag}_BarR", (0.28, ty - 1.38, tz + sign * 0.42), 0.095, 2.05, "SteelBarrel", rot=(radians(90), 0, 0), verts=14),
            fc.add_box(f"{tag}_OpticBox", (0.0, ty - 0.56, tz + sign * 0.72), (0.34, 0.28, 0.18), "ObsidianArmor", bevel=0.012),
            fc.add_box(f"{tag}_Optic", (0.0, ty - 0.70, tz + sign * 0.72), (0.22, 0.05, 0.10), "IonCyan", bevel=0.005),
        ]
        t_obj = fc.join_group(tag, t_parts, origin=(0.0, ty, tz))
        fc.attach(hull, t_obj)
        turrets.append(t_obj)

    # Full truss-framed RadiatorWings (upper AND lower manifold booms + cross struts)
    rw_parts = []
    for side in (-1, 1):
        rw_parts.append(fc.add_box(f"RadTopBeam_{side}", (side * 4.8, 5.8, 4.92), (5.4, 0.32, 0.28), "BrushedTi", bevel=0.02))
        rw_parts.append(fc.add_box(f"RadBotBeam_{side}", (side * 4.8, 5.8, 2.28), (5.4, 0.32, 0.28), "BrushedTi", bevel=0.02))
        rw_parts.append(fc.add_box(f"RadMidPipe_{side}", (side * 4.8, 5.8, 3.60), (5.4, 0.24, 0.24), "CopperCoil", bevel=0.015))
        for k in range(3):
            rx = side * (3.75 + k * 1.55)
            rw_parts.append(fc.add_box(f"RadFin_{side}_{k}", (rx, 5.8, 3.60), (1.30, 3.90, 0.12), "RadiatorPearl", rot=(radians(18 * side), 0, 0), bevel=0.015))
            rw_parts.append(fc.add_box(f"RadFrameF_{side}_{k}", (rx, 3.86, 3.60), (1.36, 0.16, 0.22), "SlateGraphite", rot=(radians(18 * side), 0, 0), bevel=0.01))
            rw_parts.append(fc.add_box(f"RadFrameB_{side}_{k}", (rx, 7.74, 3.60), (1.36, 0.16, 0.22), "SlateGraphite", rot=(radians(18 * side), 0, 0), bevel=0.01))
    rad_wings = fc.join_group("RadiatorWings", rw_parts, origin=(0.0, 5.8, 3.60))
    fc.attach(hull, rad_wings)

    db_parts = [
        fc.add_box("BayFrame", (0.0, -0.8, 0.55), (3.60, 4.40, 0.52), "ObsidianArmor", bevel=0.03),
        fc.add_box("BayStripL", (-1.55, -0.8, 0.26), (0.22, 3.80, 0.10), "HazardAmber", bevel=0.008),
        fc.add_box("BayStripR", (1.55, -0.8, 0.26), (0.22, 3.80, 0.10), "HazardAmber", bevel=0.008),
        fc.add_box("BayBeacon", (0.0, -2.92, 0.42), (1.60, 0.16, 0.16), "IonCyan", bevel=0.008),
    ]
    dock_bay = fc.join_group("DockingBay", db_parts, origin=(0.0, -0.8, 0.85))
    fc.attach(hull, dock_bay)

    return fc.export_asset(
        "human_corvette", hull, [bridge] + turrets + [rad_wings, dock_bay],
        views=[("three_quarter", 36, 18, 2.95), ("side", 90, 9, 3.05), ("rear", 148, 20, 2.95), ("top_front", 28, 46, 3.05)],
        add_floor=False,
        extra_meta={"category": "spacecraft", "faction": "human", "style_tag": "Hard-SciFi Expedition"},
    )


def build_human_recon_drone():
    """Sleek 2200s autonomous stealth orbital UAV / scout (~2.9 m long x 3.4 m span, zero satellite tropes)."""
    fc.clear_scene()
    sc = 1.8
    hull_parts = []

    # Blended smooth lifting-body teardrop fuselage (CeramicPearl upper dome over ObsidianArmor belly)
    body_s = [
        _superellipse_ring(-1.45, 0.12, 0.07, 0.72, segs=24, exp_p=0.86, flatten_bot=0.62),
        _superellipse_ring(-1.05, 0.38, 0.17, 0.74, segs=24, exp_p=0.84, flatten_bot=0.58),
        _superellipse_ring(-0.45, 0.62, 0.27, 0.76, segs=24, exp_p=0.82, flatten_bot=0.55),
        _superellipse_ring(0.25,  0.66, 0.29, 0.76, segs=24, exp_p=0.82, flatten_bot=0.55),
        _superellipse_ring(0.85,  0.50, 0.22, 0.75, segs=24, exp_p=0.84, flatten_bot=0.60),
        _superellipse_ring(1.26,  0.28, 0.13, 0.74, segs=24, exp_p=0.86, flatten_bot=0.68),
    ]
    hull_parts.append(fc.add_loft("StealthFuselage", body_s, "CeramicPearl", smooth=True, pbr_scale=sc))

    belly_s = [
        _superellipse_ring(-1.15, 0.26, 0.09, 0.66, segs=20, exp_p=0.88),
        _superellipse_ring(-0.20, 0.54, 0.14, 0.61, segs=20, exp_p=0.86),
        _superellipse_ring(0.75,  0.42, 0.12, 0.63, segs=20, exp_p=0.88),
    ]
    hull_parts.append(fc.add_loft("StealthBelly", belly_s, "ObsidianArmor", smooth=True, pbr_scale=sc))

    # Flush curved wrap-around autonomous LIDAR visor slit integrated into forward nose edge
    visor_s = [
        _superellipse_ring(-1.32, 0.22, 0.055, 0.76, segs=20, exp_p=0.92),
        _superellipse_ring(-1.02, 0.42, 0.070, 0.80, segs=20, exp_p=0.90),
        _superellipse_ring(-0.78, 0.52, 0.048, 0.82, segs=20, exp_p=0.90),
    ]
    hull_parts.append(fc.add_loft("SensorVisor", visor_s, "SmokedCanopy", smooth=True))
    hull_parts.append(fc.add_torus("LidarBand", (0.0, -1.04, 0.78), 0.36, 0.022, "IonCyan", rot=(radians(90), 0, 0), maj_seg=26, min_seg=10, scale=(1.08, 0.18, 0.72)))

    # Shrouded twin rear ion-drive exhaust nacelles & canted micro V-tail fins
    for side in (-1, 1):
        hull_parts.append(fc.add_loft(f"TailDuct_{side}", [
            [(x + side * 0.25, y, z) for x, y, z in _superellipse_ring(0.58, 0.18, 0.13, 0.76, segs=18, exp_p=0.86)],
            [(x + side * 0.25, y, z) for x, y, z in _superellipse_ring(1.28, 0.16, 0.11, 0.75, segs=18, exp_p=0.86)],
        ], "SlateGraphite", smooth=True))
        hull_parts.append(fc.add_hollow_nozzle(f"IonPod_{side}", (side * 0.25, 1.24, 0.75), 0.095, 0.12, 0.22, 0.02, "BrushedTi", axis="Y", verts=22))
        hull_parts.append(fc.add_cyl(f"IonGlow_{side}", (side * 0.25, 1.34, 0.75), 0.072, 0.04, "IonCyan", rot=(radians(90), 0, 0), verts=18))
        # Canted stealth V-tail fin
        f_root = [(side * 0.26, 0.56, 0.88), (side * 0.26, 1.18, 0.84), (side * 0.31, 1.18, 0.84), (side * 0.31, 0.56, 0.88)]
        f_tip = [(side * 0.58, 0.94, 1.24), (side * 0.58, 1.30, 1.22), (side * 0.61, 1.30, 1.22), (side * 0.61, 0.94, 1.24)]
        if side < 0:
            f_root, f_tip = f_root[::-1], f_tip[::-1]
        hull_parts.append(fc.add_loft(f"VTail_{side}", [f_root, f_tip], "SlateGraphite", bevel=0.008))
        hull_parts.append(fc.add_box(f"VTailTip_{side}", (side * 0.56, 1.10, 1.18), (0.04, 0.28, 0.03), "TacticalOrange", rot=(0, radians(side * 42), 0), bevel=0.004))

    hull = fc.join_group("Hull", hull_parts, origin=(0.0, 0.0, 0.75))

    # Streamlined aerodynamic ventral multi-spectral chin pod (replaces hanging U-bracket camera!)
    st_parts = [
        fc.add_cyl("TurretCollar", (0.0, -0.45, 0.51), 0.19, 0.07, "GunmetalPlate", verts=24),
        fc.add_sphere("TurretFairing", (0.0, -0.42, 0.41), (0.19, 0.28, 0.13), "ObsidianArmor", segs=24, rings=14, smooth=True),
        fc.add_hollow_nozzle("MainBezel", (0.0, -0.63, 0.41), 0.078, 0.084, 0.08, 0.014, "BrushedTi", axis="-Y", verts=20),
        fc.add_cyl("MainLens", (0.0, -0.67, 0.41), 0.062, 0.03, "OpticGlass", rot=(radians(90), 0, 0), verts=18),
        fc.add_cyl("AuxLens", (0.09, -0.62, 0.44), 0.026, 0.03, "IonCyan", rot=(radians(90), 0, 0), verts=14),
    ]
    sensor_turret = fc.join_group("SensorTurret", st_parts, origin=(0.0, -0.45, 0.54))
    fc.attach(hull, sensor_turret)

    # Swept stealth dihedral composite aero-collector wings (replaces flat blue satellite paddles!)
    children = [sensor_turret]
    for side, tag in ((-1, "SolarWing_L"), (1, "SolarWing_R")):
        w_root = [(side * 0.52, -0.35, 0.79), (side * 0.52, 0.58, 0.80), (side * 0.52, 0.58, 0.72), (side * 0.52, -0.35, 0.72)]
        w_mid = [(side * 1.18, 0.10, 0.84), (side * 1.18, 0.72, 0.84), (side * 1.18, 0.72, 0.78), (side * 1.18, 0.10, 0.79)]
        w_tip = [(side * 1.72, 0.56, 0.90), (side * 1.72, 0.90, 0.90), (side * 1.72, 0.90, 0.86), (side * 1.72, 0.56, 0.86)]
        if side < 0:
            w_root, w_mid, w_tip = w_root[::-1], w_mid[::-1], w_tip[::-1]
        # Flush recessed dark conformal collector inlay strips angled along wing sweep
        inlay_root = [(side * 0.66, -0.10, 0.804), (side * 0.66, 0.44, 0.806), (side * 0.66, 0.44, 0.792), (side * 0.66, -0.10, 0.790)]
        inlay_tip = [(side * 1.56, 0.50, 0.892), (side * 1.56, 0.78, 0.892), (side * 1.56, 0.78, 0.880), (side * 1.56, 0.50, 0.880)]
        if side < 0:
            inlay_root, inlay_tip = inlay_root[::-1], inlay_tip[::-1]
        w_parts = [
            fc.add_loft(f"{tag}_Blade", [w_root, w_mid, w_tip], "SlateGraphite", bevel=0.010, pbr_scale=sc),
            fc.add_loft(f"{tag}_Inlay", [inlay_root, inlay_tip], "SolarDeepBlue", smooth=False),
            fc.add_box(f"{tag}_Trim", (side * 1.18, 0.44, 0.85), (0.34, 0.08, 0.016), "TacticalOrange", rot=(0, radians(-side * 3), radians(side * -30)), bevel=0.003),
            fc.add_box(f"{tag}_Strobe", (side * 1.72, 0.72, 0.88), (0.04, 0.14, 0.03), "NavRed" if side < 0 else "NavGreen", bevel=0.004),
            fc.add_cyl(f"{tag}_Probe", (side * 1.70, 0.36, 0.88), 0.012, 0.44, "BrushedTi", rot=(radians(90), 0, 0), verts=10),
        ]
        wing = fc.join_group(tag, w_parts, origin=(side * 0.52, 0.10, 0.76))
        fc.attach(hull, wing)
        children.append(wing)

    # Low-profile futuristic dorsal phased-array laser-comm radome raised cleanly proud of upper spine
    cd_parts = [
        fc.add_sphere("RadomePod", (0.0, -0.08, 1.07), (0.31, 0.54, 0.16), "ObsidianArmor", segs=28, rings=16, smooth=True),
        fc.add_sphere("RadomeCap", (0.0, -0.06, 1.15), (0.24, 0.42, 0.095), "CeramicPearl", segs=28, rings=14, smooth=True),
        fc.add_cyl("LaserCommLens", (0.0, -0.58, 1.09), 0.058, 0.06, "IonCyan", rot=(radians(90), 0, 0), verts=18),
        fc.add_loft("TelemetryFin", [
            [(-0.022, 0.06, 1.16), (-0.022, 0.46, 1.12), (0.022, 0.46, 1.12), (0.022, 0.06, 1.16)],
            [(-0.012, 0.32, 1.42), (-0.012, 0.58, 1.40), (0.012, 0.58, 1.40), (0.012, 0.32, 1.42)],
        ], "SlateGraphite", bevel=0.004),
        fc.add_box("FinGlow", (0.0, 0.55, 1.32), (0.026, 0.06, 0.12), "IonCyan", bevel=0.002),
    ]
    dish = fc.join_group("CommDish", cd_parts, origin=(0.0, -0.08, 1.02))
    fc.attach(hull, dish)
    children.append(dish)

    return fc.export_asset(
        "human_recon_drone", hull, children,
        views=[("three_quarter", 36, 20, 3.05), ("side", 90, 10, 3.10), ("rear", 150, 20, 3.05), ("top_front", 28, 48, 3.15)],
        add_floor=False,
        extra_meta={"category": "spacecraft", "faction": "human", "style_tag": "Hard-SciFi Recon UAV"},
    )


BUILDERS = {
    "human_interceptor": build_human_interceptor,
    "human_freighter": build_human_freighter,
    "human_corvette": build_human_corvette,
    "human_recon_drone": build_human_recon_drone,
}


def main():
    targets = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(BUILDERS.keys())
    for aid in targets:
        if aid not in BUILDERS:
            print(f"[HUMAN_CRAFT] Unknown asset: {aid}", file=sys.stderr)
            sys.exit(1)
        BUILDERS[aid]()


if __name__ == "__main__":
    main()
