"""Build a labeled visual contact sheet PNG (art/asset_sheet.png) of all generated Asterion 3D assets.

Run from repository root:
    /opt/homebrew/bin/python3 tools/make_asset_sheet.py
"""
import json
import math
import os
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent

ITEMS = [
    ("shuttle",          "art/shuttle/renders/three_quarter_front.png", "Shuttle (0.8.7/8)",     "Hull, Canopy, DockingHatch"),
    ("mpfb_anya",        "art/mpfb_anya/renders/three_quarter.png",     "MPFB2 Anya v2 (proto)", "53-bone, outfit+shoes, 4 anims"),
    ("pip_v2",           "art/pip_v2/renders/three_quarter.png",        "Pip v2 (lookdev)",      "21 joints, micro-PBR maps"),
    ("rifle",            "art/rifle/renders/three_quarter.png",         "Rifle (slot 0)",        "Orbital Carbine"),
    ("pistol",           "art/pistol/renders/three_quarter.png",        "Pistol (slot 1)",       "MRDS, comp, laser"),
    ("mag_tool",         "art/mag_tool/renders/three_quarter.png",      "Mag-Tool (slot 2)",     "Zero-G tether emitter"),
    ("breach_attacker",  "art/breach_attacker/renders/three_quarter.png","Breach Attacker",      "Split PlasmaEye node"),
    ("drill_drone",      "art/drill_drone/renders/three_quarter.png",   "Drill Drone",           "Dual-ducted cargo drone"),
    ("corridor_bay",     "art/corridor_bay/renders/interior_34.png",    "Corridor Bay (4m)",     "Modular 4.0x3.6x3.2m"),
    ("airlock_door",     "art/airlock_door/renders/three_quarter.png",  "Airlock Door (4m)",     "DoorLeaf_L / DoorLeaf_R"),
    ("supply_cabinet",   "art/supply_cabinet/renders/three_quarter.png","Supply Cabinet",        "0.8.3 med & ammo"),
    ("ammo_pack_rifle",  "art/ammo_pack_rifle/renders/three_quarter.png","Ammo Pack: Rifle",     "0.8.3 amber band"),
    ("ammo_pack_pistol", "art/ammo_pack_pistol/renders/three_quarter.png","Ammo Pack: Pistol",   "0.8.3 cyan band"),
    ("medkit_pack",      "art/medkit_pack/renders/three_quarter.png",   "Medkit Pack",           "0.8.3 mint band + cross"),
    ("lab_bench",        "art/lab_bench/renders/three_quarter.png",     "Lab Bench (0.8.5)",     "2.4m, vials, pad"),
    ("containment_pod",  "art/containment_pod/renders/three_quarter.png","Containment Pod",      "0.8.5 glass cylinder"),
    ("breaker_panel",    "art/breaker_panel/renders/three_quarter.png", "Breaker Panel (0.8.6)", "Flush Y=0, StatusStrip"),
    ("gravity_console",  "art/gravity_console/renders/three_quarter.png","Gravity Console",      "0.8.6 StatusStrip"),
    ("mpfb_test",        "art/mpfb_test/renders/three_quarter.png",     "MPFB2 Rigify (early)",  "181 def bones"),
    ("mpfb_anim",        "art/mpfb_anim/wave_contact_sheet.png",        "MPFB2 Anim (early)",    "Idle + Wave"),
]

def load_font(size, bold=False):
    candidates = [
        "/System/Library/Fonts/SFNSMono.ttf",
        "/System/Library/Fonts/Menlo.ttc",
        "/System/Library/Fonts/Supplemental/Arial Bold.ttf" if bold else "/System/Library/Fonts/Supplemental/Arial.ttf",
        "/System/Library/Fonts/Helvetica.ttc",
    ]
    for c in candidates:
        if os.path.exists(c):
            try:
                return ImageFont.truetype(c, size)
            except Exception:
                pass
    return ImageFont.load_default()

def main():
    items = [it for it in ITEMS if (ROOT / it[1]).exists()]
    cols = 4
    rows = math.ceil(len(items) / cols)
    card_w, card_h = 440, 360
    img_h = 266
    pad = 20
    header_h = 92

    w = pad + cols * (card_w + pad)
    h = header_h + pad + rows * (card_h + pad)

    bg = (17, 21, 27)
    card_bg = (28, 34, 43)
    border = (58, 70, 86)
    text_main = (232, 238, 245)
    text_sub = (148, 165, 184)
    accent = (236, 105, 42)
    cyan = (96, 224, 240)

    sheet = Image.new("RGB", (w, h), bg)
    draw = ImageDraw.Draw(sheet)

    f_title = load_font(34, bold=True)
    f_meta = load_font(17)
    f_card = load_font(20, bold=True)
    f_small = load_font(15)

    draw.rectangle([0, 0, w, header_h], fill=(22, 27, 35))
    draw.rectangle([0, header_h - 4, w, header_h], fill=accent)
    draw.text((pad, 18), "ASTERION — 3D ASSET SHEET", fill=text_main, font=f_title)
    draw.text((pad, 58), f"{len(items)} generated assets  |  Blender 4.5.3 LTS + MPFB2  |  Metric Y-up glTF  |  Floor Y=0, Front -Y -> +Z", fill=text_sub, font=f_meta)

    for idx, (aid, rpath, title, note) in enumerate(items):
        row = idx // cols
        col = idx % cols
        x = pad + col * (card_w + pad)
        y = header_h + pad + row * (card_h + pad)

        draw.rounded_rectangle([x, y, x + card_w, y + card_h], radius=10, fill=card_bg, outline=border, width=2)

        im = Image.open(ROOT / rpath).convert("RGB")
        box_w, box_h = card_w - 14, img_h - 14
        im.thumbnail((box_w, box_h), Image.Resampling.LANCZOS)
        ix = x + (card_w - im.width) // 2
        iy = y + 7 + (box_h - im.height) // 2
        sheet.paste(im, (ix, iy))

        stats_line = ""
        audit_p = ROOT / "art" / aid / "audit.json"
        if audit_p.exists():
            try:
                a = json.loads(audit_p.read_text(encoding="utf-8"))
                kb = a.get("glb_kb", 0)
                tris = a.get("tris", 0)
                stats_line = f"{kb:.1f} KB  |  {tris:,} tris"
            except Exception:
                pass
        else:
            glb_p = ROOT / "art" / aid / f"{aid}.glb"
            if glb_p.exists():
                stats_line = f"{glb_p.stat().st_size/1024.0:.1f} KB"

        ty = y + img_h + 8
        draw.line([x + 12, ty - 4, x + card_w - 12, ty - 4], fill=border, width=1)
        draw.text((x + 14, ty), title, fill=text_main, font=f_card)
        if stats_line:
            draw.text((x + 14, ty + 27), stats_line, fill=cyan, font=f_small)
        draw.text((x + 14, ty + 48), note, fill=text_sub, font=f_small)

    out = ROOT / "art" / "asset_sheet.png"
    sheet.save(out, "PNG", optimize=True)
    print(f"SAVED {out} ({sheet.width}x{sheet.height}, {out.stat().st_size/1024:.1f} KB, {len(items)} assets)")

if __name__ == "__main__":
    main()
