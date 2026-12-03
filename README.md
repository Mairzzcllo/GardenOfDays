# 日历花园（Garden of Days）

HarmonyOS NEXT 原生应用：把每日打卡、习惯、任务与心情记录，变成一片会开花的 3D 花园。

- 运行时：ArkTS / ArkUI（单 UIAbility、单窗口、`Navigation` 子页）
- 3D：ArkGraphics3D（`Component3D` + `Scene`）加载 glTF/GLB
- 美术：Blender → glTF 2.0 / GLB；图鉴 2.5D 正交渲染
- 数据：Preferences + Repository（`god:` 前缀）
- 测试：Vitest（领域与纯逻辑）+ hypium（集成）

## 最终版本

| 项 | 内容 |
|---|---|
| 版本 | M7 / v1.0.0 |
| Commit | `375305b1cd8528968adde6e784a23dcca0c3139c` |
| 日期 | 2026-12-02 |
| 构建 | `assembleHap` BUILD SUCCESSFUL；unsigned HAP 可安装到 x86_64 模拟器 |
| 自动化 | Vitest 33 个文件 / 475 个用例通过，覆盖率约 89.6% |
| 报告 | `output/course-report/日历花园_课程设计报告_马铭泽_250410117.docx` / `.pdf` |
| AI 与决策记录 | 根目录 `prompt.md`（J1—J5） |

> 报告、截图、证据与上述版本对应。真机、API 24、真实音效、`idle` 播放和最终版用户试用尚未完成，详见“已知问题”。

## 功能范围

- 开屏、2 页首次引导、引导重看与数据清除。
- 3D 月度花园：`monthly_garden.glb` 31 槽岛屿，按“日号 = 槽号”落位。
- 四种种花模式：每日打卡、自定义习惯、每日任务清单、心情记录。
- 3—5 秒不可跳过的生长动画；生长前 1.2 s 镜头推近。
- 9 种花图鉴：普通/稀有、解锁详情、2.5D 卡面。
- 断签枯萎 + 花肥阶梯补救（1—3 天 1 个、4—7 天 2 个、8—30 天 3 个、>30 天 5 个）。
- 年份总览（12 个月卡 + 统计）、历史月只读浏览与跨月补救。
- 数据备份：全量 ZIP 导出/导入（`manifest.json` + `days/YYYY-MM.json` + settings/wallet/catalog/dictionary + `days.csv`）。
- 设置：模式、习惯/任务、心情↔花色映射、花肥流水、音效/省电、重看引导。

## 环境

- DevEco Studio 26.0
- `targetSdkVersion 26.0.0`，`compatibleSdkVersion 6.1.1(24)`
- 模拟器：HarmonyOS 7.0 / API 26 / x86_64（`127.0.0.1:5555`）
- Node.js（仅根目录 Vitest 使用）

## 构建与运行

命令行构建必须显式设置环境变量：

```powershell
$env:NODE_HOME='C:\Program Files\nodejs'
$env:DEVECO_SDK_HOME='D:\apps\Huawei\DevEco Studio\sdk'
& 'D:\apps\Huawei\DevEco Studio\tools\hvigor\bin\hvigorw.bat' --mode module -p product=default -p module=entry@default assembleHap
```

安装到模拟器（unsigned HAP 实测可用）：

```powershell
& 'D:\apps\Huawei\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe' install -r 'entry\build\default\outputs\default\entry-default-unsigned.hap'
```

启动：

```powershell
& 'D:\apps\Huawei\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe' shell aa start -a EntryAbility -b com.mairzzcllo.GardenOfDays
```

也可用 DevEco Studio 26.0 打开工程，选择 x86_64 模拟器运行。签名材料与构建产物不入库。

## 测试

```powershell
npm test          # Vitest，475 个用例
npm run test:watch
```

集成测试：DevEco 运行 `entry/src/ohosTest`。

## 演示数据与重置

