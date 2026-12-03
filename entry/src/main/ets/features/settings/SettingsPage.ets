// M4 设置页：模式 / 习惯 / 任务 / 心情映射 / 花肥 / 偏好 / 数据清除。
// 只依赖 Repository 接口与 settingsModel 纯函数；所有写入先构造新 Settings，
// saveSettings 成功后才替换 @State，失败保留旧状态并提示。
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppButton, ButtonVariant } from '../../components/AppButton';
import { NavBackButton } from '../../components/NavBackButton';
import { OptionChip } from '../../components/OptionChip';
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
  ThemeSpace
} from '../../core/Theme';
import {
  DailyTask,
  DayMode,
  Habit,
  LEDGER_MAX_ENTRIES,
  LIST_MAX_COUNT,
  MOOD_COLOR_IDS,
  MoodOption,
  Settings,
  Wallet,
  createDefaultSettings,
  createDefaultWallet
} from '../../data/Dto';
import { IDataRepository } from '../../data/RepositoryPort';
import {
  addHabit,
  addTask,
  HabitPatch,
  moveHabit,
  moveTask,
  removeHabit,
  removeTask,
  setMode,
  setOnboardingDone,
  SettingsError,
  setMoodColor,
  TaskPatch,
  updateHabit,
  updateTask
} from './pure/settingsModel';
import {
  habitItemRows,
  LedgerList,
  LedgerRowModel,
  LedgerRowSource,
  ledgerRowModels,
  SettingsItemList,
  SettingsRowSource,
  taskItemRows
} from './SettingsListViews';
import {
  ItemEditor,
  MoodMappingRow,
  PreferenceRow,
  SettingsStaticRow
} from './SettingsWidgets';
import { BackupCard } from './BackupCard';
import { ReminderResult, ReminderService } from './ReminderService';
import { reminderMinutesOf, reminderTimeLabel } from './pure/reminderPlan';
import {
  AiSettings,
  ReviewLength,
  ReviewTone,
  REVIEW_TONES,
  createDefaultAiSettings
} from '../../data/AiDto';
import { isKeyShapeValid, lengthLabelOf, maskApiKey, toneLabelOf } from '../../domain/aiReview';
import { CardBridge } from '../card/CardBridge';
import { toDayKey } from '../../domain/dateKey';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';
const DIALOG_TOKEN: string = 'settings';
const SHELL_RESET_KEY: string = 'god_shell_reset';

const TEXT_TITLE: string = '设置';
const TEXT_SAVE_FAILED: string = '保存失败，请重试';
const TEXT_CLEAR_FAILED: string = '清除失败，请重试';
const TEXT_REPO_MISSING: string = '数据未就绪';
const TEXT_NOT_FOUND: string = '未找到该项，请刷新后重试';
const TEXT_LIMIT: string = '最多 5 项';
const TEXT_INVALID_NAME: string = '名称需 1–20 字';
const TEXT_CLEAR_TITLE: string = '清除所有数据';
const TEXT_CLEAR_MESSAGE_FIRST: string = '将删除全部本地记录，且不可撤销';
const TEXT_CLEAR_MESSAGE_SECOND: string = '确认清除所有数据？此操作不可恢复';
const TEXT_CLEAR_BUTTON: string = '清除所有数据';
const TEXT_CLEAR_CONFIRM_ONE: string = '继续';
const TEXT_CLEAR_CONFIRM_TWO: string = '确认清除';
const TEXT_CANCEL: string = '取消';
const TEXT_SOUND_ON: string = '音效开关（音频待补）';
const TEXT_POWER_HINT: string = '省电模式（下次进入花园生效）';
const TEXT_REPLAY_ONBOARDING: string = '重看引导';
const TEXT_ONBOARDING_HINT: string = '重新播放 2 页引导，不改动已有记录';
const TEXT_REPLAY_STARTED: string = '正在重看引导';
const TEXT_REMINDER_OFF: string = '默认关 · 种完就停，不催断签';
const TEXT_REMINDER_ON: string = '每晚提醒 · 种完就停';
const TEXT_REMINDER_DENIED: string = '通知没有打开，请在系统设置中允许通知';
const REMINDER_MIN: number = 18 * 60;
const REMINDER_MAX: number = 23 * 60 + 30;
const REMINDER_STEP: number = 30;

/** 四模式选项：文案与说明集中定义，避免页面出现散落字符串。 */
class ModeChoice {
  readonly mode: DayMode;
  readonly label: string;
  readonly hint: string;

  constructor(mode: DayMode, label: string, hint: string) {
    this.mode = mode;
    this.label = label;
    this.hint = hint;
  }
}

const MODE_CHOICES: ModeChoice[] = [
  new ModeChoice('checkin', '每日打卡', '一键种下'),
  new ModeChoice('habit', '自定义习惯', '勾选完成项'),
  new ModeChoice('task', '每日任务', '勾选完成项'),
  new ModeChoice('mood', '心情记录', '按心情配色')
];

function settingsErrorText(err: Object): string {
  if (err instanceof SettingsError) {
    if (err.code === 'settings-limit') {
      return TEXT_LIMIT;
    }
    if (err.code === 'settings-invalid-name') {
      return TEXT_INVALID_NAME;
    }
    if (err.code === 'settings-not-found') {
      return TEXT_NOT_FOUND;
    }
  }
  return TEXT_SAVE_FAILED;
}

/** 偏好在 settingsModel 之外，单独构造新对象；不改入参也不共享可变引用。 */
function withPreferences(settings: Settings, soundOn: boolean, powerSave: boolean): Settings {
  return {
    currentMode: settings.currentMode,
    habits: settings.habits,
    tasks: settings.tasks,
    moodPalette: settings.moodPalette,
    soundOn: soundOn,
    powerSave: powerSave,
    onboardingDone: settings.onboardingDone,
    reminderOn: settings.reminderOn === true,
    reminderMinutes: settings.reminderMinutes,
    reminderId: settings.reminderId
  };
}

/**
 * 设置页。返回键：弹窗打开时只关弹窗，否则出栈。
 * 列表（习惯/任务/流水）全部 LazyForEach + cachedCount；行组件 @Reusable 完整重置。
 */
@Component
export struct SettingsPage {
  @State settings: Settings = createDefaultSettings();
  @State wallet: Wallet = createDefaultWallet();
  @State insets: SafeAreaInsets = new SafeAreaInsets();
  @State repoReady: boolean = false;
  @State hint: string = '';
  @State hintError: boolean = false;
  @State saving: boolean = false;
  @State clearing: boolean = false;
  /** 备份导出中：读快照不写存储，但与数据清除互斥，避免用户误操作。 */
  @State backupBusy: boolean = false;
  /** 重看引导：置 onboardingDone=false 后通知外壳重启，避免重复触发。 */
  @State replaying: boolean = false;
  /** 每次写入尝试 +1，驱动开关子组件回到权威值（失败时回退视觉状态）。 */
  @State settingsRevision: number = 0;
  @State habitCount: number = 0;
  @State taskCount: number = 0;
  @State ledgerCount: number = 0;
  @State editorKind: string = '';
  @State editorId: string = '';
  @State editorSeedName: string = '';
  @State editorSeedColor: string = MOOD_COLOR_IDS[0];
  @State editorError: string = '';
  /** 每次打开编辑器 +1：同一名称再次打开也丢弃上次草稿。 */
  @State editorTick: number = 0;
  /** F2 提醒时间面板；开启开关后点时间行展开。 */
  @State reminderPanelOpen: boolean = false;
  @State reminderDraftMinutes: number = 21 * 60 + 30;
  @State reminderBusy: boolean = false;
  /** AI 回顾设置（设备级）：Key 只存本机，不随备份导出。 */
  @State aiSettings: AiSettings = createDefaultAiSettings();
  @State aiKeyOpen: boolean = false;
  @State aiToneOpen: boolean = false;
  @State aiLengthOpen: boolean = false;
  @State aiDraftKey: string = '';
  @State aiKeyError: string = '';

