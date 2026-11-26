/**
 * 月度花园纯逻辑：对应 `models/monthly_garden.glb` 的 31 个固定种植槽。
 * 不 import @kit.*，由 Vitest 直接覆盖。
 *
 * 坐标与 GLB 一致（Y 向上，Blender 导出后的 glTF 坐标）：
 * - 槽中心 X 从 -3.15 到 3.15，步长 0.9（8 列）；
 * - 槽中心 Z 从 -1.7（后排）到 1.0（前排），步长 0.9（4 行）；
 * - 第 4 行第 8 列（网格索引 32）为空，因此只有 31 个槽；
 * - 槽土壤顶面 Y = 0.082，花朵根部放在该高度。
 */
import { GardenCell, GardenLayout } from './layout';

export const MONTHLY_SLOT_COUNT: number = 31;
export const MONTHLY_GRID_COLUMNS: number = 8;
export const MONTHLY_GRID_ROWS: number = 4;
export const MONTHLY_SLOT_PITCH: number = 0.9;
export const MONTHLY_SLOT_ORIGIN_X: number = -3.15;
export const MONTHLY_SLOT_ORIGIN_Z: number = -1.7;
export const MONTHLY_SOIL_TOP_Y: number = 0.082;

/** 种植网格中心（供相机初始聚焦）。 */
export const MONTHLY_CENTER_X: number = 0;
export const MONTHLY_CENTER_Z: number =
  MONTHLY_SLOT_ORIGIN_Z + ((MONTHLY_GRID_ROWS - 1) * MONTHLY_SLOT_PITCH) * 0.5;

const INVALID_LAYOUT: string = 'garden-layout-invalid';

export interface MonthlySlot {
  /** 1..31；同时作为“几号”映射。 */
  index: number;
  row: number;
  col: number;
  x: number;
  y: number;
  z: number;
}

function pad2(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

function isDigits(text: string): boolean {
  for (let i = 0; i < text.length; i++) {
    const code: number = text.charCodeAt(i);
    if (code < 48 || code > 57) {
      return false;
    }
  }
  return text.length > 0;
}

/** 严格 YYYY-MM-DD，返回年/月（1-based）/日；非法返回 null。 */
function parseDayKey(dayKey: string): { year: number; month: number; day: number } | null {
  if (typeof dayKey !== 'string' || dayKey.length !== 10) {
    return null;
  }
  if (dayKey.charAt(4) !== '-' || dayKey.charAt(7) !== '-') {
    return null;
  }
  const yearText: string = dayKey.substring(0, 4);
  const monthText: string = dayKey.substring(5, 7);
  const dayText: string = dayKey.substring(8, 10);
  if (!isDigits(yearText) || !isDigits(monthText) || !isDigits(dayText)) {
    return null;
  }
  const year: number = Number(yearText);
  const month: number = Number(monthText);
  const day: number = Number(dayText);
  if (year < 1 || month < 1 || month > 12 || day < 1 || day > 31) {
    return null;
  }
  const date: Date = new Date(2000, 0, 1);
  date.setFullYear(year, month - 1, day);
  date.setHours(0, 0, 0, 0);
  if (date.getFullYear() !== year || date.getMonth() !== month - 1 || date.getDate() !== day) {
    return null;
  }
  return { year: year, month: month, day: day };
}

/** 槽索引 1..31 → 网格坐标；越界返回 null。 */
export function monthlySlot(index: number): MonthlySlot | null {
  if (!Number.isInteger(index) || index < 1 || index > MONTHLY_SLOT_COUNT) {
    return null;
  }
  const i: number = index - 1;
  const row: number = Math.floor(i / MONTHLY_GRID_COLUMNS);
  const col: number = i % MONTHLY_GRID_COLUMNS;
  const slot: MonthlySlot = {
    index: index,
    row: row,
    col: col,
    x: MONTHLY_SLOT_ORIGIN_X + col * MONTHLY_SLOT_PITCH,
    y: MONTHLY_SOIL_TOP_Y,
    z: MONTHLY_SLOT_ORIGIN_Z + row * MONTHLY_SLOT_PITCH
  };
  return slot;
}

export function monthlySlots(): MonthlySlot[] {
  const out: MonthlySlot[] = [];
  for (let index = 1; index <= MONTHLY_SLOT_COUNT; index++) {
    const slot: MonthlySlot | null = monthlySlot(index);
    if (slot !== null) {
      out.push(slot);
    }
  }
  return out;
}

/** 合法日期返回 1..31，否则 0。 */
export function dayOfMonth(dayKey: string): number {
  const parsed = parseDayKey(dayKey);
  return parsed === null ? 0 : parsed.day;
}

/** 该日期所在月的天数；非法返回 0。 */
export function daysInMonth(dayKey: string): number {
  const parsed = parseDayKey(dayKey);
  if (parsed === null) {
    return 0;
  }
  return new Date(parsed.year, parsed.month, 0).getDate();
}

/** "YYYY-MM"；非法返回空串。 */
export function yearMonthOf(dayKey: string): string {
  const parsed = parseDayKey(dayKey);
  if (parsed === null) {
    return '';
  }
  return `${parsed.year}-${pad2(parsed.month)}`;
}

/** 日期 → 槽索引（几号即第几个槽）；非法或超过 31 返回 -1。 */
export function slotIndexForDay(dayKey: string): number {
  const day: number = dayOfMonth(dayKey);
  return day >= 1 && day <= MONTHLY_SLOT_COUNT ? day : -1;
}

/**
 * 以 endDayKey 所在自然月生成固定 31 槽布局（当月实际天数个 cell）。
 * cell.z 已是 GLB 的 glTF Z 轴（后排为负），chunkIndex 恒为 0。
 */
export function buildMonthlyLayout(endDayKey: string): GardenLayout {
  const label: string = yearMonthOf(endDayKey);
  if (label.length === 0) {
    throw new Error(INVALID_LAYOUT);
  }
  const total: number = daysInMonth(endDayKey);
  if (total < 1) {
    throw new Error(INVALID_LAYOUT);
  }
  const cells: GardenCell[] = [];
  for (let day = 1; day <= total; day++) {
    const slot: MonthlySlot | null = monthlySlot(day);
    if (slot === null) {
      continue;
    }
    cells.push({
      dayKey: `${label}-${pad2(day)}`,
      x: slot.x,
      z: slot.z,
      weekRow: slot.row,
      monthLabel: label,
      chunkIndex: 0
    });
  }
  const chunkLabels: string[] = [label];
  const layout: GardenLayout = { cells: cells, chunkLabels: chunkLabels };
  return layout;
}
