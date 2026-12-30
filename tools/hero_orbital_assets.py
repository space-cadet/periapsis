"""Generate 3 mobile-budgeted hero orbital GLB assets for Asterion (Blender 4.5.3 LTS).

Run from repository root:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/hero_orbital_assets.py

Optional subset filter:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/hero_orbital_assets.py -- cockpit_interior comm_satellite

Coordinate convention (Blender -> glTF Y-up Godot):
    Blender (X, Y, Z) -> Godot (X, Z, -Y)
    Blender +Y (forward) -> Godot -Z (faces forward!)
    Blender +Z (up)      -> Godot +Y

Assets generated under art/<id>/{<id>.blend,<id>.glb,audit.json,renders/*.png}:
    1. cockpit_interior (< 450 KB): sculpted stealth dash, glare shield, canopy bow frame,
       3 tilted recessed MFD housings (MFD_Left, MFD_Center, MFD_Right), ergonomic flight
       stick (ControlStick), throttle lever (ThrottleLever). Aligned to CockpitView at
       Godot (0, 1.38, -0.52) facing -Z.
    2. asteroid_cluster (< 400 KB): 5 craggy rocky/cratered orbital asteroids/moonlets
       (4.2 - 11.4 m each) arranged with clean fly-through lanes (nodes Asteroid_01..05).
    3. comm_satellite (< 350 KB): ~6.0 m span gold thermal-foil orbital relay satellite,
       parabolic high-gain dish (Dish), solar wings, mast beacon (StatusBeacon).
"""
from __future__ import annotations

from math import cos, pi, radians, sin, sqrt
from pathlib import Path
import random
import sys
import bpy
import bmesh
from mathutils import Euler, Matrix, Vector
import numpy as np

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools"))
import blender_audit

ART_DIR = REPO_ROOT / "art"

BUDGETS_KB = {
    "cockpit_interior": 450.0,
    "asteroid_cluster": 400.0,
    "comm_satellite": 1000.0,
}

# Material palette: (BaseColorRGBA, Metallic, Roughness, EmissionRGBA, EmitStrength, MicroMap)
PALETTE = {
    # Cockpit stealth materials
    "StealthCarbon":   ((0.036, 0.044, 0.056, 1.0), 0.36, 0.50, None, 0.0, "panel"),
    "DashSlate":       ((0.088, 0.106, 0.130, 1.0), 0.58, 0.36, None, 0.0, "panel"),
    "GlareMatte":      ((0.022, 0.026, 0.034, 1.0), 0.10, 0.78, None, 0.0, None),
    "GripGraphite":    ((0.052, 0.058, 0.070, 1.0), 0.28, 0.58, None, 0.0, None),
    "BrushedTi":       ((0.56, 0.62, 0.68, 1.0), 0.88, 0.26, None, 0.0, None),
    "BezelDark":       ((0.055, 0.070, 0.088, 1.0), 0.68, 0.34, None, 0.0, None),
    "MfdScreen":       ((0.015, 0.072, 0.095, 1.0), 0.12, 0.14, (0.04, 0.32, 0.42, 1.0), 1.15, None),
    "CockpitCyan":     ((0.10, 0.84, 1.0, 1.0), 0.0, 0.18, (0.08, 0.86, 1.0, 1.0), 2.1, None),
    "CockpitAmber":    ((1.0, 0.54, 0.10, 1.0), 0.0, 0.18, (1.0, 0.52, 0.08, 1.0), 2.2, None),
    "CockpitRed":      ((0.96, 0.14, 0.08, 1.0), 0.0, 0.20, (0.98, 0.16, 0.08, 1.0), 2.0, None),
    "CockpitMint":     ((0.18, 0.94, 0.62, 1.0), 0.0, 0.18, (0.16, 0.96, 0.64, 1.0), 1.9, None),
    # Comm satellite materials
    "GoldFoil":        ((0.88, 0.62, 0.16, 1.0), 0.96, 0.24, None, 0.0, "foil"),
    "CeramicWhite":    ((0.88, 0.90, 0.93, 1.0), 0.18, 0.34, None, 0.0, None),
    "SatTitanium":     ((0.60, 0.66, 0.72, 1.0), 0.90, 0.24, None, 0.0, None),
    "SatGraphite":     ((0.12, 0.15, 0.19, 1.0), 0.76, 0.34, None, 0.0, None),
    "SolarBlue":       ((0.032, 0.105, 0.31, 1.0), 0.82, 0.20, None, 0.0, None),
    "SolarGrid":       ((0.72, 0.78, 0.84, 1.0), 0.92, 0.22, None, 0.0, None),
    "CopperTrim":      ((0.82, 0.44, 0.18, 1.0), 0.92, 0.28, None, 0.0, None),
    "SatBeaconMat":    ((0.12, 0.88, 1.0, 1.0), 0.0, 0.14, (0.10, 0.90, 1.0, 1.0), 2.6, None),
    "DishFeedGlow":    ((1.0, 0.54, 0.08, 1.0), 0.0, 0.16, (1.0, 0.52, 0.06, 1.0), 2.0, None),
    # Asteroid materials (authentic dark carbonaceous/silicate contrast in orbit)
    "RockBasalt":      ((0.095, 0.092, 0.090, 1.0), 0.08, 0.92, None, 0.0, "rock_dark"),
    "RockSilicate":    ((0.185, 0.155, 0.130, 1.0), 0.10, 0.88, None, 0.0, "rock_warm"),
    "RockRegolith":    ((0.285, 0.268, 0.252, 1.0), 0.06, 0.93, None, 0.0, "rock_pale"),
}


# ---------------------------------------------------------------------------
# Compact bespoke tileable 256px PBR maps (rock regolith + crinkled Kapton foil)
# ---------------------------------------------------------------------------
def _tileable_fbm(res: int, seed: int, octaves: int = 5) -> np.ndarray:
    rng = np.random.default_rng(seed)
    acc = np.zeros((res, res), dtype=np.float32)
    amp = 1.0
    norm = 0.0
    for o in range(octaves):
        cells = 4 * (2 ** o)
        grid = rng.random((cells, cells), dtype=np.float32)
        yy, xx = np.mgrid[0:res, 0:res].astype(np.float32)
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


def ensure_foil_maps() -> tuple[Path, Path]:
    out = ART_DIR / "comm_satellite" / "textures"
    n_path = out / "foil_norm.png"
    r_path = out / "foil_rough.jpg"
    if not (n_path.exists() and r_path.exists()):
        raise FileNotFoundError(f"Missing {n_path} / {r_path}; run /opt/homebrew/bin/python3 tools/generate_planet_textures.py first (or micro-map generator).")
    return n_path, r_path


def ensure_rock_maps() -> tuple[Path, Path]:
    out = ART_DIR / "asteroid_cluster" / "textures"
    n_path = out / "rock_norm.png"
    r_path = out / "rock_rough.jpg"
    if not (n_path.exists() and r_path.exists()):
        raise FileNotFoundError(f"Missing {n_path} / {r_path}; run /opt/homebrew/bin/python3 tools/generate_planet_textures.py first (or micro-map generator).")
    return n_path, r_path


