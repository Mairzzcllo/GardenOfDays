import { hilog } from '@kit.PerformanceAnalysisKit';
import { EmptyState } from '../../components/EmptyState';
import { NavBackButton } from '../../components/NavBackButton';
import { DataService } from '../../core/DataService';
import { DialogManager } from '../../core/DialogManager';
import { NavigationController } from '../../core/NavigationController';
import { SafeArea, SafeAreaInsets } from '../../core/SafeArea';
import { ThemeColor, ThemeFont, ThemeLayout, ThemePaper, ThemeSpace } from '../../core/Theme';
import { CatalogEntry, DayRecord } from '../../data/Dto';
import { IDataRepository } from '../../data/RepositoryPort';
import { toDayKey } from '../../domain/dateKey';
import { computeStreak } from '../../domain/streak';
import { CatalogCard, CATALOG_CARD_HEIGHT } from './CatalogCard';
import { CatalogDataSource } from './CatalogDataSource';
import { showCatalogDetail, showCatalogLockedHint, showCatalogRareHint } from './CatalogDialogs';
import { buildCatalogCards, CatalogCardModel, markSeen } from './pure/catalogModel';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';
/** DialogManager 多页 attach 的页面 token，与 core 默认 token 隔离。 */
const CATALOG_DIALOG_TOKEN: string = 'catalog';
const TITLE: string = '图鉴';
const EMPTY_TITLE: string = '图鉴还没有花';
const EMPTY_DESCRIPTION: string = '种下今天，第一朵花会在这里出现';
/** 安全区测量未返回前的兜底内边距，避免首帧顶到状态栏。 */
const FALLBACK_TOP_VP: number = 28;
const FALLBACK_BOTTOM_VP: number = 20;

/**
 * M4 图鉴页：Grid + LazyForEach + 2 列卡片，数据只经 Repository 读取。
 * 返回键顺序：弹窗打开先关弹窗，否则出栈；不直接触碰 Preferences。
 */
@Component
export struct CatalogPage {
  @State insets: SafeAreaInsets = new SafeAreaInsets();
  @State isEmpty: boolean = true;
  @State unlockedCount: number = 0;
  @State totalCount: number = 0;

  private readonly nav: NavigationController = NavigationController.getInstance();
  private readonly dialog: DialogManager = DialogManager.getInstance();
  private readonly source: CatalogDataSource = new CatalogDataSource();
  private entries: CatalogEntry[] = [];
  private disposed: boolean = false;

