# tools/blender — 占位花生成（M0-G5）

程序化生成「日历花园」占位花：低模茎 / 2 片叶 / 8 片花瓣 / 花心，带 4.0s `grow`
动画，导出三档 LOD 的 GLB 到 `entry/src/main/resources/rawfile/models/`，并用
EEVEE 渲染 512×512 预览图到 `docs/evidence/M0/blender/`。

- 全部素材由脚本生成，无外部贴图、无来源不明资产。
- 导出为 GLB，显式关闭 Draco / KTX2 / Basis，不使用任何材质扩展。
- 脚本幂等：每次构建都 `read_factory_settings(use_empty=True)`，不依赖 `.blend`。

## 环境

| 项 | 值 |
|---|---|
| Blender | 5.3.0（`D:\apps\Blender Foundation\Blender 5.3\blender.exe`） |
| 运行方式 | `--background --factory-startup --python`（不加载 GUI 插件） |
| 输出 | `flower_placeholder_lod{0,1,2}.glb` |

## 命令

在仓库根 `E:\code\huawei\GardenOfDays` 执行。

生成 + 导出 + 重新导入校验 + 预览图（完整流程，约 10s）：

```powershell
& "D:\apps\Blender Foundation\Blender 5.3\blender.exe" --background --factory-startup `
  --python "tools\blender\gen_flower.py" -- --lods 0,1,2
```

只重建单个 LOD（迭代时更快）：

```powershell
& "D:\apps\Blender Foundation\Blender 5.3\blender.exe" --background --factory-startup `
  --python "tools\blender\gen_flower.py" -- --lods 0
```

跳过渲染（只导出 + 校验，用于 CI 式快速回归）：

```powershell
& "D:\apps\Blender Foundation\Blender 5.3\blender.exe" --background --factory-startup `
  --python "tools\blender\gen_flower.py" -- --lods 0,1,2 --skip-render
```

保存完整日志（证据）：

```powershell
& "D:\apps\Blender Foundation\Blender 5.3\blender.exe" --background --factory-startup `
  --python "tools\blender\gen_flower.py" -- --lods 0,1,2 2>&1 |
  Tee-Object -FilePath "docs\evidence\M0\blender\export_log.txt"
```

### 参数

| 参数 | 说明 |
|---|---|
| `--lods 0,1,2` | 要生成的 LOD，默认全部 |
| `--variants base\|colors\|withered\|all` | 生成范围：M0 基线 / 3 色变体 / 枯萎 / 全部（默认 `base`） |
| `--skip-render` | 跳过 EEVEE 预览图 |
| `--out-models DIR` | 覆盖 GLB 输出目录 |
| `--out-evidence DIR` | 覆盖预览图 / 报告目录 |

## 校验方式

导出后脚本会在**空场景中重新导入导出的 GLB**，独立统计：

- 三角面数（`loop_triangles`，与 GLB 索引数交叉核对）；
- 动画 clip 名、帧范围、时长；
- 节点层级与材质（`doubleSided` / `emissiveFactor`）；
- `extensionsUsed` 必须为空（证明没有 Draco / KTX2 / emissive 扩展）。

结果同时打印到 stdout 并写入 `docs/evidence/M0/blender/validation.json`（只重建部分
LOD 时会保留其它 LOD 的既有统计，只覆盖本次重建的条目）。

## 产物

```text
entry/src/main/resources/rawfile/models/
  flower_placeholder_lod0.glb            # M0 基线 244/140/54 tris
  flower_placeholder_c{0,1,2}_lod{0,1,2}.glb   # 3 色变体 246/142/56 tris（含 glow 2 面）
  flower_placeholder_withered_lod{0,1,2}.glb   # 枯萎烘焙资产 246/142/56 tris
docs/evidence/M0/blender/
  flower_placeholder_lod{0,1,2}.png    # 512×512 终态预览
  flower_placeholder_grow_f{024,048,072}.png  # 生长过程
  validation.json  export_log.txt  report.md
docs/evidence/M3/blender/
  flower_placeholder_c{0,1,2}_{lod0,idle,withered}.png
  flower_placeholder_withered_{lod0,idle,withered}.png
  validation.json  verify_report.json  verify_glb.py  export_log.txt  report.md
```

节点层级（三档一致）：

```text
flower                     # 根节点（空物体），原点在花盆底部中心
├── stem                   # 锥形管
├── leaf_01 / leaf_02      # 参数化叶片
├── petal_01 … petal_08    # 花瓣（正面朝 -Z）
├── center                 # 花心穹顶
└── glow                   # 假辉光面片（2 tri；运行时默认隐藏）
```

## Blender 5.3 注意点（踩过的坑）

