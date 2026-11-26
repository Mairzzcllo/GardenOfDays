import { describe, expect, it } from 'vitest';
import {
  addDays,
  assertDayKey,
  compareDayKey,
  daysBetweenDayKeys,
  isFutureDay,
  nextDayKey,
  prevDayKey,
  toDayKey
} from '../../entry/src/main/ets/domain/dateKey';

// 统一用本地时间构造 Date，避免 ISO 日期字符串按 UTC 解析导致时区漂移。
function localDate(
  year: number,
  month: number,
  day: number,
  hours: number = 12,
  minutes: number = 0,
  seconds: number = 0,
  ms: number = 0
): Date {
  return new Date(year, month - 1, day, hours, minutes, seconds, ms);
}

describe('toDayKey', () => {
  it('输出本地 YYYY-MM-DD 并对月/日补零', () => {
    expect(toDayKey(localDate(2024, 1, 5))).toBe('2024-01-05');
    expect(toDayKey(localDate(2024, 9, 9))).toBe('2024-09-09');
    expect(toDayKey(localDate(2024, 10, 10))).toBe('2024-10-10');
    expect(toDayKey(localDate(2024, 12, 31))).toBe('2024-12-31');
  });

  it('以本地 00:00 为日界：同日 23:59:59.999 仍是当天', () => {
    expect(toDayKey(localDate(2024, 5, 31, 23, 59, 59, 999))).toBe('2024-05-31');
  });

  it('跨天：次日 00:00:00.000 切换日期键', () => {
    expect(toDayKey(localDate(2024, 6, 1, 0, 0, 0, 0))).toBe('2024-06-01');
  });

  it('跨年：12-31 23:59:59.999 与 01-01 00:00:00.000 分属两年', () => {
    expect(toDayKey(localDate(2023, 12, 31, 23, 59, 59, 999))).toBe('2023-12-31');
    expect(toDayKey(localDate(2024, 1, 1, 0, 0, 0, 0))).toBe('2024-01-01');
  });

  it('闰年 2024-02-29 可正常输出', () => {
    expect(toDayKey(localDate(2024, 2, 29, 0, 0, 0, 0))).toBe('2024-02-29');
    expect(toDayKey(localDate(2024, 2, 29, 23, 59, 59, 999))).toBe('2024-02-29');
  });

  it('平年 2 月末不产生 02-29', () => {
    expect(toDayKey(localDate(2023, 2, 28, 23, 59, 59, 999))).toBe('2023-02-28');
    expect(toDayKey(localDate(2023, 3, 1, 0, 0, 0, 0))).toBe('2023-03-01');
  });

  it('整百年份按公历闰年规则处理（2000 闰年，2100 非闰年）', () => {
    expect(toDayKey(localDate(2000, 2, 29, 0, 0, 0, 0))).toBe('2000-02-29');
    expect(assertDayKey('2000-02-29')).toBe('2000-02-29');
    expect(toDayKey(localDate(2100, 2, 28, 23, 59, 59, 999))).toBe('2100-02-28');
    expect(toDayKey(localDate(2100, 3, 1, 0, 0, 0, 0))).toBe('2100-03-01');
    expect(() => assertDayKey('2100-02-29')).toThrow(/not a real calendar date/);
  });

  it('非法 Date 抛出明确错误', () => {
    expect(() => toDayKey(new Date(Number.NaN))).toThrow(/Invalid date/);
  });
});

describe('assertDayKey', () => {
  it('接受真实存在的日期键', () => {
    expect(assertDayKey('2024-02-29')).toBe('2024-02-29');
    expect(assertDayKey('2023-12-31')).toBe('2023-12-31');
  });

  it('拒绝格式错误', () => {
    expect(() => assertDayKey('2024-2-3')).toThrow(/expected local YYYY-MM-DD/);
    expect(() => assertDayKey('2024/02/03')).toThrow(/expected local YYYY-MM-DD/);
    expect(() => assertDayKey('')).toThrow(/expected local YYYY-MM-DD/);
    expect(() => assertDayKey('2024-02-03T00:00:00')).toThrow(/expected local YYYY-MM-DD/);
  });

  it('拒绝不存在的日历日期', () => {
    expect(() => assertDayKey('2024-02-30')).toThrow(/not a real calendar date/);
    expect(() => assertDayKey('2023-02-29')).toThrow(/not a real calendar date/);
    expect(() => assertDayKey('2024-13-01')).toThrow(/not a real calendar date/);
    expect(() => assertDayKey('2024-00-10')).toThrow(/not a real calendar date/);
    expect(() => assertDayKey('2024-04-31')).toThrow(/not a real calendar date/);
    expect(() => assertDayKey('2024-01-00')).toThrow(/not a real calendar date/);
  });
});

