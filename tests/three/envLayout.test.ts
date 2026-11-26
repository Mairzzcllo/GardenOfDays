import { describe, expect, it } from 'vitest';
import { buildLayout } from '../../entry/src/main/ets/three/pure/layout';
import {
  buildEnvChunks,
  decorationOffsets,
  ENV_TILE_DEPTH,
  envLodForDistance,
  envLodForPart,
  envTileScaleZ,
  envVisibleInPowerSave,
  ridgePosition
} from '../../entry/src/main/ets/three/pure/envLayout';

const layout = buildLayout('2026-11-24', 365);

describe('envLayout', () => {
  it('月块数量与 chunkLabels 一致，块深度覆盖首末行', () => {
    const chunks = buildEnvChunks(layout);
    expect(chunks).toHaveLength(layout.chunkLabels.length);
    for (const chunk of chunks) {
      expect(chunk.label).toBe(layout.chunkLabels[chunk.index]);
      expect(chunk.depthZ).toBeGreaterThanOrEqual(0.55);
      expect(chunk.centerZ).toBeCloseTo((chunk.firstZ + chunk.lastZ) / 2, 5);
    }
  });

  it('瓦片 Z 缩放夹取到 0.5..1.15', () => {
    expect(envTileScaleZ(ENV_TILE_DEPTH)).toBeCloseTo(1, 5);
    expect(envTileScaleZ(0)).toBe(1);
    expect(envTileScaleZ(0.2)).toBe(0.5);
    expect(envTileScaleZ(9)).toBe(1.15);
    expect(envTileScaleZ(Number.NaN)).toBe(1);
  });

  it('环境 LOD 使用 4.2 / 6.0 两档', () => {
    expect(envLodForDistance(0)).toBe(0);
    expect(envLodForDistance(4.19)).toBe(0);
    expect(envLodForDistance(4.2)).toBe(1);
    expect(envLodForDistance(5.99)).toBe(1);
    expect(envLodForDistance(6.0)).toBe(2);
    expect(envLodForDistance(Number.NaN)).toBe(0);
  });

  it('装饰偏移确定性，且落在块内 X 边缘', () => {
    const a = decorationOffsets(3, 2.75);
    const b = decorationOffsets(3, 2.75);
    expect(a).toEqual(b);
    expect(a.tufts).toHaveLength(2);
    expect(Math.abs(a.tufts[0].x)).toBeGreaterThan(0.95);
    expect(Math.abs(a.tufts[1].x)).toBeGreaterThan(0.95);
    expect(Math.abs(a.tufts[0].z)).toBeLessThan(2.75);
    expect(Math.abs(a.marker.z)).toBeLessThan(2.75);
    expect(a.marker.x).toBeGreaterThan(1.0);
  });

  it('不同块产生不同偏移', () => {
    const a = decorationOffsets(1, 2.75);
    const b = decorationOffsets(2, 2.75);
    expect(a).not.toEqual(b);
  });

  it('远山在最小 Z 之外 14m', () => {
    expect(ridgePosition(-20)).toEqual({ x: 0, z: -34 });
    expect(ridgePosition(Number.NaN)).toEqual({ x: 0, z: -14 });
  });

  it('省电只保留草地与土床，并统一降 LOD2', () => {
    expect(envVisibleInPowerSave('lawn')).toBe(true);
    expect(envVisibleInPowerSave('bed')).toBe(true);
    expect(envVisibleInPowerSave('tuft')).toBe(false);
    expect(envVisibleInPowerSave('ridge')).toBe(false);
    expect(envLodForPart('lawn', 0, true)).toBe(2);
    expect(envLodForPart('tuft', 1, false)).toBe(1);
    expect(envLodForPart('ridge', 2, false)).toBe(0);
    expect(envLodForPart('bed', 9, false)).toBe(2);
  });
});
