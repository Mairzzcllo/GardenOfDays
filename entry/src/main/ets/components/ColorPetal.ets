import { ThemeColor, ThemePaper, ThemeRadius, ThemeShadow } from '../core/Theme';

/**
 * 颜色选择器：柔和陶瓷色块。
 * 01 环境投影 / 02 奶油白外圈 / 03 低饱和纯色主体 / 04 内高光 / 05 选中深植物绿描边。
 */
@Component
export struct ColorPetal {
  @Prop color: string = '#FFD36E';
  @Prop selected: boolean = false;
  @Prop petalSize: number = 26;
  onTap: () => void = () => {
  };

  build() {
    Row() {
      Row()
        .width(this.petalSize)
        .height(this.petalSize)
        .borderRadius(ThemeRadius.PILL)
        .backgroundColor(this.color)
        .linearGradient({
          angle: 160,
          colors: [
            ['#66FFFFFF', 0.0],
            ['#00FFFFFF', 0.45]
          ]
        })
        .border({ width: 1, color: '#B3FFFFFF' })
    }
    .padding(3)
    .borderRadius(ThemeRadius.PILL)
    .backgroundColor(ThemePaper.BODY)
    .border({
      width: this.selected ? 2 : 1,
      color: this.selected ? ThemeColor.MINT_DEEP : ThemePaper.OUTLINE
    })
    .shadow(this.selected ? ThemeShadow.SOFT : ThemeShadow.NONE)
    .scale({ x: this.selected ? 1.06 : 1, y: this.selected ? 1.06 : 1 })
    .onClick(() => {
      this.onTap();
    })
  }
}
