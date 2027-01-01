"""Generate 7 polished original Alien Weaponry GLBs (5 handheld + 2 articulated ship emitters)
spanning Hybrid Bio-Crystal, Pure Chitin, and Geometric Relic aesthetics for Periapsis/Asterion.

Run from repository root (sequentially on 8 GB M2):
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/alien_weapons.py
"""
from math import cos, pi, radians, sin
from pathlib import Path
import sys

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools"))
import fleet_armory_common as fc


def build_alien_shard_carbine():
    """Hybrid crystal-spine rifle (~0.87 m, solid rear receiver bridge & crystal retaining claws)."""
    fc.clear_scene()
    p = [
        fc.add_curved_tube("UpperSpine", [
            ((0.0, 0.24, 0.045), 0.032, 0.026),
            ((0.0, 0.04, 0.062), 0.036, 0.028),
            ((0.0, -0.22, 0.056), 0.024, 0.020),
            ((0.0, -0.46, 0.046), 0.012, 0.014),
        ], "ChitinIris", segs=16, ridge=0.14),
        fc.add_curved_tube("LowerSpine", [
            ((0.0, 0.20, -0.010), 0.030, 0.024),
            ((0.0, -0.06, -0.022), 0.030, 0.020),
            ((0.0, -0.30, -0.014), 0.020, 0.016),
            ((0.0, -0.48, -0.004), 0.010, 0.012),
        ], "ObsidianCarapace", segs=16),
        # Solid sculpted rear receiver bridge joining UpperSpine, LowerSpine, Grip, and Stock!
        fc.add_box("RearBridge", (0.0, 0.14, 0.022), (0.052, 0.16, 0.072), "ObsidianCarapace", bevel=0.008),
        fc.add_box("Grip", (0, 0.14, -0.072), (0.032, 0.046, 0.118), "ChitinDark", rot=(radians(20), 0, 0), bevel=0.006),
        fc.add_box("GripInlay", (0, 0.14, -0.070), (0.034, 0.020, 0.086), "BioMembrane", rot=(radians(20), 0, 0), bevel=0.002),
        fc.add_box("GuardBottom", (0, 0.076, -0.050), (0.018, 0.082, 0.008), "HarmonicAlloy", bevel=0.002),
        fc.add_box("GuardFront", (0, 0.036, -0.032), (0.018, 0.012, 0.040), "HarmonicAlloy", bevel=0.002),
        fc.add_box("Trigger", (0, 0.082, -0.032), (0.008, 0.012, 0.024), "BioCyan", rot=(radians(16), 0, 0), bevel=0.001),
        fc.add_curved_tube("StockArch", [
            ((0.0, 0.18, 0.034), 0.026, 0.028),
            ((0.0, 0.30, 0.024), 0.022, 0.034),
            ((0.0, 0.36, -0.012), 0.020, 0.058),
        ], "ChitinDark", segs=14),
        fc.add_torus("SightRing", (0, 0.02, 0.125), 0.026, 0.0038, "BioCyan", rot=(radians(90), 0, 0), maj_seg=28, min_seg=10),
        fc.add_box("SightProngL", (-0.028, 0.02, 0.095), (0.008, 0.024, 0.038), "HarmonicAlloy", bevel=0.002),
        fc.add_box("SightProngR", (0.028, 0.02, 0.095), (0.008, 0.024, 0.038), "HarmonicAlloy", bevel=0.002),
    ]
    for i in range(5):
        yy = -0.06 - i * 0.078
        sz = 0.088 - i * 0.011
        p.append(fc.add_crystal_prism(f"Shard_{i}", (0.0, yy, 0.021), sz * 0.32, sz * 1.15, "VoidCrystal", rot=(radians(90), radians(i * 25), 0), sides=6))
        p.append(fc.add_box(f"ShardClaw_{i}", (0.0, yy, -0.006), (0.016, 0.018, 0.024), "HarmonicAlloy", bevel=0.002))
    for side in (-1, 1):
        p.append(fc.add_curved_tube(f"ForkFin_{side}", [
            ((side * 0.038, -0.06, 0.022), 0.014, 0.022),
            ((side * 0.056, -0.26, 0.022), 0.011, 0.016),
            ((side * 0.032, -0.44, 0.022), 0.005, 0.007),
        ], "HarmonicAlloy", segs=12))
    root = fc.join_group("alien_shard_carbine", p, origin=(0.0, 0.0, 0.0))
    return fc.export_asset(
        "alien_shard_carbine", root, [],
        views=[("right", 90, 8, 3.05), ("three_quarter", 44, 16, 3.15), ("front", 10, 10, 3.25), ("back", 168, 12, 3.10)],
        add_floor=False,
        extra_meta={"category": "weapon", "faction": "alien", "style_tag": "Alien Hybrid"},
    )


