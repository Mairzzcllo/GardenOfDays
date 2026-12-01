import { AppBackground } from '../../components/AppBackground';
import { SafeArea, SafeAreaInsets } from '../../core/SafeArea';
import { ThemeColor, ThemeFont, ThemeSpace } from '../../core/Theme';

/**
 * 版式对齐 Penpot 原型 01（390×844）：云海背景 + 岛图居中 + 标题/副标题。
 * 底部偏移以原型手势区 34vp 为基准，渲染时替换为真实安全区。
 */
const FALLBACK_BOTTOM_VP: number = 24;
const ISLAND_ABOVE_GESTURE_VP: number = 180;
const TEXT_ABOVE_GESTURE_VP: number = 144;
const ART_MS: number = 900;
const TEXT_MS: number = 700;
const TEXT_DELAY_MS: number = 300;

/**
 * M4 开屏视觉：岛图淡入 + 标题浮出，纯 ArkUI 组合原型导出的资产。
 * 只负责动画表现；进入引导/首页的时机由 pages/Index 控制（最短 3000ms）。
 */
@Component
export struct SplashView {
  @State artOn: boolean = false;
  @State textOn: boolean = false;
  @State insets: SafeAreaInsets = new SafeAreaInsets();

  aboutToAppear(): void {
    this.measureSafeArea();
  }

  private async measureSafeArea(): Promise<void> {
    this.insets = await SafeArea.measure(this.getUIContext());
  }

  private bottomBase(): number {
    return this.insets.bottom > 0 ? this.insets.bottom : FALLBACK_BOTTOM_VP;
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      AppBackground()

      // 原型顶部的漂浮小岛与云絮装饰（矢量导出，位置对应原型 390×330 顶部区域）。
      Image($r('app.media.god_sky_islands'))
        .width('100%')
        .objectFit(ImageFit.Contain)
        .interpolation(ImageInterpolation.High)
        .position({ x: 0, y: 0 })
        .hitTestBehavior(HitTestMode.None)

      Image($r('app.media.god_sky_deco'))
        .width('100%')
        .objectFit(ImageFit.Contain)
        .interpolation(ImageInterpolation.High)
        .position({ x: 0, y: 0 })
        .hitTestBehavior(HitTestMode.None)

      Image($r('app.media.god_splash_island'))
        .width('100%')
        .objectFit(ImageFit.Contain)
        .interpolation(ImageInterpolation.High)
        .margin({ bottom: this.bottomBase() + ISLAND_ABOVE_GESTURE_VP })
        .opacity(this.artOn ? 1 : 0)
        .scale({ x: this.artOn ? 1 : 0.96, y: this.artOn ? 1 : 0.96 })
        .animation({ duration: ART_MS, curve: Curve.EaseInOut })
        .hitTestBehavior(HitTestMode.None)

      Column({ space: ThemeSpace.SM }) {
        Text('日历花园')
          .fontSize(ThemeFont.DISPLAY)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColor.ONBOARD_TITLE)
          .letterSpacing(2)
          .lineHeight(42)
          .textAlign(TextAlign.Center)
          .width('100%')
        Text('Garden of Days')
          .fontSize(ThemeFont.LABEL)
          .fontWeight(FontWeight.Regular)
          .fontColor(ThemeColor.ONBOARD_SUBTITLE)
          .letterSpacing(6)
          .lineHeight(20)
          .textAlign(TextAlign.Center)
          .width('100%')
      }
      .width('100%')
      .margin({ bottom: this.bottomBase() + TEXT_ABOVE_GESTURE_VP })
      .opacity(this.textOn ? 1 : 0)
      .translate({ y: this.textOn ? 0 : 10 })
      .animation({ duration: TEXT_MS, delay: TEXT_DELAY_MS, curve: Curve.EaseInOut })
    }
    .width('100%')
    .height('100%')
    .accessibilityGroup(true)
    .accessibilityText('日历花园正在开启')
    .onAppear(() => {
      this.artOn = true;
      this.textOn = true;
    })
  }
}
