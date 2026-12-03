// 纯 TS 领域函数：每日唯一、快照与阶段推进。不得 import ArkUI/3D/Preferences。
import { DayMode, DayRecord, DayStatus, STAGE_MAX, STAGE_SPROUT, isDayMode } from '../data/Dto';
import { assertDayKey, toDayKey } from './dateKey';
import { cloneDayRecord } from './record';
import { normalizeNote } from './text';

export { normalizeNote };

export interface PlantInput {
  nowMs: number;
  mode: DayMode;
  flowerId: string;
  colorId: string;
  habitIds: string[];
  taskIds: string[];
  completedIds: string[];
  moodId: string | null;
  note: string;
  /** 目标日期；缺省用 nowMs 的本地日期。补种昨天时由特征层传入。 */
  dateKey?: string;
  /** 补记标记；只在目标日期不是今天时写入。 */
  late?: boolean;
}

export interface PlantResult {
  record: DayRecord;
  created: boolean;
  changed: boolean;
  lockedMode: DayMode;
}

export type PlantErrorCode = 'no-progress' | 'empty-snapshot' | 'invalid-mode-input' | 'stale-day';

export class PlantError extends Error {
  readonly code: PlantErrorCode;

  constructor(code: PlantErrorCode, message: string) {
    super(message);
    this.code = code;
  }
}

const MODE_LABEL: string = 'checkin|habit|task|mood';

/** 完成比例映射到 1–4 阶段；0 项或空总量抛 no-progress。 */
export function mapStageByRatio(completedCount: number, totalCount: number): number {
  if (
    completedCount <= 0 ||
    totalCount <= 0 ||
    !Number.isFinite(completedCount) ||
    !Number.isFinite(totalCount)
  ) {
    throw new PlantError(
      'no-progress',
      `Cannot map stage: completed ${String(completedCount)} / total ${String(totalCount)}`
    );
  }
  const scaled: number = Math.ceil((completedCount / totalCount) * STAGE_MAX);
  if (scaled < STAGE_SPROUT) {
    return STAGE_SPROUT;
  }
  if (scaled > STAGE_MAX) {
    return STAGE_MAX;
  }
  return scaled;
}

/** 按注入时间创建当日记录；校验模式、花、心情与快照，不读墙钟。 */
export function createDay(input: PlantInput): DayRecord {
  return createDayFor(toDayKey(new Date(input.nowMs)), input);
}

/** 按指定日期创建记录：补种昨天复用同一套校验与快照。 */
export function createDayFor(dayKey: string, input: PlantInput): DayRecord {
  assertDayKey(dayKey);
  assertValidMode(input.mode);
  if (typeof input.flowerId !== 'string' || input.flowerId.trim().length === 0) {
    throw new PlantError('invalid-mode-input', 'Invalid flowerId: expected a non-empty id');
  }
  if (input.mode === 'mood' && input.moodId === null) {
    throw new PlantError('invalid-mode-input', 'Invalid mood input: moodId is required');
  }

  const habitIds: string[] = input.mode === 'habit' ? copyIds(input.habitIds) : [];
  const taskIds: string[] = input.mode === 'task' ? copyIds(input.taskIds) : [];
  const totalCount: number = habitIds.length + taskIds.length;
  let stage: number = STAGE_MAX;
  let completedIds: string[] = [];

  if (input.mode === 'habit' || input.mode === 'task') {
    const snapshot: string[] = input.mode === 'habit' ? habitIds : taskIds;
    if (snapshot.length === 0) {
      throw new PlantError('empty-snapshot', `Empty snapshot: no enabled ids for ${input.mode} mode`);
    }
    completedIds = filterKnown(input.completedIds, snapshot);
    stage = mapStageByRatio(completedIds.length, totalCount);
  }

  const status: DayStatus = stage === STAGE_MAX ? 'bloomed' : 'growing';
  const record: DayRecord = {
    dateKey: dayKey,
    mode: input.mode,
    stage: stage,
    status: status,
    flowerId: input.flowerId,
    colorId: input.colorId,
    habitIds: habitIds,
    taskIds: taskIds,
    totalCount: totalCount,
    completedIds: completedIds,
    moodId: input.mode === 'mood' ? input.moodId : null,
    note: normalizeNote(input.note),
    createdAt: input.nowMs,
    updatedAt: input.nowMs
  };
  if (input.late === true) {
    record.late = true;
  }
  return record;
}

