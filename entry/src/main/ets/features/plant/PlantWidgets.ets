// M4 种花页展示组件：文案映射、阶段标记、可勾选行、心情行、今日已种花卡片。
import { ThemeColor, ThemeFont, ThemeMoodColor, ThemeRadius, ThemeSpace } from '../../core/Theme';
import { DayMode, DayStatus, STAGE_BLOOM } from '../../data/Dto';

/** 模式中文名（与 DayRecord.mode 一一对应）。 */
export function plantModeLabel(mode: DayMode): string {
  if (mode === 'checkin') {
    return '打卡';
  }
  if (mode === 'habit') {
    return '习惯';
  }
  if (mode === 'task') {
    return '任务';
  }
  return '心情';
}

/** 阶段 0–4 中文名：种子 / 发芽 / 长叶 / 花苞 / 绽放。 */
export function plantStageLabel(stage: number): string {
  if (stage <= 0) {
    return '种子';
  }
  if (stage === 1) {
    return '发芽';
  }
  if (stage === 2) {
    return '长叶';
  }
  if (stage === 3) {
    return '花苞';
  }
  return '绽放';
}

/** 状态中文名。 */
export function plantStatusLabel(status: DayStatus): string {
  if (status === 'growing') {
    return '成长中';
  }
  if (status === 'bloomed') {
    return '已绽放';
  }
  if (status === 'withered') {
    return '已枯萎';
  }
  return '已补救';
}

/** 习惯/任务待勾选条目；只承载渲染所需字段，不参与业务判定。 */
export class PlantCheckItem {
  id: string = '';
  name: string = '';
  colorId: string = 'amber';

  constructor(id: string, name: string, colorId: string) {
    this.id = id;
    this.name = name;
    this.colorId = colorId;
  }
}

/**
 * 阶段标记：种子空心、发芽/长叶小圆、花苞描边、绽放实心。
 * 只用圆形 + ThemeMoodColor 表达，不引入新美术资源。
 */
@Component
export struct PlantStageMark {
  @Prop stage: number = STAGE_BLOOM;
  @Prop colorId: string = 'amber';

  private markSize(): number {
    if (this.stage <= 0) {
      return 12;
    }
    if (this.stage === 1) {
      return 16;
    }
    if (this.stage === 2) {
      return 20;
    }
    if (this.stage === 3) {
      return 24;
    }
    return 28;
  }

  build() {
    Row() {
      Row()
        .width(this.markSize())
        .height(this.markSize())
        .backgroundColor(this.stage >= STAGE_BLOOM ? ThemeMoodColor.colorOf(this.colorId) :
          ThemeColor.BG_CONTROL)
        .border({ width: 1, color: ThemeMoodColor.colorOf(this.colorId) })
        .borderRadius(this.markSize() / 2)
        .opacity(this.stage <= 0 ? 0.6 : 1)
    }
    .width(36)
    .height(36)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
  }
}

/** 区块小标题：左侧标题 + 右侧计数/提示。 */
@Component
export struct PlantSectionLabel {
  @Prop text: string = '';
  @Prop hint: string = '';

  build() {
    Row({ space: ThemeSpace.LG }) {
      Text(this.text)
        .fontSize(ThemeFont.LABEL)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeColor.ACCENT)
      Blank()
      if (this.hint.length > 0) {
        Text(this.hint)
          .fontSize(ThemeFont.MICRO)
          .fontColor(ThemeColor.TEXT_FAINT)
      }
    }
    .width('100%')
  }
}

/** 习惯/任务勾选行；locked 表示快照内已完成、当日不可取消。 */
@Component
export struct PlantCheckRow {
  @Prop title: string = '';
  @Prop colorId: string = 'amber';
  @Prop selected: boolean = false;
  @Prop locked: boolean = false;
  onToggle: () => void = () => {
  };

