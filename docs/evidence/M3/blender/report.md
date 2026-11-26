# M3 占位花美术：3 色变体 + 枯萎变体 + 假辉光 — 生成与校验记录

> 任务：M3 决议「1 种花 + `idle`/`withered` + 3 色材质变体 + 假辉光」（`docs/M3-花园与生长接口.md` §2）
> 上位规范：`docs/渲染与美术管线.md` §4–§6、§9 预算（`docs/M3-花园与生长接口.md` §9）
> 日期：2026-11-16
> 环境：Blender 5.3.0（Windows，`--background --factory-startup`，本机 CLI）
> **范围：资产可导出、可被 Blender 无差别重新导入、结构/面数/时长可机检。未在模拟器/真机加载。**

## 1. 复现命令

仓库根 `E:\code\huawei\GardenOfDays` 执行。

### 1.1 全量（3 色变体 + 枯萎变体 + M0 基线，含预览渲染，约 3 分钟）

```powershell
& "D:\apps\Blender Foundation\Blender 5.3\blender.exe" --background --factory-startup `
  --python "tools\blender\gen_flower.py" -- --lods 0,1,2 --variants all
```

带日志留证（`cmd` 重定向，避免 PowerShell 把 stderr 包装成错误记录）：

```powershell
cmd /c "`"D:\apps\Blender Foundation\Blender 5.3\blender.exe`" --background --factory-startup --python `"tools\blender\gen_flower.py`" -- --lods 0,1,2 --variants all > `"docs\evidence\M3\blender\export_log.txt`" 2>&1"
```

### 1.2 只跑 M3 变体（跳过 M0 基线，CI 式，无渲染）

```powershell
& "D:\apps\Blender Foundation\Blender 5.3\blender.exe" --background --factory-startup `
  --python "tools\blender\gen_flower.py" -- --lods 0,1,2 --variants colors,withered --skip-render
```

### 1.3 独立校验（不经过 Blender，直接解析 GLB，退出码 0/1）

```powershell
python docs\evidence\M3\blender\verify_glb.py
```

### 1.4 参数

| 参数 | 说明 |
|---|---|
| `--lods 0,1,2` | 要生成的 LOD（默认全部） |
| `--variants base` | **默认**：只生成 M0 原有 3 个文件（字节级不变，见 §7） |
| `--variants c0,c1,c2` | 只生成 3 色变体（9 个文件） |
| `--variants colors` | `c0,c1,c2` 的简写 |
| `--variants withered` | 只生成枯萎变体（3 个文件） |
| `--variants all` | `base,c0,c1,c2,withered` |
| `--skip-render` | 跳过 EEVEE 预览图（校验优先） |
| `--out-models DIR` | 覆盖 GLB 输出目录 |
| `--out-evidence DIR` | 覆盖预览图 / `validation.json` 目录（默认 `base` 写 `docs/evidence/M0/blender`，含变体时写 `docs/evidence/M3/blender`） |

脚本幂等：每次构建先 `read_factory_settings(use_empty=True)`；同一参数重复生成字节一致（见 §8）。

## 2. 产物清单

新增 12 个 GLB（`entry/src/main/resources/rawfile/models/`）；M0 的 3 个文件重跑后哈希不变。

