# AGENTS.md — 日历花园（Garden of Days，原生 HarmonyOS）

## 0. 文档优先级

1. `docs/技术路线与约束.md`：唯一技术事实来源。
2. `docs/开发路线拆解.md`：执行顺序、门禁与验证。
3. `docs/M3-花园与生长接口.md`：M3 花园契约（Garden3DM3/布局/视觉目录/视图模型/生长动画/预算收口）。
4. `docs/M7-数据备份与月份浏览接口.md`：M7 数据备份/导入/月份视图契约（导出格式 v1/校验/只读矩阵/年份总览）。
4b. `docs/M8-桌面卡片与提醒接口.md`：M8 桌面卡片/提醒契约（2×2/2×4 字段/刷新/点击/只读；F2 一次性提醒与重挂）。
5. `docs/M1-工程骨架接口.md`：M1 接口契约（Theme/Route/DTO/Repository/Garden3D）。
6. `docs/design/Mint-Sunshine-设计系统.md`：Mint Sunshine 设计系统（色彩/字体/圆角/阴影/图标/组件/动效/验收清单）。
7. `docs/M2-领域规则接口.md`：M2 领域规则契约（日期/每日唯一/阶段/连续/补救/解锁/心情/日终）。
8. `docs/渲染与美术管线.md`：Blender → glTF 管线。
9. `docs/M0-构建与验证Runbook.md`：人工构建/验证步骤。
10. `docs/ADR-001-放弃Cocos改为原生HarmonyOS渲染.md`：架构决策记录。
11. 本文件：Agent 协作规则与红线。

发生冲突时以 `docs/技术路线与约束.md` 为准。改架构、范围或验收标准，先改文档，再改代码。

## 1. 项目定位

