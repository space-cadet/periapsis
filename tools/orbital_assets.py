"""Generate 5 mobile-budgeted (<600 KB) external orbital GLB assets for Asterion.

Run from repository root:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/orbital_assets.py

Optional subset filter (rebuild specific IDs):
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/orbital_assets.py -- orbital_gate bay_door

Coordinate convention (Blender -> glTF Y-up Godot):
    Blender (X, Y, Z) -> Godot (X, Z, -Y)
    Blender -Y (front toward audit camera) -> Godot +Z
    Blender +Z (up) -> Godot +Y

Assets generated under art/<id>/{<id>.blend,<id>.glb,audit.json,renders/*.png}:
    1. orbital_gate      (~14.4 m outer dia, >=12.0 m clear opening; nodes: GateFrame, GateLight)
    2. range_target      (~4.8 m span; nodes: TargetFrame, Core, HaloRing)
    3. nav_buoy          (~3.2 m tall; nodes: BuoyBody, BeaconOrb)
    4. bay_door          (exact 6.0 x 4.2 x 0.45 m centered, clear viewport; nodes: BayDoorLeaf, ViewportGlass)
    5. asterion_exterior (~84 m ring dia, 8 pods, 4 spokes, ~34 m hub + mast + radiators + solar wings;
                          nodes: StationHub, StationRing)
"""
from math import cos, pi, radians, sin
from pathlib import Path
import sys
import bpy
import bmesh
from mathutils import Matrix, Vector

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools"))
import blender_audit

ART_DIR = REPO_ROOT / "art"
GLB_BUDGET_KB = 600.0

# Shared orbital industrial palette: (BaseColorRGBA, Metallic, Roughness, EmissionRGBA, EmitStrength, MicroPBRStyle)
# Note: Only "panel" (~130 KB) and "brushed" (~131 KB) micro-maps are used (~261 KB total embedded textures)
# so every GLB keeps rich PBR surface response while staying well below the 600 KB mobile budget.
PALETTE = {
    "HullWhite":      ((0.76, 0.80, 0.83, 1.0), 0.24, 0.38, None, 0.0, "panel"),
    "TitaniumPlate":  ((0.46, 0.52, 0.58, 1.0), 0.88, 0.26, None, 0.0, "brushed"),
    "GunmetalPlate":  ((0.18, 0.22, 0.27, 1.0), 0.80, 0.32, None, 0.0, "panel"),
    "BaySteel":       ((0.12, 0.20, 0.25, 1.0), 0.62, 0.38, None, 0.0, "panel"),
    "ObsidianArmor":  ((0.06, 0.075, 0.095, 1.0), 0.72, 0.34, None, 0.0, "panel"),
    "CarbonDark":     ((0.032, 0.038, 0.048, 1.0), 0.42, 0.50, None, 0.0, None),
    "RadiatorWhite":  ((0.86, 0.89, 0.91, 1.0), 0.14, 0.44, None, 0.0, None),
    "SolarBlue":      ((0.038, 0.11, 0.28, 1.0), 0.78, 0.26, None, 0.0, "panel"),
    "SolarGoldBus":   ((0.78, 0.58, 0.22, 1.0), 0.92, 0.24, None, 0.0, None),
    # Asterion v2 high-contrast deep-space hero materials
    "CeramicPearl":   ((0.88, 0.90, 0.92, 1.0), 0.16, 0.34, None, 0.0, "panel"),
    "BrushedTi":      ((0.64, 0.69, 0.74, 1.0), 0.90, 0.24, None, 0.0, None),
    "CopperFoil":     ((0.92, 0.54, 0.20, 1.0), 0.95, 0.22, None, 0.0, None),
    "SlateGraphite":  ((0.15, 0.19, 0.24, 1.0), 0.78, 0.32, None, 0.0, "panel"),
    "RadiatorPearl":  ((0.91, 0.93, 0.96, 1.0), 0.12, 0.38, None, 0.0, None),
    "SolarDeepBlue":  ((0.030, 0.10, 0.30, 1.0), 0.84, 0.20, None, 0.0, None),
    "DockGreen":      ((0.10, 0.92, 0.58, 1.0), 0.0, 0.16, (0.08, 0.94, 0.60, 1.0), 2.1, None),
    "TacticalOrange": ((0.92, 0.30, 0.06, 1.0), 0.10, 0.34, None, 0.0, None),
    "HazardAmber":    ((0.96, 0.62, 0.10, 1.0), 0.08, 0.36, None, 0.0, None),
    # Emissive accent & articulated tintable materials (dedicated materials so Godot can tint cleanly).
    # Tuned to AgX - Punchy (emit 1.8-2.4) so neon hues stay richly saturated instead of clipping white.
    "GateLightMat":   ((0.05, 0.78, 0.98, 1.0), 0.0, 0.16, (0.04, 0.80, 1.0, 1.0), 2.1, None),
    "TargetCoreMat":  ((1.0, 0.24, 0.02, 1.0), 0.0, 0.18, (1.0, 0.22, 0.02, 1.0), 2.0, None),
    "TargetHaloMat":  ((0.06, 0.82, 0.98, 1.0), 0.0, 0.16, (0.06, 0.84, 1.0, 1.0), 2.0, None),
    "BeaconOrbMat":   ((1.0, 0.48, 0.04, 1.0), 0.0, 0.16, (1.0, 0.46, 0.03, 1.0), 2.1, None),
    "WindowCyan":     ((0.08, 0.78, 0.96, 1.0), 0.0, 0.16, (0.06, 0.80, 0.98, 1.0), 1.9, None),
    "NavAmber":       ((1.0, 0.50, 0.05, 1.0), 0.0, 0.18, (1.0, 0.48, 0.04, 1.0), 2.2, None),
    "NavRed":         ((1.0, 0.10, 0.05, 1.0), 0.0, 0.18, (1.0, 0.10, 0.05, 1.0), 2.4, None),
    "DoorGlass":      ((0.06, 0.34, 0.48, 1.0), 0.05, 0.08, (0.02, 0.10, 0.16, 1.0), 0.06, None),
}

PBR_SCALE_OVERRIDES = {
    "orbital_gate": 1.6,
    "range_target": 2.0,
    "nav_buoy": 2.2,
    "bay_door": 1.8,
    "asterion_exterior": 2.4,
}

# Active asset PBR mode: True embeds panel+brushed (~312 KB textures), False folds brushed->panel (~157 KB)
# so complex architectural assets keep crisp 256px PBR micro-maps well under the 600 KB mobile budget.
_ALLOW_BRUSHED_MAP = True


def clear_scene(allow_brushed: bool = True):
    global _ALLOW_BRUSHED_MAP
    _ALLOW_BRUSHED_MAP = allow_brushed
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_mat(name: str, pbr_scale: float = 2.0):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    color, metallic, roughness, emission, emit_strength, pbr_style = PALETTE[name]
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
        if name == "DoorGlass":
            bsdf.inputs["Alpha"].default_value = 0.14
            try:
                mat.surface_render_method = "BLENDED"
            except Exception:
                pass
            try:
                mat.blend_method = "BLEND"
            except Exception:
                pass
    if pbr_style is not None:
        style = pbr_style if (pbr_style != "brushed" or _ALLOW_BRUSHED_MAP) else "panel"
        nrm = 0.28 if style == "panel" else 0.22
        blender_audit.apply_micro_pbr_maps(mat, style=style, scale=pbr_scale, normal_strength=nrm)
    return mat


def add_bevel(obj, width=0.015, segments=1, angle_deg=30.0):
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


def add_cone(name, loc, r1, r2, depth, mat_name, rot=(0.0, 0.0, 0.0), verts=16, bevel=0.0, smooth=True, pbr_scale=2.0):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=loc, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    if bevel > 0.0:
        add_bevel(obj, width=bevel, segments=1)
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


def add_uv_sphere(name, loc, radius, mat_name, segs=18, rings=12, scale=(1.0, 1.0, 1.0), smooth=True, pbr_scale=2.0):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=radius, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    if scale != (1.0, 1.0, 1.0):
        obj.scale = scale
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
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


