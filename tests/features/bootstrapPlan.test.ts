import { describe, expect, it } from 'vitest';
import {
  CatalogEntry,
  DayMode,
  DayRecord,
  DayStatus,
  Wallet,
  createDefaultCatalog
} from '../../entry/src/main/ets/data/Dto';
import { FLOWER_IDS } from '../../entry/src/main/ets/data/FlowerDefs';
import {
  StarterWalletPlan,
  UnlockPlan,
  awardBloom,
  ensureStarterWallet,
  mergeCatalog,
  planUnlocks
} from '../../entry/src/main/ets/features/shell/pure/bootstrapPlan';

const NOW: number = new Date(2026, 10, 16, 9, 30, 0).getTime();

function makeRecord(
  dateKey: string,
  mode: DayMode,
  stage: number,
  status: DayStatus
): DayRecord {
  return {
    dateKey: dateKey,
    mode: mode,
    stage: stage,
    status: status,
    flowerId: 'daisy',
    colorId: 'amber',
    habitIds: [],
    taskIds: [],
    totalCount: 0,
    completedIds: [],
    moodId: null,
    note: '',
    createdAt: NOW,
    updatedAt: NOW
  };
}

function findEntry(catalog: CatalogEntry[], flowerId: string): CatalogEntry {
  for (const entry of catalog) {
    if (entry.flowerId === flowerId) {
      return entry;
    }
  }
  throw new Error(`missing catalog entry: ${flowerId}`);
}

function entryOf(
  flowerId: string,
  unlocked: boolean,
  firstUnlockedAt: number,
  seen: boolean
): CatalogEntry {
  return {
    flowerId: flowerId,
    unlocked: unlocked,
    firstUnlockedAt: firstUnlockedAt,
    seen: seen
  };
}

describe('ensureStarterWallet', () => {
  it('无 starter 流水时 +3 并追加一条流水', () => {
    const wallet: Wallet = { fertilizer: 0, ledger: [] };
    const plan: StarterWalletPlan = ensureStarterWallet(wallet, NOW);
    expect(plan.nextWallet).not.toBeNull();
    const next: Wallet = plan.nextWallet as Wallet;
    expect(next.fertilizer).toBe(3);
    expect(next.ledger.length).toBe(1);
    expect(next.ledger[0]).toEqual({ at: NOW, delta: 3, reason: 'starter' });
    expect(wallet.fertilizer).toBe(0);
    expect(wallet.ledger.length).toBe(0);
  });

  it('已有 starter 流水时幂等返回 null', () => {
    const wallet: Wallet = {
      fertilizer: 8,
      ledger: [{ at: NOW - 1000, delta: 3, reason: 'starter' }]
    };
    expect(ensureStarterWallet(wallet, NOW).nextWallet).toBeNull();
  });

  it('连续调用只发一次', () => {
    const first: Wallet = ensureStarterWallet({ fertilizer: 0, ledger: [] }, NOW)
      .nextWallet as Wallet;
    expect(ensureStarterWallet(first, NOW + 1).nextWallet).toBeNull();
  });
});

describe('awardBloom', () => {
  it('当日首次绽放 +1 并记录 bloom:<day>', () => {
    const wallet: Wallet = { fertilizer: 5, ledger: [] };
    const next: Wallet | null = awardBloom(wallet, '2026-11-16', NOW);
    expect(next).not.toBeNull();
    const awarded: Wallet = next as Wallet;
    expect(awarded.fertilizer).toBe(6);
    expect(awarded.ledger.length).toBe(1);
    expect(awarded.ledger[0].reason).toBe('bloom:2026-11-16');
    expect(awarded.ledger[0].delta).toBe(1);
    expect(wallet.fertilizer).toBe(5);
  });

  it('同日重复调用返回 null', () => {
    const wallet: Wallet = {
      fertilizer: 5,
      ledger: [{ at: NOW - 1, delta: 1, reason: 'bloom:2026-11-16' }]
    };
    expect(awardBloom(wallet, '2026-11-16', NOW)).toBeNull();
  });
});

