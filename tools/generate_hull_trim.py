"""Generate shared seamless 1024x1024 sci-fi orbital hull PBR trim sheet under art/_textures/.

Outputs:
    art/_textures/orbital_hull_albedo.jpg  (1024x1024 sRGB JPEG — neutral panel modulation, AO seams, vents, markings)
    art/_textures/orbital_hull_norm.png    (1024x1024 RGB PNG  — tangent-space multi-scale seams, hatches, vents, rivets)
    art/_textures/orbital_hull_rough.jpg   (1024x1024 L JPEG   — metallic/matte roughness breakup)

Run from repository root:
    /opt/homebrew/bin/python3 tools/generate_hull_trim.py
"""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = REPO_ROOT / "art" / "_textures"
RES = 1024


def _tileable_fbm(res: int, seed: int, octaves: int = 5, base_cells: int = 4) -> np.ndarray:
    rng = np.random.default_rng(seed)
    acc = np.zeros((res, res), dtype=np.float32)
    amp = 1.0
    norm = 0.0
    yy, xx = np.mgrid[0:res, 0:res].astype(np.float32)
    for o in range(octaves):
        cells = base_cells * (2 ** o)
        grid = rng.random((cells, cells), dtype=np.float32)
        gx = (xx / res) * cells
        gy = (yy / res) * cells
        x0 = np.floor(gx).astype(np.int32) % cells
        y0 = np.floor(gy).astype(np.int32) % cells
        x1 = (x0 + 1) % cells
        y1 = (y0 + 1) % cells
        fx = gx - np.floor(gx)
        fy = gy - np.floor(gy)
        ux = fx * fx * (3.0 - 2.0 * fx)
        uy = fy * fy * (3.0 - 2.0 * fy)
        v00 = grid[y0, x0]
        v10 = grid[y0, x1]
        v01 = grid[y1, x0]
        v11 = grid[y1, x1]
        a = v00 + (v10 - v00) * ux
        b = v01 + (v11 - v01) * ux
        acc += amp * (a + (b - a) * uy)
        norm += amp
        amp *= 0.52
    return acc / np.float32(norm)


