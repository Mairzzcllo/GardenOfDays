import { AppButton, ButtonVariant } from '../../components/AppButton';
import { SafeArea, SafeAreaInsets } from '../../core/SafeArea';
import { ThemeColor, ThemeDuration, ThemeFont, ThemeMoodColor, ThemeSpace } from '../../core/Theme';

const PAGE_COUNT: number = 3;
const FALLBACK_TOP_VP: number = 28;
const FALLBACK_BOTTOM_VP: number = 20;
const ART_SIZE_VP: number = 180;
const DOT_SIZE_VP: number = 7;
const DOT_ACTIVE_SIZE_VP: number = 18;

/**
 * M4 引导：3 页 Swiper + 圆点。页码由外壳写入 index（系统返回键也走同一条路）。
 * 只负责展示与手势同步；完成回调由外壳标记 onboardingDone。
 */
@Component
export struct OnboardingView {
  @Prop index: number = 0;
  onBack: () => void = () => {
  };
  onNext: () => void = () => {
  };
  onDone: () => void = () => {
  };
  @State insets: SafeAreaInsets = new SafeAreaInsets();

  aboutToAppear(): void {
    this.measureSafeArea();
  }

  private async measureSafeArea(): Promise<void> {
    this.insets = await SafeArea.measure(this.getUIContext());
  }

  private topPadding(): number {
    return this.insets.top > 0 ? this.insets.top + ThemeSpace.XL : FALLBACK_TOP_VP;
  }

  private bottomPadding(): number {
    return this.insets.bottom > 0 ? this.insets.bottom + ThemeSpace.SECTION : FALLBACK_BOTTOM_VP;
  }

  /** 手势翻页同步回外壳：前一页 → onBack，后一页 → onNext。 */
  private handleChange(next: number): void {
    if (next === this.index) {
      return;
    }
    if (next > this.index) {
      this.onNext();
      return;
    }
    this.onBack();
  }

  private primaryLabel(): string {
    return this.index >= PAGE_COUNT - 1 ? '开始' : '下一步';
  }

  private handlePrimary(): void {
    if (this.index >= PAGE_COUNT - 1) {
      this.onDone();
      return;
    }
    this.onNext();
  }

  @Builder
  pageArt(kind: number) {
    Stack({ alignContent: Alignment.Center }) {
      Circle({ width: 150, height: 150 })
        .fill(ThemeColor.ACCENT)
        .opacity(0.07)
      Circle({ width: 98, height: 98 })
        .fill(ThemeColor.ACCENT)
        .opacity(0.1)

      if (kind === 0) {
        Circle({ width: 34, height: 34 })
          .fill(ThemeMoodColor.colorOf('amber'))
          .shadow({ radius: 18, color: ThemeColor.ACCENT })
        Circle({ width: 8, height: 8 })
          .fill(ThemeColor.TEXT_ON_PRIMARY)
          .opacity(0.9)
          .translate({ x: -26, y: -28 })
        Circle({ width: 5, height: 5 })
          .fill(ThemeColor.ACCENT_DIM)
          .translate({ x: 30, y: 22 })
      } else if (kind === 1) {
        Circle({ width: 22, height: 22 })
          .fill(ThemeMoodColor.colorOf('mint'))
          .translate({ x: -30, y: 10 })
        Circle({ width: 32, height: 32 })
          .fill(ThemeMoodColor.colorOf('aqua'))
          .translate({ x: 0, y: -4 })
        Circle({ width: 18, height: 18 })
          .fill(ThemeMoodColor.colorOf('sky'))
          .translate({ x: 30, y: 12 })
        Circle({ width: 6, height: 6 })
          .fill(ThemeColor.TEXT_ON_PRIMARY)
          .opacity(0.7)
          .translate({ x: 0, y: 34 })
      } else {
        Circle({ width: 30, height: 30 })
          .fill(ThemeMoodColor.colorOf('sand'))
          .opacity(0.4)
          .translate({ x: -24, y: 4 })
        Circle({ width: 34, height: 34 })
          .fill(ThemeMoodColor.colorOf('rose'))
          .translate({ x: 24, y: -6 })
        Circle({ width: 10, height: 10 })
          .fill(ThemeColor.SUCCESS)
          .translate({ x: 2, y: 30 })
      }
    }
    .width(ART_SIZE_VP)
    .height(ART_SIZE_VP)
  }

