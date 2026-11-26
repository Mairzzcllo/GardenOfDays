import { describe, expect, it } from 'vitest';
import type {
  CatalogEntry,
  DayMode,
  DayRecord,
  Habit,
  Settings,
  Wallet,
  WalletEntry
} from '../../entry/src/main/ets/data/Dto';
import { DEFAULT_MOOD_PALETTE, SCHEMA_VERSION } from '../../entry/src/main/ets/data/Dto';
import {
  decodeDays,
  encodeDays,
  migrateMeta,
  sanitizeSettings,
  sanitizeWallet
} from '../../entry/src/main/ets/data/Migration';
import {
  REPO_ERR_INVALID_DTO,
  RepositoryError
} from '../../entry/src/main/ets/data/RepositoryPort';
import {
  addDays,
  nextDayKey,
  prevDayKey,
  toDayKey
} from '../../entry/src/main/ets/domain/dateKey';
import { applyDayEnd } from '../../entry/src/main/ets/domain/dayRollover';
import { colorIdForMood, normalizeMoodPalette } from '../../entry/src/main/ets/domain/mood';
import {
  PlantError,
  advanceDay,
  createDay,
  plantDay
} from '../../entry/src/main/ets/domain/planting';
import type { PlantInput } from '../../entry/src/main/ets/domain/planting';
import { RepairError, planRepair } from '../../entry/src/main/ets/domain/repair';
import { computeStreak } from '../../entry/src/main/ets/domain/streak';
import { evaluateUnlocks } from '../../entry/src/main/ets/domain/unlock';
import type { UnlockContext } from '../../entry/src/main/ets/domain/unlock';
import { UNLOCK_RULES } from '../../entry/src/main/ets/domain/unlockRules';

function localMs(
  year: number,
  month: number,
  day: number,
  hours: number = 12,
  minutes: number = 0,
  seconds: number = 0,
  ms: number = 0
): number {
  return new Date(year, month - 1, day, hours, minutes, seconds, ms).getTime();
}

function baseInput(nowMs: number, mode: DayMode): PlantInput {
  return {
    nowMs: nowMs,
    mode: mode,
    flowerId: 'clover',
    colorId: 'sage',
    habitIds: [],
    taskIds: [],
    completedIds: [],
    moodId: null,
    note: ''
  };
}

function habitInput(
  nowMs: number,
  habitIds: string[],
  completedIds: string[]
): PlantInput {
  const input = baseInput(nowMs, 'habit');
  input.habitIds = habitIds;
  input.completedIds = completedIds;
  return input;
}

function taskInput(nowMs: number, taskIds: string[], completedIds: string[]): PlantInput {
  const input = baseInput(nowMs, 'task');
  input.taskIds = taskIds;
  input.completedIds = completedIds;
  return input;
}

function makeWallet(fertilizer: number, ledger: WalletEntry[] = []): Wallet {
  return { fertilizer: fertilizer, ledger: ledger };
}

/** 用 plantDay 建一朵 stage 2 的花，再在次日 applyDayEnd 使其枯萎。 */
function makeWitheredAt(nowMs: number): DayRecord {
  const input = habitInput(nowMs, ['h1', 'h2'], ['h1']);
  const created = plantDay(input, null).record;
  const rolled = applyDayEnd([created], nextDayKey(created.dateKey), nowMs + 3600000);
  return rolled.records[0];
}

function indexByKey(records: DayRecord[]): Map<string, DayRecord> {
  const map: Map<string, DayRecord> = new Map<string, DayRecord>();
  for (const record of records) {
    map.set(record.dateKey, record);
  }
  return map;
}

function clone<T>(value: T): T {
  return JSON.parse(JSON.stringify(value)) as T;
}

function errorCode(run: () => void): string {
  try {
    run();
  } catch (error) {
    if (error instanceof PlantError) {
      return error.code;
    }
    if (error instanceof RepairError) {
      return error.code;
    }
    if (error instanceof RepositoryError) {
      return error.code;
    }
    if (error instanceof Error) {
      return `error:${error.message}`;
    }
    return 'non-error';
  }
  return 'no-error';
}

