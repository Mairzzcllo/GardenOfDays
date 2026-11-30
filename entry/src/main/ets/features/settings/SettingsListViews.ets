// M4 设置页列表：习惯/任务行、花肥流水行与各自的 IDataSource。
// 行组件 @Reusable：aboutToReuse 必须完整重置 item，避免上一行内容串行。
import {
  ThemeColor,
  ThemeFont,
  ThemeLayout,
  ThemeMoodColor,
  ThemePaper,
  ThemeRadius,
  ThemeSpace
} from '../../core/Theme';
import { DailyTask, Habit, LEDGER_MAX_ENTRIES, Wallet } from '../../data/Dto';
import { ledgerRows, WalletLedgerRow } from './pure/settingsModel';

const ITEM_ROW_HEIGHT: number = ThemeLayout.ROW_HEIGHT;
const LEDGER_ROW_HEIGHT: number = 44;
const LEDGER_MAX_HEIGHT: number = 200;
const CACHE_COUNT: number = ThemeLayout.LIST_CACHE_COUNT;
const ACTION_SIZE: number = 24;
const DOT_SIZE: number = 10;
const LEDGER_DATE_WIDTH: number = 84;

/** 习惯/任务行模型：只承载渲染字段，业务判定留在 settingsModel。 */
export class SettingsItemRow {
  id: string = '';
  name: string = '';
  colorId: string = 'amber';
  enabled: boolean = true;
  first: boolean = true;
  last: boolean = true;
}

function itemRowOf(id: string, name: string, colorId: string, enabled: boolean,
  index: number, total: number): SettingsItemRow {
  const row: SettingsItemRow = new SettingsItemRow();
  row.id = id;
  row.name = name;
  row.colorId = colorId;
  row.enabled = enabled;
  row.first = index === 0;
  row.last = index === total - 1;
  return row;
}

export function habitItemRows(habits: Habit[]): SettingsItemRow[] {
  const rows: SettingsItemRow[] = [];
  for (let i: number = 0; i < habits.length; i++) {
    const habit: Habit = habits[i];
    rows.push(itemRowOf(habit.id, habit.name, habit.colorId, habit.enabled, i, habits.length));
  }
  return rows;
}

export function taskItemRows(tasks: DailyTask[]): SettingsItemRow[] {
  const rows: SettingsItemRow[] = [];
  for (let i: number = 0; i < tasks.length; i++) {
    const task: DailyTask = tasks[i];
    rows.push(itemRowOf(task.id, task.name, task.colorId, task.enabled, i, tasks.length));
  }
  return rows;
}

/** 花肥流水行模型：日期 / 中文原因 / 带符号数量。 */
export class LedgerRowModel {
  key: string = '';
  dateText: string = '';
  label: string = '';
  deltaText: string = '';
  positive: boolean = false;
}

