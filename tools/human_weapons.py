"""Generate 7 polished original Human Weaponry GLBs (4 handheld FPS + 3 articulated ship turrets)
for Periapsis/Asterion.

Run from repository root (sequentially on 8 GB M2):
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/human_weapons.py
"""
from math import cos, pi, radians, sin
from pathlib import Path
import sys

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools"))
import fleet_armory_common as fc


def build_human_shotgun():
    """Heavy twin-tube orbital breacher shotgun (~0.80 m, closed trigger guard & hollow holo optic)."""
    fc.clear_scene()
    p = [
        fc.add_box("Receiver", (0, 0.02, 0.022), (0.068, 0.30, 0.078), "GunmetalPlate", bevel=0.005),
        fc.add_box("ReceiverShroud", (0, 0.02, 0.056), (0.072, 0.25, 0.018), "CeramicPearl", bevel=0.003),
        fc.add_box("HazardBand", (0, 0.11, 0.056), (0.074, 0.026, 0.019), "TacticalOrange", bevel=0.002),
        fc.add_box("EjectionPort", (0.032, -0.02, 0.026), (0.012, 0.075, 0.030), "SteelBarrel", bevel=0.001),
        fc.add_box("StatusStrip", (0, 0.095, 0.066), (0.026, 0.042, 0.005), "ThrusterAmber", bevel=0.001),
        fc.add_cyl("UpperBarrel", (0, -0.27, 0.036), 0.018, 0.34, "SteelBarrel", rot=(radians(90), 0, 0), verts=22),
        fc.add_cyl("MagTube", (0, -0.25, -0.006), 0.016, 0.30, "ObsidianArmor", rot=(radians(90), 0, 0), verts=20),
        fc.add_box("CompShroud", (0, -0.435, 0.020), (0.056, 0.088, 0.072), "ObsidianArmor", bevel=0.004),
        fc.add_box("CompPort", (0, -0.440, 0.036), (0.059, 0.036, 0.016), "SteelBarrel", bevel=0.001),
        fc.add_box("PumpBody", (0, -0.215, -0.016), (0.064, 0.175, 0.052), "GripRubber", bevel=0.005),
    ]
    for i in range(6):
        p.append(fc.add_box(f"PumpRib_{i}", (0, -0.145 - i * 0.028, -0.018), (0.068, 0.012, 0.048), "PolymerDark", bevel=0.0015))
    p.append(fc.add_box("ShellSaddle", (-0.042, -0.02, 0.020), (0.018, 0.132, 0.042), "PolymerDark", bevel=0.002))
    for i in range(4):
        p.append(fc.add_cyl(f"ShellHull_{i}", (-0.052, 0.026 - i * 0.031, 0.020), 0.010, 0.048, "TacticalOrange", verts=14))
        p.append(fc.add_cyl(f"ShellBrass_{i}", (-0.052, 0.026 - i * 0.031, 0.000), 0.0105, 0.012, "CopperCoil", verts=14))
    # Open-window holographic reflex sight frame (hollow side view via narrow arched corner pillars!)
    p.append(fc.add_box("TopRail", (0, -0.05, 0.068), (0.028, 0.28, 0.010), "SteelBarrel", bevel=0.001))
    p.append(fc.add_box("HoloBase", (0, 0.02, 0.079), (0.042, 0.070, 0.012), "ObsidianArmor", bevel=0.002))
    for side in (-1, 1):
        p.append(fc.add_box(f"HoloPostF_{side}", (side * 0.019, -0.004, 0.106), (0.006, 0.010, 0.044), "PolymerDark", bevel=0.001))
        p.append(fc.add_box(f"HoloPostR_{side}", (side * 0.019, 0.044, 0.106), (0.006, 0.010, 0.044), "PolymerDark", bevel=0.001))
    p.append(fc.add_box("HoloTop", (0, 0.02, 0.128), (0.044, 0.058, 0.006), "PolymerDark", bevel=0.0015))
    p.append(fc.add_box("HoloLens", (0, 0.02, 0.106), (0.032, 0.003, 0.034), "IonCyan", bevel=0.0005))
    # Closed trigger guard loop (front riser + bottom bar anchored cleanly into receiver & grip!)
    p.append(fc.add_box("Grip", (0, 0.145, -0.068), (0.036, 0.048, 0.118), "GripRubber", rot=(radians(20), 0, 0), bevel=0.006))
    p.append(fc.add_box("GuardBottom", (0, 0.075, -0.042), (0.020, 0.090, 0.008), "PolymerDark", bevel=0.0015))
    p.append(fc.add_box("GuardFront", (0, 0.032, -0.022), (0.020, 0.012, 0.048), "PolymerDark", rot=(radians(-10), 0, 0), bevel=0.0015))
    p.append(fc.add_box("Trigger", (0, 0.078, -0.024), (0.009, 0.012, 0.026), "TacticalOrange", rot=(radians(15), 0, 0), bevel=0.001))
    # Sculpted lofted breacher stock with angled comb
    p.append(fc.add_loft("StockBody", [
        fc.chine_ring(0.16, 0.024, 0.034, 0.028, 0.016, 0.68, 0.0),
        fc.chine_ring(0.28, 0.024, 0.044, 0.062, -0.004, 0.68, 0.0),
    ], "PolymerDark", bevel=0.004))
    p.append(fc.add_box("ButtPad", (0, 0.296, -0.012), (0.048, 0.028, 0.116), "GripRubber", bevel=0.005))
    root = fc.join_group("human_shotgun", p, origin=(0.0, 0.0, 0.0))
    return fc.export_asset(
        "human_shotgun", root, [],
        views=[("right", 90, 8, 3.05), ("three_quarter", 44, 16, 3.15), ("front", 10, 10, 3.25), ("back", 168, 12, 3.10)],
        add_floor=False,
        extra_meta={"category": "weapon", "faction": "human", "style_tag": "Human Kinetic"},
    )