describe('compareDayKey', () => {
  it('同一天返回 0', () => {
    expect(compareDayKey('2024-02-29', '2024-02-29')).toBe(0);
  });

  it('按年/月/日字典序比较', () => {
    expect(compareDayKey('2023-12-31', '2024-01-01')).toBe(-1);
    expect(compareDayKey('2024-01-31', '2024-02-01')).toBe(-1);
    expect(compareDayKey('2024-02-28', '2024-02-29')).toBe(-1);
    expect(compareDayKey('2024-03-01', '2024-02-29')).toBe(1);
    expect(compareDayKey('2025-01-01', '2024-12-31')).toBe(1);
  });

  it('非法键参与比较时抛错', () => {
    expect(() => compareDayKey('2024-02-30', '2024-03-01')).toThrow(/Invalid dayKey/);
  });
});

describe('isFutureDay', () => {
  const now: Date = localDate(2024, 2, 29, 12, 0, 0, 0);

  it('当天任意时刻都不是未来（含 23:59:59.999）', () => {
    expect(isFutureDay('2024-02-29', now)).toBe(false);
    expect(isFutureDay('2024-02-29', localDate(2024, 2, 29, 23, 59, 59, 999))).toBe(false);
  });

  it('过去日期不是未来', () => {
    expect(isFutureDay('2024-02-28', now)).toBe(false);
    expect(isFutureDay('2023-12-31', now)).toBe(false);
  });

  it('次日、次月、次年都是未来', () => {
    expect(isFutureDay('2024-03-01', now)).toBe(true);
    expect(isFutureDay('2024-03-02', now)).toBe(true);
    expect(isFutureDay('2025-01-01', now)).toBe(true);
  });

  it('未来判定只看本地日期，不受 now 当天时间影响', () => {
    expect(isFutureDay('2024-03-01', localDate(2024, 2, 29, 0, 0, 0, 0))).toBe(true);
    expect(isFutureDay('2024-03-01', localDate(2024, 2, 29, 23, 59, 59, 999))).toBe(true);
  });

  it('非法日期键抛错', () => {
    expect(() => isFutureDay('2024-02-30', now)).toThrow(/Invalid dayKey/);
    expect(() => isFutureDay('tomorrow', now)).toThrow(/Invalid dayKey/);
  });
});

describe('addDays / nextDayKey / prevDayKey', () => {
  it('按自然日推进，跨月/跨年/闰年正确', () => {
    expect(addDays('2024-01-31', 1)).toBe('2024-02-01');
    expect(addDays('2024-02-28', 1)).toBe('2024-02-29');
    expect(addDays('2023-02-28', 1)).toBe('2023-03-01');
    expect(addDays('2024-12-31', 1)).toBe('2025-01-01');
    expect(addDays('2024-01-01', -1)).toBe('2023-12-31');
    expect(addDays('2024-03-01', -1)).toBe('2024-02-29');
  });

  it('0 与多日偏移', () => {
    expect(addDays('2024-05-06', 0)).toBe('2024-05-06');
    expect(addDays('2024-05-06', 365)).toBe('2025-05-06');
    expect(addDays('2024-05-06', -365)).toBe('2023-05-07');
  });

  it('next/prev 互为逆操作', () => {
    expect(nextDayKey('2024-02-29')).toBe('2024-03-01');
    expect(prevDayKey('2024-03-01')).toBe('2024-02-29');
    expect(prevDayKey(nextDayKey('2024-12-31'))).toBe('2024-12-31');
  });

  it('非法键或非整数偏移抛错', () => {
    expect(() => addDays('2024-02-30', 1)).toThrow(/Invalid dayKey/);
    expect(() => addDays('tomorrow', 1)).toThrow(/Invalid dayKey/);
    expect(() => addDays('2024-01-01', 1.5)).toThrow(RangeError);
    expect(() => addDays('2024-01-01', Number.NaN)).toThrow(RangeError);
  });
});

describe('daysBetweenDayKeys', () => {
  it('同日 0，相邻 1，顺序颠倒为负', () => {
    expect(daysBetweenDayKeys('2024-03-30', '2024-03-30')).toBe(0);
    expect(daysBetweenDayKeys('2024-03-30', '2024-03-31')).toBe(1);
    expect(daysBetweenDayKeys('2024-03-31', '2024-03-30')).toBe(-1);
  });

  it('跨月/跨年/闰年按自然日计算', () => {
    expect(daysBetweenDayKeys('2024-03-30', '2024-04-02')).toBe(3);
    expect(daysBetweenDayKeys('2024-02-28', '2024-03-01')).toBe(2);
    expect(daysBetweenDayKeys('2023-02-28', '2023-03-01')).toBe(1);
    expect(daysBetweenDayKeys('2024-12-31', '2025-01-01')).toBe(1);
    expect(daysBetweenDayKeys('2024-01-01', '2025-01-01')).toBe(366);
    expect(daysBetweenDayKeys('2023-01-01', '2024-01-01')).toBe(365);
  });

  it('与 addDays 一致', () => {
    for (let n = -30; n <= 30; n += 7) {
      expect(daysBetweenDayKeys('2024-01-15', addDays('2024-01-15', n))).toBe(n);
    }
  });

  it('非法键抛错', () => {
    expect(() => daysBetweenDayKeys('2024-02-30', '2024-03-01')).toThrow(/Invalid dayKey/);
    expect(() => daysBetweenDayKeys('2024-03-01', 'nope')).toThrow(/Invalid dayKey/);
  });
});