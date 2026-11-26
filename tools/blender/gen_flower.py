"""日历花园：程序化生成低模「占位花」+ 生长/待机/枯萎动画 + 三档 LOD GLB。

M0 基线（默认行为，维持原有 3 个文件字节级复现）：
    & "D:\\apps\\Blender Foundation\\Blender 5.3\\blender.exe" --background --factory-startup `
        --python "tools\\blender\\gen_flower.py" -- --lods 0,1,2

M3 美术范围（3 色材质变体 + 枯萎变体 + 假辉光，共 12 个文件）：
    & "D:\\apps\\Blender Foundation\\Blender 5.3\\blender.exe" --background --factory-startup `
        --python "tools\\blender\\gen_flower.py" -- --lods 0,1,2 --variants all

选项：
    --lods 0,1,2          要生成的 LOD（默认全部）
    --variants LIST       默认 base：只生成 M0 原有 3 个文件。
                          可选 base / c0 / c1 / c2 / withered / colors / all
    --skip-render         跳过 EEVEE 预览图（校验优先）
    --out-models DIR      覆盖 GLB 输出目录
    --out-evidence DIR    覆盖预览图 / 校验目录（默认 base 写 M0，变体写 M3）

幂等性：每次构建前都执行 read_factory_settings(use_empty=True)，不依赖外部 .blend。

约束：
    - 素材全部程序化自制，无外部贴图、无 Draco / KTX2 / Basis 压缩。
    - 材质只用 Principled BSDF（Emission Strength ≤ 1.0，避免依赖
      KHR_materials_emissive_strength 扩展）。
    - 动画只做节点变换（缩放 / 旋转 / 位移）：grow 96 帧 = 4.0s、idle 72 帧 = 3.0s
      循环、withered 24 帧 = 1.0s，24fps。
    - 变体 GLB 内的多个 clip 用「3 个共享 Action + NLA stash」导出：Blender 5.x 的
      ACTIONS 模式只收集对象当前 Action 与 NLA 轨道上的 Action，按 Action 名合并，
      因此 13/14 个节点共享同一 Action 才能得到单个 clip。
"""

import argparse
import hashlib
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
DEFAULT_EVIDENCE_DIR = REPO_ROOT / "docs" / "evidence" / "M0" / "blender"
M3_EVIDENCE_DIR = REPO_ROOT / "docs" / "evidence" / "M3" / "blender"

MODEL_PREFIX = "flower_placeholder"
CLIP_NAME = "grow"
FPS = 24
FRAME_START = 0
GROW_FRAMES = 96  # 96 / 24 = 4.0s，落在 3000–5000ms 的约定区间
IDLE_FRAMES = 72  # 72 / 24 = 3.0s，落在 idle 2400–4000ms
WITHERED_FRAMES = 24  # 24 / 24 = 1.0s，落在 withered 0–2000ms
SEED = 20261116

STEM_HEIGHT = 0.30
STEM_LEAN = 0.014
PETAL_COUNT = 8
LEAF_COUNT = 2
PETAL_CLOSED_TILT = 1.30  # rad ≈ 74°，花苞闭合
PETAL_OPEN_TILT = 0.45    # rad ≈ 26°，展开
LEAF_OPEN_TILT = 0.02     # grow 收尾时叶片的仰角

# 面数预算（docs/渲染与美术管线.md 4.2 / 技术路线与约束.md 验收表）：高 ≤ 300，中 ≤ 150，低 ≤ 60
BUDGET_TRIS = {0: 300, 1: 150, 2: 60}
# 变体新增 2 面假辉光：允许 15% 机动，超出仍需减面并在报告标注
BUDGET_TOLERANCE = 1.15

# 面数推算：stem = sides × segments × 2；blade = 2 × nx（ny=2 已是参数化曲面下限，
# 即基部 1 扇 + 尖端 1 扇、无中间行）；center = 3 × sides；glow = 2。
# LOD2 = 16（茎 4 边 × 2 段）+ 4（叶 2 × 2）+ 16（花瓣 8 × 2）+ 18（花心 6 边）= 54
LOD_SPECS = {
    0: dict(stem_sides=8, stem_segments=5, leaf_nx=2, leaf_ny=5,
            petal_nx=2, petal_ny=4, center_sides=12),
    1: dict(stem_sides=6, stem_segments=3, leaf_nx=2, leaf_ny=3,
            petal_nx=2, petal_ny=3, center_sides=8),
    # LOD2 的花瓣 / 叶片已到下限（每片 2 tri），只剩茎与花心可压：
    # 茎从 5 边 × 3 段收到 4 边 × 2 段（直径约 1.7cm，轮廓不可辨），
    # 花心保留 6 边穹顶（花面焦点，视觉优先）。合计 54 ≤ 60。
    2: dict(stem_sides=4, stem_segments=2, leaf_nx=1, leaf_ny=2,
            petal_nx=1, petal_ny=2, center_sides=6),
}

# 变体：3 色材质变体（c0 = 现有粉色）+ 枯萎变体。
# 颜色全部为自制数值；茎 / 叶保持绿色系，只有花瓣与花心换色。
# glow 颜色随变体；alpha 0.25 走 glTF alphaMode=BLEND（导出器实测稳定）。
VARIANTS = {
    "c0": dict(
        label = "pink（沿用 M0 粉色）",
        petal = ((0.88, 0.42, 0.62), (0.95, 0.36, 0.58), 0.55),
        center = ((0.95, 0.72, 0.30), (1.00, 0.62, 0.18), 0.65),
        stem = ((0.32, 0.56, 0.36), (0.18, 0.34, 0.22), 0.15),
        leaf = ((0.26, 0.52, 0.34), (0.15, 0.30, 0.20), 0.12),
        glow = ((0.92, 0.44, 0.66), (0.86, 0.36, 0.60), 0.24),
        petal_open_tilt = PETAL_OPEN_TILT,
        leaf_open_tilt = LEAF_OPEN_TILT,
        pose = "bloom",
    ),
    "c1": dict(
        label = "violet（紫罗兰）",
        petal = ((0.62, 0.44, 0.90), (0.58, 0.36, 0.98), 0.55),
        center = ((0.86, 0.80, 0.98), (0.66, 0.52, 1.00), 0.55),
        stem = ((0.32, 0.56, 0.36), (0.18, 0.34, 0.22), 0.15),
        leaf = ((0.26, 0.52, 0.34), (0.15, 0.30, 0.20), 0.12),
        glow = ((0.58, 0.42, 0.94), (0.52, 0.34, 0.94), 0.24),
        petal_open_tilt = PETAL_OPEN_TILT,
        leaf_open_tilt = LEAF_OPEN_TILT,
        pose = "bloom",
    ),
    "c2": dict(
        label = "sky（天蓝）",
        petal = ((0.44, 0.68, 0.92), (0.30, 0.62, 1.00), 0.55),
        center = ((0.82, 0.93, 1.00), (0.52, 0.80, 1.00), 0.55),
        stem = ((0.32, 0.56, 0.36), (0.18, 0.34, 0.22), 0.15),
        leaf = ((0.26, 0.52, 0.34), (0.15, 0.30, 0.20), 0.12),
        glow = ((0.42, 0.68, 0.96), (0.34, 0.60, 0.96), 0.24),
        petal_open_tilt = PETAL_OPEN_TILT,
        leaf_open_tilt = LEAF_OPEN_TILT,
        pose = "bloom",
    ),
    "withered": dict(
        label = "withered（断签枯萎：低饱和暗色 + 茎下垂 + 花瓣闭合）",
        petal = ((0.36, 0.26, 0.30), (0.28, 0.18, 0.22), 0.10),
        center = ((0.34, 0.27, 0.20), (0.26, 0.19, 0.13), 0.08),
        stem = ((0.38, 0.36, 0.23), (0.20, 0.18, 0.10), 0.06),
        leaf = ((0.32, 0.33, 0.20), (0.18, 0.18, 0.10), 0.05),
        glow = ((0.46, 0.32, 0.26), (0.40, 0.26, 0.20), 0.10),
        glow_visible = False,         # 枯萎资产保留 glow 节点但动画常关（运行时按需显隐）
        petal_open_tilt = 1.72,       # 收拢向内，接近花苞
        leaf_open_tilt = -0.52,       # 叶片下垂
        pose = "withered",
        # 枯萎几何：茎沿 +X 侧倒伏，弧长 0.26，末端切线下垂约 129°
        stem_bend = 2.25,
        stem_length = 0.26,
        petal_scale = 0.82,
        center_scale = 0.72,
        leaf_scale = 0.92,
    ),
}

