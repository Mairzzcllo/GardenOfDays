/**
 * AI 回顾纯逻辑：把记录折成事实、拼提示词、校验模型输出。
 * 不 import @kit.*，可被 Vitest 直接覆盖。
 *
 * 三条硬约束：
 * 1. 数字全部由本地记录算出，模型只写叙述；
 * 2. 引用必须是用户备注的真实片段（quoteIsGrounded），否则丢弃；
 * 3. 输出是结构化 JSON，解析失败一律返回 null，由 UI 回落到静态数字版。
 */
import {
  AiReview,
  ReviewKind,
  ReviewLength,
  ReviewQuote,
  ReviewSection,
  ReviewTone,
  REVIEW_CLOSING_MAX,
  REVIEW_KEYWORDS_MAX,
  REVIEW_LEDE_MAX,
  REVIEW_MIN_MONTH_DAYS,
  REVIEW_MIN_YEAR_MONTHS,
  REVIEW_SECTIONS_MAX,
  REVIEW_SECTION_BODY_MAX,
  REVIEW_TITLE_MAX
} from '../data/AiDto';
import { DayRecord } from '../data/Dto';
import { flowerContentOf } from '../data/FlowerDefs';
import { addDays } from './dateKey';
import { daysInMonthOf, monthOf } from './monthKey';

export interface DayFact {
  dateKey: string;
  day: number;
  flowerId: string;
  flowerName: string;
  colorId: string;
  status: string;
  mode: string;
  note: string;
  late: boolean;
}

export interface ReviewFacts {
  kind: ReviewKind;
  scope: string;
  label: string;
  days: number;
  bloomed: number;
  withered: number;
  growing: number;
  repaired: number;
  longestStreak: number;
  topFlower: string;
  topFlowerCount: number;
  flowers: string[];
  notes: DayFact[];
  all: DayFact[];
  /** 年度专用：有记录的月份数 / 每月天数 / 四季天数。 */
  monthsActive: number;
  monthDays: number[];
  seasonDays: number[];
  firstDate: string;
  lastDate: string;
}

export interface ReviewPrompt {
  system: string;
  user: string;
}

export interface ParseOutcome {
  review: AiReview | null;
  reason: string;
}

const STATUS_LABELS: Map<string, string> = new Map<string, string>([
  ['bloomed', '绽放'],
  ['repaired', '补救绽放'],
  ['withered', '枯萎'],
  ['growing', '生长中']
]);

export function statusLabelOf(status: string): string {
  const label: string | undefined = STATUS_LABELS.get(status);
  return label === undefined ? status : label;
}

function flowerNameOf(flowerId: string): string {
  return flowerContentOf(flowerId).name;
}

function dayNumberOf(dateKey: string): number {
  const day: number = Number(dateKey.substring(8, 10));
  return Number.isFinite(day) ? day : 0;
}

function factOf(record: DayRecord): DayFact {
  return {
    dateKey: record.dateKey,
    day: dayNumberOf(record.dateKey),
    flowerId: record.flowerId,
    flowerName: flowerNameOf(record.flowerId),
    colorId: record.colorId,
    status: record.status,
    mode: record.mode,
    note: record.note,
    late: record.late === true
  };
}

/** 连续天数：只统计真正开过花（bloomed / repaired）的日子。 */
function longestStreakOf(records: DayRecord[]): number {
  const keys: string[] = [];
  for (const record of records) {
    if (record.status === 'bloomed' || record.status === 'repaired') {
      keys.push(record.dateKey);
    }
  }
  keys.sort();
  let longest: number = 0;
  let run: number = 0;
  let previous: string = '';
  for (const key of keys) {
    if (previous.length === 0) {
      run = 1;
    } else if (addDays(previous, 1) === key) {
      run += 1;
    } else {
      run = 1;
    }
    if (run > longest) {
      longest = run;
    }
    previous = key;
  }
  return longest;
}

function countByFlower(facts: DayFact[]): Map<string, number> {
  const counts: Map<string, number> = new Map<string, number>();
  for (const fact of facts) {
    const current: number | undefined = counts.get(fact.flowerName);
    counts.set(fact.flowerName, current === undefined ? 1 : current + 1);
  }
  return counts;
}

function topFlowerOf(facts: DayFact[]): { name: string; count: number } {
  const counts: Map<string, number> = countByFlower(facts);
  let name: string = '';
  let count: number = 0;
  counts.forEach((value: number, key: string) => {
    if (value > count) {
      name = key;
      count = value;
    }
  });
  return { name: name, count: count };
}

