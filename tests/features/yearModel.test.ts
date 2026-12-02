import { describe, expect, it } from 'vitest';
import { DayRecord } from '../../entry/src/main/ets/data/Dto';
import { buildYearView, yearBounds } from '../../entry/src/main/ets/features/year/pure/yearModel';

function makeRecord(dateKey: string, status: DayRecord['status'] = 'bloomed'): DayRecord {
  return {
    dateKey: dateKey,
    mode: 'checkin',
    stage: 4,
    status: status,
    flowerId: 'daisy',
    colorId: 'amber',
    habitIds: [],
    taskIds: [],
    totalCount: 1,
    completedIds: [],
    moodId: null,
    note: '',
    createdAt: 1000,
    updatedAt: 1000
  };
}

describe('yearModel.yearBounds', () => {
  it('首条记录年份到当前年', () => {
    expect(yearBounds([
      makeRecord('2023-05-01'),
      makeRecord('2024-01-01'),
      makeRecord('2026-12-01')
    ], '2026-12-02')).toEqual({ minYear: 2023, maxYear: 2026 });
  });

  it('无记录只有当前年；未来记录不扩张', () => {
    expect(yearBounds([], '2026-12-02')).toEqual({ minYear: 2026, maxYear: 2026 });
    expect(yearBounds([makeRecord('2028-01-01')], '2026-12-02')).toEqual({
      minYear: 2026,
      maxYear: 2026
    });
  });
});

describe('yearModel.buildYearView', () => {
  it('汇总 12 个月并生成当前年范围', () => {
    const view = buildYearView([
      makeRecord('2026-01-05'),
      makeRecord('2026-01-06', 'repaired'),
      makeRecord('2026-11-30', 'withered')
    ], 2026, '2026-12-02');
    expect(view.months.length).toBe(12);
    expect(view.totals).toEqual({ days: 3, bloomed: 2, withered: 1, growing: 0 });
    expect(view.firstDayKey).toBe('2026-01-05');
    expect(view.lastDayKey).toBe('2026-11-30');
    expect(view.rangeLabel).toBe('2026-01-05 ~ 至今');
    expect(view.isEmpty).toBe(false);
  });

  it('历史年使用实际末日', () => {
    const view = buildYearView([
      makeRecord('2025-01-03'),
      makeRecord('2025-12-28')
    ], 2025, '2026-12-02');
    expect(view.rangeLabel).toBe('2025-01-03 ~ 2025-12-28');
  });

  it('空年文案区分当前年', () => {
    expect(buildYearView([], 2026, '2026-12-02').rangeLabel).toBe('今年还没有记录');
    expect(buildYearView([], 2025, '2026-12-02').rangeLabel).toBe('这一年没有记录');
    expect(buildYearView([], 2025, '2026-12-02').isEmpty).toBe(true);
  });

  it('非法年份回落到当前年', () => {
    expect(buildYearView([], 0, '2026-12-02').year).toBe(2026);
    expect(buildYearView([], -3, '2026-12-02').year).toBe(2026);
  });

  it('生长中也计入年度总数', () => {
    const view = buildYearView([
      makeRecord('2026-12-02', 'growing')
    ], 2026, '2026-12-02');
    expect(view.totals).toEqual({ days: 1, bloomed: 0, withered: 0, growing: 1 });
  });

  it('非法 todayKey 时 yearBounds 仍给出可用当前年', () => {
    expect(yearBounds([], 'bad')).toEqual({ minYear: 1, maxYear: 1 });
  });
});