- 产品：日历花园。把每日打卡/心情记录可视化为一片会开花的治愈花园。
- 工程：HarmonyOS NEXT 原生应用，ArkTS/ArkUI，竖屏手机。
- 3D：ArkGraphics3D（`Component3D` + `Scene`）优先；XComponent + OpenGL ES 3 兜底。
- 美术：Blender → glTF 2.0 / GLB。
- 当前状态：M4 页面与内容已落地（开屏/引导/首页/四模式/图鉴/设置/补救/数据清除；`AppBootstrap`、DialogManager 确认回调与 token 多页 attach、`data/FlowerDefs` 9 种真实花）。入口 `pages/Index`；M4 证据 `docs/evidence/M4/`。待补：真机 A8/A9、glow alpha、`idle` 运行时播放、真实音效、API 24 兼容性复核。
- 2026-11-25：花园主视图切换为 `models/monthly_garden.glb` 31 槽月度岛屿（纯逻辑 `three/pure/monthlySlots`）：整岛导入为静态底座，花朵按“日号 = 槽号”落到资产自带槽位，相机默认聚焦种植网格中心；原 365 天动态布局仅用于 `演示 365` 调试数据。待办 = 模拟器/真机观感、节点与三角面预算实测（岛 152 节点 + 31 花）。
- 2026-11-29：Mint Sunshine 视觉统一落地：`monthly_garden.glb` 19 材质（含 SlotFrameGray）与花朵图集/GLB 重着色；`three/pure/renderStyle` 统一色板/相机/光照/后处理；`ArkGarden3D` 使用暖金主光 + 薄荷补光 + ACES + 受控 Bloom（`FORWARD`，创建失败/关 Bloom 时自动 ACES-only 降级）；主页背景复用开屏/引导云海图（`rawfile/textures/garden_sky.png`，`BACKGROUND_IMAGE`，失败回退清屏色）；3D 主体饱和度已提高到高于背景，背景用 `compensate_sky.py` 预补偿 ACES；窗口改为沉浸式全屏、状态栏/导航条透明去上下白边；证据 `docs/evidence/M6-visual/`。待办 = 帧时长采集、真机观感、API 24 复核。
- 2026-11-29：生长前镜头特写：新增 `three/pure/cameraTiming.ts`（1200ms/40ms 步进、easeInOutCubic）与 `renderStyle.DISTANCE_CLOSEUP=0.8`（最小缩放距离 0.8，视点 0.2→0.45）；`ArkGarden3D.focusDayCloseup(dayKey, durationMs)` 平滑推近可被手势/新聚焦/dispose 取消，整株花完整居中（约半屏）；`GardenPage` 在 `full`/`stage`/补救聚焦前清空 Label 后推近再播放，动画结束保持特写（不自动拉回），日期 Label 位于花朵下方；`full` 推近前先 `prepareGrow` 隐藏当日已绽放槽位，避免特写里先看到花再消失。证据 `docs/evidence/M6-visual/closeup-center-2026-11-29.jpeg`、`grow-closeup-*.jpeg`、`repair-closeup-2026-11-29.jpeg`。待办 = 帧时长/真机观感。
- 2026-11-30：花园点选修复：投影 pick 改为每朵花 4 个高度锚点（0.16/0.34/0.52/0.70m）+ 随视距放大的 NDC 半径（0.075→上限 0.3）；放大到 0.8 时点击花头也能打开当天详情。证据 `docs/evidence/M6-visual/pick-closeup-2026-11-30.jpeg`。
- 2026-11-29：接入九套真实花资产：`rawfile/models/flower_<species>.glb`（`daisy/tulip/cosmos/lavender/lily/camellia/forget_me_not/sakura/bellflower`）按 flowerId 进入花园；图鉴改为 9 种，已解锁卡片显示 Blender 2.5D 正交图 `rawfile/catalog/<flowerId>.png`，渲染脚本 `tools/blender/render_catalog_2p5d.py`；旧 12 种 id 经 `canonicalFlowerId`/`canonicalizeCatalog` 归一。枯萎仍用雏菊资产。证据 `docs/evidence/M6-visual/catalog-2p5d/`。
- 2026-11-29：修复真实花生长中显示旧雏菊：`playGrow` 对 `flowerId !== flower_placeholder` 不再播固定雏菊 clip，而是用 `Scene.importScene` 把该品种 GLB 连同资产自带 120 帧 `Animation` 导入主场景；`anim.start()` 保持持续渲染，40ms 定时器按真实时间 `seek` 校正到约 4s；导入/播放失败才回退 `three/pure/growPose.ts` 整株缩放。旧占位雏菊仍走 clip。模拟器已验证薰衣草 0%→33%→70%→100%、约 4.1–4.3s、完成无换花。证据 `docs/evidence/M6-visual/grow-species-2026-11-29/`。
- 2026-11-29：花园真实花整体放大到 1.6×（`GardenRenderStyle.FLOWER_SCALE`）：槽位 `applyPose` 与真实花 grow 节点统一缩放，保持生长起点/终点一致；证据 `flower-scale-1.6-2026-11-29.jpeg`。
- 2026-11-30：主页覆盖层重排：删除左上「3D 花园主场景 / Component3D · 365 朵光之花」两行标题；花肥药丸移至左上，设置/图鉴竖排右对齐于右上，提示条居中于上部，今日种花居中于下部；长按提示条仍可开调试面板。顶部三处统一贴齐 16vp 边距（`AppButton` 上的 `.width()` 只生成外层盒子、内层 Button 仍按内容宽从左排，故改用居中/末尾对齐的容器而非固定宽），提示条为独立元素、内容宽胶囊，夹在左上「花肥」与右上「设置/图鉴」之间的空白里水平居中（与花肥同一行，长按仍开调试面板）。证据 `docs/evidence/M6-visual/home-layout-2026-11-30.jpeg`。
- 2026-12-01：设置「引导完成」改为「引导 + 重看引导」：新增纯函数 `setOnboardingDone`（`features/settings/pure/settingsModel`，含 2 条 Vitest），设置页命中后写 `onboardingDone=false` 并 flush，然后发 `god_shell_reset` 信号交给外壳重开屏进引导（与数据清除同一通道），不动习惯/任务/心情/花肥任何记录；`OnboardingView` 增加 `SwiperController` 并在 `aboutToAppear` 拉回外壳给定页码，修掉重看时偶发停在 3/3 的残留页。证据 `docs/evidence/M6-visual/soft3d-botanical-2026-11-30/settings-onboarding.jpeg`、`onboarding-replay.jpeg`。
- 2026-11-30：Soft 3D Botanical 重构设置/图鉴/种花三页：色板切到规范植物质感（Mint `#91B77F`、Deep Botanical `#55745A`、Cream `#FFF9EB`、Cream Border `#F1D9B8`、Warm Beige `#EBCDAE`、Sakura `#F3AAA3`、Sage `#A4BD82`），新增 `ThemePaper`（卡片/选项/分隔线材质）与 `ThemeShadow.PAPER`；新增 `SoftCard`（奶油纸卡片：底部边缘 + 暖描边 + 顶部内高光 + 可选标题图标/装饰）、`OptionChip`（种植牌：选中阳光金描边 + `ic_check`）、`ColorPetal`（陶瓷色块：奶油外圈 + 内高光 + 选中深绿描边）；设置页七块全部改为 `SoftCard`（种植模式 2×2 种植牌、习惯/任务/心情/花肥/偏好/清除），列表行去卡片化改手账分隔线、行内操作按钮改圆形奶油小章，心情映射换花瓣色块；图鉴卡片改奶油纸 + 解锁阳光金描边；种花页勾选行/心情牌/已种花卡片统一纸材质。证据 `docs/evidence/M6-visual/soft3d-botanical-2026-11-30/`。
- 2026-11-30：按钮七层质感：`ThemeButtonSkin` 定义 CREAM/MINT/GOLD/CORAL/DISABLED 五套皮肤（body/depth/outline/inner/text），`AppButton` 重写为「环境投影 → 底部厚度 → 外描边 → 主体 → 内描边 → 顶部高光 → 内容」七层嵌套 Row（宽度由内容撑开，不再依赖固定宽度），按压改为 `scale 0.972 + translateY 1`（`TAP_MS` 缓动）；新增 `SoftChip` 让主页提示条与按钮同族；禁用态保留厚度与描边并退成暖米色。证据 `docs/evidence/M6-visual/mint-sunshine-2026-11-30/`（home/settings/plant/catalog）。
- 2026-11-30：Mint Sunshine 设计系统落地：新增 `docs/design/Mint-Sunshine-设计系统.md`；`Theme.ets` 对齐规范色板（Mint `#91D5B1`/`#399B70`、Cream `#FFFDF5`/`#FFF6E5`/`#FFFEFA`、Sunshine `#FFD36E`、Sakura `#F3B8C4`），新增 `ThemeShadow`（SOFT/CARD/POP/NONE）、`ThemeRadius.INPUT/CARD/DIALOG`、`ThemeIcon`、`ThemeColor.TEXT_ON_FILLED`；主按钮改为薄荷底 + 深绿字 `#23543F`（规范白字在 `#91D5B1` 上仅 1.6:1，不可读）；新增原创双色 SVG 图标系统 15 枚（`rawfile` 同级 `base/media/ic_*.svg`）与 `AppIcon`；`AppButton` 支持图标/阳光金变体/禁用态暖米底/系统按压反馈；`Card` 改奶油卡 20 圆角 + 细描边 + 柔和投影；新增 `NavBackButton` 统一子页返回；备注输入聚焦换薄荷描边；证据 `docs/evidence/M6-visual/mint-sunshine-2026-11-30/`（含 `icons.html` 图标总览）。
- 2026-12-01：应用图标换成手绘「日历花园」插画：新增 `tools/icon/make_app_icon.py`（源图 → `background.png` 1024² 奶油柔光渐变 + `foreground.png` 1024² 透明主体 80% 安全区 + `startIcon.png` 152² + `docs/design/app-icon-preview.png` 双遮罩验收图），AppScope 与 entry 两处 media 同步；桌面显示名 `EntryAbility_label` 由 `label` 改为「日历花园」，`AppScope/app_name` 同步；源图留档 `docs/design/app-icon-source.png`。模拟器桌面已确认图标与名称。证据 `docs/evidence/M6-visual/app-icon-2026-12-01/`。
- 2026-12-01：开屏/引导按 Penpot 原型 01–03 重做，并删除原型 04「引导③ · 花开视频」页：`SplashView` 改为云海 + 原型导出的 `god_splash_island` 岛图 + 「日历花园 / Garden of Days」（无圆点）；`OnboardingView` 收口为 2 页（「播下种子」岛图 + 种子组、「花园种下每一天」花株 + 「进入花园」），版式按 390×844 以底部安全区锚定（标题 26、正文 14、圆点 7、按钮 166×46 `#6E9B7E`），移除视频页、顶部页码与「无缝进入 3D 花园」；`Theme` 新增 `ThemeFont.HERO` 与 `ONBOARD_*` 色板；资产经 Penpot MCP `export_shape` 导出（`god_splash_island.png` 1400×1400、`god_onboard_flower.png` 1200×1500、`god_onboard_seed.png` 520×744，由导出的 SVG 4× 栅格化；天空装饰 `god_sky_islands.png`/`god_sky_deco.png` 由 `bg-islands`/`sky-deco` 组 SVG 3× 栅格化）；`Index.ONBOARDING_LAST_INDEX=1`，设置页提示改「2 页」。2026-12-01 补：末页「进入花园」改回设计系统 `AppButton`（MINT 七层皮肤 + `minWidth 166`，`AppButton` 新增 `minWidth` 属性），与主页「今日种花」等主按钮同一材质，删除 `ONBOARD_BUTTON*` 专用色与手绘胶囊。证据 `docs/evidence/M6-visual/onboarding-2026-12-01/`。
- 2026-12-01：图鉴采集闭环可用性验证（x86_64 模拟器 / API 26）：打卡种花 → 白雏菊首模式解锁（图鉴 1/9）→ 详情（花语/条件/首次解锁）→ `seen=true` → 冷启动后仍 1/9，绽放奖励幂等（花肥 4 不重复）；证据 `docs/evidence/catalog-2026-12-01/`（含 `prefs-after-plant.xml`、`hilog-plant.log`、Vitest 27 文件/412 用例）。结论：核心采集闭环可用；待决策/待修 = 解锁无用户提示（`newlyUnlocked` 被计划丢弃）、稀有花只存在于图鉴（`flowerIdForMode` 固定四花，无种植/展示回报）、`seen` 无消费方、未解锁 common 卡片未按 M4 §8 显示解锁提示（契约冲突）、稀有 30/100 天无端到端验证路径、PROBE HUD 把设置/图鉴挤出屏幕；修复计划见 summary §6。
- 2026-12-01：M7 契约冻结（`docs/M7-数据备份与月份浏览接口.md`，未实现）：确认年份总览（12 月卡片 + 统计）由 V1.5 前移 V1；花园支持切月，历史月只读查看 + 允许补救、不允许种花；数据导出为全量 ZIP（`manifest.json` + `days/YYYY-MM.json` + settings/wallet/catalog/dictionary + `days.csv`，`formatVersion` 独立于 `schemaVersion`）；导入只预留格式、整包覆盖、设备级字段保留本地；月份为 `dateKey` 派生视图，不新增 Preferences 键。技术路线 v2.20、开发路线 v3.3 同步。
- 2026-12-02：M7 导入 UI 落地：设置页「数据备份」新增「导入数据（ZIP）」；`BackupService.pickAndParseBackup` 走 picker.select → 复制沙箱 → `getOriginalSize ≤ 50MB` → `decompressFile` → 递归读文本 → `parseBackup`；确认弹窗显示范围/条数/花肥/图鉴/警告，`replaceAll` 成功后发 `god_shell_reset` 重跑 `AppBootstrap`。模拟器导入 419 天压力包 `docs/evidence/M7-backup/GardenOfDays-backup-2026-12-02_1326.zip`：花肥 422、图鉴 9/9、2025 年 115 天、2026 年 304 天、11 月花园 28 朵、备注可读；同时修复年份统计条切换年份后不刷新（成员 `@Builder` 数值参数改用内联）。技术路线 v2.21、M7 接口 v1.3、M7 实现架构 v1.1 同步。
- 2026-12-02：职场忙碌型用户模拟测试（角色模拟，非成品试用）产出 `docs/UX-职场忙碌型用户-问题映射与改进方案.md` v1.0：8 项观察均给出代码依据（不可补录、空槽点击无反馈、无提醒、备注仅当天可改、打卡固定白雏菊、稀有花无种植入口、无月度流水、缺日不枯萎）；映射为 F1 空槽可点+次日宽限补种、F2 可关闭晚间提醒、F3 月度流水+备注回溯、F4/F5 花种归属与图鉴回路、F6–F8 待评估；列 6 项待决策（宽限窗口、提醒默认、打卡花种、备注窗口、`late` 字段、小组件）。**未改代码、未改 V1 范围**；其中 `flowerIdForMode('checkin')` 固定 `daisy` 与 `技术路线与约束 §4.1`「随机基础花种」冲突，按 `AGENTS.md §11` 待决策（D3）。
- 2026-12-02：年轻学生型用户模拟测试（21 岁大学生，角色模拟）并入职场报告，产出 `docs/UX-用户模拟测试-总报告.md` v1.0（职场 v1.0 归档，状态行指向总报告）：两份模拟合并去重后共 19 项观察，均给代码依据；新增发现 = 引导文案「在花园中选择一块土地」与自动落槽实现不符（`OnboardingView`）、空槽全无日期标签只有花有 `MM-DD`（`GardenLabels` 上限 12）、连续天数有计算无展示（`domain/streak.ts` 无 UI 消费方，稀有花 30/100 天成黑箱）、4s `full` + 1.2s 推镜的第五天疲劳、解锁静默（`newlyUnlocked` 丢弃）、30 天月份第 31 土槽空置无标签（`buildMonthlyLayout` 只建当月 cell，非 31 天月份末尾都会空）、种花结束无收束（特写不自动拉回）；同时修正学生记忆与代码事实（完全没种 = 空槽不枯萎，枯萎只发生在「种了没养开」；补救≠补种）→ 判为「空槽/枯萎语义未区分」的可见性问题。映射为 F1 空槽可读+次日宽限补种、F2 可关闭提醒、F3 花种归属+图鉴回路+解锁可见、F4 月度流水+备注回溯、F5 生长仪式成本控制（红线内不缩短）、F6 首次体验闭环、F7 设置信息架构、F8 分享长图、F9 小组件、F10 多模式并存，另列 P3 快修 6 项与不做清单；待决策扩到 D1–D10（新增备注字数、提醒时间范围、动画疲劳解法、F3/F4 范围归属）。**未改代码、未改 V1 范围**。
- 2026-12-02：花朵出现机制设计 `docs/design/花朵出现机制.md` v1.0（提案，未改代码）：面向 9 种花 × 10 色（`MOOD_PICKER_COLOR_IDS`，去 mint/sage）。结论 = 双轴：花种由「日期确定性伪随机 + 已解锁 common 池」决定（`splitmix32(dayOrdinal(dateKey))`，排除昨天 + 近 7 天同种 <2；连续 7/14/21 天投放 tulip/forget_me_not/bellflower；rare 不进池，只在连续 30/100 倍数当天出现，允许习惯/任务当天“升华”一次）；花色由模式决定（心情映射色 / 习惯任务项色 / 打卡按 12 个月三色系 + 排除昨天），语义色不参与冷却。90 组合实际可达 72（7 common×10 + 2 rare×1），图鉴仍只收 9 种、颜色只在详情展示。补渲染契约：`FlowerVisualCatalog.resolveFor()` 现忽略 `colorId`，需按 `mat_<species>_<color>` 返回并保留基准色兜底；资源推荐 9 GLB + 10 材质（非 90 GLB），同屏材质 ≤16、LRU。列 D1–D7 待决策（花种轴、投放顺序、打卡色、稀有升华、图鉴色、资源形态、当天换色）与 20 条纯函数测试；`技术路线 §4.1`「打卡随机花种」由此落地为确定性轮换。
- 2026-12-03：花朵出现机制**纯逻辑落地**（未接 UI/3D，`plantFlow`/`flowerIdForMode` 未改，V1 范围未改）：核对 `E:\AI\mcp\blender\output\colors\manifest.csv` = 9 品种 × 10 colorway（Original + 调色板中排除最接近原色的 9 色）共 90 GLB；新增 `data/FlowerColorways.ts`（10 语义色、`colorwayIdFor` 跳过/未知→`original`、`colorwayFileOf` → `models/colors/<Base>/GardenOfDays_<Base>_<colorway>.glb`）与 `domain/flowerPick.ts`（`speciesPool`、`pendingNewSpecies`、`bloomedAtCreation`、`rareFlowerForStreak`、`streakDeliveryIds`、`monthPaletteFor`、`pickFlower`、`rareUpgradeForBloom`；splitmix32 + UTC 日序号、排除昨天 + 7 天频次、组合 7 天冷却、打卡 12 月三色系）。测试 `tests/domain/flowerPick.test.ts` 25 例 + `tests/data/flowerColorways.test.ts` 8 例全过，全仓 `npm test` 35 文件/508 例通过；设计文档升 v1.1（补 §1.2b 资产现状、§4.6 金样本改实际输出、渲染契约改为 90 GLB 懒加载、D6 改“先用 90 GLB”）。
- 2026-12-03：UX 提案 + 花朵机制接入页面（V1 范围按 `docs/技术路线与约束.md` v2.22 前移 F1/F2/F3/F4/F5/F6/F8）：新增 `domain/grace.ts`（空槽四分支、次日 12:00 补种）、`features/archive/**`（月度流水/搜索/补记标记）、`features/share/**`（月度长图预览/PNG 保存/系统分享）、`ReminderService`（`reminderAgentManager` 日历提醒 + `PUBLISH_AGENT_REMINDER`）；`PlantPage` 支持 `targetDayKey`，补记写 `late` 且播 `stage`，创建态只预告花色不预告花种；`GardenPage` 空槽弹窗、连续天数/里程碑提示、生长字幕与解锁卡；`DayDetailDialog` 显示花名·花色、7 天改备注、补记；`CatalogPage/Model` 三态（未解锁/已解锁未种到/已种到）+ 稀有进度 + 可见颜色；`Dto` schema v2（可选 `late`、提醒字段）、备注 100→200；备份 CSV 增 `colorId/late`，v1 包兼容；Vitest 38 文件/541 例、`assembleHap` 通过；模拟器实测流水/图鉴/种花已种态/设置花园卡。
- 2026-12-03：修复花园顶部右侧按钮被长提示条挤出屏幕：提示条从固定宽度子项改为 `layoutWeight(1)` 的居中容器，`SoftChip` 增加 `maxWidth:100%` 与 `textOverflow(Ellipsis)`，右侧设置/图鉴/月份/记录恢复 16vp 边距；同时把里程碑提示压缩为「再 N 天 · 山茶会开 / 樱花会开」「再种 N 天 · 图鉴 +1」和「轻触花朵看记录」，避免短屏省略。证据 `docs/evidence/M6-visual/garden-topbar-fix-2026-12-03.png`。
- 2026-12-03：M8 桌面卡片 + F2 提醒补齐：F9 由 V1.5 前移 V1（裁决：`FormExtensionAbility` 无窗口、不参与导航，单 UIAbility 红线保持）；新增 `features/card/**`（`TodayCard` 2×2/2×4、`GardenFormAbility` 只读快照、`CardBridge` 批量 `updateForm`、`features/card/pure/cardModel` 纯函数）、`form_config.json` 与 `module.json5` form 扩展；卡片显示今日状态/本月朵数/连续天数/提醒时间，CTA 用七层薄荷按钮（与 `AppButton` 同族），点击 `router` 带 `target=plant`，`EntryAbility` 写入 `god_launch_target`，`Index` 在 HOME 后消费并跳过开屏；提醒改为 `nextReminderAt` 一次性日历提醒，种花/冷启动/回前台/导入后重挂，`reminderId` 转设备级（导入/清除重置）；新增 `docs/M8-桌面卡片与提醒接口.md`、技术路线 v2.23。Vitest 40 文件/558 例、`assembleHap` 通过（35.64 MB）；模拟器实测卡片 2×2/2×4、桌面预览、点击冷启动 `minMs=0` 直达种花页、`card refresh pushed=2`；模拟器提醒服务配额为 0（`1700002`）且通知未授权，真实到达标“待真机”，失败回弹与文案已验证；证据 `docs/evidence/M8/`。
- 2026-12-03：花朵出现机制**接入**（未改页面 UI，未改 V1 范围）：90 个 colorway GLB（15.15 MB）拷入 `rawfile/models/colors/`；`FlowerVisualCatalog.resolveFor()` 改按 `colorwayIdFor/colorwayFileOf` 返回 `models/colors/<Base>/...`，跳过色/未知色回落 Original，`entry.lodFiles` 默认 Original；`plantFlow.planPlantSubmit` 创建日调用 `pickFlower`（日期池/月度色系/新花保底/稀有），习惯/任务当天养到绽放时 `rareUpgradeForBloom` 升级山茶/樱花；`bootstrapPlan.planStreakDeliveries` 并入 `planUnlocks`，7/14/21 天写图鉴（已解锁阈值跳过，不额外顺延）；`flowerIdForMode`/`colorIdForPlant` 仅保留给 `PlantPage` 旧预览。测试 `plantFlow` 25 例、`bootstrapPlan` 13 例、`catalog` 13 例等全仓 35 文件/513 例通过，`assembleHap` BUILD SUCCESSFUL（HAP 36.9 MB）。`ArkGarden3D.ensureVisualTemplates` 对同一 colorway 路径只加载 LOD0，LOD1/2 复用同一模板（x86_64 模拟器实测 2 朵花由 6 次加载降为 2 次）。模拟器点“种下今日的花”实测：`plant submit ok` 后按 `cosmos + rose` 加载 `models/colors/Cosmos/GardenOfDays_Cosmos_rose.glb` 并完成 3967ms 生长，花园出现玫瑰色波斯菊；证据 `docs/evidence/flowers-2026-12/`。待办：页面预览改走 pick、图鉴解锁卡/红点、31 个 colorway 模板的内存/LOD 实测。
- 2026-12-03：删除水青色 `aqua #A8CFC0`（原型 + 代码同步）：Penpot 设置页 `06 设置/06b/06c` 各删 2 个 `ColorPetal / aqua`、母版删 1 个，后续色块左移补位（行距 32.6、母版 40）；代码侧 `FLOWER_COLORWAY_IDS`/`MOOD_PICKER_COLOR_IDS` 10→9、`MOOD_COLOR_IDS` 12→11、`ThemeMoodColor.AQUA` 删除、默认「平静」改为蜜桃 `peach`、月度色系 3/6/7 月改为丁香/蜜桃/琥珀；删 `rawfile/models/colors/*/GardenOfDays_*_aqua.glb` 共 9 个（90→81 GLB）；`sanitizeSettings` 将已保存的非法色回落到该心情默认色，历史记录 `colorId=aqua` 仍按 Original 安全渲染。测试 40 文件/558 例通过。
- 2026-12-03：调色板饱和度修订（Blender 资产 + 代码同步）：按 Lab 色度 C* 体检 9 色，`blue` C* 10.9（全盘最灰的「雾蓝」）→`#73B6DC` 28.0 并压深 L* 78→71，`sky` 12.4→`#9ED6EC` 20.9，`violet` 21.7→`#BFA7D6` 27.1，`lilac` 22.0→`#DBBCE6` 25.0；`amber/coral/peach/rose/sand` 五色 C* 已在 24–55，不动。`blue` 与 `sky` 的 ΔE 由 5.4 拉到 14.8。勿忘我跳过色随之由 `blue` 改为 `sky`（新 `blue` 已与原色拉开），资产仍 81 个：新增 `ForgetMeNot_blue.glb`、删除 `ForgetMeNot_sky.glb`，其余同名覆盖；`FlowerColorways`/`ThemeMoodColor`/`花朵出现机制 §1.2` 表与 `flowerColorways.test.ts` 同步。
- 2026-12-03：分享长图改走 ShareKit 系统分享面板：`SharePage.shareImage` 先 `componentSnapshot` 生成 PNG 写入应用目录，再用 `systemShare.SharedData`（UTD `general.png`、`fileUri`、标题与统计描述）+ `ShareController.show(..., previewMode DETAIL, selectionMode SINGLE)` 拉起系统面板，`shareCompleted` 记录目标渠道；面板不可用时回落到 `startAbility`「用其他应用打开」（`ohos.want.action.viewData` + `FLAG_AUTH_READ_URI_PERMISSION` + `ohos.ability.params.showDefaultPicker:true`）。删除分享后自家「已打开系统分享」弹窗，按钮进入生成态，页脚提示改为「可保存至图库」。模拟器（x86_64 / API 26）实测面板弹出、预览 147.72 KB 长图、华为分享/复制/保存至图库/打印/添加至中转站可用；微信目标待真机（模拟器未装微信）。
- 2026-12-03：**AI 回顾（M9）落地**，月度/年度回顾由 V1.5 前移 V1：新增 `data/AiDto`（AiSettings/AiReview + 清洗）、`domain/aiReview`（事实聚合/提示词/解析/依据分组，17 例 Vitest）、`core/AiReviewService`（`@kit.NetworkKit` HTTP，OpenAI 兼容，默认 DeepSeek）、`features/review/**`（ReviewPage 六态、ReviewListPage、reviewModel）；Repository 新增 `god:ai_settings` / `god:ai_reviews` 两键（设备级，不进备份；导入保留 Key、清空回顾）；设置页新增「AI 回顾」卡（语气/篇幅/API Key 内联面板 + 已生成列表），记录页加 AI 入口卡、年份总览加「年度回顾 ›」、分享页加「带上回顾短句」、日详情备注提示同步。原型偏差：不实现「自动生成」与「生成位置（仅本机）」（与自带 Key 相矛盾）；「补一句我自己的话」与年度长图留待 V1.5。`npm test` 42 文件/579 例、`assembleHap` 通过；模拟器实测入口卡→无 Key 态→设置→语气/Key 面板→已生成列表空态→年度入口；真实生成待有效 Key。契约 `docs/M9-AI回顾接口.md`。
- 2026-12-03：备份导出改走同一 ShareKit 面板：`exportBackup` 不再 `DocumentViewPicker.save`，ZIP 生成后保留在 `cacheDir/god_backup/<folderName>.zip`（下次导出前清理），返回值增加 `filePath`；`BackupCard.runExport` 成功即 `systemShare.ShareController.show`（UTD `general.zip-archive`、标题为文件名、描述注明明文），面板不可用回落 `startAbility`「用其他应用打开」；移除 `picker-cancelled` 错误码与导出成功弹窗，按钮改「导出并分享 ZIP」，卡片副标题注明「导出 ZIP 分享」。模拟器实测面板显示 ZIP 卡片与复制/另存为/添加至中转站、华为分享；证据 `docs/evidence/share-2026-12-03/`（`backup-zip-panel-2026-12-03.jpeg`、`backup-card-2026-12-03.jpeg`）。待真机验证微信/另存为路径。
- 2026-12-03：年轻学生型用户模拟测试（21 岁本科生，角色模拟，30 天 12-03→01-01）产出 `docs/UX-年轻学生型用户-模拟测试-2026-12-03.md` v1.0：基于 12-03 版复测 F1–F9/M7/M9；首周 7 天白雏菊（第 8 天才见郁金香）、补种 12:00 截止与夜猫子作息冲突、跨月空岛/年份默认新年导致「数据丢了」错觉、特写无「看整月」且返回键直接退出、分享长图为圆点日历、四模式入口在设置第三张卡、花肥按钮无响应为主要问题；建议补种到 24:00、一键全景+手势提示、种花页四模式 chip；**未改代码、未改 V1 范围**。

