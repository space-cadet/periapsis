"""Generate 4 polished original Alien Spacecraft GLBs spanning Hybrid Bio-Crystal, Pure Chitin,
and Geometric Relic aesthetics for Periapsis/Asterion.

Run from repository root (sequentially on 8 GB M2):
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/alien_spacecraft.py
"""
from math import cos, pi, radians, sin
from pathlib import Path
import sys

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools"))
import fleet_armory_common as fc


def build_alien_dart():
    """Razor-crescent swept manta interceptor (Alien Hybrid Bio-Crystal)."""
    fc.clear_scene()
    sc = 1.6
    hull_parts = []

    body_s = [
        fc.chine_ring(-1.85, 0.36, 0.14, 0.10, 0.90, 0.50, 0.02),
        fc.chine_ring(-0.85, 1.05, 0.36, 0.24, 0.95, 0.56, 0.04),
        fc.chine_ring(0.25,  1.28, 0.44, 0.28, 0.96, 0.60, 0.04),
        fc.chine_ring(1.35,  0.96, 0.34, 0.22, 0.94, 0.56, 0.02),
        fc.chine_ring(2.35,  0.22, 0.12, 0.08, 0.90, 0.48, 0.0),
    ]
    hull_parts.append(fc.add_loft("MantaSpine", body_s, "ObsidianCarapace", smooth=True, bevel=0.015, pbr_scale=sc))

    # Raised dorsal scales cleanly spaced along spine (no overlapping blister triangles)
    for k, (yy, ww, hh, zz) in enumerate([(-1.08, 0.68, 0.44, 1.18), (-0.36, 1.00, 0.54, 1.28), (0.36, 0.86, 0.48, 1.24)]):
        hull_parts.append(fc.add_sphere(f"DorsalScale_{k}", (0.0, yy, zz), (ww * 0.5, hh * 0.5, 0.14), "ChitinIris", segs=24, rings=14, pbr_scale=sc))
        hull_parts.append(fc.add_box(f"BioSlit_{k}", (0.0, yy - 0.10, zz + 0.12), (ww * 0.36, 0.05, 0.035), "BioCyan" if k % 2 == 0 else "BioViolet", bevel=0.005))

    # Cleanly contoured organic saddle cradle hugging MantaSpine (no flat brick!)
    hull_parts.append(fc.add_curved_tube("RingCradleL", [
        ((-0.78, 1.05, 0.96), 0.14, 0.16),
        ((-0.82, 1.48, 1.00), 0.16, 0.22),
        ((-0.72, 1.88, 0.96), 0.10, 0.14),
    ], "HarmonicAlloy", segs=14, ridge=0.14))
    hull_parts.append(fc.add_curved_tube("RingCradleR", [
        ((0.78, 1.05, 0.96), 0.14, 0.16),
        ((0.82, 1.48, 1.00), 0.16, 0.22),
        ((0.72, 1.88, 0.96), 0.10, 0.14),
    ], "HarmonicAlloy", segs=14, ridge=0.14))

    for side in (-1, 1):
        hull_parts.append(fc.add_curved_tube(f"ShoulderCrescent_{side}", [
            ((side * 0.82, -0.55, 0.92), 0.26, 0.16),
            ((side * 1.48, 0.15,  0.90), 0.22, 0.13),
            ((side * 1.85, 1.25,  0.86), 0.14, 0.09),
            ((side * 1.52, 2.20,  0.84), 0.04, 0.03),
        ], "ChitinDark", segs=16, ridge=0.14))
        hull_parts.append(fc.add_crystal_prism(f"SpineCrystal_{side}", (side * 0.68, 0.08, 1.22), 0.085, 0.52, "VoidCrystal", rot=(radians(72), radians(side * -18), radians(side * 12))))

    hull_parts.append(fc.add_curved_tube("TailSpike", [
        ((0.0, 2.15, 0.98), 0.16, 0.16),
        ((0.0, 2.75, 1.32), 0.08, 0.09),
        ((0.0, 3.18, 1.54), 0.02, 0.025),
    ], "HarmonicAlloy", segs=12, ridge=0.18))
    hull = fc.join_group("Hull", hull_parts, origin=(0.0, 0.0, 0.92))

    # CoreRing positioned cleanly aft at y=1.50 centered between cradle arms
    cr_parts = [
        fc.add_gyro_ring("DriveRingOuter", (0.0, 1.50, 1.00), 0.72, 0.16, 0.12, "HarmonicAlloy", rot=(radians(90), 0, 0), segs=36, bevel=0.01),
        fc.add_torus("DriveGlow", (0.0, 1.50, 1.00), 0.64, 0.052, "BioViolet", rot=(radians(90), 0, 0), maj_seg=36, min_seg=12),
        fc.add_crystal_prism("DriveCore", (0.0, 1.50, 1.00), 0.15, 0.52, "BioCyan", rot=(radians(90), 0, 0), sides=8),
    ]
    core_ring = fc.join_group("CoreRing", cr_parts, origin=(0.0, 1.50, 1.00))
    fc.attach(hull, core_ring)

    children = [core_ring]
    for side, tag in ((-1, "WingFin_L"), (1, "WingFin_R")):
        wf_parts = [
            fc.add_curved_tube(f"{tag}_Blade", [
                ((side * 1.15, -0.35, 0.92), 0.22, 0.10),
                ((side * 2.15, -0.10, 0.98), 0.20, 0.08),
                ((side * 2.86, 0.85,  0.88), 0.13, 0.05),
                ((side * 2.68, 2.02,  0.72), 0.03, 0.02),
            ], "ChitinIris", segs=14, ridge=0.18),
            fc.add_curved_tube(f"{tag}_Trim", [
                ((side * 1.25, -0.38, 0.95), 0.06, 0.04),
                ((side * 2.28, -0.05, 1.01), 0.05, 0.035),
                ((side * 2.82, 0.88,  0.90), 0.03, 0.02),
            ], "BioCyan", segs=12),
            fc.add_crystal_prism(f"{tag}_Node", (side * 2.05, 0.22, 0.92), 0.075, 0.62, "VoidCrystal", rot=(radians(82), radians(side * -24), 0)),
        ]
        wf = fc.join_group(tag, wf_parts, origin=(side * 1.15, -0.10, 0.92))
        fc.attach(hull, wf)
        children.append(wf)

    for side, tag in ((-1, "Mandible_L"), (1, "Mandible_R")):
        m_parts = [
            fc.add_curved_tube(f"{tag}_Arch", [
                ((side * 0.42, -1.25, 0.90), 0.20, 0.14),
                ((side * 0.82, -2.10, 0.86), 0.16, 0.12),
                ((side * 0.58, -2.92, 0.82), 0.10, 0.08),
                ((side * 0.26, -3.32, 0.80), 0.025, 0.025),
            ], "ObsidianCarapace", segs=16, ridge=0.12),
            fc.add_crystal_prism(f"{tag}_Emitter", (side * 0.48, -2.42, 0.86), 0.065, 0.42, "BioViolet", rot=(radians(90), 0, radians(side * 22))),
        ]
        mand = fc.join_group(tag, m_parts, origin=(side * 0.42, -1.25, 0.90))
        fc.attach(hull, mand)
        children.append(mand)

    return fc.export_asset(
        "alien_dart", hull, children,
        views=[("three_quarter", 36, 18, 2.95), ("side", 90, 9, 3.05), ("rear", 150, 18, 2.95), ("top_front", 28, 48, 3.05)],
        add_floor=False,
        extra_meta={"category": "spacecraft", "faction": "alien", "style_tag": "Alien Hybrid"},
    )


