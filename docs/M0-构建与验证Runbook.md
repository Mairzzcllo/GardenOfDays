# M0 构建与验证 Runbook（原生 HarmonyOS）

> 版本：v1.0  
> 日期：2026-11-15  
> 工程：`E:\code\huawei\GardenOfDays`  
> 上位文档：`docs/技术路线与约束.md` v2.0、`docs/开发路线拆解.md` v2.0  
> 环境：DevEco Studio 26.0；HarmonyOS SDK；模拟器 HarmonyOS 7.0（API 26，x86_64）

## 0. 使用说明

- 本文是人工执行清单；结论必须可量化并标注环境。
- “待填 / 待确认”表示尚未实测，不得臆造。
- 禁止在验证过程中引入 Cocos 或其他引擎。

## 1. 适用范围与门禁

| 门禁 | 内容 | 通过标准 |
|---|---|---|
| G1 | 工程启动 | 模拟器可安装、启动；`Component3D` 可见；无黑屏；`[GOD] app init once` 只出现一次 |
| G2 | 3D 能力 | GLB 加载、动画、raycast、365 克隆 + 分块/LOD 可记录指标 |
| G3 | UI 能力 | Navigation、Dialog、200 项 LazyForEach、TextInput、安全区 |
| G4 | 领域 | Vitest 全绿 |
| G5 | 美术 | 单花视觉 Spike 通过 |

演示口径：模拟器为主；真机后补并单独标注。

## 2. 前置检查

| 项 | 检查内容 | 结果 |
|---|---|---|
| P-01 | DevEco Studio 版本 26.0 | [ ] |
| P-02 | SDK 可被工程识别 | [ ] |
| P-03 | `targetSdkVersion 26.0.0`、`compatibleSdkVersion 6.1.1(24)` | [ ] |
| P-04 | ABI 含 `arm64-v8a` 与 `x86_64` | [ ] |
| P-05 | 模拟器为 x86_64、API 26，已启动 | [ ] |
| P-06 | 签名可用（自动或手动）；不记录密钥 | [ ] |
| P-07 | 工程可构建出 HAP | [ ] |
| P-08 | 无 Cocos/引擎依赖 | [ ] |
| P-09 | 仓库无构建产物/签名材料待提交 | [ ] |

## 3. 构建与运行

1. 用 DevEco 打开 `E:\code\huawei\GardenOfDays`。
2. 核对 `build-profile.json5`：target/compatible、ABI、`runtimeOS`。
3. 配置签名（自动签名或本地证书）；不要把密钥/证书提交。
4. 选择 x86_64 模拟器，执行 Build → Run。
5. 首次安装后记录：包名、版本、启动日志。
6. 命令行构建（可选，命令以本机 hvigor 为准）：

```powershell
# 待确认：以 DevEco 生成的 hvigorw / 工具路径为准
hvigorw --mode module -p product=default -p module=entry@default assembleHap
```

验收：

- 应用可冷启动；无黑屏/白屏。
- 日志仅有一次 `[GOD] app init once`。
- 前后台切换不重启页面。

## 4. G1 验证清单

| 项 | 预期 | 实测 | 证据 |
|---|---|---|---|
| 冷启动 | 进入根页面 | 进入 `Probe3DRoot` | `g2-single-flower.png` |
| Component3D | 3D 可见 | 可见（根页面；GLB 单花） | 截图 |
| 相机 | 透视，画面稳定 | 可见，固定透视 | 截图 |
| 前后台 | 切后台再回前台不黑屏、不重播开屏 | 待补 | 录屏/日志 |
| 初始化 | `[GOD] app init once` 仅一次 | 已见一次 | 日志 |
| 页面栈 | 无重复根页面 | `Navigation` + `Component3D` 同页黑屏；G3 单独验证 | 说明 |

记录表：

