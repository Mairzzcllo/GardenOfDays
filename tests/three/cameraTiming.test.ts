import { describe, expect, it } from 'vitest';
import {
  CAMERA_CLOSEUP_TWEEN_MS,
  CAMERA_TWEEN_STEP_MS,
  cameraTweenStepCount,
  easeOutCubic
} from '../../entry/src/main/ets/three/pure/cameraTiming';

describe('cameraTiming', () => {
  it('easeOutCubic 端点固定为 0/1', () => {
    expect(easeOutCubic(0)).toBe(0);
    expect(easeOutCubic(1)).toBe(1);
    expect(easeOutCubic(-0.5)).toBe(0);
    expect(easeOutCubic(1.5)).toBe(1);
  });

  it('easeOutCubic 非有限值回落 0 且单调递增', () => {
    expect(easeOutCubic(Number.NaN)).toBe(0);
    expect(easeOutCubic(Number.POSITIVE_INFINITY)).toBe(0);
    let previous: number = 0;
    for (let i = 1; i <= 10; i++) {
      const value: number = easeOutCubic(i / 10);
      expect(value).toBeGreaterThanOrEqual(previous);
      previous = value;
    }
  });

  it('easeOutCubic 先快后慢', () => {
    expect(easeOutCubic(0.5)).toBeGreaterThan(0.5);
  });

  it('400ms 过渡按 40ms 采样为 10 步', () => {
    expect(CAMERA_CLOSEUP_TWEEN_MS).toBe(400);
    expect(CAMERA_TWEEN_STEP_MS).toBe(40);
    expect(cameraTweenStepCount(CAMERA_CLOSEUP_TWEEN_MS)).toBe(10);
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