## 2. 不可违反的路线

1. **原生 HarmonyOS**：不使用 Cocos、Unity、Godot、JSVM 或任何游戏引擎。
2. **全 ArkUI**：所有页面、弹窗、列表、输入、动效由 ArkUI 渲染；不使用引擎 UI。
3. **单 UIAbility / 单窗口**：页面导航用 `Navigation` / `NavPathStack`；禁止用多个 Ability 或重建根页面实现导航。
4. **3D 分层**：花园使用 `Component3D` + glTF；UI 是 ArkUI 覆盖层，3D 不参与业务。
5. **GLES 仅兜底**：ArkGraphics3D 门禁失败或预算不达标才启用；C++ 只做渲染。
6. **美术管线**：所有 3D 资源由 Blender 自制导出 glTF/GLB；不使用来源不明素材。
7. **弹窗统一管理**：`DialogManager` 负责层级、遮罩、返回键；页面不得自行堆叠覆盖层。
8. **列表虚拟化**：`List`/`Grid` + `LazyForEach` + `cachedCount`；禁止一次性创建全部条目。
9. **原生输入**：使用 `TextInput`；不自绘键盘、不再有键盘桥。
10. **数据唯一入口**：Repository + Preferences；UI 不得直接读写存储。
11. **生长动画**：glTF clip 3000–5000ms，不可跳过、不可缩短；速度扩展点预留，V1 不暴露。
12. **演示口径**：模拟器 x86_64 为主；结论可量化并标注环境；真机结论单独标注。
13. **测试双轨**：Vitest 只测纯逻辑（`domain/`、`data/` 无系统依赖模块、`three/pure/**`、`features/**/pure/*.ts`）；hypium 负责集成/UI/3D 冒烟。

