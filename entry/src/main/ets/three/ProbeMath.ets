import { Quaternion, Vec3 } from '@kit.ArkGraphics3D';

/**
 * 探针自用的最小向量/四元数工具。
 * 不引入任何第三方数学库；只覆盖相机环绕、投影降级与姿态插值。
 */
export class ProbeMath {
  static vec(x: number, y: number, z: number): Vec3 {
    const v: Vec3 = { x: x, y: y, z: z };
    return v;
  }

  static add(a: Vec3, b: Vec3): Vec3 {
    const v: Vec3 = { x: a.x + b.x, y: a.y + b.y, z: a.z + b.z };
    return v;
  }

  static sub(a: Vec3, b: Vec3): Vec3 {
    const v: Vec3 = { x: a.x - b.x, y: a.y - b.y, z: a.z - b.z };
    return v;
  }

  static scale(a: Vec3, s: number): Vec3 {
    const v: Vec3 = { x: a.x * s, y: a.y * s, z: a.z * s };
    return v;
  }

  static dot(a: Vec3, b: Vec3): number {
    return a.x * b.x + a.y * b.y + a.z * b.z;
  }

  static cross(a: Vec3, b: Vec3): Vec3 {
    const v: Vec3 = {
      x: a.y * b.z - a.z * b.y,
      y: a.z * b.x - a.x * b.z,
      z: a.x * b.y - a.y * b.x
    };
    return v;
  }

  static magnitude(a: Vec3): number {
    return Math.sqrt(ProbeMath.dot(a, a));
  }

  static normalize(a: Vec3): Vec3 {
    const len: number = ProbeMath.magnitude(a);
    if (len < 0.000001) {
      return ProbeMath.vec(0, 0, 0);
    }
    return ProbeMath.scale(a, 1 / len);
  }

  static lerpVec(a: Vec3, b: Vec3, t: number): Vec3 {
    const v: Vec3 = {
      x: a.x + (b.x - a.x) * t,
      y: a.y + (b.y - a.y) * t,
      z: a.z + (b.z - a.z) * t
    };
    return v;
  }

  /** v' = 2*(u·v)*u + (w^2-u·u)*v + 2*w*(u×v)，要求 q 为单位四元数。 */
  static rotate(q: Quaternion, v: Vec3): Vec3 {
    const u: Vec3 = ProbeMath.vec(q.x, q.y, q.z);
    const s: number = q.w;
    const term1: Vec3 = ProbeMath.scale(u, 2 * ProbeMath.dot(u, v));
    const term2: Vec3 = ProbeMath.scale(v, s * s - ProbeMath.dot(u, u));
    const term3: Vec3 = ProbeMath.scale(ProbeMath.cross(u, v), 2 * s);
    return ProbeMath.add(ProbeMath.add(term1, term2), term3);
  }

  /** 相机看向 target：局部 -Z 为前向。 */
  static quatFromLookAt(eye: Vec3, target: Vec3): Quaternion {
    const forward: Vec3 = ProbeMath.normalize(ProbeMath.sub(target, eye));
    let upWorld: Vec3 = ProbeMath.vec(0, 1, 0);
    const almostParallel: boolean = Math.abs(ProbeMath.dot(forward, upWorld)) > 0.999;
    if (almostParallel) {
      upWorld = ProbeMath.vec(0, 0, 1);
    }
    const right: Vec3 = ProbeMath.normalize(ProbeMath.cross(forward, upWorld));
    const up: Vec3 = ProbeMath.cross(right, forward);
    const back: Vec3 = ProbeMath.scale(forward, -1);

    // 旋转矩阵列向量：X=right，Y=up，Z=back。
    const m00: number = right.x;
    const m01: number = up.x;
    const m02: number = back.x;
    const m10: number = right.y;
    const m11: number = up.y;
    const m12: number = back.y;
    const m20: number = right.z;
    const m21: number = up.z;
    const m22: number = back.z;

    const trace: number = m00 + m11 + m22;
    const q: Quaternion = { x: 0, y: 0, z: 0, w: 1 };
    if (trace > 0) {
      const s: number = Math.sqrt(trace + 1) * 2;
      q.w = 0.25 * s;
      q.x = (m21 - m12) / s;
      q.y = (m02 - m20) / s;
      q.z = (m10 - m01) / s;
    } else if (m00 > m11 && m00 > m22) {
      const s: number = Math.sqrt(1 + m00 - m11 - m22) * 2;
      q.w = (m21 - m12) / s;
      q.x = 0.25 * s;
      q.y = (m01 + m10) / s;
      q.z = (m02 + m20) / s;
    } else if (m11 > m22) {
      const s: number = Math.sqrt(1 + m11 - m00 - m22) * 2;
      q.w = (m02 - m20) / s;
      q.x = (m01 + m10) / s;
      q.y = 0.25 * s;
      q.z = (m12 + m21) / s;
    } else {
      const s: number = Math.sqrt(1 + m22 - m00 - m11) * 2;
      q.w = (m10 - m01) / s;
      q.x = (m02 + m20) / s;
      q.y = (m12 + m21) / s;
      q.z = 0.25 * s;
    }
    return ProbeMath.normalizeQuat(q);
  }

  static normalizeQuat(q: Quaternion): Quaternion {
    const len: number = Math.sqrt(q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w);
    if (len < 0.000001) {
      const identity: Quaternion = { x: 0, y: 0, z: 0, w: 1 };
      return identity;
    }
    const out: Quaternion = { x: q.x / len, y: q.y / len, z: q.z / len, w: q.w / len };
    return out;
  }

  static slerp(a: Quaternion, b: Quaternion, t: number): Quaternion {
    let bx: number = b.x;
    let by: number = b.y;
    let bz: number = b.z;
    let bw: number = b.w;
    let cosHalf: number = a.x * bx + a.y * by + a.z * bz + a.w * bw;
    if (cosHalf < 0) {
      cosHalf = -cosHalf;
      bx = -bx;
      by = -by;
      bz = -bz;
      bw = -bw;
    }
    if (cosHalf > 0.9995) {
      const q: Quaternion = {
        x: a.x + (bx - a.x) * t,
        y: a.y + (by - a.y) * t,
        z: a.z + (bz - a.z) * t,
        w: a.w + (bw - a.w) * t
      };
      return ProbeMath.normalizeQuat(q);
    }
    const halfAngle: number = Math.acos(cosHalf);
    const sinHalf: number = Math.sin(halfAngle);
    const w1: number = Math.sin((1 - t) * halfAngle) / sinHalf;
    const w2: number = Math.sin(t * halfAngle) / sinHalf;
    const q: Quaternion = {
      x: a.x * w1 + bx * w2,
      y: a.y * w1 + by * w2,
      z: a.z * w1 + bz * w2,
      w: a.w * w1 + bw * w2
    };
    return ProbeMath.normalizeQuat(q);
  }

  static clamp01(t: number): number {
    if (t < 0) {
      return 0;
    }
    if (t > 1) {
      return 1;
    }
    return t;
  }
}
