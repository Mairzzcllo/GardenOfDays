import { describe, expect, it } from 'vitest';
import { speciesGrowScale } from '../../entry/src/main/ets/three/pure/growPose';

describe('speciesGrowScale', () => {
  it('从 8% 长到 100%', () => {
    expect(speciesGrowScale(0)).toBeCloseTo(0.08, 5);
    expect(speciesGrowScale(1)).toBeCloseTo(1.0, 5);
  });

  it('中间进度单调递增', () => {
    let previous: number = speciesGrowScale(0);
    for (let i: number = 1; i <= 20; i++) {
      const next: number = speciesGrowScale(i / 20);
      expect(next).toBeGreaterThan(previous);
      previous = next;
    }
    expect(previous).toBeCloseTo(1.0, 5);
  });

  it('进度越界夹到 0..1', () => {
    expect(speciesGrowScale(-1)).toBeCloseTo(0.08, 5);
    expect(speciesGrowScale(2)).toBeCloseTo(1.0, 5);
  });

  it('非有限值按 0 处理', () => {
    expect(speciesGrowScale(Number.NaN)).toBeCloseTo(0.08, 5);
    expect(speciesGrowScale(Number.POSITIVE_INFINITY)).toBeCloseTo(0.08, 5);
  });
});