def build_alien_plasma_pistol():
    """Claw-framed organic bio-pulse sidearm (~0.30 m, solid rear spine bridge & trigger guard)."""
    fc.clear_scene()
    p = [
        fc.add_curved_tube("DorsalHood", [
            ((0.0, 0.11, 0.038), 0.026, 0.024),
            ((0.0, 0.02, 0.052), 0.034, 0.028),
            ((0.0, -0.08, 0.048), 0.026, 0.022),
            ((0.0, -0.17, 0.030), 0.010, 0.012),
        ], "ChitinIris", segs=18, ridge=0.16),
        fc.add_curved_tube("LowerJaw", [
            ((0.0, 0.09, -0.006), 0.024, 0.018),
            ((0.0, -0.04, -0.014), 0.024, 0.016),
            ((0.0, -0.14, -0.004), 0.012, 0.010),
        ], "ChitinDark", segs=16),
        # Solid rear carapace spine joining DorsalHood, LowerJaw, and Grip cleanly!
        fc.add_box("RearBridge", (0.0, 0.068, 0.020), (0.044, 0.092, 0.062), "ChitinDark", bevel=0.008),
        fc.add_torus("CoreCollar", (0.0, -0.045, 0.022), 0.028, 0.006, "JointChitin", rot=(radians(90), 0, 0), maj_seg=22, min_seg=10),
        fc.add_sphere("PlasmaOrb", (0.0, -0.045, 0.022), (0.024, 0.032, 0.022), "BioCyan", segs=22, rings=14),
        fc.add_sphere("RearNode", (0.0, 0.085, 0.034), (0.016, 0.018, 0.012), "BioAmber", segs=14, rings=10),
        fc.add_box("Grip", (0, 0.068, -0.062), (0.030, 0.048, 0.114), "ChitinDark", rot=(radians(22), 0, 0), bevel=0.008),
        fc.add_box("GripMembrane", (0, 0.068, -0.062), (0.032, 0.024, 0.084), "BioMembrane", rot=(radians(22), 0, 0), bevel=0.003),
        fc.add_box("GuardLoop", (0, 0.012, -0.038), (0.016, 0.056, 0.008), "JointChitin", bevel=0.002),
        fc.add_box("GuardFront", (0, -0.014, -0.022), (0.016, 0.010, 0.034), "JointChitin", bevel=0.002),
        fc.add_box("Trigger", (0, 0.018, -0.022), (0.007, 0.010, 0.020), "BioAmber", rot=(radians(18), 0, 0), bevel=0.001),
    ]
    for side in (-1, 1):
        p.append(fc.add_curved_tube(f"Fang_{side}", [
            ((side * 0.028, -0.04, 0.020), 0.012, 0.012),
            ((side * 0.038, -0.12, 0.018), 0.009, 0.009),
            ((side * 0.022, -0.19, 0.016), 0.003, 0.003),
        ], "CarapaceBone", segs=12))
    root = fc.join_group("alien_plasma_pistol", p, origin=(0.0, 0.0, 0.0))
    return fc.export_asset(
        "alien_plasma_pistol", root, [],
        views=[("right", 90, 8, 3.10), ("three_quarter", 44, 16, 3.20), ("front", 10, 10, 3.30), ("back", 168, 12, 3.15)],
        add_floor=False,
        extra_meta={"category": "weapon", "faction": "alien", "style_tag": "Alien Chitin"},
    )


