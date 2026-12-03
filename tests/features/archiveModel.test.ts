import { describe, expect, it } from 'vitest';
import { DayRecord } from '../../entry/src/main/ets/data/Dto';
import {
  archiveDayLabel,
  archiveStats,
  archiveSummaryText,
  buildArchiveRow,
  buildArchiveRows,
  filterArchiveRows
} from '../../entry/src/main/ets/features/archive/pure/archiveModel';

function record(dateKey: string, flowerId: string, colorId: string, note: string,
  late: boolean = false): DayRecord {
  return {
    dateKey: dateKey,
    mode: 'checkin',
    stage: 4,
    status: 'bloomed',
    flowerId: flowerId,
    colorId: colorId,
    habitIds: [],
    taskIds: [],
    totalCount: 0,
    completedIds: [],
    moodId: null,
    note: note,
    createdAt: 1,
    updatedAt: 1,
    late: late
  };
}

describe('buildArchiveRows', () => {
  it('只取目标月份并按日期倒序', () => {
    const rows = buildArchiveRows([
      record('2026-12-01', 'daisy', 'sand', ''),
      record('2026-11-30', 'daisy', 'sand', ''),
      record('2026-12-03', 'cosmos', 'rose', '')
    ], '2026-12');
    expect(rows.map((row) => row.dateKey)).toEqual(['2026-12-03', '2026-12-01']);
  });

  it('行内带花名、花色、状态与补记', () => {
    const row = buildArchiveRow(record('2026-12-01', 'daisy', 'blue', '今天很好', true));
    expect(row.flowerName).toBe('白雏菊');
    expect(row.colorName).toBe('雾蓝');
    expect(row.statusLabel).toBe('已绽放');
    expect(row.late).toBe(true);
    expect(row.dayLabel).toBe('12 月 1 日 · 周二');
  });

  it('空月份返回空数组', () => {
    expect(buildArchiveRows([], '')).toEqual([]);
  });
});

describe('filterArchiveRows', () => {
  const rows = buildArchiveRows([
    record('2026-12-01', 'daisy', 'blue', '读完《小径分岔的花园》'),
    record('2026-12-02', 'cosmos', 'rose', '跑了五公里')
  ], '2026-12');

  it('可按花名搜索', () => {
    expect(filterArchiveRows(rows, '白雏菊').map((row) => row.dateKey)).toEqual(['2026-12-01']);
  });

  it('可按备注/花色搜索，中文不区分大小写', () => {
    expect(filterArchiveRows(rows, '五公里').length).toBe(1);
    expect(filterArchiveRows(rows, '玫瑰').length).toBe(1);
  });

  it('空白查询原样返回', () => {
    expect(filterArchiveRows(rows, '   ')).toEqual(rows);
  });
});

describe('archiveStats / summary', () => {
  it('统计记录、绽放、枯萎与补记', () => {
    const rows = buildArchiveRows([
      record('2026-12-01', 'daisy', 'blue', '', true),
      record('2026-12-02', 'cosmos', 'rose', '')
    ], '2026-12');
    const stats = archiveStats(rows);
    expect(stats.days).toBe(2);
    expect(stats.bloomed).toBe(2);
    expect(archiveSummaryText(rows)).toContain('补记 1');
  });

  it('日期标签含星期', () => {
    expect(archiveDayLabel('2026-12-02')).toBe('12 月 2 日 · 周三');
  });
});