  aboutToAppear(): void {
    this.disposed = false;
    this.attachDialog();
    this.measureSafeArea();
    this.reloadCatalog();
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] catalog page appear');
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.dialog.dismissAll();
    this.dialog.detach(CATALOG_DIALOG_TOKEN);
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] catalog page disappear');
  }

  private attachDialog(): void {
    this.dialog.attach(this.getUIContext(), CATALOG_DIALOG_TOKEN);
  }

  private async measureSafeArea(): Promise<void> {
    const insets: SafeAreaInsets = await SafeArea.measure(this.getUIContext());
    if (!this.disposed) {
      this.insets = insets;
    }
  }

  private topPadding(): number {
    return this.insets.top > 0 ? this.insets.top + ThemeSpace.XL : FALLBACK_TOP_VP;
  }

  private bottomPadding(): number {
    return this.insets.bottom > 0 ? this.insets.bottom + ThemeSpace.PAGE : FALLBACK_BOTTOM_VP;
  }

  /** repo.getCatalog() → buildCatalogCards；空/未注入只走兜底空态。 */
  private reloadCatalog(): void {
    const repo: IDataRepository | null = DataService.getRepository();
    if (repo === null) {
      this.entries = [];
      this.applyCards([]);
      hilog.warn(DOMAIN, TAG, '%{public}s', '[GOD] catalog load skipped: repository missing');
      return;
    }
    const entries: CatalogEntry[] = repo.getCatalog();
    const records: DayRecord[] = repo.listDays();
    let streak: number = 0;
    try {
      streak = computeStreak(records, toDayKey(new Date())).current;
    } catch (err) {
      streak = 0;
    }
    this.entries = entries;
    this.applyCards(buildCatalogCards(entries, records, streak));
    hilog.info(DOMAIN, TAG, '[GOD] catalog loaded total=%{public}d unlocked=%{public}d streak=%{public}d',
      this.totalCount, this.unlockedCount, streak);
  }

  private applyCards(cards: CatalogCardModel[]): void {
    this.source.setCards(cards);
    let unlocked: number = 0;
    for (const card of cards) {
      if (card.unlocked) {
        unlocked += 1;
      }
    }
    this.unlockedCount = unlocked;
    this.totalCount = cards.length;
    this.isEmpty = cards.length === 0;
  }

  private entryOf(flowerId: string): CatalogEntry | null {
    for (const entry of this.entries) {
      if (entry.flowerId === flowerId) {
        return entry;
      }
    }
    return null;
  }

  private openCard(card: CatalogCardModel): void {
    hilog.info(DOMAIN, TAG, '[GOD] catalog card tap id=%{public}s unlocked=%{public}d',
      card.flowerId, card.unlocked ? 1 : 0);
    if (!card.unlocked) {
      if (card.rarity === 'rare') {
        const rareShown: boolean = showCatalogRareHint(this.dialog, card);
        if (!rareShown) {
          hilog.warn(DOMAIN, TAG, '[GOD] catalog rare hint ignored id=%{public}s', card.flowerId);
        }
        return;
      }
      const shown: boolean = showCatalogLockedHint(this.dialog, card);
      if (!shown) {
        hilog.warn(DOMAIN, TAG, '[GOD] catalog locked hint ignored id=%{public}s', card.flowerId);
      }
      return;
    }
    const entry: CatalogEntry | null = this.entryOf(card.flowerId);
    const shown: boolean = showCatalogDetail(this.dialog, card, entry, (): void => {
      this.markCardSeen(card.flowerId);
    });
    if (!shown) {
      hilog.warn(DOMAIN, TAG, '[GOD] catalog detail ignored id=%{public}s', card.flowerId);
    }
  }

  /** 详情主按钮关闭后：seen=false → seen=true，并仅在变化时 saveCatalog。 */
  private markCardSeen(flowerId: string): void {
    const next: CatalogEntry[] | null = markSeen(this.entries, flowerId);
    if (next === null) {
      hilog.info(DOMAIN, TAG, '[GOD] catalog seen unchanged id=%{public}s', flowerId);
      return;
    }
    this.entries = next;
    const repo: IDataRepository | null = DataService.getRepository();
    if (repo === null) {
      hilog.warn(DOMAIN, TAG, '[GOD] catalog seen save skipped id=%{public}s', flowerId);
      return;
    }
    repo.saveCatalog(next).then(() => {
      hilog.info(DOMAIN, TAG, '[GOD] catalog seen saved id=%{public}s', flowerId);
    }).catch((err: Error) => {
      hilog.error(DOMAIN, TAG, '[GOD] catalog seen save failed id=%{public}s: %{public}s',
        flowerId, err.message);
    });
  }

  build() {
    NavDestination() {
      Column() {
        Row({ space: ThemeSpace.MD }) {
          NavBackButton({
            onTap: (): void => {
              this.nav.pop();
            }
          })
          Text(TITLE)
            .fontSize(ThemeFont.TITLE)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColor.TEXT_PRIMARY)
          Blank()
          Row({ space: ThemeSpace.SM }) {
            Image($r('app.media.ic_flower'))
              .width(16)
              .height(16)
              .objectFit(ImageFit.Contain)
              .draggable(false)
            Text(`已解锁 ${this.unlockedCount}/${this.totalCount}`)
              .fontSize(ThemeFont.CAPTION)
              .fontColor(ThemeColor.TEXT_MUTED)
          }
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ top: ThemeSpace.LG, bottom: ThemeSpace.XXL })
        .zIndex(2)

        if (this.isEmpty) {
          Column() {
            EmptyState({
              title: EMPTY_TITLE,
              description: EMPTY_DESCRIPTION
            })
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          Grid() {
            LazyForEach(this.source, (card: CatalogCardModel) => {
              GridItem() {
                CatalogCard({
                  card: card,
                  onCardTap: (tapped: CatalogCardModel): void => {
                    this.openCard(tapped);
                  }
                })
              }
              .height(CATALOG_CARD_HEIGHT)
            }, (card: CatalogCardModel) => card.flowerId)
          }
          .width('100%')
          .layoutWeight(1)
          .columnsTemplate('1fr 1fr')
          .columnsGap(ThemeSpace.XXL)
          .rowsGap(ThemeSpace.XXL)
          .cachedCount(ThemeLayout.LIST_CACHE_COUNT)
          .scrollBar(BarState.Auto)
          .edgeEffect(EdgeEffect.Spring)
          .clip(true)
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(ThemeColor.BG_ROOT)
      .backgroundImage($r('app.media.god_cloud_bg'))
      .backgroundImageSize(ImageSize.Cover)
      .padding({
        left: ThemeSpace.PAGE,
        right: ThemeSpace.PAGE,
        top: this.topPadding(),
        bottom: this.bottomPadding()
      })
    }
    .hideTitleBar(true)
    .onShown((): void => {
      this.attachDialog();
      this.reloadCatalog();
    })
    .onBackPressed((): boolean => {
      if (this.dialog.isOpen()) {
        this.dialog.dismissTop('返回键');
        return true;
      }
      this.nav.pop();
      return true;
    })
  }
}
