import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppButton, ButtonVariant } from '../../components/AppButton';
import { AppList, ListRowModel } from '../../components/AppList';
import { VirtualGrid, GridCellModel } from '../../components/VirtualGrid';
import { VirtualList } from '../../components/VirtualList';
import { DataService } from '../../core/DataService';
import { DialogManager, DialogOptions, DialogState } from '../../core/DialogManager';
import { NavigationController, ROUTE_PROBE_M1 } from '../../core/NavigationController';
import { RouteParam } from '../../core/RouteTable';
import { SafeArea, SafeAreaInsets } from '../../core/SafeArea';
import { ThemeColor, ThemeDuration, ThemeFont, ThemeRadius, ThemeSpace } from '../../core/Theme';
import { DayRecord, Wallet, WalletEntry } from '../../data/Dto';
import { toDayKey } from '../../domain/dateKey';
import { FlowerVisual, Garden3D, GardenFlowerInput } from '../../three/Garden3D';
import { createGarden3D } from '../../three/NoopGarden3D';
import { runM2DomainSmoke } from './M2DomainSmoke';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';

function buildRows(count: number): ListRowModel[] {
  const rows: ListRowModel[] = [];
  for (let i = 0; i < count; i++) {
    rows.push(new ListRowModel(`row-${i}`, `花园行 ${i + 1}`, `day-${(i % 28) + 1}`));
  }
  return rows;
}

function buildCells(count: number): GridCellModel[] {
  const cells: GridCellModel[] = [];
  for (let i = 0; i < count; i++) {
    cells.push(new GridCellModel(`cell-${i}`, `花种 ${i + 1}`, '未解锁'));
  }
  return cells;
}

function buildFlowers(): GardenFlowerInput[] {
  const flowers: GardenFlowerInput[] = [];
  for (let i = 0; i < 3; i++) {
    const visual: FlowerVisual = {
      flowerId: 'flower_placeholder',
      glbKey: 'flower_placeholder_lod0',
      lodKeys: ['flower_placeholder_lod0', 'flower_placeholder_lod1', 'flower_placeholder_lod2'],
      materialKey: 'default',
      glowKey: 'soft',
      animKeys: { grow: 'grow', idle: 'idle', withered: 'withered' },
      colorId: 'amber'
    };
    flowers.push({
      dayKey: `2026-11-${14 + i}`,
      stage: 4,
      status: 'bloomed',
      visual: visual
    });
  }
  return flowers;
}

@Component
struct SectionTitle {
  @Prop text: string = '';

  build() {
    Text(this.text)
      .fontSize(ThemeFont.LABEL)
      .fontWeight(FontWeight.Medium)
      .fontColor(ThemeColor.ACCENT)
      .width('100%')
  }
}

@Component
struct InfoLine {
  @Prop text: string = '';
  @Prop color: string = ThemeColor.TEXT_SECONDARY;

  build() {
    Text(this.text)
      .fontSize(ThemeFont.MICRO)
      .fontColor(this.color)
      .width('100%')
      .lineHeight(16)
  }
}

/**
 * M1 工程骨架冒烟页：导航、弹窗、列表/网格复用、Repository 读写、Garden3D 接口。
 * 仅 debug 构建注册；不承载产品逻辑。
 */
@Component
export struct ProbeM1 {
  @State navDepth: number = 0;
  @State navNames: string = '—';
  @State routeDepth: number = 0;
  @State dialogState: DialogState = new DialogState();
  @State insets: SafeAreaInsets = new SafeAreaInsets();
  @State rows: ListRowModel[] = buildRows(20);
  @State cells: GridCellModel[] = buildCells(12);
  @State repoReady: boolean = false;
  @State metaVersion: number = 0;
  @State dayCount: number = 0;
  @State currentMode: string = '—';
  @State fertilizer: number = 0;
  @State lastAction: string = '无';
  @State gardenText: string = '未加载';
  @State m2Text: string = runM2DomainSmoke(new Date(2026, 10, 16, 9, 0, 0).getTime());

  private readonly nav: NavigationController = NavigationController.getInstance();
  private readonly dialog: DialogManager = DialogManager.getInstance();
  private readonly garden: Garden3D = createGarden3D();

  aboutToAppear(): void {
    this.refreshNav();
    this.bindDialogManager();
    this.measureSafeArea();
    this.refreshRepo();
  }

  aboutToDisappear(): void {
    this.dialog.setStateListener(null);
    this.dialog.dismissAll();
    this.dialog.detach();
    this.garden.dispose();
  }

