"""Assemble art/hero_v3_sheet.png contact sheet from Phase B audit renders and metrics.

Run from repository root:
    /opt/homebrew/bin/python3 tools/build_hero_v3_sheet.py
"""
from __future__ import annotations

import json
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = Path(__file__).resolve().parent.parent
ART = REPO_ROOT / "art"
OUT = ART / "hero_v3_sheet.png"

CELL_W, CELL_H = 540, 380
PAD = 18
HEADER_H = 74
LABEL_H = 38


def _load_font(size: int):
    for p in (
        "/System/Library/Fonts/SFNS.ttf",
        "/System/Library/Fonts/Helvetica.ttc",
        "/Library/Fonts/Arial.ttf",
    ):
        try:
            return ImageFont.truetype(p, size)
        except Exception:
            continue
    return ImageFont.load_default()


def _fit_tile(path: Path, tw: int, th: int) -> Image.Image:
    im = Image.open(path).convert("RGB")
    im.thumbnail((tw, th), Image.Resampling.LANCZOS)
    canvas = Image.new("RGB", (tw, th), (12, 16, 24))
    ox = (tw - im.width) // 2
    oy = (th - im.height) // 2
    canvas.paste(im, (ox, oy))
    return canvas


def _read_json(p: Path) -> dict:
    return json.loads(p.read_text(encoding="utf-8")) if p.exists() else {}


def main():
    f_title = _load_font(26)
    f_sub = _load_font(15)
    f_label = _load_font(14)

    ext = _read_json(ART / "asterion_exterior" / "audit.json")
    sat = _read_json(ART / "comm_satellite" / "audit.json")
    gate = _read_json(ART / "orbital_gate" / "audit.json")
    col = _read_json(ART / "hangar_collar" / "audit.json")
    pl = _read_json(ART / "planets" / "audit.json")
    trim = _read_json(ART / "_textures" / "orbital_hull_audit.json")

    pl_total = sum(m["kb"] for m in pl.get("maps", []))
    trim_total = sum(v["kb"] for v in trim.get("files", {}).values())

    tiles = [
        (ART / "asterion_exterior/renders/three_quarter.png", f"asterion_exterior v3 (3/4)  |  {ext.get('tris', 0):,} tris  |  {ext.get('glb_kb', 0)} KB"),
        (ART / "asterion_exterior/renders/dock_closeup.png",  f"asterion_exterior v3 (Bay 01 gantry close-up)  |  84 m ring"),
        (ART / "asterion_exterior/renders/front.png",         f"asterion_exterior v3 (front)  |  StationHub + StationRing"),
        (ART / "comm_satellite/renders/three_quarter.png",    f"comm_satellite v2 (3/4)  |  {sat.get('tris', 0):,} tris  |  {sat.get('glb_kb', 0)} KB"),
        (ART / "comm_satellite/renders/front.png",            f"comm_satellite v2 (front)  |  6.0 m span  |  Dish + StatusBeacon"),
        (ART / "orbital_gate/renders/three_quarter.png",      f"orbital_gate v2 (3/4)  |  {gate.get('tris', 0):,} tris  |  {gate.get('glb_kb', 0)} KB"),
        (ART / "orbital_gate/renders/front.png",              f"orbital_gate v2 (front)  |  clear={gate.get('clear_opening_m', 0)} m"),
        (ART / "hangar_collar/renders/three_quarter.png",     f"hangar_collar (3/4)  |  {col.get('tris', 0):,} tris  |  {col.get('glb_kb', 0)} KB"),
        (ART / "hangar_collar/renders/front.png",             f"hangar_collar (front)  |  aperture={col.get('clear_aperture_width_m', 0)}x{col.get('clear_aperture_height_m', 0)} m"),
        (ART / "planets/earth_preview.png",                   f"Earth 2K (albedo+clouds+night)  |  pack={pl_total:.1f} KB"),
        (ART / "planets/moon_preview.png",                    f"Moon 2K (albedo+bump)  |  zero seam RMS"),
        (ART / "_textures/orbital_hull_albedo.jpg",           f"Shared 1K Hull Trim (albedo)  |  {trim_total:.1f} KB total"),
    ]

    cols, rows = 3, 4
    w = PAD + cols * (CELL_W + PAD)
    h = HEADER_H + PAD + rows * (CELL_H + LABEL_H + PAD)
    sheet = Image.new("RGB", (w, h), (9, 13, 20))
    draw = ImageDraw.Draw(sheet)

    draw.text((PAD, 14), "ASTERION — PHASE B HERO ORBITAL ASSETS v3 CONTACT SHEET", fill=(230, 240, 250), font=f_title)
    draw.text(
        (PAD, 46),
        f"Blender 4.5.3 LTS EEVEE Next  |  2K Seamless Planets ({pl_total:.0f} KB)  |  1K Hull Trim ({trim_total:.0f} KB)  |  4 Hero Orbital GLBs",
        fill=(140, 175, 205),
        font=f_sub,
    )

    for idx, (img_path, label) in enumerate(tiles):
        r, c = divmod(idx, cols)
        x = PAD + c * (CELL_W + PAD)
        y = HEADER_H + PAD + r * (CELL_H + LABEL_H + PAD)
        if img_path.exists():
            tile = _fit_tile(img_path, CELL_W, CELL_H)
            sheet.paste(tile, (x, y))
        draw.rectangle([x, y, x + CELL_W, y + CELL_H], outline=(52, 72, 96), width=2)
        draw.rectangle([x, y + CELL_H, x + CELL_W, y + CELL_H + LABEL_H], fill=(16, 23, 34), outline=(52, 72, 96), width=1)
        draw.text((x + 10, y + CELL_H + 10), label, fill=(210, 226, 240), font=f_label)

    sheet.save(OUT, "PNG", optimize=True)
    print(f"[SHEET] Wrote {OUT} ({sheet.width}x{sheet.height}, {OUT.stat().st_size / 1024:.1f} KB)")


if __name__ == "__main__":
    main()
