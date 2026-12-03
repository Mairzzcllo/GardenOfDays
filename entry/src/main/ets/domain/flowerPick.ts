// 纯 TS 领域模块：花朵出现机制（花种 × 花色）。
// 不 import @kit.*/ArkUI/3D/Preferences；只依赖 DTO、日期、心情与配色目录。
//
// 规则来源：docs/design/花朵出现机制.md v1.0
// - 花种：日期确定性伪随机 + 已解锁 common 池 + 新花保底 + 稀有里程碑
// - 花色：心情/习惯/任务语义色；打卡用当月 3 色系；稀有专属色
import {
  CatalogEntry,
  DayMode,
  DayRecord,
  LIST_MAX_COUNT,
  Settings
} from '../data/Dto';
import { FLOWER_DEFS } from '../data/FlowerDefs';
import { colorwayIdFor } from '../data/FlowerColorways';
import {
  assertDayKey,
  compareDayKey,
  daysBetweenDayKeys,
  prevDayKey
} from './dateKey';
import { colorIdForMood } from './mood';

/** 花种出现原因。 */
export type FlowerSpeciesReason = 'pool-hash' | 'pending-new' | 'streak-milestone';

/** 花色出现原因。 */
export type FlowerColorReason = 'mood' | 'habit' | 'task' | 'today-color' | 'rare-signature';

export interface FlowerPickInput {
  /** 目标日期；今天或补记的昨天。 */
  dayKey: string;
  /** 今天（本地日期键）；只有 dayKey === todayKey 才允许稀有与新花保底。 */
  todayKey: string;
  mode: DayMode;
  moodId: string | null;
  completedIds: string[];
  settings: Settings;
  catalog: CatalogEntry[];
  /** 全部记录；函数内部只取 dayKey 之前的记录用于冷却/连续。 */
  records: DayRecord[];
  /** 截至昨天的连续天数；当天已判定绽放时由函数自行 +1。 */
  streakBeforeToday: number;
}

export interface FlowerPick {
  flowerId: string;
  /** 语义色（心情/习惯/任务/今日色）；写入 DayRecord.colorId。 */
  colorId: string;
  /** 实际可渲染的 colorway（跳过色/未知色回落 original）。 */
  colorwayId: string;
  speciesReason: FlowerSpeciesReason;
  colorReason: FlowerColorReason;
  rare: boolean;
}

export interface RareUpgrade {
  flowerId: string;
  colorId: string;
  colorwayId: string;
}

export interface StreakDelivery {
  days: number;
  flowerId: string;
}

/** 连续投放：每满 7 天补一种 common，最多 3 次。 */
export const STREAK_DELIVERY: StreakDelivery[] = [
  { days: 7, flowerId: 'tulip' },
  { days: 14, flowerId: 'forget_me_not' },
  { days: 21, flowerId: 'bellflower' }
];

/** 稀有花与专属色：山茶=玫瑰，樱花=蜜桃。 */
export const RARE_SIGNATURE_COLOR: Map<string, string> = new Map<string, string>([
  ['camellia', 'rose'],
  ['sakura', 'peach']
]);

/** 打卡月度色系（12 个月 × 3 色）；顺序即哈希取模顺序。 */
export const MONTH_PALETTES: string[][] = [
  ['blue', 'sky', 'lilac'],      // 1 月 深冬
  ['rose', 'peach', 'lilac'],    // 2 月 早春
  ['lilac', 'sky', 'amber'],     // 3 月 春
  ['rose', 'peach', 'sand'],     // 4 月 春末
  ['amber', 'coral', 'peach'],   // 5 月 初夏
  ['peach', 'sky', 'lilac'],     // 6 月 夏
  ['sky', 'amber', 'peach'],     // 7 月 盛夏
  ['amber', 'coral', 'sand'],    // 8 月 夏末
  ['sand', 'amber', 'rose'],     // 9 月 秋
  ['coral', 'amber', 'violet'],  // 10 月 深秋
  ['sand', 'violet', 'blue'],    // 11 月 初冬
  ['sand', 'rose', 'blue']       // 12 月 冬
];

const SALT_STEP: number = 0x85EBCA6B;
const SALT_ATTEMPTS: number = 16;
const RELAXED_ATTEMPTS: number = 8;
const SPECIES_WINDOW_DAYS: number = 7;
const SPECIES_WINDOW_MAX: number = 2;
const COMBO_WINDOW_DAYS: number = 7;
const EPOCH_DAY_KEY: string = '1970-01-01';

/** 1970-01-01 起的自然日序号；用于稳定哈希，不受时区/本地时间影响。 */
export function dayOrdinal(dayKey: string): number {
  assertDayKey(dayKey);
  return daysBetweenDayKeys(EPOCH_DAY_KEY, dayKey);
}

