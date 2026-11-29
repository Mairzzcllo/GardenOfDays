import { ThemeColor, ThemeFont, ThemeRadius } from '../../core/Theme';
import { DayLabel } from '../../three/Garden3D';

/** 日期 Label 覆盖层上限（M3 §9）。 */
const LABEL_MAX: number = 12;
const LABEL_WIDTH_VP: number = 40;
const HALF_LABEL_WIDTH_VP: number = LABEL_WIDTH_VP / 2;

/**
 * 日期 Label 覆盖层：页面已按 depth 升序传入最近的花，这里再兜底截断到 12 条。
 * 整层不参与命中，玩家点击/拖动仍落到 Component3D 所在的手势层。
 */
@Component
export struct GardenLabels {
  @Prop labels: DayLabel[] = [];

  private visibleLabels(): DayLabel[] {
    const out: DayLabel[] = [];
    const limit: number = Math.min(LABEL_MAX, this.labels.length);
    for (let i = 0; i < limit; i++) {
      out.push(this.labels[i]);
    }
    return out;
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      ForEach(this.visibleLabels(), (label: DayLabel) => {
        Text(label.dayKey.length >= 10 ? label.dayKey.substring(5) : label.dayKey)
          .fontSize(ThemeFont.MICRO)
          .fontColor(ThemeColor.TEXT_TERTIARY)
          .textAlign(TextAlign.Center)
          .width(LABEL_WIDTH_VP)
          .lineHeight(14)
          .padding({ top: 1, bottom: 1 })
          .backgroundColor(ThemeColor.BG_OVERLAY)
          .borderRadius(ThemeRadius.SM)
          .position({ x: label.xVp - HALF_LABEL_WIDTH_VP, y: label.yVp })
          .hitTestBehavior(HitTestMode.None)
      }, (label: DayLabel) =>
        `${label.dayKey}@${Math.round(label.xVp)}_${Math.round(label.yVp)}`)
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
  }
}
