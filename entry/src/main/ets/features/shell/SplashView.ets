import { ThemeColor, ThemeFont, ThemeSpace } from '../../core/Theme';

/** 开屏视觉节奏：种子光点 → 光粒扩散 → 花朵轮廓 → Logo；总时长约 3s，不自行计时/跳转。 */
const GLOW_MS: number = 900;
const SPARK_MS: number = 1100;
const SPARK_DELAY_MS: number = 500;
const FLOWER_MS: number = 900;
const FLOWER_DELAY_MS: number = 1400;
const LOGO_MS: number = 700;
const LOGO_DELAY_MS: number = 2100;

/** 光粒轨道（vp，相对中心）；半径 92，每 60° 一颗。 */
const SPARK_RADIUS: number = 92;
const PETAL_RADIUS: number = 54;

/**
 * M4 开屏视觉：纯 ArkUI 图形与文字，无新资产、无跳过按钮。
 * 只负责动画表现；进入引导/首页的时机由 pages/Index 控制（最短 3000ms）。
 */
@Component
export struct SplashView {
  @State glowOn: boolean = false;
  @State sparksOn: boolean = false;
  @State flowerOn: boolean = false;
  @State logoOn: boolean = false;

  @Builder
  sparkField() {
    Stack({ alignContent: Alignment.Center }) {
      Circle({ width: 6, height: 6 })
        .fill(ThemeColor.ACCENT)
        .opacity(0.42)
        .translate({ x: SPARK_RADIUS, y: 0 })
      Circle({ width: 9, height: 9 })
        .fill(ThemeColor.ACCENT_DIM)
        .opacity(0.5)
        .translate({ x: 46, y: 79.7 })
      Circle({ width: 6, height: 6 })
        .fill(ThemeColor.ACCENT)
        .opacity(0.36)
        .translate({ x: -46, y: 79.7 })
      Circle({ width: 8, height: 8 })
        .fill(ThemeColor.ACCENT_DIM)
        .opacity(0.46)
        .translate({ x: -92, y: 0 })
      Circle({ width: 5, height: 5 })
        .fill(ThemeColor.ACCENT)
        .opacity(0.32)
        .translate({ x: -46, y: -79.7 })
      Circle({ width: 7, height: 7 })
        .fill(ThemeColor.ACCENT_DIM)
        .opacity(0.4)
        .translate({ x: 46, y: -79.7 })
    }
    .width(220)
    .height(220)
  }

  @Builder
  petalRing() {
    Stack({ alignContent: Alignment.Center }) {
      Circle({ width: 46, height: 46 })
        .fill(Color.Transparent)
        .border({ width: 1.5, color: ThemeColor.ACCENT_DIM })
        .translate({ x: PETAL_RADIUS, y: 0 })
      Circle({ width: 46, height: 46 })
        .fill(Color.Transparent)
        .border({ width: 1.5, color: ThemeColor.ACCENT_DIM })
        .translate({ x: 27, y: 46.8 })
      Circle({ width: 46, height: 46 })
        .fill(Color.Transparent)
        .border({ width: 1.5, color: ThemeColor.ACCENT_DIM })
        .translate({ x: -27, y: 46.8 })
      Circle({ width: 46, height: 46 })
        .fill(Color.Transparent)
        .border({ width: 1.5, color: ThemeColor.ACCENT_DIM })
        .translate({ x: -PETAL_RADIUS, y: 0 })
      Circle({ width: 46, height: 46 })
        .fill(Color.Transparent)
        .border({ width: 1.5, color: ThemeColor.ACCENT_DIM })
        .translate({ x: -27, y: -46.8 })
      Circle({ width: 46, height: 46 })
        .fill(Color.Transparent)
        .border({ width: 1.5, color: ThemeColor.ACCENT_DIM })
        .translate({ x: 27, y: -46.8 })
      Circle({ width: 20, height: 20 })
        .fill(ThemeColor.ACCENT)
        .opacity(0.85)
    }
    .width(200)
    .height(200)
  }

  build() {
    Stack() {
      Text('')
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 180,
          colors: [
            [ThemeColor.BG_ROOT, 0.0],
            [ThemeColor.BG_SURFACE_ALT, 0.5],
            [ThemeColor.BG_ROOT, 1.0]
          ]
        })
        .hitTestBehavior(HitTestMode.None)

      Column({ space: ThemeSpace.PAGE_WIDE }) {
        Stack({ alignContent: Alignment.Center }) {
          Circle({ width: 176, height: 176 })
            .fill(ThemeColor.ACCENT)
            .opacity(this.glowOn ? 0.1 : 0)
            .scale({ x: this.glowOn ? 1 : 0.55, y: this.glowOn ? 1 : 0.55 })
            .animation({ duration: GLOW_MS, curve: Curve.EaseInOut })

          Stack({ alignContent: Alignment.Center }) {
            this.sparkField()
          }
          .width(220)
          .height(220)
          .opacity(this.sparksOn ? 1 : 0)
          .scale({ x: this.sparksOn ? 1 : 0.62, y: this.sparksOn ? 1 : 0.62 })
          .animation({ duration: SPARK_MS, delay: SPARK_DELAY_MS, curve: Curve.EaseInOut })

          Stack({ alignContent: Alignment.Center }) {
            this.petalRing()
          }
          .width(200)
          .height(200)
          .opacity(this.flowerOn ? 1 : 0)
          .scale({ x: this.flowerOn ? 1 : 0.72, y: this.flowerOn ? 1 : 0.72 })
          .animation({ duration: FLOWER_MS, delay: FLOWER_DELAY_MS, curve: Curve.EaseInOut })
        }
        .width(220)
        .height(220)

        Column({ space: ThemeSpace.LG }) {
          Text('Garden of Days')
            .fontSize(ThemeFont.DISPLAY)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.TEXT_PRIMARY)
            .letterSpacing(1)
          Text('日历花园')
            .fontSize(ThemeFont.CAPTION)
            .fontColor(ThemeColor.ACCENT_DIM)
            .letterSpacing(4)
        }
        .opacity(this.logoOn ? 1 : 0)
        .translate({ y: this.logoOn ? 0 : 10 })
        .animation({ duration: LOGO_MS, delay: LOGO_DELAY_MS, curve: Curve.EaseInOut })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeColor.BG_ROOT)
    .accessibilityGroup(true)
    .accessibilityText('日历花园正在开启')
    .onAppear(() => {
      this.glowOn = true;
      this.sparksOn = true;
      this.flowerOn = true;
      this.logoOn = true;
    })
  }
}