def add_ring_profile(name, radius, profile_pts, mat_name, segments=32, axis="Y", smooth=False, pbr_scale=2.0, offset=(0.0, 0.0, 0.0)):
    """Sweep a 2D (radial_offset, axial_offset) closed cross-section around `axis`."""
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    bm = bmesh.new()
    rings = []
    ox, oy, oz = offset
    for i in range(segments):
        a = 2.0 * pi * i / segments
        ca, sa = cos(a), sin(a)
        ring = []
        for dr, da in profile_pts:
            r = radius + dr
            if axis == "Y":
                pt = Vector((ox + r * ca, oy + da, oz + r * sa))
            else:
                pt = Vector((ox + r * ca, oy + r * sa, oz + da))
            ring.append(bm.verts.new(pt))
        rings.append(ring)
    m = len(profile_pts)
    for i in range(segments):
        r0 = rings[i]
        r1 = rings[(i + 1) % segments]
        for j in range(m):
            jn = (j + 1) % m
            bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    obj.data.materials.append(get_mat(mat_name, pbr_scale))
    set_smooth(obj, smooth)
    return obj


def add_hollow_nozzle(name, loc, r_throat, r_exit, length, thickness, mat_name, rot=(0.0, 0.0, 0.0), verts=14, pbr_scale=2.0):
    """True hollow tapered bell along local +Z."""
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
    rings = []
    for r, z in profile:
        rings.append([bm.verts.new(Vector((r * cos(2 * pi * i / verts), r * sin(2 * pi * i / verts), z))) for i in range(verts)])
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


def add_loft(name, sections, mat_name, smooth=False, bevel=0.0, pbr_scale=2.0):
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


def join_group(name: str, objs: list, origin=(0.0, 0.0, 0.0), uv_margin: float = 0.015):
    """Apply modifiers, join into one named mesh object, smart-UV unwrap, and place origin."""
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

    # Reset object origin cleanly to desired pivot without moving geometry.
    ox, oy, oz = origin
    delta = Vector((ox, oy, oz)) - joined.location
    # Move mesh verts so object sits directly at `origin` with identity rotation/scale.
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if delta.length_squared > 1e-10:
        inv_shift = Matrix.Translation((-ox, -oy, -oz))
        joined.data.transform(inv_shift)
        joined.location = Vector((ox, oy, oz))

    bpy.ops.object.select_all(action="DESELECT")
    joined.select_set(True)
    bpy.context.view_layer.objects.active = joined
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.uv.smart_project(angle_limit=radians(66.0), island_margin=uv_margin)
    bpy.ops.object.mode_set(mode="OBJECT")
    return joined


def render_space_views(out_dir: Path, target: Vector, radius: float, views, res_x=720, res_y=520, samples=24, exposure=0.20):
    """Wrap blender_audit.setup_eevee_studio with large-scale camera clipping and deep-space contrast."""
    out_dir.mkdir(parents=True, exist_ok=True)
    cam_obj, _ = blender_audit.setup_eevee_studio(target, radius, res_x=res_x, res_y=res_y, samples=samples, add_floor=False)
    scene = bpy.context.scene
    scene.view_settings.exposure = exposure
    cam_obj.data.lens = 46.0
    cam_obj.data.clip_start = max(0.05, radius * 0.004)
    cam_obj.data.clip_end = max(1200.0, radius * 16.0)

    # Boost light fill slightly so large dark-metal orbital silhouettes retain bevel readability.
    for obj in scene.objects:
        if obj.type == "LIGHT":
            if obj.name == "FillLight":
                obj.data.energy *= 1.45
            elif obj.name == "RimLight":
                obj.data.energy *= 1.35

    rendered = []
    for name, az_deg, el_deg, mult in views:
        dist = max(radius * mult, 1.0)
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
    return rendered


def export_asset(asset_id: str, root_obj, child_objs: list, views, extra_meta: dict = None, exposure: float = 0.20, res_x: int = 720, res_y: int = 520):
    """Parent children cleanly, save .blend, export metric Y-up GLB, render EEVEE orbit PNGs, and write audit.json."""
    out_dir = ART_DIR / asset_id
    out_dir.mkdir(parents=True, exist_ok=True)

    for child in child_objs:
        child.parent = root_obj
        child.matrix_parent_inverse = root_obj.matrix_world.inverted()

    all_objs = [root_obj] + list(child_objs)
    metrics = blender_audit.collect_scene_metrics(all_objs)
    sx, sy, sz = metrics["size_m"]
    metrics["asset_id"] = asset_id
    metrics["godot_size_m"] = [sx, sz, sy]
    metrics["nodes"] = [o.name for o in all_objs]
    metrics["root_node"] = root_obj.name
    if extra_meta:
        metrics.update(extra_meta)

    blend_path = out_dir / f"{asset_id}.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(blend_path))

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
    metrics["budget_ok"] = glb_kb < GLB_BUDGET_KB
    status = "OK" if metrics["budget_ok"] else "OVER BUDGET!"
    print(
        f"[ORBITAL] {asset_id}: {glb_kb} KB ({status}) | "
        f"{metrics['verts']} v / {metrics['tris']} t | "
        f"godot={metrics['godot_size_m']} m | nodes={metrics['nodes']}"
    )

    target = Vector(metrics["center_m"])
    radius = max(sx, sy, sz) * 0.56
    render_space_views(
        out_dir / "renders",
        target=target,
        radius=radius,
        views=views,
        res_x=res_x,
        res_y=res_y,
        samples=24,
        exposure=exposure,
    )
    blender_audit.write_audit_json(out_dir / "audit.json", metrics)
    return metrics