  private bindDialogManager(): void {
    this.dialog.attach(this.getUIContext());
    this.dialog.setStateListener((state: DialogState): void => {
      this.dialogState = state;
    });
    this.dialogState = this.dialog.snapshot();
  }

  private async measureSafeArea(): Promise<void> {
    this.insets = await SafeArea.measure(this.getUIContext());
  }

  private refreshNav(): void {
    this.navDepth = this.nav.depth();
    this.navNames = this.nav.pathNames().join(' > ');
    const count: number = this.nav.pathStack.getParamByName(ROUTE_PROBE_M1).length;
    if (count > 0) {
      const last: Object = Object(this.nav.pathStack.getParamByName(ROUTE_PROBE_M1)[count - 1]);
      if (last instanceof RouteParam) {
        this.routeDepth = last.depth;
      }
    }
  }

  private pushSelf(): void {
    const param: RouteParam = new RouteParam();
    param.depth = this.routeDepth + 1;
    this.nav.push(ROUTE_PROBE_M1, param);
    this.refreshNav();
  }

  private popSelf(): void {
    this.nav.pop();
  }

  private refreshRepo(): void {
    const repo = DataService.getRepository();
    if (repo === null) {
      this.repoReady = false;
      this.lastAction = 'Repository 未初始化';
      return;
    }
    this.repoReady = true;
    this.metaVersion = repo.getMeta().schemaVersion;
    this.dayCount = repo.listDays().length;
    this.currentMode = repo.getSettings().currentMode;
    this.fertilizer = repo.getWallet().fertilizer;
  }

  private async writeToday(): Promise<void> {
    const repo = DataService.getRepository();
    if (repo === null) {
      this.lastAction = 'Repository 未初始化';
      return;
    }
    try {
      const now: number = Date.now();
      const dayKey: string = toDayKey(new Date(now));
      const existing: DayRecord | null = repo.getDay(dayKey);
      let record: DayRecord;
      if (existing !== null) {
        record = existing;
        record.updatedAt = now;
      } else {
        record = {
          dateKey: dayKey,
          mode: 'checkin',
          stage: 4,
          status: 'bloomed',
          flowerId: 'flower_placeholder',
          colorId: 'amber',
          habitIds: [],
          taskIds: [],
          totalCount: 1,
          completedIds: [],
          moodId: null,
          note: 'M1 smoke',
          createdAt: now,
          updatedAt: now
        };
      }
      await repo.saveDay(record);
      await repo.flush();
      this.lastAction = `已写入并落盘 ${dayKey}`;
      hilog.info(DOMAIN, TAG, '[GOD] m1 repo write day=%{public}s', dayKey);
      this.refreshRepo();
    } catch (err) {
      this.lastAction = `写入失败：${(err as Error).message}`;
      hilog.warn(DOMAIN, TAG, '[GOD] m1 repo write failed: %{public}s', (err as Error).message);
    }
  }

  private async addFertilizer(): Promise<void> {
    const repo = DataService.getRepository();
    if (repo === null) {
      this.lastAction = 'Repository 未初始化';
      return;
    }
    try {
      const wallet: Wallet = repo.getWallet();
      const entry: WalletEntry = { at: Date.now(), delta: 1, reason: 'M1 冒烟' };
      const next: Wallet = { fertilizer: wallet.fertilizer + 1, ledger: wallet.ledger.slice() };
      next.ledger.push(entry);
      await repo.saveWallet(next);
      await repo.flush();
      this.lastAction = `花肥 +1（当前 ${next.fertilizer}）`;
      this.refreshRepo();
    } catch (err) {
      this.lastAction = `花肥写入失败：${(err as Error).message}`;
    }
  }

  private async flushRepo(): Promise<void> {
    const repo = DataService.getRepository();
    if (repo === null) {
      this.lastAction = 'Repository 未初始化';
      return;
    }
    try {
      await repo.flush();
      this.lastAction = 'flush 完成';
      this.refreshRepo();
    } catch (err) {
      this.lastAction = `flush 失败：${(err as Error).message}`;
    }
  }

  private openDialog(): void {
    const options: DialogOptions = new DialogOptions();
    options.key = `m1-dialog-${Date.now()}`;
    options.title = 'M1 弹窗 · DialogManager';
    options.message = '验证遮罩、层级与返回键顺序：返回键先关弹窗，再出页面。';
    options.dismissOnMask = true;
    options.allowNested = true;
    this.dialog.show(options);
  }

  private async loadGarden(): Promise<void> {
    await this.garden.load(buildFlowers());
    const stats = this.garden.stats();
    this.gardenText = `已加载 ${stats.visibleFlowers} 朵（Noop）`;
  }

