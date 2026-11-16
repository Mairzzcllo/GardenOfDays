import { ChunkInfo, DAYS_TOTAL, DayFlower } from './ProbeTypes';

/** 花园布局：日沿 X、周为行（Z）、月为块。单位：米。 */
export const DAY_SPACING_X: number = 0.28;
export const WEEK_SPACING_Z: number = 0.55;
export const VISIBLE_CHUNK_RADIUS: number = 1;
export const CHUNK_LABEL_PREFIX: string = 'chunk_';

function pad2(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

export function toDayKey(date: Date): string {
  return `${date.getFullYear()}-${pad2(date.getMonth() + 1)}-${pad2(date.getDate())}`;
}

export function todayKey(): string {
  return toDayKey(new Date());
}

/**
 * 365 天数据 → 周行 / 月块布局。
 * 日期窗口以“今天”为最后一天，dayKey 可直接映射到真实本地日期。
 */
export class ChunkManager {
  readonly days: DayFlower[] = [];
  readonly chunks: ChunkInfo[] = [];

  constructor(endDate: Date) {
    const start: Date = new Date(endDate.getFullYear(), endDate.getMonth(), endDate.getDate() - (DAYS_TOTAL - 1));
    const startWeekday: number = start.getDay();
    for (let i = 0; i < DAYS_TOTAL; i++) {
      const date: Date = new Date(start.getFullYear(), start.getMonth(), start.getDate() + i);
      const weekRow: number = Math.floor((i + startWeekday) / 7);
      const column: number = (i + startWeekday) % 7;
      const day: DayFlower = {
        dayKey: toDayKey(date),
        x: (column - 3) * DAY_SPACING_X,
        z: -weekRow * WEEK_SPACING_Z,
        monthLabel: `${date.getFullYear()}-${pad2(date.getMonth() + 1)}`,
        weekRow: weekRow
      };
      this.days.push(day);
    }
    this.buildChunks();
  }

  private buildChunks(): void {
    let current: ChunkInfo | null = null;
    for (let i = 0; i < this.days.length; i++) {
      const day: DayFlower = this.days[i];
      if (current === null || current.label !== day.monthLabel) {
        const chunk: ChunkInfo = {
          index: this.chunks.length,
          label: day.monthLabel,
          centerZ: day.z,
          minZ: day.z,
          maxZ: day.z,
          days: []
        };
        current = chunk;
        this.chunks.push(chunk);
      }
      const target: ChunkInfo = current as ChunkInfo;
      target.days.push(day);
      target.minZ = Math.min(target.minZ, day.z);
      target.maxZ = Math.max(target.maxZ, day.z);
    }
    for (let i = 0; i < this.chunks.length; i++) {
      const chunk: ChunkInfo = this.chunks[i];
      let sum: number = 0;
      for (let d = 0; d < chunk.days.length; d++) {
        sum += chunk.days[d].z;
      }
      chunk.centerZ = chunk.days.length > 0 ? sum / chunk.days.length : 0;
    }
  }

  chunkCount(): number {
    return this.chunks.length;
  }

  clampChunk(target: number): number {
    if (target < 0) {
      return 0;
    }
    if (target > this.chunks.length - 1) {
      return this.chunks.length - 1;
    }
    return target;
  }

  visibleChunks(target: number, radius: number): number[] {
    const out: number[] = [];
    const low: number = this.clampChunk(target - radius);
    const high: number = this.clampChunk(target + radius);
    for (let i = low; i <= high; i++) {
      out.push(i);
    }
    return out;
  }

  centerZOfChunk(index: number): number {
    const clamped: number = this.clampChunk(index);
    return this.chunks[clamped].centerZ;
  }

  labelOfChunk(index: number): string {
    const clamped: number = this.clampChunk(index);
    return this.chunks[clamped].label;
  }

  /** 可视块内按距相机焦点由近到远排序，保证槽位分配稳定且优先近处。 */
  orderedByDistance(chunkIndices: number[], focusZ: number): DayFlower[] {
    const out: DayFlower[] = [];
    for (let i = 0; i < chunkIndices.length; i++) {
      const clamped: number = this.clampChunk(chunkIndices[i]);
      const days: DayFlower[] = this.chunks[clamped].days;
      for (let d = 0; d < days.length; d++) {
        out.push(days[d]);
      }
    }
    out.sort((a: DayFlower, b: DayFlower): number => {
      const da: number = Math.abs(a.z - focusZ);
      const db: number = Math.abs(b.z - focusZ);
      if (da !== db) {
        return da - db;
      }
      return a.dayKey < b.dayKey ? -1 : 1;
    });
    return out;
  }

  /**
   * 槽位分配顺序：先按块到相机的距离排序，再在块之间轮转取花。
   * 这样可见窗口内每块都能分到槽位（同时覆盖 LOD0/1/2），而不是全部集中在最近一块。
   */
  interleavedOrder(chunkIndices: number[], focusZ: number, cap: number): DayFlower[] {
    const sortedChunks: number[] = chunkIndices.slice(0);
    sortedChunks.sort((a: number, b: number): number => {
      const da: number = Math.abs(this.centerZOfChunk(a) - focusZ);
      const db: number = Math.abs(this.centerZOfChunk(b) - focusZ);
      return da - db;
    });
    const lists: DayFlower[][] = [];
    for (let i = 0; i < sortedChunks.length; i++) {
      lists.push(this.orderedByDistance([sortedChunks[i]], focusZ));
    }
    const out: DayFlower[] = [];
    let round: number = 0;
    let progressed: boolean = true;
    while (out.length < cap && progressed) {
      progressed = false;
      for (let c = 0; c < lists.length; c++) {
        if (round < lists[c].length) {
          out.push(lists[c][round]);
          progressed = true;
          if (out.length >= cap) {
            break;
          }
        }
      }
      round += 1;
    }
    return out;
  }

  totalDaysInChunks(chunkIndices: number[]): number {
    let total: number = 0;
    for (let i = 0; i < chunkIndices.length; i++) {
      total += this.chunks[this.clampChunk(chunkIndices[i])].days.length;
    }
    return total;
  }

  chunkOfDay(dayKey: string): number {    for (let i = 0; i < this.days.length; i++) {
      if (this.days[i].dayKey === dayKey) {
        for (let c = 0; c < this.chunks.length; c++) {
          if (this.chunks[c].label === this.days[i].monthLabel) {
            return c;
          }
        }
      }
    }
    return 0;
  }
}
