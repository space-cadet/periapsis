"""Shared Blender 4.5.3 LTS helpers for GLB optimization, PBR micro-detail, metric audit, and studio EEVEE critique."""
from math import cos, radians, sin
from pathlib import Path
import json
import bpy
from mathutils import Vector

REPO_ROOT = Path(__file__).resolve().parent.parent
TEX_DIR = REPO_ROOT / "art" / "_textures"


def ensure_blender_image_scale(max_size: int = 512, jpeg_quality: int = 85, use_jpeg_for_opaque: bool = True):
    """Downscale packed/loaded Blender images exceeding max_size and optionally re-encode opaque textures as JPEG."""
    stats = []
    for img in list(bpy.data.images):
        if img.type != "IMAGE":
            continue
        w, h = img.size[0], img.size[1]
        if w == 0 or h == 0:
            continue
        orig_w, orig_h = w, h
        scale = min(1.0, max_size / float(max(w, h)))
        if scale < 1.0:
            nw = max(16, int(round(w * scale)))
            nh = max(16, int(round(h * scale)))
            try:
                img.scale(nw, nh)
                w, h = nw, nh
            except Exception as exc:
                print(f"[AUDIT] WARNING: could not scale {img.name}: {exc}")
                continue
        if use_jpeg_for_opaque and img.name.lower().find("normal") == -1 and img.name.lower().find("nrm") == -1:
            is_alpha_used = img.alpha_mode != "NONE" and img.depth == 32
            if not is_alpha_used or img.name.lower().find("diffuse") != -1 or img.name.lower().find("skin") != -1:
                try:
                    tmp_path = Path(bpy.app.tempdir) / f"{Path(img.name).stem}_opt.jpg"
                    scene = bpy.context.scene
                    old_fmt = scene.render.image_settings.file_format
                    old_q = scene.render.image_settings.quality
                    scene.render.image_settings.file_format = "JPEG"
                    scene.render.image_settings.quality = jpeg_quality
                    img.save_render(str(tmp_path), scene=scene)
                    scene.render.image_settings.file_format = old_fmt
                    scene.render.image_settings.quality = old_q
                    img.filepath = str(tmp_path)
                    img.reload()
                    img.pack()
                except Exception:
                    pass
        stats.append({"name": img.name, "orig": f"{orig_w}x{orig_h}", "new": f"{w}x{h}"})
    return stats


def apply_micro_pbr_maps(mat, style: str = "brushed", scale: float = 1.0, normal_strength: float = 0.22):
    """Attach compact tileable glTF-exported roughness/normal maps so metals & polymers catch realistic light."""
    tex_map = {
        "brushed": ("metal_rough.png", "metal_norm.png"),
        "panel":   ("panel_rough.png", "panel_norm.png"),
        "rubber":  ("rubber_rough.png", "rubber_norm.png"),
    }
    if style not in tex_map or not mat.use_nodes:
        return
    rough_file = TEX_DIR / tex_map[style][0]
    norm_file = TEX_DIR / tex_map[style][1]
    if not (rough_file.exists() and norm_file.exists()):
        return

    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf is None:
        return

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (scale, scale, scale)
    nt.links.new(tex_coord.outputs["UV"], mapping.inputs["Vector"])

    # Roughness variation map (glTF exports Image Texture -> Roughness cleanly!)
    r_tex = nt.nodes.new("ShaderNodeTexImage")
    r_img = bpy.data.images.load(str(rough_file), check_existing=True)
    r_img.colorspace_settings.name = "Non-Color"
    r_tex.image = r_img
    nt.links.new(mapping.outputs["Vector"], r_tex.inputs["Vector"])
    nt.links.new(r_tex.outputs["Color"], bsdf.inputs["Roughness"])

    # Tangent-space micro-normal map (glTF exports cleanly!)
    n_tex = nt.nodes.new("ShaderNodeTexImage")
    n_img = bpy.data.images.load(str(norm_file), check_existing=True)
    n_img.colorspace_settings.name = "Non-Color"
    n_tex.image = n_img
    n_node = nt.nodes.new("ShaderNodeNormalMap")
    n_node.inputs["Strength"].default_value = normal_strength
    nt.links.new(mapping.outputs["Vector"], n_tex.inputs["Vector"])
    nt.links.new(n_tex.outputs["Color"], n_node.inputs["Color"])
    nt.links.new(n_node.outputs["Normal"], bsdf.inputs["Normal"])


