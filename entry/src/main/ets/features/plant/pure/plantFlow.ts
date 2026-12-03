// M4 种花纯流程：模式→花/色、快照、提交计划、备注编辑。不得 import @kit.*。
import {
  CatalogEntry,
  DailyTask,
  DayMode,
  DayRecord,
  Habit,
  LIST_MAX_COUNT,
  STAGE_BLOOM,
  Settings,
  Wallet
} from '../../../data/Dto';
import { compareDayKey, daysBetweenDayKeys, prevDayKey, toDayKey } from '../../../domain/dateKey';
import { colorIdForMood } from '../../../domain/mood';
import { PlantError, PlantInput, PlantResult, plantDayFor } from '../../../domain/planting';
import { cloneDayRecord } from '../../../domain/record';
import { normalizeNote } from '../../../domain/text';
import { computeStreak } from '../../../domain/streak';
import {
  FlowerPick,
  pickFlower,
  rareUpgradeForBloom
} from '../../../domain/flowerPick';
import { GrowRequest } from '../../shell/pure/growRequest';
import { planUnlocks, UnlockPlan } from '../../shell/pure/bootstrapPlan';

export const PLANT_COLOR_DEFAULT: string = 'amber';

export interface PlantContext {
  settings: Settings;
  existing: DayRecord | null;
  completedIds: string[];
  moodId: string | null;
  note: string;
  nowMs: number;
  /** F1 补种目标日期；空/缺省 = 今天。 */
  targetDayKey?: string;
}

export interface PlantSubmitPlan {
  input: PlantInput;
  result: PlantResult;
  nextWallet: Wallet | null;
  catalog: CatalogEntry[] | null;
  grow: GrowRequest | null;
  /** 本次绽放新解锁的花；由页面在图鉴入口出红点/回花园展示解锁卡。 */
  newlyUnlocked: string[];
}

/** 解析目标日期并拒绝未来日期；空串回落到今天。 */
export function resolveTargetDayKey(ctx: PlantContext): string {
  const todayKey: string = toDayKey(new Date(ctx.nowMs));
  const raw: string = ctx.targetDayKey === undefined ? '' : ctx.targetDayKey;
  if (raw.length === 0) {
    return todayKey;
  }
  if (compareDayKey(raw, todayKey) > 0) {
    throw new PlantError('stale-day', `Cannot plant future day ${raw}`);
  }
  return raw;
}

function streakBefore(records: DayRecord[], targetKey: string): number {
  return computeStreak(records, prevDayKey(targetKey)).current;
}

function pickForContext(
  ctx: PlantContext,
  catalog: CatalogEntry[],
  records: DayRecord[],
  targetKey: string,
  todayKey: string
): FlowerPick {
  return pickFlower({
    dayKey: targetKey,
    todayKey: todayKey,
    mode: ctx.settings.currentMode,
    moodId: ctx.moodId,
    completedIds: ctx.completedIds,
    settings: ctx.settings,
    catalog: catalog,
    records: records,
    streakBeforeToday: streakBefore(records, targetKey)
  });
}

/** 种花页预览只取“花色”；花种仍由提交时确定，不提前泄露。 */
export function previewFlower(
  ctx: PlantContext,
  catalog: CatalogEntry[],
  records: DayRecord[]
): FlowerPick {
  const todayKey: string = toDayKey(new Date(ctx.nowMs));
  const targetKey: string = resolveTargetDayKey(ctx);
  return pickForContext(ctx, catalog, records, targetKey, todayKey);
}

/** 四模式固定花键（与 UNLOCK_RULES first-mode 一致）。 */
export function flowerIdForMode(mode: DayMode): string {
  if (mode === 'checkin') {
    return 'daisy';
  }
  if (mode === 'habit') {
    return 'cosmos';
  }
  if (mode === 'task') {
    return 'lavender';
  }
  return 'lily';
}

function firstPaletteColor(settings: Settings): string | null {
  if (!Array.isArray(settings.moodPalette)) {
    return null;
  }
  for (const option of settings.moodPalette) {
    if (option === null || option === undefined) {
      continue;
    }
    if (typeof option.colorId === 'string' && option.colorId.length > 0) {
      return option.colorId;
    }
  }
  return null;
}

