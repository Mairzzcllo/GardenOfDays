import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppBootstrap } from '../core/AppBootstrap';
import { PROBE_ENABLED } from '../core/BuildFlags';
import { DataService } from '../core/DataService';
import { DialogManager } from '../core/DialogManager';
import { LAUNCH_TARGET_KEY, LAUNCH_TARGET_PLANT } from '../core/LaunchTarget';
import {
  NavigationController,
  ROUTE_PROBE_3D,
  ROUTE_PROBE_M1,
  ROUTE_PROBE_UI
} from '../core/NavigationController';
import { RouteName } from '../core/RouteTable';
import { ThemeColor } from '../core/Theme';
import { IDataRepository } from '../data/RepositoryPort';
import { toDayKey } from '../domain/dateKey';
import { monthOf } from '../domain/monthKey';
import { ArchivePage } from '../features/archive/ArchivePage';
import { CardBridge } from '../features/card/CardBridge';
import { CatalogPage } from '../features/catalog/CatalogPage';
import { GardenPage } from '../features/garden/GardenPage';
import { PlantPage } from '../features/plant/PlantPage';
import { Probe3D } from '../features/probe/Probe3D';
import { ProbeM1 } from '../features/probe/ProbeM1';
import { ProbeUI } from '../features/probe/ProbeUI';
import { ReviewListPage } from '../features/review/ReviewListPage';
import { ReviewPage } from '../features/review/ReviewPage';
import { SettingsPage } from '../features/settings/SettingsPage';
import { SharePage } from '../features/share/SharePage';
import { OnboardingView } from '../features/shell/OnboardingView';
import { SplashView } from '../features/shell/SplashView';
import { GrowRequest } from '../features/shell/pure/growRequest';
import { YearViewPage } from '../features/year/YearViewPage';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';
/** 开屏最短展示时长，与 AppBootstrap 并行；只冷启动执行一次。 */
const SPLASH_MIN_MS: number = 3000;
/** 引导 2 页：0 播下种子 / 1 花园种下每一天（原型 04 视频页已删除）。 */
const ONBOARDING_LAST_INDEX: number = 1;

class ShellPhase {
  static readonly SPLASH: string = 'splash';
  static readonly ONBOARDING: string = 'onboarding';
  static readonly HOME: string = 'home';
}

/** 进程内布尔 guard：AppBootstrap 每次冷启动/数据清除后只跑一次。 */
class ShellRuntime {
  static bootstrapped: boolean = false;
}

function delay(ms: number): Promise<void> {
  return new Promise<void>((resolve: (value: void) => void): void => {
    setTimeout((): void => {
      resolve();
    }, ms);
  });
}

/**
 * M4 应用外壳：开屏 → 引导 → 3D 花园主页（05）；设置/图鉴/种花为入栈子页。
 * 花园主页与 Navigation 互斥渲染（同页共存会在模拟器黑屏），
 * 子页出栈到根时通过 NavigationController 回调切回 3D 主页。
 */
@Entry
@Component
struct Index {
  private readonly nav: NavigationController = NavigationController.getInstance();

  @State phase: string = ShellPhase.SPLASH;
  @State gardenMode: boolean = true;
  @State gardenBlocked: boolean = false;
  @State pendingGrow: GrowRequest | null = null;
  /** 花园浏览月份；空串 = 当前月。 */
  @State gardenMonth: string = '';
  /** F1 种花页目标日期；空串 = 今天。 */
  @State plantTargetDay: string = '';
  /** AI 回顾：当前查看的月份/年份与类型。 */
  @State reviewScope: string = '';
  @State reviewKind: string = 'month';
  @State onboardingIndex: number = 0;
  /** 卡片 router 拉起的目标；SPLASH/ONBOARDING 期间挂起，HOME 后消费。 */
  @StorageProp(LAUNCH_TARGET_KEY) @Watch('onLaunchTarget') launchTarget: string = '';
  @StorageProp('god_shell_reset') @Watch('onShellReset') resetTick: number = 0;

  /** 只冷启动启动一次开屏；后台恢复不重播。 */
  private splashStarted: boolean = false;
  /** 数据清除后重新开屏时，作废上一轮并行的 Promise 链。 */
  private splashGeneration: number = 0;
  private lastResetTick: number = 0;

  aboutToAppear(): void {
    hilog.info(DOMAIN, TAG, '[GOD] index appear phase=%{public}s', this.phase);
    // 子页 pop 到根：回到 3D 花园主页。
    this.nav.setOnRoot((): void => {
      this.restoreGardenHome();
    });
    if (this.phase === ShellPhase.SPLASH) {
      this.startSplash();
    }
  }

