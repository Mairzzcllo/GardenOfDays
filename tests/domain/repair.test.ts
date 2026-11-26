import { describe, expect, it } from 'vitest';
import { DayRecord, Wallet, WalletEntry } from '../../entry/src/main/ets/data/Dto';
import { addDays } from '../../entry/src/main/ets/domain/dateKey';
import {
  appendLedger,
  planRepair,
  RepairError,
  RepairPlan
} from '../../entry/src/main/ets/domain/repair';

function makeRecord(dateKey: string, patch?: Partial<DayRecord>): DayRecord {
  const base: DayRecord = {
    dateKey: dateKey,
    mode: 'habit',
    stage: 2,
    status: 'withered',
    flowerId: 'clover',
    colorId: 'mint',
    habitIds: ['h1', 'h2'],
    taskIds: [],
    totalCount: 2,
    completedIds: ['h1'],
    moodId: 'joy',
    note: '读了两页书',
    createdAt: 1000,
    updatedAt: 2000
  };
  if (patch !== undefined) {
    Object.assign(base, patch);
  }
  return base;
}

function makeWallet(fertilizer: number, ledger?: WalletEntry[]): Wallet {
  return { fertilizer: fertilizer, ledger: ledger === undefined ? [] : ledger };
}

function clone<T>(value: T): T {
  return JSON.parse(JSON.stringify(value)) as T;
}

function expectRepairError(fn: () => void, code: string): void {
  let caught: RepairError | null = null;
  try {
    fn();
  } catch (error) {
    caught = error as RepairError;
  }
  expect(caught).not.toBeNull();
  expect(caught).toBeInstanceOf(RepairError);
  expect(caught!.code).toBe(code);
}

describe('planRepair 缺口阶梯成本', () => {
  it('1/3/4/7/8/30/31 天分别花费 1/1/2/2/3/3/5', () => {
    const gaps: number[] = [1, 3, 4, 7, 8, 30, 31];
    const costs: number[] = [1, 1, 2, 2, 3, 3, 5];
    for (let i: number = 0; i < gaps.length; i++) {
      const dayKey: string = '2024-01-01';
      const todayDayKey: string = addDays(dayKey, gaps[i]);
      const plan: RepairPlan = planRepair(makeRecord(dayKey), makeWallet(100), todayDayKey, 5000);
      expect(plan.dayKey).toBe(dayKey);
      expect(plan.gapDays).toBe(gaps[i]);
      expect(plan.cost).toBe(costs[i]);
    }
  });

  it('跨月跨年缺口按自然日计', () => {
    const plan: RepairPlan = planRepair(makeRecord('2024-12-30'), makeWallet(100), '2025-01-02', 5000);
    expect(plan.gapDays).toBe(3);
    expect(plan.cost).toBe(1);
  });
});

describe('planRepair 花肥充足', () => {
  it('精确扣减花肥并追加 repair 流水', () => {
    const dayKey: string = '2024-04-01';
    const nowMs: number = 9000;
    const record: DayRecord = makeRecord(dayKey);
    const wallet: Wallet = makeWallet(10, [
      { at: 1, delta: 5, reason: 'bonus' },
      { at: 2, delta: -1, reason: 'repair:2024-03-30' }
    ]);

    const plan: RepairPlan = planRepair(record, wallet, '2024-04-03', nowMs);

    expect(plan.affordable).toBe(true);
    expect(plan.nextWallet).not.toBeNull();
    expect(plan.nextWallet!.fertilizer).toBe(9);
    expect(plan.nextWallet!.ledger.length).toBe(3);
    expect(plan.nextWallet!.ledger[0]).toEqual({ at: 1, delta: 5, reason: 'bonus' });
    expect(plan.nextWallet!.ledger[1]).toEqual({ at: 2, delta: -1, reason: 'repair:2024-03-30' });
    expect(plan.nextWallet!.ledger[2]).toEqual({ at: nowMs, delta: -1, reason: `repair:${dayKey}` });
  });

  it('nextRecord 置为 repaired/stage 4/updatedAt=nowMs', () => {
    const record: DayRecord = makeRecord('2024-04-01', { stage: 2, status: 'withered' });
    const plan: RepairPlan = planRepair(record, makeWallet(5), '2024-04-05', 12345);

    expect(plan.nextRecord).not.toBeNull();
    expect(plan.nextRecord!.status).toBe('repaired');
    expect(plan.nextRecord!.stage).toBe(4);
    expect(plan.nextRecord!.updatedAt).toBe(12345);
    expect(plan.nextRecord!.createdAt).toBe(record.createdAt);
  });

  it('快照与其余字段保持不变（值相等、数组引用不同）', () => {
    const record: DayRecord = makeRecord('2024-04-01', {
      habitIds: ['h1', 'h2'],
      taskIds: ['t1'],
      totalCount: 3,
      completedIds: ['h2'],
      moodId: 'sad',
      note: '很累',
      colorId: 'blue',
      flowerId: 'lotus',
      mode: 'mood'
    });
    const plan: RepairPlan = planRepair(record, makeWallet(5), '2024-04-02', 777);
    const next: DayRecord = plan.nextRecord!;

    expect(next.dateKey).toBe(record.dateKey);
    expect(next.mode).toBe(record.mode);
    expect(next.flowerId).toBe(record.flowerId);
    expect(next.colorId).toBe(record.colorId);
    expect(next.habitIds).toEqual(record.habitIds);
    expect(next.taskIds).toEqual(record.taskIds);
    expect(next.totalCount).toBe(record.totalCount);
    expect(next.completedIds).toEqual(record.completedIds);
    expect(next.moodId).toBe(record.moodId);
    expect(next.note).toBe(record.note);
    expect(next.createdAt).toBe(record.createdAt);
    expect(next.habitIds).not.toBe(record.habitIds);
    expect(next.taskIds).not.toBe(record.taskIds);
    expect(next.completedIds).not.toBe(record.completedIds);
  });

  it('返回的 ledger 是全新数组', () => {
    const wallet: Wallet = makeWallet(5, [{ at: 1, delta: 5, reason: 'bonus' }]);
    const plan: RepairPlan = planRepair(makeRecord('2024-04-01'), wallet, '2024-04-02', 100);
    expect(plan.nextWallet!.ledger).not.toBe(wallet.ledger);
    expect(plan.nextWallet!.ledger[0]).not.toBe(wallet.ledger[0]);
  });
});