def build_alien_arc_lance():
    """Two-handed heavy forked torsion beam cannon (~1.05 m, bridged stock & collared focus ring)."""
    fc.clear_scene()
    p = [
        fc.add_curved_tube("ChassisCore", [
            ((0.0, 0.34, 0.026), 0.046, 0.040),
            ((0.0, 0.08, 0.034), 0.068, 0.056),
            ((0.0, -0.18, 0.030), 0.058, 0.046),
            ((0.0, -0.32, 0.028), 0.038, 0.034),
        ], "ObsidianCarapace", segs=18, ridge=0.14),
        fc.add_sphere("ResonanceOrb", (0.0, -0.04, 0.034), (0.052, 0.088, 0.044), "BioViolet", segs=22, rings=14),
        # FocusRing mounted cleanly via twin lateral emitter pins on the mandibles (zero clipping!)
        fc.add_gyro_ring("FocusRing", (0.0, -0.50, 0.028), 0.058, 0.022, 0.012, "RelicBronze", rot=(radians(90), 0, 0), segs=28),
        fc.add_torus("FocusGlow", (0.0, -0.50, 0.028), 0.050, 0.007, "SingularityGold", rot=(radians(90), 0, 0), maj_seg=28, min_seg=10),
        fc.add_box("RingCollarL", (-0.072, -0.50, 0.028), (0.028, 0.022, 0.022), "HarmonicAlloy", bevel=0.003),
        fc.add_box("RingCollarR", (0.072, -0.50, 0.028), (0.028, 0.022, 0.022), "HarmonicAlloy", bevel=0.003),
        # Contoured grips + guard + CONNECTED ShoulderBrace twin neck struts!
        fc.add_box("RearGrip", (0, 0.22, -0.072), (0.036, 0.052, 0.122), "ChitinDark", rot=(radians(18), 0, 0), bevel=0.007),
        fc.add_box("GuardLoop", (0, 0.15, -0.044), (0.020, 0.092, 0.009), "HarmonicAlloy", bevel=0.002),
        fc.add_box("GuardFront", (0, 0.108, -0.022), (0.020, 0.014, 0.048), "HarmonicAlloy", bevel=0.002),
        fc.add_box("Trigger", (0, 0.155, -0.022), (0.009, 0.012, 0.026), "BioCyan", rot=(radians(16), 0, 0), bevel=0.001),
        fc.add_box("ForeGrip", (0, -0.12, -0.058), (0.034, 0.046, 0.088), "ChitinDark", rot=(radians(-14), 0, 0), bevel=0.006),
        fc.add_box("StockNeckTop", (0, 0.36, 0.044), (0.032, 0.18, 0.024), "ObsidianCarapace", bevel=0.004),
        fc.add_box("StockNeckBot", (0, 0.36, -0.004), (0.026, 0.18, 0.020), "ChitinDark", bevel=0.003),
        fc.add_box("ShoulderBrace", (0, 0.45, 0.016), (0.056, 0.055, 0.138), "HarmonicAlloy", bevel=0.008),
    ]
    for side in (-1, 1):
        p.append(fc.add_curved_tube(f"MandibleFork_{side}", [
            ((side * 0.056, -0.14, 0.030), 0.024, 0.028),
            ((side * 0.098, -0.36, 0.028), 0.020, 0.024),
            ((side * 0.078, -0.58, 0.028), 0.012, 0.014),
        ], "ChitinIris", segs=14, ridge=0.14))
        p.append(fc.add_curved_tube(f"SideFin_{side}", [
            ((side * 0.058, 0.14, 0.034), 0.012, 0.022),
            ((side * 0.072, 0.02, 0.034), 0.014, 0.028),
            ((side * 0.058, -0.10, 0.034), 0.010, 0.020),
        ], "HarmonicAlloy", segs=10))
    root = fc.join_group("alien_arc_lance", p, origin=(0.0, 0.0, 0.0))
    return fc.export_asset(
        "alien_arc_lance", root, [],
        views=[("right", 90, 8, 3.05), ("three_quarter", 44, 16, 3.15), ("front", 10, 10, 3.30), ("back", 168, 12, 3.10)],
        add_floor=False,
        extra_meta={"category": "weapon", "faction": "alien", "style_tag": "Alien Hybrid Heavy"},
    )