/** splitmix32：32 位混合，跨平台稳定。 */
export function mix32(value: number): number {
  let x: number = value | 0;
  x = (x + 0x9E3779B9) | 0;
  let t: number = x ^ (x >>> 16);
  t = Math.imul(t, 0x21F0AAAD);
  t = t ^ (t >>> 15);
  t = Math.imul(t, 0x735A2D97);
  return (t ^ (t >>> 15)) >>> 0;
}

function copyStrings(values: string[]): string[] {
  const out: string[] = [];
  for (const value of values) {
    out.push(value);
  }
  return out;
}

function isCommonFlower(flowerId: string): boolean {
  for (const def of FLOWER_DEFS) {
    if (def.id === flowerId) {
      return def.rarity === 'common';
    }
  }
  return false;
}

function findCatalogEntry(catalog: CatalogEntry[], flowerId: string): CatalogEntry | null {
  for (const entry of catalog) {
    if (entry.flowerId === flowerId) {
      return entry;
    }
  }
  return null;
}

function findRecordOn(records: DayRecord[], dayKey: string): DayRecord | null {
  for (const record of records) {
    if (record.dateKey === dayKey) {
      return record;
    }
  }
  return null;
}

function lastPlantedAt(records: DayRecord[]): number {
  let latest: number = 0;
  for (const record of records) {
    if (record.createdAt > latest) {
      latest = record.createdAt;
    }
  }
  return latest;
}

/** 已解锁 common 池：daisy 永远在池内，其余按 FLOWER_IDS 顺序。 */
export function speciesPool(catalog: CatalogEntry[]): string[] {
  const pool: string[] = [];
  for (const def of FLOWER_DEFS) {
    if (def.rarity !== 'common') {
      continue;
    }
    if (def.id === 'daisy') {
      pool.push(def.id);
      continue;
    }
    const entry: CatalogEntry | null = findCatalogEntry(catalog, def.id);
    if (entry !== null && entry.unlocked) {
      pool.push(def.id);
    }
  }
  if (pool.length === 0) {
    pool.push('daisy');
  }
  return pool;
}

/**
 * 新花保底队列：已解锁、从未种到、且解锁时间晚于最近一条记录。
 * 只用 catalog.firstUnlockedAt 与 records.createdAt，不新增存储字段；稀有花不参与。
 */
export function pendingNewSpecies(catalog: CatalogEntry[], records: DayRecord[]): string[] {
  const planted: string[] = [];
  for (const record of records) {
    planted.push(record.flowerId);
  }
  const lastAt: number = lastPlantedAt(records);
  const pending: CatalogEntry[] = [];
  for (const entry of catalog) {
    if (!entry.unlocked || entry.firstUnlockedAt <= 0 || !isCommonFlower(entry.flowerId)) {
      continue;
    }
    if (planted.indexOf(entry.flowerId) >= 0) {
      continue;
    }
    if (entry.firstUnlockedAt < lastAt) {
      continue;
    }
    pending.push(entry);
  }
  pending.sort((a: CatalogEntry, b: CatalogEntry): number => {
    if (a.firstUnlockedAt === b.firstUnlockedAt) {
      return a.flowerId < b.flowerId ? -1 : 1;
    }
    return a.firstUnlockedAt - b.firstUnlockedAt;
  });
  const out: string[] = [];
  for (const entry of pending) {
    out.push(entry.flowerId);
  }
  return out;
}

interface EnabledItem {
  id: string;
  colorId: string;
  order: number;
}

function enabledItems(mode: DayMode, settings: Settings): EnabledItem[] {
  const out: EnabledItem[] = [];
  if (mode === 'habit') {
    for (const item of settings.habits) {
      if (item.enabled) {
        out.push({ id: item.id, colorId: item.colorId, order: item.order });
      }
    }
  } else if (mode === 'task') {
    for (const item of settings.tasks) {
      if (item.enabled) {
        out.push({ id: item.id, colorId: item.colorId, order: item.order });
      }
    }
  }
  out.sort((a: EnabledItem, b: EnabledItem): number => a.order - b.order);
  if (out.length > LIST_MAX_COUNT) {
    out.length = LIST_MAX_COUNT;
  }
  return out;
}

/** 创建当天是否会直接绽放（打卡/心情恒真；习惯/任务需全部完成）。 */
export function bloomsAtCreation(mode: DayMode, completedIds: string[], settings: Settings): boolean {
  if (mode === 'checkin' || mode === 'mood') {
    return true;
  }
  const items = enabledItems(mode, settings);
  if (items.length === 0) {
    return false;
  }
  for (const item of items) {
    if (completedIds.indexOf(item.id) < 0) {
      return false;
    }
  }
  return true;
}

