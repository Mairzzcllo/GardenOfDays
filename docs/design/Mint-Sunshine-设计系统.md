# Mint Sunshine 设计系统

> 唯一 UI 规范。颜色/字号/间距/圆角/阴影/图标/按钮/卡片/弹窗/动效以本文件与 `entry/src/main/ets/core/Theme.ets` 为准。
> 新增页面或组件前先读本文件；token 改动先改 `Theme.ets`，再同步 `base/element/color.json`、`base/element/float.json`。
> 定位：**Mint Sunshine — A Little Garden for Every Day.**

## 0. 关键词

清透 · 明亮 · 温暖 · 轻盈 · 柔和 · 鲜活 · 治愈 · 自然 · 梦幻 · 精致

不做：商务后台风、深色科技风、厚重拟物、玻璃拟态堆叠、荧光色、大面积纯黑。

## 1. 色彩

### 1.1 基础色板

| 语义 | Token | 值 | 用途 |
| --- | --- | --- | --- |
| 薄荷主色 | `ThemeColor.MINT` / `PRIMARY` | `#91B77F` | 主按钮底、选中态、进度 |
| 薄荷浅 | `MINT_LIGHT` | `#B8D9B4` | 主按钮主体、次级填充 |
| 薄荷柔 | `MINT_SOFT` | `#EAF2E4` | 选中行底、轻强调 |
| 深植物绿 | `MINT_DEEP` / `TEXT_PRIMARY` 附近 | `#55745A` | 标题、重要文字 |
| 鼠尾草绿 | `SOFT_SAGE` | `#A4BD82` | 次级强调、植物装饰 |
| 奶油底 | `CREAM_BG` / `BG_ROOT` | `#FFF9EB` / `#FFF6E7` | 页面底色 |
| 奶油面 | `CREAM_SURFACE` | `#FFF0D7` | 次级容器、输入底 |
| 奶油卡 | `CREAM_CARD` / `ThemePaper.BODY` | `#FFF9EB` | 卡片、弹窗纸面 |
| 暖米色 | `WARM_BEIGE` | `#EBCDAE` | 卡片底部厚度 |
| 奶油描边 | `BORDER` / `ThemePaper.OUTLINE` | `#F1D9B8` | 卡片与按钮外描边 |
| 阳光金 | `SUNSHINE` / `SUN` | `#FFD36E` | 奖励、成就、选中描边 |
| 阳光金浅 | `SUNSHINE_LIGHT` | `#FFE7A3` | 高亮底、徽章 |
| 阳光金深 | `SUNSHINE_DEEP` | `#F5B942` | 金色描边、图标内圈 |
| 樱花粉 | `SAKURA` | `#F3AAA3` | 花朵、情绪化装饰（少量） |
| 樱花浅 | `SAKURA_LIGHT` | `#F9D6DC` | 花瓣底 |

### 1.2 语义色（页面只允许用这些）

| Token | 值 | 说明 |
| --- | --- | --- |
| `BG_ROOT` | `#FFFDF5` | 兜底页面底 |
| `BG_SURFACE` | `#E6FFFEFA` | 药丸/次级按钮（90% 奶油白，透出天空） |
| `BG_SURFACE_ALT` | `#E6FFF6E5` | 次级容器 |
| `BG_RAISED` | `#F5FFFEFA` | 浮层、弹窗 |
| `BG_CONTROL` | `#E6F5EBD5` | 控件底（暖米） |
| `BG_SELECTED` | `#E6E9F5EC` | 选中行 |
| `BG_ACCENT_SOFT` | `#F0FFE7A3` | 金色提示底 |
| `BORDER` / `BORDER_SOFT` | `#EFE3CC` / `#F5EBD5` | 卡片/输入描边 |
| `BORDER_ACCENT` | `#FFE7A3` | 选中卡片描边 |
| `MASK` | `#5C243A2C` | 弹窗遮罩（深绿，非纯黑） |
| `TEXT_PRIMARY` | `#2F5341` | 标题/正文 |
| `TEXT_SECONDARY` | `#5E7866` | 次级正文、ghost 按钮文字 |
| `TEXT_MUTED` / `TEXT_FAINT` | `#7E9C88` / `#95AE9B` | 说明、占位 |
| `TEXT_ON_PRIMARY` | `#23543F` | **薄荷底上的文字** |
| `TEXT_ON_FILLED` | `#FFFDF5` | **危险色/深色底上的文字** |
| `ACCENT` | `#B4802A` | 可读金色文字 |
| `DANGER` | `#C9705E` | 危险操作 |
| `SUCCESS` | `#4E9E76` | 成功提示 |

### 1.3 对比度规则（对规范的必要修正）

