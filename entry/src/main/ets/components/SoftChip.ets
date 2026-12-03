import { ThemeButtonSkin, ThemeColor, ThemeFont, ThemeRadius, ThemeSpace } from '../core/Theme';

/**
 * 柔光胶囊：与按钮同一套七层质感，但只有「外描边 + 主体 + 内描边 + 顶部高光」，
 * 不做厚度与按压，用于主页提示条这类不可点但需要浮起感的标签。
 */
@Component
export struct SoftChip {
  @Prop label: string = '';
  @Prop compact: boolean = true;

  build() {
    Row() {
      Row() {
        Text(this.label)
          .fontSize(this.compact ? ThemeFont.MICRO : ThemeFont.CAPTION)
          .fontColor(ThemeButtonSkin.CREAM.text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(VerticalAlign.Center)
      .justifyContent(FlexAlign.Center)
      .padding({
        left: ThemeSpace.SECTION,
        right: ThemeSpace.SECTION,
        top: this.compact ? ThemeSpace.MD : ThemeSpace.LG,
        bottom: this.compact ? ThemeSpace.MD : ThemeSpace.LG
      })
      .border({ width: 1.5, color: '#99FFFFFF' })
      .borderRadius(ThemeRadius.PILL)
    }
    .padding(1.5)
    .borderRadius(ThemeRadius.PILL)
    .constraintSize({ maxWidth: '100%' })
    .border({ width: 1.5, color: ThemeButtonSkin.CREAM.outline })
    .backgroundColor(ThemeButtonSkin.CREAM.body)
    .linearGradient({
      angle: 180,
      colors: [
        ['#A0FFFFFF', 0.0],
        ['#00FFFFFF', 0.5]
      ]
    })
  }
}
