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
const CALLBACK_NONE: string = '';
const CALLBACK_CONFIRM: string = 'confirm';
const CALLBACK_CANCEL: string = 'cancel';
const DEFAULT_CONTEXT_TOKEN: string = 'default';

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
  /** 主按钮：弹窗完全关闭（已出栈且内容 dispose）后回调一次。 */
  onConfirm: (() => void) | null = null;
  /** 副按钮 / 返回键 / 遮罩：弹窗完全关闭后回调一次。 */
  onCancel: (() => void) | null = null;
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
  /** 打开该层时的 UIContext：关闭/重试始终用它，页面 detach 后仍能完成退场。 */
  uiContext: UIContext | null = null;
  closing: boolean = false;
  closeRetries: number = 0;
  /** 关闭完成后待执行的回调类型；空串表示不回调（打开失败 / 全部关闭 / 解绑）。 */
  pendingCallback: string = CALLBACK_NONE;

  constructor(id: number, level: number, options: DialogOptions) {
    this.id = id;
    this.level = level;
    this.options = options;
  }
}

/** token → UIContext 栈项；重复 attach 同 token 只保留栈顶一份。 */
class AttachedContext {
  readonly token: string;
  readonly uiContext: UIContext;

  constructor(token: string, uiContext: UIContext) {
    this.token = token;
    this.uiContext = uiContext;
  }
}

@Component
struct DialogPanel {
  spec: DialogSpec = new DialogSpec();

  build() {
    Column({ space: ThemeSpace.XL }) {
      Text(this.spec.title)
        .fontSize(ThemeFont.HEADLINE)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeColor.TEXT_PRIMARY)
        .width('100%')

      Text(this.spec.message)
        .fontSize(ThemeFont.LABEL)
        .fontColor(ThemeColor.TEXT_SECONDARY)
        .width('100%')
        .lineHeight(19)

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
  private attached: AttachedContext[] = [];
  private entries: DialogEntry[] = [];
  private nextId: number = 1;
  private lastOpenKey: string = '';
  private lastOpenAtMs: number = 0;
  private stateListener: ((state: DialogState) => void) | null = null;
  private counters: DialogState = new DialogState();
  /** 只关闭 dismissAll 调用时已存在的层；之后新开的弹窗不受影响。 */
  private dismissAllPending: Map<number, boolean> = new Map<number, boolean>();

  static getInstance(): DialogManager {
    if (DialogManager.sharedInstance === null) {
      DialogManager.sharedInstance = new DialogManager();
    }
    return DialogManager.sharedInstance;
  }

  attach(uiContext: UIContext, token: string = DEFAULT_CONTEXT_TOKEN): void {
    this.dropToken(token);
    this.attached.push(new AttachedContext(token, uiContext));
    hilog.info(DOMAIN, TAG, '[GOD] dialog manager attached token=%{public}s depth=%{public}d',
      token, this.attached.length);
    this.emit();
  }

  detach(token: string = DEFAULT_CONTEXT_TOKEN): void {
    const index: number = this.indexOfToken(token);
    if (index < 0) {
      hilog.warn(DOMAIN, TAG, '[GOD] dialog detach ignored, unknown token: %{public}s', token);
      return;
    }
    this.attached.splice(index, 1);
    hilog.info(DOMAIN, TAG, '[GOD] dialog manager detached token=%{public}s depth=%{public}d',
      token, this.attached.length);
    // 所有页面解绑后不得留下无主弹窗：静默关闭（不触发 onConfirm/onCancel）。
    if (this.attached.length === 0 && this.entries.length > 0) {
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] dialog manager closing orphans after detach');
      this.dismissAll();
    }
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
    const ctx: UIContext | null = this.activeContext();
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
      this.requestClose(entry.id, '确认', CALLBACK_CONFIRM);
    };
    spec.onSecondary = (): void => {
      this.requestClose(entry.id, '取消', CALLBACK_CANCEL);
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
    entry.uiContext = ctx;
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
    // 外部以“返回键/遮罩”关闭时按取消语义回调；其余主动关闭不触发用户回调。
    const callback: string = reason === '返回键' || reason === '遮罩' ? CALLBACK_CANCEL : CALLBACK_NONE;
    this.requestClose(top.id, reason, callback);
  }

  dismissAll(): void {
    this.dismissAllPending = new Map<number, boolean>();
    for (const entry of this.entries) {
      this.dismissAllPending.set(entry.id, true);
    }
    this.closeNextForDismissAll();
  }

  private closeNextForDismissAll(): void {
    for (let i = this.entries.length - 1; i >= 0; i -= 1) {
      const entry: DialogEntry = this.entries[i];
      if (this.dismissAllPending.get(entry.id) !== true) {
        continue;
      }
      if (entry.closing) {
        return;
      }
      this.requestClose(entry.id, '全部关闭');
      return;
    }
    // 待关闭项已全部出栈（或从未能成为最上层）：清空队列。
    this.dismissAllPending.clear();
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
      entry.pendingCallback = CALLBACK_CANCEL;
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
      entry.pendingCallback = CALLBACK_CANCEL;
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

  private requestClose(id: number, reason: string, callback: string = CALLBACK_NONE): void {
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
    top.pendingCallback = callback;
    if (reason === '遮罩') {
      this.counters.maskDismissed += 1;
    }
    if (reason === '返回键') {
      this.counters.backClosed += 1;
    }
    hilog.info(DOMAIN, TAG, '[GOD] dialog close start content id=%{public}d reason=%{public}s',
      top.id, reason);
    this.pushEvent(`关闭内容 L${top.level}（${reason}）`);

    const ctx: UIContext | null = top.uiContext;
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
    entry.uiContext = null;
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
    // 回调在出栈 + dispose 之后执行：允许回调内安全打开下一层弹窗。
    this.invokeCallback(entry);
    this.dismissAllPending.delete(entry.id);
    if (this.dismissAllPending.size > 0) {
      this.closeNextForDismissAll();
    }
  }

  private invokeCallback(entry: DialogEntry): void {
    const kind: string = entry.pendingCallback;
    entry.pendingCallback = CALLBACK_NONE;
    if (kind === CALLBACK_NONE) {
      return;
    }
    const callback: (() => void) | null = kind === CALLBACK_CONFIRM ?
      entry.options.onConfirm : entry.options.onCancel;
    if (callback === null) {
      return;
    }
    try {
      callback();
    } catch (err) {
      // 回调异常只记日志，关闭与后续弹窗不受影响。
      hilog.error(DOMAIN, TAG, '[GOD] dialog callback failed id=%{public}d kind=%{public}s: %{public}s',
        entry.id, kind, (err as Error).message);
    }
  }

  private activeContext(): UIContext | null {
    if (this.attached.length === 0) {
      return null;
    }
    return this.attached[this.attached.length - 1].uiContext;
  }

  private indexOfToken(token: string): number {
    return this.attached.findIndex((item: AttachedContext) => item.token === token);
  }

  private dropToken(token: string): void {
    const index: number = this.indexOfToken(token);
    if (index >= 0) {
      this.attached.splice(index, 1);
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
