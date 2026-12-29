"""Headless MPFB2 + Rigify detailed character test for Asterion.

Run from repository root:
    /Applications/Blender.app/Contents/MacOS/Blender -b -P tools/mpfb_test.py

Outputs (leaves all existing packaged assets untouched):
    art/mpfb_test/mpfb_test.blend
    art/mpfb_test/mpfb_test.glb
    art/mpfb_test/renders/{front,right,back,three_quarter,portrait}.png
"""
from pathlib import Path
import bpy
from mathutils import Vector

REPO_ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = REPO_ROOT / "art" / "mpfb_test"
RENDER_DIR = OUT_DIR / "renders"


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def ensure_addons():
    bpy.ops.preferences.addon_enable(module="rigify")
    import addon_utils
    _, loaded_state = addon_utils.check("bl_ext.blender_org.mpfb")
    if not loaded_state:
        bpy.ops.preferences.addon_enable(module="bl_ext.blender_org.mpfb")


def setup_studio(scene, target_center, height):
    scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.resolution_x = 640
    scene.render.resolution_y = 640
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"

    world = bpy.data.worlds.new("StudioWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.09, 0.11, 0.14, 1.0)
        bg.inputs["Strength"].default_value = 1.0

    # Key, fill, rim lights
    lights = [
        ("KeyLight", "AREA", (2.0, -2.6, height * 1.25), 160.0, 2.2, (1.0, 0.96, 0.90)),
        ("FillLight", "AREA", (-2.6, -1.8, height * 0.9), 75.0, 2.6, (0.78, 0.88, 1.0)),
        ("RimLight", "AREA", (0.0, 2.6, height * 1.3), 120.0, 1.8, (0.85, 0.95, 1.0)),
    ]
    for name, ltype, loc, energy, size, color in lights:
        ldata = bpy.data.lights.new(name, type=ltype)
        ldata.energy = energy
        ldata.color = color
        if hasattr(ldata, "size"):
            ldata.size = size
        lobj = bpy.data.objects.new(name, ldata)
        scene.collection.objects.link(lobj)
        lobj.location = loc
        direction = target_center - lobj.location
        lobj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()

    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=1.2, depth=0.02, location=(0.0, 0.0, -0.01))
    floor = bpy.context.active_object
    floor.name = "PreviewFloor"
    fmat = bpy.data.materials.new("PreviewFloorMat")
    fmat.use_nodes = True
    fbsdf = fmat.node_tree.nodes.get("Principled BSDF")
    if fbsdf:
        fbsdf.inputs["Base Color"].default_value = (0.16, 0.19, 0.23, 1.0)
        fbsdf.inputs["Roughness"].default_value = 0.85
    floor.data.materials.append(fmat)

    cam_data = bpy.data.cameras.new("PreviewCamera")
    cam_data.lens = 50.0
    cam_obj = bpy.data.objects.new("PreviewCamera", cam_data)
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj
    return cam_obj


def render_views(scene, cam_obj, target_center, height):
    RENDER_DIR.mkdir(parents=True, exist_ok=True)
    dist = height * 2.05
    head_target = Vector((0.0, 0.0, height * 0.89))

    # MPFB humans face -Y in Blender (+Z up)
    views = {
        "front": ((0.0, -dist, target_center.z + 0.08), target_center, 50.0),
        "right": ((dist, 0.0, target_center.z + 0.08), target_center, 50.0),
        "back": ((0.0, dist, target_center.z + 0.08), target_center, 50.0),
        "three_quarter": ((dist * 0.62, -dist * 0.78, target_center.z + 0.25), target_center, 50.0),
        "portrait": ((0.22, -0.78, height * 0.90), head_target, 70.0),
    }
    for name, (loc, look_at, lens) in views.items():
        cam_obj.data.lens = lens
        cam_obj.location = Vector(loc)
        direction = look_at - cam_obj.location
        cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        out_path = RENDER_DIR / f"{name}.png"
        scene.render.filepath = str(out_path)
        bpy.ops.render.render(write_still=True)
        print(f"[MPFB_TEST] Rendered {out_path}")


def add_asset(HumanService, AssetService, basemesh, rel_path, subdir, asset_type):
    full_path = AssetService.find_asset_absolute_path(rel_path, asset_subdir=subdir)
    if not full_path:
        print(f"[MPFB_TEST] WARNING: asset not found: {subdir}/{rel_path}")
        return None
    obj = HumanService.add_mhclo_asset(
        full_path,
        basemesh,
        asset_type=asset_type,
        subdiv_levels=0,
        material_type="MAKESKIN",
        set_up_rigging=True,
        interpolate_weights=True,
        import_subrig=False,
        import_weights=True,
    )
    print(f"[MPFB_TEST] Added {asset_type}: {rel_path} -> {obj.name if obj else 'None'}")
    return obj


