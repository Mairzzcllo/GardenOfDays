import { describe, expect, it } from 'vitest';
import type { DayRecord, DayStatus } from '../../entry/src/main/ets/data/Dto';
import { addDays } from '../../entry/src/main/ets/domain/dateKey';
import { computeStreak, isStreakDay } from '../../entry/src/main/ets/domain/streak';

function record(dateKey: string, status: DayStatus, stage: number = 4): DayRecord {
  return {
    dateKey,
    mode: 'checkin',
    stage,
    status,
    flowerId: 'daisy',
    colorId: 'amber',
    habitIds: [],
    taskIds: [],
    totalCount: 0,
    completedIds: [],
    moodId: null,
    note: '',
    createdAt: 0,
    updatedAt: 0
  };
}

function streakDays(startKey: string, count: number, status: DayStatus = 'bloomed'): DayRecord[] {
  const days: DayRecord[] = [];
  for (let i = 0; i < count; i++) {
    days.push(record(addDays(startKey, i), status));
  }
  return days;
}

describe('isStreakDay', () => {
  it('bloomed 与 repaired 计入计天', () => {
    expect(isStreakDay(record('2024-03-10', 'bloomed'))).toBe(true);
    expect(isStreakDay(record('2024-03-10', 'repaired'))).toBe(true);
  });

  it('growing 与 withered 不计天', () => {
    expect(isStreakDay(record('2024-03-10', 'growing', 2))).toBe(false);
    expect(isStreakDay(record('2024-03-10', 'withered', 2))).toBe(false);
  });
});

