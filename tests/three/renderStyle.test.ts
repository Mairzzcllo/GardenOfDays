import { describe, expect, it } from 'vitest';
import { GardenRenderStyle, srgbHexToLinear } from '../../entry/src/main/ets/three/pure/renderStyle';

describe('renderStyle', () => {
  it('sRGB 黑/白转线性', () => {
    expect(srgbHexToLinear('#000000')).toEqual({ r: 0, g: 0, b: 0 });
    expect(srgbHexToLinear('#FFFFFF')).toEqual({ r: 1, g: 1, b: 1 });
  });

  it('薄荷绿转线性在合理范围', () => {
    const mint = srgbHexToLinear('#B9DCC6');
    expect(mint.r).toBeCloseTo(0.485, 2);
    expect(mint.g).toBeCloseTo(0.716, 2);
    expect(mint.b).toBeCloseTo(0.565, 2);
  });

  it('非法色值回落黑色', () => {
    expect(srgbHexToLinear('')).toEqual({ r: 0, g: 0, b: 0 });
    expect(srgbHexToLinear('#12')).toEqual({ r: 0, g: 0, b: 0 });
  });

  it('远距 fov 随视高单调递增且被夹紧', () => {
    const near = GardenRenderStyle.orthographicFov(GardenRenderStyle.DISTANCE_MIN);
    const mid = GardenRenderStyle.orthographicFov(10);
    const far = GardenRenderStyle.orthographicFov(GardenRenderStyle.DISTANCE_MAX);
    expect(near).toBeGreaterThanOrEqual(GardenRenderStyle.FOV_MIN);
    expect(near).toBeLessThanOrEqual(mid);
    expect(mid).toBeLessThanOrEqual(far);
    expect(far).toBeLessThan(GardenRenderStyle.CAMERA_FOV);
  });

  it('特写距离在缩放范围内且低于近景 LOD 阈值', () => {
    expect(GardenRenderStyle.DISTANCE_CLOSEUP).toBeGreaterThanOrEqual(GardenRenderStyle.DISTANCE_MIN);
    expect(GardenRenderStyle.DISTANCE_CLOSEUP).toBeLessThan(GardenRenderStyle.DISTANCE_DEFAULT);
    expect(GardenRenderStyle.DISTANCE_CLOSEUP).toBeLessThanOrEqual(GardenRenderStyle.DISTANCE_MAX);
    // 4.2 * (1 - 0.15)：LOD1 回差下界，保证特写花解析到 LOD0。
    expect(GardenRenderStyle.DISTANCE_CLOSEUP).toBeLessThan(4.2 * 0.85);
  });

  it('高质量档开启 Bloom/Vignette/MSAA', () => {
    const quality = GardenRenderStyle.quality(false);
    expect(quality.bloom).toBe(true);
    expect(quality.vignette).toBe(true);
    expect(quality.msaa).toBe(true);
  });

  it('省电档关闭 Bloom/Vignette/MSAA，保留 ACES 曝光', () => {
    const quality = GardenRenderStyle.quality(true);
    expect(quality.bloom).toBe(false);
    expect(quality.vignette).toBe(false);
    expect(quality.msaa).toBe(false);
    const style = GardenRenderStyle.postProcess(true);
    expect(style.exposure).toBe(GardenRenderStyle.EXPOSURE);
    expect(style.bloomEnabled).toBe(false);
    expect(style.vignetteEnabled).toBe(false);
    expect(style.colorFringeIntensity).toBe(0);
  });

  it('Bloom 阈值有序且颜色渐变光不启用色差', () => {
    const style = GardenRenderStyle.postProcess(false);
    expect(style.bloomThresholdSoft).toBeLessThan(style.bloomThresholdHard);
    expect(style.bloomScaleFactor).toBeGreaterThan(0);
    expect(style.bloomScaleFactor).toBeLessThanOrEqual(1);
    expect(style.bloomScatter).toBeGreaterThan(0);
    expect(style.colorFringeIntensity).toBe(0);
  });

  it('天空清屏色为浅蓝绿', () => {
    const sky = GardenRenderStyle.CLEAR_COLOR;
    expect(sky.r).toBeGreaterThan(0.6);
    expect(sky.g).toBeGreaterThan(sky.r);
    expect(sky.b).toBeGreaterThan(sky.r * 0.9);
    expect(sky.g).toBeLessThanOrEqual(1);
  });
});