function emptyFacts(kind: ReviewKind, scope: string, label: string): ReviewFacts {
  return {
    kind: kind,
    scope: scope,
    label: label,
    days: 0,
    bloomed: 0,
    withered: 0,
    growing: 0,
    repaired: 0,
    longestStreak: 0,
    topFlower: '',
    topFlowerCount: 0,
    flowers: [],
    notes: [],
    all: [],
    monthsActive: 0,
    monthDays: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    seasonDays: [0, 0, 0, 0],
    firstDate: '',
    lastDate: ''
  };
}

function fillFacts(base: ReviewFacts, records: DayRecord[]): ReviewFacts {
  const outgoing: ReviewFacts = base;
  const facts: DayFact[] = [];
  for (const record of records) {
    facts.push(factOf(record));
  }
  facts.sort((a: DayFact, b: DayFact) => (a.dateKey < b.dateKey ? -1 : a.dateKey > b.dateKey ? 1 : 0));

  outgoing.all = facts;
  outgoing.days = facts.length;
  for (const fact of facts) {
    if (fact.status === 'withered') {
      outgoing.withered += 1;
    } else if (fact.status === 'growing') {
      outgoing.growing += 1;
    } else if (fact.status === 'repaired') {
      outgoing.repaired += 1;
      outgoing.bloomed += 1;
    } else {
      outgoing.bloomed += 1;
    }
    if (fact.note.length > 0) {
      outgoing.notes.push(fact);
    }
  }
  outgoing.longestStreak = longestStreakOf(records);
  const top: { name: string; count: number } = topFlowerOf(facts);
  outgoing.topFlower = top.name;
  outgoing.topFlowerCount = top.count;

  const seen: Map<string, boolean> = new Map<string, boolean>();
  for (const fact of facts) {
    if (!seen.has(fact.flowerName)) {
      seen.set(fact.flowerName, true);
      outgoing.flowers.push(fact.flowerName);
    }
  }
  if (facts.length > 0) {
    outgoing.firstDate = facts[0].dateKey;
    outgoing.lastDate = facts[facts.length - 1].dateKey;
  }
  return outgoing;
}

export function reviewLabelOf(scope: string, kind: ReviewKind): string {
  if (kind === 'year') {
    return `${scope} 年`;
  }
  const month: number = Number(scope.substring(5, 7));
  return `${scope.substring(0, 4)} 年 ${month} 月`;
}

export function buildMonthFacts(records: DayRecord[], month: string): ReviewFacts {
  const scoped: DayRecord[] = [];
  for (const record of records) {
    if (monthOf(record.dateKey) === month) {
      scoped.push(record);
    }
  }
  return fillFacts(emptyFacts('month', month, reviewLabelOf(month, 'month')), scoped);
}

export function buildYearFacts(records: DayRecord[], year: string): ReviewFacts {
  const scoped: DayRecord[] = [];
  for (const record of records) {
    if (record.dateKey.substring(0, 4) === year) {
      scoped.push(record);
    }
  }
  const base: ReviewFacts = emptyFacts('year', year, reviewLabelOf(year, 'year'));
  fillFacts(base, scoped);
  const monthDays: number[] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
  const seasonDays: number[] = [0, 0, 0, 0];
  for (const fact of base.all) {
    const monthIndex: number = Number(fact.dateKey.substring(5, 7)) - 1;
    if (monthIndex >= 0 && monthIndex < 12) {
      monthDays[monthIndex] += 1;
      if (monthIndex <= 1 || monthIndex === 11) {
        seasonDays[0] += 1;
      } else if (monthIndex <= 4) {
        seasonDays[1] += 1;
      } else if (monthIndex <= 7) {
        seasonDays[2] += 1;
      } else {
        seasonDays[3] += 1;
      }
    }
  }
  let active: number = 0;
  for (const count of monthDays) {
    if (count > 0) {
      active += 1;
    }
  }
  base.monthDays = monthDays;
  base.seasonDays = seasonDays;
  base.monthsActive = active;
  return base;
}

/** 记录是否够写一篇；不足时 UI 走「数据不足」，不请求模型。 */
export function factsReady(facts: ReviewFacts): boolean {
  if (facts.kind === 'year') {
    return facts.monthsActive >= REVIEW_MIN_YEAR_MONTHS;
  }
  return facts.days >= REVIEW_MIN_MONTH_DAYS;
}

export function readinessHint(facts: ReviewFacts): string {
  if (facts.kind === 'year') {
    return `今年只有 ${facts.monthsActive} 个月有记录，至少需要 ${REVIEW_MIN_YEAR_MONTHS} 个月`;
  }
  return `这个月只有 ${facts.days} 天记录，至少需要 ${REVIEW_MIN_MONTH_DAYS} 天`;
}