describe('computeStreak', () => {
  it('空记录：current 与 longest 均为 0，brokenAt 为 endDayKey', () => {
    expect(computeStreak([], '2024-03-10')).toEqual({
      current: 0,
      longest: 0,
      endDayKey: '2024-03-10',
      brokenAt: '2024-03-10'
    });
  });

  it('单日 bloomed：current 与 longest 均为 1，无中断', () => {
    expect(computeStreak([record('2024-03-10', 'bloomed')], '2024-03-10')).toEqual({
      current: 1,
      longest: 1,
      endDayKey: '2024-03-10',
      brokenAt: null
    });
  });

  it('连续 7 / 30 / 100 天边界全量计入，无中断', () => {
    for (const count of [7, 30, 100]) {
      const endDayKey: string = addDays('2024-01-01', count - 1);
      const state = computeStreak(streakDays('2024-01-01', count), endDayKey);
      expect(state.current).toBe(count);
      expect(state.longest).toBe(count);
      expect(state.brokenAt).toBeNull();
    }
  });

  it('中间缺失日中断 current，brokenAt 指向缺失日', () => {
    const records: DayRecord[] = [];
    for (let i = 0; i < 10; i++) {
      const key: string = addDays('2024-03-01', i);
      if (key !== '2024-03-05') {
        records.push(record(key, 'bloomed'));
      }
    }
    const state = computeStreak(records, '2024-03-10');
    expect(state.current).toBe(5);
    expect(state.longest).toBe(5);
    expect(state.brokenAt).toBe('2024-03-05');
  });

  it('昨天为 growing 时中断，current 只保留今天', () => {
    const records: DayRecord[] = [
      record('2024-03-09', 'growing', 2),
      record('2024-03-10', 'bloomed')
    ];
    const state = computeStreak(records, '2024-03-10');
    expect(state.current).toBe(1);
    expect(state.brokenAt).toBe('2024-03-09');
  });

  it('昨天为 withered 时中断', () => {
    const records: DayRecord[] = [
      record('2024-03-08', 'bloomed'),
      record('2024-03-09', 'withered', 2),
      record('2024-03-10', 'bloomed')
    ];
    const state = computeStreak(records, '2024-03-10');
    expect(state.current).toBe(1);
    expect(state.longest).toBe(1);
    expect(state.brokenAt).toBe('2024-03-09');
  });

  it('repaired 与 bloomed 混合计入连续', () => {
    const records: DayRecord[] = [
      record('2024-03-08', 'repaired'),
      record('2024-03-09', 'bloomed'),
      record('2024-03-10', 'repaired')
    ];
    const state = computeStreak(records, '2024-03-10');
    expect(state.current).toBe(3);
    expect(state.longest).toBe(3);
    expect(state.brokenAt).toBeNull();
  });

  it('乱序输入与升序输入结果一致', () => {
    const ordered: DayRecord[] = streakDays('2024-04-01', 5);
    const shuffled: DayRecord[] = [
      ordered[3],
      ordered[0],
      ordered[4],
      ordered[2],
      ordered[1]
    ];
    expect(computeStreak(shuffled, '2024-04-05')).toEqual(computeStreak(ordered, '2024-04-05'));
  });

  it('重复 dateKey 取后者：后者计天则计入', () => {
    const records: DayRecord[] = [
      record('2024-03-09', 'withered', 2),
      record('2024-03-10', 'withered', 2),
      record('2024-03-10', 'bloomed')
    ];
    const state = computeStreak(records, '2024-03-10');
    expect(state.current).toBe(1);
    expect(state.brokenAt).toBe('2024-03-09');
  });

  it('重复 dateKey 取后者：后者不计天则中断', () => {
    const records: DayRecord[] = [
      record('2024-03-10', 'bloomed'),
      record('2024-03-10', 'withered', 2)
    ];
    const state = computeStreak(records, '2024-03-10');
    expect(state.current).toBe(0);
    expect(state.longest).toBe(0);
    expect(state.brokenAt).toBe('2024-03-10');
  });

  it('longest 与 endDayKey 无关，且取全量最长连续区间', () => {
    const records: DayRecord[] = streakDays('2024-01-01', 10);
    records.push(record('2024-02-01', 'bloomed'));
    records.push(record('2024-02-02', 'bloomed'));
    const state = computeStreak(records, '2024-02-02');
    expect(state.longest).toBe(10);
    expect(state.current).toBe(2);
    expect(state.brokenAt).toBe('2024-01-31');
  });

  it('longest 跨未来记录统计，不受 endDayKey 截断', () => {
    const records: DayRecord[] = streakDays('2024-03-01', 4);
    const state = computeStreak(records, '2024-03-02');
    expect(state.longest).toBe(4);
    expect(state.current).toBe(2);
    expect(state.brokenAt).toBeNull();
  });

  it('非计天记录打断 longest 连续区间', () => {
    const records: DayRecord[] = [
      record('2024-05-01', 'bloomed'),
      record('2024-05-02', 'bloomed'),
      record('2024-05-03', 'withered', 2),
      record('2024-05-04', 'bloomed'),
      record('2024-05-05', 'bloomed'),
      record('2024-05-06', 'bloomed')
    ];
    const state = computeStreak(records, '2024-05-06');
    expect(state.longest).toBe(3);
    expect(state.current).toBe(3);
    expect(state.brokenAt).toBe('2024-05-03');
  });

  it('缺失日打断 longest，不按记录条数连算', () => {
    const records: DayRecord[] = [
      record('2024-06-01', 'bloomed'),
      record('2024-06-03', 'bloomed'),
      record('2024-06-04', 'bloomed')
    ];
    const state = computeStreak(records, '2024-06-04');
    expect(state.longest).toBe(2);
    expect(state.current).toBe(2);
    expect(state.brokenAt).toBe('2024-06-02');
  });

  it('endDayKey 当天缺失：current 为 0，brokenAt 为 endDayKey', () => {
    const records: DayRecord[] = [record('2024-07-01', 'bloomed')];
    const state = computeStreak(records, '2024-07-05');
    expect(state.current).toBe(0);
    expect(state.longest).toBe(1);
    expect(state.brokenAt).toBe('2024-07-05');
  });

  it('endDayKey 当天非计天：current 为 0，brokenAt 为 endDayKey', () => {
    const records: DayRecord[] = [
      record('2024-07-03', 'bloomed'),
      record('2024-07-04', 'growing', 3)
    ];
    const state = computeStreak(records, '2024-07-04');
    expect(state.current).toBe(0);
    expect(state.longest).toBe(1);
    expect(state.brokenAt).toBe('2024-07-04');
  });

  it('追溯到最早计天记录且更早无记录：brokenAt 为 null', () => {
    const records: DayRecord[] = [
      record('2024-08-01', 'repaired'),
      record('2024-08-02', 'bloomed')
    ];
    const state = computeStreak(records, '2024-08-02');
    expect(state.current).toBe(2);
    expect(state.brokenAt).toBeNull();
  });

  it('入参含非法 dateKey 时抛错', () => {
    expect(() => computeStreak([record('2024-02-30', 'bloomed')], '2024-03-01')).toThrow(
      /Invalid dayKey/
    );
    expect(() => computeStreak([record('2024/03/01', 'bloomed')], '2024-03-01')).toThrow(
      /Invalid dayKey/
    );
  });

  it('endDayKey 非法时抛错', () => {
    expect(() => computeStreak([record('2024-03-01', 'bloomed')], '2024-13-01')).toThrow(
      /Invalid dayKey/
    );
    expect(() => computeStreak([], 'today')).toThrow(/Invalid dayKey/);
  });

  it('不修改入参数组与记录', () => {
    const records: DayRecord[] = [
      record('2024-09-02', 'withered', 2),
      record('2024-09-01', 'bloomed')
    ];
    records[1].habitIds = ['h1'];
    const beforeJson: string = JSON.stringify(records);
    const beforeOrder: string = records.map((item: DayRecord) => item.dateKey).join(',');
    const habitIdsRef: string[] = records[1].habitIds;
    computeStreak(records, '2024-09-01');
    expect(JSON.stringify(records)).toBe(beforeJson);
    expect(records.map((item: DayRecord) => item.dateKey).join(',')).toBe(beforeOrder);
    expect(records[1].habitIds).toBe(habitIdsRef);
  });
});
