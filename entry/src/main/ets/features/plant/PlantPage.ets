// M4 种花页：四模式创建（每日唯一）+ 今日已种花 + 进度推进 + 备注编辑。
// 只读 Repository 接口；写盘只经 planPlantSubmit / planNoteEdit 的计划结果。
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppBackground } from '../../components/AppBackground';
import { AppButton } from '../../components/AppButton';
import { EmptyState } from '../../components/EmptyState';
import { NavBackButton } from '../../components/NavBackButton';
import { SoftCard } from '../../components/SoftCard';
import { DataService } from '../../core/DataService';
import { DialogManager, DialogOptions } from '../../core/DialogManager';
import { NavigationController } from '../../core/NavigationController';
import { RouteName } from '../../core/RouteTable';
import { SafeArea, SafeAreaInsets } from '../../core/SafeArea';
import {
  ThemeColor,
  ThemeDuration,
  ThemeFont,
  ThemePaper,
  ThemeRadius,
  ThemeShadow,
  ThemeSpace
} from '../../core/Theme';
import {
  CatalogEntry,
  DailyTask,
  DayMode,
  DayRecord,
  DayStatus,
  DEFAULT_MOOD_PALETTE,
  Habit,
  LIST_MAX_COUNT,
  MoodOption,
  NOTE_MAX_LENGTH,
  Settings,
  Wallet,
  createDefaultSettings
} from '../../data/Dto';
import { flowerContentOf } from '../../data/FlowerDefs';
import { IDataRepository } from '../../data/RepositoryPort';
import { toDayKey, prevDayKey } from '../../domain/dateKey';
import { dayTitleOf, flowerColorNameOf } from '../../domain/flowerText';
import { monthPaletteFor } from '../../domain/flowerPick';
import { PlantError } from '../../domain/planting';
import { computeStreak, StreakState } from '../../domain/streak';
import { normalizeNote } from '../../domain/text';
import { CardBridge } from '../card/CardBridge';
import { ReminderService } from '../settings/ReminderService';
import { GrowRequest } from '../shell/pure/growRequest';
import {
  colorIdForPlant,
  PLANT_COLOR_DEFAULT,
  PlantContext,
  PlantSubmitPlan,
  planNoteEdit,
  planPlantSubmit,
  previewFlower
} from './pure/plantFlow';
import {
  PlantCheckItem,
  PlantCheckRow,
  PlantExistingCard,
  PlantMoodRow,
  PlantSectionLabel,
  PlantStageMark,
  plantModeLabel,
  plantStatusLabel
} from './PlantWidgets';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';
const DIALOG_TOKEN: string = 'plant';

const TEXT_TITLE: string = '今日种花';
const TEXT_PLANT: string = '种下今日的花';
const TEXT_UPDATE: string = '更新进度';
const TEXT_SAVE_NOTE: string = '保存';
const TEXT_NOTE_SECTION: string = '备注';
const TEXT_NOTE_HINT: string = '备注改动需要点「保存」';
const NOTE_PLACEHOLDER: string = '写下今天发生的事…（可选）';
/** 05b 已种花态：卡片上移到 151，备注区与卡片之间留 65。 */
const EXISTING_CARD_TOP_VP: number = 63;
const EXISTING_NOTE_GAP_VP: number = 49;
/** 05a/05b 新版备注框：整块奶油纸，高 74、圆角 20。 */
const NOTE_INPUT_HEIGHT_VP: number = 74;
const NOTE_SAVE_WIDTH_VP: number = 76;
const TEXT_RECORDED: string = '已记录';
const TEXT_NOTE_SAVED: string = '已保存';
const TEXT_NOTE_UNCHANGED: string = '备注未变化';
const TEXT_SAVE_FAILED: string = '保存失败，请重试';
const TEXT_NO_PROGRESS: string = '至少完成 1 项才能种花';
const TEXT_EMPTY_SNAPSHOT: string = '请先在设置中添加习惯/任务';
const TEXT_STALE_DAY: string = '日期已变化，请返回重试';
const TEXT_CHECKIN_HINT: string = '点下方按钮，种下今天的一朵花。';
const TEXT_ADD_FIRST: string = '先添加 1 项配置，再回来种花';
const TEXT_GOTO_SETTINGS: string = '去设置';
const TEXT_EMPTY_HABIT: string = '还没有启用的习惯';
const TEXT_EMPTY_TASK: string = '还没有启用的任务';
const TEXT_REMOVED_HABIT: string = '已移除的习惯';
const TEXT_REMOVED_TASK: string = '已移除的任务';
const TEXT_HABIT_SECTION: string = '选择今日完成的习惯';
const TEXT_TASK_SECTION: string = '选择今日完成的任务';
const TEXT_MOOD_SECTION: string = '今天的心情';
const DIALOG_TITLE: string = '提示';
const DIALOG_CONFIRM: string = '好';

function copyIds(ids: string[]): string[] {
  const out: string[] = [];
  for (const id of ids) {
    out.push(id);
  }
  return out;
}

function containsId(ids: string[], id: string): boolean {
  return ids.indexOf(id) >= 0;
}

function removeId(ids: string[], id: string): string[] {
  const out: string[] = [];
  for (const item of ids) {
    if (item !== id) {
      out.push(item);
    }
  }
  return out;
}

