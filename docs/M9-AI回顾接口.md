# M9 · AI 回顾接口（月度 / 年度）

> 版本：v1.0
> 日期：2026-12-03
> 状态：已实现
> 原型：Penpot `19 / 19a / 19b / 19c / 19d / 20`、`06d–06g`、`14 / 09 / 15 / 06 / 18 / 08d` 的入口改动

---

## 1. 目标

用户不写长日记，只种花 + 一句备注。AI 回顾把「一个月的记录」写成一篇可读的小结，并提供年度版。

三条硬约束（实现与验收都以这三条为准）：

1. **数字全部本地计算**，模型只写叙述，不得改写数字；
2. **引用必须是用户备注的真实片段**，模型输出的引用要能在当天备注里原样找到，否则丢弃；
3. **输出是结构化 JSON**，解析失败回落到「静态数字版」，页面不会白屏。

不做对话式助手、不做自动定时生成；由用户在记录页或年份页手动触发。

---

## 2. 数据契约

文件：`entry/src/main/ets/data/AiDto.ts`

```ts
type ReviewKind = 'month' | 'year';
type ReviewTone = 'gentle' | 'direct' | 'witty';
type ReviewLength = 'one' | 'long';

interface AiSettings {
  apiKey: string;     // 空串 = 未添加
  tone: ReviewTone;
  length: ReviewLength;
  endpoint: string;   // OpenAI 兼容 chat/completions，默认 DeepSeek
  model: string;
}

interface AiReview {
  scope: string;      // '2026-12' | '2026'
  kind: ReviewKind;
  title: string; lede: string;
  sections: { heading: string; body: string }[];
  quote: { dateKey: string; text: string; flowerName: string } | null;
  flowerName: string; keywords: string[]; closing: string;
  tone; length; generatedAt; sourceDays; sourceKeys: string[]; quotedKeys: string[];
}
```

存储键（`data/Dto.StorageKey`）：

| 键 | 内容 | 是否进备份 |
|---|---|---|
| `god:ai_settings` | Key / 语气 / 篇幅 / 端点 / 模型 | 否（设备级凭证） |
| `god:ai_reviews` | 已生成回顾数组，上限 24 篇 | 否（派生结果） |

`IDataRepository` 新增：`getAiSettings / saveAiSettings / listReviews / getReview / saveReview / removeReview`。
导入（`replaceAll`）保留本机 Key 与语气设置、清空旧记录派生的回顾；`clearAll` 一并清除。

---

## 3. 领域纯逻辑

文件：`entry/src/main/ets/domain/aiReview.ts`（Vitest 覆盖，`tests/domain/aiReview.test.ts`）

| 函数 | 职责 |
|---|---|
| `buildMonthFacts` / `buildYearFacts` | 记录 → 事实：天数、绽放/枯萎/补记、最长连续、最常见花、备注列表、年度月度分布与四季 |
| `factsReady` / `readinessHint` | 月度 ≥ 3 天、年度 ≥ 3 个月有记录 |
| `factsPayload` | 送模型的摘要：备注截 40 字，月度最多 12 条、年度 8 条 |
| `buildReviewPrompt` | 系统约束（不编造/不改数字/引用原样）+ 语气规则 + 篇幅规则 + JSON 结构 |
| `parseAiReview` | 取 JSON（容忍代码块）、长度截断、`quoteIsGrounded` 校验、花名回落 |
| `evidenceGroups` | 依据面板：被引用 / 只取数字 / 未用到 |
| `staticRecap` | 失败与缺 Key 时的三行本地事实 |
| `maskApiKey` / `isKeyShapeValid` / `toneLabelOf` / `lengthLabelOf` | UI 文案与校验 |

字数上限：标题 24、导语 80、段标题 10、段正文 240、收束 60、关键词 3×8。

## 4. 服务与状态机

文件：`entry/src/main/ets/core/AiReviewService.ets`

`generate(repo, kind, scope, now)` → `ReviewResult { status, review, facts, message }`