def apply_orbital_hull_maps(mat, scale: float = 1.0, normal_strength: float = 0.34, use_albedo: bool = True, albedo_mix: float = 1.0):
    """Attach the shared 1024x1024 orbital hull trim sheet (albedo/norm/rough) for glTF-clean PBR detail."""
    alb_file = TEX_DIR / "orbital_hull_albedo.jpg"
    rough_file = TEX_DIR / "orbital_hull_rough.png"
    if not rough_file.exists():
        rough_file = TEX_DIR / "orbital_hull_rough.jpg"
    norm_file = TEX_DIR / "orbital_hull_norm.png"
    if not (rough_file.exists() and norm_file.exists()):
        apply_micro_pbr_maps(mat, style="panel", scale=scale, normal_strength=normal_strength)
        return
    if not mat.use_nodes:
        return
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf is None:
        return

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (scale, scale, scale)
    nt.links.new(tex_coord.outputs["UV"], mapping.inputs["Vector"])

    if use_albedo and alb_file.exists():
        base_col = tuple(bsdf.inputs["Base Color"].default_value)
        a_tex = nt.nodes.new("ShaderNodeTexImage")
        a_img = bpy.data.images.load(str(alb_file), check_existing=True)
        a_img.colorspace_settings.name = "sRGB"
        a_tex.image = a_img
        nt.links.new(mapping.outputs["Vector"], a_tex.inputs["Vector"])
        mix_node = nt.nodes.new("ShaderNodeMix")
        mix_node.data_type = "RGBA"
        mix_node.blend_type = "MULTIPLY"
        mix_node.inputs["Factor"].default_value = 1.0
        nt.links.new(a_tex.outputs["Color"], mix_node.inputs["A"])
        mix_node.inputs["B"].default_value = base_col
        nt.links.new(mix_node.outputs["Result"], bsdf.inputs["Base Color"])

    r_tex = nt.nodes.new("ShaderNodeTexImage")
    r_img = bpy.data.images.load(str(rough_file), check_existing=True)
    r_img.colorspace_settings.name = "Non-Color"
    r_tex.image = r_img
    nt.links.new(mapping.outputs["Vector"], r_tex.inputs["Vector"])
    nt.links.new(r_tex.outputs["Color"], bsdf.inputs["Roughness"])

    n_tex = nt.nodes.new("ShaderNodeTexImage")
    n_img = bpy.data.images.load(str(norm_file), check_existing=True)
    n_img.colorspace_settings.name = "Non-Color"
    n_tex.image = n_img
    n_node = nt.nodes.new("ShaderNodeNormalMap")
    n_node.inputs["Strength"].default_value = normal_strength
    nt.links.new(mapping.outputs["Vector"], n_tex.inputs["Vector"])
    nt.links.new(n_tex.outputs["Color"], n_node.inputs["Color"])
    nt.links.new(n_node.outputs["Normal"], bsdf.inputs["Normal"])


def collect_scene_metrics(objects):
    """Return metric bounding box, vert/tri counts, material count, and armature bone count."""
    verts = 0
    tris = 0
    mats = set()
    bones = 0
    mins = Vector((1e9, 1e9, 1e9))
    maxs = Vector((-1e9, -1e9, -1e9))
    has_bounds = False

    for obj in objects:
        if obj.type == "MESH" and obj.data is not None:
            verts += len(obj.data.vertices)
            obj.data.calc_loop_triangles()
            tris += len(obj.data.loop_triangles)
            for m in obj.data.materials:
                if m:
                    mats.add(m.name)
            for corner in obj.bound_box:
                wc = obj.matrix_world @ Vector(corner)
                mins.x = min(mins.x, wc.x)
                mins.y = min(mins.y, wc.y)
                mins.z = min(mins.z, wc.z)
                maxs.x = max(maxs.x, wc.x)
                maxs.y = max(maxs.y, wc.y)
                maxs.z = max(maxs.z, wc.z)
                has_bounds = True
        elif obj.type == "ARMATURE" and obj.data is not None:
            bones += len(obj.data.bones)

    size = (maxs - mins) if has_bounds else Vector((0, 0, 0))
    center = (mins + maxs) * 0.5 if has_bounds else Vector((0, 0, 0))
    return {
        "verts": verts,
        "tris": tris,
        "materials": len(mats),
        "bones": bones,
        "size_m": [round(size.x, 3), round(size.y, 3), round(size.z, 3)],
        "min_m": [round(mins.x, 3), round(mins.y, 3), round(mins.z, 3)],
        "max_m": [round(maxs.x, 3), round(maxs.y, 3), round(maxs.z, 3)],
        "center_m": [round(center.x, 3), round(center.y, 3), round(center.z, 3)],
    }


