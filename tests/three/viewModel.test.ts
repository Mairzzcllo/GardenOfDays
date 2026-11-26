import { describe, expect, it } from 'vitest';
import { buildGardenView } from '../../entry/src/main/ets/features/garden/GardenViewModel';
import type { DayRecord, DayStatus } from '../../entry/src/main/ets/data/Dto';

const TODAY: string = '2026-11-16';
const WINDOW: number = 365;

function record(dateKey: string, stage: number = 4, status: DayStatus = 'bloomed'): DayRecord {
  return {
    dateKey: dateKey,
    mode: 'checkin',
    stage: stage,
    status: status,
    flowerId: 'flower_placeholder',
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

describe('buildGardenView', () => {
  it('空数组返回空态', () => {
    const state = buildGardenView([], TODAY, WINDOW);
    expect(state.flowers).toEqual([]);
    expect(state.isEmpty).toBe(true);
    expect(state.latestDayKey).toBeNull();
    expect(state.todayStage).toBe(0);
    expect(state.todayKey).toBe(TODAY);
  });

  it('丢弃未来日期', () => {
    const state = buildGardenView(
      [record('2026-11-17'), record('2026-11-16'), record('2026-11-15')],
      TODAY,
      WINDOW
    );
    const keys: string[] = [];
    for (const flower of state.flowers) {
      keys.push(flower.dayKey);
    }
    expect(keys).toEqual(['2026-11-15', '2026-11-16']);
    expect(state.latestDayKey).toBe(TODAY);
    expect(state.isEmpty).toBe(false);
  });

  it('窗口边界：今天-364 保留、今天-365 丢弃', () => {
    const state = buildGardenView(
      [record('2025-11-16'), record('2025-11-17'), record(TODAY)],
      TODAY,
      WINDOW
    );
    const keys: string[] = [];
    for (const flower of state.flowers) {
      keys.push(flower.dayKey);
    }
    expect(keys).toEqual(['2025-11-17', TODAY]);
  });

  it('乱序输入输出按 dayKey 升序', () => {
    const state = buildGardenView(
      [record('2026-11-14'), record('2026-11-16'), record('2026-11-15')],
      TODAY,
      WINDOW
    );
    const keys: string[] = [];
    for (const flower of state.flowers) {
      keys.push(flower.dayKey);
    }
    expect(keys).toEqual(['2026-11-14', '2026-11-15', '2026-11-16']);
  });

  it('todayStage 取今天记录，无记录为 0', () => {
    const withToday = buildGardenView(
      [record('2026-11-15', 2, 'growing'), record(TODAY, 3, 'growing')],
      TODAY,
      WINDOW
    );
    expect(withToday.todayStage).toBe(3);
    const withoutToday = buildGardenView([record('2026-11-15', 2)], TODAY, WINDOW);
    expect(withoutToday.todayStage).toBe(0);
  });

  it('latestDayKey 为窗口内最大 dayKey', () => {
    const state = buildGardenView(
      [record('2026-11-10'), record('2026-11-15'), record('2026-11-12')],
      TODAY,
      WINDOW
    );
    expect(state.latestDayKey).toBe('2026-11-15');
  });

  it('不修改调用者传入的数组与记录', () => {
    const input: DayRecord[] = [
      record('2026-11-14'),
      record('2026-11-16', 2, 'growing'),
      record('2026-11-15', 4, 'withered')
    ];
    const before: DayRecord[] = JSON.parse(JSON.stringify(input)) as DayRecord[];
    const state = buildGardenView(input, TODAY, WINDOW);
    expect(input).toEqual(before);
    expect(state.flowers).toHaveLength(3);
    expect(state.flowers[1].status).toBe('withered');
  });
});
