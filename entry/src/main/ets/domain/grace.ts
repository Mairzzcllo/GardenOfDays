// F1 纯 TS 领域函数：空槽可读与次日宽限补种。不得 import ArkUI/3D/Preferences。
// 规则：只允许补“昨天”且 now < 今天 12:00；今天/更早/未来均只给解释，不创建记录。
import { DayRecord } from '../data/Dto';
import { compareDayKey, prevDayKey } from './dateKey';

export const BACKFILL_DEADLINE_HOUR: number = 12;

export type BackfillReason =
  | 'allowed'
  | 'out-of-window'
  | 'already-recorded'
  | 'not-yesterday'
  | 'future';

export interface BackfillTarget {
  allowed: boolean;
  targetKey: string;
  reason: BackfillReason;
  deadlineMs: number;
}

/** 空槽点击的四种可见分支（与原型 13a/13b/13c 对齐）。 */
export type EmptySlotKind = 'recorded' | 'today' | 'backfill' | 'expired' | 'earlier' | 'future';

export interface EmptySlotState {
  kind: EmptySlotKind;
  dayKey: string;
  targetKey: string;
  deadlineMs: number;
}

/** 今天 12:00 的本地时间戳；todayKey 与设备本地日期一致。 */
export function backfillDeadlineMs(todayKey: string): number {
  const year: number = Number(todayKey.substring(0, 4));
  const month: number = Number(todayKey.substring(5, 7));
  const day: number = Number(todayKey.substring(8, 10));
  return new Date(year, month - 1, day, BACKFILL_DEADLINE_HOUR, 0, 0, 0).getTime();
}

export function isLateRecord(record: DayRecord): boolean {
  return record.late === true;
}

/**
 * 昨天是否还能补种。
 * hasRecord=true 时幂等返回已有记录语义（不覆盖、不改模式）。
 */
export function resolveBackfillTarget(
  nowMs: number,
  todayKey: string,
  hasRecord: boolean
): BackfillTarget {
  const targetKey: string = prevDayKey(todayKey);
  const deadlineMs: number = backfillDeadlineMs(todayKey);
  if (hasRecord) {
    return { allowed: false, targetKey: targetKey, reason: 'already-recorded', deadlineMs: deadlineMs };
  }
  if (!Number.isFinite(nowMs) || nowMs < 0) {
    return { allowed: false, targetKey: targetKey, reason: 'out-of-window', deadlineMs: deadlineMs };
  }
  if (nowMs >= deadlineMs) {
    return { allowed: false, targetKey: targetKey, reason: 'out-of-window', deadlineMs: deadlineMs };
  }
  return { allowed: true, targetKey: targetKey, reason: 'allowed', deadlineMs: deadlineMs };
}

/** 花园空槽点击：把日期分到 today/backfill/expired/earlier/future，供弹窗直接分支。 */
export function resolveEmptySlot(
  nowMs: number,
  todayKey: string,
  dayKey: string,
  hasRecord: boolean
): EmptySlotState {
  const targetKey: string = prevDayKey(todayKey);
  const deadlineMs: number = backfillDeadlineMs(todayKey);
  if (hasRecord) {
    return { kind: 'recorded', dayKey: dayKey, targetKey: dayKey, deadlineMs: deadlineMs };
  }
  const vsToday: number = compareDayKey(dayKey, todayKey);
  if (vsToday > 0) {
    return { kind: 'future', dayKey: dayKey, targetKey: dayKey, deadlineMs: deadlineMs };
  }
  if (vsToday === 0) {
    return { kind: 'today', dayKey: dayKey, targetKey: dayKey, deadlineMs: deadlineMs };
  }
  if (compareDayKey(dayKey, targetKey) === 0) {
    const allowed: boolean = nowMs < deadlineMs;
    return {
      kind: allowed ? 'backfill' : 'expired',
      dayKey: dayKey,
      targetKey: dayKey,
      deadlineMs: deadlineMs
    };
  }
  return { kind: 'earlier', dayKey: dayKey, targetKey: dayKey, deadlineMs: deadlineMs };
}

/** 补种截止的短文案：今天 12:00。 */
export function backfillDeadlineLabel(todayKey: string): string {
  const deadline: Date = new Date(backfillDeadlineMs(todayKey));
  return `${deadline.getMonth() + 1} 月 ${deadline.getDate()} 日 ${BACKFILL_DEADLINE_HOUR}:00`;
}

/** 距离截止的整小时数；已过截止返回 0。 */
export function backfillHoursLeft(nowMs: number, todayKey: string): number {
  const left: number = backfillDeadlineMs(todayKey) - nowMs;
  return left <= 0 ? 0 : Math.ceil(left / 3600000);
}