| 指标 | 值 | 备注 |
|---|---|---|
| 启动耗时 | 待填 | 冷启动 |
| 3D 节点数 | 17/17 | 单花 GLB（含相机/灯） |
| 三角面 | 244 | GLB 资源元数据 |
| 帧时长 P50/P95 | 51.4 / 171.3 ms | displaySync UI 帧间隔，n=78；模拟器仅记录 |
| 应用内存 | 66.0 MB | `hidebug.getPss` |

## 5. G2 验证清单（3D 探针）

1. 加载 `flower_*_lod0.glb`；确认节点层级与材质。
2. 播放 `grow` 3–5s；确认不可跳过。
3. `raycast` 命中花朵，返回 `dayKey`。
4. 克隆 365 朵；按周/月分块；只保留可视 ±1 块。
5. 切换高/中/低 LOD；确认视觉与面数变化。
6. 记录：可见花朵数、节点数、三角面、帧时长、内存。
7. 切换省电模式（如已实现）确认发光/动画降级。

| 指标 | 值 | 环境 |
|---|---|---|
| 可见花朵 | 1（单花） | 模拟器 |
| 3D 节点 | 17/17 | 模拟器 |
| 三角面 | 244（元数据） | 模拟器 |
| 帧时长 P50/P95 | 51.4 / 171.3 ms（displaySync，n=78） | 模拟器 |
| 应用内存 | 66.0 MB | 模拟器 |
| GLB 文件体积 | 57,884 B（LOD0）/ 55,636 / 54,064 | — |

> 2026-11-16：单花 GLB 与 `grow` 已可见/播放；365 克隆、分块、LOD、raycast 仍需接到**独立根页面**探针（`Navigation` 与 `Component3D` 同页在模拟器黑屏）。

## 6. G3 验证清单（UI 探针）

| 项 | 通过标准 |
|---|---|
| Navigation | 入栈/出栈正确；返回键顺序正确 |
| Dialog | 遮罩阻断；关闭顺序正确；`dismissOnMask` 符合定义 |
| LazyForEach | 200 项滚动；实例数收敛；无持续创建 |
| TextInput | 中文、取消、空文本、最大长度正常 |
| 安全区 | 状态栏/导航条/挖孔不遮挡 |
| 转场 | 150–250ms；期间阻断重复点击 |

记录：截图 + 日志 + 人工操作记录。

## 7. G4 验证（领域）

1. 安装 Vitest（Sprint 0）；配置 `tests/domain/`。
2. 先写两个用例：日期键、花肥阶梯。
3. `npm test` 全绿。
4. 确认 `tests/` 不在 `entry/` 内，不进入 HAP。
5. hypium 冒烟：启动、页面栈、Repository 读写。

## 8. G5 验证（美术）

按 `docs/渲染与美术管线.md` 第 10 节执行；输出截图、面数、贴图尺寸、动画时长、导出记录。

## 9. 证据采集规范

- 日志前缀：`[GOD]`。
- 截图命名：`m0-g1-launch.png`、`m0-g2-365.png`、`m0-g3-list.png`、`m0-g5-flower.png`。
- 指标字段：`nodes / tris / frameP50 / frameP95 / appMem / gpuMem`。
- 环境标注：`环境=模拟器 x86_64 API26, DevEco 26.0`；真机单独标注。
- 证据目录：`docs/evidence/M0/`（是否入库由仓库策略决定）。

## 10. M0-B（可选，真机）

- 安装到 arm64 真机；记录机型/系统。
- 采集 365 花园、生长动画、列表、弹窗、输入、前后台/锁屏/长后台。
- 与模拟器指标对照，校准预算。
- 真机结论单独记录；不阻塞演示。

## 11. 故障排查

