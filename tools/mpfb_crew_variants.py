"""Generate 3 distinct Asterion MPFB2 human crew variants (53-bone game_engine rig, 4 NLA clips):
    1. art/crew_engineer/crew_engineer.{blend,glb}
    2. art/crew_security/crew_security.{blend,glb}
    3. art/crew_scientist/crew_scientist.{blend,glb}

Run from repository root (omit --factory-startup so the installed MPFB2 extension loads):
    /Applications/Blender.app/Contents/MacOS/Blender -b --python-exit-code 1 -P tools/mpfb_crew_variants.py
"""
from pathlib import Path
import sys
import bpy
from mathutils import Vector

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools"))
import blender_audit
from mpfb_animate_demo import add_asset, clear_scene, ensure_mpfb, reset_pose
from mpfb_anya import (
    build_float,
    build_idle,
    build_talk,
    build_walk,
    decimate_skinned_mesh,
    override_material_solid,
)

ART_DIR = REPO_ROOT / "art"

CREW_SPECS = [
    {
        "id": "crew_engineer",
        "macro": {"gender": 0.90, "age": 0.62, "muscle": 0.62, "weight": 0.56, "height": 0.72},
        "skin": "middleage_african_male/middleage_african_male.mhmat",
        "assets": [
            ("low-poly/low-poly.mhclo", "eyes", "Eyes"),
            ("eyebrow004/eyebrow004.mhclo", "eyebrows", "Eyebrows"),
            ("eyelashes01/eyelashes01.mhclo", "eyelashes", "Eyelashes"),
            ("short02/short02.mhclo", "hair", "Hair"),
            ("male_worksuit01/male_worksuit01.mhclo", "clothes", "Clothes"),
            ("shoes03/shoes03.mhclo", "clothes", "Shoes"),
        ],
        "colors": {
            "hair": ((0.05, 0.04, 0.035, 1.0), 0.04, 0.62),
            "suit": ((0.76, 0.44, 0.14, 1.0), 0.08, 0.56),   # Warm industrial amber jumpsuit
            "shoes": ((0.08, 0.09, 0.10, 1.0), 0.18, 0.52),
        },
        "suit_key": "male_worksuit01",
    },
    {
        "id": "crew_security",
        "macro": {"gender": 0.12, "age": 0.42, "muscle": 0.64, "weight": 0.42, "height": 0.62},
        "skin": "young_caucasian_female/young_caucasian_female.mhmat",
        "assets": [
            ("low-poly/low-poly.mhclo", "eyes", "Eyes"),
            ("eyebrow002/eyebrow002.mhclo", "eyebrows", "Eyebrows"),
            ("eyelashes01/eyelashes01.mhclo", "eyelashes", "Eyelashes"),
            ("braid01/braid01.mhclo", "hair", "Hair"),
            ("toigo_female_double-breasted_suit/toigo_female_double-breasted_suit.mhclo", "clothes", "Clothes"),
            ("shoes02/shoes02.mhclo", "clothes", "Shoes"),
        ],
        "colors": {
            "hair": ((0.22, 0.12, 0.07, 1.0), 0.05, 0.54),
            "suit": ((0.12, 0.19, 0.28, 1.0), 0.18, 0.44),   # Full-coverage tactical navy-slate security uniform
            "shoes": ((0.05, 0.055, 0.065, 1.0), 0.20, 0.44),
        },
        "suit_key": "toigo_female_double-breasted_suit",
    },
    {
        "id": "crew_scientist",
        "macro": {"gender": 0.88, "age": 0.58, "muscle": 0.42, "weight": 0.48, "height": 0.60},
        "skin": "middleage_asian_male/middleage_asian_male.mhmat",
        "assets": [
            ("low-poly/low-poly.mhclo", "eyes", "Eyes"),
            ("eyebrow003/eyebrow003.mhclo", "eyebrows", "Eyebrows"),
            ("eyelashes01/eyelashes01.mhclo", "eyelashes", "Eyelashes"),
            ("short04/short04.mhclo", "hair", "Hair"),
            ("toigo_male_suit_3/toigo_male_suit_3.mhclo", "clothes", "Clothes"),
            ("frankyaye_glasses_library_male/frankyaye_glasses_library_male.mhclo", "clothes", "Clothes"),
            ("shoes01/shoes01.mhclo", "clothes", "Shoes"),
        ],
        "colors": {
            "hair": ((0.04, 0.038, 0.036, 1.0), 0.04, 0.56),
            "suit": ((0.80, 0.82, 0.79, 1.0), 0.06, 0.54),   # Crisp pearl science coat/suit
            "shoes": ((0.06, 0.07, 0.085, 1.0), 0.24, 0.40),
        },
        "suit_key": "toigo_male_suit_3",
    },
]