function allFlowerIds(): string[] {
  const ids: string[] = [];
  for (const rule of UNLOCK_RULES) {
    ids.push(rule.flowerId);
  }
  return ids;
}

function makeCatalog(flowerIds: string[]): CatalogEntry[] {
  const catalog: CatalogEntry[] = [];
  for (const flowerId of flowerIds) {
    catalog.push({ flowerId: flowerId, unlocked: false, firstUnlockedAt: 0, seen: false });
  }
  return catalog;
}

function findCatalogEntry(catalog: CatalogEntry[], flowerId: string): CatalogEntry {
  for (const entry of catalog) {
    if (entry.flowerId === flowerId) {
      return entry;
    }
  }
  throw new Error(`missing catalog entry: ${flowerId}`);
}

describe('1. 完整日生命周期', () => {
  it('habit 1/4 创建 → 同日补满绽放 → 次日/第三日 applyDayEnd 幂等 → 连续 1 天', () => {
    const day1Ms = localMs(2026, 11, 16, 8, 0);
    const day2Ms = localMs(2026, 11, 17, 8, 0);
    const day3Ms = localMs(2026, 11, 18, 8, 0);

    const first = plantDay(habitInput(day1Ms, ['h1', 'h2', 'h3', 'h4'], ['h1']), null);
    expect(first.created).toBe(true);
    expect(first.record.dateKey).toBe('2026-11-16');
    expect(first.record.stage).toBe(1);
    expect(first.record.status).toBe('growing');

    const full = plantDay(
      habitInput(day1Ms + 3600000, ['h1', 'h2', 'h3', 'h4'], ['h1', 'h2', 'h3', 'h4']),
      first.record
    );
    expect(full.created).toBe(false);
    expect(full.changed).toBe(true);
    expect(full.record.stage).toBe(4);
    expect(full.record.status).toBe('bloomed');

    const day2End = applyDayEnd([full.record], '2026-11-17', day2Ms);
    expect(day2End.witheredKeys).toEqual([]);
    expect(day2End.records).toHaveLength(1);
    expect(day2End.records[0].stage).toBe(4);
    expect(day2End.records[0].status).toBe('bloomed');
    expect(day2End.records[0].updatedAt).toBe(full.record.updatedAt);

    const streak = computeStreak(day2End.records, '2026-11-16');
    expect(streak.current).toBe(1);
    expect(streak.longest).toBe(1);
    expect(streak.brokenAt).toBeNull();

    const day3End = applyDayEnd(day2End.records, '2026-11-18', day3Ms);
    expect(day3End.witheredKeys).toEqual([]);
    expect(day3End.records).toHaveLength(1);
    expect(day3End.records[0]).toEqual(day2End.records[0]);
  });
});

describe('2. 断签链路', () => {
  it('stage 2 → 次日 withered → 连续中断 → 缺口成本 1/2/3/5 → 补救后计入连续 → 不可重复补救', () => {
    const day1Ms = localMs(2024, 4, 1, 9, 0);
    const day2Ms = localMs(2024, 4, 2, 9, 0);
    const created = plantDay(habitInput(day1Ms, ['h1', 'h2'], ['h1']), null);
    expect(created.record.stage).toBe(2);
    expect(created.record.status).toBe('growing');

    const rolled = applyDayEnd([created.record], '2024-04-02', day2Ms);
    expect(rolled.witheredKeys).toEqual(['2024-04-01']);
    expect(rolled.records[0].status).toBe('withered');
    expect(rolled.records[0].stage).toBe(2);

    const broken = computeStreak(rolled.records, '2024-04-01');
    expect(broken.current).toBe(0);
    expect(broken.longest).toBe(0);
    expect(broken.brokenAt).toBe('2024-04-01');

    const gaps: number[] = [1, 4, 8, 31];
    const costs: number[] = [1, 2, 3, 5];
    for (let i: number = 0; i < gaps.length; i++) {
      const todayKey: string = addDays('2024-04-01', gaps[i]);
      const plan = planRepair(rolled.records[0], makeWallet(100), todayKey, day2Ms + gaps[i] * 86400000);
      expect(plan.gapDays).toBe(gaps[i]);
      expect(plan.cost).toBe(costs[i]);
      expect(plan.affordable).toBe(true);
      expect(plan.nextWallet).not.toBeNull();
      expect(plan.nextRecord).not.toBeNull();
    }

    const repairPlan = planRepair(rolled.records[0], makeWallet(1), '2024-04-02', day2Ms);
    expect(repairPlan.cost).toBe(1);
    expect(repairPlan.affordable).toBe(true);
    const repaired: DayRecord = repairPlan.nextRecord!;
    expect(repaired.status).toBe('repaired');
    expect(repaired.stage).toBe(4);

    const afterRepair = computeStreak([repaired], '2024-04-01');
    expect(afterRepair.current).toBe(1);
    expect(afterRepair.longest).toBe(1);
    expect(afterRepair.brokenAt).toBeNull();

    expect(
      errorCode(() => planRepair(repaired, repairPlan.nextWallet!, '2024-04-02', day2Ms))
    ).toBe('not-withered');
  });
});

