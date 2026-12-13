# prompt.md — AI 协作说明与主要开发决策

> 项目：日历花园（Garden of Days）
> 整理日期：2026-12-03
> 对应版本：M9 / commit `ede79d4fb027f17653190ce9fde2f281e9b0f487`
> 说明：本项目开发过程中的 AI 会话没有完整留存。以下内容依据 `docs/`、`git log`、源码、Vitest 日志和 `docs/evidence/` 截图做事后回顾，**原文未保留**；不把回忆写成原始对话，也不补造未执行的测试。

## 1. AI 参与范围与本人完成部分

| 项目 | 内容 |
|---|---|
| 使用的工具 | AI 编码助手（OpenCode / Claude 类对话式编码工具），用于代码生成与重构、文档整理、测试补全、命令与日志分析 |
| 本人完成 | 需求取舍、目标用户与验收标准、技术路线选择、3D 资产与视觉方向、领域规则定义、模拟器验证、证据归档、报告与答辩材料核对 |
| AI 未参与 | 不生成测试结果，不替代模拟器/真机运行，不提供来源不明的模型、贴图或音频 |
| 第三方资源 | HarmonyOS SDK、ArkGraphics3D、Blender、Vitest；未引入游戏引擎或未确认来源的素材 |

历史对话缺失的部分，以代码位置、提交记录和 `docs/evidence/` 中的截图/日志为准；报告只引用这些可核对材料。

## 2. 主要开发决策

### J1 3D 技术路线：ArkGraphics3D 原生渲染，而不是游戏引擎

- **备选方案**：
  1. Cocos / Unity 等游戏引擎承载 3D 花园；
  2. ArkGraphics3D（`Component3D` + `Scene`）加载 glTF；
  3. ArkUI Canvas 自绘 2.5D 花园，XComponent + OpenGL ES 3 兜底。
- **本人选择**：方案 2。理由是课程与项目约束要求“全 ArkUI、单 UIAbility、原生 HarmonyOS”，引擎会引入第二套 UI、包体和生命周期；Canvas 难以承载真实光照、材质和 3D 生长动画。
- **实现位置**：`entry/src/main/ets/pages/Index.ets`、`entry/src/main/ets/three/ArkGarden3D.ets`、`entry/src/main/ets/three/pure/renderStyle.ts`；架构记录见 `docs/ADR-001-放弃Cocos改为原生HarmonyOS渲染.md`。
- **验证结果**：M3 独立根页探针显示单花 GLB 并播放 `grow`；主花园 LOD1 约 14 节点/142 三角面，31 花演示约 378 节点/4118 三角面；`assembleHap` 构建成功。证据：`docs/evidence/M3/spike/`、`docs/evidence/M6-visual/`。
- **原始提问**：未保留（事后回顾）。

### J2 花园布局：31 槽月度岛屿，而不是 365 天动态布局

- **备选方案**：
  1. 按 365 天在花园中动态排布，强调“整年花园”；
  2. 使用 Blender 自制的 31 槽月度岛屿，按“日号 = 槽号”落位；
  3. 纯代码生成网格，不依赖美术资产。
- **本人选择**：方案 2。31 个槽位与自然月天数一致，日期可辨识、相机取景稳定、资产与逻辑解耦；365 天布局在模拟器上节点和取景都更难收口，只保留为 `演示 365` 调试入口。
- **实现位置**：`entry/src/main/ets/three/pure/monthlySlots.ts`（槽坐标、土壤高度、网格中心）、`entry/src/main/ets/features/garden/pure/monthView.ts`（月份窗口）；资产 `rawfile/models/monthly_garden.glb`（152 节点/14472 三角面）。
- **验证结果**：`tests/three/monthlySlots.test.ts`、`tests/features/monthView.test.ts` 通过；M7 导入 419 天后，2025-11 历史月显示 28 朵，2026 年总览 304 天。证据：`docs/evidence/M7-backup/`。
- **原始提问**：未保留（事后回顾）。

### J3 真实花生长：品种 GLB 的 `importScene`，而不是共用雏菊 clip

