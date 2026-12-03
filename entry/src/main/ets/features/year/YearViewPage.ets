import { hilog } from '@kit.PerformanceAnalysisKit';
import { EmptyState } from '../../components/EmptyState';
import { NavBackButton } from '../../components/NavBackButton';
import { RoundIconButton } from '../../components/RoundIconButton';
import { SoftCard } from '../../components/SoftCard';
import { DataService } from '../../core/DataService';
import { NavigationController } from '../../core/NavigationController';
import { SafeArea, SafeAreaInsets } from '../../core/SafeArea';
import { ThemeColor, ThemeFont, ThemeRadius, ThemeSpace } from '../../core/Theme';
import { DayRecord } from '../../data/Dto';
import { IDataRepository } from '../../data/RepositoryPort';
import { monthOf } from '../../domain/monthKey';
import { toDayKey } from '../../domain/dateKey';
import { MonthSummary } from '../garden/pure/monthView';
import { MonthCard } from './MonthCard';
import { buildYearView, yearBounds, YearOverview } from './pure/yearModel';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';
const CARD_HEIGHT: number = 88;
const FALLBACK_TOP_VP: number = 28;
const FALLBACK_BOTTOM_VP: number = 20;

/**
 * 年份总览：12 个月卡 + 年度统计 + 年份切换。
 * 只读 Repository；选月通过 onPickMonth 交给外壳，页面随后出栈。
 */
@Component
export struct YearViewPage {
  initialMonth: string = '';
  onPickMonth: (month: string) => void = () => {
  };
  /** F4：从年份页直接打开当前显示月份的流水。 */
  onOpenArchive: (month: string) => void = (_month: string): void => {
  };
  /** AI 年度回顾：把当前年份交给回顾页。 */
  onOpenReview: (year: string) => void = (_year: string): void => {
  };

  @State year: number = 0;
  @State todayKey: string = '';
  @State overview: YearOverview | null = null;
  @State minYear: number = 0;
  @State maxYear: number = 0;
  @State repoReady: boolean = false;
  @State insets: SafeAreaInsets = new SafeAreaInsets();

  private readonly nav: NavigationController = NavigationController.getInstance();
  private initialized: boolean = false;
  private disposed: boolean = false;

  aboutToAppear(): void {
    this.disposed = false;
    this.measureSafeArea();
    this.load();
    hilog.info(DOMAIN, TAG, '[GOD] year view appear');
  }

