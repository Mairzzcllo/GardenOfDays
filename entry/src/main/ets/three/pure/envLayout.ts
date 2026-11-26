/**
 * 花园环境布局纯逻辑：月块瓦片尺寸、装饰偏移、环境 LOD、省电可见性。
 * 不 import @kit.*，由 Vitest 直接覆盖（docs/渲染与美术管线.md §12）。
 */

import { GardenCell, GardenLayout } from './layout';

export type GardenEnvPart = 'lawn' | 'bed' | 'tuft' | 'stone' | 'marker' | 'ridge';

export const ENV_PARTS: GardenEnvPart[] = ['lawn', 'bed', 'tuft', 'stone', 'marker'];
export const ENV_TILE_DEPTH: number = 2.75;
export const ENV_TILE_WIDTH: number = 2.30;
export const BED_TILE_WIDTH: number = 1.84;
export const ENV_TILE_MIN_SCALE: number = 0.5;
export const ENV_TILE_MAX_SCALE: number = 1.15;
export const ENV_NEAR_DISTANCE: number = 4.2;
export const ENV_MID_DISTANCE: number = 6.0;
export const RIDGE_BACK_OFFSET: number = 14.0;

export interface EnvChunk {
  index: number;
  label: string;
  centerZ: number;
  depthZ: number;
  firstZ: number;
  lastZ: number;
}

export interface EnvPoint {
  x: number;
  z: number;
}

export interface EnvOffsets {
  tufts: EnvPoint[];
  stone: EnvPoint;
  marker: EnvPoint;
}

const FNV_OFFSET_BASIS: number = 0x811c9dc5;
const FNV_PRIME: number = 0x01000193;
const HASH_MAX: number = 0xffffffff;

function fnv1a(text: string): number {
  let hash: number = FNV_OFFSET_BASIS;
  for (let i = 0; i < text.length; i++) {
    hash ^= text.charCodeAt(i);
    hash = Math.imul(hash, FNV_PRIME) >>> 0;
  }
  return hash >>> 0;
}

function jitter(seed: string, span: number): number {
  return (fnv1a(seed) / HASH_MAX * 2 - 1) * span;
}

function clamp(value: number, min: number, max: number): number {
  if (value < min) {
    return min;
  }
  if (value > max) {
    return max;
  }
  return value;
}

/** 按 cells 的 monthLabel 分组（顺序与 layout.chunkLabels 一致）。 */
export function buildEnvChunks(layout: GardenLayout): EnvChunk[] {
  const chunks: EnvChunk[] = [];
  for (let i = 0; i < layout.cells.length; i++) {
    const cell: GardenCell = layout.cells[i];
    const last: EnvChunk | undefined = chunks.length > 0 ? chunks[chunks.length - 1] : undefined;
    if (last === undefined || last.label !== cell.monthLabel) {
      chunks.push({
        index: chunks.length,
        label: cell.monthLabel,
        centerZ: cell.z,
        depthZ: 0,
        firstZ: cell.z,
        lastZ: cell.z
      });
      continue;
    }
    last.firstZ = Math.min(last.firstZ, cell.z);
    last.lastZ = Math.max(last.lastZ, cell.z);
  }
  for (let i = 0; i < chunks.length; i++) {
    const chunk: EnvChunk = chunks[i];
    chunk.centerZ = (chunk.firstZ + chunk.lastZ) * 0.5;
    chunk.depthZ = Math.max(0.55, chunk.lastZ - chunk.firstZ + 0.55);
  }
  return chunks;
}

/** 瓦片默认深度 ENV_TILE_DEPTH，运行时按块深度缩放 Z。 */
export function envTileScaleZ(depthZ: number): number {
  if (!Number.isFinite(depthZ) || depthZ <= 0) {
    return 1;
  }
  return clamp(depthZ / ENV_TILE_DEPTH, ENV_TILE_MIN_SCALE, ENV_TILE_MAX_SCALE);
}

/** 环境 LOD：与 LodManager 同为 4.2 / 6.0 两档，不做每帧回差。 */
export function envLodForDistance(distance: number): number {
  if (!Number.isFinite(distance) || distance < ENV_NEAR_DISTANCE) {
    return 0;
  }
  if (distance < ENV_MID_DISTANCE) {
    return 1;
  }
  return 2;
}

/** 草簇 / 石头 / 木牌：确定性偏移（只用于视觉，不参与命中映射）。 */
export function decorationOffsets(chunkIndex: number, depthZ: number): EnvOffsets {
  const depth: number = Number.isFinite(depthZ) && depthZ > 0 ? depthZ : ENV_TILE_DEPTH;
  const half: number = depth * 0.5;
  const key: string = `chunk-${chunkIndex}`;
  const tuftZ: number = clamp(jitter(key + '#tz', half * 0.55), -half + 0.45, half - 0.45);
  return {
    tufts: [
      { x: -1.04 + jitter(key + '#t0', 0.04), z: tuftZ },
      { x: 1.04 + jitter(key + '#t1', 0.04), z: -tuftZ * 0.75 }
    ],
    stone: {
      x: 1.02 + jitter(key + '#sx', 0.05),
      z: clamp(-half + 0.55 + jitter(key + '#sz', 0.18), -half + 0.35, half - 0.35)
    },
    marker: {
      x: 1.10 + jitter(key + '#mx', 0.02),
      z: clamp(-half + 0.28 + jitter(key + '#mz', 0.12), -half + 0.20, half - 0.20)
    }
  };
}

/** 远山固定在最远月块外侧（Z 更负）。 */
export function ridgePosition(minZ: number): EnvPoint {
  const base: number = Number.isFinite(minZ) ? minZ : 0;
  return { x: 0, z: base - RIDGE_BACK_OFFSET };
}

/** 省电：隐藏装饰与远山，保留草地/土床的 LOD2。 */
export function envVisibleInPowerSave(part: GardenEnvPart): boolean {
  return part === 'lawn' || part === 'bed';
}

/** 省电时草地/土床降到最低档。 */
export function envLodForPart(part: GardenEnvPart, lod: number, powerSave: boolean): number {
  if (powerSave) {
    return 2;
  }
  if (part === 'ridge') {
    return 0;
  }
  return clamp(Math.floor(lod), 0, 2);
}
