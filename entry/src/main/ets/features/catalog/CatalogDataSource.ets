import { CatalogCardModel } from './pure/catalogModel';

/** 越界兜底：Grid 正常不会取到，返回空卡片避免空引用。 */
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

/**
 * 图鉴 Grid 的 IDataSource：setCards 整体替换后通知全部监听者。
 * 卡片对象不可变；刷新时构造新数组，避免逐项增量通知。
 */
export class CatalogDataSource implements IDataSource {
  private cards: CatalogCardModel[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number {
    return this.cards.length;
  }

  getData(index: number): CatalogCardModel {
    const card: CatalogCardModel | undefined = this.cards[index];
    return card === undefined ? EMPTY_CARD : card;
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const index: number = this.listeners.indexOf(listener);
    if (index >= 0) {
      this.listeners.splice(index, 1);
    }
  }

  setCards(cards: CatalogCardModel[]): void {
    this.cards = cards;
    this.listeners.forEach((listener: DataChangeListener) => {
      listener.onDataReloaded();
    });
  }
}