describe('3. 花肥不足与余额边界', () => {
  it('余额 cost-1 不可补救；余额 cost 恰好归零；两次方案都只追加一条流水', () => {
    const record: DayRecord = makeWitheredAt(localMs(2024, 4, 1, 10, 0));
    expect(record.status).toBe('withered');
    expect(record.stage).toBe(2);

    const lowWallet: Wallet = makeWallet(1, [{ at: 1, delta: 1, reason: 'grant' }]);
    const lowBefore: Wallet = clone(lowWallet);
    const lowPlan = planRepair(record, lowWallet, '2024-04-05', 7777);
    expect(lowPlan.gapDays).toBe(4);
    expect(lowPlan.cost).toBe(2);
    expect(lowPlan.affordable).toBe(false);
    expect(lowPlan.nextWallet).toBeNull();
    expect(lowPlan.nextRecord).toBeNull();
    expect(lowWallet).toEqual(lowBefore);

    const exactWallet: Wallet = makeWallet(2, [{ at: 1, delta: 2, reason: 'grant' }]);
    const exactBefore: Wallet = clone(exactWallet);
    const exactPlan = planRepair(record, exactWallet, '2024-04-05', 7777);
    expect(exactPlan.affordable).toBe(true);
    expect(exactPlan.nextWallet!.fertilizer).toBe(0);
    expect(exactPlan.nextWallet!.ledger).toHaveLength(2);
    expect(exactPlan.nextWallet!.ledger[1]).toEqual({
      at: 7777,
      delta: -2,
      reason: 'repair:2024-04-01'
    });
    expect(exactWallet).toEqual(exactBefore);

    const repeatPlan = planRepair(record, exactWallet, '2024-04-05', 7777);
    expect(repeatPlan).toEqual(exactPlan);
    expect(exactWallet.ledger).toHaveLength(1);
    expect(exactPlan.nextWallet!.ledger).not.toBe(exactWallet.ledger);
  });
});

describe('4. 每日唯一', () => {
  it('同一 nowMs 两次 plantDay 只落一条记录；换模式入口不产生第二朵', () => {
    const nowMs: number = localMs(2026, 11, 16, 10, 0);
    const records: DayRecord[] = [];

    const first = plantDay(habitInput(nowMs, ['h1', 'h2', 'h3', 'h4'], ['h1']), null);
    if (first.created) {
      records.push(first.record);
    }
    const second = plantDay(habitInput(nowMs, ['h1', 'h2', 'h3', 'h4'], ['h1']), records[0]);
    if (second.created) {
      records.push(second.record);
    }

    expect(first.created).toBe(true);
    expect(second.created).toBe(false);
    expect(second.changed).toBe(false);
    expect(second.lockedMode).toBe('habit');
    expect(second.record).toEqual(first.record);
    expect(records).toHaveLength(1);

    const switched = baseInput(nowMs, 'mood');
    switched.moodId = 'joy';
    switched.colorId = 'amber';
    switched.flowerId = 'lotus';
    switched.completedIds = ['h1'];
    const third = plantDay(switched, second.record);
    if (third.created) {
      records.push(third.record);
    }

    expect(third.created).toBe(false);
    expect(third.lockedMode).toBe('habit');
    expect(third.record.mode).toBe('habit');
    expect(third.record.flowerId).toBe('clover');
    expect(third.record.colorId).toBe('sage');
    expect(third.record.moodId).toBeNull();
    expect(third.record.stage).toBe(first.record.stage);
    expect(third.record.dateKey).toBe('2026-11-16');
    expect(records).toHaveLength(1);
  });
});