describe('planRepair 花肥不足', () => {
  it('affordable=false 且两个 next 为 null，不抛错', () => {
    const record: DayRecord = makeRecord('2024-04-01');
    const wallet: Wallet = makeWallet(0);
    const plan: RepairPlan = planRepair(record, wallet, '2024-04-02', 100);

    expect(plan.affordable).toBe(false);
    expect(plan.nextWallet).toBeNull();
    expect(plan.nextRecord).toBeNull();
    expect(plan.cost).toBe(1);
    expect(plan.gapDays).toBe(1);
    expect(plan.dayKey).toBe('2024-04-01');
  });

  it('不足时入参未被修改', () => {
    const record: DayRecord = makeRecord('2024-04-01');
    const wallet: Wallet = makeWallet(2, [{ at: 1, delta: 5, reason: 'bonus' }]);
    const recordBefore: DayRecord = clone(record);
    const walletBefore: Wallet = clone(wallet);

    planRepair(record, wallet, '2024-04-20', 100);

    expect(record).toEqual(recordBefore);
    expect(wallet).toEqual(walletBefore);
  });
});

describe('planRepair 余额边界', () => {
  it('缺口 4 天成本 2：余额恰好 2 可补救并扣到 0', () => {
    const plan: RepairPlan = planRepair(makeRecord('2024-04-01'), makeWallet(2), '2024-04-05', 100);
    expect(plan.cost).toBe(2);
    expect(plan.affordable).toBe(true);
    expect(plan.nextWallet!.fertilizer).toBe(0);
  });

  it('余额比成本多 1 也可补救', () => {
    const plan: RepairPlan = planRepair(makeRecord('2024-04-01'), makeWallet(3), '2024-04-05', 100);
    expect(plan.affordable).toBe(true);
    expect(plan.nextWallet!.fertilizer).toBe(1);
  });

  it('余额比成本少 1 不可补救', () => {
    const plan: RepairPlan = planRepair(makeRecord('2024-04-01'), makeWallet(1), '2024-04-05', 100);
    expect(plan.affordable).toBe(false);
    expect(plan.nextWallet).toBeNull();
    expect(plan.nextRecord).toBeNull();
  });
});

describe('planRepair 错误码', () => {
  it('growing/bloomed/已 repaired 均为 not-withered', () => {
    expectRepairError(() => {
      planRepair(makeRecord('2024-04-01', { status: 'growing' }), makeWallet(5), '2024-04-02', 1);
    }, 'not-withered');
    expectRepairError(() => {
      planRepair(makeRecord('2024-04-01', { status: 'bloomed' }), makeWallet(5), '2024-04-02', 1);
    }, 'not-withered');
    expectRepairError(() => {
      planRepair(makeRecord('2024-04-01', { status: 'repaired' }), makeWallet(5), '2024-04-02', 1);
    }, 'not-withered');
  });

  it('未来日期为 future-day', () => {
    expectRepairError(() => {
      planRepair(makeRecord('2024-04-03'), makeWallet(5), '2024-04-01', 1);
    }, 'future-day');
  });

  it('同日 withered（gap 0）为 not-withered', () => {
    expectRepairError(() => {
      planRepair(makeRecord('2024-04-01'), makeWallet(5), '2024-04-01', 1);
    }, 'not-withered');
  });

  it('负数花肥为 invalid-wallet', () => {
    expectRepairError(() => {
      planRepair(makeRecord('2024-04-01'), makeWallet(-1), '2024-04-02', 1);
    }, 'invalid-wallet');
  });

  it('小数花肥为 invalid-wallet', () => {
    expectRepairError(() => {
      planRepair(makeRecord('2024-04-01'), makeWallet(1.5), '2024-04-02', 1);
    }, 'invalid-wallet');
  });

  it('NaN 花肥为 invalid-wallet', () => {
    expectRepairError(() => {
      planRepair(makeRecord('2024-04-01'), makeWallet(Number.NaN), '2024-04-02', 1);
    }, 'invalid-wallet');
  });

  it('ledger 非数组为 invalid-wallet', () => {
    const wallet: Wallet = {
      fertilizer: 5,
      ledger: null as unknown as WalletEntry[]
    };
    expectRepairError(() => {
      planRepair(makeRecord('2024-04-01'), wallet, '2024-04-02', 1);
    }, 'invalid-wallet');
  });

  it('错误信息可读且 code 可区分', () => {
    expect(() => {
      planRepair(makeRecord('2024-04-01', { status: 'growing' }), makeWallet(5), '2024-04-02', 1);
    }).toThrow(/not withered/);
  });
});

