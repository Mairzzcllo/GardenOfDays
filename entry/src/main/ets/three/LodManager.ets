import { FLOWER_ASSETS, LodAssetInfo } from './ProbeTypes';

/** 距离分档（米）。带 15% 回差，避免在边界抖动导致反复重建节点。
 *  分档按探针花园的实际尺度（月块约 2.2m、相机约 3.4m 外）标定，三档都能落到真实花朵上。 */
export const LOD_NEAR_DISTANCE: number = 4.2;
export const LOD_MID_DISTANCE: number = 6.0;
export const LOD_HYSTERESIS: number = 0.15;

export class LodManager {
  static resolveLod(distance: number): number {
    if (distance < LOD_NEAR_DISTANCE) {
      return 0;
    }
    if (distance < LOD_MID_DISTANCE) {
      return 1;
    }
    return 2;
  }

  static resolveWithHysteresis(current: number, distance: number): number {
    if (current === 0) {
      return distance < LOD_NEAR_DISTANCE * (1 + LOD_HYSTERESIS) ? 0 :
        (distance < LOD_MID_DISTANCE ? 1 : 2);
    }
    if (current === 1) {
      if (distance < LOD_NEAR_DISTANCE * (1 - LOD_HYSTERESIS)) {
        return 0;
      }
      return distance < LOD_MID_DISTANCE * (1 + LOD_HYSTERESIS) ? 1 : 2;
    }
    if (distance < LOD_NEAR_DISTANCE * (1 - LOD_HYSTERESIS)) {
      return 0;
    }
    if (distance < LOD_MID_DISTANCE * (1 - LOD_HYSTERESIS)) {
      return 1;
    }
    return 2;
  }

  static triForLod(lod: number): number {
    for (let i = 0; i < FLOWER_ASSETS.length; i++) {
      if (FLOWER_ASSETS[i].lod === lod) {
        return FLOWER_ASSETS[i].tris;
      }
    }
    return 0;
  }

  static assetForLod(lod: number): LodAssetInfo {
    for (let i = 0; i < FLOWER_ASSETS.length; i++) {
      if (FLOWER_ASSETS[i].lod === lod) {
        return FLOWER_ASSETS[i];
      }
    }
    return FLOWER_ASSETS[0];
  }

  static labelOf(lod: number): string {
    return `LOD${lod}（${LodManager.triForLod(lod)} 三角面/朵）`;
  }
}
