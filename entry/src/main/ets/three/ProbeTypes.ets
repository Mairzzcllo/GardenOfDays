import { Node, Position3, Quaternion, Vec3 } from '@kit.ArkGraphics3D';

/**
 * M0-A2 / G2 3D 探针的共享类型与常量。
 * 三角面数来自 GLB 资源元数据（G5 校验），ArkGraphics3D 运行时未暴露三角面接口。
 */

export enum ProbeMode {
  SINGLE = 0,
  GARDEN = 1
}

export const PARTS_PER_FLOWER: number = 13;
export const NODE_BUDGET: number = 400;
export const DAYS_TOTAL: number = 365;

export interface LodAssetInfo {
  lod: number;
  file: string;
  tris: number;
  bytes: number;
}

export const FLOWER_ASSETS: LodAssetInfo[] = [
  { lod: 0, file: 'models/flower_placeholder_lod0.glb', tris: 244, bytes: 57884 },
  { lod: 1, file: 'models/flower_placeholder_lod1.glb', tris: 140, bytes: 55636 },
  { lod: 2, file: 'models/flower_placeholder_lod2.glb', tris: 54, bytes: 54064 }
];

export interface FrameStats {
  p50: number;
  p95: number;
  samples: number;
  method: string;
}

export interface CapabilityEntry {
  name: string;
  ok: boolean;
  note: string;
}

export interface NodeCount {
  visible: number;
  total: number;
  meshes: number;
}

export interface DayFlower {
  dayKey: string;
  x: number;
  z: number;
  monthLabel: string;
  weekRow: number;
}

export interface ChunkInfo {
  index: number;
  label: string;
  centerZ: number;
  minZ: number;
  maxZ: number;
  days: DayFlower[];
}

export interface FlowerSlot {
  index: number;
  dayKey: string;
  node: Node | null;
  nodeLod: number;
  lod: number;
  world: Position3;
  chunkIndex: number;
}

export interface PartPose {
  position: Position3;
  rotation: Quaternion;
  scale: Vec3;
}

export interface NamedPose {
  name: string;
  seed: PartPose;
  grown: PartPose;
}

export interface ProbeSnapshot {
  status: string;
  modeLabel: string;
  lodLabel: string;
  growLabel: string;
  growing: boolean;
  totalDays: number;
  visibleFlowers: number;
  chunkLabel: string;
  nodesVisible: number;
  nodesTotal: number;
  triangles: number;
  frameP50: number;
  frameP95: number;
  frameSamples: number;
  frameMethod: string;
  memoryMb: number;
  memoryMethod: string;
  hitLabel: string;
  pickMethod: string;
  hierarchy: string[];
  capability: string[];
}
