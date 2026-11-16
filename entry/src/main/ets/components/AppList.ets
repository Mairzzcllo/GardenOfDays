import { ThemeColor, ThemeFont, ThemeLayout, ThemeSpace } from '../core/Theme';
import { EmptyState } from './EmptyState';

/** 列表行模型：产品页只构造数据，不关心渲染细节。 */
export class ListRowModel {
  id: string;
  title: string;
  subtitle: string;
  trailing: string;
  switched: boolean;

  constructor(id: string, title: string, subtitle: string) {
    this.id = id;
    this.title = title;
    this.subtitle = subtitle;
    this.trailing = '';
    this.switched = false;
  }
}

/** 数组驱动的 IDataSource：setRows 后整体通知，交给 LazyForEach 复用条目。 */
export class ListRowSource implements IDataSource {
  private rows: ListRowModel[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number {
    return this.rows.length;
  }

  getData(index: number): ListRowModel {
    const row: ListRowModel | undefined = this.rows[index];
    return row === undefined ? new ListRowModel('', '', '') : row;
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

  setRows(rows: ListRowModel[]): void {
    this.rows = rows;
    this.listeners.forEach((listener: DataChangeListener) => {
      listener.onDataReloaded();
    });
  }
}

/**
 * 固定行高列表行。复用必须完整重置 item / 选中态 / 开关，避免上一行状态串到下一行。
 */
@Reusable
@Component
export struct AppListRow {
  @Prop item: ListRowModel = new ListRowModel('', '', '');
  @State selected: boolean = false;
  @State switched: boolean = false;
  onRowTap: (id: string) => void = () => {
  };

  aboutToAppear(): void {
    this.switched = this.item.switched;
  }

  aboutToReuse(params: Record<string, Object | undefined | null>): void {
    const next: Object | undefined | null = params.item;
    if (next instanceof ListRowModel) {
      this.item = next;
      this.switched = next.switched;
    } else {
      this.switched = false;
    }
    this.selected = false;
  }

  build() {
    Row({ space: ThemeSpace.LG }) {
      Column({ space: ThemeSpace.XS }) {
        Text(this.item.title)
          .fontSize(ThemeFont.BODY)
          .fontColor(this.selected ? ThemeColor.ACCENT : ThemeColor.TEXT_PRIMARY)
          .width('100%')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.item.subtitle)
          .fontSize(ThemeFont.MICRO)
          .fontColor(this.selected ? ThemeColor.ACCENT_DIM : ThemeColor.TEXT_MUTED)
          .width('100%')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (this.item.trailing.length > 0) {
        Text(this.item.trailing)
          .fontSize(ThemeFont.MICRO)
          .fontColor(ThemeColor.TEXT_DIM)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }

      Toggle({ type: ToggleType.Switch, isOn: this.switched })
        .width(40)
        .height(22)
        .onChange((isOn: boolean) => {
          this.switched = isOn;
        })
    }
    .width('100%')
    .height('100%')
    .padding({ left: ThemeSpace.PAGE, right: ThemeSpace.PAGE })
    .backgroundColor(this.selected ? ThemeColor.BG_SELECTED : ThemeColor.BG_SURFACE)
    .onClick(() => {
      this.selected = !this.selected;
      this.onRowTap(this.item.id);
    })
  }
}

/**
 * M1 产品列表骨架：List + LazyForEach + 固定行高 + cachedCount。
 * rows 变更（父组件重新赋值数组）时经 @Watch 整体刷新数据源。
 * 需要父容器给出确定高度（例如 .layoutWeight(1)），否则列表高度为 0。
 */
@Component
export struct AppList {
  @Prop @Watch('onRowsChanged') rows: ListRowModel[] = [];
  @Prop cachedCount: number = ThemeLayout.LIST_CACHE_COUNT;
  onRowTap: (id: string) => void = () => {
  };
  @State isEmpty: boolean = true;
  private source: ListRowSource = new ListRowSource();

  aboutToAppear(): void {
    this.source.setRows(this.rows);
    this.isEmpty = this.rows.length === 0;
  }

  onRowsChanged(): void {
    this.source.setRows(this.rows);
    this.isEmpty = this.rows.length === 0;
  }

  build() {
    Column() {
      if (this.isEmpty) {
        Column() {
          EmptyState({
            title: '暂无内容',
            description: '添加第一条记录后会显示在这里'
          })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List({ space: 0 }) {
          LazyForEach(this.source, (item: ListRowModel) => {
            ListItem() {
              AppListRow({ item: item, onRowTap: this.onRowTap })
            }
            .height(ThemeLayout.ROW_HEIGHT)
          }, (item: ListRowModel) => item.id)
        }
        .width('100%')
        .layoutWeight(1)
        .cachedCount(this.cachedCount)
        .scrollBar(BarState.Auto)
        .divider({ strokeWidth: 1, color: ThemeColor.BG_ROOT })
      }
    }
    .width('100%')
    .height('100%')
  }
}