VARIANT_ORDER = ["base", "c0", "c1", "c2", "withered"]
GLOW_HALF_SIZE = 0.065   # 正方形面片半边长（花心后方，被花瓣遮住方角）
GLOW_BACK_OFFSET = 0.008  # 位于花心后方（-Z）8mm

CLIP_SPECS = {
    "grow": (3.0, 5.0),      # docs/渲染与美术管线.md 6：3000–5000ms，不可跳过
    "idle": (2.4, 4.0),      # 2400–4000ms，循环
    "withered": (0.0, 2.0),  # 0–2000ms，静态或轻微下垂
}
BASE_CLIPS = ["grow"]
VARIANT_CLIPS = ["grow", "idle", "withered"]


# ---------------------------------------------------------------- 场景 / 工具


def log(msg):
    print(msg, flush=True)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = FPS
    scene.render.fps_base = 1.0
    scene.frame_start = FRAME_START
    scene.frame_end = FRAME_START + GROW_FRAMES
    return scene


def stem_axis(t):
    """茎的中轴：轻微 S 形侧倾，t ∈ [0,1]。"""
    x = STEM_LEAN * (0.5 * math.sin(math.pi * t) + 0.5 * t)
    return Vector((x, 0.0, STEM_HEIGHT * t))


def withered_axis_samples(count=96, bend=2.25, length=0.26):
    """枯萎茎的中轴折线：沿 +X 侧倒伏，越靠顶端切线下垂越多。

    返回 count+1 个点，第 i 点的弧长参数 t = i / count。
    """
    points = []
    x = z = 0.0
    step = length / count
    for i in range(count + 1):
        points.append(Vector((x, 0.0, z)))
        theta = bend * ((i + 0.5) / count) ** 1.3
        x += math.sin(theta) * step
        z += math.cos(theta) * step
    return points


def withered_axis(t, bend=2.25, length=0.26):
    """枯萎茎在弧长参数 t 处的点与切线（切线与 +Z 的夹角随 t 增大）。"""
    pos = withered_axis_samples(96, bend, length)
    f = max(0.0, min(1.0, t)) * 96.0
    i0 = int(math.floor(f))
    i1 = min(96, i0 + 1)
    if i0 >= 96:  # t=1：用最后一段的切线，否则末端环会突然转回 +Z
        i0, i1 = 95, 96
    frac = f - i0
    p = pos[i0].lerp(pos[i1], frac)
    tangent = (pos[i1] - pos[i0]).normalized()
    return p, tangent


def new_mesh_object(name, verts, faces, material, parent):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.validate(verbose=False)
    mesh.update()
    for poly in mesh.polygons:
        poly.use_smooth = True
    mesh.materials.append(material)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = parent
    obj.matrix_parent_inverse = Matrix.Identity(4)
    return obj


def make_material(name, base_color, emission_color, emission_strength, roughness,
                  alpha=1.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*base_color, alpha)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = 0.0
    bsdf.inputs["Emission Color"].default_value = (*emission_color, 1.0)
    # 强度保持 ≤ 1.0，导出器就不会写 KHR_materials_emissive_strength 扩展。
    bsdf.inputs["Emission Strength"].default_value = emission_strength
    mat.use_backface_culling = False  # 花瓣 / 叶片 / 辉光面片是单层面片，运行时需双面
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        # glTF 导出器按 blend_method 写 alphaMode=BLEND；EEVEE 侧用 BLENDED。
        mat.blend_method = "BLEND"
        if hasattr(mat, "surface_render_method"):
            mat.surface_render_method = "BLENDED"
    return mat


def make_materials():
    # 治愈系低饱和粉紫 + 暖黄花心 + 柔和绿；发光只用于“假辉光”
    return {
        "petal": make_material("mat_placeholder_petal", (0.88, 0.42, 0.62),
                               (0.95, 0.36, 0.58), 0.55, 0.45),
        "center": make_material("mat_placeholder_center", (0.95, 0.72, 0.30),
                                (1.0, 0.62, 0.18), 0.65, 0.40),
        "stem": make_material("mat_placeholder_stem", (0.32, 0.56, 0.36),
                              (0.18, 0.34, 0.22), 0.15, 0.65),
        "leaf": make_material("mat_placeholder_leaf", (0.26, 0.52, 0.34),
                              (0.15, 0.30, 0.20), 0.12, 0.60),
    }


def make_variant_materials(variant):
    """变体材质：mat_placeholder_<variant>_<part> + 共享名 mat_placeholder_glow。"""
    spec = VARIANTS[variant]
    prefix = "mat_placeholder_%s" % variant
    mats = {}
    for part in ("petal", "center", "stem", "leaf"):
        base, emissive, strength = spec[part]
        mats[part] = make_material("%s_%s" % (prefix, part), base, emissive,
                                   strength, 0.45 if part == "petal" else 0.55)
    base, emissive, strength = spec["glow"]
    mats["glow"] = make_material("mat_placeholder_glow", base, emissive,
                                 strength, 0.9, alpha=0.25)
    return mats


# ---------------------------------------------------------------- 几何构建


