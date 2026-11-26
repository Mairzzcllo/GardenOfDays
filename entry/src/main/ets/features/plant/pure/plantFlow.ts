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
import { toDayKey } from '../../../domain/dateKey';
import { colorIdForMood } from '../../../domain/mood';
import { PlantInput, PlantResult, plantDay } from '../../../domain/planting';
import { cloneDayRecord } from '../../../domain/record';
import { normalizeNote } from '../../../domain/text';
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
}

export interface PlantSubmitPlan {
  input: PlantInput;
  result: PlantResult;
  nextWallet: Wallet | null;
  catalog: CatalogEntry[] | null;
  grow: GrowRequest | null;
}

/** 四模式固定花键（与 UNLOCK_RULES first-mode 一致）。 */
export function flowerIdForMode(mode: DayMode): string {
  if (mode === 'checkin') {
    return 'morning_glory';
  }
  if (mode === 'habit') {
    return 'clover';
  }
  if (mode === 'task') {
    return 'marigold';
  }
  return 'lotus';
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

/** 组装 plantDay 输入：快照只取当前模式一侧，备注原样交由领域归一。 */
export function buildPlantInput(ctx: PlantContext): PlantInput {
  const mode: DayMode = ctx.settings.currentMode;
  return {
    nowMs: ctx.nowMs,
    mode: mode,
    flowerId: flowerIdForMode(mode),
    colorId: colorIdForPlant(mode, ctx.settings, ctx.completedIds, ctx.moodId),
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
 * 提交计划：plantDay 幂等推进；stage===4 时评估解锁并发放当日绽放奖励。
 * 纯函数：不读墙钟、不写盘、不修改入参。
 */
export function planPlantSubmit(
  ctx: PlantContext,
  wallet: Wallet,
  catalog: CatalogEntry[],
  records: DayRecord[]
): PlantSubmitPlan {
  const input: PlantInput = buildPlantInput(ctx);
  const result: PlantResult = plantDay(input, ctx.existing);

  let nextWallet: Wallet | null = null;
  let nextCatalog: CatalogEntry[] | null = null;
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
    if (unlock.newlyUnlocked.length > 0) {
      nextCatalog = unlock.catalog;
    }
  }

  let grow: GrowRequest | null = null;
  if (result.created) {
    grow = { dayKey: result.record.dateKey, mode: 'full' };
  } else if (result.changed && result.record.stage === STAGE_BLOOM) {
    grow = { dayKey: result.record.dateKey, mode: 'stage' };
  }

  return {
    input: input,
    result: result,
    nextWallet: nextWallet,
    catalog: nextCatalog,
    grow: grow
  };
}

/** 编辑备注：只改 note 与 updatedAt；跨日或归一后未变化返回 null。 */
export function planNoteEdit(record: DayRecord, note: string, nowMs: number): DayRecord | null {
  const todayKey: string = toDayKey(new Date(nowMs));
  if (record.dateKey !== todayKey) {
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
