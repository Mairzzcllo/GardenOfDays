import { ThemeColor, ThemeFont, ThemeIcon, ThemeSpace } from '../core/Theme';
import { AppButton, ButtonVariant } from './AppButton';

/**
 * 空状态占位：图标 + 标题必填，描述与操作按钮可选。
 * actionLabel 为空时不渲染按钮，避免空白按钮占位。
 */
@Component
export struct EmptyState {
  @Prop title: string = '';
  @Prop description: string = '';
  @Prop actionLabel: string = '';
  icon: Resource | null = $r('app.media.ic_flower');
  onAction: () => void = () => {
  };

  build() {
    Column({ space: ThemeSpace.MD }) {
      if (this.icon !== null) {
        Image(this.icon)
          .width(ThemeIcon.XL + ThemeSpace.SECTION)
          .height(ThemeIcon.XL + ThemeSpace.SECTION)
          .objectFit(ImageFit.Contain)
          .opacity(0.85)
          .draggable(false)
          .margin({ bottom: ThemeSpace.MD })
      }
      Text(this.title)
        .fontSize(ThemeFont.HEADLINE)
        .fontColor(ThemeColor.TEXT_SECONDARY)
        .textAlign(TextAlign.Center)
        .width('100%')
      if (this.description.length > 0) {
        Text(this.description)
          .fontSize(ThemeFont.CAPTION)
          .fontColor(ThemeColor.TEXT_MUTED)
          .textAlign(TextAlign.Center)
          .width('100%')
      }
      if (this.actionLabel.length > 0) {
        AppButton({
          label: this.actionLabel,
          variant: ButtonVariant.PRIMARY,
          onTap: () => {
            this.onAction();
          }
        })
          .margin({ top: ThemeSpace.SM })
      }
    }
    .width('100%')
    .padding({
      top: ThemeSpace.PAGE_WIDE,
      bottom: ThemeSpace.PAGE_WIDE,
      left: ThemeSpace.PAGE,
      right: ThemeSpace.PAGE
    })
    .alignItems(HorizontalAlign.Center)
    .justifyContent(FlexAlign.Center)
  }
}
