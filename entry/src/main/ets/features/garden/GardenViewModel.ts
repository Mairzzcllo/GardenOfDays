// 纯 TS 视图模型：DayRecord[] → 花园输入。不得 import @kit.*。
import { DayRecord } from '../../data/Dto';
import { GardenFlowerInput } from '../../three/Garden3D';
import { FlowerVisualCatalog } from '../../three/FlowerVisualCatalog';
import { addDays } from '../../domain/dateKey';

export interface GardenViewState {
  flowers: GardenFlowerInput[];
  todayKey: string;
  latestDayKey: string | null;
  isEmpty: boolean;
  todayStage: number;
}

function compareByDayKey(a: DayRecord, b: DayRecord): number {
  if (a.dateKey < b.dateKey) {
    return -1;
  }
  if (a.dateKey > b.dateKey) {
    return 1;
  }
  return 0;
}

/**
 * 只收最近 windowDays 天（含今天）且不晚于 todayKey 的记录。
 * 缺失日期不补；调用者传入的数组与记录均不被修改。
 */
export function buildGardenView(
  records: DayRecord[],
  todayKey: string,
  windowDays: number
): GardenViewState {
  const flooredDays: number = Number.isFinite(windowDays) ? Math.floor(windowDays) : 0;
  const safeWindow: number = flooredDays >= 1 ? flooredDays : 1;
  const earliestKey: string = addDays(todayKey, -(safeWindow - 1));

  const kept: DayRecord[] = [];
  for (const record of records) {
    if (record.dateKey > todayKey) {
      continue;
    }
    if (record.dateKey < earliestKey) {
      continue;
    }
    kept.push(record);
  }
  kept.sort(compareByDayKey);

  const flowers: GardenFlowerInput[] = [];
  let latestDayKey: string | null = null;
  let todayStage: number = 0;

  for (const record of kept) {
    flowers.push({
      dayKey: record.dateKey,
      stage: record.stage,
      status: record.status,
      visual: FlowerVisualCatalog.resolveFor(record.flowerId, record.colorId, record.status)
    });
    if (record.dateKey === todayKey) {
      todayStage = record.stage;
    }
    if (latestDayKey === null || record.dateKey > latestDayKey) {
      latestDayKey = record.dateKey;
    }
  }

  return {
    flowers: flowers,
    todayKey: todayKey,
    latestDayKey: latestDayKey,
    isEmpty: flowers.length === 0,
    todayStage: todayStage
  };
}