/** 用新的完成集推进已有记录；阶段只增不减，快照与状态不改写，返回深拷贝。 */
export function advanceDay(record: DayRecord, completedIds: string[], nowMs: number): DayRecord {
  assertValidMode(record.mode);
  if (record.mode === 'checkin' || record.mode === 'mood') {
    return cloneDayRecord(record);
  }
  const snapshot: string[] = record.mode === 'habit' ? record.habitIds : record.taskIds;
  if (snapshot.length === 0 || record.totalCount <= 0) {
    throw new PlantError('empty-snapshot', `Empty snapshot: no enabled ids for ${record.mode} mode`);
  }
  const merged: string[] = unionKnown(record.completedIds, completedIds, snapshot);
  const ratioStage: number = mapStageByRatio(merged.length, record.totalCount);
  const nextStage: number = record.stage > ratioStage ? record.stage : ratioStage;
  const nextStatus: DayStatus = statusAfterAdvance(record.status, nextStage);
  const next: DayRecord = {
    dateKey: record.dateKey,
    mode: record.mode,
    stage: nextStage,
    status: nextStatus,
    flowerId: record.flowerId,
    colorId: record.colorId,
    habitIds: copyIds(record.habitIds),
    taskIds: copyIds(record.taskIds),
    totalCount: record.totalCount,
    completedIds: merged,
    moodId: record.moodId,
    note: record.note,
    createdAt: record.createdAt,
    updatedAt: nowMs
  };
  if (record.late === true) {
    next.late = true;
  }
  return next;
}

/** 每日唯一入口：无记录则创建；有记录则锁定模式、按快照推进。 */
export function plantDay(input: PlantInput, existing: DayRecord | null): PlantResult {
  return plantDayFor(input, existing, toDayKey(new Date(input.nowMs)));
}

/** 指定目标日期的每日唯一入口：补种昨天与今天共用同一套幂等推进。 */
export function plantDayFor(
  input: PlantInput,
  existing: DayRecord | null,
  targetDayKey: string
): PlantResult {
  const targetKey: string = assertDayKey(targetDayKey);
  if (existing === null) {
    const record: DayRecord = createDayFor(targetKey, input);
    return { record: record, created: true, changed: true, lockedMode: record.mode };
  }
  if (existing.dateKey !== targetKey) {
    throw new PlantError(
      'stale-day',
      `Cannot plant ${targetKey}: existing record belongs to ${existing.dateKey}`
    );
  }
  const record: DayRecord = advanceDay(existing, input.completedIds, input.nowMs);
  const changed: boolean =
    record.stage !== existing.stage || !sameIds(record.completedIds, existing.completedIds);
  return { record: record, created: false, changed: changed, lockedMode: record.mode };
}

function statusAfterAdvance(current: DayStatus, nextStage: number): DayStatus {
  if (current === 'withered' || current === 'repaired') {
    return current;
  }
  return nextStage === STAGE_MAX ? 'bloomed' : current;
}

function assertValidMode(mode: DayMode): void {  if (!isDayMode(mode)) {
    throw new PlantError(
      'invalid-mode-input',
      `Invalid mode "${String(mode)}": expected ${MODE_LABEL}`
    );
  }
}

function copyIds(ids: string[]): string[] {
  const out: string[] = [];
  for (const id of ids) {
    out.push(id);
  }
  return out;
}

function filterKnown(ids: string[], allowed: string[]): string[] {
  const allowSet: Set<string> = new Set<string>(allowed);
  const seen: Set<string> = new Set<string>();
  const out: string[] = [];
  for (const id of ids) {
    if (allowSet.has(id) && !seen.has(id)) {
      seen.add(id);
      out.push(id);
    }
  }
  return out;
}

function unionKnown(existing: string[], incoming: string[], allowed: string[]): string[] {
  const merged: string[] = filterKnown(existing, allowed);
  const seen: Set<string> = new Set<string>(merged);
  for (const id of filterKnown(incoming, allowed)) {
    if (!seen.has(id)) {
      seen.add(id);
      merged.push(id);
    }
  }
  return merged;
}

function sameIds(a: string[], b: string[]): boolean {
  if (a.length !== b.length) {
    return false;
  }
  for (let i: number = 0; i < a.length; i++) {
    if (a[i] !== b[i]) {
      return false;
    }
  }
  return true;
}
