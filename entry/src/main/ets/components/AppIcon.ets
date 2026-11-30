import { ThemeIcon } from '../core/Theme';

/**
 * Mint Sunshine 图标容器：统一尺寸与渲染方式。
 * 图标为双色 SVG（深绿/薄荷/阳光金），颜色已烘焙，不使用 fillColor 覆盖。
 */
@Component
export struct AppIcon {
  icon: Resource = $r('app.media.ic_flower');
  size: number = ThemeIcon.LG;
  /** 禁用/次要场景整体降透明度，避免另做一套灰阶图标。 */
  dimmed: boolean = false;

  build() {
    Image(this.icon)
      .width(this.size)
      .height(this.size)
      .objectFit(ImageFit.Contain)
      .opacity(this.dimmed ? 0.45 : 1)
      .draggable(false)
  }
}