def build_alien_void_blade():
    """Harmonic crystalline energy scythe/blade (~0.78 m, closed D-guard & bezel-set gem)."""
    fc.clear_scene()
    p = [
        fc.add_cyl("Hilt", (0.0, 0.16, 0.0), 0.022, 0.25, "ChitinDark", rot=(radians(90), 0, 0), verts=20),
        fc.add_box("Pommel", (0.0, 0.29, -0.004), (0.042, 0.052, 0.064), "RelicBronze", bevel=0.008),
        # Continuous D-guard joined solidly into BOTH EmitterCollar AND Pommel!
        fc.add_curved_tube("KnuckleGuard", [
            ((0.0, 0.285, -0.024), 0.012, 0.010),
            ((0.0, 0.24, -0.062), 0.013, 0.010),
            ((0.0, 0.14, -0.068), 0.014, 0.010),
            ((0.0, 0.04, -0.024), 0.014, 0.012),
        ], "RelicBronze", segs=12),
        fc.add_box("EmitterCollar", (0.0, 0.02, 0.008), (0.052, 0.084, 0.072), "ObsidianCarapace", bevel=0.008),
        fc.add_gyro_ring("GemBezel", (0.0, -0.022, 0.012), 0.028, 0.022, 0.008, "RelicBronze", rot=(radians(90), 0, 0), segs=16),
        fc.add_sphere("FocusNode", (0.0, -0.022, 0.012), (0.020, 0.022, 0.020), "BioViolet", segs=18, rings=12),
        fc.add_curved_tube("EnergyBlade", [
            ((0.0, -0.03, 0.016), 0.010, 0.036),
            ((0.0, -0.18, 0.036), 0.008, 0.044),
            ((0.0, -0.34, 0.032), 0.006, 0.034),
            ((0.0, -0.47, -0.004), 0.0025, 0.009),
        ], "VoidCrystal", segs=12, ridge=0.45),
        fc.add_curved_tube("BladeSpine", [
            ((0.0, -0.01, 0.052), 0.010, 0.012),
            ((0.0, -0.17, 0.078), 0.008, 0.010),
            ((0.0, -0.31, 0.070), 0.004, 0.005),
        ], "HarmonicAlloy", segs=10),
    ]
    root = fc.join_group("alien_void_blade", p, origin=(0.0, 0.14, 0.0))
    return fc.export_asset(
        "alien_void_blade", root, [],
        views=[("right", 90, 8, 3.05), ("three_quarter", 44, 16, 3.15), ("front", 14, 10, 3.25), ("top_three_quarter", 36, 42, 3.15)],
        add_floor=False,
        extra_meta={"category": "weapon", "faction": "alien", "style_tag": "Alien Hybrid Melee"},
    )


def build_alien_singularity_orb():
    """Levitating faceted obsidian-bronze distortion orb (shards radially CLEAR of rings!)."""
    fc.clear_scene()
    cz = 0.095
    p = [
        fc.add_icosphere("CoreSun", (0, 0, cz), 0.028, "SingularityGold", subdivs=2, smooth=True),
        fc.add_torus("InnerHalo", (0, 0, cz), 0.040, 0.005, "RelicMagenta", rot=(radians(32), radians(24), 0), maj_seg=28, min_seg=10),
        fc.add_gyro_ring("OuterHalo", (0, 0, cz), 0.050, 0.010, 0.005, "RelicBronze", rot=(radians(-28), radians(38), 0), segs=24, bevel=0.001),
    ]
    # 8 floating obsidian shards placed at corner radius ~0.072m -> ZERO overlap with r=0.050m ring!
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                p.append(fc.add_box(
                    f"ShellPlate_{sx}_{sy}_{sz}",
                    (sx * 0.044, sy * 0.044, cz + sz * 0.044),
                    (0.022, 0.022, 0.022),
                    "RelicObsidian",
                    rot=(radians(sz * 22), radians(sx * 22), radians(sy * 22)),
                    bevel=0.003,
                    segments=1,
                ))
    root = fc.join_group("alien_singularity_orb", p, origin=(0.0, 0.0, 0.0))
    return fc.export_asset(
        "alien_singularity_orb", root, [],
        views=[("three_quarter", 36, 20, 4.75), ("front", 0, 10, 4.75), ("side", 90, 12, 4.75), ("top_three_quarter", 42, 48, 4.85)],
        add_floor=True,
        extra_meta={"category": "weapon", "faction": "alien", "style_tag": "Alien Geometric Relic"},
    )