## 3. V1 范围（已确认）

- 开屏 + 首次引导。
- 3D 渲染的 2.5D 花园主视图（glTF 低模花 + 透视相机）。
- 四种种花模式：每日打卡、自定义习惯、每日任务清单、心情记录。
- 花朵生长动画（3–5 秒）。
- 设置页：模式切换、习惯配置、任务配置、心情↔花色映射、花肥库存、音效/省电。
- 图鉴（9 种花，普通剪影 + 稀有“?”；2026-11-29 按已交付资产收口）。
- 桌面卡片（F9，2026-12-03 由 V1.5 前移）：2×2/2×4，今日状态/本月朵数/连续天数/提醒时间，点击进种花页。
- 断签枯萎 + 花肥补救（不限时间，越晚越贵）。
- 本地数据 Repository。
- AI 回顾（月度/年度，用户自带 Key、手动触发，`docs/M9-AI回顾接口.md`）。

V1.5：分享模板完善、桌面小组件、有机布局、图鉴扩充、回顾可编辑与自动生成（月度/年度回顾已前移 V1）。V2：账号与云同步。

范围变更必须同时更新 `docs/技术路线与约束.md`。

## 4. 工程结构（目标）

```text
AppScope/
entry/src/main/ets/
  entryability/        EntryAbility
  pages/               Index / Garden / Plant / Catalog / Settings
  components/          通用 UI
  features/            plant / garden / catalog / settings / onboarding
  core/                Navigation / DialogManager / Theme / SafeArea / Timer / EventBus
  domain/              纯 TS 业务规则（Vitest）
  data/                Repository / Preferences / DTO / Migration / BackupPack
  three/               Garden3D / FlowerNode / GrowthAnimator / ChunkManager / Raycast
entry/src/main/resources/
  base/element/        颜色、字号、字符串
  base/media/          图标、贴图
  rawfile/models/      *.glb
  rawfile/textures/    *.png
entry/src/ohosTest/    hypium 测试
tests/domain/          Vitest（仓库根，不在 entry 内）
tests/data/            Vitest（data/ 纯模块，无系统依赖）
docs/
```