/**
 * 种花页：按 settings.currentMode 创建当日花；已有记录时锁定模式，
 * 只允许推进快照进度与编辑备注，绝不创建第二朵。
 */
@Component
export struct PlantPage {
  /** F1 补种/改备注目标日期；空串 = 今天。 */
  targetDayKey: string = '';

  @State settings: Settings = createDefaultSettings();
  @State existing: DayRecord | null = null;
  @State completedIds: string[] = [];
  @State moodId: string = '';
  @State note: string = '';
  @State fertilizer: number = 0;
  @State streakDays: number = 0;
  @State busy: boolean = false;
  /** 备注输入聚焦态：聚焦时描边换薄荷绿。 */
  @State noteFocused: boolean = false;
  @State hint: string = '';
  @State insets: SafeAreaInsets = new SafeAreaInsets();
  /** 机制预览：只显示花色，不提前泄露花种。 */
  @State previewColorId: string = PLANT_COLOR_DEFAULT;

  onGrowRequest: (request: GrowRequest) => void = (_request: GrowRequest): void => {
  };

  private readonly dialog: DialogManager = DialogManager.getInstance();
  private readonly nav: NavigationController = NavigationController.getInstance();
  private noticeSeq: number = 0;

  aboutToAppear(): void {
    this.dialog.attach(this.getUIContext(), DIALOG_TOKEN);
    this.measureSafeArea();
    this.loadAll(true);
    hilog.info(DOMAIN, TAG, '[GOD] plant page attach token=%{public}s', DIALOG_TOKEN);
  }

