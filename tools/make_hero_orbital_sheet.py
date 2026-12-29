"""Build labeled visual contact sheet PNG (art/hero_orbital_sheet.png) for Wave 2 hero assets + planets.

Run from repository root:
    /opt/homebrew/bin/python3 tools/make_hero_orbital_sheet.py
"""
import json
import os
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent

ASSET_ROWS = [
    (
        "cockpit_interior",
        "Stealth Cockpit Interior",
        [
            ("pilot_pov", "Pilot POV (Godot -Z)"),
            ("three_quarter", "3/4 Interior"),
            ("side_profile", "Side Profile"),
            ("controls_closeup", "MFDs & Controls"),
        ],
        "Aligned to CockpitView (0, 1.38, -0.52)",
    ),
    (
        "asterion_exterior",
        "Asterion Exterior v2",
        [
            ("front", "Front (Bay 01)"),
            ("three_quarter", "3/4 Orbit"),
            ("dock_closeup", "Bay 01 Close-Up"),
            ("back_three_quarter", "Aft 3/4 (Radiators)"),
        ],
        "84 m ring OD, ceramic/Ti/copper foil",
    ),
    (
        "asteroid_cluster",
        "Orbital Asteroid Cluster",
        [
            ("front", "Front"),
            ("three_quarter", "3/4"),
            ("top", "Top Clearance"),
            ("back", "Back"),
        ],
        "5 craggy cratered moonlets (4-12 m)",
    ),
    (
        "comm_satellite",
        "Orbital Comm Satellite",
        [
            ("front", "Front (Dish)"),
            ("three_quarter", "3/4 Orbit"),
            ("side", "Side"),
            ("back_three_quarter", "Aft 3/4"),
        ],
        "~6.0 m span, Kapton foil + parabolic dish",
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


def draw_badge_label(draw: ImageDraw.ImageDraw, x: int, y: int, text: str, font, text_fill=(232, 240, 248)):
    bbox = draw.textbbox((0, 0), text, font=font)
    tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
    draw.rounded_rectangle([x - 4, y - 2, x + tw + 6, y + th + 3], radius=3, fill=(8, 12, 18))
    draw.text((x + 1, y), text, fill=text_fill, font=font)


def main():
    pad = 18
    header_h = 88
    row_meta_w = 356
    view_w, view_h = 320, 224
    cols = 4
    row_h = view_h + 28
    planet_row_h = 266
    total_w = pad + row_meta_w + pad + cols * (view_w + pad)
    total_h = header_h + pad + len(ASSET_ROWS) * (row_h + pad) + planet_row_h + pad

    bg = (11, 15, 21)
    card_bg = (20, 26, 35)
    border = (52, 66, 84)
    text_main = (234, 240, 248)
    text_sub = (150, 168, 190)
    accent = (238, 128, 42)
    cyan = (96, 228, 246)
    ok_green = (92, 236, 164)
    warn_red = (255, 102, 92)

    sheet = Image.new("RGB", (total_w, total_h), bg)
    draw = ImageDraw.Draw(sheet)

    f_title = load_font(31, bold=True)
    f_meta = load_font(15)
    f_name = load_font(20, bold=True)
    f_stat = load_font(13)
    f_view = load_font(12)

    draw.rectangle([0, 0, total_w, header_h], fill=(17, 23, 32))
    draw.rectangle([0, header_h - 4, total_w, header_h], fill=accent)
    draw.text((pad, 16), "ASTERION — WAVE 2 HERO ORBITAL ASSETS & PLANET MAPS", fill=text_main, font=f_title)
    draw.text(
        (pad, 54),
        "Blender 4.5.3 LTS  |  AgX - Punchy  |  256px PBR Micro-Maps  |  Metric Y-up GLBs + Seamless 1024x512 Equirectangular Planet Maps",
        fill=text_sub,
        font=f_meta,
    )

    for idx, (aid, title, views, desc) in enumerate(ASSET_ROWS):
        y = header_h + pad + idx * (row_h + pad)
        draw.rounded_rectangle([pad, y, total_w - pad, y + row_h], radius=10, fill=card_bg, outline=border, width=2)

        audit_p = ROOT / "art" / aid / "audit.json"
        a = json.loads(audit_p.read_text(encoding="utf-8")) if audit_p.exists() else {}
        kb = a.get("glb_kb", 0.0)
        budget = a.get("budget_kb", 600.0)
        verts = a.get("verts", 0)
        tris = a.get("tris", 0)
        gsize = a.get("godot_size_m", [0, 0, 0])
        nodes = a.get("nodes", [])
        budget_ok = a.get("budget_ok", kb < budget)

        tx = pad + 18
        draw.text((tx, y + 16), title, fill=text_main, font=f_name)
        draw.text((tx, y + 46), aid, fill=cyan, font=f_stat)
        draw.text((tx, y + 72), f"GLB: {kb:.1f} / {budget:.0f} KB  ({'PASS' if budget_ok else 'OVER'})", fill=ok_green if budget_ok else warn_red, font=f_stat)
        draw.text((tx, y + 96), f"Mesh: {verts:,} v / {tris:,} t  |  Mats: {a.get('materials', 0)}", fill=text_main, font=f_stat)
        draw.text((tx, y + 120), f"Godot: {gsize[0]:.2f} x {gsize[1]:.2f} x {gsize[2]:.2f} m", fill=text_sub, font=f_stat)

        # Wrap node names cleanly inside metadata column width.
        lines = []
        cur = "Nodes: "
        for ni, nm in enumerate(nodes):
            piece = nm + (", " if ni < len(nodes) - 1 else "")
            if len(cur) + len(piece) > 39 and cur.strip() != "Nodes:":
                lines.append(cur.rstrip())
                cur = "       " + piece
            else:
                cur += piece
        lines.append(cur.rstrip())
        ny = y + 142
        for ln in lines[:3]:
            draw.text((tx, ny), ln, fill=cyan, font=f_stat)
            ny += 16
        desc_y = ny + 5

        draw.text((tx, desc_y), desc, fill=text_sub, font=f_stat)
        if "ring_outer_diameter_m" in a:
            draw.text((tx, desc_y + 24), f"Ring OD: {a['ring_outer_diameter_m']:.1f} m  |  v{a.get('version', 2)}", fill=ok_green, font=f_stat)
        elif "asteroid_spans_m" in a:
            vals = list(a["asteroid_spans_m"].values())
            draw.text((tx, desc_y + 24), f"Spans: {min(vals):.1f} - {max(vals):.1f} m", fill=ok_green, font=f_stat)

        for v_idx, (vname, vlabel) in enumerate(views):
            vx = pad + row_meta_w + pad + v_idx * (view_w + pad)
            vy = y + 12
            draw.rectangle([vx, vy, vx + view_w, vy + view_h], fill=(9, 13, 18), outline=(44, 56, 70), width=1)
            rpath = ROOT / "art" / aid / "renders" / f"{vname}.png"
            if rpath.exists():
                im = Image.open(rpath).convert("RGB")
                im.thumbnail((view_w - 4, view_h - 4), Image.Resampling.LANCZOS)
                sheet.paste(im, (vx + (view_w - im.width) // 2, vy + (view_h - im.height) // 2))
            draw_badge_label(draw, vx + 8, vy + view_h - 21, vlabel, f_view, (224, 234, 246))

    # ---- Planet textures + sphere terminator previews row ----
    py = header_h + pad + len(ASSET_ROWS) * (row_h + pad)
    draw.rounded_rectangle([pad, py, total_w - pad, py + planet_row_h], radius=10, fill=card_bg, outline=border, width=2)
    pa_p = ROOT / "art" / "planets" / "audit.json"
    pa = json.loads(pa_p.read_text(encoding="utf-8")) if pa_p.exists() else {}
    maps = pa.get("maps", [])

    tx = pad + 18
    draw.text((tx, py + 16), "Earth & Moon Textures", fill=text_main, font=f_name)
    draw.text((tx, py + 46), "art/planets/ (1024x512 seamless)", fill=cyan, font=f_stat)
    my = py + 72
    for m in maps:
        col = ok_green if m.get("budget_ok", True) else warn_red
        draw.text((tx, my), f"{m['file']:18s} {m['kb']:5.1f} KB", fill=col, font=f_stat)
        my += 21
    draw.text((tx, my + 8), "Budget: < 350 KB each  |  3D sphere fBm", fill=text_sub, font=f_stat)
    draw.text((tx, my + 28), "Zero polar pinch & seam-free", fill=ok_green if pa.get("all_ok", False) else warn_red, font=f_stat)

    # Right panel: 5 equirectangular strips (3x top, 2x bottom) + 2 rendered sphere previews!
    px0 = pad + row_meta_w + pad
    area_w = total_w - pad - px0 - 12
    map_w, map_h = 248, 114
    preview_sz = 198
    gap = 12

    strip_items = [
        ("earth_albedo.jpg", "earth_albedo.jpg", 0, 0),
        ("earth_clouds.png", "earth_clouds.png (alpha)", 1, 0),
        ("earth_night.jpg", "earth_night.jpg", 2, 0),
        ("moon_albedo.jpg", "moon_albedo.jpg", 0, 1),
        ("moon_bump.jpg", "moon_bump.jpg", 1, 1),
    ]
    for fname, lbl, ci, ri in strip_items:
        x = px0 + ci * (map_w + gap)
        y = py + 12 + ri * (map_h + 14)
        draw.rectangle([x, y, x + map_w, y + map_h], fill=(8, 18, 34), outline=(44, 56, 70), width=1)
        fp = ROOT / "art" / "planets" / fname
        if fp.exists():
            im = Image.open(fp)
            if im.mode == "RGBA":
                bg_tile = Image.new("RGB", im.size, (10, 26, 56))
                bg_tile.paste(im, mask=im.split()[3])
                im = bg_tile
            else:
                im = im.convert("RGB")
            im = im.resize((map_w - 2, map_h - 2), Image.Resampling.LANCZOS)
            sheet.paste(im, (x + 1, y + 1))
        draw_badge_label(draw, x + 7, y + map_h - 20, lbl, f_view, (234, 242, 250))

    # Sphere previews stacked on far right column (or side-by-side inside lower-right).
    p_x_earth = px0 + 3 * (map_w + gap) + 8
    p_x_moon = p_x_earth + preview_sz + 18
    for label, fname, sx in [("Earth Preview", "earth_preview.png", p_x_earth), ("Moon Preview", "moon_preview.png", p_x_moon)]:
        sy = py + 24
        sz_use = min(preview_sz, total_w - pad - sx - 12)
        if sz_use < 100:
            # Fallback smaller side-by-side
            sz_use = 122
        draw.rectangle([sx, sy, sx + sz_use, sy + sz_use], fill=(4, 7, 12), outline=(48, 62, 78), width=1)
        fp = ROOT / "art" / "planets" / fname
        if fp.exists():
            im = Image.open(fp).convert("RGB").resize((sz_use - 2, sz_use - 2), Image.Resampling.LANCZOS)
            sheet.paste(im, (sx + 1, sy + 1))
        draw.text((sx + 6, sy + sz_use + 6), label, fill=cyan, font=f_stat)

    out = ROOT / "art" / "hero_orbital_sheet.png"
    sheet.save(out, "PNG", optimize=True)
    print(f"SAVED {out} ({sheet.width}x{sheet.height}, {out.stat().st_size / 1024:.1f} KB)")


if __name__ == "__main__":
    main()