describe('5. 0 项与空快照', () => {
  it('no-progress / empty-snapshot 均不产生记录', () => {
    const nowMs: number = localMs(2026, 11, 16, 11, 0);
    const attempts: { input: PlantInput; code: string }[] = [
      { input: habitInput(nowMs, ['h1'], []), code: 'no-progress' },
      { input: taskInput(nowMs, ['t1'], []), code: 'no-progress' },
      { input: habitInput(nowMs, [], ['h1']), code: 'empty-snapshot' },
      { input: taskInput(nowMs, [], ['t1']), code: 'empty-snapshot' }
    ];
    const produced: DayRecord[] = [];

    for (const attempt of attempts) {
      expect(
        errorCode(() => {
          const result = plantDay(attempt.input, null);
          produced.push(result.record);
        })
      ).toBe(attempt.code);
    }

    expect(produced).toEqual([]);
  });
});

describe('6. 时间与日界', () => {
  it('23:59:59.999 与次日 00:00:00.000 分属不同 dateKey', () => {
    const beforeMs: number = localMs(2026, 1, 1, 23, 59, 59, 999);
    const afterMs: number = localMs(2026, 1, 2, 0, 0, 0, 0);
    const before = createDay(baseInput(beforeMs, 'checkin'));
    const after = createDay(baseInput(afterMs, 'checkin'));

    expect(toDayKey(new Date(beforeMs))).toBe('2026-01-01');
    expect(toDayKey(new Date(afterMs))).toBe('2026-01-02');
    expect(before.dateKey).toBe('2026-01-01');
    expect(after.dateKey).toBe('2026-01-02');
    expect(before.dateKey).not.toBe(after.dateKey);
  });

  it('同日任意时刻创建/推进都落在同一 dateKey', () => {
    const earlyMs: number = localMs(2026, 5, 31, 0, 0, 0, 0);
    const lateMs: number = localMs(2026, 5, 31, 23, 59, 59, 999);
    const created = createDay(habitInput(earlyMs, ['h1', 'h2', 'h3', 'h4'], ['h1']));
    const advanced = advanceDay(created, ['h1', 'h2', 'h3', 'h4'], lateMs);
    const lateCreated = createDay(habitInput(lateMs, ['h1', 'h2'], ['h1']));

    expect(created.dateKey).toBe('2026-05-31');
    expect(advanced.dateKey).toBe('2026-05-31');
    expect(lateCreated.dateKey).toBe('2026-05-31');
    expect(advanced.updatedAt).toBe(lateMs);
  });

  it('跨年 12-31 → 01-01 连续不被判中断', () => {
    const decMs: number = localMs(2024, 12, 31, 23, 59, 59, 999);
    const janMs: number = localMs(2025, 1, 1, 0, 0, 0, 0);
    const records: DayRecord[] = [
      createDay(baseInput(decMs, 'checkin')),
      createDay(baseInput(janMs, 'checkin'))
    ];
    const state = computeStreak(records, '2025-01-01');

    expect(records[0].dateKey).toBe('2024-12-31');
    expect(records[1].dateKey).toBe('2025-01-01');
    expect(state.current).toBe(2);
    expect(state.longest).toBe(2);
    expect(state.brokenAt).toBeNull();
  });

  it('闰日 2024-02-29 可创建，02-28 → 02-29 → 03-01 连续', () => {
    const feb28Ms: number = localMs(2024, 2, 28, 12, 0);
    const feb29Ms: number = localMs(2024, 2, 29, 0, 0, 0, 0);
    const mar01Ms: number = localMs(2024, 3, 1, 0, 0, 0, 0);

    const leap = plantDay(baseInput(feb29Ms, 'checkin'), null);
    expect(leap.created).toBe(true);
    expect(leap.record.dateKey).toBe('2024-02-29');

    const records: DayRecord[] = [
      createDay(baseInput(feb28Ms, 'checkin')),
      leap.record,
      createDay(baseInput(mar01Ms, 'checkin'))
    ];
    const state = computeStreak(records, '2024-03-01');

    expect(nextDayKey('2024-02-28')).toBe('2024-02-29');
    expect(prevDayKey('2024-03-01')).toBe('2024-02-29');
    expect(state.current).toBe(3);
    expect(state.longest).toBe(3);
    expect(state.brokenAt).toBeNull();
  });
});

