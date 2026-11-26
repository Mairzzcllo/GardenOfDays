# 花园场景资产（M5）：雏菊 + 环境场景包 生成与校验记录

> 日期：2026-11-24
> 基准场景：`E:\AI\mcp\blender\output\temp.blend`（BlenderKit「Blue Petal Flower」+「Garden Grass Free」）
> 环境：Blender 5.3.0（Windows，`--background --factory-startup`）、mcp-for-blender 2.3.0、HarmonyOS 工程 `E:\code\huawei\GardenOfDays`
> 规范：`docs/渲染与美术管线.md` v1.1 §12、`docs/M3-花园与生长接口.md` v1.3 §9
> 结论：**资产可导出、可独立校验、已接线并通过 Vitest 380 用例与 HAP 构建**；模拟器/真机加载与观感**未验证**。

## 1. 基准与做法

- `temp.blend` 只有两件参考：3 株白蓝雏菊（3132 tris 一整块网格，含花瓣+曲茎，无独立茎/叶节点）与一片 GN 草皮（草叶单株 11–34 tris，整簇 3k–26k tris）。
- **不做直接减面**：实测 Collapse 到 300 tris 时花瓣全部消失，只剩茎（见 §6）。改为按基准外观**重建低模**：
  - 花朵：8 个 petal 节点（每节点 2 片花瓣网格，LOD2 收为 1 片）+ 茎 + 2 叶 + 花心 + glow（14 节点）。
  - 环境：草叶重建成草簇、草地/土床/木牌/石头/远山按花园布局重建。
- 贴图：脚本生成 512 图集，不导出 BlenderKit 1K 贴图；几何全部由 `tools/blender/gen_garden_assets.py` 生成。
- 许可：基准素材为 BlenderKit Royalty Free；发布前仍需复核署名/条款（本次未把原始几何或贴图带入产物）。

## 2. 产物

### 2.1 花朵（`models/`）

| 文件族 | LOD | 三角面 | 节点 | clip |
|---|---|---|---|---|
| `flower_daisy_c{0,1,2}_lod{0,1,2}.glb` | 0/1/2 | 270/142/56 | 14 | grow 4.0s · idle 3.0s · withered 1.0s |
| `flower_daisy_withered_lod{0,1,2}.glb` | 0/1/2 | 270/142/56 | 14 | 同上 |
| LOD0 体积 | — | 270372 B（c0/c1/c2）· 272180 B（withered） | | |

- 3 色：c0 白蓝（基准）、c1 粉、c2 紫；枯萎为低饱和灰褐 + 曲茎下垂（几何烘焙）。
- 材质：`mat_daisy_<variant>_<petal|center|stem|leaf>` + `mat_daisy_glow`（BLEND、alpha 0.16、运行时仍 `GLOW_ENABLED=false`）。
- 花高 0.38m、Y-up、花面朝 -Z、根原点在花盆底部中心。

### 2.2 环境（`models/env/`）

| part | 节点 | 三角面 0/1/2 | LOD0 体积 | 说明 |
|---|---|---|---|---|
| `garden_lawn` | 1 | 70/24/4 | 222940 B | 2.30×2.75m 草地瓦片，按块 Z 缩放 |
| `garden_bed` | 1 | 100/60/40 | 220568 B | 1.84×2.75m 土床，土面 y=0 |
| `garden_tuft` | 1 | 60/28/10 | 221040 B | 草簇（10/7/5 片叶） |
| `garden_stone` | 1 | 64/48/32 | 219712 B | 2 块石头合并 |
| `garden_marker` | 1 | 26/26/26 | 219860 B | 木牌 + emissive 光带（无文字） |
| `garden_ridge` | 1 | 48 | 3312 B | 60m 远山剪影（单 LOD、无贴图） |

- 贴图：`textures/flower_daisy_atlas.png`（164391 B，4 色花瓣 + 心/叶/茎/glow）、`textures/garden_atlas.png`（216616 B，草/土/木/石）。
- 环境 GLB 体积偏大是因为每个 GLB 内嵌完整 512 图集；如需压缩，可改共享外链贴图或拆分小图集（未做，避免引入未验证的 gltf+textures 加载路径）。

## 3. 校验

| 项 | 结果 | 证据 |
|---|---|---|
| 生成脚本内校验（`validation.json`） | **28/28 ok**，无预算/扩展/节点异常 | `docs/evidence/M5/env/validation.json` |
| 独立解析器（`verify_env_glb.py`） | **ALL PASS：30 文件**（28 GLB + 2 图集） | `docs/evidence/M5/env/verify_report.json` |
| 节点/材质/clip | 花 14 节点、三 clip 时长合规；环境 1 节点、无 clip | 同上 |
| 扩展 | 全部 `extensionsUsed=[]`，无 Draco/KTX2/Basis | 同上 |
| 视觉 | 4 变体 ×3 阶段 + 6 环境件 + 整园/近景合成 | `docs/evidence/M5/env/*.png` |