def build_stem(material, parent, sides, segments,
               radius_base=0.0085, radius_top=0.0060):
    """沿 +Z 的锥形管（无端盖），tri = sides × segments × 2。"""
    verts, faces = [], []
    for j in range(segments + 1):
        t = j / segments
        cx, cy, cz = stem_axis(t)
        radius = radius_base + (radius_top - radius_base) * t
        for i in range(sides):
            angle = 2.0 * math.pi * i / sides
            verts.append((cx + radius * math.cos(angle),
                          cy + radius * math.sin(angle),
                          cz))
    for j in range(segments):
        for i in range(sides):
            a0 = j * sides + i
            a1 = j * sides + (i + 1) % sides
            b0 = (j + 1) * sides + i
            b1 = (j + 1) * sides + (i + 1) % sides
            faces.append((a0, a1, b1, b0))
    return new_mesh_object("stem", verts, faces, material, parent)


def build_withered_stem(material, parent, sides, segments, bend, length,
                        radius_base=0.0085, radius_top=0.0055):
    """枯萎茎：沿侧倒伏曲线的锥形管，环平面垂直于局部切线（避免高曲率处压扁）。

    tri = sides × segments × 2（与直茎相同，预算不变）。
    """
    verts, faces = [], []
    for j in range(segments + 1):
        t = j / segments
        center, tangent = withered_axis(t, bend, length)
        radius = radius_base + (radius_top - radius_base) * t
        # 切线在 XZ 平面内：法向 n = (tz, 0, -tx)，副法线 b = +Y
        n = Vector((tangent.z, 0.0, -tangent.x))
        if n.length < 1e-6:
            n = Vector((1.0, 0.0, 0.0))
        n.normalize()
        b = Vector((0.0, 1.0, 0.0))
        for i in range(sides):
            angle = 2.0 * math.pi * i / sides
            p = center + radius * (math.cos(angle) * n + math.sin(angle) * b)
            verts.append((p.x, p.y, p.z))
    for j in range(segments):
        for i in range(sides):
            a0 = j * sides + i
            a1 = j * sides + (i + 1) % sides
            b0 = (j + 1) * sides + i
            b1 = (j + 1) * sides + (i + 1) % sides
            faces.append((a0, a1, b1, b0))
    return new_mesh_object("stem", verts, faces, material, parent)


def build_blade(name, material, parent, length, half_width, nx, ny,
                rise, droop, cup, taper=0.8):
    """花瓣 / 叶片的参数化曲面：基部单点 → 网格行 → 尖端单点。

    tri = nx（基部扇）+ nx × (ny-2) × 2（中间四边面）+ nx（尖端扇）
    局部坐标：沿 +Y 生长，X 为宽度方向，Z 为翘曲。
    """
    verts = [(0.0, 0.0, 0.0)]
    rows = [(0, 1)]
    for j in range(1, ny):
        t = j / ny
        width = half_width * (math.sin(math.pi * t) ** taper)
        z_base = rise * length * t * t - droop * length * t ** 3
        start = len(verts)
        for i in range(nx + 1):
            s = -1.0 + 2.0 * i / nx
            verts.append((s * width,
                          length * t,
                          z_base + cup * (s * s) * width))
        rows.append((start, nx + 1))
    tip = len(verts)
    verts.append((0.0, length, rise * length - droop * length))
    rows.append((tip, 1))

    faces = []
    base = rows[0][0]
    row1 = rows[1][0]
    for i in range(nx):
        faces.append((base, row1 + i + 1, row1 + i))
    for j in range(1, ny - 1):
        a = rows[j][0]
        b = rows[j + 1][0]
        for i in range(nx):
            faces.append((a + i, a + i + 1, b + i + 1, b + i))
    last = rows[-2][0]
    for i in range(nx):
        faces.append((last + i, last + i + 1, tip))
    return new_mesh_object(name, verts, faces, material, parent)


def build_center(material, parent, sides, radius=0.028, height=0.023):
    """花心：低模穹顶盘，tri = sides（顶扇）+ sides × 2（裙边）。"""
    verts = [(0.0, 0.0, height)]
    for i in range(sides):
        angle = 2.0 * math.pi * i / sides
        verts.append((radius * 0.55 * math.cos(angle),
                      radius * 0.55 * math.sin(angle),
                      height * 0.62))
    for i in range(sides):
        angle = 2.0 * math.pi * i / sides
        verts.append((radius * math.cos(angle),
                      radius * math.sin(angle),
                      -0.002))
    faces = []
    for i in range(sides):
        faces.append((0, 1 + i, 1 + (i + 1) % sides))
    for i in range(sides):
        inner0 = 1 + i
        inner1 = 1 + (i + 1) % sides
        outer0 = 1 + sides + i
        outer1 = 1 + sides + (i + 1) % sides
        faces.append((outer0, outer1, inner1, inner0))
    return new_mesh_object("center", verts, faces, material, parent)


def build_glow(material, parent, position, half_size=GLOW_HALF_SIZE):
    """假辉光面片：单个正方形 quad（2 tri），位于花心后方（-Z）。

    运行时可由 ArkTS 控制显隐；这里只提供节点与半透明 emission 材质。
    """
    verts = [(-half_size, -half_size, 0.0), (half_size, -half_size, 0.0),
             (half_size, half_size, 0.0), (-half_size, half_size, 0.0)]
    obj = new_mesh_object("glow", verts, [(0, 1, 2, 3)], material, parent)
    obj.location = position + Vector((0.0, 0.0, -GLOW_BACK_OFFSET))
    return obj


def build_flower(lod):
    """构建单朵花：flower(空物体根) → stem / leaf_01..02 / petal_01..08 / center。

    返回各部件的挂点参数，供动画把花苞 / 叶片随茎一起“长高”。
    """
    spec = LOD_SPECS[lod]
    mats = make_materials()
    rng = random.Random(SEED + lod)

    root = bpy.data.objects.new("flower", None)
    root.empty_display_size = 0.04
    bpy.context.scene.collection.objects.link(root)

    build_stem(mats["stem"], root, spec["stem_sides"], spec["stem_segments"])

    leaves = []
    for i in range(LEAF_COUNT):
        obj = build_blade(
            "leaf_%02d" % (i + 1), mats["leaf"], root,
            length=0.140, half_width=0.034,
            nx=spec["leaf_nx"], ny=spec["leaf_ny"],
            rise=1.00, droop=0.62, cup=0.16, taper=0.9,
        )
        t = 0.30 + 0.20 * i
        obj.location = stem_axis(t)
        obj.rotation_euler = (0.12, 0.0,
                              math.radians(20.0 + 145.0 * i + rng.uniform(-6.0, 6.0)))
        leaves.append((obj, t))

    top = stem_axis(1.0)
    center = build_center(mats["center"], root, spec["center_sides"])
    center.location = top

    petals = []
    for i in range(PETAL_COUNT):
        obj = build_blade(
            "petal_%02d" % (i + 1), mats["petal"], root,
            length=0.115, half_width=0.028,
            nx=spec["petal_nx"], ny=spec["petal_ny"],
            rise=0.35, droop=0.04, cup=0.10, taper=0.50,
        )
        obj.location = top + Vector((0.0, 0.0, 0.002))
        obj.rotation_euler = (PETAL_CLOSED_TILT, 0.0,
                              math.radians(360.0 / PETAL_COUNT * i + rng.uniform(-3.0, 3.0)))
        petals.append(obj)

    return {"root": root, "petals": petals, "leaves": leaves, "center": center}


