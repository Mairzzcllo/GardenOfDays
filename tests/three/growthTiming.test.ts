import { describe, expect, it } from 'vitest';
import {
  GROW_MAX_MS,
  GROW_MIN_MS,
  STAGE_MAX_MS,
  STAGE_MIN_MS,
  clampGrowDuration,
  progressOf,
  shouldReplayOnColdStart,
  transitionDuration
} from '../../entry/src/main/ets/three/pure/growthTiming';
import type { GrowClock } from '../../entry/src/main/ets/three/pure/growthTiming';
import type { DayRecord } from '../../entry/src/main/ets/data/Dto';

function clockOf(durationMs: number, elapsedBeforePauseMs: number, startedAtMs: number,
  paused: boolean): GrowClock {
  return {
    durationMs: durationMs,
    elapsedBeforePauseMs: elapsedBeforePauseMs,
    startedAtMs: startedAtMs,
    paused: paused
  };
}

function recordOf(status: DayRecord['status'], stage: number): DayRecord {
  return {
    dateKey: '2026-11-16',
    mode: 'checkin',
    stage: stage,
    status: status,
    flowerId: 'flower_placeholder',
    colorId: 'sage',
    habitIds: [],
    taskIds: [],
    totalCount: 1,
    completedIds: ['checkin'],
    moodId: null,
    note: '',
    createdAt: 1000,
    updatedAt: 2000
  };
}

describe('growthTiming constants', () => {
  it('契约区间 3000–5000 / 1200–1800', () => {
    expect(GROW_MIN_MS).toBe(3000);
    expect(GROW_MAX_MS).toBe(5000);
    expect(STAGE_MIN_MS).toBe(1200);
    expect(STAGE_MAX_MS).toBe(1800);
  });
});

describe('clampGrowDuration', () => {
  it('非有限值取 4000', () => {
    expect(clampGrowDuration(Number.NaN)).toBe(4000);
    expect(clampGrowDuration(Number.POSITIVE_INFINITY)).toBe(4000);
    expect(clampGrowDuration(Number.NEGATIVE_INFINITY)).toBe(4000);
  });

  it('0 或负值取 4000', () => {
    expect(clampGrowDuration(0)).toBe(4000);
    expect(clampGrowDuration(-1)).toBe(4000);
    expect(clampGrowDuration(-2500)).toBe(4000);
  });

  it('低于下限钳到 3000', () => {
    expect(clampGrowDuration(1)).toBe(3000);
    expect(clampGrowDuration(2500)).toBe(3000);
    expect(clampGrowDuration(2999)).toBe(3000);
  });

  it('区间内保留原值', () => {
    expect(clampGrowDuration(3000)).toBe(3000);
    expect(clampGrowDuration(4000)).toBe(4000);
    expect(clampGrowDuration(4321.5)).toBe(4321.5);
    expect(clampGrowDuration(5000)).toBe(5000);
  });

  it('高于上限钳到 5000', () => {
    expect(clampGrowDuration(5001)).toBe(5000);
    expect(clampGrowDuration(9000)).toBe(5000);
  });
});

describe('transitionDuration', () => {
  it('契约边界 1200–1800', () => {
    const rows: { prev: number; next: number; ms: number }[] = [
      { prev: 0, next: 0, ms: 1200 },
      { prev: 2, next: 2, ms: 1200 },
      { prev: 0, next: 1, ms: 1350 },
      { prev: 3, next: 4, ms: 1350 },
      { prev: 4, next: 3, ms: 1350 },
      { prev: 1, next: 3, ms: 1500 },
      { prev: 0, next: 2, ms: 1500 },
      { prev: 4, next: 2, ms: 1500 },
      { prev: 1, next: 4, ms: 1650 },
      { prev: 4, next: 1, ms: 1650 },
      { prev: 0, next: 4, ms: 1800 },
      { prev: 4, next: 0, ms: 1800 }
    ];
    for (const row of rows) {
      expect(transitionDuration(row.prev, row.next)).toBe(row.ms);
    }
  });

  it('结果始终为整 ms', () => {
    expect(Number.isInteger(transitionDuration(0, 1))).toBe(true);
    expect(Number.isInteger(transitionDuration(1, 2))).toBe(true);
  });
});

describe('progressOf', () => {
  it('播放中按墙钟累计', () => {
    const clock: GrowClock = clockOf(4000, 0, 1000, false);
    expect(progressOf(clock, 1000)).toBe(0);
    expect(progressOf(clock, 2000)).toBeCloseTo(0.25, 10);
    expect(progressOf(clock, 3000)).toBeCloseTo(0.5, 10);
  });

  it('超时钳制到 1', () => {
    const clock: GrowClock = clockOf(4000, 0, 1000, false);
    expect(progressOf(clock, 5000)).toBe(1);
    expect(progressOf(clock, 90000)).toBe(1);
  });

  it('now 早于 startedAt 时不为负', () => {
    const clock: GrowClock = clockOf(4000, 0, 1000, false);
    expect(progressOf(clock, 0)).toBe(0);
    expect(progressOf(clock, -5000)).toBe(0);
  });

  it('暂停后冻结在 elapsedBeforePauseMs', () => {
    const clock: GrowClock = clockOf(4000, 1000, 0, true);
    expect(progressOf(clock, 0)).toBeCloseTo(0.25, 10);
    expect(progressOf(clock, 100000)).toBeCloseTo(0.25, 10);
  });

  it('恢复后继续累计而非重播', () => {
    const clock: GrowClock = clockOf(4000, 1500, 10000, false);
    expect(progressOf(clock, 10000)).toBeCloseTo(0.375, 10);
    expect(progressOf(clock, 10200)).toBeCloseTo(0.425, 10);
    expect(progressOf(clock, 12500)).toBe(1);
  });

  it('非法时长返回 0', () => {
    expect(progressOf(clockOf(0, 500, 1000, false), 3000)).toBe(0);
    expect(progressOf(clockOf(-4000, 500, 1000, false), 3000)).toBe(0);
  });

  it('结果落在 0..1', () => {
    const clock: GrowClock = clockOf(3000, 0, 0, false);
    for (const now of [-1, 0, 1500, 2999, 3000, 8000]) {
      const value: number = progressOf(clock, now);
      expect(value).toBeGreaterThanOrEqual(0);
      expect(value).toBeLessThanOrEqual(1);
    }
  });
});

describe('shouldReplayOnColdStart', () => {
  it('持久化记录一律不重播完整仪式', () => {
    expect(shouldReplayOnColdStart(recordOf('bloomed', 4))).toBe(false);
    expect(shouldReplayOnColdStart(recordOf('growing', 2))).toBe(false);
    expect(shouldReplayOnColdStart(recordOf('withered', 4))).toBe(false);
    expect(shouldReplayOnColdStart(recordOf('repaired', 4))).toBe(false);
  });
});
