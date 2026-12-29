"""Lookdev + micro-PBR upgrade for Pip (loads art/pip/pip.blend, preserves 100% identical 21-joint hierarchy).

Run from repository root:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/pip_v2.py

Outputs (leaves packaged art/pip/* untouched):
    art/pip_v2/pip_v2.blend
    art/pip_v2/pip_v2.glb
    art/pip_v2/renders/*.png
    art/pip_v2/audit.json
"""
from math import radians
from pathlib import Path
import sys
import bpy
from mathutils import Vector

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "tools"))
import blender_audit

SRC_BLEND = REPO_ROOT / "art" / "pip" / "pip.blend"
OUT_DIR = REPO_ROOT / "art" / "pip_v2"


def upgrade_material(mat):
    if not mat or not mat.use_nodes:
        return
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is None:
        return
    name = mat.name
    if name == "Porcelain":
        bsdf.inputs["Base Color"].default_value = (0.86, 0.82, 0.72, 1.0)
        bsdf.inputs["Metallic"].default_value = 0.08
        bsdf.inputs["Roughness"].default_value = 0.24
        if "Coat Weight" in bsdf.inputs:
            bsdf.inputs["Coat Weight"].default_value = 0.55
            bsdf.inputs["Coat Roughness"].default_value = 0.08
        blender_audit.apply_micro_pbr_maps(mat, style="panel", scale=1.8, normal_strength=0.18)
    elif name == "Graphite":
        bsdf.inputs["Base Color"].default_value = (0.075, 0.086, 0.102, 1.0)
        bsdf.inputs["Metallic"].default_value = 0.68
        blender_audit.apply_micro_pbr_maps(mat, style="brushed", scale=2.4, normal_strength=0.24)
    elif name == "Titanium":
        bsdf.inputs["Base Color"].default_value = (0.48, 0.46, 0.42, 1.0)
        bsdf.inputs["Metallic"].default_value = 0.92
        blender_audit.apply_micro_pbr_maps(mat, style="brushed", scale=2.8, normal_strength=0.26)
    elif name == "Bronze":
        bsdf.inputs["Base Color"].default_value = (0.68, 0.34, 0.18, 1.0)
        bsdf.inputs["Metallic"].default_value = 0.94
        blender_audit.apply_micro_pbr_maps(mat, style="brushed", scale=2.4, normal_strength=0.20)
    elif name == "Rubber":
        bsdf.inputs["Base Color"].default_value = (0.032, 0.036, 0.045, 1.0)
        bsdf.inputs["Metallic"].default_value = 0.02
        blender_audit.apply_micro_pbr_maps(mat, style="rubber", scale=4.0, normal_strength=0.28)
    elif name == "Optic":
        bsdf.inputs["Base Color"].default_value = (0.02, 0.14, 0.24, 1.0)
        bsdf.inputs["Metallic"].default_value = 0.88
        bsdf.inputs["Roughness"].default_value = 0.05
        bsdf.inputs["Emission Color"].default_value = (0.14, 0.78, 1.0, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 1.1
    elif name == "Amber":
        bsdf.inputs["Base Color"].default_value = (1.0, 0.62, 0.14, 1.0)
        bsdf.inputs["Emission Color"].default_value = (1.0, 0.64, 0.16, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 4.2


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SRC_BLEND))
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]

    # Smart-UV unwrap each joint mesh individually (preserves exact parent/child pivot hierarchy!)
    for obj in meshes:
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=radians(66.0), island_margin=0.02)
        bpy.ops.object.mode_set(mode="OBJECT")

    for mat in list(bpy.data.materials):
        upgrade_material(mat)

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    metrics = blender_audit.collect_scene_metrics(meshes)
    metrics["nodes"] = [o.name for o in meshes]
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT_DIR / "pip_v2.blend"))

    glb_path = OUT_DIR / "pip_v2.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(glb_path),
        export_format="GLB",
        export_animations=False,
        export_normals=True,
        export_materials="EXPORT",
    )
    glb_kb = round(glb_path.stat().st_size / 1024.0, 1)
    metrics["glb_kb"] = glb_kb
    metrics["asset_id"] = "pip_v2"
    print(f"[PIP_V2] Exported {glb_path} ({glb_kb} KB) | {metrics['verts']} v / {metrics['tris']} t | joints={len(meshes)} | size={metrics['size_m']} m")

    target = Vector(metrics["center_m"])
    sx, sy, sz = metrics["size_m"]
    radius = max(sx, sy, sz) * 0.56
    blender_audit.render_orbit_views(
        OUT_DIR / "renders",
        target=target,
        radius=radius,
        views=[
            ("front", 0, 8, 2.85),
            ("three_quarter", 36, 15, 2.85),
            ("right", 90, 8, 2.85),
            ("back", 180, 12, 2.85),
        ],
        res_x=640,
        res_y=640,
        add_floor=True,
    )
    blender_audit.write_audit_json(OUT_DIR / "audit.json", metrics)


if __name__ == "__main__":
    main()
