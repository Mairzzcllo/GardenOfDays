import { describe, expect, it } from 'vitest';
import {
  CAMERA_CLOSEUP_TWEEN_MS,
  CAMERA_TWEEN_STEP_MS,
  cameraTweenStepCount,
  easeInOutCubic
} from '../../entry/src/main/ets/three/pure/cameraTiming';

describe('cameraTiming', () => {
  it('easeInOutCubic 端点固定为 0/1', () => {
    expect(easeInOutCubic(0)).toBe(0);
    expect(easeInOutCubic(1)).toBe(1);
    expect(easeInOutCubic(-0.5)).toBe(0);
    expect(easeInOutCubic(1.5)).toBe(1);
  });

  it('easeInOutCubic 非有限值回落 0 且单调递增', () => {
    expect(easeInOutCubic(Number.NaN)).toBe(0);
    expect(easeInOutCubic(Number.POSITIVE_INFINITY)).toBe(0);
    let previous: number = 0;
    for (let i = 1; i <= 20; i++) {
      const value: number = easeInOutCubic(i / 20);
      expect(value).toBeGreaterThanOrEqual(previous);
      previous = value;
    }
  });

  it('easeInOutCubic 中点为 0.5 且起止慢、中段快', () => {
    expect(easeInOutCubic(0.5)).toBeCloseTo(0.5, 6);
    expect(easeInOutCubic(0.25)).toBeLessThan(0.25);
    expect(easeInOutCubic(0.75)).toBeGreaterThan(0.75);
  });

  it('1200ms 过渡按 40ms 采样为 30 步', () => {
    expect(CAMERA_CLOSEUP_TWEEN_MS).toBe(1200);
    expect(CAMERA_TWEEN_STEP_MS).toBe(40);
    expect(cameraTweenStepCount(CAMERA_CLOSEUP_TWEEN_MS)).toBe(30);
  });

  it('非法或非正时长不采样（瞬时聚焦）', () => {
    expect(cameraTweenStepCount(0)).toBe(0);
    expect(cameraTweenStepCount(-100)).toBe(0);
    expect(cameraTweenStepCount(Number.NaN)).toBe(0);
    expect(cameraTweenStepCount(Number.POSITIVE_INFINITY)).toBe(0);
  });

  it('短时长至少采 1 步', () => {
    expect(cameraTweenStepCount(1)).toBe(1);
    expect(cameraTweenStepCount(41)).toBe(2);
  });
});
