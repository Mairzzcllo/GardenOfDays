import { describe, expect, it } from 'vitest';
import {
  CatalogEntry,
  DayRecord,
  Settings,
  createDefaultSettings
} from '../../entry/src/main/ets/data/Dto';
import { FLOWER_IDS } from '../../entry/src/main/ets/data/FlowerDefs';
import {
  FlowerPick,
  MONTH_PALETTES,
  bloomsAtCreation,
  dayOrdinal,
  monthPaletteFor,
  pickFlower,
  rareFlowerForStreak,
  rareUpgradeForBloom,
  speciesPool,
  streakDeliveryIds
} from '../../entry/src/main/ets/domain/flowerPick';
import { colorwayIdFor } from '../../entry/src/main/ets/data/FlowerColorways';

const TODAY: string = '2026-12-02';
const YESTERDAY: string = '2026-12-01';

function makeCatalog(unlocked: string[], firstUnlockedAt: number = 0): CatalogEntry[] {
  const out: CatalogEntry[] = [];
  for (const flowerId of FLOWER_IDS) {
    out.push({
      flowerId: flowerId,
      unlocked: unlocked.indexOf(flowerId) >= 0,
      firstUnlockedAt: unlocked.indexOf(flowerId) >= 0 ? firstUnlockedAt : 0,
      seen: false
    });
  }
  return out;
}

function makeRecord(
  dateKey: string,
  flowerId: string,
  colorId: string,
  createdAt: number,
  mode: string = 'checkin'
): DayRecord {
  return {
    dateKey: dateKey,
    mode: mode as DayRecord['mode'],
    stage: 4,
    status: 'bloomed',
    flowerId: flowerId,
    colorId: colorId,
    habitIds: [],
    taskIds: [],
    totalCount: 0,
    completedIds: [],
    moodId: null,
    note: '',
    createdAt: createdAt,
    updatedAt: createdAt
  };
}

function baseSettings(): Settings {
  return createDefaultSettings();
}

function inputOf(overrides: Partial<{
  dayKey: string;
  todayKey: string;
  mode: 'checkin' | 'habit' | 'task' | 'mood';
  moodId: string | null;
  completedIds: string[];
  settings: Settings;
  catalog: CatalogEntry[];
  records: DayRecord[];
  streakBeforeToday: number;
}> = {}) {
  return {
    dayKey: overrides.dayKey === undefined ? TODAY : overrides.dayKey,
    todayKey: overrides.todayKey === undefined ? TODAY : overrides.todayKey,
    mode: overrides.mode === undefined ? 'checkin' : overrides.mode,
    moodId: overrides.moodId === undefined ? null : overrides.moodId,
    completedIds: overrides.completedIds === undefined ? [] : overrides.completedIds,
    settings: overrides.settings === undefined ? baseSettings() : overrides.settings,
    catalog: overrides.catalog === undefined ? makeCatalog([]) : overrides.catalog,
    records: overrides.records === undefined ? [] : overrides.records,
    streakBeforeToday: overrides.streakBeforeToday === undefined ? 0 : overrides.streakBeforeToday
  };
}

describe('dayOrdinal / monthPaletteFor', () => {
  it('1970-01-01 为 0，跨年连续', () => {
    expect(dayOrdinal('1970-01-01')).toBe(0);
    expect(dayOrdinal('2026-12-02') - dayOrdinal('2026-12-01')).toBe(1);
    expect(dayOrdinal('2027-01-01') - dayOrdinal('2026-12-31')).toBe(1);
  });

  it('每月 3 色、全部在 10 色内、12 个月都有值', () => {
    expect(MONTH_PALETTES).toHaveLength(12);
    for (const palette of MONTH_PALETTES) {
      expect(palette).toHaveLength(3);
      expect(new Set(palette).size).toBe(3);
      for (const colorId of palette) {
        expect(colorwayIdFor('daisy', colorId)).not.toBe('not-a-color');
      }
    }
    expect(monthPaletteFor('2026-12-02')).toEqual(['sand', 'rose', 'blue']);
    expect(monthPaletteFor('2026-11-30')).toEqual(['sand', 'violet', 'blue']);
  });
});

