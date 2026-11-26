import { describe, expect, it } from 'vitest';
import { CatalogEntry, DayMode } from '../../entry/src/main/ets/data/Dto';
import { evaluateUnlocks, UnlockContext } from '../../entry/src/main/ets/domain/unlock';
import { UNLOCK_RULES, UnlockRule } from '../../entry/src/main/ets/domain/unlockRules';

const NOW: number = 1730000000000;
const TODAY: string = '2026-11-16';
const MOOD_IDS: string[] = ['joy', 'calm', 'sad', 'angry', 'tired'];

function makeContext(mode: DayMode, stage: number, currentStreak: number, moodId: string | null): UnlockContext {
  return { nowMs: NOW, todayKey: TODAY, mode, stage, currentStreak, moodId };
}

function makeCatalog(flowerIds: string[]): CatalogEntry[] {
  const catalog: CatalogEntry[] = [];
  for (const flowerId of flowerIds) {
    catalog.push({ flowerId, unlocked: false, firstUnlockedAt: 0, seen: false });
  }
  return catalog;
}

function allFlowerIds(): string[] {
  const ids: string[] = [];
  for (const rule of UNLOCK_RULES) {
    ids.push(rule.flowerId);
  }
  return ids;
}

function findEntry(catalog: CatalogEntry[], flowerId: string): CatalogEntry {
  for (const entry of catalog) {
    if (entry.flowerId === flowerId) {
      return entry;
    }
  }
  throw new Error(`missing catalog entry: ${flowerId}`);
}

describe('UNLOCK_RULES', () => {
  it('固定 12 条且 flowerId 唯一', () => {
    expect(UNLOCK_RULES.length).toBe(12);
    const ids: string[] = UNLOCK_RULES.map((rule: UnlockRule) => rule.flowerId);
    expect(new Set(ids).size).toBe(12);
  });

  it('kind 仅三种，first-mode 覆盖四种模式', () => {
    const kinds: string[] = ['first-mode', 'streak', 'mood-combo'];
    const firstModes: string[] = [];
    for (const rule of UNLOCK_RULES) {
      expect(kinds).toContain(rule.kind);
      if (rule.kind === 'first-mode') {
        firstModes.push(rule.mode as string);
      }
    }
    expect(firstModes.sort()).toEqual(['checkin', 'habit', 'mood', 'task']);
  });

  it('streak 阈值为 7/30/100', () => {
    const streakDays: number[] = [];
    for (const rule of UNLOCK_RULES) {
      if (rule.kind === 'streak') {
        streakDays.push(rule.streakDays);
      }
    }
    expect(streakDays.sort((a: number, b: number) => a - b)).toEqual([7, 30, 100]);
  });

  it('mood-combo 覆盖固定 5 种心情且 minStreak ≥ 1', () => {
    const combos: UnlockRule[] = UNLOCK_RULES.filter((rule: UnlockRule) => rule.kind === 'mood-combo');
    expect(combos.length).toBe(5);
    const moods: string[] = [];
    for (const rule of combos) {
      expect(rule.moodId).not.toBeNull();
      expect(MOOD_IDS).toContain(rule.moodId as string);
      expect(rule.minStreak).toBeGreaterThanOrEqual(1);
      moods.push(rule.moodId as string);
    }
    expect(new Set(moods).size).toBe(5);
  });

  it('花键与条件按契约表固定', () => {
    const firstMode: string[] = [];
    const streak: string[] = [];
    const moodCombo: string[] = [];
    for (const rule of UNLOCK_RULES) {
      if (rule.kind === 'first-mode') {
        firstMode.push(`${rule.flowerId}:${rule.mode}`);
      } else if (rule.kind === 'streak') {
        streak.push(`${rule.flowerId}:${rule.streakDays}`);
      } else {
        moodCombo.push(`${rule.flowerId}:${rule.moodId}:${rule.minStreak}`);
      }
    }
    expect(firstMode).toEqual([
      'morning_glory:checkin',
      'clover:habit',
      'marigold:task',
      'lotus:mood'
    ]);
    expect(streak).toEqual(['sunflower:7', 'rose:30', 'moonflower:100']);
    expect(moodCombo).toEqual([
      'tulip:joy:3',
      'lavender:calm:3',
      'bluebell:sad:3',
      'poppy:angry:3',
      'camellia:tired:3'
    ]);
  });
});

