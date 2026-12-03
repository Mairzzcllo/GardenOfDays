import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Scene } from '@kit.ArkGraphics3D';
import { AppButton, ButtonVariant } from '../../components/AppButton';
import { SoftChip } from '../../components/SoftChip';
import { PROBE_ENABLED } from '../../core/BuildFlags';
import { DataService } from '../../core/DataService';
import { DialogManager, DialogOptions } from '../../core/DialogManager';
import { SafeArea, SafeAreaInsets } from '../../core/SafeArea';
import { ThemeColor, ThemeFont, ThemeRadius, ThemeSpace } from '../../core/Theme';
import {
  DayMode,
  DayRecord,
  DayStatus,
  Wallet
} from '../../data/Dto';
import { flowerContentOf } from '../../data/FlowerDefs';
import { IDataRepository } from '../../data/RepositoryPort';
import { addDays, prevDayKey, toDayKey } from '../../domain/dateKey';
import { dayTitleOf, flowerTitleOf } from '../../domain/flowerText';
import {
  backfillDeadlineLabel,
  backfillHoursLeft,
  EmptySlotState,
  resolveEmptySlot
} from '../../domain/grace';
import { isFutureMonth, isYearMonth, monthOf } from '../../domain/monthKey';
import { planRepair, RepairError, RepairPlan } from '../../domain/repair';
import { computeStreak, isStreakDay } from '../../domain/streak';
import {
  DayLabel,
  Garden3DHit,
  GardenOptions,
  GardenStatsV2,
  GrowPhase,
  GrowState
} from '../../three/Garden3D';
import { ArkGarden3D } from '../../three/ArkGarden3D';
import { CAMERA_CLOSEUP_TWEEN_MS } from '../../three/pure/cameraTiming';
import { planUnlocks, UnlockPlan } from '../shell/pure/bootstrapPlan';
import { GrowRequest } from '../shell/pure/growRequest';
import { GardenViewState } from './GardenViewModel';
import { buildMonthView, resolveGardenWindow } from './pure/monthView';
import { showDayDetail } from './DayDetailDialog';
import { GardenHud, formatGardenHud } from './GardenHud';
import { GardenLabels } from './GardenLabels';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';
const DIALOG_TOKEN: string = 'garden';

const GARDEN_WINDOW_DAYS: number = 365;
const LABEL_MAX: number = 12;
/** Label 从花朵根部向下偏移；x 仍按投影居中。 */
const LABEL_Y_OFFSET_VP: number = 6;
const LABEL_REFRESH_MS: number = 16;
const TAP_SUPPRESS_MS: number = 220;
const RAYCAST_WAIT_MS: number = 700;
const FALLBACK_TOP_VP: number = 24;
const FALLBACK_BOTTOM_VP: number = 16;
/** 鼠标滚轮每 20vp 轴量对应 1.25× 视高变化；滚轮向前放大、向后缩小。 */
const WHEEL_ZOOM_BASE: number = 1.25;
const WHEEL_ZOOM_UNIT_VP: number = 20;
/** 覆盖层会盖住花，顶部/底部区域不参与花园点击命中。 */
const TOP_TAP_GUARD_VP: number = 156;
const BOTTOM_TAP_GUARD_VP: number = 84;

/** 最近 30 天每天一条；更早按每 3 天一条确定性稀疏，覆盖全年各月块。 */
const DEMO_DAILY_TAIL_DAYS: number = 30;
const DEMO_SPARSE_STEP_DAYS: number = 3;

/**
 * G2/G5 截图与空态验证用的内存演示数据：不落盘、不调 saveDay。
 * 365 天窗口内约 142 条：最近 30 天连续，其余每 3 天一条，跨约 13 个月块。
 * 3 个 colorId 按记录顺序轮换；today 为 growing stage=3。
 */
function buildDemoRecords(todayKey: string): DayRecord[] {
  const records: DayRecord[] = [];
  const nowMs: number = Date.now();
  const colorIds: string[] = ['amber', 'violet', 'sky'];
  let sequence: number = 0;
  for (let offset = GARDEN_WINDOW_DAYS - 1; offset >= 0; offset--) {
    const inDailyTail: boolean = offset < DEMO_DAILY_TAIL_DAYS;
    const sparseHit: boolean = offset % DEMO_SPARSE_STEP_DAYS === 0;
    if (!inDailyTail && !sparseHit) {
      continue;
    }
    const dateKey: string = addDays(todayKey, -offset);
    const colorId: string = colorIds[sequence % colorIds.length];
    if (offset === 0) {
      const today: DayRecord = {
        dateKey: dateKey,
        mode: 'checkin',
        stage: 3,
        status: 'growing',
        flowerId: 'flower_placeholder',
        colorId: colorId,
        habitIds: [],
        taskIds: [],
        totalCount: 1,
        completedIds: [],
        moodId: 'calm',
        note: '今日演示（生长中）',
        createdAt: nowMs,
        updatedAt: nowMs
      };
      records.push(today);
      sequence += 1;
      continue;
    }
    const withered: boolean = offset % 4 === 1;
    const status: DayStatus = withered ? 'withered' : 'bloomed';
    const mode: DayMode = offset % 7 === 0 ? 'mood' : 'checkin';
    const record: DayRecord = {
      dateKey: dateKey,
      mode: mode,
      stage: 4,
      status: status,
      flowerId: 'flower_placeholder',
      colorId: colorId,
      habitIds: [],
      taskIds: [],
      totalCount: 1,
      completedIds: [],
      moodId: mode === 'mood' ? 'joy' : null,
      note: `演示数据 · ${dateKey}`,
      createdAt: nowMs,
      updatedAt: nowMs
    };
    records.push(record);
    sequence += 1;
  }
  return records;
}

/**
 * M3 花园页：Component3D + ArkUI 覆盖层 + 手势 + 弹窗 + 生命周期。
 * 只读 Repository 数据，不写存储、不做每日唯一/花肥/解锁等业务判定。
 * 硬约束：不用 displaySync 每帧驱动相机，只在手势/前后台事件刷新覆盖层。
 */
@Component
export struct GardenPage {
  @State scene: Scene | null = null;
  @State ready: boolean = false;
  @State errorText: string = '';
  @State labels: DayLabel[] = [];
  @State hudText: string = '';
  @State isEmpty: boolean = false;
  @State growState: GrowState | null = null;
  @State growBlocked: boolean = false;
  @State demoActive: boolean = false;
  @State recordCount: number = 0;
  @State fertilizer: number = 0;
  @State dataBusy: boolean = false;
  /** F5：连续天数与首周/里程碑提示。 */
  @State streakDays: number = 0;
  @State hintText: string = '';
  /** F5：生长期间字幕与结束收束。 */
  @State growCaption: string = '';
  @State growSubCaption: string = '';
  @State settleText: string = '';
  /** F3：生长结束后展示的解锁卡。 */
  @State unlockFlowerId: string = '';
  /** 调试面板默认隐藏：长按底部提示切换（仅 debug 构建有探针按钮）。 */
  @State showDebug: boolean = false;
  @State insets: SafeAreaInsets = new SafeAreaInsets();
  /** 当前浏览月份 `YYYY-MM`；空串由 load 归一为今天所在月。 */
  @State displayMonth: string = '';
  @StorageProp('god_app_foreground') @Watch('onForegroundChanged') appForeground: boolean = true;