def build_alien_weaver():
    """Predatory cephalopod/nautiloid breach dropship (Pure Alien Chitin, recessed sockets & smooth ribs)."""
    fc.clear_scene()
    sc = 0.9
    hull_parts = [
        fc.add_curved_tube("MainCarapace", [
            ((0.0, -4.60, 2.55), 0.98, 0.76),
            ((0.0, -2.85, 3.00), 1.94, 1.42),
            ((0.0, -0.40, 3.25), 2.28, 1.68),
            ((0.0, 2.20,  3.05), 1.88, 1.42),
            ((0.0, 4.35,  2.65), 1.05, 0.88),
            ((0.0, 5.45,  2.45), 0.36, 0.28),
        ], "ChitinDark", segs=28, ridge=0.12, pbr_scale=0.35),
        # Lower ventral recess well below CoreOrb so belly never intersects through it
        fc.add_curved_tube("BellyMembrane", [
            ((0.0, -3.70, 2.42), 0.65, 0.30),
            ((0.0, -1.20, 2.38), 1.38, 0.45),
            ((0.0, 2.00,  2.35), 1.32, 0.50),
            ((0.0, 4.10,  2.42), 0.60, 0.36),
        ], "BioMembrane", segs=22, pbr_scale=sc),
    ]

    for k, (yy, rx, rz, zz) in enumerate([(-2.6, 2.06, 1.48, 3.04), (-0.8, 2.40, 1.76, 3.30), (1.0, 2.30, 1.70, 3.24), (2.7, 1.82, 1.36, 3.00)]):
        hull_parts.append(fc.add_torus(f"RibArch_{k}", (0.0, yy, zz), 1.0, 0.13, "ChitinIris", rot=(radians(90), 0, 0), maj_seg=36, min_seg=14, scale=(rx, rz, 0.92), pbr_scale=sc))
        for side in (-1, 1):
            hull_parts.append(fc.add_sphere(f"BioVent_{k}_{side}", (side * rx * 0.98, yy - 0.12, zz + 0.16), (0.11, 0.26, 0.10), "BioAmber", segs=14, rings=10))

    # Recessed eye sockets seated on the exterior carapace brow (never poking inner pink!)
    for side in (-1, 1):
        hull_parts.append(fc.add_sphere(f"EyeSocketMain_{side}", (side * 0.56, -4.34, 2.74), (0.24, 0.18, 0.18), "JointChitin", segs=16, rings=10))
        hull_parts.append(fc.add_sphere(f"EyeMain_{side}", (side * 0.58, -4.46, 2.74), (0.16, 0.12, 0.12), "BioCrimson", segs=16, rings=10))
        hull_parts.append(fc.add_sphere(f"EyeSocketAux_{side}", (side * 0.96, -3.96, 2.86), (0.16, 0.14, 0.14), "JointChitin", segs=14, rings=10))
        hull_parts.append(fc.add_sphere(f"EyeAux_{side}", (side * 1.02, -4.04, 2.86), (0.10, 0.10, 0.08), "BioAmber", segs=14, rings=10))
        hull_parts.append(fc.add_curved_tube(f"CrestHorn_{side}", [
            ((side * 0.85, 1.5, 4.25), 0.24, 0.20),
            ((side * 1.45, 3.4, 4.85), 0.14, 0.12),
            ((side * 1.75, 4.9, 5.15), 0.035, 0.035),
        ], "CarapaceBone", segs=14))
        # Sculpted tendril socket collars on underside shoulders
        hull_parts.append(fc.add_sphere(f"TendrilSocket_{side}", (side * 1.52, -1.85, 1.98), (0.42, 0.44, 0.34), "JointChitin", segs=18, rings=12))

    hull_parts.append(fc.add_curved_tube("DorsalCrest", [
        ((0.0, -3.2, 4.10), 0.22, 0.34),
        ((0.0, -0.5, 4.92), 0.26, 0.44),
        ((0.0, 2.8,  4.58), 0.18, 0.32),
        ((0.0, 4.8,  3.95), 0.04, 0.08),
    ], "ChitinIris", segs=14, ridge=0.20))
    hull = fc.join_group("Hull", hull_parts, origin=(0.0, 0.0, 2.75))

    # CoreOrb suspended cleanly below ventral belly inside protective cage
    co_parts = [
        fc.add_sphere("CoreSphere", (0.0, -1.65, 1.24), (0.60, 0.60, 0.60), "BioAmber", segs=26, rings=18),
        fc.add_torus("CoreCageA", (0.0, -1.65, 1.24), 0.78, 0.075, "JointChitin", rot=(radians(38), 0, radians(22)), maj_seg=32, min_seg=12),
        fc.add_torus("CoreCageB", (0.0, -1.65, 1.24), 0.78, 0.075, "BioCrimson", rot=(radians(-42), radians(25), 0), maj_seg=32, min_seg=12),
        fc.add_cyl("CoreStem", (0.0, -1.65, 1.98), 0.22, 0.42, "JointChitin", verts=16),
    ]
    core_orb = fc.join_group("CoreOrb", co_parts, origin=(0.0, -1.65, 1.24))
    fc.attach(hull, core_orb)

    children = [core_orb]
    for side, tag in ((-1, "CarapacePetal_L"), (1, "CarapacePetal_R")):
        cp_parts = [
            fc.add_curved_tube(f"{tag}_Shell", [
                ((side * 2.02, -2.20, 2.90), 0.36, 0.76),
                ((side * 3.00, -0.35, 3.18), 0.42, 1.02),
                ((side * 3.50, 2.15,  2.98), 0.32, 0.86),
                ((side * 3.18, 4.10,  2.58), 0.08, 0.22),
            ], "ChitinIris", segs=20, ridge=0.14),
            fc.add_curved_tube(f"{tag}_ClawEdge", [
                ((side * 2.42, -2.35, 2.86), 0.12, 0.14),
                ((side * 3.40, -0.40, 3.15), 0.10, 0.12),
                ((side * 3.76, 2.05,  2.95), 0.04, 0.05),
            ], "CarapaceBone", segs=12),
        ]
        petal = fc.join_group(tag, cp_parts, origin=(side * 2.02, -0.20, 2.98))
        fc.attach(hull, petal)
        children.append(petal)

    for side, tag in ((-1, "Tendril_L"), (1, "Tendril_R")):
        t_parts = [
            fc.add_curved_tube(f"{tag}_Arm", [
                ((side * 1.52, -1.85, 1.98), 0.28, 0.26),
                ((side * 2.28, -2.95, 1.25), 0.22, 0.20),
                ((side * 1.92, -4.15, 0.70), 0.16, 0.15),
                ((side * 1.28, -5.05, 0.34), 0.11, 0.10),
            ], "ChitinDark", segs=18, ridge=0.10),
            fc.add_curved_tube(f"{tag}_Talon", [
                ((side * 1.28, -5.05, 0.34), 0.10, 0.09),
                ((side * 0.92, -5.58, 0.18), 0.06, 0.05),
                ((side * 0.68, -5.92, 0.08), 0.018, 0.018),
            ], "CarapaceBone", segs=12),
        ]
        tendril = fc.join_group(tag, t_parts, origin=(side * 1.52, -1.85, 1.98))
        fc.attach(hull, tendril)
        children.append(tendril)

    return fc.export_asset(
        "alien_weaver", hull, children,
        views=[("three_quarter", 36, 18, 3.00), ("side", 90, 9, 3.10), ("rear", 150, 18, 3.00), ("front_low", 16, 10, 3.05)],
        add_floor=False,
        extra_meta={"category": "spacecraft", "faction": "alien", "style_tag": "Alien Chitin"},
    )


