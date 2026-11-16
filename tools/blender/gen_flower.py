"""日历花园 M0-G5：程序化生成低模「占位花」+ grow 动画 + 三档 LOD GLB。

运行（Windows / Blender 5.3 自带 Python，无需 GUI）：
    & "D:\\apps\\Blender Foundation\\Blender 5.3\\blender.exe" --background --factory-startup `
        --python "tools\\blender\\gen_flower.py" -- --lods 0,1,2

选项：
    --lods 0,1,2          要生成的 LOD（默认全部）
    --skip-render         跳过 EEVEE 预览图
    --out-models DIR      覆盖 GLB 输出目录
    --out-evidence DIR    覆盖预览图 / 报告目录

幂等性：每次构建前都执行 read_factory_settings(use_empty=True)，不依赖外部 .blend。

约束：
    - 素材全部程序化自制，无外部贴图、无 Draco / KTX2 / Basis 压缩。
    - 材质只用 Principled BSDF（Emission Strength ≤ 1.0，避免依赖
      KHR_materials_emissive_strength 扩展）。
    - 动画只做节点变换（缩放 / 旋转），单个名为 grow 的 clip，24fps × 96 帧 = 4.0s。
"""

import argparse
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

MODEL_PREFIX = "flower_placeholder"
CLIP_NAME = "grow"
FPS = 24
FRAME_START = 0
GROW_FRAMES = 96  # 96 / 24 = 4.0s，落在 3000–5000ms 的约定区间
SEED = 20261116

STEM_HEIGHT = 0.30
STEM_LEAN = 0.014
PETAL_COUNT = 8
LEAF_COUNT = 2
PETAL_CLOSED_TILT = 1.30  # rad ≈ 74°，花苞闭合
PETAL_OPEN_TILT = 0.45    # rad ≈ 26°，展开

# 面数预算（docs/渲染与美术管线.md 4.2 / 技术路线与约束.md 验收表）：高 ≤ 300，中 ≤ 150，低 ≤ 60
BUDGET_TRIS = {0: 300, 1: 150, 2: 60}

# 面数推算：stem = sides × segments × 2；blade = 2 × nx（ny=2 已是参数化曲面下限，
# 即基部 1 扇 + 尖端 1 扇、无中间行）；center = 3 × sides。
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


def make_material(name, base_color, emission_color, emission_strength, roughness):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*base_color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = 0.0
    bsdf.inputs["Emission Color"].default_value = (*emission_color, 1.0)
    # 强度保持 ≤ 1.0，导出器就不会写 KHR_materials_emissive_strength 扩展。
    bsdf.inputs["Emission Strength"].default_value = emission_strength
    mat.use_backface_culling = False  # 花瓣 / 叶片是单层面片，运行时需双面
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


def animate_grow(parts):
    """单个名为 grow 的 Action，被所有节点共享（Blender 5.x 的分槽 Action）。

    导出时 ACTIONS 模式按 Action 名成片，因此 GLB 里只有一个 clip：grow。
    节奏：种子 → 发芽（茎抽长）→ 长叶 → 花苞 → 绽放，共 96 帧 / 4.0s。
    """
    root, petals, leaves, center = (parts["root"], parts["petals"],
                                    parts["leaves"], parts["center"])
    stem = bpy.data.objects["stem"]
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
        _key_scale(root, frame, (s, s, s))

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
            _key_scale(leaf, frame, (s, s, s))
        for frame, tilt in ((0, -0.10), (16 + offset, -0.12),
                            (46 + offset, 0.02), (end, 0.02)):
            _key_rot_x(leaf, frame, tilt)

    # 花心：花苞打开时鼓起
    follow_stem(center)
    for frame, s in ((0, 0.20), (24, 0.20), (52, 0.70), (72, 1.0), (end, 1.0)):
        _key_scale(center, frame, (s, s, s))

    # 花瓣：闭合花苞 → 展开
    for i, petal in enumerate(petals):
        follow_stem(petal)
        open_tilt = PETAL_OPEN_TILT + 0.035 * math.sin(i * 1.7)
        for frame, s in ((0, 0.15), (28, 0.15), (62, 0.80), (82, 1.0), (end, 1.0)):
            _key_scale(petal, frame, (s, s, s))
        for frame, tilt in ((0, PETAL_CLOSED_TILT), (28, PETAL_CLOSED_TILT),
                            (54, 1.02), (82, open_tilt), (end, open_tilt)):
            _key_rot_x(petal, frame, tilt)

    scene = bpy.context.scene
    scene.frame_start = FRAME_START
    scene.frame_end = end
    return action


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
        "glb_version": version,
        "tris": tris,
        "nodes": [n.get("name") for n in doc.get("nodes", [])],
        "meshes": [m.get("name") for m in doc.get("meshes", [])],
        "materials": [{
            "name": m.get("name"),
            "doubleSided": m.get("doubleSided", False),
            "emissiveFactor": m.get("emissiveFactor"),
            "extensions": sorted(m.get("extensions", {}).keys()),
        } for m in doc.get("materials", [])],
        "extensionsUsed": doc.get("extensionsUsed", []),
        "extensionsRequired": doc.get("extensionsRequired", []),
        "animations": animations,
    }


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
    parser.add_argument("--skip-render", action="store_true")
    parser.add_argument("--out-models", default=None)
    parser.add_argument("--out-evidence", default=None)
    return parser.parse_args(argv)


