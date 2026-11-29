"""日历花园：从 output/temp.blend 的雏菊与草叶重建可用的场景资产。

产物（默认写到 entry/src/main/resources/rawfile/）：
    models/flower_daisy_c{0,1,2}_lod{0,1,2}.glb     3 色雏菊 × 3 LOD
    models/flower_daisy_withered_lod{0,1,2}.glb     枯萎雏菊 × 3 LOD
    models/env/garden_{lawn,bed,tuft,stone,marker}_lod{0,1,2}.glb
    models/env/garden_ridge_lod0.glb
    textures/flower_daisy_atlas.png                 512 花图集
    textures/garden_atlas.png                       512 环境图集

设计约束（docs/渲染与美术管线.md §12）：
    - 造型参考 temp.blend，但几何与贴图全部由本脚本重建；不导出原始 1K 贴图。
    - 只用 Principled BSDF + 单张 Image Texture；emissive 强度 ≤1.0；无 Draco/KTX2/Basis。
    - 花朵动画只用节点变换：grow 96f / idle 72f / withered 24f，24fps。
    - 环境资产无动画，单节点、原点在接地中心。

运行（仓库根）：
    & "D:\\apps\\Blender Foundation\\Blender 5.3\\blender.exe" --background --factory-startup `
        --python "tools\\blender\\gen_garden_assets.py" -- --parts all

参数：
    --parts LIST     all | flower | env | 逗号分隔的 lawn,bed,tuft,stone,marker,ridge
    --variants LIST  all | c0,c1,c2,withered（默认 all）
    --lods 0,1,2     要生成的 LOD（默认全部）
    --skip-render    跳过 EEVEE 预览图
    --out-models DIR 覆盖 GLB 输出目录（花写该目录，环境写 DIR/env）
    --out-evidence DIR 覆盖预览图 / validation.json 目录
    --skip-composite 跳过整园合成预览
"""

import argparse
import hashlib
import importlib.util
import json
import math
import random
import struct
import sys
import traceback
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parents[1]
DEFAULT_MODELS_DIR = REPO_ROOT / "entry" / "src" / "main" / "resources" / "rawfile" / "models"
DEFAULT_TEXTURE_DIR = REPO_ROOT / "entry" / "src" / "main" / "resources" / "rawfile" / "textures"
DEFAULT_EVIDENCE_DIR = REPO_ROOT / "docs" / "evidence" / "M5" / "env"

sys.path.insert(0, str(SCRIPT_DIR))
_spec = importlib.util.spec_from_file_location("gen_flower", SCRIPT_DIR / "gen_flower.py")
gf = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(gf)

log = gf.log
FPS = gf.FPS
FRAME_START = gf.FRAME_START
GROW_FRAMES = gf.GROW_FRAMES
IDLE_FRAMES = gf.IDLE_FRAMES
WITHERED_FRAMES = gf.WITHERED_FRAMES
CLIP_NAMES = gf.VARIANT_CLIPS

FLOWER_PREFIX = "flower_daisy"
FLOWER_VARIANTS = ["c0", "c1", "c2", "withered"]
FLOWER_LOD_SPECS = {
    0: dict(stem_sides=8, stem_segments=5, leaf_nx=2, leaf_ny=4,
            petal_nx=2, petal_ny=3, center_sides=12, petals_per_node=2),
    1: dict(stem_sides=6, stem_segments=3, leaf_nx=2, leaf_ny=3,
            petal_nx=2, petal_ny=2, center_sides=8, petals_per_node=2),
    2: dict(stem_sides=4, stem_segments=2, leaf_nx=1, leaf_ny=2,
            petal_nx=1, petal_ny=2, center_sides=6, petals_per_node=1),
}
PETAL_NODES = 8
LEAF_NODES = 2
STEM_HEIGHT = 0.38
FLOWER_BUDGET = {0: 300, 1: 150, 2: 60}
FLOWER_BUDGET_TOLERANCE = 1.15

FLOWER_ATLAS_SIZE = 512
GARDEN_ATLAS_SIZE = 512
FLOWER_ATLAS_NAME = "flower_daisy_atlas.png"
GARDEN_ATLAS_NAME = "garden_atlas.png"

# (u0, v0, du, dv)：UV 原点在左下；花瓣 4 色在上一行，其余部件在下一行
FLOWER_PATCHES = {
    "petal_c0": (0.00, 0.50, 0.25, 0.50),
    "petal_c1": (0.25, 0.50, 0.25, 0.50),
    "petal_c2": (0.50, 0.50, 0.25, 0.50),
    "petal_withered": (0.75, 0.50, 0.25, 0.50),
    "center": (0.00, 0.00, 0.25, 0.50),
    "leaf": (0.25, 0.00, 0.25, 0.50),
    "stem": (0.50, 0.00, 0.25, 0.50),
    "glow": (0.75, 0.00, 0.25, 0.50),
}
GARDEN_PATCHES = {
    "grass": (0.00, 0.00, 0.50, 0.50),
    "soil": (0.50, 0.00, 0.50, 0.50),
    "wood": (0.00, 0.50, 0.50, 0.50),
    "stone": (0.50, 0.50, 0.50, 0.50),
}

# Mint Sunshine：奶油白 / 淡金 / 薄荷三档；枯萎为低饱和灰米。
PETAL_TINTS = {
    "c0": ((1.00, 0.945, 0.82), (0.58, 0.87, 0.68)),
    "c1": ((1.00, 0.80, 0.44), (0.94, 0.66, 0.13)),
    "c2": ((0.58, 0.87, 0.68), (0.35, 0.66, 0.44)),
    "withered": ((0.72, 0.66, 0.52), (0.52, 0.45, 0.30)),
}

FLOWER_EMISSIVE = {
    "c0": ((0.66, 0.84, 0.68), 0.07),
    "c1": ((0.98, 0.74, 0.34), 0.08),
    "c2": ((0.56, 0.84, 0.66), 0.07),
    "withered": ((0.28, 0.26, 0.22), 0.02),
}