describe('speciesPool', () => {
  it('全新安装只有 daisy，daisy 永远在池内', () => {
    expect(speciesPool(makeCatalog([]))).toEqual(['daisy']);
    expect(speciesPool(makeCatalog(['daisy']))).toEqual(['daisy']);
  });

  it('只收 common；rare 不进日池；顺序与 FLOWER_IDS 一致', () => {
    const all: string[] = [];
    for (const id of FLOWER_IDS) {
      all.push(id);
    }
    const pool: string[] = speciesPool(makeCatalog(all));
    expect(pool).toEqual(['daisy', 'tulip', 'cosmos', 'lavender', 'lily', 'forget_me_not', 'bellflower']);
    expect(pool).not.toContain('camellia');
    expect(pool).not.toContain('sakura');
  });

  it('未解锁的 common 不进池', () => {
    expect(speciesPool(makeCatalog(['tulip', 'lavender']))).toEqual(['daisy', 'tulip', 'lavender']);
  });
});

describe('flowers pick: 基础', () => {
  it('同输入 100 次结果一致（无 Math.random）', () => {
    const input = inputOf({ catalog: makeCatalog(['daisy', 'tulip', 'cosmos']) });
    const first: FlowerPick = pickFlower(input);
    for (let i = 0; i < 100; i++) {
      expect(pickFlower(input)).toEqual(first);
    }
  });

  it('全新安装第一朵是 daisy，花色落在 12 月色系', () => {
    const pick: FlowerPick = pickFlower(inputOf());
    expect(pick.flowerId).toBe('daisy');
    expect(['sand', 'rose', 'blue']).toContain(pick.colorId);
    expect(pick.colorwayId).toBe(colorwayIdFor('daisy', pick.colorId));
    expect(pick.rare).toBe(false);
  });

  it('未来日期抛错', () => {
    expect(() => pickFlower(inputOf({ dayKey: '2026-12-03' }))).toThrow();
  });
});

describe('新花保底', () => {
  it('解锁后未种到的新花在次日优先出现', () => {
    const catalog = makeCatalog(['daisy', 'cosmos'], 0);
    for (const entry of catalog) {
      if (entry.flowerId === 'cosmos') {
        entry.firstUnlockedAt = 2000;
      }
      if (entry.flowerId === 'daisy') {
        entry.firstUnlockedAt = 1000;
      }
    }
    const records: DayRecord[] = [makeRecord(YESTERDAY, 'daisy', 'sand', 1000)];
    const pick: FlowerPick = pickFlower(inputOf({ catalog: catalog, records: records }));
    expect(pick.flowerId).toBe('cosmos');
    expect(pick.speciesReason).toBe('pending-new');
  });

  it('解锁时间与最近记录同毫秒也算待现（解锁发生在绽放之后）', () => {
    const catalog = makeCatalog(['daisy', 'cosmos'], 0);
    for (const entry of catalog) {
      if (entry.flowerId === 'cosmos') {
        entry.firstUnlockedAt = 1000;
      }
    }
    const records: DayRecord[] = [makeRecord(YESTERDAY, 'daisy', 'sand', 1000)];
    const pick: FlowerPick = pickFlower(inputOf({ catalog: catalog, records: records }));
    expect(pick.flowerId).toBe('cosmos');
    expect(pick.speciesReason).toBe('pending-new');
  });

  it('补记昨天不使用新花保底', () => {
    const catalog = makeCatalog(['daisy', 'cosmos'], 0);
    for (const entry of catalog) {
      if (entry.flowerId === 'cosmos') {
        entry.firstUnlockedAt = 2000;
      }
    }
    const records: DayRecord[] = [makeRecord('2026-11-30', 'daisy', 'sand', 1000)];
    const pick: FlowerPick = pickFlower(inputOf({
      dayKey: YESTERDAY,
      catalog: catalog,
      records: records
    }));
    expect(pick.speciesReason).toBe('pool-hash');
    expect(pick.rare).toBe(false);
  });
});