def _attach_custom_pbr(mat, norm_path: Path, rough_path: Path, scale: float, nrm_strength: float):
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf is None:
        return
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (scale, scale, scale)
    nt.links.new(tc.outputs["UV"], mp.inputs["Vector"])

    r_tex = nt.nodes.new("ShaderNodeTexImage")
    r_img = bpy.data.images.load(str(rough_path), check_existing=True)
    r_img.colorspace_settings.name = "Non-Color"
    r_tex.image = r_img
    nt.links.new(mp.outputs["Vector"], r_tex.inputs["Vector"])
    nt.links.new(r_tex.outputs["Color"], bsdf.inputs["Roughness"])

    n_tex = nt.nodes.new("ShaderNodeTexImage")
    n_img = bpy.data.images.load(str(norm_path), check_existing=True)
    n_img.colorspace_settings.name = "Non-Color"
    n_tex.image = n_img
    n_node = nt.nodes.new("ShaderNodeNormalMap")
    n_node.inputs["Strength"].default_value = nrm_strength
    nt.links.new(mp.outputs["Vector"], n_tex.inputs["Vector"])
    nt.links.new(n_tex.outputs["Color"], n_node.inputs["Color"])
    nt.links.new(n_node.outputs["Normal"], bsdf.inputs["Normal"])