  @Builder
  pageBlock(kind: number, title: string, body: string) {
    Column({ space: ThemeSpace.SECTION }) {
      this.pageArt(kind)
      Text(title)
        .fontSize(ThemeFont.TITLE)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeColor.TEXT_PRIMARY)
        .textAlign(TextAlign.Center)
        .width('100%')
      Text(body)
        .fontSize(ThemeFont.BODY)
        .fontColor(ThemeColor.TEXT_SECONDARY)
        .textAlign(TextAlign.Center)
        .lineHeight(22)
        .width('100%')
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .padding({ left: ThemeSpace.PAGE_WIDE, right: ThemeSpace.PAGE_WIDE })
  }

  build() {
    Stack() {
      Text('')
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 170,
          colors: [
            [ThemeColor.BG_ROOT, 0.0],
            [ThemeColor.BG_SURFACE_ALT, 0.6],
            [ThemeColor.BG_ROOT, 1.0]
          ]
        })
        .hitTestBehavior(HitTestMode.None)

      Column() {
        Row({ space: ThemeSpace.LG }) {
          Text('Garden of Days')
            .fontSize(ThemeFont.MICRO)
            .fontColor(ThemeColor.TEXT_MUTED)
            .letterSpacing(2)
          Blank()
          Text(`${this.index + 1} / ${PAGE_COUNT}`)
            .fontSize(ThemeFont.MICRO)
            .fontColor(ThemeColor.TEXT_DIM)
        }
        .width('100%')
        .padding({
          left: ThemeSpace.PAGE_WIDE,
          right: ThemeSpace.PAGE_WIDE,
          top: this.topPadding(),
          bottom: ThemeSpace.SM
        })

        Swiper() {
          this.pageBlock(0, '每天一朵光之花',
            '完成今天的小小坚持，花园里就会多开一朵只属于今天的花。')
          this.pageBlock(1, '花园记录与图鉴',
            '所有日子在花园里排成一片花田，遇见过的花都会收进图鉴。')
          this.pageBlock(2, '断签可补救',
            '偶尔中断也不必担心：用花肥可以补救枯萎的花，越早越省。')
        }
        .layoutWeight(1)
        .width('100%')
        .index(this.index)
        .loop(false)
        .indicator(false)
        .duration(ThemeDuration.NAV_TRANSITION_MS)
        .curve(Curve.EaseInOut)
        .onChange((next: number): void => {
          this.handleChange(next);
        })

        Row({ space: ThemeSpace.MD }) {
          Circle({ width: this.index === 0 ? DOT_ACTIVE_SIZE_VP : DOT_SIZE_VP, height: DOT_SIZE_VP })
            .fill(this.index === 0 ? ThemeColor.ACCENT : ThemeColor.BORDER)
          Circle({ width: this.index === 1 ? DOT_ACTIVE_SIZE_VP : DOT_SIZE_VP, height: DOT_SIZE_VP })
            .fill(this.index === 1 ? ThemeColor.ACCENT : ThemeColor.BORDER)
          Circle({ width: this.index === 2 ? DOT_ACTIVE_SIZE_VP : DOT_SIZE_VP, height: DOT_SIZE_VP })
            .fill(this.index === 2 ? ThemeColor.ACCENT : ThemeColor.BORDER)
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .padding({ top: ThemeSpace.SECTION, bottom: ThemeSpace.SECTION })

        Row({ space: ThemeSpace.LG }) {
          if (this.index > 0) {
            AppButton({
              label: '上一步',
              variant: ButtonVariant.GHOST,
              onTap: (): void => {
                this.onBack();
              }
            })
              .layoutWeight(1)
          }
          AppButton({
            label: this.primaryLabel(),
            onTap: (): void => {
              this.handlePrimary();
            }
          })
            .layoutWeight(1)
        }
        .width('100%')
        .padding({
          left: ThemeSpace.PAGE_WIDE,
          right: ThemeSpace.PAGE_WIDE,
          bottom: this.bottomPadding()
        })
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeColor.BG_ROOT)
  }
}
