import { Quaternion, Vec2, Vec3 } from '@kit.ArkGraphics3D';
import { ProbeMath } from './ProbeMath';

export interface PickCandidate {
  dayKey: string;
  world: Vec3;
}

export interface ScreenPickResult {
  dayKey: string;
  delta: number;
}

/**
 * 屏幕点选降级方案：自算视图/投影（相机位置 + 旋转 + fov + 宽高比），
 * 不依赖 Scene.raycast。仅在 raycast 不可用或空结果时使用，并在 HUD 标注“降级”。
 */
export class ScreenPick {
  static projectPoint(cameraPos: Vec3, cameraRot: Quaternion, fov: number,
    aspect: number, world: Vec3): Vec2 | null {
    const right: Vec3 = ProbeMath.rotate(cameraRot, ProbeMath.vec(1, 0, 0));
    const up: Vec3 = ProbeMath.rotate(cameraRot, ProbeMath.vec(0, 1, 0));
    const forward: Vec3 = ProbeMath.rotate(cameraRot, ProbeMath.vec(0, 0, -1));
    const delta: Vec3 = ProbeMath.sub(world, cameraPos);
    const depth: number = ProbeMath.dot(delta, forward);
    if (depth <= 0.02) {
      return null;
    }
    const tanHalf: number = Math.tan(fov * 0.5);
    const safeAspect: number = aspect > 0.01 ? aspect : 0.01;
    const ndc: Vec2 = {
      x: ProbeMath.dot(delta, right) / (depth * tanHalf * safeAspect),
      y: ProbeMath.dot(delta, up) / (depth * tanHalf)
    };
    return ndc;
  }

  static nearest(cameraPos: Vec3, cameraRot: Quaternion, fov: number, aspect: number,
    targetX: number, targetY: number, candidates: PickCandidate[], maxDelta: number): ScreenPickResult | null {
    let best: ScreenPickResult | null = null;
    for (let i = 0; i < candidates.length; i++) {
      const projected: Vec2 | null =
        ScreenPick.projectPoint(cameraPos, cameraRot, fov, aspect, candidates[i].world);
      if (projected === null) {
        continue;
      }
      const dx: number = projected.x - targetX;
      const dy: number = projected.y - targetY;
      const delta: number = Math.sqrt(dx * dx + dy * dy);
      if (delta > maxDelta) {
        continue;
      }
      if (best === null || delta < best.delta) {
        const hit: ScreenPickResult = { dayKey: candidates[i].dayKey, delta: delta };
        best = hit;
      }
    }
    return best;
  }
}
