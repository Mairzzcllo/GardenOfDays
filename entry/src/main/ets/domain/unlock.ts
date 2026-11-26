// 纯 TS 领域函数：花朵解锁评估。不得 import ArkUI/3D/Preferences。
import { CatalogEntry, DayMode, STAGE_BLOOM } from '../data/Dto';
import { UNLOCK_RULES, UnlockRule } from './unlockRules';

export interface UnlockContext {
  nowMs: number;
  todayKey: string;
  mode: DayMode;
  stage: number;
  currentStreak: number;
  moodId: string | null;
}

export interface UnlockOutcome {
  newlyUnlocked: string[];
  catalog: CatalogEntry[];
}

function cloneCatalog(catalog: CatalogEntry[]): CatalogEntry[] {
  const out: CatalogEntry[] = [];
  if (!Array.isArray(catalog)) {
    return out;
  }
  for (const entry of catalog) {
    out.push({
      flowerId: entry.flowerId,
      unlocked: entry.unlocked,
      firstUnlockedAt: entry.firstUnlockedAt,
      seen: entry.seen
    });
  }
  return out;
}

function findEntry(catalog: CatalogEntry[], flowerId: string): CatalogEntry | null {
  for (const entry of catalog) {
    if (entry.flowerId === flowerId) {
      return entry;
    }
  }
  return null;
}

function isRuleSatisfied(context: UnlockContext, rule: UnlockRule): boolean {
  if (rule.kind === 'first-mode') {
    return rule.mode !== null && context.mode === rule.mode;
  }
  if (rule.kind === 'streak') {
    return context.currentStreak >= rule.streakDays;
  }
  return rule.moodId !== null && context.moodId === rule.moodId && context.currentStreak >= rule.minStreak;
}

/** 按规则表评估当日解锁；幂等、返回新数组、不读墙钟不写盘。 */
export function evaluateUnlocks(context: UnlockContext, catalog: CatalogEntry[]): UnlockOutcome {
  const nextCatalog: CatalogEntry[] = cloneCatalog(catalog);
  const newlyUnlocked: string[] = [];
  if (context.stage !== STAGE_BLOOM) {
    return { newlyUnlocked, catalog: nextCatalog };
  }
  for (const rule of UNLOCK_RULES) {
    if (!isRuleSatisfied(context, rule)) {
      continue;
    }
    const entry: CatalogEntry | null = findEntry(nextCatalog, rule.flowerId);
    if (entry === null || entry.unlocked) {
      continue;
    }
    entry.unlocked = true;
    entry.firstUnlockedAt = context.nowMs;
    if (newlyUnlocked.indexOf(rule.flowerId) < 0) {
      newlyUnlocked.push(rule.flowerId);
    }
  }
  return { newlyUnlocked, catalog: nextCatalog };
}