VARIANT_SPECS = {
    "c0": dict(petal_open_tilt=0.20, leaf_open_tilt=0.10, glow_peak=1.0, pose="bloom"),
    "c1": dict(petal_open_tilt=0.20, leaf_open_tilt=0.10, glow_peak=1.0, pose="bloom"),
    "c2": dict(petal_open_tilt=0.20, leaf_open_tilt=0.10, glow_peak=1.0, pose="bloom"),
    "withered": dict(petal_open_tilt=1.62, leaf_open_tilt=-0.52, glow_peak=0.0,
                     glow_visible=False, pose="withered"),
}

ENV_PARTS = ["lawn", "bed", "tuft", "stone", "marker", "ridge"]
ENV_BUDGETS = {
    "lawn": (96, 48, 12),
    "bed": (100, 60, 40),
    "tuft": (72, 48, 12),
    "stone": (64, 48, 32),
    "marker": (26, 26, 26),
    "ridge": (48, 48, 48),
}
ENV_TILE_X = 2.30
ENV_TILE_Z = 2.75
LAWN_TILE_UV = 3.0
BED_TILE_UV = 2.0


# ---------------------------------------------------------------- 确定性噪声 / 图集


def _hash01(i, j, seed=0):
    h = (i * 374761393 + j * 668265263 + seed * 2246822519) & 0xFFFFFFFF
    h = (h ^ (h >> 13)) * 1274126177 & 0xFFFFFFFF
    h = h ^ (h >> 16)
    return (h & 0xFFFFFF) / 16777215.0


def _smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def _noise(u, v, freq=8, seed=0):
    x = u * freq
    y = v * freq
    x0, y0 = int(math.floor(x)), int(math.floor(y))
    fx, fy = _smooth(x - x0), _smooth(y - y0)
    a = _hash01(x0, y0, seed)
    b = _hash01(x0 + 1, y0, seed)
    c = _hash01(x0, y0 + 1, seed)
    d = _hash01(x0 + 1, y0 + 1, seed)
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def _mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[i] * (1 - t) + b[i] * t for i in range(3))


def _paint_petal(light, edge):
    def paint(u, v):
        across = abs(u - 0.5) * 2.0
        col = _mix(light, edge, 0.30 + 0.50 * (v ** 2.2) + 0.18 * across)
        vein = 1.0 - 0.06 * (math.cos(u * math.pi * 10.0) ** 8)
        shade = 0.90 + 0.10 * _noise(u, v, 6, 3)
        factor = vein * shade
        return (col[0] * factor, col[1] * factor, col[2] * factor, 1.0)
    return paint


def _paint_center(u, v):
    d = math.hypot(u - 0.5, v - 0.5) * 2.0
    base = _mix((1.00, 0.80, 0.42), (0.90, 0.55, 0.12), d ** 1.4)
    stipple = 0.94 + 0.06 * _noise(u, v, 22, 7)
    return (base[0] * stipple, base[1] * stipple, base[2] * stipple, 1.0)


def _paint_leaf(u, v):
    base = _mix((0.55, 0.82, 0.60), (0.28, 0.58, 0.38), v)
    vein = 1.0 - 0.12 * math.exp(-((u - 0.5) ** 2) / 0.002)
    speck = 0.97 + 0.03 * _noise(u, v, 14, 11)
    f = vein * speck
    return (base[0] * f, base[1] * f, base[2] * f, 1.0)


def _paint_stem(u, v):
    base = _mix((0.42, 0.66, 0.48), (0.22, 0.42, 0.28), v ** 0.7)
    band = 0.97 + 0.03 * math.sin(v * 22.0)
    return (base[0] * band, base[1] * band, base[2] * band, 1.0)


def _paint_glow(u, v):
    d = math.hypot(u - 0.5, v - 0.5) * 2.0
    a = max(0.0, 1.0 - d) ** 1.6
    return (1.00, 0.88, 0.62, a)


def _paint_grass(u, v):
    base = _mix((0.62, 0.78, 0.66), (0.42, 0.60, 0.46), v ** 1.3)
    streak = 0.94 + 0.06 * _noise(u * 1.2, v * 0.2, 10, 5)
    patch = 0.97 + 0.03 * _noise(u, v, 5, 9)
    f = streak * patch
    return (base[0] * f, base[1] * f, base[2] * f, 1.0)


def _paint_soil(u, v):
    n = _noise(u, v, 9, 21)
    base = _mix((0.78, 0.70, 0.58), (0.60, 0.52, 0.42), n)
    grain = 0.95 + 0.05 * _noise(u, v, 40, 4)
    return (base[0] * grain, base[1] * grain, base[2] * grain, 1.0)


def _paint_wood(u, v):
    grain = 0.5 + 0.5 * math.sin((v * 26.0 + _noise(u, v, 3, 8) * 2.4) * math.pi)
    base = _mix((0.80, 0.70, 0.55), (0.65, 0.55, 0.42), grain)
    return (base[0], base[1], base[2], 1.0)


def _paint_stone(u, v):
    n = _noise(u, v, 7, 13)
    base = _mix((0.86, 0.83, 0.76), (0.68, 0.68, 0.63), n)
    speck = 0.97 + 0.03 * _noise(u, v, 30, 2)
    return (base[0] * speck, base[1] * speck, base[2] * speck, 1.0)


def build_atlas(name, size, patches):
    rng_painters = {
        "petal_c0": _paint_petal(*PETAL_TINTS["c0"]),
        "petal_c1": _paint_petal(*PETAL_TINTS["c1"]),
        "petal_c2": _paint_petal(*PETAL_TINTS["c2"]),
        "petal_withered": _paint_petal(*PETAL_TINTS["withered"]),
        "center": _paint_center,
        "leaf": _paint_leaf,
        "stem": _paint_stem,
        "glow": _paint_glow,
        "grass": _paint_grass,
        "soil": _paint_soil,
        "wood": _paint_wood,
        "stone": _paint_stone,
    }
    pixels = [0.0] * (size * size * 4)
    for patch_name, (u0, v0, du, dv) in patches.items():
        painter = rng_painters[patch_name]
        w = max(2, int(round(du * size)))
        h = max(2, int(round(dv * size)))
        x0 = int(round(u0 * size))
        y0 = int(round(v0 * size))
        for j in range(h):
            v = j / (h - 1)
            row = (y0 + j) * size
            for i in range(w):
                u = i / (w - 1)
                r, g, b, a = painter(u, v)
                idx = (row + x0 + i) * 4
                pixels[idx] = r
                pixels[idx + 1] = g
                pixels[idx + 2] = b
                pixels[idx + 3] = a
    image = bpy.data.images.get(name)
    if image is not None:
        bpy.data.images.remove(image)
    image = bpy.data.images.new(name, size, size, alpha=True)
    image.colorspace_settings.name = "sRGB"
    image.file_format = "PNG"
    image.pixels.foreach_set(pixels)
    return image