| 文件 | 大小 | SHA256 |
|---|---|---|
| `flower_placeholder_c0_lod0.glb` | 101,608 B | `DE4FE0CB9851662C11022F96FAB6700DD26D128927491064F18360B371B627FF` |
| `flower_placeholder_c0_lod1.glb` | 99,356 B | `93463B4C5B2F19FEC15E2566642C1EA0BAC671FC227881C70FAB5FC425BC4D87` |
| `flower_placeholder_c0_lod2.glb` | 97,788 B | `0D6F5E82CBD690EB26F84AF2FFD8BE7381C02135AFAF5BAF243842505E16F75B` |
| `flower_placeholder_c1_lod0.glb` | 101,608 B | `721E3A8AF6E8AE093CAC917C77B640DDED007E4CD4879D327B14FF9BB34BE338` |
| `flower_placeholder_c1_lod1.glb` | 99,356 B | `71D8590C9A4941EEA3A5FF97F14DB1B0CCD18C5276DD15A803F501B40E484407` |
| `flower_placeholder_c1_lod2.glb` | 97,788 B | `78A67D7F3DB3D7678FAA30F48FEF1D7F9E478A379054CCF7770436FE1EF8BFAC` |
| `flower_placeholder_c2_lod0.glb` | 101,592 B | `66F980C628EAB416933DA028A27279E9A736ACC106975A5B0D8D6F98A35096C8` |
| `flower_placeholder_c2_lod1.glb` | 99,336 B | `1E2998D5BCA6152463F5AC955669234AE2D00F15A7FE7591E1F752F715209BAC` |
| `flower_placeholder_c2_lod2.glb` | 97,772 B | `0030B7403638E38D352140FA2419D1C8880972E4D2C0E539A4CCA1B9F1B5752F` |
| `flower_placeholder_withered_lod0.glb` | 103,456 B | `ABB3EA75744D2B92315E375CFB3DD95EB361D3AA1B7C830563F4D7B690BA6CE2` |
| `flower_placeholder_withered_lod1.glb` | 101,192 B | `D80B6BA432F0A3370C3C7E3FE9D975F806F37FE1F757EF8DB95CA2C8E31CA134` |
| `flower_placeholder_withered_lod2.glb` | 99,636 B | `85A1CD184D17A51295F149A4A9C1C864E76149E7BCEABD293E159C045E790C4C` |
| `flower_placeholder_lod0.glb`（M0，未变） | 57,884 B | `D1D630127E3C0710ABE437EC5B8D679C31B94EBAA2927865654A69E1A5C9CC43` |
| `flower_placeholder_lod1.glb`（M0，未变） | 55,636 B | `C2F7907A71FB71FB22C76B1276122375AF8D3D565C803D0AB2267EC463EF0A54` |
| `flower_placeholder_lod2.glb`（M0，未变） | 54,064 B | `0B91C51793EBF0677AA5039975B29FA5D5388AFD92C5AD3C52FF2415D9154106` |

证据文件（`docs/evidence/M3/blender/`）：

| 路径 | 说明 |
|---|---|
| `validation.json` | 15 个文件的三角面 / clip / 材质 / SHA256 / 预算判定（脚本重导入后实测） |
| `verify_report.json` | 独立解析器的结果（节点、材质、扩展、时长、idle 首尾闭环） |
| `verify_glb.py` | 独立校验脚本（纯 Python，不经 Blender） |
| `export_log.txt` | 本次全量运行日志（808 行） |
| `flower_placeholder_{c0,c1,c2,withered}_lod0.png` | LOD0 grow 收尾（绽放）512×512 EEVEE |
| `flower_placeholder_{c0,c1,c2,withered}_idle.png` | LOD0 idle 第 36 帧 |
| `flower_placeholder_{c0,c1,c2,withered}_withered.png` | LOD0 withered 收尾（第 24 帧） |
| `flower_placeholder_lod{0,1,2}.png`、`flower_placeholder_grow_f{024,048,072}.png` | M0 基线预览（`--variants all` 重跑，与 M0 证据同机位） |

> **体积**：变体因含 3 个 clip（逐帧采样）从 55 KB 增至 ~97–101 KB/档；单资产只加载一次后克隆，
> 不随花数量线性增长。若体积成为问题，可开启 `export_optimize_animation_size`（须重新确认
> `grow` 仍 ≥ 3000ms）或降低 `idle` 采样率。

## 3. 三角面与预算

预算口径：`docs/渲染与美术管线.md` 4.2 / `M3` §9 —— LOD0 ≤300、LOD1 ≤150、LOD2 ≤60；
任务允许 +15%（含新增假辉光 2 面）。脚本同时记录严格值与容差值。