def build_human_railgun():
    """Precision twin-rail electromagnetic marksman rifle (~1.05 m, closed guard & anchored bipod)."""
    fc.clear_scene()
    p = [
        fc.add_loft("Receiver", [
            fc.chine_ring(-0.10, 0.034, 0.046, 0.038, 0.016, 0.72, 0.0),
            fc.chine_ring(0.24,  0.036, 0.048, 0.036, 0.016, 0.72, 0.0),
        ], "CeramicPearl", bevel=0.004),
        fc.add_box("ReceiverLower", (0, 0.08, -0.012), (0.056, 0.34, 0.036), "ObsidianArmor", bevel=0.003),
        fc.add_box("Grip", (0, 0.21, -0.072), (0.034, 0.048, 0.122), "GripRubber", rot=(radians(18), 0, 0), bevel=0.005),
        # Closed trigger guard loop
        fc.add_box("GuardBottom", (0, 0.132, -0.048), (0.020, 0.094, 0.008), "PolymerDark", bevel=0.0015),
        fc.add_box("GuardFront", (0, 0.088, -0.028), (0.020, 0.012, 0.048), "PolymerDark", rot=(radians(-8), 0, 0), bevel=0.0015),
        fc.add_box("Trigger", (0, 0.138, -0.030), (0.008, 0.012, 0.026), "IonCyan", rot=(radians(14), 0, 0), bevel=0.001),
        fc.add_box("RailTop", (0, -0.34, 0.042), (0.028, 0.56, 0.018), "SteelBarrel", bevel=0.002),
        fc.add_box("RailBot", (0, -0.34, -0.004), (0.028, 0.56, 0.018), "SteelBarrel", bevel=0.002),
        fc.add_box("AccelCore", (0, -0.33, 0.019), (0.012, 0.52, 0.018), "IonCyan", bevel=0.001),
    ]
    for i in range(6):
        p.append(fc.add_box(f"CoilCollar_{i}", (0, -0.14 - i * 0.076, 0.019), (0.056, 0.022, 0.074), "CopperCoil", bevel=0.002))
    # Recessed dorsal capacitor bar
    p.append(fc.add_box("CapTray", (0, 0.125, 0.062), (0.036, 0.156, 0.008), "ObsidianArmor", bevel=0.001))
    for i in range(4):
        p.append(fc.add_box(f"CapBar_{i}", (0, 0.18 - i * 0.036, 0.066), (0.026, 0.022, 0.005), "IonCyan", bevel=0.001))
    # Detailed scoped optic with beveled mount rings
    p.append(fc.add_box("ScopeRail", (0, 0.04, 0.068), (0.030, 0.20, 0.010), "SteelBarrel", bevel=0.001))
    p.append(fc.add_box("ScopeMountF", (0, -0.02, 0.082), (0.028, 0.022, 0.026), "GunmetalPlate", bevel=0.002))
    p.append(fc.add_box("ScopeMountR", (0, 0.10, 0.082), (0.028, 0.022, 0.026), "GunmetalPlate", bevel=0.002))
    p.append(fc.add_cyl("ScopeTube", (0, 0.04, 0.104), 0.018, 0.24, "ObsidianArmor", rot=(radians(90), 0, 0), verts=22))
    p.append(fc.add_cyl("ScopeBell", (0, -0.07, 0.104), 0.026, 0.06, "GunmetalPlate", rot=(radians(90), 0, 0), verts=24))
    p.append(fc.add_cyl("ScopeLens", (0, -0.10, 0.104), 0.022, 0.008, "OpticGlass", rot=(radians(90), 0, 0), verts=22))
    # Battery mag, contoured skeleton stock, AND solid BipodMount holding folded bipod legs cleanly
    p.append(fc.add_box("CapMag", (0, -0.04, -0.056), (0.042, 0.088, 0.080), "SlateGraphite", bevel=0.003))
    p.append(fc.add_box("StockUpper", (0, 0.34, 0.032), (0.038, 0.20, 0.028), "SlateGraphite", bevel=0.003))
    p.append(fc.add_box("StockLower", (0, 0.34, -0.014), (0.028, 0.20, 0.020), "PolymerDark", bevel=0.002))
    p.append(fc.add_box("StockBrace", (0, 0.36, 0.008), (0.024, 0.024, 0.048), "BrushedTi", bevel=0.002))
    p.append(fc.add_box("ButtPad", (0, 0.44, 0.006), (0.044, 0.026, 0.116), "GripRubber", bevel=0.004))
    p.append(fc.add_box("BipodMount", (0, -0.16, -0.022), (0.062, 0.056, 0.026), "GunmetalPlate", bevel=0.003))
    for side in (-1, 1):
        p.append(fc.add_cyl(f"Bipod_{side}", (side * 0.026, -0.25, -0.026), 0.007, 0.18, "BrushedTi", rot=(radians(90), 0, 0), verts=12))
    root = fc.join_group("human_railgun", p, origin=(0.0, 0.0, 0.0))
    return fc.export_asset(
        "human_railgun", root, [],
        views=[("right", 90, 8, 3.05), ("three_quarter", 44, 16, 3.15), ("front", 10, 10, 3.30), ("back", 168, 12, 3.10)],
        add_floor=False,
        extra_meta={"category": "weapon", "faction": "human", "style_tag": "Human EM Rail"},
    )