def save_atlas(image, texture_dir, file_name):
    texture_dir.mkdir(parents=True, exist_ok=True)
    path = texture_dir / file_name
    image.filepath_raw = str(path)
    image.file_format = "PNG"
    image.save()
    try:
        image.pack()
    except Exception:
        pass
    log("[atlas] %s (%d bytes)" % (path, path.stat().st_size))
    return path


# ---------------------------------------------------------------- 材质 / UV


def textured_material(name, image, patch, roughness=0.62, double_sided=True,
                      alpha=1.0, emission_color=None, emission_strength=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = image
    tex.interpolation = "Linear"
    tex.extension = "EXTEND"
    links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = 0.0
    if emission_color is not None:
        bsdf.inputs["Emission Color"].default_value = (*emission_color, 1.0)
        bsdf.inputs["Emission Strength"].default_value = min(1.0, emission_strength)
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        mat.blend_method = "BLEND"
        if hasattr(mat, "surface_render_method"):
            mat.surface_render_method = "BLENDED"
    mat.use_backface_culling = not double_sided
    mat["atlas_patch"] = patch
    return mat


def plain_material(name, base_color, roughness=0.7, alpha=1.0, double_sided=True,
                   emission_color=(0.0, 0.0, 0.0), emission_strength=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*base_color, alpha)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = 0.0
    bsdf.inputs["Emission Color"].default_value = (*emission_color, 1.0)
    bsdf.inputs["Emission Strength"].default_value = min(1.0, emission_strength)
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        mat.blend_method = "BLEND"
        if hasattr(mat, "surface_render_method"):
            mat.surface_render_method = "BLENDED"
    mat.use_backface_culling = not double_sided
    return mat


def patch_rect(patch):
    return patch


def assign_uv(obj, patch, axis_u="x", axis_v="y", tile=1.0, margin=0.02):
    u0, v0, du, dv = patch
    mesh = obj.data
    mesh.update()
    if len(mesh.vertices) == 0:
        return obj
    coords = [v.co for v in mesh.vertices]
    lo = [min(c[i] for c in coords) for i in range(3)]
    hi = [max(c[i] for c in coords) for i in range(3)]
    idx_u = {"x": 0, "y": 1, "z": 2}[axis_u]
    idx_v = {"x": 0, "y": 1, "z": 2}[axis_v]
    span_u = max(1e-6, hi[idx_u] - lo[idx_u])
    span_v = max(1e-6, hi[idx_v] - lo[idx_v])
    layer = mesh.uv_layers.get("UVMap")
    if layer is None:
        layer = mesh.uv_layers.new(name="UVMap")
    su = du * (1.0 - 2.0 * margin)
    sv = dv * (1.0 - 2.0 * margin)
    for loop in mesh.loops:
        co = mesh.vertices[loop.vertex_index].co
        u = (co[idx_u] - lo[idx_u]) / span_u
        v = (co[idx_v] - lo[idx_v]) / span_v
        if tile != 1.0:
            u = (u * tile) % 1.0
            v = (v * tile) % 1.0
        layer.data[loop.index].uv = (u0 + du * margin + u * su,
                                     v0 + dv * margin + v * sv)
    return obj


def assign_uv_cylinder(obj, patch, margin=0.02):
    """茎/圆柱：u 为环向角度，v 为高度。"""
    u0, v0, du, dv = patch
    mesh = obj.data
    zs = [v.co.z for v in mesh.vertices]
    lo_z, hi_z = min(zs), max(zs)
    span_z = max(1e-6, hi_z - lo_z)
    layer = mesh.uv_layers.get("UVMap") or mesh.uv_layers.new(name="UVMap")
    su = du * (1.0 - 2.0 * margin)
    sv = dv * (1.0 - 2.0 * margin)
    for loop in mesh.loops:
        co = mesh.vertices[loop.vertex_index].co
        angle = (math.atan2(co.y, co.x) / (2.0 * math.pi)) % 1.0
        height = (co.z - lo_z) / span_z
        layer.data[loop.index].uv = (u0 + du * margin + angle * su,
                                     v0 + dv * margin + height * sv)
    return obj


# ---------------------------------------------------------------- 几何工具


def join_objects(objs, name, parent):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    result = objs[0]
    result.name = name
    result.data.name = name
    if parent is not None:
        result.parent = parent
        result.matrix_parent_inverse = Matrix.Identity(4)
    bpy.ops.object.select_all(action="DESELECT")
    return result


def apply_transform(obj, rotation=None, scale=None, location=None):
    if rotation is not None:
        obj.rotation_euler = rotation
    if scale is not None:
        obj.scale = scale
    if location is not None:
        obj.location = location
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    obj.select_set(False)


def build_tube(name, material, parent, sides, segments, height,
               radius_base, radius_top, lean=0.0):
    verts, faces = [], []
    for j in range(segments + 1):
        t = j / segments
        cx = lean * (0.5 * math.sin(math.pi * t) + 0.5 * t)
        cz = height * t
        radius = radius_base + (radius_top - radius_base) * t
        for i in range(sides):
            angle = 2.0 * math.pi * i / sides
            verts.append((cx + radius * math.cos(angle),
                          radius * math.sin(angle), cz))
    for j in range(segments):
        for i in range(sides):
            a0 = j * sides + i
            a1 = j * sides + (i + 1) % sides
            b0 = (j + 1) * sides + i
            b1 = (j + 1) * sides + (i + 1) % sides
            faces.append((a0, a1, b1, b0))
    return gf.new_mesh_object(name, verts, faces, material, parent)


def build_box(name, material, parent, size, center=(0.0, 0.0, 0.0)):
    sx, sy, sz = size
    cx, cy, cz = center
    verts = [
        (cx - sx / 2, cy - sy / 2, cz - sz / 2), (cx + sx / 2, cy - sy / 2, cz - sz / 2),
        (cx + sx / 2, cy + sy / 2, cz - sz / 2), (cx - sx / 2, cy + sy / 2, cz - sz / 2),
        (cx - sx / 2, cy - sy / 2, cz + sz / 2), (cx + sx / 2, cy - sy / 2, cz + sz / 2),
        (cx + sx / 2, cy + sy / 2, cz + sz / 2), (cx - sx / 2, cy + sy / 2, cz + sz / 2),
    ]
    faces = [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1),
             (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
    return gf.new_mesh_object(name, verts, faces, material, parent)


def build_quad(name, material, parent, size, center=(0.0, 0.0, 0.0)):
    sx, sy = size
    cx, cy, cz = center
    verts = [(cx - sx / 2, cy, cz - sy / 2), (cx + sx / 2, cy, cz - sy / 2),
             (cx + sx / 2, cy, cz + sy / 2), (cx - sx / 2, cy, cz + sy / 2)]
    return gf.new_mesh_object(name, verts, [(0, 1, 2, 3)], material, parent)


def build_ground_grid(name, material, parent, cells_x, cells_z, size_x, size_z,
                      amp=0.006, seed=1):
    verts, faces = [], []
    nx, nz = cells_x + 1, cells_z + 1
    for j in range(nz):
        v = j / cells_z
        for i in range(nx):
            u = i / cells_x
            edge = min(u, 1 - u, v, 1 - v)
            height = (0.5 - _noise(u, v, 6, seed)) * amp * (0.35 + 0.65 * min(1.0, edge * 3.0))
            verts.append(((u - 0.5) * size_x, (v - 0.5) * size_z, height))
    for j in range(cells_z):
        for i in range(cells_x):
            a = j * nx + i
            faces.append((a, a + 1, a + nx + 1, a + nx))
    return gf.new_mesh_object(name, verts, faces, material, parent)


def build_ring(name, material, parent, sides, outer, inner, depth):
    """土床：外圈侧壁 + 内圈土面（Z 为上）。outer/inner = (x, y) 半径。"""
    verts, faces = [], []
    ox, oy = outer
    ix, iy = inner
    for i in range(sides):
        a = 2.0 * math.pi * i / sides
        verts.append((math.cos(a) * ox, math.sin(a) * oy, -depth))
    for i in range(sides):
        a = 2.0 * math.pi * i / sides
        verts.append((math.cos(a) * ox, math.sin(a) * oy, 0.0))
    for i in range(sides):
        a = 2.0 * math.pi * i / sides
        verts.append((math.cos(a) * ix, math.sin(a) * iy, -0.006))
    center = len(verts)
    verts.append((0.0, 0.0, -0.006))
    for i in range(sides):
        j = (i + 1) % sides
        faces.append((i, j, sides + j, sides + i))
        faces.append((sides + i, 2 * sides + i, 2 * sides + j, sides + j))
        faces.append((center, 2 * sides + i, 2 * sides + j))
    return gf.new_mesh_object(name, verts, faces, material, parent)


def build_rock(name, material, parent, sides, radius, height, seed):
    rng = random.Random(seed)
    verts, faces = [], []
    for ring, (zz, scale) in enumerate(((-height * 0.5, 0.60), (0.0, 1.0))):
        for i in range(sides):
            a = 2.0 * math.pi * i / sides
            r = radius * scale * (0.72 + 0.55 * rng.random())
            verts.append((math.cos(a) * r, math.sin(a) * r,
                          zz + rng.uniform(-0.01, 0.01)))
    apex = len(verts)
    verts.append((rng.uniform(-0.02, 0.02), rng.uniform(-0.02, 0.02), height * 0.55))
    bottom = len(verts)
    verts.append((0.0, 0.0, -height * 0.5))
    for i in range(sides):
        i1 = (i + 1) % sides
        faces.append((sides + i, sides + i1, apex))
        faces.append((i, i1, sides + i1, sides + i))
        faces.append((i, i1, bottom))
    return gf.new_mesh_object(name, verts, faces, material, parent)


# ---------------------------------------------------------------- 花朵


def flower_lod_spec(lod):
    return FLOWER_LOD_SPECS[lod]


def build_petal_node(lod, material, root, top, index, variant):
    spec = flower_lod_spec(lod)
    blades = []
    count = spec["petals_per_node"]
    base_len = 0.105 if variant != "withered" else 0.078
    base_width = 0.014 if variant != "withered" else 0.011
    for k in range(count):
        blade = gf.build_blade(
            "petal_tmp_%02d_%02d" % (index, k), material, root,
            length=base_len * (1.0 if k == 0 else 0.80),
            half_width=base_width * (1.0 if k == 0 else 0.85),
            nx=spec["petal_nx"], ny=spec["petal_ny"],
            rise=0.05, droop=0.30 if variant == "withered" else 0.28,
            cup=0.12, taper=0.35,
        )
        assign_uv(blade, FLOWER_PATCHES["petal_" + variant], axis_u="x", axis_v="y")
        if k > 0:
            apply_transform(blade, rotation=(0.0, 0.0, math.radians(22.5)))
        blades.append(blade)
    obj = join_objects(blades, "petal_%02d" % (index + 1), root)
    ring = 360.0 / PETAL_NODES * index + (11.0 if index % 2 else 0.0)
    closed_tilt = 1.66 if variant == "withered" else gf.PETAL_CLOSED_TILT
    obj.location = top + Vector((0.0, 0.0, 0.002))
    obj.rotation_euler = (closed_tilt, 0.0, math.radians(ring))
    return obj


def build_daisy(lod, variant, flower_atlas):
    spec = flower_lod_spec(lod)
    withered = variant == "withered"
    patch_petal = "petal_withered" if withered else "petal_" + variant
    stem_patch = FLOWER_PATCHES["stem"]
    leaf_patch = FLOWER_PATCHES["leaf"]
    center_patch = FLOWER_PATCHES["center"]

    mats = {
        "petal": textured_material("mat_daisy_%s_petal" % variant, flower_atlas,
                                   patch_petal, roughness=0.82, double_sided=True,
                                   emission_color=FLOWER_EMISSIVE[variant][0],
                                   emission_strength=FLOWER_EMISSIVE[variant][1]),
        "center": textured_material("mat_daisy_%s_center" % variant, flower_atlas,
                                    center_patch, roughness=0.70, double_sided=False,
                                    emission_color=(0.98, 0.68, 0.26), emission_strength=0.10),
        "stem": textured_material("mat_daisy_%s_stem" % variant, flower_atlas,
                                  stem_patch, roughness=0.82, double_sided=False),
        "leaf": textured_material("mat_daisy_%s_leaf" % variant, flower_atlas,
                                  leaf_patch, roughness=0.84, double_sided=True),
        "glow": plain_material("mat_daisy_glow", (1.00, 0.88, 0.62), 0.92,
                               alpha=0.16, double_sided=True,
                               emission_color=(1.00, 0.72, 0.28), emission_strength=0.35),
    }

    root = bpy.data.objects.new("flower", None)
    root.empty_display_size = 0.05
    bpy.context.scene.collection.objects.link(root)

    old_height = gf.STEM_HEIGHT
    gf.STEM_HEIGHT = STEM_HEIGHT
    try:
        if withered:
            gf.STEM_HEIGHT = old_height
            stem = gf.build_withered_stem(mats["stem"], root, spec["stem_sides"],
                                          spec["stem_segments"], 1.85, 0.27,
                                          radius_base=0.011, radius_top=0.007)
            axis = lambda t: gf.withered_axis(t, 1.85, 0.27)[0]
        else:
            stem = build_tube("stem", mats["stem"], root, spec["stem_sides"],
                              spec["stem_segments"], STEM_HEIGHT, 0.011, 0.007,
                              lean=0.016)
            axis = lambda t: Vector((0.016 * (0.5 * math.sin(math.pi * t) + 0.5 * t),
                                     0.0, STEM_HEIGHT * t))
        assign_uv_cylinder(stem, stem_patch)

        leaves = []
        for i in range(LEAF_NODES):
            leaf = gf.build_blade(
                "leaf_%02d" % (i + 1), mats["leaf"], root,
                length=0.062, half_width=0.016,
                nx=spec["leaf_nx"], ny=spec["leaf_ny"],
                rise=0.85, droop=0.40, cup=0.16, taper=0.85,
            )
            assign_uv(leaf, leaf_patch, axis_u="x", axis_v="y")
            t = 0.24 + 0.14 * i
            leaf.location = axis(t)
            base_tilt = -0.55 if withered else 0.10
            leaf.rotation_euler = (base_tilt, 0.0,
                                   math.radians(25.0 + 140.0 * i))
            leaves.append((leaf, t))

        top = axis(1.0)
        center = gf.build_center(mats["center"], root, spec["center_sides"],
                                 radius=0.018, height=0.012)
        assign_uv(center, center_patch, axis_u="x", axis_v="y")
        center.location = top

        petals = [build_petal_node(lod, mats["petal"], root, top, i, variant)
                  for i in range(PETAL_NODES)]
        glow = gf.build_glow(mats["glow"], root, top, half_size=0.050)
    finally:
        gf.STEM_HEIGHT = old_height

    return {"root": root, "stem": stem, "petals": petals, "leaves": leaves,
            "center": center, "glow": glow, "variant": variant}


def animate_daisy(parts, variant):
    spec = VARIANT_SPECS[variant]
    actions, slots = {}, {}
    for name in CLIP_NAMES:
        action = bpy.data.actions.new(name)
        action.use_fake_user = True
        if name == "grow":
            gf.animate_grow(parts, action=action,
                            petal_open_tilt=spec["petal_open_tilt"],
                            leaf_open_tilt=spec["leaf_open_tilt"],
                            root_sag=0.05 if spec["pose"] == "withered" else 0.0,
                            glow=parts["glow"],
                            glow_peak=spec["glow_peak"])
        elif name == "idle":
            gf.animate_idle(parts, action, spec)
        else:
            gf.animate_withered(parts, action, spec)
        slots[name] = {obj.name: obj.animation_data.action_slot
                       for obj in gf.animation_targets(parts)}
        actions[name] = action
    return actions, slots


def build_flower_asset(lod, variant, models_dir, flower_atlas_path):
    gf.reset_scene()
    flower_atlas = bpy.data.images.load(str(flower_atlas_path), check_existing=True)
    parts = build_daisy(lod, variant, flower_atlas)
    actions, slots = animate_daisy(parts, variant)
    gf.activate_action(parts, actions["grow"], slots["grow"])
    bpy.context.scene.frame_set(FRAME_START + GROW_FRAMES)
    gf.stash_actions(parts, actions, slots)
    path = models_dir / ("%s_%s_lod%d.glb" % (FLOWER_PREFIX, variant, lod))
    gf.select_hierarchy(parts["root"])
    gf.export_glb(path)
    log("[export] %s (%d bytes)" % (path, path.stat().st_size))
    return path, parts, actions, slots


# ---------------------------------------------------------------- 环境


def env_materials(atlas):
    return {
        "grass": textured_material("mat_garden_grass", atlas, GARDEN_PATCHES["grass"],
                                   roughness=0.88, double_sided=True),
        "soil": textured_material("mat_garden_soil", atlas, GARDEN_PATCHES["soil"],
                                  roughness=0.92, double_sided=False),
        "wood": textured_material("mat_garden_wood", atlas, GARDEN_PATCHES["wood"],
                                  roughness=0.78, double_sided=False),
        "stone": textured_material("mat_garden_stone", atlas, GARDEN_PATCHES["stone"],
                                   roughness=0.86, double_sided=True),
        "ridge": plain_material("mat_garden_ridge", (0.42, 0.47, 0.46), 0.95,
                                double_sided=True,
                                emission_color=(0.40, 0.47, 0.52),
                                emission_strength=0.12),
        "glow": plain_material("mat_garden_glow", (0.92, 0.96, 0.88), 0.90,
                               alpha=0.55, double_sided=True,
                               emission_color=(0.78, 0.92, 0.66),
                               emission_strength=0.42),
    }


def build_lawn(lod, mats):
    cells = {0: (5, 7), 1: (3, 4), 2: (1, 2)}[lod]
    obj = build_ground_grid("garden_lawn", mats["grass"], None,
                            cells[0], cells[1], ENV_TILE_X, ENV_TILE_Z,
                            amp=0.004, seed=lod + 1)
    assign_uv(obj, GARDEN_PATCHES["grass"], axis_u="x", axis_v="y",
              tile=LAWN_TILE_UV * (0.5 if lod else 1.0))
    for poly in obj.data.polygons:
        poly.use_smooth = False
    return obj


def build_bed(lod, mats):
    sides = {0: 20, 1: 12, 2: 8}[lod]
    depth = {0: 0.055, 1: 0.045, 2: 0.035}[lod]
    obj = build_ring("garden_bed", mats["soil"], None, sides,
                     (0.92, ENV_TILE_Z * 0.5 - 0.02),
                     (0.86, ENV_TILE_Z * 0.5 - 0.06),
                     depth)
    assign_uv(obj, GARDEN_PATCHES["soil"], axis_u="x", axis_v="y", tile=BED_TILE_UV)
    return obj


def build_tuft(lod, mats):
    counts = {0: 10, 1: 7, 2: 5}[lod]
    ny = {0: 4, 1: 3, 2: 2}[lod]
    rng = random.Random(8800 + lod)
    blades = []
    for i in range(counts):
        blade = gf.build_blade(
            "blade_%02d" % i, mats["grass"], None,
            length=rng.uniform(0.14, 0.22), half_width=rng.uniform(0.007, 0.013),
            nx=1, ny=ny, rise=0.55, droop=0.30, cup=0.05, taper=0.9,
        )
        assign_uv(blade, GARDEN_PATCHES["grass"], axis_u="x", axis_v="y")
        angle = rng.uniform(0.0, math.tau)
        radius = rng.uniform(0.0, 0.055)
        apply_transform(
            blade,
            rotation=(rng.uniform(-0.55, -0.10), 0.0, angle),
            location=(math.cos(angle) * radius, math.sin(angle) * radius, 0.0),
        )
        blades.append(blade)
    return join_objects(blades, "garden_tuft", None)


def build_stone(lod, mats):
    sides = {0: 8, 1: 6, 2: 4}[lod]
    rng = random.Random(9100 + lod)
    rocks = []
    for i in range(2):
        rock = build_rock("rock_%02d" % i, mats["stone"], None, sides,
                          radius=rng.uniform(0.07, 0.13),
                          height=rng.uniform(0.06, 0.11), seed=17 + i)
        assign_uv(rock, GARDEN_PATCHES["stone"], axis_u="x", axis_v="y")
        rock.location = (rng.uniform(-0.10, 0.10), rng.uniform(-0.07, 0.07), 0.0)
        rock.rotation_euler = (0.0, 0.0, rng.uniform(0.0, math.tau))
        rocks.append(rock)
    return join_objects(rocks, "garden_stone", None)


def build_marker(lod, mats):
    post = build_box("post", mats["wood"], None, (0.035, 0.035, 0.30),
                     center=(0.0, 0.0, 0.15))
    assign_uv(post, GARDEN_PATCHES["wood"], axis_u="x", axis_v="z")
    board = build_box("board", mats["wood"], None, (0.20, 0.022, 0.10),
                      center=(0.0, 0.0, 0.28))
    assign_uv(board, GARDEN_PATCHES["wood"], axis_u="x", axis_v="z")
    glow = build_quad("marker_glow", mats["glow"], None, (0.14, 0.026),
                     center=(0.0, -0.0125, 0.28))
    assign_uv(glow, GARDEN_PATCHES["stone"], axis_u="x", axis_v="z")
    obj = join_objects([post, board, glow], "garden_marker", None)
    return obj


def build_ridge(lod, mats):
    segments = 8
    verts, faces = [], []
    layers = [(-0.05, 1.7, 0.55, 0.0), (0.0, 2.6, 0.75, 0.35), (0.06, 3.6, 0.95, 0.7)]
    vbase = 0
    for li, (y0, height, tone, phase) in enumerate(layers):
        for i in range(segments + 1):
            t = i / segments
            x = (t - 0.5) * 60.0
            wave = math.sin(t * math.pi * 2.2 + phase) * 0.16 + \
                math.sin(t * math.pi * 5.7 + phase * 2.0) * 0.06
            vz = y0 + height * (0.35 + 0.65 * (0.5 + 0.5 * wave))
            verts.append((x, -0.6 + li * 0.25, vz))
            verts.append((x, -0.6 + li * 0.25, -0.8))
        for i in range(segments):
            a = vbase + i * 2
            faces.append((a, a + 2, a + 3, a + 1))
        vbase += (segments + 1) * 2
    obj = gf.new_mesh_object("garden_ridge", verts, faces, mats["ridge"], None)
    assign_uv(obj, GARDEN_PATCHES["stone"], axis_u="x", axis_v="z", tile=10.0)
    return obj


ENV_BUILDERS = {
    "lawn": build_lawn,
    "bed": build_bed,
    "tuft": build_tuft,
    "stone": build_stone,
    "marker": build_marker,
    "ridge": build_ridge,
}


def build_env_asset(part, lod, models_dir, atlas_path):
    gf.reset_scene()
    atlas = bpy.data.images.load(str(atlas_path), check_existing=True)
    mats = env_materials(atlas)
    obj = ENV_BUILDERS[part](lod, mats)
    obj.name = "garden_%s" % part
    bpy.context.scene.frame_set(1)
    gf.select_hierarchy(obj)
    path = models_dir / "env" / ("garden_%s_lod%d.glb" % (part, lod))
    path.parent.mkdir(parents=True, exist_ok=True)
    gf.export_glb(path)
    log("[export] %s (%d bytes)" % (path, path.stat().st_size))
    return path, obj


# ---------------------------------------------------------------- 校验 / 预览


def tri_count_in_scene():
    total = 0
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH":
            continue
        mesh = obj.data
        mesh.calc_loop_triangles()
        total += len(mesh.loop_triangles)
    return total


def validate_glb(path, budget, expect_clips, expect_nodes=None):
    info = gf.inspect_glb(path)
    entry = {
        "path": str(path.relative_to(REPO_ROOT)) if path.is_relative_to(REPO_ROOT) else str(path),
        "bytes": info["bytes"],
        "sha256": info["sha256"],
        "tris": info["tris"],
        "budget_tris": budget,
        "tris_within_budget": info["tris"] <= budget if budget else None,
        "node_count": info["node_count"],
        "nodes": info["nodes"],
        "extensionsUsed": info["extensionsUsed"],
        "extensionsRequired": info["extensionsRequired"],
        "materials": info["materials"],
        "animations": info["animations"],
    }
    problems = []
    if expect_nodes is not None and info["node_count"] != expect_nodes:
        problems.append("node_count %d != %d" % (info["node_count"], expect_nodes))
    if info["extensionsUsed"]:
        problems.append("extensionsUsed=%s" % info["extensionsUsed"])
    if budget is not None and info["tris"] > budget:
        problems.append("tris=%d > %d" % (info["tris"], budget))
    if expect_clips:
        clips = {a["name"]: a for a in info["animations"]}
        for name in expect_clips:
            if name not in clips:
                problems.append("missing clip %s" % name)
        if "grow" in clips:
            duration = clips["grow"].get("duration_s")
            if duration is None or not (3.0 <= duration <= 5.0):
                problems.append("grow duration %s" % duration)
        if "idle" in clips:
            duration = clips["idle"].get("duration_s")
            if duration is None or not (2.4 <= duration <= 4.0):
                problems.append("idle duration %s" % duration)
        if "withered" in clips:
            duration = clips["withered"].get("duration_s")
            if duration is None or not (0.0 <= duration <= 2.0):
                problems.append("withered duration %s" % duration)
    else:
        if info["animations"]:
            problems.append("unexpected animations %s"
                            % [a["name"] for a in info["animations"]])
    entry["problems"] = problems
    entry["ok"] = not problems
    if problems:
        log("[validate] %s -> %s" % (path.name, "; ".join(problems)))
    return entry


def render_asset_preview(obj, evidence_dir, name, frames=None, resolution=512):
    scene = bpy.context.scene
    scene.render.resolution_x = resolution
    scene.render.resolution_y = resolution
    scene.render.resolution_percentage = 100
    gf.setup_preview(scene)
    if frames is None:
        frames = [1]
    paths = [evidence_dir / ("%s_f%03d.png" % (name, f)) for f in frames]
    engine = gf.render_stills(scene, frames, paths)
    return [str(p) for p in paths], engine


def frame_camera(scene, padding=1.6, direction=(0.0, -1.0, 0.55), targets=None):
    skip = ("preview_floor", "garden_ridge")
    if targets is not None:
        objs = [o for o in targets if o is not None and o.name in bpy.data.objects]
    else:
        objs = [o for o in scene.objects
                if o.type == "MESH" and not o.name.startswith(skip)]
    if not objs:
        return
    dg = bpy.context.evaluated_depsgraph_get()
    points = []
    for obj in objs:
        ev = obj.evaluated_get(dg)
        for corner in ev.bound_box:
            points.append(obj.matrix_world @ Vector(corner))
    lo = Vector([min(p[i] for p in points) for i in range(3)])
    hi = Vector([max(p[i] for p in points) for i in range(3)])
    center = (lo + hi) * 0.5
    radius = max(0.4, (hi - lo).length * 0.5)
    view = Vector(direction).normalized()
    camera = scene.camera
    if camera is None:
        return
    camera.location = center + view * (radius * padding * 2.0)
    camera.rotation_euler = (center - camera.location).to_track_quat("-Z", "Y").to_euler()
    camera.data.clip_end = max(200.0, radius * 20.0)


def render_composite(models_dir, evidence_dir, flower_atlas_path):
    gf.reset_scene()
    atlas_dir = flower_atlas_path.parent
    flower_atlas = bpy.data.images.load(str(flower_atlas_path), check_existing=True)
    garden_atlas = bpy.data.images.load(str(atlas_dir / GARDEN_ATLAS_NAME), check_existing=True)
    scene = bpy.context.scene

    mats = env_materials(garden_atlas)
    tiles = [(-2.4, -2.6), (0.0, 0.0), (2.4, 2.6)]
    center_objs = []
    for i, (x, z) in enumerate(tiles):
        lawn = build_lawn(0, mats)
        lawn.location = (x, z, -0.02)
        bed = build_bed(0, mats)
        bed.location = (x, z, 0.0)
        tuft_a = build_tuft(0, mats)
        tuft_a.location = (x - 1.05, z + 0.6, -0.02)
        tuft_b = build_tuft(0, mats)
        tuft_b.location = (x + 1.05, z - 0.6, -0.02)
        stone = build_stone(0, mats)
        stone.location = (x + 0.95, z + 0.7, -0.02)
        marker = build_marker(0, mats)
        marker.location = (x + 1.30, z + 0.2, -0.02)
        if i == 1:
            center_objs = [lawn, bed, tuft_a, tuft_b, stone, marker]
            for k, dx in enumerate((-0.45, -0.15, 0.15, 0.45)):
                parts = build_daisy(0, ["c0", "c1", "c2", "c0"][k], flower_atlas)
                parts["root"].location = (x + dx, z + 0.1 * (k % 2) - 0.05, 0.0)
                parts["glow"].hide_render = True
                for child in parts["root"].children_recursive:
                    if child.type == "MESH":
                        center_objs.append(child)

    ridge = build_ridge(0, mats)
    ridge.location = (0.0, 4.6, 0.0)

    scene.render.resolution_x = 640
    scene.render.resolution_y = 480
    gf.setup_preview(scene)
    floor = bpy.data.objects.get("preview_floor")
    if floor is not None:
        floor.location.z = -0.10
    frame_camera(scene, padding=1.15, direction=(0.0, -1.0, 0.55))
    path = evidence_dir / "garden_composite.png"
    gf.render_stills(scene, [1], [path])
    close = evidence_dir / "garden_composite_close.png"
    frame_camera(scene, padding=1.35, direction=(0.0, -1.0, 0.45),
                 targets=center_objs)
    gf.render_stills(scene, [1], [close])
    return str(path)

# ---------------------------------------------------------------- 主流程


def parse_args():
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1:]
    else:
        argv = []
    parser = argparse.ArgumentParser()
    parser.add_argument("--parts", default="all")
    parser.add_argument("--variants", default="all")
    parser.add_argument("--lods", default="0,1,2")
    parser.add_argument("--skip-render", action="store_true")
    parser.add_argument("--skip-composite", action="store_true")
    parser.add_argument("--out-models", default=None)
    parser.add_argument("--out-evidence", default=None)
    return parser.parse_args(argv)


def parse_list(raw, allowed):
    if raw.strip() in ("all", ""):
        return list(allowed)
    items = [p.strip() for p in raw.split(",") if p.strip()]
    for item in items:
        if item not in allowed:
            raise SystemExit("unknown item %r (allowed: %s)"
                             % (item, ", ".join(allowed)))
    return items


def main():
    args = parse_args()
    lods = [int(v) for v in args.lods.split(",") if v.strip() != ""]
    parts_arg = args.parts.strip()
    want_flower = parts_arg in ("all", "flower")
    if parts_arg in ("all", "env"):
        env_parts = list(ENV_PARTS)
    elif parts_arg == "flower":
        env_parts = []
    else:
        env_parts = parse_list(parts_arg, ENV_PARTS)
        want_flower = False
    variants = parse_list(args.variants, FLOWER_VARIANTS)

    models_dir = Path(args.out_models) if args.out_models else DEFAULT_MODELS_DIR
    evidence_dir = Path(args.out_evidence) if args.out_evidence else DEFAULT_EVIDENCE_DIR
    texture_dir = DEFAULT_TEXTURE_DIR
    models_dir.mkdir(parents=True, exist_ok=True)
    evidence_dir.mkdir(parents=True, exist_ok=True)
    texture_dir.mkdir(parents=True, exist_ok=True)

    log("[env] blender=%s" % bpy.app.version_string)
    log("[run] parts=%s variants=%s lods=%s render=%s"
        % (args.parts, ",".join(variants), ",".join(str(l) for l in lods),
           not args.skip_render))

    gf.reset_scene()
    flower_atlas = build_atlas("flower_daisy_atlas", FLOWER_ATLAS_SIZE, FLOWER_PATCHES)
    flower_atlas_path = save_atlas(flower_atlas, texture_dir, FLOWER_ATLAS_NAME)
    garden_atlas = build_atlas("garden_atlas", GARDEN_ATLAS_SIZE, GARDEN_PATCHES)
    garden_atlas_path = save_atlas(garden_atlas, texture_dir, GARDEN_ATLAS_NAME)

    report = {
        "blender": bpy.app.version_string,
        "fps": FPS,
        "clips": {"grow": GROW_FRAMES / FPS, "idle": IDLE_FRAMES / FPS,
                  "withered": WITHERED_FRAMES / FPS},
        "budgets": {"flower": FLOWER_BUDGET, "env": ENV_BUDGETS},
        "textures": {
            "flower": str(flower_atlas_path),
            "garden": str(garden_atlas_path),
            "flower_sha256": hashlib.sha256(flower_atlas_path.read_bytes()).hexdigest(),
            "garden_sha256": hashlib.sha256(garden_atlas_path.read_bytes()).hexdigest(),
        },
        "files": {},
    }

    if want_flower:
        for variant in variants:
            for lod in lods:
                log("=" * 70)
                log("[flower %s lod %d]" % (variant, lod))
                path, parts, actions, slots = build_flower_asset(
                    lod, variant, models_dir, flower_atlas_path)
                entry = validate_glb(path, int(FLOWER_BUDGET[lod] * FLOWER_BUDGET_TOLERANCE),
                                     CLIP_NAMES, expect_nodes=14)
                if not args.skip_render and lod == 0:
                    scene = bpy.context.scene
                    gf.setup_preview(scene)
                    picks = []
                    stages = (("grow", FRAME_START + GROW_FRAMES),
                              ("idle", FRAME_START + GROW_FRAMES + IDLE_FRAMES // 2),
                              ("withered", FRAME_START + GROW_FRAMES + IDLE_FRAMES
                               + WITHERED_FRAMES))
                    for stage_index, (name, frame) in enumerate(stages):
                        out = evidence_dir / ("%s_%s_stage%d.png"
                                              % (FLOWER_PREFIX, variant, stage_index))
                        gf.activate_action(parts, actions[name], slots[name])
                        parts["glow"].hide_render = True
                        gf.render_stills(scene, [frame], [out])
                        picks.append(str(out))
                    entry["previews"] = picks
                report["files"]["%s_%s_lod%d" % (FLOWER_PREFIX, variant, lod)] = entry

    for part in env_parts:
        part_lods = [0] if part == "ridge" else lods
        for lod in part_lods:
            log("=" * 70)
            log("[env %s lod %d]" % (part, lod))
            path, obj = build_env_asset(part, lod, models_dir, garden_atlas_path)
            budget = ENV_BUDGETS[part][lod]
            entry = validate_glb(path, budget, [], expect_nodes=1)
            if not args.skip_render and lod == 0:
                scene = bpy.context.scene
                gf.setup_preview(scene)
                floor = bpy.data.objects.get("preview_floor")
                if floor is not None:
                    floor.location.z = -0.08
                frame_camera(scene, padding=1.25, direction=(0.0, -1.0, 0.55))
                out = evidence_dir / ("garden_%s_lod0.png" % part)
                engine = gf.render_stills(scene, [1], [out])
                entry["previews"] = [str(out)]
                entry["preview_engine"] = engine
            report["files"]["garden_%s_lod%d" % (part, lod)] = entry

    if not args.skip_render and not args.skip_composite:
        try:
            report["composite"] = render_composite(models_dir, evidence_dir,
                                                   flower_atlas_path)
        except Exception:
            report["composite_error"] = traceback.format_exc().splitlines()[-1]
            log("[composite] failed: %s" % report["composite_error"])

    report["summary"] = {
        "files": len(report["files"]),
        "ok": all(item.get("ok") for item in report["files"].values()),
        "failed": [key for key, item in report["files"].items() if not item.get("ok")],
    }
    report_path = evidence_dir / "validation.json"
    report_path.write_text(json.dumps(report, indent=2, ensure_ascii=False),
                           encoding="utf-8")
    log("[report] %s" % report_path)
    log("DONE ok=%s failed=%s" % (report["summary"]["ok"], report["summary"]["failed"]))

if __name__ == "__main__":
    main()
