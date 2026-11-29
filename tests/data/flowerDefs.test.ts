import { describe, expect, it } from 'vitest';
import { CatalogEntry } from '../../entry/src/main/ets/data/Dto';
import {
  canonicalFlowerId,
  canonicalizeCatalog,
  FLOWER_DEFS,
  FLOWER_IDS,
  FlowerContentDef,
  flowerContentOf
} from '../../entry/src/main/ets/data/FlowerDefs';

const EXPECTED_ORDER: string[] = [
  'daisy',
  'tulip',
  'cosmos',
  'lavender',
  'lily',
  'camellia',
  'forget_me_not',
  'sakura',
  'bellflower'
];

function codePointLength(text: string): number {
  let count: number = 0;
  let index: number = 0;
  while (index < text.length) {
    const code: number = text.charCodeAt(index);
    const paired: boolean =
      code >= 0xd800 &&
      code <= 0xdbff &&
      index + 1 < text.length &&
      text.charCodeAt(index + 1) >= 0xdc00 &&
      text.charCodeAt(index + 1) <= 0xdfff;
    index += paired ? 2 : 1;
    count += 1;
  }
  return count;
}

function defOf(flowerId: string): FlowerContentDef {
  for (const def of FLOWER_DEFS) {
    if (def.id === flowerId) {
      return def;
    }
  }
  throw new Error(`missing flower def: ${flowerId}`);
}

describe('FLOWER_DEFS', () => {
  it('固定 9 条，顺序与 M4 §6 表一致', () => {
    expect(FLOWER_DEFS.length).toBe(9);
    const ids: string[] = [];
    for (const def of FLOWER_DEFS) {
      ids.push(def.id);
    }
    expect(ids).toEqual(EXPECTED_ORDER);
  });

  it('FLOWER_IDS 与 FLOWER_DEFS 同序且 ID 唯一', () => {
    const ids: string[] = [];
    for (const def of FLOWER_DEFS) {
      ids.push(def.id);
    }
    expect(FLOWER_IDS).toEqual(ids);
    expect(new Set(FLOWER_IDS).size).toBe(9);
  });

  it('名称与稀有度来自契约表', () => {
    const rows: { id: string; name: string; rarity: string }[] = [
      { id: 'daisy', name: '白雏菊', rarity: 'common' },
      { id: 'tulip', name: '郁金香', rarity: 'common' },
      { id: 'cosmos', name: '波斯菊', rarity: 'common' },
      { id: 'lavender', name: '薰衣草', rarity: 'common' },
      { id: 'lily', name: '铃兰', rarity: 'common' },
      { id: 'camellia', name: '山茶', rarity: 'rare' },
      { id: 'forget_me_not', name: '勿忘我', rarity: 'common' },
      { id: 'sakura', name: '樱花', rarity: 'rare' },
      { id: 'bellflower', name: '风铃草', rarity: 'common' }
    ];
    for (const row of rows) {
      const def: FlowerContentDef = defOf(row.id);
      expect(def.name).toBe(row.name);
      expect(def.rarity).toBe(row.rarity);
    }
  });

  it('花语长度为 6–14 码点且非空', () => {
    for (const def of FLOWER_DEFS) {
      const length: number = codePointLength(def.meaning);
      expect(length).toBeGreaterThanOrEqual(6);
      expect(length).toBeLessThanOrEqual(14);
    }
  });
});

describe('flowerContentOf', () => {
  it('已知花返回内容定义', () => {
    const def: FlowerContentDef = flowerContentOf('camellia');
    expect(def.id).toBe('camellia');
    expect(def.name).toBe('山茶');
    expect(def.rarity).toBe('rare');
  });

  it('旧 id 归一到新品种', () => {
    expect(canonicalFlowerId('morning_glory')).toBe('daisy');
    expect(canonicalFlowerId('rose')).toBe('camellia');
    expect(canonicalFlowerId('moonflower')).toBe('sakura');
    expect(canonicalFlowerId('bluebell')).toBe('bellflower');
    expect(canonicalFlowerId('daisy')).toBe('daisy');
    const def: FlowerContentDef = flowerContentOf('lotus');
    expect(def.id).toBe('lily');
    expect(def.name).toBe('铃兰');
  });

  it('未知花回落占位，保留原 id', () => {
    const def: FlowerContentDef = flowerContentOf('mystery');
    expect(def.id).toBe('mystery');
    expect(def.name).toBe('未知的花');
    expect(def.meaning).toBe('继续坚持，会遇见它');
    expect(def.rarity).toBe('common');
  });

  it('空字符串同样回落占位', () => {
    const def: FlowerContentDef = flowerContentOf('');
    expect(def.id).toBe('');
    expect(def.name).toBe('未知的花');
  });

  it('M3 旧记录 flower_placeholder 兼容为光之花', () => {
    const def: FlowerContentDef = flowerContentOf('flower_placeholder');
    expect(def.id).toBe('flower_placeholder');
    expect(def.name).toBe('光之花');
    expect(def.meaning).toBe('把今天种成花');
  });
});

describe('canonicalizeCatalog', () => {
  function entryOf(flowerId: string, unlocked: boolean, firstUnlockedAt: number, seen: boolean): CatalogEntry {
    return { flowerId: flowerId, unlocked: unlocked, firstUnlockedAt: firstUnlockedAt, seen: seen };
  }

  it('旧 id 合并到新 id，保留解锁状态与最早时间', () => {
    const stored: CatalogEntry[] = [
      entryOf('rose', true, 200, false),
      entryOf('camellia', true, 100, true),
      entryOf('moonflower', false, 0, false)
    ];
    const out: CatalogEntry[] = canonicalizeCatalog(stored);
    expect(out.length).toBe(2);
    expect(out[0]).toEqual(entryOf('camellia', true, 100, true));
    expect(out[1]).toEqual(entryOf('sakura', false, 0, false));
    expect(stored[0].flowerId).toBe('rose');
  });

  it('未知 id 原样保留且不修改入参', () => {
    const stored: CatalogEntry[] = [entryOf('mystery', true, 5, true)];
    const out: CatalogEntry[] = canonicalizeCatalog(stored);
    expect(out).toEqual(stored);
    expect(out[0]).not.toBe(stored[0]);
  });
});