def build_alien_beam_emitter():
    """Articulated tri-petal geometric torsion spire ship emitter (~2.5 m, elevated trunnion gimbal)."""
    fc.clear_scene()
    base_parts = [
        fc.add_cyl("RelicBase", (0, 0, 0.14), 0.78, 0.28, "RelicObsidian", verts=6, bevel=0.025, smooth=False),
        fc.add_gyro_ring("BaseTrim", (0, 0, 0.30), 0.62, 0.10, 0.08, "RelicBronze", segs=18, bevel=0.01),
        # Twin vertical yoke trunnion pillars lifting GimbalCore cleanly clear of BaseTrim!
        fc.add_box("TrunnionL", (-0.56, 0.0, 0.66), (0.14, 0.24, 0.78), "RelicObsidian", bevel=0.02),
        fc.add_box("TrunnionR", (0.56, 0.0, 0.66), (0.14, 0.24, 0.78), "RelicObsidian", bevel=0.02),
        fc.add_cyl("PivotPinL", (-0.56, 0.0, 0.98), 0.09, 0.22, "RelicBronze", rot=(0, radians(90), 0), verts=16),
        fc.add_cyl("PivotPinR", (0.56, 0.0, 0.98), 0.09, 0.22, "RelicBronze", rot=(0, radians(90), 0), verts=16),
    ]
    mount_base = fc.join_group("MountBase", base_parts, origin=(0.0, 0.0, 0.0))

    cz = 0.98
    gc_parts = [
        fc.add_sphere("LensOrb", (0, 0, cz), (0.30, 0.30, 0.30), "RelicCyan", segs=26, rings=16),
        fc.add_gyro_ring("LensHalo", (0, 0, cz), 0.46, 0.10, 0.06, "RelicBronze", rot=(radians(90), 0, 0), segs=28, bevel=0.01),
        fc.add_gyro_ring("IrisBezel", (0, -0.28, cz), 0.14, 0.05, 0.03, "RelicObsidian", rot=(radians(90), 0, 0), segs=16),
        fc.add_crystal_prism("IrisGem", (0, -0.32, cz), 0.065, 0.18, "SingularityGold", rot=(radians(90), 0, 0), sides=6),
    ]
    gimbal_core = fc.join_group("GimbalCore", gc_parts, origin=(0.0, 0.0, cz))
    fc.attach(mount_base, gimbal_core)

    fp_parts = [
        fc.add_crystal_prism("EmitterSpire", (0, -1.08, cz), 0.11, 1.25, "RelicCyan", rot=(radians(90), 0, 0), sides=6),
    ]
    for k in range(3):
        ang = radians(k * 120 + 90)
        ux, uz = cos(ang), sin(ang)
        fp_parts.append(fc.add_curved_tube(f"FocusPetal_{k}", [
            ((ux * 0.44, -0.18, cz + uz * 0.44), 0.13, 0.09),
            ((ux * 0.56, -0.92, cz + uz * 0.56), 0.11, 0.08),
            ((ux * 0.28, -1.76, cz + uz * 0.28), 0.04, 0.03),
        ], "RelicObsidian", segs=14, ridge=0.18))
        fp_parts.append(fc.add_box(f"PetalBronze_{k}", (ux * 0.52, -0.90, cz + uz * 0.52), (0.055, 0.84, 0.07), "RelicBronze", rot=(0, -ang, 0), bevel=0.008))
    focus_petals = fc.join_group("FocusPetals", fp_parts, origin=(0.0, -0.18, cz))
    fc.attach(gimbal_core, focus_petals)

    return fc.export_asset(
        "alien_beam_emitter", mount_base, [gimbal_core, focus_petals],
        views=[("three_quarter", 36, 18, 3.05), ("side", 90, 10, 3.10), ("front", 12, 12, 3.15), ("rear", 148, 20, 3.05)],
        add_floor=True,
        extra_meta={"category": "weapon", "faction": "alien", "style_tag": "Alien Relic Emitter"},
    )


