// M4 设置页：模式 / 习惯 / 任务 / 心情映射 / 花肥 / 偏好 / 数据清除。
// 只依赖 Repository 接口与 settingsModel 纯函数；所有写入先构造新 Settings，
// saveSettings 成功后才替换 @State，失败保留旧状态并提示。
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppButton, ButtonVariant } from '../../components/AppButton';
import { DataService } from '../../core/DataService';
import { DialogManager, DialogOptions } from '../../core/DialogManager';
import { NavigationController } from '../../core/NavigationController';
import { SafeArea, SafeAreaInsets } from '../../core/SafeArea';
import {
  ThemeColor,
  ThemeDuration,
  ThemeFont,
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

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';
const DIALOG_TOKEN: string = 'settings';
const SHELL_RESET_KEY: string = 'god_shell_reset';

const TEXT_BACK: string = '返回';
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
    onboardingDone: settings.onboardingDone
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
    if (this.clearing) {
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
    if (this.clearing) {
      return;
    }
    this.clearing = true;
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] settings clear start');
    try {
      await repo.clearAll();
      await repo.flush();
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

  build() {
    NavDestination() {
      Column() {
        Row({ space: ThemeSpace.MD }) {
          Button('‹')
            .width(36)
            .height(36)
            .padding(0)
            .fontSize(22)
            .fontColor(ThemeColor.TEXT_PRIMARY)
            .backgroundColor(ThemeColor.BG_SURFACE)
            .borderRadius(18)
            .border({ width: 1, color: ThemeColor.BORDER_SOFT })
            .accessibilityText(TEXT_BACK)
            .onClick(() => {
              this.goBack();
            })
          Text(TEXT_TITLE)
            .fontSize(ThemeFont.TITLE)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColor.TEXT_PRIMARY)
            .layoutWeight(1)
          Text(`花肥 ${this.wallet.fertilizer}`)
            .fontSize(ThemeFont.MICRO)
            .fontColor(ThemeColor.TEXT_SECONDARY)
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

        Scroll() {
          Column({ space: ThemeSpace.SECTION }) {
            if (this.hint.length > 0) {
              Text(this.hint)
                .fontSize(ThemeFont.CAPTION)
                .fontColor(this.hintError ? ThemeColor.DANGER : ThemeColor.SUCCESS)
                .width('100%')
            }

            // 1 · 当前模式（2×2 卡片）
            Column({ space: ThemeSpace.MD }) {
              Text('切换模式 · 只影响之后创建的花')
                .fontSize(ThemeFont.MICRO)
                .fontColor(ThemeColor.TEXT_MUTED)
                .width('100%')
              Grid() {
                ForEach(MODE_CHOICES, (choice: ModeChoice) => {
                  GridItem() {
                    Column({ space: ThemeSpace.XS }) {
                      Text(choice.label)
                        .fontSize(ThemeFont.LABEL)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(choice.mode === this.settings.currentMode ?
                          ThemeColor.ACCENT : ThemeColor.TEXT_PRIMARY)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text(choice.hint)
                        .fontSize(ThemeFont.TINY)
                        .fontColor(ThemeColor.TEXT_MUTED)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                    }
                    .width('100%')
                    .height('100%')
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Start)
                    .padding({ left: ThemeSpace.XXL, right: ThemeSpace.XXL })
                    .backgroundColor(choice.mode === this.settings.currentMode ?
                      ThemeColor.BG_SELECTED : ThemeColor.BG_SURFACE_ALT)
                    .borderRadius(ThemeRadius.LG)
                    .border({
                      width: choice.mode === this.settings.currentMode ? 1.5 : 1,
                      color: choice.mode === this.settings.currentMode ?
                        ThemeColor.BORDER_ACCENT : ThemeColor.BORDER_SOFT
                    })
                    .accessibilityText(`${choice.label}${choice.mode === this.settings.currentMode ? '已选' : ''}`)
                    .onClick(() => {
                      this.selectMode(choice.mode);
                    })
                  }
                  .height(64)
                }, (choice: ModeChoice) => `${choice.mode}:${choice.mode === this.settings.currentMode}`)
              }
              .width('100%')
              .height(64 * 2 + ThemeSpace.MD)
              .columnsTemplate('1fr 1fr')
              .columnsGap(ThemeSpace.MD)
              .rowsGap(ThemeSpace.MD)
              .scrollBar(BarState.Off)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(ThemeSpace.XXL)
            .backgroundColor(ThemeColor.BG_SURFACE)
            .borderRadius(ThemeRadius.LG)
            .border({ width: 1, color: ThemeColor.BORDER_SOFT })

            // 2 · 习惯
            Column({ space: ThemeSpace.SM }) {
              Row({ space: ThemeSpace.LG }) {
                Text('习惯')
                  .fontSize(ThemeFont.TITLE)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColor.TEXT_PRIMARY)
                  .layoutWeight(1)
                Text(`${this.habitCount}/${LIST_MAX_COUNT}`)
                  .fontSize(ThemeFont.MICRO)
                  .fontColor(ThemeColor.TEXT_FAINT)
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

              Text(`最多 ${LIST_MAX_COUNT} 项 · 名称 1–20 字 · 启用状态只影响之后创建的花`)
                .fontSize(ThemeFont.MICRO)
                .fontColor(ThemeColor.TEXT_FAINT)
                .width('100%')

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
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(ThemeSpace.XXL)
            .backgroundColor(ThemeColor.BG_SURFACE)
            .borderRadius(ThemeRadius.MD)
            .border({ width: 1, color: ThemeColor.BORDER })

            // 3 · 任务
            Column({ space: ThemeSpace.SM }) {
              Row({ space: ThemeSpace.LG }) {
                Text('任务')
                  .fontSize(ThemeFont.TITLE)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColor.TEXT_PRIMARY)
                  .layoutWeight(1)
                Text(`${this.taskCount}/${LIST_MAX_COUNT}`)
                  .fontSize(ThemeFont.MICRO)
                  .fontColor(ThemeColor.TEXT_FAINT)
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

              Text(`最多 ${LIST_MAX_COUNT} 项 · 名称 1–20 字 · 启用状态只影响之后创建的花`)
                .fontSize(ThemeFont.MICRO)
                .fontColor(ThemeColor.TEXT_FAINT)
                .width('100%')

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
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(ThemeSpace.XXL)
            .backgroundColor(ThemeColor.BG_SURFACE)
            .borderRadius(ThemeRadius.MD)
            .border({ width: 1, color: ThemeColor.BORDER })

            // 4 · 心情映射
            Column({ space: ThemeSpace.SM }) {
              Text('心情映射')
                .fontSize(ThemeFont.TITLE)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColor.TEXT_PRIMARY)
                .width('100%')
              Text('每种心情对应固定颜色，新建心情记录时使用')
                .fontSize(ThemeFont.MICRO)
                .fontColor(ThemeColor.TEXT_FAINT)
                .width('100%')
              ForEach(this.settings.moodPalette, (option: MoodOption) => {
                MoodMappingRow({
                  moodName: option.name,
                  colorId: option.colorId,
                  onPick: (colorId: string): void => {
                    this.pickMoodColor(option.id, colorId);
                  }
                })
              }, (option: MoodOption) => `${option.id}:${option.colorId}`)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(ThemeSpace.XXL)
            .backgroundColor(ThemeColor.BG_SURFACE)
            .borderRadius(ThemeRadius.MD)
            .border({ width: 1, color: ThemeColor.BORDER })

            // 5 · 花肥
            Column({ space: ThemeSpace.MD }) {
              Row({ space: ThemeSpace.LG }) {
                Text('花肥')
                  .fontSize(ThemeFont.TITLE)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(ThemeColor.TEXT_PRIMARY)
                  .layoutWeight(1)
                Text(`${this.wallet.fertilizer}`)
                  .fontSize(ThemeFont.DISPLAY)
                  .fontColor(ThemeColor.ACCENT)
                Text('个')
                  .fontSize(ThemeFont.LABEL)
                  .fontColor(ThemeColor.TEXT_TERTIARY)
              }
              .width('100%')
              .alignItems(VerticalAlign.Bottom)

              Text(`每日首朵绽放 +1 · 断签补救按缺口消耗 · 明细最多保留 ${LEDGER_MAX_ENTRIES} 条`)
                .fontSize(ThemeFont.MICRO)
                .fontColor(ThemeColor.TEXT_FAINT)
                .width('100%')

              LedgerList({ rowsCount: this.ledgerCount, source: this.ledgerSource })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(ThemeSpace.XXL)
            .backgroundColor(ThemeColor.BG_SURFACE)
            .borderRadius(ThemeRadius.MD)
            .border({ width: 1, color: ThemeColor.BORDER })

            // 6 · 偏好
            Column({ space: ThemeSpace.SM }) {
              Text('偏好')
                .fontSize(ThemeFont.TITLE)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColor.TEXT_PRIMARY)
                .width('100%')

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

              Row()
                .width('100%')
                .height(1)
                .backgroundColor(ThemeColor.BG_SURFACE_ALT)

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

              Row()
                .width('100%')
                .height(1)
                .backgroundColor(ThemeColor.BG_SURFACE_ALT)

              SettingsStaticRow({
                label: '引导完成',
                value: this.settings.onboardingDone ? '已完成' : '未完成'
              })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(ThemeSpace.XXL)
            .backgroundColor(ThemeColor.BG_SURFACE)
            .borderRadius(ThemeRadius.MD)
            .border({ width: 1, color: ThemeColor.BORDER })

            // 7 · 数据清除
            Column({ space: ThemeSpace.MD }) {
              Text('数据清除')
                .fontSize(ThemeFont.TITLE)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColor.DANGER)
                .width('100%')
              Text('清除后回到首次启动状态；此操作不可撤销，需要二次确认')
                .fontSize(ThemeFont.MICRO)
                .fontColor(ThemeColor.TEXT_FAINT)
                .width('100%')
              AppButton({
                label: TEXT_CLEAR_BUTTON,
                variant: ButtonVariant.DANGER,
                isEnabled: this.repoReady && !this.clearing,
                onTap: (): void => {
                  this.openClearFirst();
                }
              })
                .width('100%')
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(ThemeSpace.XXL)
            .backgroundColor(ThemeColor.BG_SURFACE)
            .borderRadius(ThemeRadius.MD)
            .border({ width: 1, color: ThemeColor.BORDER })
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
