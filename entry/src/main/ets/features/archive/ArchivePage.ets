// F4 月度流水：搜索、状态、补记标记；点击行看只读详情。
// 只读 Repository；不创建/修改记录，备注编辑仍由花园详情进入补种页。
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppButton, ButtonVariant } from '../../components/AppButton';
import { NavBackButton } from '../../components/NavBackButton';
import { RoundIconButton } from '../../components/RoundIconButton';
import { DataService } from '../../core/DataService';
import { DialogManager, DialogOptions } from '../../core/DialogManager';
import { NavigationController } from '../../core/NavigationController';
import { SafeArea, SafeAreaInsets } from '../../core/SafeArea';
import {
  ThemeColor,
  ThemeFont,
  ThemeMoodColor,
  ThemePaper,
  ThemeRadius,
  ThemeSpace
} from '../../core/Theme';
import { IDataRepository } from '../../data/RepositoryPort';
import { isFutureMonth, monthOf, isYearMonth } from '../../domain/monthKey';
import { toDayKey } from '../../domain/dateKey';
import { ArchiveDataSource } from './ArchiveDataSource';
import {
  ArchiveRow,
  archiveMonthLabel,
  archiveSummaryText,
  buildArchiveRows,
  filterArchiveRows
} from './pure/archiveModel';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';
const DIALOG_TOKEN: string = 'archive';
const FALLBACK_TOP_VP: number = 28;
const FALLBACK_BOTTOM_VP: number = 20;
const ROW_HEIGHT: number = 76;

@Reusable
@Component
struct ArchiveRowItem {
  @Prop row: ArchiveRow = {
    dateKey: '', dayLabel: '', flowerId: '', flowerName: '', colorId: '', colorName: '',
    meaning: '', modeLabel: '', status: 'growing', statusLabel: '', note: '', late: false
  };
  onTap: (row: ArchiveRow) => void = (): void => {
  };

  aboutToReuse(params: Record<string, Object | undefined | null>): void {
    const next: Object | undefined | null = params.row;
    if (next !== undefined && next !== null) {
      this.row = next as ArchiveRow;
    }
  }

  private statusColor(): string {
    if (this.row.status === 'withered') {
      return ThemeColor.DANGER;
    }
    if (this.row.status === 'growing') {
      return ThemeColor.ACCENT;
    }
    return ThemeColor.SUCCESS;
  }

  build() {
    Row({ space: ThemeSpace.MD }) {
      Column()
        .width(8)
        .height(36)
        .borderRadius(4)
        .backgroundColor(ThemeMoodColor.colorOf(this.row.colorId))

      Column({ space: ThemeSpace.XS }) {
        Row({ space: ThemeSpace.SM }) {
          Text(this.row.dayLabel)
            .fontSize(ThemeFont.LABEL)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.TEXT_PRIMARY)
          if (this.row.late) {
            Text('补记')
              .fontSize(ThemeFont.TINY)
              .fontColor(ThemeColor.ACCENT)
              .padding({ left: 4, right: 4, top: 1, bottom: 1 })
              .border({ width: 1, color: ThemeColor.BORDER_ACCENT })
              .borderRadius(ThemeRadius.PILL)
          }
        }
        .width('100%')
        Text(`${this.row.flowerName} · ${this.row.colorName}`)
          .fontSize(ThemeFont.CAPTION)
          .fontColor(ThemeColor.TEXT_SECONDARY)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(this.row.note.length > 0 ? this.row.note : '没有备注')
          .fontSize(ThemeFont.MICRO)
          .fontColor(this.row.note.length > 0 ? ThemeColor.TEXT_MUTED : ThemeColor.TEXT_FAINT)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text(this.row.statusLabel)
        .fontSize(ThemeFont.TINY)
        .fontColor(this.statusColor())
        .padding({
          left: ThemeSpace.MD,
          right: ThemeSpace.MD,
          top: ThemeSpace.XS,
          bottom: ThemeSpace.XS
        })
        .backgroundColor(ThemeColor.BG_SURFACE)
        .borderRadius(ThemeRadius.PILL)
    }
    .width('100%')
    .height(ROW_HEIGHT)
    .padding({ left: ThemeSpace.MD, right: ThemeSpace.MD })
    .alignItems(VerticalAlign.Center)
    .onClick((): void => {
      this.onTap(this.row);
    })
  }
}