| 变体 | LOD | 三角面 | 严格预算 | +15% 容差 | 判定 |
|---|---|---|---|---|---|
| `c0` / `c1` / `c2` / `withered` | 0 | **246** | 300 | 345 | 严格通过（余量 54） |
| `c0` / `c1` / `c2` / `withered` | 1 | **142** | 150 | 172 | 严格通过（余量 8） |
| `c0` / `c1` / `c2` / `withered` | 2 | **56** | 60 | 69 | 严格通过（余量 4） |

与 M0 基线（244 / 140 / 54）相比只多 2 面，即 `glow` 面片；**未使用容差，无需减面**。
两条独立路径一致：GLB 索引数 / 3，与 Blender 重新导入后 `mesh.loop_triangles` 求和。

分部件三角面（重新导入实测，四个变体相同；枯萎变体只改曲线与姿态，不改拓扑）：

| 部件 | LOD0 | LOD1 | LOD2 |
|---|---|---|---|
| `stem`（锥形管） | 80 | 36 | 16 |
| `leaf_01` / `leaf_02` | 16 + 16 | 8 + 8 | 2 + 2 |
| `petal_01…08` | 12 × 8 | 8 × 8 | 2 × 8 |
| `center`（花心穹顶） | 36 | 24 | 18 |
| `glow`（假辉光 quad） | 2 | 2 | 2 |
| **合计** | **246** | **142** | **56** |

枯萎变体的茎用同一套参数（`sides × segments × 2`），只是环平面垂直于局部切线，
三角面数与直茎完全相同。

## 4. 节点、材质与假辉光

### 4.1 节点（14 个，`flower` 为空物体根，原点在盆底中心，Y-up 导出）

```text
flower
├── stem
├── leaf_01
├── leaf_02
├── petal_01 … petal_08
├── center
└── glow          # M3 新增：花心后方的假辉光面片（2 tri）
```

M0 基线仍为 13 个节点（无 `glow`）。`glow` 直接挂在 `flower` 下，位置 =
茎顶（枯萎变体为弯曲茎末端）+ `-Z 8mm`，不额外加 `head` 节点，以免再抬节点预算。

### 4.2 材质（每变体 5 个，全部 `doubleSided=true`，`extensionsUsed=[]`）

材质名按要求：`mat_placeholder_<variant>_petal/center/stem/leaf`，辉光统一
`mat_placeholder_glow`。emissiveFactor = Emission Color × Strength，强度 ≤1.0，
因此**没有** `KHR_materials_emissive_strength`；也无 Draco / KTX2 / Basis。

| 变体 | 材质 | alphaMode | baseColor | emissiveFactor |
|---|---|---|---|---|
| c0 | `mat_placeholder_c0_petal` | OPAQUE | 0.88 / 0.42 / 0.62 | 0.523 / 0.198 / 0.319 |
| c0 | `mat_placeholder_c0_center` | OPAQUE | 0.95 / 0.72 / 0.30 | 0.650 / 0.403 / 0.117 |
| c0 | `mat_placeholder_c0_stem` | OPAQUE | 0.32 / 0.56 / 0.36 | 0.027 / 0.051 / 0.033 |
| c0 | `mat_placeholder_c0_leaf` | OPAQUE | 0.26 / 0.52 / 0.34 | 0.018 / 0.036 / 0.024 |
| c1 | `mat_placeholder_c1_petal` | OPAQUE | 0.62 / 0.44 / 0.90 | 0.319 / 0.198 / 0.539 |
| c1 | `mat_placeholder_c1_center` | OPAQUE | 0.86 / 0.80 / 0.98 | 0.363 / 0.286 / 0.550 |
| c2 | `mat_placeholder_c2_petal` | OPAQUE | 0.44 / 0.68 / 0.92 | 0.165 / 0.341 / 0.550 |
| c2 | `mat_placeholder_c2_center` | OPAQUE | 0.82 / 0.93 / 1.00 | 0.286 / 0.440 / 0.550 |
| withered | `mat_placeholder_withered_petal` | OPAQUE | 0.36 / 0.26 / 0.30 | 0.028 / 0.018 / 0.022 |
| withered | `mat_placeholder_withered_center` | OPAQUE | 0.34 / 0.27 / 0.20 | 0.021 / 0.015 / 0.010 |
| withered | `mat_placeholder_withered_stem` | OPAQUE | 0.38 / 0.36 / 0.23 | 0.012 / 0.011 / 0.006 |
| withered | `mat_placeholder_withered_leaf` | OPAQUE | 0.32 / 0.33 / 0.20 | 0.009 / 0.009 / 0.005 |
| 全部变体 | `mat_placeholder_glow` | **BLEND** | 变体色 / **alpha 0.25** | c0 0.206/0.086/0.144 · c1 0.125/0.082/0.226 · c2 0.082/0.144/0.230 · withered 0.040/0.026/0.020 |