# ---------------------------------------------------------------------------
# Common Blender geometry helpers
# ---------------------------------------------------------------------------
def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_mat(name: str, pbr_scale: float = 2.0):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    color, metallic, roughness, emission, emit_strength, micro = PALETTE[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = color
        bsdf.inputs["Metallic"].default_value = metallic
        bsdf.inputs["Roughness"].default_value = roughness
        if emission is not None:
            bsdf.inputs["Emission Color"].default_value = emission
            bsdf.inputs["Emission Strength"].default_value = emit_strength
    if micro == "panel":
        blender_audit.apply_micro_pbr_maps(mat, style="panel", scale=pbr_scale, normal_strength=0.26)
    elif micro == "foil":
        np_p, rp_p = ensure_foil_maps()
        _attach_custom_pbr(mat, np_p, rp_p, scale=pbr_scale, nrm_strength=0.62)
    elif micro in ("rock_dark", "rock_warm", "rock_pale"):
        np_p, rp_p = ensure_rock_maps()
        _attach_custom_pbr(mat, np_p, rp_p, scale=pbr_scale, nrm_strength=0.95)
    return mat


def add_bevel(obj, width=0.008, segments=1, angle_deg=30.0):
    mod = obj.modifiers.new("Bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    mod.angle_limit = radians(angle_deg)


def set_smooth(obj, smooth=True):
    for poly in obj.data.polygons:
        poly.use_smooth = smooth


def add_box(name, loc, size, mat_name, rot=(0.0, 0.0, 0.0), bevel=0.0, segments=1, pbr_scale=2.0):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0.0:
        add_bevel(obj, width=bevel, segments=segments)
    obj.data.materials.append(get_mat(mat_name, pbr_scale))
    return obj


def add_cyl(name, loc, radius, depth, mat_name, rot=(0.0, 0.0, 0.0), verts=16, bevel=0.0, smooth=True, pbr_scale=2.0):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    if bevel > 0.0:
        add_bevel(obj, width=bevel, segments=1)
    obj.data.materials.append(get_mat(mat_name, pbr_scale))
    set_smooth(obj, smooth)
    return obj


def add_cone(name, loc, r1, r2, depth, mat_name, rot=(0.0, 0.0, 0.0), verts=16, smooth=True, pbr_scale=2.0):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(get_mat(mat_name, pbr_scale))
    set_smooth(obj, smooth)
    return obj


def add_icosphere(name, loc, radius, mat_name, subdivisions=2, smooth=False, pbr_scale=2.0):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=subdivisions, radius=radius, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.data.materials.append(get_mat(mat_name, pbr_scale))
    set_smooth(obj, smooth)
    return obj


def add_strut(name, p0, p1, w, h, mat_name, bevel=0.0, pbr_scale=2.0):
    v0 = Vector(p0)
    v1 = Vector(p1)
    mid = (v0 + v1) * 0.5
    vec = v1 - v0
    rot = vec.to_track_quat("Z", "Y").to_euler()
    return add_box(name, mid, (w, h, vec.length), mat_name, rot=rot, bevel=bevel, pbr_scale=pbr_scale)


def add_loft(name, sections, mat_name, close_ends=True, smooth=False, bevel=0.0, pbr_scale=2.0):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    bm = bmesh.new()
    rings = [[bm.verts.new(Vector(pt)) for pt in loop] for loop in sections]
    n = len(rings[0])
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for j in range(n):
            jn = (j + 1) % n
            bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
    if close_ends:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(get_mat(mat_name, pbr_scale))
    if bevel > 0.0:
        add_bevel(obj, width=bevel, segments=1)
    set_smooth(obj, smooth)
    return obj


def join_group(name: str, objs: list, origin=(0.0, 0.0, 0.0), uv_margin: float = 0.015, smart_uv: bool = True):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        bpy.context.view_layer.objects.active = obj
        for mod in list(obj.modifiers):
            try:
                bpy.ops.object.modifier_apply(modifier=mod.name)
            except Exception:
                pass
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = name
    joined.data.name = f"{name}_Mesh"

    ox, oy, oz = origin
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if Vector((ox, oy, oz)).length_squared > 1e-10:
        joined.data.transform(Matrix.Translation((-ox, -oy, -oz)))
        joined.location = Vector((ox, oy, oz))

    if smart_uv:
        bpy.ops.object.select_all(action="DESELECT")
        joined.select_set(True)
        bpy.context.view_layer.objects.active = joined
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.normals_make_consistent(inside=False)
        bpy.ops.uv.smart_project(angle_limit=radians(66.0), island_margin=uv_margin)
        bpy.ops.object.mode_set(mode="OBJECT")
    return joined


def apply_spherical_uv(obj):
    mesh = obj.data
    uv_layer = mesh.uv_layers.new(name="UVMap") if not mesh.uv_layers else mesh.uv_layers.active
    for poly in mesh.polygons:
        for li in poly.loop_indices:
            v = mesh.vertices[mesh.loops[li].vertex_index].co
            vn = v.normalized()
            u = 0.5 + (np.arctan2(vn.y, vn.x) / (2.0 * pi))
            w = 0.5 + (np.arcsin(max(-1.0, min(1.0, vn.z))) / pi)
            uv_layer.data[li].uv = (u, w)


def render_custom_views(out_dir: Path, target: Vector, radius: float, views, pov_shots=None, res_x=720, res_y=520, samples=24, exposure=0.22, add_floor=False):
    out_dir.mkdir(parents=True, exist_ok=True)
    cam_obj, _ = blender_audit.setup_eevee_studio(target, radius, res_x=res_x, res_y=res_y, samples=samples, add_floor=add_floor)
    scene = bpy.context.scene
    scene.view_settings.exposure = exposure
    cam_obj.data.lens = 45.0
    cam_obj.data.clip_start = max(0.02, radius * 0.004)
    cam_obj.data.clip_end = max(250.0, radius * 16.0)
    for obj in scene.objects:
        if obj.type == "LIGHT":
            if obj.name == "FillLight":
                obj.data.energy *= 1.5
            elif obj.name == "RimLight":
                obj.data.energy *= 1.3

    rendered = []
    for name, az_deg, el_deg, mult in views:
        dist = max(radius * mult, 0.35)
        az = radians(az_deg)
        el = radians(el_deg)
        loc = Vector((
            target.x + dist * sin(az) * cos(el),
            target.y - dist * cos(az) * cos(el),
            target.z + dist * sin(el),
        ))
        cam_obj.location = loc
        cam_obj.rotation_euler = (target - loc).to_track_quat("-Z", "Y").to_euler()
        path = out_dir / f"{name}.png"
        scene.render.filepath = str(path)
        bpy.ops.render.render(write_still=True)
        rendered.append(str(path))

    if pov_shots:
        for name, loc, look_at, fov_deg in pov_shots:
            cam_obj.location = Vector(loc)
            cam_obj.rotation_euler = (Vector(look_at) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
            cam_obj.data.lens_unit = "FOV"
            cam_obj.data.angle = radians(fov_deg)
            path = out_dir / f"{name}.png"
            scene.render.filepath = str(path)
            bpy.ops.render.render(write_still=True)
            rendered.append(str(path))
    return rendered


def export_asset(asset_id: str, root_obj, child_objs: list, views, extra_meta: dict = None, pov_shots=None, exposure=0.22):
    out_dir = ART_DIR / asset_id
    out_dir.mkdir(parents=True, exist_ok=True)
    for child in child_objs:
        child.parent = root_obj
        child.matrix_parent_inverse = root_obj.matrix_world.inverted()

    all_objs = [root_obj] + list(child_objs)
    metrics = blender_audit.collect_scene_metrics(all_objs)
    sx, sy, sz = metrics["size_m"]
    budget_kb = BUDGETS_KB[asset_id]
    metrics["asset_id"] = asset_id
    metrics["godot_size_m"] = [sx, sz, sy]
    metrics["nodes"] = [o.name for o in all_objs]
    metrics["root_node"] = root_obj.name
    metrics["budget_kb"] = budget_kb
    if extra_meta:
        metrics.update(extra_meta)

    bpy.ops.wm.save_as_mainfile(filepath=str(out_dir / f"{asset_id}.blend"))
    glb_path = out_dir / f"{asset_id}.glb"
    bpy.ops.object.select_all(action="DESELECT")
    for o in all_objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = root_obj
    bpy.ops.export_scene.gltf(
        filepath=str(glb_path),
        use_selection=True,
        export_format="GLB",
        export_apply=True,
        export_yup=True,
        export_normals=True,
        export_materials="EXPORT",
    )
    glb_kb = round(glb_path.stat().st_size / 1024.0, 1)
    metrics["glb_kb"] = glb_kb
    metrics["budget_ok"] = glb_kb < budget_kb
    tag = "OK" if metrics["budget_ok"] else "OVER BUDGET!"
    print(f"[HERO] {asset_id}: {glb_kb} / {budget_kb:.0f} KB ({tag}) | {metrics['verts']} v / {metrics['tris']} t | godot={metrics['godot_size_m']} m | nodes={metrics['nodes']}")

    target = Vector(metrics["center_m"])
    radius = max(sx, sy, sz) * 0.56
    render_custom_views(out_dir / "renders", target, radius, views, pov_shots=pov_shots, exposure=exposure)
    blender_audit.write_audit_json(out_dir / "audit.json", metrics)
    return metrics


# ---------------------------------------------------------------------------
# 1. cockpit_interior (< 450 KB)
#    Blender +Y = forward (Godot -Z), +Z = up (Godot +Y), +X = right (Godot +X).
#    Aligned directly to CockpitView at Godot (0, 1.38, -0.52) -> Blender (0, 0.52, 1.38).
# ---------------------------------------------------------------------------
def build_mfd_node(node_name: str, center_xyz: tuple, yaw_deg: float, pitch_deg: float, w: float, h: float, accent_mat: str):
    """Build a recessed tilted MFD housing in local space centered at origin, then place node."""
    parts = []
    # Main armored bezel body slightly angled back from pilot.
    parts.append(add_box(f"{node_name}_Shell", (0.0, 0.018, 0.0), (w + 0.030, 0.034, h + 0.030), "DashSlate", bevel=0.005))
    # Four perimeter raised bezel lips creating a crisp physical recess for the screen.
    bt = 0.016
    parts.append(add_box(f"{node_name}_TopLip", (0.0, -0.004, h * 0.5 + bt * 0.45), (w + 0.032, 0.022, bt), "BezelDark", bevel=0.003))
    parts.append(add_box(f"{node_name}_BotLip", (0.0, -0.004, -(h * 0.5 + bt * 0.45)), (w + 0.032, 0.022, bt), "BezelDark", bevel=0.003))
    for sx in (-1, 1):
        parts.append(add_box(f"{node_name}_SideLip_{sx}", (sx * (w * 0.5 + bt * 0.45), -0.004, 0.0), (bt, 0.022, h + 0.004), "BezelDark", bevel=0.003))
    # Recessed glowing MFD glass pane facing -Y (pilot).
    parts.append(add_box(f"{node_name}_Screen", (0.0, 0.002, 0.0), (w, 0.008, h), "MfdScreen", bevel=0.0))
    # Thin emissive accent bar along top edge (cyan / mint / amber coding!).
    parts.append(add_box(f"{node_name}_AccentBar", (0.0, -0.014, h * 0.5 + bt * 0.45), (w * 0.64, 0.004, 0.004), accent_mat, bevel=0.0))
    # Soft-key tactile bezel buttons along bottom lip.
    for i in range(5):
        bx = (i - 2) * (w * 0.16)
        parts.append(add_box(f"{node_name}_Btn_{i}", (bx, -0.015, -(h * 0.5 + bt * 0.45)), (0.014, 0.006, 0.006), "BrushedTi", bevel=0.0))
    # Corner mounting fasteners / bracket wings.
    for sx in (-1, 1):
        parts.append(add_box(f"{node_name}_Mount_{sx}", (sx * (w * 0.5 + 0.020), 0.022, 0.0), (0.012, 0.020, h * 0.55), "StealthCarbon", bevel=0.0))

    mfd = join_group(node_name, parts, origin=(0.0, 0.0, 0.0))
    mfd.location = Vector(center_xyz)
    # Local -Y points toward pilot; tilt back (+X rot lifts front face upward) & yaw inward around Z.
    mfd.rotation_euler = Euler((radians(-pitch_deg), 0.0, radians(yaw_deg)), "XYZ")
    return mfd


def build_cockpit_interior():
    clear_scene()
    sc = 2.6
    dash_parts = []

    # Sculpted stealth main dash tub (swept faceted fairing hugging Shuttle Canopy profile).
    def dash_ring(x, y_back, y_front, z_bot, z_top):
        return [
            (x, y_back, z_bot),
            (x, y_front, z_bot + 0.03),
            (x, y_front + 0.04, z_top - 0.03),
            (x, y_back + 0.06, z_top),
        ]

    # Sweep across X: recessed gentle arc dipping toward wings so pilot has sweeping wraparound cockpit.
    sections = [
        dash_ring(-0.46, 1.00, 1.24, 0.84, 1.02),
        dash_ring(-0.28, 1.08, 1.32, 0.82, 1.04),
        dash_ring(0.00,  1.12, 1.36, 0.80, 1.05),
        dash_ring(0.28,  1.08, 1.32, 0.82, 1.04),
        dash_ring(0.46,  1.00, 1.24, 0.84, 1.02),
    ]
    dash_parts.append(add_loft("MainDashBody", sections, "StealthCarbon", smooth=False, bevel=0.008, pbr_scale=sc))

    # Low-profile sculpted matte glare shield sweeping cleanly above MFD recess line.
    def glare_ring(x, y_back, y_front, z_bot, z_top):
        return [
            (x, y_back, z_bot),
            (x, y_front, z_bot + 0.006),
            (x, y_front, z_top),
            (x, y_back + 0.015, z_top - 0.004),
        ]

    glare_secs = [
        glare_ring(-0.45, 1.06, 1.28, 1.015, 1.048),
        glare_ring(-0.26, 1.13, 1.35, 1.032, 1.068),
        glare_ring(0.00,  1.16, 1.38, 1.038, 1.076),
        glare_ring(0.26,  1.13, 1.35, 1.032, 1.068),
        glare_ring(0.45,  1.06, 1.28, 1.015, 1.048),
    ]
    dash_parts.append(add_loft("GlareShield", glare_secs, "GlareMatte", smooth=False, bevel=0.005, pbr_scale=sc))

    # Crisp brushed-titanium chamfered eyebrow trim line + subtle cyan recessed cove light beneath glare lip.
    for x0, y0, z0, x1, y1, z1 in [
        (-0.44, 1.07, 1.018, -0.26, 1.14, 1.035),
        (-0.26, 1.14, 1.035, 0.00,  1.17, 1.042),
        (0.00,  1.17, 1.042, 0.26,  1.14, 1.035),
        (0.26,  1.14, 1.035, 0.44,  1.07, 1.018),
    ]:
        dash_parts.append(add_strut("GlareTrim", (x0, y0, z0), (x1, y1, z1), 0.012, 0.010, "BrushedTi"))
        dash_parts.append(add_strut("GlareCoveLight", (x0, y0 - 0.004, z0 - 0.009), (x1, y1 - 0.004, z1 - 0.009), 0.004, 0.004, "CockpitCyan"))

    # Central pedestal & knee bolsters framing stick gimbal cleanly.
    dash_parts.append(add_box("CenterConsolePedestal", (0.0, 0.96, 0.88), (0.18, 0.34, 0.16), "DashSlate", bevel=0.008, pbr_scale=sc))
    dash_parts.append(add_box("PedestalTrim", (0.0, 0.84, 0.96), (0.13, 0.12, 0.018), "BrushedTi", bevel=0.003))
    dash_parts.append(add_box("MasterCautionPip", (-0.04, 0.84, 0.972), (0.022, 0.014, 0.006), "CockpitAmber"))
    dash_parts.append(add_box("SystemOkPip", (0.04, 0.84, 0.972), (0.022, 0.014, 0.006), "CockpitMint"))

    # Forward canopy sill coaming tucked under windshield base.
    dash_parts.append(add_box("ForwardCowl", (0.0, 1.34, 0.95), (0.84, 0.16, 0.10), "StealthCarbon", bevel=0.008, pbr_scale=sc))

    # Port & Starboard stepped side consoles with sculpted switchbanks & armored armrests.
    for side in (-1, 1):
        sx = side * 0.44
        dash_parts.append(add_box(f"SideConsole_{side}", (sx, 0.78, 0.92), (0.13, 0.62, 0.14), "StealthCarbon", bevel=0.010, pbr_scale=sc))
        dash_parts.append(add_box(f"SideBezel_{side}", (side * 0.43, 0.80, 0.996), (0.10, 0.54, 0.020), "DashSlate", bevel=0.004, pbr_scale=sc))
        # Tactile toggle banks & tiny backlit indicator pips.
        for k in range(4):
            by = 0.64 + k * 0.09
            dash_parts.append(add_box(f"SwitchBank_{side}_{k}", (side * 0.43, by, 1.010), (0.058, 0.048, 0.012), "BezelDark", bevel=0.002))
            pip_mat = "CockpitAmber" if (side < 0 and k == 2) else ("CockpitMint" if k % 2 == 0 else "CockpitCyan")
            dash_parts.append(add_box(f"SwitchPip_{side}_{k}", (side * 0.405, by, 1.017), (0.008, 0.022, 0.004), pip_mat))
        # Sleek brushed titanium grab rail curving along upper side console outer lip.
        dash_parts.append(add_strut(f"SideRail_{side}", (side * 0.49, 0.56, 0.99), (side * 0.47, 1.05, 1.02), 0.012, 0.012, "BrushedTi"))

        # Angled floor bulkhead footwell cheeks grounding cockpit into shuttle tub.
        dash_parts.append(add_box(f"FootCheek_{side}", (side * 0.41, 1.08, 0.76), (0.09, 0.34, 0.22), "StealthCarbon", rot=(0.0, radians(side * 12), 0.0), bevel=0.006))

    # Sleek canopy bow frame: A-pillars sweeping cleanly around cockpit edge + overhead arched bow.
    for side in (-1, 1):
        p_bot = (side * 0.45, 1.24, 1.02)
        p_mid = (side * 0.43, 1.04, 1.30)
        p_top = (side * 0.34, 0.80, 1.50)
        dash_parts.append(add_strut(f"APillarLow_{side}", p_bot, (side * 0.428, 1.032, 1.312), 0.032, 0.036, "StealthCarbon", bevel=0.004))
        dash_parts.append(add_strut(f"APillarHi_{side}", (side * 0.432, 1.048, 1.292), p_top, 0.030, 0.034, "StealthCarbon", bevel=0.004))
        # Crisp titanium structural spine trim inside each pillar.
        dash_parts.append(add_strut(f"APillarTrim_{side}", (p_bot[0] - side * 0.014, p_bot[1] - 0.010, p_bot[2]), (p_top[0] - side * 0.012, p_top[1] - 0.010, p_top[2]), 0.007, 0.008, "BrushedTi"))
        # Corner gusset brace tying A-pillar into glare brow.
        dash_parts.append(add_box(f"PillarGusset_{side}", (side * 0.44, 1.20, 1.05), (0.044, 0.072, 0.044), "DashSlate", bevel=0.004))

    # Sculpted curved overhead canopy bow arch (6 faceted segments, clear above CockpitView eye height 1.38 m!).
    bow_pts = []
    for i in range(7):
        t = (i / 6.0) * 2.0 - 1.0  # -1..+1
        bx = t * 0.34
        bz = 1.50 + (1.0 - t * t) * 0.055
        by = 0.80 - (1.0 - t * t) * 0.025
        bow_pts.append((bx, by, bz))
    for i in range(len(bow_pts) - 1):
        dash_parts.append(add_strut(f"CanopyBow_{i}", bow_pts[i], bow_pts[i + 1], 0.028, 0.032, "StealthCarbon", bevel=0.004))
    # Subtle overhead cockpit dome indicator pip centered on bow arch.
    dash_parts.append(add_box("BowModule", (0.0, 0.775, 1.545), (0.14, 0.044, 0.024), "DashSlate", bevel=0.004))
    dash_parts.append(add_box("BowStatusStrip", (0.0, 0.752, 1.545), (0.064, 0.004, 0.005), "CockpitCyan"))

    # Twin recessed rudder foot pedals tucked deep in footwell.
    for side in (-1, 1):
        dash_parts.append(add_box(f"Pedal_{side}", (side * 0.16, 1.22, 0.81), (0.075, 0.018, 0.105), "BrushedTi", rot=(radians(-28), 0, 0), bevel=0.003))

    cockpit_root = join_group("CockpitDash", dash_parts, origin=(0.0, 0.0, 0.0))

    # Three tilted recessed MFD housings (separate articulated nodes matching shuttle_dock.gd naming intent).
    mfd_left = build_mfd_node("MFD_Left", (-0.27, 1.07, 1.115), yaw_deg=-17.0, pitch_deg=20.0, w=0.22, h=0.135, accent_mat="CockpitCyan")
    mfd_center = build_mfd_node("MFD_Center", (0.00, 1.105, 1.110), yaw_deg=0.0, pitch_deg=20.0, w=0.23, h=0.138, accent_mat="CockpitMint")
    mfd_right = build_mfd_node("MFD_Right", (0.27, 1.07, 1.115), yaw_deg=17.0, pitch_deg=20.0, w=0.22, h=0.135, accent_mat="CockpitAmber")

    # Ergonomic dark-graphite flight stick (pivot at Godot (0.24, 0.86, -0.82) -> Blender (0.24, 0.82, 0.86)).
    stick_parts = []
    # Flared rubberized gimbal boot + brushed collar ring.
    stick_parts.append(add_cone("StickBoot", (0.0, 0.0, 0.030), 0.056, 0.030, 0.060, "StealthCarbon", verts=12, smooth=True))
    stick_parts.append(add_cyl("StickCollar", (0.0, 0.0, 0.060), 0.028, 0.014, "BrushedTi", verts=12, smooth=True))
    # Lofted sculpted ergonomic pistol grip curving gently back toward pilot wrist.
    def grip_ring(cy, cz, rx, ry, lean=0.0):
        return [(rx * cos(2 * pi * i / 10), cy + ry * sin(2 * pi * i / 10) + lean, cz) for i in range(10)]
    grip_secs = [
        grip_ring(0.0, 0.064, 0.017, 0.022),
        grip_ring(-0.006, 0.110, 0.021, 0.026),
        grip_ring(-0.010, 0.155, 0.023, 0.029),
        grip_ring(-0.004, 0.200, 0.022, 0.032),
        grip_ring(0.004, 0.228, 0.026, 0.035),
    ]
    stick_parts.append(add_loft("StickGripBody", grip_secs, "GripGraphite", smooth=True))
    # Palm-rest flared shelf on starboard side.
    stick_parts.append(add_box("PalmShelf", (0.024, -0.006, 0.105), (0.032, 0.042, 0.012), "DashSlate", bevel=0.003))
    # Angled control head with dual hat switches, red master weapon button, amber forward trigger!
    stick_parts.append(add_box("StickHead", (0.0, 0.004, 0.238), (0.044, 0.058, 0.026), "DashSlate", rot=(radians(-16), 0, 0), bevel=0.005))
    stick_parts.append(add_cyl("HatMain", (-0.006, -0.012, 0.256), 0.009, 0.010, "BrushedTi", verts=8, smooth=False))
    stick_parts.append(add_cyl("HatTrim", (0.012, -0.004, 0.252), 0.006, 0.008, "CockpitCyan", verts=8, smooth=False))
    stick_parts.append(add_box("WeaponBtn", (-0.012, 0.018, 0.252), (0.012, 0.014, 0.010), "CockpitRed", bevel=0.002))
    stick_parts.append(add_box("Trigger", (0.0, 0.026, 0.184), (0.010, 0.018, 0.030), "CockpitAmber", rot=(radians(22), 0, 0), bevel=0.002))
    control_stick = join_group("ControlStick", stick_parts, origin=(0.0, 0.0, 0.0))
    control_stick.location = Vector((0.24, 0.82, 0.86))

    # Port-side ergonomic throttle quadrant & lever (pivot at Godot (-0.32, 1.04, -0.80) -> Blender (-0.32, 0.80, 1.04)).
    th_parts = []
    th_parts.append(add_box("ThrottleBase", (0.0, 0.0, -0.012), (0.072, 0.165, 0.036), "DashSlate", bevel=0.005))
    th_parts.append(add_box("ThrottleSlot", (0.0, 0.0, 0.007), (0.018, 0.125, 0.006), "GlareMatte"))
    # Detent index marks flanking slot.
    for dy in (-0.045, -0.015, 0.015, 0.045):
        th_parts.append(add_box(f"Detent_{dy:.2f}", (0.022, dy, 0.009), (0.012, 0.004, 0.004), "BrushedTi"))
    # Swept lever arm tilted slightly forward into cruise detent.
    th_parts.append(add_strut("ThrottleArmL", (-0.018, 0.0, 0.0), (-0.018, 0.028, 0.098), 0.012, 0.020, "BrushedTi", bevel=0.002))
    th_parts.append(add_strut("ThrottleArmR", (0.018, 0.0, 0.0), (0.018, 0.028, 0.098), 0.012, 0.020, "BrushedTi", bevel=0.002))
    # Split-T ergonomic graphite throttle handle with subtle amber cruise detent LED.
    th_parts.append(add_cyl("ThrottleBar", (0.0, 0.030, 0.105), 0.020, 0.108, "GripGraphite", rot=(0.0, radians(90), 0.0), verts=12, smooth=True))
    th_parts.append(add_box("ThrottleCapL", (-0.056, 0.030, 0.105), (0.010, 0.046, 0.038), "DashSlate", bevel=0.003))
    th_parts.append(add_box("ThrottleCapR", (0.056, 0.030, 0.105), (0.010, 0.046, 0.038), "DashSlate", bevel=0.003))
    th_parts.append(add_box("ThrottleLed", (0.0, 0.012, 0.118), (0.054, 0.005, 0.005), "CockpitAmber"))
    throttle_lever = join_group("ThrottleLever", th_parts, origin=(0.0, 0.0, 0.0))
    throttle_lever.location = Vector((-0.32, 0.80, 1.04))

    return export_asset(
        "cockpit_interior",
        cockpit_root,
        [mfd_left, mfd_center, mfd_right, control_stick, throttle_lever],
        views=[
            ("three_quarter", -34, 20, 2.25),
            ("side_profile", 90, 10, 2.55),
            ("controls_closeup", 22, 14, 1.80),
        ],
        pov_shots=[
            # Exact Godot CockpitView camera: (0, 1.38, -0.52) -> Blender (0, 0.52, 1.38) looking +Y, FOV 78 vertical!
            ("pilot_pov", (0.0, 0.52, 1.38), (0.0, 1.60, 1.18), 96.0),
        ],
        extra_meta={
            "articulated_nodes": ["MFD_Left", "MFD_Center", "MFD_Right", "ControlStick", "ThrottleLever"],
            "cockpit_view_godot_m": [0.0, 1.38, -0.52],
            "facing_godot": "-Z (Blender +Y)",
        },
        exposure=0.38,
    )


# ---------------------------------------------------------------------------
# 2. asteroid_cluster (< 400 KB)
#    5 sculpted craggy cratered asteroids/moonlets (4.3 - 11.4 m each)
# ---------------------------------------------------------------------------
def _make_asteroid_mesh(name: str, radii_xyz: tuple, subdiv: int, seed: int, mat_name: str, craters: int, pbr_scale: float):
    rng = random.Random(seed)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=subdiv, radius=1.0, location=(0.0, 0.0, 0.0))
    obj = bpy.context.active_object
    obj.name = name

    # Random cleavage planes for angular rocky facets.
    planes = []
    for _ in range(7):
        n = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))).normalized()
        planes.append((n, rng.uniform(0.68, 0.90)))

    # Multi-frequency harmonic ridge directions.
    harmonics = [
        (Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))).normalized(), rng.uniform(2.2, 5.2), rng.uniform(0, 6.28), rng.uniform(0.06, 0.14))
        for _ in range(8)
    ]

    # Impact craters on unit sphere (direction, angular radius, depth).
    crater_list = []
    for i in range(craters):
        cdir = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))).normalized()
        rad = rng.uniform(0.28, 0.56) if i < 3 else rng.uniform(0.16, 0.30)
        dep = rng.uniform(0.16, 0.28) if i < 3 else rng.uniform(0.08, 0.15)
        crater_list.append((cdir, rad, dep))

    rx, ry, rz = radii_xyz
    mesh = obj.data
    for v in mesh.vertices:
        d = v.co.normalized()
        r = 1.0
        # Ridged craggy angular displacement.
        for hdir, freq, ph, amp in harmonics:
            wave = abs(sin(d.dot(hdir) * freq + ph))
            r -= wave * amp * 0.65
        # Soft rocky planar cleavage flattening.
        for pn, pdist in planes:
            proj = d.dot(pn)
            if proj > pdist:
                r = min(r, pdist / max(proj, 0.1) + 0.14 * (r - pdist / max(proj, 0.1)))
        # Real carved bowl + raised lip craters!
        for cdir, crad, cdep in crater_list:
            dot = max(-1.0, min(1.0, d.dot(cdir)))
            ang = float(np.arccos(dot))
            if ang < crad * 1.45:
                u = ang / crad
                if u < 0.88:
                    r -= cdep * (1.0 - (u / 0.88) ** 2.2)
                r += cdep * 0.34 * np.exp(-((u - 1.0) / 0.20) ** 2)
        r = max(0.42, r)
        v.co = Vector((d.x * rx * r, d.y * ry * r, d.z * rz * r))

    mesh.name = f"{name}_Mesh"
    mesh.update()
    set_smooth(obj, False)  # Crisp rocky facets catch directional sunlight sharply in orbit!
    apply_spherical_uv(obj)
    obj.data.materials.append(get_mat(mat_name, pbr_scale))
    return obj