规则：

- `domain/` 不得 import ArkUI/3D/Preferences。
- 页面只依赖 Repository、domain、DialogManager、Garden3D 接口。
- 新增依赖、目录或工具链前先更新文档。

## 5. 架构规则

- **Navigation**：`NavigationController` 持有 `NavPathStack`；页面不得直接 `router` 跳转或重建根页面。
- **DialogManager**：模态遮罩唯一；同一时刻只有最上层可交互；关闭顺序“内容 → 遮罩”。
- **VirtualList**：固定行高；复用条目完整 reset；滚动中不得持续创建。
- **Garden3D**：分块、裁剪、LOD、节点复用、透明排序、raycast；不解析业务。
- **GrowthAnimator**：播放 `grow` clip；输入阻断；切后台暂停；不可跳过。
- **数据**：Preferences 键前缀 `god:`；`schemaVersion` 迁移；200ms 防抖；后台 flush；幂等。月份/年统计为派生视图，不落盘；数据备份导出只读快照，导入一次 `replaceAll` 提交。
- **安全区**：状态栏/导航条/挖孔避让；3D 与 UI 均适配。
- **性能**：预算参数化；不每帧改材质；不默认全屏 Bloom；不启用实时阴影。

## 6. 编码约定

- ArkTS / `.ets`；新代码按严格类型编写，避免 `any`。
- 类名 PascalCase；方法与变量 camelCase；常量 UPPER_SNAKE_CASE。
- 资源命名与目录一致；单 LOD 品种模型 `flower_<species>.glb`，多 LOD 雏菊 `flower_daisy_c{0|1|2}_lod<0|1|2>.glb`；动画 `grow`/`idle`/`withered`。
- 不写无意义注释；只在意图不显然、协议约束、平台坑位写注释。
- 不引入未确认的第三方库；不提交密钥、签名、Token、设备信息。
- 不修改生成目录（`oh_modules/`、`.hvigor/`、`build/`、`.cxx/`）。
- 领域代码保持 ArkTS 兼容子集，确保可被 `.ets` 引用且可被 Vitest 测试。

