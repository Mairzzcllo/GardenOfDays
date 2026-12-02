// 纯 TS 领域函数：月份键 YYYY-MM。不得 import ArkUI/3D/Preferences。
// 月份是查询维度，不是存储分区；所有月份/年份统计都由 dateKey 派生。
import { assertDayKey } from './dateKey';

const MONTH_KEY_PATTERN: RegExp = /^(\d{4})-(\d{2})$/;

function pad2(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

function parseMonth(month: string): { year: number; month: number } {
  const match: RegExpMatchArray | null = MONTH_KEY_PATTERN.exec(month);
  if (match === null) {
    throw new Error(`Invalid month "${month}": expected YYYY-MM`);
  }
  const year: number = Number(match[1]);
  const monthNumber: number = Number(match[2]);
  if (year < 1 || monthNumber < 1 || monthNumber > 12) {
    throw new Error(`Invalid month "${month}": not a real calendar month`);
  }
  return { year: year, month: monthNumber };
}

function formatMonth(year: number, month: number): string {
  return `${year}-${pad2(month)}`;
}

/** 严格 YYYY-MM；非法值返回 false，不抛错。 */
export function isYearMonth(value: string): boolean {
  if (typeof value !== 'string') {
    return false;
  }
  const match: RegExpMatchArray | null = MONTH_KEY_PATTERN.exec(value);
  if (match === null) {
    return false;
  }
  const year: number = Number(match[1]);
  const month: number = Number(match[2]);
  return year >= 1 && month >= 1 && month <= 12;
}

/** '2026-11-30' → '2026-11'；非法 dayKey 返回空串。 */
export function monthOf(dayKey: string): string {
  if (typeof dayKey !== 'string' || dayKey.length !== 10) {
    return '';
  }
  try {
    assertDayKey(dayKey);
  } catch (err) {
    return '';
  }
  return dayKey.substring(0, 7);
}

/** 月份加减；delta 可为负。非法月份/非整数 delta 抛错。 */
export function shiftMonth(month: string, delta: number): string {
  const parsed = parseMonth(month);
  if (!Number.isInteger(delta)) {
    throw new RangeError(`Invalid month offset "${String(delta)}": expected an integer`);
  }
  const total: number = parsed.year * 12 + (parsed.month - 1) + delta;
  const nextYear: number = Math.floor(total / 12);
  const nextMonth: number = total - nextYear * 12 + 1;
  if (nextYear < 1) {
    throw new RangeError(`Month shift out of range: ${month} ${delta}`);
  }
  return formatMonth(nextYear, nextMonth);
}

/** 该月天数；用于历史月窗口与 31 槽校验。 */
export function daysInMonthOf(month: string): number {
  const parsed = parseMonth(month);
  return new Date(Date.UTC(parsed.year, parsed.month, 0)).getUTCDate();
}

/** 月份起止日期键与天数；非法月份抛错。 */
export function monthRange(month: string): { startKey: string; endKey: string; days: number } {
  const parsed = parseMonth(month);
  const days: number = daysInMonthOf(month);
  return {
    startKey: `${formatMonth(parsed.year, parsed.month)}-01`,
    endKey: `${formatMonth(parsed.year, parsed.month)}-${pad2(days)}`,
    days: days
  };
}

/** 首末日期键之间（含两端）的月份列表，升序；非法键抛错。 */
export function listMonths(firstDayKey: string, lastDayKey: string): string[] {
  assertDayKey(firstDayKey);
  assertDayKey(lastDayKey);
  const first: string = monthOf(firstDayKey);
  const last: string = monthOf(lastDayKey);
  if (first.length === 0 || last.length === 0 || first > last) {
    return [];
  }
  const months: string[] = [];
  let cursor: string = first;
  // 上限保护：即使调用方传入异常范围，也不做无限循环。
  for (let guard: number = 0; guard < 1200; guard++) {
    months.push(cursor);
    if (cursor === last) {
      break;
    }
    cursor = shiftMonth(cursor, 1);
  }
  return months;
}

/** 年份（1-based）；非法月份返回 0。 */
export function yearOfMonth(month: string): number {
  if (!isYearMonth(month)) {
    return 0;
  }
  return Number(month.substring(0, 4));
}

/** 该月是否晚于 todayKey 所在月；非法输入返回 false。 */
export function isFutureMonth(month: string, todayKey: string): boolean {
  const current: string = monthOf(todayKey);
  if (!isYearMonth(month) || current.length === 0) {
    return false;
  }
  return month > current;
}
