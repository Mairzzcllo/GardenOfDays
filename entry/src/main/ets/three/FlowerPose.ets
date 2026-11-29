import { Node, Position3, Quaternion, Vec3 } from '@kit.ArkGraphics3D';
import { NamedPose, PartPose } from './ProbeTypes';
import { ProbeMath } from './ProbeMath';
import { speciesGrowScale } from './pure/growPose';
import { GardenRenderStyle } from './pure/renderStyle';

/**
 * 花朵姿态表。
 *
 * 来源：`flower_daisy_c0_lod0.glb` 的 `grow` clip 首/末关键帧（M5 场景资产，270 tris），
 * 由 GLB accessor 直接读取。用途有两个：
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
  part('leaf_01', pos(0.0073963767, 0.0091200015, -0), identity(), scale(0, 0, 0),
    pos(0.0073963776, 0.091200002, -0), quat(0.048794471, 0.21616916, -0.01081747, 0.9750759), ONE),
  part('leaf_02', pos(0.010478212, 0.014440001, -0), identity(), scale(0, 0, 0),
    pos(0.010478213, 0.14440002, -0), quat(0.0065235905, 0.99020582, -0.049551591, 0.13036311), ONE),
  part('center', pos(0.0080000013, 0.037999999, -0), identity(), scale(0.2, 0.2, 0.2),
    pos(0.0080000013, 0.38, -0), identity(), ONE),
  part('petal_01', pos(0.0080000004, 0.038199998, -0), quat(0.60518652, 0, -0, 0.79608375), scale(0.15000002, 0.15000001, 0.15000001),
    pos(0.0080000013, 0.38200003, -0), quat(0.099833399, 0, -0, 0.99500418), ONE),
  part('petal_02', pos(0.0080000004, 0.038199998, -0), quat(0.53434795, 0.37373871, -0.28411782, 0.70290029), scale(0.15000001, 0.15000001, 0.15000002),
    pos(0.0080000013, 0.38200003, -0), quat(0.10337988, 0.46624246, -0.054968048, 0.87687463), ONE),
  part('petal_03', pos(0.0080000004, 0.038199998, -0), quat(0.42793137, 0.56291628, -0.42793143, 0.56291622), scale(0.15000001, 0.15000001, 0.15000001),
    pos(0.0080000013, 0.38200003, -0), quat(0.067445822, 0.70388287, -0.06744583, 0.70388287), ONE),
  part('petal_04', pos(0.0080000004, 0.038199998, -0), quat(0.17693934, 0.76129878, -0.57874262, 0.23275232), scale(0.15000001, 0.15000001, 0.15000002),
    pos(0.0080000013, 0.38200003, -0), quat(0.024471577, 0.95294911, -0.080042899, 0.29134569), ONE),
  part('petal_05', pos(0.0080000004, 0.038199998, -0), quat(2.7297201e-08, -0.79608381, 0.6051864, 3.5253201e-08), scale(0.15000002, 0.15000001, 0.15000001),
    pos(0.0080000013, 0.38200003, -0), quat(3.7473868e-09, -0.99410373, 0.10843337, 4.353279e-08), ONE),
  part('petal_06', pos(0.0080000004, 0.038199998, -0), quat(0.28411782, -0.70290035, 0.53434777, 0.37373877), scale(0.15000001, 0.15000002, 0.15000002),
    pos(0.0080000013, 0.38200003, -0), quat(0.053391572, -0.87721902, 0.10041493, 0.46642569), ONE),
  part('petal_07', pos(0.0080000004, 0.038199998, -0), quat(0.4279314, -0.56291628, 0.4279314, 0.56291628), scale(0.15000001, 0.15000002, 0.15000002),
    pos(0.0080000013, 0.38200003, -0), quat(0.06197058, -0.70438606, 0.06197058, 0.704386), ONE),
  part('petal_08', pos(0.0080000004, 0.038199998, -0), quat(0.57874268, -0.23275231, 0.17693931, 0.76129878), scale(0.15000001, 0.15000001, 0.15000002),
    pos(0.0080000013, 0.38200003, -0), quat(0.085172735, -0.2912097, 0.026039911, 0.95250434), ONE),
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
  // 九种真实花没有 stem/petal_* 命名，退化为整株根节点缩放；旧雏菊已命中姿态表，不受影响。
  if (applied === 0) {
    const grownScale: number = speciesGrowScale(clamped) * GardenRenderStyle.FLOWER_SCALE;
    root.scale = scale(grownScale, grownScale, grownScale);
    applied += 1;
  }
  return applied;
}