  /** 外壳在进入花园时传入：今天新种的花按 full/stage 请求播放一次。 */
  growRequest: GrowRequest | null = null;
  /** 外壳传入的浏览月份；空串 = 当前月。 */
  initialMonth: string = '';
  onBlockedChange: (blocked: boolean) => void = () => {
  };
  onPlantRequest: () => void = () => {
  };
  /** F1：带目标日期进入种花页（空槽补种 / 改备注）。 */
  onPlantDayRequest: (dayKey: string) => void = (_dayKey: string): void => {
  };
  onSettings: () => void = () => {
  };
  onCatalog: () => void = () => {
  };
  /** F4：打开当前浏览月份的流水。 */
  onOpenArchive: () => void = () => {
  };
  /** 历史月顶部月份条：打开年份总览。 */
  onOpenYearView: () => void = () => {
  };
  /** 回到本月：GardenPage 本地重载，外壳同步 gardenMonth。 */
  onMonthChange: (month: string) => void = () => {
  };

  private readonly dialog: DialogManager = DialogManager.getInstance();
  private garden: ArkGarden3D | null = null;
  private recordsByDay: Map<string, DayRecord> = new Map<string, DayRecord>();
  private todayKey: string = '';
  private latestDayKey: string = '';
  private powerSave: boolean = false;
  private widthVp: number = 0;
  private heightVp: number = 0;
  private labelTimer: number = -1;
  private lastPanX: number = 0;
  private lastPanY: number = 0;
  private lastPinchScale: number = 1;
  private lastPinchAxisScale: number = 1;
  private panMoved: number = 0;
  private suppressTapUntilMs: number = 0;
  private raycastWaitUntilMs: number = 0;
  private lastGrowPhase: GrowPhase = 'idle';
  private dialogAttached: boolean = false;
  private disposed: boolean = false;
  private growRequestConsumed: boolean = false;
  private settleTimer: number = -1;
  private unlockTimer: number = -1;
  /** 月份切换/数据重载期间作废上一轮异步 load。 */
  private loadGeneration: number = 0;

  aboutToAppear(): void {
    this.disposed = false;
    this.growRequestConsumed = false;
    this.dialogAttached = true;
    this.dialog.attach(this.getUIContext(), DIALOG_TOKEN);
    this.todayKey = toDayKey(new Date());
    this.displayMonth = this.resolveInitialMonth();
    this.measureSafeArea();
    this.bootGarden();
  }

