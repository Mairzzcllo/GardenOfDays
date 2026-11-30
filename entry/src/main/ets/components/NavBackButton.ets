import { ThemeColor, ThemeIcon, ThemeRadius, ThemeShadow } from '../core/Theme';

/**
 * 子页返回按钮：统一 40vp 触控区 + 奶油白圆形底 + 柔和投影。
 * 图标固定为 Mint Sunshine 双色箭头，语义与样式只在此处维护。
 */
@Component
export struct NavBackButton {
  onTap: () => void = () => {
  };

  build() {
    Button({ type: ButtonType.Capsule, stateEffect: true }) {
      Image($r('app.media.ic_arrow_left'))
        .width(ThemeIcon.LG)
        .height(ThemeIcon.LG)
        .objectFit(ImageFit.Contain)
        .draggable(false)
    }
    .width(ThemeIcon.TOUCH)
    .height(ThemeIcon.TOUCH)
    .padding(0)
    .backgroundColor(ThemeColor.BG_SURFACE)
    .borderRadius(ThemeRadius.PILL)
    .border({ width: 1, color: ThemeColor.BORDER_SOFT })
    .shadow(ThemeShadow.SOFT)
    .accessibilityText('返回')
    .onClick(() => {
      this.onTap();
    })
  }
}