def build_human_smg():
    """Sleek zero-G boarding PDW (~0.52 m, closed guard, hollow reflex optic & chamfered body)."""
    fc.clear_scene()
    p = [
        fc.add_loft("Body", [
            fc.chine_ring(-0.14, 0.028, 0.040, 0.030, 0.022, 0.68, 0.0),
            fc.chine_ring(0.13,  0.030, 0.042, 0.032, 0.022, 0.70, 0.0),
        ], "SlateGraphite", bevel=0.004),
        fc.add_box("TopRail", (0, -0.01, 0.066), (0.026, 0.24, 0.009), "SteelBarrel", bevel=0.001),
        fc.add_box("Stripe", (0, 0.05, 0.048), (0.058, 0.042, 0.014), "TacticalOrange", bevel=0.001),
        fc.add_cyl("Suppressor", (0, -0.205, 0.024), 0.020, 0.145, "PolymerDark", rot=(radians(90), 0, 0), verts=22),
        fc.add_cyl("SuppRing", (0, -0.175, 0.024), 0.023, 0.018, "SteelBarrel", rot=(radians(90), 0, 0), verts=22),
        fc.add_cyl("MuzzleTip", (0, -0.278, 0.024), 0.014, 0.014, "BrushedTi", rot=(radians(90), 0, 0), verts=18),
        # Flush recessed laser unit aligned forward
        fc.add_box("LaserBox", (0.034, -0.112, 0.022), (0.018, 0.068, 0.024), "GunmetalPlate", bevel=0.002),
        fc.add_cyl("LaserLens", (0.034, -0.146, 0.022), 0.006, 0.006, "IonCyan", rot=(radians(90), 0, 0), verts=12),
        # Open-window micro-reflex optic (thin corner posts -> visibly hollow from side & 3/4!)
        fc.add_box("MRDSBase", (0, 0.02, 0.075), (0.030, 0.048, 0.010), "ObsidianArmor", bevel=0.001),
        fc.add_box("MRDSPostFL", (-0.013, 0.004, 0.092), (0.005, 0.008, 0.028), "PolymerDark", bevel=0.001),
        fc.add_box("MRDSPostFR", (0.013, 0.004, 0.092), (0.005, 0.008, 0.028), "PolymerDark", bevel=0.001),
        fc.add_box("MRDSPostRL", (-0.013, 0.036, 0.092), (0.005, 0.008, 0.028), "PolymerDark", bevel=0.001),
        fc.add_box("MRDSPostRR", (0.013, 0.036, 0.092), (0.005, 0.008, 0.028), "PolymerDark", bevel=0.001),
        fc.add_box("MRDSTop", (0, 0.02, 0.107), (0.031, 0.040, 0.005), "PolymerDark", bevel=0.001),
        fc.add_box("MRDSLens", (0, 0.02, 0.092), (0.020, 0.003, 0.022), "IonCyan", bevel=0.0005),
        # Angled contoured foregrip, closed trigger guard, stick mag, twin-rail collapsible stock
        fc.add_box("Handstop", (0, -0.118, -0.026), (0.028, 0.034, 0.046), "GripRubber", rot=(radians(-20), 0, 0), bevel=0.004),
        fc.add_box("Grip", (0, 0.088, -0.062), (0.032, 0.044, 0.110), "GripRubber", rot=(radians(18), 0, 0), bevel=0.005),
        fc.add_box("GuardBottom", (0, 0.036, -0.042), (0.018, 0.074, 0.007), "PolymerDark", bevel=0.001),
        fc.add_box("GuardFront", (0, -0.002, -0.024), (0.018, 0.010, 0.042), "PolymerDark", bevel=0.001),
        fc.add_box("StickMag", (0, -0.042, -0.088), (0.026, 0.038, 0.142), "PolymerDark", rot=(radians(-10), 0, 0), bevel=0.003),
        fc.add_box("MagPlate", (0, -0.054, -0.160), (0.030, 0.042, 0.012), "TacticalOrange", rot=(radians(-10), 0, 0), bevel=0.0015),
        fc.add_box("Trigger", (0, 0.036, -0.024), (0.008, 0.011, 0.022), "TacticalOrange", rot=(radians(14), 0, 0), bevel=0.001),
        fc.add_box("StockHinge", (0, 0.142, 0.024), (0.046, 0.032, 0.048), "BrushedTi", bevel=0.003),
        fc.add_box("StockBarTop", (0.018, 0.205, 0.036), (0.012, 0.125, 0.014), "SlateGraphite", bevel=0.002),
        fc.add_box("StockBarBot", (0.018, 0.205, 0.004), (0.012, 0.125, 0.012), "SlateGraphite", bevel=0.002),
        fc.add_box("StockPad", (0.018, 0.264, 0.016), (0.026, 0.018, 0.088), "GripRubber", bevel=0.003),
    ]
    root = fc.join_group("human_smg", p, origin=(0.0, 0.0, 0.0))
    return fc.export_asset(
        "human_smg", root, [],
        views=[("right", 90, 8, 3.05), ("three_quarter", 44, 16, 3.15), ("front", 10, 10, 3.25), ("back", 168, 12, 3.10)],
        add_floor=False,
        extra_meta={"category": "weapon", "faction": "human", "style_tag": "Human CQB PDW"},
    )