describe('planRepair 与 appendLedger 的流水上限', () => {
  function ledgerOf(count: number): WalletEntry[] {
    const out: WalletEntry[] = [];
    for (let i: number = 0; i < count; i++) {
      out.push({ at: i, delta: 1, reason: `e${i}` });
    }
    return out;
  }

  it('250 条流水追加后只保留最近 200 条', () => {
    const ledger: WalletEntry[] = ledgerOf(250);
    const plan: RepairPlan = planRepair(
      makeRecord('2024-04-01'),
      makeWallet(5, ledger),
      '2024-04-02',
      999
    );
    const out: WalletEntry[] = plan.nextWallet!.ledger;

    expect(out.length).toBe(200);
    expect(out[0]).toEqual(ledger[51]);
    expect(out[198]).toEqual(ledger[249]);
    expect(out[199]).toEqual({ at: 999, delta: -1, reason: 'repair:2024-04-01' });
  });

  it('appendLedger 追加一条并截断到 200 条', () => {
    const ledger: WalletEntry[] = ledgerOf(250);
    const out: WalletEntry[] = appendLedger(ledger, { at: 999, delta: -2, reason: 'repair:x' });
    expect(out.length).toBe(200);
    expect(out[199]).toEqual({ at: 999, delta: -2, reason: 'repair:x' });
    expect(ledger.length).toBe(250);
  });

  it('appendLedger 不修改入参且返回新数组', () => {
    const ledger: WalletEntry[] = ledgerOf(3);
    const before: WalletEntry[] = clone(ledger);
    const entry: WalletEntry = { at: 100, delta: -1, reason: 'repair:2024-04-01' };

    const out: WalletEntry[] = appendLedger(ledger, entry);

    expect(ledger).toEqual(before);
    expect(out).not.toBe(ledger);
    expect(out.length).toBe(4);
    expect(out[3]).toEqual(entry);
    expect(out[3]).not.toBe(entry);
  });

  it('appendLedger 对空数组可用', () => {
    const out: WalletEntry[] = appendLedger([], { at: 5, delta: -1, reason: 'repair:y' });
    expect(out).toEqual([{ at: 5, delta: -1, reason: 'repair:y' }]);
  });
});

describe('planRepair 深拷贝隔离', () => {
  it('修改 nextRecord 不影响入参 record', () => {
    const record: DayRecord = makeRecord('2024-04-01');
    const before: DayRecord = clone(record);
    const plan: RepairPlan = planRepair(record, makeWallet(5), '2024-04-02', 100);

    plan.nextRecord!.status = 'growing';
    plan.nextRecord!.stage = 0;
    plan.nextRecord!.updatedAt = 0;
    plan.nextRecord!.habitIds.push('h3');
    plan.nextRecord!.completedIds.push('h2');

    expect(record).toEqual(before);
  });

  it('修改 nextWallet 不影响入参 wallet', () => {
    const wallet: Wallet = makeWallet(5, [{ at: 1, delta: 5, reason: 'bonus' }]);
    const before: Wallet = clone(wallet);
    const plan: RepairPlan = planRepair(makeRecord('2024-04-01'), wallet, '2024-04-02', 100);

    plan.nextWallet!.fertilizer = 0;
    plan.nextWallet!.ledger.push({ at: 2, delta: -1, reason: 'x' });
    plan.nextWallet!.ledger[0].delta = 99;

    expect(wallet).toEqual(before);
  });

  it('重复调用返回一致结果（幂等，无内部状态）', () => {
    const record: DayRecord = makeRecord('2024-04-01');
    const wallet: Wallet = makeWallet(5, [{ at: 1, delta: 5, reason: 'bonus' }]);
    const first: RepairPlan = planRepair(record, wallet, '2024-04-03', 100);
    const second: RepairPlan = planRepair(record, wallet, '2024-04-03', 100);
    expect(second).toEqual(first);
  });
});