| 现象 | 排查 | 处理 |
|---|---|---|
| Component3D 黑屏 | 检查 Scene/相机/环境；看日志 | 先用内置几何体验证；若根页面可见而同页含 Navigation，则改为独立根页面；失败记录并评估 GLES |
| Component3D + Navigation 同页黑屏 | 3D 是否与 Navigation 同页 | 3D 放独立根页面；G3 用无 3D 页面；真机复核 |
| `Scene.load($rawfile)` 返回空场景 | 检查 `scene.root` 子节点/animations | 复制 GLB 到应用沙箱后 `Scene.load(绝对路径)`；当前已验证 |
| GLB 加载失败 | 路径、GLB 校验、材质/纹理 | 换未压缩 GLB/PNG；简化材质 |
| 改了代码但花园仍是旧布局 / 看不到月度岛屿 | 日志出现 `configure ... days=365`、`slots=28`、无 `garden island ready` | 模拟器仍在跑旧包：重新 `assembleHap` 后 `hdc install -r`（或 DevEco Run 重新安装）再冷启动 |
| 花园无底座但 HUD/覆盖层正常 | 日志 `garden-island-load-failed` | `monthly_garden.glb` 未打包或路径错；确认 `rawfile/models/monthly_garden.glb` 在 HAP 内 |
| 动画不播放 | clip 名、时长、是否被暂停 | 核对 `grow`；检查前后台状态 |
| 365 克隆卡顿 | 节点数、分块、LOD、透明面片 | 减少可见块、切 LOD、复用节点 |
| 列表卡顿 | 是否 LazyForEach、cachedCount | 固定行高、减少缓冲、避免重绘 |
| 弹窗遮罩失效 | 层级/命中测试 | 统一走 DialogManager |
| TextInput 被键盘遮挡 | 键盘避让/安全区 | 使用系统避让；调整布局 |
| 签名失败 | 证书、Profile、包名 | 重新配置自动签名；不提交密钥 |
| 模拟器安装 ABI 不匹配 | HAP 内 ABI | 确认 `x86_64` 在 abiFilters 且产物包含 |
| 构建后页面丢失 | 路由配置 | 核对 `main_pages.json` 与 Navigation |

## 12. 环境记录

| 项 | 值 | 时间 |
|---|---|---|
| DevEco Studio | 26.0 | 2026-11-15 |
| SDK | `D:\apps\Huawei\DevEco Studio\sdk`（API 26） | 2026-11-16 |
| 模拟器 | HarmonyOS 7.0 / API 26 / x86_64；`hdc` target `127.0.0.1:5555` | 2026-11-16 |
| 包名 | `com.mairzzcllo.GardenOfDays` | 2026-11-15 |
| target / compatible | 26.0.0 / 6.1.1(24) | 2026-11-15 |
| 签名状态 | 未配置（unsigned HAP；待 DevEco 自动签名） | 2026-11-16 |
| 构建产物路径 | `entry\build\default\outputs\default\entry-default-unsigned.hap` | 2026-11-16 |
| 首次构建结果 | `assembleHap` 成功（unsigned） | 2026-11-16 |
| M0 指标（单花） | 17/17 节点，244 tris，P50 51.4ms，P95 171.3ms，n=78，66.0MB（displaySync，模拟器） | 2026-11-16 |
| 构建证据 | `docs/evidence/M0/build-2026-11-16.log` | 2026-11-16 |
| 测试证据 | `docs/evidence/M0/test-2026-11-16.log`（30/30） | 2026-11-16 |
| 3D 证据 | `docs/evidence/M0/g2-single-flower.png`、`g1-g2-root-2026-11-16.md`、`g1-g2-root-2026-11-16.log` | 2026-11-16 |
| 入口 | `pages/Probe3DRoot`（独立 3D 探针；`Component3D` + `Navigation` 同页在模拟器黑屏） | 2026-11-16 |
| Blender | 5.3.0 `D:\apps\Blender Foundation\Blender 5.3` | 2026-11-16 |
| uv / uvx | 0.11.31 (`E:\code\python\env\userbase\Python314\Scripts\uvx.exe`) | 2026-11-16 |
| Blender MCP addon | 协议 16，`%APPDATA%\Blender Foundation\Blender\5.3\scripts\addons\blender_mcp.py` | 2026-11-16 |

## 13. Blender MCP 工具链（美术辅助）

定位：仅用于 G5 美术资产的生成与预览；不参与 G1–G4，不改变“统一模拟器验证”的口径。

### 13.1 版本与路径