def build_asteroid_cluster():
    clear_scene()
    ensure_rock_maps()

    specs = [
        # (node_name, loc, target_max_span_m, radii_ratio, subdiv, seed, mat_name, craters, rot_deg)
        ("Asteroid_01", (0.0, 0.0, 0.0),      11.6, (1.00, 0.78, 0.66), 3, 101, "RockBasalt",   11, (14, -22, 18)),
        ("Asteroid_02", (13.8, 4.4, 3.8),      8.8, (1.00, 0.74, 0.64), 3, 202, "RockSilicate",  8, (-18, 35, 42)),
        ("Asteroid_03", (-12.2, -3.2, 4.8),    6.8, (1.00, 0.86, 0.76), 2, 303, "RockRegolith",  8, (26, 12, -30)),
        ("Asteroid_04", (6.2, -10.4, -4.4),    5.4, (1.00, 0.76, 0.70), 2, 404, "RockBasalt",    6, (44, -14, 15)),
        ("Asteroid_05", (-6.8, 9.6, -3.0),     4.3, (1.00, 0.75, 0.66), 2, 505, "RockSilicate",  5, (-32, 28, -50)),
    ]

    rocks = []
    rock_dims = {}
    for name, loc, target_span, ratio, sub, seed, mat_name, crat, rdeg in specs:
        rock = _make_asteroid_mesh(name, ratio, sub, seed, mat_name, crat, pbr_scale=2.4)
        rock.location = Vector(loc)
        rock.rotation_euler = Euler(tuple(radians(a) for a in rdeg), "XYZ")
        bpy.ops.object.select_all(action="DESELECT")
        rock.select_set(True)
        bpy.context.view_layer.objects.active = rock
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        # Normalize exact max span after displacement/cleavage so every asteroid stays strictly inside 4-12 m!
        cur_max = max(rock.dimensions.x, rock.dimensions.y, rock.dimensions.z, 1e-4)
        s_fac = target_span / cur_max
        rock.scale = (s_fac, s_fac, s_fac)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        dims = [round(rock.dimensions.x, 2), round(rock.dimensions.z, 2), round(rock.dimensions.y, 2)]
        rock_dims[name] = max(dims)
        rocks.append(rock)

    # Empty parent node preserves individual local origins so Godot can spin each asteroid independently.
    root = bpy.data.objects.new("AsteroidCluster", None)
    bpy.context.scene.collection.objects.link(root)

    return export_asset(
        "asteroid_cluster",
        root,
        rocks,
        views=[
            ("front", 0, 12, 3.10),
            ("three_quarter", 36, 20, 3.25),
            ("top", 10, 68, 3.05),
            ("back", 162, 16, 3.15),
        ],
        extra_meta={
            "asteroid_count": len(rocks),
            "asteroid_spans_m": rock_dims,
            "articulated_nodes": [r.name for r in rocks],
        },
        exposure=0.06,
    )