describe('mergeCatalog', () => {
  it('按 flowerIds 顺序补齐，保留已解锁字段', () => {
    const existing: CatalogEntry[] = [
      entryOf('daisy', true, 111, true),
      entryOf('legacy_flower', true, 222, true)
    ];
    const merged: CatalogEntry[] = mergeCatalog(existing, FLOWER_IDS, NOW);
    expect(merged.length).toBe(FLOWER_IDS.length + 1);
    expect(merged[0].flowerId).toBe('daisy');
    expect(merged[0]).toEqual(entryOf('daisy', true, 111, true));
    const cosmos: CatalogEntry = findEntry(merged, 'cosmos');
    expect(cosmos.unlocked).toBe(false);
    expect(cosmos.firstUnlockedAt).toBe(0);
    expect(cosmos.seen).toBe(false);
    expect(merged[merged.length - 1].flowerId).toBe('legacy_flower');
    expect(merged[merged.length - 1].unlocked).toBe(true);
  });

  it('不修改入参', () => {
    const existing: CatalogEntry[] = [entryOf('daisy', true, 111, false)];
    const merged: CatalogEntry[] = mergeCatalog(existing, FLOWER_IDS, NOW);
    expect(existing.length).toBe(1);
    merged[0].seen = true;
    expect(existing[0].seen).toBe(false);
  });

  it('空图鉴按 flowerIds 全量补齐', () => {
    const merged: CatalogEntry[] = mergeCatalog([], FLOWER_IDS, NOW);
    expect(merged.length).toBe(9);
    for (let i: number = 0; i < FLOWER_IDS.length; i++) {
      expect(merged[i].flowerId).toBe(FLOWER_IDS[i]);
      expect(merged[i].unlocked).toBe(false);
    }
  });
});

describe('planUnlocks', () => {
  it('连续 30 天解锁白雏菊与山茶，并补齐连续投放，写入 firstUnlockedAt', () => {
    const records: DayRecord[] = [];
    for (let day: number = 1; day <= 30; day++) {
      records.push(makeRecord(`2026-11-${day < 10 ? `0${day}` : `${day}`}`, 'checkin', 4, 'bloomed'));
    }
    const today: DayRecord = records[records.length - 1];
    const catalog: CatalogEntry[] = createDefaultCatalog(FLOWER_IDS);
    const plan: UnlockPlan = planUnlocks(records, catalog, today, NOW);
    expect(plan.newlyUnlocked).toEqual([
      'daisy', 'camellia', 'tulip', 'forget_me_not', 'bellflower'
    ]);
    expect(findEntry(plan.catalog, 'daisy').unlocked).toBe(true);
    expect(findEntry(plan.catalog, 'camellia').firstUnlockedAt).toBe(NOW);
    expect(findEntry(plan.catalog, 'tulip').firstUnlockedAt).toBe(NOW);
    expect(findEntry(plan.catalog, 'sakura').unlocked).toBe(false);
    expect(plan.wallet).toBeNull();
  });

  it('连续 7 天投放郁金香，且重复调用幂等', () => {
    const records: DayRecord[] = [];
    for (let day: number = 1; day <= 7; day++) {
      records.push(makeRecord(`2026-11-${day < 10 ? `0${day}` : `${day}`}`, 'checkin', 4, 'bloomed'));
    }
    const today: DayRecord = records[records.length - 1];
    const plan: UnlockPlan = planUnlocks(records, createDefaultCatalog(FLOWER_IDS), today, NOW);
    expect(plan.newlyUnlocked).toEqual(['daisy', 'tulip']);
    expect(findEntry(plan.catalog, 'tulip').unlocked).toBe(true);
    const again: UnlockPlan = planUnlocks(records, plan.catalog, today, NOW + 1);
    expect(again.newlyUnlocked).toEqual([]);
  });

  it('stage < 4 不解锁', () => {
    const records: DayRecord[] = [makeRecord('2026-11-16', 'checkin', 2, 'growing')];
    const catalog: CatalogEntry[] = createDefaultCatalog(FLOWER_IDS);
    const plan: UnlockPlan = planUnlocks(records, catalog, records[0], NOW);
    expect(plan.newlyUnlocked).toEqual([]);
    expect(findEntry(plan.catalog, 'daisy').unlocked).toBe(false);
    expect(plan.wallet).toBeNull();
  });

  it('传入钱包且 stage===4 时发放绽放奖励，重复调用幂等', () => {
    const records: DayRecord[] = [makeRecord('2026-11-16', 'checkin', 4, 'bloomed')];
    const catalog: CatalogEntry[] = createDefaultCatalog(FLOWER_IDS);
    const wallet: Wallet = { fertilizer: 3, ledger: [] };
    const plan: UnlockPlan = planUnlocks(records, catalog, records[0], NOW, wallet);
    expect(plan.wallet).not.toBeNull();
    expect((plan.wallet as Wallet).fertilizer).toBe(4);
    expect(wallet.fertilizer).toBe(3);
    const again: UnlockPlan = planUnlocks(records, plan.catalog, records[0], NOW + 1, plan.wallet);
    expect(again.newlyUnlocked).toEqual([]);
    expect(again.wallet).toBeNull();
  });

  it('不修改入参图鉴与记录', () => {
    const record: DayRecord = makeRecord('2026-11-16', 'checkin', 4, 'bloomed');
    const records: DayRecord[] = [record];
    const catalog: CatalogEntry[] = createDefaultCatalog(FLOWER_IDS);
    const plan: UnlockPlan = planUnlocks(records, catalog, record, NOW);
    expect(record.stage).toBe(4);
    expect(findEntry(catalog, 'daisy').unlocked).toBe(false);
    expect(findEntry(plan.catalog, 'daisy').unlocked).toBe(true);
  });
});
