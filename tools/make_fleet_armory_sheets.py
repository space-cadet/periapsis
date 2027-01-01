"""Build labeled contact sheets for the Periapsis/Asterion Spacecraft & Weaponry catalog:
    1. art/spacecraft_fleet_sheet.png   (8 new human & alien craft + shuttle reference)
    2. art/weaponry_armory_sheet.png    (14 new human & alien handheld + ship-mounted weapons)

Run from repository root:
    /opt/homebrew/bin/python3 tools/make_fleet_armory_sheets.py
"""
import json
import math
import os
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
ART = ROOT / "art"

SPACECRAFT = [
    ("human_interceptor", "art/human_interceptor/renders/three_quarter.png", "art/human_interceptor/renders/side.png", "Human Interceptor", "Escort Fighter"),
    ("human_freighter",   "art/human_freighter/renders/three_quarter.png",   "art/human_freighter/renders/rear.png", "Human Freighter",   "Utility Cargo Tug"),
    ("human_corvette",    "art/human_corvette/renders/three_quarter.png",    "art/human_corvette/renders/side.png",  "Human Corvette",    "Expedition Vessel"),
    ("human_recon_drone", "art/human_recon_drone/renders/three_quarter.png", "art/human_recon_drone/renders/side.png", "Human Recon Drone", "Orbital Sensor Probe"),
    ("shuttle",           "art/shuttle/renders/three_quarter_front.png",     "art/shuttle/renders/rear_engines.png", "Shuttle (Ref)",     "Existing Bay 01 Craft"),
    ("alien_dart",        "art/alien_dart/renders/three_quarter.png",        "art/alien_dart/renders/side.png",      "Alien Dart",        "Hybrid Bio-Crystal"),
    ("alien_weaver",      "art/alien_weaver/renders/three_quarter.png",      "art/alien_weaver/renders/front_low.png","Alien Weaver",     "Pure Chitin Dropship"),
    ("alien_monolith",    "art/alien_monolith/renders/three_quarter.png",    "art/alien_monolith/renders/front.png", "Alien Monolith",    "Geometric Relic"),
    ("alien_sentinel_pod","art/alien_sentinel_pod/renders/three_quarter.png","art/alien_sentinel_pod/renders/front.png","Alien Sentinel Pod","Relic-Organic Sentry"),
]

