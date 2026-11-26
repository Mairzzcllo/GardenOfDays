import { describe, expect, it } from 'vitest';
import {
  FlowerVisualCatalog,
  PLACEHOLDER_FLOWER_ID
} from '../../entry/src/main/ets/three/FlowerVisualCatalog';
import { MOOD_COLOR_IDS } from '../../entry/src/main/ets/data/Dto';
import { FLOWER_DEFS, FLOWER_IDS } from '../../entry/src/main/ets/data/FlowerDefs';

const LOD_FILES: string[] = [
  'models/flower_daisy_c0_lod0.glb',
  'models/flower_daisy_c0_lod1.glb',
  'models/flower_daisy_c0_lod2.glb'
];

const C1_LOD_FILES: string[] = [
  'models/flower_daisy_c1_lod0.glb',
  'models/flower_daisy_c1_lod1.glb',
  'models/flower_daisy_c1_lod2.glb'
];

const WITHERED_LOD_FILES: string[] = [
  'models/flower_daisy_withered_lod0.glb',
  'models/flower_daisy_withered_lod1.glb',
  'models/flower_daisy_withered_lod2.glb'
];

describe('FlowerVisualCatalog', () => {
  it('resolve 占位品种返回入口与三档 LOD', () => {
    const visual = FlowerVisualCatalog.resolve(PLACEHOLDER_FLOWER_ID, 'amber');
    expect(visual.flowerId).toBe(PLACEHOLDER_FLOWER_ID);
    expect(visual.colorId).toBe('amber');
    expect(visual.glbKey).toBe(LOD_FILES[0]);
    expect(visual.lodKeys).toEqual(LOD_FILES);
    expect(visual.materialKey).toBe('mat_daisy_c0');
    expect(visual.glowKey).toBe('glow_placeholder');
  });

  it('颜色映射到对应变体资产', () => {
    const visual = FlowerVisualCatalog.resolve(PLACEHOLDER_FLOWER_ID, 'violet');
    expect(visual.lodKeys).toEqual(C1_LOD_FILES);
    expect(visual.materialKey).toBe('mat_daisy_c1');
  });

  it('枯萎使用独立资产与材质', () => {
    const visual = FlowerVisualCatalog.resolveFor(PLACEHOLDER_FLOWER_ID, 'amber', 'withered');
    expect(visual.lodKeys).toEqual(WITHERED_LOD_FILES);
    expect(visual.glbKey).toBe(WITHERED_LOD_FILES[0]);
    expect(visual.materialKey).toBe('mat_daisy_withered');
  });

  it('未知 flowerId 回落到占位且不抛错', () => {
    const visual = FlowerVisualCatalog.resolve('flower_unknown', 'amber');
    expect(visual.flowerId).toBe(PLACEHOLDER_FLOWER_ID);
    expect(visual.materialKey).toBe('mat_daisy_c0');
  });

  it('variantOf 对 12 色确定且落在 0..2', () => {
    const expected: number[] = [0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2];
    expect(MOOD_COLOR_IDS).toHaveLength(12);
    for (let i: number = 0; i < MOOD_COLOR_IDS.length; i++) {
      const colorId: string = MOOD_COLOR_IDS[i];
      const first: number = FlowerVisualCatalog.variantOf(colorId);
      const second: number = FlowerVisualCatalog.variantOf(colorId);
      expect(first).toBe(expected[i]);
      expect(first).toBe(second);
      expect(first).toBeGreaterThanOrEqual(0);
      expect(first).toBeLessThanOrEqual(2);
    }
    expect(FlowerVisualCatalog.variantOf('not-a-color')).toBe(0);
  });

  it('lodFiles 三档按 lod0 → lod2 顺序', () => {
    const entry = FlowerVisualCatalog.entry(PLACEHOLDER_FLOWER_ID);
    expect(entry.lodFiles).toEqual(LOD_FILES);
  });

  it('animKeys 使用 grow/idle/withered', () => {
    const entry = FlowerVisualCatalog.entry(PLACEHOLDER_FLOWER_ID);
    expect(entry.animKeys.grow).toBe('grow');
    expect(entry.animKeys.idle).toBe('idle');
    expect(entry.animKeys.withered).toBe('withered');
    expect(entry.name).toBe('光之花');
    expect(entry.meaning).toBe('把今天种成花');
    expect(entry.rarity).toBe('common');
  });

  it('ids 返回 12 个内容品种且顺序与 FLOWER_IDS 一致', () => {
    const ids: string[] = FlowerVisualCatalog.ids();
    expect(ids).toEqual(FLOWER_IDS);
    expect(ids).toHaveLength(12);
    expect(ids).not.toContain(PLACEHOLDER_FLOWER_ID);
  });

  it('12 个品种名称/花语/稀有度来自 FlowerDefs，资源复用占位资产', () => {
    for (const def of FLOWER_DEFS) {
      const entry = FlowerVisualCatalog.entry(def.id);
      expect(entry.flowerId).toBe(def.id);
      expect(entry.name).toBe(def.name);
      expect(entry.meaning).toBe(def.meaning);
      expect(entry.rarity).toBe(def.rarity);
      expect(entry.lodFiles).toEqual(LOD_FILES);
      expect(entry.materialKey).toBe('mat_daisy_c0');
      expect(entry.glowKey).toBe('glow_placeholder');
      expect(entry.animKeys).toEqual({ grow: 'grow', idle: 'idle', withered: 'withered' });
    }
  });

  it('已注册品种按 colorId 选变体，withered 仍用枯萎资产', () => {
    const violet = FlowerVisualCatalog.resolveFor('rose', 'violet', 'bloomed');
    expect(violet.flowerId).toBe('rose');
    expect(violet.lodKeys).toEqual(C1_LOD_FILES);
    expect(violet.materialKey).toBe('mat_daisy_c1');

    const withered = FlowerVisualCatalog.resolveFor('rose', 'violet', 'withered');
    expect(withered.flowerId).toBe('rose');
    expect(withered.lodKeys).toEqual(WITHERED_LOD_FILES);
    expect(withered.materialKey).toBe('mat_daisy_withered');
  });

  it('未知品种回落占位名称与花语', () => {
    const entry = FlowerVisualCatalog.entry('flower_unknown');
    expect(entry.flowerId).toBe(PLACEHOLDER_FLOWER_ID);
    expect(entry.name).toBe('光之花');
    expect(entry.meaning).toBe('把今天种成花');
    expect(entry.rarity).toBe('common');
  });
});
