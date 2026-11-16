import { hilog } from '@kit.PerformanceAnalysisKit';
import { ComponentContent, LevelOrder, UIContext, promptAction } from '@kit.ArkUI';
import { ThemeColor, ThemeDuration, ThemeFont, ThemeRadius, ThemeSpace } from './Theme';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';

/** 重复打开拦截窗口，与 NavigationController 的入栈窗口保持一致。 */
const OPEN_GUARD_MS: number = ThemeDuration.PUSH_GUARD_MS;
/** 内容退场短于遮罩退场，保证视觉与日志都是“内容 → 遮罩”。 */
const CONTENT_CLOSE_MS: number = ThemeDuration.DIALOG_CONTENT_MS;
const MASK_CLOSE_MS: number = ThemeDuration.DIALOG_MASK_MS;
const CLOSE_FALLBACK_MS: number = MASK_CLOSE_MS + 400;
/** 首次 closeCustomDialog 失败后的重试间隔，仍早于超时兜底。 */
const CLOSE_RETRY_MS: number = 120;
const BASE_LEVEL: number = 100;
const MASK_COLOR: string = ThemeColor.MASK;

/** 每次打开构建独立对象，避免并发多层的弹窗共享同一 TransitionEffect 实例。 */
function contentTransition(): TransitionEffect {
  return TransitionEffect.OPACITY
    .combine(TransitionEffect.scale({ x: 0.94, y: 0.94 }))
    .animation({ duration: CONTENT_CLOSE_MS, curve: Curve.EaseInOut });
}

function maskTransition(): TransitionEffect {
  return TransitionEffect.OPACITY
    .animation({ duration: MASK_CLOSE_MS, curve: Curve.EaseInOut });
}

/**
 * 单次弹窗的静态配置。调用方只描述内容与策略，不接触 ArkUI 弹窗 API。
 */
export class DialogOptions {
  key: string = '';
  title: string = '提示';
  message: string = '';
  primaryText: string = '确定';
  secondaryText: string = '取消';
  hasSecondary: boolean = true;
  dismissOnMask: boolean = true;
  allowNested: boolean = false;
}

/**
 * 传给 ComponentContent 的渲染数据；回调由 DialogManager 注入。
 */
export class DialogSpec {
  id: number = 0;
  level: number = 1;
  title: string = '提示';
  message: string = '';
  primaryText: string = '确定';
  secondaryText: string = '取消';
  hasSecondary: boolean = true;
  allowNested: boolean = false;
  dismissOnMask: boolean = true;
  onPrimary: () => void = () => {
  };
  onSecondary: () => void = () => {
  };
  onNested: () => void = () => {
  };
}

/**
 * 探针 HUD 使用的不可变快照：每次变更重建对象，保证 @State 赋值触发刷新。
 */
export class DialogState {
  depth: number = 0;
  topTitle: string = '—';
  opened: number = 0;
  closed: number = 0;
  maskDismissed: number = 0;
  maskBlocked: number = 0;
  backClosed: number = 0;
  ignored: number = 0;
  errors: number = 0;
  lastEvent: string = '无';
}

class DialogEntry {
  readonly id: number;
  readonly level: number;
  readonly options: DialogOptions;
  content: ComponentContent<DialogSpec> | null = null;
  closing: boolean = false;
  closeRetries: number = 0;

  constructor(id: number, level: number, options: DialogOptions) {
    this.id = id;
    this.level = level;
    this.options = options;
  }
}

@Component
struct DialogPanel {
  spec: DialogSpec = new DialogSpec();