# ---------------------------------------------------------------------------
# 3. comm_satellite (< 350 KB)
#    ~6.0 m span, gold thermal foil bus, parabolic dish (Dish), StatusBeacon
# ---------------------------------------------------------------------------
def build_parabolic_dish_shell(name: str, radius: float, depth: float, thickness: float, segs: int, rings: int, mat_name: str):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    bm = bmesh.new()

    front_rings = []
    back_rings = []
    for ri in range(1, rings + 1):
        t = ri / rings
        r = radius * t
        z = depth * (t * t)
        fr = [bm.verts.new(Vector((r * cos(2 * pi * i / segs), r * sin(2 * pi * i / segs), z))) for i in range(segs)]
        br = [bm.verts.new(Vector((r * cos(2 * pi * i / segs), r * sin(2 * pi * i / segs), z - thickness))) for i in range(segs)]
        front_rings.append(fr)
        back_rings.append(br)

    vf_ctr = bm.verts.new(Vector((0.0, 0.0, 0.0)))
    vb_ctr = bm.verts.new(Vector((0.0, 0.0, -thickness)))
    for i in range(segs):
        jn = (i + 1) % segs
        bm.faces.new((vf_ctr, front_rings[0][i], front_rings[0][jn]))
        bm.faces.new((vb_ctr, back_rings[0][jn], back_rings[0][i]))

    for ri in range(rings - 1):
        f0, f1 = front_rings[ri], front_rings[ri + 1]
        b0, b1 = back_rings[ri], back_rings[ri + 1]
        for i in range(segs):
            jn = (i + 1) % segs
            bm.faces.new((f0[i], f1[i], f1[jn], f0[jn]))
            bm.faces.new((b0[i], b0[jn], b1[jn], b1[i]))

    # Close outer rim lip.
    fo, bo = front_rings[-1], back_rings[-1]
    for i in range(segs):
        jn = (i + 1) % segs
        bm.faces.new((fo[i], bo[i], bo[jn], fo[jn]))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(get_mat(mat_name))
    set_smooth(obj, True)
    return obj