def _build_contrast_world(scene):
    """Build a dark high-contrast studio world with bright horizon/overhead reflection bands for metals."""
    world = bpy.data.worlds.new("LookdevStudioWorld")
    scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.inputs["Strength"].default_value = 1.0

    coord = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    elems = ramp.color_ramp.elements
    # Deep obsidian floor bounce -> crisp cool studio reflection band -> dark zenith -> overhead softbox
    elems[0].position = 0.0
    elems[0].color = (0.015, 0.020, 0.028, 1.0)
    elems[1].position = 0.22
    elems[1].color = (0.04, 0.055, 0.08, 1.0)
    e2 = ramp.color_ramp.elements.new(0.48)
    e2.color = (0.28, 0.34, 0.44, 1.0)
    e3 = ramp.color_ramp.elements.new(0.56)
    e3.color = (0.025, 0.032, 0.045, 1.0)
    e4 = ramp.color_ramp.elements.new(0.84)
    e4.color = (0.55, 0.62, 0.72, 1.0)

    # Map Z in [-1, 1] -> [0, 1]
    math_map = nt.nodes.new("ShaderNodeMapRange")
    math_map.inputs["From Min"].default_value = -0.5
    math_map.inputs["From Max"].default_value = 1.0

    nt.links.new(coord.outputs["Generated"], sep.inputs["Vector"])
    nt.links.new(sep.outputs["Z"], math_map.inputs["Value"])
    nt.links.new(math_map.outputs["Result"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])


def setup_eevee_studio(target: Vector, radius: float, res_x: int = 640, res_y: int = 480, samples: int = 24, add_floor: bool = True):
    """Configure high-contrast cinematic EEVEE studio lighting, AgX Punchy look, and optional reflective dark floor."""
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.eevee.taa_render_samples = samples
    scene.render.resolution_x = res_x
    scene.render.resolution_y = res_y
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"

    # Punchy AgX look preserves rich contrast & vivid emissives without chalky washout
    try:
        scene.view_settings.view_transform = "AgX"
        for candidate in ("AgX - Punchy", "AgX - High Contrast", "AgX - Medium High Contrast"):
            try:
                scene.view_settings.look = candidate
                break
            except Exception:
                continue
        scene.view_settings.exposure = 0.25
    except Exception:
        pass

    _build_contrast_world(scene)

    d = max(radius * 3.0, 0.8)
    energy_scale = (d / 2.5) ** 2
    lights = [
        # Tight warm key for sharp bevel speculars
        ("KeyLight", (target.x + d * 0.85, target.y - d * 0.90, target.z + d * 0.72), 340.0 * energy_scale, d * 0.34, (1.0, 0.93, 0.82)),
        # Restrained cool fill to keep shadow side readable but dramatic
        ("FillLight", (target.x - d * 1.05, target.y - d * 0.55, target.z + d * 0.25), 55.0 * energy_scale, d * 0.85, (0.58, 0.76, 1.0)),
        # Strong crisp cool-cyan rim light separating silhouettes from dark backdrop
        ("RimLight", (target.x - d * 0.35, target.y + d * 1.05, target.z + d * 0.65), 260.0 * energy_scale, d * 0.38, (0.72, 0.92, 1.0)),
        # Thin overhead specular strip for sleek hull/slide highlights
        ("TopStrip", (target.x + d * 0.15, target.y - d * 0.15, target.z + d * 1.15), 160.0 * energy_scale, d * 0.22, (0.95, 0.98, 1.0)),
    ]
    for name, loc, energy, size, color in lights:
        ldata = bpy.data.lights.new(name, type="AREA")
        ldata.energy = energy
        ldata.color = color
        ldata.size = size
        lobj = bpy.data.objects.new(name, ldata)
        scene.collection.objects.link(lobj)
        lobj.location = loc
        lobj.rotation_euler = (target - lobj.location).to_track_quat("-Z", "Y").to_euler()

    floor_obj = None
    if add_floor:
        bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=max(radius * 3.5, 1.2), depth=0.01, location=(target.x, target.y, -0.005))
        floor_obj = bpy.context.active_object
        floor_obj.name = "AuditFloor"
        fmat = bpy.data.materials.new("AuditFloorMat")
        fmat.use_nodes = True
        bsdf = fmat.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            bsdf.inputs["Base Color"].default_value = (0.045, 0.055, 0.072, 1.0)
            bsdf.inputs["Metallic"].default_value = 0.25
            bsdf.inputs["Roughness"].default_value = 0.38
        floor_obj.data.materials.append(fmat)

    cam_data = bpy.data.cameras.new("AuditCamera")
    cam_data.lens = 50.0
    cam_data.clip_start = 0.01
    cam_data.clip_end = 100.0
    cam_obj = bpy.data.objects.new("AuditCamera", cam_data)
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj
    return cam_obj, floor_obj


def render_orbit_views(out_dir: Path, target: Vector, radius: float, views=None, res_x: int = 640, res_y: int = 480, add_floor: bool = True):
    """Render orbit angles (name, azimuth_deg, elevation_deg, dist_mult) around target."""
    out_dir.mkdir(parents=True, exist_ok=True)
    if views is None:
        views = [
            ("front", 0, 10, 2.75),
            ("three_quarter", 38, 18, 2.85),
            ("right", 90, 8, 2.75),
            ("back", 180, 12, 2.75),
        ]
    cam_obj, _ = setup_eevee_studio(target, radius, res_x=res_x, res_y=res_y, add_floor=add_floor)
    scene = bpy.context.scene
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
    return rendered


def write_audit_json(path: Path, data: dict):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