  build() {
    Column({ space: ThemeSpace.XL }) {
      Row({ space: ThemeSpace.LG }) {
        Text(this.spec.title)
          .fontSize(ThemeFont.HEADLINE)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.TEXT_PRIMARY)
          .layoutWeight(1)
        Text(`L${this.spec.level}`)
          .fontSize(ThemeFont.MICRO)
          .fontColor(ThemeColor.ACCENT)
          .padding({ left: ThemeSpace.MD, right: ThemeSpace.MD, top: ThemeSpace.XS, bottom: ThemeSpace.XS })
          .border({ width: 1, color: ThemeColor.BORDER_ACCENT })
          .borderRadius(ThemeRadius.SM)
      }
      .width('100%')

      Text(this.spec.message)
        .fontSize(ThemeFont.LABEL)
        .fontColor(ThemeColor.TEXT_SECONDARY)
        .width('100%')
        .lineHeight(19)

      Text(this.spec.dismissOnMask ? 'dismissOnMask = true · 点击遮罩关闭' :
        'dismissOnMask = false · 点击遮罩被拦截')
        .fontSize(ThemeFont.MICRO)
        .fontColor(this.spec.dismissOnMask ? ThemeColor.SUCCESS : ThemeColor.DANGER)
        .width('100%')

      Text('同一时刻仅最上层可交互；关闭顺序＝内容 → 遮罩')
        .fontSize(ThemeFont.MICRO)
        .fontColor(ThemeColor.TEXT_FAINT)
        .width('100%')

      Row({ space: ThemeSpace.LG }) {
        if (this.spec.hasSecondary) {
          Button(this.spec.secondaryText)
            .height(36)
            .fontSize(ThemeFont.LABEL)
            .backgroundColor(ThemeColor.BG_CONTROL)
            .fontColor(ThemeColor.TEXT_PRIMARY)
            .layoutWeight(1)
            .onClick(() => {
              this.spec.onSecondary();
            })
        }
        if (this.spec.allowNested) {
          Button('叠加')
            .height(36)
            .fontSize(ThemeFont.LABEL)
            .backgroundColor(ThemeColor.BG_ACCENT_SOFT)
            .fontColor(ThemeColor.ACCENT)
            .layoutWeight(1)
            .onClick(() => {
              this.spec.onNested();
            })
        }
        Button(this.spec.primaryText)
          .height(36)
          .fontSize(ThemeFont.LABEL)
          .backgroundColor(ThemeColor.PRIMARY)
          .fontColor(ThemeColor.TEXT_ON_PRIMARY)
          .layoutWeight(1)
          .onClick(() => {
            this.spec.onPrimary();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(ThemeSpace.SECTION)
    .backgroundColor(ThemeColor.BG_RAISED)
    .borderRadius(ThemeRadius.LG)
    .border({ width: 1, color: ThemeColor.BORDER })
  }
}

@Builder
function buildDialogPanel(spec: DialogSpec) {
  DialogPanel({ spec: spec })
}

const DIALOG_BUILDER: WrappedBuilder<[DialogSpec]> = wrapBuilder(buildDialogPanel);

/**
 * 唯一弹窗入口：负责层级、模态遮罩、返回键与关闭顺序。
 *
 * 实现选择：UIContext.getPromptAction().openCustomDialog(ComponentContent, BaseDialogOptions)。
 * 理由（本机 SDK API 26 实测签名）：
 * 1. 不依赖页面里的 CustomDialogController，单例可在 core 层集中管理；
 * 2. isModal + maskColor 提供唯一遮罩，levelOrder 保证多弹窗层级；
 * 3. onWillDismiss 同时拿到返回键(PRESS_BACK)与遮罩(TOUCH_OUTSIDE)原因，
 *    可以执行 dismissOnMask 策略并记录顺序；
 * 4. dialogTransition(140ms) < maskTransition(240ms)，内容先退场再撤遮罩。
 */
export class DialogManager {
  private static sharedInstance: DialogManager | null = null;
  private uiContext: UIContext | null = null;
  private entries: DialogEntry[] = [];
  private nextId: number = 1;
  private lastOpenKey: string = '';
  private lastOpenAtMs: number = 0;
  private stateListener: ((state: DialogState) => void) | null = null;
  private counters: DialogState = new DialogState();
  private closeAllPending: boolean = false;
  private detachPending: boolean = false;

  static getInstance(): DialogManager {
    if (DialogManager.sharedInstance === null) {
      DialogManager.sharedInstance = new DialogManager();
    }
    return DialogManager.sharedInstance;
  }

  attach(uiContext: UIContext): void {
    this.uiContext = uiContext;
    this.detachPending = false;
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] dialog manager attached');
    this.emit();
  }

  detach(): void {
    if (this.entries.length > 0) {
      // 还有内容未退场：先保留 UIContext 让关闭流程/重试能继续，全部清空后再解绑。
      this.detachPending = true;
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] dialog manager detach deferred');
      return;
    }
    this.uiContext = null;
    this.detachPending = false;
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] dialog manager detached');
  }

