import {
  CatalogEntry,
  DEFAULT_MOOD_PALETTE,
  DayRecord,
  MoodOption,
  Wallet,
  createDefaultCatalog,
  createDefaultWallet
} from '../../data/Dto';
import { advanceDay, createDay, plantDay, PlantInput, PlantResult } from '../../domain/planting';
import { applyDayEnd, RolloverResult } from '../../domain/dayRollover';
import { computeStreak, StreakState } from '../../domain/streak';
import { planRepair, RepairPlan } from '../../domain/repair';
import { evaluateUnlocks, UnlockContext, UnlockOutcome } from '../../domain/unlock';
import { UNLOCK_RULES } from '../../domain/unlockRules';
import { colorIdForMood, normalizeMoodPalette } from '../../domain/mood';
import { nextDayKey } from '../../domain/dateKey';

/**
 * M2 领域规则冒烟：只调用纯函数，验证 .ets 侧可编译、可执行；不写存储。
 * 供 ProbeM1 展示，真实业务入口在 M4 接入。
 */
export function runM2DomainSmoke(nowMs: number): string {
  const sample: PlantInput = {
    nowMs: nowMs,
    mode: 'habit',
    flowerId: 'clover',
    colorId: 'sage',
    habitIds: ['h1', 'h2'],
    taskIds: [],
    completedIds: ['h1'],
    moodId: null,
    note: 'M2 冒烟'
  };
  const first: DayRecord = createDay(sample);
  const bloomed: DayRecord = advanceDay(first, ['h2'], nowMs + 1000);

  const secondInput: PlantInput = {
    nowMs: nowMs,
    mode: 'mood',
    flowerId: 'lotus',
    colorId: 'amber',
    habitIds: [],
    taskIds: [],
    completedIds: ['h2'],
    moodId: 'joy',
    note: ''
  };
  const repeat: PlantResult = plantDay(secondInput, bloomed);

  const nextKey: string = nextDayKey(first.dateKey);
  const rollover: RolloverResult = applyDayEnd([first], nextKey, nowMs + 2000);
  const streak: StreakState = computeStreak([bloomed], bloomed.dateKey);

  const wallet: Wallet = createDefaultWallet();
  const funded: Wallet = { fertilizer: 5, ledger: [] };
  const withered: DayRecord = rollover.records[0];
  const repair: RepairPlan = planRepair(withered, funded, nextKey, nowMs + 3000);
  const walletAfter: Wallet = repair.nextWallet === null ? wallet : repair.nextWallet;

  const flowerIds: string[] = [];
  for (const rule of UNLOCK_RULES) {
    flowerIds.push(rule.flowerId);
  }
  const catalog: CatalogEntry[] = createDefaultCatalog(flowerIds);
  const context: UnlockContext = {
    nowMs: nowMs,
    todayKey: bloomed.dateKey,
    mode: 'habit',
    stage: 4,
    currentStreak: 7,
    moodId: 'joy'
  };
  const outcome: UnlockOutcome = evaluateUnlocks(context, catalog);

  const palette: MoodOption[] = normalizeMoodPalette(DEFAULT_MOOD_PALETTE);
  const joyColor: string | null = colorIdForMood(palette, 'joy');

  return `M2 ok: stage=${bloomed.stage} repeat=${repeat.created} withered=${rollover.witheredKeys.length}` +
    ` streak=${streak.current} repair=${repair.affordable ? repair.cost : -1}` +
    ` fertilizer=${walletAfter.fertilizer} unlock=${outcome.newlyUnlocked.length}` +
    ` moods=${palette.length} joy=${joyColor === null ? '-' : joyColor}`;
}
