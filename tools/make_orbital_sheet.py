"""Build a labeled visual contact sheet PNG (art/orbital_assets_sheet.png) for the 5 orbital assets.

Run from repository root:
    /opt/homebrew/bin/python3 tools/make_orbital_sheet.py
"""
import json
import os
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent

ASSETS = [
    (
        "orbital_gate",
        "Orbital Tutorial Gate",
        [("front", "Front"), ("three_quarter", "3/4"), ("side", "Side"), ("back", "Back")],
        "~14.4 m outer, >=12.0 m clear opening",
    ),
    (
        "range_target",
        "Weapons Range Target",
        [("front", "Front"), ("three_quarter", "3/4"), ("right", "Side"), ("top_three_quarter", "Top 3/4")],
        "~4.8 m span, spin + hit-flash nodes",
    ),
    (
        "nav_buoy",
        "Navigation Beacon Buoy",
        [("front", "Front"), ("three_quarter", "3/4"), ("right", "Side"), ("top_three_quarter", "Top 3/4")],
        "~3.2 m tall, RCS + solar + dish",
    ),
    (
        "bay_door",
        "Launch-Bay Blast Door",
        [("front", "Front"), ("three_quarter", "3/4"), ("side", "Side"), ("back", "Back")],
        "6.0 x 4.2 x 0.45 m, clear viewport",
    ),
    (
        "asterion_exterior",
        "Asterion Exterior Station",
        [("front", "Front"), ("three_quarter", "3/4"), ("side", "Side"), ("back_three_quarter", "Aft 3/4")],
        "~84 m ring, 8 pods, 4 spokes, ~34 m hub",
    ),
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
    pad = 18
    header_h = 88
    row_meta_w = 340
    view_w, view_h = 320, 224
    cols = 4
    row_h = view_h + 26
    total_w = pad + row_meta_w + pad + cols * (view_w + pad)
    total_h = header_h + pad + len(ASSETS) * (row_h + pad)

    bg = (13, 17, 23)
    card_bg = (22, 28, 36)
    border = (52, 66, 82)
    text_main = (232, 238, 246)
    text_sub = (148, 166, 186)
    accent = (238, 108, 42)
    cyan = (94, 226, 244)
    ok_green = (92, 236, 164)

    sheet = Image.new("RGB", (total_w, total_h), bg)
    draw = ImageDraw.Draw(sheet)

    f_title = load_font(32, bold=True)
    f_meta = load_font(16)
    f_name = load_font(20, bold=True)
    f_stat = load_font(14)
    f_view = load_font(13)

    draw.rectangle([0, 0, total_w, header_h], fill=(19, 25, 34))
    draw.rectangle([0, header_h - 4, total_w, header_h], fill=accent)
    draw.text((pad, 16), "ASTERION — EXTERNAL ORBITAL ASSETS CONTACT SHEET", fill=text_main, font=f_title)
    draw.text(
        (pad, 55),
        "Blender 4.5.3 LTS  |  AgX - Punchy  |  256px Micro-PBR  |  Metric Y-up GLB (<600 KB Mobile Budget)  |  Multi-View EEVEE Orbit",
        fill=text_sub,
        font=f_meta,
    )

    for idx, (aid, title, views, desc) in enumerate(ASSETS):
        y = header_h + pad + idx * (row_h + pad)
        draw.rounded_rectangle([pad, y, total_w - pad, y + row_h], radius=10, fill=card_bg, outline=border, width=2)

        audit_p = ROOT / "art" / aid / "audit.json"
        a = json.loads(audit_p.read_text(encoding="utf-8")) if audit_p.exists() else {}
        kb = a.get("glb_kb", 0.0)
        verts = a.get("verts", 0)
        tris = a.get("tris", 0)
        gsize = a.get("godot_size_m", [0, 0, 0])
        nodes = a.get("nodes", [])
        budget_ok = a.get("budget_ok", kb < 600.0)

        tx = pad + 18
        draw.text((tx, y + 18), title, fill=text_main, font=f_name)
        draw.text((tx, y + 48), aid, fill=cyan, font=f_stat)
        kb_col = ok_green if budget_ok else (255, 102, 92)
        draw.text((tx, y + 76), f"GLB: {kb:.1f} KB  ({'PASS' if budget_ok else 'OVER'})", fill=kb_col, font=f_stat)
        draw.text((tx, y + 100), f"Mesh: {verts:,} v / {tris:,} t", fill=text_main, font=f_stat)
        draw.text((tx, y + 124), f"Godot: {gsize[0]:.2f} x {gsize[1]:.2f} x {gsize[2]:.2f} m", fill=text_sub, font=f_stat)
        draw.text((tx, y + 148), f"Nodes: {', '.join(nodes)}", fill=cyan, font=f_stat)
        draw.text((tx, y + 174), desc, fill=text_sub, font=f_stat)
        if "clear_opening_m" in a:
            draw.text((tx, y + 198), f"Clear aperture: {a['clear_opening_m']:.2f} m", fill=ok_green, font=f_stat)
        elif "viewport_opening_m" in a:
            vp = a["viewport_opening_m"]
            draw.text((tx, y + 198), f"Viewport: {vp[0]:.2f} x {vp[1]:.2f} m", fill=ok_green, font=f_stat)
        elif "ring_outer_diameter_m" in a:
            draw.text((tx, y + 198), f"Ring OD: {a['ring_outer_diameter_m']:.1f} m | Pods: {a.get('habitat_pods', 8)}", fill=ok_green, font=f_stat)

        for v_idx, (vname, vlabel) in enumerate(views):
            vx = pad + row_meta_w + pad + v_idx * (view_w + pad)
            vy = y + 10
            draw.rectangle([vx, vy, vx + view_w, vy + view_h], fill=(10, 14, 19), outline=(44, 56, 70), width=1)
            rpath = ROOT / "art" / aid / "renders" / f"{vname}.png"
            if rpath.exists():
                im = Image.open(rpath).convert("RGB")
                im.thumbnail((view_w - 4, view_h - 4), Image.Resampling.LANCZOS)
                ix = vx + (view_w - im.width) // 2
                iy = vy + (view_h - im.height) // 2
                sheet.paste(im, (ix, iy))
            draw.text((vx + 8, vy + view_h - 20), vlabel, fill=(215, 226, 238), font=f_view)

    out = ROOT / "art" / "orbital_assets_sheet.png"
    sheet.save(out, "PNG", optimize=True)
    print(f"SAVED {out} ({sheet.width}x{sheet.height}, {out.stat().st_size / 1024:.1f} KB)")


if __name__ == "__main__":
    main()
