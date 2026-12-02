// 纯 TS 月份/年份视图：DayRecord[] → GardenViewState / MonthSummary[]。
// 不 import @kit.*；不落盘、不缓存，所有统计每次现算。
import { DayRecord } from '../../../data/Dto';
import { monthOf, monthRange } from '../../../domain/monthKey';
import { buildGardenView, GardenViewState } from '../GardenViewModel';

export interface MonthSummary {
  month: string;
  flowers: number;
  /** 含 status === 'repaired'：补救后视觉即绽放。 */
  bloomed: number;
  withered: number;
  growing: number;
  firstDayKey: string | null;
  lastDayKey: string | null;
  isEmpty: boolean;
  isCurrent: boolean;
}

/** 日期键的“几号”；调用方保证是合法 key。 */
function dayOfMonth(dayKey: string): number {
  const day: number = Number(dayKey.substring(8, 10));
  return Number.isFinite(day) && day >= 1 ? day : 1;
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
 * 当前月：end = today，窗口 = 今天几号（本月 1 号到今天）。
 * 历史月：end = 月末，窗口 = 该月天数。
 * 未来月由 UI 禁止；纯函数仍按整月计算，不抛错。
 */
export function resolveGardenWindow(month: string, todayKey: string):
  { endDayKey: string; windowDays: number } {
  const range = monthRange(month);
  if (month === monthOf(todayKey)) {
    return { endDayKey: todayKey, windowDays: dayOfMonth(todayKey) };
  }
  return { endDayKey: range.endKey, windowDays: range.days };
}

/** 月份视图：窗口内记录 → 花园输入；历史月 todayStage 归零。 */
export function buildMonthView(records: DayRecord[], month: string, todayKey: string): GardenViewState {
  const window = resolveGardenWindow(month, todayKey);
  const view: GardenViewState = buildGardenView(records, window.endDayKey, window.windowDays);
  return {
    flowers: view.flowers,
    todayKey: todayKey,
    latestDayKey: view.latestDayKey,
    isEmpty: view.isEmpty,
    todayStage: month === monthOf(todayKey) ? view.todayStage : 0
  };
}

/**
 * 年度 12 个月总览。MonthSummary.month 固定为 `${year}-01` .. `${year}-12`；
 * 空月也返回，便于年份页稳定渲染 12 张卡。
 */
export function buildYearOverview(records: DayRecord[], year: number, todayKey: string): MonthSummary[] {
  const safeYear: number = Number.isInteger(year) && year >= 1 ? year : 1;
  const todayMonth: string = monthOf(todayKey);
  const months: MonthSummary[] = [];
  for (let i: number = 1; i <= 12; i++) {
    const month: string = `${pad4(safeYear)}-${i < 10 ? '0' : ''}${i}`;
    months.push({
      month: month,
      flowers: 0,
      bloomed: 0,
      withered: 0,
      growing: 0,
      firstDayKey: null,
      lastDayKey: null,
      isEmpty: true,
      isCurrent: month === todayMonth
    });
  }

  for (const record of records) {
    if (record === null || record === undefined || typeof record.dateKey !== 'string') {
      continue;
    }
    if (record.dateKey.length !== 10) {
      continue;
    }
    const prefix: string = record.dateKey.substring(0, 7);
    const monthNumber: number = Number(record.dateKey.substring(5, 7));
    if (monthNumber < 1 || monthNumber > 12) {
      continue;
    }
    // monthOf 会校验真实日历日期（含 2 月/小月），非法键不进入统计。
    if (monthOf(record.dateKey) !== prefix) {
      continue;
    }
    if (prefix !== `${pad4(safeYear)}-${record.dateKey.substring(5, 7)}`) {
      continue;
    }
    const summary: MonthSummary = months[monthNumber - 1];
    summary.flowers += 1;
    if (record.status === 'repaired' || record.status === 'bloomed') {
      summary.bloomed += 1;
    } else if (record.status === 'withered') {
      summary.withered += 1;
    } else if (record.status === 'growing') {
      summary.growing += 1;
    }
    if (summary.firstDayKey === null || record.dateKey < summary.firstDayKey) {
      summary.firstDayKey = record.dateKey;
    }
    if (summary.lastDayKey === null || record.dateKey > summary.lastDayKey) {
      summary.lastDayKey = record.dateKey;
    }
    summary.isEmpty = false;
  }
  return months;
}
