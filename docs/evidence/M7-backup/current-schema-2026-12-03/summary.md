# 当前版本数据 — schema v2 + 花色多样（2026-12-03）

## 结论：不用重新设计备份格式

- 容器仍是 `formatVersion: 1`，`schemaVersion` 升到 2；v1 旧包仍可导入。
- v2 只是新增可选 `late`、设置里的 `reminderOn/reminderMinutes/reminderId`，CSV 增加 `colorId` 与 `late` 列。
- 之前“全是黄花”不是格式坏了，而是旧包 419 天的 `colorId` 全是 `amber`；当前渲染层按 `colorId → colorway` 取材质，所以整片都是琥珀黄。
- 新包按当前 `domain/flowerPick.ts` 重新分配花种与花色：打卡用当月三色系，稀有花用专属色。

## 数据

- 文件：`docs/evidence/M7-backup/GardenOfDays-backup-2026-12-03_1106.zip`（43,828 B）
- schemaVersion：2；formatVersion：1
- 范围：2025-09-01 ~ 2026-12-03，16 个月，428 天
- 备注：416 天
- 状态：全部 `checkin` / `bloomed` / stage 4
- 花肥：431（账本保留 200 条）
- 图鉴：9/9

### 花种分布

| 花种 | 天数 |
|---|---:|
| 白雏菊 daisy | 61 |
| 郁金香 tulip | 57 |
| 波斯菊 cosmos | 56 |
| 薰衣草 lavender | 56 |
| 铃兰 lily | 57 |
| 勿忘我 forget_me_not | 64 |
| 风铃草 bellflower | 66 |
| 山茶 camellia | 10 |
| 樱花 sakura | 1 |

### 花色分布

| colorId | 天数 |
|---|---:|
| amber 琥珀 | 70 |
| rose 玫瑰 | 61 |
| sand 沙金 | 65 |
| violet 紫藤 | 37 |
| coral 珊瑚 | 39 |
| blue 雾蓝 | 37 |
| sky 天青 | 37 |
| lilac 丁香 | 36 |
| peach 蜜桃 | 46 |

9 种调色板色全部出现。

### 连续与稀有

- 最长连续 154 天。
- 30/60/90/120/150 天等节点投放山茶（共 10 朵，`colorId=rose`，山茶该色回落 Original）。
- 2026-05-24 连续 100 天投放樱花（`colorId=peach`）。

## 相对旧包的记录变化

旧包 419 天。新包补了 8 个原缺失日（2026-03-06/07、04-05/06、05-02/03、06-13/14），让 2026-02-14 ~ 2026-06-30 连续，从而触发 100 天樱花里程碑；另补 2026-12-03 今天。合计 428 天。

## 模拟器验证（API 26 / x86_64）

1. 设置 → 数据备份 → 导入数据（ZIP）→ Download → `GardenOfDays-backup-2026-12-03_1106.zip`。
2. 确认框：428 天、绽放 428、花肥 431、图鉴 9/9。
3. 导入成功 → 重新载入：主页花肥 431，连续 18 天。
4. 年份视图：2026 年 313 天、2025 年 115 天。
5. 2026-05 花园 31 朵，颜色可见白/黄/粉/紫/蜜桃等。
6. 花朵详情：5 月 13 日「白雏菊 · 蜜桃」，备注可读。

证据：

- `01-import-confirm.jpeg`
- `02-home-after-import.jpeg`
- `03-year-2026.jpeg`
- `04-garden-2026-05.jpeg`
- `05-detail-color.jpeg`

## 口径

- 全部记录仍是打卡模式；花种/花色由当前 `pickFlower` 的日期哈希与月度色系生成，不是人工逐日指定。
- 图鉴是导出终点状态（9 种全解锁），因此历史打卡可以命中完整 common 池；这不是从零开始的新账号轨迹。
- 未加入 `late=true` 的补种记录；当前包每条记录都带 `late:false`。