def build_alien_plasma_mortar():
    """Articulated twin-mandible organic plasma ship cannon (~2.7 m, HOLLOW emitter jaws & smooth dome)."""
    fc.clear_scene()
    base_parts = [
        fc.add_cyl("ChitinBase", (0, 0, 0.14), 0.78, 0.28, "ChitinDark", verts=28, bevel=0.02, smooth=True),
        fc.add_torus("BaseRing", (0, 0, 0.30), 0.62, 0.075, "ChitinIris", maj_seg=32, min_seg=12),
        fc.add_cyl("TurretCollar", (0, 0, 0.42), 0.48, 0.24, "JointChitin", verts=24),
    ]
    mount_base = fc.join_group("MountBase", base_parts, origin=(0.0, 0.0, 0.0))

    bt_parts = [
        fc.add_curved_tube("TurretShell", [
            ((0, 0.68, 0.72), 0.44, 0.38),
            ((0, 0.05, 0.84), 0.64, 0.50),
            ((0, -0.45, 0.78), 0.46, 0.38),
        ], "ChitinIris", segs=28, ridge=0.14),
        fc.add_sphere("PlasmaSac", (0, 0.08, 0.96), (0.34, 0.44, 0.26), "BioAmber", segs=24, rings=16),
        fc.add_sphere("SacCore", (0, -0.18, 0.84), (0.20, 0.22, 0.18), "BioCrimson", segs=20, rings=14),
    ]
    bio_turret = fc.join_group("BioTurret", bt_parts, origin=(0.0, 0.0, 0.44))
    fc.attach(mount_base, bio_turret)

    mb_parts = []
    for side in (-1, 1):
        mb_parts.append(fc.add_curved_tube(f"Jaw_{side}", [
            ((side * 0.34, -0.35, 0.76), 0.20, 0.26),
            ((side * 0.42, -1.16, 0.76), 0.18, 0.22),
            ((side * 0.28, -1.78, 0.76), 0.11, 0.14),
        ], "ChitinDark", segs=20, ridge=0.12))
        # Hollow emitter nozzle & glowing bio-plasma throat inside each mandible tip!
        mb_parts.append(fc.add_hollow_nozzle(f"EmitterNozzle_{side}", (side * 0.28, -1.68, 0.76), 0.12, 0.14, 0.30, 0.025, "JointChitin", axis="-Y", verts=20))
        mb_parts.append(fc.add_cyl(f"EmitterGlow_{side}", (side * 0.28, -1.86, 0.76), 0.082, 0.08, "BioAmber", rot=(radians(90), 0, 0), verts=16))
        for k in range(3):
            mb_parts.append(fc.add_sphere(f"Conduit_{side}_{k}", (side * (0.30 + k * 0.02), -0.68 - k * 0.36, 0.76), (0.065, 0.11, 0.065), "BioAmber", segs=12, rings=8))
    mandible_barrel = fc.join_group("MandibleBarrel", mb_parts, origin=(0.0, -0.35, 0.76))
    fc.attach(bio_turret, mandible_barrel)

    return fc.export_asset(
        "alien_plasma_mortar", mount_base, [bio_turret, mandible_barrel],
        views=[("three_quarter", 36, 18, 3.05), ("side", 90, 10, 3.10), ("front", 12, 12, 3.15), ("rear", 148, 20, 3.05)],
        add_floor=True,
        extra_meta={"category": "weapon", "faction": "alien", "style_tag": "Alien Chitin Cannon"},
    )


BUILDERS = {
    "alien_shard_carbine": build_alien_shard_carbine,
    "alien_plasma_pistol": build_alien_plasma_pistol,
    "alien_arc_lance": build_alien_arc_lance,
    "alien_void_blade": build_alien_void_blade,
    "alien_singularity_orb": build_alien_singularity_orb,
    "alien_beam_emitter": build_alien_beam_emitter,
    "alien_plasma_mortar": build_alien_plasma_mortar,
}


def main():
    targets = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(BUILDERS.keys())
    for aid in targets:
        if aid not in BUILDERS:
            print(f"[ALIEN_WEAPONS] Unknown asset: {aid}", file=sys.stderr)
            sys.exit(1)
        BUILDERS[aid]()


if __name__ == "__main__":
    main()