WEAPONS = [
    ("human_shotgun",        "art/human_shotgun/renders/three_quarter.png",        "art/human_shotgun/renders/right.png", "Human Shotgun",        "Handheld Kinetic"),
    ("human_railgun",        "art/human_railgun/renders/three_quarter.png",        "art/human_railgun/renders/right.png", "Human Railgun",        "Handheld EM Marksman"),
    ("human_smg",            "art/human_smg/renders/three_quarter.png",            "art/human_smg/renders/right.png",     "Human SMG",            "Handheld CQB PDW"),
    ("human_grenade",        "art/human_grenade/renders/three_quarter.png",        "art/human_grenade/renders/front.png", "Human Grenade",        "Mag-Lock Canister"),
    ("ship_autocannon",      "art/ship_autocannon/renders/three_quarter.png",      "art/ship_autocannon/renders/side.png","Ship Autocannon",      "Human PDW Turret"),
    ("ship_rail_turret",     "art/ship_rail_turret/renders/three_quarter.png",     "art/ship_rail_turret/renders/side.png","Ship Rail Turret",    "Human EM Turret"),
    ("ship_missile_pod",     "art/ship_missile_pod/renders/three_quarter.png",     "art/ship_missile_pod/renders/front.png","Ship Missile Pod",   "Human 6-Cell Ordnance"),
    ("alien_shard_carbine",  "art/alien_shard_carbine/renders/three_quarter.png",  "art/alien_shard_carbine/renders/right.png","Alien Shard Carbine","Hybrid Bio-Crystal"),
    ("alien_plasma_pistol",  "art/alien_plasma_pistol/renders/three_quarter.png",  "art/alien_plasma_pistol/renders/right.png","Alien Plasma Pistol","Pure Chitin Sidearm"),
    ("alien_arc_lance",      "art/alien_arc_lance/renders/three_quarter.png",      "art/alien_arc_lance/renders/right.png", "Alien Arc Lance",    "Hybrid Heavy Beam"),
    ("alien_void_blade",     "art/alien_void_blade/renders/three_quarter.png",     "art/alien_void_blade/renders/right.png", "Alien Void Blade",  "Hybrid Melee Scythe"),
    ("alien_singularity_orb","art/alien_singularity_orb/renders/three_quarter.png","art/alien_singularity_orb/renders/front.png","Alien Singularity Orb","Geometric Relic"),
    ("alien_beam_emitter",   "art/alien_beam_emitter/renders/three_quarter.png",   "art/alien_beam_emitter/renders/side.png","Alien Beam Emitter","Relic Torsion Spire"),
    ("alien_plasma_mortar",  "art/alien_plasma_mortar/renders/three_quarter.png",  "art/alien_plasma_mortar/renders/side.png","Alien Plasma Mortar","Chitin Ship Cannon"),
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


def read_audit(aid: str) -> dict:
    p = ART / aid / "audit.json"
    if p.exists():
        try:
            return json.loads(p.read_text(encoding="utf-8"))
        except Exception:
            pass
    return {}


def build_sheet(out_path: Path, title: str, subtitle: str, items: list, cols: int = 3):
    present = [it for it in items if (ROOT / it[1]).exists()]
    rows = math.ceil(len(present) / cols) if present else 1
    card_w, card_h = 560, 390
    img_h = 278
    pad = 20
    header_h = 88

    w = pad + cols * (card_w + pad)
    h = header_h + pad + rows * (card_h + pad)
    sheet = Image.new("RGB", (w, h), (13, 17, 23))
    draw = ImageDraw.Draw(sheet)

    f_title = load_font(30, bold=True)
    f_sub = load_font(16)
    f_card = load_font(20, bold=True)
    f_meta = load_font(13)

    draw.rectangle([0, 0, w, header_h], fill=(20, 26, 35))
    draw.rectangle([0, header_h - 4, w, header_h], fill=(232, 108, 42))
    draw.text((pad, 16), title, fill=(235, 241, 248), font=f_title)
    draw.text((pad, 54), subtitle, fill=(148, 170, 194), font=f_sub)

    for idx, (aid, p1, p2, label, note) in enumerate(present):
        r, c = divmod(idx, cols)
        x = pad + c * (card_w + pad)
        y = header_h + pad + r * (card_h + pad)
        audit = read_audit(aid)
        faction = audit.get("faction", "human" if not aid.startswith("alien") else "alien")
        accent = (82, 212, 244) if faction == "human" else (210, 118, 255)
        draw.rounded_rectangle([x, y, x + card_w, y + card_h], radius=10, fill=(24, 30, 39), outline=(56, 68, 86), width=2)

        # Dual views: large 3/4 on left + smaller profile/alternate inset on right
        w1 = int(card_w * 0.62) - 10
        w2 = card_w - w1 - 24
        for vx, vw, vp in ((x + 8, w1, p1), (x + 16 + w1, w2, p2)):
            fp = ROOT / vp
            if fp.exists():
                im = Image.open(fp).convert("RGB")
                im.thumbnail((vw, img_h - 14), Image.Resampling.LANCZOS)
                ix = vx + (vw - im.width) // 2
                iy = y + 7 + (img_h - 14 - im.height) // 2
                sheet.paste(im, (ix, iy))
                draw.rectangle([vx, y + 7, vx + vw, y + img_h - 7], outline=(42, 52, 66), width=1)

        ty = y + img_h + 6
        draw.line([x + 10, ty - 3, x + card_w - 10, ty - 3], fill=(54, 66, 82), width=1)
        style_tag = audit.get("style_tag", note)
        draw.text((x + 12, ty), label, fill=(235, 241, 248), font=f_card)
        draw.text((x + card_w - 190, ty + 4), style_tag, fill=accent, font=f_meta)

        kb = audit.get("glb_kb", 0.0)
        tris = audit.get("tris", 0)
        gs = audit.get("godot_size_m", audit.get("size_m", [0, 0, 0]))
        nodes = audit.get("nodes", [])
        dim_str = f"{gs[0]:.2f}x{gs[1]:.2f}x{gs[2]:.2f}m" if len(gs) == 3 else ""
        draw.text((x + 12, ty + 28), f"{kb:.1f} KB  |  {tris:,} tris  |  {dim_str}", fill=(120, 224, 244), font=f_meta)
        node_str = ", ".join(nodes[:4]) + ("..." if len(nodes) > 4 else "")
        if len(node_str) > 56:
            node_str = node_str[:53] + "..."
        draw.text((x + 12, ty + 48), f"Nodes: {node_str}" if node_str else note, fill=(154, 168, 186), font=f_meta)

    sheet.save(out_path, "PNG", optimize=True)
    print(f"[SHEET] Saved {out_path} ({sheet.width}x{sheet.height}, {out_path.stat().st_size/1024:.1f} KB, {len(present)} cards)")


def main():
    build_sheet(
        ART / "spacecraft_fleet_sheet.png",
        "ASTERION — SPACECRAFT FLEET CATALOG (HUMAN & ALIEN)",
        "8 new articulated spacecraft + Shuttle reference  |  Blender 4.5.3 LTS EEVEE Next  |  AgX Punchy Lookdev",
        SPACECRAFT,
        cols=3,
    )
    build_sheet(
        ART / "weaponry_armory_sheet.png",
        "ASTERION — WEAPONRY ARMORY CATALOG (HUMAN & ALIEN)",
        "14 new handheld & ship-mounted weapons  |  -Y forward muzzle/blade  |  z=0 ship turret flanges",
        WEAPONS,
        cols=3,
    )


if __name__ == "__main__":
    main()