- **备选方案**：
  1. 所有花共用占位雏菊的 `grow` clip，只换颜色/缩放；
  2. 为每个品种单独建场景播放；
  3. 用 `Scene.importScene` 把品种 GLB 连同自带 `Animation` 导入主场景，按品种缓存。
- **本人选择**：方案 3。它既保留每个品种自己的 120 帧生长动画，又不需要为每种花维护独立场景；导入失败时才回退到 `growPose` 的整株缩放。
- **实现位置**：`entry/src/main/ets/three/ArkGarden3D.ets` 的 `ensureSpeciesGrowClip()` / `playGrow()`；`entry/src/main/ets/three/pure/growPose.ts` 为兜底。
- **验证结果**：薰衣草生长 0%→33%→70%→100%，约 4.1—4.3 s，完成不换花。证据：`docs/evidence/M6-visual/grow-species-2026-11-29/`。
- **原始提问**：未保留（事后回顾）。

### J4 数据导入：整包 `replaceAll`，而不是逐项合并

- **备选方案**：
  1. 按 `dateKey` 逐项合并，冲突时保留本地；
  2. 整包替换全部 `god:` 数据，保留设备级字段；
  3. 只导入缺失日期，忽略已有记录。
- **本人选择**：方案 2。备份是“全量快照”，逐项合并会产生难以解释的冲突和半新半旧状态；整包替换语义简单，失败时可整体回滚。
- **实现位置**：`entry/src/main/ets/data/BackupPack.ts`（格式 v1、校验、解析）、`entry/src/main/ets/data/BackupService.ets`（picker、解压、50MB 上限）、`IDataRepository.replaceAll`。
- **验证结果**：导入 419 天 ZIP 后花肥 422、图鉴 9/9、2026 年 304 天、2025 年 115 天；损坏包/缺文件/路径穿越被 Vitest 拒绝；50MB 上限由代码审查，尚未构造超大文件实测。证据：`docs/evidence/M7-backup/import-2026-12-02/`。
- **原始提问**：未保留（事后回顾）。

### J5 生长时钟：100 ms 时钟推进，禁止 `displaySync` 每帧写相机

- **备选方案**：
  1. 用 `displaySync` 每帧写相机/节点，追求最顺滑；
  2. 用 `setInterval(100ms)` 时钟推进动画进度，相机只由手势/聚焦补间驱动；
  3. 完全依赖 GLB 的动画回调，不设墙钟。
- **本人选择**：方案 2。模拟器实测 `displaySync` 每帧写相机会导致 `Component3D` 黑屏且重启不恢复；100 ms 时钟 + 墙钟看门狗能保证 3—5 s 时长门禁，也便于暂停/恢复。
- **实现位置**：`entry/src/main/ets/three/GrowthAnimator.ets`、`entry/src/main/ets/three/pure/growthTiming.ts`；相机补间在 `ArkGarden3D.focusDayCloseup()`。
- **验证结果**：生长约 4.1—4.3 s，`full` 模式播放/暂停期间阻断输入；切后台暂停、回前台续播；回归 T11。证据：`docs/evidence/M6-visual/grow-species-2026-11-29/`、`docs/evidence/M3/spike/`。
- **原始提问**：未保留（事后回顾）。

### J6 桌面卡片：`FormExtensionAbility` 只读快照，而不是第二个 UIAbility

- **备选方案**：
  1. 新增一个 UIAbility 承载桌面卡片；
  2. 用 `FormExtensionAbility` + ArkTS 卡片页 + `form_config.json`；
  3. 卡片内嵌 Web/Canvas 自绘。
- **本人选择**：方案 2。`FormExtensionAbility` 没有窗口和页面栈，不参与导航，单 UIAbility 红线不破；卡片页不 import Repository/domain，展示字段由主进程或卡片进程计算后经 `formBindingData` 注入。
- **实现位置**：`entry/src/main/ets/features/card/TodayCard.ets`、`GardenFormAbility.ets`、`CardBridge.ets`、`features/card/pure/cardModel.ts`、`features/settings/ReminderService.ets`。
- **验证结果**：2×2/2×4 卡片显示今日状态/本月 3 朵/连续 18 天；点击冷启动 `minMs=0` 直达种花页；模拟器提醒配额 0、通知未授权，真实到达待真机。证据：`docs/evidence/M8/`。
- **原始提问**：未保留（事后回顾）。

