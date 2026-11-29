/**
 * Mint Sunshine 纯逻辑渲染风格：色板→线性色、相机与光照常量、后处理门禁。
 * 不 import @kit.*；由 Vitest 覆盖。
 */

export interface LinearColor {
  r: number;
  g: number;
  b: number;
}

export interface PostProcessStyle {
  exposure: number;
  bloomEnabled: boolean;
  bloomThresholdSoft: number;
  bloomThresholdHard: number;
  bloomScaleFactor: number;
  bloomScatter: number;
  vignetteEnabled: boolean;
  vignetteRoundness: number;
  vignetteIntensity: number;
  colorFringeIntensity: number;
}

export interface QualityStyle {
  bloom: boolean;
  vignette: boolean;
  msaa: boolean;
}

function clamp01(value: number): number {
  if (!Number.isFinite(value)) {
    return 0;
  }
  if (value <= 0) {
    return 0;
  }
  if (value >= 1) {
    return 1;
  }
  return value;
}

function srgbToLinear(value: number): number {
  const v: number = clamp01(value);
  if (v <= 0.04045) {
    return v / 12.92;
  }
  return Math.pow((v + 0.055) / 1.055, 2.4);
}

function parseChannel(hex: string, start: number): number {
  const value: number = parseInt(hex.substring(start, start + 2), 16);
  if (!Number.isFinite(value)) {
    return 0;
  }
  return clamp01(value / 255);
}

/** #RRGGBB / #AARRGGBB → 线性 RGB（alpha 忽略）。 */
export function srgbHexToLinear(hex: string): LinearColor {
  if (typeof hex !== 'string' || hex.length < 7 || hex.charAt(0) !== '#') {
    return { r: 0, g: 0, b: 0 };
  }
  const offset: number = hex.length >= 9 ? 3 : 1;
  return {
    r: srgbToLinear(parseChannel(hex, offset)),
    g: srgbToLinear(parseChannel(hex, offset + 2)),
    b: srgbToLinear(parseChannel(hex, offset + 4))
  };
}

export class GardenRenderStyle {
  /** 左前上方 45°/45° 等距方向（-X 左、+Z 前、Y 上）。 */
  static readonly ISO_DIR_X: number = -0.5;
  static readonly ISO_DIR_Y: number = 0.7071;
  static readonly ISO_DIR_Z: number = 0.5;
  /** Camera 无正交开关：长焦远距近似正交。 */
  static readonly TELEPHOTO_DISTANCE: number = 480;
  static readonly CAMERA_FOV: number = 1.05;
  static readonly CAMERA_NEAR: number = 400;
  static readonly CAMERA_FAR: number = 580;
  static readonly DISTANCE_DEFAULT: number = 18;
  /** 种花特写视高距离：低于 LOD_NEAR_DISTANCE*0.85（≈3.57），花朵解析到 LOD0。 */
  static readonly DISTANCE_CLOSEUP: number = 3.2;
  static readonly DISTANCE_MIN: number = 2.5;
  static readonly DISTANCE_MAX: number = 30;
  static readonly FOV_MIN: number = 0.002;
  /** 真实花在月岛槽位中的整体缩放；GLB 原株约 0.34m，放大后更接近槽位尺度。 */
  static readonly FLOWER_SCALE: number = 1.6;

  static readonly CLEAR_COLOR: LinearColor = srgbHexToLinear('#D9E9E7');
  static readonly KEY_LIGHT_COLOR: LinearColor = srgbHexToLinear('#FFE9C8');
  static readonly FILL_LIGHT_COLOR: LinearColor = srgbHexToLinear('#DFF3E6');
  static readonly RIM_LIGHT_COLOR: LinearColor = srgbHexToLinear('#FBE9B9');
  static readonly KEY_LIGHT_INTENSITY: number = 2.2;
  static readonly FILL_LIGHT_INTENSITY: number = 0.7;
  static readonly RIM_LIGHT_INTENSITY: number = 0.35;

  static readonly INDIRECT_DIFFUSE: LinearColor = { r: 0.66, g: 0.72, b: 0.66 };
  static readonly INDIRECT_SPECULAR: LinearColor = { r: 0.22, g: 0.25, b: 0.22 };

  static readonly EXPOSURE: number = 1.0;
  static readonly BLOOM_THRESHOLD_SOFT: number = 0.9;
  static readonly BLOOM_THRESHOLD_HARD: number = 1.0;
  static readonly BLOOM_SCALE_FACTOR: number = 0.35;
  static readonly BLOOM_SCATTER: number = 0.4;
  static readonly VIGNETTE_ROUNDNESS: number = 0.75;
  static readonly VIGNETTE_INTENSITY: number = 0.0;

  /** 长焦远距近似正交：保持原透视视高，距离越远 fov 越窄。 */
  static orthographicFov(distance: number): number {
    const safeDistance: number = Number.isFinite(distance) && distance > 0 ?
      distance : GardenRenderStyle.DISTANCE_DEFAULT;
    const viewHeight: number =
      2 * safeDistance * Math.tan(GardenRenderStyle.CAMERA_FOV * 0.5);
    const fov: number =
      2 * Math.atan(viewHeight / (2 * GardenRenderStyle.TELEPHOTO_DISTANCE));
    if (!Number.isFinite(fov)) {
      return GardenRenderStyle.CAMERA_FOV;
    }
    if (fov < GardenRenderStyle.FOV_MIN) {
      return GardenRenderStyle.FOV_MIN;
    }
    if (fov > GardenRenderStyle.CAMERA_FOV) {
      return GardenRenderStyle.CAMERA_FOV;
    }
    return fov;
  }

  static quality(powerSave: boolean): QualityStyle {
    return {
      bloom: !powerSave,
      vignette: !powerSave,
      msaa: !powerSave
    };
  }

  static postProcess(powerSave: boolean): PostProcessStyle {
    const quality: QualityStyle = GardenRenderStyle.quality(powerSave);
    return {
      exposure: GardenRenderStyle.EXPOSURE,
      bloomEnabled: quality.bloom,
      bloomThresholdSoft: GardenRenderStyle.BLOOM_THRESHOLD_SOFT,
      bloomThresholdHard: GardenRenderStyle.BLOOM_THRESHOLD_HARD,
      bloomScaleFactor: GardenRenderStyle.BLOOM_SCALE_FACTOR,
      bloomScatter: GardenRenderStyle.BLOOM_SCATTER,
      vignetteEnabled: quality.vignette,
      vignetteRoundness: GardenRenderStyle.VIGNETTE_ROUNDNESS,
      vignetteIntensity: GardenRenderStyle.VIGNETTE_INTENSITY,
      colorFringeIntensity: 0
    };
  }
}
