"""Render GardenOfDays catalog thumbnails with Blender's 2.5D orthographic camera.

Usage (Windows, from repo root):

    & "D:\\apps\\Blender Foundation\\Blender 5.3\\blender.exe" --background --factory-startup `
        --python "tools\\blender\\render_catalog_2p5d.py" -- `
        --source "E:\\AI\\mcp\\blender\\output" `
        --out "entry\\src\\main\\resources\\rawfile\\catalog"

The source folder is expected to contain the nine authored .blend files in
per-flower subfolders.  Output is 512x640 RGBA with a transparent background
so the ArkUI catalog card can supply its own surface.
"""

import argparse
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

FLOWERS = [
    ("daisy", "奶油白雏菊", "GardenOfDays_Flower_Daisy.blend"),
    ("tulip", "樱花粉郁金香", "GardenOfDays_Tulip_Pink.blend"),
    ("cosmos", "淡黄波斯菊", "GardenOfDays_Cosmos_Yellow.blend"),
    ("lavender", "淡紫薰衣草", "GardenOfDays_Lavender.blend"),
    ("lily", "奶油白铃兰", "GardenOfDays_LilyOfTheValley.blend"),
    ("camellia", "奶油粉山茶花", "GardenOfDays_Camellia.blend"),
    ("forget_me_not", "天空蓝勿忘我", "GardenOfDays_ForgetMeNot.blend"),
    ("sakura", "粉白樱花", "GardenOfDays_CherryBlossom.blend"),
    ("bellflower", "淡紫风铃草", "GardenOfDays_Bellflower.blend"),
]

RES_X = 512
RES_Y = 640
ELEVATION_DEG = 40.0
AZIMUTH_DEG = 45.0
MARGIN = 1.12


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1:]
    else:
        argv = []
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", required=True)
    parser.add_argument("--out", required=True)
    return parser.parse_args(argv)


def renderable_meshes():
    out = []
    for obj in bpy.data.objects:
        if obj.type != "MESH":
            continue
        if obj.hide_render:
            continue
        if obj.name.startswith("Studio_"):
            continue
        if obj.name.startswith("Stage_"):
            continue
        out.append(obj)
    return out


def world_bbox(objects):
    mn = Vector((1e9, 1e9, 1e9))
    mx = Vector((-1e9, -1e9, -1e9))
    for obj in objects:
        for corner in obj.bound_box:
            world = obj.matrix_world @ Vector(corner)
            for axis in range(3):
                mn[axis] = min(mn[axis], world[axis])
                mx[axis] = max(mx[axis], world[axis])
    return mn, mx


def look_rotation(direction):
    forward = -direction.normalized()
    right = forward.cross(Vector((0.0, 0.0, 1.0))).normalized()
    up = right.cross(forward).normalized()
    return Matrix((
        (right.x, up.x, -forward.x, 0.0),
        (right.y, up.y, -forward.y, 0.0),
        (right.z, up.z, -forward.z, 0.0),
        (0.0, 0.0, 0.0, 1.0),
    ))


def prepare_scene():
    scene = bpy.context.scene
    for name in ("Studio_Ground", "Studio_Backdrop"):
        obj = bpy.data.objects.get(name)
        if obj is not None:
            obj.hide_render = True
    for collection in bpy.data.collections:
        if collection.name.startswith("Growth_Stages"):
            collection.hide_render = True

    scene.render.engine = "BLENDER_EEVEE"
    scene.render.film_transparent = True
    scene.render.resolution_x = RES_X
    scene.render.resolution_y = RES_Y
    scene.render.resolution_percentage = 100
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "8"
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.0
    try:
        scene.eevee.taa_render_samples = 64
    except Exception:
        pass
    return scene


def add_camera(scene, mn, mx):
    center = (mn + mx) / 2.0
    elevation = math.radians(ELEVATION_DEG)
    azimuth = math.radians(AZIMUTH_DEG)
    direction = Vector((
        math.sin(azimuth) * math.cos(elevation),
        -math.cos(azimuth) * math.cos(elevation),
        math.sin(elevation),
    ))

    camera_data = bpy.data.cameras.new("Catalog_Ortho_2.5D")
    camera_data.type = "ORTHO"
    camera = bpy.data.objects.new("Catalog_Ortho_2.5D", camera_data)
    scene.collection.objects.link(camera)
    camera.matrix_world = (
        Matrix.Translation(center + direction * 2.0) @ look_rotation(direction)
    )
    scene.camera = camera

    inverse = camera.matrix_world.inverted()
    xs = []
    ys = []
    for x in (mn.x, mx.x):
        for y in (mn.y, mx.y):
            for z in (mn.z, mx.z):
                point = inverse @ Vector((x, y, z))
                xs.append(point.x)
                ys.append(point.y)
    extent_x = max(xs) - min(xs)
    extent_y = max(ys) - min(ys)
    aspect = RES_X / RES_Y
    camera_data.ortho_scale = max(extent_y, extent_x / aspect) * MARGIN

    projected_center = inverse @ center
    camera.location += camera.matrix_world.to_quaternion() @ Vector(
        (-projected_center.x, -projected_center.y, 0.0)
    )
    return camera


def render_flower(source_root, flower_id, folder, blend_name, out_dir):
    blend_path = os.path.join(source_root, folder, blend_name)
    if not os.path.exists(blend_path):
        raise FileNotFoundError(blend_path)
    bpy.ops.wm.open_mainfile(filepath=blend_path)
    scene = prepare_scene()
    meshes = renderable_meshes()
    if not meshes:
        raise RuntimeError("no renderable meshes: " + blend_path)
    mn, mx = world_bbox(meshes)
    add_camera(scene, mn, mx)
    path = os.path.join(out_dir, flower_id + ".png")
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("CATALOG_RENDER", flower_id, path)


def main():
    args = parse_args()
    os.makedirs(args.out, exist_ok=True)
    for flower_id, folder, blend in FLOWERS:
        render_flower(args.source, flower_id, folder, blend, args.out)
    print("CATALOG_DONE", len(FLOWERS))


if __name__ == "__main__":
    main()