def build_variant(spec):
    from bl_ext.blender_org.mpfb.services.assetservice import AssetService
    from bl_ext.blender_org.mpfb.services.humanservice import HumanService
    from bl_ext.blender_org.mpfb.services.targetservice import TargetService

    cid = spec["id"]
    out_dir = ART_DIR / cid
    out_dir.mkdir(parents=True, exist_ok=True)
    clear_scene()

    macro = TargetService.get_default_macro_info_dict()
    macro.update(spec["macro"])

    basemesh = HumanService.create_human(
        mask_helpers=True,
        detailed_helpers=True,
        extra_vertex_groups=True,
        feet_on_ground=True,
        scale=0.1,
        macro_detail_dict=macro,
    )
    basemesh.name = f"{cid}_Human"

    rig = HumanService.add_builtin_rig(basemesh, "game_engine", import_weights=True)
    rig.name = f"{cid}_GameRig"

    skin_path = AssetService.find_asset_absolute_path(spec["skin"], asset_subdir="skins")
    if skin_path:
        HumanService.set_character_skin(skin_path, basemesh, skin_type="GAMEENGINE", material_instances=False)

    attached = []
    hair_obj = suit_obj = shoes_obj = None
    for rel, subdir, atype in spec["assets"]:
        obj = add_asset(HumanService, AssetService, basemesh, rel, subdir, atype)
        if obj is not None:
            attached.append(obj)
            if atype == "Hair":
                hair_obj = obj
            elif spec["suit_key"] in rel:
                suit_obj = obj
            elif atype == "Shoes":
                shoes_obj = obj

    if hair_obj is not None:
        hc, hm, hr = spec["colors"]["hair"]
        override_material_solid(hair_obj, hc, metal=hm, rough=hr, clear_normal=True)
    if suit_obj is not None:
        sc, sm, sr = spec["colors"]["suit"]
        override_material_solid(suit_obj, sc, metal=sm, rough=sr, clear_normal=False)
        # Keep crisp full-resolution clothing geometry with tiny outward offset to prevent skin clipping
        decimate_skinned_mesh(suit_obj, 0.96, outward_offset=0.0025)
    if shoes_obj is not None:
        bc, bm, br = spec["colors"]["shoes"]
        override_material_solid(shoes_obj, bc, metal=bm, rough=br, clear_normal=False)
        decimate_skinned_mesh(shoes_obj, 0.96, outward_offset=0.0015)

    for img in list(bpy.data.images):
        if img.users == 0:
            bpy.data.images.remove(img)

    # Keep crisp 1024px skin textures (quality-first!)
    img_stats = blender_audit.ensure_blender_image_scale(max_size=1024, jpeg_quality=88, use_jpeg_for_opaque=True)

    build_idle(rig)
    build_walk(rig)
    talk_a = build_talk(rig)
    build_float(rig)

    all_objs = [rig, basemesh] + [o for o in attached if o.name in bpy.data.objects]
    metrics = blender_audit.collect_scene_metrics(all_objs)

    bpy.ops.wm.save_as_mainfile(filepath=str(out_dir / f"{cid}.blend"))

    rig.animation_data.action = None
    for track in rig.animation_data.nla_tracks:
        track.mute = False

    bpy.ops.object.select_all(action="DESELECT")
    for o in all_objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = rig

    glb_path = out_dir / f"{cid}.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(glb_path),
        use_selection=True,
        export_format="GLB",
        export_animations=True,
        export_nla_strips=True,
        export_force_sampling=True,
        export_apply=True,
        export_yup=True,
    )
    glb_kb = round(glb_path.stat().st_size / 1024.0, 1)
    metrics["glb_kb"] = glb_kb
    metrics["asset_id"] = cid
    metrics["animations"] = [t.name for t in rig.animation_data.nla_tracks]
    metrics["images_optimized"] = len(img_stats)
    print(f"[CREW] {cid}: {glb_kb} KB | {metrics['verts']} v / {metrics['tris']} t | anims={metrics['animations']}")

    for track in rig.animation_data.nla_tracks:
        track.mute = True
    reset_pose(rig)
    rig.animation_data.action = talk_a
    bpy.context.scene.frame_set(24)

    height = max(metrics["size_m"][2], 1.5)
    target = Vector((0.0, 0.0, height * 0.52))
    blender_audit.render_orbit_views(
        out_dir / "renders",
        target=target,
        radius=height * 0.56,
        views=[("front", 0, 6, 3.0), ("three_quarter", 32, 12, 3.0)],
        res_x=560,
        res_y=560,
        add_floor=True,
    )
    blender_audit.write_audit_json(out_dir / "audit.json", metrics)


def main():
    ensure_mpfb()
    for spec in CREW_SPECS:
        build_variant(spec)


if __name__ == "__main__":
    main()