- 压力包：`docs/evidence/M7-backup/GardenOfDays-backup-2026-12-02_1326.zip`（419 天合成数据）。
- 导入路径：设置 → 数据备份 → 导入数据（ZIP）→ 选择 ZIP → 覆盖导入。
- 重置：设置 → 数据清除 → 二次确认；会回到首次启动的开屏/引导。
- 调试构建可见探针 HUD 与“演示枯萎/演示 365”按钮；release 构建不显示（`core/BuildFlags.ets` 的 `PROBE_ENABLED`）。

## 目录

```text
entry/src/main/ets/
  entryability/        EntryAbility
  pages/               Index（外壳）/ Probe3DRoot（探针）
  features/            shell / garden / plant / catalog / settings / year
  core/                Navigation / DialogManager / Theme / AppBootstrap / DataService
  domain/              纯 TS 业务规则（Vitest）
  data/                Repository / Preferences / DTO / Migration / BackupPack
  three/               ArkGarden3D / GrowthAnimator / monthlySlots / renderStyle
entry/src/main/resources/rawfile/
  models/              flower_<species>.glb、monthly_garden.glb
  textures/            garden_sky.png 等
docs/                  技术路线、接口、证据
tests/                 Vitest（仓库根）
tools/report/          课程设计报告生成脚本与插图
output/course-report/  报告 DOCX/PDF（构建产物，不入库）
```

## 已知问题与待办

1. **真机缺席**：3D 可见性、Bloom/ACES 观感、帧时长、内存与 grow 墙钟未在真机验证；当前结论均为模拟器。
2. **API 24 未复核**：`Shape.fill` 等 API 26 字段在低版本上的表现未知；模拟器 API 26 已验证。
3. **音效**：仅持久化 `soundOn`，真实音频资源与播放未接入。
4. **`idle` 动画**：运行时未播放；枯萎使用烘焙资产。
5. **图鉴解锁提示**：解锁后没有用户可见提示；稀有花目前只存在于图鉴，缺少种植回报。
6. **用户试用**：最终版尚未组织 2 名目标用户的正式试用；报告表 5 已如实标注“需求访谈，非成品试用”。
7. **导入边界**：取消 picker、超大包（>50MB）、损坏包/路径穿越仍需补齐负向手测；后三类已有 Vitest 覆盖，50MB 上限未构造超大文件。
8. **跨月补救**：M7 已提供历史月入口，仍需回归“11-30 枯萎 → 切 11 月 → 补救 → 花肥角标”。

## 课程设计材料

| 材料 | 位置 |
|---|---|
| 课程设计报告（DOCX/PDF） | `output/course-report/` |
| 报告生成脚本与插图 | `tools/report/` |
| AI 协作与开发决策 | `prompt.md` |
| 测试/问题/视觉证据 | `docs/evidence/` |
| 平台答辩任务名称 | 待填写 |
| 平台答辩完成时间 | 待填写 |
| 平台答辩记录位置 | 待填写 |
| 提交前待补项 | `docs/课程设计报告-待补充清单.md` |

## 文档

| 文档 | 内容 |
|---|---|
| `docs/技术路线与约束.md` | 唯一技术事实来源 |
| `docs/开发路线拆解.md` | 里程碑、门禁、Sprint 拆解 |
| `docs/M1-工程骨架接口.md` | Theme/Route/DTO/Repository/Garden3D 契约 |
| `docs/M2-领域规则接口.md` | 日期/每日唯一/阶段/连续/补救/解锁/心情/日终 |
| `docs/M3-花园与生长接口.md` | 花园契约、布局、视觉目录、生长动画、预算 |
| `docs/M4-页面与内容接口.md` | 页面与内容契约 |
| `docs/M7-数据备份与月份浏览接口.md` | 导出格式 v1、校验、只读矩阵、年份总览 |
| `docs/渲染与美术管线.md` | Blender → glTF 管线 |
| `docs/design/Mint-Sunshine-设计系统.md` | 色彩/字体/组件/动效/验收 |
| `AGENTS.md` | Agent 协作规则与红线 |
