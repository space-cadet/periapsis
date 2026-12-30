"""Generate high-resolution seamless 1024x1024 PBR surface textures for Asterion's Atrium and station interiors.

Outputs under art/_textures/:
    atrium_floor_{albedo.jpg,norm.png,rough.jpg}    - Architectural pearl terrazzo deck tiles with brass/steel seams
    atrium_wall_{albedo.jpg,norm.png,rough.jpg}     - Layered aerospace bulkhead wall panels with flutes & dado trim
    bulkhead_rib_{albedo.jpg,norm.png,rough.jpg}    - Anodized slate-blue structural steel plates with bolted flanges
    deck_grate_{albedo.jpg,norm.png,rough.jpg}      - Industrial maintenance/cargo plating with diamond tread & slots

Run from repository root:
    /opt/homebrew/bin/python3 tools/generate_station_surfaces.py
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


def _tileable_brush(res: int, seed: int, horiz: bool = True) -> np.ndarray:
    rng = np.random.default_rng(seed)
    axis = 1 if horiz else 0
    shape = (res, 1) if horiz else (1, res)
    line_noise = rng.normal(0.0, 1.0, shape).astype(np.float32)
    streak = _tileable_fbm(res, seed + 19, octaves=3, base_cells=8)
    s = np.zeros((res, res), dtype=np.float32)
    for k in (-6, -3, -1, 0, 1, 3, 6):
        s += np.roll(streak, k, axis=axis)
    s /= 7.0
    return np.clip(0.5 + 0.065 * line_noise + 0.18 * (s - 0.5), 0.0, 1.0)


def _height_to_normal(h: np.ndarray, strength: float = 4.5) -> np.ndarray:
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * strength
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * strength
    nz = np.ones_like(h)
    ln = np.sqrt(dx * dx + dy * dy + nz * nz) + 1e-6
    rgb = np.stack([(-dx / ln) * 0.5 + 0.5, (-dy / ln) * 0.5 + 0.5, (nz / ln) * 0.5 + 0.5], axis=-1)
    return np.clip(rgb * 255.0, 0, 255).astype(np.uint8)


def _seam_rms(arr: np.ndarray) -> float:
    a = arr.astype(np.float32)
    dx = a[:, 0] - a[:, -1]
    dy = a[0, :] - a[-1, :]
    return float(max(np.sqrt(np.mean(dx ** 2)), np.sqrt(np.mean(dy ** 2))))


def _save_set(prefix: str, albedo_rgb: np.ndarray, height: np.ndarray, rough: np.ndarray, norm_strength: float):
    albedo_u8 = np.clip(albedo_rgb * 255.0, 0, 255).astype(np.uint8)
    norm_u8 = _height_to_normal(height, strength=norm_strength)
    rough_u8 = np.clip(rough * 255.0, 0, 255).astype(np.uint8)

    Image.fromarray(albedo_u8, mode="RGB").save(OUT_DIR / f"{prefix}_albedo.jpg", quality=92, optimize=True)
    Image.fromarray(norm_u8, mode="RGB").save(OUT_DIR / f"{prefix}_norm.png", optimize=True)
    Image.fromarray(rough_u8, mode="L").save(OUT_DIR / f"{prefix}_rough.jpg", quality=90, optimize=True)
    return {
        "prefix": prefix,
        "seam_rms_albedo": round(_seam_rms(albedo_u8), 3),
        "seam_rms_norm": round(_seam_rms(norm_u8), 3),
        "seam_rms_rough": round(_seam_rms(rough_u8), 3),
    }


def _rect(xx, yy, x0, y0, x1, y1):
    return (xx >= x0) & (xx < x1) & (yy >= y0) & (yy < y1)


def _add_bolts(height, ao, rough, xx, yy, xs, ys, radius=3.0):
    for rx in xs:
        for ry in ys:
            d2 = (xx - rx) ** 2 + (yy - ry) ** 2
            m = d2 <= (radius + 2.0) ** 2
            if not np.any(m):
                continue
            r = np.sqrt(d2[m])
            cap = np.clip(1.0 - (r / radius) ** 2, 0.0, 1.0)
            ring = np.exp(-((r - radius * 1.15) / 0.8) ** 2)
            height[m] += cap * 0.24 - ring * 0.12
            ao[m] -= ring * 0.20
            rough[m] -= cap * 0.14


def build_atrium_floor():
    """Warm architectural pearl/terrazzo deck tiles with subtle stone aggregate, brass/steel inlays, and expansion seams."""
    yy, xx = np.mgrid[0:RES, 0:RES].astype(np.float32)
    rng = np.random.default_rng(401)

    base = _tileable_fbm(RES, 401, octaves=5, base_cells=4)
    micro = _tileable_fbm(RES, 409, octaves=4, base_cells=32)
    # Subtle terrazzo mineral flecks
    specks = rng.random((RES, RES), dtype=np.float32)
    dark_fleck = (specks > 0.992).astype(np.float32)
    warm_fleck = ((specks > 0.985) & (specks <= 0.992)).astype(np.float32)

    height = np.full((RES, RES), 0.5, dtype=np.float32) + (micro - 0.5) * 0.03
    ao = np.ones((RES, RES), dtype=np.float32)
    rough = np.full((RES, RES), 0.36, dtype=np.float32) + (base - 0.5) * 0.10 + (micro - 0.5) * 0.05

    # Per-tile tonal variation (4x4 main grid)
    tile = 256
    tx = (xx // tile).astype(np.int32)
    ty = (yy // tile).astype(np.int32)
    tile_shift = np.array([
        [0.98, 1.01, 0.96, 1.02],
        [1.01, 0.97, 1.03, 0.98],
        [0.96, 1.02, 0.98, 1.01],
        [1.00, 0.98, 1.01, 0.97],
    ], dtype=np.float32)
    tone = tile_shift[ty % 4, tx % 4]

    # Expansion joints + inner chamfer
    lx = xx % tile
    ly = yy % tile
    seam = (lx < 4) | (lx >= tile - 4) | (ly < 4) | (ly >= tile - 4)
    sub_seam = ((lx >= 127) & (lx < 129)) | ((ly >= 127) & (ly < 129))
    bevel = ((lx >= 4) & (lx < 10)) | ((lx >= tile - 10) & (lx < tile - 4)) | ((ly >= 4) & (ly < 10)) | ((ly >= tile - 10) & (ly < tile - 4))

    height[seam] -= 0.34
    ao[seam] -= 0.36
    rough[seam] += 0.28
    height[sub_seam] -= 0.14
    ao[sub_seam] -= 0.16
    rough[sub_seam] += 0.12
    height[bevel] += 0.04
    rough[bevel] -= 0.04

    # Recessed brass/copper corner accent strips on alternating intersections
    brass_mask = np.zeros((RES, RES), dtype=bool)
    for gx in (0, 512):
        for gy in (0, 512):
            bx = np.minimum(np.abs(xx - gx), RES - np.abs(xx - gx))
            by = np.minimum(np.abs(yy - gy), RES - np.abs(yy - gy))
            cross = ((bx < 42) & (by < 5)) | ((by < 42) & (bx < 5))
            brass_mask |= cross
    height[brass_mask] -= 0.04
    rough[brass_mask] = 0.24

    # Anti-slip micro-channel inlay on tile edge band
    strip = ((lx >= 18) & (lx < 26)) & (((yy % 16) < 8))
    height[strip] -= 0.03
    rough[strip] += 0.14

    # Compose warm pearl stone/composite albedo
    r = (0.83 + (base - 0.5) * 0.05) * tone * ao
    g = (0.82 + (base - 0.5) * 0.05) * tone * ao
    b = (0.76 + (base - 0.5) * 0.05) * tone * ao
    r = r - dark_fleck * 0.14 + warm_fleck * 0.05
    g = g - dark_fleck * 0.13 + warm_fleck * 0.02
    b = b - dark_fleck * 0.12 - warm_fleck * 0.04
    albedo = np.stack([r, g, b], axis=-1)
    albedo[brass_mask] = np.array([0.78, 0.56, 0.30], dtype=np.float32)

    return _save_set("atrium_floor", albedo, height, rough, norm_strength=5.2)


def build_atrium_wall():
    """Layered aerospace bulkhead wall panels with vertical architectural fluting, recessed reveals, and brushed trim."""
    yy, xx = np.mgrid[0:RES, 0:RES].astype(np.float32)
    brush = _tileable_brush(RES, 503, horiz=False)
    fbm = _tileable_fbm(RES, 509, octaves=4, base_cells=6)

    height = np.full((RES, RES), 0.5, dtype=np.float32) + (brush - 0.5) * 0.035
    ao = np.ones((RES, RES), dtype=np.float32)
    rough = np.full((RES, RES), 0.40, dtype=np.float32) + (brush - 0.5) * 0.08 + (fbm - 0.5) * 0.05

    # Horizontal panel bands (4 tiers)
    hy = yy % 256
    h_groove = (hy < 5) | (hy >= 252)
    height[h_groove] -= 0.32
    ao[h_groove] -= 0.30
    rough[h_groove] += 0.20

    # Vertical panel breaks (4 bays wide)
    vx = xx % 256
    v_groove = (vx < 5) | (vx >= 252)
    height[v_groove] -= 0.34
    ao[v_groove] -= 0.32
    rough[v_groove] += 0.22

    # Subtle vertical architectural fluting inside middle bands (y in [280, 740])
    flute_band = (yy >= 276) & (yy < 748) & (~v_groove) & (~h_groove)
    flute = np.sin((xx % 32) / 32.0 * np.pi * 2.0)
    height[flute_band] += flute[flute_band] * 0.06
    ao[flute_band] -= np.clip(-flute[flute_band], 0.0, 1.0) * 0.07

    # Recessed horizontal reveal strips with dark acoustic shadow
    for ry in (256, 768):
        band = (yy >= ry - 12) & (yy < ry + 12)
        height[band] -= 0.26
        ao[band] -= 0.28
        rough[band] += 0.16

    # Brushed copper/amber architectural pin-stripe
    pin = (yy >= 756) & (yy < 764) & (~v_groove)
    height[pin] += 0.08
    rough[pin] = 0.24

    # Slight panel-to-panel shade shift
    px = (xx // 256).astype(np.int32)
    py = (yy // 256).astype(np.int32)
    shift = 0.97 + 0.06 * (((px * 7 + py * 13) % 5) / 4.0)

    r = (0.81 + (fbm - 0.5) * 0.04) * shift * ao
    g = (0.81 + (fbm - 0.5) * 0.04) * shift * ao
    b = (0.76 + (fbm - 0.5) * 0.04) * shift * ao
    albedo = np.stack([r, g, b], axis=-1)
    albedo[pin] = np.array([0.84, 0.52, 0.26], dtype=np.float32)

    return _save_set("atrium_wall", albedo, height, rough, norm_strength=5.8)


def build_bulkhead_rib():
    """Anodized slate-blue structural steel plates with bolted flanges, recessed coffers, and brushed wear."""
    yy, xx = np.mgrid[0:RES, 0:RES].astype(np.float32)
    brush = _tileable_brush(RES, 601, horiz=True)
    fbm = _tileable_fbm(RES, 613, octaves=5, base_cells=8)

    height = np.full((RES, RES), 0.5, dtype=np.float32) + (brush - 0.5) * 0.055
    ao = np.ones((RES, RES), dtype=np.float32)
    rough = np.full((RES, RES), 0.34, dtype=np.float32) + (brush - 0.5) * 0.14 + (fbm - 0.5) * 0.10

    # 2x2 structural plate grid
    px = xx % 512
    py = yy % 512
    seam = (px < 6) | (px >= 506) | (py < 6) | (py >= 506)
    height[seam] -= 0.40
    ao[seam] -= 0.38
    rough[seam] += 0.24

    # Recessed inner coffer inside each 512x512 bay
    coffer_outer = _rect(px, py, 64, 64, 448, 448)
    coffer_inner = _rect(px, py, 82, 82, 430, 430)
    height[coffer_outer] -= 0.14
    ao[coffer_outer & (~coffer_inner)] -= 0.20
    rough[coffer_outer] += 0.06
    height[coffer_inner] -= 0.08

    # Diagonal structural rib groove inside coffer
    diag = (np.abs((px - 256) - (py - 256)) < 10) | (np.abs((px - 256) + (py - 256)) < 10)
    rib_m = coffer_inner & diag
    height[rib_m] += 0.16
    rough[rib_m] -= 0.10

    # Corner bolts around each plate
    bolt_xs = []
    bolt_ys = []
    for ox in (0, 512):
        for oy in (0, 512):
            for bx in (32, 160, 352, 480):
                bolt_xs.append(ox + bx)
                bolt_ys.append(oy + 32)
                bolt_xs.append(ox + bx)
                bolt_ys.append(oy + 480)
    # Deduplicate and stamp bolts
    for rx, ry in zip(bolt_xs, bolt_ys):
        d2 = (xx - rx) ** 2 + (yy - ry) ** 2
        m = d2 <= 6.5 ** 2
        if np.any(m):
            r = np.sqrt(d2[m])
            cap = np.clip(1.0 - (r / 4.2) ** 2, 0.0, 1.0)
            ring = np.exp(-((r - 4.8) / 1.0) ** 2)
            height[m] += cap * 0.28 - ring * 0.14
            ao[m] -= ring * 0.22
            rough[m] -= cap * 0.15

    # Edge wear brighten slightly along flange border
    flange_edge = ((px >= 6) & (px < 16)) | ((px >= 496) & (px < 506)) | ((py >= 6) & (py < 16)) | ((py >= 496) & (py < 506))
    edge_lift = np.where(flange_edge, 1.12, 1.0).astype(np.float32)

    albedo = np.stack([
        (0.16 + (fbm - 0.5) * 0.04) * ao * edge_lift,
        (0.36 + (fbm - 0.5) * 0.05) * ao * edge_lift,
        (0.46 + (fbm - 0.5) * 0.06) * ao * edge_lift,
    ], axis=-1)
    return _save_set("bulkhead_rib", albedo, height, rough, norm_strength=6.5)


def build_deck_grate():
    """Dark industrial deck plating with staggered diamond tread, recessed drainage slots, and subtle oil/scuff breakup."""
    yy, xx = np.mgrid[0:RES, 0:RES].astype(np.float32)
    fbm = _tileable_fbm(RES, 709, octaves=5, base_cells=8)
    micro = _tileable_fbm(RES, 719, octaves=3, base_cells=32)

    height = np.full((RES, RES), 0.5, dtype=np.float32) + (micro - 0.5) * 0.04
    ao = np.ones((RES, RES), dtype=np.float32)
    rough = np.full((RES, RES), 0.48, dtype=np.float32) + (fbm - 0.5) * 0.22

    # 2x2 floor deck plate seams
    px = xx % 512
    py = yy % 512
    seam = (px < 5) | (px >= 507) | (py < 5) | (py >= 507)
    height[seam] -= 0.42
    ao[seam] -= 0.40
    rough[seam] += 0.20

    # Staggered diamond tread bumps inside each plate
    cell = 32
    cx = (xx % cell) - cell * 0.5
    cy = (yy % cell) - cell * 0.5
    checker = (((xx // cell) + (yy // cell)) % 2) == 0
    u = np.where(checker, (cx + cy) * 0.7071, (cx - cy) * 0.7071)
    v = np.where(checker, (cx - cy) * 0.7071, (cx + cy) * 0.7071)
    tread = (np.abs(u) < 9.5) & (np.abs(v) < 2.6) & (~seam)
    # Recessed border around plate holds bolts instead of tread
    inner = (px >= 28) & (px < 484) & (py >= 28) & (py < 484)
    tread &= inner
    tread_profile = np.clip(1.0 - (np.abs(v) / 2.6) ** 2, 0.0, 1.0) * np.clip(1.0 - (np.abs(u) / 9.5) ** 4, 0.0, 1.0)
    height[tread] += tread_profile[tread] * 0.19
    rough[tread] -= tread_profile[tread] * 0.16

    # Recessed drain slots along plate center cross
    slot_band = ((np.abs(px - 256) < 22) & (py > 64) & (py < 448) & ((py % 24) < 10))
    height[slot_band] -= 0.34
    ao[slot_band] -= 0.38
    rough[slot_band] += 0.26

    # Caution border tick marks subtly etched into seam edges
    edge_band = ((px >= 8) & (px < 18)) | ((px >= 494) & (px < 504))
    albedo = np.stack([
        (0.14 + (fbm - 0.5) * 0.05) * ao,
        (0.16 + (fbm - 0.5) * 0.05) * ao,
        (0.19 + (fbm - 0.5) * 0.05) * ao,
    ], axis=-1)
    albedo[tread] *= 1.14
    albedo[edge_band] *= 1.06
    return _save_set("deck_grate", albedo, height, rough, norm_strength=6.2)


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    report = [
        build_atrium_floor(),
        build_atrium_wall(),
        build_bulkhead_rib(),
        build_deck_grate(),
    ]
    (OUT_DIR / "station_surfaces_audit.json").write_text(json.dumps(report, indent=2))
    for item in report:
        print(f"[SURFACES] {item['prefix']}: seam_rms albedo={item['seam_rms_albedo']} norm={item['seam_rms_norm']} rough={item['seam_rms_rough']}")


if __name__ == "__main__":
    main()
