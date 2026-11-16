import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { KeyboardAvoidMode, window } from '@kit.ArkUI';
import { PROBE_ENABLED } from '../../core/BuildFlags';
import { NavigationController, ROUTE_PROBE_UI } from '../../core/NavigationController';
import { DialogManager, DialogOptions, DialogState } from '../../core/DialogManager';
import { VirtualList } from '../../components/VirtualList';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';

/** 转场 150–250ms 区间取值（NavDestination.customTransition）。 */
const TRANSITION_MS: number = 200;
const TRANSITION_HIDDEN_OPACITY: number = 0.72;
const TRANSITION_HIDDEN_SCALE: number = 0.98;
const INPUT_MAX_LENGTH: number = 20;

export class ProbeRouteParam {
  depth: number = 1;
}

function fmtVp(value: number): string {
  return value < 0 ? '未测量' : `${value.toFixed(1)} vp`;
}

/**
 * M0-A2 / G3 探针页：Navigation 页面栈、DialogManager、200 项 LazyForEach、
 * TextInput、安全区与转场全部可在一页内手动操作，不作产品页面。
 */
@Component
export struct ProbeUI {
  @State navDepth: number = 0;
  @State navNames: string = '—';
  @State routeDepth: number = 0;
  @State transitioning: boolean = false;
  @State pageOpacity: number = TRANSITION_HIDDEN_OPACITY;
  @State pageScale: number = TRANSITION_HIDDEN_SCALE;
  @State dialogState: DialogState = new DialogState();
  @State nextDismissOnMask: boolean = true;
  @State inputText: string = '';
  @State inputNote: string = '未提交';
  @State inputError: string = '';
  @State safeTop: number = -1;
  @State safeBottom: number = -1;
  @State safeGesture: number = -1;
  @State safeCutout: string = '未测量';
  @State safeSource: string = '未测量';
  @State manualSafe: boolean = false;

  private readonly nav: NavigationController = NavigationController.getInstance();
  private readonly dialog: DialogManager = DialogManager.getInstance();
  private keyboardModeBefore: KeyboardAvoidMode = KeyboardAvoidMode.OFFSET;

  aboutToAppear(): void {
    this.refreshNav();
    this.bindDialogManager();
    this.applyKeyboardMode();
    this.measureSafeArea();
  }

  aboutToDisappear(): void {
    this.dialog.setStateListener(null);
    // 弹窗不进入页面栈：页面销毁时统一关闭最上层及以下，避免遮罩残留。
    this.dialog.dismissAll();
    this.dialog.detach();
    this.restoreKeyboardMode();
  }

  private bindDialogManager(): void {
    this.dialog.attach(this.getUIContext());
    this.dialog.setStateListener((state: DialogState): void => {
      this.dialogState = state;
    });
    this.dialogState = this.dialog.snapshot();
  }

  private refreshNav(): void {
    this.navDepth = this.nav.depth();
    this.navNames = this.nav.pathNames().join(' > ');
    const count: number = this.nav.pathStack.getParamByName(ROUTE_PROBE_UI).length;
    if (count > 0) {
      // ArkTS 禁止 unknown 绑定；Object(...) 装箱后仍走 instanceof 安全判定，不做类型断言。
      const last: Object = Object(this.nav.pathStack.getParamByName(ROUTE_PROBE_UI)[count - 1]);
      if (last instanceof ProbeRouteParam) {
        this.routeDepth = last.depth;
      }
    }
  }

  private pushAgain(): void {
    if (this.transitioning) {
      hilog.warn(DOMAIN, TAG, '%{public}s', '[GOD] nav push blocked during transition');
      return;
    }
    const before: number = this.nav.depth();
    const param: ProbeRouteParam = new ProbeRouteParam();
    param.depth = this.routeDepth + 1;
    this.nav.push(ROUTE_PROBE_UI, param);
    // 入栈被 300ms 窗口拦下时 depth 不变，不能把按钮锁死。
    if (this.nav.depth() !== before) {
      this.transitioning = true;
    }
    this.refreshNav();
  }