describe('稀有里程碑', () => {
  it('连续第 30 天出现山茶·玫瑰（落到原色资产）', () => {
    const pick: FlowerPick = pickFlower(inputOf({
      catalog: makeCatalog(['daisy', 'tulip']),
      streakBeforeToday: 29
    }));
    expect(pick.flowerId).toBe('camellia');
    expect(pick.rare).toBe(true);
    expect(pick.speciesReason).toBe('streak-milestone');
    expect(pick.colorId).toBe('rose');
    expect(pick.colorwayId).toBe('original');
  });

  it('第 31 天不再出现稀有', () => {
    const pick: FlowerPick = pickFlower(inputOf({
      catalog: makeCatalog(['daisy', 'tulip']),
      streakBeforeToday: 30
    }));
    expect(pick.rare).toBe(false);
    expect(pick.flowerId).not.toBe('camellia');
  });

  it('连续第 100 天出现樱花·蜜桃；300 天给樱花', () => {
    const pick: FlowerPick = pickFlower(inputOf({ streakBeforeToday: 99 }));
    expect(pick.flowerId).toBe('sakura');
    expect(pick.colorId).toBe('peach');
    expect(pick.colorwayId).toBe('peach');
    expect(rareFlowerForStreak(300)).toBe('sakura');
    expect(rareFlowerForStreak(60)).toBe('camellia');
    expect(rareFlowerForStreak(31)).toBe('');
  });

  it('补记昨天不触发稀有', () => {
    const pick: FlowerPick = pickFlower(inputOf({
      dayKey: YESTERDAY,
      streakBeforeToday: 29
    }));
    expect(pick.rare).toBe(false);
  });

  it('习惯只完成一半（生长中）不判定稀有', () => {
    const settings: Settings = baseSettings();
    settings.habits = [
      { id: 'h1', name: '早睡', colorId: 'sky', enabled: true, order: 1, createdAt: 0 },
      { id: 'h2', name: '跑步', colorId: 'coral', enabled: true, order: 2, createdAt: 0 }
    ];
    expect(bloomsAtCreation('habit', ['h1'], settings)).toBe(false);
    const pick: FlowerPick = pickFlower(inputOf({
      mode: 'habit',
      completedIds: ['h1'],
      settings: settings,
      streakBeforeToday: 29
    }));
    expect(pick.rare).toBe(false);
    expect(pick.flowerId).not.toBe('camellia');
  });

  it('稀有升华：当天养到绽放时可升级，且只升不降', () => {
    const upgrade = rareUpgradeForBloom(TODAY, TODAY, 'daisy', 29);
    expect(upgrade === null ? null : upgrade.flowerId).toBe('camellia');
    expect(rareUpgradeForBloom(TODAY, TODAY, 'daisy', 30)).toBeNull();
    expect(rareUpgradeForBloom(TODAY, TODAY, 'camellia', 29)).toBeNull();
    expect(rareUpgradeForBloom(YESTERDAY, TODAY, 'daisy', 29)).toBeNull();
  });
});

describe('花色语义', () => {
  it('心情色按映射写入（sad → blue）', () => {
    const pick: FlowerPick = pickFlower(inputOf({ mode: 'mood', moodId: 'sad' }));
    expect(pick.colorId).toBe('blue');
    expect(pick.colorReason).toBe('mood');
  });

  it('未知心情回落今日色，并标记来源', () => {
    const pick: FlowerPick = pickFlower(inputOf({ mode: 'mood', moodId: 'unknown' }));
    expect(pick.colorReason).toBe('today-color');
    expect(['sand', 'rose', 'blue']).toContain(pick.colorId);
  });

  it('习惯按 order 取第一个已完成项的颜色', () => {
    const settings: Settings = baseSettings();
    settings.habits = [
      { id: 'late', name: '拉伸', colorId: 'coral', enabled: true, order: 2, createdAt: 0 },
      { id: 'early', name: '喝水', colorId: 'sky', enabled: true, order: 1, createdAt: 0 }
    ];
    const pick: FlowerPick = pickFlower(inputOf({
      mode: 'habit',
      completedIds: ['late', 'early'],
      settings: settings
    }));
    expect(pick.colorId).toBe('sky');
    expect(pick.colorReason).toBe('habit');
  });

  it('任务同理，且无完成项时取首个启用项', () => {
    const settings: Settings = baseSettings();
    settings.tasks = [
      { id: 't1', name: '交作业', colorId: 'lilac', enabled: true, order: 1, createdAt: 0 },
      { id: 't2', name: '复习', colorId: 'peach', enabled: true, order: 2, createdAt: 0 }
    ];
    const empty = pickFlower(inputOf({ mode: 'task', settings: settings }));
    expect(empty.colorId).toBe('lilac');
    expect(empty.colorReason).toBe('task');
  });

  it('补记使用目标月份色系，而不是当前月', () => {
    const pick: FlowerPick = pickFlower(inputOf({ dayKey: '2026-11-30' }));
    expect(['sand', 'violet', 'blue']).toContain(pick.colorId);
  });
});

