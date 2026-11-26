// 纯 TS 领域函数：日终结转。不得 import ArkUI/3D/Preferences。

import { DayRecord, STAGE_BLOOM } from '../data/Dto';
import { assertDayKey, compareDayKey } from './dateKey';
import { cloneDayRecord } from './record';

export interface RolloverResult {
  records: DayRecord[];
  witheredKeys: string[];
}

export function applyDayEnd(
  records: DayRecord[],
  todayDayKey: string,
  nowMs: number
): RolloverResult {
  assertDayKey(todayDayKey);
  const latest: Map<string, DayRecord> = new Map<string, DayRecord>();
  for (const record of records) {
    assertDayKey(record.dateKey);
    latest.set(record.dateKey, record);
  }

  const keys: string[] = [];
  for (const key of latest.keys()) {
    keys.push(key);
  }
  keys.sort(compareDayKey);

  const resultRecords: DayRecord[] = [];
  const witheredKeys: string[] = [];
  for (const key of keys) {
    const source: DayRecord | undefined = latest.get(key);
    if (source === undefined) {
      continue;
    }
    const copy: DayRecord = cloneDayRecord(source);
    if (
      compareDayKey(copy.dateKey, todayDayKey) < 0 &&
      copy.stage < STAGE_BLOOM &&
      copy.status === 'growing'
    ) {
      copy.status = 'withered';
      copy.updatedAt = nowMs;
      witheredKeys.push(copy.dateKey);
    }
    resultRecords.push(copy);
  }

  return { records: resultRecords, witheredKeys };
}
