import { ThemeColor, ThemeFont, ThemeSpace } from '../core/Theme';
import { AppButton, ButtonVariant } from './AppButton';

/**
 * 空状态占位：标题必填，描述与操作按钮可选。
 * actionLabel 为空时不渲染按钮，避免空白按钮占位。
 */
@Component
export struct EmptyState {
  @Prop title: string = '';
  @Prop description: string = '';
  @Prop actionLabel: string = '';
  onAction: () => void = () => {
  };

  build() {
    Column({ space: ThemeSpace.MD }) {
      Text(this.title)
        .fontSize(ThemeFont.TITLE)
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