  setStateListener(listener: ((state: DialogState) => void) | null): void {
    this.stateListener = listener;
    this.emit();
  }

  isOpen(): boolean {
    return this.entries.length > 0;
  }

  depth(): number {
    return this.entries.length;
  }

  /**
   * 打开一层弹窗。返回 false 表示被未注册 UIContext 或重复点击窗口拦下。
   */
  show(options: DialogOptions): boolean {
    const ctx: UIContext | null = this.uiContext;
    if (ctx === null) {
      hilog.warn(DOMAIN, TAG, '%{public}s', '[GOD] dialog open ignored: ui context missing');
      this.pushEvent('未注册 UIContext');
      return false;
    }
    const nowMs: number = Date.now();
    if (options.key.length > 0 && options.key === this.lastOpenKey &&
      nowMs - this.lastOpenAtMs < OPEN_GUARD_MS) {
      this.counters.ignored += 1;
      hilog.warn(DOMAIN, TAG, '[GOD] dialog open ignored, duplicate key: %{public}s', options.key);
      this.pushEvent(`忽略重复打开（${options.key}）`);
      return false;
    }
    this.lastOpenKey = options.key;
    this.lastOpenAtMs = nowMs;

    const level: number = this.entries.length + 1;
    const entry: DialogEntry = new DialogEntry(this.nextId, level, options);
    this.nextId += 1;

    const spec: DialogSpec = new DialogSpec();
    spec.id = entry.id;
    spec.level = level;
    spec.title = options.title;
    spec.message = options.message;
    spec.primaryText = options.primaryText;
    spec.secondaryText = options.secondaryText;
    spec.hasSecondary = options.hasSecondary;
    spec.allowNested = options.allowNested;
    spec.dismissOnMask = options.dismissOnMask;
    spec.onPrimary = (): void => {
      this.requestClose(entry.id, '确认');
    };
    spec.onSecondary = (): void => {
      this.requestClose(entry.id, '取消');
    };
    spec.onNested = (): void => {
      this.showNested(entry);
    };

    const dialogOptions: promptAction.BaseDialogOptions = {
      isModal: true,
      // 遮罩点击始终上报，由 onWillDismiss 按 dismissOnMask 决定是否放行。
      autoCancel: true,
      maskColor: MASK_COLOR,
      levelOrder: LevelOrder.clamp(BASE_LEVEL + level),
      dialogTransition: contentTransition(),
      maskTransition: maskTransition(),
      onWillDismiss: (action: DismissDialogAction): void => {
        this.onInterceptDismiss(entry, action);
      },
      onDidDisappear: (): void => {
        this.finishEntry(entry, '消失回调');
      }
    };

    const content: ComponentContent<DialogSpec> =
      new ComponentContent<DialogSpec>(ctx, DIALOG_BUILDER, spec);
    entry.content = content;
    this.entries.push(entry);
    hilog.info(DOMAIN, TAG, '[GOD] dialog open id=%{public}d level=%{public}d mask=%{public}d',
      entry.id, entry.level, options.dismissOnMask ? 1 : 0);
    this.pushEvent(`打开 L${level}（${options.title}）`);

    ctx.getPromptAction().openCustomDialog(content, dialogOptions).then(() => {
      // 只在系统确认显示后计 opened；失败分支只计 errors。
      this.counters.opened += 1;
      hilog.info(DOMAIN, TAG, '[GOD] dialog shown id=%{public}d level=%{public}d', entry.id, entry.level);
      this.pushEvent(`已显示 L${entry.level}`);
    }).catch((err: Error) => {
      this.counters.errors += 1;
      hilog.error(DOMAIN, TAG, '[GOD] dialog open failed id=%{public}d: %{public}s', entry.id, err.message);
      this.pushEvent(`打开失败：${err.message}`);
      this.finishEntry(entry, '打开失败', false);
    });
    return true;
  }

