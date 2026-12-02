import { describe, expect, it } from 'vitest';
import {
  daysInMonthOf,
  isFutureMonth,
  isYearMonth,
  listMonths,
  monthOf,
  monthRange,
  shiftMonth,
  yearOfMonth
} from '../../entry/src/main/ets/domain/monthKey';

describe('monthKey.isYearMonth', () => {
  it('接受合法 YYYY-MM', () => {
    expect(isYearMonth('2026-01')).toBe(true);
    expect(isYearMonth('2026-12')).toBe(true);
    expect(isYearMonth('2024-02')).toBe(true);
  });

  it('拒绝非法格式与越界月份', () => {
    expect(isYearMonth('2026-1')).toBe(false);
    expect(isYearMonth('2026-13')).toBe(false);
    expect(isYearMonth('2026-00')).toBe(false);
    expect(isYearMonth('0000-01')).toBe(false);
    expect(isYearMonth('2026-01-01')).toBe(false);
    expect(isYearMonth('')).toBe(false);
  });
});

describe('monthKey.monthOf', () => {
  it('从 dateKey 取月份', () => {
    expect(monthOf('2026-11-30')).toBe('2026-11');
    expect(monthOf('2026-01-01')).toBe('2026-01');
  });

  it('非法 dateKey 返回空串', () => {
    expect(monthOf('2026-02-30')).toBe('');
    expect(monthOf('bad')).toBe('');
    expect(monthOf('')).toBe('');
  });
});

describe('monthKey.shiftMonth', () => {
  it('跨年加减', () => {
    expect(shiftMonth('2026-01', -1)).toBe('2025-12');
    expect(shiftMonth('2025-12', 1)).toBe('2026-01');
    expect(shiftMonth('2026-07', -18)).toBe('2025-01');
    expect(shiftMonth('2026-12', 12)).toBe('2027-12');
  });

  it('偏移 0 保持原值', () => {
    expect(shiftMonth('2026-03', 0)).toBe('2026-03');
  });

  it('非法输入抛错', () => {
    expect(() => shiftMonth('2026-13', 1)).toThrow();
    expect(() => shiftMonth('2026-01', 1.5)).toThrow();
    expect(() => shiftMonth('2026-01', -30000)).toThrow();
  });
});

describe('monthKey.monthRange / daysInMonthOf', () => {
  it('闰年 2 月 29 天', () => {
    expect(daysInMonthOf('2024-02')).toBe(29);
    expect(monthRange('2024-02')).toEqual({ startKey: '2024-02-01', endKey: '2024-02-29', days: 29 });
  });

  it('平年 2 月 28 天', () => {
    expect(daysInMonthOf('2023-02')).toBe(28);
  });

  it('30 / 31 天月份', () => {
    expect(monthRange('2026-04')).toEqual({ startKey: '2026-04-01', endKey: '2026-04-30', days: 30 });
    expect(monthRange('2026-12')).toEqual({ startKey: '2026-12-01', endKey: '2026-12-31', days: 31 });
  });

  it('非法月份抛错', () => {
    expect(() => monthRange('2026-00')).toThrow();
    expect(() => daysInMonthOf('bad')).toThrow();
  });
});

describe('monthKey.listMonths', () => {
  it('跨年按升序列出', () => {
    expect(listMonths('2025-11-15', '2026-02-03')).toEqual([
      '2025-11',
      '2025-12',
      '2026-01',
      '2026-02'
    ]);
  });

  it('同月只返回一项', () => {
    expect(listMonths('2026-11-01', '2026-11-30')).toEqual(['2026-11']);
  });

  it('反向或非法返回空数组', () => {
    expect(listMonths('2026-11-01', '2026-10-01')).toEqual([]);
    expect(() => listMonths('bad', '2026-10-01')).toThrow();
  });
});

describe('monthKey.yearOfMonth / isFutureMonth', () => {
  it('年份与未来月', () => {
    expect(yearOfMonth('2026-11')).toBe(2026);
    expect(yearOfMonth('bad')).toBe(0);
    expect(isFutureMonth('2026-12', '2026-11-30')).toBe(true);
    expect(isFutureMonth('2026-11', '2026-11-30')).toBe(false);
    expect(isFutureMonth('2026-10', '2026-11-30')).toBe(false);
    expect(isFutureMonth('bad', '2026-11-30')).toBe(false);
  });
});
