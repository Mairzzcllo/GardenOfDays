import { ThemeColor, ThemeFont, ThemeIcon, ThemePaper, ThemeRadius, ThemeShadow, ThemeSpace } from '../core/Theme';

/**
 * 奶油纸张卡片：比按钮平，只靠「底部边缘 + 暖描边 + 顶部内高光」体现材质。
 * 01 极弱投影 / 02 底部边缘 / 03 外描边 / 04 主体 / 05 内高光 / 06 内容 / 07 装饰。
 * 内容通过尾随闭包传入；标题行可选 SVG 图标与右侧植物装饰。
 */
@Component
export struct SoftCard {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  icon: Resource | null = null;
  decoration: Resource | null = null;
  @Prop contentPadding: number = ThemeSpace.SECTION;
  @BuilderParam content: () => void = this.emptyContent;

  @Builder
  emptyContent() {
    Row() {
    }
  }

  build() {
    // 02 底部边缘：奶油米色，露出 2vp 厚度
    Column() {
      // 03/04/05 主体纸面
      Column({ space: ThemeSpace.LG }) {
        if (this.title.length > 0) {
          Row({ space: ThemeSpace.LG }) {
            if (this.icon !== null) {
              Image(this.icon)
                .width(ThemeIcon.LG)
                .height(ThemeIcon.LG)
                .objectFit(ImageFit.Contain)
                .draggable(false)
            }
            Text(this.title)
              .fontSize(ThemeFont.HEADLINE)
              .fontWeight(FontWeight.Medium)
              .fontColor(ThemeColor.TEXT_PRIMARY)
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            if (this.decoration !== null) {
              Image(this.decoration)
                .width(ThemeIcon.MD)
                .height(ThemeIcon.MD)
                .objectFit(ImageFit.Contain)
                .opacity(0.75)
                .draggable(false)
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(ThemeFont.MICRO)
            .fontColor(ThemeColor.TEXT_FAINT)
            .width('100%')
        }
        this.content()
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(this.contentPadding)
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