describe('连续投放', () => {
  it('按 7/14/21 天补投；已解锁的跳过，不额外顺延', () => {
    expect(streakDeliveryIds(6, [])).toEqual([]);
    expect(streakDeliveryIds(7, [])).toEqual(['tulip']);
    expect(streakDeliveryIds(14, [])).toEqual(['tulip', 'forget_me_not']);
    expect(streakDeliveryIds(21, [])).toEqual(['tulip', 'forget_me_not', 'bellflower']);
    expect(streakDeliveryIds(7, ['tulip'])).toEqual([]);
    expect(streakDeliveryIds(14, ['tulip'])).toEqual(['forget_me_not']);
    expect(streakDeliveryIds(21, ['tulip', 'forget_me_not', 'bellflower'])).toEqual([]);
  });
});

describe('12 天金样本（池 4 种 + 12 月色系）', () => {
  it('与机制文档 §4.6 的表一致', () => {
    const catalog: CatalogEntry[] = makeCatalog(['daisy', 'tulip', 'cosmos', 'lavender']);
    const records: DayRecord[] = [];
    const expected: string[][] = [
      ['tulip', 'sand'],
      ['lavender', 'blue'],
      ['cosmos', 'sand'],
      ['lavender', 'rose'],
      ['daisy', 'blue'],
      ['cosmos', 'rose'],
      ['daisy', 'sand'],
      ['tulip', 'rose'],
      ['lavender', 'sand'],
      ['tulip', 'blue'],
      ['cosmos', 'sand'],
      ['lavender', 'blue']
    ];
    for (let day = 1; day <= expected.length; day++) {
      const dayKey: string = `2026-12-${day < 10 ? '0' : ''}${day}`;
      const pick: FlowerPick = pickFlower(inputOf({
        dayKey: dayKey,
        todayKey: dayKey,
        catalog: catalog,
        records: records
      }));
      expect([pick.flowerId, pick.colorId]).toEqual(expected[day - 1]);
      records.push(makeRecord(dayKey, pick.flowerId, pick.colorId, day * 1000));
    }
  });
});

describe('30 天分布（只用打卡、池 4 种）', () => {
  it('不连着两天同种、7 天内同种 ≤2、颜色在当月色系且不邻日重复', () => {
    const catalog: CatalogEntry[] = makeCatalog(['daisy', 'tulip', 'cosmos', 'lavender']);
    const records: DayRecord[] = [];
    const picks: FlowerPick[] = [];
    for (let day = 1; day <= 30; day++) {
      const dayKey: string = `2026-12-${day < 10 ? '0' : ''}${day}`;
      const pick: FlowerPick = pickFlower(inputOf({
        dayKey: dayKey,
        todayKey: dayKey,
        catalog: catalog,
        records: records
      }));
      picks.push(pick);
      records.push(makeRecord(dayKey, pick.flowerId, pick.colorId, day * 1000));
    }

    for (let i = 1; i < picks.length; i++) {
      expect(picks[i].flowerId).not.toBe(picks[i - 1].flowerId);
      expect(picks[i].colorId).not.toBe(picks[i - 1].colorId);
    }

    for (let end = 7; end <= picks.length; end++) {
      for (const flowerId of ['daisy', 'tulip', 'cosmos', 'lavender']) {
        let count = 0;
        for (let i = end - 7; i < end; i++) {
          if (picks[i].flowerId === flowerId) {
            count++;
          }
        }
        expect(count).toBeLessThanOrEqual(2);
      }
    }

    for (const pick of picks) {
      expect(['sand', 'rose', 'blue']).toContain(pick.colorId);
    }
  });
});