# ---------------------------------------------------------------------------
# 1. orbital_gate (~14.4 m outer diameter, >=12.0 m clear center opening)
# ---------------------------------------------------------------------------
def build_orbital_gate():
    clear_scene(allow_brushed=False)
    sc = PBR_SCALE_OVERRIDES["orbital_gate"]
    frame_parts = []
    light_parts = []

    # Flat edges sit on cardinal/diagonal axes so AABB X and Z equal outer diameter (~14.4 m).
    r_inner = 6.02     # Clear inner opening = 12.04 m flat-to-flat!
    r_mid = 6.52       # Main structural beam center apothem
    r_outer = 7.04     # Outer structural face apothem -> ~14.4 m outer diameter with corner gussets!
    beam_radial = r_outer - r_inner   # 1.02 m thick ring wall
    seg_len_out = 2.0 * r_outer * sin(pi / 8.0) / cos(pi / 8.0)
    seg_len_mid = 2.0 * r_mid * sin(pi / 8.0) / cos(pi / 8.0)
    seg_len_in = 2.0 * r_inner * sin(pi / 8.0) / cos(pi / 8.0)
    depth = 1.65

    for i in range(8):
        ang = radians(i * 45.0)
        ca, sa = cos(ang), sin(ang)
        rot_y = (0.0, -ang, 0.0)  # Align local X radial outward, local Z tangent.

        # Main beveled titanium armored girder segment.
        px = r_mid * ca
        pz = r_mid * sa
        frame_parts.append(add_box(
            f"GateBeam_{i}", (px, 0.0, pz),
            (beam_radial * 0.96, depth * 0.72, seg_len_mid * 0.98),
            "TitaniumPlate", rot=rot_y, bevel=0.055, segments=1, pbr_scale=sc,
        ))
        # Outer obsidian armor cladding plates with split channel groove.
        for side_y in (-1, 1):
            frame_parts.append(add_box(
                f"GateClad_{i}_{side_y}",
                ((r_outer - 0.14) * ca, side_y * depth * 0.34, (r_outer - 0.14) * sa),
                (0.28, 0.44, seg_len_out * 0.80),
                "ObsidianArmor", rot=rot_y, bevel=0.0, pbr_scale=sc,
            ))
            # Recessed gunmetal rim flange along entry & exit faces.
            frame_parts.append(add_box(
                f"GateRim_{i}_{side_y}",
                ((r_mid + 0.08) * ca, side_y * (depth * 0.48), (r_mid + 0.08) * sa),
                (beam_radial * 0.76, 0.24, seg_len_mid * 0.82),
                "GunmetalPlate", rot=rot_y, bevel=0.0, pbr_scale=sc,
            ))

        # Tactical orange guide stripe centered on cardinal faces (top/bottom/left/right).
        if i % 2 == 0:
            frame_parts.append(add_box(
                f"GateHazard_{i}",
                ((r_mid - 0.34) * ca, -depth * 0.56, (r_mid - 0.34) * sa),
                (0.18, 0.08, seg_len_in * 0.58),
                "TacticalOrange", rot=rot_y, bevel=0.0, pbr_scale=sc,
            ))

        # Inner recessed emissive light strip (separate GateLight node so Godot can tint amber/cyan/emerald).
        light_parts.append(add_box(
            f"GateLightInner_{i}",
            ((r_inner + 0.06) * ca, 0.0, (r_inner + 0.06) * sa),
            (0.16, 0.48, seg_len_in * 0.80),
            "GateLightMat", rot=rot_y, bevel=0.0, pbr_scale=sc,
        ))
        # Twin entry/exit slim light bevel bars facing pilots from both directions.
        for side_y in (-1, 1):
            light_parts.append(add_box(
                f"GateLightFace_{i}_{side_y}",
                ((r_inner + 0.24) * ca, side_y * (depth * 0.59), (r_inner + 0.24) * sa),
                (0.16, 0.10, seg_len_in * 0.68),
                "GateLightMat", rot=rot_y, bevel=0.0, pbr_scale=sc,
            ))

        # Directional swept chevron fins mounted outside clear aperture, pointing toward +Y (Godot -Z forward!).
        r_chev = r_mid + 0.02
        for side_y, y_off in ((-1, -0.96), (1, 0.96)):
            fin_rot = (0.0, -ang, 0.0)
            frame_parts.append(add_box(
                f"ChevronFin_{i}_{side_y}",
                (r_chev * ca, y_off, r_chev * sa),
                (0.58, 0.46, 0.24),
                "ObsidianArmor", rot=fin_rot, bevel=0.0, pbr_scale=sc,
            ))
            for limb in (-1, 1):
                c_pos = Vector((r_chev * ca, y_off, r_chev * sa))
                tang = Vector((-sa, 0.0, ca))
                rad = Vector((ca, 0.0, sa))
                p_tail = c_pos - Vector((0.0, 0.18, 0.0)) + tang * (limb * 0.56) - rad * 0.06
                p_tip = c_pos + Vector((0.0, 0.26, 0.0)) - rad * 0.18
                light_parts.append(add_strut(
                    f"GateChev_{i}_{side_y}_{limb}",
                    p_tail, p_tip, 0.11, 0.13, "GateLightMat", bevel=0.0, pbr_scale=sc,
                ))

        # Corner gusset collar & compact station-keeping thruster housing at each octagon vertex.
        vang = ang + radians(22.5)
        vca, vsa = cos(vang), sin(vang)
        rv_mid = r_mid / cos(pi / 8.0)
        vrot = (0.0, -vang, 0.0)
        frame_parts.append(add_box(
            f"CornerGusset_{i}",
            ((rv_mid - 0.10) * vca, 0.0, (rv_mid - 0.10) * vsa),
            (1.06, depth * 0.96, 1.08),
            "GunmetalPlate", rot=vrot, bevel=0.04, segments=1, pbr_scale=sc,
        ))
        frame_parts.append(add_box(
            f"CornerCollar_{i}",
            ((rv_mid - 0.18) * vca, 0.0, (rv_mid - 0.18) * vsa),
            (1.16, depth * 0.34, 0.68),
            "ObsidianArmor", rot=vrot, bevel=0.0, pbr_scale=sc,
        ))
        # Subtle corner status pip on GateLight node.
        light_parts.append(add_box(
            f"CornerPip_{i}",
            ((rv_mid - 0.12) * vca, -depth * 0.50, (rv_mid - 0.12) * vsa),
            (0.28, 0.10, 0.28),
            "GateLightMat", rot=vrot, bevel=0.0, pbr_scale=sc,
        ))
        # Compact outer stabilizer nubs on alternating corners.
        if i % 2 == 1:
            frame_parts.append(add_cyl(
                f"CornerThruster_{i}",
                ((rv_mid + 0.26) * vca, 0.0, (rv_mid + 0.26) * vsa),
                0.15, 0.36, "CarbonDark",
                rot=(0.0, radians(90) - vang, 0.0), verts=8, bevel=0.0, smooth=False, pbr_scale=sc,
            ))

    gate_frame = join_group("GateFrame", frame_parts, origin=(0.0, 0.0, 0.0))
    gate_light = join_group("GateLight", light_parts, origin=(0.0, 0.0, 0.0))

    return export_asset(
        "orbital_gate",
        gate_frame,
        [gate_light],
        views=[
            ("front", 0, 8, 3.20),
            ("three_quarter", 36, 18, 3.25),
            ("side", 82, 8, 3.15),
            ("back", 160, 14, 3.20),
        ],
        extra_meta={
            "clear_opening_m": round(r_inner * 2.0, 2),
            "articulated_nodes": ["GateLight"],
            "forward_axis": "Blender +Y -> Godot -Z (matches Node3D.look_at)",
        },
        exposure=0.22,
    )


# ---------------------------------------------------------------------------
# 2. range_target (~4.8 m span; separate Core + HaloRing nodes)
# ---------------------------------------------------------------------------
def build_range_target():
    clear_scene()
    sc = PBR_SCALE_OVERRIDES["range_target"]
    frame_parts = []

    # 4 armored diagonal/cardinal fin pylons framing the ~4.8 m span around spinning HaloRing + Core orb.
    for side in (-1, 1):
        # Primary left/right faceted obsidian wing armor blades (total X span = 4.80 m!).
        fin_root = [
            (side * 1.98, -0.34, 1.05),
            (side * 1.98, 0.34, 1.05),
            (side * 1.98, 0.34, -1.05),
            (side * 1.98, -0.34, -1.05),
        ]
        fin_tip = [
            (side * 2.40, -0.14, 1.68),
            (side * 2.40, 0.14, 1.68),
            (side * 2.40, 0.14, -1.68),
            (side * 2.40, -0.14, -1.68),
        ]
        if side < 0:
            fin_root = list(reversed(fin_root))
            fin_tip = list(reversed(fin_tip))
        frame_parts.append(add_loft(f"TargetBlade_{side}", [fin_root, fin_tip], "ObsidianArmor", smooth=False, bevel=0.025, pbr_scale=sc))

        # Gunmetal armor cheek plates hugging the blade + orange tactical wingtips.
        frame_parts.append(add_box(
            f"BladeCheek_{side}", (side * 2.08, 0.0, 0.0), (0.28, 0.62, 1.60),
            "GunmetalPlate", bevel=0.025, segments=1, pbr_scale=sc,
        ))
        frame_parts.append(add_box(
            f"BladeTipTop_{side}", (side * 2.28, 0.0, 1.48), (0.18, 0.32, 0.36),
            "TacticalOrange", bevel=0.015, segments=1, pbr_scale=sc,
        ))
        frame_parts.append(add_box(
            f"BladeTipBot_{side}", (side * 2.28, 0.0, -1.48), (0.18, 0.32, 0.36),
            "TacticalOrange", bevel=0.015, segments=1, pbr_scale=sc,
        ))

        # Twin slim titanium stabilizer arms arcing clear of HaloRing (outer radius 1.92 m).
        for z_s in (-1, 1):
            frame_parts.append(add_strut(
                f"FinArm_{side}_{z_s}",
                (side * 2.02, 0.0, z_s * 0.90),
                (side * 1.42, 0.0, z_s * 1.82),
                0.14, 0.16, "TitaniumPlate", bevel=0.015, pbr_scale=sc,
            ))

    # Top and bottom dorsal/ventral stabilizer fins (sensor spine & RCS ballast pod).
    for z_s in (-1, 1):
        frame_parts.append(add_box(
            f"CapPod_{z_s}", (0.0, 0.0, z_s * 2.04), (1.12, 0.44, 0.32),
            "ObsidianArmor", bevel=0.025, segments=1, pbr_scale=sc,
        ))
        frame_parts.append(add_box(
            f"CapTrim_{z_s}", (0.0, 0.0, z_s * 2.22), (0.64, 0.22, 0.10),
            "GunmetalPlate", bevel=0.0, pbr_scale=sc,
        ))
        frame_parts.append(add_cyl(
            f"CapThruster_{z_s}", (0.0, 0.0, z_s * 2.31), 0.11, 0.16,
            "CarbonDark", verts=8, bevel=0.0, smooth=False, pbr_scale=sc,
        ))
        # Structural bridge connecting top/bottom cap pods to diagonal fin arms.
        for side in (-1, 1):
            frame_parts.append(add_strut(
                f"CapBridge_{z_s}_{side}",
                (side * 0.50, 0.0, z_s * 2.02),
                (side * 1.42, 0.0, z_s * 1.80),
                0.14, 0.16, "TitaniumPlate", bevel=0.0, pbr_scale=sc,
            ))

    # Separate articulated Core orb node at origin (faceted glowing hit-flash orb ~1.55 m diameter).
    core_obj = add_icosphere("Core", (0.0, 0.0, 0.0), 0.78, "TargetCoreMat", subdivisions=2, smooth=False, pbr_scale=sc)
    # Give Core clean bevelled equatorial facets/bands in the same emissive material so silhouette reads sharp.
    core_band = add_ring_profile(
        "CoreBand", 0.76,
        [(0.0, -0.10), (0.12, -0.05), (0.12, 0.05), (0.0, 0.10)],
        "TargetCoreMat", segments=12, axis="Y", smooth=False, pbr_scale=sc,
    )
    core_node = join_group("Core", [core_obj, core_band], origin=(0.0, 0.0, 0.0))

    # Separate articulated HaloRing node centered at origin for wobble-free live spin.
    halo_parts = []
    # Main chamfered tactical ring (inner radius 1.42 m, outer radius 1.72 m -> spins inside the 2.0 m cage!).
    halo_profile = [
        (-0.15, -0.14),
        (0.08, -0.18),
        (0.16, -0.08),
        (0.16, 0.08),
        (0.08, 0.18),
        (-0.15, 0.14),
    ]
    halo_parts.append(add_ring_profile("HaloMain", 1.56, halo_profile, "GunmetalPlate", segments=24, axis="Y", smooth=False, pbr_scale=sc))
    # Inner glowing reticle halo band.
    glow_profile = [(-0.07, -0.08), (0.04, -0.08), (0.04, 0.08), (-0.07, 0.08)]
    halo_parts.append(add_ring_profile("HaloGlow", 1.40, glow_profile, "TargetHaloMat", segments=24, axis="Y", smooth=False, pbr_scale=sc))
    # 4 armored crosshair clamp lugs around HaloRing so spin motion reads unmistakably.
    for i in range(4):
        ang = radians(i * 90.0 + 45.0)
        ca, sa = cos(ang), sin(ang)
        halo_parts.append(add_box(
            f"HaloLug_{i}", (1.58 * ca, 0.0, 1.58 * sa),
            (0.46, 0.42, 0.24), "TitaniumPlate", rot=(0.0, -ang, 0.0), bevel=0.02, segments=1, pbr_scale=sc,
        ))
        halo_parts.append(add_box(
            f"HaloReticle_{i}", (1.26 * ca, 0.0, 1.26 * sa),
            (0.30, 0.12, 0.10), "TargetHaloMat", rot=(0.0, -ang, 0.0), bevel=0.01, segments=1, pbr_scale=sc,
        ))
    halo_node = join_group("HaloRing", halo_parts, origin=(0.0, 0.0, 0.0))

    target_frame = join_group("TargetFrame", frame_parts, origin=(0.0, 0.0, 0.0))

    return export_asset(
        "range_target",
        target_frame,
        [core_node, halo_node],
        views=[
            ("front", 0, 8, 3.15),
            ("three_quarter", 38, 18, 3.15),
            ("right", 86, 8, 3.15),
            ("top_three_quarter", 32, 46, 3.20),
        ],
        extra_meta={
            "articulated_nodes": ["Core", "HaloRing"],
            "span_m": 4.80,
        },
        exposure=0.20,
    )