def build_human_grenade():
    """Smooth high-segment mag-lock frag/EMP canister (~0.15 m tall, continuous spoon & pin boss)."""
    fc.clear_scene()
    p = [
        fc.add_cyl("MagBase", (0, 0, 0.012), 0.040, 0.024, "CopperCoil", verts=28, bevel=0.002, smooth=True),
        fc.add_cyl("LowerCan", (0, 0, 0.048), 0.043, 0.048, "ObsidianArmor", verts=28, bevel=0.003, smooth=True),
        fc.add_cyl("HazardGroove", (0, 0, 0.050), 0.045, 0.009, "HazardAmber", verts=28, smooth=True),
        fc.add_cyl("ArmedRing", (0, 0, 0.078), 0.044, 0.012, "IonCyan", verts=28, smooth=True),
        fc.add_cyl("UpperCan", (0, 0, 0.102), 0.041, 0.036, "SlateGraphite", verts=28, bevel=0.003, smooth=True),
        fc.add_cyl("FuseHead", (0, 0, 0.128), 0.024, 0.022, "BrushedTi", verts=24, bevel=0.002),
        # Continuous curved stamped safety spoon wrapping cleanly from fuse head down the side
        fc.add_curved_tube("SafetySpoon", [
            ((0.0, 0.0, 0.140), 0.010, 0.004),
            ((0.028, 0.0, 0.136), 0.010, 0.004),
            ((0.048, 0.0, 0.114), 0.010, 0.004),
            ((0.050, 0.0, 0.072), 0.010, 0.004),
            ((0.046, 0.0, 0.050), 0.010, 0.004),
        ], "TacticalOrange", segs=12),
        # Proper cotter-pin boss protruding from side of fuse head holding pull-ring clear!
        fc.add_cyl("PinBoss", (-0.026, -0.006, 0.130), 0.005, 0.020, "BrushedTi", rot=(0, radians(90), 0), verts=12),
        fc.add_torus("PinRing", (-0.046, -0.006, 0.126), 0.016, 0.0028, "BrushedTi", rot=(radians(90), 0, radians(15)), maj_seg=22, min_seg=10),
    ]
    root = fc.join_group("human_grenade", p, origin=(0.0, 0.0, 0.0))
    return fc.export_asset(
        "human_grenade", root, [],
        views=[("three_quarter", 36, 20, 4.35), ("front", 0, 10, 4.35), ("side", 90, 12, 4.35), ("top_three_quarter", 42, 48, 4.45)],
        add_floor=True,
        extra_meta={"category": "weapon", "faction": "human", "style_tag": "Human Tactical"},
    )


