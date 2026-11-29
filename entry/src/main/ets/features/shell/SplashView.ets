import { AppBackground } from '../../components/AppBackground';
import { ThemeColor, ThemeFont, ThemeSpace } from '../../core/Theme';

/** 开屏视觉节奏：暖阳光晕 → 光点 → Logo；进入下一页时机由外壳控制。 */
const GLOW_MS: number = 900;
const SPARK_MS: number = 1000;
const SPARK_DELAY_MS: number = 300;
const LOGO_MS: number = 700;
const LOGO_DELAY_MS: number = 500;

const DOT: number = 7;

/**
 * M4 开屏视觉：暖阳 + 云海 + 标题，纯 ArkUI 绘制。
 * 只负责动画表现；进入引导/首页的时机由 pages/Index 控制（最短 3000ms）。
 */
@Component
export struct SplashView {
  @State glowOn: boolean = false;
  @State logoOn: boolean = false;

  @Builder
  sun() {
    Stack({ alignContent: Alignment.Center }) {
      Circle({ width: 240, height: 240 })
        .fill(ThemeColor.SUN)
        .opacity(this.glowOn ? 0.1 : 0)
        .scale({ x: this.glowOn ? 1 : 0.6, y: this.glowOn ? 1 : 0.6 })
        .animation({ duration: GLOW_MS, curve: Curve.EaseInOut })
      Circle({ width: 168, height: 168 })
        .fill(ThemeColor.SUN)
        .opacity(this.glowOn ? 0.18 : 0)
        .scale({ x: this.glowOn ? 1 : 0.7, y: this.glowOn ? 1 : 0.7 })
        .animation({ duration: GLOW_MS, curve: Curve.EaseInOut })
      Circle({ width: 112, height: 112 })
        .fill(ThemeColor.SUN)
        .opacity(0.55)
      Circle({ width: 76, height: 76 })
        .fill(ThemeColor.SUN)
      Circle({ width: 26, height: 26 })
        .fill(ThemeColor.SUN_CORE)
      Circle({ width: 7, height: 7 })
        .fill(ThemeColor.SUN_CORE)
        .opacity(this.glowOn ? 0.9 : 0)
        .translate({ x: -66, y: -70 })
        .animation({ duration: SPARK_MS, delay: SPARK_DELAY_MS, curve: Curve.EaseInOut })
      Circle({ width: 5, height: 5 })
        .fill(ThemeColor.SUN)
        .translate({ x: 78, y: 40 })
    }
    .width(240)
    .height(240)
  }

  @Builder
  dots() {
    Row({ space: ThemeSpace.MD }) {
      Circle({ width: DOT, height: DOT }).fill(ThemeColor.SUN)
      Circle({ width: DOT, height: DOT }).fill(ThemeColor.TEXT_MUTED).opacity(0.6)
      Circle({ width: DOT, height: DOT }).fill(ThemeColor.TEXT_MUTED).opacity(0.6)
    }
  }

  build() {
    Stack() {
      AppBackground()

      Column() {
        Blank().layoutWeight(4)

        Column({ space: ThemeSpace.LG }) {
          this.sun()
          Column({ space: ThemeSpace.MD }) {
            Text('日历花园')
              .fontSize(ThemeFont.DISPLAY)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColor.TEXT_PRIMARY)
              .letterSpacing(2)
            Text('Garden of Days')
              .fontSize(ThemeFont.BODY)
              .fontWeight(FontWeight.Lighter)
              .fontColor(ThemeColor.TEXT_MUTED)
              .letterSpacing(6)
          }
          .opacity(this.logoOn ? 1 : 0)
          .translate({ y: this.logoOn ? 0 : 10 })
          .animation({ duration: LOGO_MS, delay: LOGO_DELAY_MS, curve: Curve.EaseInOut })
        }
        .alignItems(HorizontalAlign.Center)

        Blank().layoutWeight(5)

        this.dots()

        Row().height(ThemeSpace.SECTION)

        Text('向光而生，逐日成园')
          .fontSize(ThemeFont.CAPTION)
          .fontColor(ThemeColor.TEXT_MUTED)
          .letterSpacing(1)

        Row().height(56)
      }
      .width('100%')
      .height('100%')
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .height('100%')
    .accessibilityGroup(true)
    .accessibilityText('日历花园正在开启')
    .onAppear(() => {
      this.glowOn = true;
      this.logoOn = true;
    })
  }
}
