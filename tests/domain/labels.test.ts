import { describe, expect, it } from 'vitest';
import { modeLabel, stageLabel, statusLabel } from '../../entry/src/main/ets/domain/labels';

describe('labels.modeLabel', () => {
  it('四种模式', () => {
    expect(modeLabel('checkin')).toBe('每日打卡');
    expect(modeLabel('habit')).toBe('自定义习惯');
    expect(modeLabel('task')).toBe('每日任务');
    expect(modeLabel('mood')).toBe('心情记录');
  });
});

describe('labels.statusLabel', () => {
  it('四种状态', () => {
    expect(statusLabel('growing')).toBe('生长中');
    expect(statusLabel('bloomed')).toBe('已绽放');
    expect(statusLabel('withered')).toBe('已枯萎');
    expect(statusLabel('repaired')).toBe('已补救');
  });
});

describe('labels.stageLabel', () => {
  it('0–4 与越界', () => {
    expect(stageLabel(0)).toBe('种子');
    expect(stageLabel(1)).toBe('发芽');
    expect(stageLabel(2)).toBe('长叶');
    expect(stageLabel(3)).toBe('花苞');
    expect(stageLabel(4)).toBe('绽放');
    expect(stageLabel(-1)).toBe('种子');
    expect(stageLabel(9)).toBe('绽放');
  });
});