规范给的「薄荷绿底 + `#FFF9ED` 白字」在 `#91D5B1` 上只有 **1.6:1**，不可读。
本项目约定：

- **实心薄荷按钮/药丸用深绿文字 `#23543F`**（对比度约 5.1:1，AA 通过）。
- **深色填充（危险、遮罩）用奶油白文字 `#FFFDF5`**。
- 12–13fp 的小字禁止压在 `#91D5B1` 以上亮度的底色上使用白字。

## 2. 字体

| Token | 值 | 用途 |
| --- | --- | --- |
| `DISPLAY` | 30 | 开屏/引导大标题 |
| `TITLE` | 20 | 页面标题 |
| `HEADLINE` | 17 | 卡片标题 |
| `BODY` | 14 | 正文、输入 |
| `LABEL` | 13 | 按钮、标签 |
| `CAPTION` | 12 | 说明 |
| `MICRO` | 11 | 辅注、药丸 |
| `TINY` | 10 | 极限小字（少用） |

规则：标题 `FontWeight.Bold`，卡片标题 `Medium`，正文 `Regular`；数字（日期/花肥）与正文同字号但加大字重以保证辨识。

## 3. 间距与圆角

- 间距 `ThemeSpace`：`XS 2 / SM 4 / MD 6 / LG 8 / XL 10 / XXL 12 / SECTION 16 / PAGE 16 / PAGE_WIDE 20`
- 页面左右边距统一 `PAGE`（16vp）；顶部用安全区 + `LG`；卡片之间 `SECTION`。
- 圆角 `ThemeRadius`：`SM 8 / MD 12 / INPUT 14 / LG 16 / CARD 20 / DIALOG 24 / PILL 999`
- 触控区 `ThemeIcon.TOUCH = 40vp`（返回按钮、图标按钮）。

## 4. 阴影

统一走 `ThemeShadow`，禁止手写 `shadow()`：

| Token | 参数 | 用途 |
| --- | --- | --- |
| `SOFT` | radius 16 / y 6 / `#142F5A3F` | 药丸、返回按钮、卡片 |
| `CARD` | radius 22 / y 8 / `#122F5A3F` | 大卡片（预留） |
| `POP` | radius 30 / y 12 / `#1C2F5A3F` | 弹窗、浮层（预留） |
| `NONE` | 全 0 透明 | 需要显式关闭投影时 |

## 5. 图标系统
位置：`entry/src/main/resources/base/media/ic_*.svg`

规范：

- 24×24 网格，四周留 1.5–2 单位安全边距。
- **双色填充**：主形深绿 `#2F5341`，体块薄荷 `#91D5B1`，体块浅薄荷 `#B8E5CC`，强调阳光金 `#FFD36E`，情绪点缀樱花 `#F3B8C4`。
- 圆角端点（`stroke-linecap="round"`），线宽 1.5–2.6；同一图标内不超过两种线宽。
- 颜色已烘焙进 SVG，**不使用 `fillColor` 覆盖**；需要弱化时整体降透明度（`AppIcon.dimmed` / `.opacity`）。
- 显示尺寸：`SM 14`（内联文字旁）、`MD 16`、`LG 20`（按钮/返回）、`XL 24`（空状态/徽章）。小于 16vp 时必须用简化造型（例如图鉴用摊开的书，不用带页边的合上的书）。

现有图标：

| 文件 | 含义 | 使用位置 |
| --- | --- | --- |
| `ic_drop` | 花肥/浇灌 | 主页花肥药丸、设置页花肥徽章 |
| `ic_gear` | 设置 | 主页右上 |
| `ic_book` | 图鉴 | 主页右上 |
| `ic_sprout` | 种花 | 主页「今日种花」 |
| `ic_flower` | 花/图鉴徽章/空状态 | 图鉴已解锁计数、EmptyState |
| `ic_arrow_left` | 返回 | `NavBackButton` |
| `ic_chevron_right` | 进入详情 | 列表行 |
| `ic_arrow_right` | 向右/下一年 | 年份总览切换（`ic_arrow_left` 的镜像） |
| `ic_export` | 导出/备份 | 设置页「数据备份」 |
| `ic_close` | 关闭 | 弹窗 |
| `ic_plus` | 新增 | 设置页新增习惯/任务（预留） |
| `ic_calendar` | 日期 | 预留 |
| `ic_mood` | 心情记录 | 预留 |
| `ic_check` | 打卡/完成 | 预留 |
| `ic_list` | 任务清单 | 预留 |
| `ic_sun` | 连续天数/阳光 | 预留 |
| `ic_heart` | 喜爱/心情 | 预留 |

新增图标必须同风格：先画 24 网格→统一线宽→只取调色板中的颜色→在奶油底与薄荷底都自测。