def build_variant_flower(lod, variant):
    """构建变体单花：在 M0 结构上加 glow 节点；枯萎变体改茎曲线与花瓣姿态。

    节点：flower → stem / leaf_01..02 / petal_01..08 / center / glow（14 个）。
    """
    spec = LOD_SPECS[lod]
    vspec = VARIANTS[variant]
    mats = make_variant_materials(variant)
    rng = random.Random(SEED + lod)
    withered = vspec["pose"] == "withered"

    root = bpy.data.objects.new("flower", None)
    root.empty_display_size = 0.04
    bpy.context.scene.collection.objects.link(root)

    if withered:
        stem = build_withered_stem(mats["stem"], root, spec["stem_sides"],
                                   spec["stem_segments"], vspec["stem_bend"],
                                   vspec["stem_length"])
    else:
        stem = build_stem(mats["stem"], root, spec["stem_sides"], spec["stem_segments"])

    def axis(t):
        return withered_axis(t, vspec["stem_bend"], vspec["stem_length"])[0] \
            if withered else stem_axis(t)

    leaf_length = 0.140 * (vspec.get("leaf_scale", 1.0))
    leaves = []
    for i in range(LEAF_COUNT):
        obj = build_blade(
            "leaf_%02d" % (i + 1), mats["leaf"], root,
            length=leaf_length, half_width=0.034,
            nx=spec["leaf_nx"], ny=spec["leaf_ny"],
            rise=1.00, droop=0.62, cup=0.16, taper=0.9,
        )
        t = 0.30 + 0.20 * i
        obj.location = axis(t)
        base_tilt = -0.62 if withered else 0.12
        obj.rotation_euler = (base_tilt, 0.0,
                              math.radians(20.0 + 145.0 * i + rng.uniform(-6.0, 6.0)))
        leaves.append((obj, t))

    top = axis(1.0)
    center = build_center(mats["center"], root, spec["center_sides"],
                          radius=0.028 * vspec.get("center_scale", 1.0),
                          height=0.023 * vspec.get("center_scale", 1.0))
    center.location = top

    petal_scale = vspec.get("petal_scale", 1.0)
    petal_tilt = 1.62 if withered else PETAL_CLOSED_TILT
    petals = []
    for i in range(PETAL_COUNT):
        obj = build_blade(
            "petal_%02d" % (i + 1), mats["petal"], root,
            length=0.115 * petal_scale, half_width=0.028 * petal_scale,
            nx=spec["petal_nx"], ny=spec["petal_ny"],
            rise=0.35, droop=0.28 if withered else 0.04,
            cup=0.10, taper=0.50,
        )
        obj.location = top + Vector((0.0, 0.0, 0.002))
        jitter = rng.uniform(-0.06, 0.06) if withered else rng.uniform(-3.0, 3.0)
        obj.rotation_euler = (petal_tilt + jitter, 0.0,
                              math.radians(360.0 / PETAL_COUNT * i + rng.uniform(-3.0, 3.0)))
        petals.append(obj)

    glow = build_glow(mats["glow"], root, top)

    return {"root": root, "stem": stem, "petals": petals, "leaves": leaves,
            "center": center, "glow": glow, "variant": variant}


# ---------------------------------------------------------------- 动画


def _bind_shared_action(obj, action):
    obj.animation_data_create()
    obj.animation_data.action = action


def _key_scale(obj, frame, value):
    obj.scale = value
    obj.keyframe_insert("scale", frame=frame)


def _key_rot_x(obj, frame, value):
    obj.rotation_euler.x = value
    obj.keyframe_insert("rotation_euler", index=0, frame=frame)


def _key_rot_y(obj, frame, value):
    obj.rotation_euler.y = value
    obj.keyframe_insert("rotation_euler", index=1, frame=frame)


def _key_scale_uniform(obj, frame, value):
    _key_scale(obj, frame, (value, value, value))


def animate_grow(parts, action=None, petal_open_tilt=PETAL_OPEN_TILT,
                 leaf_open_tilt=LEAF_OPEN_TILT, root_sag=0.0, glow=None,
                 glow_peak=1.0):
    """单个名为 grow 的 Action，被所有节点共享（Blender 5.x 的分槽 Action）。

    导出时 ACTIONS 模式按 Action 名成片，因此 GLB 里只有一个 clip：grow。
    节奏：种子 → 发芽（茎抽长）→ 长叶 → 花苞 → 绽放，共 96 帧 / 4.0s。
    """
    root, petals, leaves, center = (parts["root"], parts["petals"],
                                    parts["leaves"], parts["center"])
    stem = parts.get("stem") or bpy.data.objects["stem"]
    if action is None:
        action = bpy.data.actions.new(CLIP_NAME)
        action.use_fake_user = True
    end = FRAME_START + GROW_FRAMES

    # 茎的纵向缩放同时驱动挂在茎上的花心 / 花瓣 / 叶片高度
    stem_keys = ((0, 0.10), (10, 0.28), (20, 0.56), (32, 0.80),
                 (44, 0.95), (56, 1.0), (end, 1.0))

    # 整体：种子 → 抽长
    _bind_shared_action(root, action)
    for frame, s in ((0, 0.02), (8, 0.09), (18, 0.30), (32, 0.58),
                     (48, 0.80), (66, 0.94), (end, 1.0)):
        _key_scale_uniform(root, frame, s)
    if root_sag:
        # 变体额外收尾：整株向 +X 侧略微点头（枯萎变体）
        for frame, bend in ((0, 0.0), (60, 0.0), (end, root_sag)):
            _key_rot_y(root, frame, bend)

    _bind_shared_action(stem, action)
    for frame, z in stem_keys:
        _key_scale(stem, frame, (1.0, 1.0, z))

    def follow_stem(obj):
        """挂点随茎一起升高，避免花苞 / 叶片在茎抽长时悬空。"""
        _bind_shared_action(obj, action)
        base_z = obj.location.z
        for frame, z in stem_keys:
            obj.location.z = base_z * z
            obj.keyframe_insert("location", index=2, frame=frame)

    # 叶片：先舒展再定型，第二片略晚
    for i, (leaf, _t) in enumerate(leaves):
        follow_stem(leaf)
        offset = 6 * i
        for frame, s in ((0, 0.0), (10 + offset, 0.0),
                         (36 + offset, 1.0), (end, 1.0)):
            _key_scale_uniform(leaf, frame, s)
        for frame, tilt in ((0, -0.10), (16 + offset, -0.12),
                            (46 + offset, leaf_open_tilt), (end, leaf_open_tilt)):
            _key_rot_x(leaf, frame, tilt)

    # 花心：花苞打开时鼓起
    follow_stem(center)
    for frame, s in ((0, 0.20), (24, 0.20), (52, 0.70), (72, 1.0), (end, 1.0)):
        _key_scale_uniform(center, frame, s)

    # 花瓣：闭合花苞 → 展开
    for i, petal in enumerate(petals):
        follow_stem(petal)
        open_tilt = petal_open_tilt + 0.035 * math.sin(i * 1.7)
        for frame, s in ((0, 0.15), (28, 0.15), (62, 0.80), (82, 1.0), (end, 1.0)):
            _key_scale_uniform(petal, frame, s)
        for frame, tilt in ((0, PETAL_CLOSED_TILT), (28, PETAL_CLOSED_TILT),
                            (54, 1.02), (82, open_tilt), (end, open_tilt)):
            _key_rot_x(petal, frame, tilt)

    # 假辉光：花瓣展开的同时亮起（变体专用节点；枯萎资产 glow_peak=0 保持常关）
    if glow is not None:
        follow_stem(glow)
        for frame, s in ((0, 0.0), (54, 0.0), (74, glow_peak), (end, glow_peak)):
            _key_scale_uniform(glow, frame, s)

    scene = bpy.context.scene
    scene.frame_start = FRAME_START
    scene.frame_end = end
    return action