| 项 | 值 |
|---|---|
| Blender | 5.3.0 |
| uv / uvx | 0.11.31；`E:\code\python\env\userbase\Python314\Scripts\uvx.exe` |
| MCP server | `mcp-for-blender==2.3.0`（固定版本，PyPI，协议 16） |
| Addon | `%APPDATA%\Blender Foundation\Blender\5.3\scripts\addons\blender_mcp.py` |
| 配置 | `E:\code\huawei\GardenOfDays\.opencode\opencode.json` |
| Socket | `localhost:9876` |

### 13.2 启动顺序

1. 启动 Blender 5.3；addon 已启用并默认自动启动 socket。
2. 确认端口：`Test-NetConnection localhost -Port 9876 -InformationLevel Quiet` 为 `True`。
3. 从 `E:\code\huawei\GardenOfDays` 启动 opencode。
4. `opencode mcp list` 应显示 `blender connected`。
5. 新会话工具名：`mcp_blender_*`；权限为 `allow`。

### 13.3 验证

1. `mcp_blender_get_addon_status`：Blender 5.3.0、协议 16、无版本不匹配。
2. `mcp_blender_get_scene_info`：能返回场景对象。
3. 冒烟：`execute_blender_code` 建一个立方体，`look` 出图到 `E:\AI\mcp\blender\output\`。

### 13.4 安全与限制

- Socket 无鉴权，可执行任意 Python；仅监听 `localhost`，不使用 `BLENDER_MCP_SAFE_MODE`（会阻止导出）。
- 服务端环境固定 `DISABLE_TELEMETRY=true`；`mcp_blender_*` 权限为 `allow`（本机自动放行任意 Blender Python）。
- 脚本化修改前先保存 `.blend`。
- `generate_3d` 的外部 AI（Tripo/Meshy/Hunyuan3D/Hyper3D）无 Key，不可用；AI 生成限定为 agent 通过 `execute_blender_code` 写 bpy 程序化生成。
- 同一 Blender 实例只允许一个 MCP 会话；从 `E:\AI\mcp\blender` 启动 opencode 属备用方式，不与本项目会话并用。

### 13.5 回滚

1. 删除 `entry` 同级 `.opencode\opencode.json`（或移除 `blender` 项）。
2. Blender 中禁用 addon，必要时删除 `blender_mcp.py`。
3. 可选卸载 uv：`python -m pip uninstall uv`。
4. 清理 `E:\AI\mcp\blender\output\` 冒烟产物。

## 14. M0 3D 实测与平台约束（2026-11-16）

### 14.1 已确认

- 入口：`pages/Probe3DRoot`（独立 `@Entry` 根页面）。
- `Scene.load($rawfile(...))` 在本模拟器返回空场景；改为将 GLB 复制到应用沙箱后 `Scene.load(绝对路径)`，节点与动画正常。
- 单花 GLB：13 个节点（`Scene -> flower -> center/leaf_01/02/petal_01..08/stem`），244 tris，`grow` 4.0s；`onStarted`/`onFinished` 均触发。
- 截图：`docs/evidence/M0/g2-single-flower.png`；日志：`docs/evidence/M0/g1-g2-root-2026-11-16.log`。

### 14.2 模拟器约束

> `Component3D` 与 `Navigation` 同页时黑屏；独立根页面可正常渲染。

实测：`NavDestination` 内 `Component3D`、根 `Stack` 内 `Navigation` + `Component3D` 均为黑屏；独立根页面（无 Navigation）可见。该限制当前仅在 x86_64 模拟器口径成立，真机待复核。

### 14.3 后续

1. 将 `Garden3DProbe` 的 365/分块/LOD/raycast/HUD 接到独立根页面，完成 G2。
2. G3 的 Navigation/Dialog/列表/输入放在无 3D 的独立验证页。
3. 真机 M0-B 复核“3D + Navigation 同页”是否仍黑屏；若真机正常，需在文档标注“仅模拟器约束”。
4. 沙箱绝对路径加载作为模拟器/真机兼容路径保留。
