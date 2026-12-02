import { ThemeColor, ThemeShadow } from '../core/Theme';

/**
 * 40vp 圆形奶油底图标按钮：年份左右切换等轻量导航。
 * 图标使用现有双色 SVG，禁用时整体降透明度，不改变尺寸以免布局跳动。
 */
@Component
export struct RoundIconButton {
  icon: Resource = $r('app.media.ic_arrow_left');
  @Prop isEnabled: boolean = true;
  @Prop accessibilityLabelText: string = '';
  onTap: () => void = () => {
  };

  build() {
    Stack() {
      Image(this.icon)
        .width(18)
        .height(18)
        .objectFit(ImageFit.Contain)
        .draggable(false)
    }
    .width(40)
    .height(40)
    .alignContent(Alignment.Center)
    .borderRadius(20)
    .backgroundColor(ThemeColor.CREAM_CARD)
    .border({ width: 1, color: ThemeColor.BORDER_SOFT })
    .shadow(this.isEnabled ? ThemeShadow.SOFT : ThemeShadow.NONE)
    .opacity(this.isEnabled ? 1 : 0.38)
    .accessibilityText(this.accessibilityLabelText)
    .onClick(() => {
      if (this.isEnabled) {
        this.onTap();
      }
    })
  }
}