/** 发送给模型的事实摘要：只带必要字段，备注截断，年度限量。 */
export interface FactsPayload {
  label: string;
  kind: ReviewKind;
  days: number;
  bloomed: number;
  withered: number;
  growing: number;
  repaired: number;
  longestStreak: number;
  topFlower: string;
  topFlowerCount: number;
  flowers: string[];
  notes: DayNotePayload[];
  monthsActive: number;
  monthDays: number[];
}

export interface DayNotePayload {
  dateKey: string;
  flower: string;
  status: string;
  note: string;
}

const NOTE_PROMPT_MAX: number = 40;
const MONTH_NOTES_MAX: number = 12;
const YEAR_NOTES_MAX: number = 8;

export function factsPayload(facts: ReviewFacts): FactsPayload {
  const limit: number = facts.kind === 'year' ? YEAR_NOTES_MAX : MONTH_NOTES_MAX;
  const notes: DayNotePayload[] = [];
  for (const fact of facts.notes) {
    if (notes.length >= limit) {
      break;
    }
    const text: string = fact.note.length > NOTE_PROMPT_MAX ?
      fact.note.substring(0, NOTE_PROMPT_MAX) : fact.note;
    notes.push({
      dateKey: fact.dateKey,
      flower: fact.flowerName,
      status: statusLabelOf(fact.status),
      note: text
    });
  }
  return {
    label: facts.label,
    kind: facts.kind,
    days: facts.days,
    bloomed: facts.bloomed,
    withered: facts.withered,
    growing: facts.growing,
    repaired: facts.repaired,
    longestStreak: facts.longestStreak,
    topFlower: facts.topFlower,
    topFlowerCount: facts.topFlowerCount,
    flowers: facts.flowers.slice(0, 8),
    notes: notes,
    monthsActive: facts.monthsActive,
    monthDays: facts.monthDays
  };
}

const TONE_RULES: Map<string, string> = new Map<string, string>([
  ['gentle', '语气温柔克制，像朋友在耳边说话；可以有一点点诗意，但不要煽情。'],
  ['direct', '语气直接干脆，短句为主；先给事实和结论，少用形容词，不写比喻。'],
  ['witty', '语气轻松有点幽默，可以自嘲或调侃，但不要挖苦用户，不用网络烂梗。']
]);

const LENGTH_RULES: Map<string, string> = new Map<string, string>([
  ['one', '篇幅一屏：正文两段，每段 2–3 句，总字数不超过 160 字。'],
  ['long', '篇幅长版：正文三段，每段 3–4 句，总字数不超过 320 字。']
]);

export function buildReviewPrompt(facts: ReviewFacts, tone: ReviewTone, length: ReviewLength): ReviewPrompt {
  const toneRule: string = TONE_RULES.get(tone) === undefined ? TONE_RULES.get('gentle') as string :
    TONE_RULES.get(tone) as string;
  const lengthRule: string = LENGTH_RULES.get(length) === undefined ? LENGTH_RULES.get('one') as string :
    LENGTH_RULES.get(length) as string;
  const system: string = [
    '你是「日历花园」的写作者。用户每天种下一朵花并可能写一句备注，你要把这个月的记录写成一篇回顾。',
    '规则：',
    '1. 只能使用给出的事实，数字不得改写、不得新增；不要编造没有发生的事。',
    '2. 引用只能原样摘录 notes 里的 note 片段，不得改写、不得拼接。',
    '3. 不评价用户的生活，不给出建议式的命令；用描述和陪伴的语气。',
    toneRule,
    lengthRule,
    '只输出一个 JSON 对象，不要 Markdown、不要代码块、不要解释。'
  ].join('\n');

  const schema: string = [
    '{',
    '  "title": "不超过 14 字的一句话标题",',
    '  "lede": "不超过 40 字的导语",',
    '  "sections": [{"heading": "不超过 8 字的小标题", "body": "正文"}],',
    '  "quote": {"dateKey": "yyyy-MM-dd", "text": "备注原文片段"} 或 null,',
    '  "flowerName": "当月最常见的花名",',
    '  "keywords": ["不超过 3 个关键词"],',
    '  "closing": "不超过 30 字的收束句"',
    '}'
  ].join('\n');

  const user: string = [
    `回顾范围：${facts.label}`,
    `事实：${JSON.stringify(factsPayload(facts))}`,
    '输出 JSON 结构：',
    schema
  ].join('\n');
  return { system: system, user: user };
}

