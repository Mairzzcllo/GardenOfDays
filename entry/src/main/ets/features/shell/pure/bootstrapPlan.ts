// M4 启动接线纯逻辑：起始花肥、绽放奖励、图鉴补齐、解锁计划。不得 import @kit.*。
import { CatalogEntry, DayRecord, STAGE_BLOOM, Wallet, WalletEntry } from '../../../data/Dto';
import { appendLedger } from '../../../domain/repair';
import { streakDeliveryIds } from '../../../domain/flowerPick';
import { computeStreak, StreakState } from '../../../domain/streak';
import { evaluateUnlocks, UnlockContext, UnlockOutcome } from '../../../domain/unlock';

export const STARTER_REASON: string = 'starter';
export const BLOOM_REASON_PREFIX: string = 'bloom:';
export const STARTER_FERTILIZER: number = 3;
export const BLOOM_FERTILIZER: number = 1;

export interface StarterWalletPlan {
  nextWallet: Wallet | null;
}

export interface UnlockPlan {
  newlyUnlocked: string[];
  catalog: CatalogEntry[];
  wallet: Wallet | null;
}

function bloomReasonOf(dayKey: string): string {
  return `${BLOOM_REASON_PREFIX}${dayKey}`;
}

function hasLedgerReason(ledger: WalletEntry[], reason: string): boolean {
  if (!Array.isArray(ledger)) {
    return false;
  }
  for (const item of ledger) {
    if (item.reason === reason) {
      return true;
    }
  }
  return false;
}

function cloneEntry(entry: CatalogEntry): CatalogEntry {
  return {
    flowerId: entry.flowerId,
    unlocked: entry.unlocked,
    firstUnlockedAt: entry.firstUnlockedAt,
    seen: entry.seen
  };
}

/** 首次安装/启动赠送 3 个花肥；ledger 已有 starter 时幂等返回 null。 */
export function ensureStarterWallet(wallet: Wallet, nowMs: number): StarterWalletPlan {
  if (hasLedgerReason(wallet.ledger, STARTER_REASON)) {
    return { nextWallet: null };
  }
  const entry: WalletEntry = { at: nowMs, delta: STARTER_FERTILIZER, reason: STARTER_REASON };
  return {
    nextWallet: {
      fertilizer: wallet.fertilizer + STARTER_FERTILIZER,
      ledger: appendLedger(wallet.ledger, entry)
    }
  };
}

/** 每日首朵花绽放奖励 +1；同日已发放（ledger 有 bloom:<dayKey>）时返回 null。 */
export function awardBloom(wallet: Wallet, dayKey: string, nowMs: number): Wallet | null {
  const reason: string = bloomReasonOf(dayKey);
  if (hasLedgerReason(wallet.ledger, reason)) {
    return null;
  }
  const entry: WalletEntry = { at: nowMs, delta: BLOOM_FERTILIZER, reason: reason };
  return {
    fertilizer: wallet.fertilizer + BLOOM_FERTILIZER,
    ledger: appendLedger(wallet.ledger, entry)
  };
}

/**
 * 按 flowerIds 顺序补齐图鉴：已存在项保留 unlocked/firstUnlockedAt/seen，
 * 新项 unlocked=false/firstUnlockedAt=0/seen=false，规则表外旧项保留在末尾。
 * nowMs 为预留参数：补齐项不写解锁时间（契约固定为 0）。
 */
export function mergeCatalog(
  existing: CatalogEntry[],
  flowerIds: string[],
  nowMs: number
): CatalogEntry[] {
  const byId: Map<string, CatalogEntry> = new Map<string, CatalogEntry>();
  for (const entry of existing) {
    if (!byId.has(entry.flowerId)) {
      byId.set(entry.flowerId, entry);
    }
  }

  const merged: CatalogEntry[] = [];
  for (const flowerId of flowerIds) {
    const found: CatalogEntry | undefined = byId.get(flowerId);
    if (found !== undefined) {
      merged.push(cloneEntry(found));
      byId.delete(flowerId);
    } else {
      merged.push({ flowerId: flowerId, unlocked: false, firstUnlockedAt: 0, seen: false });
    }
  }
  for (const entry of existing) {
    const leftover: CatalogEntry | undefined = byId.get(entry.flowerId);
    if (leftover !== undefined) {
      merged.push(cloneEntry(leftover));
      byId.delete(entry.flowerId);
    }
  }
  // nowMs 参与签名以保持契约稳定；补齐不写 firstUnlockedAt。
  return merged;
}

/**
 * 连续投放：把达到阈值但尚未解锁的 common 写入图鉴（幂等）。
 * 与 evaluateUnlocks 分开，便于单测；返回新数组，不修改入参。
 */
export interface StreakDeliveryPlan {
  catalog: CatalogEntry[];
  newlyUnlocked: string[];
}

export function planStreakDeliveries(
  catalog: CatalogEntry[],
  streak: number,
  nowMs: number
): StreakDeliveryPlan {
  const unlockedIds: string[] = [];
  for (const entry of catalog) {
    if (entry.unlocked) {
      unlockedIds.push(entry.flowerId);
    }
  }
  const delivered: string[] = streakDeliveryIds(streak, unlockedIds);
  if (delivered.length === 0) {
    return { catalog: catalog, newlyUnlocked: [] };
  }
  const next: CatalogEntry[] = [];
  for (const entry of catalog) {
    next.push(cloneEntry(entry));
  }
  for (const flowerId of delivered) {
    for (const entry of next) {
      if (entry.flowerId === flowerId) {
        entry.unlocked = true;
        if (entry.firstUnlockedAt <= 0) {
          entry.firstUnlockedAt = nowMs;
        }
        entry.seen = false;
      }
    }
  }
  return { catalog: next, newlyUnlocked: delivered };
}

/**
 * 计算连续天数后评估解锁；stage===4 且传入钱包时发放当日绽放奖励。
 * wallet 为可选扩展参数：M4 §5 的四参调用仍有效（不发放奖励）。
 */
export function planUnlocks(
  records: DayRecord[],
  catalog: CatalogEntry[],
  record: DayRecord,
  nowMs: number,
  wallet?: Wallet | null
): UnlockPlan {
  const streak: StreakState = computeStreak(records, record.dateKey);
  const context: UnlockContext = {
    nowMs: nowMs,
    todayKey: record.dateKey,
    mode: record.mode,
    stage: record.stage,
    currentStreak: streak.current,
    moodId: record.moodId
  };
  const outcome: UnlockOutcome = evaluateUnlocks(context, catalog);
  const delivery: StreakDeliveryPlan = planStreakDeliveries(outcome.catalog, streak.current, nowMs);
  const newlyUnlocked: string[] = outcome.newlyUnlocked.concat(delivery.newlyUnlocked);

  let nextWallet: Wallet | null = null;
  if (record.stage === STAGE_BLOOM && wallet !== undefined && wallet !== null) {
    nextWallet = awardBloom(wallet, record.dateKey, nowMs);
  }
  return {
    newlyUnlocked: newlyUnlocked,
    catalog: delivery.catalog,
    wallet: nextWallet
  };
}