def animation_targets(parts):
    objs = [parts["root"], parts.get("stem") or bpy.data.objects["stem"]]
    objs += [o for o, _t in parts["leaves"]]
    objs += [parts["center"]]
    objs += parts["petals"]
    if parts.get("glow") is not None:
        objs.append(parts["glow"])
    return objs


def animate_idle(parts, action, spec):
    """idle：2400–4000ms 循环（72 帧 = 3.0s），只有节点变换的呼吸 + 轻微摇摆。

    首尾关键帧一致即可无缝循环；第 0 帧姿态 = grow 收尾姿态。
    """
    end = IDLE_FRAMES
    open_tilt = spec["petal_open_tilt"]
    leaf_tilt = spec["leaf_open_tilt"]
    glow_peak = 1.0 if spec.get("glow_visible", True) else 0.0
    for obj in animation_targets(parts):
        _bind_shared_action(obj, action)

    root = parts["root"]
    for frame, s in ((0, 1.0), (36, 1.012), (end, 1.0)):
        _key_scale_uniform(root, frame, s)
    for frame, bend in ((0, 0.0), (24, 0.010), (48, -0.010), (end, 0.0)):
        _key_rot_y(root, frame, bend)

    # 摇摆只走根节点：stem 单独旋转会让花心 / 花瓣与茎顶脱开几毫米
    for leaf, _t in parts["leaves"]:
        for frame, delta in ((0, 0.0), (18, 0.018), (36, 0.0), (54, -0.018), (end, 0.0)):
            _key_rot_x(leaf, frame, leaf_tilt + delta)

    center = parts["center"]
    for frame, s in ((0, 1.0), (36, 1.035), (end, 1.0)):
        _key_scale_uniform(center, frame, s)

    for i, petal in enumerate(parts["petals"]):
        tilt = open_tilt + 0.035 * math.sin(i * 1.7)
        for frame, delta in ((0, 0.0), (36, -0.025), (end, 0.0)):
            _key_rot_x(petal, frame, tilt + delta)
        for frame, s in ((0, 1.0), (36, 1.015), (end, 1.0)):
            _key_scale_uniform(petal, frame, s)

    glow = parts.get("glow")
    if glow is not None:
        for frame, s in ((0, glow_peak), (36, glow_peak * 1.06), (end, glow_peak)):
            _key_scale_uniform(glow, frame, s)
    return action


def animate_withered(parts, action, spec):
    """withered：0–2000ms（24 帧 = 1.0s），从绽放姿态轻微下垂到枯萎姿态。

    枯萎变体的网格本身已是下垂姿态（几何直接生成），clip 只做最后的“塌下”收尾；
    grow 收尾姿态作为起点，其余变体也可被运行时用于断签状态。
    """
    end = WITHERED_FRAMES
    open_tilt = spec["petal_open_tilt"]
    leaf_tilt = spec["leaf_open_tilt"]
    glow_peak = 1.0 if spec.get("glow_visible", True) else 0.0
    withered_pose = spec["pose"] == "withered"
    # 枯萎资产的花瓣本来就收拢，只再收紧一点；绽放资产的花瓣下垂摊开
    petal_delta = -0.14 if withered_pose else 0.42
    # 倾倒只走根节点旋转：stem 单独旋转会让花心 / 花瓣与茎脱节
    sag_root = 0.04 if withered_pose else 0.20
    for obj in animation_targets(parts):
        _bind_shared_action(obj, action)

    root = parts["root"]
    for frame, s in ((0, 1.0), (end, 0.985)):
        _key_scale_uniform(root, frame, s)
    for frame, bend in ((0, 0.0), (end, sag_root)):
        _key_rot_y(root, frame, bend)

    for leaf, _t in parts["leaves"]:
        for frame, tilt in ((0, leaf_tilt), (end, leaf_tilt - 0.30)):
            _key_rot_x(leaf, frame, tilt)

    center = parts["center"]
    for frame, s in ((0, 1.0), (end, 0.90)):
        _key_scale_uniform(center, frame, s)

    for i, petal in enumerate(parts["petals"]):
        tilt = open_tilt + 0.035 * math.sin(i * 1.7)
        for frame, delta in ((0, 0.0), (end, petal_delta)):
            _key_rot_x(petal, frame, tilt + delta)
        for frame, s in ((0, 1.0), (end, 0.94)):
            _key_scale_uniform(petal, frame, s)

    glow = parts.get("glow")
    if glow is not None:
        # 枯萎后假辉光收掉（运行时若需保留也可自行覆盖）
        for frame, s in ((0, 0.35 * glow_peak), (end, 0.0)):
            _key_scale_uniform(glow, frame, s)
    return action


def stash_actions(parts, actions, slots):
    """把每个 Action 压入各节点的 NLA 轨道，并清空当前 Action。

    Blender 5.3 / ACTIONS 模式下导出器只收集「当前 Action + NLA 轨道上的 Action」。
    NLA 轨道置 mute 避免同时叠加影响场景求值；strip.mute 保持 False 才会被导出。
    """
    for obj in animation_targets(parts):
        ad = obj.animation_data
        if ad is None:
            continue
        ad.action = None
        for name in VARIANT_CLIPS:
            action = actions[name]
            track = ad.nla_tracks.new()
            track.name = name
            strip = track.strips.new(name, int(action.frame_range[0]), action)
            strip.action_slot = slots[name][obj.name]
            track.mute = True
        ad.use_nla = False


def activate_action(parts, action, slots):
    """把某个 Action 设为当前 Action（预览渲染用）。"""
    for obj in animation_targets(parts):
        ad = obj.animation_data
        if ad is None:
            continue
        ad.use_nla = False
        ad.action = action
        ad.action_slot = slots[obj.name]


# ---------------------------------------------------------------- 导出


def select_hierarchy(root):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in [root] + list(root.children_recursive):
        obj.select_set(True)
    bpy.context.view_layer.objects.active = root