| status | 触发 | UI |
|---|---|---|
| `no-key` | Key 为空 | 「还没添加 API Key」+ 去设置 |
| `thin` | 记录不足 | 「太早了，还写不成一篇」 |
| `network` | 请求异常 / 超时（连接 15s、读 60s） | 失败卡片「文字没写完」+ 重试 |
| `http` | 401/403 → Key 无效；429 → 频繁；5xx → 服务不可用 | 同上 |
| `parse` | 返回空 / JSON 不合法 / 缺字段 | 同上 |
| `ok` | 校验通过并落库 | 正文 |

页面状态（`features/review/ReviewPage.ets`）：`idle / loading / ready / thin / no-key / error`。
已生成过的 scope 直接展示历史，不自动重新请求。

网络：`@kit.NetworkKit` `http.createHttp()`，`POST {endpoint}`，`Authorization: Bearer <key>`，`response_format: json_object`。

## 5. 安全与隐私

- Key 只写入 `god:ai_settings`，不进入备份 ZIP、不写入日志；UI 只显示 `····末四位`。
- 生成时才发出：日期、花名、状态、备注摘录（≤40 字/条），不发图片、不发整本记录。
- 分享长图默认不带备注原文，也不默认带回顾短句（`15` 新增开关，默认关）。
- 删除记录不会删除已生成的回顾（回顾是产物，不是实时视图）。

## 6. UI 映射

| 原型 | 实现 |
|---|---|
| `19` 月度正文 | `ReviewPage`（kind=month） |
| `19a` 生成中 | `ReviewPage` phase=loading（数字先出、骨架占位） |
| `19b` 数据不足 | phase=thin |
| `19c` 缺少 Key / 失败 | phase=no-key / phase=error（同一套骨架） |
| `19d` 依据 | `ReviewPage` 底部抽屉（三组） |
| `20` 年度 | `ReviewPage`（kind=year） |
| `06d` 添加 Key / `06e` 语气 / `06f` 篇幅 | 设置页内联面板 |
| `06g` 已生成的回顾 | `ReviewListPage`（路由 `ReviewList`） |
| `14` 入口卡 / `09` 年度药丸 / `15` 开关 | 对应页面改动 |
| `06` 卡片 | 设置页「AI 回顾」卡（语气/篇幅/API Key/管理） |

路由：`RouteName.REVIEW`（入参 `reviewScope` + `reviewKind`）、`RouteName.REVIEW_LIST`。

## 7. 偏离原型的部分

- 原型 `06` 的「自动生成」开关未实现：产品已定为**手动触发**，避免后台静默请求与计费；卡片因此不含该行。
- 原型 `06` 的「生成位置（仅本机）」删除：与「自带 Key 走服务商」矛盾，隐私说明改为「Key 只存本机，记录只在你点生成时发出」。
- 原型 `19` 的「补一句我自己的话」未实现（需要回顾可编辑的第二版契约）。
- 年度回顾暂不生成分享长图（`20` 的「存成年度长图」改为「已生成的回顾」入口）。

## 8. 验证

- `npm test`：`tests/domain/aiReview.test.ts`（17 例）+ `tests/features/reviewModel.test.ts`（4 例）；全仓 42 文件 / 579 例。
- `assembleHap` BUILD SUCCESSFUL。
- 模拟器（x86_64 / API 26）实测：记录页入口卡 → 无 Key 态 → 去设置 → 语气面板 3 个示例 → Key 输入面板 → 已生成列表空态 → 年份总览「年度回顾 ›」。
- **真实生成已验证**（2026-12-03）：配置 Key 后从记录页生成 12 月回顾，`review saved scope=2026-12 sections=2`，页面渲染标题、导语、两段正文、一句原文引用与依据入口；引用可回查到当天备注。
- 网络依赖 `ohos.permission.INTERNET`（`module.json5` 已声明）；缺少该权限时 `http.request` 返回 `Permission denied`，页面落到「网络不通」失败态。