  dismissTop(reason: string): void {
    const top: DialogEntry | null = this.topEntry();
    if (top === null) {
      this.pushEvent('无弹窗可关闭');
      return;
    }
    this.requestClose(top.id, reason);
  }

  dismissAll(): void {
    this.closeAllPending = true;
    this.closeNextForDismissAll();
  }

  private closeNextForDismissAll(): void {
    const top: DialogEntry | null = this.topEntry();
    if (top === null) {
      this.closeAllPending = false;
      return;
    }
    if (top.closing) {
      return;
    }
    this.requestClose(top.id, '全部关闭');
  }

  private showNested(parent: DialogEntry): void {
    if (!this.isTop(parent.id)) {
      this.counters.ignored += 1;
      this.pushEvent('仅最上层可叠加');
      return;
    }
    const options: DialogOptions = new DialogOptions();
    options.key = `nested-${parent.id}`;
    options.title = `叠加弹窗 L${parent.level + 1}`;
    options.message = '第二层弹窗：下层弹窗与其遮罩均不可交互，只有本层可操作。';
    options.dismissOnMask = true;
    options.primaryText = '关闭本层';
    options.hasSecondary = false;
    options.allowNested = false;
    this.show(options);
  }

  private onInterceptDismiss(entry: DialogEntry, action: DismissDialogAction): void {
    if (entry.closing) {
      // 关闭动画期间再次触发返回/遮罩：不重复计数，交给系统完成当前退场。
      return;
    }
    const reason: DismissReason = action.reason;
    if (reason === DismissReason.TOUCH_OUTSIDE) {
      if (!entry.options.dismissOnMask) {
        this.counters.maskBlocked += 1;
        hilog.info(DOMAIN, TAG, '[GOD] dialog mask blocked id=%{public}d level=%{public}d',
          entry.id, entry.level);
        this.pushEvent(`L${entry.level} 遮罩点击被拦截`);
        return;
      }
      entry.closing = true;
      this.counters.maskDismissed += 1;
      hilog.info(DOMAIN, TAG, '[GOD] dialog mask dismiss id=%{public}d level=%{public}d',
        entry.id, entry.level);
      this.pushEvent(`L${entry.level} 遮罩关闭（内容 → 遮罩）`);
      action.dismiss();
      this.scheduleFallback(entry, '遮罩·超时兜底');
      return;
    }
    if (reason === DismissReason.PRESS_BACK) {
      entry.closing = true;
      this.counters.backClosed += 1;
      hilog.info(DOMAIN, TAG, '[GOD] dialog back dismiss id=%{public}d level=%{public}d',
        entry.id, entry.level);
      this.pushEvent(`L${entry.level} 返回键关闭（内容 → 遮罩）`);
      action.dismiss();
      this.scheduleFallback(entry, '返回键·超时兜底');
      return;
    }
    entry.closing = true;
    this.pushEvent(`L${entry.level} 系统关闭`);
    action.dismiss();
    this.scheduleFallback(entry, '系统·超时兜底');
  }

  private requestClose(id: number, reason: string): void {
    const top: DialogEntry | null = this.topEntry();
    if (top === null || top.id !== id) {
      this.counters.ignored += 1;
      hilog.warn(DOMAIN, TAG, '[GOD] dialog close ignored, not top-most id=%{public}d', id);
      this.pushEvent('非最上层关闭被忽略');
      return;
    }
    if (top.closing) {
      return;
    }
    top.closing = true;
    if (reason === '遮罩') {
      this.counters.maskDismissed += 1;
    }
    if (reason === '返回键') {
      this.counters.backClosed += 1;
    }
    hilog.info(DOMAIN, TAG, '[GOD] dialog close start content id=%{public}d reason=%{public}s',
      top.id, reason);
    this.pushEvent(`关闭内容 L${top.level}（${reason}）`);

    const ctx: UIContext | null = this.uiContext;
    const content: ComponentContent<DialogSpec> | null = top.content;
    if (ctx === null || content === null) {
      this.finishEntry(top, reason);
      return;
    }
    this.closeContent(top, reason, content, ctx);

    // 系统若未回调 onDidDisappear（例如页面被销毁），兜底移除，避免栈卡死。
    this.scheduleFallback(top, `${reason}·超时兜底`);
  }

