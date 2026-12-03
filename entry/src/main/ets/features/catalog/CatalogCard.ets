import { ThemeColor, ThemeFont, ThemeMoodColor, ThemePaper, ThemeRadius, ThemeShadow, ThemeSpace } from '../../core/Theme';
import { CatalogCardModel } from './pure/catalogModel';

/** 固定卡片高度，供 GridItem 预估行高；内容在卡片内垂直居中。 */
export const CATALOG_CARD_HEIGHT: number = 190;

const OBSCURED_NAME: string = '• • •';
const SILHOUETTE_SIZE: number = 60;
const PETAL_SIZE: number = 20;
const CENTER_SIZE: number = 14;
const HALO_SIZE: number = 54;
const RARE_MARK_SIZE: number = 54;
const AMBER_HALO_OPACITY: number = 0.16;
const IMAGE_FRAME_WIDTH: number = 76;
const IMAGE_FRAME_HEIGHT: number = 88;
const IMAGE_WIDTH: number = 66;
const IMAGE_HEIGHT: number = 78;

const EMPTY_CARD: CatalogCardModel = {
  flowerId: '',
  name: '',
  meaning: '',
  rarity: 'common',
  unlocked: false,
  showName: false,
  showHint: false,
  hint: '',
  planted: false,
  firstPlantedDayKey: '',
  colorNames: [],
  rareProgress: null
};

/** 暗色/琥珀色花形：五个圆花瓣 + 圆心，全部由 ArkUI 形状绘制，不加载图片。 */
@Component
struct FlowerSilhouette {
  @Prop color: string = ThemeColor.BG_EDGE;
  @Prop halo: boolean = false;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.halo) {
        Circle({ width: HALO_SIZE, height: HALO_SIZE })
          .fill(ThemeMoodColor.AMBER)
          .opacity(AMBER_HALO_OPACITY)
      }
      Circle({ width: PETAL_SIZE, height: PETAL_SIZE })
        .fill(this.color)
        .offset({ x: 0, y: -14 })
      Circle({ width: PETAL_SIZE, height: PETAL_SIZE })
        .fill(this.color)
        .offset({ x: 13, y: -4 })
      Circle({ width: PETAL_SIZE, height: PETAL_SIZE })
        .fill(this.color)
        .offset({ x: 8, y: 12 })
      Circle({ width: PETAL_SIZE, height: PETAL_SIZE })
        .fill(this.color)
        .offset({ x: -8, y: 12 })
      Circle({ width: PETAL_SIZE, height: PETAL_SIZE })
        .fill(this.color)
        .offset({ x: -13, y: -4 })
      Circle({ width: CENTER_SIZE, height: CENTER_SIZE })
        .fill(this.color)
    }
    .width(SILHOUETTE_SIZE)
    .height(SILHOUETTE_SIZE)
  }
}

/**
 * 图鉴卡片：未解锁 common 为暗色剪影 + 模糊名称 + 提示；
 * 未解锁 rare 只显示 `?`；已解锁显示名称、稀有度、单行花语与琥珀微光。
 */
@Reusable
@Component
export struct CatalogCard {
  @Prop card: CatalogCardModel = EMPTY_CARD;
  onCardTap: (card: CatalogCardModel) => void = (): void => {
  };

  /** 复用必须完整重置：卡片数据整体替换，不保留上一格状态。 */
  aboutToReuse(params: Record<string, Object | undefined | null>): void {
    const next: Object | undefined | null = params.card;
    if (next !== undefined && next !== null) {
      this.card = next as CatalogCardModel;
    }
  }

  private isRareLocked(): boolean {
    return !this.card.unlocked && this.card.rarity === 'rare';
  }

  private rarityLabel(): string {
    return this.card.rarity === 'rare' ? '稀有' : '普通';
  }

  build() {
    Column({ space: ThemeSpace.SM }) {
      if (this.card.unlocked) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width(IMAGE_FRAME_WIDTH)
            .height(IMAGE_FRAME_HEIGHT)
            .backgroundColor(ThemeColor.BG_EDGE)
            .borderRadius(ThemeRadius.MD)
            .opacity(0.72)
          Image($rawfile(`catalog/${this.card.flowerId}.png`))
            .width(IMAGE_WIDTH)
            .height(IMAGE_HEIGHT)
            .objectFit(ImageFit.Contain)
            .accessibilityText(this.card.name)
        }
        .width(IMAGE_FRAME_WIDTH)
        .height(IMAGE_FRAME_HEIGHT)
        Row({ space: ThemeSpace.SM }) {
          Text(this.card.name)
            .fontSize(ThemeFont.BODY)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColor.TEXT_PRIMARY)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          Text(this.rarityLabel())
            .fontSize(ThemeFont.TINY)
            .fontColor(ThemeColor.TEXT_ON_PRIMARY)
            .padding({
              left: ThemeSpace.MD,
              right: ThemeSpace.MD,
              top: ThemeSpace.XS,
              bottom: ThemeSpace.XS
            })
            .backgroundColor(ThemeColor.PRIMARY)
            .borderRadius(ThemeRadius.PILL)
        }
        .width('100%')

        Text(this.card.meaning)
          .fontSize(ThemeFont.MICRO)
          .fontColor(ThemeColor.TEXT_SECONDARY)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        if (this.card.showHint) {
          Text(this.card.hint)
            .fontSize(ThemeFont.TINY)
            .fontColor(this.card.planted ? ThemeColor.SUCCESS : ThemeColor.TEXT_FAINT)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
      } else if (this.isRareLocked()) {
        Stack({ alignContent: Alignment.Center }) {
          Circle({ width: RARE_MARK_SIZE, height: RARE_MARK_SIZE })
            .fill(ThemeMoodColor.AMBER)
            .opacity(AMBER_HALO_OPACITY)
          Text('?')
            .fontSize(ThemeFont.DISPLAY)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColor.ACCENT_DIM)
        }
        .width(SILHOUETTE_SIZE)
        .height(SILHOUETTE_SIZE)
        if (this.card.showHint) {
          Text(this.card.hint)
            .fontSize(ThemeFont.TINY)
            .fontColor(ThemeColor.TEXT_FAINT)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
      } else {
        FlowerSilhouette({ color: ThemeColor.BG_EDGE })
        Text(OBSCURED_NAME)
          .fontSize(ThemeFont.BODY)
          .fontColor(ThemeColor.TEXT_MUTED)
          .maxLines(1)
        if (this.card.showHint) {
          Text(this.card.hint)
            .fontSize(ThemeFont.TINY)
            .fontColor(ThemeColor.TEXT_FAINT)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
      }
    }
    .width('100%')
    .height('100%')
    .padding(ThemeSpace.XXL)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(this.card.unlocked ? '#FFFCF1' : ThemePaper.BODY)
    .borderRadius(ThemeRadius.CARD)
    .border({
      width: this.card.unlocked ? 1.5 : 1,
      color: this.card.unlocked ? ThemeColor.SUNSHINE : ThemePaper.OUTLINE
    })
    .linearGradient({
      angle: 180,
      colors: [
        [ThemePaper.HIGHLIGHT, 0.0],
        ['#00FFFFFF', 0.28]
      ]
    })
    .shadow(ThemeShadow.PAPER)
    .onClick(() => {
      this.onCardTap(this.card);
    })
  }
}
