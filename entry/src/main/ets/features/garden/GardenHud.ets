import { ThemeColor, ThemeFont, ThemeRadius, ThemeSpace } from '../../core/Theme';
import { GardenStatsV2 } from '../../three/Garden3D';

/** HUD 文本唯一来源：stats()。release 构建不渲染本组件。 */
export function formatGardenHud(stats: GardenStatsV2): string {
  return `可见花 ${stats.visibleFlowers}/${stats.slotCap} · 块 ${stats.visibleChunks}` +
    ` · 节点 ${stats.nodes} · 三角面 ${stats.triangles} · LOD ${stats.lodLevel}` +
    ` · glow ${stats.glowQuads} · labels ${stats.labels}` +
    ` · manualGrow ${stats.manualGrow ? '是' : '否'}`;
}

@Component
export struct GardenHud {
  @Prop text: string = '';

  build() {
    Text(this.text)
      .fontSize(ThemeFont.MICRO)
      .fontColor(ThemeColor.TEXT_TERTIARY)
      .width('100%')
      .lineHeight(15)
      .padding({
        left: ThemeSpace.LG,
        right: ThemeSpace.LG,
        top: ThemeSpace.MD,
        bottom: ThemeSpace.MD
      })
      .backgroundColor(ThemeColor.BG_OVERLAY)
      .borderRadius(ThemeRadius.SM)
  }
}
