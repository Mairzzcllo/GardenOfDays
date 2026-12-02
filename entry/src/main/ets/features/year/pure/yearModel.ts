// 纯 TS 年份总览模型：在 monthView 的 12 月统计上补年度总数、年份边界与范围文案。
// 不 import @kit.*；不缓存、不落盘。
import { DayRecord } from '../../../data/Dto';
import { monthOf } from '../../../domain/monthKey';
import { buildYearOverview, MonthSummary } from '../../garden/pure/monthView';

export interface YearTotals {
  days: number;
  bloomed: number;
  withered: number;
  growing: number;
}

export interface YearOverview {
  year: number;
  months: MonthSummary[];
  totals: YearTotals;
  firstDayKey: string | null;
  lastDayKey: string | null;
  rangeLabel: string;
  isEmpty: boolean;
}

function currentYearOf(todayKey: string): number {
  const month: string = monthOf(todayKey);
  if (month.length === 0) {
    return 0;
  }
  return Number(month.substring(0, 4));
}

function pad4(year: number): string {
  if (year >= 1000) {
    return `${year}`;
  }
  if (year >= 100) {
    return `0${year}`;
  }
  if (year >= 10) {
    return `00${year}`;
  }
  return `000${year}`;
}

/**
 * 年份范围 = 首条记录年份 ~ 当前年；无记录时只有当前年。
 * 未来年份记录不扩张范围（未来年不可选）。
 */
export function yearBounds(records: DayRecord[], todayKey: string): { minYear: number; maxYear: number } {
  const currentYear: number = currentYearOf(todayKey);
  const safeCurrent: number = currentYear > 0 ? currentYear : 1;
  let minYear: number = safeCurrent;
  for (const record of records) {
    const month: string = monthOf(record.dateKey);
    if (month.length === 0) {
      continue;
    }
    const year: number = Number(month.substring(0, 4));
    if (year >= 1 && year < minYear) {
      minYear = year;
    }
  }
  return { minYear: minYear, maxYear: safeCurrent };
}

export function buildYearView(records: DayRecord[], year: number, todayKey: string): YearOverview {
  const safeYear: number = Number.isInteger(year) && year >= 1 ? year : currentYearOf(todayKey);
  const months: MonthSummary[] = buildYearOverview(records, safeYear, todayKey);
  const totals: YearTotals = { days: 0, bloomed: 0, withered: 0, growing: 0 };
  let firstDayKey: string | null = null;
  let lastDayKey: string | null = null;
  for (const month of months) {
    totals.days += month.flowers;
    totals.bloomed += month.bloomed;
    totals.withered += month.withered;
    totals.growing += month.growing;
    if (month.firstDayKey !== null && (firstDayKey === null || month.firstDayKey < firstDayKey)) {
      firstDayKey = month.firstDayKey;
    }
    if (month.lastDayKey !== null && (lastDayKey === null || month.lastDayKey > lastDayKey)) {
      lastDayKey = month.lastDayKey;
    }
  }
  const isEmpty: boolean = totals.days === 0;
  let rangeLabel: string = '';
  if (isEmpty) {
    rangeLabel = safeYear === currentYearOf(todayKey) ? '今年还没有记录' : '这一年没有记录';
  } else {
    const end: string = safeYear === currentYearOf(todayKey) ?
      '至今' : (lastDayKey === null ? pad4(safeYear) + '-12-31' : lastDayKey);
    rangeLabel = `${firstDayKey === null ? '' : firstDayKey} ~ ${end}`;
  }
  return {
    year: safeYear,
    months: months,
    totals: totals,
    firstDayKey: firstDayKey,
    lastDayKey: lastDayKey,
    rangeLabel: rangeLabel,
    isEmpty: isEmpty
  };
}