茎 / 叶三色变体共用同一组绿色数值（只是材质名带变体前缀），符合「茎叶保持绿色系」。

### 4.3 假辉光方案与限制

- 几何：单个正方形 `quad`（**2 tri**，`glow` 节点），半边长 0.065 m，位于花心平面后方
  `-Z 8mm`；花瓣静止半径约 0.10 m，因此方片四角基本被花瓣遮住，只在花心周围露出薄薄
  一层光晕（见 `*_lod0.png`）。
- 材质：`mat_placeholder_glow`，`alphaMode=BLEND`（`baseColorFactor.a=0.25`）、
  `doubleSided=true`、emissiveFactor 随变体。**没有贴图**，所以是硬边方片而不是真正的
  径向渐变；正式版应改用运行时 billboard + 辉光贴图（`docs/渲染与美术管线.md` §5）。
- 显隐：`grow` 在花瓣展开阶段（第 54→74 帧）把 `glow` 的 scale 从 0 拉到 1，`idle`
  做 ±6% 脉动，`withered` 从 0.35 收到 0。**枯萎变体的 `glow` 节点存在但动画全程 scale=0**
  （保留节点以便运行时按需点亮）。
- 限制（须运行时确认）：
  1. ArkGraphics3D 对 `alphaMode=BLEND` + 双面 + emissive 的组合未实测。若排序/透明度
     异常，退化为**不透明 emissive 小面片**（同一 `glow` 节点、同一 2 面），显隐完全交
     由 ArkTS 控制——几何与预算不变。
  2. 面片是水平放置的静态几何，不是 billboard；真机上若侧视穿帮，应由运行时把 `glow`
     转向相机（`docs/渲染与美术管线.md` §5 已约定 billboard 由运行时驱动）。
  3. 无贴图 ⇒ 方形轮廓可见；靠近看会看到「卡片」边缘。

## 5. 动画

24 fps；三个 clip 都是**节点变换**（位移 / 旋转 / 缩放），无约束、无驱动器、无物理、
无骨骼、无形变键。

| clip | 帧区间 | 时长 | 循环 | 通道数（变体） | 内容 |
|---|---|---|---|---|---|
| `grow` | 0–96 | **4.000 s** | 否 | 36（withered 37） | 种子 → 发芽（茎抽长）→ 长叶 → 花苞 → 绽放；节奏与 M0 一致 |
| `idle` | 0–72 | **3.000 s** | 是 | 22 | 整株缩放呼吸（1.0→1.012）、根节点 ±0.010 rad 摇摆、花心鼓起 3.5%、花瓣微张合、叶片轻摆、`glow` 脉动；**首尾关键帧一致，实测闭环误差 0.000000** |
| `withered` | 0–24 | **1.000 s** | 否 | 22 | 整株向侧倾倒（根节点旋转 0.20 rad；枯萎资产 0.04）、花瓣收拢下垂、叶片下垂、花心缩到 0.9、`glow` 熄灭 |

实现要点：

- **单个 clip = 单个 Action**：所有节点共享同名 Action（Blender 5.x 分槽 Action），
  ACTIONS 模式按 Action 名合并，因此 36 / 22 / 22 个通道合并成 1 个 glTF animation。