describe('7. 时区与改时间口径', () => {
  it('同一本地时刻的 toDayKey 与 plantDay dateKey 一致', () => {
    const times: number[] = [
      localMs(2026, 11, 16, 0, 0, 0, 0),
      localMs(2026, 11, 16, 12, 34, 56, 789),
      localMs(2026, 11, 16, 23, 59, 59, 999)
    ];
    for (const nowMs of times) {
      const record = plantDay(baseInput(nowMs, 'checkin'), null).record;
      expect(record.dateKey).toBe(toDayKey(new Date(nowMs)));
      expect(record.dateKey).toBe('2026-11-16');
    }
  });

  it('同日把 now 往前调不改已存在记录 dateKey，plantDay 幂等不产生第二朵', () => {
    const afternoonMs: number = localMs(2026, 11, 16, 18, 0);
    const morningMs: number = localMs(2026, 11, 16, 7, 0);
    const original = plantDay(habitInput(afternoonMs, ['h1', 'h2'], ['h1']), null).record;
    const before: DayRecord = clone(original);

    const rolledBack = plantDay(habitInput(morningMs, ['h1', 'h2'], ['h1']), original);

    expect(rolledBack.created).toBe(false);
    expect(rolledBack.record.dateKey).toBe(original.dateKey);
    expect(rolledBack.record.dateKey).toBe('2026-11-16');
    expect(rolledBack.record.mode).toBe(before.mode);
    expect(rolledBack.record.stage).toBe(before.stage);
    expect(rolledBack.record.completedIds).toEqual(before.completedIds);
    expect(rolledBack.record).not.toBe(original);
    expect(original).toEqual(before);
  });
});

describe('8. 日终不补记录', () => {
  it('缺失 3 天后 applyDayEnd 只处理已有记录，witheredKeys 只含应枯萎项', () => {
    const day1 = createDay(habitInput(localMs(2024, 3, 1, 12), ['h1', 'h2'], ['h1']));
    const day3 = createDay(baseInput(localMs(2024, 3, 3, 12), 'checkin'));
    const day4Growing = createDay(habitInput(localMs(2024, 3, 4, 12), ['h1', 'h2'], ['h1']));
    const day4Withered = applyDayEnd(
      [day4Growing],
      '2024-03-05',
      localMs(2024, 3, 5, 12)
    ).records[0];

    const input: DayRecord[] = [day3, day4Withered, day1];
    const endMs: number = localMs(2024, 3, 8, 12);
    const result = applyDayEnd(input, '2024-03-08', endMs);
    const byKey = indexByKey(result.records);

    expect(result.records).toHaveLength(3);
    expect(result.witheredKeys).toEqual(['2024-03-01']);
    expect(byKey.get('2024-03-01')!.status).toBe('withered');
    expect(byKey.get('2024-03-01')!.stage).toBe(2);
    expect(byKey.get('2024-03-01')!.updatedAt).toBe(endMs);
    expect(byKey.get('2024-03-03')!.status).toBe('bloomed');
    expect(byKey.get('2024-03-04')!.status).toBe('withered');
    expect(byKey.has('2024-03-05')).toBe(false);
    expect(byKey.has('2024-03-06')).toBe(false);
    expect(byKey.has('2024-03-07')).toBe(false);
  });
});