function colorIdForHabit(settings: Settings, completedIds: string[]): string {
  for (const id of completedIds) {
    for (const item of settings.habits) {
      if (item.id === id) {
        if (typeof item.colorId === 'string' && item.colorId.length > 0) {
          return item.colorId;
        }
        break;
      }
    }
  }
  let firstEnabled: string | null = null;
  let firstEnabledOrder: number = Number.MAX_SAFE_INTEGER;
  for (const item of settings.habits) {
    if (!item.enabled) {
      continue;
    }
    if (item.colorId.length === 0) {
      continue;
    }
    if (item.order < firstEnabledOrder) {
      firstEnabledOrder = item.order;
      firstEnabled = item.colorId;
    }
  }
  return firstEnabled !== null ? firstEnabled : PLANT_COLOR_DEFAULT;
}

function colorIdForTask(settings: Settings, completedIds: string[]): string {
  for (const id of completedIds) {
    for (const item of settings.tasks) {
      if (item.id === id) {
        if (typeof item.colorId === 'string' && item.colorId.length > 0) {
          return item.colorId;
        }
        break;
      }
    }
  }
  let firstEnabled: string | null = null;
  let firstEnabledOrder: number = Number.MAX_SAFE_INTEGER;
  for (const item of settings.tasks) {
    if (!item.enabled) {
      continue;
    }
    if (item.colorId.length === 0) {
      continue;
    }
    if (item.order < firstEnabledOrder) {
      firstEnabledOrder = item.order;
      firstEnabled = item.colorId;
    }
  }
  return firstEnabled !== null ? firstEnabled : PLANT_COLOR_DEFAULT;
}

/** mood 用映射色（空回落首个非空心情色）；habit/task 用完成项色，其次首个启用项，最后 amber。 */
export function colorIdForPlant(
  mode: DayMode,
  settings: Settings,
  completedIds: string[],
  moodId: string | null
): string {
  if (mode === 'checkin') {
    return PLANT_COLOR_DEFAULT;
  }
  if (mode === 'mood') {
    if (moodId !== null) {
      const mapped: string | null = colorIdForMood(settings.moodPalette, moodId);
      if (mapped !== null && mapped.length > 0) {
        return mapped;
      }
    }
    const fallback: string | null = firstPaletteColor(settings);
    return fallback !== null ? fallback : PLANT_COLOR_DEFAULT;
  }
  if (mode === 'habit') {
    return colorIdForHabit(settings, completedIds);
  }
  return colorIdForTask(settings, completedIds);
}

function sortHabits(habits: Habit[]): Habit[] {
  const sorted: Habit[] = [];
  for (const item of habits) {
    sorted.push(item);
  }
  sorted.sort((a: Habit, b: Habit): number => a.order - b.order);
  return sorted;
}

function sortTasks(tasks: DailyTask[]): DailyTask[] {
  const sorted: DailyTask[] = [];
  for (const item of tasks) {
    sorted.push(item);
  }
  sorted.sort((a: DailyTask, b: DailyTask): number => a.order - b.order);
  return sorted;
}

/** 启用项按 order 升序、最多 LIST_MAX_COUNT 项。 */
function enabledHabitIds(settings: Settings): string[] {
  const ids: string[] = [];
  for (const item of sortHabits(settings.habits)) {
    if (!item.enabled) {
      continue;
    }
    if (ids.length >= LIST_MAX_COUNT) {
      break;
    }
    ids.push(item.id);
  }
  return ids;
}

function enabledTaskIds(settings: Settings): string[] {
  const ids: string[] = [];
  for (const item of sortTasks(settings.tasks)) {
    if (!item.enabled) {
      continue;
    }
    if (ids.length >= LIST_MAX_COUNT) {
      break;
    }
    ids.push(item.id);
  }
  return ids;
}

function copyIds(ids: string[]): string[] {
  const out: string[] = [];
  for (const id of ids) {
    out.push(id);
  }
  return out;
}

/** 组装 plantDay 输入：快照只取当前模式一侧；pick 为空时沿用旧的模式固定花/色（兼容预览）。 */
export function buildPlantInput(ctx: PlantContext, pick?: FlowerPick | null): PlantInput {
  const mode: DayMode = ctx.settings.currentMode;
  const hasPick: boolean = pick !== undefined && pick !== null;
  const todayKey: string = toDayKey(new Date(ctx.nowMs));
  const targetKey: string = resolveTargetDayKey(ctx);
  return {
    nowMs: ctx.nowMs,
    dateKey: targetKey,
    late: targetKey !== todayKey,
    mode: mode,
    flowerId: hasPick ? (pick as FlowerPick).flowerId : flowerIdForMode(mode),
    colorId: hasPick
      ? (pick as FlowerPick).colorId
      : colorIdForPlant(mode, ctx.settings, ctx.completedIds, ctx.moodId),
    habitIds: mode === 'habit' ? enabledHabitIds(ctx.settings) : [],
    taskIds: mode === 'task' ? enabledTaskIds(ctx.settings) : [],
    completedIds: copyIds(ctx.completedIds),
    moodId: mode === 'mood' ? ctx.moodId : null,
    note: ctx.note
  };
}