/** 连续天数对应的稀有花；无则空串。100 的倍数优先（300 天给樱花）。 */
export function rareFlowerForStreak(streak: number): string {
  if (!Number.isFinite(streak) || streak <= 0) {
    return '';
  }
  if (streak % 100 === 0) {
    return 'sakura';
  }
  if (streak % 30 === 0) {
    return 'camellia';
  }
  return '';
}

/** 连续天数达到阈值时应补投的 common；已解锁的跳过（不额外顺延，避免一次解锁多朵）。 */
export function streakDeliveryIds(streak: number, unlockedIds: string[]): string[] {
  const out: string[] = [];
  for (const item of STREAK_DELIVERY) {
    if (streak < item.days) {
      break;
    }
    if (unlockedIds.indexOf(item.flowerId) < 0) {
      out.push(item.flowerId);
    }
  }
  return out;
}

/** 该日期所在月的打卡色系（副本）。 */
export function monthPaletteFor(dayKey: string): string[] {
  assertDayKey(dayKey);
  const month: number = Number(dayKey.substring(5, 7));
  return copyStrings(MONTH_PALETTES[month - 1]);
}

function speciesFrequency(records: DayRecord[], dayKey: string, flowerId: string): number {
  let count: number = 0;
  for (const record of records) {
    const gap: number = daysBetweenDayKeys(record.dateKey, dayKey);
    if (gap >= 1 && gap <= SPECIES_WINDOW_DAYS && record.flowerId === flowerId) {
      count++;
    }
  }
  return count;
}

function comboUsed(records: DayRecord[], dayKey: string, flowerId: string, colorId: string): boolean {
  for (const record of records) {
    const gap: number = daysBetweenDayKeys(record.dateKey, dayKey);
    if (gap >= 1 && gap <= COMBO_WINDOW_DAYS &&
      record.flowerId === flowerId && record.colorId === colorId) {
      return true;
    }
  }
  return false;
}

/** 习惯/任务：按 order 取第一个已完成项的颜色；无则首个启用项；再空串。 */
function itemColorFor(mode: DayMode, completedIds: string[], settings: Settings): string {
  const items = enabledItems(mode, settings);
  let firstEnabledColor: string = '';
  for (const item of items) {
    if (firstEnabledColor.length === 0 && item.colorId.length > 0) {
      firstEnabledColor = item.colorId;
    }
    if (completedIds.indexOf(item.id) >= 0 && item.colorId.length > 0) {
      return item.colorId;
    }
  }
  return firstEnabledColor;
}

/** 打卡“今日色”：当月三色内，排除昨天；尽量避开 7 天内同组合。 */
function todayColorFor(records: DayRecord[], dayKey: string, flowerId: string): string {
  const palette: string[] = monthPaletteFor(dayKey);
  const yesterday: DayRecord | null = findRecordOn(records, prevDayKey(dayKey));
  const candidates: string[] = [];
  for (const colorId of palette) {
    if (palette.length > 1 && yesterday !== null && yesterday.colorId === colorId) {
      continue;
    }
    candidates.push(colorId);
  }
  const usable: string[] = candidates.length > 0 ? candidates : palette;
  if (usable.length === 0) {
    return 'amber';
  }
  const ordinal: number = dayOrdinal(dayKey);
  for (let salt: number = 0; salt < SALT_ATTEMPTS; salt++) {
    const index: number = mix32(ordinal + salt * SALT_STEP) % usable.length;
    const candidate: string = usable[index];
    if (!comboUsed(records, dayKey, flowerId, candidate)) {
      return candidate;
    }
  }
  return usable[0];
}

function pickSpeciesByHash(pool: string[], records: DayRecord[], dayKey: string): string {
  if (pool.length <= 1) {
    return pool[0];
  }
  const yesterday: DayRecord | null = findRecordOn(records, prevDayKey(dayKey));
  const ordinal: number = dayOrdinal(dayKey);
  for (let salt: number = 0; salt < SALT_ATTEMPTS; salt++) {
    const index: number = mix32(ordinal + salt * SALT_STEP) % pool.length;
    const candidate: string = pool[index];
    if (yesterday !== null && yesterday.flowerId === candidate) {
      continue;
    }
    if (speciesFrequency(records, dayKey, candidate) >= SPECIES_WINDOW_MAX) {
      continue;
    }
    return candidate;
  }
  // 放宽“7 天频次”，仍避免昨天同种。
  for (let salt: number = 0; salt < RELAXED_ATTEMPTS; salt++) {
    const index: number = mix32(ordinal + salt * SALT_STEP) % pool.length;
    const candidate: string = pool[index];
    if (yesterday === null || yesterday.flowerId !== candidate) {
      return candidate;
    }
  }
  return pool[mix32(ordinal) % pool.length];
}

