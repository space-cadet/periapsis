"""Generate seamless 2048x1024 equirectangular Earth & Moon texture maps under art/planets/.

All heightfields and noise are evaluated on the 3D unit sphere (x, y, z) from (lat, lon)
so there is ZERO longitude seam and ZERO polar pinching.

Run from repository root:
    /opt/homebrew/bin/python3 tools/generate_planet_textures.py

Outputs under art/planets/ (target ~300-650 KB per map, budget 650 KB):
    earth_albedo.jpg   (2048x1024 RGB JPEG — continents, bathymetry, biomes, polar ice)
    earth_clouds.png   (2048x1024 RGBA PNG — swirling synoptic clouds with alpha)
    earth_night.jpg    (2048x1024 RGB JPEG — coastal & hub city lights masked to land)
    moon_albedo.jpg    (2048x1024 RGB JPEG — lunar maria, highlands, crater rays)
    moon_bump.jpg      (2048x1024 L JPEG   — matched elevation/crater rim bump map)
    earth_preview.png  (640x640 ray-traced sphere terminator + clouds + night lights)
    moon_preview.png   (640x640 ray-traced sphere terminator with bump relief)
    audit.json         (dimensions, byte sizes, budget pass/fail, seam RMS checks)
"""
from __future__ import annotations

import json
import math
from pathlib import Path

import numpy as np
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = REPO_ROOT / "art" / "planets"
W, H = 2048, 1024
BUDGET_KB = 650.0


# ---------------------------------------------------------------------------
# Fast vectorized 3D value noise & fBm evaluated on the unit sphere
# ---------------------------------------------------------------------------
def _hash3(ix: np.ndarray, iy: np.ndarray, iz: np.ndarray, seed: int) -> np.ndarray:
    n = (
        ix.astype(np.int64) * 374761393
        + iy.astype(np.int64) * 668265263
        + iz.astype(np.int64) * 2147483647
        + seed * 1274126177
    ) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    n = (n ^ (n >> 16)) & 0xFFFFFFFF
    return n.astype(np.float32) / np.float32(0xFFFFFFFF)


def noise3(x: np.ndarray, y: np.ndarray, z: np.ndarray, seed: int = 0) -> np.ndarray:
    ix = np.floor(x).astype(np.int64)
    iy = np.floor(y).astype(np.int64)
    iz = np.floor(z).astype(np.int64)
    fx = (x - ix).astype(np.float32)
    fy = (y - iy).astype(np.float32)
    fz = (z - iz).astype(np.float32)
    ux = fx * fx * (3.0 - 2.0 * fx)
    uy = fy * fy * (3.0 - 2.0 * fy)
    uz = fz * fz * (3.0 - 2.0 * fz)

    c000 = _hash3(ix, iy, iz, seed)
    c100 = _hash3(ix + 1, iy, iz, seed)
    c010 = _hash3(ix, iy + 1, iz, seed)
    c110 = _hash3(ix + 1, iy + 1, iz, seed)
    c001 = _hash3(ix, iy, iz + 1, seed)
    c101 = _hash3(ix + 1, iy, iz + 1, seed)
    c011 = _hash3(ix, iy + 1, iz + 1, seed)
    c111 = _hash3(ix + 1, iy + 1, iz + 1, seed)

    x00 = c000 + (c100 - c000) * ux
    x10 = c010 + (c110 - c010) * ux
    x01 = c001 + (c101 - c001) * ux
    x11 = c011 + (c111 - c011) * ux
    y0 = x00 + (x10 - x00) * uy
    y1 = x01 + (x11 - x01) * uy
    return y0 + (y1 - y0) * uz


def fbm3(
    x: np.ndarray,
    y: np.ndarray,
    z: np.ndarray,
    freq: float = 2.0,
    octaves: int = 5,
    lacunarity: float = 2.08,
    gain: float = 0.52,
    seed: int = 0,
) -> np.ndarray:
    amp = 1.0
    norm = 0.0
    acc = np.zeros_like(x, dtype=np.float32)
    f = float(freq)
    for o in range(octaves):
        acc += amp * (noise3(x * f, y * f, z * f, seed + o * 31) * 2.0 - 1.0)
        norm += amp
        f *= lacunarity
        amp *= gain
    return acc / np.float32(norm)


def ridged3(
    x: np.ndarray,
    y: np.ndarray,
    z: np.ndarray,
    freq: float = 4.0,
    octaves: int = 4,
    seed: int = 100,
) -> np.ndarray:
    amp = 1.0
    norm = 0.0
    acc = np.zeros_like(x, dtype=np.float32)
    f = float(freq)
    for o in range(octaves):
        n = noise3(x * f, y * f, z * f, seed + o * 43) * 2.0 - 1.0
        r = 1.0 - np.abs(n)
        acc += amp * (r * r)
        norm += amp
        f *= 2.15
        amp *= 0.5
    return acc / np.float32(norm)


def sphere_grid(w: int = W, h: int = H):
    """Return unit-sphere vectors (sx, sy, sz) and (lat, lon) in radians for equirectangular pixels."""
    u = (np.arange(w, dtype=np.float32) + 0.5) / w
    v = (np.arange(h, dtype=np.float32) + 0.5) / h
    lon = (u - 0.5) * (2.0 * np.pi)
    lat = (0.5 - v) * np.pi  # +pi/2 north pole (top), -pi/2 south pole (bottom)
    LON, LAT = np.meshgrid(lon, lat)
    cl = np.cos(LAT)
    sx = cl * np.cos(LON)
    sy = np.sin(LAT)
    sz = cl * np.sin(LON)
    return sx, sy, sz, LAT, LON