function mergeRecords(records: DayRecord[], record: DayRecord): DayRecord[] {
  const out: DayRecord[] = [];
  let replaced: boolean = false;
  for (const item of records) {
    if (item.dateKey === record.dateKey) {
      out.push(record);
      replaced = true;
    } else {
      out.push(item);
    }
  }
  if (!replaced) {
    out.push(record);
  }
  return out;
}

/**
 * 提交计划：plantDay 幂等推进；创建日按 (日期, 模式) 选花/色；
 * 习惯/任务当天养到绽放时可升华稀有；stage===4 时评估解锁、连续投放与绽放奖励。
 * 纯函数：不读墙钟、不写盘、不修改入参。
 */
export function planPlantSubmit(
  ctx: PlantContext,
  wallet: Wallet,
  catalog: CatalogEntry[],
  records: DayRecord[]
): PlantSubmitPlan {
  const todayKey: string = toDayKey(new Date(ctx.nowMs));
  const targetKey: string = resolveTargetDayKey(ctx);
  const streakBeforeToday: number = streakBefore(records, todayKey);

  let pick: FlowerPick | null = null;
  if (ctx.existing === null) {
    pick = pickForContext(ctx, catalog, records, targetKey, todayKey);
  }

  const input: PlantInput = buildPlantInput(ctx, pick);
  const result: PlantResult = plantDayFor(input, ctx.existing, targetKey);

  // 习惯/任务先创建“生长中”，当天养到绽放时允许一次稀有升华（只升不降）。
  if (targetKey === todayKey && !result.created && result.changed &&
    result.record.stage === STAGE_BLOOM) {
    const upgrade = rareUpgradeForBloom(
      todayKey,
      todayKey,
      result.record.flowerId,
      streakBeforeToday
    );
    if (upgrade !== null) {
      result.record.flowerId = upgrade.flowerId;
      result.record.colorId = upgrade.colorId;
      result.record.updatedAt = ctx.nowMs;
      input.flowerId = upgrade.flowerId;
      input.colorId = upgrade.colorId;
      result.changed = true;
    }
  }

  let nextWallet: Wallet | null = null;
  let nextCatalog: CatalogEntry[] | null = null;
  let newlyUnlocked: string[] = [];
  if (result.record.stage === STAGE_BLOOM) {
    const nextRecords: DayRecord[] = mergeRecords(records, result.record);
    const unlock: UnlockPlan = planUnlocks(
      nextRecords,
      catalog,
      result.record,
      ctx.nowMs,
      wallet
    );
    nextWallet = unlock.wallet;
    newlyUnlocked = unlock.newlyUnlocked;
    if (unlock.newlyUnlocked.length > 0) {
      nextCatalog = unlock.catalog;
    }
  }

  let grow: GrowRequest | null = null;
  if (result.created) {
    // 当天种花走 4 秒 full；补记没有当天仪式，走 stage（1.2–1.8s）。
    grow = { dayKey: result.record.dateKey, mode: targetKey === todayKey ? 'full' : 'stage' };
  } else if (result.changed && result.record.stage === STAGE_BLOOM) {
    grow = { dayKey: result.record.dateKey, mode: 'stage' };
  }

  return {
    input: input,
    result: result,
    nextWallet: nextWallet,
    catalog: nextCatalog,
    grow: grow,
    newlyUnlocked: newlyUnlocked
  };
}

/** 编辑备注：今天及之前 7 天可改；更早/未来或归一后未变化返回 null。 */
export function planNoteEdit(record: DayRecord, note: string, nowMs: number): DayRecord | null {
  const todayKey: string = toDayKey(new Date(nowMs));
  const gap: number = daysBetweenDayKeys(record.dateKey, todayKey);
  if (gap < 0 || gap > 7) {
    return null;
  }
  const normalized: string = normalizeNote(note);
  if (normalized === record.note) {
    return null;
  }
  const next: DayRecord = cloneDayRecord(record);
  next.note = normalized;
  next.updatedAt = nowMs;
  return next;
}