### 5.1 应用图标（桌面 / 启动）

- 资产：`AppScope/resources/base/media/` 与 `entry/src/main/resources/base/media/` 两处同名同内容（`background.png` 1024²、`foreground.png` 1024²、`startIcon.png` 152²），入口 `layered_image.json`（`$media:layered_image`）。
- 制作：`python tools/icon/make_app_icon.py <源图.png>`，源图留档 `docs/design/app-icon-source.png`，验收图 `docs/design/app-icon-preview.png`（圆角 + 圆形双遮罩预览）。
- 规则：
  - 背景不用纯白，用 `#FFF9EB → #FFF0D7` 径向柔光（系统遮罩边缘不发灰）。
  - 主体缩放到安全区 **80%** 并居中，四周留白 ≥10%，防止圆角/圆形遮罩裁切。
  - 白底源图会先做「白→透明」键控（阈值 244 / 羽化 230，从四边 flood fill）；已带透明通道的源图直接用 alpha，不再键控。
  - 桌面显示名取 `EntryAbility_label`（现为「日历花园」），应用名取 `AppScope/app_name`。

## 6. 组件规范

### 6.1 按钮 `AppButton`（七层柔光）

按「层」堆，不按「发光」堆；层色取自 `ThemeButtonSkin`，尺寸取自 compact 档位，任何页面都不要再手写描边/投影。

| 层 | 名称 | 实现 | 说明 |
| --- | --- | --- | --- |
| 01 | 环境投影 | `ThemeShadow.SOFT` | 柔和扩散，制造悬浮感；禁用时 `NONE` |
| 02 | 底部厚度 | 外层 `backgroundColor = skin.depth` + `padding.bottom = 3/4vp` | 比主体深一档，形成 3D 侧边 |
| 03 | 外描边 | `border 1.5vp = skin.outline` | 浅暖色轮廓，定义形状 |
| 04 | 主体填充 | `backgroundColor = skin.body` | 奶油白或薄荷绿 |
| 05 | 内描边 | 内层 `border 1.2vp = #99FFFFFF` | 细腻白色高光边缘 |
| 06 | 顶部高光 | `linearGradient` 白 63% → 透明（0 → 50%） | 微弱反光，柔和材质 |
| 07 | 内容层 | 图标 + 文字 `Row`，`FlexAlign.Center` | 视觉居中，间距 6/8vp |

皮肤（`ThemeButtonSkin`）：

| 变体 | body | depth | outline | text |
| --- | --- | --- | --- | --- |
| `CREAM`（GHOST/次级、提示条） | `#FFF9EB` | `#EFD6B4` | `#F0DCBE` | `#80634D` |
| `MINT`（PRIMARY 主操作） | `#9FDFC0` | `#70BD98` | `#8FD3B3` | `#23543F` |
| `GOLD`（奖励/成就） | `#FFE7A3` | `#E9BE68` | `#F0CB80` | `#7A5A1E` |
| `CORAL`（DANGER） | `#E08B7A` | `#B96757` | `#C87A6B` | `#FFFDF5` |
| `DISABLED` | `#F5EDDF` | `#E3D5BF` | `#EBDCC5` | `#A6B8A8` |

尺寸与交互：

- 高度：标准 48vp / 紧凑 34vp；厚度 4vp / 3vp；内间距左右 20vp / 12vp。
- 图标：20vp / 17vp，与文字间距 8vp / 6vp。
- 按压：`scale 0.972 + translateY 1vp`，`ThemeDuration.TAP_MS` 缓动；禁用不响应。
- 布局：用**嵌套 Row**（厚度 → 主体 → 内描边 → 内容）实现，宽度由内容撑开，因此调用方不要再给 `AppButton` 加固定 `.width()`（会给外层盒子加宽、内层仍靠左，导致左右留白不对称）。
- 提示条等不可点标签用 `SoftChip`（同样 03/04/05/06，无厚度与按压），保证与按钮同一视觉家族。

### 6.2 卡片 `SoftCard` / `Card`（奶油纸张）

比按钮更平，只靠「底部边缘 + 暖描边 + 顶部内高光」体现材质。层序：

| 层 | 名称 | 实现 |
| --- | --- | --- |
| 01 | 环境投影 | `ThemeShadow.PAPER`（极弱，radius 12 / y 4 / 6% 暖绿黑） |
| 02 | 底部边缘 | 外层 `backgroundColor = ThemePaper.EDGE` + `padding.bottom = 2` |
| 03 | 外描边 | `border 1vp = ThemePaper.OUTLINE` |
| 04 | 主体填充 | `ThemePaper.BODY`（`#FFF9EB`） |
| 05 | 内部高光 | `linearGradient` 白 55% → 透明（0 → 28%） |
| 06 | 内容层 | 标题（HEADLINE 17 + 20vp 图标）+ 副标题 + 内容 |
| 07 | 装饰层 | 可选 `decoration` 图标（16vp，75% 不透明度） |