def add_hollow_nozzle(name, loc, r_throat, r_exit, length, thickness, mat_name, rot=(0.0, 0.0, 0.0), verts=14, pbr_scale=2.0):
    profile = [
        (r_throat, 0.0),
        (r_exit, length),
        (r_exit - thickness, length),
        (r_throat - thickness, 0.0),
    ]
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    bm = bmesh.new()
    rings = [[bm.verts.new(Vector((r * cos(2 * pi * i / verts), r * sin(2 * pi * i / verts), z))) for i in range(verts)] for r, z in profile]
    m = len(rings)
    for k in range(m):
        r0, r1 = rings[k], rings[(k + 1) % m]
        for i in range(verts):
            inext = (i + 1) % verts
            bm.faces.new((r0[i], r0[inext], r1[inext], r1[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj.location = loc
    obj.rotation_euler = rot
    obj.data.materials.append(get_mat(mat_name, pbr_scale))
    set_smooth(obj, True)
    return obj


def build_comm_satellite():
    """comm_satellite v2: ribbed parabolic high-gain dish with tripod feed struts,
    crinkled 512px Kapton gold foil detail, detailed solar wing bus/grid, RCS thruster quads."""
    clear_scene()
    ensure_foil_maps()
    bus_parts = []

    # Octagonal gold Kapton MLI spacecraft bus core (~1.16 x 1.08 x 1.38 m) with bevelled foil seams
    bus_parts.append(add_cyl("GoldBusCore", (0.0, 0.0, 0.0), 0.62, 1.34, "GoldFoil", verts=8, bevel=0.028, smooth=False, pbr_scale=2.4))
    # Faceted thermal foil blanket seam strips & vertical corner tape
    for k in range(8):
        ang = radians(k * 45.0 + 22.5)
        ca, sa = cos(ang), sin(ang)
        bus_parts.append(add_box(f"FoilCornerTape_{k}", (0.60 * ca, 0.60 * sa, 0.0), (0.045, 0.045, 1.32), "CopperTrim", rot=(0.0, 0.0, ang)))
    # Top and bottom chamfered structural titanium decks framing foil blanket cleanly
    bus_parts.append(add_cyl("BusDeckTop", (0.0, 0.0, 0.70), 0.68, 0.10, "SatTitanium", verts=8, bevel=0.018, smooth=False))
    bus_parts.append(add_cyl("BusDeckBot", (0.0, 0.0, -0.70), 0.68, 0.10, "SatTitanium", verts=8, bevel=0.018, smooth=False))
    for z_b in (-0.42, 0.0, 0.42):
        bus_parts.append(add_cyl(f"BusTrim_{z_b:.2f}", (0.0, 0.0, z_b), 0.645, 0.052, "CopperTrim", verts=8, smooth=False))

    # Aft/front louvered radiator & optical star-tracker baffle
    bus_parts.append(add_box("RadiatorPlate", (0.0, -0.60, 0.0), (0.58, 0.06, 0.78), "CeramicWhite", bevel=0.008))
    for k in range(5):
        zr = -0.28 + k * 0.14
        bus_parts.append(add_box(f"RadLouver_{k}", (0.0, -0.645, zr), (0.50, 0.032, 0.030), "SatTitanium"))
    bus_parts.append(add_cyl("StarTrackerHood", (-0.34, 0.60, 0.24), 0.125, 0.30, "SatGraphite", rot=(radians(-65), 0, radians(-20)), verts=16, smooth=True))
    bus_parts.append(add_cyl("OpticalAperture", (0.30, 0.58, -0.18), 0.16, 0.18, "SatGraphite", rot=(radians(90), 0, 0), verts=16, smooth=True))
    bus_parts.append(add_cyl("OpticalLens", (0.30, 0.67, -0.18), 0.115, 0.025, "SolarBlue", rot=(radians(90), 0, 0), verts=16, smooth=True))

    # Lower maneuvering apogee engine bell + 4 corner RCS thruster quads (twin hollow nozzles each!)
    bus_parts.append(add_cyl("PropRing", (0.0, 0.0, -0.80), 0.28, 0.12, "SatGraphite", verts=16, smooth=True))
    bus_parts.append(add_hollow_nozzle("ThrusterBell", (0.0, 0.0, -0.84), 0.11, 0.26, 0.30, 0.022, "SatTitanium", rot=(radians(180), 0.0, 0.0), verts=18))
    for i in range(4):
        ang = radians(i * 90 + 45)
        ca, sa = cos(ang), sin(ang)
        pod_c = Vector((0.58 * ca, 0.58 * sa, -0.56))
        bus_parts.append(add_box(f"RCSPod_{i}", pod_c, (0.16, 0.16, 0.18), "SatGraphite", rot=(0, 0, ang), bevel=0.012))
        # Radial nozzle + vertical attitude control hollow nozzle per corner quad
        bus_parts.append(add_hollow_nozzle(
            f"RCSRad_{i}", pod_c + Vector((0.08 * ca, 0.08 * sa, 0.0)),
            0.022, 0.048, 0.095, 0.008, "SatTitanium", rot=(0.0, radians(90), ang), verts=10,
        ))
        bus_parts.append(add_hollow_nozzle(
            f"RCSVert_{i}", pod_c + Vector((0.0, 0.0, -0.09)),
            0.020, 0.044, 0.085, 0.008, "SatTitanium", rot=(radians(180), 0.0, ang), verts=10,
        ))

    # Twin swept 3-panel articulated solar wings spanning EXACTLY 6.00 m (X in [-3.00, +3.00])
    for sx in (-1, 1):
        bus_parts.append(add_cyl(f"SolarDrive_{sx}", (sx * 0.68, 0.0, 0.0), 0.13, 0.26, "SatTitanium", rot=(0, radians(90), 0), verts=16))
        bus_parts.append(add_strut(f"YokeTop_{sx}", (sx * 0.72, 0.0, 0.06), (sx * 1.06, 0.0, 0.36), 0.040, 0.040, "SatTitanium"))
        bus_parts.append(add_strut(f"YokeBot_{sx}", (sx * 0.72, 0.0, -0.06), (sx * 1.06, 0.0, -0.36), 0.040, 0.040, "SatTitanium"))
        bus_parts.append(add_box(f"YokeHarness_{sx}", (sx * 0.90, -0.02, 0.0), (0.34, 0.032, 0.032), "CopperTrim"))
        bus_parts.append(add_box(f"WingSpine_{sx}", (sx * 2.00, -0.044, 0.0), (1.94, 0.038, 0.062), "SatTitanium"))
        for p_idx in range(3):
            px = sx * (1.36 + p_idx * 0.64)
            bus_parts.append(add_box(f"WingFrame_{sx}_{p_idx}", (px, -0.026, 0.0), (0.60, 0.026, 0.96), "SatGraphite", bevel=0.005))
            bus_parts.append(add_box(f"WingCell_{sx}_{p_idx}", (px, -0.002, 0.0), (0.55, 0.018, 0.89), "SolarBlue"))
            # Detailed 2x4 photovoltaic cell sub-grid silver busbars facing +Y (hero front side!)
            for bx in (-0.14, 0.0, 0.14):
                bus_parts.append(add_box(f"CellGridX_{sx}_{p_idx}_{bx:.2f}", (px + bx, 0.009, 0.0), (0.009, 0.006, 0.88), "SolarGrid"))
            for bz in (-0.30, -0.10, 0.10, 0.30):
                bus_parts.append(add_box(f"CellGridZ_{sx}_{p_idx}_{bz:.2f}", (px, 0.009, bz), (0.55, 0.006, 0.010), "SolarGrid"))
            if p_idx < 2:
                hx = sx * (1.68 + p_idx * 0.64)
                for hz in (-0.35, 0.0, 0.35):
                    bus_parts.append(add_cyl(f"Hinge_{sx}_{p_idx}_{hz:.2f}", (hx, -0.022, hz), 0.026, 0.088, "CopperTrim", rot=(radians(90), 0, 0), verts=10))
        bus_parts.append(add_box(f"WingTip_{sx}", (sx * 2.98, -0.010, 0.0), (0.04, 0.048, 0.76), "CopperTrim", bevel=0.004))

    # Upper gimbal pedestal supporting separate articulated Dish node cleanly clear of bus rim
    bus_parts.append(add_cyl("DishPedestal", (0.0, 0.14, 0.90), 0.095, 0.38, "SatTitanium", verts=14))
    bus_parts.append(add_box("DishGimbalFork", (0.0, 0.16, 1.12), (0.30, 0.15, 0.15), "SatGraphite", bevel=0.010))

    # Secondary telemetry mast aft-top (-Y) holding StatusBeacon orb clear of dish sweep
    bus_parts.append(add_cyl("BeaconMast", (-0.32, -0.34, 1.12), 0.032, 0.84, "SatTitanium", verts=10))
    bus_parts.append(add_cyl("OmniWhip", (0.38, -0.30, 1.06), 0.015, 0.74, "CeramicWhite", verts=8))
    bus_parts.append(add_box("SbandBox", (0.38, -0.30, 0.76), (0.17, 0.17, 0.13), "GoldFoil", bevel=0.008))

    sat_root = join_group("SatelliteBus", bus_parts, origin=(0.0, 0.0, 0.0))

    # Separate articulated Dish node: 32-seg ribbed parabolic dish + 10 radial ribs + tripod feed struts
    dish_parts = []
    dish_parts.append(build_parabolic_dish_shell("ParabolicBowl", radius=0.70, depth=0.24, thickness=0.034, segs=32, rings=6, mat_name="CeramicWhite"))
    dish_parts.append(add_cyl("DishBackHub", (0.0, 0.0, -0.06), 0.20, 0.11, "SatGraphite", verts=16))
    for i in range(10):
        ang = radians(i * 36.0)
        ca, sa = cos(ang), sin(ang)
        dish_parts.append(add_strut(f"DishRib_{i}", (0.15 * ca, 0.15 * sa, -0.055), (0.66 * ca, 0.66 * sa, 0.18), 0.024, 0.028, "SatTitanium"))
    # Outer stiffening hoop segments around convex rim
    for i in range(16):
        a0, a1 = radians(i * 22.5), radians((i + 1) * 22.5)
        dish_parts.append(add_strut(
            f"DishRim_{i}", (0.68 * cos(a0), 0.68 * sin(a0), 0.20),
            (0.68 * cos(a1), 0.68 * sin(a1), 0.20), 0.022, 0.026, "SatGraphite",
        ))
    # Tripod RF feed horn struts with corner brackets converging on coaxial feed horn + subreflector
    focal = Vector((0.0, 0.0, 0.58))
    for i in range(3):
        ang = radians(i * 120 + 90)
        rim = Vector((0.60 * cos(ang), 0.60 * sin(ang), 0.16))
        dish_parts.append(add_strut(f"FeedLeg_{i}", rim, focal, 0.020, 0.020, "SatTitanium"))
        dish_parts.append(add_box(f"FeedBracket_{i}", rim + Vector((0.0, 0.0, 0.01)), (0.055, 0.055, 0.045), "SatGraphite"))
    dish_parts.append(add_cyl("FeedHorn", (0.0, 0.0, 0.58), 0.082, 0.13, "CopperTrim", verts=16))
    dish_parts.append(add_cyl("FeedEmitter", (0.0, 0.0, 0.50), 0.056, 0.032, "DishFeedGlow", verts=16))
    dish_parts.append(add_cyl("FeedSubCap", (0.0, 0.0, 0.65), 0.068, 0.024, "CeramicWhite", verts=16))
    dish_node = join_group("Dish", dish_parts, origin=(0.0, 0.0, 0.0))
    dish_node.location = Vector((0.0, 0.28, 1.38))
    dish_node.rotation_euler = Euler((radians(-70.0), 0.0, 0.0), "XYZ")

    # Separate articulated StatusBeacon node atop telemetry mast
    beacon_parts = [
        add_cyl("BeaconBase", (0.0, 0.0, -0.05), 0.072, 0.06, "SatGraphite", verts=12),
        add_icosphere("BeaconGlowOrb", (0.0, 0.0, 0.03), 0.075, "SatBeaconMat", subdivisions=2, smooth=True),
        add_cyl("BeaconCrown", (0.0, 0.0, 0.10), 0.050, 0.024, "SatTitanium", verts=12),
    ]
    beacon_node = join_group("StatusBeacon", beacon_parts, origin=(0.0, 0.0, 0.0))
    beacon_node.location = Vector((-0.32, -0.34, 1.56))

    return export_asset(
        "comm_satellite",
        sat_root,
        [dish_node, beacon_node],
        views=[
            ("front", 180, 14, 2.75),
            ("three_quarter", 142, 22, 2.80),
            ("side", 90, 12, 2.85),
            ("back_three_quarter", 34, 18, 2.80),
        ],
        extra_meta={
            "version": 2,
            "span_m": 6.00,
            "articulated_nodes": ["Dish", "StatusBeacon"],
        },
        exposure=0.30,
    )


BUILDERS = {
    "cockpit_interior": build_cockpit_interior,
    "asteroid_cluster": build_asteroid_cluster,
    "comm_satellite": build_comm_satellite,
}


def main():
    targets = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(BUILDERS.keys())
    results = []
    for aid in targets:
        if aid not in BUILDERS:
            print(f"[HERO] Unknown asset id: {aid}", file=sys.stderr)
            sys.exit(1)
        results.append(BUILDERS[aid]())

    print("\n=== HERO ORBITAL ASSETS SUMMARY ===")
    over = []
    for r in results:
        tag = "PASS" if r["budget_ok"] else "FAIL"
        print(f"  [{tag}] {r['asset_id']:18s} {r['glb_kb']:6.1f} / {r['budget_kb']:.0f} KB | {r['verts']:5d} v / {r['tris']:5d} t | godot={r['godot_size_m']} m | nodes={r['nodes']}")
        if not r["budget_ok"]:
            over.append(r["asset_id"])
    if over:
        print(f"ERROR: Assets exceeded mobile GLB budget: {over}", file=sys.stderr)
        sys.exit(2)


if __name__ == "__main__":
    main()
