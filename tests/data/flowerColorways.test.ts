import { describe, expect, it } from 'vitest';
import {
  FLOWER_COLORWAY_DEFS,
  FLOWER_COLORWAY_IDS,
  ORIGINAL_COLORWAY_ID,
  colorwayFileOf,
  colorwayHexOf,
  colorwayIdFor,
  colorwayNameOf,
  colorwaysOf,
  isPaletteColorway,
  skippedPaletteColorOf
} from '../../entry/src/main/ets/data/FlowerColorways';
import { FLOWER_IDS } from '../../entry/src/main/ets/data/FlowerDefs';

describe('FlowerColorways', () => {
  it('调色板为 9 色且唯一，顺序稳定', () => {
    expect(FLOWER_COLORWAY_IDS).toEqual([
      'amber', 'blue', 'coral', 'violet',
      'peach', 'lilac', 'sky', 'rose', 'sand'
    ]);
    expect(new Set(FLOWER_COLORWAY_IDS).size).toBe(9);
    expect(FLOWER_COLORWAY_DEFS).toHaveLength(9);
  });

  it('每品种 9 个 colorway = Original + 8 调色板色', () => {
    for (const flowerId of FLOWER_IDS) {
      const colorways: string[] = colorwaysOf(flowerId);
      expect(colorways).toHaveLength(9);
      expect(colorways[0]).toBe(ORIGINAL_COLORWAY_ID);
      expect(colorways).toContain(ORIGINAL_COLORWAY_ID);
      const skipped: string = skippedPaletteColorOf(flowerId);
      expect(skipped.length).toBeGreaterThan(0);
      expect(colorways).not.toContain(skipped);
      expect(colorways.filter((id: string) => id !== ORIGINAL_COLORWAY_ID)).toHaveLength(8);
    }
  });

  it('跳过的调色板色与原色最接近，渲染回落 original', () => {
    expect(skippedPaletteColorOf('daisy')).toBe('sand');
    expect(colorwayIdFor('daisy', 'sand')).toBe(ORIGINAL_COLORWAY_ID);
    expect(colorwayIdFor('daisy', 'rose')).toBe('rose');
    expect(colorwayIdFor('camellia', 'rose')).toBe(ORIGINAL_COLORWAY_ID);
    expect(colorwayIdFor('lavender', 'violet')).toBe(ORIGINAL_COLORWAY_ID);
    expect(colorwayIdFor('forget_me_not', 'sky')).toBe(ORIGINAL_COLORWAY_ID);
    expect(colorwayIdFor('forget_me_not', 'blue')).toBe('blue');
  });

  it('未知色 / 空色 / 旧 12 色中的 mint·sage 回落 original', () => {
    expect(colorwayIdFor('daisy', '')).toBe(ORIGINAL_COLORWAY_ID);
    expect(colorwayIdFor('daisy', 'mint')).toBe(ORIGINAL_COLORWAY_ID);
    expect(colorwayIdFor('daisy', 'sage')).toBe(ORIGINAL_COLORWAY_ID);
    expect(colorwayIdFor('daisy', 'not-a-color')).toBe(ORIGINAL_COLORWAY_ID);
    expect(colorwayIdFor('flower_unknown', 'amber')).toBe(ORIGINAL_COLORWAY_ID);
  });

  it('original 是合法目标，不再二次回落', () => {
    expect(colorwayIdFor('daisy', ORIGINAL_COLORWAY_ID)).toBe(ORIGINAL_COLORWAY_ID);
  });

  it('资产路径符合 colors/<Base>/GardenOfDays_<Base>_<colorway>.glb', () => {
    expect(colorwayFileOf('daisy', 'amber'))
      .toBe('models/colors/Daisy/GardenOfDays_Daisy_amber.glb');
    expect(colorwayFileOf('daisy', ORIGINAL_COLORWAY_ID))
      .toBe('models/colors/Daisy/GardenOfDays_Daisy_Original.glb');
    expect(colorwayFileOf('forget_me_not', 'blue'))
      .toBe('models/colors/ForgetMeNot/GardenOfDays_ForgetMeNot_blue.glb');
    expect(colorwayFileOf('sakura', 'peach'))
      .toBe('models/colors/CherryBlossom/GardenOfDays_CherryBlossom_peach.glb');
    expect(colorwayFileOf('flower_unknown', 'amber')).toBe('');
  });

  it('色值与名称：原色按品种，调色板按色号', () => {
    expect(colorwayHexOf('daisy', ORIGINAL_COLORWAY_ID)).toBe('FFF8E9');
    expect(colorwayHexOf('camellia', ORIGINAL_COLORWAY_ID)).toBe('F0B4C3');
    expect(colorwayHexOf('daisy', 'amber')).toBe('FFD36E');
    expect(colorwayHexOf('daisy', 'blue')).toBe('73B6DC');
    expect(colorwayHexOf('daisy', 'sky')).toBe('9ED6EC');
    expect(colorwayNameOf(ORIGINAL_COLORWAY_ID)).toBe('原色');
    expect(colorwayNameOf('amber')).toBe('琥珀');
    expect(colorwayNameOf('sand')).toBe('沙金');
    expect(colorwayNameOf('mint')).toBe('原色');
  });

  it('isPaletteColorway 只认 9 色', () => {
    expect(isPaletteColorway('amber')).toBe(true);
    expect(isPaletteColorway('sand')).toBe(true);
    expect(isPaletteColorway('mint')).toBe(false);
    expect(isPaletteColorway('sage')).toBe(false);
    expect(isPaletteColorway(ORIGINAL_COLORWAY_ID)).toBe(false);
  });
});