  aboutToDisappear(): void {
    this.nav.setOnRoot(null);
  }

  // ---------------------------------------------------------------- 开屏 / 启动接线

  private startSplash(): void {
    if (this.splashStarted) {
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] index splash already started');
      return;
    }
    this.splashStarted = true;
    this.splashGeneration += 1;
    const generation: number = this.splashGeneration;
    const repo: IDataRepository | null = DataService.getRepository();
    const boot: Promise<void> = this.bootstrapOnce(repo);
    const minMs: number = this.launchTarget === LAUNCH_TARGET_PLANT ? 0 : SPLASH_MIN_MS;
    const minDelay: Promise<void> = delay(minMs);
    hilog.info(DOMAIN, TAG, '[GOD] index splash start repo=%{public}s minMs=%{public}d',
      repo === null ? 'null' : 'ready', minMs);
    Promise.all([boot, minDelay]).then((): void => {
      this.finishSplash(generation, repo);
    }).catch((err: Error): void => {
      hilog.error(DOMAIN, TAG, '[GOD] index splash failed: %{public}s', err.message);
      this.finishSplash(generation, repo);
    });
  }

  /** 冷启动接线一次；失败只记日志，不阻塞外壳。 */
  private bootstrapOnce(repo: IDataRepository | null): Promise<void> {
    if (repo === null) {
      hilog.warn(DOMAIN, TAG, '%{public}s', '[GOD] index bootstrap skipped, repo=null');
      return Promise.resolve();
    }
    if (ShellRuntime.bootstrapped) {
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] index bootstrap skipped, already done');
      return Promise.resolve();
    }
    ShellRuntime.bootstrapped = true;
    return AppBootstrap.run(repo, toDayKey(new Date()), Date.now())
      .then((): Promise<void> => {
        hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] index bootstrap done');
        // 日终/解锁/钱包结算后刷新一次卡片，保证“本月朵数”等派生值一致。
        return CardBridge.refreshAll(repo);
      })
      .catch((err: Error): void => {
        hilog.error(DOMAIN, TAG, '[GOD] index bootstrap failed: %{public}s', err.message);
      });
  }

  private finishSplash(generation: number, repo: IDataRepository | null): void {
    if (generation !== this.splashGeneration || this.phase !== ShellPhase.SPLASH) {
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] index splash result ignored, superseded');
      return;
    }
    let next: string = ShellPhase.HOME;
    if (repo !== null) {
      try {
        if (repo.getSettings().onboardingDone === false) {
          next = ShellPhase.ONBOARDING;
        }
      } catch (err) {
        hilog.error(DOMAIN, TAG, '[GOD] index read settings failed: %{public}s', (err as Error).message);
      }
    }
    this.onboardingIndex = 0;
    this.nav.replaceToRoot();
    this.pendingGrow = null;
    this.gardenMonth = '';
    this.gardenBlocked = false;
    this.gardenMode = true;
    this.phase = next;
    hilog.info(DOMAIN, TAG, '[GOD] index phase=%{public}s after splash', next);
    this.consumeLaunchTarget();
  }

  // ---------------------------------------------------------------- 卡片拉起

  private onLaunchTarget(): void {
    this.consumeLaunchTarget();
  }

  /** 只在 HOME 消费；SPLASH/ONBOARDING 期间保留，等外壳就绪。 */
  private consumeLaunchTarget(): void {
    if (this.launchTarget !== LAUNCH_TARGET_PLANT || this.phase !== ShellPhase.HOME) {
      return;
    }
    this.clearLaunchTarget();
    this.openPlant('');
  }

  private clearLaunchTarget(): void {
    if (this.launchTarget.length === 0) {
      return;
    }
    AppStorage.setOrCreate<string>(LAUNCH_TARGET_KEY, '');
  }

  // ---------------------------------------------------------------- 引导

  private leaveOnboarding(): void {
    const repo: IDataRepository | null = DataService.getRepository();
    const finish = (): void => {
      this.enterHome();
      // F6：引导末页直接落到种花页，第一晚就完成一朵。
      this.openPlant('');
      this.clearLaunchTarget();
    };
    if (repo === null) {
      finish();
      return;
    }
    const active: IDataRepository = repo;
    active.markOnboardingDone().then((): Promise<void> => {
      return active.flush();
    }).then((): void => {
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] index onboarding done, persisted');
      finish();
    }).catch((err: Error): void => {
      // 标记失败不回滚 UI：下次冷启动仍会引导（符合“失败只记日志”）。
      hilog.warn(DOMAIN, TAG, '[GOD] index onboarding persist failed: %{public}s', err.message);
      finish();
    });
  }

  private enterHome(): void {
    if (this.phase !== ShellPhase.ONBOARDING) {
      return;
    }
    this.phase = ShellPhase.HOME;
    this.gardenMode = true;
    this.gardenMonth = '';
    this.pendingGrow = null;
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] index phase=home (3d garden)');
  }

  // ---------------------------------------------------------------- 3D 主页 / 子页切换

  /** 子页出栈到根：恢复 3D 花园主页（无生长请求）。 */
  private restoreGardenHome(): void {
    if (this.phase !== ShellPhase.HOME) {
      return;
    }
    this.pendingGrow = null;
    this.gardenBlocked = false;
    this.gardenMode = true;
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] index restore 3d garden home');
  }

  /** 从花园打开子页：先卸载 Component3D，再把目标页压入 Navigation。 */
  private openRoute(route: string): void {
    this.gardenBlocked = false;
    this.pendingGrow = null;
    this.gardenMode = false;
    this.nav.replaceToRoot();
    this.nav.push(route);
    hilog.info(DOMAIN, TAG, '[GOD] index open route from garden: %{public}s', route);
  }

  /** 打开种花页；dayKey 非空时用于补种/改备注。 */
  private openPlant(dayKey: string): void {
    this.plantTargetDay = dayKey;
    this.gardenMonth = '';
    this.openRoute(RouteName.PLANT);
  }

  /** 种花成功后回到 3D 主页并播放生长。 */
  private enterGarden(request: GrowRequest): void {
    this.nav.replaceToRoot();
    this.pendingGrow = request;
    this.plantTargetDay = '';
    const todayMonth: string = monthOf(toDayKey(new Date()));
    const targetMonth: string = monthOf(request.dayKey);
    this.gardenMonth = targetMonth === todayMonth ? '' : targetMonth;
    this.gardenBlocked = false;
    this.gardenMode = true;
    hilog.info(DOMAIN, TAG, '[GOD] index garden mode on day=%{public}s mode=%{public}s',
      request.dayKey, request.mode);
  }

  // ---------------------------------------------------------------- 重置（数据清除）

  onShellReset(): void {
    if (this.resetTick <= 0 || this.resetTick === this.lastResetTick) {
      return;
    }
    this.lastResetTick = this.resetTick;
    hilog.info(DOMAIN, TAG, '[GOD] index shell reset tick=%{public}d', this.resetTick);
    ShellRuntime.bootstrapped = false;
    this.nav.replaceToRoot();
    this.gardenMode = true;
    this.gardenMonth = '';
    this.gardenBlocked = false;
    this.pendingGrow = null;
    this.onboardingIndex = 0;
    this.clearLaunchTarget();
    this.phase = ShellPhase.SPLASH;
    this.splashStarted = false;
    this.startSplash();
  }

  // ---------------------------------------------------------------- 返回键

  /**
   * 开屏吞掉 → 引导回上一页 → 3D 主页：先关弹窗/阻断生长，否则交系统处理。
   * 子页（图鉴/设置/种花）由各自 NavDestination.onBackPressed 负责出栈。
   */
  onBackPress(): boolean {
    if (this.phase === ShellPhase.SPLASH) {
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] back ignored during splash');
      return true;
    }
    if (this.phase === ShellPhase.ONBOARDING) {
      if (this.onboardingIndex > 0) {
        this.onboardingIndex -= 1;
        hilog.info(DOMAIN, TAG, '[GOD] onboarding back index=%{public}d', this.onboardingIndex);
      } else {
        hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] onboarding back at first page, consumed');
      }
      return true;
    }
    if (this.gardenMode) {
      if (this.gardenBlocked) {
        hilog.warn(DOMAIN, TAG, '%{public}s', '[GOD] back blocked during garden grow');
        return true;
      }
      if (DialogManager.getInstance().isOpen()) {
        DialogManager.getInstance().dismissTop('返回键');
        return true;
      }
      // 3D 主页无「返回」目标，交系统（退出/回桌面）。
      return false;
    }
    return false;
  }

  // ---------------------------------------------------------------- 路由

  @Builder
  routeMap(name: string) {
    if (name === RouteName.PLANT) {
      PlantPage({
        targetDayKey: this.plantTargetDay,
        onGrowRequest: (request: GrowRequest): void => {
          this.enterGarden(request);
        }
      })
    } else if (name === RouteName.CATALOG) {
      CatalogPage()
    } else if (name === RouteName.ARCHIVE) {
      ArchivePage({
        initialMonth: this.gardenMonth,
        onOpenShare: (month: string): void => {
          this.gardenMonth = month;
          this.openRoute(RouteName.SHARE);
        },
        onOpenReview: (month: string): void => {
          this.reviewScope = month;
          this.reviewKind = 'month';
          this.openRoute(RouteName.REVIEW);
        }
      })
    } else if (name === RouteName.REVIEW) {
      ReviewPage({
        initialScope: this.reviewScope,
        kind: this.reviewKind,
        onOpenSettings: (): void => {
          this.openRoute(RouteName.SETTINGS);
        },
        onOpenShare: (month: string): void => {
          this.gardenMonth = month;
          this.openRoute(RouteName.SHARE);
        },
        onOpenList: (): void => {
          this.openRoute(RouteName.REVIEW_LIST);
        }
      })
    } else if (name === RouteName.REVIEW_LIST) {
      ReviewListPage({
        onOpenReview: (scope: string, kind: string): void => {
          this.reviewScope = scope;
          this.reviewKind = kind;
          this.openRoute(RouteName.REVIEW);
        }
      })
    } else if (name === RouteName.SHARE) {
      SharePage({ initialMonth: this.gardenMonth })
    } else if (name === RouteName.SETTINGS) {
      SettingsPage()
    } else if (name === RouteName.YEAR) {
      YearViewPage({
        initialMonth: this.gardenMonth,
        onPickMonth: (month: string): void => {
          const currentMonth: string = monthOf(toDayKey(new Date()));
          this.gardenMonth = month === currentMonth ? '' : month;
          hilog.info(DOMAIN, TAG, '[GOD] index garden month picked=%{public}s', month);
        },
        onOpenArchive: (month: string): void => {
          this.gardenMonth = month;
          this.openRoute(RouteName.ARCHIVE);
        },
        onOpenReview: (year: string): void => {
          this.reviewScope = year;
          this.reviewKind = 'year';
          this.openRoute(RouteName.REVIEW);
        }
      })
    } else if (PROBE_ENABLED && name === ROUTE_PROBE_3D) {
      Probe3D()
    } else if (PROBE_ENABLED && name === ROUTE_PROBE_M1) {
      ProbeM1()
    } else if (PROBE_ENABLED && name === ROUTE_PROBE_UI) {
      ProbeUI()
    }
  }

  /** Navigation 的根占位：子页出栈瞬间即被 3D 主页替换，不承载实际内容。 */
  @Builder
  navRootStub() {
    Stack() {
      Text('')
        .width('100%')
        .height('100%')
        .backgroundColor(ThemeColor.BG_ROOT)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeColor.BG_ROOT)
  }

  build() {
    Stack() {
      if (this.phase === ShellPhase.SPLASH) {
        SplashView()
      } else if (this.phase === ShellPhase.ONBOARDING) {
        OnboardingView({
          index: this.onboardingIndex,
          onBack: (): void => {
            if (this.onboardingIndex > 0) {
              this.onboardingIndex -= 1;
            }
          },
          onNext: (): void => {
            if (this.onboardingIndex < ONBOARDING_LAST_INDEX) {
              this.onboardingIndex += 1;
            }
          },
          onDone: (): void => {
            this.leaveOnboarding();
          }
        })
      } else if (this.gardenMode) {
        GardenPage({
          growRequest: this.pendingGrow,
          initialMonth: this.gardenMonth,
          onBlockedChange: (blocked: boolean): void => {
            this.gardenBlocked = blocked;
          },
          onPlantRequest: (): void => {
            this.openPlant('');
          },
          onPlantDayRequest: (dayKey: string): void => {
            this.openPlant(dayKey);
          },
          onSettings: (): void => {
            this.openRoute(RouteName.SETTINGS);
          },
          onCatalog: (): void => {
            this.openRoute(RouteName.CATALOG);
          },
          onOpenArchive: (): void => {
            this.openRoute(RouteName.ARCHIVE);
          },
          onOpenYearView: (): void => {
            this.openRoute(RouteName.YEAR);
          },
          onMonthChange: (month: string): void => {
            this.gardenMonth = month;
          }
        })
      } else {
        Navigation(this.nav.pathStack) {
          this.navRootStub()
        }
        .navDestination(this.routeMap)
        .mode(NavigationMode.Stack)
        .hideTitleBar(true)
        .width('100%')
        .height('100%')
        .backgroundColor(ThemeColor.BG_ROOT)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeColor.BG_ROOT)
  }
}