# ---------------------------------------------------------------------------
# 3. nav_buoy (~3.2 m tall; separate BeaconOrb node)
# ---------------------------------------------------------------------------
def build_nav_buoy():
    clear_scene()
    sc = PBR_SCALE_OVERRIDES["nav_buoy"]
    parts = []

    # Centered height: Z from -1.60 m (bottom nozzle tip) to +1.60 m (top BeaconOrb apex) -> exactly 3.20 m tall!
    # Lower octagonal ballast cone & fuel tank housing.
    parts.append(add_cone("BaseSkirt", (0.0, 0.0, -1.26), 0.28, 0.48, 0.44, "GunmetalPlate", verts=8, bevel=0.018, smooth=False, pbr_scale=sc))
    parts.append(add_cyl("LowerRing", (0.0, 0.0, -0.98), 0.50, 0.14, "TacticalOrange", verts=12, bevel=0.012, smooth=False, pbr_scale=sc))
    parts.append(add_cyl("BottomNozzle", (0.0, 0.0, -1.52), 0.14, 0.16, "CarbonDark", verts=12, bevel=0.008, smooth=False, pbr_scale=sc))

    # Main cylindrical/octagonal avionics body core (white hull + gunmetal structural ribs + orange hazard band).
    parts.append(add_cyl("AvionicsCore", (0.0, 0.0, -0.18), 0.42, 1.46, "HullWhite", verts=12, bevel=0.022, smooth=False, pbr_scale=sc))
    for z_rib in (-0.64, -0.12, 0.40):
        parts.append(add_cyl(f"CoreBand_{z_rib:.2f}", (0.0, 0.0, z_rib), 0.46, 0.10, "TitaniumPlate", verts=12, bevel=0.010, smooth=False, pbr_scale=sc))
    parts.append(add_cyl("HazardBand", (0.0, 0.0, 0.14), 0.435, 0.22, "TacticalOrange", verts=12, bevel=0.010, smooth=False, pbr_scale=sc))
    parts.append(add_cyl("UpperCrown", (0.0, 0.0, 0.68), 0.46, 0.26, "GunmetalPlate", verts=8, bevel=0.018, smooth=False, pbr_scale=sc))
    parts.append(add_cyl("BeaconNeck", (0.0, 0.0, 0.90), 0.28, 0.20, "TitaniumPlate", verts=12, bevel=0.012, smooth=False, pbr_scale=sc))

    # 4 stabilizer RCS thruster quads positioned symmetrically around lower skirt.
    for i in range(4):
        ang = radians(i * 90.0 + 45.0)
        ca, sa = cos(ang), sin(ang)
        rot_z = (0.0, 0.0, ang)
        parts.append(add_box(
            f"ThrusterPod_{i}", (0.50 * ca, 0.50 * sa, -0.82),
            (0.24, 0.18, 0.26), "ObsidianArmor", rot=rot_z, bevel=0.015, segments=1, pbr_scale=sc,
        ))
        parts.append(add_hollow_nozzle(
            f"RCSNozzle_{i}", (0.54 * ca, 0.54 * sa, -0.92),
            0.036, 0.068, 0.14, 0.014, "TitaniumPlate", rot=(radians(180), 0.0, ang), verts=10, pbr_scale=sc,
        ))
        parts.append(add_cyl(
            f"LatNozzle_{i}", (0.64 * ca, 0.64 * sa, -0.80),
            0.042, 0.10, "CarbonDark", rot=(0.0, radians(90), ang), verts=8, bevel=0.004, smooth=False, pbr_scale=sc,
        ))

    # 4 cross-mounted solar fins with beveled titanium frames and glossy blue photovoltaic faces.
    for i in range(4):
        ang = radians(i * 90.0)
        ca, sa = cos(ang), sin(ang)
        # Mounting boom.
        parts.append(add_box(
            f"SolarBoom_{i}", (0.56 * ca, 0.56 * sa, -0.18),
            (0.26, 0.08, 0.09), "TitaniumPlate", rot=(0.0, 0.0, ang), bevel=0.008, segments=1, pbr_scale=sc,
        ))
        # Outer frame plate tilted slightly (22°) to catch orbital sun speculars.
        rot_fin = (radians(22.0) * sa, -radians(22.0) * ca, ang)
        parts.append(add_box(
            f"SolarFrame_{i}", (1.02 * ca, 1.02 * sa, -0.18),
            (0.76, 0.04, 0.58), "TitaniumPlate", rot=rot_fin, bevel=0.008, segments=1, pbr_scale=sc,
        ))
        parts.append(add_box(
            f"SolarCell_{i}", (1.02 * ca, 1.02 * sa, -0.18),
            (0.68, 0.052, 0.50), "SolarBlue", rot=rot_fin, bevel=0.004, segments=1, pbr_scale=sc,
        ))

    # Articulated parabolic telemetry dish on upper boom (+X/-Y diagonal), aimed radially out & slightly up.
    dish_ang = radians(-35.0)
    dca, dsa = cos(dish_ang), sin(dish_ang)
    boom_start = Vector((0.36 * dca, 0.36 * dsa, 0.68))
    boom_end = Vector((0.88 * dca, 0.88 * dsa, 0.88))
    parts.append(add_strut("DishBoom", boom_start, boom_end, 0.055, 0.055, "TitaniumPlate", bevel=0.0, pbr_scale=sc))
    dish_dir = Vector((dca * 0.90, dsa * 0.90, 0.44)).normalized()
    dish_rot = dish_dir.to_track_quat("Z", "Y").to_euler()
    # Small apex backing hub + parabolic bowl + coaxial feed horn sharing exact axis.
    parts.append(add_cyl("DishMount", boom_end - dish_dir * 0.05, 0.09, 0.10, "GunmetalPlate", rot=dish_rot, verts=8, bevel=0.0, smooth=False, pbr_scale=sc))
    parts.append(add_cone("TelemetryDish", boom_end + dish_dir * 0.06, 0.06, 0.38, 0.16, "HullWhite", rot=dish_rot, verts=14, bevel=0.0, smooth=True, pbr_scale=sc))
    parts.append(add_cyl("DishFeed", boom_end + dish_dir * 0.22, 0.022, 0.26, "CarbonDark", rot=dish_rot, verts=8, bevel=0.0, smooth=False, pbr_scale=sc))

    # Opposite comms whip antenna & transponder box.
    wca, wsa = cos(radians(145.0)), sin(radians(145.0))
    parts.append(add_box("TransponderBox", (0.44 * wca, 0.44 * wsa, 0.46), (0.16, 0.22, 0.26), "ObsidianArmor", rot=(0.0, 0.0, radians(145.0)), bevel=0.0, pbr_scale=sc))
    parts.append(add_cyl("WhipAntenna", (0.48 * wca, 0.48 * wsa, 0.96), 0.014, 0.78, "TitaniumPlate", verts=8, bevel=0.0, smooth=False, pbr_scale=sc))

    # Protective 4-rib beacon cage curving around BeaconOrb apex.
    for i in range(4):
        ang = radians(i * 90.0 + 45.0)
        ca, sa = cos(ang), sin(ang)
        p0 = (0.34 * ca, 0.34 * sa, 0.80)
        p1 = (0.42 * ca, 0.42 * sa, 1.26)
        p2 = (0.24 * ca, 0.24 * sa, 1.56)
        parts.append(add_strut(f"CageLow_{i}", p0, p1, 0.036, 0.036, "TitaniumPlate", bevel=0.0, pbr_scale=sc))
        parts.append(add_strut(f"CageTop_{i}", p1, p2, 0.034, 0.034, "TitaniumPlate", bevel=0.0, pbr_scale=sc))
    parts.append(add_ring_profile("CageHalo", 0.24, [(-0.02, -0.02), (0.02, -0.02), (0.02, 0.02), (-0.02, 0.02)], "GunmetalPlate", segments=12, axis="Z", smooth=False, pbr_scale=sc, offset=(0.0, 0.0, 1.56)))

    # Separate BeaconOrb node at apex for pulsing beacon light in Godot.
    orb = add_icosphere("BeaconOrb", (0.0, 0.0, 1.28), 0.30, "BeaconOrbMat", subdivisions=2, smooth=True, pbr_scale=sc)

    buoy_body = join_group("BuoyBody", parts, origin=(0.0, 0.0, 0.0))
    beacon_orb = join_group("BeaconOrb", [orb], origin=(0.0, 0.0, 1.28))

    return export_asset(
        "nav_buoy",
        buoy_body,
        [beacon_orb],
        views=[
            ("front", 0, 10, 3.25),
            ("three_quarter", 40, 20, 3.25),
            ("right", 90, 10, 3.25),
            ("top_three_quarter", 35, 48, 3.35),
        ],
        extra_meta={
            "articulated_nodes": ["BeaconOrb"],
            "beacon_orb_blender_pos": [0.0, 0.0, 1.28],
            "beacon_orb_godot_pos": [0.0, 1.28, 0.0],
        },
        exposure=0.22,
    )