def smoothstep(edge0, edge1, x: np.ndarray) -> np.ndarray:
    diff = edge1 - edge0
    safe_diff = np.where(np.abs(diff) < 1e-6, 1e-6, diff)
    t = np.clip((x - edge0) / safe_diff, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def latlon_vec(lat_deg: float, lon_deg: float) -> tuple[float, float, float]:
    la = math.radians(lat_deg)
    lo = math.radians(lon_deg)
    return (math.cos(la) * math.cos(lo), math.sin(la), math.cos(la) * math.sin(lo))


def spherical_blob(
    sx: np.ndarray,
    sy: np.ndarray,
    sz: np.ndarray,
    lat_deg: float,
    lon_deg: float,
    radius_deg: float,
    amp: float,
    sharpness: float = 1.6,
) -> np.ndarray:
    bx, by, bz = latlon_vec(lat_deg, lon_deg)
    dot = np.clip(sx * bx + sy * by + sz * bz, -1.0, 1.0)
    ang = np.arccos(dot)
    rad = math.radians(radius_deg)
    t = np.clip(1.0 - ang / rad, 0.0, 1.0)
    return np.float32(amp) * (t ** np.float32(sharpness))


def mix(a: np.ndarray, b: np.ndarray, t: np.ndarray) -> np.ndarray:
    return a * (1.0 - t) + b * t


def seam_rms(arr: np.ndarray) -> float:
    a = arr.astype(np.float32)
    diff = a[:, 0] - a[:, -1]
    return float(np.sqrt(np.mean(diff * diff)))


def save_jpeg(arr_u8: np.ndarray, path: Path, start_q: int = 88) -> tuple[int, float]:
    q = start_q
    while q >= 58:
        Image.fromarray(arr_u8).save(path, "JPEG", quality=q, optimize=True, progressive=True)
        kb = path.stat().st_size / 1024.0
        if kb < BUDGET_KB:
            return q, round(kb, 1)
        q -= 4
    return q, round(path.stat().st_size / 1024.0, 1)


def save_png_quant_or_rgba(arr_u8: np.ndarray, path: Path) -> float:
    """Save clean 32-bit RGBA PNG (never quantize alpha with FASTOCTREE, which creates dark halo rings)."""
    img = Image.fromarray(arr_u8, mode="RGBA")
    img.save(path, "PNG", optimize=True, compress_level=9)
    kb = path.stat().st_size / 1024.0
    if kb >= BUDGET_KB:
        # Uniform pearl-white RGB keeps lossless alpha clean while shrinking size substantially.
        clean = arr_u8.copy()
        clean[..., 0] = 248
        clean[..., 1] = 250
        clean[..., 2] = 255
        # Quantize alpha softly in 4-step increments only if still above budget so edges stay silky.
        for step in (2, 4, 8):
            c_try = clean.copy()
            c_try[..., 3] = ((c_try[..., 3] + step // 2) // step * step).clip(0, 255).astype(np.uint8)
            Image.fromarray(c_try, mode="RGBA").save(path, "PNG", optimize=True, compress_level=9)
            kb = path.stat().st_size / 1024.0
            if kb < BUDGET_KB:
                break
    return round(kb, 1)


# ---------------------------------------------------------------------------
# EARTH: albedo, clouds, night city lights
# ---------------------------------------------------------------------------
def build_earth_maps():
    sx, sy, sz, lat, lon = sphere_grid()

    # Domain-warp unit sphere coordinates so coastlines look naturally fractured & organic.
    wx = fbm3(sx + 1.3, sy - 0.7, sz + 2.1, freq=2.4, octaves=4, seed=11) * 0.24
    wy = fbm3(sx - 2.1, sy + 1.4, sz - 0.5, freq=2.4, octaves=4, seed=23) * 0.22
    wz = fbm3(sx + 0.4, sy + 2.3, sz - 1.9, freq=2.4, octaves=4, seed=37) * 0.24
    px, py, pz = sx + wx, sy + wy, sz + wz
    plen = np.sqrt(px * px + py * py + pz * pz) + 1e-6
    px, py, pz = px / plen, py / plen, pz / plen

    # Seed Earth-inspired major continental masses (Americas, Eurasia, Africa, Australia, Greenland, Antarctica).
    blobs = [
        # North America
        (48, -104, 30, 0.78, 1.45), (36, -94, 24, 0.62, 1.55), (60, -138, 18, 0.50, 1.6),
        (22, -102, 15, 0.46, 1.65), (54, -72, 16, 0.45, 1.6),
        # Greenland
        (72, -40, 14, 0.68, 1.65),
        # South America
        (-8, -60, 22, 0.76, 1.5), (-26, -62, 18, 0.62, 1.6), (-44, -69, 12, 0.46, 1.7),
        # Europe
        (51, 14, 18, 0.58, 1.6), (62, 18, 13, 0.46, 1.65), (42, -3, 10, 0.36, 1.65),
        # Africa
        (16, 15, 27, 0.80, 1.45), (-6, 24, 21, 0.72, 1.55), (-24, 23, 14, 0.56, 1.6),
        (-19, 47, 7, 0.34, 1.7),
        # Arabia + Asia + India + SE Asia
        (24, 46, 16, 0.58, 1.6), (56, 78, 34, 0.88, 1.4), (38, 102, 27, 0.82, 1.45),
        (20, 78, 15, 0.58, 1.6), (62, 136, 24, 0.62, 1.5), (14, 104, 14, 0.48, 1.6),
        (36, 138, 9, 0.34, 1.75),
        # Australia + Indonesia
        (-25, 134, 19, 0.72, 1.55), (-4, 118, 11, 0.30, 1.7),
        # Antarctica
        (-86, 0, 23, 0.92, 1.4), (-74, 65, 15, 0.48, 1.6), (-73, -95, 13, 0.42, 1.65),
    ]
    base = np.full((H, W), -0.34, dtype=np.float32)
    for la, lo, rad, amp, sh in blobs:
        base += spherical_blob(px, py, pz, la, lo, rad * 1.16, amp * 1.08, max(1.25, sh - 0.15))

    # Fine coastline + inland relief detail (sharpened for 2K orbital altitude clarity).
    continent_n = fbm3(px, py, pz, freq=3.4, octaves=7, gain=0.54, seed=55)
    fine_n = fbm3(sx, sy, sz, freq=18.0, octaves=5, gain=0.51, seed=77)
    ridge = ridged3(px, py, pz, freq=6.8, octaves=5, seed=91)
    elev = base + continent_n * 0.44 + fine_n * 0.11
    # Raise mountain chains only well inland with sharp ridge definition (no giant white blobs).
    inland = smoothstep(0.12, 0.40, elev)
    elev += inland * np.maximum(0.0, ridge - 0.45) * 0.72

    # Sea-level ocean mask & bathymetry (tighter coastline edge at 2K).
    land_mask = smoothstep(-0.008, 0.014, elev)
    depth = np.clip(-elev / 0.56, 0.0, 1.0)
    abyss_noise = fbm3(sx, sy, sz, freq=7.5, octaves=4, seed=141) * 0.5 + 0.5

    # Vivid orbital Blue Marble ocean palette: turquoise coastal shelf -> cerulean -> sapphire -> deep cobalt.
    c_shelf = np.array([0.11, 0.62, 0.72], dtype=np.float32)
    c_shallow = np.array([0.04, 0.36, 0.60], dtype=np.float32)
    c_mid = np.array([0.022, 0.175, 0.44], dtype=np.float32)
    c_abyss = np.array([0.012, 0.082, 0.25], dtype=np.float32)
    ocean = mix(c_shelf, c_shallow, smoothstep(0.0, 0.16, depth)[..., None])
    ocean = mix(ocean, c_mid, smoothstep(0.13, 0.46, depth)[..., None])
    ocean = mix(ocean, c_abyss, smoothstep(0.42, 0.90, depth)[..., None])
    ocean *= (0.88 + 0.24 * abyss_noise)[..., None]

    # Land biome coloring by latitude, moisture noise, and altitude.
    abs_lat = np.abs(lat) / (np.pi * 0.5)  # 0 equator -> 1 pole
    moist = fbm3(sx + 4.2, sy - 1.8, sz + 0.6, freq=3.5, octaves=5, seed=211) * 0.5 + 0.5
    subtrop = np.exp(-((abs_lat - 0.27) / 0.15) ** 2)
    aridity = np.clip(subtrop * 0.80 + (1.0 - moist) * 0.60 - 0.22, 0.0, 1.0)
    alt = np.clip((elev - 0.01) / 1.05, 0.0, 1.0)

    c_jungle = np.array([0.065, 0.235, 0.075], dtype=np.float32)
    c_temperate = np.array([0.145, 0.305, 0.115], dtype=np.float32)
    c_savanna = np.array([0.40, 0.36, 0.175], dtype=np.float32)
    c_desert = np.array([0.68, 0.54, 0.34], dtype=np.float32)
    c_boreal = np.array([0.115, 0.205, 0.115], dtype=np.float32)
    c_tundra = np.array([0.36, 0.35, 0.29], dtype=np.float32)
    c_rock = np.array([0.34, 0.30, 0.26], dtype=np.float32)
    c_snow = np.array([0.90, 0.93, 0.97], dtype=np.float32)

    land = mix(c_jungle, c_temperate, smoothstep(0.08, 0.44, abs_lat)[..., None])
    land = mix(land, c_boreal, smoothstep(0.46, 0.70, abs_lat)[..., None])
    land = mix(land, c_tundra, smoothstep(0.68, 0.84, abs_lat)[..., None])
    land = mix(land, c_savanna, smoothstep(0.38, 0.64, aridity)[..., None])
    land = mix(land, c_desert, smoothstep(0.62, 0.88, aridity)[..., None])
    tex_v = fbm3(sx, sy, sz, freq=22.0, octaves=3, seed=251) * 0.095
    land = np.clip(land + tex_v[..., None], 0.0, 1.0)
    # High alpine rock & thin crisp snow ridges only on tallest peaks!
    land = mix(land, c_rock, smoothstep(0.48, 0.72, alt)[..., None])
    snow_line = np.clip(0.84 - 0.32 * abs_lat, 0.48, 0.88)
    land = mix(land, c_snow, smoothstep(snow_line - 0.05, snow_line + 0.06, alt)[..., None])

    albedo = mix(ocean, land, land_mask[..., None])

    # Polar sea-ice & Antarctic ice shelf (organic noise-warped edge).
    ice_edge = 0.83 + fbm3(sx, sy, sz, freq=6.0, octaves=4, seed=307) * 0.06
    north_ice = smoothstep(ice_edge - 0.035, ice_edge + 0.035, abs_lat) * (lat > 0)
    south_ice = smoothstep(0.75 + fine_n * 0.045, 0.81 + fine_n * 0.045, abs_lat) * (lat < 0)
    ice_mask = np.clip(np.maximum(north_ice, south_ice), 0.0, 1.0)
    c_ice = np.array([0.89, 0.93, 0.97], dtype=np.float32)
    albedo = mix(albedo, c_ice, ice_mask[..., None])

    albedo_u8 = np.clip(albedo * 255.0, 0, 255).astype(np.uint8)
    earth_albedo_path = OUT_DIR / "earth_albedo.jpg"
    q_alb, kb_alb = save_jpeg(albedo_u8, earth_albedo_path, start_q=90)

    # ---- Swirling Earth Clouds (silky 32-bit RGBA PNG, seamless, soft feathery edges!) ----
    swirl_n = fbm3(sx, sy * 1.4, sz, freq=2.2, octaves=3, seed=401)
    twist = 0.24 * np.sin(lat * 3.0) + swirl_n * 0.28
    ct, st = np.cos(twist), np.sin(twist)
    cx = sx * ct - sz * st
    cz = sx * st + sz * ct
    cy = sy

    # Gentle trade-wind cyclones using unit-sphere Rodrigues' rotation (preserves |c|=1, zero moats!).
    for s_la, s_lo, s_rad, s_dir in [(34, -42, 24, 1.0), (42, 148, 22, 1.0), (-38, 86, 25, -1.0)]:
        bx, by, bz = latlon_vec(s_la, s_lo)
        dot = np.clip(cx * bx + cy * by + cz * bz, -1.0, 1.0)
        ang = np.arccos(dot)
        w_s = np.clip(1.0 - ang / math.radians(s_rad), 0.0, 1.0) ** 2.2
        rot_a = s_dir * w_s * 0.65 * (0.7 + 0.6 * np.clip(swirl_n + 0.5, 0.0, 1.0))
        ca, sa = np.cos(rot_a), np.sin(rot_a)
        kx = by * cz - bz * cy
        ky = bz * cx - bx * cz
        kz = bx * cy - by * cx
        kdv = bx * cx + by * cy + bz * cz
        omc = 1.0 - ca
        nx = cx * ca + kx * sa + bx * kdv * omc
        ny = cy * ca + ky * sa + by * kdv * omc
        nz = cz * ca + kz * sa + bz * kdv * omc
        nl = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
        cx, cy, cz = nx / nl, ny / nl, nz / nl

    c_macro = fbm3(cx, cy * 1.45, cz, freq=2.8, octaves=6, gain=0.53, seed=433)
    c_wisps = fbm3(cx * 1.18, cy * 1.70, cz * 1.18, freq=7.5, octaves=5, gain=0.49, seed=467)
    band_boost = 0.12 * np.exp(-((abs_lat - 0.05) / 0.12) ** 2) + 0.15 * np.exp(-((abs_lat - 0.50) / 0.19) ** 2)
    cloud_raw = c_macro * 0.66 + c_wisps * 0.36 + band_boost
    cloud_alpha = np.clip(smoothstep(-0.01, 0.36, cloud_raw), 0.0, 1.0) ** 1.18
    # Uniform bright pure cloud white so PNG compresses silky-smooth alpha cleanly with ZERO dark halo rings!
    clouds_rgba = np.zeros((H, W, 4), dtype=np.uint8)
    clouds_rgba[..., 0] = 248
    clouds_rgba[..., 1] = 250
    clouds_rgba[..., 2] = 255
    clouds_rgba[..., 3] = np.clip(cloud_alpha * 228.0, 0, 255).astype(np.uint8)
    earth_clouds_path = OUT_DIR / "earth_clouds.png"
    kb_cld = save_png_quant_or_rgba(clouds_rgba, earth_clouds_path)

    # ---- Earth Night Lights (vivid golden coastal megalopolises + inland hubs + highway webs!) ----
    coast_band = np.exp(-((elev - 0.04) / 0.14) ** 2) * land_mask
    habitable = smoothstep(0.84, 0.24, abs_lat) * smoothstep(0.84, 0.22, aridity) * smoothstep(0.72, 0.20, alt)
    metro = np.maximum(0.0, fbm3(sx, sy, sz, freq=5.2, octaves=4, seed=521) + 0.18)
    cluster = smoothstep(0.28, 0.78, fbm3(sx + 2.2, sy, sz - 1.3, freq=16.0, octaves=3, seed=563) * 0.5 + 0.5)
    rng = np.random.default_rng(2026)
    speck_hi = noise3(sx * 138.0, sy * 138.0, sz * 138.0, seed=601)
    speck_lo = noise3(sx * 48.0, sy * 48.0, sz * 48.0, seed=619)
    corridor = np.clip((ridged3(sx, sy, sz, freq=20.0, octaves=3, seed=641) - 0.72) * 4.5, 0.0, 1.0)
    region = np.clip((coast_band * 1.45 + metro * 0.92) * habitable, 0.0, 1.6)
    hotspots = [
        (40, -76, 17, 1.15), (34, -118, 12, 0.95), (49, 5, 20, 1.15), (30, 31, 11, 0.95),
        (22, 78, 20, 1.15), (32, 118, 22, 1.25), (36, 139, 12, 1.05), (-23, -46, 14, 0.92),
        (42, -88, 13, 0.95), (19, -99, 11, 0.85), (14, 121, 9, 0.80), (-34, 151, 10, 0.80),
        (55, 38, 12, 0.90), (6, 4, 10, 0.75),
    ]
    boost = np.zeros((H, W), dtype=np.float32)
    for la, lo, rad, amp in hotspots:
        boost += spherical_blob(sx, sy, sz, la, lo, rad, amp, 1.5)
    region = np.clip(region + boost * land_mask * 0.95, 0.0, 2.0)

    points = smoothstep(0.50, 0.86, speck_hi) * (0.45 + 0.75 * cluster)
    glow = smoothstep(0.42, 0.84, speck_lo) * 0.52 * cluster
    roads = corridor * 0.36 * smoothstep(0.18, 0.85, region)
    intensity = np.clip((points * 1.45 + glow + roads) * np.clip(region, 0.0, 1.4), 0.0, 1.0)
    # Softly mask onto land, outside ice caps, and strictly north of ~56°S (no Antarctica dots).
    lat_norm = lat / (np.pi * 0.5)
    intensity *= smoothstep(0.05, 0.35, land_mask) * (1.0 - ice_mask) * smoothstep(-0.62, -0.50, lat_norm) * (0.82 + 0.18 * rng.random((H, W), dtype=np.float32))
    night_rgb = np.zeros((H, W, 3), dtype=np.float32)
    night_rgb[..., 0] = np.clip(intensity * 1.60, 0.0, 1.0)
    night_rgb[..., 1] = np.clip((intensity ** 1.12) * 1.12, 0.0, 1.0)
    night_rgb[..., 2] = np.clip((intensity ** 1.55) * 0.58, 0.0, 1.0)
    night_rgb += (land_mask * smoothstep(-0.62, -0.50, lat_norm) * 0.012)[..., None] * np.array([0.35, 0.55, 0.95], dtype=np.float32)
    night_u8 = np.clip(night_rgb * 255.0, 0, 255).astype(np.uint8)
    earth_night_path = OUT_DIR / "earth_night.jpg"
    q_ngt, kb_ngt = save_jpeg(night_u8, earth_night_path, start_q=92)

    return {
        "albedo": (albedo, earth_albedo_path, kb_alb, q_alb, seam_rms(albedo_u8)),
        "clouds": (clouds_rgba, earth_clouds_path, kb_cld, seam_rms(clouds_rgba)),
        "night": (night_rgb, earth_night_path, kb_ngt, q_ngt, seam_rms(night_u8)),
    }


# ---------------------------------------------------------------------------
# MOON: basaltic maria, highlands, multi-scale craters + bright rays, bump map
# ---------------------------------------------------------------------------
def build_moon_maps():
    sx, sy, sz, lat, lon = sphere_grid()

    # Vast sweeping lunar maria basalt basins (near-side iconic distribution, soft natural edges).
    maria_blobs = [
        (20, -48, 38, 0.95, 1.35),  # Oceanus Procellarum
        (36, -16, 28, 0.90, 1.40),  # Mare Imbrium
        (26, 18, 22, 0.85, 1.45),   # Mare Serenitatis
        (9, 32, 25, 0.86, 1.40),    # Mare Tranquillitatis
        (17, 59, 17, 0.78, 1.50),   # Mare Crisium
        (-16, -24, 22, 0.76, 1.45), # Mare Nubium
        (-22, -46, 18, 0.72, 1.45), # Mare Humorum
        (-1, 50, 19, 0.68, 1.50),   # Mare Fecunditatis
        (-18, 165, 28, 0.56, 1.45), # South Pole-Aitken
        (24, 138, 18, 0.48, 1.55),
    ]
    warp = fbm3(sx, sy, sz, freq=2.6, octaves=4, seed=701) * 0.22
    wx, wy, wz = sx + warp, sy - warp * 0.65, sz + warp * 0.85
    wl = np.sqrt(wx * wx + wy * wy + wz * wz) + 1e-6
    wx, wy, wz = wx / wl, wy / wl, wz / wl

    maria = np.zeros((H, W), dtype=np.float32)
    for la, lo, rad, amp, sh in maria_blobs:
        maria = np.maximum(maria, spherical_blob(wx, wy, wz, la, lo, rad, amp, sh))
    maria_n = fbm3(sx, sy, sz, freq=5.8, octaves=4, seed=733) * 0.24
    maria_mask = smoothstep(0.14, 0.64, maria + maria_n)

    # Rich multi-scale lunar regolith relief (2K crater rims & ejecta rays).
    hl_macro = fbm3(sx, sy, sz, freq=3.6, octaves=5, seed=751)
    hl_med = fbm3(sx, sy, sz, freq=13.0, octaves=5, seed=773)
    hl_fine = fbm3(sx, sy, sz, freq=38.0, octaves=5, seed=797)
    rim_jitter = fbm3(sx, sy, sz, freq=20.0, octaves=4, seed=809) * 0.16

    height = 0.60 + hl_macro * 0.14 + hl_med * 0.068 + hl_fine * 0.036
    height -= maria_mask * 0.16
    height = mix(height, 0.44 + hl_med * 0.028 + hl_fine * 0.022, maria_mask * 0.58)

    rng = np.random.default_rng(1969)
    ray_albedo = np.zeros((H, W), dtype=np.float32)
    bowl_shade = np.zeros((H, W), dtype=np.float32)

    def add_crater(cx: float, cy: float, cz: float, rad_rad: float, depth_amp: float, with_rays: bool = False):
        nonlocal height, ray_albedo, bowl_shade
        outer_rad = rad_rad * (3.6 if with_rays else 1.75)
        cos_lim = math.cos(min(outer_rad, math.pi * 0.99))
        dot = sx * cx + sy * cy + sz * cz
        mask = dot >= cos_lim
        if not np.any(mask):
            return
        d_raw = np.arccos(np.clip(dot[mask], -1.0, 1.0)) / rad_rad
        d = d_raw * (1.0 + rim_jitter[mask] * 0.35)

        bowl = np.where(d < 0.92, -depth_amp * (1.0 - (d / 0.92) ** 2.2), 0.0)
        rim = depth_amp * 0.46 * np.exp(-((d - 1.0) / 0.19) ** 2)
        skirt = depth_amp * 0.12 * np.exp(-((d - 1.20) / 0.36) ** 2) * (d > 1.0)
        delta_h = bowl + rim + skirt
        if rad_rad >= math.radians(4.2):
            delta_h += depth_amp * 0.32 * np.exp(-(d / 0.17) ** 2)
        height[mask] += delta_h.astype(np.float32)

        # Subtle natural floor darkening + soft eroded rim (no cartoon bright donuts!).
        bowl_shade[mask] = np.maximum(bowl_shade[mask], np.where(d < 0.88, 0.055 * (1.0 - (d / 0.88) ** 2), 0.0).astype(np.float32))
        halo = (0.032 if not with_rays else 0.055) * np.exp(-((d - 1.02) / 0.28) ** 2)
        if with_rays:
            up = np.array([0.0, 1.0, 0.0]) if abs(cy) < 0.9 else np.array([1.0, 0.0, 0.0])
            cvec = np.array([cx, cy, cz])
            t1 = np.cross(up, cvec)
            t1 /= np.linalg.norm(t1)
            t2 = np.cross(cvec, t1)
            vx, vy, vz = sx[mask] - cx, sy[mask] - cy, sz[mask] - cz
            pa = vx * t1[0] + vy * t1[1] + vz * t1[2]
            pb = vx * t2[0] + vy * t2[1] + vz * t2[2]
            theta = np.arctan2(pb, pa)
            # Noise-feathered organic ejecta streaks (no pinwheel sine spokes!).
            streak_n = noise3(np.cos(theta) * 5.0 + cx * 2.0, np.sin(theta) * 5.0 + cy * 2.0, d * 0.7 + cz * 2.0, seed=853)
            streak = np.clip((streak_n - 0.36) * 2.0, 0.0, 1.0)
            ray_fade = np.clip(1.0 - (d_raw - 0.85) / 2.75, 0.0, 1.0) ** 1.5
            halo += 0.16 * streak * ray_fade * (d_raw > 0.88)
        ray_albedo[mask] = np.maximum(ray_albedo[mask], halo.astype(np.float32))

    hero_craters = [
        (-43, -11, 5.2, 0.12, True),
        (10, -20, 4.8, 0.11, True),
        (8, -38, 3.3, 0.095, True),
        (-28, 128, 6.2, 0.12, True),
        (36, 98, 4.8, 0.11, True),
    ]
    for la, lo, deg, dp, rays in hero_craters:
        add_crater(*latlon_vec(la, lo), math.radians(deg), dp, with_rays=rays)

    def sample_sphere_pts(n: int):
        z = rng.uniform(-1.0, 1.0, n)
        phi = rng.uniform(0.0, 2.0 * np.pi, n)
        r = np.sqrt(np.maximum(0.0, 1.0 - z * z))
        return r * np.cos(phi), z, r * np.sin(phi)

    for cx, cy, cz in zip(*sample_sphere_pts(26)):
        deg = float(rng.uniform(4.2, 9.0))
        add_crater(float(cx), float(cy), float(cz), math.radians(deg), float(rng.uniform(0.082, 0.128)), False)
    for cx, cy, cz in zip(*sample_sphere_pts(190)):
        deg = float(rng.uniform(1.8, 4.3))
        add_crater(float(cx), float(cy), float(cz), math.radians(deg), float(rng.uniform(0.048, 0.090)), False)
    for cx, cy, cz in zip(*sample_sphere_pts(900)):
        deg = float(rng.uniform(0.50, 1.80))
        add_crater(float(cx), float(cy), float(cz), math.radians(deg), float(rng.uniform(0.024, 0.056)), False)

    # Smooth normalized heightfield with safe margin so zero crater bowls clip black!
    bump = np.clip((height - 0.16) / 0.80, 0.04, 0.98)
    bump_u8 = np.clip(bump * 255.0, 0, 255).astype(np.uint8)
    moon_bump_path = OUT_DIR / "moon_bump.jpg"
    q_bmp, kb_bmp = save_jpeg(bump_u8, moon_bump_path, start_q=90)

    # Photographic lunar regolith tones: soft gray highlands vs slate basalt maria + micro-speckle.
    tint_n = fbm3(sx + 3.1, sy - 2.0, sz + 1.1, freq=4.5, octaves=4, seed=821)
    c_high = np.array([0.64, 0.63, 0.61], dtype=np.float32)
    c_maria = np.array([0.33, 0.335, 0.355], dtype=np.float32)
    albedo = mix(c_high, c_maria, maria_mask[..., None])
    albedo[..., 0] += tint_n * 0.038 + hl_fine * 0.06
    albedo[..., 1] += tint_n * 0.028 + hl_fine * 0.055
    albedo[..., 2] -= tint_n * 0.012 - hl_fine * 0.05
    albedo *= (0.82 + 0.34 * bump)[..., None]
    albedo -= bowl_shade[..., None]
    albedo += ray_albedo[..., None] * np.array([0.90, 0.89, 0.87], dtype=np.float32)
    albedo = np.clip(albedo, 0.12, 0.92)
    moon_alb_u8 = np.clip(albedo * 255.0, 0, 255).astype(np.uint8)
    moon_alb_path = OUT_DIR / "moon_albedo.jpg"
    q_malb, kb_malb = save_jpeg(moon_alb_u8, moon_alb_path, start_q=90)

    return {
        "albedo": (albedo, moon_alb_path, kb_malb, q_malb, seam_rms(moon_alb_u8)),
        "bump": (bump, moon_bump_path, kb_bmp, q_bmp, seam_rms(bump_u8)),
    }


# ---------------------------------------------------------------------------
# Fast ray-traced sphere terminator previews for visual QA & contact sheet
# ---------------------------------------------------------------------------
def sample_equirect(img: np.ndarray, nx: np.ndarray, ny: np.ndarray, nz: np.ndarray) -> np.ndarray:
    lon = np.arctan2(nz, nx)
    lat = np.arcsin(np.clip(ny, -1.0, 1.0))
    u = ((lon / (2.0 * np.pi)) + 0.5) % 1.0
    v = np.clip(0.5 - (lat / np.pi), 0.0, 1.0 - 1e-6)
    h, w = img.shape[:2]
    x = np.clip((u * w).astype(np.int32), 0, w - 1)
    y = np.clip((v * h).astype(np.int32), 0, h - 1)
    return img[y, x]


def render_sphere_preview(
    out_path: Path,
    albedo: np.ndarray,
    clouds: np.ndarray | None = None,
    night: np.ndarray | None = None,
    bump: np.ndarray | None = None,
    atmosphere: bool = False,
    res: int = 640,
):
    yy, xx = np.mgrid[0:res, 0:res].astype(np.float32)
    px = (xx - res * 0.5) / (res * 0.42)
    py = -(yy - res * 0.5) / (res * 0.42)
    r2 = px * px + py * py
    inside = r2 <= 1.0

    # Deep space subtle starfield backdrop.
    rng = np.random.default_rng(77)
    canvas = np.full((res, res, 3), [0.012, 0.018, 0.032], dtype=np.float32)
    stars = rng.random((res, res)) > 0.996
    canvas[stars] = np.clip(rng.uniform(0.35, 0.95, (int(stars.sum()), 1)), 0.0, 1.0)

    pz = np.sqrt(np.maximum(0.0, 1.0 - r2))
    # Rotate viewing angle slightly so continents/maria read richly.
    yaw = math.radians(-150.0 if night is not None else 18.0)
    cy, sy = math.cos(yaw), math.sin(yaw)
    nx = px * cy + pz * sy
    ny = py
    nz = -px * sy + pz * cy
    sun = np.array([0.78, 0.24, 0.58], dtype=np.float32)
    sun /= np.linalg.norm(sun)
    ndotl = np.clip(px * sun[0] + py * sun[1] + pz * sun[2], -1.0, 1.0)

    if bump is not None:
        # Perturb normal from equirectangular height gradients for crisp crater terminator relief!
        h_s = sample_equirect(bump, nx, ny, nz)
        eps = 0.012
        hx = sample_equirect(bump, nx + eps, ny, nz) - h_s
        hy = sample_equirect(bump, nx, ny + eps, nz) - h_s
        gnx = px - hx * 2.2
        gny = py - hy * 2.2
        gnz = pz
        gl = np.sqrt(gnx * gnx + gny * gny + gnz * gnz) + 1e-6
        ndotl = np.clip((gnx * sun[0] + gny * sun[1] + gnz * sun[2]) / gl, -1.0, 1.0)

    lit = np.clip(ndotl, 0.0, 1.0)
    surf = sample_equirect(albedo, nx, ny, nz)
    shade = lit[..., None] * 1.15 + 0.035

    if clouds is not None:
        cl = sample_equirect(clouds.astype(np.float32) / 255.0, nx, ny, nz)
        ca = cl[..., 3:4]
        surf = surf * (1.0 - ca * 0.92) + cl[..., :3] * (ca * 0.92)

    color = surf * shade
    if night is not None:
        nt = sample_equirect(night, nx, ny, nz)
        dark = smoothstep(0.02, -0.24, ndotl)[..., None]
        color += nt * dark * 1.45

    if atmosphere:
        fresnel = np.clip(1.0 - pz, 0.0, 1.0) ** 3.2
        atmo_lit = smoothstep(-0.25, 0.55, ndotl)
        rim = fresnel * (0.20 + 0.80 * atmo_lit)
        color += rim[..., None] * np.array([0.22, 0.58, 1.0], dtype=np.float32)
        # Outer atmospheric glow halo just outside sphere silhouette.
        outer = (r2 > 1.0) & (r2 < 1.18)
        glow_o = np.clip(1.0 - (np.sqrt(r2) - 1.0) / 0.085, 0.0, 1.0) ** 2.6 * atmo_lit
        canvas[outer] += glow_o[outer, None] * np.array([0.16, 0.48, 0.95], dtype=np.float32) * 0.65

    canvas[inside] = np.clip(color[inside], 0.0, 1.0)
    Image.fromarray(np.clip(canvas * 255.0, 0, 255).astype(np.uint8)).save(out_path, "PNG", optimize=True)


# ---------------------------------------------------------------------------
# Compact 256px procedural PBR micro-maps for foil & asteroid regolith
# ---------------------------------------------------------------------------
def _tileable_fbm(res: int, seed: int, octaves: int = 5) -> np.ndarray:
    rng = np.random.default_rng(seed)
    acc = np.zeros((res, res), dtype=np.float32)
    amp = 1.0
    norm = 0.0
    yy, xx = np.mgrid[0:res, 0:res].astype(np.float32)
    for o in range(octaves):
        cells = 4 * (2 ** o)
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


def _height_to_normal(h: np.ndarray, strength: float = 3.2) -> np.ndarray:
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * strength
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * strength
    nz = np.ones_like(h)
    ln = np.sqrt(dx * dx + dy * dy + nz * nz) + 1e-6
    rgb = np.stack([(-dx / ln) * 0.5 + 0.5, (-dy / ln) * 0.5 + 0.5, (nz / ln) * 0.5 + 0.5], axis=-1)
    return np.clip(rgb * 255.0, 0, 255).astype(np.uint8)


def build_asset_micro_maps():
    res = 256
    # Gold Kapton crinkled MLI foil micro-maps for comm_satellite (upgraded to 512px for v2 crispness).
    foil_res = 512
    foil_dir = REPO_ROOT / "art" / "comm_satellite" / "textures"
    foil_dir.mkdir(parents=True, exist_ok=True)
    h1 = np.abs(_tileable_fbm(foil_res, 91, 5) * 2.0 - 1.0)
    h2 = np.abs(_tileable_fbm(foil_res, 137, 6) * 2.0 - 1.0)
    hf = np.clip(1.0 - (h1 * 0.52 + h2 * 0.48) * 1.55, 0.0, 1.0)
    Image.fromarray(_height_to_normal(hf, 6.2)).save(foil_dir / "foil_norm.png", "PNG", optimize=True)
    rf = np.clip((0.16 + hf * 0.24) * 255.0, 0, 255).astype(np.uint8)
    Image.fromarray(np.stack([rf, rf, rf], axis=-1)).save(foil_dir / "foil_rough.jpg", "JPEG", quality=84, optimize=True)

    # Pitted porous asteroid regolith micro-maps for asteroid_cluster.
    rock_dir = REPO_ROOT / "art" / "asteroid_cluster" / "textures"
    rock_dir.mkdir(parents=True, exist_ok=True)
    hr = _tileable_fbm(res, 303, 5)
    rng = np.random.default_rng(404)
    yy, xx = np.mgrid[0:res, 0:res].astype(np.float32)
    for _ in range(90):
        cx, cy = rng.uniform(0, res), rng.uniform(0, res)
        rad = rng.uniform(4.0, 16.0)
        dx = np.minimum(np.abs(xx - cx), res - np.abs(xx - cx))
        dy = np.minimum(np.abs(yy - cy), res - np.abs(yy - cy))
        d = np.sqrt(dx * dx + dy * dy) / rad
        bowl = np.where(d < 0.9, -0.22 * (1.0 - (d / 0.9) ** 2), 0.0)
        rim = 0.08 * np.exp(-((d - 1.0) / 0.22) ** 2)
        hr += bowl + rim
    hr = (hr - hr.min()) / max(float(hr.max() - hr.min()), 1e-6)
    Image.fromarray(_height_to_normal(hr, 5.5)).save(rock_dir / "rock_norm.png", "PNG", optimize=True)
    rr = np.clip((0.76 + (1.0 - hr) * 0.22) * 255.0, 0, 255).astype(np.uint8)
    Image.fromarray(np.stack([rr, rr, rr], axis=-1)).save(rock_dir / "rock_rough.jpg", "JPEG", quality=80, optimize=True)
    print(
        f"[MICRO] foil_norm={(foil_dir / 'foil_norm.png').stat().st_size / 1024:.1f} KB, "
        f"foil_rough={(foil_dir / 'foil_rough.jpg').stat().st_size / 1024:.1f} KB, "
        f"rock_norm={(rock_dir / 'rock_norm.png').stat().st_size / 1024:.1f} KB, "
        f"rock_rough={(rock_dir / 'rock_rough.jpg').stat().st_size / 1024:.1f} KB"
    )


def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    build_asset_micro_maps()
    earth = build_earth_maps()
    moon = build_moon_maps()

    render_sphere_preview(
        OUT_DIR / "earth_preview.png",
        albedo=earth["albedo"][0],
        clouds=earth["clouds"][0],
        night=earth["night"][0],
        atmosphere=True,
    )
    render_sphere_preview(
        OUT_DIR / "moon_preview.png",
        albedo=moon["albedo"][0],
        bump=moon["bump"][0],
        atmosphere=False,
    )

    records = []
    for name, tup in [
        ("earth_albedo.jpg", earth["albedo"]),
        ("earth_clouds.png", earth["clouds"]),
        ("earth_night.jpg", earth["night"]),
        ("moon_albedo.jpg", moon["albedo"]),
        ("moon_bump.jpg", moon["bump"]),
    ]:
        path = tup[1]
        kb = tup[2]
        rms = tup[-1]
        ok = kb < BUDGET_KB
        rec = {"file": name, "res": f"{W}x{H}", "kb": kb, "budget_ok": ok, "seam_rms": round(rms, 3)}
        if len(tup) == 5:
            rec["jpeg_quality"] = tup[3]
        records.append(rec)
        tag = "PASS" if ok else "OVER"
        print(f"[PLANETS] [{tag}] {name:18s} {W}x{H}  {kb:6.1f} KB  seam_rms={rms:.3f}")

    audit = {
        "asset_id": "planets",
        "budget_kb": BUDGET_KB,
        "resolution": [W, H],
        "maps": records,
        "all_ok": all(r["budget_ok"] for r in records),
    }
    (OUT_DIR / "audit.json").write_text(json.dumps(audit, indent=2) + "\n", encoding="utf-8")
    if not audit["all_ok"]:
        raise SystemExit(f"One or more planetary textures exceeded the {BUDGET_KB:.0f} KB budget!")


if __name__ == "__main__":
    main()
