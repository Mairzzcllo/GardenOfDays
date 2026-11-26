import { describe, expect, it } from 'vitest';
import { CatalogEntry } from '../../entry/src/main/ets/data/Dto';
import { FLOWER_IDS } from '../../entry/src/main/ets/data/FlowerDefs';
import {
  CatalogCardModel,
  buildCatalogCards,
  describeUnlock,
  markSeen
} from '../../entry/src/main/ets/features/catalog/pure/catalogModel';

function entryOf(flowerId: string, unlocked: boolean, seen: boolean): CatalogEntry {
  return {
    flowerId: flowerId,
    unlocked: unlocked,
    firstUnlockedAt: unlocked ? 1730000000000 : 0,
    seen: seen
  };
}

function cardOf(cards: CatalogCardModel[], flowerId: string): CatalogCardModel {
  for (const card of cards) {
    if (card.flowerId === flowerId) {
      return card;
    }
  }
  throw new Error(`missing card: ${flowerId}`);
}

function cardFor(flowerId: string, unlocked: boolean): CatalogCardModel {
  return buildCatalogCards([entryOf(flowerId, unlocked, false)])[0];
}

describe('describeUnlock', () => {
  it('first-mode 生成四模式中文', () => {
    expect(describeUnlock('morning_glory')).toBe('首次打卡');
    expect(describeUnlock('clover')).toBe('首次完成习惯');
    expect(describeUnlock('marigold')).toBe('首次完成任务');
    expect(describeUnlock('lotus')).toBe('首次记录心情');
  });

  it('streak 生成连续天数', () => {
    expect(describeUnlock('sunflower')).toBe('连续 7 天');
    expect(describeUnlock('rose')).toBe('连续 30 天');
    expect(describeUnlock('moonflower')).toBe('连续 100 天');
  });

  it('mood-combo 生成心情 + 连续天数', () => {
    expect(describeUnlock('tulip')).toBe('喜悦 + 连续 3 天');
    expect(describeUnlock('lavender')).toBe('平静 + 连续 3 天');
    expect(describeUnlock('bluebell')).toBe('难过 + 连续 3 天');
    expect(describeUnlock('poppy')).toBe('生气 + 连续 3 天');
    expect(describeUnlock('camellia')).toBe('疲惫 + 连续 3 天');
  });

  it('未知 id 返回神秘提示', () => {
    expect(describeUnlock('mystery')).toBe('神秘的相遇');
  });
});

describe('buildCatalogCards', () => {
  it('未解锁 common：不显示名称、显示提示', () => {
    const card: CatalogCardModel = cardFor('morning_glory', false);
    expect(card.name).toBe('晨光');
    expect(card.rarity).toBe('common');
    expect(card.unlocked).toBe(false);
    expect(card.showName).toBe(false);
    expect(card.showHint).toBe(true);
    expect(card.hint).toBe('首次打卡');
  });

  it('未解锁 rare：不显示名称也不显示提示', () => {
    const card: CatalogCardModel = cardFor('rose', false);
    expect(card.rarity).toBe('rare');
    expect(card.showName).toBe(false);
    expect(card.showHint).toBe(false);
    expect(card.hint).toBe('');
  });

  it('已解锁 common/rare：显示名称、不显示提示', () => {
    const common: CatalogCardModel = cardFor('sunflower', true);
    expect(common.unlocked).toBe(true);
    expect(common.showName).toBe(true);
    expect(common.showHint).toBe(false);
    expect(common.name).toBe('向日葵');

    const rare: CatalogCardModel = cardFor('moonflower', true);
    expect(rare.showName).toBe(true);
    expect(rare.showHint).toBe(false);
    expect(rare.rarity).toBe('rare');
  });

  it('按入参顺序输出全部条目且带花语', () => {
    const entries: CatalogEntry[] = [];
    for (const flowerId of FLOWER_IDS) {
      entries.push(entryOf(flowerId, false, false));
    }
    const cards: CatalogCardModel[] = buildCatalogCards(entries);
    expect(cards.length).toBe(12);
    expect(cards[0].flowerId).toBe('morning_glory');
    expect(cards[0].meaning.length).toBeGreaterThan(0);
    expect(cards[10].flowerId).toBe('poppy');
  });

  it('未知条目按未解锁 common 处理', () => {
    const cards: CatalogCardModel[] = buildCatalogCards([entryOf('mystery', true, false)]);
    const card: CatalogCardModel = cards[0];
    expect(card.unlocked).toBe(false);
    expect(card.rarity).toBe('common');
    expect(card.showName).toBe(false);
    expect(card.showHint).toBe(true);
    expect(card.hint).toBe('神秘的相遇');
    expect(card.name).toBe('未知的花');
  });

  it('空图鉴返回空卡片', () => {
    expect(buildCatalogCards([])).toEqual([]);
  });
});

describe('markSeen', () => {
  it('unseen 条目返回新数组并置 seen', () => {
    const entries: CatalogEntry[] = [
      entryOf('morning_glory', true, false),
      entryOf('clover', false, false)
    ];
    const next: CatalogEntry[] | null = markSeen(entries, 'morning_glory');
    expect(next).not.toBeNull();
    const updated: CatalogEntry[] = next as CatalogEntry[];
    expect(updated.length).toBe(2);
    expect(updated[0].seen).toBe(true);
    expect(updated[1].seen).toBe(false);
    expect(entries[0].seen).toBe(false);
    expect(updated[0]).not.toBe(entries[0]);
  });

  it('已 seen 返回 null', () => {
    expect(markSeen([entryOf('morning_glory', true, true)], 'morning_glory')).toBeNull();
  });

  it('未知 id 返回 null', () => {
    expect(markSeen([entryOf('morning_glory', true, false)], 'mystery')).toBeNull();
  });

  it('空数组返回 null', () => {
    expect(markSeen([], 'morning_glory')).toBeNull();
  });
});
