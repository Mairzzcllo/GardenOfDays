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
  flower_placeholder_lod0.glb   # 244 tris
  flower_placeholder_lod1.glb   # 140 tris
  flower_placeholder_lod2.glb   #  54 tris
docs/evidence/M0/blender/
  flower_placeholder_lod{0,1,2}.png    # 512×512 终态预览
  flower_placeholder_grow_f{024,048,072}.png  # 生长过程
  validation.json  export_log.txt  report.md
```

节点层级（三档一致）：

```text
flower                     # 根节点（空物体），原点在花盆底部中心
├── stem                   # 锥形管
├── leaf_01 / leaf_02      # 参数化叶片
├── petal_01 … petal_08    # 8 片花瓣（正面朝 -Z）
└── center                 # 花心穹顶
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
- 只有 `grow`；`idle` / `withered` 未实现（V1 需要时再补）。
- 花瓣为单层面片，依赖材质 `doubleSided`；运行时需确认 ArkGraphics3D 的双面支持。
- GLB 体积约 55KB，主要由逐帧采样的动画通道占（13 节点 × T/R/S × 96 帧）；
  单个资产加载一次后克隆复用，不随花数量线性增长。
