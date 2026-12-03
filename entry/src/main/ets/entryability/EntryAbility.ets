import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { DataService } from '../core/DataService';
import { LAUNCH_TARGET_KEY } from '../core/LaunchTarget';
import { ThemeColor } from '../core/Theme';
import { SCHEMA_VERSION } from '../data/Dto';
import { LocalRepository } from '../data/LocalRepository';
import { openPreferencesStore, PreferencesStore } from '../data/PreferencesStore';
import { IDataRepository } from '../data/RepositoryPort';
import { CardBridge } from '../features/card/CardBridge';
import { ReminderService } from '../features/settings/ReminderService';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';
/** 页面据此暂停/恢复花园（生长动画切后台冻结，回前台续播）。 */
const FOREGROUND_KEY: string = 'god_app_foreground';

export default class EntryAbility extends UIAbility {
  // init once per process
  private static initLogged: boolean = false;
  // M1：启动时装配 Repository；onBackground 强制 flush。
  private repository: IDataRepository | null = null;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    if (!EntryAbility.initLogged) {
      EntryAbility.initLogged = true;
      hilog.info(DOMAIN, TAG, '[GOD] app init once schema=%{public}d', SCHEMA_VERSION);
    }
    this.applyLaunchWant(want);
  }

  /** 卡片 router 事件：params 是 JSON 字符串，写入 AppStorage 由 Index 消费。 */
  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, '[GOD] ability new want');
    this.applyLaunchWant(want);
  }

  onDestroy(): void {
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] ability destroy');
    const repo: IDataRepository | null = this.repository;
    if (repo !== null) {
      repo.flush().catch((err: Error) => {
        hilog.error(DOMAIN, TAG, '[GOD] destroy flush failed: %{public}s', err.message);
      });
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] window stage create');

    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] set color mode failed: %{public}s', JSON.stringify(err));
    }

    this.bootstrapData().then((): void => {
      this.loadRoot(windowStage);
      this.setupImmersiveWindow(windowStage);
    });
  }

  /** 全屏沉浸：3D/云海背景延伸到状态栏与导航条下方，系统栏透明，去掉上下白边。 */
  private async setupImmersiveWindow(windowStage: window.WindowStage): Promise<void> {
    try {
      const win: window.Window = await windowStage.getMainWindow();
      await win.setWindowLayoutFullScreen(true);
      await win.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        navigationBarColor: '#00000000',
        statusBarContentColor: ThemeColor.TEXT_PRIMARY,
        navigationBarContentColor: ThemeColor.TEXT_PRIMARY
      });
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] immersive window ready');
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] immersive window failed: %{public}s', (err as Error).message);
    }
  }

  /** 数据装配失败不阻塞 UI：页面按 DataService 为空降级显示。 */
  private async bootstrapData(): Promise<void> {
    try {
      const store: PreferencesStore = await openPreferencesStore(this.context);
      const repo: IDataRepository = new LocalRepository(store);
      await repo.init(Date.now());
      this.repository = repo;
      DataService.setRepository(repo);
      hilog.info(DOMAIN, TAG, '[GOD] repository ready meta=%{public}d', repo.getMeta().schemaVersion);
      this.syncReminderAndCard(repo);
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] repository init failed: %{public}s', (err as Error).message);
    }
  }

  /** 冷启动/回前台：重挂下一次提醒 + 推送卡片快照；失败只记日志。 */
  private syncReminderAndCard(repo: IDataRepository): void {
    ReminderService.rearm(repo, this.context).catch((err: Error) => {
      hilog.warn(DOMAIN, TAG, '[GOD] reminder rearm failed: %{public}s', err.message);
    });
    CardBridge.refreshAll(repo).catch((err: Error) => {
      hilog.warn(DOMAIN, TAG, '[GOD] card refresh failed: %{public}s', err.message);
    });
  }

  /** 只处理卡片 router 的 params；其他 Want 忽略。 */
  private applyLaunchWant(want: Want): void {
    const raw: Object | undefined = want.parameters === undefined ? undefined : want.parameters.params;
    if (typeof raw !== 'string') {
      return;
    }
    try {
      const params: Record<string, Object> = JSON.parse(raw) as Record<string, Object>;
      const target: Object = params['target'];
      if (typeof target === 'string' && target.length > 0) {
        AppStorage.setOrCreate<string>(LAUNCH_TARGET_KEY, target);
        hilog.info(DOMAIN, TAG, '[GOD] launch target=%{public}s', target);
      }
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] launch params parse failed: %{public}s', (err as Error).message);
    }
  }

  private loadRoot(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, '[GOD] load content failed: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] load content succeeded');
    });
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] window stage destroy');
  }

  onForeground(): void {
    AppStorage.setOrCreate<boolean>(FOREGROUND_KEY, true);
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] ability foreground');
    const repo: IDataRepository | null = this.repository;
    if (repo !== null) {
      this.syncReminderAndCard(repo);
    }
  }

  onBackground(): void {
    AppStorage.setOrCreate<boolean>(FOREGROUND_KEY, false);
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] ability background');
    const repo: IDataRepository | null = this.repository;
    if (repo !== null) {
      repo.flush().catch((err: Error) => {
        hilog.error(DOMAIN, TAG, '[GOD] background flush failed: %{public}s', err.message);
      });
    }
  }
}
