/**
 * 200 项虚拟列表探针：List + LazyForEach + cachedCount + 固定行高 + @Reusable 完整 reset。
 * HUD 用静态计数 + 定时快照刷新，避免在条目 aboutToAppear 里直接改页面的 @State。
 */

import { ThemeColor, ThemeFont, ThemeLayout } from '../core/Theme';

const ROW_HEIGHT: number = ThemeLayout.ROW_HEIGHT;
const CACHE_COUNT: number = ThemeLayout.LIST_CACHE_COUNT;
const HUD_REFRESH_MS: number = 400;

export class RowItem {
  readonly index: number;
  readonly title: string;
  readonly note: string;
  readonly parity: number;

  constructor(index: number) {
    this.index = index;
    this.title = `花园行 ${index + 1}`;
    const mod: number = index % 3;
    const mode: string = mod === 0 ? '打卡' : (mod === 1 ? '心情' : '任务');
    this.note = `${mode} · day-${(index % 28) + 1} · 固定行高 ${ROW_HEIGHT}vp`;
    this.parity = index % 2;
  }
}

export class RowDataSource implements IDataSource {
  private readonly total: number;
  private listeners: DataChangeListener[] = [];
  private cache: Map<number, RowItem> = new Map();

  constructor(total: number) {
    this.total = total;
  }

  totalCount(): number {
    return this.total;
  }

  getData(index: number): RowItem {
    const cached: RowItem | undefined = this.cache.get(index);
    if (cached !== undefined) {
      return cached;
    }
    const item: RowItem = new RowItem(index);
    this.cache.set(index, item);
    return item;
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
}

export class ListProbeStats {
  static created: number = 0;
  static reused: number = 0;
  static inPool: number = 0;
  static firstVisible: number = -1;
  static lastVisible: number = -1;
  static tappedIndex: number = -1;
  static total: number = 0;
  private static nextToken: number = 1;

  static reset(total: number): void {
    ListProbeStats.created = 0;
    ListProbeStats.reused = 0;
    ListProbeStats.inPool = 0;
    ListProbeStats.firstVisible = -1;
    ListProbeStats.lastVisible = -1;
    ListProbeStats.tappedIndex = -1;
    ListProbeStats.total = total;
  }

  static takeToken(): number {
    const token: number = ListProbeStats.nextToken;
    ListProbeStats.nextToken += 1;
    return token;
  }
}

@Reusable
@Component
export struct VirtualRow {
  @Prop item: RowItem = new RowItem(0);
  @State tapped: boolean = false;
  @State switched: boolean = false;
  private instanceToken: number = -1;

  aboutToAppear(): void {
    if (this.instanceToken < 0) {
      this.instanceToken = ListProbeStats.takeToken();
      ListProbeStats.created += 1;
    }
  }

  aboutToReuse(params: Record<string, Object | undefined | null>): void {
    ListProbeStats.reused += 1;
    if (ListProbeStats.inPool > 0) {
      ListProbeStats.inPool -= 1;
    }
    // 显式同步行数据，再清掉上一行的选中态与开关，避免复用串行。
    const next: Object | undefined | null = params.item;
    if (next instanceof RowItem) {
      this.item = next;
    }
    this.tapped = false;
    this.switched = false;
  }

  aboutToRecycle(): void {
    ListProbeStats.inPool += 1;
  }

  build() {
    Row({ space: 8 }) {
      Text(`${this.item.index + 1}`)
        .fontSize(ThemeFont.MICRO)
        .fontColor(ThemeColor.TEXT_FAINT)
        .width(38)
        .textAlign(TextAlign.End)

      Column({ space: 2 }) {
        Text(this.item.title)
          .fontSize(ThemeFont.BODY)
          .fontColor(this.tapped ? ThemeColor.ACCENT : ThemeColor.TEXT_PRIMARY)
          .width('100%')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.item.note)
          .fontSize(ThemeFont.MICRO)
          .fontColor(this.tapped ? ThemeColor.ACCENT_DIM : ThemeColor.TEXT_MUTED)
          .width('100%')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Toggle({ type: ToggleType.Switch, isOn: this.switched })
        .width(40)
        .height(22)
        .onChange((isOn: boolean) => {
          this.switched = isOn;
        })

      Text(this.tapped ? '已标记' : '标记')
        .fontSize(ThemeFont.MICRO)
        .fontColor(this.tapped ? ThemeColor.SUCCESS : ThemeColor.TEXT_DIM)
        .width(44)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 10, right: 10 })
    .backgroundColor(this.tapped ? ThemeColor.BG_SELECTED :
      (this.item.parity === 0 ? ThemeColor.BG_SURFACE_ALT : ThemeColor.BG_SURFACE))
    .onClick(() => {
      this.tapped = !this.tapped;
      ListProbeStats.tappedIndex = this.item.index;
    })
  }
}

