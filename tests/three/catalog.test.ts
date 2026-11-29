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

function speciesFiles(flowerId: string): string[] {
  const file: string = `models/flower_${flowerId}.glb`;
  return [file, file, file];
}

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

  it('占位花的颜色仍映射到 3 色雏菊变体', () => {
    const visual = FlowerVisualCatalog.resolve(PLACEHOLDER_FLOWER_ID, 'violet');
    expect(visual.lodKeys).toEqual(C1_LOD_FILES);
    expect(visual.materialKey).toBe('mat_daisy_c1');
  });

  it('九种真实花各自使用独立 GLB', () => {
    for (const def of FLOWER_DEFS) {
      const visual = FlowerVisualCatalog.resolve(def.id, 'amber');
      expect(visual.flowerId).toBe(def.id);
      expect(visual.lodKeys).toEqual(speciesFiles(def.id));
      expect(visual.materialKey).toBe(`mat_${def.id}`);
    }
  });

  it('枯萎使用独立资产与材质', () => {
    const visual = FlowerVisualCatalog.resolveFor('tulip', 'amber', 'withered');
    expect(visual.flowerId).toBe('tulip');
    expect(visual.lodKeys).toEqual(WITHERED_LOD_FILES);
    expect(visual.glbKey).toBe(WITHERED_LOD_FILES[0]);
    expect(visual.materialKey).toBe('mat_daisy_withered');
  });

  it('旧 id 归一到新品种视觉', () => {
    const visual = FlowerVisualCatalog.resolve('morning_glory', 'amber');
    expect(visual.flowerId).toBe('daisy');
    expect(visual.lodKeys).toEqual(speciesFiles('daisy'));

    const entry = FlowerVisualCatalog.entry('rose');
    expect(entry.flowerId).toBe('camellia');
    expect(entry.name).toBe('山茶');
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

  it('animKeys 使用 grow/idle/withered', () => {
    const entry = FlowerVisualCatalog.entry(PLACEHOLDER_FLOWER_ID);
    expect(entry.animKeys.grow).toBe('grow');
    expect(entry.animKeys.idle).toBe('idle');
    expect(entry.animKeys.withered).toBe('withered');
    expect(entry.name).toBe('光之花');
    expect(entry.meaning).toBe('把今天种成花');
    expect(entry.rarity).toBe('common');
  });

  it('ids 返回 9 个内容品种且顺序与 FLOWER_IDS 一致', () => {
    const ids: string[] = FlowerVisualCatalog.ids();
    expect(ids).toEqual(FLOWER_IDS);
    expect(ids).toHaveLength(9);
    expect(ids).not.toContain(PLACEHOLDER_FLOWER_ID);
  });

  it('9 个品种名称/花语/稀有度来自 FlowerDefs', () => {
    for (const def of FLOWER_DEFS) {
      const entry = FlowerVisualCatalog.entry(def.id);
      expect(entry.flowerId).toBe(def.id);
      expect(entry.name).toBe(def.name);
      expect(entry.meaning).toBe(def.meaning);
      expect(entry.rarity).toBe(def.rarity);
      expect(entry.lodFiles).toEqual(speciesFiles(def.id));
      expect(entry.materialKey).toBe(`mat_${def.id}`);
      expect(entry.glowKey).toBe('glow_placeholder');
      expect(entry.animKeys).toEqual({ grow: 'grow', idle: 'idle', withered: 'withered' });
    }
  });

  it('未知品种回落占位名称与花语', () => {
    const entry = FlowerVisualCatalog.entry('flower_unknown');
    expect(entry.flowerId).toBe(PLACEHOLDER_FLOWER_ID);
    expect(entry.name).toBe('光之花');
    expect(entry.meaning).toBe('把今天种成花');
    expect(entry.rarity).toBe('common');
  });
});