## 7. 构建与运行

1. 用 DevEco Studio 26.0 打开 `E:\code\huawei\GardenOfDays`。
2. 核对 `targetSdkVersion 26.0.0`、`compatibleSdkVersion 6.1.1(24)`、ABI `arm64-v8a` + `x86_64`。
3. 配置签名（自动或手动）；密钥/证书不入库。
4. 选择 x86_64 模拟器（HarmonyOS 7.0 / API 26）运行。
5. 构建产物、`.hvigor/`、`oh_modules/`、`.cxx/`、`local.properties` 不入库。
6. 不引入 Cocos 构建链、JSVM、Cocos MCP。

命令行构建（必须显式设置环境变量）：

```powershell
$env:NODE_HOME='C:\Program Files\nodejs'
$env:DEVECO_SDK_HOME='D:\apps\Huawei\DevEco Studio\sdk'
& 'D:\apps\Huawei\DevEco Studio\tools\hvigor\bin\hvigorw.bat' --mode module -p product=default -p module=entry@default assembleHap
```

模拟器安装（unsigned HAP 实测可用）：

```powershell
& 'D:\apps\Huawei\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe' install -r 'entry\build\default\outputs\default\entry-default-unsigned.hap'
```

领域测试：

```powershell
npm test          # Vitest（领域 + 纯逻辑）
npm run test:watch
```

