import { describe, expect, it } from 'vitest';
import {
  DAY_SPACING_X,
  WEEK_SPACING_Z,
  chunkOfDay,
  buildLayout,
  hashOffset,
  visibleChunkIndices
} from '../../entry/src/main/ets/three/pure/layout';

describe('pure/layout', () => {
  it('365 天窗口首末与块标签', () => {
    const layout = buildLayout('2026-11-16', 365);
    expect(layout.cells).toHaveLength(365);
    expect(layout.cells[0].dayKey).toBe('2025-11-17');
    expect(layout.cells[364].dayKey).toBe('2026-11-16');
    expect(layout.chunkLabels[0]).toBe('2025-11');
    expect(layout.chunkLabels[layout.chunkLabels.length - 1]).toBe('2026-11');
    expect(layout.chunkLabels).toHaveLength(13);
    for (let i = 1; i < layout.chunkLabels.length; i++) {
      expect(layout.chunkLabels[i] > layout.chunkLabels[i - 1]).toBe(true);
    }
  });

  it('块索引与 monthLabel 对应，chunkOfDay 可反查', () => {
    const layout = buildLayout('2026-11-16', 365);
    const cell = layout.cells[100];
    expect(cell.monthLabel).toBe(layout.chunkLabels[cell.chunkIndex]);
    expect(chunkOfDay(layout, cell.dayKey)).toBe(cell.chunkIndex);
    expect(chunkOfDay(layout, '1999-01-01')).toBe(-1);
  });

  it('X/Z 网格与周行', () => {
    const layout = buildLayout('2026-11-16', 7);
    const column: number = layout.cells[0].x / DAY_SPACING_X;
    expect(Number.isInteger(column)).toBe(true);
    expect(column).toBeGreaterThanOrEqual(-3);
    expect(column).toBeLessThanOrEqual(3);
    expect(layout.cells[0].z).toBe(-layout.cells[0].weekRow * WEEK_SPACING_Z);
    for (let i = 0; i < layout.cells.length; i++) {
      expect(Math.abs(layout.cells[i].x)).toBeLessThanOrEqual(3 * DAY_SPACING_X);
    }
  });

  it('闰年 02-29 合法', () => {
    const layout = buildLayout('2028-02-29', 1);
    expect(layout.cells).toHaveLength(1);
    expect(layout.cells[0].dayKey).toBe('2028-02-29');
  });

  it('非法参数抛 garden-layout-invalid', () => {
    expect(() => buildLayout('2026-02-30', 365)).toThrowError('garden-layout-invalid');
    expect(() => buildLayout('2026-1-01', 365)).toThrowError('garden-layout-invalid');
    expect(() => buildLayout('2026-11-16', 0)).toThrowError('garden-layout-invalid');
    expect(() => buildLayout('2026-11-16', 1.5)).toThrowError('garden-layout-invalid');
  });

  it('visibleChunkIndices 夹取与半径', () => {
    expect(visibleChunkIndices(13, 0, 1)).toEqual([0, 1]);
    expect(visibleChunkIndices(13, 12, 1)).toEqual([11, 12]);
    expect(visibleChunkIndices(13, 6, 0)).toEqual([6]);
    expect(visibleChunkIndices(13, 99, 2)).toEqual([10, 11, 12]);
    expect(visibleChunkIndices(13, -5, 1)).toEqual([0, 1]);
    expect(visibleChunkIndices(0, 3, 1)).toEqual([]);
  });

  it('hashOffset 确定性且落在约定范围', () => {
    const a = hashOffset('2026-11-16');
    const b = hashOffset('2026-11-16');
    expect(a).toEqual(b);
    expect(Math.abs(a.dx)).toBeLessThanOrEqual(0.03);
    expect(Math.abs(a.dz)).toBeLessThanOrEqual(0.03);
    expect(a.dy).toBeGreaterThanOrEqual(0);
    expect(a.dy).toBeLessThanOrEqual(0.02);
    const c = hashOffset('2026-11-17');
    expect(c.dx === a.dx && c.dz === a.dz && c.dy === a.dy).toBe(false);
  });
});
