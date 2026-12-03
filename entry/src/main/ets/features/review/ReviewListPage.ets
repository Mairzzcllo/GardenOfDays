// 已生成的回顾列表（原型 06g）：月份 + AI 标题 + 生成日期；点行回到那篇。
import { AppButton } from '../../components/AppButton';
import { NavBackButton } from '../../components/NavBackButton';
import { DataService } from '../../core/DataService';
import { NavigationController } from '../../core/NavigationController';
import { SafeArea, SafeAreaInsets } from '../../core/SafeArea';
import { ThemeColor, ThemeFont, ThemePaper, ThemeRadius, ThemeSpace } from '../../core/Theme';
import { IDataRepository } from '../../data/RepositoryPort';
import { ReviewDataSource } from './ReviewDataSource';
import { ReviewRow, buildReviewRows, reviewListCaption } from './pure/reviewModel';

const FALLBACK_TOP_VP: number = 28;
const FALLBACK_BOTTOM_VP: number = 20;
const ROW_HEIGHT: number = 88;

@Reusable
@Component
struct ReviewRowItem {
  @Prop row: ReviewRow = { scope: '', kind: 'month', label: '', title: '', dateText: '' };
  onTap: (row: ReviewRow) => void = (_row: ReviewRow): void => {
  };

  aboutToReuse(params: Record<string, Object | undefined | null>): void {
    const next: Object | undefined | null = params.row;
    if (next !== undefined && next !== null) {
      this.row = next as ReviewRow;
    }
  }

  build() {
    Row({ space: ThemeSpace.LG }) {
      Column({ space: ThemeSpace.XS }) {
        Row({ space: ThemeSpace.SM }) {
          Text(this.row.label)
            .fontSize(ThemeFont.LABEL)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.TEXT_PRIMARY)
          Text(this.row.kind === 'year' ? '年度' : '月度')
            .fontSize(ThemeFont.TINY)
            .fontColor(this.row.kind === 'year' ? ThemeColor.ACCENT : ThemeColor.TEXT_MUTED)
            .padding({ left: 4, right: 4, top: 1, bottom: 1 })
            .border({
              width: 1,
              color: this.row.kind === 'year' ? ThemeColor.BORDER_ACCENT : ThemeColor.BORDER_SOFT
            })
            .borderRadius(ThemeRadius.PILL)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        Text(`「${this.row.title}」`)
          .fontSize(ThemeFont.MICRO)
          .fontColor(ThemeColor.TEXT_MUTED)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text(this.row.dateText)
        .fontSize(ThemeFont.TINY)
        .fontColor(ThemeColor.TEXT_FAINT)
      Text('›')
        .fontSize(ThemeFont.BODY)
        .fontColor(ThemeColor.ACCENT)
    }
    .width('100%')
    .height(ROW_HEIGHT)
    .alignItems(VerticalAlign.Center)
    .onClick((): void => {
      this.onTap(this.row);
    })
  }
}

/** 已生成回顾列表页；空态给一句人话 + 回花园。 */
@Component
export struct ReviewListPage {
  onOpenReview: (scope: string, kind: string) => void = (_scope: string, _kind: string): void => {
  };

  @State count: number = 0;
  @State caption: string = '';
  @State insets: SafeAreaInsets = new SafeAreaInsets();

  private readonly nav: NavigationController = NavigationController.getInstance();
  private readonly source: ReviewDataSource = new ReviewDataSource();

  aboutToAppear(): void {
    this.measureSafeArea();
    this.reload();
  }

  private async measureSafeArea(): Promise<void> {
    const insets: SafeAreaInsets = await SafeArea.measure(this.getUIContext());
    this.insets = insets;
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
      this.source.setRows([]);
      this.count = 0;
      this.caption = reviewListCaption(0);
      return;
    }
    const rows: ReviewRow[] = buildReviewRows(repo.listReviews());
    this.source.setRows(rows);
    this.count = rows.length;
    this.caption = reviewListCaption(rows.length);
  }

  build() {
    NavDestination() {
      Column() {
        Row({ space: ThemeSpace.MD }) {
          NavBackButton({
            onTap: (): void => {
              this.nav.pop();
            }
          })
          Text('已生成的回顾')
            .fontSize(ThemeFont.TITLE)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColor.TEXT_PRIMARY)
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: ThemeSpace.PAGE, right: ThemeSpace.PAGE })

        Text(this.caption)
          .fontSize(ThemeFont.MICRO)
          .fontColor(ThemeColor.TEXT_MUTED)
          .width('100%')
          .padding({ left: ThemeSpace.PAGE, right: ThemeSpace.PAGE, top: ThemeSpace.SM })

        if (this.count === 0) {
          Column({ space: ThemeSpace.MD }) {
            Text('还没有生成过回顾')
              .fontSize(ThemeFont.HEADLINE)
              .fontWeight(FontWeight.Medium)
              .fontColor(ThemeColor.TEXT_PRIMARY)
            Text('去「记录」或「年份总览」里，让花园写一篇')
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
        } else {
          List({ space: 0 }) {
            LazyForEach(this.source, (row: ReviewRow) => {
              ListItem() {
                ReviewRowItem({
                  row: row,
                  onTap: (tapped: ReviewRow): void => {
                    this.onOpenReview(tapped.scope, tapped.kind);
                  }
                })
              }
              .height(ROW_HEIGHT)
            }, (row: ReviewRow) => `${row.scope}-${row.dateText}`)
          }
          .width('100%')
          .layoutWeight(1)
          .cachedCount(6)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .divider({ strokeWidth: 1, color: ThemePaper.DIVIDER, startMargin: 16, endMargin: 16 })
          .padding({ left: ThemeSpace.PAGE, right: ThemeSpace.PAGE })
        }

        Text('删掉当天的记录，已生成的回顾不会消失')
          .fontSize(ThemeFont.TINY)
          .fontColor(ThemeColor.TEXT_FAINT)
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: ThemeSpace.SM })

        Row().height(this.bottomPadding())
      }
      .width('100%')
      .height('100%')
      .padding({ top: this.topPadding() })
      .backgroundColor(ThemeColor.BG_ROOT)
      .backgroundImage($r('app.media.god_cloud_bg'))
      .backgroundImageSize(ImageSize.Cover)
    }
    .hideTitleBar(true)
    .onBackPressed((): boolean => {
      this.nav.pop();
      return true;
    })
  }
}
