import { AppBackground } from '../../components/AppBackground';
import { SafeArea, SafeAreaInsets } from '../../core/SafeArea';
import { ThemeColor, ThemeDuration, ThemeFont, ThemeSpace } from '../../core/Theme';

/**
 * 版式对齐 Penpot 原型 02/03（390×844）：
 * 云海背景 → 岛图/花株 → 标题 + 两行正文 → 圆点 →（末页）「进入花园」。
 * 原型 04「引导③ · 花开视频」已删除，引导收口为「播下种子」「花园种下每一天」两页。
 */
const PAGE_COUNT: number = 2;
const FALLBACK_BOTTOM_VP: number = 24;
/** 以下偏移均相对原型 34vp 手势区，渲染时换成真实安全区。 */
const ISLAND_ABOVE_GESTURE_VP: number = 180;
const SEED_ABOVE_GESTURE_VP: number = 528;
const FLOWER_ABOVE_GESTURE_VP: number = 226;
const TEXT_ABOVE_GESTURE_VP: number = 134;
const DOTS_ABOVE_GESTURE_VP: number = 100;
const BUTTON_ABOVE_GESTURE_VP: number = 20;
const DOT_VP: number = 7;
const DOT_GAP_VP: number = 11;
const BUTTON_WIDTH_VP: number = 166;
const BUTTON_HEIGHT_VP: number = 46;
const BUTTON_RADIUS_VP: number = 23;

/**
 * M4 引导：2 页 Swiper + 圆点，视觉对齐 Penpot 原型。页码由外壳写入 index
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
  @State pressed: boolean = false;
  private readonly swiper: SwiperController = new SwiperController();

  aboutToAppear(): void {
    this.measureSafeArea();
    // 重看引导时 Swiper 可能残留上次停留的页：按外壳给定的页码拉回，避免「一进来就是末页」。
    this.swiper.changeIndex(this.index, false);
  }

  private async measureSafeArea(): Promise<void> {
    this.insets = await SafeArea.measure(this.getUIContext());
  }

  private bottomBase(): number {
    return this.insets.bottom > 0 ? this.insets.bottom : FALLBACK_BOTTOM_VP;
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

  @Builder
  islandArt() {
    Image($r('app.media.god_splash_island'))
      .width('100%')
      .objectFit(ImageFit.Contain)
      .interpolation(ImageInterpolation.High)
      .margin({ bottom: this.bottomBase() + ISLAND_ABOVE_GESTURE_VP })
      .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  seedArt() {
    Image($r('app.media.god_onboard_seed'))
      .width('33.3%')
      .objectFit(ImageFit.Contain)
      .interpolation(ImageInterpolation.High)
      .margin({ bottom: this.bottomBase() + SEED_ABOVE_GESTURE_VP })
      .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  flowerArt() {
    Image($r('app.media.god_onboard_flower'))
      .width('86%')
      .objectFit(ImageFit.Contain)
      .interpolation(ImageInterpolation.High)
      .margin({ bottom: this.bottomBase() + FLOWER_ABOVE_GESTURE_VP })
      .hitTestBehavior(HitTestMode.None)
  }

  @Builder
  pageBlock(kind: number, title: string, line1: string, line2: string) {
    Stack({ alignContent: Alignment.Bottom }) {
      if (kind === 0) {
        this.islandArt()
        this.seedArt()
      } else {
        this.flowerArt()
      }

      Column() {
        Text(title)
          .fontSize(ThemeFont.HERO)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColor.ONBOARD_TITLE)
          .lineHeight(40)
          .textAlign(TextAlign.Center)
          .width('100%')

        Row().height(ThemeSpace.XS)

        Text(line1)
          .fontSize(ThemeFont.BODY)
          .fontColor(ThemeColor.ONBOARD_BODY)
          .lineHeight(24)
          .textAlign(TextAlign.Center)
          .width('100%')
        Text(line2)
          .fontSize(ThemeFont.BODY)
          .fontColor(ThemeColor.ONBOARD_BODY)
          .lineHeight(24)
          .textAlign(TextAlign.Center)
          .width('100%')
      }
      .width('100%')
      .padding({ left: 24, right: 24 })
      .margin({ bottom: this.bottomBase() + TEXT_ABOVE_GESTURE_VP })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  enterButton() {
    Row() {
      Text('进入花园')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeColor.ONBOARD_BUTTON_TEXT)
    }
    .width(BUTTON_WIDTH_VP)
    .height(BUTTON_HEIGHT_VP)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .borderRadius(BUTTON_RADIUS_VP)
    .backgroundColor(ThemeColor.ONBOARD_BUTTON)
    .margin({ bottom: this.bottomBase() + BUTTON_ABOVE_GESTURE_VP })
    .scale({ x: this.pressed ? 0.97 : 1, y: this.pressed ? 0.97 : 1 })
    .animation({ duration: ThemeDuration.TAP_MS, curve: Curve.EaseOut })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .accessibilityText('进入花园')
    .onClick(() => {
      this.onDone();
    })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      AppBackground()

      // 原型顶部的漂浮小岛与云絮装饰（与开屏同一套资产）。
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

      Swiper(this.swiper) {
        this.pageBlock(0, '播下种子',
          '在花园中选择一块土地，',
          '播下希望的种子吧~')
        this.pageBlock(1, '花园种下每一天',
          '每一朵花，都是你走过的一天，',
          '花园会记得你所有的坚持。')
      }
      .width('100%')
      .height('100%')
      .index(this.index)
      .loop(false)
      .indicator(false)
      .duration(ThemeDuration.NAV_TRANSITION_MS)
      .curve(Curve.EaseInOut)
      .onChange((next: number): void => {
        this.handleChange(next);
      })

      Row({ space: DOT_GAP_VP }) {
        // 圆点直接内联：@Builder 简单类型参数在 API 26 不随状态刷新，内联才能跟着 index 变色。
        Row()
          .width(DOT_VP)
          .height(DOT_VP)
          .borderRadius(DOT_VP / 2)
          .backgroundColor(this.index === 0 ? ThemeColor.ONBOARD_DOT_ACTIVE : ThemeColor.ONBOARD_DOT)
        Row()
          .width(DOT_VP)
          .height(DOT_VP)
          .borderRadius(DOT_VP / 2)
          .backgroundColor(this.index === 1 ? ThemeColor.ONBOARD_DOT_ACTIVE : ThemeColor.ONBOARD_DOT)
      }
      .margin({ bottom: this.bottomBase() + DOTS_ABOVE_GESTURE_VP })

      if (this.index >= PAGE_COUNT - 1) {
        this.enterButton()
      }
    }
    .width('100%')
    .height('100%')
  }
}