1. **渲染引擎枚举**：`RenderSettings.engine` 在本机只列出 `BLENDER_EEVEE`
   （5.x 已无 `BLENDER_EEVEE_NEXT`）；`BLENDER_WORKBENCH` / `CYCLES` 可直接赋值
   但不一定出现在枚举里。脚本用 EEVEE，异常时回退 Workbench。
2. **Principled 输入名**：`Emission Color` / `Emission Strength`（不是 4.0 之前的
   `Emission`）。强度 > 1.0 会触发 `KHR_materials_emissive_strength` 扩展，因此保持
   ≤ 1.0。
3. **分槽 Action（5.x 新模型）**：`action.slots` 按 object 分槽。想让所有节点共享
   一个名为 `grow` 的 clip，做法是给每个对象绑定**同一个** Action 再 `keyframe_insert`，
   Blender 会自动建槽；导出 `export_animation_mode='ACTIONS'` 时按 Action 名合并成
   单个 glTF animation。若各自新建 Action，会得到多个 clip。
4. **`export_format` 的 RNA 枚举为空**：`get_rna_type().properties["export_format"]`
   的 `enum_items` 查不到 `GLB`，但传 `'GLB'` 有效（导出正常）。
5. **时长对齐**：`export_anim_slide_to_zero=True` + `export_force_sampling=True`
   + `export_optimize_animation_size=False`，关键帧落在 0…96，导出后 accessor
   `max=4.0s` 精确可控；打开优化会裁掉尾部保持帧，时长可能变短。
6. **`Material.use_nodes`** 在 5.3 已标记 Blender 6.0 移除的 DeprecationWarning，
   仍可安全使用。
7. **EEVEE 后台渲染**可用（本机 Windows 无需 GUI），`scene.eevee.taa_render_samples`
   依然存在。

## 已知限制（占位资产）

- 无 UV / 无贴图：全靠纯色 + emission 假辉光；正式品种需要按管线文档补 UV 与图集。
- M3 变体资产包含 `grow` / `idle` / `withered` 三个 clip；`idle` 与 `withered` clip 尚未在运行时播放
  （克隆槽位不暴露动画目标；枯萎使用独立烘焙资产）。
- `glow` 面片为 BLEND + doubleSided + emissive；模拟器实测 alpha 未生效（显示不透明方块），
  运行时 `GLOW_ENABLED=false` 默认关闭，待真机/混合能力验证。
- 花瓣为单层面片，依赖材质 `doubleSided`；运行时需确认 ArkGraphics3D 的双面支持。
- 变体 GLB 体积约 100KB（14 节点 × T/R/S × 多 clip 采样）；加载一次后克隆复用，不随花数量线性增长。


## 花园场景资产（M5，temp.blend 重建）

脚本：`gen_garden_assets.py`（花朵 3 色 ×3 LOD + 枯萎；环境 草地/土床/草簇/石/木牌/远山；512 图集）。

```powershell
# 全量（花朵 12 个 GLB + 环境 16 个 GLB + 预览 + 图集）
& "D:\apps\Blender Foundation\Blender 5.3\blender.exe" --background --factory-startup `
  --python "tools\blender\gen_garden_assets.py" -- --parts all --lods 0,1,2

# 只重建花朵 / 只重建环境 / 跳过渲染
& "...\blender.exe" --background --factory-startup --python "tools\blender\gen_garden_assets.py" -- --parts flower --lods 0
& "...\blender.exe" --background --factory-startup --python "tools\blender\gen_garden_assets.py" -- --parts lawn,bed,tuft --lods 0,1
& "...\blender.exe" --background --factory-startup --python "tools\blender\gen_garden_assets.py" -- --parts all --skip-render
```

独立校验（不经过 Blender）：

```powershell
python tools\blender\verify_env_glb.py
```

月度岛屿 Mint Sunshine 调色（只改材质 factor，保留 152 节点/57 网格/31 槽）：

```powershell
python tools\blender\retint_monthly_garden.py
```

花园云海背景预补偿（抵消相机 ACES；源 `base/media/god_cloud_bg.png`）：

```powershell
python tools\blender\compensate_sky.py
```

产物：

```text
entry/src/main/resources/rawfile/
  models/flower_daisy_c{0,1,2}_lod{0,1,2}.glb
  models/flower_daisy_withered_lod{0,1,2}.glb
  models/env/garden_{lawn,bed,tuft,stone,marker}_lod{0,1,2}.glb
  models/env/garden_ridge_lod0.glb
  textures/flower_daisy_atlas.png  textures/garden_atlas.png
docs/evidence/M5/env/（validation.json / verify_report.json / 预览图 / report.md）
```

约束：花朵 14 节点、270/142/56 tris、grow 4.0s / idle 3.0s / withered 1.0s；环境 1 节点、无 clip；
只用 Principled + 单张图集，`extensionsUsed=[]`。M0/M3 的 `flower_placeholder_*` 文件保持不动。