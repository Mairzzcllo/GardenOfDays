import { describe, expect, it } from 'vitest';
import {
  FLOWER_DEFS,
  FLOWER_IDS,
  FlowerContentDef,
  flowerContentOf
} from '../../entry/src/main/ets/data/FlowerDefs';

const EXPECTED_ORDER: string[] = [
  'morning_glory',
  'clover',
  'marigold',
  'lotus',
  'sunflower',
  'rose',
  'moonflower',
  'tulip',
  'lavender',
  'bluebell',
  'poppy',
  'camellia'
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
  it('固定 12 条，顺序与 M4 §6 表一致', () => {
    expect(FLOWER_DEFS.length).toBe(12);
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
    expect(new Set(FLOWER_IDS).size).toBe(12);
  });

  it('名称与稀有度来自契约表', () => {
    const rows: { id: string; name: string; rarity: string }[] = [
      { id: 'morning_glory', name: '晨光', rarity: 'common' },
      { id: 'clover', name: '三叶', rarity: 'common' },
      { id: 'marigold', name: '金盏', rarity: 'common' },
      { id: 'lotus', name: '静莲', rarity: 'common' },
      { id: 'sunflower', name: '向日葵', rarity: 'common' },
      { id: 'rose', name: '玫瑰', rarity: 'rare' },
      { id: 'moonflower', name: '月见草', rarity: 'rare' },
      { id: 'tulip', name: '郁金香', rarity: 'common' },
      { id: 'lavender', name: '薰衣草', rarity: 'common' },
      { id: 'bluebell', name: '蓝铃', rarity: 'common' },
      { id: 'poppy', name: '虞美人', rarity: 'rare' },
      { id: 'camellia', name: '山茶', rarity: 'rare' }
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
    const def: FlowerContentDef = flowerContentOf('rose');
    expect(def.id).toBe('rose');
    expect(def.name).toBe('玫瑰');
    expect(def.rarity).toBe('rare');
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
