import { describe, expect, it } from 'vitest';
import { DayRecord, DayStatus } from '../../entry/src/main/ets/data/Dto';
import {
  buildMonthView,
  buildYearOverview,
  MonthSummary,
  resolveGardenWindow
} from '../../entry/src/main/ets/features/garden/pure/monthView';

function makeRecord(dateKey: string, status: DayStatus = 'bloomed', stage: number = 4): DayRecord {
  return {
    dateKey: dateKey,
    mode: 'checkin',
    stage: stage,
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

function monthOfSummary(months: MonthSummary[], month: string): MonthSummary {
  const found: MonthSummary | undefined = months.find((item: MonthSummary) => item.month === month);
  if (found === undefined) {
    throw new Error(`month not found: ${month}`);
  }
  return found;
}

describe('monthView.resolveGardenWindow', () => {
  it('当前月截止今天，窗口为今天几号', () => {
    expect(resolveGardenWindow('2026-12', '2026-12-02')).toEqual({
      endDayKey: '2026-12-02',
      windowDays: 2
    });
  });

  it('历史月使用整月', () => {
    expect(resolveGardenWindow('2026-11', '2026-12-02')).toEqual({
      endDayKey: '2026-11-30',
      windowDays: 30
    });
    expect(resolveGardenWindow('2026-12', '2027-01-05')).toEqual({
      endDayKey: '2026-12-31',
      windowDays: 31
    });
  });

  it('闰年 2 月 29 天', () => {
    expect(resolveGardenWindow('2024-02', '2026-12-02')).toEqual({
      endDayKey: '2024-02-29',
      windowDays: 29
    });
  });

  it('未来月按整月计算（UI 负责禁止）', () => {
    expect(resolveGardenWindow('2027-01', '2026-12-02')).toEqual({
      endDayKey: '2027-01-31',
      windowDays: 31
    });
  });
});

describe('monthView.buildMonthView', () => {
  it('当前月只包含本月 1 号到今天', () => {
    const records: DayRecord[] = [
      makeRecord('2026-11-30'),
      makeRecord('2026-12-01'),
      makeRecord('2026-12-02', 'growing', 3),
      makeRecord('2026-12-03')
    ];
    const view = buildMonthView(records, '2026-12', '2026-12-02');
    expect(view.flowers.map((flower) => flower.dayKey)).toEqual(['2026-12-01', '2026-12-02']);
    expect(view.latestDayKey).toBe('2026-12-02');
    expect(view.isEmpty).toBe(false);
    expect(view.todayKey).toBe('2026-12-02');
    expect(view.todayStage).toBe(3);
  });

  it('历史月使用整月并清零 todayStage', () => {
    const records: DayRecord[] = [
      makeRecord('2026-10-31'),
      makeRecord('2026-11-01'),
      makeRecord('2026-11-30', 'repaired'),
      makeRecord('2026-12-01')
    ];
    const view = buildMonthView(records, '2026-11', '2026-12-02');
    expect(view.flowers.map((flower) => flower.dayKey)).toEqual(['2026-11-01', '2026-11-30']);
    expect(view.latestDayKey).toBe('2026-11-30');
    expect(view.todayKey).toBe('2026-12-02');
    expect(view.todayStage).toBe(0);
  });

  it('空月返回 isEmpty', () => {
    const view = buildMonthView([], '2026-02', '2026-12-02');
    expect(view.flowers).toEqual([]);
    expect(view.isEmpty).toBe(true);
    expect(view.latestDayKey).toBeNull();
  });

  it('31 天月包含 31 号', () => {
    const view = buildMonthView([makeRecord('2026-12-31')], '2026-12', '2027-01-05');
    expect(view.flowers.map((flower) => flower.dayKey)).toEqual(['2026-12-31']);
  });
});

describe('monthView.buildYearOverview', () => {
  it('返回固定 12 个月并统计各状态', () => {
    const records: DayRecord[] = [
      makeRecord('2026-01-01', 'bloomed'),
      makeRecord('2026-01-02', 'repaired'),
      makeRecord('2026-01-03', 'withered'),
      makeRecord('2026-01-04', 'growing', 2),
      makeRecord('2026-11-30', 'bloomed'),
      makeRecord('2025-12-31', 'bloomed'),
      makeRecord('2026-12-02', 'growing', 3)
    ];
    const months: MonthSummary[] = buildYearOverview(records, 2026, '2026-12-02');
    expect(months.length).toBe(12);
    expect(months[0].month).toBe('2026-01');
    expect(months[11].month).toBe('2026-12');

    const january: MonthSummary = monthOfSummary(months, '2026-01');
    expect(january.flowers).toBe(4);
    expect(january.bloomed).toBe(2);
    expect(january.withered).toBe(1);
    expect(january.growing).toBe(1);
    expect(january.firstDayKey).toBe('2026-01-01');
    expect(january.lastDayKey).toBe('2026-01-04');
    expect(january.isEmpty).toBe(false);
    expect(january.isCurrent).toBe(false);

    const november: MonthSummary = monthOfSummary(months, '2026-11');
    expect(november.flowers).toBe(1);
    expect(november.bloomed).toBe(1);

    const december: MonthSummary = monthOfSummary(months, '2026-12');
    expect(december.isCurrent).toBe(true);
    expect(december.growing).toBe(1);

    const february: MonthSummary = monthOfSummary(months, '2026-02');
    expect(february.isEmpty).toBe(true);
    expect(february.flowers).toBe(0);
    expect(february.firstDayKey).toBeNull();
    expect(february.lastDayKey).toBeNull();
  });

  it('忽略其他年份与非法日期键', () => {
    const months: MonthSummary[] = buildYearOverview([
      makeRecord('2026-02-29', 'bloomed'),
      makeRecord('2025-02-28', 'bloomed'),
      makeRecord('bad', 'bloomed')
    ], 2026, '2026-12-02');
    expect(monthOfSummary(months, '2026-02').flowers).toBe(0);
    expect(months.find((item: MonthSummary) => item.month === '2025-02')).toBeUndefined();
  });

  it('非法年份仍返回 12 张空卡', () => {
    const months: MonthSummary[] = buildYearOverview([], 0, '2026-12-02');
    expect(months.length).toBe(12);
    expect(months[0].month).toBe('0001-01');
    expect(monthOfSummary(months, '0001-12').isEmpty).toBe(true);
  });
});