describe('9. 解锁联动', () => {
  it('连续 7 天 bloomed → current=7 → 解锁 first-mode + sunflower，再次调用为空', () => {
    const records: DayRecord[] = [];
    for (let i: number = 0; i < 7; i++) {
      records.push(createDay(baseInput(localMs(2026, 1, 1 + i, 12), 'checkin')));
    }
    const state = computeStreak(records, '2026-01-07');
    expect(state.current).toBe(7);
    expect(state.brokenAt).toBeNull();

    const context: UnlockContext = {
      nowMs: localMs(2026, 1, 7, 12),
      todayKey: '2026-01-07',
      mode: 'checkin',
      stage: 4,
      currentStreak: state.current,
      moodId: null
    };
    const first = evaluateUnlocks(context, makeCatalog(allFlowerIds()));
    expect(first.newlyUnlocked).toEqual(['morning_glory', 'sunflower']);
    expect(findCatalogEntry(first.catalog, 'morning_glory').unlocked).toBe(true);
    expect(findCatalogEntry(first.catalog, 'sunflower').unlocked).toBe(true);
    expect(findCatalogEntry(first.catalog, 'sunflower').firstUnlockedAt).toBe(context.nowMs);
    expect(findCatalogEntry(first.catalog, 'sunflower').seen).toBe(false);

    const second = evaluateUnlocks(context, first.catalog);
    expect(second.newlyUnlocked).toEqual([]);
    expect(findCatalogEntry(second.catalog, 'sunflower').firstUnlockedAt).toBe(context.nowMs);
  });

  it('mood 当日 stage 4 + 连续 3 天 → 解锁对应 mood-combo 花', () => {
    const records: DayRecord[] = [];
    for (let i: number = 0; i < 3; i++) {
      const input = baseInput(localMs(2026, 1, 1 + i, 9), 'mood');
      input.moodId = 'joy';
      input.flowerId = 'tulip';
      input.colorId = 'amber';
      records.push(createDay(input));
    }
    const state = computeStreak(records, '2026-01-03');
    expect(state.current).toBe(3);

    const outcome = evaluateUnlocks(
      {
        nowMs: localMs(2026, 1, 3, 9),
        todayKey: '2026-01-03',
        mode: 'mood',
        stage: 4,
        currentStreak: state.current,
        moodId: 'joy'
      },
      makeCatalog(['tulip'])
    );
    expect(outcome.newlyUnlocked).toEqual(['tulip']);
    expect(findCatalogEntry(outcome.catalog, 'tulip').unlocked).toBe(true);
  });
});

describe('10. 心情映射不回溯', () => {
  it('改色板前创建的记录 colorId 不变，colorIdForMood 返回新色', () => {
    const paletteBefore = normalizeMoodPalette([
      { id: 'joy', name: '开心', colorId: 'mint' }
    ]);
    const colorBefore = colorIdForMood(paletteBefore, 'joy');
    expect(colorBefore).toBe('mint');

    const input = baseInput(localMs(2026, 2, 10, 9), 'mood');
    input.moodId = 'joy';
    input.flowerId = 'tulip';
    input.colorId = colorBefore!;
    const record = createDay(input);
    expect(record.colorId).toBe('mint');

    const paletteAfter = normalizeMoodPalette([
      { id: 'joy', name: '开心', colorId: 'sky' }
    ]);
    expect(colorIdForMood(paletteAfter, 'joy')).toBe('sky');
    expect(colorIdForMood(paletteBefore, 'joy')).toBe('mint');
    expect(record.colorId).toBe('mint');
    expect(record.colorId).not.toBe(colorIdForMood(paletteAfter, 'joy'));
    expect(paletteAfter).not.toBe(paletteBefore);
  });
});