  private async playGrow(): Promise<void> {
    await this.garden.playGrow('2026-11-14');
    this.gardenText = 'grow 已请求（Noop 记录日志）';
  }

  build() {
    NavDestination() {
      Column() {
        Row({ space: ThemeSpace.LG }) {
          AppButton({ label: '返回', compact: true, variant: ButtonVariant.GHOST, onTap: (): void => {
            this.popSelf();
          } })
          Text('M1 工程骨架')
            .fontSize(ThemeFont.TITLE)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.TEXT_PRIMARY)
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: ThemeSpace.PAGE, right: ThemeSpace.PAGE, top: ThemeSpace.LG })

        Scroll() {
          Column({ space: ThemeSpace.XXL }) {
            Column({ space: ThemeSpace.MD }) {
              SectionTitle({ text: '1 · Navigation' })
              InfoLine({
                text: `深度 ${this.navDepth} · 入栈参数 depth=${this.routeDepth}`,
                color: ThemeColor.TEXT_SECONDARY
              })
              InfoLine({ text: `栈：${this.navNames}`, color: ThemeColor.TEXT_TERTIARY })
              Row({ space: ThemeSpace.LG }) {
                AppButton({ label: '再入栈', compact: true, onTap: (): void => {
                  this.pushSelf();
                } }).layoutWeight(1)
                AppButton({ label: '出栈', compact: true, variant: ButtonVariant.GHOST,
                  onTap: (): void => {
                    this.popSelf();
                  } }).layoutWeight(1)
              }
              .width('100%')
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(ThemeSpace.XXL)
            .backgroundColor(ThemeColor.BG_SURFACE)
            .borderRadius(ThemeRadius.MD)

            Column({ space: ThemeSpace.MD }) {
              SectionTitle({ text: '2 · DialogManager' })
              InfoLine({
                text: `深度 ${this.dialogState.depth} · 顶层 ${this.dialogState.topTitle}`,
                color: ThemeColor.TEXT_SECONDARY
              })
              InfoLine({
                text: `打开 ${this.dialogState.opened} · 关闭 ${this.dialogState.closed}` +
                  ` · 遮罩关闭 ${this.dialogState.maskDismissed} · 返回键关闭 ${this.dialogState.backClosed}`,
                color: ThemeColor.TEXT_TERTIARY
              })
              InfoLine({ text: `事件：${this.dialogState.lastEvent}`, color: ThemeColor.SUCCESS })
              Row({ space: ThemeSpace.LG }) {
                AppButton({ label: '打开弹窗', compact: true, onTap: (): void => {
                  this.openDialog();
                } }).layoutWeight(1)
                AppButton({ label: '关最上层', compact: true, variant: ButtonVariant.GHOST,
                  isEnabled: this.dialogState.depth > 0, onTap: (): void => {
                    this.dialog.dismissTop('M1 面板');
                  } }).layoutWeight(1)
              }
              .width('100%')
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(ThemeSpace.XXL)
            .backgroundColor(ThemeColor.BG_SURFACE)
            .borderRadius(ThemeRadius.MD)

            Column({ space: ThemeSpace.MD }) {
              SectionTitle({ text: '3 · AppList / LazyForEach（20 项）' })
              AppList({ rows: this.rows, onRowTap: (id: string): void => {
                this.lastAction = `列表点击 ${id}`;
              } })
                .width('100%')
                .height(220)
              InfoLine({ text: '固定行高 + cachedCount + @Reusable 完整 reset',
                color: ThemeColor.TEXT_FAINT })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(ThemeSpace.XXL)
            .backgroundColor(ThemeColor.BG_SURFACE)
            .borderRadius(ThemeRadius.MD)

            Column({ space: ThemeSpace.MD }) {
              SectionTitle({ text: '4 · VirtualGrid（12 格，图鉴骨架）' })
              VirtualGrid({ cells: this.cells, columns: 2, onCellTap: (id: string): void => {
                this.lastAction = `网格点击 ${id}`;
              } })
                .width('100%')
                .height(220)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(ThemeSpace.XXL)
            .backgroundColor(ThemeColor.BG_SURFACE)
            .borderRadius(ThemeRadius.MD)

            Column({ space: ThemeSpace.MD }) {
              SectionTitle({ text: '5 · VirtualList 200 项实例计数' })
              VirtualList()
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(ThemeSpace.XXL)
            .backgroundColor(ThemeColor.BG_SURFACE)
            .borderRadius(ThemeRadius.MD)

            Column({ space: ThemeSpace.MD }) {
              SectionTitle({ text: '6 · Repository / Preferences' })
              InfoLine({
                text: `schema ${this.metaVersion} · 天数 ${this.dayCount} · 模式 ${this.currentMode}` +
                  ` · 花肥 ${this.fertilizer}`,
                color: ThemeColor.TEXT_SECONDARY
              })
              InfoLine({
                text: this.repoReady ? 'Repository 已注入（god: 前缀，200ms 防抖）' :
                  'Repository 未注入：检查 EntryAbility 启动装配',
                color: this.repoReady ? ThemeColor.SUCCESS : ThemeColor.DANGER
              })
              Row({ space: ThemeSpace.LG }) {
                AppButton({ label: '写今日记录', compact: true, isEnabled: this.repoReady,
                  onTap: (): void => {
                    this.writeToday();
                  } }).layoutWeight(1)
                AppButton({ label: '花肥 +1', compact: true, isEnabled: this.repoReady,
                  variant: ButtonVariant.GHOST, onTap: (): void => {
                    this.addFertilizer();
                  } }).layoutWeight(1)
              }
              .width('100%')
              Row({ space: ThemeSpace.LG }) {
                AppButton({ label: 'flush', compact: true, isEnabled: this.repoReady,
                  variant: ButtonVariant.GHOST, onTap: (): void => {
                    this.flushRepo();
                  } }).layoutWeight(1)
                AppButton({ label: '刷新读数', compact: true, variant: ButtonVariant.GHOST,
                  onTap: (): void => {
                    this.refreshRepo();
                  } }).layoutWeight(1)
              }
              .width('100%')
              InfoLine({ text: `最近操作：${this.lastAction}`, color: ThemeColor.TEXT_FAINT })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(ThemeSpace.XXL)
            .backgroundColor(ThemeColor.BG_SURFACE)
            .borderRadius(ThemeRadius.MD)

            Column({ space: ThemeSpace.MD }) {
              SectionTitle({ text: '7 · Garden3D 接口（Noop）' })
              InfoLine({ text: this.gardenText, color: ThemeColor.TEXT_SECONDARY })
              InfoLine({ text: 'M1 只交付接口；真实 3D 在 M3 独立根页面接入',
                color: ThemeColor.TEXT_FAINT })
              Row({ space: ThemeSpace.LG }) {
                AppButton({ label: 'load 3 朵', compact: true, onTap: (): void => {
                  this.loadGarden();
                } }).layoutWeight(1)
                AppButton({ label: 'play grow', compact: true, variant: ButtonVariant.GHOST,
                  onTap: (): void => {
                    this.playGrow();
                  } }).layoutWeight(1)
              }
              .width('100%')
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(ThemeSpace.XXL)
            .backgroundColor(ThemeColor.BG_SURFACE)
            .borderRadius(ThemeRadius.MD)

            Column({ space: ThemeSpace.MD }) {
              SectionTitle({ text: '8 · M2 领域规则（纯函数）' })
              InfoLine({ text: this.m2Text, color: ThemeColor.SUCCESS })
              InfoLine({ text: '日期/每日唯一/阶段/连续天数/花肥/解锁/心情映射',
                color: ThemeColor.TEXT_FAINT })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(ThemeSpace.XXL)
            .backgroundColor(ThemeColor.BG_SURFACE)
            .borderRadius(ThemeRadius.MD)

            InfoLine({
              text: `安全区 top=${this.insets.top.toFixed(1)}vp bottom=${this.insets.bottom.toFixed(1)}vp` +
                ` · ${this.insets.cutoutText}`,
              color: ThemeColor.TEXT_DIM
            })
          }
          .width('100%')
          .padding({
            left: ThemeSpace.PAGE,
            right: ThemeSpace.PAGE,
            top: ThemeSpace.XL,
            bottom: ThemeSpace.PAGE
          })
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(ThemeColor.BG_ROOT)
      .padding({ top: this.insets.top, bottom: this.insets.bottom })
    }
    .hideTitleBar(true)
    .customTransition((_operation: NavigationOperation,
      _isEnter: boolean): NavDestinationTransition[] => {
      const effect: NavDestinationTransition = {
        duration: ThemeDuration.NAV_TRANSITION_MS,
        curve: Curve.EaseInOut,
        delay: 0,
        event: (): void => {
        }
      };
      return [effect];
    })
    .onShown((): void => {
      this.bindDialogManager();
      this.refreshNav();
      this.refreshRepo();
    })
    .onBackPressed((): boolean => {
      if (this.dialog.isOpen()) {
        this.dialog.dismissTop('返回键');
        return true;
      }
      this.nav.pop();
      return true;
    })
  }
}
