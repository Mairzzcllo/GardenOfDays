# G5 单花视觉 Spike — 生成与校验记录

> 任务：M0-G5 美术 Spike（`docs/开发路线拆解.md` 6.2 / 12 节，`docs/渲染与美术管线.md` 10 节）
> 日期：2026-11-16（追加 P2-1 修复：LOD2 68 → 54 tris）
> 环境：Blender 5.3.0（Windows，`--background --factory-startup`）；**未在真机 / 模拟器加载**
> 采集者：美术管线工程师（opencode，无 MCP Blender，走本机 CLI）

## 1. 复现命令

在仓库根执行（完整流程：生成 → 导出 → 重新导入校验 → EEVEE 预览）：

```powershell
& "D:\apps\Blender Foundation\Blender 5.3\blender.exe" --background --factory-startup `
  --python "tools\blender\gen_flower.py" -- --lods 0,1,2
```

只重建单档 LOD（`--lods 2` 只覆盖 `flower_placeholder_lod2.glb` 与 `validation.json`
里的 `lods.2` 条目，其它档的既有统计原样保留）：

```powershell
& "D:\apps\Blender Foundation\Blender 5.3\blender.exe" --background --factory-startup `
  --python "tools\blender\gen_flower.py" -- --lods 2
```

带日志留证（`cmd` 重定向可避免 PowerShell 把 stderr 包装成错误记录）：

```powershell
cmd /c "`"D:\apps\Blender Foundation\Blender 5.3\blender.exe`" --background --factory-startup --python `"tools\blender\gen_flower.py`" -- --lods 2 > `"docs\evidence\M0\blender\export_log.txt`" 2>&1"
```

脚本幂等：每次构建先 `read_factory_settings(use_empty=True)`，不依赖任何 `.blend`；
同一 LOD 重复生成字节一致（见 3.1）。
`export_log.txt` 是**本次 P2-1 修复的 LOD2 单档重跑日志**（LOD0/1 未重建，见 3.1 的
哈希与全量复推校验）；结构化结果见 `validation.json`。

## 2. 产物

| 路径 | 说明 |
|---|---|
| `tools/blender/gen_flower.py` | 生成 / 导出 / 校验 / 渲染脚本（单文件） |
| `tools/blender/README.md` | 命令与注意事项 |
| `entry/src/main/resources/rawfile/models/flower_placeholder_lod0.glb` | 高 LOD |
| `entry/src/main/resources/rawfile/models/flower_placeholder_lod1.glb` | 中 LOD |
| `entry/src/main/resources/rawfile/models/flower_placeholder_lod2.glb` | 低 LOD |
| `docs/evidence/M0/blender/flower_placeholder_lod{0,1,2}.png` | 512×512 终态预览（EEVEE） |
| `docs/evidence/M0/blender/flower_placeholder_grow_f{024,048,072}.png` | 生长过程（第 24/48/72 帧） |
| `docs/evidence/M0/blender/validation.json` | 三档 LOD 的完整校验数据（含 `budget_tris` / `tris_within_budget`） |
| `docs/evidence/M0/blender/export_log.txt` | 本次 LOD2 重跑完整日志（P2-1 修复） |

## 3. LOD 统计（脚本重新导入 GLB 后实测）

| LOD | 三角面 | 预算 | 文件大小 | clip 名 | 时长 | 通道数 |
|---|---|---|---|---|---|---|
| 0（高） | **244** | ≤ 300 | 57,884 B（≈56.5 KB） | `grow` | **4.000 s** | 34 |
| 1（中） | **140** | ≤ 150 | 55,636 B（≈54.3 KB） | `grow` | **4.000 s** | 34 |
| 2（低） | **54** | ≤ 60 | 54,064 B（≈52.8 KB） | `grow` | **4.000 s** | 34 |

三角面来自两条独立路径，结果一致：

- GLB JSON 索引数 / 3；
- Blender 重新导入后 `mesh.loop_triangles` 求和。

分部件三角面（重新导入实测）：