# ---------------------------------------------------------------------------
# 4. bay_door (EXACT 6.0 x 4.2 x 0.45 m, centered origin, clear viewport frame)
#    Matches BayDoorLeft directly: X in [-3.0, +3.0], Godot Y in [-2.1, +2.1], Z in [-0.225, +0.225]
#    Viewport aperture: X in [-1.9, +2.6] (4.5 m), Godot Y in [-1.0, +1.2] (2.2 m)
#    Rotate 180 deg around Y in Godot for BayDoorRight!
# ---------------------------------------------------------------------------
def build_bay_door():
    clear_scene(allow_brushed=False)
    sc = PBR_SCALE_OVERRIDES["bay_door"]
    parts = []

    # Main slab thickness 0.36 m (leaves space for raised structural ribs, lugs, and trim strictly inside ±0.225 m = 0.45 m!).
    slab_d = 0.36
    # Bottom bulkhead panel: x in [-3.0, +3.0], z in [-2.1, -1.0] (height 1.1 m, center z = -1.55 m).
    parts.append(add_box("BottomBulkhead", (0.0, 0.0, -1.55), (6.00, slab_d, 1.10), "BaySteel", bevel=0.018, segments=1, pbr_scale=sc))
    # Top header bulkhead panel: x in [-3.0, +3.0], z in [+1.2, +2.1] (height 0.9 m, center z = +1.65 m).
    parts.append(add_box("TopBulkhead", (0.0, 0.0, 1.65), (6.00, slab_d, 0.90), "BaySteel", bevel=0.018, segments=1, pbr_scale=sc))
    # Outer pier stile (-X): x in [-3.0, -1.9] (width 1.1 m, center x = -2.45 m), z in [-1.0, +1.2] (height 2.2 m, center z = +0.10 m).
    parts.append(add_box("OuterStile", (-2.45, 0.0, 0.10), (1.10, slab_d, 2.20), "BaySteel", bevel=0.018, segments=1, pbr_scale=sc))
    # Inner meeting stile (+X): x in [+2.6, +3.0] (width 0.4 m, center x = +2.80 m), z in [-1.0, +1.2].
    parts.append(add_box("InnerStile", (2.80, 0.0, 0.10), (0.40, slab_d, 2.20), "BaySteel", bevel=0.018, segments=1, pbr_scale=sc))

    # Symmetric front (-Y) and back (+Y) structural bulkhead ribs so both concourse and orbit views read hero-grade.
    for side_y in (-1, 1):
        ry = side_y * 0.195  # Half-depth 0.030 -> max ±0.225 m exactly!
        # Lower panel vertical structural gusset ribs.
        for rx in (-2.45, -1.45, -0.45, 0.55, 1.55, 2.55):
            parts.append(add_box(f"LowRib_{side_y}_{rx:.1f}", (rx, ry, -1.56), (0.20, 0.06, 0.96), "TitaniumPlate", bevel=0.0, pbr_scale=sc))
        # Lower horizontal skirt armor cap & dark kickplate.
        parts.append(add_box(f"LowKick_{side_y}", (0.0, side_y * 0.192, -1.98), (5.92, 0.056, 0.22), "ObsidianArmor", bevel=0.0, pbr_scale=sc))

        # Upper header ribs & dark armor cap.
        for rx in (-2.45, -1.20, 0.05, 1.30, 2.55):
            parts.append(add_box(f"TopRib_{side_y}_{rx:.1f}", (rx, ry, 1.66), (0.20, 0.06, 0.78), "TitaniumPlate", bevel=0.0, pbr_scale=sc))
        parts.append(add_box(f"TopCap_{side_y}", (0.0, side_y * 0.192, 2.00), (5.92, 0.056, 0.18), "ObsidianArmor", bevel=0.0, pbr_scale=sc))

        # Outer stile armored framing plate & recessed hydraulic bolt lugs.
        parts.append(add_box(f"OuterPlate_{side_y}", (-2.45, ry, 0.10), (0.86, 0.056, 1.88), "ObsidianArmor", bevel=0.014, segments=1, pbr_scale=sc))
        for lz in (-0.65, 0.10, 0.85):
            parts.append(add_cyl(
                f"HydLug_{side_y}_{lz:.2f}", (-2.45, side_y * 0.205, lz),
                0.13, 0.04, "TitaniumPlate", rot=(radians(90), 0.0, 0.0), verts=8, bevel=0.0, smooth=False, pbr_scale=sc,
            ))

        # Viewport armored perimeter bezel framing exact 4.5 x 2.2 m clear aperture (center x = +0.35, z = +0.10).
        parts.append(add_box(f"VpSill_{side_y}", (0.35, ry, -0.96), (4.68, 0.06, 0.10), "ObsidianArmor", bevel=0.0, pbr_scale=sc))
        parts.append(add_box(f"VpHead_{side_y}", (0.35, ry, 1.16), (4.68, 0.06, 0.10), "ObsidianArmor", bevel=0.0, pbr_scale=sc))
        parts.append(add_box(f"VpL_{side_y}", (-1.92, ry, 0.10), (0.10, 0.06, 2.20), "ObsidianArmor", bevel=0.0, pbr_scale=sc))
        parts.append(add_box(f"VpR_{side_y}", (2.62, ry, 0.10), (0.10, 0.06, 2.20), "ObsidianArmor", bevel=0.0, pbr_scale=sc))

        # Hazard warning stripe dashes along lower sill + solid glowing amber safety strips matching shuttle_dock.gd.
        for hx in (-2.55, -1.75, -0.95, -0.15, 0.65, 1.45, 2.25):
            parts.append(add_box(f"HazSill_{side_y}_{hx:.2f}", (hx, side_y * 0.202, -1.16), (0.44, 0.036, 0.12), "TacticalOrange", bevel=0.0, pbr_scale=sc))
        parts.append(add_box(f"GlowSill_{side_y}", (0.0, side_y * 0.204, -1.03), (5.84, 0.042, 0.065), "NavAmber", bevel=0.0, pbr_scale=sc))
        parts.append(add_box(f"GlowEdge_{side_y}", (2.86, side_y * 0.204, 0.0), (0.12, 0.042, 3.72), "NavAmber", bevel=0.0, pbr_scale=sc))
        parts.append(add_box(f"HazTop_{side_y}", (0.35, side_y * 0.202, 1.32), (4.48, 0.036, 0.09), "HazardAmber", bevel=0.0, pbr_scale=sc))

    # Inner meeting-edge pressure-seal bumper & interlock teeth (+X edge flush at x = 3.00).
    for tz in (-1.50, -0.75, 0.0, 0.75, 1.50):
        parts.append(add_box(f"SealTooth_{tz:.2f}", (2.98, 0.0, tz), (0.04, 0.24, 0.34), "TitaniumPlate", bevel=0.0, pbr_scale=sc))

    # Top and bottom heavy roller bogies / hydraulic track shoes (flush at Z = ±2.10 m).
    for bx in (-2.55, -0.20, 2.25):
        parts.append(add_box(f"TrackTop_{bx:.2f}", (bx, 0.0, 2.04), (0.58, 0.44, 0.12), "GunmetalPlate", bevel=0.0, pbr_scale=sc))
        parts.append(add_box(f"TrackBot_{bx:.2f}", (bx, 0.0, -2.04), (0.58, 0.44, 0.12), "GunmetalPlate", bevel=0.0, pbr_scale=sc))

    # Outer edge hydraulic hinge actuators tucked strictly flush inside X = -3.00 m (center -2.85, len 0.30).
    for az in (-1.55, 0.10, 1.65):
        parts.append(add_cyl(f"SideActuator_{az:.2f}", (-2.85, 0.0, az), 0.10, 0.30, "TitaniumPlate", rot=(0.0, radians(90), 0.0), verts=8, bevel=0.0, smooth=False, pbr_scale=sc))

    # Separate ultra-clear translucent viewport pane matching aperture exactly (4.5 x 2.2 m).
    glass = add_box("ViewportGlass", (0.35, 0.0, 0.10), (4.50, 0.045, 2.20), "DoorGlass", bevel=0.0, pbr_scale=sc)

    door_leaf = join_group("BayDoorLeaf", parts, origin=(0.0, 0.0, 0.0))
    glass_node = join_group("ViewportGlass", [glass], origin=(0.0, 0.0, 0.0))

    return export_asset(
        "bay_door",
        door_leaf,
        [glass_node],
        views=[
            ("front", 0, 8, 2.75),
            ("three_quarter", 36, 16, 2.80),
            ("side", 78, 8, 2.70),
            ("back", 155, 12, 2.80),
        ],
        extra_meta={
            "viewport_opening_m": [4.50, 2.20],
            "viewport_center_godot_m": [0.35, 0.10, 0.0],
            "articulated_nodes": ["ViewportGlass"],
            "door_match": "BayDoorLeft directly; rotate Y by PI for BayDoorRight",
        },
        exposure=0.26,
    )