### J7 AI 回顾：本地算数字 + 模型写叙述 + 引用可回查，而不是让模型总结原始记录

- **备选方案**：
  1. 把记录直接交给模型自由总结；
  2. 本地计算事实，模型只写叙述，严格校验 JSON 与引用；
  3. 只做静态数字回顾，不接模型。
- **本人选择**：方案 2。数字全部本地计算，模型只写文字；引用必须能在当天备注原样找到，否则丢弃；解析失败回落 `staticRecap`。Key 用户自带、只存本机、手动触发，不做后台自动生成，也不进备份。
- **实现位置**：`entry/src/main/ets/domain/aiReview.ts`、`core/AiReviewService.ets`、`features/review/**`、`data/AiDto.ts`。
- **验证结果**：`tests/domain/aiReview.test.ts` 17 例；模拟器配置 Key 后生成 12 月回顾，`review saved scope=2026-12 sections=2`，引用可回查。证据：`docs/M9-AI回顾接口.md`。
- **原始提问**：未保留（事后回顾）。

### J8 花朵出现机制：日期确定性花种 + 模式决定颜色，81 colorway 懒加载

- **备选方案**：
  1. 打卡固定白雏菊，只换颜色；
  2. 每种花一个 GLB，按日期随机；
  3. 9 品种 × 9 颜色 = 81 个 colorway GLB，按日期池与模式选择。
- **本人选择**：方案 3。花种由 `splitmix32(dayOrdinal)` + 已解锁 common 池决定，排除昨天、近 7 天同种少于 2；稀有花只在连续 30/100 天出现；花色由模式决定。资产按 `models/colors/<Base>/...` 懒加载，跳过色回落 Original。
- **实现位置**：`domain/flowerPick.ts`、`data/FlowerColorways.ts`、`three/FlowerVisualCatalog.ts`、`features/plant/pure/plantFlow.ts`。
- **验证结果**：`flowerPick.test.ts` 25 例 + `flowerColorways.test.ts` 8 例；模拟器 cosmos + rose 生长 3967 ms；全仓 42 文件 / 579 例通过。证据：`docs/evidence/flowers-2026-12/`。
- **原始提问**：未保留（事后回顾）。

## 3. 未采用或已放弃的方案

| 方案 | 未采用原因 |
|---|---|
| 365 天动态花园作为正式布局 | 节点/取景/日期辨识难收口，模拟器性能压力大；保留为调试演示 |
| 3 页首次引导 | 进入成本高；按 Penpot 原型收口为 2 页 |
| 12 种花图鉴 | 按已交付资产收口为 9 种，旧 id 通过归一函数兼容 |
| 社交排行 / 互动卡片 / 自动生成回顾 | 超出 V1 或与产品基调冲突，优先保证核心闭环 |
| 每帧 `displaySync` 写相机 | 模拟器黑屏，违反已记录的平台约束 |

## 4. 验证与证据索引

- 自动化：`npm test` → 42 个文件 / 579 个用例通过；覆盖率约 88.65%。
- 构建：`hvigorw ... assembleHap` → BUILD SUCCESSFUL；unsigned HAP 约 36.27 MB，可安装到 x86_64 模拟器。
- 主要证据：`docs/evidence/M4/`、`docs/evidence/M6-visual/`、`docs/evidence/M7-backup/`、`docs/evidence/M8/`、`docs/evidence/share-2026-12-03/`、`docs/evidence/flowers-2026-12/`、`docs/evidence/repair-2026-12-01/`、`docs/evidence/catalog-2026-12-01/`。
- 报告：`output/course-report/日历花园_课程设计报告_马铭泽_250410117.docx` / `.pdf`。

## 5. 声明

以上决策、代码位置和验证结果由本人核对。历史对话未保留的部分已标注“事后回顾/原文未保留”；未执行的测试（如真机、API 24、超大备份包、最终版用户试用）在报告第 5、6 章如实列为待补，不写成已完成。