| 部件 | LOD0 | LOD1 | LOD2 |
|---|---|---|---|
| stem（锥形管） | 80 | 36 | 16 |
| leaf_01 / leaf_02 | 16 + 16 | 8 + 8 | 2 + 2 |
| petal_01…08 | 12 × 8 | 8 × 8 | 2 × 8 |
| center（花心穹顶） | 36 | 24 | 18 |
| **合计** | **244** | **140** | **54** |

### 3.1 P2-1 修复记录（LOD2 68 → 54 tris）

- **问题**：评审 P2-1 —— LOD2 实测 68 tris，超过低模预算 ≤ 60。
- **成因**：旧参数 `stem_sides=5, stem_segments=3`（30 tris）+ `center_sides=6`
  （18 tris）+ 8 花瓣 × 2 + 2 叶 × 2 = 68。花瓣 / 叶片已到参数化曲面的下限
  （`nx=1, ny=2` 时每片只剩「基部 1 扇 + 尖端 1 扇」= 2 tri），超预算只能来自茎与花心。
- **改法**（只动 `LOD_SPECS[2]`，LOD0/1 参数未改）：茎 `5 边 × 3 段` →
  `4 边 × 2 段`（30 → 16 tris），花心保持 `6 边` 穹顶（花面焦点，视觉优先）。
  现构成：16（茎）+ 4（叶）+ 16（花瓣）+ 18（花心）= **54**，余量 6。
  茎直径仅约 1.7 cm（512×512 预览里约 10 px 宽），少 1 边 / 1 段在轮廓上不可辨。
- **门禁**：`gen_flower.py` 新增 `BUDGET_TRIS = {0: 300, 1: 150, 2: 60}`，运行结束时把
  `budget_tris` / `tris_within_budget` 写进 `validation.json` 并在超预算时打印
  `BUDGET EXCEEDED`。先用旧参数跑一遍确认门禁确实报红：
  `[lod 2] BUDGET EXCEEDED: tris=68 > 60`（输出到临时目录，未改仓库文件）。
- **修复后**（本次运行 stdout，见 `export_log.txt`）：

  ```text
  [export] ...\flower_placeholder_lod2.glb (54064 bytes)
  [lod 2] tris(json)=54 tris(reimport)=54 bytes=54064 clip=grow duration=4.000s
  [lod 2] reimport actions=[('grow', 4.0)] nodes=13 extensions=[]
  ```

- **LOD0 / LOD1 未受影响**：两文件 SHA256 与修复前完全一致
  （`lod0 D1D63012…C9CC43`、`lod1 C2F7907A…63EF0A54`），文件大小仍为 57,884 B / 55,636 B，
  预算 244 ≤ 300、140 ≤ 150。
- **可复现性**：另在临时目录跑全量 `--lods 0,1,2 --skip-render`，三档 GLB 的 SHA256 与仓库
  内文件逐一相同（含新的 `lod2 0B91C517…D9154106`），说明同一参数重复生成字节一致。

## 4. 节点 / 材质 / 动画

**节点层级**（三档一致，13 个节点，`flower` 为空物体根，原点在盆底中心，Y-up 导出）：

```text
flower
├── stem
├── leaf_01
├── leaf_02
├── petal_01 … petal_08
└── center
```

**材质**（4 个，全部 Principled BSDF + Emission，`doubleSided=true`，无扩展）：

| 材质 | emissiveFactor | 用途 |
|---|---|---|
| `mat_placeholder_petal` | 0.5225 / 0.1980 / 0.3190 | 花瓣（假辉光） |
| `mat_placeholder_center` | 0.6500 / 0.4030 / 0.1170 | 花心 |
| `mat_placeholder_stem` | 0.0270 / 0.0510 / 0.0330 | 茎 |
| `mat_placeholder_leaf` | 0.0180 / 0.0360 / 0.0240 | 叶 |

Emission Strength ≤ 1.0，因此 `extensionsUsed = []`：**无** Draco、KTX2、Basis、
`KHR_materials_emissive_strength`。无贴图、无 UV 依赖。

**动画**：单个 clip `grow`，24fps × 96 帧 = **4.000 s**（符合 3000–5000ms 且不可跳过）。