  /** 关闭失败时保留 ComponentContent 并重试一次，避免内容已 dispose 而遮罩仍在。 */
  private closeContent(entry: DialogEntry, reason: string, content: ComponentContent<DialogSpec>,
    ctx: UIContext): void {
    ctx.getPromptAction().closeCustomDialog(content).then(() => {
      hilog.info(DOMAIN, TAG, '[GOD] dialog content away id=%{public}d, removing mask', entry.id);
      this.pushEvent(`内容已退场 L${entry.level}，撤遮罩`);
    }).catch((err: Error) => {
      this.counters.errors += 1;
      hilog.warn(DOMAIN, TAG, '[GOD] dialog close failed id=%{public}d retry=%{public}d: %{public}s',
        entry.id, entry.closeRetries, err.message);
      if (entry.closeRetries < 1 && this.entries.indexOf(entry) >= 0) {
        entry.closeRetries += 1;
        this.pushEvent(`关闭失败 L${entry.level}（${reason}），重试`);
        setTimeout(() => {
          if (this.entries.indexOf(entry) < 0) {
            return;
          }
          const retryContent: ComponentContent<DialogSpec> | null = entry.content;
          if (retryContent !== null && !retryContent.isDisposed()) {
            this.closeContent(entry, reason, retryContent, ctx);
          }
        }, CLOSE_RETRY_MS);
        return;
      }
      this.pushEvent(`关闭兜底 L${entry.level}`);
      this.finishEntry(entry, `${reason}·兜底`);
    });
  }

  private scheduleFallback(entry: DialogEntry, label: string): void {
    setTimeout(() => {
      this.finishEntry(entry, label);
    }, CLOSE_FALLBACK_MS);
  }

  private finishEntry(entry: DialogEntry, via: string, countClosed: boolean = true): void {
    const index: number = this.entries.findIndex((item: DialogEntry) => item.id === entry.id);
    if (index < 0) {
      return;
    }
    this.entries.splice(index, 1);
    const content: ComponentContent<DialogSpec> | null = entry.content;
    entry.content = null;
    if (content !== null && !content.isDisposed()) {
      content.dispose();
    }
    if (countClosed) {
      this.counters.closed += 1;
    }
    hilog.info(DOMAIN, TAG,
      '[GOD] dialog closed id=%{public}d level=%{public}d via=%{public}s depth=%{public}d',
      entry.id, entry.level, via, this.entries.length);
    this.pushEvent(`关闭完成 L${entry.level}（${via}）`);
    if (this.closeAllPending) {
      this.closeNextForDismissAll();
    }
    if (this.detachPending && this.entries.length === 0) {
      this.detachPending = false;
      this.uiContext = null;
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] dialog manager detached after close');
    }
  }

  private isTop(id: number): boolean {
    const top: DialogEntry | null = this.topEntry();
    return top !== null && top.id === id;
  }

  private topEntry(): DialogEntry | null {
    if (this.entries.length === 0) {
      return null;
    }
    return this.entries[this.entries.length - 1];
  }

  /** 供页面在重新可见时主动拉取一次状态，避免监听注册顺序造成 HUD 冻结。 */
  snapshot(): DialogState {
    const top: DialogEntry | null = this.topEntry();
    const snapshot: DialogState = new DialogState();
    snapshot.depth = this.entries.length;
    snapshot.topTitle = top === null ? '—' : `L${top.level} ${top.options.title}`;
    snapshot.opened = this.counters.opened;
    snapshot.closed = this.counters.closed;
    snapshot.maskDismissed = this.counters.maskDismissed;
    snapshot.maskBlocked = this.counters.maskBlocked;
    snapshot.backClosed = this.counters.backClosed;
    snapshot.ignored = this.counters.ignored;
    snapshot.errors = this.counters.errors;
    snapshot.lastEvent = this.counters.lastEvent;
    return snapshot;
  }

  private pushEvent(text: string): void {
    this.counters.lastEvent = text;
    this.emit();
  }

  private emit(): void {
    const listener: ((state: DialogState) => void) | null = this.stateListener;
    if (listener === null) {
      return;
    }
    listener(this.snapshot());
  }
}
