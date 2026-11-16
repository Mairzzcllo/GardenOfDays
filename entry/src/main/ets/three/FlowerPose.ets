import { Node, Position3, Quaternion, Vec3 } from '@kit.ArkGraphics3D';
import { NamedPose, PartPose } from './ProbeTypes';
import { ProbeMath } from './ProbeMath';

/**
 * 花朵姿态表。
 *
 * 来源：`flower_placeholder_lod0.glb` 的 `grow` clip（97 帧采样，4.000s）首/末关键帧，
 * 由 GLB accessor 直接读取（见 docs/evidence/M0/g2/）。用途有两个：
 * 1. 克隆花不能播放 clip（Animation 不暴露目标节点），用末帧姿态实例化“已绽放”的静态花；
 * 2. 当系统 Animation API 不可用时，按时间插值首/末帧作为可运行替代（日志明确标注 MANUAL）。
 */

function pos(x: number, y: number, z: number): Position3 {
  const p: Position3 = { x: x, y: y, z: z };
  return p;
}

function scale(x: number, y: number, z: number): Vec3 {
  const s: Vec3 = { x: x, y: y, z: z };
  return s;
}

function quat(x: number, y: number, z: number, w: number): Quaternion {
  const q: Quaternion = { x: x, y: y, z: z, w: w };
  return q;
}

function identity(): Quaternion {
  return quat(0, 0, 0, 1);
}

function part(name: string, seedPos: Position3, seedRot: Quaternion, seedScale: Vec3,
  grownPos: Position3, grownRot: Quaternion, grownScale: Vec3): NamedPose {
  const seed: PartPose = { position: seedPos, rotation: seedRot, scale: seedScale };
  const grown: PartPose = { position: grownPos, rotation: grownRot, scale: grownScale };
  const entry: NamedPose = { name: name, seed: seed, grown: grown };
  return entry;
}

const ONE: Vec3 = { x: 1, y: 1, z: 1 };
export const FLOWER_POSES: NamedPose[] = [
  part('flower', pos(0, 0, 0), identity(), scale(0.02, 0.02, 0.02),
    pos(0, 0, 0), identity(), ONE),
  part('stem', pos(0, 0, 0), identity(), scale(1, 0.1, 1),
    pos(0, 0, 0), identity(), ONE),
  part('leaf_01', pos(0.007763119, 0.009, 0), identity(), scale(0, 0, 0),
    pos(0.007763119, 0.09, 0), quat(0.009896043, 0.14369626, -0.0014370104, 0.98957133), ONE),
  part('leaf_02', pos(0.0105, 0.015, 0), identity(), scale(0, 0, 0),
    pos(0.0105, 0.15, 0), quat(0.0016015762, 0.98704165, -0.009870746, 0.16015223), ONE),
  part('center', pos(0.007, 0.03, 0), identity(), scale(0.2, 0.2, 0.2),
    pos(0.007, 0.3, 0), identity(), ONE),
  part('petal_01', pos(0.007, 0.0302, 0),
    quat(0.60517883, -0.0039795432, 0.0030252659, 0.79607391), scale(0.15, 0.15, 0.15),
    pos(0.007, 0.302, 0), quat(0.2231036, -0.004872899, 0.0011152867, 0.97478193), ONE),
  part('petal_02', pos(0.007, 0.0302, 0),
    quat(0.55375838, 0.32114488, -0.24413575, 0.72843349), scale(0.15, 0.15, 0.15),
    pos(0.007, 0.302, 0), quat(0.21959473, 0.39161676, -0.096812859, 0.88828021), ONE),
  part('petal_03', pos(0.007, 0.0302, 0),
    quat(0.42783642, 0.56304121, -0.42802641, 0.56279129), scale(0.15, 0.15, 0.15),
    pos(0.007, 0.302, 0), quat(0.15464166, 0.6901353, -0.15471035, 0.68982887), ONE),
  part('petal_04', pos(0.007, 0.0302, 0),
    quat(0.23680414, 0.73260957, -0.55693305, 0.31150061), scale(0.15, 0.15, 0.15),
    pos(0.007, 0.302, 0), quat(0.081108563, 0.9002794, -0.19075701, 0.38279259), ONE),
  part('petal_05', pos(0.007, 0.0302, 0),
    quat(0.015425183, 0.79582518, -0.60498971, 0.020290831), scale(0.15, 0.15, 0.15),
    pos(0.007, 0.302, 0), quat(0.0059012338, 0.97251242, -0.23145178, 0.024795756), ONE),
  part('petal_06', pos(0.007, 0.0302, 0),
    quat(0.22245494, -0.74035126, 0.56281823, 0.29262516), scale(0.15, 0.15, 0.15),
    pos(0.007, 0.302, 0), quat(0.087008402, -0.90356255, 0.22013406, 0.35713479), ONE),
  part('petal_07', pos(0.007, 0.0302, 0),
    quat(0.41673353, -0.57727057, 0.43884361, 0.5481863), scale(0.15, 0.15, 0.15),
    pos(0.007, 0.302, 0), quat(0.14539923, -0.70878857, 0.15311345, 0.67307806), ONE),
  part('petal_08', pos(0.007, 0.0302, 0),
    quat(0.5593785, -0.30382404, 0.23096836, 0.73582631), scale(0.15, 0.15, 0.15),
    pos(0.007, 0.302, 0), quat(0.19646044, -0.37292767, 0.081118852, 0.90318769), ONE)
];

export function findPose(name: string): NamedPose | null {
  for (let i = 0; i < FLOWER_POSES.length; i++) {
    if (FLOWER_POSES[i].name === name) {
      return FLOWER_POSES[i];
    }
  }
  return null;
}

/** 按节点名写入末帧姿态：克隆花不播放 clip，直接以“绽放态”呈现。 */
export function applyGrownPose(root: Node): number {
  return applyPose(root, 1);
}

/** 按进度 0..1 插值首/末帧姿态（MANUAL 驱动使用）。 */
export function applyPose(root: Node, t: number): number {
  const clamped: number = ProbeMath.clamp01(t);
  let applied: number = 0;
  const stack: Node[] = [root];
  let guard: number = 0;
  while (stack.length > 0 && guard < 512) {
    guard += 1;
    const node: Node = stack.pop() as Node;
    const pose: NamedPose | null = findPose(node.name);
    if (pose !== null) {
      node.position = ProbeMath.lerpVec(pose.seed.position, pose.grown.position, clamped);
      node.scale = ProbeMath.lerpVec(pose.seed.scale, pose.grown.scale, clamped);
      node.rotation = ProbeMath.slerp(pose.seed.rotation, pose.grown.rotation, clamped);
      applied += 1;
    }
    const childCount: number = node.children.count();
    for (let i = 0; i < childCount; i++) {
      const child: Node | null = node.children.get(i);
      if (child !== null) {
        stack.push(child);
      }
    }
  }
  return applied;
}