| 阶段 | 帧区间 | 表现 |
|---|---|---|
| 种子 | 0–10 | 整体缩放 0.02 → 0.09，茎仅 10% 高 |
| 发芽 | 10–32 | 茎纵向缩放 0.28 → 0.80，整体 0.09 → 0.58 |
| 长叶 | 10–42 / 16–48 | 两片叶 0 → 1 先后舒展，并随茎升高 |
| 花苞 | 24–58 | 花心鼓起，花瓣闭合（倾角 1.30 rad ≈ 74°） |
| 绽放 | 54–82 | 花瓣张开到 0.45 rad ≈ 26°，逐片错开 |

实现要点：花瓣 / 花心 / 叶片的高度按茎的缩放同步位移，避免茎抽长时花苞悬空。

## 5. 预览图

- `flower_placeholder_lod0.png` 终态（第 96 帧），LOD0
- `flower_placeholder_lod1.png` / `flower_placeholder_lod2.png` 同机位对比轮廓
- `flower_placeholder_grow_f024.png`（发芽）/ `f048`（花苞）/ `f072`（半开）

渲染：EEVEE，512×512，`taa_render_samples=48`，色彩管理 AgX（`AgX - Medium High
Contrast` look），3 盏面光 + 渐变世界 + 承接软阴影的预览地面（地面 / 灯光只在预览场景，
不写入 GLB）。后台 EEVEE 渲染在本机可用，无需回退 Workbench。

## 6. Blender 5.3 API 注意点

1. `RenderSettings.engine` 的动态枚举只列出 `BLENDER_EEVEE`；`BLENDER_EEVEE_NEXT`
   已不存在。`BLENDER_WORKBENCH` / `CYCLES` 可赋值但不出现在枚举里。
2. Principled BSDF 输入名是 `Emission Color` / `Emission Strength`。
3. 5.x 引入**分槽 Action**（`action.slots`）：让 13 个节点共享同一个名为 `grow` 的
   Action 再 `keyframe_insert`，导出 `export_animation_mode='ACTIONS'` 才合并成**一个**
   glTF animation；各自建 Action 会得到多个 clip（名称还会被加 `.001` 后缀）。
4. `export_scene.gltf` 的 `export_format` RNA `enum_items` 为空（无法枚举校验），
   但传 `'GLB'` 有效。
5. 时长可控组合：`export_anim_slide_to_zero=True` + `export_force_sampling=True` +
   `export_optimize_animation_size=False`。开启优化会裁掉尾部保持帧，时长可能 < 4.0s。
6. `export_draco_mesh_compression_enable=False` 显式关闭；本版本另有
   `export_use_ktx_compression`（默认 False）、`export_image_format` 枚举只有
   `AUTO/JPEG/WEBP/NONE`（PNG 走 `AUTO` 默认，本资产无贴图）。
7. `Material.use_nodes` 已标记 Blender 6.0 移除的 DeprecationWarning，仍可用。

## 7. 未解决问题 / 待验证

1. **运行时未验证**：ArkGraphics3D 对 GLB 的加载、双面材质（`doubleSided`）、
   节点变换动画、逐帧采样通道的支持矩阵未测，需 G2 探针确认（本项只到「资产可导出
   且可被 Blender 无差别重新导入」）。
2. **花瓣是单层面片**：依赖 `doubleSided`；若 ArkGraphics3D 不渲染背面，需要改双面
   几何（三角面翻倍）或改用 `alpha clip` 面片。
3. **无 UV / 无贴图**：当前是纯色 + emission 占位；正式品种需按管线文档补 UV、烘焙
   AO 与图集。假辉光 billboard 尚未包含（按文档应由运行时控制）。
4. **`idle` / `withered` 未实现**：本次范围仅 `grow`。
5. **仅为模拟器/视觉方向证据**：本报告不含应用内性能数据，三角面预算也只覆盖单花；
   365 朵克隆的帧时长 / 内存待 M0-A2 采集。
6. **GLB 体积**约 52.8–56.5 KB，主要由逐帧采样动画通道占（13 节点 × T/R/S × 96 帧）。
   若体积成为问题，可在 M0 验证后开启 `export_optimize_animation_size` 或降低采样率，
   但必须重新确认时长仍 ≥ 3000ms。