  private popPage(): void {
    if (this.transitioning) {
      hilog.warn(DOMAIN, TAG, '%{public}s', '[GOD] nav pop blocked during transition');
      return;
    }
    const before: number = this.nav.depth();
    this.nav.pop();
    if (this.nav.depth() !== before) {
      this.transitioning = true;
    }
  }

  private applyKeyboardMode(): void {
    try {
      const ctx: UIContext = this.getUIContext();
      this.keyboardModeBefore = ctx.getKeyboardAvoidMode();
      // RESIZE：键盘弹出时压缩页面高度，配合 Scroll 让输入框始终可见。
      ctx.setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] keyboard avoid mode unavailable: %{public}s',
        (err as Error).message);
    }
  }

  private restoreKeyboardMode(): void {
    try {
      this.getUIContext().setKeyboardAvoidMode(this.keyboardModeBefore);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] keyboard avoid mode restore failed: %{public}s',
        (err as Error).message);
    }
  }

  private async measureSafeArea(): Promise<void> {
    try {
      const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const ui: UIContext = this.getUIContext();
      const win: window.Window = await window.getLastWindow(context);
      const system: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const navBar: window.AvoidArea =
        win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const gesture: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM_GESTURE);
      const cutout: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);
      this.safeTop = ui.px2vp(system.topRect.height);
      this.safeBottom = ui.px2vp(navBar.bottomRect.height);
      this.safeGesture = ui.px2vp(gesture.bottomRect.height);
      if (cutout.visible) {
        const left: number = ui.px2vp(cutout.leftRect.width);
        const top: number = ui.px2vp(cutout.topRect.height);
        const right: number = ui.px2vp(cutout.rightRect.width);
        this.safeCutout = `可见 left=${left.toFixed(1)}vp top=${top.toFixed(1)}vp right=${right.toFixed(1)}vp`;
      } else {
        this.safeCutout = '无（visible=false）';
      }
      this.safeSource = system.visible ? '系统栏可见（测量值已换算 vp）' : '系统栏隐藏';
      hilog.info(DOMAIN, TAG, '[GOD] safe area top=%{public}f bottom=%{public}f gesture=%{public}f',
        this.safeTop, this.safeBottom, this.safeGesture);
    } catch (err) {
      this.safeSource = `测量失败：${(err as Error).message}`;
      hilog.warn(DOMAIN, TAG, '[GOD] avoid area measure failed: %{public}s', (err as Error).message);
    }
  }

  private openDialogMaskCloseable(): void {
    const options: DialogOptions = new DialogOptions();
    options.key = 'probe-mask-on';
    options.title = '弹窗 A · 遮罩可关';
    options.message = '点击遮罩或返回键关闭。日志顺序：内容先退场（140ms），遮罩随后撤除（240ms）。';
    options.dismissOnMask = true;
    options.allowNested = true;
    this.dialog.show(options);
  }

  private openDialogMaskBlocked(): void {
    const options: DialogOptions = new DialogOptions();
    options.key = 'probe-mask-off';
    options.title = '弹窗 B · 遮罩拦截';
    options.message = 'dismissOnMask=false：点击遮罩不会关闭，只有按钮或返回键可关。';
    options.dismissOnMask = false;
    options.primaryText = '关闭本层';
    options.hasSecondary = false;
    this.dialog.show(options);
  }

  private submitInput(): void {
    if (this.inputText.trim().length === 0) {
      this.inputError = '空文本：请输入内容后再提交';
      this.inputNote = '未提交';
      hilog.warn(DOMAIN, TAG, '%{public}s', '[GOD] text input submit blocked: empty');
      return;
    }
    this.inputError = '';
    this.inputNote = `已提交：「${this.inputText}」（${this.inputText.length} 字）`;
    hilog.info(DOMAIN, TAG, '[GOD] text input submitted length=%{public}d', this.inputText.length);
  }

  private clearInput(): void {
    this.inputText = '';
    this.inputError = '';
    this.inputNote = '已清空';
  }

  @Builder
  sectionTitle(text: string) {
    Text(text)
      .fontSize(13)
      .fontWeight(FontWeight.Medium)
      .fontColor('#FFD27A')
      .width('100%')
      .margin({ top: 4 })
  }

  @Builder
  infoLine(text: string, color: string) {
    Text(text)
      .fontSize(11)
      .fontColor(color)
      .width('100%')
      .lineHeight(16)
  }

  @Builder
  panelButton(label: string, action: () => void, enabled: boolean) {
    Button(label)
      .height(34)
      .fontSize(11)
      .padding({ left: 8, right: 8 })
      .backgroundColor('#22314A')
      .fontColor(enabled ? '#E6F0FF' : '#5C6E88')
      .enabled(enabled)
      .layoutWeight(1)
      .onClick(action)
  }

  @Builder
  navSection() {
    Column({ space: 6 }) {
      this.sectionTitle('1 · Navigation 页面栈')
      this.infoLine(`当前深度 ${this.navDepth} · 入栈参数 depth=${this.routeDepth}`, '#B8CBE4')
      this.infoLine(`栈内容：${this.navNames}`, '#9FB6D4')
      this.infoLine(`转场 ${TRANSITION_MS}ms（customTransition）· 状态：` +
        `${this.transitioning ? '进行中（按钮已禁用）' : '空闲'}`, '#9FB6D4')
      Row({ space: 6 }) {
        this.panelButton('push ProbeUI(depth+1)', () => {
          this.pushAgain();
        }, !this.transitioning)
        this.panelButton('pop', () => {
          this.popPage();
        }, !this.transitioning)
      }
      .width('100%')
      this.infoLine('重复点击由 NavigationController 300ms 窗口阻断；返回键顺序：弹窗 → 页面 → 系统默认',
        '#7F94AE')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(10)
    .backgroundColor('#0E1726')
    .borderRadius(8)
  }

  @Builder
  dialogSection() {
    Column({ space: 6 }) {
      this.sectionTitle('2 · DialogManager 遮罩 / 层级 / 返回键')
      this.infoLine(`层级 ${this.dialogState.depth} · 顶层 ${this.dialogState.topTitle}`, '#B8CBE4')
      this.infoLine(`打开 ${this.dialogState.opened} · 关闭 ${this.dialogState.closed}` +
        ` · 遮罩关闭 ${this.dialogState.maskDismissed} · 遮罩拦截 ${this.dialogState.maskBlocked}`,
        '#9FB6D4')
      this.infoLine(`返回键关闭 ${this.dialogState.backClosed} · 忽略 ${this.dialogState.ignored}` +
        ` · 错误 ${this.dialogState.errors}`, '#9FB6D4')
      this.infoLine(`事件：${this.dialogState.lastEvent}`, '#A9E5C0')
      Row({ space: 6 }) {
        this.panelButton('弹窗A 遮罩可关', () => {
          this.openDialogMaskCloseable();
        }, true)
        this.panelButton('弹窗B 遮罩拦截', () => {
          this.openDialogMaskBlocked();
        }, true)
      }
      .width('100%')
      Row({ space: 8 }) {
        Text('下一弹窗 dismissOnMask')
          .fontSize(11)
          .fontColor('#9FB6D4')
          .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.nextDismissOnMask })
          .width(44)
          .height(24)
          .onChange((isOn: boolean) => {
            this.nextDismissOnMask = isOn;
          })
      }
      .width('100%')
      Row({ space: 6 }) {
        this.panelButton('按开关打开', () => {
          this.openDialogBySwitch();
        }, true)
        this.panelButton('叠加第二层', () => {
          const top: string = this.dialogState.topTitle;
          if (top === '—') {
            this.openDialogMaskCloseable();
          } else {
            this.dialog.show(this.buildNestedOptions());
          }
        }, true)
      }
      .width('100%')
      Row({ space: 6 }) {
        this.panelButton('关最上层', () => {
          this.dialog.dismissTop('面板按钮');
        }, this.dialogState.depth > 0)
        this.panelButton('全部关闭', () => {
          this.dialog.dismissAll();
        }, this.dialogState.depth > 0)
      }
      .width('100%')
      this.infoLine('同一时刻只有最上层可交互；底层页面与下层弹窗均被遮罩阻断', '#7F94AE')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(10)
    .backgroundColor('#0E1726')
    .borderRadius(8)
  }

  private openDialogBySwitch(): void {
    const options: DialogOptions = new DialogOptions();
    options.key = 'probe-switch';
    options.title = `弹窗 C · dismissOnMask=${this.nextDismissOnMask ? 'true' : 'false'}`;
    options.message = this.nextDismissOnMask ?
      '按开关策略：点击遮罩关闭本弹窗。' : '按开关策略：点击遮罩被拦截，只有按钮或返回键可关。';
    options.dismissOnMask = this.nextDismissOnMask;
    options.primaryText = '关闭本层';
    options.hasSecondary = false;
    this.dialog.show(options);
  }

  private buildNestedOptions(): DialogOptions {
    const options: DialogOptions = new DialogOptions();
    options.key = 'probe-nested-page';
    options.title = '叠加弹窗 · 第二层';
    options.message = '由探针面板直接叠加：下层弹窗与页面都不响应点击。';
    options.dismissOnMask = true;
    options.primaryText = '关闭本层';
    options.hasSecondary = false;
    options.allowNested = false;
    return options;
  }

  @Builder
  listSection() {
    Column({ space: 6 }) {
      this.sectionTitle('4 · LazyForEach 200 项（实例收敛）')
      VirtualList()
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(10)
    .backgroundColor('#0E1726')
    .borderRadius(8)
  }

  @Builder
  inputSection() {
    Column({ space: 6 }) {
      this.sectionTitle('3 · TextInput 原生输入（中文 / 清空 / 空文本 / 20 字上限）')
      TextInput({
        text: this.inputText,
        placeholder: `中文输入，最多 ${INPUT_MAX_LENGTH} 字`
      })
        .maxLength(INPUT_MAX_LENGTH)
        .height(44)
        .fontSize(14)
        .fontColor('#E6F0FF')
        .caretColor('#FFD27A')
        .placeholderColor('#6F86A6')
        .placeholderFont({ size: 13 })
        .backgroundColor('#101A2B')
        .borderRadius(8)
        .padding({ left: 10, right: 10 })
        .onChange((value: string) => {
          this.inputText = value;
          this.inputError = '';
        })
        .onSubmit((_enterKey: EnterKeyType, _event: SubmitEvent) => {
          this.submitInput();
        })
      this.infoLine(`长度 ${this.inputText.length}/${INPUT_MAX_LENGTH} · ${this.inputNote}`,
        this.inputError.length > 0 ? '#FFB4A2' : '#9FB6D4')
      if (this.inputError.length > 0) {
        this.infoLine(this.inputError, '#FFB4A2')
      }
      Row({ space: 6 }) {
        this.panelButton('清空', () => {
          this.clearInput();
        }, true)
        this.panelButton('提交（校验空文本）', () => {
          this.submitInput();
        }, true)
        this.panelButton('填满 20 字', () => {
          this.inputText = '花'.repeat(INPUT_MAX_LENGTH);
          this.inputError = '';
          this.inputNote = '已填入 20 字，继续输入应被 maxLength 拦截';
        }, true)
      }
      .width('100%')
      this.infoLine('键盘避让：UIContext.setKeyboardAvoidMode(RESIZE) + Scroll，输入框不被键盘遮挡',
        '#7F94AE')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(10)
    .backgroundColor('#0E1726')
    .borderRadius(8)
  }

  @Builder
  safeSection() {
    Column({ space: 6 }) {
      this.sectionTitle('5 · 安全区（状态栏 / 导航条 / 挖孔）')
      this.infoLine(`系统栏顶 ${fmtVp(this.safeTop)} · 导航条底 ${fmtVp(this.safeBottom)}` +
        ` · 手势区 ${fmtVp(this.safeGesture)}`, '#B8CBE4')
      this.infoLine(`挖孔 ${this.safeCutout}`, '#9FB6D4')
      this.infoLine(`测量：${this.safeSource}`, '#7F94AE')
      Row({ space: 6 }) {
        this.panelButton(this.manualSafe ? '手动留白：开' : '手动留白：关', () => {
          this.manualSafe = !this.manualSafe;
        }, true)
        this.panelButton('重新测量', () => {
          this.measureSafeArea();
        }, true)
      }
      .width('100%')
      this.infoLine('判定：页面顶部/底部彩色标记条完整可见，即未被状态栏或导航条遮挡', '#7F94AE')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(10)
    .backgroundColor('#0E1726')
    .borderRadius(8)
  }

  build() {
    NavDestination() {
      Column() {
        Row() {
          Text('TOP EDGE')
            .fontSize(9)
            .fontColor('#7F94AE')
        }
        .width('100%')
        .height(20)
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#1B2C46')

        if (PROBE_ENABLED) {
          Scroll() {
            Column({ space: 12 }) {
              Row({ space: 8 }) {
                Button('返回')
                .height(30)
                .fontSize(12)
                .enabled(!this.transitioning)
                .onClick(() => {
                  this.popPage();
                })
              Text('G3 · ArkUI 能力探针')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor('#E6F0FF')
                .layoutWeight(1)
            }
            .width('100%')

            this.navSection()
            this.dialogSection()
            this.inputSection()
            this.listSection()
            this.safeSection()
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 8, bottom: 16 })
          .alignItems(HorizontalAlign.Start)
        }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
        }

        Row() {
          Text('BOTTOM EDGE')
            .fontSize(9)
            .fontColor('#7F94AE')
        }
        .width('100%')
        .height(20)
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#1B2C46')
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#0B1220')
      .padding({
        top: this.manualSafe && this.safeTop > 0 ? this.safeTop : 0,
        bottom: this.manualSafe && this.safeBottom > 0 ? this.safeBottom : 0
      })
      .opacity(this.pageOpacity)
      .scale({ x: this.pageScale, y: this.pageScale })
    }
    .hideTitleBar(true)
    .customTransition((_operation: NavigationOperation,
      isEnter: boolean): NavDestinationTransition[] => {
      const effect: NavDestinationTransition = {
        duration: TRANSITION_MS,
        curve: Curve.EaseInOut,
        delay: 0,
        event: () => {
          this.getUIContext().animateTo({ duration: TRANSITION_MS, curve: Curve.EaseInOut }, () => {
            this.pageOpacity = isEnter ? 1 : TRANSITION_HIDDEN_OPACITY;
            this.pageScale = isEnter ? 1 : TRANSITION_HIDDEN_SCALE;
          });
        }
      };
      return [effect];
    })
    .onWillShow(() => {
      this.transitioning = true;
      this.refreshNav();
    })
    .onShown((_reason: VisibilityChangeReason) => {
      this.transitioning = false;
      // pop 回本页时重新挂载：弹窗单例的 UIContext / 监听可能已被栈顶页替换。
      this.bindDialogManager();
      this.refreshNav();
    })
    .onWillDisappear(() => {
      this.transitioning = true;
    })
    .onHidden((_reason: VisibilityChangeReason) => {
      this.transitioning = false;
    })
    .onBackPressed((): boolean => {
      if (this.dialog.isOpen()) {
        hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] back closes top dialog first');
        this.dialog.dismissTop('返回键');
        return true;
      }
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] back pops probe page');
      this.nav.pop();
      return true;
    })
  }
}