describe('11. 迁移回归', () => {
  it('encodeDays → decodeDays 保留 repaired / bloomed / withered 与 stage', () => {
    const bloomed = createDay(baseInput(localMs(2024, 5, 1, 12), 'checkin'));
    const withered = makeWitheredAt(localMs(2024, 5, 2, 12));
    const repairedSource = makeWitheredAt(localMs(2024, 5, 4, 12));
    const repairPlan = planRepair(
      repairedSource,
      makeWallet(10),
      '2024-05-05',
      localMs(2024, 5, 5, 12)
    );
    const repaired: DayRecord = repairPlan.nextRecord!;

    const decoded = decodeDays(
      JSON.parse(encodeDays([repaired, bloomed, withered])) as Object
    );
    const byKey = indexByKey(decoded);

    expect(decoded).toHaveLength(3);
    expect(decoded.map((record: DayRecord) => record.dateKey)).toEqual([
      '2024-05-01',
      '2024-05-02',
      '2024-05-04'
    ]);
    expect(byKey.get('2024-05-01')!.status).toBe('bloomed');
    expect(byKey.get('2024-05-01')!.stage).toBe(4);
    expect(byKey.get('2024-05-02')!.status).toBe('withered');
    expect(byKey.get('2024-05-02')!.stage).toBe(2);
    expect(byKey.get('2024-05-04')!.status).toBe('repaired');
    expect(byKey.get('2024-05-04')!.stage).toBe(4);
  });

  it('迁移时 note 截断到 100 并折叠换行', () => {
    const record = createDay(baseInput(localMs(2024, 6, 1, 12), 'checkin'));
    record.note = '  第一行\n第二行\r\n' + 'x'.repeat(120) + '  ';

    const decoded = decodeDays(JSON.parse(encodeDays([record])) as Object);

    expect(decoded).toHaveLength(1);
    expect(decoded[0].note.length).toBe(100);
    expect(decoded[0].note.startsWith('第一行 第二行 ')).toBe(true);
    expect(decoded[0].note.includes('\n')).toBe(false);
    expect(decoded[0].note.includes('\r')).toBe(false);
  });

  it('wallet ledger 250 条迁移后保留最近 200 条', () => {
    const ledger: WalletEntry[] = [];
    for (let i: number = 0; i < 250; i++) {
      ledger.push({ at: i, delta: 1, reason: `e${i}` });
    }
    const out = sanitizeWallet({ fertilizer: 5, ledger: ledger });

    expect(out.ledger).toHaveLength(200);
    expect(out.ledger[0].at).toBe(50);
    expect(out.ledger[199].at).toBe(249);
    expect(ledger).toHaveLength(250);
  });

  it('habits 7 项迁移后保留 5 项并重排 order 为 0..4', () => {
    const habits: Habit[] = [];
    for (let i: number = 0; i < 7; i++) {
      habits.push({
        id: `h${i}`,
        name: `H${i}`,
        colorId: 'mint',
        enabled: true,
        order: i + 3,
        createdAt: 1
      });
    }
    const settings: Settings = {
      currentMode: 'habit',
      habits: habits,
      tasks: [],
      moodPalette: DEFAULT_MOOD_PALETTE,
      soundOn: true,
      powerSave: false,
      onboardingDone: false
    };
    const out = sanitizeSettings(settings, localMs(2024, 7, 1, 12));

    expect(out.habits).toHaveLength(5);
    expect(out.habits.map((item: Habit) => item.id)).toEqual(['h0', 'h1', 'h2', 'h3', 'h4']);
    expect(out.habits.map((item: Habit) => item.order)).toEqual([0, 1, 2, 3, 4]);
  });

  it('schemaVersion 高于当前版本抛 invalid-dto', () => {
    expect(
      errorCode(() =>
        migrateMeta(
          { schemaVersion: SCHEMA_VERSION + 1, createdAt: 1, lastOpenAt: 1 },
          localMs(2024, 7, 1, 12)
        )
      )
    ).toBe(REPO_ERR_INVALID_DTO);
  });
});