  aboutToDisappear(): void {
    this.disposed = true;
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] year view disappear');
  }

  private async measureSafeArea(): Promise<void> {
    this.insets = await SafeArea.measure(this.getUIContext());
  }

  private load(): void {
    const repo: IDataRepository | null = DataService.getRepository();
    const today: string = toDayKey(new Date());
    this.todayKey = today;
    if (repo === null) {
      this.repoReady = false;
      this.year = this.initialYear(today);
      this.minYear = this.year;
      this.maxYear = this.year;
      this.overview = buildYearView([], this.year, today);
      hilog.warn(DOMAIN, TAG, '%{public}s', '[GOD] year view load skipped: repository missing');
      return;
    }
    this.repoReady = true;
    const records: DayRecord[] = repo.listDays();
    const bounds = yearBounds(records, today);
    this.minYear = bounds.minYear;
    this.maxYear = bounds.maxYear;
    let target: number = this.initialized ? this.year : this.initialYear(today);
    if (target < bounds.minYear) {
      target = bounds.minYear;
    }
    if (target > bounds.maxYear) {
      target = bounds.maxYear;
    }
    this.year = target;
    this.overview = buildYearView(records, target, today);
    this.initialized = true;
    hilog.info(DOMAIN, TAG, '[GOD] year view load year=%{public}d days=%{public}d',
      this.year, this.overview.totals.days);
  }

  private initialYear(today: string): number {
    const month: string = this.initialMonth.length > 0 ? this.initialMonth : monthOf(today);
    if (month.length < 4) {
      return Number(today.substring(0, 4));
    }
    return Number(month.substring(0, 4));
  }

  private currentMonth(): string {
    return monthOf(this.todayKey);
  }

  private isFutureMonth(summary: MonthSummary): boolean {
    return this.year === this.maxYear && summary.month > this.currentMonth();
  }

  private changeYear(delta: number): void {
    const target: number = this.year + delta;
    if (target < this.minYear || target > this.maxYear) {
      return;
    }
    this.year = target;
    const repo: IDataRepository | null = DataService.getRepository();
    this.overview = buildYearView(repo === null ? [] : repo.listDays(), target, this.todayKey);
    hilog.info(DOMAIN, TAG, '[GOD] year view switch year=%{public}d', target);
  }

  private pickMonth(summary: MonthSummary): void {
    if (this.isFutureMonth(summary)) {
      return;
    }
    hilog.info(DOMAIN, TAG, '[GOD] year view pick month=%{public}s', summary.month);
    this.onPickMonth(summary.month);
    this.nav.pop();
  }

  private goBack(): void {
    this.nav.pop();
  }

  private topPadding(): number {
    return this.insets.top > 0 ? this.insets.top + ThemeSpace.LG : FALLBACK_TOP_VP;
  }

  private bottomPadding(): number {
    return this.insets.bottom > 0 ? this.insets.bottom + ThemeSpace.PAGE : FALLBACK_BOTTOM_VP;
  }

  @Builder
  yearSwitcher() {
    Row() {
      RoundIconButton({
        icon: $r('app.media.ic_arrow_left'),
        isEnabled: this.year > this.minYear,
        accessibilityLabelText: '上一年',
        onTap: (): void => {
          this.changeYear(-1);
        }
      })
      Column({ space: ThemeSpace.XS }) {
        Text(`${this.year} 年`)
          .fontSize(ThemeFont.TITLE)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColor.TEXT_PRIMARY)
        Text(this.overview === null ? '' : this.overview.rangeLabel)
          .fontSize(ThemeFont.MICRO)
          .fontColor(ThemeColor.TEXT_FAINT)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Center)

      RoundIconButton({
        icon: $r('app.media.ic_arrow_right'),
        isEnabled: this.year < this.maxYear,
        accessibilityLabelText: '下一年',
        onTap: (): void => {
          this.changeYear(1);
        }
      })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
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
          Text('月份')
            .fontSize(ThemeFont.TITLE)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColor.TEXT_PRIMARY)
            .layoutWeight(1)
          Text('年度回顾 ›')
            .fontSize(ThemeFont.MICRO)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.ACCENT)
            .padding({
              left: ThemeSpace.LG,
              right: ThemeSpace.LG,
              top: ThemeSpace.SM,
              bottom: ThemeSpace.SM
            })
            .backgroundColor(ThemeColor.BG_ACCENT_SOFT)
            .borderRadius(ThemeRadius.PILL)
            .border({ width: 1, color: ThemeColor.BORDER_ACCENT })
            .onClick((): void => {
              this.onOpenReview(`${this.year}`);
            })
          Text('记录')
            .fontSize(ThemeFont.MICRO)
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
              const fallback: string = `${this.year}-${this.currentMonth().substring(5, 7)}`;
              const month: string = this.initialMonth.length === 7 ? this.initialMonth : fallback;
              this.onOpenArchive(month);
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({
          left: ThemeSpace.PAGE,
          right: ThemeSpace.PAGE,
          top: this.topPadding()
        })

        Column({ space: ThemeSpace.SECTION }) {
          this.yearSwitcher()
          if (this.overview !== null && !this.overview.isEmpty) {
            // 统计条必须内联：成员 @Builder 的数值参数在本机 API 26 切换年份后不刷新。
            SoftCard({ contentPadding: ThemeSpace.MD }) {
              Row() {
                Column({ space: ThemeSpace.XS }) {
                  Text(`${this.overview.totals.days}`)
                    .fontSize(ThemeFont.TITLE)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(ThemeColor.TEXT_PRIMARY)
                  Text('记录')
                    .fontSize(ThemeFont.TINY)
                    .fontColor(ThemeColor.TEXT_FAINT)
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Center)
                .padding({ top: ThemeSpace.SM, bottom: ThemeSpace.SM })

                Column({ space: ThemeSpace.XS }) {
                  Text(`${this.overview.totals.bloomed}`)
                    .fontSize(ThemeFont.TITLE)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(ThemeColor.TEXT_PRIMARY)
                  Text('绽放')
                    .fontSize(ThemeFont.TINY)
                    .fontColor(ThemeColor.TEXT_FAINT)
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Center)
                .padding({ top: ThemeSpace.SM, bottom: ThemeSpace.SM })

                Column({ space: ThemeSpace.XS }) {
                  Text(`${this.overview.totals.withered}`)
                    .fontSize(ThemeFont.TITLE)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(ThemeColor.TEXT_PRIMARY)
                  Text('枯萎')
                    .fontSize(ThemeFont.TINY)
                    .fontColor(ThemeColor.TEXT_FAINT)
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Center)
                .padding({ top: ThemeSpace.SM, bottom: ThemeSpace.SM })

                Column({ space: ThemeSpace.XS }) {
                  Text(`${this.overview.totals.growing}`)
                    .fontSize(ThemeFont.TITLE)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.overview.totals.growing > 0 ? ThemeColor.ACCENT : ThemeColor.TEXT_PRIMARY)
                  Text('生长中')
                    .fontSize(ThemeFont.TINY)
                    .fontColor(ThemeColor.TEXT_FAINT)
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Center)
                .padding({ top: ThemeSpace.SM, bottom: ThemeSpace.SM })
              }
              .width('100%')
            }
          }
        }
        .width('100%')
        .padding({ left: ThemeSpace.PAGE, right: ThemeSpace.PAGE, top: ThemeSpace.XXL })

        if (this.overview === null || this.overview.isEmpty) {
          Column() {
            EmptyState({
              title: '还没有可以回看的月份',
              description: '从今天开始种花，这里会长出你的第一片花园',
              actionLabel: '回到花园',
              onAction: (): void => {
                this.goBack();
              }
            })
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          Grid() {
            ForEach(this.overview.months, (summary: MonthSummary) => {
              GridItem() {
                MonthCard({
                  summary: summary,
                  isFuture: this.isFutureMonth(summary),
                  onTap: (picked: MonthSummary): void => {
                    this.pickMonth(picked);
                  }
                })
              }
              .height(CARD_HEIGHT)
            }, (summary: MonthSummary) => `${summary.month}:${summary.isCurrent}`)
          }
          .width('100%')
          .layoutWeight(1)
          .columnsTemplate('1fr 1fr')
          .columnsGap(ThemeSpace.SECTION)
          .rowsGap(ThemeSpace.XL)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .padding({
            left: ThemeSpace.PAGE,
            right: ThemeSpace.PAGE,
            top: ThemeSpace.SECTION,
            bottom: this.bottomPadding()
          })
          .clip(true)
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(ThemeColor.BG_ROOT)
      .backgroundImage($r('app.media.god_cloud_bg'))
      .backgroundImageSize(ImageSize.Cover)
    }
    .hideTitleBar(true)
    .onShown((): void => {
      if (!this.disposed) {
        this.load();
      }
    })
    .onBackPressed((): boolean => {
      this.goBack();
      return true;
    })
  }
}