  aboutToDisappear(): void {
    this.disposed = true;
    if (this.growBlocked) {
      this.growBlocked = false;
      this.onBlockedChange(false);
    }
    if (this.labelTimer !== -1) {
      clearTimeout(this.labelTimer);
      this.labelTimer = -1;
    }
    if (this.settleTimer !== -1) {
      clearTimeout(this.settleTimer);
      this.settleTimer = -1;
    }
    if (this.unlockTimer !== -1) {
      clearTimeout(this.unlockTimer);
      this.unlockTimer = -1;
    }
    this.growCaption = '';
    this.growSubCaption = '';
    this.settleText = '';
    this.unlockFlowerId = '';
    const garden: ArkGarden3D | null = this.garden;
    if (garden !== null) {
      garden.onHit(null);
      garden.onGrowState(null);
    }
    this.garden = null;
    this.scene = null;
    this.labels = [];
    this.growState = null;
    this.recordsByDay.clear();
    if (this.dialogAttached) {
      this.dialogAttached = false;
      this.dialog.dismissAll();
      this.dialog.detach(DIALOG_TOKEN);
    }
    if (garden !== null) {
      try {
        garden.dispose();
      } catch (err) {
        hilog.warn(DOMAIN, TAG, '[GOD] garden dispose failed: %{public}s', (err as Error).message);
      }
    }
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] garden page unmount');
  }

  private async measureSafeArea(): Promise<void> {
    const insets: SafeAreaInsets = await SafeArea.measure(this.getUIContext());
    if (!this.disposed) {
      this.insets = insets;
    }
  }

  private async bootGarden(): Promise<void> {
    try {
      const context: common.Context = this.getUIContext().getHostContext() as common.Context;
      const garden: ArkGarden3D = new ArkGarden3D(context);
      this.garden = garden;
      garden.onHit((hit: Garden3DHit): void => {
        this.handleRaycastHit(hit);
      });
      garden.onGrowState((state: GrowState): void => {
        this.handleGrowState(state);
      });
      await garden.init();
      if (this.disposed) {
        garden.onHit(null);
        garden.onGrowState(null);
        garden.dispose();
        return;
      }
      this.scene = garden.scene;
      if (this.scene === null) {
        // ArkGarden3D 内部已降级并记录 garden-load-failed；页面保留覆盖层可用。
        this.errorText = '3D 场景未就绪';
      }
      if (this.widthVp > 1 && this.heightVp > 1) {
        garden.setViewport(this.widthVp, this.heightVp);
      }
      await this.loadGardenData(garden);
      hilog.info(DOMAIN, TAG, '[GOD] garden page mounted scene=%{public}s',
        garden.scene === null ? 'null' : 'ready');
    } catch (err) {
      if (!this.disposed) {
        this.errorText = '花园加载失败';
      }
      hilog.error(DOMAIN, TAG, '[GOD] garden page boot failed garden-load-failed: %{public}s',
        (err as Error).message);
    }
  }

  private async loadGardenData(garden: ArkGarden3D): Promise<void> {
    const repo: IDataRepository | null = DataService.getRepository();
    const records: DayRecord[] = repo !== null ? repo.listDays() : [];
    this.powerSave = repo !== null ? repo.getSettings().powerSave : false;
    this.todayKey = toDayKey(new Date());
    this.displayMonth = this.resolveInitialMonth();
    this.refreshWallet();
    // 空仓库必须展示空花田；演示数据只由「演示 365」按钮显式触发。
    await this.applyRecords(garden, records, false);
  }

  /** 外壳传入的月份只在重挂载时读取；非法/未来月回落到当前月。 */
  private resolveInitialMonth(): string {
    const todayMonth: string = monthOf(this.todayKey);
    if (isYearMonth(this.initialMonth) && !isFutureMonth(this.initialMonth, this.todayKey)) {
      return this.initialMonth;
    }
    return todayMonth;
  }

  private isCurrentView(): boolean {
    return this.displayMonth === monthOf(this.todayKey);
  }

  private monthLabelText(): string {
    const dash: number = this.displayMonth.indexOf('-');
    if (dash < 0) {
      return this.displayMonth;
    }
    return `${this.displayMonth.substring(0, dash)} 年 ${Number(this.displayMonth.substring(dash + 1))} 月`;
  }

  private refreshWallet(): void {
    const repo: IDataRepository | null = DataService.getRepository();
    this.fertilizer = repo !== null ? repo.getWallet().fertilizer : 0;
  }

  /** F5：连续天数取“今天若已绽放则算今天，否则算到昨天”；提示只给一个可达目标。 */
  private refreshProgressHints(records: DayRecord[]): void {
    let endKey: string = this.todayKey;
    const today: DayRecord | undefined = this.recordsByDay.get(this.todayKey);
    if (today === undefined || !isStreakDay(today)) {
      endKey = prevDayKey(this.todayKey);
    }
    let current: number = 0;
    try {
      current = computeStreak(records, endKey).current;
    } catch (err) {
      current = 0;
    }
    this.streakDays = current;
    if (!this.isCurrentView()) {
      this.hintText = '';
      return;
    }
    if (records.length === 0) {
      this.hintText = '按日号落格';
      return;
    }
    if (current > 0 && current < 7) {
      this.hintText = `再种 ${7 - current} 天 · 图鉴 +1`;
      return;
    }
    if (current >= 7 && current < 30) {
      this.hintText = `再 ${30 - current} 天 · 山茶会开`;
      return;
    }
    if (current >= 30 && current < 100) {
      this.hintText = `再 ${100 - current} 天 · 樱花会开`;
      return;
    }
    this.hintText = '轻触花朵看记录';
  }

  /**
   * 单次数据落位：configure（同 endDayKey 不重载 GLB）→ load → focusCenter。
   * boot、切月、演示 365 开关、切回真实仓库都走这一条路径。
   */
  private async applyRecords(garden: ArkGarden3D, records: DayRecord[], demo: boolean): Promise<void> {
    const generation: number = ++this.loadGeneration;
    this.recordsByDay.clear();
    for (let i = 0; i < records.length; i++) {
      this.recordsByDay.set(records[i].dateKey, records[i]);
    }
    const window = resolveGardenWindow(this.displayMonth, this.todayKey);
    const view: GardenViewState = buildMonthView(records, this.displayMonth, this.todayKey);
    this.latestDayKey = view.latestDayKey === null ? window.endDayKey : view.latestDayKey;
    const options: GardenOptions = {
      endDayKey: window.endDayKey,
      windowDays: window.windowDays,
      visibleChunkRadius: 1,
      powerSave: this.powerSave
    };
    garden.configure(options);
    await garden.load(view.flowers);
    if (this.disposed || generation !== this.loadGeneration) {
      return;
    }
    garden.focusCenter();
    this.isEmpty = view.isEmpty;
    this.ready = true;
    this.recordCount = view.flowers.length;
    this.demoActive = demo;
    this.refreshLabels();
    this.refreshStats();
    this.refreshProgressHints(records);
    hilog.info(DOMAIN, TAG,
      '[GOD] garden page data demo=%{public}s month=%{public}s records=%{public}d flowers=%{public}d empty=%{public}s',
      `${demo}`, this.displayMonth, records.length, view.flowers.length, `${view.isEmpty}`);
    const request: GrowRequest | null = this.growRequest;
    if (request !== null && monthOf(request.dayKey) === this.displayMonth) {
      this.consumeGrowRequest(garden);
    }
  }

  /** 历史月顶部月份条：交给外壳打开年份总览。 */
  private openYearView(): void {
    if (this.disposed || this.growBlocked || this.dataBusy) {
      return;
    }
    this.onOpenYearView();
  }

  /** 回到本月：本地重载当前月，避免整页重挂载造成 3D 二次抖动。 */
  private async backToCurrent(): Promise<void> {
    if (this.disposed || this.dataBusy || this.isCurrentView()) {
      return;
    }
    const repo: IDataRepository | null = DataService.getRepository();
    const garden: ArkGarden3D | null = this.garden;
    if (repo === null || garden === null) {
      return;
    }
    this.dataBusy = true;
    this.displayMonth = monthOf(this.todayKey);
    this.onMonthChange('');
    this.labels = [];
    try {
      this.refreshWallet();
      await this.applyRecords(garden, repo.listDays(), false);
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] garden back to current month');
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] garden back to current failed: %{public}s',
        (err as Error).message);
    } finally {
      if (!this.disposed) {
        this.dataBusy = false;
      }
    }
  }

  /**
   * 外壳请求只在首次成功 load 后执行一次：full 播完整仪式，stage 只推进阶段。
   * 对应记录不在仓库内时跳过（仍标记 consumed），避免后续重载误播。
   */
  private consumeGrowRequest(garden: ArkGarden3D): void {
    const request: GrowRequest | null = this.growRequest;
    if (request === null || this.growRequestConsumed || this.disposed) {
      return;
    }
    this.growRequestConsumed = true;
    const record: DayRecord | undefined = this.recordsByDay.get(request.dayKey);
    if (record === undefined) {
      hilog.warn(DOMAIN, TAG,
        '[GOD] garden grow request skipped day=%{public}s mode=%{public}s reason=no-record',
        request.dayKey, request.mode);
      return;
    }
    hilog.info(DOMAIN, TAG, '[GOD] garden grow request day=%{public}s mode=%{public}s',
      request.dayKey, request.mode);
    this.runGrowRequest(garden, request, record);
  }

  private async runGrowRequest(garden: ArkGarden3D, request: GrowRequest,
    record: DayRecord): Promise<void> {
    try {
      // 先推近到今日花特写再播生长；过渡期间同步清掉全景 Label，避免旧投影错位。
      this.labels = [];
      this.growCaption = dayTitleOf(record.dateKey);
      const flower = flowerContentOf(record.flowerId);
      this.growSubCaption = `${flowerTitleOf(record.flowerId, record.colorId)} · ${flower.meaning}`;
      if (request.mode !== 'stage') {
        this.setBlocked(true);
        // 完整生长前隐藏当日槽位，避免特写先露出已绽放的花再瞬间消失。
        garden.prepareGrow(request.dayKey);
      }
      await garden.focusDayCloseup(request.dayKey, CAMERA_CLOSEUP_TWEEN_MS);
      if (this.disposed) {
        return;
      }
      this.scheduleLabelRefresh();
      if (request.mode === 'stage') {
        await garden.advanceStage(request.dayKey, record.stage, record.status);
        this.finishGrowFeedback(request, record);
        return;
      }
      await garden.playGrow(request.dayKey);
      this.finishGrowFeedback(request, record);
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] garden grow request failed day=%{public}s: %{public}s',
        request.dayKey, (err as Error).message);
    } finally {
      if (!this.disposed) {
        this.syncBlocked();
        this.scheduleLabelRefresh();
        this.refreshStats();
      }
    }
  }

  /** 生长结束收束：字幕淡出 + 3 秒“已种下”；有新解锁时随后弹解锁卡。 */
  private finishGrowFeedback(request: GrowRequest, record: DayRecord): void {
    if (this.disposed) {
      return;
    }
    this.growCaption = '';
    this.growSubCaption = '';
    this.settleText = `已种下 · ${dayTitleOf(record.dateKey)}`;
    if (this.settleTimer !== -1) {
      clearTimeout(this.settleTimer);
    }
    this.settleTimer = setTimeout((): void => {
      this.settleTimer = -1;
      if (!this.disposed) {
        this.settleText = '';
      }
    }, 3000);
    const unlocks: string[] = request.unlocks === undefined ? [] : request.unlocks;
    if (unlocks.length === 0) {
      return;
    }
    if (this.unlockTimer !== -1) {
      clearTimeout(this.unlockTimer);
    }
    this.unlockTimer = setTimeout((): void => {
      this.unlockTimer = -1;
      if (!this.disposed) {
        this.showUnlockCard(unlocks[0]);
      }
    }, 3200);
  }

  /** F3 解锁反馈：半屏语义用统一弹窗，主按钮去图鉴，次按钮留在花园。 */
  private showUnlockCard(flowerId: string): void {
    const flower = flowerContentOf(flowerId);
    this.unlockFlowerId = flowerId;
    const options: DialogOptions = new DialogOptions();
    options.key = `garden-unlock-${flowerId}`;
    options.title = `你解锁了「${flower.name}」`;
    options.message = `${flower.meaning}\n已加入花池，之后会按日期出现`;
    options.primaryText = '去图鉴看看';
    options.secondaryText = '留在这里';
    options.hasSecondary = true;
    options.dismissOnMask = true;
    options.onConfirm = (): void => {
      this.unlockFlowerId = '';
      this.onCatalog();
    };
    options.onCancel = (): void => {
      this.unlockFlowerId = '';
    };
    this.dialog.show(options);
    hilog.info(DOMAIN, TAG, '[GOD] garden unlock card id=%{public}s', flowerId);
  }

  /** 「演示 365」：内存数据 ⇄ 真实仓库数据切换，均不落盘。 */
  private applyLod(level: number): void {
    const garden: ArkGarden3D | null = this.garden;
    if (garden === null || this.disposed) {
      return;
    }
    garden.forceLod(level);
    this.scheduleLabelRefresh();
    this.refreshStats();
    hilog.info(DOMAIN, TAG, '[GOD] garden debug lod=%{public}d', level);
  }

  private previewEmpty(): void {
    const garden: ArkGarden3D | null = this.garden;
    if (garden === null || this.disposed || this.dataBusy || !this.isCurrentView()) {
      return;
    }
    this.dataBusy = true;
    const records: DayRecord[] = [];
    this.applyRecords(garden, records, true).then((): void => {
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] garden empty preview');
    }).catch((err: Error) => {
      hilog.error(DOMAIN, TAG, '[GOD] garden empty preview failed: %{public}s', err.message);
    }).finally(() => {
      if (!this.disposed) {
        this.dataBusy = false;
      }
    });
  }

  /**
   * 调试用：写入一条昨日枯萎记录（habit 2 项完成 1 项），用于验证补救链路。
   * 仅 PROBE_ENABLED 暴露按钮；数据会落盘，验证后用「数据清除」清理。
   */
  private async injectWitheredDemo(): Promise<void> {
    if (this.dataBusy || this.growBlocked || this.disposed || !this.isCurrentView()) {
      return;
    }
    const repo: IDataRepository | null = DataService.getRepository();
    const garden: ArkGarden3D | null = this.garden;
    if (repo === null || garden === null) {
      return;
    }
    this.dataBusy = true;
    try {
      const nowMs: number = Date.now();
      const dayKey: string = prevDayKey(this.todayKey);
      const record: DayRecord = {
        dateKey: dayKey,
        mode: 'habit',
        stage: 2,
        status: 'withered',
        flowerId: 'cosmos',
        colorId: 'blue',
        habitIds: ['demo-habit-a', 'demo-habit-b'],
        taskIds: [],
        totalCount: 2,
        completedIds: ['demo-habit-a'],
        moodId: null,
        note: '调试枯萎数据',
        createdAt: nowMs - 86400000,
        updatedAt: nowMs
      };
      await repo.saveDay(record);
      const records: DayRecord[] = repo.listDays();
      this.powerSave = repo.getSettings().powerSave;
      await this.applyRecords(garden, records, false);
      garden.focusDay(dayKey);
      this.scheduleLabelRefresh();
      hilog.info(DOMAIN, TAG, '[GOD] garden debug withered injected day=%{public}s', dayKey);
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] garden debug withered failed: %{public}s',
        (err as Error).message);
    } finally {
      if (!this.disposed) {
        this.dataBusy = false;
      }
    }
  }

  private async toggleDemo(): Promise<void> {
    if (this.dataBusy || this.growBlocked || this.disposed || !this.isCurrentView()) {
      return;
    }
    const garden: ArkGarden3D | null = this.garden;
    if (garden === null) {
      return;
    }
    this.dataBusy = true;
    try {
      if (this.demoActive) {
        const repo: IDataRepository | null = DataService.getRepository();
        const records: DayRecord[] = repo !== null ? repo.listDays() : [];
        this.powerSave = repo !== null ? repo.getSettings().powerSave : this.powerSave;
        await this.applyRecords(garden, records, false);
        hilog.info(DOMAIN, TAG, '[GOD] garden demo off records=%{public}d', records.length);
      } else {
        const records: DayRecord[] = buildDemoRecords(this.todayKey);
        await this.applyRecords(garden, records, true);
        hilog.info(DOMAIN, TAG, '[GOD] garden demo on records=%{public}d persisted=false',
          records.length);
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] garden demo toggle failed: %{public}s',
        (err as Error).message);
    } finally {
      if (!this.disposed) {
        this.dataBusy = false;
      }
    }
  }

  // ---------------------------------------------------------------- 覆盖层刷新

  private scheduleLabelRefresh(): void {
    if (this.labelTimer !== -1) {
      return;
    }
    this.labelTimer = setTimeout(() => {
      this.labelTimer = -1;
      if (!this.disposed) {
        this.refreshLabels();
      }
    }, LABEL_REFRESH_MS);
  }

  private refreshLabels(): void {
    const garden: ArkGarden3D | null = this.garden;
    if (garden === null) {
      if (this.labels.length > 0) {
        this.labels = [];
      }
      return;
    }
    const projected: DayLabel[] = garden.labels();
    projected.sort((a: DayLabel, b: DayLabel): number => a.depth - b.depth);
    const capped: DayLabel[] = [];
    const limit: number = Math.min(LABEL_MAX, projected.length);
    for (let i = 0; i < limit; i++) {
      const source: DayLabel = projected[i];
      const shifted: DayLabel = {
        dayKey: source.dayKey,
        xVp: source.xVp,
        yVp: source.yVp + LABEL_Y_OFFSET_VP,
        depth: source.depth
      };
      capped.push(shifted);
    }
    this.labels = capped;
  }

  private refreshStats(): void {
    if (!PROBE_ENABLED) {
      return;
    }
    const garden: ArkGarden3D | null = this.garden;
    if (garden === null) {
      this.hudText = '';
      return;
    }
    const stats: GardenStatsV2 = garden.stats();
    this.hudText = `记录 ${this.recordCount} · ${formatGardenHud(stats)}`;
  }

  // ---------------------------------------------------------------- 手势

  private handlePanUpdate(offsetX: number, offsetY: number): void {
    if (this.disposed || this.growBlocked) {
      return;
    }
    const garden: ArkGarden3D | null = this.garden;
    if (garden === null) {
      return;
    }
    const dx: number = offsetX - this.lastPanX;
    const dy: number = offsetY - this.lastPanY;
    this.lastPanX = offsetX;
    this.lastPanY = offsetY;
    if (Math.abs(dx) < 0.01 && Math.abs(dy) < 0.01) {
      return;
    }
    this.panMoved += Math.abs(dx) + Math.abs(dy);
    garden.panBy(dx, dy);
    this.scheduleLabelRefresh();
  }

  private handlePanStart(): void {
    this.lastPanX = 0;
    this.lastPanY = 0;
    this.panMoved = 0;
  }

  private handlePinchUpdate(scale: number): void {
    if (this.disposed || this.growBlocked) {
      return;
    }
    const previous: number = this.lastPinchScale;
    if (!Number.isFinite(scale) || scale <= 0 || previous <= 0) {
      return;
    }
    this.lastPinchScale = scale;
    const garden: ArkGarden3D | null = this.garden;
    if (garden === null) {
      return;
    }
    garden.zoomBy(scale / previous);
    this.scheduleLabelRefresh();
  }

  private handleGestureStart(): void {
    this.lastPinchScale = 1;
  }

  /** 缩放统一入口：只改视高，不改变 45°/45° 等距机位。 */
  private zoomGarden(scale: number): void {
    if (this.disposed || this.growBlocked || !Number.isFinite(scale) || scale <= 0) {
      return;
    }
    const garden: ArkGarden3D | null = this.garden;
    if (garden === null) {
      return;
    }
    garden.zoomBy(scale);
    this.scheduleLabelRefresh();
  }

  /** 电脑端鼠标滚轮 / 触控板捏合缩放；触屏双指仍走 PinchGesture。 */
  private handleAxisZoom(event: AxisEvent): void {
    if (this.disposed || this.growBlocked) {
      return;
    }
    if (event.hasAxis(AxisType.PINCH_AXIS)) {
      const pinch: number = event.getPinchAxisScaleValue();
      if (event.action === AxisAction.BEGIN) {
        this.lastPinchAxisScale = pinch > 0.01 ? pinch : 1;
        return;
      }
      if (event.action === AxisAction.END || event.action === AxisAction.CANCEL) {
        this.lastPinchAxisScale = 1;
        this.scheduleLabelRefresh();
        return;
      }
      if (event.action !== AxisAction.UPDATE || !Number.isFinite(pinch) || pinch <= 0.01) {
        return;
      }
      const previous: number = this.lastPinchAxisScale > 0.01 ? this.lastPinchAxisScale : 1;
      if (Math.abs(pinch - previous) <= 0.0005) {
        this.lastPinchAxisScale = pinch;
        return;
      }
      this.lastPinchAxisScale = pinch;
      this.zoomGarden(pinch / previous);
      return;
    }
    if (!event.hasAxis(AxisType.VERTICAL_AXIS) || event.action !== AxisAction.UPDATE) {
      return;
    }
    const vertical: number = event.getVerticalAxisValue();
    if (!Number.isFinite(vertical) || Math.abs(vertical) < 0.01) {
      return;
    }
    // 与浏览器 wheel 语义一致：deltaY < 0（向前滚）放大，deltaY > 0 缩小。
    this.zoomGarden(Math.pow(WHEEL_ZOOM_BASE, -vertical / WHEEL_ZOOM_UNIT_VP));
  }

  private handleGestureEnd(): void {
    // 拖动/捏合结束后短暂屏蔽点击，避免手势尾帧误开详情。
    if (this.panMoved > 4) {
      this.suppressTapUntilMs = Date.now() + TAP_SUPPRESS_MS;
    }
    this.panMoved = 0;
    this.lastPinchScale = 1;
    this.scheduleLabelRefresh();
    this.refreshStats();
  }

  private handleTap(xVp: number, yVp: number): void {
    if (this.disposed || this.growBlocked || this.dataBusy) {
      return;
    }
    if (Date.now() < this.suppressTapUntilMs || this.panMoved > 4) {
      return;
    }
    if (this.isOverlayZone(yVp)) {
      return;
    }
    const garden: ArkGarden3D | null = this.garden;
    if (garden === null) {
      return;
    }
    const hit: Garden3DHit | null = garden.hitTest(xVp, yVp);
    if (hit === null) {
      // 投影未命中时，raycast 异步结果可能补一条；只在此窗口内接受。
      this.raycastWaitUntilMs = Date.now() + RAYCAST_WAIT_MS;
      return;
    }
    this.raycastWaitUntilMs = 0;
    this.openDayDetail(hit.dayKey);
  }

  private handleRaycastHit(hit: Garden3DHit): void {
    if (this.disposed || this.growBlocked || this.dataBusy) {
      return;
    }
    if (this.raycastWaitUntilMs <= 0 || Date.now() > this.raycastWaitUntilMs) {
      return;
    }
    this.raycastWaitUntilMs = 0;
    if (this.dialog.isOpen()) {
      return;
    }
    this.openDayDetail(hit.dayKey);
  }

  private isOverlayZone(yVp: number): boolean {
    if (this.heightVp <= 1) {
      return false;
    }
    const top: number = this.topPadding() + TOP_TAP_GUARD_VP;
    const bottom: number = this.heightVp - this.bottomPadding() - BOTTOM_TAP_GUARD_VP;
    return yVp < top || yVp > bottom;
  }

  private openDayDetail(dayKey: string): void {
    const record: DayRecord | undefined = this.recordsByDay.get(dayKey);
    if (record === undefined) {
      this.openEmptySlot(dayKey);
      return;
    }
    const shown: boolean = showDayDetail(this.dialog, record, Date.now(), {
      onRepair: (): void => {
        this.startRepair(dayKey);
      },
      onEditNote: (): void => {
        this.onPlantDayRequest(dayKey);
      }
    });
    hilog.info(DOMAIN, TAG, '[GOD] garden detail day=%{public}s shown=%{public}s',
      dayKey, `${shown}`);
  }

  /**
   * F1 空槽四分支：今天 / 昨天宽限内 / 昨天已截止 / 更早。
   * 空槽不创建半成品记录；补种只在确认后带目标日期进种花页。
   */
  private openEmptySlot(dayKey: string): void {
    const state: EmptySlotState = resolveEmptySlot(Date.now(), this.todayKey, dayKey, false);
    const options: DialogOptions = new DialogOptions();
    options.key = `garden-empty-${dayKey}`;
    options.dismissOnMask = true;
    if (state.kind === 'today') {
      options.title = '今天还没有花';
      options.message = `${dayTitleOf(dayKey)}\n种下一朵花，今天就算有着落了`;
      options.primaryText = '去种今天的花';
      options.secondaryText = '明天再说';
      options.hasSecondary = true;
      options.onConfirm = (): void => {
        this.onPlantRequest();
      };
    } else if (state.kind === 'backfill') {
      const hours: number = backfillHoursLeft(Date.now(), this.todayKey);
      options.title = `补种 ${dayTitleOf(dayKey)}？`;
      options.message = `还有 ${hours} 小时 · ${backfillDeadlineLabel(this.todayKey)} 截止\n` +
        '补记的花会标注「补记」，不触发稀有花';
      options.primaryText = `补种 ${dayTitleOf(dayKey)}`;
      options.secondaryText = '明天再说';
      options.hasSecondary = true;
      options.onConfirm = (): void => {
        this.onPlantDayRequest(dayKey);
      };
    } else if (state.kind === 'expired') {
      options.title = '补种已结束';
      options.message = `${dayTitleOf(dayKey)} · 未种\n这一天没有种花。更早的日期只能查看。`;
      options.primaryText = '知道了';
      options.hasSecondary = false;
    } else if (state.kind === 'future') {
      options.title = '还没到这一天';
      options.message = `${dayTitleOf(dayKey)} 还没到，先过好今天。`;
      options.primaryText = '知道了';
      options.hasSecondary = false;
    } else {
      options.title = '这一天没有种花';
      options.message = `${dayTitleOf(dayKey)} · 未种\n更早的日期只能查看。`;
      options.primaryText = '知道了';
      options.hasSecondary = false;
    }
    this.dialog.show(options);
    hilog.info(DOMAIN, TAG, '[GOD] garden empty slot day=%{public}s kind=%{public}s',
      dayKey, state.kind);
  }

  // ---------------------------------------------------------------- 补救

  /** 详情弹窗确认后调用：先算方案；不足只提示，可补救再确认后才写数据。 */
  private startRepair(dayKey: string): void {
    if (this.disposed) {
      return;
    }
    const repo: IDataRepository | null = DataService.getRepository();
    if (repo === null) {
      hilog.warn(DOMAIN, TAG, '%{public}s', '[GOD] garden repair skipped: repository missing');
      return;
    }
    const record: DayRecord | null = repo.getDay(dayKey);
    if (record === null) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden repair skipped day=%{public}s reason=no-record', dayKey);
      return;
    }
    const wallet: Wallet = repo.getWallet();
    let plan: RepairPlan;
    try {
      plan = planRepair(record, wallet, this.todayKey, Date.now());
    } catch (err) {
      if (err instanceof RepairError) {
        hilog.warn(DOMAIN, TAG, '[GOD] garden repair rejected day=%{public}s code=%{public}s',
          dayKey, err.code);
      } else {
        hilog.error(DOMAIN, TAG, '[GOD] garden repair failed day=%{public}s: %{public}s',
          dayKey, (err as Error).message);
      }
      this.showGardenMessage('补救失败', '补救失败，请重试');
      return;
    }
    if (!plan.affordable) {
      const shortage: number = plan.cost - wallet.fertilizer;
      hilog.info(DOMAIN, TAG,
        '[GOD] garden repair unaffordable day=%{public}s cost=%{public}d need=%{public}d',
        dayKey, plan.cost, shortage);
      this.showGardenMessage('提示', `花肥不足，还差 ${shortage} 个`);
      return;
    }
    this.showRepairConfirm(plan);
  }

  private showRepairConfirm(plan: RepairPlan): void {
    const options: DialogOptions = new DialogOptions();
    options.key = `garden-repair-${plan.dayKey}`;
    options.title = '确认补救';
    options.message = `缺口 ${plan.gapDays} 天 · 消耗花肥 ${plan.cost} 个`;
    options.primaryText = '确认补救';
    options.secondaryText = '取消';
    options.hasSecondary = true;
    options.dismissOnMask = true;
    options.onConfirm = (): void => {
      this.commitRepair(plan);
    };
    this.dialog.show(options);
  }

  /** 原子提交：钱包 → 记录；记录失败回滚钱包。成功后重载花园并聚焦该日。 */
  private async commitRepair(plan: RepairPlan): Promise<void> {
    const repo: IDataRepository | null = DataService.getRepository();
    const nextWallet: Wallet | null = plan.nextWallet;
    const nextRecord: DayRecord | null = plan.nextRecord;
    if (repo === null || nextWallet === null || nextRecord === null || this.disposed) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden repair commit skipped day=%{public}s', plan.dayKey);
      return;
    }
    const oldWallet: Wallet = repo.getWallet();
    this.dataBusy = true;
    try {
      await repo.saveWallet(nextWallet);
    } catch (err) {
      this.dataBusy = false;
      hilog.error(DOMAIN, TAG,
        '[GOD] garden repair wallet save failed day=%{public}s: %{public}s',
        plan.dayKey, (err as Error).message);
      this.showGardenMessage('补救失败', '补救失败，请重试');
      return;
    }
    try {
      await repo.saveDay(nextRecord);
      // 两键同一次 flush；失败时 Repository 回滚这两次写入。
      await repo.flush();
    } catch (err) {
      hilog.error(DOMAIN, TAG,
        '[GOD] garden repair day save failed day=%{public}s: %{public}s',
        plan.dayKey, (err as Error).message);
      try {
        await repo.saveWallet(oldWallet);
        await repo.flush();
      } catch (rollbackErr) {
        hilog.error(DOMAIN, TAG,
          '[GOD] garden repair wallet rollback failed day=%{public}s: %{public}s',
          plan.dayKey, (rollbackErr as Error).message);
      }
      this.dataBusy = false;
      this.showGardenMessage('补救失败', '补救失败，请重试');
      return;
    }

    try {
      // 补救不奖励花肥：不传 wallet。
      const unlock: UnlockPlan =
        planUnlocks(repo.listDays(), repo.getCatalog(), nextRecord, Date.now());
      if (unlock.newlyUnlocked.length > 0) {
        await repo.saveCatalog(unlock.catalog);
      }
    } catch (err) {
      // 解锁失败不回滚已成功的补救，只记日志。
      hilog.error(DOMAIN, TAG,
        '[GOD] garden repair unlock failed day=%{public}s: %{public}s',
        plan.dayKey, (err as Error).message);
    }

    this.refreshWallet();
    const garden: ArkGarden3D | null = this.garden;
    if (garden !== null && !this.disposed) {
      try {
        await this.applyRecords(garden, repo.listDays(), false);
        this.labels = [];
        await garden.focusDayCloseup(plan.dayKey, CAMERA_CLOSEUP_TWEEN_MS);
        if (this.disposed) {
          return;
        }
        this.scheduleLabelRefresh();
        this.refreshStats();
      } catch (err) {
        hilog.error(DOMAIN, TAG,
          '[GOD] garden repair reload failed day=%{public}s: %{public}s',
          plan.dayKey, (err as Error).message);
      }
    }
    this.dataBusy = false;
    hilog.info(DOMAIN, TAG, '[GOD] garden repair done day=%{public}s cost=%{public}d',
      plan.dayKey, plan.cost);
    this.showGardenMessage('补救成功', '已补救，花园恢复了一朵花');
  }

  private showGardenMessage(title: string, message: string): void {
    if (this.disposed) {
      return;
    }
    const options: DialogOptions = new DialogOptions();
    options.title = title;
    options.message = message;
    options.primaryText = '知道了';
    options.hasSecondary = false;
    options.dismissOnMask = true;
    this.dialog.show(options);
  }

  private handleAreaChange(newArea: Area): void {
    const widthVp: number = Number(newArea.width);
    const heightVp: number = Number(newArea.height);
    if (!(widthVp > 1) || !(heightVp > 1)) {
      return;
    }
    this.widthVp = widthVp;
    this.heightVp = heightVp;
    const garden: ArkGarden3D | null = this.garden;
    if (garden !== null) {
      garden.setViewport(widthVp, heightVp);
    }
    this.scheduleLabelRefresh();
  }

  // ---------------------------------------------------------------- 生长 / 前后台

  private async runGrowDemo(): Promise<void> {
    if (this.growBlocked || this.disposed || !this.isCurrentView()) {
      return;
    }
    const garden: ArkGarden3D | null = this.garden;
    if (garden === null) {
      return;
    }
    const dayKey: string = this.growDayKey();
    if (dayKey.length === 0) {
      return;
    }
    this.setBlocked(true);
    this.labels = [];
    try {
      garden.prepareGrow(dayKey);
      await garden.focusDayCloseup(dayKey, CAMERA_CLOSEUP_TWEEN_MS);
      if (!this.disposed) {
        this.scheduleLabelRefresh();
        await garden.playGrow(dayKey);
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] garden grow request failed: %{public}s',
        (err as Error).message);
    } finally {
      if (!this.disposed) {
        this.syncBlocked();
        this.scheduleLabelRefresh();
        this.refreshStats();
      }
    }
    hilog.info(DOMAIN, TAG, '[GOD] garden grow demo day=%{public}s done', dayKey);
  }

  private growDayKey(): string {
    if (!this.isCurrentView()) {
      return '';
    }
    if (this.recordsByDay.has(this.todayKey)) {
      return this.todayKey;
    }
    return this.latestDayKey;
  }

  private handleGrowState(state: GrowState): void {
    if (this.disposed) {
      return;
    }
    this.growState = state;
    this.syncBlocked();
    if (state.phase !== this.lastGrowPhase) {
      this.lastGrowPhase = state.phase;
      this.scheduleLabelRefresh();
      this.refreshStats();
    }
  }

  private syncBlocked(): void {
    const garden: ArkGarden3D | null = this.garden;
    const blocked: boolean = garden !== null ? garden.isInputBlocked() : false;
    this.setBlocked(blocked);
  }

  private setBlocked(blocked: boolean): void {
    if (this.disposed || this.growBlocked === blocked) {
      return;
    }
    this.growBlocked = blocked;
    this.onBlockedChange(blocked);
    hilog.info(DOMAIN, TAG, '[GOD] garden input blocked=%{public}s', `${blocked}`);
  }

  private onForegroundChanged(): void {
    const garden: ArkGarden3D | null = this.garden;
    if (garden === null) {
      return;
    }
    if (this.appForeground) {
      garden.resume();
      const nextToday: string = toDayKey(new Date());
      if (nextToday !== this.todayKey) {
        const wasCurrent: boolean = this.isCurrentView();
        this.todayKey = nextToday;
        if (wasCurrent) {
          this.displayMonth = monthOf(nextToday);
        }
        const repo: IDataRepository | null = DataService.getRepository();
        if (repo !== null) {
          this.refreshWallet();
          this.applyRecords(garden, repo.listDays(), false).catch((err: Error): void => {
            hilog.error(DOMAIN, TAG, '[GOD] garden day rollover reload failed: %{public}s',
              err.message);
          });
        }
      }
      this.refreshLabels();
      this.refreshStats();
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] garden resume on foreground');
      return;
    }
    garden.pause();
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] garden pause on background');
  }

  // ---------------------------------------------------------------- 布局

  private topPadding(): number {
    return this.insets.top > 0 ? this.insets.top : FALLBACK_TOP_VP;
  }

  private bottomPadding(): number {
    return this.insets.bottom > 0 ? this.insets.bottom : FALLBACK_BOTTOM_VP;
  }

  private growText(): string {
    const state: GrowState | null = this.growState;
    if (state === null) {
      return '生长中…';
    }
    return `生长中… ${Math.round(state.progress * 100)}%`;
  }

  /** 05 主页覆盖层：左上花肥、右上设置/图鉴、上中提示、下部中间今日种花。 */
  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 3D 未就绪/加载失败时的兜底天空；正常画面由 garden_sky 云海背景覆盖。
      Text('')
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 180,
          colors: [
            ['#D9E9E7', 0.0],
            [ThemeColor.BG_ROOT, 0.55],
            [ThemeColor.BG_SURFACE, 1.0]
          ]
        })
        .hitTestBehavior(HitTestMode.None)

      if (this.scene !== null) {
        Component3D({ scene: this.scene as Scene, modelType: ModelType.TEXTURE })
          .width('100%')
          .height('100%')
      }

      // 大气层：顶部薄荷天空、底部阳光金雾；只着色不拦截手势。
      Text('')
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 180,
          colors: [
            ['#1FD9E9E7', 0.0],
            ['#00FFF8E9', 0.42],
            ['#14FBE9B9', 1.0]
          ]
        })
        .hitTestBehavior(HitTestMode.None)

      if (!this.ready && this.errorText.length === 0) {
        Text('花园加载中…')
          .fontSize(ThemeFont.BODY)
          .fontColor(ThemeColor.TEXT_MUTED)
          .width('100%')
          .textAlign(TextAlign.Center)
          .position({ x: 0, y: '45%' })
          .hitTestBehavior(HitTestMode.None)
      }

      if (this.errorText.length > 0) {
        Column({ space: ThemeSpace.MD }) {
          Text(this.errorText)
            .fontSize(ThemeFont.TITLE)
            .fontColor(ThemeColor.DANGER)
          Text('3D 场景未就绪，覆盖层仍可用')
            .fontSize(ThemeFont.CAPTION)
            .fontColor(ThemeColor.TEXT_MUTED)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
        .position({ x: 0, y: '42%' })
        .hitTestBehavior(HitTestMode.None)
      }

      if (this.labels.length > 0) {
        GardenLabels({ labels: this.labels })
      }

      // F5：生长期间字幕放在下 1/3，不遮挡花朵主体；结束后 3 秒收束淡出。
      if (this.growCaption.length > 0) {
        Column({ space: ThemeSpace.XS }) {
          Text(this.growCaption)
            .fontSize(ThemeFont.HEADLINE)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.TEXT_PRIMARY)
            .textAlign(TextAlign.Center)
            .width('100%')
          Text(this.growSubCaption)
            .fontSize(ThemeFont.CAPTION)
            .fontColor(ThemeColor.TEXT_MUTED)
            .textAlign(TextAlign.Center)
            .width('100%')
          if (this.streakDays > 0) {
            Text(`已连续 ${this.streakDays} 天`)
              .fontSize(ThemeFont.MICRO)
              .fontColor(ThemeColor.ACCENT)
              .textAlign(TextAlign.Center)
              .width('100%')
          }
        }
        .width('100%')
        .padding({ left: ThemeSpace.PAGE, right: ThemeSpace.PAGE })
        .position({ x: 0, y: '60%' })
        .hitTestBehavior(HitTestMode.None)
      }

      if (this.settleText.length > 0) {
        Column({ space: ThemeSpace.XS }) {
          Text(this.settleText)
            .fontSize(ThemeFont.LABEL)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.TEXT_PRIMARY)
            .textAlign(TextAlign.Center)
            .width('100%')
          Text('轻点花朵看详情')
            .fontSize(ThemeFont.MICRO)
            .fontColor(ThemeColor.TEXT_FAINT)
            .textAlign(TextAlign.Center)
            .width('100%')
        }
        .width('100%')
        .position({ x: 0, y: '68%' })
        .hitTestBehavior(HitTestMode.None)
      }

      Column() {
        Row() {
          Column({ space: ThemeSpace.SM }) {
            AppButton({
              label: `花肥 ${this.fertilizer}`,
              compact: true,
              variant: ButtonVariant.GHOST,
              icon: $r('app.media.ic_drop'),
              isEnabled: !this.growBlocked && !this.dataBusy,
              onTap: (): void => {
              }
            })

            if (this.streakDays > 0 && this.isCurrentView()) {
              SoftChip({ label: `连续 ${this.streakDays} 天`, compact: true })
            }

            if (this.growBlocked) {
              Text(this.growText())
                .fontSize(ThemeFont.LABEL)
                .fontColor(ThemeColor.ACCENT)
                .padding({
                  left: ThemeSpace.LG,
                  right: ThemeSpace.LG,
                  top: ThemeSpace.SM,
                  bottom: ThemeSpace.SM
                })
                .backgroundColor(ThemeColor.BG_ACCENT_SOFT)
                .borderRadius(ThemeRadius.PILL)
            }

            if (PROBE_ENABLED && this.showDebug && this.hudText.length > 0) {
              GardenHud({ text: this.hudText })
            }
          }
          .alignItems(HorizontalAlign.Start)

          // 提示条占据剩余宽度并在其中居中；过长时省略，避免把右侧按钮挤出屏幕。
          if (this.isCurrentView()) {
            Row() {
              SoftChip({ label: this.hintText.length > 0 ? this.hintText : '轻触花朵看记录', compact: true })
            }
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
            .padding({ left: ThemeSpace.MD, right: ThemeSpace.MD, top: ThemeSpace.SM })
            .clip(true)
            .gesture(LongPressGesture({ repeat: false })
              .onAction((): void => {
                this.showDebug = !this.showDebug;
              }))
          } else {
            Blank()
          }

          Column({ space: ThemeSpace.SM }) {
            AppButton({
              label: '设置',
              compact: true,
              variant: ButtonVariant.GHOST,
              icon: $r('app.media.ic_gear'),
              isEnabled: !this.growBlocked && !this.dataBusy,
              onTap: (): void => {
                this.onSettings();
              }
            })
            AppButton({
              label: '图鉴',
              compact: true,
              variant: ButtonVariant.GHOST,
              icon: $r('app.media.ic_book'),
              isEnabled: !this.growBlocked && !this.dataBusy,
              onTap: (): void => {
                this.onCatalog();
              }
            })
            AppButton({
              label: '月份',
              compact: true,
              variant: ButtonVariant.GHOST,
              icon: $r('app.media.ic_calendar'),
              isEnabled: !this.growBlocked && !this.dataBusy,
              onTap: (): void => {
                this.openYearView();
              }
            })
            AppButton({
              label: '记录',
              compact: true,
              variant: ButtonVariant.GHOST,
              icon: $r('app.media.ic_list'),
              isEnabled: !this.growBlocked && !this.dataBusy,
              onTap: (): void => {
                this.onOpenArchive();
              }
            })
          }
          .alignItems(HorizontalAlign.End)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
        .padding({
          left: ThemeSpace.PAGE,
          right: ThemeSpace.PAGE,
          top: this.topPadding()
        })

        if (!this.isCurrentView()) {
          Row({ space: ThemeSpace.XS }) {
            SoftChip({ label: `${this.monthLabelText()} · 仅查看`, compact: true })
            Image($r('app.media.ic_chevron_right'))
              .width(14)
              .height(14)
              .objectFit(ImageFit.Contain)
              .draggable(false)
              .opacity(0.7)
          }
          .padding({
            left: ThemeSpace.SM,
            right: ThemeSpace.SM,
            top: ThemeSpace.SM,
            bottom: ThemeSpace.SM
          })
          .borderRadius(ThemeRadius.PILL)
          .onClick((): void => {
            this.openYearView();
          })
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .margin({ top: ThemeSpace.SM })
        }

        if (!this.isCurrentView() && this.ready && this.isEmpty) {
          Row() {
            Row({ space: ThemeSpace.MD }) {
              Column({ space: ThemeSpace.XS }) {
                Text('这个月还没有种下花')
                  .fontSize(ThemeFont.LABEL)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColor.TEXT_PRIMARY)
                Text('去种下今天的花')
                  .fontSize(ThemeFont.MICRO)
                  .fontColor(ThemeColor.TEXT_MUTED)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Image($r('app.media.ic_chevron_right'))
                .width(16)
                .height(16)
                .objectFit(ImageFit.Contain)
                .draggable(false)
                .opacity(0.6)
            }
            .width('100%')
            .padding({
              left: ThemeSpace.SECTION,
              right: ThemeSpace.SECTION,
              top: ThemeSpace.MD,
              bottom: ThemeSpace.MD
            })
            .backgroundColor(ThemeColor.BG_SURFACE)
            .borderRadius(ThemeRadius.LG)
            .border({ width: 1, color: ThemeColor.BORDER_SOFT })
            .onClick((): void => {
              this.onPlantRequest();
            })
          }
          .width('100%')
          .padding({ left: ThemeSpace.PAGE, right: ThemeSpace.PAGE })
          .margin({ top: ThemeSpace.LG })
        }

        Blank()

        Row() {
          if (this.isCurrentView()) {
            AppButton({
              label: '今日种花',
              compact: true,
              icon: $r('app.media.ic_sprout'),
              isEnabled: !this.growBlocked && !this.dataBusy,
              onTap: (): void => {
                this.onPlantRequest();
              }
            })
          } else {
            AppButton({
              label: '回到本月',
              compact: true,
              isEnabled: !this.growBlocked && !this.dataBusy,
              onTap: (): void => {
                this.backToCurrent();
              }
            })
          }
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)

        if (PROBE_ENABLED && this.showDebug && this.isCurrentView()) {
          Column({ space: ThemeSpace.LG }) {
            Row({ space: ThemeSpace.LG }) {
              AppButton({
                label: '生长演示',
                compact: true,
                isEnabled: !this.growBlocked && !this.dataBusy && this.ready &&
                  this.scene !== null,
                onTap: (): void => {
                  this.runGrowDemo();
                }
              })
                .layoutWeight(1)
              AppButton({
                label: this.demoActive ? '演示 365 ✓' : '演示 365',
                compact: true,
                variant: ButtonVariant.GHOST,
                isEnabled: !this.growBlocked && !this.dataBusy && this.ready &&
                  this.scene !== null,
                onTap: (): void => {
                  this.toggleDemo();
                }
              })
                .layoutWeight(1)
              AppButton({
                label: '演示枯萎',
                compact: true,
                variant: ButtonVariant.GHOST,
                isEnabled: !this.growBlocked && !this.dataBusy && this.ready &&
                  this.scene !== null,
                onTap: (): void => {
                  this.injectWitheredDemo();
                }
              })
                .layoutWeight(1)
            }
            .width('100%')

            Row({ space: ThemeSpace.SM }) {
              AppButton({
                label: 'LOD 自动',
                compact: true,
                variant: ButtonVariant.GHOST,
                isEnabled: this.ready && !this.growBlocked && !this.dataBusy,
                onTap: (): void => {
                  this.applyLod(-1);
                }
              })
                .layoutWeight(1)
              AppButton({
                label: 'LOD0',
                compact: true,
                variant: ButtonVariant.GHOST,
                isEnabled: this.ready && !this.growBlocked && !this.dataBusy,
                onTap: (): void => {
                  this.applyLod(0);
                }
              })
                .layoutWeight(1)
              AppButton({
                label: 'LOD1',
                compact: true,
                variant: ButtonVariant.GHOST,
                isEnabled: this.ready && !this.growBlocked && !this.dataBusy,
                onTap: (): void => {
                  this.applyLod(1);
                }
              })
                .layoutWeight(1)
              AppButton({
                label: 'LOD2',
                compact: true,
                variant: ButtonVariant.GHOST,
                isEnabled: this.ready && !this.growBlocked && !this.dataBusy,
                onTap: (): void => {
                  this.applyLod(2);
                }
              })
                .layoutWeight(1)
              AppButton({
                label: '空态',
                compact: true,
                variant: ButtonVariant.GHOST,
                isEnabled: this.ready && !this.growBlocked && !this.dataBusy,
                onTap: (): void => {
                  this.previewEmpty();
                }
              })
                .layoutWeight(1)
            }
            .width('100%')
          }
          .width('100%')
          .margin({ top: ThemeSpace.SECTION })
        }

        Row().height(this.bottomPadding())
      }
      .width('100%')
      .height('100%')
      .hitTestBehavior(HitTestMode.Transparent)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeColor.BG_ROOT)
    .backgroundImage($r('app.media.god_cloud_bg'))
    .backgroundImageSize(ImageSize.Cover)
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      this.handleAreaChange(newArea);
    })
    .onAxisEvent((event: AxisEvent) => {
      this.handleAxisZoom(event);
    })
    .gesture(
      GestureGroup(GestureMode.Parallel,
        TapGesture({ count: 1, fingers: 1 })
          .onAction((event: GestureEvent) => {
            if (event.fingerList.length > 0) {
              this.handleTap(event.fingerList[0].localX, event.fingerList[0].localY);
            }
          }),
        PanGesture({ fingers: 1, direction: PanDirection.All, distance: 4 })
          .onActionStart(() => {
            this.handlePanStart();
          })
          .onActionUpdate((event: GestureEvent) => {
            this.handlePanUpdate(event.offsetX, event.offsetY);
          })
          .onActionEnd(() => {
            this.handleGestureEnd();
          })
          .onActionCancel(() => {
            this.handleGestureEnd();
          }),
        PinchGesture({ fingers: 2 })
          .onActionStart(() => {
            this.handleGestureStart();
          })
          .onActionUpdate((event: GestureEvent) => {
            this.handlePinchUpdate(event.scale);
          })
          .onActionEnd(() => {
            this.handleGestureEnd();
          })
          .onActionCancel(() => {
            this.handleGestureEnd();
          })
      )
    )
  }
}
