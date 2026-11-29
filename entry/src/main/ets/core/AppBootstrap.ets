import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  ensureStarterWallet,
  mergeCatalog,
  planUnlocks,
  StarterWalletPlan,
  UnlockPlan
} from '../features/shell/pure/bootstrapPlan';
import { canonicalizeCatalog, FLOWER_IDS } from '../data/FlowerDefs';
import { applyDayEnd, RolloverResult } from '../domain/dayRollover';
import { IDataRepository } from '../data/RepositoryPort';
import { CatalogEntry, DayRecord, STAGE_BLOOM, Wallet } from '../data/Dto';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';

/** 一次冷启动的接线结果，供外壳记录日志/埋点；失败步骤保持默认值。 */
export class BootstrapSummary {
  withered: number = 0;
  catalogChanged: boolean = false;
  starterGranted: boolean = false;
  unlocked: number = 0;
}

/**
 * 冷启动接线唯一入口：日终、图鉴补齐、起始花肥、今日解锁评估。
 * 顺序固定、全部幂等；单步失败只记日志，不阻塞 UI（由外壳并行开屏）。
 */
export class AppBootstrap {
  static async run(repo: IDataRepository, todayKey: string, nowMs: number): Promise<BootstrapSummary> {
    const summary: BootstrapSummary = new BootstrapSummary();
    await AppBootstrap.runDayEnd(repo, todayKey, nowMs, summary);
    await AppBootstrap.runCatalog(repo, nowMs, summary);
    await AppBootstrap.runStarter(repo, nowMs, summary);
    await AppBootstrap.runUnlock(repo, todayKey, nowMs, summary);
    hilog.info(DOMAIN, TAG,
      '[GOD] bootstrap dayEnd withered=%{public}d catalog=%{public}d starter=%{public}d unlocked=%{public}d',
      summary.withered, summary.catalogChanged ? 1 : 0, summary.starterGranted ? 1 : 0, summary.unlocked);
    return summary;
  }

  private static async runDayEnd(repo: IDataRepository, todayKey: string, nowMs: number,
    summary: BootstrapSummary): Promise<void> {
    try {
      const result: RolloverResult = applyDayEnd(repo.listDays(), todayKey, nowMs);
      summary.withered = result.witheredKeys.length;
      const changed: Map<string, boolean> = new Map<string, boolean>();
      for (const key of result.witheredKeys) {
        changed.set(key, true);
      }
      for (const record of result.records) {
        if (changed.get(record.dateKey) === true) {
          await repo.saveDay(record);
        }
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] bootstrap dayEnd failed: %{public}s', (err as Error).message);
    }
  }

  private static async runCatalog(repo: IDataRepository, nowMs: number,
    summary: BootstrapSummary): Promise<void> {
    try {
      const stored: CatalogEntry[] = repo.getCatalog();
      const current: CatalogEntry[] = canonicalizeCatalog(stored);
      const merged: CatalogEntry[] = mergeCatalog(current, FLOWER_IDS, nowMs);
      if (JSON.stringify(stored) !== JSON.stringify(merged)) {
        await repo.saveCatalog(merged);
        summary.catalogChanged = true;
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] bootstrap catalog failed: %{public}s', (err as Error).message);
    }
  }

  private static async runStarter(repo: IDataRepository, nowMs: number,
    summary: BootstrapSummary): Promise<void> {
    try {
      const plan: StarterWalletPlan = ensureStarterWallet(repo.getWallet(), nowMs);
      if (plan.nextWallet !== null) {
        await repo.saveWallet(plan.nextWallet);
        summary.starterGranted = true;
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] bootstrap starter failed: %{public}s', (err as Error).message);
    }
  }

  private static async runUnlock(repo: IDataRepository, todayKey: string, nowMs: number,
    summary: BootstrapSummary): Promise<void> {
    try {
      const today: DayRecord | null = repo.getDay(todayKey);
      if (today === null || today.stage !== STAGE_BLOOM) {
        return;
      }
      const plan: UnlockPlan = planUnlocks(repo.listDays(), repo.getCatalog(), today, nowMs, repo.getWallet());
      summary.unlocked = plan.newlyUnlocked.length;
      if (plan.newlyUnlocked.length > 0) {
        await repo.saveCatalog(plan.catalog);
      }
      const wallet: Wallet | null = plan.wallet;
      if (wallet !== null) {
        await repo.saveWallet(wallet);
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] bootstrap unlock failed: %{public}s', (err as Error).message);
    }
  }
}