/** 月度流水页：默认打开传入月份（空串 = 当前月）。 */
@Component
export struct ArchivePage {
  initialMonth: string = '';
  /** F8：把当前月份交给长图页。 */
  onOpenShare: (month: string) => void = (_month: string): void => {
  };
  /** AI 回顾：把当前月份交给回顾页。 */
  onOpenReview: (month: string) => void = (_month: string): void => {
  };

  @State month: string = '';
  @State todayKey: string = '';
  @State query: string = '';
  @State rowCount: number = 0;
  @State summary: string = '';
  @State isEmpty: boolean = true;
  @State reviewTitle: string = '';
  @State pickerOpen: boolean = false;
  @State pickerYear: number = 0;
  @State insets: SafeAreaInsets = new SafeAreaInsets();

  private readonly nav: NavigationController = NavigationController.getInstance();
  private readonly dialog: DialogManager = DialogManager.getInstance();
  private readonly source: ArchiveDataSource = new ArchiveDataSource();
  private allRows: ArchiveRow[] = [];
  private disposed: boolean = false;

  aboutToAppear(): void {
    this.disposed = false;
    this.dialog.attach(this.getUIContext(), DIALOG_TOKEN);
    this.measureSafeArea();
    this.todayKey = toDayKey(new Date());
    this.month = isYearMonth(this.initialMonth) && !isFutureMonth(this.initialMonth, this.todayKey) ?
      this.initialMonth : monthOf(this.todayKey);
    this.pickerYear = Number(this.month.substring(0, 4));
    this.reload();
    hilog.info(DOMAIN, TAG, '[GOD] archive page appear month=%{public}s', this.month);
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.dialog.dismissAll();
    this.dialog.detach(DIALOG_TOKEN);
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] archive page disappear');
  }

  private async measureSafeArea(): Promise<void> {
    const insets: SafeAreaInsets = await SafeArea.measure(this.getUIContext());
    if (!this.disposed) {
      this.insets = insets;
    }
  }

  private topPadding(): number {
    return this.insets.top > 0 ? this.insets.top + ThemeSpace.LG : FALLBACK_TOP_VP;
  }

  private bottomPadding(): number {
    return this.insets.bottom > 0 ? this.insets.bottom + ThemeSpace.PAGE : FALLBACK_BOTTOM_VP;
  }

  private reload(): void {
    const repo: IDataRepository | null = DataService.getRepository();
    if (repo === null) {
      this.allRows = [];
      this.applyRows();
      return;
    }
    this.allRows = buildArchiveRows(repo.listDays(), this.month);
    this.applyRows();
    const existing = repo.getReview(this.month);
    this.reviewTitle = existing === null ? '' : existing.title;
    hilog.info(DOMAIN, TAG, '[GOD] archive loaded month=%{public}s rows=%{public}d',
      this.month, this.allRows.length);
  }

  private applyRows(): void {
    const rows: ArchiveRow[] = filterArchiveRows(this.allRows, this.query);
    this.source.setRows(rows);
    this.rowCount = rows.length;
    this.summary = archiveSummaryText(this.allRows);
    this.isEmpty = this.allRows.length === 0;
  }

  private selectMonth(month: string): void {
    if (isFutureMonth(month, this.todayKey)) {
      return;
    }
    this.month = month;
    this.pickerOpen = false;
    this.reload();
  }

  private shiftYear(delta: number): void {
    this.pickerYear += delta;
  }

  private monthLabel(monthNumber: number): string {
    return `${monthNumber} 月`;
  }

  private pickerMonth(monthNumber: number): string {
    return `${this.pickerYear}-${monthNumber < 10 ? '0' : ''}${monthNumber}`;
  }

  private openRow(row: ArchiveRow): void {
    const options: DialogOptions = new DialogOptions();
    options.key = `archive-row-${row.dateKey}`;
    options.title = row.dayLabel;
    options.message = [
      `${row.flowerName} · ${row.colorName}`,
      `花语：${row.meaning}`,
      `模式：${row.modeLabel}`,
      `状态：${row.statusLabel}${row.late ? ' · 补记' : ''}`,
      `备注：${row.note.length > 0 ? row.note : '无'}`
    ].join('\n');
    options.primaryText = '关闭';
    options.hasSecondary = false;
    options.dismissOnMask = true;
    this.dialog.show(options);
  }

  @Builder
  monthPicker() {
    Column({ space: ThemeSpace.SECTION }) {
      Row() {
        RoundIconButton({
          icon: $r('app.media.ic_arrow_left'),
          accessibilityLabelText: '上一年',
          onTap: (): void => {
            this.shiftYear(-1);
          }
        })
        Text(`${this.pickerYear} 年`)
          .fontSize(ThemeFont.HEADLINE)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.TEXT_PRIMARY)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        RoundIconButton({
          icon: $r('app.media.ic_arrow_right'),
          accessibilityLabelText: '下一年',
          onTap: (): void => {
            this.shiftYear(1);
          }
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Grid() {
        ForEach([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12], (n: number) => {
          GridItem() {
            Text(this.monthLabel(n))
              .fontSize(ThemeFont.LABEL)
              .fontColor(this.pickerMonth(n) === this.month ? ThemeColor.TEXT_ON_PRIMARY :
                ThemeColor.TEXT_SECONDARY)
              .width('100%')
              .height(38)
              .textAlign(TextAlign.Center)
              .backgroundColor(this.pickerMonth(n) === this.month ? ThemeColor.PRIMARY :
                ThemeColor.BG_SURFACE)
              .borderRadius(ThemeRadius.MD)
              .onClick((): void => {
                this.selectMonth(this.pickerMonth(n));
              })
          }
          .height(38)
        }, (n: number) => `${this.pickerMonth(n)}`)
      }
      .width('100%')
      .height(38 * 4 + ThemeSpace.MD * 3)
      .columnsTemplate('1fr 1fr 1fr 1fr')
      .columnsGap(ThemeSpace.MD)
      .rowsGap(ThemeSpace.MD)
      .scrollBar(BarState.Off)

      AppButton({
        label: '取消',
        compact: true,
        onTap: (): void => {
          this.pickerOpen = false;
        }
      })
        .width('100%')
    }
    .width('86%')
    .padding(ThemeSpace.SECTION)
    .backgroundColor(ThemeColor.BG_RAISED)
    .borderRadius(ThemeRadius.DIALOG)
    .border({ width: 1, color: ThemePaper.OUTLINE })
  }

  @Builder
  reviewCard() {
    Row({ space: ThemeSpace.MD }) {
      Column({ space: 2 }) {
        Text('AI 撰写')
          .fontSize(ThemeFont.TINY)
          .fontColor(ThemeColor.ACCENT)
          .padding({ left: 6, right: 6, top: 1, bottom: 1 })
          .backgroundColor(ThemeColor.BG_ACCENT_SOFT)
          .borderRadius(ThemeRadius.PILL)
        Text(this.reviewTitle.length > 0 ? '回顾已写好' :
          `让花园写一篇 ${Number(this.month.substring(5, 7))} 月回顾`)
          .fontSize(ThemeFont.LABEL)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.TEXT_PRIMARY)
          .width('100%')
        Text(this.reviewTitle.length > 0 ? `「${this.reviewTitle}」` :
          `读这 ${this.allRows.length} 天的记录，写成一页小结`)
          .fontSize(ThemeFont.MICRO)
          .fontColor(ThemeColor.TEXT_MUTED)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      AppButton({
        label: this.reviewTitle.length > 0 ? '查看' : '生成',
        compact: true,
        variant: this.reviewTitle.length > 0 ? ButtonVariant.GHOST : ButtonVariant.PRIMARY,
        onTap: (): void => {
          this.onOpenReview(this.month);
        }
      })
    }
    .width('100%')
    .padding(ThemeSpace.MD)
    .alignItems(VerticalAlign.Center)
    .backgroundColor(ThemeColor.BG_SURFACE)
    .borderRadius(ThemeRadius.LG)
    .border({ width: 1, color: ThemeColor.BORDER_ACCENT })
    .margin({ top: ThemeSpace.SM })
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Center }) {
        Column() {
          Row({ space: ThemeSpace.MD }) {
            NavBackButton({
              onTap: (): void => {
                this.nav.pop();
              }
            })
            Text('记录')
              .fontSize(ThemeFont.TITLE)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColor.TEXT_PRIMARY)
              .layoutWeight(1)
            Text(`${this.month.substring(5, 7) === '0' ? this.month.substring(6, 7) :
              this.month.substring(5, 7)} 月 ▾`)
              .fontSize(ThemeFont.CAPTION)
              .fontColor(ThemeColor.TEXT_SECONDARY)
              .padding({
                left: ThemeSpace.LG,
                right: ThemeSpace.LG,
                top: ThemeSpace.SM,
                bottom: ThemeSpace.SM
              })
              .backgroundColor(ThemeColor.BG_SURFACE)
              .borderRadius(ThemeRadius.PILL)
              .onClick((): void => {
                this.pickerYear = Number(this.month.substring(0, 4));
                this.pickerOpen = true;
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .padding({ left: ThemeSpace.PAGE, right: ThemeSpace.PAGE, top: this.topPadding() })

          Text(archiveMonthLabel(this.month))
            .fontSize(ThemeFont.MICRO)
            .fontColor(ThemeColor.TEXT_FAINT)
            .width('100%')
            .padding({ left: ThemeSpace.PAGE, right: ThemeSpace.PAGE, top: ThemeSpace.SM })
          Text(this.summary)
            .fontSize(ThemeFont.MICRO)
            .fontColor(ThemeColor.TEXT_MUTED)
            .width('100%')
            .padding({ left: ThemeSpace.PAGE, right: ThemeSpace.PAGE, top: ThemeSpace.XS })

          TextInput({ text: this.query, placeholder: '搜索花名或备注' })
            .height(42)
            .width('100%')
            .fontSize(ThemeFont.CAPTION)
            .fontColor(ThemeColor.TEXT_PRIMARY)
            .placeholderColor(ThemeColor.TEXT_DIM)
            .backgroundColor(ThemeColor.BG_SURFACE)
            .borderRadius(ThemeRadius.INPUT)
            .border({ width: 1, color: ThemeColor.BORDER_SOFT })
            .padding({ left: ThemeSpace.SECTION, right: ThemeSpace.SECTION })
            .margin({ left: ThemeSpace.PAGE, right: ThemeSpace.PAGE, top: ThemeSpace.SECTION })
            .onChange((value: string): void => {
              this.query = value;
              this.applyRows();
            })

          if (this.isEmpty) {
            Column({ space: ThemeSpace.MD }) {
              Text('这个月没有记录')
                .fontSize(ThemeFont.HEADLINE)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColor.TEXT_PRIMARY)
              Text('28 天都空着，花园不会怪你')
                .fontSize(ThemeFont.CAPTION)
                .fontColor(ThemeColor.TEXT_MUTED)
              AppButton({
                label: '回到花园',
                compact: true,
                onTap: (): void => {
                  this.nav.pop();
                }
              })
            }
            .width('100%')
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
          } else if (this.rowCount === 0) {
            Column({ space: ThemeSpace.MD }) {
              Text('没有匹配的记录')
                .fontSize(ThemeFont.HEADLINE)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColor.TEXT_PRIMARY)
              Text('换个花名、颜色或备注关键词试试')
                .fontSize(ThemeFont.CAPTION)
                .fontColor(ThemeColor.TEXT_MUTED)
            }
            .width('100%')
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
          } else {
            List({ space: 0 }) {
              LazyForEach(this.source, (row: ArchiveRow) => {
                ListItem() {
                  ArchiveRowItem({
                    row: row,
                    onTap: (tapped: ArchiveRow): void => {
                      this.openRow(tapped);
                    }
                  })
                }
                .height(ROW_HEIGHT)
              }, (row: ArchiveRow) => row.dateKey)
            }
            .width('100%')
            .layoutWeight(1)
            .cachedCount(8)
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring)
            .divider({ strokeWidth: 1, color: ThemePaper.DIVIDER, startMargin: 44, endMargin: 16 })
            .margin({ top: ThemeSpace.SM })
          }

          if (!this.isEmpty) {
            this.reviewCard()
            AppButton({
              label: '生成本月长图',
              compact: true,
              onTap: (): void => {
                this.onOpenShare(this.month);
              }
            })
              .width('100%')
              .margin({ top: ThemeSpace.SM })
          }

          Text('点任意一行看当天详情 · 7 天内可改备注')
            .fontSize(ThemeFont.TINY)
            .fontColor(ThemeColor.TEXT_FAINT)
            .width('100%')
            .textAlign(TextAlign.Center)
            .padding({ top: ThemeSpace.SM, bottom: ThemeSpace.SM })

          Row().height(this.bottomPadding())
        }
        .width('100%')
        .height('100%')

        if (this.pickerOpen) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(ThemeColor.MASK)
            .onClick((): void => {
              this.pickerOpen = false;
            })
          this.monthPicker()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(ThemeColor.BG_ROOT)
      .backgroundImage($r('app.media.god_cloud_bg'))
      .backgroundImageSize(ImageSize.Cover)
      .padding({ left: 0, right: 0, top: 0, bottom: this.insets.bottom })
    }
    .hideTitleBar(true)
    .onBackPressed((): boolean => {
      if (this.pickerOpen) {
        this.pickerOpen = false;
        return true;
      }
      if (this.dialog.isOpen()) {
        this.dialog.dismissTop('返回键');
        return true;
      }
      this.nav.pop();
      return true;
    })
  }
}
