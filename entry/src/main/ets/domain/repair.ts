// 纯 TS 领域模块：断签补救方案与花肥流水追加；不得 import ArkUI/3D/Preferences。
import { DayRecord, STAGE_BLOOM, Wallet, WalletEntry } from '../data/Dto';
import { compareDayKey, daysBetweenDayKeys } from './dateKey';
import { fertilizerCostForGap } from './fertilizer';
import { cloneDayRecord } from './record';
import { trimLedger } from './text';

export interface RepairPlan {
  dayKey: string;
  gapDays: number;
  cost: number;
  affordable: boolean;
  nextWallet: Wallet | null;
  nextRecord: DayRecord | null;
}

export type RepairErrorCode = 'not-withered' | 'future-day' | 'invalid-wallet';

export class RepairError extends Error {
  readonly code: RepairErrorCode;

  constructor(code: RepairErrorCode, message: string) {
    super(message);
    this.code = code;
  }
}

function isNonNegativeInteger(value: number): boolean {
  return typeof value === 'number' && Number.isFinite(value) && Number.isInteger(value) && value >= 0;
}

function isUsableWallet(wallet: Wallet): boolean {
  if (!isNonNegativeInteger(wallet.fertilizer)) {
    return false;
  }
  return Array.isArray(wallet.ledger);
}


export function planRepair(
  record: DayRecord,
  wallet: Wallet,
  todayDayKey: string,
  nowMs: number
): RepairPlan {
  if (record.status !== 'withered') {
    throw new RepairError(
      'not-withered',
      `Day ${record.dateKey} is not withered (status: ${record.status})`
    );
  }
  if (compareDayKey(record.dateKey, todayDayKey) > 0) {
    throw new RepairError('future-day', `Cannot repair future day ${record.dateKey}`);
  }
  const gapDays: number = daysBetweenDayKeys(record.dateKey, todayDayKey);
  if (gapDays < 1) {
    throw new RepairError('not-withered', `Day ${record.dateKey} has no missed day to repair`);
  }
  const cost: number = fertilizerCostForGap(gapDays);
  if (!isUsableWallet(wallet)) {
    throw new RepairError(
      'invalid-wallet',
      'Wallet fertilizer must be a non-negative integer and ledger must be an array'
    );
  }

  if (wallet.fertilizer < cost) {
    return {
      dayKey: record.dateKey,
      gapDays: gapDays,
      cost: cost,
      affordable: false,
      nextWallet: null,
      nextRecord: null
    };
  }

  const entry: WalletEntry = {
    at: nowMs,
    delta: -cost,
    reason: `repair:${record.dateKey}`
  };
  const nextWallet: Wallet = {
    fertilizer: wallet.fertilizer - cost,
    ledger: appendLedger(wallet.ledger, entry)
  };
  const nextRecord: DayRecord = cloneDayRecord(record);
  nextRecord.status = 'repaired';
  nextRecord.stage = STAGE_BLOOM;
  nextRecord.updatedAt = nowMs;
  return {
    dayKey: record.dateKey,
    gapDays: gapDays,
    cost: cost,
    affordable: true,
    nextWallet: nextWallet,
    nextRecord: nextRecord
  };
}

export function appendLedger(ledger: WalletEntry[], entry: WalletEntry): WalletEntry[] {
  const combined: WalletEntry[] = [];
  if (Array.isArray(ledger)) {
    for (const item of ledger) {
      combined.push({ at: item.at, delta: item.delta, reason: item.reason });
    }
  }
  combined.push({ at: entry.at, delta: entry.delta, reason: entry.reason });
  return trimLedger(combined);
}
