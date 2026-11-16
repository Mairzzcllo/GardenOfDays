import { ThemeColor, ThemeFont, ThemeLayout, ThemeRadius, ThemeSpace } from '../core/Theme';
import { EmptyState } from './EmptyState';

/** 固定单元格高度：行高 + 上下内边距，保证 Grid 行高可预测。 */
const CELL_HEIGHT: number = ThemeLayout.ROW_HEIGHT + ThemeSpace.PAGE * 2;

/** 网格单元格模型。 */
export class GridCellModel {
  id: string;
  title: string;
  subtitle: string;

  constructor(id: string, title: string, subtitle: string) {
    this.id = id;
    this.title = title;
    this.subtitle = subtitle;
  }
}

/** 数组驱动的 IDataSource：setCells 后整体通知。 */
export class GridCellSource implements IDataSource {
  private cells: GridCellModel[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number {
    return this.cells.length;
  }

  getData(index: number): GridCellModel {
    const cell: GridCellModel | undefined = this.cells[index];
    return cell === undefined ? new GridCellModel('', '', '') : cell;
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

  setCells(cells: GridCellModel[]): void {
    this.cells = cells;
    this.listeners.forEach((listener: DataChangeListener) => {
      listener.onDataReloaded();
    });
  }
}

/** 复用单元格：aboutToReuse 必须重置数据与选中态。 */
@Reusable
@Component
export struct GridCell {
  @Prop cell: GridCellModel = new GridCellModel('', '', '');
  @State selected: boolean = false;
  onCellTap: (id: string) => void = () => {
  };

  aboutToReuse(params: Record<string, Object | undefined | null>): void {
    const next: Object | undefined | null = params.cell;
    if (next instanceof GridCellModel) {
      this.cell = next;
    }
    this.selected = false;
  }

  build() {
    Column({ space: ThemeSpace.XS }) {
      Text(this.cell.title)
        .fontSize(ThemeFont.BODY)
        .fontColor(this.selected ? ThemeColor.ACCENT : ThemeColor.TEXT_PRIMARY)
        .width('100%')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(this.cell.subtitle)
        .fontSize(ThemeFont.MICRO)
        .fontColor(this.selected ? ThemeColor.ACCENT_DIM : ThemeColor.TEXT_MUTED)
        .width('100%')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Start)
    .padding(ThemeSpace.PAGE)
    .backgroundColor(this.selected ? ThemeColor.BG_SELECTED : ThemeColor.BG_SURFACE_ALT)
    .borderRadius(ThemeRadius.MD)
    .border({ width: 1, color: ThemeColor.BORDER })
    .onClick(() => {
      this.selected = !this.selected;
      this.onCellTap(this.cell.id);
    })
  }
}

/**
 * M1 网格骨架：Grid + LazyForEach + 固定单元格高度 + cachedCount。
 * columns 决定 columnsTemplate（如 2 → '1fr 1fr'）。
 * 需要父容器给出确定高度，否则网格高度为 0。
 */
@Component
export struct VirtualGrid {
  @Prop @Watch('onCellsChanged') cells: GridCellModel[] = [];
  @Prop @Watch('onColumnsChanged') columns: number = 2;
  @Prop cachedCount: number = ThemeLayout.LIST_CACHE_COUNT;
  onCellTap: (id: string) => void = () => {
  };
  @State isEmpty: boolean = true;
  @State columnsTemplate: string = '1fr 1fr';
  private source: GridCellSource = new GridCellSource();

  aboutToAppear(): void {
    this.source.setCells(this.cells);
    this.isEmpty = this.cells.length === 0;
    this.columnsTemplate = VirtualGrid.templateOf(this.columns);
  }

  onCellsChanged(): void {
    this.source.setCells(this.cells);
    this.isEmpty = this.cells.length === 0;
  }

  onColumnsChanged(): void {
    this.columnsTemplate = VirtualGrid.templateOf(this.columns);
  }

  private static templateOf(columns: number): string {
    const count: number = columns < 1 ? 1 : Math.floor(columns);
    const parts: string[] = [];
    for (let i: number = 0; i < count; i++) {
      parts.push('1fr');
    }
    return parts.join(' ');
  }

  build() {
    Column() {
      if (this.isEmpty) {
        Column() {
          EmptyState({
            title: '暂无内容',
            description: '添加后会在网格中展示'
          })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Grid() {
          LazyForEach(this.source, (cell: GridCellModel) => {
            GridItem() {
              GridCell({ cell: cell, onCellTap: this.onCellTap })
            }
            .height(CELL_HEIGHT)
          }, (cell: GridCellModel) => cell.id)
        }
        .width('100%')
        .layoutWeight(1)
        .columnsTemplate(this.columnsTemplate)
        .columnsGap(ThemeSpace.XXL)
        .rowsGap(ThemeSpace.XXL)
        .cachedCount(this.cachedCount)
        .scrollBar(BarState.Auto)
      }
    }
    .width('100%')
    .height('100%')
  }
}