function pad2(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

/** 流水时间显示为 MM-dd HH:mm，与页面其他文案保持同一时区口径。 */
export function formatLedgerDate(atMs: number): string {
  const date: Date = new Date(atMs);
  return `${pad2(date.getMonth() + 1)}-${pad2(date.getDate())} ` +
    `${pad2(date.getHours())}:${pad2(date.getMinutes())}`;
}

export function ledgerRowModels(wallet: Wallet): LedgerRowModel[] {
  const rows: LedgerRowModel[] = [];
  const source: WalletLedgerRow[] = ledgerRows(wallet);
  const limit: number = source.length > LEDGER_MAX_ENTRIES ? LEDGER_MAX_ENTRIES : source.length;
  for (let i: number = 0; i < limit; i++) {
    const item: WalletLedgerRow = source[i];
    const row: LedgerRowModel = new LedgerRowModel();
    row.key = `${i}-${item.at}-${item.reason}`;
    row.dateText = formatLedgerDate(item.at);
    row.label = item.label;
    row.deltaText = item.delta > 0 ? `+${item.delta}` : `${item.delta}`;
    row.positive = item.delta > 0;
    rows.push(row);
  }
  return rows;
}

/** 数组驱动数据源：setRows 后整体重载，LazyForEach 只复用可见条目。 */
export class SettingsRowSource implements IDataSource {
  private rows: SettingsItemRow[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number {
    return this.rows.length;
  }

  getData(index: number): SettingsItemRow {
    const row: SettingsItemRow | undefined = this.rows[index];
    return row === undefined ? new SettingsItemRow() : row;
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const index: number = this.listeners.indexOf(listener);
    if (index >= 0) {
      this.listeners.splice(index, 1);
    }
  }

  setRows(rows: SettingsItemRow[]): void {
    this.rows = rows;
    this.listeners.forEach((listener: DataChangeListener) => {
      listener.onDataReloaded();
    });
  }
}

export class LedgerRowSource implements IDataSource {
  private rows: LedgerRowModel[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number {
    return this.rows.length;
  }

  getData(index: number): LedgerRowModel {
    const row: LedgerRowModel | undefined = this.rows[index];
    return row === undefined ? new LedgerRowModel() : row;
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const index: number = this.listeners.indexOf(listener);
    if (index >= 0) {
      this.listeners.splice(index, 1);
    }
  }

  setRows(rows: LedgerRowModel[]): void {
    this.rows = rows;
    this.listeners.forEach((listener: DataChangeListener) => {
      listener.onDataReloaded();
    });
  }
}

/** 行内紧凑按钮：上移/下移/编辑/删除共用，宽度固定以保持行高稳定。 */
@Component
export struct SettingsActionButton {
  @Prop label: string = '';
  @Prop accLabel: string = '';
  @Prop isEnabled: boolean = true;
  onTap: () => void = () => {
  };

  build() {
    Button(this.label)
      .width(ACTION_SIZE)
      .height(ACTION_SIZE)
      .padding(0)
      .fontSize(ThemeFont.MICRO)
      .fontColor(this.isEnabled ? ThemeColor.TEXT_SECONDARY : ThemeColor.TEXT_DISABLED)
      .backgroundColor(ThemePaper.BODY)
      .borderRadius(ThemeRadius.PILL)
      .border({ width: 1, color: ThemePaper.OUTLINE })
      .enabled(this.isEnabled)
      .accessibilityText(this.accLabel)
      .onClick(() => {
        if (this.isEnabled) {
          this.onTap();
        }
      })
  }
}

/** 习惯/任务行：启用开关、色点、名称、上移/下移/编辑/删除。 */
@Reusable
@Component
export struct SettingsItemRowView {
  @Prop item: SettingsItemRow = new SettingsItemRow();
  onRowToggle: (id: string, enabled: boolean) => void = () => {
  };
  onRowMove: (id: string, delta: number) => void = () => {
  };
  onRowEdit: (id: string) => void = () => {
  };
  onRowDelete: (id: string) => void = () => {
  };

  aboutToReuse(params: Record<string, Object | undefined | null>): void {
    const next: Object | undefined | null = params.item;
    if (next instanceof SettingsItemRow) {
      this.item = next;
    }
  }

  build() {
    Row({ space: ThemeSpace.MD }) {
      Toggle({ type: ToggleType.Switch, isOn: this.item.enabled })
        .width(40)
        .height(22)
        .selectedColor(ThemeColor.PRIMARY)
        .accessibilityText(this.item.name)
        .onChange((isOn: boolean) => {
          if (isOn !== this.item.enabled) {
            this.onRowToggle(this.item.id, isOn);
          }
        })

      Row()
        .width(DOT_SIZE)
        .height(DOT_SIZE)
        .borderRadius(DOT_SIZE / 2)
        .backgroundColor(ThemeMoodColor.colorOf(this.item.colorId))
        .border({ width: 1.5, color: ThemePaper.BODY })

      Text(this.item.name)
        .fontSize(ThemeFont.LABEL)
        .fontColor(this.item.enabled ? ThemeColor.TEXT_PRIMARY : ThemeColor.TEXT_MUTED)
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      SettingsActionButton({
        label: '↑',
        accLabel: '上移',
        isEnabled: !this.item.first,
        onTap: (): void => {
          this.onRowMove(this.item.id, -1);
        }
      })
      SettingsActionButton({
        label: '↓',
        accLabel: '下移',
        isEnabled: !this.item.last,
        onTap: (): void => {
          this.onRowMove(this.item.id, 1);
        }
      })
      SettingsActionButton({
        label: '改',
        accLabel: '编辑',
        onTap: (): void => {
          this.onRowEdit(this.item.id);
        }
      })
      SettingsActionButton({
        label: '删',
        accLabel: '删除',
        onTap: (): void => {
          this.onRowDelete(this.item.id);
        }
      })
    }
    .width('100%')
    .height('100%')
    .padding({ left: ThemeSpace.MD, right: ThemeSpace.MD })
    .backgroundColor(Color.Transparent)
  }
}

/**
 * 习惯/任务列表：List + LazyForEach + cachedCount。
 * 行数 ≤5 也按虚拟列表实现；高度按行数计算，超出部分交给外层 Scroll。
 */
@Component
export struct SettingsItemList {
  @Prop rowsCount: number = 0;
  @Prop emptyTitle: string = '';
  @Prop emptyDescription: string = '';
  source: SettingsRowSource = new SettingsRowSource();
  onRowToggle: (id: string, enabled: boolean) => void = () => {
  };
  onRowMove: (id: string, delta: number) => void = () => {
  };
  onRowEdit: (id: string) => void = () => {
  };
  onRowDelete: (id: string) => void = () => {
  };

  build() {
    Column() {
      if (this.rowsCount === 0) {
        Text(this.emptyTitle)
          .fontSize(ThemeFont.BODY)
          .fontColor(ThemeColor.TEXT_MUTED)
          .width('100%')
          .padding({ top: ThemeSpace.LG, bottom: ThemeSpace.LG })
        Text(this.emptyDescription)
          .fontSize(ThemeFont.CAPTION)
          .fontColor(ThemeColor.TEXT_FAINT)
          .width('100%')
          .padding({ bottom: ThemeSpace.LG })
      } else {
        List({ space: 0 }) {
          LazyForEach(this.source, (item: SettingsItemRow) => {
            ListItem() {
              SettingsItemRowView({
                item: item,
                onRowToggle: this.onRowToggle,
                onRowMove: this.onRowMove,
                onRowEdit: this.onRowEdit,
                onRowDelete: this.onRowDelete
              })
            }
            .height(ITEM_ROW_HEIGHT)
          }, (item: SettingsItemRow) => item.id)
        }
        .width('100%')
        .height(this.rowsCount * ITEM_ROW_HEIGHT)
        .cachedCount(CACHE_COUNT)
        .scrollBar(BarState.Off)
        .divider({ strokeWidth: 1, color: ThemePaper.DIVIDER })
        .nestedScroll({
          scrollForward: NestedScrollMode.SELF_FIRST,
          scrollBackward: NestedScrollMode.SELF_FIRST
        })
      }
    }
    .width('100%')
  }
}

/** 花肥流水行：日期 / 原因 / ±数量（正数绿色，负数警示色）。 */
@Reusable
@Component
export struct LedgerRowView {
  @Prop item: LedgerRowModel = new LedgerRowModel();

  aboutToReuse(params: Record<string, Object | undefined | null>): void {
    const next: Object | undefined | null = params.item;
    if (next instanceof LedgerRowModel) {
      this.item = next;
    }
  }

  build() {
    Row({ space: ThemeSpace.LG }) {
      Text(this.item.dateText)
        .fontSize(ThemeFont.MICRO)
        .fontColor(ThemeColor.TEXT_FAINT)
        .width(LEDGER_DATE_WIDTH)
      Text(this.item.label)
        .fontSize(ThemeFont.LABEL)
        .fontColor(ThemeColor.TEXT_SECONDARY)
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(this.item.deltaText)
        .fontSize(ThemeFont.LABEL)
        .fontColor(this.item.positive ? ThemeColor.SUCCESS : ThemeColor.DANGER)
    }
    .width('100%')
    .height('100%')
    .padding({ left: ThemeSpace.MD, right: ThemeSpace.MD })
    .backgroundColor(Color.Transparent)
  }
}

/** 流水列表：最近 200 条、倒序，数据源由 ledgerRows 生成。 */
@Component
export struct LedgerList {
  @Prop rowsCount: number = 0;
  source: LedgerRowSource = new LedgerRowSource();

  private listHeight(): number {
    const full: number = this.rowsCount * LEDGER_ROW_HEIGHT;
    return full > LEDGER_MAX_HEIGHT ? LEDGER_MAX_HEIGHT : full;
  }

  build() {
    Column() {
      if (this.rowsCount === 0) {
        Text('暂无花肥流水')
          .fontSize(ThemeFont.CAPTION)
          .fontColor(ThemeColor.TEXT_FAINT)
          .width('100%')
          .padding({ top: ThemeSpace.LG, bottom: ThemeSpace.LG })
      } else {
        List({ space: 0 }) {
          LazyForEach(this.source, (item: LedgerRowModel) => {
            ListItem() {
              LedgerRowView({ item: item })
            }
            .height(LEDGER_ROW_HEIGHT)
          }, (item: LedgerRowModel) => item.key)
        }
        .width('100%')
        .height(this.listHeight())
        .cachedCount(CACHE_COUNT)
        .scrollBar(BarState.Auto)
        .divider({ strokeWidth: 1, color: ThemePaper.DIVIDER })
        .nestedScroll({
          scrollForward: NestedScrollMode.SELF_FIRST,
          scrollBackward: NestedScrollMode.SELF_FIRST
        })
      }
    }
    .width('100%')
  }
}
