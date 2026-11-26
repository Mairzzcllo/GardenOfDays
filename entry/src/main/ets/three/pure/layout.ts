/**
 * 花园布局纯逻辑：日沿 +X、周为行（-Z）、月为块。
 * 只按 YYYY-MM-DD 字符串解析日期（本地年月日），不读系统当前时间。
 * 不得 import @kit.*：本文件由 Vitest 直接覆盖（docs/M3-花园与生长接口.md §4）。
 */

export const DAY_SPACING_X: number = 0.28;
export const WEEK_SPACING_Z: number = 0.55;
export const WINDOW_DAYS: number = 365;

export interface GardenCell {
  dayKey: string;
  x: number;
  z: number;
  weekRow: number;
  monthLabel: string;
  chunkIndex: number;
}

export interface GardenLayout {
  cells: GardenCell[];
  chunkLabels: string[];
}

const INVALID_LAYOUT: string = 'garden-layout-invalid';
const FNV_OFFSET_BASIS: number = 0x811c9dc5;
const FNV_PRIME: number = 0x01000193;
const HASH_MAX: number = 0xffffffff;
const JITTER_XZ: number = 0.03;
const JITTER_Y: number = 0.02;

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

/** 严格 YYYY-MM-DD：4-2-2 位数字，且本地日期无溢出（2026-02-30 非法）。 */
function parseDayKey(dayKey: string): Date | null {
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
  // 以本地 2000-01-01 为基准再 setFullYear，避开 Date(0..99) 的 1900 偏移。
  const date: Date = new Date(2000, 0, 1);
  date.setFullYear(year, month - 1, day);
  date.setHours(0, 0, 0, 0);
  if (date.getFullYear() !== year || date.getMonth() !== month - 1 || date.getDate() !== day) {
    return null;
  }
  return date;
}

function dayKeyOf(date: Date): string {
  return `${date.getFullYear()}-${pad2(date.getMonth() + 1)}-${pad2(date.getDate())}`;
}

function monthLabelOf(date: Date): string {
  return `${date.getFullYear()}-${pad2(date.getMonth() + 1)}`;
}

function fnv1a(text: string): number {
  let hash: number = FNV_OFFSET_BASIS;
  for (let i = 0; i < text.length; i++) {
    hash ^= text.charCodeAt(i);
    hash = Math.imul(hash, FNV_PRIME) >>> 0;
  }
  return hash >>> 0;
}

/**
 * 以 endDayKey 为窗口最后一天，向前展开 windowDays 天。
 * 周行按窗口起始日的本地星期对齐；月块按 YYYY-MM 的连续区间划分。
 */
export function buildLayout(endDayKey: string, windowDays: number): GardenLayout {
  const end: Date | null = parseDayKey(endDayKey);
  if (end === null) {
    throw new Error(INVALID_LAYOUT);
  }
  if (!Number.isInteger(windowDays) || windowDays < 1) {
    throw new Error(INVALID_LAYOUT);
  }
  const start: Date = new Date(end.getFullYear(), end.getMonth(), end.getDate() - (windowDays - 1));
  const startWeekday: number = start.getDay();
  const cells: GardenCell[] = [];
  const chunkLabels: string[] = [];
  let currentLabel: string = '';
  let chunkIndex: number = -1;
  for (let i = 0; i < windowDays; i++) {
    const date: Date = new Date(start.getFullYear(), start.getMonth(), start.getDate() + i);
    const label: string = monthLabelOf(date);
    if (label !== currentLabel) {
      currentLabel = label;
      chunkLabels.push(label);
      chunkIndex += 1;
    }
    const weekRow: number = Math.floor((i + startWeekday) / 7);
    const column: number = (i + startWeekday) % 7;
    const cell: GardenCell = {
      dayKey: dayKeyOf(date),
      x: (column - 3) * DAY_SPACING_X,
      z: -weekRow * WEEK_SPACING_Z,
      weekRow: weekRow,
      monthLabel: label,
      chunkIndex: chunkIndex
    };
    cells.push(cell);
  }
  const layout: GardenLayout = { cells: cells, chunkLabels: chunkLabels };
  return layout;
}

/** 不在布局窗口内的日期返回 -1。 */
export function chunkOfDay(layout: GardenLayout, dayKey: string): number {
  for (let i = 0; i < layout.cells.length; i++) {
    if (layout.cells[i].dayKey === dayKey) {
      return layout.cells[i].chunkIndex;
    }
  }
  return -1;
}

/** 目标块 ±radius，夹取到 [0, chunkCount-1]，升序返回。 */
export function visibleChunkIndices(chunkCount: number, target: number, radius: number): number[] {
  const out: number[] = [];
  if (!Number.isFinite(chunkCount) || chunkCount < 1) {
    return out;
  }
  const count: number = Math.floor(chunkCount);
  const safeTarget: number = Number.isFinite(target) ? Math.floor(target) : 0;
  const safeRadius: number = Number.isFinite(radius) ? Math.max(0, Math.floor(radius)) : 0;
  const clampedTarget: number = Math.min(count - 1, Math.max(0, safeTarget));
  const low: number = Math.max(0, clampedTarget - safeRadius);
  const high: number = Math.min(count - 1, clampedTarget + safeRadius);
  for (let i = low; i <= high; i++) {
    out.push(i);
  }
  return out;
}

/**
 * 确定性 FNV-1a 微扰：dx/dz ∈ ±0.03、dy ∈ [0, 0.02]。
 * 只影响视觉种子，不参与 dayKey ↔ 槽位的映射。
 */
export function hashOffset(dayKey: string): { dx: number; dy: number; dz: number } {
  const hx: number = fnv1a(`${dayKey}#x`);
  const hy: number = fnv1a(`${dayKey}#y`);
  const hz: number = fnv1a(`${dayKey}#z`);
  const dx: number = (hx / HASH_MAX * 2 - 1) * JITTER_XZ;
  const dy: number = (hy / HASH_MAX) * JITTER_Y;
  const dz: number = (hz / HASH_MAX * 2 - 1) * JITTER_XZ;
  return { dx: dx, dy: dy, dz: dz };
}