  private readonly dialog: DialogManager = DialogManager.getInstance();
  private readonly nav: NavigationController = NavigationController.getInstance();
  private habitSource: SettingsRowSource = new SettingsRowSource();
  private taskSource: SettingsRowSource = new SettingsRowSource();
  private ledgerSource: LedgerRowSource = new LedgerRowSource();
  private dialogAttached: boolean = false;

  aboutToAppear(): void {
    this.dialogAttached = true;
    this.dialog.attach(this.getUIContext(), DIALOG_TOKEN);
    this.measureSafeArea();
    this.loadFromRepo();
    hilog.info(DOMAIN, TAG, '[GOD] settings page attach token=%{public}s', DIALOG_TOKEN);
  }

  aboutToDisappear(): void {
    if (this.dialogAttached) {
      this.dialogAttached = false;
      this.dialog.detach(DIALOG_TOKEN);
    }
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] settings page unmount');
  }

  private async measureSafeArea(): Promise<void> {
    this.insets = await SafeArea.measure(this.getUIContext());
  }

  // ---------------------------------------------------------------- 读取与刷新

  private loadFromRepo(): void {
    const repo: IDataRepository | null = DataService.getRepository();
    if (repo === null) {
      this.repoReady = false;
      this.setHint(TEXT_REPO_MISSING, true);
      hilog.warn(DOMAIN, TAG, '%{public}s', '[GOD] settings load skipped, repository missing');
      return;
    }
    try {
      this.repoReady = true;
      this.settings = repo.getSettings();
      this.wallet = repo.getWallet();
      this.aiSettings = repo.getAiSettings();
      this.rebuildRows();
      hilog.info(DOMAIN, TAG,
        '[GOD] settings load mode=%{public}s habits=%{public}d tasks=%{public}d ledger=%{public}d',
        this.settings.currentMode, this.habitCount, this.taskCount, this.ledgerCount);
    } catch (err) {
      this.repoReady = false;
      this.setHint(TEXT_SAVE_FAILED, true);
      hilog.error(DOMAIN, TAG, '[GOD] settings load failed: %{public}s', (err as Error).message);
    }
  }

  private rebuildRows(): void {
    this.habitCount = this.settings.habits.length;
    this.habitSource.setRows(habitItemRows(this.settings.habits));
    this.taskCount = this.settings.tasks.length;
    this.taskSource.setRows(taskItemRows(this.settings.tasks));
    const rows: LedgerRowModel[] = ledgerRowModels(this.wallet);
    this.ledgerCount = rows.length;
    this.ledgerSource.setRows(rows);
  }

  private setHint(text: string, isError: boolean): void {
    this.hint = text;
    this.hintError = isError;
  }

  /** 唯一设置写入口：成功替换 @State，失败保留旧状态。 */
  private async commitSettings(next: Settings, okText: string): Promise<boolean> {
    const repo: IDataRepository | null = DataService.getRepository();
    if (repo === null) {
      this.setHint(TEXT_SAVE_FAILED, true);
      this.rebuildRows();
      this.settingsRevision += 1;
      return false;
    }
    if (this.saving) {
      // 并发写入被拒：把列表行重置回已保存的权威状态。
      this.rebuildRows();
      return false;
    }
    this.saving = true;
    try {
      await repo.saveSettings(next);
      // saveSettings 只入内存并防抖落盘；立即 flush 才能把写盘失败反馈给页面。
      await repo.flush();
      this.settings = repo.getSettings();
      this.rebuildRows();
      this.setHint(okText, false);
      hilog.info(DOMAIN, TAG,
        '[GOD] settings save ok mode=%{public}s habits=%{public}d tasks=%{public}d sound=%{public}d power=%{public}d',
        this.settings.currentMode, this.habitCount, this.taskCount,
        this.settings.soundOn ? 1 : 0, this.settings.powerSave ? 1 : 0);
      return true;
    } catch (err) {
      this.setHint(TEXT_SAVE_FAILED, true);
      // 失败时 @State 保持旧值；重建行让开关回到旧状态。
      this.rebuildRows();
      hilog.warn(DOMAIN, TAG, '[GOD] settings save failed: %{public}s', (err as Error).message);
      return false;
    } finally {
      this.saving = false;
      this.settingsRevision += 1;
    }
  }

  // ---------------------------------------------------------------- 模式

  private selectMode(mode: DayMode): void {
    if (mode === this.settings.currentMode) {
      return;
    }
    hilog.info(DOMAIN, TAG, '[GOD] settings mode pick %{public}s', mode);
    this.commitSettings(setMode(this.settings, mode), '模式已切换（只影响之后创建的花）');
  }

  // ---------------------------------------------------------------- AI 回顾

  /** AI 设置的唯一写入口：成功替换 @State，失败保留旧值。 */
  private async commitAiSettings(next: AiSettings, okText: string): Promise<boolean> {
    const repo: IDataRepository | null = DataService.getRepository();
    if (repo === null) {
      this.setHint(TEXT_SAVE_FAILED, true);
      return false;
    }
    if (this.saving) {
      return false;
    }
    this.saving = true;
    try {
      await repo.saveAiSettings(next);
      // 立刻 flush：Key 是用户当场输入的东西，不能停在防抖窗口里。
      await repo.flush();
      this.aiSettings = repo.getAiSettings();
      this.setHint(okText, false);
      return true;
    } catch (err) {
      this.setHint(TEXT_SAVE_FAILED, true);
      hilog.warn(DOMAIN, TAG, '[GOD] ai settings save failed: %{public}s', (err as Error).message);
      return false;
    } finally {
      this.saving = false;
    }
  }

  private aiKeyHint(): string {
    return this.aiSettings.apiKey.length === 0 ? '未添加' : maskApiKey(this.aiSettings.apiKey);
  }

  private openKeySheet(): void {
    this.aiDraftKey = '';
    this.aiKeyError = '';
    this.aiKeyOpen = true;
  }

  private async saveKey(): Promise<void> {
    const key: string = this.aiDraftKey.trim();
    if (key.length > 0 && !isKeyShapeValid(key)) {
      this.aiKeyError = '看起来不像一个 API Key（太短了）';
      return;
    }
    const next: AiSettings = {
      apiKey: key,
      tone: this.aiSettings.tone,
      length: this.aiSettings.length,
      endpoint: this.aiSettings.endpoint,
      model: this.aiSettings.model
    };
    const ok: boolean = await this.commitAiSettings(next,
      key.length === 0 ? '已移除 API Key' : 'API Key 已保存到本机');
    if (ok) {
      this.aiKeyOpen = false;
    }
  }

  private selectTone(tone: ReviewTone): void {
    const next: AiSettings = {
      apiKey: this.aiSettings.apiKey,
      tone: tone,
      length: this.aiSettings.length,
      endpoint: this.aiSettings.endpoint,
      model: this.aiSettings.model
    };
    this.commitAiSettings(next, `语气已改为「${toneLabelOf(tone)}」`);
    this.aiToneOpen = false;
  }

  private selectLength(length: ReviewLength): void {
    const next: AiSettings = {
      apiKey: this.aiSettings.apiKey,
      tone: this.aiSettings.tone,
      length: length,
      endpoint: this.aiSettings.endpoint,
      model: this.aiSettings.model
    };
    this.commitAiSettings(next, `篇幅已改为「${lengthLabelOf(length)}」`);
    this.aiLengthOpen = false;
  }

  private toneOptionLabel(tone: ReviewTone): string {
    return toneLabelOf(tone);
  }

  private toneSample(tone: ReviewTone): string {
    if (tone === 'direct') {
      return '「12 月：12 天，10 朵，最长 4 天。」';
    }
    if (tone === 'witty') {
      return '「十二月，你和白雏菊互相成就。」';
    }
    return '「十二月，你把日子种成了花。」';
  }

  // ---------------------------------------------------------------- 心情映射

  private moodColorOf(moodId: string): string {
    const palette: MoodOption[] = this.settings.moodPalette;
    for (let i: number = 0; i < palette.length; i++) {
      if (palette[i].id === moodId) {
        return palette[i].colorId;
      }
    }
    return '';
  }

  private pickMoodColor(moodId: string, colorId: string): void {
    if (this.moodColorOf(moodId) === colorId) {
      return;
    }
    let next: Settings;
    try {
      next = setMoodColor(this.settings, moodId, colorId);
    } catch (err) {
      this.setHint(settingsErrorText(err), true);
      return;
    }
    this.commitSettings(next, '心情颜色已更新');
  }

  // ---------------------------------------------------------------- 偏好

  /**
   * 重看引导：把 onboardingDone 置 false 并通知外壳重启。
   * 只改引导标记，不动习惯/任务/心情/花肥等任何记录；
   * 切页、开屏与引导全部由外壳负责（与数据清除同一信号）。
   */
  private async replayOnboarding(): Promise<void> {
    if (this.replaying || this.saving) {
      return;
    }
    const repo: IDataRepository | null = DataService.getRepository();
    if (repo === null) {
      this.setHint(TEXT_REPO_MISSING, true);
      return;
    }
    this.replaying = true;
    try {
      const ok: boolean = await this.commitSettings(
        setOnboardingDone(this.settings, false), TEXT_REPLAY_STARTED);
      if (!ok) {
        return;
      }
      AppStorage.setOrCreate<number>(SHELL_RESET_KEY, Date.now());
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] settings replay onboarding signalled');
    } finally {
      this.replaying = false;
    }
  }

  private setSound(on: boolean): void {
    if (on === this.settings.soundOn) {
      return;
    }
    this.commitSettings(withPreferences(this.settings, on, this.settings.powerSave),
      on ? '音效已开启（音频待补）' : '音效已关闭');
  }

  private setPowerSave(on: boolean): void {
    if (on === this.settings.powerSave) {
      return;
    }
    this.commitSettings(withPreferences(this.settings, this.settings.soundOn, on),
      on ? '省电模式将在下次进入花园生效' : '省电模式已关闭');
  }

  // ---------------------------------------------------------------- 每晚提醒

  private withReminder(settings: Settings, on: boolean, minutes: number, reminderId: number): Settings {
    return {
      currentMode: settings.currentMode,
      habits: settings.habits,
      tasks: settings.tasks,
      moodPalette: settings.moodPalette,
      soundOn: settings.soundOn,
      powerSave: settings.powerSave,
      onboardingDone: settings.onboardingDone,
      reminderOn: on,
      reminderMinutes: minutes,
      reminderId: reminderId
    };
  }

  private reminderEnabled(): boolean {
    return this.settings.reminderOn === true;
  }

  private reminderMinutes(): number {
    return reminderMinutesOf(this.settings);
  }

  private showReminderFailed(result: ReminderResult): void {
    const denied: boolean = result.reason === 'denied';
    const options: DialogOptions = new DialogOptions();
    options.key = `settings-reminder-failed-${result.reason}`;
    options.title = denied ? '通知没有打开' : '提醒没有开启';
    options.message = denied ?
      '系统里关闭了日历花园的通知。\n设置 → 通知 → 允许通知，才能按时提醒。' :
      '系统提醒暂时发布失败（可能数量已满），请稍后重试。';
    options.primaryText = '知道了';
    options.hasSecondary = false;
    options.dismissOnMask = true;
    this.dialog.show(options);
  }

  /**
   * 提醒开关/时间变更：先向系统发布，成功才落盘；拒绝或失败保持关闭并说明。
   * 发布失败不崩溃，也不静默。
   */
  private async applyReminder(on: boolean, minutes: number): Promise<void> {
    if (this.reminderBusy || this.saving) {
      return;
    }
    this.reminderBusy = true;
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    const previousId: number = this.settings.reminderId === undefined ? -1 : this.settings.reminderId;
    const repo: IDataRepository | null = DataService.getRepository();
    const hasTodayRecord: boolean = repo !== null && repo.getDay(toDayKey(new Date())) !== null;
    // 关闭时也把旧 id 交给服务取消，落盘值再写 -1。
    const candidate: Settings = this.withReminder(this.settings, on, minutes, previousId);
    const result: ReminderResult = await ReminderService.sync(candidate, context, hasTodayRecord);
    if (!on) {
      await this.commitSettings(this.withReminder(this.settings, false, minutes, -1),
        '每晚提醒已关闭');
      await this.rearmReminder(repo, context);
      this.refreshCard();
      this.reminderBusy = false;
      return;
    }
    if (!result.ok) {
      await this.commitSettings(this.withReminder(this.settings, false, minutes, -1),
        '提醒没有开启');
      this.refreshCard();
      this.reminderBusy = false;
      this.showReminderFailed(result);
      return;
    }
    const saved: Settings = this.withReminder(this.settings, true, minutes, result.reminderId);
    const ok: boolean = await this.commitSettings(saved,
      `每晚 ${reminderTimeLabel(minutes)} 提醒，种完就停`);
    if (ok) {
      this.reminderDraftMinutes = minutes;
      // 再按已落盘的设置重挂一次，确保并发 rearm 后只剩一条提醒。
      await this.rearmReminder(repo, context);
    }
    this.refreshCard();
    this.reminderBusy = false;
  }

  private async rearmReminder(repo: IDataRepository | null, context: common.Context): Promise<void> {
    if (repo === null) {
      return;
    }
    await ReminderService.rearm(repo, context);
  }

  /** 卡片只展示；刷新失败只记日志，不影响设置写入。 */
  private refreshCard(): void {
    CardBridge.refreshAll(DataService.getRepository()).catch((err: Error) => {
      hilog.warn(DOMAIN, TAG, '[GOD] settings card refresh failed: %{public}s', err.message);
    });
  }

  private toggleReminder(on: boolean): void {
    if (on === this.reminderEnabled()) {
      return;
    }
    this.applyReminder(on, this.reminderMinutes());
  }

  private openReminderTime(): void {
    if (!this.reminderEnabled()) {
      return;
    }
    this.reminderDraftMinutes = this.reminderMinutes();
    this.reminderPanelOpen = true;
  }

  private confirmReminderTime(): void {
    this.reminderPanelOpen = false;
    if (this.reminderDraftMinutes === this.reminderMinutes()) {
      return;
    }
    this.applyReminder(true, this.reminderDraftMinutes);
  }

  // ---------------------------------------------------------------- 习惯

  private habitIndex(id: string): number {
    const habits: Habit[] = this.settings.habits;
    for (let i: number = 0; i < habits.length; i++) {
      if (habits[i].id === id) {
        return i;
      }
    }
    return -1;
  }

  private habitById(id: string): Habit | null {
    const index: number = this.habitIndex(id);
    return index < 0 ? null : this.settings.habits[index];
  }

  private habitEnabledPatch(enabled: boolean): HabitPatch {
    const patch: HabitPatch = { enabled: enabled };
    return patch;
  }

  private habitEditPatch(name: string, colorId: string): HabitPatch {
    const patch: HabitPatch = { name: name, colorId: colorId };
    return patch;
  }

  private toggleHabitItem(id: string, enabled: boolean): void {
    let next: Settings;
    try {
      next = updateHabit(this.settings, id, this.habitEnabledPatch(enabled));
    } catch (err) {
      this.setHint(settingsErrorText(err), true);
      return;
    }
    this.commitSettings(next, enabled ? '习惯已启用' : '习惯已停用');
  }

  private moveHabitItem(id: string, delta: number): void {
    const index: number = this.habitIndex(id);
    if (index < 0) {
      this.setHint(TEXT_NOT_FOUND, true);
      return;
    }
    const target: number = index + delta;
    if (target < 0 || target >= this.settings.habits.length) {
      return;
    }
    let next: Settings;
    try {
      next = moveHabit(this.settings, id, delta);
    } catch (err) {
      this.setHint(settingsErrorText(err), true);
      return;
    }
    this.commitSettings(next, '顺序已更新');
  }

  private deleteHabitItem(id: string): void {
    let next: Settings;
    try {
      next = removeHabit(this.settings, id);
    } catch (err) {
      this.setHint(settingsErrorText(err), true);
      return;
    }
    const editorOpen: boolean = this.editorKind === 'habit' && this.editorId === id;
    this.commitSettings(next, '习惯已删除').then((ok: boolean): void => {
      if (ok && editorOpen) {
        this.closeEditor();
      }
    });
  }

  private openHabitEditor(id: string): void {
    this.editorError = '';
    if (id.length === 0) {
      this.editorKind = 'habit';
      this.editorId = '';
      this.editorSeedName = '';
      this.editorSeedColor = MOOD_COLOR_IDS[0];
      this.editorTick += 1;
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] settings habit editor new');
      return;
    }
    const habit: Habit | null = this.habitById(id);
    if (habit === null) {
      this.setHint(TEXT_NOT_FOUND, true);
      return;
    }
    this.editorKind = 'habit';
    this.editorId = habit.id;
    this.editorSeedName = habit.name;
    this.editorSeedColor = habit.colorId;
    this.editorTick += 1;
    hilog.info(DOMAIN, TAG, '[GOD] settings habit editor id=%{public}s', habit.id);
  }

  // ---------------------------------------------------------------- 任务

  private taskIndex(id: string): number {
    const tasks: DailyTask[] = this.settings.tasks;
    for (let i: number = 0; i < tasks.length; i++) {
      if (tasks[i].id === id) {
        return i;
      }
    }
    return -1;
  }

  private taskById(id: string): DailyTask | null {
    const index: number = this.taskIndex(id);
    return index < 0 ? null : this.settings.tasks[index];
  }

  private taskEnabledPatch(enabled: boolean): TaskPatch {
    const patch: TaskPatch = { enabled: enabled };
    return patch;
  }

  private taskEditPatch(name: string, colorId: string): TaskPatch {
    const patch: TaskPatch = { name: name, colorId: colorId };
    return patch;
  }

  private toggleTaskItem(id: string, enabled: boolean): void {
    let next: Settings;
    try {
      next = updateTask(this.settings, id, this.taskEnabledPatch(enabled));
    } catch (err) {
      this.setHint(settingsErrorText(err), true);
      return;
    }
    this.commitSettings(next, enabled ? '任务已启用' : '任务已停用');
  }

  private moveTaskItem(id: string, delta: number): void {
    const index: number = this.taskIndex(id);
    if (index < 0) {
      this.setHint(TEXT_NOT_FOUND, true);
      return;
    }
    const target: number = index + delta;
    if (target < 0 || target >= this.settings.tasks.length) {
      return;
    }
    let next: Settings;
    try {
      next = moveTask(this.settings, id, delta);
    } catch (err) {
      this.setHint(settingsErrorText(err), true);
      return;
    }
    this.commitSettings(next, '顺序已更新');
  }

  private deleteTaskItem(id: string): void {
    let next: Settings;
    try {
      next = removeTask(this.settings, id);
    } catch (err) {
      this.setHint(settingsErrorText(err), true);
      return;
    }
    const editorOpen: boolean = this.editorKind === 'task' && this.editorId === id;
    this.commitSettings(next, '任务已删除').then((ok: boolean): void => {
      if (ok && editorOpen) {
        this.closeEditor();
      }
    });
  }

  private openTaskEditor(id: string): void {
    this.editorError = '';
    if (id.length === 0) {
      this.editorKind = 'task';
      this.editorId = '';
      this.editorSeedName = '';
      this.editorSeedColor = MOOD_COLOR_IDS[0];
      this.editorTick += 1;
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] settings task editor new');
      return;
    }
    const task: DailyTask | null = this.taskById(id);
    if (task === null) {
      this.setHint(TEXT_NOT_FOUND, true);
      return;
    }
    this.editorKind = 'task';
    this.editorId = task.id;
    this.editorSeedName = task.name;
    this.editorSeedColor = task.colorId;
    this.editorTick += 1;
    hilog.info(DOMAIN, TAG, '[GOD] settings task editor id=%{public}s', task.id);
  }

  // ---------------------------------------------------------------- 内联编辑器提交

  private closeEditor(): void {
    this.editorKind = '';
    this.editorId = '';
    this.editorError = '';
    this.editorSeedName = '';
    this.editorSeedColor = MOOD_COLOR_IDS[0];
  }

  private submitEditor(name: string, colorId: string): void {
    if (this.editorKind.length === 0 || this.saving) {
      return;
    }
    const isNew: boolean = this.editorId.length === 0;
    let next: Settings;
    try {
      if (this.editorKind === 'habit') {
        next = isNew ?
        addHabit(this.settings, name, colorId, Date.now()) :
        updateHabit(this.settings, this.editorId, this.habitEditPatch(name, colorId));
      } else {
        next = isNew ?
        addTask(this.settings, name, colorId, Date.now()) :
        updateTask(this.settings, this.editorId, this.taskEditPatch(name, colorId));
      }
    } catch (err) {
      this.editorError = settingsErrorText(err);
      this.setHint(this.editorError, true);
      hilog.warn(DOMAIN, TAG, '[GOD] settings editor rejected kind=%{public}s code=%{public}s',
        this.editorKind, this.editorError);
      return;
    }
    this.editorError = '';
    const okText: string = `${this.editorKind === 'habit' ? '习惯' : '任务'}已${isNew ? '新增' : '保存'}`;
    this.commitSettings(next, okText).then((ok: boolean): void => {
      if (ok) {
        this.closeEditor();
      }
    });
  }

  // ---------------------------------------------------------------- 数据清除

  private openClearFirst(): void {
    if (this.clearing || this.backupBusy) {
      return;
    }
    if (!this.repoReady) {
      this.setHint(TEXT_REPO_MISSING, true);
      return;
    }
    const options: DialogOptions = new DialogOptions();
    options.key = 'settings-clear-first';
    options.title = TEXT_CLEAR_TITLE;
    options.message = TEXT_CLEAR_MESSAGE_FIRST;
    options.primaryText = TEXT_CLEAR_CONFIRM_ONE;
    options.secondaryText = TEXT_CANCEL;
    options.hasSecondary = true;
    options.dismissOnMask = false;
    options.onConfirm = (): void => {
      this.openClearSecond();
    };
    const shown: boolean = this.dialog.show(options);
    hilog.info(DOMAIN, TAG, '[GOD] settings clear confirm 1 shown=%{public}d', shown ? 1 : 0);
  }

  private openClearSecond(): void {
    const options: DialogOptions = new DialogOptions();
    options.key = 'settings-clear-second';
    options.title = TEXT_CLEAR_TITLE;
    options.message = TEXT_CLEAR_MESSAGE_SECOND;
    options.primaryText = TEXT_CLEAR_CONFIRM_TWO;
    options.secondaryText = TEXT_CANCEL;
    options.hasSecondary = true;
    options.dismissOnMask = false;
    options.onConfirm = (): void => {
      this.performClear();
    };
    const shown: boolean = this.dialog.show(options);
    hilog.info(DOMAIN, TAG, '[GOD] settings clear confirm 2 shown=%{public}d', shown ? 1 : 0);
  }

  private async performClear(): Promise<void> {
    const repo: IDataRepository | null = DataService.getRepository();
    if (repo === null) {
      this.setHint(TEXT_REPO_MISSING, true);
      return;
    }
    if (this.clearing || this.backupBusy) {
      return;
    }
    this.clearing = true;
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] settings clear start');
    try {
      // 数据清除也要撤掉系统提醒，否则清空后仍会响；用 Repository 当前值，避免页面状态过期。
      const currentSettings: Settings = repo.getSettings();
      await ReminderService.cancel(currentSettings.reminderId === undefined ? -1 : currentSettings.reminderId);
      await repo.clearAll();
      await repo.flush();
      await CardBridge.refreshAll(repo);
      // 只发信号；切页、开屏与引导全部由外壳负责，避免页面卸载后继续写状态。
      AppStorage.setOrCreate<number>(SHELL_RESET_KEY, Date.now());
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] settings clear ok, shell reset signalled');
    } catch (err) {
      this.setHint(TEXT_CLEAR_FAILED, true);
      hilog.error(DOMAIN, TAG, '[GOD] settings clear failed: %{public}s', (err as Error).message);
    } finally {
      this.clearing = false;
    }
  }

  // ---------------------------------------------------------------- 返回

  private goBack(): void {
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] settings back');
    this.nav.pop();
  }

  private handleBack(): boolean {
    if (this.dialog.isOpen()) {
      this.dialog.dismissTop('返回键');
      return true;
    }
    this.nav.pop();
    return true;
  }

  private editorTitle(kindLabel: string): string {
    return this.editorId.length === 0 ? `新增${kindLabel}` : `编辑${kindLabel}`;
  }

  // ---------------------------------------------------------------- 布局

  /** 模式 → 种植牌图标。 */
  private modeIcon(mode: string): Resource {
    if (mode === 'habit') {
      return $r('app.media.ic_list');
    }
    if (mode === 'task') {
      return $r('app.media.ic_check');
    }
    if (mode === 'mood') {
      return $r('app.media.ic_mood');
    }
    return $r('app.media.ic_calendar');
  }

  private async removeKey(): Promise<void> {
    const next: AiSettings = {
      apiKey: '',
      tone: this.aiSettings.tone,
      length: this.aiSettings.length,
      endpoint: this.aiSettings.endpoint,
      model: this.aiSettings.model
    };
    const ok: boolean = await this.commitAiSettings(next, '已移除 API Key');
    if (ok) {
      this.aiKeyOpen = false;
    }
  }

  @Builder
  aiTonePanel() {
    Column({ space: ThemeSpace.MD }) {
      Text('换一篇时也会沿用，随时能改')
        .fontSize(ThemeFont.MICRO)
        .fontColor(ThemeColor.TEXT_FAINT)
        .width('100%')
      ForEach(REVIEW_TONES, (tone: ReviewTone) => {
        Row({ space: ThemeSpace.MD }) {
          Column({ space: 2 }) {
            Text(toneLabelOf(tone))
              .fontSize(ThemeFont.LABEL)
              .fontColor(ThemeColor.TEXT_PRIMARY)
              .width('100%')
            Text(this.toneSample(tone))
              .fontSize(ThemeFont.TINY)
              .fontColor(ThemeColor.TEXT_MUTED)
              .width('100%')
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          if (this.aiSettings.tone === tone) {
            Text('✓')
              .fontSize(ThemeFont.TINY)
              .fontColor(ThemeColor.TEXT_ON_PRIMARY)
              .width(18)
              .height(18)
              .textAlign(TextAlign.Center)
              .backgroundColor(ThemeColor.MINT)
              .borderRadius(9)
          }
        }
        .width('100%')
        .padding(ThemeSpace.MD)
        .backgroundColor(this.aiSettings.tone === tone ? ThemeColor.BG_SELECTED : ThemeColor.BG_SURFACE)
        .borderRadius(ThemeRadius.MD)
        .border({
          width: 1,
          color: this.aiSettings.tone === tone ? ThemeColor.MINT : ThemeColor.BORDER_SOFT
        })
        .onClick((): void => {
          this.selectTone(tone);
        })
      }, (tone: ReviewTone) => tone)
    }
    .width('100%')
    .padding({ top: ThemeSpace.SM, bottom: ThemeSpace.MD })
  }

  @Builder
  aiLengthPanel() {
    Column({ space: ThemeSpace.MD }) {
      Text('长版会多两段，也能存成更长的图')
        .fontSize(ThemeFont.MICRO)
        .fontColor(ThemeColor.TEXT_FAINT)
        .width('100%')
      ForEach([false, true], (isLong: boolean) => {
        Row({ space: ThemeSpace.MD }) {
          Column({ space: 2 }) {
            Text(lengthLabelOf(isLong ? 'long' : 'one'))
              .fontSize(ThemeFont.LABEL)
              .fontColor(ThemeColor.TEXT_PRIMARY)
              .width('100%')
            Text(isLong ? '三段叙述 + 更多原文引用' : '读完约 40 秒 · 一页到底')
              .fontSize(ThemeFont.TINY)
              .fontColor(ThemeColor.TEXT_MUTED)
              .width('100%')
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          if ((this.aiSettings.length === 'long') === isLong) {
            Text('✓')
              .fontSize(ThemeFont.TINY)
              .fontColor(ThemeColor.TEXT_ON_PRIMARY)
              .width(18)
              .height(18)
              .textAlign(TextAlign.Center)
              .backgroundColor(ThemeColor.MINT)
              .borderRadius(9)
          }
        }
        .width('100%')
        .padding(ThemeSpace.MD)
        .backgroundColor((this.aiSettings.length === 'long') === isLong ?
          ThemeColor.BG_SELECTED : ThemeColor.BG_SURFACE)
        .borderRadius(ThemeRadius.MD)
        .border({
          width: 1,
          color: (this.aiSettings.length === 'long') === isLong ?
            ThemeColor.MINT : ThemeColor.BORDER_SOFT
        })
        .onClick((): void => {
          this.selectLength(isLong ? 'long' : 'one');
        })
      }, (isLong: boolean) => `${isLong}`)
    }
    .width('100%')
    .padding({ top: ThemeSpace.SM, bottom: ThemeSpace.MD })
  }

  @Builder
  aiKeyPanel() {
    Column({ space: ThemeSpace.MD }) {
      Text('只保存在本机 · 不会随回顾上传')
        .fontSize(ThemeFont.MICRO)
        .fontColor(ThemeColor.TEXT_FAINT)
        .width('100%')
      TextInput({ text: this.aiDraftKey, placeholder: '粘贴你的 API Key' })
        .type(InputType.Password)
        .height(44)
        .width('100%')
        .fontSize(ThemeFont.CAPTION)
        .fontColor(ThemeColor.TEXT_PRIMARY)
        .placeholderColor(ThemeColor.TEXT_DIM)
        .backgroundColor(ThemeColor.BG_SURFACE)
        .borderRadius(ThemeRadius.INPUT)
        .border({
          width: 1,
          color: this.aiKeyError.length > 0 ? ThemeColor.DANGER : ThemeColor.BORDER_SOFT
        })
        .padding({ left: ThemeSpace.SECTION, right: ThemeSpace.SECTION })
        .onChange((value: string): void => {
          this.aiDraftKey = value;
          this.aiKeyError = '';
        })
      if (this.aiKeyError.length > 0) {
        Text(this.aiKeyError)
          .fontSize(ThemeFont.TINY)
          .fontColor(ThemeColor.DANGER)
          .width('100%')
      }
      Text('生成时只发出：日期、花名、状态、备注摘录')
        .fontSize(ThemeFont.TINY)
        .fontColor(ThemeColor.TEXT_FAINT)
        .width('100%')
      Row({ space: ThemeSpace.MD }) {
        AppButton({
          label: '取消',
          compact: true,
          variant: ButtonVariant.GHOST,
          onTap: (): void => {
            this.aiKeyOpen = false;
          }
        })
          .layoutWeight(1)
        AppButton({
          label: '保存',
          compact: true,
          isEnabled: !this.saving,
          onTap: (): void => {
            this.saveKey();
          }
        })
          .layoutWeight(1)
      }
      .width('100%')
      if (this.aiSettings.apiKey.length > 0) {
        Text('移除已保存的 Key')
          .fontSize(ThemeFont.TINY)
          .fontColor(ThemeColor.DANGER)
          .width('100%')
          .textAlign(TextAlign.Center)
          .onClick((): void => {
            this.removeKey();
          })
      }
    }
    .width('100%')
    .padding({ top: ThemeSpace.SM, bottom: ThemeSpace.MD })
  }

  build() {
    NavDestination() {
      Column() {
        Row({ space: ThemeSpace.MD }) {
          NavBackButton({
            onTap: (): void => {
              this.goBack();
            }
          })
          Text(TEXT_TITLE)
            .fontSize(ThemeFont.TITLE)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColor.TEXT_PRIMARY)
            .layoutWeight(1)
          Row({ space: ThemeSpace.MD }) {
            Image($r('app.media.ic_drop'))
              .width(14)
              .height(14)
              .objectFit(ImageFit.Contain)
              .draggable(false)
            Text(`花肥 ${this.wallet.fertilizer}`)
              .fontSize(ThemeFont.MICRO)
              .fontColor(ThemeColor.TEXT_SECONDARY)
          }
          .alignItems(VerticalAlign.Center)
          .padding({
            left: ThemeSpace.XL,
            right: ThemeSpace.XL,
            top: ThemeSpace.SM,
            bottom: ThemeSpace.SM
          })
          .backgroundColor(ThemeColor.BG_SURFACE)
          .borderRadius(ThemeRadius.PILL)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: ThemeSpace.PAGE, right: ThemeSpace.PAGE, top: ThemeSpace.LG })
        .zIndex(2)

        Scroll() {
          Column({ space: ThemeSpace.SECTION }) {
            if (this.hint.length > 0) {
              Text(this.hint)
                .fontSize(ThemeFont.CAPTION)
                .fontColor(this.hintError ? ThemeColor.DANGER : ThemeColor.SUCCESS)
                .width('100%')
            }

            // 0 · 花园（F2/F5：提醒、提示与动画）
            SoftCard({
              title: '花园',
              subtitle: '提醒、提示与动画',
              icon: $r('app.media.ic_mood')
            }) {
              PreferenceRow({
                label: '每晚提醒',
                hint: this.reminderEnabled() ?
                  `每晚 ${reminderTimeLabel(this.reminderMinutes())} · 种完就停` : TEXT_REMINDER_OFF,
                value: this.reminderEnabled(),
                revision: this.settingsRevision,
                isEnabled: this.repoReady && !this.saving && !this.reminderBusy,
                onToggle: (value: boolean): void => {
                  this.toggleReminder(value);
                }
              })

              Divider()
                .strokeWidth(1)
                .color(ThemePaper.DIVIDER)

              Row({ space: ThemeSpace.LG }) {
                Column({ space: ThemeSpace.XS }) {
                  Text('提醒时间')
                    .fontSize(ThemeFont.BODY)
                    .fontColor(this.reminderEnabled() ? ThemeColor.TEXT_PRIMARY : ThemeColor.TEXT_DISABLED)
                    .width('100%')
                  Text('18:00 – 23:30 · 默认 21:30')
                    .fontSize(ThemeFont.MICRO)
                    .fontColor(ThemeColor.TEXT_FAINT)
                    .width('100%')
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                Text(`${reminderTimeLabel(this.reminderMinutes())} ›`)
                  .fontSize(ThemeFont.LABEL)
                  .fontColor(this.reminderEnabled() ? ThemeColor.TEXT_SECONDARY : ThemeColor.TEXT_DISABLED)
              }
              .width('100%')
              .padding({ top: ThemeSpace.MD, bottom: ThemeSpace.MD })
              .onClick((): void => {
                this.openReminderTime();
              })

              if (this.reminderPanelOpen) {
                Column({ space: ThemeSpace.MD }) {
                  Text(`每晚 ${reminderTimeLabel(this.reminderDraftMinutes)} 提醒，种完就停`)
                    .fontSize(ThemeFont.LABEL)
                    .fontColor(ThemeColor.TEXT_PRIMARY)
                    .width('100%')
                  Slider({
                    value: this.reminderDraftMinutes,
                    min: REMINDER_MIN,
                    max: REMINDER_MAX,
                    step: REMINDER_STEP,
                    style: SliderStyle.OutSet
                  })
                    .width('100%')
                    .selectedColor(ThemeColor.MINT)
                    .trackColor(ThemeColor.BG_EDGE)
                    .onChange((value: number, _mode: SliderChangeMode): void => {
                      this.reminderDraftMinutes = value;
                    })
                  Row({ space: ThemeSpace.MD }) {
                    Text('18:00')
                      .fontSize(ThemeFont.TINY)
                      .fontColor(ThemeColor.TEXT_FAINT)
                    Blank()
                    Text('23:30')
                      .fontSize(ThemeFont.TINY)
                      .fontColor(ThemeColor.TEXT_FAINT)
                  }
                  .width('100%')
                  Row({ space: ThemeSpace.MD }) {
                    AppButton({
                      label: TEXT_CANCEL,
                      compact: true,
                      variant: ButtonVariant.GHOST,
                      onTap: (): void => {
                        this.reminderPanelOpen = false;
                      }
                    })
                      .layoutWeight(1)
                    AppButton({
                      label: '确定',
                      compact: true,
                      isEnabled: !this.reminderBusy,
                      onTap: (): void => {
                        this.confirmReminderTime();
                      }
                    })
                      .layoutWeight(1)
                  }
                  .width('100%')
                }
                .width('100%')
                .padding({ top: ThemeSpace.SM, bottom: ThemeSpace.MD })
              }

              Divider()
                .strokeWidth(1)
                .color(ThemePaper.DIVIDER)

              SettingsStaticRow({ label: '花园提示', value: '首周目标与里程碑小字' })
              SettingsStaticRow({ label: '动画说明', value: '种花 4 秒 · 更新 1.5 秒' })
            }

            // 0b · AI 回顾（Key / 语气 / 篇幅 / 已生成）
            SoftCard({
              title: 'AI 回顾',
              subtitle: '读你的记录，写成月度与年度小结'
            }) {
              Row({ space: ThemeSpace.LG }) {
                Text('语气')
                  .fontSize(ThemeFont.BODY)
                  .fontColor(ThemeColor.TEXT_PRIMARY)
                  .layoutWeight(1)
                Text(toneLabelOf(this.aiSettings.tone))
                  .fontSize(ThemeFont.LABEL)
                  .fontColor(ThemeColor.TEXT_SECONDARY)
                Text(this.aiToneOpen ? '⌄' : '›')
                  .fontSize(ThemeFont.BODY)
                  .fontColor(ThemeColor.ACCENT)
              }
              .width('100%')
              .padding({ top: ThemeSpace.MD, bottom: ThemeSpace.MD })
              .onClick((): void => {
                this.aiToneOpen = !this.aiToneOpen;
                this.aiLengthOpen = false;
                this.aiKeyOpen = false;
              })
              if (this.aiToneOpen) {
                this.aiTonePanel()
              }

              Divider()
                .strokeWidth(1)
                .color(ThemePaper.DIVIDER)

              Row({ space: ThemeSpace.LG }) {
                Text('篇幅')
                  .fontSize(ThemeFont.BODY)
                  .fontColor(ThemeColor.TEXT_PRIMARY)
                  .layoutWeight(1)
                Text(lengthLabelOf(this.aiSettings.length))
                  .fontSize(ThemeFont.LABEL)
                  .fontColor(ThemeColor.TEXT_SECONDARY)
                Text(this.aiLengthOpen ? '⌄' : '›')
                  .fontSize(ThemeFont.BODY)
                  .fontColor(ThemeColor.ACCENT)
              }
              .width('100%')
              .padding({ top: ThemeSpace.MD, bottom: ThemeSpace.MD })
              .onClick((): void => {
                this.aiLengthOpen = !this.aiLengthOpen;
                this.aiToneOpen = false;
                this.aiKeyOpen = false;
              })
              if (this.aiLengthOpen) {
                this.aiLengthPanel()
              }

              Divider()
                .strokeWidth(1)
                .color(ThemePaper.DIVIDER)

              Row({ space: ThemeSpace.LG }) {
                Text('API Key')
                  .fontSize(ThemeFont.BODY)
                  .fontColor(ThemeColor.TEXT_PRIMARY)
                  .layoutWeight(1)
                Text(this.aiKeyHint())
                  .fontSize(ThemeFont.LABEL)
                  .fontColor(this.aiSettings.apiKey.length === 0 ? ThemeColor.ACCENT :
                    ThemeColor.TEXT_SECONDARY)
                Text(this.aiKeyOpen ? '⌄' : '›')
                  .fontSize(ThemeFont.BODY)
                  .fontColor(ThemeColor.ACCENT)
              }
              .width('100%')
              .padding({ top: ThemeSpace.MD, bottom: ThemeSpace.MD })
              .onClick((): void => {
                if (this.aiKeyOpen) {
                  this.aiKeyOpen = false;
                } else {
                  this.openKeySheet();
                }
                this.aiToneOpen = false;
                this.aiLengthOpen = false;
              })
              if (this.aiKeyOpen) {
                this.aiKeyPanel()
              }

              Divider()
                .strokeWidth(1)
                .color(ThemePaper.DIVIDER)

              Row({ space: ThemeSpace.LG }) {
                Text('管理已生成的回顾')
                  .fontSize(ThemeFont.BODY)
                  .fontColor(ThemeColor.ACCENT)
                  .layoutWeight(1)
                Text('›')
                  .fontSize(ThemeFont.BODY)
                  .fontColor(ThemeColor.ACCENT)
              }
              .width('100%')
              .padding({ top: ThemeSpace.MD, bottom: ThemeSpace.MD })
              .onClick((): void => {
                this.nav.push(RouteName.REVIEW_LIST);
              })

              Text('Key 只存本机，记录只在你点生成时发出')
                .fontSize(ThemeFont.MICRO)
                .fontColor(ThemeColor.TEXT_FAINT)
                .width('100%')
            }

            // 1 · 模式选择（种植牌）
            SoftCard({
              title: '种植模式',
              subtitle: '切换模式 · 只影响之后创建的花',
              icon: $r('app.media.ic_sprout')
            }) {
              Grid() {
                ForEach(MODE_CHOICES, (choice: ModeChoice) => {
                  GridItem() {
                    OptionChip({
                      label: choice.label,
                      hint: choice.hint,
                      selected: choice.mode === this.settings.currentMode,
                      icon: this.modeIcon(choice.mode),
                      onTap: (): void => {
                        this.selectMode(choice.mode);
                      }
                    })
                  }
                  .height(72)
                }, (choice: ModeChoice) => `${choice.mode}:${choice.mode === this.settings.currentMode}`)
              }
              .width('100%')
              .height(72 * 2 + ThemeSpace.MD)
              .columnsTemplate('1fr 1fr')
              .columnsGap(ThemeSpace.MD)
              .rowsGap(ThemeSpace.MD)
              .scrollBar(BarState.Off)
            }

            // 2 · 习惯
            SoftCard({
              title: '习惯',
              subtitle: `最多 ${LIST_MAX_COUNT} 项 · 名称 1–20 字 · 启用状态只影响之后创建的花`,
              icon: $r('app.media.ic_list')
            }) {
              Row({ space: ThemeSpace.LG }) {
                Text(`${this.habitCount}/${LIST_MAX_COUNT}`)
                  .fontSize(ThemeFont.MICRO)
                  .fontColor(ThemeColor.TEXT_FAINT)
                Blank()
                AppButton({
                  label: '新增习惯',
                  compact: true,
                  isEnabled: this.repoReady && !this.saving && this.habitCount < LIST_MAX_COUNT,
                  onTap: (): void => {
                    this.openHabitEditor('');
                  }
                })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              SettingsItemList({
                rowsCount: this.habitCount,
                emptyTitle: '还没有习惯',
                emptyDescription: '点「新增习惯」添加第一个',
                source: this.habitSource,
                onRowToggle: (id: string, enabled: boolean): void => {
                  this.toggleHabitItem(id, enabled);
                },
                onRowMove: (id: string, delta: number): void => {
                  this.moveHabitItem(id, delta);
                },
                onRowEdit: (id: string): void => {
                  this.openHabitEditor(id);
                },
                onRowDelete: (id: string): void => {
                  this.deleteHabitItem(id);
                }
              })

              if (this.editorKind === 'habit') {
                ItemEditor({
                  title: this.editorTitle('习惯'),
                  seedName: this.editorSeedName,
                  seedColor: this.editorSeedColor,
                  seedTick: this.editorTick,
                  errorText: this.editorError,
                  isBusy: this.saving,
                  onSave: (name: string, colorId: string): void => {
                    this.submitEditor(name, colorId);
                  },
                  onCancel: (): void => {
                    this.closeEditor();
                  }
                })
              }
            }

            // 3 · 任务
            SoftCard({
              title: '任务',
              subtitle: `最多 ${LIST_MAX_COUNT} 项 · 名称 1–20 字 · 启用状态只影响之后创建的花`,
              icon: $r('app.media.ic_check')
            }) {
              Row({ space: ThemeSpace.LG }) {
                Text(`${this.taskCount}/${LIST_MAX_COUNT}`)
                  .fontSize(ThemeFont.MICRO)
                  .fontColor(ThemeColor.TEXT_FAINT)
                Blank()
                AppButton({
                  label: '新增任务',
                  compact: true,
                  isEnabled: this.repoReady && !this.saving && this.taskCount < LIST_MAX_COUNT,
                  onTap: (): void => {
                    this.openTaskEditor('');
                  }
                })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)

              SettingsItemList({
                rowsCount: this.taskCount,
                emptyTitle: '还没有任务',
                emptyDescription: '点「新增任务」添加第一个',
                source: this.taskSource,
                onRowToggle: (id: string, enabled: boolean): void => {
                  this.toggleTaskItem(id, enabled);
                },
                onRowMove: (id: string, delta: number): void => {
                  this.moveTaskItem(id, delta);
                },
                onRowEdit: (id: string): void => {
                  this.openTaskEditor(id);
                },
                onRowDelete: (id: string): void => {
                  this.deleteTaskItem(id);
                }
              })

              if (this.editorKind === 'task') {
                ItemEditor({
                  title: this.editorTitle('任务'),
                  seedName: this.editorSeedName,
                  seedColor: this.editorSeedColor,
                  seedTick: this.editorTick,
                  errorText: this.editorError,
                  isBusy: this.saving,
                  onSave: (name: string, colorId: string): void => {
                    this.submitEditor(name, colorId);
                  },
                  onCancel: (): void => {
                    this.closeEditor();
                  }
                })
              }
            }

            // 4 · 心情映射
            SoftCard({
              title: '心情映射',
              subtitle: '每种心情对应固定颜色，新建心情记录时使用',
              icon: $r('app.media.ic_mood')
            }) {
              ForEach(this.settings.moodPalette, (option: MoodOption, index: number) => {
                if (index > 0) {
                  Divider()
                    .strokeWidth(1)
                    .color(ThemePaper.DIVIDER)
                }
                MoodMappingRow({
                  moodName: option.name,
                  colorId: option.colorId,
                  onPick: (colorId: string): void => {
                    this.pickMoodColor(option.id, colorId);
                  }
                })
              }, (option: MoodOption) => `${option.id}:${option.colorId}`)
            }

            // 5 · 花肥
            SoftCard({
              title: '花肥',
              subtitle: `每日首朵绽放 +1 · 断签补救按缺口消耗 · 明细最多保留 ${LEDGER_MAX_ENTRIES} 条`,
              icon: $r('app.media.ic_drop')
            }) {
              Row({ space: ThemeSpace.SM }) {
                Text(`${this.wallet.fertilizer}`)
                  .fontSize(ThemeFont.DISPLAY)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColor.ACCENT)
                Text('个')
                  .fontSize(ThemeFont.LABEL)
                  .fontColor(ThemeColor.TEXT_TERTIARY)
                Blank()
              }
              .width('100%')
              .alignItems(VerticalAlign.Bottom)

              LedgerList({ rowsCount: this.ledgerCount, source: this.ledgerSource })
            }

            // 6 · 偏好
            SoftCard({
              title: '偏好',
              icon: $r('app.media.ic_gear')
            }) {
              PreferenceRow({
                label: '音效',
                hint: TEXT_SOUND_ON,
                value: this.settings.soundOn,
                revision: this.settingsRevision,
                isEnabled: this.repoReady,
                onToggle: (value: boolean): void => {
                  this.setSound(value);
                }
              })

              Divider()
                .strokeWidth(1)
                .color(ThemePaper.DIVIDER)

              PreferenceRow({
                label: '省电',
                hint: TEXT_POWER_HINT,
                value: this.settings.powerSave,
                revision: this.settingsRevision,
                isEnabled: this.repoReady,
                onToggle: (value: boolean): void => {
                  this.setPowerSave(value);
                }
              })

              Divider()
                .strokeWidth(1)
                .color(ThemePaper.DIVIDER)

              Row({ space: ThemeSpace.LG }) {
                Column({ space: ThemeSpace.XS }) {
                  Text('引导')
                    .fontSize(ThemeFont.BODY)
                    .fontColor(ThemeColor.TEXT_PRIMARY)
                    .width('100%')
                  Text(TEXT_ONBOARDING_HINT)
                    .fontSize(ThemeFont.MICRO)
                    .fontColor(ThemeColor.TEXT_FAINT)
                    .width('100%')
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                AppButton({
                  label: TEXT_REPLAY_ONBOARDING,
                  compact: true,
                  variant: ButtonVariant.GHOST,
                  isEnabled: this.repoReady && !this.saving && !this.clearing && !this.replaying,
                  onTap: (): void => {
                    this.replayOnboarding();
                  }
                })
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
              .padding({ top: ThemeSpace.MD, bottom: ThemeSpace.MD })
            }

            // 7 · 数据备份
            BackupCard({
              isEnabled: this.repoReady && !this.clearing,
              onBusyChange: (busy: boolean): void => {
                this.backupBusy = busy;
              }
            })

            // 8 · 数据清除
            SoftCard({
              title: '数据清除',
              subtitle: '清除后回到首次启动状态；此操作不可撤销，需要二次确认',
              icon: $r('app.media.ic_close')
            }) {
              AppButton({
                label: TEXT_CLEAR_BUTTON,
                variant: ButtonVariant.DANGER,
                isEnabled: this.repoReady && !this.clearing && !this.backupBusy,
                onTap: (): void => {
                  this.openClearFirst();
                }
              })
                .width('100%')
            }

          }
          .width('100%')
          .padding({
            left: ThemeSpace.PAGE,
            right: ThemeSpace.PAGE,
            top: ThemeSpace.XXL,
            bottom: ThemeSpace.PAGE
          })
          .alignItems(HorizontalAlign.Start)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .clip(true)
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
      this.loadFromRepo();
    })
    .onBackPressed((): boolean => {
      return this.handleBack();
    })
  }
}