def build_alien_monolith():
    """Monumental relic dreadnought (~30 m): outer slabs sit well CLEAR of floating inner gyro rings."""
    fc.clear_scene()
    sc = 0.9
    cz = 8.4
    hull_parts = []

    # 4 chamfered obsidian slabs placed at radius 6.6 -> clears OuterRing (r=4.2) with >1.5m open chasm!
    for k in range(4):
        ang = radians(k * 90 + 45)
        ox = 6.65 * cos(ang)
        oz = cz + 6.65 * sin(ang)
        hull_parts.append(fc.add_box(f"MonolithSlab_{k}", (ox, 1.4, oz), (1.85, 22.0, 4.40), "RelicObsidian", rot=(0, -ang, 0), bevel=0.22, segments=2, pbr_scale=sc))
        hull_parts.append(fc.add_box(f"BronzeRailOuter_{k}", (ox * 1.14, 1.8, cz + (oz - cz) * 1.14), (0.34, 19.6, 0.56), "RelicBronze", rot=(0, -ang, 0), bevel=0.05))
        hull_parts.append(fc.add_box(f"BronzeStep_{k}", (ox * 0.88, 1.4, cz + (oz - cz) * 0.88), (0.28, 17.5, 2.20), "RelicLattice", rot=(0, -ang, 0), bevel=0.06))
        hull_parts.append(fc.add_box(f"CyanSeam_{k}", (ox * 0.84, 1.2, cz + (oz - cz) * 0.84), (0.22, 19.8, 0.28), "RelicCyan", rot=(0, -ang, 0), bevel=0.02))
        hull_parts.append(fc.add_box(f"AftPylon_{k}", (ox * 1.26, 9.8, cz + (oz - cz) * 1.26), (1.20, 7.6, 2.80), "RelicLattice", rot=(0, -ang, 0), bevel=0.10))
        hull_parts.append(fc.add_box(f"AftSeam_{k}", (ox * 1.35, 10.6, cz + (oz - cz) * 1.35), (0.20, 5.2, 0.28), "RelicMagenta", rot=(0, -ang, 0), bevel=0.02))

    hull_parts.append(fc.add_gyro_ring("RearCrown", (0.0, 13.0, cz), 6.20, 1.75, 0.90, "RelicObsidian", rot=(radians(90), 0, 0), segs=8, bevel=0.08))
    hull_parts.append(fc.add_gyro_ring("RearCrownTrim", (0.0, 13.8, cz), 6.05, 0.36, 0.32, "RelicBronze", rot=(radians(90), 0, 0), segs=8))
    hull = fc.join_group("Hull", hull_parts, origin=(0.0, 0.0, cz))

    ps_parts = [
        fc.add_crystal_prism("ProwUpper", (0.0, -11.4, cz + 2.35), 1.35, 7.40, "RelicObsidian", rot=(radians(90), 0, 0), sides=4),
        fc.add_crystal_prism("ProwLower", (0.0, -11.4, cz - 2.35), 1.35, 7.40, "RelicObsidian", rot=(radians(90), 0, 0), sides=4),
        fc.add_crystal_prism("ProwCore", (0.0, -11.8, cz), 0.72, 6.20, "RelicCyan", rot=(radians(90), 0, 0), sides=6),
        fc.add_gyro_ring("ProwCollar", (0.0, -8.4, cz), 4.25, 0.65, 0.35, "RelicBronze", rot=(radians(90), 0, 0), segs=8, bevel=0.03),
    ]
    prow_spire = fc.join_group("ProwSpire", ps_parts, origin=(0.0, -8.4, cz))
    fc.attach(hull, prow_spire)

    # OuterRing r=3.95, InnerRing r=2.70, SingularityCore r=1.45 -> generous visible air gaps!
    or_parts = [
        fc.add_gyro_ring("OuterGyro", (0.0, 0.6, cz), 3.95, 0.72, 0.36, "RelicBronze", rot=(radians(22), radians(16), 0), segs=28, bevel=0.04),
        fc.add_torus("OuterGyroGlow", (0.0, 0.6, cz), 3.72, 0.12, "RelicCyan", rot=(radians(22), radians(16), 0), maj_seg=32, min_seg=10),
    ]
    outer_ring = fc.join_group("OuterRing", or_parts, origin=(0.0, 0.6, cz))
    fc.attach(hull, outer_ring)

    ir_parts = [
        fc.add_gyro_ring("InnerGyro", (0.0, 0.6, cz), 2.75, 0.56, 0.28, "RelicObsidian", rot=(radians(-34), radians(28), 0), segs=16, bevel=0.03),
        fc.add_torus("InnerGyroGlow", (0.0, 0.6, cz), 2.58, 0.10, "RelicMagenta", rot=(radians(-34), radians(28), 0), maj_seg=28, min_seg=10),
    ]
    inner_ring = fc.join_group("InnerRing", ir_parts, origin=(0.0, 0.6, cz))
    fc.attach(hull, inner_ring)

    sc_parts = [fc.add_icosphere("SingularitySphere", (0.0, 0.6, cz), 1.38, "SingularityGold", subdivs=2, smooth=True)]
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                sc_parts.append(fc.add_crystal_prism(f"CoreShard_{sx}_{sy}_{sz}", (sx * 1.12, 0.6 + sy * 1.12, cz + sz * 1.12), 0.28, 1.05, "RelicMagenta", rot=(radians(sy * 45), radians(sx * 45), 0), sides=4))
    sing_core = fc.join_group("SingularityCore", sc_parts, origin=(0.0, 0.6, cz))
    fc.attach(hull, sing_core)

    return fc.export_asset(
        "alien_monolith", hull, [outer_ring, inner_ring, sing_core, prow_spire],
        views=[("three_quarter", 36, 18, 3.05), ("side", 90, 10, 3.15), ("rear", 148, 18, 3.05), ("front", 12, 12, 3.05)],
        add_floor=False,
        extra_meta={"category": "spacecraft", "faction": "alien", "style_tag": "Alien Geometric Relic"},
    )


