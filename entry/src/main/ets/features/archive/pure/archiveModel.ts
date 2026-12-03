// F4 纯 TS：月度流水行与搜索。不得 import @kit.*。
import { DayRecord } from '../../../data/Dto';
import { flowerContentOf } from '../../../data/FlowerDefs';
import { flowerColorNameOf } from '../../../domain/flowerText';
import { modeLabel, statusLabel } from '../../../domain/labels';
import { monthOf } from '../../../domain/monthKey';

export interface ArchiveRow {
  dateKey: string;
  dayLabel: string;
  flowerId: string;
  flowerName: string;
  colorId: string;
  colorName: string;
  meaning: string;
  modeLabel: string;
  status: string;
  statusLabel: string;
  note: string;
  late: boolean;
}

export interface ArchiveStats {
  days: number;
  bloomed: number;
  withered: number;
  growing: number;
}

const WEEK_LABELS: string[] = ['日', '一', '二', '三', '四', '五', '六'];

/** `2026-12-01` → `12 月 1 日 · 周二`。 */
export function archiveDayLabel(dayKey: string): string {
  const year: number = Number(dayKey.substring(0, 4));
  const month: number = Number(dayKey.substring(5, 7));
  const day: number = Number(dayKey.substring(8, 10));
  const date: Date = new Date(year, month - 1, day, 12, 0, 0, 0);
  return `${month} 月 ${day} 日 · 周${WEEK_LABELS[date.getDay()]}`;
}

export function archiveMonthLabel(month: string): string {
  const dash: number = month.indexOf('-');
  if (dash < 0) {
    return month;
  }
  return `${month.substring(0, dash)} 年 ${Number(month.substring(dash + 1))} 月`;
}

/** 单条记录 → 流水行；花名/花色/状态/备注都来自记录快照。 */
export function buildArchiveRow(record: DayRecord): ArchiveRow {
  const flower = flowerContentOf(record.flowerId);
  return {
    dateKey: record.dateKey,
    dayLabel: archiveDayLabel(record.dateKey),
    flowerId: record.flowerId,
    flowerName: flower.name,
    colorId: record.colorId,
    colorName: flowerColorNameOf(record.colorId),
    meaning: flower.meaning,
    modeLabel: modeLabel(record.mode),
    status: record.status,
    statusLabel: statusLabel(record.status),
    note: record.note,
    late: record.late === true
  };
}

/** 指定月份，按日期倒序；月份为空串时返回空数组。 */
export function buildArchiveRows(records: DayRecord[], month: string): ArchiveRow[] {
  const rows: ArchiveRow[] = [];
  if (month.length !== 7) {
    return rows;
  }
  for (const record of records) {
    if (monthOf(record.dateKey) !== month) {
      continue;
    }
    rows.push(buildArchiveRow(record));
  }
  rows.sort((a: ArchiveRow, b: ArchiveRow): number => {
    if (a.dateKey === b.dateKey) {
      return 0;
    }
    return a.dateKey < b.dateKey ? 1 : -1;
  });
  return rows;
}

/** 内存过滤：花名、花色、备注、日期、状态都可搜；空白查询原样返回。 */
export function filterArchiveRows(rows: ArchiveRow[], query: string): ArchiveRow[] {
  const keyword: string = query.trim().toLowerCase();
  if (keyword.length === 0) {
    return rows;
  }
  const out: ArchiveRow[] = [];
  for (const row of rows) {
    const haystack: string =
      `${row.dayLabel} ${row.dateKey} ${row.flowerName} ${row.colorName} ${row.meaning} ` +
      `${row.statusLabel} ${row.note}`.toLowerCase();
    if (haystack.indexOf(keyword) >= 0) {
      out.push(row);
    }
  }
  return out;
}

/** 本月统计：记录 / 绽放（含补救）/ 枯萎 / 生长中。 */
export function archiveStats(rows: ArchiveRow[]): ArchiveStats {
  let bloomed: number = 0;
  let withered: number = 0;
  let growing: number = 0;
  for (const row of rows) {
    if (row.status === 'bloomed' || row.status === 'repaired') {
      bloomed += 1;
    } else if (row.status === 'withered') {
      withered += 1;
    } else {
      growing += 1;
    }
  }
  return { days: rows.length, bloomed: bloomed, withered: withered, growing: growing };
}

/** 统计条文案：与原型 14 顶部一行一致。 */
export function archiveSummaryText(rows: ArchiveRow[]): string {
  const stats: ArchiveStats = archiveStats(rows);
  let lateCount: number = 0;
  for (const row of rows) {
    if (row.late) {
      lateCount += 1;
    }
  }
  return `本月 ${stats.days} 天 · 绽放 ${stats.bloomed} · 枯萎 ${stats.withered} · 补记 ${lateCount}`;
}
