import { ThemeColor, ThemeFont, ThemePaper, ThemeRadius, ThemeShadow, ThemeSpace } from '../core/Theme';

/**
 * 通用卡片容器：奶油纸张材质（底部边缘 + 暖描边 + 顶部内高光）。
 * 与 SoftCard 同材质，保留 title + 尾随闭包的旧签名以兼容既有页面。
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
    Column() {
      Column({ space: ThemeSpace.LG }) {
        if (this.title.length > 0) {
          Text(this.title)
            .fontSize(ThemeFont.HEADLINE)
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
      .backgroundColor(ThemePaper.BODY)
      .borderRadius(ThemeRadius.CARD)
      .border({ width: 1, color: ThemePaper.OUTLINE })
      .linearGradient({
        angle: 180,
        colors: [
          [ThemePaper.HIGHLIGHT, 0.0],
          ['#00FFFFFF', 0.28]
        ]
      })
    }
    .width('100%')
    .padding({ bottom: 2 })
    .borderRadius(ThemeRadius.CARD)
    .backgroundColor(ThemePaper.EDGE)
    .shadow(ThemeShadow.PAPER)
  }
}