圆角 `ThemeRadius.CARD = 20`，内边距 16vp。**禁止**把内容卡片做成立体按钮；列表行也不要每行一张卡片。

### 6.3 选项 `OptionChip`（种植牌）

| 层 | 默认 | 选中 |
| --- | --- | --- |
| 底部厚度 | `ThemePaper.OPTION_EDGE` | 同 |
| 外描边 | `ThemePaper.OUTLINE` 1vp | `SUNSHINE` 1.5vp |
| 主体 | `ThemePaper.OPTION_BODY` | `ThemePaper.OPTION_BODY_ON`（浅薄荷） |
| 内容 | 图标 + 名称 + 说明 | 同 + `ic_check` 勾选 |
| 投影 | `ThemeShadow.PAPER` | `ThemeShadow.SOFT` |

圆角 16vp；高度 72vp（2×2 网格）/ 自适应（胶囊）。

### 6.4 颜色选择 `ColorPetal`（陶瓷色块）

`奶油白外圈 + 低饱和纯色内圈 + 顶部内高光`；选中换深植物绿 2vp 描边并放大 1.06。内圈 18–26vp，外圈 +6vp。

取色器色板取 `MOOD_PICKER_COLOR_IDS`（10 色），**去掉 mint / sage 两个绿色**：界面本身已是绿色调，再出现绿色色块会与底色混淆且彼此难分辨。存储与校验仍用 12 色的 `MOOD_COLOR_IDS`；历史数据若已映射绿色，取色器会把该色临时补进列表首位，保证「选中可见」。

### 6.5 输入框

奶油卡底 + `INPUT 14` 圆角 + 1vp `BORDER_SOFT`；聚焦切 `MINT` 描边（1.5vp）+ `PRIMARY_DEEP` 光标；占位文案 `TEXT_DIM`。参考 `PlantPage` 备注输入。

### 6.6 弹窗

`DialogManager` 唯一出口：`BG_RAISED` 底 + `DIALOG 24` 圆角 + `ThemeShadow.POP` + `MASK` 遮罩；确认按钮用 `PRIMARY`，破坏性操作 `DANGER`。

### 6.7 导航

子页返回统一 `NavBackButton`（40vp 圆形奶油底 + `ic_arrow_left`）。主页顶部：左上花肥、右上设置/图鉴、中间提示条、底部中间主操作。

### 6.8 立体程度分级（不要全站同一深度）

| 组件 | 立体程度 | 关键层 |
| --- | --- | --- |
| 按钮 | 明显 | 投影 + 厚度 + 外描边 + 内描边 + 顶部高光 |
| 选项（种植牌） | 轻度 | 短投影 + 底部厚度 + 描边 |
| 内容卡片 | 微弱 | 极弱投影 + 底部边缘 + 顶部内高光 |
| 列表 | 接近平面 | 仅分隔线 + 行内色块/图标 |
| 颜色选择 | 轻微浮起 | 外圈 + 选中放大与深绿描边 |

## 7. 动效

| 场景 | 参数 |
| --- | --- |
| 页面转场 | `NAV_TRANSITION_MS 200` |
| 弹窗内容 | `DIALOG_CONTENT_MS 140`（短于遮罩 240） |
| 按压反馈 | `TAP_MS 120`（系统 stateEffect） |
| 生长动画 | `GROW_MIN/MAX 3000–5000ms`（业务门禁，不可缩短） |
| 阶段推进 | `STAGE_MIN/MAX 1200–1800ms` |

禁止：夸张弹跳、频闪、长于交互响应的装饰动画。

## 8. 验收清单

- [ ] 页面底色为奶油白，主交互为薄荷绿，金色只做强调，樱粉只做点缀。
- [ ] 所有颜色/字号/间距/圆角/阴影来自 `Theme.ets`，无硬编码色值。
- [ ] 主按钮文字为 `TEXT_ON_PRIMARY`（深绿），危险按钮文字为 `TEXT_ON_FILLED`。
- [ ] 图标同风格、同网格、同调色板，尺寸取 `ThemeIcon`。
- [ ] 卡片圆角 20、输入框 14、返回按钮 40vp 触控。
- [ ] 无大面积渐变、无纯黑、无厚重阴影。
- [ ] 中文文案不压边、长文本 ellipsis、行高可读。
- [ ] 构建通过并在模拟器（API 26 / x86_64）确认。