def build_ship_autocannon():
    """Twin multi-barrel rotary point-defense ship turret (~2.35 m, rounded ammo drums & hollow muzzles)."""
    fc.clear_scene()
    sc = 1.6
    base_parts = [
        fc.add_cyl("MountFlange", (0, 0, 0.09), 0.68, 0.18, "ObsidianArmor", verts=12, bevel=0.018, smooth=False, pbr_scale=sc),
        fc.add_cyl("MountNeck", (0, 0, 0.24), 0.50, 0.18, "BrushedTi", verts=24),
        fc.add_box("FlangeMark", (0, -0.64, 0.12), (0.34, 0.12, 0.08), "HazardAmber", bevel=0.006),
    ]
    mount_base = fc.join_group("MountBase", base_parts, origin=(0.0, 0.0, 0.0))

    yt_parts = [
        fc.add_box("TurretCore", (0, 0.05, 0.54), (0.76, 0.92, 0.44), "SlateGraphite", bevel=0.028, pbr_scale=sc),
        fc.add_box("TurretCap", (0, 0.10, 0.80), (0.62, 0.72, 0.16), "CeramicPearl", bevel=0.02),
        fc.add_box("OpticPod", (0, -0.34, 0.82), (0.28, 0.28, 0.18), "ObsidianArmor", bevel=0.012),
        fc.add_hollow_nozzle("TrackBezel", (0, -0.46, 0.82), 0.072, 0.078, 0.05, 0.014, "BrushedTi", axis="-Y", verts=18),
        fc.add_cyl("TrackLens", (0, -0.48, 0.82), 0.060, 0.03, "OpticGlass", rot=(radians(90), 0, 0), verts=18),
    ]
    for side in (-1, 1):
        yt_parts.append(fc.add_cyl(f"AmmoDrum_{side}", (side * 0.48, 0.16, 0.52), 0.24, 0.22, "GunmetalPlate", rot=(0, radians(90), 0), verts=32, bevel=0.012))
        yt_parts.append(fc.add_torus(f"DrumRim_{side}", (side * 0.59, 0.16, 0.52), 0.17, 0.022, "TacticalOrange", rot=(0, radians(90), 0), maj_seg=28, min_seg=10))
    yaw_turret = fc.join_group("YawTurret", yt_parts, origin=(0.0, 0.0, 0.33))
    fc.attach(mount_base, yaw_turret)

    ba_parts = []
    for side in (-1, 1):
        cx = side * 0.24
        ba_parts.append(fc.add_box(f"Breech_{side}", (cx, -0.48, 0.54), (0.22, 0.48, 0.22), "ObsidianArmor", bevel=0.012))
        for k in range(3):
            a = radians(k * 120 + 90)
            bx, bz = cx + 0.052 * cos(a), 0.54 + 0.052 * sin(a)
            ba_parts.append(fc.add_hollow_nozzle(f"GatBarrel_{side}_{k}", (bx, -0.64, bz), 0.026, 0.026, 1.05, 0.008, "SteelBarrel", axis="-Y", verts=14))
        for yy in (-0.82, -1.24, -1.58):
            ba_parts.append(fc.add_cyl(f"CoolClamp_{side}_{yy:.2f}", (cx, yy, 0.54), 0.095, 0.08, "GunmetalPlate", rot=(radians(90), 0, 0), verts=18))
    barrels = fc.join_group("BarrelAssembly", ba_parts, origin=(0.0, -0.26, 0.54))
    fc.attach(yaw_turret, barrels)

    return fc.export_asset(
        "ship_autocannon", mount_base, [yaw_turret, barrels],
        views=[("three_quarter", 38, 20, 2.95), ("side", 90, 10, 3.00), ("front", 10, 14, 3.05), ("rear", 148, 20, 3.00)],
        add_floor=True,
        extra_meta={"category": "weapon", "faction": "human", "style_tag": "Human Ship Kinetic"},
    )


