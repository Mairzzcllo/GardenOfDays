import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { DataService } from '../core/DataService';
import { ThemeColor } from '../core/Theme';
import { SCHEMA_VERSION } from '../data/Dto';
import { LocalRepository } from '../data/LocalRepository';
import { openPreferencesStore, PreferencesStore } from '../data/PreferencesStore';
import { IDataRepository } from '../data/RepositoryPort';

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
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] repository init failed: %{public}s', (err as Error).message);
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