def build_alien_sentinel_pod():
    """Blooming relic-organic sentry mine (~2.8 m dia, clean air gaps & wide camera framing)."""
    fc.clear_scene()
    cz = 1.55
    core_parts = [
        fc.add_icosphere("CoreOcta", (0.0, 0.0, cz), 0.52, "RelicObsidian", subdivs=1, smooth=False),
        fc.add_gyro_ring("EqRing", (0.0, 0.0, cz), 0.78, 0.14, 0.08, "RelicBronze", segs=24, bevel=0.01),
        fc.add_torus("EqGlow", (0.0, 0.0, cz), 0.72, 0.028, "RelicCyan", maj_seg=32, min_seg=10),
        fc.add_crystal_prism("BottomSpike", (0.0, 0.0, cz - 0.76), 0.13, 0.58, "RelicBronze", sides=4),
        fc.add_crystal_prism("TopSpike", (0.0, 0.0, cz + 0.76), 0.13, 0.58, "RelicBronze", sides=4),
    ]
    core_body = fc.join_group("CoreBody", core_parts, origin=(0.0, 0.0, cz))

    # Recessed PlasmaEye cleanly mounted on front face (-Y), zero overlap with petals or ring
    eye_parts = [
        fc.add_gyro_ring("EyeFrame", (0.0, -0.50, cz), 0.28, 0.10, 0.06, "RelicBronze", rot=(radians(90), 0, 0), segs=16, bevel=0.008),
        fc.add_sphere("EyeCore", (0.0, -0.52, cz), (0.20, 0.16, 0.20), "RelicMagenta", segs=24, rings=16),
        fc.add_torus("EyeIris", (0.0, -0.60, cz), 0.17, 0.028, "BioAmber", rot=(radians(90), 0, 0), maj_seg=28, min_seg=10),
    ]
    eye = fc.join_group("PlasmaEye", eye_parts, origin=(0.0, -0.50, cz))
    fc.attach(core_body, eye)

    # Smooth curved armor sepals built with uniform beveled radial loft (zero flat-disc cap pinch!)
    children = [eye]
    for k in range(4):
        ang = radians(k * 90 + 45)
        ca, sa = cos(ang), sin(ang)
        tx, ty = -sa, ca
        def petal_ring(r_mid, z_mid, w_half, t_half):
            cx, cy = ca * r_mid, sa * r_mid
            return [
                (cx - tx * w_half - ca * t_half, cy - ty * w_half - sa * t_half, z_mid),
                (cx + tx * w_half - ca * t_half, cy + ty * w_half - sa * t_half, z_mid),
                (cx + tx * w_half * 0.72 + ca * t_half, cy + ty * w_half * 0.72 + sa * t_half, z_mid),
                (cx - tx * w_half * 0.72 + ca * t_half, cy - ty * w_half * 0.72 + sa * t_half, z_mid),
            ]
        p_parts = [
            fc.add_loft(f"Sepal_{k}", [
                petal_ring(0.86, cz - 0.14, 0.14, 0.08),
                petal_ring(1.12, cz + 0.14, 0.22, 0.10),
                petal_ring(1.22, cz + 0.56, 0.18, 0.08),
                petal_ring(1.06, cz + 0.94, 0.10, 0.05),
                petal_ring(0.92, cz + 1.12, 0.035, 0.025),
            ], "ChitinIris" if k % 2 == 0 else "RelicObsidian", smooth=False, bevel=0.018),
            fc.add_sphere(f"SepalGlow_{k}", (ca * 1.06, sa * 1.06, cz + 0.28), (0.055, 0.055, 0.055), "BioAmber", segs=14, rings=10),
        ]
        petal = fc.join_group(f"Petal_{k}", p_parts, origin=(ca * 0.86, sa * 0.86, cz - 0.14))
        fc.attach(core_body, petal)
        children.append(petal)

    return fc.export_asset(
        "alien_sentinel_pod", core_body, children,
        views=[("three_quarter", 36, 20, 3.85), ("front", 0, 8, 3.85), ("side", 90, 12, 3.85), ("top_three_quarter", 40, 48, 3.95)],
        add_floor=False,
        extra_meta={"category": "spacecraft", "faction": "alien", "style_tag": "Alien Relic-Organic"},
    )


BUILDERS = {
    "alien_dart": build_alien_dart,
    "alien_weaver": build_alien_weaver,
    "alien_monolith": build_alien_monolith,
    "alien_sentinel_pod": build_alien_sentinel_pod,
}


def main():
    targets = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(BUILDERS.keys())
    for aid in targets:
        if aid not in BUILDERS:
            print(f"[ALIEN_CRAFT] Unknown asset: {aid}", file=sys.stderr)
            sys.exit(1)
        BUILDERS[aid]()


if __name__ == "__main__":
    main()