describe('evaluateUnlocks 首次模式解锁', () => {
  it('四种模式各自解锁对应花并写入时间与 seen', () => {
    const cases: DayMode[] = ['checkin', 'habit', 'task', 'mood'];
    const expected: string[] = ['morning_glory', 'clover', 'marigold', 'lotus'];
    for (let i: number = 0; i < cases.length; i++) {
      const outcome = evaluateUnlocks(makeContext(cases[i], 4, 0, null), makeCatalog(allFlowerIds()));
      expect(outcome.newlyUnlocked).toEqual([expected[i]]);
      const entry: CatalogEntry = findEntry(outcome.catalog, expected[i]);
      expect(entry.unlocked).toBe(true);
      expect(entry.firstUnlockedAt).toBe(NOW);
      expect(entry.seen).toBe(false);
    }
  });

  it('模式不匹配不解锁', () => {
    const outcome = evaluateUnlocks(makeContext('habit', 4, 0, null), makeCatalog(['morning_glory']));
    expect(outcome.newlyUnlocked).toEqual([]);
    expect(outcome.catalog[0].unlocked).toBe(false);
    expect(outcome.catalog[0].firstUnlockedAt).toBe(0);
  });
});

describe('evaluateUnlocks 连续天数解锁', () => {
  it('7 天边界：6 天不解锁、7 天解锁', () => {
    expect(evaluateUnlocks(makeContext('checkin', 4, 6, null), makeCatalog(['sunflower'])).newlyUnlocked).toEqual([]);
    expect(evaluateUnlocks(makeContext('checkin', 4, 7, null), makeCatalog(['sunflower'])).newlyUnlocked).toEqual([
      'sunflower'
    ]);
  });

  it('30 天边界：29 天不解锁、30 天解锁', () => {
    expect(evaluateUnlocks(makeContext('checkin', 4, 29, null), makeCatalog(['rose'])).newlyUnlocked).toEqual([]);
    expect(evaluateUnlocks(makeContext('checkin', 4, 30, null), makeCatalog(['rose'])).newlyUnlocked).toEqual([
      'rose'
    ]);
  });

  it('100 天边界：99 天不解锁、100 天解锁', () => {
    expect(evaluateUnlocks(makeContext('checkin', 4, 99, null), makeCatalog(['moonflower'])).newlyUnlocked).toEqual(
      []
    );
    expect(evaluateUnlocks(makeContext('checkin', 4, 100, null), makeCatalog(['moonflower'])).newlyUnlocked).toEqual([
      'moonflower'
    ]);
  });
});

describe('evaluateUnlocks 心情组合解锁', () => {
  it('五种心情在连续 3 天时各自解锁', () => {
    const cases: string[] = ['joy', 'calm', 'sad', 'angry', 'tired'];
    const expected: string[] = ['tulip', 'lavender', 'bluebell', 'poppy', 'camellia'];
    for (let i: number = 0; i < cases.length; i++) {
      const outcome = evaluateUnlocks(makeContext('mood', 4, 3, cases[i]), makeCatalog([expected[i]]));
      expect(outcome.newlyUnlocked).toEqual([expected[i]]);
    }
  });

  it('连续天数边界：2 天不解锁、3 天解锁', () => {
    expect(evaluateUnlocks(makeContext('mood', 4, 2, 'joy'), makeCatalog(['tulip'])).newlyUnlocked).toEqual([]);
    expect(evaluateUnlocks(makeContext('mood', 4, 3, 'joy'), makeCatalog(['tulip'])).newlyUnlocked).toEqual([
      'tulip'
    ]);
  });

  it('心情不匹配或心情为空不解锁', () => {
    expect(evaluateUnlocks(makeContext('mood', 4, 3, 'calm'), makeCatalog(['tulip'])).newlyUnlocked).toEqual([]);
    expect(evaluateUnlocks(makeContext('mood', 4, 3, null), makeCatalog(['tulip'])).newlyUnlocked).toEqual([]);
  });
});