def build_lod(lod, models_dir):
    scene = reset_scene()
    parts = build_flower(lod)
    animate_grow(parts)
    scene.frame_set(FRAME_START + GROW_FRAMES)

    path = models_dir / ("%s_lod%d.glb" % (MODEL_PREFIX, lod))
    select_hierarchy(parts["root"])
    export_glb(path)
    log("[export] %s (%d bytes)" % (path, path.stat().st_size))
    return path


def main():
    args = parse_args()
    models_dir = Path(args.out_models) if args.out_models else DEFAULT_MODELS_DIR
    evidence_dir = Path(args.out_evidence) if args.out_evidence else DEFAULT_EVIDENCE_DIR
    models_dir.mkdir(parents=True, exist_ok=True)
    evidence_dir.mkdir(parents=True, exist_ok=True)

    lods = [int(x) for x in args.lods.split(",") if x.strip() != ""]
    log("[env] blender=%s" % bpy.app.version_string)

    report = {
        "blender": bpy.app.version_string,
        "fps": FPS,
        "grow_frames": GROW_FRAMES,
        "clip": CLIP_NAME,
        "models_dir": str(models_dir),
        "export_options": {k: v for k, v in EXPORT_OPTIONS.items()},
        "lods": {},
    }

    for lod in lods:
        log("=" * 70)
        log("[lod %d] build + export" % lod)
        glb_path = build_lod(lod, models_dir)
        glb_stats = inspect_glb(glb_path)
        imported = import_and_validate(glb_path)
        entry = {"glb": glb_stats, "reimport": imported}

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
        log("[lod %d] tris(json)=%d tris(reimport)=%d bytes=%d clip=%s duration=%.3fs"
            % (lod, glb_stats["tris"], imported["tris_reimport"], glb_stats["bytes"],
               glb_stats["animations"][0]["name"] if glb_stats["animations"] else "NONE",
               glb_stats["animations"][0]["duration_s"] if glb_stats["animations"] else -1.0))
        log("[lod %d] reimport actions=%s nodes=%d extensions=%s"
            % (lod,
               [(a["name"], round(a["duration_s"], 3)) for a in imported["actions"]],
               len(imported["objects"]), glb_stats["extensionsUsed"]))

    report_path = evidence_dir / "validation.json"
    # 部分重建（例如 --lods 0）时保留其它 LOD 的既有统计，只覆盖本次重建的条目
    if report_path.exists():
        try:
            existing = json.loads(report_path.read_text(encoding="utf-8"))
        except Exception:
            existing = None
        if isinstance(existing, dict) and isinstance(existing.get("lods"), dict):
            existing.update({k: v for k, v in report.items() if k != "lods"})
            existing["lods"].update(report["lods"])
            report = existing

    # 每档 LOD 对照预算，结果写进 validation.json，避免超预算的资产静默入档
    for key, entry in sorted(report["lods"].items()):
        budget = BUDGET_TRIS.get(int(key))
        tris = entry.get("glb", {}).get("tris")
        if budget is None or tris is None:
            continue
        entry["budget_tris"] = budget
        entry["tris_within_budget"] = tris <= budget
        if tris > budget:
            log("[lod %s] BUDGET EXCEEDED: tris=%d > %d" % (key, tris, budget))

    report_path.write_text(json.dumps(report, indent=2, ensure_ascii=False),
                           encoding="utf-8")
    log("[report] %s" % report_path)
    log("DONE")


if __name__ == "__main__":
    main()
