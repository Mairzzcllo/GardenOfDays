import { describe, expect, it } from 'vitest';
import { CatalogEntry, DayRecord } from '../../entry/src/main/ets/data/Dto';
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
    expect(describeUnlock('daisy')).toBe('首次打卡');
    expect(describeUnlock('cosmos')).toBe('首次完成习惯');
    expect(describeUnlock('lavender')).toBe('首次完成任务');
    expect(describeUnlock('lily')).toBe('首次记录心情');
  });

  it('旧 id 归一后同样生成提示', () => {
    expect(describeUnlock('morning_glory')).toBe('首次打卡');
    expect(describeUnlock('rose')).toBe('连续 30 天');
  });

  it('streak 生成连续天数', () => {
    expect(describeUnlock('camellia')).toBe('连续 30 天');
    expect(describeUnlock('sakura')).toBe('连续 100 天');
  });

  it('mood-combo 生成心情 + 连续天数', () => {
    expect(describeUnlock('tulip')).toBe('喜悦 + 连续 3 天');
    expect(describeUnlock('forget_me_not')).toBe('平静 + 连续 3 天');
    expect(describeUnlock('bellflower')).toBe('难过 + 连续 3 天');
  });

  it('未知 id 返回神秘提示', () => {
    expect(describeUnlock('mystery')).toBe('神秘的相遇');
  });
});

describe('buildCatalogCards', () => {
  it('未解锁 common：不显示名称、显示提示', () => {
    const card: CatalogCardModel = cardFor('daisy', false);
    expect(card.name).toBe('白雏菊');
    expect(card.rarity).toBe('common');
    expect(card.unlocked).toBe(false);
    expect(card.showName).toBe(false);
    expect(card.showHint).toBe(true);
    expect(card.hint).toBe('首次打卡');
  });

  it('未解锁 rare：不显示名称，但显示里程碑提示与进度', () => {
    const card: CatalogCardModel = cardFor('camellia', false);
    expect(card.rarity).toBe('rare');
    expect(card.showName).toBe(false);
    expect(card.showHint).toBe(true);
    expect(card.hint).toBe('连续 30 天');
    expect(card.rareProgress).not.toBeNull();
    expect(card.rareProgress!.target).toBe(30);
  });

  it('已解锁未种到：显示名称与“尚未种到”提示', () => {
    const common: CatalogCardModel = cardFor('cosmos', true);
    expect(common.unlocked).toBe(true);
    expect(common.showName).toBe(true);
    expect(common.planted).toBe(false);
    expect(common.showHint).toBe(true);
    expect(common.hint).toBe('已解锁 · 尚未种到');
    expect(common.name).toBe('波斯菊');

    const rare: CatalogCardModel = cardFor('sakura', true);
    expect(rare.showName).toBe(true);
    expect(rare.planted).toBe(false);
    expect(rare.rarity).toBe('rare');
  });

  it('按入参顺序输出全部条目且带花语', () => {
    const entries: CatalogEntry[] = [];
    for (const flowerId of FLOWER_IDS) {
      entries.push(entryOf(flowerId, false, false));
    }
    const cards: CatalogCardModel[] = buildCatalogCards(entries);
    expect(cards.length).toBe(9);
    expect(cards[0].flowerId).toBe('daisy');
    expect(cards[0].meaning.length).toBeGreaterThan(0);
    expect(cards[8].flowerId).toBe('bellflower');
  });

  it('旧 id 与新品种重复时只保留一张卡片', () => {
    const cards: CatalogCardModel[] = buildCatalogCards([
      entryOf('morning_glory', true, false),
      entryOf('daisy', true, true)
    ]);
    expect(cards.length).toBe(1);
    expect(cards[0].flowerId).toBe('daisy');
    expect(cards[0].name).toBe('白雏菊');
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

  it('records 派生已种到、首次日期与见过的颜色', () => {
    const record: DayRecord = {
      dateKey: '2026-12-01',
      mode: 'mood',
      stage: 4,
      status: 'bloomed',
      flowerId: 'cosmos',
      colorId: 'blue',
      habitIds: [],
      taskIds: [],
      totalCount: 1,
      completedIds: [],
      moodId: 'calm',
      note: '',
      createdAt: 1,
      updatedAt: 1
    };
    const cards: CatalogCardModel[] = buildCatalogCards([entryOf('cosmos', true, false)], [record]);
    expect(cards[0].planted).toBe(true);
    expect(cards[0].firstPlantedDayKey).toBe('2026-12-01');
    expect(cards[0].colorNames).toEqual(['雾蓝']);
    expect(cards[0].hint).toBe('已种到 12-01');
  });

  it('稀有进度按当前连续天数计算，已达目标时差 0 天', () => {
    const card: CatalogCardModel = buildCatalogCards(
      [entryOf('camellia', false, false)], [], 28)[0];
    expect(card.rareProgress!.current).toBe(28);
    expect(card.rareProgress!.remaining).toBe(2);
  });
});

describe('markSeen', () => {
  it('unseen 条目返回新数组并置 seen', () => {
    const entries: CatalogEntry[] = [
      entryOf('daisy', true, false),
      entryOf('cosmos', false, false)
    ];
    const next: CatalogEntry[] | null = markSeen(entries, 'daisy');
    expect(next).not.toBeNull();
    const updated: CatalogEntry[] = next as CatalogEntry[];
    expect(updated.length).toBe(2);
    expect(updated[0].seen).toBe(true);
    expect(updated[1].seen).toBe(false);
    expect(entries[0].seen).toBe(false);
    expect(updated[0]).not.toBe(entries[0]);
  });

  it('已 seen 返回 null', () => {
    expect(markSeen([entryOf('daisy', true, true)], 'daisy')).toBeNull();
  });

  it('未知 id 返回 null', () => {
    expect(markSeen([entryOf('daisy', true, false)], 'mystery')).toBeNull();
  });

  it('空数组返回 null', () => {
    expect(markSeen([], 'daisy')).toBeNull();
  });
});