# ---------------------------------------------------------------------------
# 5. asterion_exterior (~84 m centrifuge ring, 8 pods, 4 spokes, ~34 m hub,
#    comms mast, thermal radiators, twin solar array wings; <600 KB PBR silhouette)
#    Coordinate alignment matching shuttle_dock.gd:
#      Ring in Blender X-Z plane (= Godot X-Y plane), outer diameter ~84 m.
#      Hub cylinder vertical along Blender Z (= Godot Y), ~34 m tall.
#      Solar wings flank hub along ±X offset cleanly behind ring plane (Blender Y = +9.5 m).
# ---------------------------------------------------------------------------
def build_asterion_exterior():
    """Asterion Exterior v2: crisp ceramic-pearl + brushed titanium + copper thermal foil contrast,
    recessed Bay 01 docking port collar with guide rails, diagonal truss bracing, louvered radiator
    fins, and Z-fighting-free solar wings. Preserves StationHub + StationRing and 84.0 m ring OD."""
    clear_scene(allow_brushed=False)
    sc = PBR_SCALE_OVERRIDES["asterion_exterior"]
    hub_parts = []
    ring_parts = []

    # ---- Centrifuge Ring (EXACTLY 84.0 m outer diameter, X-Z plane in Blender -> X-Y in Godot) ----
    # Center radius 40.35 m, radial half-width 1.65 m -> structural OD = 84.0 m!
    ring_prof = [
        (-1.65, -1.55),
        (-0.92, -2.25),
        (0.92,  -2.25),
        (1.65,  -1.55),
        (1.65,   1.55),
        (0.92,   2.25),
        (-0.92,  2.25),
        (-1.65,  1.55),
    ]
    ring_parts.append(add_ring_profile("CentrifugeRing", 40.35, ring_prof, "CeramicPearl", segments=32, axis="Y", smooth=False, pbr_scale=sc))
    # Brushed titanium outer keel rail & copper thermal-foil shoulder trim bands.
    outer_belt = [(1.55, -0.78), (1.92, -0.48), (1.92, 0.48), (1.55, 0.78)]
    ring_parts.append(add_ring_profile("RingKeel", 40.08, outer_belt, "SlateGraphite", segments=32, axis="Y", smooth=False, pbr_scale=sc))
    copper_belt = [(1.56, 0.86), (1.76, 0.94), (1.76, 1.38), (1.56, 1.46)]
    ring_parts.append(add_ring_profile("RingFoilF", 40.35, copper_belt, "CopperFoil", segments=32, axis="Y", smooth=False, pbr_scale=sc))
    copper_belt_b = [(1.56, -1.46), (1.76, -1.38), (1.76, -0.94), (1.56, -0.86)]
    ring_parts.append(add_ring_profile("RingFoilB", 40.35, copper_belt_b, "CopperFoil", segments=32, axis="Y", smooth=False, pbr_scale=sc))
    win_band = [(-1.72, -0.34), (-1.58, -0.34), (-1.58, 0.34), (-1.72, 0.34)]
    ring_parts.append(add_ring_profile("RingWindowBand", 40.35, win_band, "WindowCyan", segments=32, axis="Y", smooth=False, pbr_scale=sc))

    # 8 high-contrast ceramic-pearl habitat pods with mullioned multi-deck viewports & copper foil shoulders.
    for i in range(8):
        ang = radians(i * 45.0)
        ca, sa = cos(ang), sin(ang)
        px, pz = ca * 40.35, sa * 40.35
        rot_y = (0.0, -ang, 0.0)
        # Beveled ceramic-pearl pressurized shell.
        ring_parts.append(add_box(f"HabPod_{i}", (px, 0.0, pz), (5.2, 8.2, 7.6), "CeramicPearl", rot=rot_y, bevel=0.18, segments=1, pbr_scale=sc))
        # Structural brushed-titanium central belt & dark slate end bulkheads.
        ring_parts.append(add_box(f"PodCollar_{i}", (px, 0.0, pz), (5.75, 1.9, 8.05), "BrushedTi", rot=rot_y, bevel=0.0, pbr_scale=sc))
        ring_parts.append(add_box(f"PodWaist_{i}", (px, 0.0, pz), (5.86, 0.62, 8.15), "SlateGraphite", rot=rot_y, bevel=0.0, pbr_scale=sc))
        # Copper MLI thermal foil service bays wrapping outer shoulders of each pod.
        ring_parts.append(add_box(f"PodFoil_{i}", (ca * 42.35, 0.0, sa * 42.35), (1.35, 6.4, 5.2), "CopperFoil", rot=rot_y, bevel=0.0, pbr_scale=sc))
        # Recessed narrow multi-deck panoramic observation bands with dark vertical mullions (replaces giant flat squares!).
        for sy in (-1, 1):
            for z_off in (-1.55, 1.55):
                wy_pos = sy * 4.18
                tx, tz = -sa * z_off, ca * z_off
                ring_parts.append(add_box(f"PodWinFrame_{i}_{sy}_{z_off:.1f}", (px + tx, wy_pos, pz + tz), (3.85, 0.14, 1.45), "SlateGraphite", rot=rot_y, bevel=0.0, pbr_scale=sc))
                ring_parts.append(add_box(f"PodWin_{i}_{sy}_{z_off:.1f}", (px + tx, sy * 4.24, pz + tz), (3.35, 0.10, 0.92), "WindowCyan", rot=rot_y, bevel=0.0, pbr_scale=sc))
        # Crisp outer tactical-orange stripe & amber beacon.
        ring_parts.append(add_box(f"PodTrim_{i}", (ca * 43.08, 0.0, sa * 43.08), (0.28, 5.6, 1.05), "TacticalOrange", rot=rot_y, bevel=0.0, pbr_scale=sc))
        ring_parts.append(add_box(f"PodBeacon_{i}", (ca * 43.26, -2.5, sa * 43.26), (0.30, 0.30, 0.56), "NavAmber", rot=rot_y, bevel=0.0, pbr_scale=sc))

    # 4 radial open-lattice truss spokes (8 arms): slim central transfer tube + twin outer rails + VISIBLE X-bracing!
    for i in range(4):
        ang = radians(i * 45.0)
        ca, sa = cos(ang), sin(ang)
        tx, tz = -sa, ca  # Tangential vector perpendicular to spoke axis in X-Z plane.
        rot_y = (0.0, -ang, 0.0)
        ring_parts.append(add_box(f"SpokeCore_{i}", (0.0, 0.0, 0.0), (75.8, 1.55, 1.45), "CeramicPearl", rot=rot_y, bevel=0.0, pbr_scale=sc))
        # Twin slim titanium chord rails on front (-Y) and aft (+Y) so diagonal X-truss stays fully visible!
        for sy in (-1, 1):
            for st in (-1, 1):
                ring_parts.append(add_box(f"SpokeRail_{i}_{sy}_{st}", (tx * st * 1.42, sy * 1.25, tz * st * 1.42), (73.4, 0.34, 0.36), "BrushedTi", rot=rot_y, bevel=0.0, pbr_scale=sc))
        ring_parts.append(add_box(f"SpokeGlow_{i}", (0.0, -0.84, 0.0), (62.0, 0.10, 0.20), "WindowCyan", rot=rot_y, bevel=0.0, pbr_scale=sc))
        # Crisp exposed diagonal X-truss bracing visible straight on from Bay 01 & orbit!
        for side_r in (-1, 1):
            for r0, r1 in [(10.5, 23.0), (23.0, 35.5)]:
                pa = (side_r * r0 * ca - tx * 1.38, -1.18, side_r * r0 * sa - tz * 1.38)
                pb = (side_r * r1 * ca + tx * 1.38, -1.18, side_r * r1 * sa + tz * 1.38)
                pc = (side_r * r0 * ca + tx * 1.38, -1.18, side_r * r0 * sa + tz * 1.38)
                pd = (side_r * r1 * ca - tx * 1.38, -1.18, side_r * r1 * sa - tz * 1.38)
                ring_parts.append(add_strut(f"TrussX1_{i}_{side_r}_{r0:.0f}", pa, pb, 0.24, 0.24, "SlateGraphite"))
                ring_parts.append(add_strut(f"TrussX2_{i}_{side_r}_{r0:.0f}", pc, pd, 0.24, 0.24, "SlateGraphite"))
            # Root collar sleeve where spoke meets hub drum.
            ring_parts.append(add_box(f"SpokeRoot_{i}_{side_r}", (side_r * 9.0 * ca, 0.0, side_r * 9.0 * sa), (2.3, 3.1, 3.35), "CopperFoil", rot=rot_y, bevel=0.0, pbr_scale=sc))

    # ---- Central ~34 m Docking Hub (vertical along Blender Z = Godot Y, matching StationHub) ----
    hub_parts.append(add_cyl("HubCore", (0.0, 0.0, 0.0), 5.6, 34.0, "CeramicPearl", verts=16, bevel=0.0, smooth=False, pbr_scale=sc))
    hub_parts.append(add_cyl("HubSpokeDrum", (0.0, 0.0, 0.0), 7.5, 7.6, "SlateGraphite", verts=16, bevel=0.18, smooth=False, pbr_scale=sc))
    for z_ring in (-14.2, -9.0, 9.0, 14.2):
        hub_parts.append(add_cyl(f"HubBand_{z_ring:.0f}", (0.0, 0.0, z_ring), 6.32, 1.50, "BrushedTi", verts=16, bevel=0.0, smooth=False, pbr_scale=sc))
    # Copper MLI thermal foil bands framing upper & lower pressure decks.
    for z_foil in (-6.2, 6.2):
        hub_parts.append(add_cyl(f"HubFoil_{z_foil:.0f}", (0.0, 0.0, z_foil), 5.88, 2.25, "CopperFoil", verts=16, bevel=0.0, smooth=False, pbr_scale=sc))
    for z_win in (-11.6, 11.6):
        hub_parts.append(add_cyl(f"HubWinRing_{z_win:.0f}", (0.0, 0.0, z_win), 5.76, 0.78, "WindowCyan", verts=16, bevel=0.0, smooth=False, pbr_scale=sc))

    # ---- Hero Bay 01 Axial Docking Port Collar + Guide Rails (-Y faces Godot +Z toward shuttle!) ----
    # Outer brushed-titanium flanged ring (hollow via swept profile so recessed hatch reads deeply!).
    dock_prof = [(2.15, -0.9), (3.55, -0.9), (3.75, -0.25), (3.75, 0.9), (2.75, 1.4), (2.15, 1.4)]
    hub_parts.append(add_ring_profile("Bay01Collar", 0.0, dock_prof, "BrushedTi", segments=16, axis="Y", smooth=False, pbr_scale=sc, offset=(0.0, -8.55, 0.0)))
    # Recessed dark pressure hatch & orange chevron stripe behind collar mouth.
    hub_parts.append(add_cyl("Bay01Recess", (0.0, -7.85, 0.0), 2.35, 0.55, "ObsidianArmor", rot=(radians(90), 0.0, 0.0), verts=16, smooth=False))
    hub_parts.append(add_cyl("Bay01HatchDoor", (0.0, -8.12, 0.0), 1.45, 0.22, "SlateGraphite", rot=(radians(90), 0.0, 0.0), verts=12, smooth=False))
    hub_parts.append(add_box("Bay01CrossBar", (0.0, -8.25, 0.0), (1.85, 0.14, 0.26), "TacticalOrange"))
    # 4 tapered docking alignment guide rails / capture petals radiating outward around Bay 01 mouth!
    for k in range(4):
        ang = radians(k * 90.0 + 45.0)
        ca, sa = cos(ang), sin(ang)
        p0 = (2.85 * ca, -8.60, 2.85 * sa)
        p1 = (3.85 * ca, -10.35, 3.85 * sa)
        hub_parts.append(add_strut(f"Bay01GuideRail_{k}", p0, p1, 0.34, 0.52, "CeramicPearl"))
        hub_parts.append(add_box(f"Bay01GuideTip_{k}", (3.92 * ca, -10.42, 3.92 * sa), (0.38, 0.28, 0.38), "TacticalOrange", rot=(0.0, -ang, 0.0)))
        # Inner emerald/amber guidance beacons along docking ring.
        bmat = "DockGreen" if k % 2 == 0 else "NavAmber"
        hub_parts.append(add_box(f"Bay01Beacon_{k}", (3.15 * ca, -9.52, 3.15 * sa), (0.36, 0.16, 0.36), bmat, rot=(0.0, -ang, 0.0)))
    # Top/bottom paired docking collar gusset struts flanking Bay 01 cleanly around the orange stripe.
    for sz in (-1, 1):
        for sx in (-1, 1):
            hub_parts.append(add_strut(f"Bay01Gusset_{sz}_{sx}", (sx * 1.45, -5.6, sz * 6.8), (sx * 1.75, -8.5, sz * 3.3), 0.36, 0.36, "BrushedTi"))

    # Aft axial docking collar (+Y).
    hub_parts.append(add_cyl("AftDockCollar", (0.0, 7.6, 0.0), 3.3, 2.8, "SlateGraphite", rot=(radians(90), 0.0, 0.0), verts=12, bevel=0.0, smooth=False, pbr_scale=sc))
    hub_parts.append(add_cyl("AftDockRim", (0.0, 8.95, 0.0), 2.55, 0.38, "CopperFoil", rot=(radians(90), 0.0, 0.0), verts=12, smooth=False))

    # Tapered lower reactor/thruster cap (-Z) and upper command dome (+Z).
    hub_parts.append(add_cone("HubCapBot", (0.0, 0.0, -18.8), 2.6, 5.2, 3.8, "SlateGraphite", verts=12, smooth=False, pbr_scale=sc))
    hub_parts.append(add_cyl("ReactorFoil", (0.0, 0.0, -17.2), 5.35, 1.4, "CopperFoil", verts=12, smooth=False))
    hub_parts.append(add_cyl("ReactorBell", (0.0, 0.0, -21.4), 1.65, 2.2, "ObsidianArmor", verts=12, smooth=False))
    hub_parts.append(add_cone("HubCapTop", (0.0, 0.0, 18.6), 5.3, 2.8, 3.4, "SlateGraphite", verts=12, smooth=False, pbr_scale=sc))
    hub_parts.append(add_cyl("DomeCapRing", (0.0, 0.0, 17.2), 5.45, 0.9, "CopperFoil", verts=12, smooth=False))

    # Lattice-braced upper communications mast + twin ribbed high-gain dishes + red strobe tip.
    hub_parts.append(add_cyl("CommsMast", (0.0, 0.0, 25.0), 0.44, 10.6, "BrushedTi", verts=8, smooth=False))
    for sx in (-1, 1):
        hub_parts.append(add_strut(f"MastBrace_{sx}", (sx * 2.1, 0.0, 19.6), (sx * 0.45, 0.0, 25.2), 0.24, 0.24, "SlateGraphite"))
    hub_parts.append(add_box("CommsCrossarm", (0.0, 0.0, 25.2), (8.6, 0.45, 0.45), "BrushedTi"))
    for sx in (-1, 1):
        hub_parts.append(add_cone(f"CommsDish_{sx}", (sx * 4.3, -1.15, 25.2), 0.24, 2.35, 0.90, "CeramicPearl", rot=(radians(90), 0.0, 0.0), verts=14, smooth=True))
        hub_parts.append(add_cyl(f"CommsFeed_{sx}", (sx * 4.3, -1.85, 25.2), 0.14, 0.72, "CopperFoil", rot=(radians(90), 0.0, 0.0), verts=8))
    hub_parts.append(add_icosphere("MastStrobe", (0.0, 0.0, 30.6), 0.62, "NavRed", subdivisions=1, smooth=False))
    hub_parts.append(add_box("HubHazardBand", (0.0, -5.88, 5.0), (6.6, 0.34, 0.76), "TacticalOrange"))

    # 4 multi-fin louvered thermal radiator arrays radiating cleanly aft (+Y) from lower hub!
    for sx in (-1, 1):
        for z_rad in (-12.5, -6.2):
            ang_r = radians(sx * 24.0)
            rot_r = (0.0, 0.0, -ang_r * 0.35)
            hub_parts.append(add_strut(f"RadBoom_{sx}_{z_rad:.1f}", (sx * 3.8, 4.2, z_rad), (sx * 6.8, 21.0, z_rad), 0.44, 0.44, "BrushedTi"))
            # 3 parallel louvered ceramic-pearl radiator fins separated cleanly along the manifold.
            for fin_i in range(3):
                fy = 9.2 + fin_i * 4.6
                fx = sx * (4.6 + fin_i * 0.68)
                hub_parts.append(add_box(f"RadFin_{sx}_{z_rad:.1f}_{fin_i}", (fx, fy, z_rad), (0.28, 3.8, 4.6), "RadiatorPearl", rot=rot_r))
                hub_parts.append(add_box(f"RadRib_{sx}_{z_rad:.1f}_{fin_i}", (fx, fy, z_rad), (0.36, 3.88, 0.36), "BrushedTi", rot=rot_r))
            # Diagonal brace truss stabilizing radiator manifold.
            hub_parts.append(add_strut(f"RadBrace_{sx}_{z_rad:.1f}", (sx * 3.6, 4.2, z_rad - 2.2), (sx * 5.6, 13.0, z_rad), 0.22, 0.22, "SlateGraphite"))

    # Twin segmented solar array wings flanking hub at Y = +10.4 m — ZERO Z-fighting!
    for sx in (-1, 1):
        hub_parts.append(add_strut(f"SolarRootBoom_{sx}", (sx * 3.8, 3.6, 13.8), (sx * 8.6, 10.4, 16.5), 0.72, 0.72, "BrushedTi"))
        hub_parts.append(add_box(f"SolarPowerBox_{sx}", (sx * 8.2, 10.2, 16.5), (1.8, 1.4, 2.2), "CopperFoil"))
        hub_parts.append(add_box(f"SolarSpine_{sx}", (sx * 27.6, 10.65, 16.5), (39.0, 0.56, 0.80), "BrushedTi"))
        hub_parts.append(add_box(f"SolarBus_{sx}", (sx * 27.6, 10.95, 16.5), (38.0, 0.22, 0.32), "CopperFoil"))
        for b in range(4):
            bx = sx * (12.8 + b * 9.8)
            for z_off in (-3.6, 3.6):
                rot_s = (radians(14.0), 0.0, 0.0)
                # Offset backframe cleanly behind photovoltaic slab along rotated local Y (+0.26 m) -> ZERO Z-fighting!
                dy = 0.24 * cos(radians(14.0))
                dz = 0.24 * sin(radians(14.0))
                hub_parts.append(add_box(f"SolarFrame_{sx}_{b}_{z_off:.1f}", (bx, 10.4 + dy, 16.5 + z_off + dz), (9.15, 0.18, 5.95), "SlateGraphite", rot=rot_s))
                hub_parts.append(add_box(f"SolarPanel_{sx}_{b}_{z_off:.1f}", (bx, 10.4, 16.5 + z_off), (8.75, 0.16, 5.55), "SolarDeepBlue", rot=rot_s))

    station_hub = join_group("StationHub", hub_parts, origin=(0.0, 0.0, 0.0))
    station_ring = join_group("StationRing", ring_parts, origin=(0.0, 0.0, 0.0))

    return export_asset(
        "asterion_exterior",
        station_hub,
        [station_ring],
        views=[
            ("front", 0, 8, 3.20),
            ("three_quarter", 36, 18, 3.15),
            ("dock_closeup", 16, 6, 1.35),
            ("side", 78, 12, 3.20),
            ("back_three_quarter", 142, 20, 3.20),
        ],
        extra_meta={
            "version": 2,
            "ring_outer_diameter_m": 84.0,
            "hub_core_height_m": 34.0,
            "habitat_pods": 8,
            "radial_spokes": 4,
            "articulated_nodes": ["StationRing"],
            "note": "Ring lies in Godot X-Y plane (matching shuttle_dock.gd); hub runs along Godot Y.",
        },
        exposure=0.34,
        res_x=800,
        res_y=560,
    )


BUILDERS = {
    "orbital_gate": build_orbital_gate,
    "range_target": build_range_target,
    "nav_buoy": build_nav_buoy,
    "bay_door": build_bay_door,
    "asterion_exterior": build_asterion_exterior,
}


def main():
    targets = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(BUILDERS.keys())
    results = []
    for aid in targets:
        if aid not in BUILDERS:
            print(f"[ORBITAL] Unknown asset id: {aid}", file=sys.stderr)
            sys.exit(1)
        results.append(BUILDERS[aid]())

    print("\n=== ORBITAL ASSETS SUMMARY ===")
    over = []
    for r in results:
        tag = "PASS" if r["budget_ok"] else "FAIL"
        print(f"  [{tag}] {r['asset_id']:18s} {r['glb_kb']:6.1f} KB | {r['verts']:5d} v / {r['tris']:5d} t | godot={r['godot_size_m']} m | nodes={r['nodes']}")
        if not r["budget_ok"]:
            over.append(r["asset_id"])
    if over:
        print(f"ERROR: Assets exceeded {GLB_BUDGET_KB:.0f} KB budget: {over}", file=sys.stderr)
        sys.exit(2)


if __name__ == "__main__":
    main()
