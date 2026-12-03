// 纯 TS 领域函数：DayRecord 深拷贝。不得 import ArkUI/3D/Preferences。
import { DayRecord } from '../data/Dto';

/** 返回 DayRecord 的深拷贝；数组字段为新数组，不共享引用。 */
export function cloneDayRecord(record: DayRecord): DayRecord {
  const habitIds: string[] = [];
  for (const id of record.habitIds) {
    habitIds.push(id);
  }
  const taskIds: string[] = [];
  for (const id of record.taskIds) {
    taskIds.push(id);
  }
  const completedIds: string[] = [];
  for (const id of record.completedIds) {
    completedIds.push(id);
  }
  const out: DayRecord = {
    dateKey: record.dateKey,
    mode: record.mode,
    stage: record.stage,
    status: record.status,
    flowerId: record.flowerId,
    colorId: record.colorId,
    habitIds: habitIds,
    taskIds: taskIds,
    totalCount: record.totalCount,
    completedIds: completedIds,
    moodId: record.moodId,
    note: record.note,
    createdAt: record.createdAt,
    updatedAt: record.updatedAt
  };
  if (record.late === true) {
    out.late = true;
  }
  return out;
}
