import { AppBackground } from '../../components/AppBackground';
import { AppButton, ButtonVariant } from '../../components/AppButton';
import { SafeArea, SafeAreaInsets } from '../../core/SafeArea';
import { ThemeColor, ThemeDuration, ThemeFont, ThemeMoodColor, ThemeRadius, ThemeSpace } from '../../core/Theme';

const PAGE_COUNT: number = 3;
const FALLBACK_TOP_VP: number = 28;
const FALLBACK_BOTTOM_VP: number = 24;
const ART_SIZE_VP: number = 200;
const DOT_SIZE_VP: number = 7;
const DOT_ACTIVE_WIDTH_VP: number = 18;
const BODY_WIDTH_VP: number = 300;

/**
 * M4 引导：3 页 Swiper + 圆点，视觉对齐 Penpot 原型。页码由外壳写入 index
 * （系统返回键也走同一条路）。只负责展示与手势同步；完成回调由外壳标记 onboardingDone。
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
    if (this.index === 0) {
      return '下一步';
    }
    if (this.index === 1) {
      return '开出第一朵花';
    }
    return '开始';
  }

  private handlePrimary(): void {
    if (this.index >= PAGE_COUNT - 1) {
      this.onDone();
      return;
    }
    this.onNext();
  }

  @Builder
  sunArt() {
    Stack({ alignContent: Alignment.Center }) {
      Circle({ width: 168, height: 168 })
        .fill(ThemeColor.SUN)
        .opacity(0.16)
      Circle({ width: 108, height: 108 })
        .fill(ThemeColor.SUN)
        .opacity(0.55)
      Circle({ width: 76, height: 76 })
        .fill(ThemeColor.SUN)
      Circle({ width: 26, height: 26 })
        .fill(ThemeColor.SUN_CORE)
      Circle({ width: 6, height: 6 })
        .fill(ThemeColor.SUN_CORE)
        .opacity(0.85)
        .translate({ x: -58, y: 48 })
    }
    .width(ART_SIZE_VP)
    .height(ART_SIZE_VP)
  }

  @Builder
  flower(colorId: string, size: number) {
    Stack({ alignContent: Alignment.Center }) {
      Circle({ width: size, height: size }).fill(ThemeMoodColor.colorOf(colorId)).offset({ x: 0, y: -size * 0.62 })
      Circle({ width: size, height: size }).fill(ThemeMoodColor.colorOf(colorId)).offset({ x: size * 0.6, y: -size * 0.2 })
      Circle({ width: size, height: size }).fill(ThemeMoodColor.colorOf(colorId)).offset({ x: size * 0.37, y: size * 0.5 })
      Circle({ width: size, height: size }).fill(ThemeMoodColor.colorOf(colorId)).offset({ x: -size * 0.37, y: size * 0.5 })
      Circle({ width: size, height: size }).fill(ThemeMoodColor.colorOf(colorId)).offset({ x: -size * 0.6, y: -size * 0.2 })
      Circle({ width: size * 0.7, height: size * 0.7 }).fill(ThemeColor.SUN)
    }
    .width(size * 2.8)
    .height(size * 2.8)
  }

  @Builder
  flowersArt() {
    Column({ space: ThemeSpace.MD }) {
      Row({ space: ThemeSpace.MD }) {
        this.flower('amber', 11)
        this.flower('mint', 13)
        this.flower('blue', 12)
        this.flower('coral', 11)
        this.flower('violet', 13)
      }
      .justifyContent(FlexAlign.Center)
      Row()
        .width(180)
        .height(3)
        .backgroundColor(ThemeColor.TEXT_MUTED)
        .opacity(0.3)
        .borderRadius(2)
    }
    .width(ART_SIZE_VP)
    .height(ART_SIZE_VP)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  videoArt() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(200)
        .height(150)
        .backgroundColor(ThemeColor.BG_SURFACE)
        .borderRadius(ThemeRadius.LG)
        .border({ width: 1.5, color: ThemeColor.BORDER_ACCENT, style: BorderStyle.Dashed })
      Circle({ width: 60, height: 60 })
        .fill(ThemeColor.SUN)
        .opacity(0.85)
      Text('▶')
        .fontSize(22)
        .fontColor(ThemeColor.TEXT_PRIMARY)
    }
    .width(ART_SIZE_VP)
    .height(ART_SIZE_VP)
  }

  @Builder
  pageBlock(kind: number, title: string, body: string) {
    Column() {
      if (kind === 0) {
        this.sunArt()
      } else if (kind === 1) {
        this.flowersArt()
      } else {
        this.videoArt()
      }

      Row().height(28)

      Text(title)
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor(ThemeColor.TEXT_PRIMARY)
        .textAlign(TextAlign.Center)
        .width('100%')

      Row().height(ThemeSpace.XXL)

      Text(body)
        .fontSize(ThemeFont.BODY)
        .fontColor(ThemeColor.TEXT_MUTED)
        .textAlign(TextAlign.Center)
        .lineHeight(22)
        .width(BODY_WIDTH_VP)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  dot(active: boolean) {
    Row()
      .width(active ? DOT_ACTIVE_WIDTH_VP : DOT_SIZE_VP)
      .height(DOT_SIZE_VP)
      .borderRadius(DOT_SIZE_VP / 2)
      .backgroundColor(active ? ThemeColor.SUN : ThemeColor.TEXT_MUTED)
      .opacity(active ? 1 : 0.55)
  }

  build() {
    Stack() {
      AppBackground()

      Column() {
        Row({ space: ThemeSpace.LG }) {
          Text('Garden of Days')
            .fontSize(ThemeFont.LABEL)
            .fontColor(ThemeColor.TEXT_MUTED)
            .letterSpacing(2)
          Blank()
          Text(`${this.index + 1} / ${PAGE_COUNT}`)
            .fontSize(ThemeFont.LABEL)
            .fontColor(ThemeColor.TEXT_MUTED)
        }
        .width('100%')
        .padding({
          left: ThemeSpace.PAGE_WIDE,
          right: ThemeSpace.PAGE_WIDE,
          top: this.topPadding(),
          bottom: ThemeSpace.SM
        })

        Swiper() {
          this.pageBlock(0, '每天种下一朵花',
            '完成今天的小小坚持，花园里就会多开一朵只属于今天的花。')
          this.pageBlock(1, '花园种下每一天',
            '每一朵花，都是你走过的一天。花园会记得你所有的坚持。')
          this.pageBlock(2, '花开视频 · 尾帧',
            '视频尾帧就是这帧 3D 花园场景，播完无缝衔接到主页 3D 主场景。')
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

        if (this.index >= PAGE_COUNT - 1) {
          AppButton({
            label: '无缝进入 3D 花园',
            variant: ButtonVariant.GHOST,
            compact: true,
            onTap: (): void => {
              this.onDone();
            }
          })
            .margin({ bottom: ThemeSpace.SECTION })
        }

        Row({ space: ThemeSpace.MD }) {
          this.dot(this.index === 0)
          this.dot(this.index === 1)
          this.dot(this.index === 2)
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .padding({ top: ThemeSpace.SM, bottom: ThemeSpace.SECTION })

        Row({ space: ThemeSpace.LG }) {
          if (this.index >= PAGE_COUNT - 1) {
            AppButton({
              label: this.primaryLabel(),
              onTap: (): void => {
                this.handlePrimary();
              }
            })
              .width(120)
            Blank()
          } else {
            Blank()
            AppButton({
              label: this.primaryLabel(),
              onTap: (): void => {
                this.handlePrimary();
              }
            })
              .width(120)
          }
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
  }
}