@Component
export struct VirtualList {
  private source: RowDataSource = new RowDataSource(200);
  private scroller: Scroller = new Scroller();
  @State total: number = 0;
  @State created: number = 0;
  @State reused: number = 0;
  @State inPool: number = 0;
  @State firstVisible: number = -1;
  @State lastVisible: number = -1;
  private timerId: number = -1;

  aboutToAppear(): void {
    this.total = this.source.totalCount();
    ListProbeStats.reset(this.total);
    this.syncStats();
    this.timerId = setInterval(() => {
      this.syncStats();
    }, HUD_REFRESH_MS);
  }

  aboutToDisappear(): void {
    if (this.timerId >= 0) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
  }

  private syncStats(): void {
    this.created = ListProbeStats.created;
    this.reused = ListProbeStats.reused;
    this.inPool = ListProbeStats.inPool;
    this.firstVisible = ListProbeStats.firstVisible;
    this.lastVisible = ListProbeStats.lastVisible;
  }

  private onScreen(): number {
    const onScreen: number = this.created - this.inPool;
    return onScreen < 0 ? 0 : onScreen;
  }

  private visibleCount(): number {
    if (this.lastVisible < this.firstVisible) {
      return 0;
    }
    return this.lastVisible - this.firstVisible + 1;
  }

  build() {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Text(`LazyForEach · ${this.total} 项 · cachedCount ${CACHE_COUNT}`)
          .fontSize(ThemeFont.MICRO)
          .fontColor(ThemeColor.TEXT_FAINT)
          .layoutWeight(1)
        Button('顶部')
          .height(26)
          .fontSize(ThemeFont.MICRO)
          .backgroundColor(ThemeColor.BG_CONTROL)
          .onClick(() => {
            this.scroller.scrollToIndex(0, true);
          })
        Button('末尾')
          .height(26)
          .fontSize(ThemeFont.MICRO)
          .backgroundColor(ThemeColor.BG_CONTROL)
          .onClick(() => {
            this.scroller.scrollToIndex(this.total - 1, true, ScrollAlign.START);
          })
      }
      .width('100%')

      Column({ space: 2 }) {
        Text(`已创建 ${this.created} · 复用 ${this.reused} · 在屏 ${this.onScreen()} · 池内 ${this.inPool}`)
          .fontSize(ThemeFont.MICRO)
          .fontColor(ThemeColor.SUCCESS)
          .width('100%')
        Text(`可视区 [${this.firstVisible}, ${this.lastVisible}]（${this.visibleCount()} 条）` +
          ` / ${this.total} · 行高 ${ROW_HEIGHT}vp`)
          .fontSize(ThemeFont.MICRO)
          .fontColor(ThemeColor.TEXT_TERTIARY)
          .width('100%')
        Text('判定：滚动时“已创建”停在 可视+缓冲（个位数/十几），复用数持续增长')
          .fontSize(ThemeFont.TINY)
          .fontColor(ThemeColor.TEXT_DIM)
          .width('100%')
      }
      .width('100%')
      .padding(6)
      .backgroundColor(ThemeColor.BG_SURFACE)
      .borderRadius(6)

      List({ space: 0, scroller: this.scroller }) {
        LazyForEach(this.source, (item: RowItem) => {
          ListItem() {
            VirtualRow({ item: item })
          }
          .height(ROW_HEIGHT)
        }, (item: RowItem) => `row-${item.index}`)
      }
      .width('100%')
      .height(340)
      .cachedCount(CACHE_COUNT)
      .scrollBar(BarState.Auto)
      .nestedScroll({
        scrollForward: NestedScrollMode.SELF_FIRST,
        scrollBackward: NestedScrollMode.SELF_FIRST
      })
      .divider({ strokeWidth: 1, color: ThemeColor.BG_ROOT })
      .onScrollIndex((start: number, end: number, _center: number) => {
        ListProbeStats.firstVisible = start;
        ListProbeStats.lastVisible = end;
        this.firstVisible = start;
        this.lastVisible = end;
      })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
