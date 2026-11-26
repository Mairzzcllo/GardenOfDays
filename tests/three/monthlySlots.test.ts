import { describe, expect, it } from 'vitest';
import {
  MONTHLY_GRID_COLUMNS,
  MONTHLY_SLOT_COUNT,
  MONTHLY_SOIL_TOP_Y,
  buildMonthlyLayout,
  dayOfMonth,
  daysInMonth,
  monthlySlot,
  monthlySlots,
  slotIndexForDay,
  yearMonthOf
} from '../../entry/src/main/ets/three/pure/monthlySlots';

describe('pure/monthlySlots', () => {
  it('31 个槽，8 列 × 4 行，第 32 格为空', () => {
    expect(MONTHLY_SLOT_COUNT).toBe(31);
    expect(MONTHLY_GRID_COLUMNS).toBe(8);
    expect(monthlySlots()).toHaveLength(31);
    expect(monthlySlot(32)).toBeNull();
    expect(monthlySlot(0)).toBeNull();
    expect(monthlySlot(-1)).toBeNull();
    expect(monthlySlot(1.5)).toBeNull();
  });

  it('槽中心与 GLB 一致', () => {
    const first = monthlySlot(1);
    expect(first).not.toBeNull();
    expect(first!.x).toBeCloseTo(-3.15, 5);
    expect(first!.z).toBeCloseTo(-1.7, 5);
    expect(first!.y).toBeCloseTo(MONTHLY_SOIL_TOP_Y, 5);
    expect(first!.row).toBe(0);
    expect(first!.col).toBe(0);

    const eighth = monthlySlot(8);
    expect(eighth!.x).toBeCloseTo(3.15, 5);
    expect(eighth!.z).toBeCloseTo(-1.7, 5);

    const ninth = monthlySlot(9);
    expect(ninth!.x).toBeCloseTo(-3.15, 5);
    expect(ninth!.z).toBeCloseTo(-0.8, 5);

    const last = monthlySlot(31);
    expect(last!.x).toBeCloseTo(2.25, 5);
    expect(last!.z).toBeCloseTo(1.0, 5);
    expect(last!.row).toBe(3);
    expect(last!.col).toBe(6);
  });

  it('日期解析与月份天数', () => {
    expect(dayOfMonth('2026-11-25')).toBe(25);
    expect(dayOfMonth('2026-02-29')).toBe(0);
    expect(dayOfMonth('2026-13-01')).toBe(0);
    expect(dayOfMonth('bad')).toBe(0);
    expect(daysInMonth('2026-02-15')).toBe(28);
    expect(daysInMonth('2024-02-15')).toBe(29);
    expect(daysInMonth('2026-01-01')).toBe(31);
    expect(daysInMonth('2026-04-30')).toBe(30);
    expect(yearMonthOf('2026-11-25')).toBe('2026-11');
    expect(yearMonthOf('nope')).toBe('');
  });

  it('几号映射到第几个槽', () => {
    expect(slotIndexForDay('2026-11-01')).toBe(1);
    expect(slotIndexForDay('2026-11-31')).toBe(-1);
    expect(slotIndexForDay('2026-11-30')).toBe(30);
    expect(slotIndexForDay('bad')).toBe(-1);
  });

  it('自然月布局：11 月 30 个 cell，按日号落位', () => {
    const layout = buildMonthlyLayout('2026-11-25');
    expect(layout.cells).toHaveLength(30);
    expect(layout.chunkLabels).toEqual(['2026-11']);
    expect(layout.cells[0].dayKey).toBe('2026-11-01');
    expect(layout.cells[0].x).toBeCloseTo(-3.15, 5);
    expect(layout.cells[0].z).toBeCloseTo(-1.7, 5);
    expect(layout.cells[24].dayKey).toBe('2026-11-25');
    expect(layout.cells[24].x).toBeCloseTo(-3.15, 5);
    expect(layout.cells[24].z).toBeCloseTo(1.0, 5);
    expect(layout.cells[29].dayKey).toBe('2026-11-30');
    expect(layout.cells[29].x).toBeCloseTo(1.35, 5);
    for (const cell of layout.cells) {
      expect(cell.chunkIndex).toBe(0);
      expect(cell.monthLabel).toBe('2026-11');
    }
  });

  it('自然月布局：2 月 28 个 cell', () => {
    const layout = buildMonthlyLayout('2026-02-15');
    expect(layout.cells).toHaveLength(28);
    expect(layout.cells[0].dayKey).toBe('2026-02-01');
    expect(layout.cells[27].dayKey).toBe('2026-02-28');
  });

  it('非法日期抛错', () => {
    expect(() => buildMonthlyLayout('2026-13-01')).toThrow();
    expect(() => buildMonthlyLayout('nope')).toThrow();
  });
});
