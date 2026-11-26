import { describe, expect, it } from 'vitest';
import type { DayRecord, DayStatus } from '../../entry/src/main/ets/data/Dto';
import { applyDayEnd } from '../../entry/src/main/ets/domain/dayRollover';

const NOW: number = 1700000000000;

function record(dateKey: string, status: DayStatus, stage: number = 4): DayRecord {
  return {
    dateKey,
    mode: 'checkin',
    stage,
    status,
    flowerId: 'daisy',
    colorId: 'amber',
    habitIds: ['h1'],
    taskIds: ['t1'],
    totalCount: 2,
    completedIds: ['h1'],
    moodId: null,
    note: 'note',
    createdAt: 1000,
    updatedAt: 2000
  };
}

describe('applyDayEnd', () => {
  it('昨日 growing 且 stage < 4 转 withered，updatedAt 写 nowMs', () => {
    const result = applyDayEnd([record('2024-03-09', 'growing', 2)], '2024-03-10', NOW);
    expect(result.witheredKeys).toEqual(['2024-03-09']);
    expect(result.records).toHaveLength(1);
    expect(result.records[0].status).toBe('withered');
    expect(result.records[0].stage).toBe(2);
    expect(result.records[0].updatedAt).toBe(NOW);
  });

  it('昨日 stage 4 bloomed 不动', () => {
    const result = applyDayEnd([record('2024-03-09', 'bloomed', 4)], '2024-03-10', NOW);
    expect(result.witheredKeys).toEqual([]);
    expect(result.records[0].status).toBe('bloomed');
    expect(result.records[0].updatedAt).toBe(2000);
  });

  it('repaired 不动', () => {
    const result = applyDayEnd([record('2024-03-09', 'repaired', 4)], '2024-03-10', NOW);
    expect(result.witheredKeys).toEqual([]);
    expect(result.records[0].status).toBe('repaired');
    expect(result.records[0].updatedAt).toBe(2000);
  });

  it('stage 4 且 growing 不满足 stage < 4，不转 withered', () => {
    const result = applyDayEnd([record('2024-03-09', 'growing', 4)], '2024-03-10', NOW);
    expect(result.witheredKeys).toEqual([]);
    expect(result.records[0].status).toBe('growing');
    expect(result.records[0].updatedAt).toBe(2000);
  });

  it('今天及未来记录不动', () => {
    const result = applyDayEnd(
      [record('2024-03-10', 'growing', 1), record('2024-03-11', 'growing', 1)],
      '2024-03-10',
      NOW
    );
    expect(result.witheredKeys).toEqual([]);
    expect(result.records[0].status).toBe('growing');
    expect(result.records[1].status).toBe('growing');
  });

  it('已 withered 幂等：重复调用第二次 witheredKeys 为空', () => {
    const first = applyDayEnd([record('2024-03-09', 'growing', 2)], '2024-03-10', NOW);
    expect(first.witheredKeys).toEqual(['2024-03-09']);
    const second = applyDayEnd(first.records, '2024-03-10', NOW + 1);
    expect(second.witheredKeys).toEqual([]);
    expect(second.records[0].status).toBe('withered');
    expect(second.records[0].updatedAt).toBe(NOW);
  });

  it('输出按 dateKey 升序，输入乱序', () => {
    const result = applyDayEnd(
      [
        record('2024-03-09', 'growing', 2),
        record('2024-03-01', 'bloomed', 4),
        record('2024-03-05', 'growing', 3)
      ],
      '2024-03-10',
      NOW
    );
    expect(result.records.map((item: DayRecord) => item.dateKey)).toEqual([
      '2024-03-01',
      '2024-03-05',
      '2024-03-09'
    ]);
    expect(result.witheredKeys).toEqual(['2024-03-05', '2024-03-09']);
  });

  it('缺失日不补记录', () => {
    const result = applyDayEnd(
      [record('2024-03-01', 'bloomed', 4), record('2024-03-03', 'bloomed', 4)],
      '2024-03-10',
      NOW
    );
    expect(result.records).toHaveLength(2);
    expect(result.witheredKeys).toEqual([]);
  });

  it('重复 dateKey 取后者', () => {
    const result = applyDayEnd(
      [record('2024-03-09', 'bloomed', 4), record('2024-03-09', 'growing', 2)],
      '2024-03-10',
      NOW
    );
    expect(result.records).toHaveLength(1);
    expect(result.records[0].status).toBe('withered');
    expect(result.witheredKeys).toEqual(['2024-03-09']);
  });

  it('输出为深拷贝，修改输出不影响输入', () => {
    const input: DayRecord[] = [record('2024-03-09', 'growing', 2)];
    const result = applyDayEnd(input, '2024-03-10', NOW);
    result.records[0].status = 'bloomed';
    result.records[0].habitIds.push('h2');
    result.records[0].completedIds.length = 0;
    result.records[0].dateKey = '2099-01-01';
    expect(input[0].status).toBe('growing');
    expect(input[0].habitIds).toEqual(['h1']);
    expect(input[0].completedIds).toEqual(['h1']);
    expect(input[0].dateKey).toBe('2024-03-09');
    expect(result.records[0].habitIds).not.toBe(input[0].habitIds);
    expect(result.records[0].taskIds).not.toBe(input[0].taskIds);
    expect(result.records[0].completedIds).not.toBe(input[0].completedIds);
  });

  it('未改动记录也是深拷贝', () => {
    const input: DayRecord[] = [record('2024-03-01', 'bloomed', 4)];
    const beforeJson: string = JSON.stringify(input);
    const result = applyDayEnd(input, '2024-03-10', NOW);
    result.records[0].note = 'changed';
    expect(JSON.stringify(input)).toBe(beforeJson);
    expect(result.records[0]).not.toBe(input[0]);
  });

  it('空数组返回空结果', () => {
    expect(applyDayEnd([], '2024-03-10', NOW)).toEqual({ records: [], witheredKeys: [] });
  });

  it('todayDayKey 非法时抛错', () => {
    expect(() => applyDayEnd([], '2024-02-30', NOW)).toThrow(/Invalid dayKey/);
    expect(() => applyDayEnd([], 'today', NOW)).toThrow(/Invalid dayKey/);
  });

  it('记录 dateKey 非法时抛错', () => {
    expect(() => applyDayEnd([record('2024-02-30', 'growing', 2)], '2024-03-10', NOW)).toThrow(
      /Invalid dayKey/
    );
  });
});