def main():
    clear_scene()
    ensure_addons()

    from bl_ext.blender_org.mpfb.services.assetservice import AssetService
    from bl_ext.blender_org.mpfb.services.humanservice import HumanService
    from bl_ext.blender_org.mpfb.services.rigservice import RigService
    from bl_ext.blender_org.mpfb.services.targetservice import TargetService

    macro = TargetService.get_default_macro_info_dict()
    macro["gender"] = 0.20
    macro["age"] = 0.45
    macro["muscle"] = 0.52
    macro["weight"] = 0.45
    macro["height"] = 0.55

    basemesh = HumanService.create_human(
        mask_helpers=True,
        detailed_helpers=True,
        extra_vertex_groups=True,
        feet_on_ground=True,
        scale=0.1,
        macro_detail_dict=macro,
    )
    basemesh.name = "MPFB_Human"

    # Add Rigify metarig before dressing so added assets inherit weights cleanly
    metarig = HumanService.add_builtin_rig(basemesh, "rigify.human", import_weights=True)

    # Apply skin (GAMEENGINE uses glTF-compatible Principled BSDF textures)
    skin_path = AssetService.find_asset_absolute_path(
        "young_asian_female/young_asian_female.mhmat", asset_subdir="skins"
    )
    if skin_path:
        HumanService.set_character_skin(
            skin_path, basemesh, skin_type="GAMEENGINE", material_instances=False
        )
        print(f"[MPFB_TEST] Applied skin: {skin_path}")
    else:
        print("[MPFB_TEST] WARNING: skin not found")

    attached = []
    for rel, subdir, atype in [
        ("low-poly/low-poly.mhclo", "eyes", "Eyes"),
        ("eyebrow002/eyebrow002.mhclo", "eyebrows", "Eyebrows"),
        ("eyelashes01/eyelashes01.mhclo", "eyelashes", "Eyelashes"),
        ("teeth_base/teeth_base.mhclo", "teeth", "Teeth"),
        ("bob02/bob02.mhclo", "hair", "Hair"),
        ("female_sportsuit01/female_sportsuit01.mhclo", "clothes", "Clothes"),
    ]:
        obj = add_asset(HumanService, AssetService, basemesh, rel, subdir, atype)
        if obj is not None:
            attached.append(obj)

    rig = RigService.generate_rigify_rig(metarig, name="MPFB_Rig", meta_rig_action="hide")

    bbox_world = [basemesh.matrix_world @ Vector(corner) for corner in basemesh.bound_box]
    min_z = min(v.z for v in bbox_world)
    max_z = max(v.z for v in bbox_world)
    height = max(max_z - min_z, 1.0)
    center = Vector((0.0, 0.0, min_z + height * 0.5))

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    blend_path = OUT_DIR / "mpfb_test.blend"
    bpy.ops.wm.save_as_mainfile(filepath=str(blend_path))
    print(f"[MPFB_TEST] Saved {blend_path}")

    # Export GLB with human + attached assets + generated Rigify deform bones
    bpy.ops.object.select_all(action="DESELECT")
    basemesh.select_set(True)
    for obj in attached:
        if obj.name in bpy.data.objects:
            obj.select_set(True)
    if rig is not None:
        rig.select_set(True)
        bpy.context.view_layer.objects.active = rig
    else:
        bpy.context.view_layer.objects.active = basemesh

    glb_path = OUT_DIR / "mpfb_test.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(glb_path),
        use_selection=True,
        export_format="GLB",
        export_def_bones=True,
        export_apply=True,
        export_yup=True,
    )
    print(f"[MPFB_TEST] Exported {glb_path}")

    scene = bpy.context.scene
    cam_obj = setup_studio(scene, center, height)
    render_views(scene, cam_obj, center, height)

    total_verts = len(basemesh.data.vertices) + sum(len(o.data.vertices) for o in attached if o.type == "MESH")
    total_faces = len(basemesh.data.polygons) + sum(len(o.data.polygons) for o in attached if o.type == "MESH")
    print(
        f"[MPFB_TEST] Height={height:.3f}m Parts={1 + len(attached)} "
        f"TotalVerts={total_verts} TotalFaces={total_faces} Bones={len(rig.data.bones) if rig else 0}"
    )


if __name__ == "__main__":
    main()