describe('12. 深拷贝不共享引用', () => {
  it('plantDay 返回值被修改不影响入参记录', () => {
    const day1Ms: number = localMs(2026, 11, 16, 9, 0);
    const existing = plantDay(habitInput(day1Ms, ['h1', 'h2', 'h3', 'h4'], ['h1']), null).record;
    const before: DayRecord = clone(existing);

    const advanced = plantDay(
      habitInput(day1Ms + 3600000, ['h1', 'h2', 'h3', 'h4'], ['h1', 'h2']),
      existing
    );
    advanced.record.habitIds.push('ghost');
    advanced.record.completedIds.push('ghost');
    advanced.record.status = 'withered';
    advanced.record.stage = 0;
    advanced.record.dateKey = '1999-01-01';

    expect(existing).toEqual(before);
    expect(advanced.record.habitIds).not.toBe(existing.habitIds);
    expect(advanced.record.completedIds).not.toBe(existing.completedIds);
  });

  it('applyDayEnd 返回值被修改不影响入参记录', () => {
    const input: DayRecord[] = [
      createDay(habitInput(localMs(2024, 7, 1, 12), ['h1', 'h2'], ['h1']))
    ];
    const before: DayRecord[] = clone(input);

    const result = applyDayEnd(input, '2024-07-02', localMs(2024, 7, 2, 12));
    result.records[0].habitIds.push('ghost');
    result.records[0].completedIds.length = 0;
    result.records[0].status = 'repaired';
    result.records[0].dateKey = '1999-01-01';

    expect(input).toEqual(before);
    expect(result.records[0]).not.toBe(input[0]);
    expect(result.records[0].habitIds).not.toBe(input[0].habitIds);
  });

  it('planRepair 的 nextRecord / nextWallet 被修改不影响入参', () => {
    const record: DayRecord = makeWitheredAt(localMs(2024, 8, 1, 12));
    const wallet: Wallet = makeWallet(5, [{ at: 1, delta: 5, reason: 'grant' }]);
    const recordBefore: DayRecord = clone(record);
    const walletBefore: Wallet = clone(wallet);

    const plan = planRepair(record, wallet, '2024-08-02', localMs(2024, 8, 2, 12));
    plan.nextRecord!.habitIds.push('ghost');
    plan.nextRecord!.completedIds.length = 0;
    plan.nextRecord!.status = 'growing';
    plan.nextRecord!.stage = 0;
    plan.nextWallet!.fertilizer = 0;
    plan.nextWallet!.ledger[0].delta = 999;
    plan.nextWallet!.ledger.push({ at: 2, delta: -1, reason: 'x' });

    expect(record).toEqual(recordBefore);
    expect(wallet).toEqual(walletBefore);
    expect(plan.nextRecord!.habitIds).not.toBe(record.habitIds);
    expect(plan.nextWallet!.ledger).not.toBe(wallet.ledger);
  });

  it('evaluateUnlocks 的 catalog 被修改不影响入参', () => {
    const catalog: CatalogEntry[] = [
      { flowerId: 'morning_glory', unlocked: false, firstUnlockedAt: 0, seen: false },
      { flowerId: 'daisy', unlocked: true, firstUnlockedAt: 5, seen: true }
    ];
    const before: CatalogEntry[] = clone(catalog);

    const outcome = evaluateUnlocks(
      {
        nowMs: localMs(2024, 9, 1, 12),
        todayKey: '2024-09-01',
        mode: 'checkin',
        stage: 4,
        currentStreak: 0,
        moodId: null
      },
      catalog
    );
    outcome.catalog[0].unlocked = false;
    outcome.catalog[0].firstUnlockedAt = 0;
    outcome.catalog[1].unlocked = false;
    outcome.catalog.push({
      flowerId: 'ghost',
      unlocked: true,
      firstUnlockedAt: 1,
      seen: false
    });

    expect(catalog).toEqual(before);
    expect(outcome.catalog).not.toBe(catalog);
    expect(outcome.catalog[0]).not.toBe(catalog[0]);
  });
});