集成测试：DevEco 运行 `entry/src/ohosTest`。

## 8. 验证要求

- 完成一个模块后至少确认：DevEco 构建无报错、目标页面在模拟器可运行。
- 3D/性能改动必须记录到 `docs/技术路线与约束.md` 的“性能记录”，标注环境（模拟器 / 真机）。
- 指标：帧时长分布、节点数、三角面、纹理/内存；DrawCall 取不到时用系统 Profiler 并标注。
- 模拟器数据不得冒充真机；真机项标注“待真机”。
- 验收清单以 `docs/技术路线与约束.md` 为准。

## 9. 禁止事项

- 禁止引入任何游戏引擎或引擎运行时。
- 禁止全 ArkUI 之外的可见 UI（例如自绘窗口/引擎画布承担 UI）。
- 禁止用多个 Ability 或重建根页面做导航。
- 禁止无虚拟列表直接堆条目。
- 禁止 UI 直接调用 Preferences 或数据底层。
- 禁止在 `domain/` 中 import ArkUI/3D/Preferences。
- 禁止跳过或缩短生长动画。
- 禁止把模拟器结论写成未标注环境的性能结论。
- 禁止使用来源不明的模型/贴图/音频。
- 禁止未经确认扩大或缩减 V1 范围。

## 10. 当前阻塞与待办

