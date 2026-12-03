import { describe, expect, it } from 'vitest';
import {
  DEFAULT_MOOD_PALETTE,
  MOOD_ANGRY,
  MOOD_CALM,
  MOOD_COLOR_IDS,
  MOOD_JOY,
  MOOD_SAD,
  MOOD_TIRED,
  MoodOption
} from '../../entry/src/main/ets/data/Dto';
import {
  colorIdForMood,
  isMoodColorId,
  normalizeMoodPalette
} from '../../entry/src/main/ets/domain/mood';

function moodIds(palette: MoodOption[]): string[] {
  return palette.map((item: MoodOption) => item.id);
}

describe('isMoodColorId', () => {
  it('11 种固定色 ID 全部判定为真', () => {
    expect(MOOD_COLOR_IDS.length).toBe(11);
    for (const colorId of MOOD_COLOR_IDS) {
      expect(isMoodColorId(colorId)).toBe(true);
    }
  });

  it('未知色、空串与非字符串判定为假', () => {
    expect(isMoodColorId('black')).toBe(false);
    expect(isMoodColorId('AMBER')).toBe(false);
    expect(isMoodColorId('')).toBe(false);
    expect(isMoodColorId(null as unknown as string)).toBe(false);
    expect(isMoodColorId(undefined as unknown as string)).toBe(false);
  });
});

describe('colorIdForMood', () => {
  it('命中心情返回其 colorId', () => {
    const palette: MoodOption[] = [
      { id: MOOD_JOY, name: '喜悦', colorId: 'mint' },
      { id: MOOD_SAD, name: '难过', colorId: 'sky' }
    ];
    expect(colorIdForMood(palette, MOOD_JOY)).toBe('mint');
    expect(colorIdForMood(palette, MOOD_SAD)).toBe('sky');
  });

  it('未命中返回 null，不回落默认色', () => {
    expect(colorIdForMood(DEFAULT_MOOD_PALETTE, 'excited')).toBeNull();
    expect(colorIdForMood([], MOOD_JOY)).toBeNull();
  });

  it('命中项 colorId 为空时返回 null', () => {
    const palette: MoodOption[] = [{ id: MOOD_JOY, name: '喜悦', colorId: '' }];
    expect(colorIdForMood(palette, MOOD_JOY)).toBeNull();
  });
});

describe('normalizeMoodPalette', () => {
  it('空数组合成固定 5 项并按 joy/calm/sad/angry/tired 排序', () => {
    const out = normalizeMoodPalette([]);
    expect(out.length).toBe(5);
    expect(moodIds(out)).toEqual([MOOD_JOY, MOOD_CALM, MOOD_SAD, MOOD_ANGRY, MOOD_TIRED]);
    expect(out).toEqual(DEFAULT_MOOD_PALETTE);
  });

  it('乱序输入仍按固定顺序输出，缺失项用默认色板补齐', () => {
    const input: MoodOption[] = [
      { id: MOOD_TIRED, name: '累', colorId: 'sage' },
      { id: MOOD_JOY, name: '开心', colorId: 'mint' }
    ];
    const out = normalizeMoodPalette(input);
    expect(moodIds(out)).toEqual([MOOD_JOY, MOOD_CALM, MOOD_SAD, MOOD_ANGRY, MOOD_TIRED]);
    expect(out[0]).toEqual({ id: MOOD_JOY, name: '开心', colorId: 'mint' });
    expect(out[1]).toEqual(DEFAULT_MOOD_PALETTE[1]);
    expect(out[2]).toEqual(DEFAULT_MOOD_PALETTE[2]);
    expect(out[3]).toEqual(DEFAULT_MOOD_PALETTE[3]);
    expect(out[4]).toEqual({ id: MOOD_TIRED, name: '累', colorId: 'sage' });
  });

  it('非法 colorId 回落到该心情的默认色', () => {
    const out = normalizeMoodPalette([{ id: MOOD_CALM, name: '宁静', colorId: 'black' }]);
    expect(out[1]).toEqual({ id: MOOD_CALM, name: '宁静', colorId: 'peach' });
  });

  it('空名字回落到默认名', () => {
    const out = normalizeMoodPalette([
      { id: MOOD_ANGRY, name: '', colorId: 'sand' },
      { id: MOOD_SAD, name: '   ', colorId: 'blue' }
    ]);
    expect(out[3]).toEqual({ id: MOOD_ANGRY, name: '生气', colorId: 'sand' });
    expect(out[2]).toEqual({ id: MOOD_SAD, name: '难过', colorId: 'blue' });
  });

  it('输入为 undefined/null 时回落完整默认色板', () => {
    const fromUndefined = normalizeMoodPalette(undefined as unknown as MoodOption[]);
    const fromNull = normalizeMoodPalette(null as unknown as MoodOption[]);
    expect(fromUndefined).toEqual(DEFAULT_MOOD_PALETTE);
    expect(fromNull).toEqual(DEFAULT_MOOD_PALETTE);
  });

  it('忽略未知心情与坏项，坏项所在位置用默认值', () => {
    const input: MoodOption[] = [
      null as unknown as MoodOption,
      { id: 'excited', name: '兴奋', colorId: 'mint' },
      { id: MOOD_JOY, name: '开心', colorId: 'mint' }
    ];
    const out = normalizeMoodPalette(input);
    expect(out.length).toBe(5);
    expect(moodIds(out)).not.toContain('excited');
    expect(out[0]).toEqual({ id: MOOD_JOY, name: '开心', colorId: 'mint' });
  });

  it('返回全新对象，不与默认色板或入参共享引用', () => {
    const out = normalizeMoodPalette(DEFAULT_MOOD_PALETTE);
    expect(out).not.toBe(DEFAULT_MOOD_PALETTE);
    for (let i: number = 0; i < out.length; i++) {
      expect(out[i]).not.toBe(DEFAULT_MOOD_PALETTE[i]);
      expect(out[i].id).toBe(DEFAULT_MOOD_PALETTE[i].id);
    }

    const input: MoodOption[] = [{ id: MOOD_JOY, name: '开心', colorId: 'mint' }];
    const copied = normalizeMoodPalette(input);
    expect(copied[0]).not.toBe(input[0]);
  });
});
