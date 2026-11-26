// 纯 TS 领域函数：日期键。不得 import ArkUI/3D/Preferences。

const DAY_KEY_PATTERN: RegExp = /^(\d{4})-(\d{2})-(\d{2})$/;

function pad2(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

function isLeapYear(year: number): boolean {
  return year % 4 === 0 && (year % 100 !== 0 || year % 400 === 0);
}

function daysInMonth(year: number, month: number): number {
  if (month === 2) {
    return isLeapYear(year) ? 29 : 28;
  }
  if (month === 4 || month === 6 || month === 9 || month === 11) {
    return 30;
  }
  return 31;
}

/** 校验并规范化本地日期键；非法键抛出明确错误。 */
export function assertDayKey(dayKey: string): string {
  const match: RegExpMatchArray | null = DAY_KEY_PATTERN.exec(dayKey);
  if (match === null) {
    throw new Error(`Invalid dayKey "${dayKey}": expected local YYYY-MM-DD`);
  }
  const year: number = Number(match[1]);
  const month: number = Number(match[2]);
  const day: number = Number(match[3]);
  if (month < 1 || month > 12 || day < 1 || day > daysInMonth(year, month)) {
    throw new Error(`Invalid dayKey "${dayKey}": not a real calendar date`);
  }
  return dayKey;
}

/** 本地日界 00:00 的日期键，格式 YYYY-MM-DD。 */
export function toDayKey(date: Date): string {
  if (Number.isNaN(date.getTime())) {
    throw new Error('Invalid date: toDayKey received an invalid Date');
  }
  return `${date.getFullYear()}-${pad2(date.getMonth() + 1)}-${pad2(date.getDate())}`;
}

/** 比较两个日期键：a < b 返回 -1，相等 0，a > b 返回 1。 */
export function compareDayKey(a: string, b: string): number {
  assertDayKey(a);
  assertDayKey(b);
  if (a < b) {
    return -1;
  }
  if (a > b) {
    return 1;
  }
  return 0;
}

/** 日期键是否晚于 now 的本地日期（未来日期禁止种花）。 */
export function isFutureDay(dayKey: string, now: Date): boolean {
  assertDayKey(dayKey);
  return compareDayKey(dayKey, toDayKey(now)) > 0;
}

/** 以日历日加减 n 天；n 可负。用 UTC 日序号推进，避开夏令时与本地午夜不存在日。 */
export function addDays(dayKey: string, n: number): string {
  assertDayKey(dayKey);
  if (typeof n !== 'number' || !Number.isInteger(n)) {
    throw new RangeError(`Invalid day offset "${String(n)}": expected an integer`);
  }
  return formatUtcMs(utcMidnightMs(dayKey) + n * 86400000);
}

export function nextDayKey(dayKey: string): string {
  return addDays(dayKey, 1);
}

export function prevDayKey(dayKey: string): string {
  return addDays(dayKey, -1);
}

/** to - from 的自然日天数；同日为 0，to 早于 from 为负。 */
export function daysBetweenDayKeys(from: string, to: string): number {
  assertDayKey(from);
  assertDayKey(to);
  const fromMs: number = utcMidnightMs(from);
  const toMs: number = utcMidnightMs(to);
  return Math.round((toMs - fromMs) / 86400000);
}

function utcMidnightMs(dayKey: string): number {
  const match: RegExpMatchArray = splitDayKey(dayKey);
  return Date.UTC(Number(match[1]), Number(match[2]) - 1, Number(match[3]));
}

function formatUtcMs(ms: number): string {
  const date: Date = new Date(ms);
  return `${date.getUTCFullYear()}-${pad2(date.getUTCMonth() + 1)}-${pad2(date.getUTCDate())}`;
}

function splitDayKey(dayKey: string): RegExpMatchArray {
  const match: RegExpMatchArray | null = DAY_KEY_PATTERN.exec(dayKey);
  if (match === null) {
    throw new Error(`Invalid dayKey "${dayKey}": expected local YYYY-MM-DD`);
  }
  return match;
}
