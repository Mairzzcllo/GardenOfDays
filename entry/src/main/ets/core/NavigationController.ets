import { hilog } from '@kit.PerformanceAnalysisKit';
import { RouteName } from './RouteTable';
import { ThemeDuration } from './Theme';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';
const DUPLICATE_PUSH_WINDOW_MS: number = ThemeDuration.PUSH_GUARD_MS;

export const ROUTE_PROBE_3D: string = RouteName.PROBE_3D;
export const ROUTE_PROBE_UI: string = RouteName.PROBE_UI;
export const ROUTE_PROBE_M1: string = RouteName.PROBE_M1;
export const ROUTE_PLANT: string = RouteName.PLANT;
export const ROUTE_CATALOG: string = RouteName.CATALOG;
export const ROUTE_SETTINGS: string = RouteName.SETTINGS;

/**
 * 单窗口导航唯一入口：持有 NavPathStack，页面不得直接 router 跳转或重建根页面。
 */
export class NavigationController {
  private static sharedInstance: NavigationController | null = null;
  private readonly stack: NavPathStack = new NavPathStack();
  private lastPushName: string = '';
  private lastPushAtMs: number = 0;
  /** 出栈到根（depth=0）时回调外壳：用于把根页切回 3D 花园主页。 */
  private atRootHandler: (() => void) | null = null;

  static getInstance(): NavigationController {
    if (NavigationController.sharedInstance === null) {
      NavigationController.sharedInstance = new NavigationController();
    }
    return NavigationController.sharedInstance;
  }

  setOnRoot(handler: (() => void) | null): void {
    this.atRootHandler = handler;
  }

  get pathStack(): NavPathStack {
    return this.stack;
  }

  push(name: string, param?: object): void {
    const nowMs: number = Date.now();
    // 转场期间阻断重复点击：同名页面在短窗口内只入栈一次。
    if (name === this.lastPushName && nowMs - this.lastPushAtMs < DUPLICATE_PUSH_WINDOW_MS) {
      hilog.warn(DOMAIN, TAG, '[GOD] nav push ignored, duplicate route: %{public}s', name);
      return;
    }
    this.lastPushName = name;
    this.lastPushAtMs = nowMs;
    if (param === undefined) {
      this.stack.pushPathByName(name, null);
    } else {
      this.stack.pushPathByName(name, param);
    }
    hilog.info(DOMAIN, TAG, '[GOD] nav push %{public}s depth=%{public}d', name, this.stack.size());
  }

  pop(): void {
    if (this.stack.size() <= 0) {
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] nav pop ignored, already at root');
      return;
    }
    this.stack.pop();
    this.lastPushName = '';
    hilog.info(DOMAIN, TAG, '[GOD] nav pop depth=%{public}d', this.stack.size());
    if (this.stack.size() === 0 && this.atRootHandler !== null) {
      this.atRootHandler();
    }
  }

  replaceToRoot(): void {
    this.stack.clear();
    this.lastPushName = '';
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] nav reset to root');
  }

  depth(): number {
    return this.stack.size();
  }

  pathNames(): string[] {
    return this.stack.getAllPathName();
  }
}