  aboutToDisappear(): void {
    // 页面销毁时不得留下无主弹窗（与花园/探针页同一收口）。
    this.dialog.dismissAll();
    this.dialog.detach(DIALOG_TOKEN);
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] plant page unmount');
  }

  private async measureSafeArea(): Promise<void> {
    this.insets = await SafeArea.measure(this.getUIContext());
  }

  // ---------------------------------------------------------------- 数据读取

  private loadAll(initial: boolean): void {
    const repo: IDataRepository | null = DataService.getRepository();
    if (repo === null) {
      this.hint = TEXT_SAVE_FAILED;
      hilog.warn(DOMAIN, TAG, '%{public}s', '[GOD] plant load skipped, repository missing');
      return;
    }
    this.settings = repo.getSettings();
    this.fertilizer = repo.getWallet().fertilizer;
    const todayKey: string = toDayKey(new Date());
    const targetKey: string = this.resolvedTargetKey(todayKey);
    const loaded: DayRecord | null = repo.getDay(targetKey);
    try {
      const streak: StreakState = computeStreak(repo.listDays(), prevDayKey(todayKey));
      this.streakDays = streak.current;
    } catch (err) {
      this.streakDays = 0;
      hilog.warn(DOMAIN, TAG, '[GOD] plant streak failed: %{public}s', (err as Error).message);
    }
    const previousIdentity: string = this.existingIdentity();
    this.existing = loaded;
    if (initial || previousIdentity !== this.existingIdentity()) {
      this.resetInputs();
    }
    this.refreshPreview(repo);
    hilog.info(DOMAIN, TAG,
      '[GOD] plant load target=%{public}s mode=%{public}s existing=%{public}s backfill=%{public}s records=%{public}d',
      targetKey, this.settings.currentMode, `${loaded !== null}`, `${this.isBackfill()}`,
      repo.listDays().length);
  }

  /** 目标日期：构造参数优先；非法/未来回落到今天（UI 只在合法分支打开）。 */
  private resolvedTargetKey(todayKey: string): string {
    if (this.targetDayKey.length === 10 && this.targetDayKey <= todayKey) {
      return this.targetDayKey;
    }
    return todayKey;
  }

  private isBackfill(): boolean {
    return this.resolvedTargetKey(toDayKey(new Date())) !== toDayKey(new Date());
  }

  /** 预览只算花色（花种在提交时定），随心情/勾选变化刷新。 */
  private refreshPreview(repo: IDataRepository): void {
    if (this.existing !== null) {
      return;
    }
    const ctx: PlantContext = {
      settings: this.settings,
      existing: null,
      completedIds: copyIds(this.completedIds),
      moodId: this.creationMoodId(),
      note: this.note,
      nowMs: Date.now(),
      targetDayKey: this.resolvedTargetKey(toDayKey(new Date()))
    };
    try {
      this.previewColorId = previewFlower(ctx, repo.getCatalog(), repo.listDays()).colorId;
    } catch (err) {
      this.previewColorId = PLANT_COLOR_DEFAULT;
      hilog.warn(DOMAIN, TAG, '[GOD] plant preview failed: %{public}s', (err as Error).message);
    }
  }

  private refreshPreviewFromRepo(): void {
    const repo: IDataRepository | null = DataService.getRepository();
    if (repo !== null) {
      this.refreshPreview(repo);
    }
  }

  private existingIdentity(): string {
    const existing: DayRecord | null = this.existing;
    if (existing === null) {
      return '';
    }
    return `${existing.dateKey}:${existing.createdAt}:${existing.mode}`;
  }

  /** 初始化/换日时按既有记录重置输入；同一条记录返回页面时保留用户草稿。 */
  private resetInputs(): void {
    const existing: DayRecord | null = this.existing;
    if (existing === null) {
      this.completedIds = [];
      this.moodId = this.firstMoodId();
      this.note = '';
      return;
    }
    this.completedIds = copyIds(existing.completedIds);
    this.moodId = existing.moodId === null ? this.firstMoodId() : existing.moodId;
    this.note = existing.note;
  }

  private palette(): MoodOption[] {
    return this.settings.moodPalette.length > 0 ? this.settings.moodPalette : DEFAULT_MOOD_PALETTE;
  }

  private firstMoodId(): string {
    const palette: MoodOption[] = this.palette();
    return palette.length > 0 ? palette[0].id : DEFAULT_MOOD_PALETTE[0].id;
  }

  // ---------------------------------------------------------------- 展示派生

  private formMode(): DayMode {
    const existing: DayRecord | null = this.existing;
    return existing === null ? this.settings.currentMode : existing.mode;
  }

  private isProgressMode(): boolean {
    const existing: DayRecord | null = this.existing;
    if (existing === null) {
      return false;
    }
    return existing.mode === 'habit' || existing.mode === 'task';
  }

  private recordFlowerName(): string {
    const existing: DayRecord | null = this.existing;
    return existing === null ? '' : flowerContentOf(existing.flowerId).name;
  }

  private recordFlowerMeaning(): string {
    const existing: DayRecord | null = this.existing;
    return existing === null ? '' : flowerContentOf(existing.flowerId).meaning;
  }

  private recordModeLabel(): string {
    return plantModeLabel(this.formMode());
  }

  private recordStage(): number {
    const existing: DayRecord | null = this.existing;
    return existing === null ? 0 : existing.stage;
  }

  private recordStatus(): DayStatus {
    const existing: DayRecord | null = this.existing;
    return existing === null ? 'growing' : existing.status;
  }

  private recordStatusLabel(): string {
    return plantStatusLabel(this.recordStatus());
  }

  private recordColorId(): string {
    const existing: DayRecord | null = this.existing;
    return existing === null ? PLANT_COLOR_DEFAULT : existing.colorId;
  }

  private recordProgressText(): string {
    const existing: DayRecord | null = this.existing;
    if (existing === null) {
      return '';
    }
    if (existing.mode !== 'habit' && existing.mode !== 'task') {
      return '';
    }
    return `${existing.completedIds.length}/${existing.totalCount}`;
  }

  private progressTotal(): number {
    const existing: DayRecord | null = this.existing;
    return existing === null ? 0 : existing.totalCount;
  }

  private progressSectionTitle(): string {
    return this.formMode() === 'habit' ? TEXT_HABIT_SECTION : TEXT_TASK_SECTION;
  }

  private creationTitle(): string {
    return this.isBackfill() ? '补记这一天的花苞' : '今天的花苞';
  }

  private creationSubtitle(): string {
    if (this.isBackfill()) {
      return '补记不预告花种 · 花色按目标日期决定';
    }
    const mode: DayMode = this.settings.currentMode;
    if (mode === 'habit') {
      return '勾选今天完成的习惯，种子会按进度长大。';
    }
    if (mode === 'task') {
      return '勾选今天完成的任务，种子会按进度长大。';
    }
    if (mode === 'mood') {
      return '选一种心情，开出属于它的颜色。';
    }
    return TEXT_CHECKIN_HINT;
  }

  private previewColorName(): string {
    return flowerColorNameOf(this.previewColorId);
  }

  private previewPaletteText(): string {
    const palette: string[] = monthPaletteFor(this.resolvedTargetKey(toDayKey(new Date())));
    const names: string[] = [];
    for (const colorId of palette) {
      names.push(flowerColorNameOf(colorId));
    }
    return names.join(' / ');
  }

  private creationMoodId(): string | null {
    if (this.settings.currentMode !== 'mood') {
      return null;
    }
    return this.moodId.length > 0 ? this.moodId : null;
  }

  private creationColorId(): string {
    return this.previewColorId.length > 0 ? this.previewColorId :
      colorIdForPlant(this.settings.currentMode, this.settings, this.completedIds,
        this.creationMoodId());
  }

  private creationSectionTitle(): string {
    return this.settings.currentMode === 'habit' ? TEXT_HABIT_SECTION : TEXT_TASK_SECTION;
  }

  private creationEmptyTitle(): string {
    return this.settings.currentMode === 'habit' ? TEXT_EMPTY_HABIT : TEXT_EMPTY_TASK;
  }

  private isCompleted(id: string): boolean {
    return containsId(this.completedIds, id);
  }

  /** 当前可见条目里的完成数：避免设置变更后出现 5/4 这类越界读数。 */
  private selectedCount(items: PlantCheckItem[]): number {
    let count: number = 0;
    for (const item of items) {
      if (this.isCompleted(item.id)) {
        count += 1;
      }
    }
    return count;
  }

  private isLockedCompleted(id: string): boolean {
    const existing: DayRecord | null = this.existing;
    if (existing === null || !this.isCompleted(id)) {
      return false;
    }
    return containsId(existing.completedIds, id);
  }

  // ---------------------------------------------------------------- 条目快照

  /** 创建态：当前模式启用项按 order 升序，最多 LIST_MAX_COUNT 项。 */
  private creationItems(): PlantCheckItem[] {
    const items: PlantCheckItem[] = [];
    const mode: DayMode = this.settings.currentMode;
    if (mode === 'habit') {
      const habits: Habit[] = [];
      for (const habit of this.settings.habits) {
        habits.push(habit);
      }
      habits.sort((a: Habit, b: Habit): number => a.order - b.order);
      for (const habit of habits) {
        if (!habit.enabled) {
          continue;
        }
        if (items.length >= LIST_MAX_COUNT) {
          break;
        }
        items.push(new PlantCheckItem(habit.id, habit.name, habit.colorId));
      }
      return items;
    }
    if (mode === 'task') {
      const tasks: DailyTask[] = [];
      for (const task of this.settings.tasks) {
        tasks.push(task);
      }
      tasks.sort((a: DailyTask, b: DailyTask): number => a.order - b.order);
      for (const task of tasks) {
        if (!task.enabled) {
          continue;
        }
        if (items.length >= LIST_MAX_COUNT) {
          break;
        }
        items.push(new PlantCheckItem(task.id, task.name, task.colorId));
      }
    }
    return items;
  }

  /** 既有记录：展示其锁定快照，不再读当前设置中的启用项。 */
  private progressItems(): PlantCheckItem[] {
    const existing: DayRecord | null = this.existing;
    if (existing === null) {
      return [];
    }
    const ids: string[] = existing.mode === 'habit' ? existing.habitIds : existing.taskIds;
    const items: PlantCheckItem[] = [];
    for (const id of ids) {
      items.push(this.checkItemForId(existing.mode, id));
    }
    return items;
  }

  private checkItemForId(mode: DayMode, id: string): PlantCheckItem {
    if (mode === 'habit') {
      for (const habit of this.settings.habits) {
        if (habit.id === id) {
          return new PlantCheckItem(id, habit.name, habit.colorId);
        }
      }
      return new PlantCheckItem(id, TEXT_REMOVED_HABIT, PLANT_COLOR_DEFAULT);
    }
    for (const task of this.settings.tasks) {
      if (task.id === id) {
        return new PlantCheckItem(id, task.name, task.colorId);
      }
    }
    return new PlantCheckItem(id, TEXT_REMOVED_TASK, PLANT_COLOR_DEFAULT);
  }

  // ---------------------------------------------------------------- 交互

  private toggleItem(id: string): void {
    if (this.busy) {
      return;
    }
    // 既有记录的完成集只增不减（domain/planting.advanceDay 取并集）。
    if (this.isLockedCompleted(id)) {
      return;
    }
    if (this.isCompleted(id)) {
      this.completedIds = removeId(this.completedIds, id);
      this.refreshPreviewFromRepo();
      return;
    }
    const next: string[] = copyIds(this.completedIds);
    next.push(id);
    this.completedIds = next;
    this.refreshPreviewFromRepo();
    hilog.info(DOMAIN, TAG, '[GOD] plant pick id=%{public}s count=%{public}d', id, next.length);
  }

  private canSubmit(): boolean {
    if (this.busy || this.existing !== null) {
      return false;
    }
    const mode: DayMode = this.settings.currentMode;
    if (mode === 'checkin' || mode === 'mood') {
      return true;
    }
    return this.selectedCount(this.creationItems()) > 0;
  }

  private hasNewCompletion(): boolean {
    const existing: DayRecord | null = this.existing;
    if (existing === null) {
      return false;
    }
    for (const id of this.completedIds) {
      if (!containsId(existing.completedIds, id)) {
        return true;
      }
    }
    return false;
  }

  private canUpdateProgress(): boolean {
    if (this.busy || this.existing === null) {
      return false;
    }
    return this.completedIds.length > 0 && this.hasNewCompletion();
  }

  private noteChanged(): boolean {
    const existing: DayRecord | null = this.existing;
    if (existing === null) {
      return false;
    }
    return normalizeNote(this.note) !== existing.note;
  }

  private goBack(): void {
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] plant back to previous');
    this.nav.pop();
  }

  private openSettings(): void {
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] plant go settings');
    this.nav.push(RouteName.SETTINGS);
  }

  private showNotice(message: string): void {
    this.noticeSeq += 1;
    const options: DialogOptions = new DialogOptions();
    options.key = `plant-notice-${this.noticeSeq}-${Date.now()}`;
    options.title = DIALOG_TITLE;
    options.message = message;
    options.primaryText = DIALOG_CONFIRM;
    options.hasSecondary = false;
    options.dismissOnMask = true;
    this.dialog.show(options);
  }

  private describeError(err: Error): string {
    const code: string = err instanceof PlantError ? err.code : '';
    if (code === 'no-progress') {
      return TEXT_NO_PROGRESS;
    }
    if (code === 'empty-snapshot') {
      return TEXT_EMPTY_SNAPSHOT;
    }
    if (code === 'stale-day') {
      return TEXT_STALE_DAY;
    }
    return TEXT_SAVE_FAILED;
  }

  // ---------------------------------------------------------------- 提交

  private async submit(): Promise<void> {
    if (this.busy) {
      return;
    }
    const repo: IDataRepository | null = DataService.getRepository();
    if (repo === null) {
      this.hint = TEXT_SAVE_FAILED;
      this.showNotice(TEXT_SAVE_FAILED);
      return;
    }
    this.busy = true;
    this.hint = '';
    const nowMs: number = Date.now();
    const todayKey: string = toDayKey(new Date(nowMs));
    hilog.info(DOMAIN, TAG,
      '[GOD] plant submit start day=%{public}s mode=%{public}s existing=%{public}s',
      todayKey, this.formMode(), `${this.existing !== null}`);
    try {
      const ctx: PlantContext = {
        settings: this.settings,
        existing: this.existing,
        completedIds: copyIds(this.completedIds),
        moodId: this.creationMoodId(),
        note: this.note,
        nowMs: nowMs,
        targetDayKey: this.resolvedTargetKey(todayKey)
      };
      const wallet: Wallet = repo.getWallet();
      const catalog: CatalogEntry[] = repo.getCatalog();
      const records: DayRecord[] = repo.listDays();
      const plan: PlantSubmitPlan = planPlantSubmit(ctx, wallet, catalog, records);

      if (plan.nextWallet !== null) {
        await repo.saveWallet(plan.nextWallet);
      }
      if (plan.catalog !== null) {
        await repo.saveCatalog(plan.catalog);
      }
      const wroteRecord: boolean = plan.result.created || plan.result.changed;
      if (wroteRecord) {
        await repo.saveDay(plan.result.record);
      }
      // 立即落盘：写盘失败时 Repository 回滚内存，页面不能继续播生长。
      await repo.flush();
      if (wroteRecord) {
        const saved: DayRecord = plan.result.record;
        this.existing = saved;
        this.completedIds = copyIds(saved.completedIds);
        this.note = saved.note;
        if (saved.moodId !== null) {
          this.moodId = saved.moodId;
        }
        // 今天已有记录 → 当晚不再提醒；卡片同步刷新。失败只记日志。
        const context: common.Context = this.getUIContext().getHostContext() as common.Context;
        CardBridge.refreshAll(repo).catch((err: Error) => {
          hilog.warn(DOMAIN, TAG, '[GOD] plant card refresh failed: %{public}s', err.message);
        });
        ReminderService.rearm(repo, context).catch((err: Error) => {
          hilog.warn(DOMAIN, TAG, '[GOD] plant reminder rearm failed: %{public}s', err.message);
        });
      }
      this.fertilizer = repo.getWallet().fertilizer;
      this.busy = false;
      hilog.info(DOMAIN, TAG,
        '[GOD] plant submit ok day=%{public}s stage=%{public}d status=%{public}s grow=%{public}s',
        plan.result.record.dateKey, plan.result.record.stage, plan.result.record.status,
        plan.grow === null ? 'none' : plan.grow.mode);
      if (plan.grow !== null) {
        const request: GrowRequest = {
          dayKey: plan.grow.dayKey,
          mode: plan.grow.mode,
          unlocks: plan.newlyUnlocked
        };
        this.onGrowRequest(request);
        return;
      }
      this.hint = TEXT_RECORDED;
      this.showNotice(TEXT_RECORDED);
    } catch (err) {
      this.busy = false;
      const message: string = this.describeError(err as Error);
      hilog.error(DOMAIN, TAG, '[GOD] plant submit failed: %{public}s', (err as Error).message);
      this.loadAll(false);
      this.hint = message;
      this.showNotice(message);
    }
  }

  private async saveNote(): Promise<void> {
    if (this.busy) {
      return;
    }
    const existing: DayRecord | null = this.existing;
    const repo: IDataRepository | null = DataService.getRepository();
    if (existing === null || repo === null) {
      this.hint = TEXT_SAVE_FAILED;
      this.showNotice(TEXT_SAVE_FAILED);
      return;
    }
    const next: DayRecord | null = planNoteEdit(existing, this.note, Date.now());
    if (next === null) {
      this.hint = TEXT_NOTE_UNCHANGED;
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] plant note unchanged, skip write');
      return;
    }
    this.busy = true;
    try {
      await repo.saveDay(next);
      await repo.flush();
      this.existing = next;
      this.note = next.note;
      this.hint = '';
      this.busy = false;
      hilog.info(DOMAIN, TAG, '[GOD] plant note saved day=%{public}s', next.dateKey);
      this.showNotice(TEXT_NOTE_SAVED);
    } catch (err) {
      this.busy = false;
      hilog.error(DOMAIN, TAG, '[GOD] plant note save failed: %{public}s', (err as Error).message);
      this.hint = TEXT_SAVE_FAILED;
      this.showNotice(TEXT_SAVE_FAILED);
    }
  }

  private handleBack(): boolean {
    if (this.dialog.isOpen()) {
      this.dialog.dismissTop('返回键');
      return true;
    }
    this.nav.pop();
    return true;
  }

  private pageTitle(): string {
    if (!this.isBackfill()) {
      return TEXT_TITLE;
    }
    const target: string = this.resolvedTargetKey(toDayKey(new Date()));
    return `补种 ${Number(target.substring(5, 7))} 月 ${Number(target.substring(8, 10))} 日`;
  }

  private plantButtonText(): string {
    return this.isBackfill() ? '补下这一天的花' : TEXT_PLANT;
  }

  private targetFullLabel(): string {
    return dayTitleOf(this.resolvedTargetKey(toDayKey(new Date())));
  }

  private headerSubtitle(): string {
    if (this.isBackfill()) {
      return this.existing === null ? '补记 · 不改动已种的花' : '补记 · 可补充备注';
    }
    if (this.existing !== null) {
      return '今日已种下，可更新进度或补充备注';
    }
    const mode: DayMode = this.settings.currentMode;
    if (mode === 'habit') {
      return '完成习惯后，种下今天的花';
    }
    if (mode === 'task') {
      return '完成任务后，种下今天的花';
    }
    if (mode === 'mood') {
      return '记录此刻心情，看看今天开出什么颜色';
    }
    return '一键打卡，种下今天的花';
  }

  private mySectionTitle(): string {
    return this.settings.currentMode === 'habit' ? '我的习惯' : '我的任务';
  }

  private moodGridHeight(): number {
    const rows: number = Math.ceil(this.palette().length / 3);
    if (rows <= 0) {
      return 0;
    }
    return rows * 50 + (rows - 1) * ThemeSpace.LG;
  }

  @Builder
  backButton() {
    NavBackButton({
      onTap: (): void => {
        this.goBack();
      }
    })
  }

  @Builder
  modeTag() {
    Text(this.isBackfill() ? '补记' : plantModeLabel(this.formMode()))
      .fontSize(ThemeFont.MICRO)
      .fontColor(ThemeColor.TEXT_ON_PRIMARY)
      .padding({
        left: ThemeSpace.SECTION,
        right: ThemeSpace.SECTION,
        top: ThemeSpace.MD,
        bottom: ThemeSpace.MD
      })
      .backgroundColor(ThemeColor.PRIMARY)
      .borderRadius(ThemeRadius.PILL)
  }

  /**
   * 05a/05b 共用的备注区：标题行 + 整块奶油纸输入框 + 右下保存。
   * 创建态没有既有记录，保存按钮保持禁用，备注随「种下今日的花」一起提交。
   */
  @Builder
  noteEditor(isExisting: boolean) {
    Column({ space: 18 }) {
      Row() {
        Text(TEXT_NOTE_SECTION)
          .fontSize(ThemeFont.LABEL)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.TEXT_SECONDARY)
        Blank()
        Text(`${this.note.length} / ${NOTE_MAX_LENGTH}`)
          .fontSize(ThemeFont.MICRO)
          .fontColor(ThemeColor.TEXT_FAINT)
      }
      .width('100%')

      TextInput({ text: this.note, placeholder: NOTE_PLACEHOLDER })
        .maxLength(NOTE_MAX_LENGTH)
        .height(NOTE_INPUT_HEIGHT_VP)
        .width('100%')
        .fontSize(ThemeFont.BODY)
        .fontColor(ThemeColor.TEXT_PRIMARY)
        .caretColor(ThemeColor.PRIMARY_DEEP)
        .placeholderColor(ThemeColor.TEXT_DIM)
        .backgroundColor(ThemeColor.CREAM_CARD)
        .borderRadius(ThemeRadius.CARD)
        .border({
          width: this.noteFocused ? 1.5 : 1,
          color: this.noteFocused ? ThemeColor.MINT : ThemeColor.BORDER_SOFT
        })
        .shadow(ThemeShadow.PAPER)
        .padding({ left: ThemeSpace.SECTION, right: ThemeSpace.SECTION })
        .onFocus(() => {
          this.noteFocused = true;
        })
        .onBlur(() => {
          this.noteFocused = false;
        })
        .onChange((value: string): void => {
          this.note = value;
        })

      Row() {
        Blank()
        AppButton({
          label: TEXT_SAVE_NOTE,
          compact: true,
          isEnabled: isExisting && this.noteChanged() && !this.busy,
          onTap: (): void => {
            this.saveNote();
          }
        })
          .width(NOTE_SAVE_WIDTH_VP)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  // ---------------------------------------------------------------- 布局

  build() {
    NavDestination() {
      Column() {
        Row({ space: ThemeSpace.MD }) {
          this.backButton()
          Text(this.pageTitle())
            .fontSize(ThemeFont.TITLE)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColor.TEXT_PRIMARY)
            .layoutWeight(1)
          this.modeTag()
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: ThemeSpace.PAGE, right: ThemeSpace.PAGE, top: ThemeSpace.LG })
        .zIndex(2)

        Text(this.headerSubtitle())
          .fontSize(ThemeFont.CAPTION)
          .fontColor(ThemeColor.TEXT_MUTED)
          .width('100%')
          .padding({ left: ThemeSpace.PAGE, right: ThemeSpace.PAGE, top: ThemeSpace.MD })

        Scroll() {
          Column({ space: ThemeSpace.SECTION }) {

            if (this.existing === null) {
              SoftCard({ contentPadding: ThemeSpace.SECTION }) {
                Row({ space: ThemeSpace.LG }) {
                  PlantStageMark({ stage: 0, colorId: this.creationColorId() })
                  Column({ space: ThemeSpace.XS }) {
                    Text(this.creationTitle())
                      .fontSize(ThemeFont.BODY)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(ThemeColor.TEXT_PRIMARY)
                      .width('100%')
                    Text(`${this.isBackfill() ? '花色' : '今天的花色'}：${this.previewColorName()}`)
                      .fontSize(ThemeFont.LABEL)
                      .fontColor(ThemeColor.TEXT_SECONDARY)
                      .width('100%')
                    Text(`${this.resolvedTargetKey(toDayKey(new Date())).substring(5, 7)} 月色系 · ` +
                      this.previewPaletteText())
                      .fontSize(ThemeFont.MICRO)
                      .fontColor(ThemeColor.TEXT_FAINT)
                      .width('100%')
                    Text(this.creationSubtitle())
                      .fontSize(ThemeFont.CAPTION)
                      .fontColor(ThemeColor.TEXT_MUTED)
                      .width('100%')
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)
                }
                .width('100%')
              }
            } else {
              PlantExistingCard({
                flowerName: this.recordFlowerName(),
                colorName: flowerColorNameOf(this.recordColorId()),
                flowerMeaning: this.recordFlowerMeaning(),
                heading: this.isBackfill() ? '补记 · 已种下' : '今日已种花，明天再来',
                modeLabel: this.recordModeLabel(),
                stage: this.recordStage(),
                statusLabel: this.recordStatusLabel(),
                colorId: this.recordColorId(),
                progressText: this.recordProgressText(),
                note: ''
              })
            }

            if (this.existing !== null && this.formMode() !== this.settings.currentMode) {
              // 设置里的模式切换只影响之后创建的花，今日花保持种下时的模式。
              Text(`今日已按「${plantModeLabel(this.formMode())}」种下，设置改动从明天生效`)
                .fontSize(ThemeFont.MICRO)
                .fontColor(ThemeColor.TEXT_FAINT)
                .width('100%')
            }

            if (this.existing === null) {
              if (this.settings.currentMode === 'habit' || this.settings.currentMode === 'task') {
                if (this.creationItems().length === 0) {
                  EmptyState({
                    title: this.creationEmptyTitle(),
                    description: TEXT_ADD_FIRST,
                    actionLabel: TEXT_GOTO_SETTINGS,
                    onAction: (): void => {
                      this.openSettings();
                    }
                  })
                } else {
                  PlantSectionLabel({
                    text: this.mySectionTitle(),
                    hint: `已完成 ${this.selectedCount(this.creationItems())} / ${this.creationItems().length}`
                  })
                  Column({ space: ThemeSpace.SM }) {
                    ForEach(this.creationItems(), (item: PlantCheckItem) => {
                      PlantCheckRow({
                        title: item.name,
                        colorId: item.colorId,
                        selected: this.isCompleted(item.id),
                        onToggle: (): void => {
                          this.toggleItem(item.id);
                        }
                      })
                    }, (item: PlantCheckItem) => `${item.id}:${this.isCompleted(item.id)}`)
                  }
                  .width('100%')
                  Row() {
                    Text(`＋ 添加${this.settings.currentMode === 'habit' ? '习惯' : '任务'}`)
                      .fontSize(ThemeFont.LABEL)
                      .fontColor(ThemeColor.TEXT_MUTED)
                  }
                  .width('100%')
                  .height(46)
                  .justifyContent(FlexAlign.Center)
                  .border({ width: 1, color: ThemeColor.BORDER, style: BorderStyle.Dashed })
                  .borderRadius(ThemeRadius.LG)
                  .onClick(() => {
                    this.openSettings();
                  })
                  if (this.selectedCount(this.creationItems()) === 0) {
                    Text(TEXT_NO_PROGRESS)
                      .fontSize(ThemeFont.MICRO)
                      .fontColor(ThemeColor.TEXT_FAINT)
                      .width('100%')
                  }
                }
              } else if (this.settings.currentMode === 'mood') {
                Grid() {
                  ForEach(this.palette(), (mood: MoodOption) => {
                    GridItem() {
                      PlantMoodRow({
                        title: mood.name,
                        colorId: mood.colorId,
                        selected: this.moodId === mood.id,
                        onSelect: (): void => {
                          this.moodId = mood.id;
                          this.refreshPreviewFromRepo();
                        }
                      })
                    }
                    .height(50)
                  }, (mood: MoodOption) => `${mood.id}:${this.moodId === mood.id}`)
                }
                .width('100%')
                .height(this.moodGridHeight())
                .columnsTemplate('1fr 1fr 1fr')
                .columnsGap(ThemeSpace.LG)
                .rowsGap(ThemeSpace.LG)
                .scrollBar(BarState.Off)

                Text('心情颜色会决定今天的花色')
                  .fontSize(ThemeFont.MICRO)
                  .fontColor(ThemeColor.TEXT_MUTED)
                  .width('100%')

                Row() {
                  Text(TEXT_NOTE_SECTION)
                    .fontSize(ThemeFont.LABEL)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(ThemeColor.TEXT_SECONDARY)
                  Blank()
                  Text(`${this.note.length} / ${NOTE_MAX_LENGTH}`)
                    .fontSize(ThemeFont.MICRO)
                    .fontColor(ThemeColor.TEXT_FAINT)
                }
                .width('100%')

                TextArea({ text: this.note, placeholder: NOTE_PLACEHOLDER })
                  .maxLength(NOTE_MAX_LENGTH)
                  .height(120)
                  .fontSize(ThemeFont.BODY)
                  .fontColor(ThemeColor.TEXT_PRIMARY)
                  .caretColor(ThemeColor.PRIMARY_DEEP)
                  .placeholderColor(ThemeColor.TEXT_DIM)
                  .backgroundColor(ThemeColor.CREAM_CARD)
                  .borderRadius(ThemeRadius.INPUT)
                  .border({
                    width: this.noteFocused ? 1.5 : 1,
                    color: this.noteFocused ? ThemeColor.MINT : ThemeColor.BORDER_SOFT
                  })
                  .padding(ThemeSpace.SECTION)
                  .onFocus(() => {
                    this.noteFocused = true;
                  })
                  .onBlur(() => {
                    this.noteFocused = false;
                  })
                  .onChange((value: string): void => {
                    this.note = value;
                  })
              } else {
                Column({ space: ThemeSpace.LG }) {
                  Column({ space: ThemeSpace.XL }) {
                    Text(this.targetFullLabel())
                      .fontSize(ThemeFont.LABEL)
                      .fontColor(ThemeColor.TEXT_MUTED)
                      .width('100%')
                    Stack({ alignContent: Alignment.Center }) {
                      Circle({ width: 84, height: 84 })
                        .fill(ThemeColor.SUN)
                        .opacity(0.22)
                      Circle({ width: 56, height: 56 })
                        .fill(ThemeColor.SUN)
                      Circle({ width: 18, height: 18 })
                        .fill(ThemeColor.SUN_CORE)
                    }
                    .height(104)
                    Text('一键打卡，种下今天的花')
                      .fontSize(ThemeFont.HEADLINE)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(ThemeColor.TEXT_PRIMARY)
                    Text('每天一朵，花园会记得你的坚持')
                      .fontSize(ThemeFont.CAPTION)
                      .fontColor(ThemeColor.TEXT_MUTED)
                  }
                  .width('100%')
                  .alignItems(HorizontalAlign.Center)
                  .padding(ThemeSpace.SECTION)
                  .backgroundColor(ThemeColor.BG_SURFACE)
                  .borderRadius(ThemeRadius.LG)
                  .border({ width: 1, color: ThemeColor.BORDER_SOFT })

                  if (this.streakDays > 0) {
                    Text(`已连续 ${this.streakDays} 天 · 花肥 +1`)
                      .fontSize(ThemeFont.MICRO)
                      .fontColor(ThemeColor.TEXT_ON_PRIMARY)
                      .padding({
                        left: ThemeSpace.SECTION,
                        right: ThemeSpace.SECTION,
                        top: ThemeSpace.SM,
                        bottom: ThemeSpace.SM
                      })
                      .backgroundColor(ThemeColor.PRIMARY)
                      .borderRadius(ThemeRadius.PILL)
                  }
                }
                .width('100%')
                .alignItems(HorizontalAlign.Center)

                this.noteEditor(false)
              }

              if (this.settings.currentMode !== 'checkin') {
                AppButton({
                  label: this.plantButtonText(),
                  isEnabled: this.canSubmit(),
                  onTap: (): void => {
                    this.submit();
                  }
                })
                  .width('100%')
              }
            } else {
              if (this.isProgressMode()) {
                PlantSectionLabel({
                  text: this.progressSectionTitle(),
                  hint: `${this.completedIds.length}/${this.progressTotal()}`
                })
                Column({ space: ThemeSpace.SM }) {
                  ForEach(this.progressItems(), (item: PlantCheckItem) => {
                    PlantCheckRow({
                      title: item.name,
                      colorId: item.colorId,
                      selected: this.isCompleted(item.id),
                      locked: this.isLockedCompleted(item.id),
                      onToggle: (): void => {
                        this.toggleItem(item.id);
                      }
                    })
                  }, (item: PlantCheckItem) => `${item.id}:${this.isCompleted(item.id)}`)
                }
                .width('100%')
                AppButton({
                  label: TEXT_UPDATE,
                  isEnabled: this.canUpdateProgress(),
                  onTap: (): void => {
                    this.submit();
                  }
                })
                  .width('100%')
              }

              if (!this.isProgressMode()) {
                Row().height(EXISTING_NOTE_GAP_VP)
              }
              this.noteEditor(true)
              if (this.noteChanged()) {
                Text(TEXT_NOTE_HINT)
                  .fontSize(ThemeFont.MICRO)
                  .fontColor(ThemeColor.TEXT_FAINT)
                  .width('100%')
              }
            }

            if (this.hint.length > 0) {
              Text(this.hint)
                .fontSize(ThemeFont.CAPTION)
                .fontColor(ThemeColor.TEXT_SECONDARY)
                .width('100%')
                .padding({
                  left: ThemeSpace.XL,
                  right: ThemeSpace.XL,
                  top: ThemeSpace.LG,
                  bottom: ThemeSpace.LG
                })
                .backgroundColor(ThemeColor.BG_SURFACE_ALT)
                .borderRadius(ThemeRadius.SM)
            }
          }
          .width('100%')
          .padding({
            left: ThemeSpace.PAGE,
            right: ThemeSpace.PAGE,
            top: this.existing === null ? ThemeSpace.XXL : EXISTING_CARD_TOP_VP,
            bottom: ThemeSpace.PAGE
          })
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .clip(true)

        if (this.existing === null && this.settings.currentMode === 'checkin') {
          Column() {
            AppButton({
              label: this.plantButtonText(),
              isEnabled: this.canSubmit(),
              onTap: (): void => {
                this.submit();
              }
            })
              .width('100%')
          }
          .width('100%')
          .padding({
            left: ThemeSpace.PAGE,
            right: ThemeSpace.PAGE,
            bottom: ThemeSpace.SECTION
          })
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(ThemeColor.BG_ROOT)
      .backgroundImage($r('app.media.god_cloud_bg'))
      .backgroundImageSize(ImageSize.Cover)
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
      this.loadAll(false);
    })
    .onBackPressed((): boolean => {
      return this.handleBack();
    })
  }
}