- **多 clip 必须走 NLA**：5.3 的 ACTIONS 模式只收集「对象当前 Action + NLA 轨道上的
  Action」。因此脚本把 3 个 Action 各压一条 NLA 轨道（`strip.action_slot` 按对象指定），
  导出前把当前 Action 置空；轨道 `track.mute=True` 防止三轨叠加影响场景求值，但
  `strip.mute` 保持 False 才会被导出器收集。实测得到恰好 3 个 clip，名称无 `.001` 后缀。
- **静止姿态**：导出前把场景停在 `grow` 第 96 帧，因此不播动画时的节点 TRS = 绽放姿态
  （与 M0 资产行为一致）；枯萎变体静态即为闭合下垂姿态。
- **`withered` 的倾倒只走根节点**：早期版本单独旋转 `stem`，花心/花瓣不跟随，渲染里出现
  茎与花头脱节（见 §9 迭代记录），已改为一律根节点旋转。

## 6. 校验方法与结果

两条独立路径，均 ALL PASS：

1. **脚本内**：导出后在空场景重新导入 GLB，统计 `loop_triangles`、层级、Action 名/帧范围；
   并与 GLB JSON 的索引数交叉核对。结果写 `validation.json`，每个文件都带
   `budget_tris` / `budget_tolerance_tris` / `tris_within_budget` / `clips.ok` 与 SHA256。
   `export_log.txt` 关键行示例：

   ```text
   [c1 lod 2] tris(json)=56 tris(reimport)=56 bytes=97788 glow=True budget=True
   [c1 lod 2] clips=[('grow', 4), ('idle', 3), ('withered', 1)]
   [c1 lod 2] reimport actions=['grow', 'idle', 'withered'] nodes=14 extensions=[]
   ```

2. **独立解析器** `verify_glb.py`（纯 Python，不经 Blender）：15 个文件逐个检查
   节点集合（13 / 14）、材质集合与 `doubleSided`、`alphaMode` 与 glow alpha、
   `extensionsUsed/Required` 为空、clip 名与时长的规范区间、`idle` 采样首尾一致、
   三角面预算。结果 `verify_report.json`，`failures=[]`：

   ```text
   [c0 lod0] tris=246 budget=300 tolerance=345 -> ok
     nodes=14 missing=- extra=-
     glow: alphaMode=BLEND alpha=[0.25] doubleSided=True emissive=[0.206, 0.086, 0.144]
     extensions=none
     clip grow     dur=4.000s ch=36 spec=3.0-5.0s
     clip idle     dur=3.000s ch=22 spec=2.4-4.0s  loop seam max delta=0.000000
     clip withered dur=1.000s ch=22 spec=0.0-2.0s
   ```

## 7. M0 基线回归

`--variants all` 会重跑 M0 的 3 个文件；重构后的脚本输出**字节完全一致**：

```
lod0 D1D630127E3C0710ABE437EC5B8D679C31B94EBAA2927865654A69E1A5C9CC43  (57,884 B)
lod1 C2F7907A71FB71FB22C76B1276122375AF8D3D565C803D0AB2267EC463EF0A54  (55,636 B)
lod2 0B91C51793EBF0677AA5039975B29FA5D5388AFD92C5AD3C52FF2415D9154106  (54,064 B)
```

（与 M0 报告 §3.1 记录的三档 SHA256 完全相同。`animate_grow` 改为带默认参数的通用函数，
默认值等价于原实现；默认 `--variants base` 行为与产物均未变。）

## 8. 可复现性

另在临时目录跑 `--variants all --skip-render --out-models <tmp>`，15 个 GLB 的 SHA256
与仓库内文件**逐一相同**（含 M0 三档），说明同参数重复生成字节一致，可直接作为回归门禁。

## 9. 迭代记录（本次调参）

1. **枯萎茎与花头脱节**：`withered` clip 早期把 `stem` 单独旋转 0.16 rad，而花心 / 花瓣
   是 `flower` 的兄弟节点，不跟随 → 渲染断面。改为只旋转根节点（0.20 rad），全株一致。