def build_ship_rail_turret():
    """Heavy dorsal/ventral EM railgun ship turret (~3.4 m, contoured rear radiator cowling & framed optic)."""
    fc.clear_scene()
    sc = 1.4
    base_parts = [
        fc.add_cyl("MountFlange", (0, 0, 0.11), 0.88, 0.22, "ObsidianArmor", verts=12, bevel=0.02, smooth=False, pbr_scale=sc),
        fc.add_cyl("BearingRing", (0, 0, 0.28), 0.70, 0.16, "BrushedTi", verts=28),
    ]
    mount_base = fc.join_group("MountBase", base_parts, origin=(0.0, 0.0, 0.0))

    yt_parts = [
        fc.add_loft("Cupola", [
            fc.chine_ring(-0.62, 0.78, 0.34, 0.26, 0.64, 0.68, 0.04),
            fc.chine_ring(0.55,  0.88, 0.44, 0.28, 0.68, 0.68, 0.04),
            fc.chine_ring(1.05,  0.66, 0.32, 0.22, 0.66, 0.64, 0.02),
        ], "CeramicPearl", bevel=0.025, pbr_scale=sc),
        fc.add_box("TurretSpine", (0, 0.22, 1.04), (0.58, 1.15, 0.16), "SlateGraphite", bevel=0.015),
        fc.add_box("SensorBlister", (0.58, -0.18, 0.86), (0.28, 0.44, 0.24), "ObsidianArmor", bevel=0.015),
        fc.add_hollow_nozzle("SensorBezel", (0.58, -0.39, 0.86), 0.088, 0.092, 0.06, 0.016, "BrushedTi", axis="-Y", verts=18),
        fc.add_cyl("SensorEye", (0.58, -0.42, 0.86), 0.072, 0.03, "IonCyan", rot=(radians(90), 0, 0), verts=16),
        # Contoured armored rear cooling cowling + dark vent slats
        fc.add_box("HeatCowling", (0, 0.76, 0.96), (0.76, 0.56, 0.28), "SlateGraphite", bevel=0.02),
    ]
    for k in range(3):
        yt_parts.append(fc.add_box(f"HeatFin_{k}", (0, 0.60 + k * 0.16, 1.06), (0.64, 0.06, 0.14), "RadiatorPearl", bevel=0.008))
    yaw_turret = fc.join_group("YawTurret", yt_parts, origin=(0.0, 0.0, 0.36))
    fc.attach(mount_base, yaw_turret)

    ba_parts = [
        fc.add_box("UpperRail", (0, -1.28, 0.78), (0.22, 2.20, 0.14), "SteelBarrel", bevel=0.012),
        fc.add_box("LowerRail", (0, -1.28, 0.50), (0.22, 2.20, 0.14), "SteelBarrel", bevel=0.012),
        fc.add_box("IonTrack", (0, -1.24, 0.64), (0.10, 2.10, 0.10), "IonCyan", bevel=0.006),
    ]
    for i in range(5):
        ba_parts.append(fc.add_box(f"RailCoil_{i}", (0, -0.62 - i * 0.38, 0.64), (0.44, 0.14, 0.48), "CopperCoil", bevel=0.012))
    ba_parts.append(fc.add_box("RailMantlet", (0, -0.42, 0.64), (0.56, 0.48, 0.48), "ObsidianArmor", bevel=0.02))
    barrels = fc.join_group("BarrelAssembly", ba_parts, origin=(0.0, -0.35, 0.64))
    fc.attach(yaw_turret, barrels)

    return fc.export_asset(
        "ship_rail_turret", mount_base, [yaw_turret, barrels],
        views=[("three_quarter", 38, 18, 2.95), ("side", 90, 9, 3.05), ("front", 10, 14, 3.10), ("rear", 150, 18, 3.00)],
        add_floor=True,
        extra_meta={"category": "weapon", "faction": "human", "style_tag": "Human Ship EM"},
    )