function colorwayOf(flowerId: string, colorId: string): string {
  return colorwayIdFor(flowerId, colorId);
}

function buildPick(
  flowerId: string,
  colorId: string,
  speciesReason: FlowerSpeciesReason,
  colorReason: FlowerColorReason,
  rare: boolean
): FlowerPick {
  return {
    flowerId: flowerId,
    colorId: colorId,
    colorwayId: colorwayOf(flowerId, colorId),
    speciesReason: speciesReason,
    colorReason: colorReason,
    rare: rare
  };
}

function colorForPick(
  input: FlowerPickInput,
  flowerId: string,
  rare: boolean
): { colorId: string; reason: FlowerColorReason } {
  if (rare) {
    const signature: string | undefined = RARE_SIGNATURE_COLOR.get(flowerId);
    return {
      colorId: signature === undefined ? 'amber' : signature,
      reason: 'rare-signature'
    };
  }
  if (input.mode === 'mood') {
    const mapped: string | null = input.moodId === null
      ? null
      : colorIdForMood(input.settings.moodPalette, input.moodId);
    if (mapped !== null && mapped.length > 0) {
      return { colorId: mapped, reason: 'mood' };
    }
    return { colorId: todayColorFor(input.records, input.dayKey, flowerId), reason: 'today-color' };
  }
  if (input.mode === 'habit' || input.mode === 'task') {
    const itemColor: string = itemColorFor(input.mode, input.completedIds, input.settings);
    if (itemColor.length > 0) {
      return {
        colorId: itemColor,
        reason: input.mode === 'habit' ? 'habit' : 'task'
      };
    }
    return { colorId: todayColorFor(input.records, input.dayKey, flowerId), reason: 'today-color' };
  }
  return { colorId: todayColorFor(input.records, input.dayKey, flowerId), reason: 'today-color' };
}

/**
 * 选择当天的花与色。
 * 优先级：稀有里程碑（仅今天）> 新花保底（仅今天）> 日期哈希。
 */
export function pickFlower(input: FlowerPickInput): FlowerPick {
  assertDayKey(input.dayKey);
  assertDayKey(input.todayKey);
  if (compareDayKey(input.dayKey, input.todayKey) > 0) {
    throw new Error(`Cannot pick flower for future day ${input.dayKey}`);
  }

  const bloomNow: boolean = bloomsAtCreation(input.mode, input.completedIds, input.settings);
  const streakToday: number = Math.max(0, input.streakBeforeToday) + (bloomNow ? 1 : 0);
  const isToday: boolean = input.dayKey === input.todayKey;

  if (isToday) {
    const rare: string = rareFlowerForStreak(streakToday);
    if (rare.length > 0) {
      const rareColor = colorForPick(input, rare, true);
      return buildPick(rare, rareColor.colorId, 'streak-milestone', rareColor.reason, true);
    }
  }

  const pool: string[] = speciesPool(input.catalog);
  let flowerId: string = '';
  let speciesReason: FlowerSpeciesReason = 'pool-hash';

  if (isToday) {
    const pending: string[] = pendingNewSpecies(input.catalog, input.records);
    if (pending.length > 0 && pool.indexOf(pending[0]) >= 0) {
      flowerId = pending[0];
      speciesReason = 'pending-new';
    }
  }

  if (flowerId.length === 0) {
    flowerId = pickSpeciesByHash(pool, input.records, input.dayKey);
  }

  const color = colorForPick(input, flowerId, false);
  return buildPick(flowerId, color.colorId, speciesReason, color.reason, false);
}

/**
 * 稀有升华：习惯/任务当天从“生长中”养到绽放时，若命中里程碑则把当天花种升级。
 * 只允许 dayKey === todayKey、只升不降、当天只一次。
 */
export function rareUpgradeForBloom(
  dayKey: string,
  todayKey: string,
  currentFlowerId: string,
  streakBeforeToday: number
): RareUpgrade | null {
  assertDayKey(dayKey);
  assertDayKey(todayKey);
  if (dayKey !== todayKey) {
    return null;
  }
  if (currentFlowerId === 'camellia' || currentFlowerId === 'sakura') {
    return null;
  }
  const rare: string = rareFlowerForStreak(Math.max(0, streakBeforeToday) + 1);
  if (rare.length === 0) {
    return null;
  }
  const signature: string | undefined = RARE_SIGNATURE_COLOR.get(rare);
  const colorId: string = signature === undefined ? 'amber' : signature;
  return {
    flowerId: rare,
    colorId: colorId,
    colorwayId: colorwayOf(rare, colorId)
  };
}
