import { ThemeColor, ThemeFont, ThemeIcon, ThemePaper, ThemeRadius, ThemeShadow, ThemeSpace } from '../core/Theme';

/**
 * 种植牌选项：小型立体卡片，默认奶油白，选中换阳光金描边 + 浅薄荷底 + 勾选标记。
 * 用于设置里的模式选择、种花页的模式/情绪选择等单选场景。
 */
@Component
export struct OptionChip {
  @Prop label: string = '';
  @Prop hint: string = '';
  @Prop selected: boolean = false;
  @Prop compact: boolean = false;
  icon: Resource | null = null;
  onTap: () => void = () => {
  };

  build() {
    // 02 浅暖色底部厚度
    Column() {
      // 03 外描边 + 04 主体
      Column({ space: ThemeSpace.XS }) {
        Row({ space: ThemeSpace.LG }) {
          if (this.icon !== null) {
            Image(this.icon)
              .width(ThemeIcon.LG)
              .height(ThemeIcon.LG)
              .objectFit(ImageFit.Contain)
              .opacity(this.selected ? 1 : 0.8)
              .draggable(false)
          }
          Text(this.label)
            .fontSize(this.compact ? ThemeFont.MICRO : ThemeFont.LABEL)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.selected ? ThemeColor.TEXT_PRIMARY : ThemeColor.TEXT_SECONDARY)
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.selected) {
            Image($r('app.media.ic_check'))
              .width(ThemeIcon.MD)
              .height(ThemeIcon.MD)
              .objectFit(ImageFit.Contain)
              .draggable(false)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (this.hint.length > 0) {
          Text(this.hint)
            .fontSize(ThemeFont.TINY)
            .fontColor(ThemeColor.TEXT_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .justifyContent(FlexAlign.Center)
      .padding({
        left: this.compact ? ThemeSpace.XL : ThemeSpace.XXL,
        right: this.compact ? ThemeSpace.XL : ThemeSpace.XXL,
        top: this.compact ? ThemeSpace.MD : ThemeSpace.XL,
        bottom: this.compact ? ThemeSpace.MD : ThemeSpace.XL
      })
      .backgroundColor(this.selected ? ThemePaper.OPTION_BODY_ON : ThemePaper.OPTION_BODY)
      .borderRadius(ThemeRadius.LG)
      .border({
        width: this.selected ? 1.5 : 1,
        color: this.selected ? ThemeColor.SUNSHINE : ThemePaper.OUTLINE
      })
      .linearGradient({
        angle: 180,
        colors: [
          [ThemePaper.HIGHLIGHT, 0.0],
          ['#00FFFFFF', 0.4]
        ]
      })
    }
    .width('100%')
    .padding({ bottom: 2 })
    .borderRadius(ThemeRadius.LG)
    .backgroundColor(ThemePaper.OPTION_EDGE)
    .shadow(this.selected ? ThemeShadow.SOFT : ThemeShadow.PAPER)
    .accessibilityText(this.selected ? `${this.label}（已选）` : this.label)
    .onClick(() => {
      this.onTap();
    })
  }
}