  build() {
    Row({ space: ThemeSpace.LG }) {
      Row()
        .width(10)
        .height(10)
        .borderRadius(5)
        .backgroundColor(ThemeMoodColor.colorOf(this.colorId))
      Text(this.title)
        .fontSize(ThemeFont.BODY)
        .fontColor(this.locked ? ThemeColor.TEXT_MUTED : ThemeColor.TEXT_PRIMARY)
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      if (this.locked) {
        Text('已完成')
          .fontSize(ThemeFont.MICRO)
          .fontColor(ThemeColor.TEXT_FAINT)
      }
      Row() {
        if (this.selected) {
          Text('✓')
            .fontSize(ThemeFont.MICRO)
            .fontColor(ThemeColor.TEXT_ON_PRIMARY)
        }
      }
      .width(22)
      .height(22)
      .justifyContent(FlexAlign.Center)
      .borderRadius(11)
      .backgroundColor(this.selected ? ThemeColor.PRIMARY : ThemeColor.BG_SURFACE_ALT)
      .border({ width: 1, color: this.selected ? ThemeColor.PRIMARY : ThemeColor.BORDER })
    }
    .width('100%')
    .height(46)
    .padding({ left: ThemeSpace.XXL, right: ThemeSpace.XXL })
    .backgroundColor(this.selected ? ThemeColor.BG_SELECTED : ThemeColor.BG_SURFACE)
    .border({ width: 1, color: this.selected ? ThemeColor.BORDER_ACCENT : ThemeColor.BORDER_SOFT })
    .borderRadius(ThemeRadius.MD)
    .onClick(() => {
      if (!this.locked) {
        this.onToggle();
      }
    })
  }
}

/** 心情单选行：色点直径随选中放大，右侧显示选择态。 */
@Component
export struct PlantMoodRow {
  @Prop title: string = '';
  @Prop colorId: string = 'amber';
  @Prop selected: boolean = false;
  onSelect: () => void = () => {
  };

  build() {
    Row({ space: ThemeSpace.LG }) {
      Row()
        .width(this.selected ? 16 : 12)
        .height(this.selected ? 16 : 12)
        .borderRadius(this.selected ? 8 : 6)
        .backgroundColor(ThemeMoodColor.colorOf(this.colorId))
      Text(this.title)
        .fontSize(ThemeFont.BODY)
        .fontColor(this.selected ? ThemeColor.TEXT_PRIMARY : ThemeColor.TEXT_SECONDARY)
        .layoutWeight(1)
      Text(this.selected ? '已选' : '选择')
        .fontSize(ThemeFont.MICRO)
        .fontColor(this.selected ? ThemeColor.ACCENT : ThemeColor.TEXT_DIM)
    }
    .width('100%')
    .height(48)
    .padding({ left: ThemeSpace.XXL, right: ThemeSpace.XXL })
    .backgroundColor(this.selected ? ThemeColor.BG_SELECTED : ThemeColor.BG_SURFACE)
    .border({ width: 1, color: this.selected ? ThemeColor.BORDER_ACCENT : ThemeColor.BORDER })
    .borderRadius(ThemeRadius.MD)
    .onClick(() => {
      this.onSelect();
    })
  }
}

/** 今日已种花卡片：花名/花语、模式、阶段、状态、完成进度与已存备注。 */
@Component
export struct PlantExistingCard {
  @Prop flowerName: string = '';
  @Prop flowerMeaning: string = '';
  @Prop modeLabel: string = '';
  @Prop stage: number = STAGE_BLOOM;
  @Prop statusLabel: string = '';
  @Prop colorId: string = 'amber';
  @Prop progressText: string = '';
  @Prop note: string = '';

  build() {
    Column({ space: ThemeSpace.MD }) {
      Row({ space: ThemeSpace.LG }) {
        PlantStageMark({ stage: this.stage, colorId: this.colorId })
        Column({ space: ThemeSpace.XS }) {
          Text('今日已种花，明天再来')
            .fontSize(ThemeFont.LABEL)
            .fontColor(ThemeColor.ACCENT)
            .width('100%')
          Text(`${this.flowerName} · ${this.flowerMeaning}`)
            .fontSize(ThemeFont.BODY)
            .fontColor(ThemeColor.TEXT_PRIMARY)
            .width('100%')
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')

      Text(`模式 ${this.modeLabel} · 阶段 ${plantStageLabel(this.stage)} · ${this.statusLabel}`)
        .fontSize(ThemeFont.CAPTION)
        .fontColor(ThemeColor.TEXT_TERTIARY)
        .width('100%')

      if (this.progressText.length > 0) {
        Text(`完成 ${this.progressText}`)
          .fontSize(ThemeFont.CAPTION)
          .fontColor(ThemeColor.TEXT_MUTED)
          .width('100%')
      }

      if (this.note.length > 0) {
        Text(`备注：${this.note}`)
          .fontSize(ThemeFont.CAPTION)
          .fontColor(ThemeColor.TEXT_MUTED)
          .width('100%')
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(ThemeSpace.SECTION)
    .backgroundColor(ThemeColor.BG_SURFACE)
    .borderRadius(ThemeRadius.MD)
    .border({ width: 1, color: ThemeColor.BORDER })
  }
}