EXPORT_OPTIONS = dict(
    export_format="GLB",
    use_selection=True,
    export_apply=True,
    export_yup=True,
    export_materials="EXPORT",
    export_image_format="AUTO",     # 无贴图，实际不会写出图片
    export_normals=True,
    export_texcoords=True,
    export_animations=True,
    export_animation_mode="ACTIONS",
    export_frame_range=False,
    export_force_sampling=True,
    export_anim_slide_to_zero=True,
    export_optimize_animation_size=False,
    export_draco_mesh_compression_enable=False,  # 明确关闭 Draco
    export_cameras=False,
    export_lights=False,
    export_extras=False,
)


def export_glb(path):
    bpy.ops.export_scene.gltf(filepath=str(path), **EXPORT_OPTIONS)


# ---------------------------------------------------------------- 校验


def read_glb_json(path):
    data = path.read_bytes()
    magic, version, total = struct.unpack("<III", data[:12])
    if magic != 0x46546C67:
        raise ValueError("not a GLB: %s" % path)
    offset = 12
    doc = None
    while offset < len(data):
        chunk_len, chunk_type = struct.unpack("<II", data[offset:offset + 8])
        chunk = data[offset + 8:offset + 8 + chunk_len]
        if chunk_type == 0x4E4F534A:  # JSON
            doc = json.loads(chunk.decode("utf-8"))
        offset += 8 + chunk_len
    return doc, len(data), version