def build_ship_missile_pod():
    """6-cell armored micro-torpedo pod (~1.6 m, TRUE hollow tubes w/ recessed warheads & rear blast vents)."""
    fc.clear_scene()
    sc = 1.6
    pylon_parts = [
        fc.add_box("PylonBase", (0, 0, 0.08), (0.56, 0.86, 0.16), "ObsidianArmor", bevel=0.015),
        fc.add_box("PylonNeck", (0, 0, 0.30), (0.30, 0.62, 0.32), "SlateGraphite", bevel=0.015, pbr_scale=sc),
    ]
    mount_pylon = fc.join_group("MountPylon", pylon_parts, origin=(0.0, 0.0, 0.0))

    pod_parts = [
        fc.add_loft("HexHousing", [
            fc.chine_ring(-0.62, 0.56, 0.38, 0.38, 0.84, 0.68, 0.0),
            fc.chine_ring(0.68,  0.56, 0.38, 0.38, 0.84, 0.68, 0.0),
        ], "CeramicPearl", bevel=0.025, pbr_scale=sc),
        fc.add_box("PodSaddle", (0, 0.03, 1.22), (0.72, 1.05, 0.06), "SlateGraphite", bevel=0.012),
        fc.add_box("PodStripe", (0, 0.03, 1.255), (0.56, 0.36, 0.02), "TacticalOrange", bevel=0.004),
        fc.add_box("TargetOptic", (0.58, -0.35, 0.90), (0.16, 0.36, 0.16), "ObsidianArmor", bevel=0.01),
        fc.add_hollow_nozzle("TargetBezel", (0.58, -0.52, 0.90), 0.060, 0.064, 0.04, 0.012, "BrushedTi", axis="-Y", verts=16),
        fc.add_cyl("TargetLens", (0.58, -0.54, 0.90), 0.048, 0.02, "OpticGlass", rot=(radians(90), 0, 0), verts=14),
        # Rear exhaust deflector frame with 6 hollow circular exhaust vents + blast louvers
        fc.add_box("RearFrame", (0, 0.72, 0.84), (1.02, 0.12, 0.68), "SlateGraphite", bevel=0.015),
    ]
    for row, rz in enumerate((0.68, 1.00)):
        for col, rx in enumerate((-0.30, 0.0, 0.30)):
            # Front true hollow tube revealing dark bore + orange-tipped warhead cone
            pod_parts.append(fc.add_hollow_nozzle(f"TubeF_{row}_{col}", (rx, -0.58, rz), 0.115, 0.122, 0.24, 0.022, "ObsidianArmor", axis="-Y", verts=20))
            pod_parts.append(fc.add_cyl(f"BoreBack_{row}_{col}", (rx, -0.60, rz), 0.095, 0.04, "CarbonFrame", rot=(radians(90), 0, 0), verts=16))
            pod_parts.append(fc.add_cone(f"Warhead_{row}_{col}", (rx, -0.71, rz), 0.072, 0.012, 0.19, "TacticalOrange", rot=(radians(-90), 0, 0), verts=16))
            # Rear matching hollow blast-exhaust tube
            pod_parts.append(fc.add_hollow_nozzle(f"TubeR_{row}_{col}", (rx, 0.70, rz), 0.092, 0.108, 0.18, 0.018, "BrushedTi", axis="Y", verts=18))
            pod_parts.append(fc.add_cyl(f"ExhaustCore_{row}_{col}", (rx, 0.74, rz), 0.068, 0.04, "CarbonFrame", rot=(radians(90), 0, 0), verts=14))
    pod_housing = fc.join_group("PodHousing", pod_parts, origin=(0.0, 0.0, 0.46))
    fc.attach(mount_pylon, pod_housing)

    return fc.export_asset(
        "ship_missile_pod", mount_pylon, [pod_housing],
        views=[("three_quarter", 36, 18, 3.65), ("front", 8, 10, 3.65), ("side", 90, 10, 3.65), ("rear", 150, 16, 3.65)],
        add_floor=True,
        extra_meta={"category": "weapon", "faction": "human", "style_tag": "Human Ship Ordnance"},
    )


BUILDERS = {
    "human_shotgun": build_human_shotgun,
    "human_railgun": build_human_railgun,
    "human_smg": build_human_smg,
    "human_grenade": build_human_grenade,
    "ship_autocannon": build_ship_autocannon,
    "ship_rail_turret": build_ship_rail_turret,
    "ship_missile_pod": build_ship_missile_pod,
}


def main():
    targets = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(BUILDERS.keys())
    for aid in targets:
        if aid not in BUILDERS:
            print(f"[HUMAN_WEAPONS] Unknown asset: {aid}", file=sys.stderr)
            sys.exit(1)
        BUILDERS[aid]()


if __name__ == "__main__":
    main()
