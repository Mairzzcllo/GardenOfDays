import { ThemeColor, ThemeFont, ThemeRadius, ThemeSpace } from '../core/Theme';

/**
 * 通用卡片容器：统一表面色、边框、圆角与内边距。
 * 内容通过尾随闭包传入；未传内容时渲染零尺寸空容器。
 */
@Component
export struct Card {
  @Prop title: string = '';
  @BuilderParam content: () => void = this.emptyContent;

  @Builder
  emptyContent() {
    Row() {
    }
  }

  build() {
    Column({ space: ThemeSpace.LG }) {
      if (this.title.length > 0) {
        Text(this.title)
          .fontSize(ThemeFont.TITLE)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.TEXT_PRIMARY)
          .width('100%')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      this.content()
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(ThemeSpace.SECTION)
    .backgroundColor(ThemeColor.BG_SURFACE)
    .borderRadius(ThemeRadius.LG)
    .border({ width: 1, color: ThemeColor.BORDER_SOFT })
  }
}