2. **枯萎变体花头过曝**：花瓣 / 花心亮度偏高，已降到 0.36/0.26/0.30 与 0.34/0.27/0.20，
   emission 强度 0.08–0.10，读作「干枯低饱和」。
3. **辉光方片过大**：半边长 0.075 → 0.065，方角收进花瓣轮廓内，只在花心周围留薄光晕。
4. **枯萎变体的辉光**：最初按绽放资产逻辑在 `grow` 收尾点亮，导致枯萎花旁边立着一块亮
   方片；已改为 `glow_visible=False`，三个 clip 内 scale 恒为 0。
5. **`withered` clip 的花瓣方向**：枯萎资产本身已闭合，再「张开」会变成摊开的死花；
   改为继续向内收紧 0.14 rad；绽放资产（c0/c1/c2）仍为下垂摊开 0.42 rad。
6. **`idle` 的摇摆改走根节点**：早期版本还让 `stem` 自转 ±0.012 rad，花心 / 花瓣是兄弟
   节点不跟随，茎顶会与花心错开约 3.6 mm；已删除该通道（idle 22 通道），摇摆全部由根节点
   承担。三个 clip 因此都不会出现「茎与花头脱节」。
7. **枯萎茎末端环的朝向**：折线插值在 t=1 时会退化成默认切线（+Z），末端一圈环突然转回
   竖直；改为 t=1 时取最后一段切线，末端环与弧线连续。

## 10. 未验证 / 待主 agent 接入（ArkTS 侧）

1. **运行时加载**：ArkGraphics3D 对 3 clip GLB 的加载、clip 名查找、`alphaMode=BLEND`
   双面 emissive、节点变换通道的支持矩阵未测（本项只到「可导出 + 可被 Blender 重导入」）。
2. **视觉目录尚未接线**：`entry/src/main/ets/three/FlowerVisualCatalog.ts` 目前仍是
   `PLACEHOLDER_LOD_FILES = [models/flower_placeholder_lod{0,1,2}.glb]` 与
   `materialKeyOf(v) => mat_placeholder_v<0|1|2>`；本次新增的是**按变体拆分的文件与材质**
   （`models/flower_placeholder_c{0,1,2}_lod{n}.glb`、`mat_placeholder_c<0|1|2>_petal…`），
   枯萎视觉为独立资产 `models/flower_placeholder_withered_lod{n}.glb`。需要主 agent 按
   `FlowerVisualCatalog` 契约把 `lodFiles` / `materialKey` / 枯萎资产映射改到新命名。
3. **节点预算**：每朵花从 13 节点变为 14 节点（+`glow`），`M3` §9 的
   「13 × 32 ≈ 416 > 400」变成 14 × 32 = 448；`slotCap` 取值需按实测重算（或枯萎视觉
   不常驻）。
4. **`idle` / `withered` 播放**：`GrowthAnimator` 目前只驱动 `grow`；`idle` 循环与
   `withered` 定格姿态需在 `GardenViewModel`/`Garden3D` 接线后验证（尤其 `withered`
   是否 hold 在末帧）。
5. **假辉光 billboard**：静态水平方片在侧视角会露边；是否由运行时转向相机、以及
   BLEND 排序表现，待模拟器确认。
6. **枯萎花头朝向**：为避免再加 `head` 节点，枯萎变体的花瓣仍绕 Z 轴排布（花头未随茎末端
   切线整体旋转），侧看略显「歪」，若美术要求更强可加 1 个 `head` 节点（节点预算 +1）。
7. **真机**：全部结论为 Blender 后台 CLI 与预览渲染；模拟器/真机的观感、透明排序、
   帧时长与内存均**待验证**，不得视为性能结论。
8. **工具文档未更新（本次范围外）**：`tools/blender/README.md` 仍写着「只有 `grow`；
   `idle` / `withered` 未实现」，也未包含 `--variants` 参数；本次只允许改
   `tools/blender/gen_flower.py`，README 与 `report.md`（M0）请由主 agent 决定是否同步。