独立校验命令：

```powershell
python tools\blender\verify_env_glb.py   # 退出码 0
```

## 4. 接线

- `three/GardenEnvCatalog.ts`：part → `models/env/garden_<part>_lod<n>.glb` + 三角面元数据。
- `three/pure/envLayout.ts`：月块 → 瓦片中心/深度/缩放、确定性草石偏移、4.2/6.0m 环境 LOD、省电可见性、远山位置。
- `three/ArkGarden3D.ets`：
  - `SLOT_CAP 28 → 24`，`GROW_ASSET_FILE → flower_daisy_c0_lod0.glb`，`FLOWER_TRIS = [270,142,56]`；
  - 启动后异步加载环境模板（6 个 LOD0），按可见月块克隆 草地/土床/2 草簇/石/木牌 + 远山 1；
  - `setQuality(powerSave)`：隐藏装饰与远山，草地/土床用 LOD2；
  - 环境失败只记 `garden-env-load-failed`，不阻塞花朵；
  - `stats()` 增加 `envNodes/envTris`。
- `three/FlowerVisualCatalog.ts`：3 色/枯萎改指向 `flower_daisy_*`，材质键 `mat_daisy_c<0|1|2>` / `mat_daisy_withered`。`three/FlowerPose.ets` 姿态表按雏菊 grow 首/末帧重新采样（否则克隆花会被旧的占位姿态覆盖）。
- 预算算术：24 花 ×14=336 节点；环境可见 19（3 块 ×6 + 远山）；环境模板 6；总节点约 365–380；三角面 24×270=6480 + 环境 ≈1.2k。

## 5. 测试与构建

```powershell
npm test        # 23 文件 / 380 用例 全绿（新增 envCatalog 5 + envLayout 7）
hvigorw clean && hvigorw --mode module -p product=default -p module=entry@default assembleHap
# BUILD SUCCESSFUL（仅既有 shell 警告）；HAP 13.2MB，rawfile 内 28 个新 GLB + 2 张图集已打包
```

## 6. MCP 使用与迭代记录

- `mcp-for-blender 2.3.0` 通过 stdio 驱接 Blender 5.3：`get_scene_info`（28 对象审计）、`look`（多角度审图）、`execute_blender_code`（提取 UV/材质/bbox、试减面、检查动画）。
- 关键实测：
  1. 基准花瓣是独立卡片，Collapse 减面到 300/150/58 tris 后**花瓣全部消失**，因此改为重建。
  2. 图集写入顺序：先 `image.pixels.foreach_set()` 再设 `colorspace_settings` 会把像素清空（黑图），必须先把 colorspace 设为 sRGB 再写像素。
  3. 花瓣/草地初始过深、花头像花苞：调整 `petal_open_tilt 0.88→0.20`、`rise/droop`、`STEM_HEIGHT 0.34→0.38` 后读作雏菊。
- **MCP 会话内跑整批生成会把 GUI Blender 打断**（`read_factory_settings` 后 addon socket 断开，Blender 重启为 unsaved），因此最终量产用同一脚本的 headless 通道：
  ```powershell
  & "D:\apps\Blender Foundation\Blender 5.3\blender.exe" --background --factory-startup `
    --python "tools\blender\gen_garden_assets.py" -- --parts all --lods 0,1,2
  ```
  退出码 0，产物与校验一致；MCP 继续作为审图/检查通道。

## 7. 未验证 / 待办

1. **模拟器/真机加载**：`Scene.load` 新雏菊 GLB（含 3 clip + 图集）、环境模板克隆、`envNodes/envTris` 实测未跑；节点数按算式推算，需 M5 采集复核。
2. **glow**：仍 `GLOW_ENABLED=false`；BLEND alpha 在模拟器不生效的结论沿用 M3。
3. **环境重建频率**：`rebuildSlots` 在手势停止 320ms 后重建环境节点；每块 6 节点，真机帧时长待测。
4. **贴图体积**：环境 GLB 内嵌 512 图集，28 个文件合计约 7MB；若需瘦身再评估共享外链贴图。
5. **许可**：BlenderKit 素材仅作参考；发布前完成署名/条款复核。
6. **图鉴 12 品种**：仍共用雏菊视觉，独立品种美术未做（原 M4 待办不变）。
