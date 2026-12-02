import { SoftCard } from '../../components/SoftCard';
import {
  ThemeColor,
  ThemeFont,
  ThemeRadius,
  ThemeSpace
} from '../../core/Theme';
import { MonthSummary } from '../garden/pure/monthView';

const CARD_HEIGHT: number = 88;

function monthLabel(month: string): string {
  const dash: number = month.indexOf('-');
  if (dash < 0) {
    return month;
  }
  return `${Number(month.substring(dash + 1))} 月`;
}

/**
 * 年份总览月卡：有记录 / 本月 / 空白 / 未到 / 首月五种状态。
 * 空月可点（进入空岛）；未来月禁用；整卡点击与无障碍文案由父级 Grid 调用。
 */
@Component
export struct MonthCard {
  @Prop summary: MonthSummary = {
    month: '',
    flowers: 0,
    bloomed: 0,
    withered: 0,
    growing: 0,
    firstDayKey: null,
    lastDayKey: null,
    isEmpty: true,
    isCurrent: false
  };
  @Prop isFuture: boolean = false;
  onTap: (summary: MonthSummary) => void = () => {
  };

  private disabled(): boolean {
    return this.isFuture;
  }

  private opacityValue(): number {
    if (this.isFuture) {
      return 0.55;
    }
    if (this.summary.isEmpty && !this.summary.isCurrent) {
      return 0.72;
    }
    return 1;
  }

  private badgeText(): string {
    if (this.summary.isCurrent) {
      return '本月';
    }
    if (this.isFuture) {
      return '未到';
    }
    if (this.summary.isEmpty) {
      return '空白';
    }
    return '';
  }

  private accessibilityLabel(): string {
    if (this.isFuture) {
      return `${this.summary.month}，未到`;
    }
    if (this.summary.isEmpty) {
      return `${this.summary.month}，没有记录`;
    }
    return `${this.summary.month}，${this.summary.flowers} 天记录，` +
      `${this.summary.bloomed} 朵绽放，${this.summary.withered} 朵枯萎`;
  }

  build() {
    Column() {
      SoftCard({ contentPadding: ThemeSpace.XL }) {
      Column() {
        Row() {
          Text(monthLabel(this.summary.month))
            .fontSize(ThemeFont.LABEL)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.isFuture ? ThemeColor.TEXT_MUTED : ThemeColor.TEXT_PRIMARY)
          Blank()
          if (this.badgeText().length > 0) {
            Text(this.badgeText())
              .fontSize(ThemeFont.TINY)
              .fontWeight(this.summary.isCurrent ? FontWeight.Medium : FontWeight.Regular)
              .fontColor(this.summary.isCurrent ? ThemeColor.ACCENT : ThemeColor.TEXT_FAINT)
              .padding({
                left: ThemeSpace.MD,
                right: ThemeSpace.MD,
                top: ThemeSpace.XS,
                bottom: ThemeSpace.XS
              })
              .backgroundColor(this.summary.isCurrent ? ThemeColor.SUNSHINE_LIGHT : ThemeColor.CREAM_SURFACE)
              .borderRadius(ThemeRadius.PILL)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (!this.isFuture && !this.summary.isEmpty) {
          Row({ space: ThemeSpace.XS }) {
            Text(`${this.summary.flowers}`)
              .fontSize(ThemeFont.TITLE)
              .fontWeight(FontWeight.Bold)
              .fontColor(ThemeColor.TEXT_PRIMARY)
            Text('天记录')
              .fontSize(ThemeFont.TINY)
              .fontColor(ThemeColor.TEXT_MUTED)
              .margin({ left: ThemeSpace.XS, bottom: ThemeSpace.XS })
          }
          .width('100%')
          .alignItems(VerticalAlign.Bottom)
          .margin({ top: ThemeSpace.XS })

          Row({ space: ThemeSpace.MD }) {
            Text(`绽放 ${this.summary.bloomed}`)
              .fontSize(ThemeFont.TINY)
              .fontColor(ThemeColor.TEXT_MUTED)
            Text(`枯萎 ${this.summary.withered}`)
              .fontSize(ThemeFont.TINY)
              .fontColor(ThemeColor.TEXT_MUTED)
            Text(`生长 ${this.summary.growing}`)
              .fontSize(ThemeFont.TINY)
              .fontColor(this.summary.growing > 0 ? ThemeColor.ACCENT : ThemeColor.TEXT_FAINT)
          }
          .width('100%')
          .margin({ top: ThemeSpace.SM })
        } else if (!this.isFuture) {
          Text('这个月没有记录')
            .fontSize(ThemeFont.MICRO)
            .fontColor(ThemeColor.TEXT_FAINT)
            .width('100%')
            .margin({ top: ThemeSpace.MD })
        }
      }
      .width('100%')
      .height(CARD_HEIGHT - ThemeSpace.XL * 2 - 2)
      .alignItems(HorizontalAlign.Start)
      .justifyContent(FlexAlign.Start)
      }
    }
    .width('100%')
    .height(CARD_HEIGHT)
    .opacity(this.opacityValue())
    .borderRadius(ThemeRadius.CARD)
    .border({
      width: this.summary.isCurrent ? 1.5 : 0,
      color: this.summary.isCurrent ? ThemeColor.BORDER_ACCENT : Color.Transparent
    })
    .enabled(!this.disabled())
    .accessibilityText(this.accessibilityLabel())
    .onClick(() => {
      if (!this.disabled()) {
        this.onTap(this.summary);
      }
    })
  }
}