def sha256_of(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def inspect_glb(path):
    doc, size, version = read_glb_json(path)
    accessors = doc.get("accessors", [])
    tris = 0
    for mesh in doc.get("meshes", []):
        for prim in mesh.get("primitives", []):
            if prim.get("mode", 4) != 4:
                continue
            if "indices" in prim:
                tris += accessors[prim["indices"]]["count"] // 3
            else:
                tris += accessors[prim["attributes"]["POSITION"]]["count"] // 3

    animations = []
    for anim in doc.get("animations", []):
        lo, hi = None, None
        for sampler in anim.get("samplers", []):
            acc = accessors[sampler["input"]]
            amin = acc.get("min", [None])[0]
            amax = acc.get("max", [None])[0]
            if amin is not None:
                lo = amin if lo is None else min(lo, amin)
            if amax is not None:
                hi = amax if hi is None else max(hi, amax)
        animations.append({
            "name": anim.get("name"),
            "channels": len(anim.get("channels", [])),
            "time_min_s": lo,
            "time_max_s": hi,
            "duration_s": (hi - lo) if (lo is not None and hi is not None) else None,
        })

    return {
        "path": str(path),
        "bytes": size,
        "sha256": sha256_of(path),
        "glb_version": version,
        "tris": tris,
        "tri_count_json": tris,
        "nodes": [n.get("name") for n in doc.get("nodes", [])],
        "node_count": len(doc.get("nodes", [])),
        "has_glow_node": any(n.get("name") == "glow" for n in doc.get("nodes", [])),
        "meshes": [m.get("name") for m in doc.get("meshes", [])],
        "materials": [{
            "name": m.get("name"),
            "doubleSided": m.get("doubleSided", False),
            "alphaMode": m.get("alphaMode", "OPAQUE"),
            "emissiveFactor": m.get("emissiveFactor"),
            "baseColorFactor": (m.get("pbrMetallicRoughness", {})
                                 .get("baseColorFactor")),
            "extensions": sorted(m.get("extensions", {}).keys()),
        } for m in doc.get("materials", [])],
        "extensionsUsed": doc.get("extensionsUsed", []),
        "extensionsRequired": doc.get("extensionsRequired", []),
        "animations": animations,
    }


def check_clips(animations, expected):
    """对照 docs/渲染与美术管线.md 6 的 clip 时长口径。"""
    by_name = {a["name"]: a for a in animations if a.get("name")}
    result = {"expected": list(expected), "missing": [], "details": {}}
    for name in expected:
        anim = by_name.get(name)
        if anim is None:
            result["missing"].append(name)
            continue
        lo, hi = CLIP_SPECS[name]
        duration = anim.get("duration_s")
        ok = duration is not None and lo <= duration <= hi
        result["details"][name] = {
            "duration_s": duration,
            "channels": anim.get("channels"),
            "spec_s": [lo, hi],
            "ok": ok,
        }
        if not ok:
            result["duration_out_of_spec"] = result.get("duration_out_of_spec", [])
            result["duration_out_of_spec"].append(name)
    result["ok"] = not result["missing"] and "duration_out_of_spec" not in result
    return result


def count_scene_tris():
    total, per_object = 0, {}
    for obj in bpy.context.scene.objects:
        if obj.type != "MESH":
            continue
        mesh = obj.data
        mesh.calc_loop_triangles()
        n = len(mesh.loop_triangles)
        per_object[obj.name] = n
        total += n
    return total, per_object


def import_and_validate(path):
    """重新导入导出的 GLB，作为“运行时视角”的独立校验。"""
    reset_scene()
    bpy.ops.import_scene.gltf(filepath=str(path))
    total, per_object = count_scene_tris()
    hierarchy = {}
    for obj in bpy.context.scene.objects:
        if obj.parent is not None:
            hierarchy.setdefault(obj.parent.name, []).append(obj.name)
    actions = []
    for action in bpy.data.actions:
        start, end = action.frame_range
        actions.append({
            "name": action.name,
            "frame_start": start,
            "frame_end": end,
            "duration_s": (end - start) / FPS,
        })
    return {
        "tris_reimport": total,
        "tris_per_object": per_object,
        "objects": sorted(o.name for o in bpy.context.scene.objects),
        "hierarchy": hierarchy,
        "actions": actions,
    }


# ---------------------------------------------------------------- 预览渲染


def _add_floor(scene):
    """预览用地面：只用于承接软阴影，不进 GLB。"""
    mesh = bpy.data.meshes.new("preview_floor")
    size = 10.0
    mesh.from_pydata([(-size, -size, 0.0), (size, -size, 0.0),
                      (size, size, 0.0), (-size, size, 0.0)],
                     [], [(0, 1, 2, 3)])
    mesh.update()
    mesh.materials.append(make_material("mat_preview_floor", (0.52, 0.52, 0.56),
                                        (0.0, 0.0, 0.0), 0.0, 0.95))
    obj = bpy.data.objects.new("preview_floor", mesh)
    obj.location.z = -0.001
    scene.collection.objects.link(obj)
    return obj


def setup_preview(scene):
    cam_data = bpy.data.cameras.new("preview_cam")
    cam_data.lens = 50.0
    cam = bpy.data.objects.new("preview_cam", cam_data)
    scene.collection.objects.link(cam)
    target = Vector((0.0, 0.0, 0.19))
    cam.location = Vector((0.40, -0.55, 0.55))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam

    for name, location, energy, size, color in (
        ("key_light", (0.85, -1.00, 1.15), 30.0, 1.0, (1.0, 0.97, 0.94)),
        ("fill_light", (-1.10, -0.65, 0.55), 9.0, 1.6, (0.82, 0.88, 1.0)),
        ("rim_light", (0.0, 1.15, 0.95), 20.0, 1.0, (1.0, 0.90, 0.96)),
    ):
        light_data = bpy.data.lights.new(name, type="AREA")
        light_data.energy = energy
        light_data.size = size
        light_data.color = color
        light = bpy.data.objects.new(name, light_data)
        light.location = location
        light.rotation_euler = (target - Vector(location)).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(light)

    _add_floor(scene)

    # 柔和纵向渐变背景：下暖上冷，避免纯平灰底
    world = bpy.data.worlds.new("preview_world")
    scene.world = world
    if world.node_tree is None:
        world.use_nodes = True
    nodes, links = world.node_tree.nodes, world.node_tree.links
    background = next((n for n in nodes if n.type == "BACKGROUND"), None)
    if background is None:
        background = nodes.new("ShaderNodeBackground")
        output = next((n for n in nodes if n.type == "OUTPUT_WORLD"), None)
        if output is None:
            output = nodes.new("ShaderNodeOutputWorld")
        links.new(background.outputs["Background"], output.inputs["Surface"])
    coord = nodes.new("ShaderNodeTexCoord")
    separate = nodes.new("ShaderNodeSeparateXYZ")
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.35
    ramp.color_ramp.elements[0].color = (0.55, 0.56, 0.60, 1.0)
    ramp.color_ramp.elements[1].position = 0.95
    ramp.color_ramp.elements[1].color = (0.26, 0.31, 0.43, 1.0)
    links.new(coord.outputs["Generated"], separate.inputs["Vector"])
    links.new(separate.outputs["Z"], ramp.inputs["Fac"])
    links.new(ramp.outputs["Color"], background.inputs["Color"])
    background.inputs["Strength"].default_value = 0.45

    scene.render.resolution_x = 512
    scene.render.resolution_y = 512
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.film_transparent = False
    try:
        scene.view_settings.look = "AgX - Medium High Contrast"
    except Exception:
        log("[render] AgX look 不可用，使用默认")


def render_stills(scene, frames, output_paths):
    """优先 EEVEE；后台渲染不可用时退回 Workbench（记录实际引擎）。"""
    scene.render.engine = "BLENDER_EEVEE"
    try:
        scene.eevee.taa_render_samples = 48
    except Exception:
        pass
    engine = "BLENDER_EEVEE"
    for frame, path in zip(frames, output_paths):
        scene.frame_set(frame)
        scene.render.filepath = str(path)
        try:
            bpy.ops.render.render(write_still=True)
        except Exception:
            log("[render] EEVEE 失败，回退 Workbench：%s"
                % traceback.format_exc().splitlines()[-1])
            scene.render.engine = "BLENDER_WORKBENCH"
            shading = scene.display.shading
            shading.light = "STUDIO"
            shading.color_type = "MATERIAL"
            shading.show_shadows = True
            engine = "BLENDER_WORKBENCH"
            bpy.ops.render.render(write_still=True)
        log("[render] %s <- frame %d (engine=%s)" % (path.name, frame, engine))
    return engine


# ---------------------------------------------------------------- 主流程


def parse_args():
    argv = sys.argv
    argv = argv[argv.index("--") + 1:] if "--" in argv else []
    parser = argparse.ArgumentParser(prog="gen_flower.py")
    parser.add_argument("--lods", default="0,1,2")
    parser.add_argument("--variants", default="base",
                        help="base / c0 / c1 / c2 / withered / colors / all")
    parser.add_argument("--skip-render", action="store_true")
    parser.add_argument("--out-models", default=None)
    parser.add_argument("--out-evidence", default=None)
    return parser.parse_args(argv)


def parse_variants(raw):
    tokens = [t.strip().lower() for t in raw.split(",") if t.strip()]
    if not tokens:
        tokens = ["base"]
    resolved = []
    for token in tokens:
        if token == "all":
            candidates = VARIANT_ORDER
        elif token == "colors":
            candidates = ["c0", "c1", "c2"]
        elif token in VARIANT_ORDER:
            candidates = [token]
        else:
            raise SystemExit("未知 --variants 取值：%s（可选 %s / colors / all）"
                             % (token, " / ".join(VARIANT_ORDER)))
        for name in candidates:
            if name not in resolved:
                resolved.append(name)
    return [name for name in VARIANT_ORDER if name in resolved]


def build_lod(lod, models_dir):
    """M0 基线：只含 grow 的单花（保持既有 3 个文件不变）。"""
    scene = reset_scene()
    parts = build_flower(lod)
    animate_grow(parts)
    scene.frame_set(FRAME_START + GROW_FRAMES)

    path = models_dir / ("%s_lod%d.glb" % (MODEL_PREFIX, lod))
    select_hierarchy(parts["root"])
    export_glb(path)
    log("[export] %s (%d bytes)" % (path, path.stat().st_size))
    return path


def build_variant_lod(variant, lod, models_dir):
    """M3 变体：grow + idle + withered 三个 clip + glow 面片。"""
    spec = VARIANTS[variant]
    scene = reset_scene()
    parts = build_variant_flower(lod, variant)

    actions, slots = {}, {}
    for name in VARIANT_CLIPS:
        action = bpy.data.actions.new(name)
        action.use_fake_user = True
        if name == "grow":
            animate_grow(parts, action=action,
                         petal_open_tilt=spec["petal_open_tilt"],
                         leaf_open_tilt=spec["leaf_open_tilt"],
                         root_sag=0.055 if spec["pose"] == "withered" else 0.0,
                         glow=parts["glow"],
                         glow_peak=1.0 if spec.get("glow_visible", True) else 0.0)
        elif name == "idle":
            animate_idle(parts, action, spec)
        else:
            animate_withered(parts, action, spec)
        slots[name] = {obj.name: obj.animation_data.action_slot
                       for obj in animation_targets(parts)}
        actions[name] = action

    # 静止姿态（无动画播放时）取 grow 收尾，和 M0 资产一致
    activate_action(parts, actions["grow"], slots["grow"])
    scene.frame_set(FRAME_START + GROW_FRAMES)
    # 导出前压入 NLA 并清空当前 Action，否则 ACTIONS 模式只导出当前 Action
    stash_actions(parts, actions, slots)

    path = models_dir / ("%s_%s_lod%d.glb" % (MODEL_PREFIX, variant, lod))
    select_hierarchy(parts["root"])
    export_glb(path)
    log("[export] %s (%d bytes)" % (path, path.stat().st_size))
    return path, parts, actions, slots


def budget_of(lod):
    budget = BUDGET_TRIS[lod]
    return budget, int(budget * BUDGET_TOLERANCE)


def apply_budget(entry, lod, log_prefix):
    budget, tolerance = budget_of(lod)
    tris = entry.get("glb", {}).get("tris")
    entry["budget_tris"] = budget
    entry["budget_tolerance_tris"] = tolerance
    if tris is None:
        return entry
    entry["tris_within_budget"] = tris <= budget
    entry["tris_within_tolerance"] = tris <= tolerance
    if tris > tolerance:
        log("%s BUDGET EXCEEDED: tris=%d > %d (budget %d)"
            % (log_prefix, tris, tolerance, budget))
    elif tris > budget:
        log("%s BUDGET TOLERANCE USED: tris=%d > %d (budget %d, allowed %d)"
            % (log_prefix, tris, budget, budget, tolerance))
    return entry


def merge_validation(report_path, report):
    if not report_path.exists():
        return report
    try:
        existing = json.loads(report_path.read_text(encoding="utf-8"))
    except Exception:
        return report
    if not isinstance(existing, dict):
        return report
    merged = dict(existing)
    for key, value in report.items():
        if key in ("lods", "variants") and isinstance(value, dict):
            slot = dict(merged.get(key) or {})
            slot.update(value)
            merged[key] = slot
        else:
            merged[key] = value
    return merged


def main():
    args = parse_args()
    variants = parse_variants(args.variants)
    only_base = variants == ["base"]
    models_dir = Path(args.out_models) if args.out_models else DEFAULT_MODELS_DIR
    evidence_dir = Path(args.out_evidence) if args.out_evidence else (
        DEFAULT_EVIDENCE_DIR if only_base else M3_EVIDENCE_DIR)
    models_dir.mkdir(parents=True, exist_ok=True)
    evidence_dir.mkdir(parents=True, exist_ok=True)

    lods = [int(x) for x in args.lods.split(",") if x.strip() != ""]
    log("[env] blender=%s" % bpy.app.version_string)
    log("[run] variants=%s lods=%s render=%s"
        % (",".join(variants), ",".join(str(l) for l in lods), not args.skip_render))

    report = {
        "blender": bpy.app.version_string,
        "fps": FPS,
        "grow_frames": GROW_FRAMES,
        "idle_frames": IDLE_FRAMES,
        "withered_frames": WITHERED_FRAMES,
        "clip": CLIP_NAME,
        "clip_specs_s": {k: list(v) for k, v in CLIP_SPECS.items()},
        "budget_tris": {str(k): v for k, v in BUDGET_TRIS.items()},
        "budget_tolerance": BUDGET_TOLERANCE,
        "models_dir": str(models_dir),
        "export_options": {k: v for k, v in EXPORT_OPTIONS.items()},
        "lods": {},
        "variants": {},
    }

    if "base" in variants:
        for lod in lods:
            log("=" * 70)
            log("[base lod %d] build + export" % lod)
            glb_path = build_lod(lod, models_dir)
            glb_stats = inspect_glb(glb_path)
            imported = import_and_validate(glb_path)
            entry = {"glb": glb_stats, "reimport": imported}
            entry["clips"] = check_clips(glb_stats["animations"], BASE_CLIPS)
            apply_budget(entry, lod, "[base lod %d]" % lod)

            if not args.skip_render:
                scene = bpy.context.scene
                setup_preview(scene)
                preview = evidence_dir / ("%s_lod%d.png" % (MODEL_PREFIX, lod))
                engine = render_stills(scene, [FRAME_START + GROW_FRAMES], [preview])
                entry["render"] = {"engine": engine, "preview": str(preview)}
                if lod == 0:
                    growth_frames = [24, 48, 72]
                    growth_paths = [evidence_dir / ("%s_grow_f%03d.png" % (MODEL_PREFIX, f))
                                    for f in growth_frames]
                    render_stills(scene, growth_frames, growth_paths)
                    entry["render"]["growth_stills"] = [str(p) for p in growth_paths]

            report["lods"][str(lod)] = entry
            log("[base lod %d] tris(json)=%d tris(reimport)=%d bytes=%d clips=%s budget=%s"
                % (lod, glb_stats["tris"], imported["tris_reimport"], glb_stats["bytes"],
                   [(a["name"], round(a["duration_s"], 3) if a["duration_s"] else None)
                    for a in glb_stats["animations"]],
                   entry.get("tris_within_budget")))

    for variant in variants:
        if variant == "base":
            continue
        variant_report = {}
        for lod in lods:
            log("=" * 70)
            log("[%s lod %d] build + export（%s）" % (variant, lod, VARIANTS[variant]["label"]))
            glb_path, parts, actions, slots = build_variant_lod(variant, lod, models_dir)
            glb_stats = inspect_glb(glb_path)
            entry = {"glb": glb_stats, "variant": variant, "lod": lod}
            entry["clips"] = check_clips(glb_stats["animations"], VARIANT_CLIPS)
            apply_budget(entry, lod, "[%s lod %d]" % (variant, lod))

            if not args.skip_render and lod == 0:
                # 变体只渲染 LOD0 三张（绽放 / idle / 枯萎），LOD1/2 由 M0 的轮廓对比覆盖
                scene = bpy.context.scene
                setup_preview(scene)
                log_path = evidence_dir / ("%s_%s_lod%d.png"
                                           % (MODEL_PREFIX, variant, lod))
                activate_action(parts, actions["grow"], slots["grow"])
                engine = render_stills(scene, [FRAME_START + GROW_FRAMES], [log_path])
                entry["render"] = {"engine": engine, "preview": str(log_path)}
                idle_path = evidence_dir / ("%s_%s_idle.png" % (MODEL_PREFIX, variant))
                activate_action(parts, actions["idle"], slots["idle"])
                render_stills(scene, [36], [idle_path])
                withered_path = evidence_dir / ("%s_%s_withered.png"
                                                % (MODEL_PREFIX, variant))
                activate_action(parts, actions["withered"], slots["withered"])
                render_stills(scene, [WITHERED_FRAMES], [withered_path])
                entry["render"]["idle_still"] = str(idle_path)
                entry["render"]["withered_still"] = str(withered_path)
                activate_action(parts, actions["grow"], slots["grow"])

            imported = import_and_validate(glb_path)
            entry["reimport"] = imported
            entry["clips"]["reimport_names"] = [a["name"] for a in imported["actions"]]
            variant_report[str(lod)] = entry
            log("[%s lod %d] tris(json)=%d tris(reimport)=%d bytes=%d glow=%s budget=%s"
                % (variant, lod, glb_stats["tris"], imported["tris_reimport"],
                   glb_stats["bytes"], glb_stats["has_glow_node"],
                   entry.get("tris_within_budget")))
            log("[%s lod %d] clips=%s"
                % (variant, lod,
                   [(a["name"], round(a["duration_s"], 3) if a["duration_s"] else None)
                    for a in glb_stats["animations"]]))
            log("[%s lod %d] reimport actions=%s nodes=%d extensions=%s"
                % (variant, lod, [a["name"] for a in imported["actions"]],
                   len(imported["objects"]), glb_stats["extensionsUsed"]))
        report["variants"][variant] = variant_report

    report_path = evidence_dir / "validation.json"
    report = merge_validation(report_path, report)
    report_path.write_text(json.dumps(report, indent=2, ensure_ascii=False),
                           encoding="utf-8")
    log("[report] %s" % report_path)
    log("DONE")


if __name__ == "__main__":
    main()