function clampText(raw: string, max: number): string {
  const text: string = raw.replace(/\s+/g, ' ').trim();
  if (text.length <= max) {
    return text;
  }
  return text.substring(0, max);
}

/** 从模型回复里取出 JSON：容忍代码块、前后解释文字。 */
export function extractJsonObject(raw: string): string {
  const text: string = raw.trim();
  if (text.length === 0) {
    return '';
  }
  const fenced: number = text.indexOf('```');
  if (fenced >= 0) {
    let inner: string = text.substring(fenced + 3);
    const closing: number = inner.indexOf('```');
    if (closing >= 0) {
      inner = inner.substring(0, closing);
    }
    const firstBrace: number = inner.indexOf('{');
    const lastBrace: number = inner.lastIndexOf('}');
    if (firstBrace >= 0 && lastBrace > firstBrace) {
      return inner.substring(firstBrace, lastBrace + 1);
    }
  }
  const first: number = text.indexOf('{');
  const last: number = text.lastIndexOf('}');
  if (first < 0 || last <= first) {
    return '';
  }
  return text.substring(first, last + 1);
}

function normalizeForMatch(text: string): string {
  return text.replace(/[\s，。！？、；：…「」『』“”"'（）()·—\-]/g, '');
}

/** 引用必须能在当天备注里原样找到（允许首尾省略）。 */
export function quoteIsGrounded(text: string, dateKey: string, facts: ReviewFacts): boolean {
  if (text.length < 4) {
    return false;
  }
  const needle: string = normalizeForMatch(text);
  if (needle.length < 4) {
    return false;
  }
  for (const fact of facts.all) {
    if (fact.dateKey !== dateKey || fact.note.length === 0) {
      continue;
    }
    if (normalizeForMatch(fact.note).indexOf(needle) >= 0) {
      return true;
    }
  }
  return false;
}

function stringOrEmpty(value: Object | undefined): string {
  return typeof value === 'string' ? value as string : '';
}

function parseQuote(value: Object | undefined, facts: ReviewFacts): ReviewQuote | null {
  if (value === undefined || value === null || typeof value !== 'object') {
    return null;
  }
  const bag: Record<string, Object> = value as Record<string, Object>;
  const dateKey: string = stringOrEmpty(bag.dateKey);
  const text: string = stringOrEmpty(bag.text);
  if (dateKey.length === 0 || text.length === 0) {
    return null;
  }
  if (!quoteIsGrounded(text, dateKey, facts)) {
    return null;
  }
  let flowerName: string = '';
  for (const fact of facts.all) {
    if (fact.dateKey === dateKey) {
      flowerName = fact.flowerName;
      break;
    }
  }
  return { dateKey: dateKey, text: clampText(text, 40), flowerName: flowerName };
}

function parseSections(value: Object | undefined, limit: number): ReviewSection[] {
  const out: ReviewSection[] = [];
  if (!Array.isArray(value)) {
    return out;
  }
  const items: Object[] = value as Object[];
  for (const item of items) {
    if (out.length >= limit) {
      break;
    }
    if (item === null || typeof item !== 'object') {
      continue;
    }
    const bag: Record<string, Object> = item as Record<string, Object>;
    const heading: string = clampText(stringOrEmpty(bag.heading), 10);
    const body: string = clampText(stringOrEmpty(bag.body), REVIEW_SECTION_BODY_MAX);
    if (heading.length === 0 || body.length === 0) {
      continue;
    }
    out.push({ heading: heading, body: body });
  }
  return out;
}

function parseKeywords(value: Object | undefined): string[] {
  const out: string[] = [];
  if (!Array.isArray(value)) {
    return out;
  }
  const items: Object[] = value as Object[];
  for (const item of items) {
    if (out.length >= REVIEW_KEYWORDS_MAX) {
      break;
    }
    if (typeof item !== 'string') {
      continue;
    }
    const text: string = clampText(item as string, 8);
    if (text.length > 0) {
      out.push(text);
    }
  }
  return out;
}

/**
 * 解析模型输出。任何结构性缺失都返回 null，由调用方回落到静态数字版。
 * 这里做二次收敛：长度截断、引用落地校验、花名回落到本地最常见。
 */
export function parseAiReview(raw: string, facts: ReviewFacts, tone: ReviewTone,
  length: ReviewLength, nowMs: number): ParseOutcome {
  const json: string = extractJsonObject(raw);
  if (json.length === 0) {
    return { review: null, reason: 'empty' };
  }
  let bag: Record<string, Object>;
  try {
    const parsed: Object | null = JSON.parse(json) as Object | null;
    if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) {
      return { review: null, reason: 'not-object' };
    }
    bag = parsed as Record<string, Object>;
  } catch (err) {
    return { review: null, reason: 'bad-json' };
  }

  const title: string = clampText(stringOrEmpty(bag.title), REVIEW_TITLE_MAX);
  const lede: string = clampText(stringOrEmpty(bag.lede), REVIEW_LEDE_MAX);
  const sections: ReviewSection[] = parseSections(bag.sections, REVIEW_SECTIONS_MAX);
  if (title.length === 0 || sections.length === 0) {
    return { review: null, reason: 'missing-fields' };
  }

  const quote: ReviewQuote | null = parseQuote(bag.quote, facts);
  let flowerName: string = clampText(stringOrEmpty(bag.flowerName), 12);
  if (facts.flowers.indexOf(flowerName) < 0) {
    flowerName = facts.topFlower;
  }
  const sourceKeys: string[] = [];
  for (const fact of facts.all) {
    sourceKeys.push(fact.dateKey);
  }
  const quotedKeys: string[] = [];
  if (quote !== null) {
    quotedKeys.push(quote.dateKey);
  }

  const review: AiReview = {
    scope: facts.scope,
    kind: facts.kind,
    title: title,
    lede: lede,
    sections: sections,
    quote: quote,
    flowerName: flowerName,
    keywords: parseKeywords(bag.keywords),
    closing: clampText(stringOrEmpty(bag.closing), REVIEW_CLOSING_MAX),
    tone: tone,
    length: length,
    generatedAt: nowMs,
    sourceDays: facts.days,
    sourceKeys: sourceKeys,
    quotedKeys: quotedKeys
  };
  return { review: review, reason: 'ok' };
}

/** 失败态的三行静态事实；不请求模型也能给用户一个交代。 */
export function staticRecap(facts: ReviewFacts): string[] {
  const lines: string[] = [];
  lines.push(`${facts.days} 天有记录，${facts.bloomed} 朵开了`);
  if (facts.longestStreak > 0) {
    lines.push(`最长连续 ${facts.longestStreak} 天`);
  } else {
    lines.push('还没有连着的两天');
  }
  if (facts.topFlower.length > 0) {
    lines.push(`${facts.topFlower} 最常开，一共 ${facts.topFlowerCount} 次`);
  } else {
    lines.push('这个月还没有开过花');
  }
  return lines;
}

export interface EvidenceGroups {
  quoted: DayFact[];
  numeric: DayFact[];
  unused: number;
}

/** 依据面板：把记录分成「被引用 / 只取数字 / 没用到」。 */
export function evidenceGroups(review: AiReview, facts: ReviewFacts): EvidenceGroups {
  const quoted: DayFact[] = [];
  const numeric: DayFact[] = [];
  const used: Map<string, boolean> = new Map<string, boolean>();
  for (const key of review.sourceKeys) {
    used.set(key, true);
  }
  for (const key of review.quotedKeys) {
    used.set(key, true);
  }
  let unused: number = 0;
  for (const fact of facts.all) {
    if (review.quotedKeys.indexOf(fact.dateKey) >= 0) {
      quoted.push(fact);
    } else if (used.has(fact.dateKey)) {
      numeric.push(fact);
    } else {
      unused += 1;
    }
  }
  return { quoted: quoted, numeric: numeric, unused: unused };
}

/** `sk-...3f2c` → `····3f2c`；太短则整体隐去。 */
export function maskApiKey(key: string): string {
  if (key.length === 0) {
    return '';
  }
  if (key.length <= 6) {
    return '····';
  }
  return `····${key.substring(key.length - 4)}`;
}

/** 只做形态校验，不联网验证；真正的验证发生在第一次生成。 */
export function isKeyShapeValid(key: string): boolean {
  return key.trim().length >= 16;
}

export function toneLabelOf(tone: ReviewTone): string {
  if (tone === 'direct') {
    return '直接';
  }
  if (tone === 'witty') {
    return '幽默';
  }
  return '温柔';
}

export function lengthLabelOf(length: ReviewLength): string {
  return length === 'long' ? '长版' : '一屏';
}

export function lengthHintOf(length: ReviewLength): string {
  return length === 'long' ? '三段叙述 + 更多原文引用' : '读完约 40 秒 · 一页到底';
}

/** 月份的天数（给「空月」用）。 */
export function monthDayCount(month: string): number {
  return daysInMonthOf(month);
}