- `Component3D` 与 `Navigation` 同页在 x86_64 模拟器黑屏；独立根页面可见；真机待复核。M3 决议根页 `if/else` 互斥渲染，**spike 已通过**（2026-11-16，证据 `docs/evidence/M3/spike/`）。
- 花园内**禁止**用 `displaySync` 每帧写相机/节点：模拟器实测会令 `Component3D` 黑屏且重建/重启不恢复；相机只由手势、聚焦、阶段过渡驱动。
- `Scene.load($rawfile(...))` 返回空场景；已改为复制到应用沙箱后按绝对路径加载。
- 单花 GLB、`grow`、doubleSided/emissive 已可见；365/分块/LOD/raycast 已在探针实现，待接真实花园与 G2 收口。
- 365 朵克隆的节点/帧时长/内存预算未校准；M3 口径先收 28 可见槽位（节点 365、LOD0 6888 tris）。
- GLES 兜底的触发阈值未定义（待 M0 指标）。
- Vitest：40 文件 / 558 用例（M2 + M3 + M4 + 九种花 + M8 卡片/提醒纯逻辑；`features/**/pure` 已纳入覆盖率）；hypium 冒烟 4/4 未回归。
- M4：实现完成（见 `docs/evidence/M4/summary-2026-11-16.md`）；待办 = 真机 A8/A9、API 24 `fill` 兼容复核、真实音效、`idle` 运行时播放。
- 九种花：图鉴图由 Blender 2.5D 正交相机渲染并接入模拟器验证；花园按 flowerId 加载对应 GLB（模板根节点 `<Species>_Root`），生长使用各 GLB 自带 120 帧 `Animation`。待办 = 各品种枯萎资产、单 LOD 预算实测。
- 场景资产（M5）：`temp.blend` 重建雏菊 3 色 ×3 LOD + 枯萎、环境场景包（草地/土床/草簇/石/木牌/远山）、512 图集；证据 `docs/evidence/M5/env/`。2026-11-25 起花园改用 `monthly_garden.glb`（31 槽 8×4 月度岛屿，152 节点 / 14472 tris），程序化环境瓦片不再挂载。待办 = 模拟器加载、节点/三角面预算实测、真机观感。
- M3：实现完成（见 `docs/evidence/M3/summary-2026-11-16.md`）；待办 = 真机 A8/A9、glow BLEND alpha（当前 `GLOW_ENABLED=false`）、`idle` 运行时播放。
- M1：`ProbeM1` 已验证导航/弹窗/列表/数据/Noop3D；`DialogManager` 确认回调与 token 多页 attach 已在 M4 落地。
- M1 平台坑：成员 `@Builder` 内容不随 `@State` 刷新（本机 API 26 实测）；页面状态展示用内联 UI 或子组件 `@Prop`。
- M2 前待定：已决（2026-11-16）note ≤100 字符（按码点）、ledger 保留最近 200 条（`starter` 永久保留）、习惯/任务超 5 项按数组顺序截前 5 并重排 order；系统备份开关（`allowToBackupRestore`）产品口径仍待定。
- 真机缺席：M0-B 与“3D + Navigation 同页”真机结论待补。
- M4 遗留（reviewer P2）：grow 启动前切后台的暂停竞态、补救 `dataBusy` 期间返回键可退出、`advanceStage` dispose 悬空 Promise；目前靠人工验证未自动化。
- API 24：M4/M3 的 `Shape.fill` 构建告警标注 since 26；API 26 模拟器已验证，API 24 设备未验证。
- M7：已实现（`docs/M7-实现架构.md` v1.1）——`domain/monthKey`、`features/garden/pure/monthView`、`data/BackupPack`（导出/解析）、`IDataRepository.replaceAll`、`BackupService`（导出 + `pickAndParseBackup`）、设置页备份卡（导出/导入）、`YearViewPage` + 外壳 `gardenMonth` + GardenPage 月份窗口/只读矩阵/跨月补救。导入 UI 已落地并用 419 天压力包验证。
- M7 待验证：真机 picker 取消/同名/权限路径、损坏包/超 50MB/路径穿越的负向手测、导入中切后台竞态、同页切月时 3D 槽位复用与相机跳动、`god:days` 体积阈值（2MB / 5000 条）。
- 跨月补救 P1（`docs/evidence/repair-2026-12-01/summary-2026-12-01.md` 问题 2）由 M7 月份视图关闭，实现后需回归 11-30 枯萎 → 切 11 月 → 补救 → 花肥角标。

## 11. Agent 工作流

1. 先读 `docs/技术路线与约束.md`、`docs/开发路线拆解.md`、本文件；涉及美术时再读管线文档。
2. 明确任务属于 M0–M7 与哪个模块。
3. 涉及架构、协议、数据模型、范围、验收标准的变化，先改文档，再实现。
4. 保持改动聚焦；不顺手重构无关代码。
5. 完成后运行可用的构建/测试；无法验证时明确说明原因。
6. 不主动提交 Git，除非用户明确要求。
7. 发现文档与实现冲突时，停下指出并请求决策。