def _tileable_aniso_brush(res: int, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    # Horizontal brushed grain with slight vertical modulation for aerospace plate finish.
    row_noise = rng.normal(0.0, 1.0, (res, 1)).astype(np.float32)
    streak_small = _tileable_fbm(res, seed + 17, octaves=3, base_cells=8)
    # Blur horizontally by rolling in periodic way.
    s = np.zeros((res, res), dtype=np.float32)
    for k in (-4, -2, -1, 0, 1, 2, 4):
        s += np.roll(streak_small, k, axis=1)
    s /= 7.0
    out = 0.5 + 0.08 * row_noise + 0.18 * (s - 0.5)
    return np.clip(out, 0.0, 1.0)


def _height_to_normal(h: np.ndarray, strength: float = 4.0) -> np.ndarray:
    # Periodic central differences guarantee zero tile seam!
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * strength
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * strength
    nz = np.ones_like(h)
    ln = np.sqrt(dx * dx + dy * dy + nz * nz) + 1e-6
    rgb = np.stack([
        (-dx / ln) * 0.5 + 0.5,
        (-dy / ln) * 0.5 + 0.5,
        (nz / ln) * 0.5 + 0.5,
    ], axis=-1)
    return np.clip(rgb * 255.0, 0, 255).astype(np.uint8)


def _rect_mask(xx, yy, x0, y0, x1, y1):
    return (xx >= x0) & (xx < x1) & (yy >= y0) & (yy < y1)


def _seam_groove(height, ao, rough, xx, yy, x0, y0, x1, y1, w=3, depth=0.32, ao_drop=0.22):
    # Inner & outer groove edges for crisp chamfered plate borders.
    outer = _rect_mask(xx, yy, x0 - w, y0 - w, x1 + w, y1 + w)
    inner = _rect_mask(xx, yy, x0 + w, y0 + w, x1 - w, y1 - w)
    groove = outer & (~inner)
    height[groove] -= depth
    ao[groove] -= ao_drop
    rough[groove] += 0.22
    # Slightly raised bevel highlight just inside the groove.
    bevel = _rect_mask(xx, yy, x0 + w, y0 + w, x1 - w, y1 - w) & (~_rect_mask(xx, yy, x0 + w + 4, y0 + w + 4, x1 - w - 4, y1 - w - 4))
    height[bevel] += 0.05
    rough[bevel] -= 0.05


def _add_rivet_row(height, ao, rough, xx, yy, x0, y0, x1, y1, spacing=20, radius=2.6, inset=12):
    # Top and bottom rows
    xs = np.arange(x0 + inset, x1 - inset + 1, spacing)
    ys_edge = [y0 + inset, y1 - inset]
    for ry in ys_edge:
        for rx in xs:
            d2 = (xx - rx) ** 2 + (yy - ry) ** 2
            m = d2 <= (radius + 1.8) ** 2
            if not np.any(m):
                continue
            r = np.sqrt(d2[m])
            cap = np.clip(1.0 - (r / radius) ** 2, 0.0, 1.0)
            ring = np.exp(-((r - radius * 1.15) / 0.85) ** 2)
            height[m] += cap * 0.20 - ring * 0.09
            ao[m] -= ring * 0.14
            rough[m] -= cap * 0.10
    # Left and right columns (skip corners already placed)
    ys = np.arange(y0 + inset + spacing, y1 - inset - spacing + 1, spacing)
    xs_edge = [x0 + inset, x1 - inset]
    for rx in xs_edge:
        for ry in ys:
            d2 = (xx - rx) ** 2 + (yy - ry) ** 2
            m = d2 <= (radius + 1.8) ** 2
            if not np.any(m):
                continue
            r = np.sqrt(d2[m])
            cap = np.clip(1.0 - (r / radius) ** 2, 0.0, 1.0)
            ring = np.exp(-((r - radius * 1.15) / 0.85) ** 2)
            height[m] += cap * 0.20 - ring * 0.09
            ao[m] -= ring * 0.14
            rough[m] -= cap * 0.10


def _add_vent_louvers(height, ao, rough, xx, yy, x0, y0, x1, y1, count=8, horiz=True):
    m = _rect_mask(xx, yy, x0, y0, x1, y1)
    height[m] -= 0.26
    ao[m] -= 0.28
    rough[m] += 0.24
    if horiz:
        span = (y1 - y0 - 8)
        pitch = span / count
        for i in range(count):
            sy0 = y0 + 4 + i * pitch
            sy1 = sy0 + pitch * 0.56
            slat = _rect_mask(xx, yy, x0 + 6, sy0, x1 - 6, sy1)
            t = np.clip((yy[slat] - sy0) / max(pitch * 0.56, 1.0), 0.0, 1.0)
            height[slat] += 0.10 + 0.18 * t
            ao[slat] += 0.08 + 0.08 * t
            rough[slat] -= 0.12
    else:
        span = (x1 - x0 - 8)
        pitch = span / count
        for i in range(count):
            sx0 = x0 + 4 + i * pitch
            sx1 = sx0 + pitch * 0.56
            slat = _rect_mask(xx, yy, sx0, y0 + 6, sx1, y1 - 6)
            t = np.clip((xx[slat] - sx0) / max(pitch * 0.56, 1.0), 0.0, 1.0)
            height[slat] += 0.10 + 0.18 * t
            ao[slat] += 0.08 + 0.08 * t
            rough[slat] -= 0.12


def _add_service_hatch(height, ao, rough, albedo_mod, xx, yy, x0, y0, x1, y1):
    _seam_groove(height, ao, rough, xx, yy, x0, y0, x1, y1, w=3, depth=0.30, ao_drop=0.25)
    # Recessed latch pocket
    cx = (x0 + x1) * 0.5
    cy = (y0 + y1) * 0.5
    lw = min(38, (x1 - x0) * 0.22)
    lh = min(22, (y1 - y0) * 0.16)
    pocket = _rect_mask(xx, yy, cx - lw * 0.5, cy - lh * 0.5, cx + lw * 0.5, cy + lh * 0.5)
    height[pocket] -= 0.18
    ao[pocket] -= 0.22
    rough[pocket] += 0.16
    bar = _rect_mask(xx, yy, cx - lw * 0.32, cy - lh * 0.16, cx + lw * 0.32, cy + lh * 0.16)
    height[bar] += 0.22
    rough[bar] -= 0.18
    albedo_mod[bar] *= 0.85
    # Corner fasteners
    for rx in (x0 + 12, x1 - 12):
        for ry in (y0 + 12, y1 - 12):
            d2 = (xx - rx) ** 2 + (yy - ry) ** 2
            m = d2 <= 4.2 ** 2
            if np.any(m):
                height[m] += 0.16 * (1.0 - d2[m] / (4.2 ** 2))
                ao[m] -= 0.06
    _add_rivet_row(height, ao, rough, xx, yy, x0, y0, x1, y1, spacing=28, radius=2.2, inset=9)


def seam_rms(arr: np.ndarray) -> float:
    a = arr.astype(np.float32)
    diff_x = a[:, 0] - a[:, -1]
    diff_y = a[0, :] - a[-1, :]
    return float(max(np.sqrt(np.mean(diff_x ** 2)), np.sqrt(np.mean(diff_y ** 2))))


def build_hull_trim():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    yy, xx = np.mgrid[0:RES, 0:RES].astype(np.float32)

    brush = _tileable_aniso_brush(RES, seed=107)
    grime = _tileable_fbm(RES, seed=211, octaves=5, base_cells=4)
    micro = _tileable_fbm(RES, seed=317, octaves=4, base_cells=16)

    # Neutral high-value albedo modulation (so Blender Base Color controls hull hue cleanly!)
    height = 0.55 + (brush - 0.5) * 0.035 + (micro - 0.5) * 0.015
    ao = np.ones((RES, RES), dtype=np.float32) * 0.98
    rough = 0.34 + (brush - 0.5) * 0.12 + (grime - 0.5) * 0.12 + (micro - 0.5) * 0.04
    albedo_mod = np.ones((RES, RES), dtype=np.float32) * 0.96 + (brush - 0.5) * 0.04

    # ---- Clean decal-free tileable aerospace hull plates (zero accidental stripes!) ----
    rng = np.random.default_rng(2026)
    cell_rects = [
        # Row 0 (0..256): large armor plates + rectangular access bay
        (0, 0, 512, 256), (512, 0, 768, 256), (768, 0, 1024, 256),
        # Row 1 (256..512): vertical strip + wide fuselage plate + side panel
        (0, 256, 256, 512), (256, 256, 768, 512), (768, 256, 1024, 512),
        # Row 2 (512..768): wide armor plate + narrow rib plate + wide panel
        (0, 512, 384, 768), (384, 512, 640, 768), (640, 512, 1024, 768),
        # Row 3 (768..1024): twin long aerospace fairing plates
        (0, 768, 512, 1024), (512, 768, 1024, 1024),
    ]
    for (x0, y0, x1, y1) in cell_rects:
        m = _rect_mask(xx, yy, x0, y0, x1, y1)
        albedo_mod[m] *= float(rng.uniform(0.92, 1.02))
        rough[m] += float(rng.uniform(-0.05, 0.07))
        height[m] += float(rng.uniform(-0.018, 0.018))
        _seam_groove(height, ao, rough, xx, yy, x0, y0, x1, y1, w=3, depth=0.22, ao_drop=0.18)

    # Make outer border band seamless across left/right and top/bottom edges
    border_w = 4
    b_mask = (xx < border_w) | (xx >= RES - border_w) | (yy < border_w) | (yy >= RES - border_w)
    height[b_mask] = 0.32
    ao[b_mask] = 0.78
    rough[b_mask] = 0.56
    albedo_mod[b_mask] = 0.94

    # ---- Varied clean sub-panel seams (100% consistent across albedo, norm, and rough) ----
    sub_seams = [
        (36, 36, 476, 128),
        (540, 32, 740, 224),
        (800, 36, 988, 152),
        (32, 288, 224, 480),
        (292, 288, 512, 480),
        (512, 288, 732, 480),
        (800, 292, 988, 476),
        (32, 544, 352, 648),
        (416, 544, 608, 736),
        (672, 544, 992, 652),
        (672, 668, 992, 736),
        (36, 800, 476, 992),
        (548, 800, 988, 992),
    ]
    for (x0, y0, x1, y1) in sub_seams:
        m = _rect_mask(xx, yy, x0, y0, x1, y1)
        albedo_mod[m] *= float(rng.uniform(0.95, 1.02))
        rough[m] += float(rng.uniform(-0.04, 0.05))
        _seam_groove(height, ao, rough, xx, yy, x0, y0, x1, y1, w=2, depth=0.14, ao_drop=0.12)

    # Restrained recessed micro-stiffeners (reflected identically in height, ao, rough, and albedo_mod)
    for ry in (156, 198):
        rib = _rect_mask(xx, yy, 36, ry, 476, ry + 18)
        height[rib] -= 0.08
        ao[rib] -= 0.08
        rough[rib] += 0.08
        albedo_mod[rib] *= 0.96
    for rx in (320, 404, 620):
        rib = _rect_mask(xx, yy, rx, 304, rx + 16, 464)
        height[rib] -= 0.07
        ao[rib] -= 0.07
        rough[rib] += 0.07
        albedo_mod[rib] *= 0.96
    for ry in (848, 904, 960):
        rib = _rect_mask(xx, yy, 572, ry, 964, ry + 10)
        height[rib] -= 0.06
        ao[rib] -= 0.06
        rough[rib] += 0.06
        albedo_mod[rib] *= 0.97

    # Moderate aerospace rivet borders framing major plates
    _add_rivet_row(height, ao, rough, xx, yy, 0, 0, 512, 256, spacing=36, radius=2.0, inset=16)
    _add_rivet_row(height, ao, rough, xx, yy, 256, 256, 768, 512, spacing=36, radius=2.0, inset=16)
    _add_rivet_row(height, ao, rough, xx, yy, 0, 512, 384, 768, spacing=36, radius=1.9, inset=15)
    _add_rivet_row(height, ao, rough, xx, yy, 0, 768, 512, 1024, spacing=40, radius=2.0, inset=16)
    _add_rivet_row(height, ao, rough, xx, yy, 512, 768, 1024, 1024, spacing=40, radius=2.0, inset=16)

    # Subtle grime pooling along recessed seams & bright neutral albedo (0.84..1.00, seams ~0.68)
    grime_mask = np.clip((1.0 - ao) * 1.10, 0.0, 1.0)
    rough = np.clip(rough + grime_mask * 0.18, 0.18, 0.88)
    albedo_val = np.clip(albedo_mod * ao * (0.97 + 0.04 * grime), 0.68, 1.0)

    # Neutral aerospace luminance so Factor=1.0 multiply preserves dark & light material hues faithfully
    albedo_rgb = np.stack([
        albedo_val * 0.985,
        albedo_val * 0.995,
        np.clip(albedo_val * 1.005, 0.0, 1.0),
    ], axis=-1)

    # Quantize roughness into 48 smooth steps so glTF PNG re-encode stays tiny
    rough_q = np.round(rough * 48.0) / 48.0
    albedo_u8 = np.clip(albedo_rgb * 255.0, 0, 255).astype(np.uint8)
    norm_u8 = _height_to_normal(height, strength=2.6)
    rough_u8 = np.clip(rough_q * 255.0, 0, 255).astype(np.uint8)

    alb_path = OUT_DIR / "orbital_hull_albedo.jpg"
    nrm_path = OUT_DIR / "orbital_hull_norm.png"
    rgh_path = OUT_DIR / "orbital_hull_rough.png"

    Image.fromarray(albedo_u8).save(alb_path, "JPEG", quality=86, optimize=True, progressive=True)
    # Use clean RGB PNG (no quantization to avoid normal vector banding!)
    Image.fromarray(norm_u8).save(nrm_path, "PNG", optimize=True, compress_level=9)
    Image.fromarray(rough_u8, mode="L").save(rgh_path, "PNG", optimize=True, compress_level=9)

    meta = {
        "asset_id": "orbital_hull_trim",
        "resolution": [RES, RES],
        "files": {
            "albedo": {"file": alb_path.name, "kb": round(alb_path.stat().st_size / 1024.0, 1), "seam_rms": round(seam_rms(albedo_u8), 3)},
            "norm":   {"file": nrm_path.name, "kb": round(nrm_path.stat().st_size / 1024.0, 1), "seam_rms": round(seam_rms(norm_u8), 3)},
            "rough":  {"file": rgh_path.name, "kb": round(rgh_path.stat().st_size / 1024.0, 1), "seam_rms": round(seam_rms(rough_u8), 3)},
        },
    }
    (OUT_DIR / "orbital_hull_audit.json").write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8")
    for k, v in meta["files"].items():
        print(f"[HULL TRIM] {v['file']:26s} {RES}x{RES}  {v['kb']:6.1f} KB  seam_rms={v['seam_rms']:.3f}")


if __name__ == "__main__":
    build_hull_trim()
