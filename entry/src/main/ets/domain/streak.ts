// 纯 TS 领域函数：连续计天统计。不得 import ArkUI/3D/Preferences。

import { DayRecord } from '../data/Dto';
import { assertDayKey, compareDayKey, prevDayKey } from './dateKey';

export interface StreakState {
  current: number;
  longest: number;
  endDayKey: string;
  brokenAt: string | null;
}

export function isStreakDay(record: DayRecord): boolean {
  return record.status === 'bloomed' || record.status === 'repaired';
}

function indexByDayKey(records: DayRecord[]): Map<string, DayRecord> {
  const index: Map<string, DayRecord> = new Map<string, DayRecord>();
  for (const record of records) {
    assertDayKey(record.dateKey);
    index.set(record.dateKey, record);
  }
  return index;
}

function sortedKeys(index: Map<string, DayRecord>): string[] {
  const keys: string[] = [];
  for (const key of index.keys()) {
    keys.push(key);
  }
  keys.sort(compareDayKey);
  return keys;
}

function sortedRecords(keys: string[], index: Map<string, DayRecord>): DayRecord[] {
  const records: DayRecord[] = [];
  for (const key of keys) {
    const record: DayRecord | undefined = index.get(key);
    if (record !== undefined) {
      records.push(record);
    }
  }
  return records;
}

function computeLongest(records: DayRecord[]): number {
  let longest: number = 0;
  let run: number = 0;
  let previousKey: string | null = null;
  let previousStreak: boolean = false;
  for (const record of records) {
    const streak: boolean = isStreakDay(record);
    if (streak) {
      const contiguous: boolean =
        previousStreak && previousKey !== null && prevDayKey(record.dateKey) === previousKey;
      run = contiguous ? run + 1 : 1;
      if (run > longest) {
        longest = run;
      }
    } else {
      run = 0;
    }
    previousKey = record.dateKey;
    previousStreak = streak;
  }
  return longest;
}

function hasEarlierRecord(keys: string[], dayKey: string): boolean {
  for (const key of keys) {
    if (compareDayKey(key, dayKey) < 0) {
      return true;
    }
  }
  return false;
}

export function computeStreak(records: DayRecord[], endDayKey: string): StreakState {
  assertDayKey(endDayKey);
  const index: Map<string, DayRecord> = indexByDayKey(records);
  const keys: string[] = sortedKeys(index);
  const longest: number = computeLongest(sortedRecords(keys, index));

  let current: number = 0;
  let brokenAt: string | null = null;
  const endRecord: DayRecord | undefined = index.get(endDayKey);
  if (endRecord === undefined || !isStreakDay(endRecord)) {
    brokenAt = endDayKey;
  } else {
    current = 1;
    let cursor: string = prevDayKey(endDayKey);
    while (true) {
      const cursorRecord: DayRecord | undefined = index.get(cursor);
      if (cursorRecord === undefined) {
        brokenAt = hasEarlierRecord(keys, cursor) ? cursor : null;
        break;
      }
      if (!isStreakDay(cursorRecord)) {
        brokenAt = cursor;
        break;
      }
      current += 1;
      cursor = prevDayKey(cursor);
    }
  }

  return {
    current,
    longest,
    endDayKey,
    brokenAt
  };
}