describe('evaluateUnlocks 前置与幂等', () => {
  it('stage 小于 4 时完全不评估且仍深拷贝', () => {
    const catalog: CatalogEntry[] = makeCatalog(allFlowerIds());
    for (const stage of [0, 1, 2, 3]) {
      const outcome = evaluateUnlocks(makeContext('checkin', stage, 100, 'joy'), catalog);
      expect(outcome.newlyUnlocked).toEqual([]);
      for (const entry of outcome.catalog) {
        expect(entry.unlocked).toBe(false);
        expect(entry.firstUnlockedAt).toBe(0);
      }
      expect(outcome.catalog).not.toBe(catalog);
      for (let i: number = 0; i < outcome.catalog.length; i++) {
        expect(outcome.catalog[i]).not.toBe(catalog[i]);
      }
    }
  });

  it('已解锁不重复解锁，firstUnlockedAt 与 seen 保留', () => {
    const catalog: CatalogEntry[] = [
      { flowerId: 'morning_glory', unlocked: true, firstUnlockedAt: 123, seen: true }
    ];
    const outcome = evaluateUnlocks(makeContext('checkin', 4, 0, null), catalog);
    expect(outcome.newlyUnlocked).toEqual([]);
    expect(outcome.catalog[0].unlocked).toBe(true);
    expect(outcome.catalog[0].firstUnlockedAt).toBe(123);
    expect(outcome.catalog[0].seen).toBe(true);
  });

  it('首次解锁时保留原有 seen=true', () => {
    const catalog: CatalogEntry[] = [
      { flowerId: 'morning_glory', unlocked: false, firstUnlockedAt: 0, seen: true }
    ];
    const outcome = evaluateUnlocks(makeContext('checkin', 4, 100, null), catalog);
    expect(outcome.newlyUnlocked).toEqual(['morning_glory']);
    expect(outcome.catalog[0].unlocked).toBe(true);
    expect(outcome.catalog[0].firstUnlockedAt).toBe(NOW);
    expect(outcome.catalog[0].seen).toBe(true);
  });

  it('连续两次调用幂等', () => {
    const first = evaluateUnlocks(makeContext('checkin', 4, 100, 'joy'), makeCatalog(allFlowerIds()));
    const second = evaluateUnlocks(makeContext('checkin', 4, 100, 'joy'), first.catalog);
    expect(second.newlyUnlocked).toEqual([]);
    for (const entry of second.catalog) {
      expect(entry.firstUnlockedAt).toBe(findEntry(first.catalog, entry.flowerId).firstUnlockedAt);
    }
  });

  it('一次满足多个条件时按规则表顺序返回多个', () => {
    const outcome = evaluateUnlocks(makeContext('checkin', 4, 100, 'joy'), makeCatalog(allFlowerIds()));
    expect(outcome.newlyUnlocked).toEqual([
      'morning_glory',
      'sunflower',
      'rose',
      'moonflower',
      'tulip'
    ]);
    for (const flowerId of outcome.newlyUnlocked) {
      const entry: CatalogEntry = findEntry(outcome.catalog, flowerId);
      expect(entry.unlocked).toBe(true);
      expect(entry.firstUnlockedAt).toBe(NOW);
      expect(entry.seen).toBe(false);
    }
    for (const flowerId of ['clover', 'marigold', 'lotus', 'lavender', 'bluebell', 'poppy', 'camellia']) {
      expect(findEntry(outcome.catalog, flowerId).unlocked).toBe(false);
    }
  });

  it('不修改入参并保留规则表外的 catalog 项', () => {
    const catalog: CatalogEntry[] = [
      { flowerId: 'sunflower', unlocked: false, firstUnlockedAt: 0, seen: false },
      { flowerId: 'daisy', unlocked: true, firstUnlockedAt: 456, seen: true }
    ];
    const outcome = evaluateUnlocks(makeContext('checkin', 4, 7, null), catalog);
    expect(outcome.catalog).not.toBe(catalog);
    expect(outcome.catalog.length).toBe(2);
    expect(catalog[0].unlocked).toBe(false);
    expect(catalog[0].firstUnlockedAt).toBe(0);
    expect(findEntry(outcome.catalog, 'sunflower').unlocked).toBe(true);
    expect(findEntry(outcome.catalog, 'daisy')).toEqual({
      flowerId: 'daisy',
      unlocked: true,
      firstUnlockedAt: 456,
      seen: true
    });
    expect(findEntry(outcome.catalog, 'daisy')).not.toBe(catalog[1]);
  });

  it('规则命中但 catalog 不含该花时不解锁也不新增', () => {
    const outcome = evaluateUnlocks(makeContext('checkin', 4, 0, null), makeCatalog(['daisy']));
    expect(outcome.newlyUnlocked).toEqual([]);
    expect(outcome.catalog.length).toBe(1);
    expect(outcome.catalog[0].flowerId).toBe('daisy');
  });
});
