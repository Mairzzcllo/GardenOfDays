// F2 提醒纯逻辑：时间格式化 + 下一次提醒时刻。不得 import @kit.*。
import { Settings } from '../../../data/Dto';

export const DEFAULT_REMINDER_MINUTES: number = 21 * 60 + 30;

function pad2(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

/** 默认 21:30；旧数据/非法值回落到默认。 */
export function reminderMinutesOf(settings: Settings): number {
  const value: number = settings.reminderMinutes === undefined ?
    DEFAULT_REMINDER_MINUTES : settings.reminderMinutes;
  if (!Number.isFinite(value) || value < 0 || value >= 24 * 60) {
    return DEFAULT_REMINDER_MINUTES;
  }
  return Math.trunc(value);
}

/** `1290` → `21:30`。 */
export function reminderTimeLabel(minutes: number): string {
  const hour: number = Math.floor(minutes / 60);
  const minute: number = minutes % 60;
  return `${pad2(hour)}:${pad2(minute)}`;
}

/**
 * 下一次提醒的本地 epoch 毫秒：
 * - 今天没有记录且当前早于提醒时刻 → 今天；
 * - 否则 → 明天同一时刻。
 * 跨月/跨年交给 Date；一次性提醒由调用方在到达后重挂。
 */
export function nextReminderAt(nowMs: number, minutes: number, hasTodayRecord: boolean): number {
  const safe: number = Number.isFinite(minutes) && minutes >= 0 && minutes < 24 * 60 ?
    Math.trunc(minutes) : DEFAULT_REMINDER_MINUTES;
  const now: Date = new Date(nowMs);
  const at: Date = new Date(
    now.getFullYear(), now.getMonth(), now.getDate(),
    Math.floor(safe / 60), safe % 60, 0, 0
  );
  if (hasTodayRecord || at.getTime() <= nowMs) {
    at.setDate(at.getDate() + 1);
  }
  return at.getTime();
}
