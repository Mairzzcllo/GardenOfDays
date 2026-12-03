import { describe, expect, it } from 'vitest';
import { DayRecord } from '../../entry/src/main/ets/data/Dto';
import {
  buildShareMonth,
  shareCaption
} from '../../entry/src/main/ets/features/share/pure/shareModel';

function record(dayKey: string, colorId: string, note: string,
  status: DayRecord['status'] = 'bloomed'): DayRecord {
  return {
    dateKey: dayKey,
    mode: 'checkin',
    stage: 4,
    status: status,
    flowerId: 'daisy',
    colorId: colorId,
    habitIds: [],
    taskIds: [],
    totalCount: 1,
    completedIds: [],
    moodId: null,
    note: note,
    createdAt: 1,
    updatedAt: 1
  };
}

describe('buildShareMonth', () => {
  it('生成整月格子，空白日保留位置', () => {
    const share = buildShareMonth([
      record('2026-12-01', 'blue', '一号'),
      record('2026-12-03', 'rose', '三号')
    ], '2026-12');
    expect(share.days.length).toBe(31);
    expect(share.days[0].hasRecord).toBe(true);
    expect(share.days[1].hasRecord).toBe(false);
    expect(share.days[2].colorId).toBe('rose');
    expect(share.recordDays).toBe(2);
    expect(share.bloomed).toBe(2);
  });

  it('最长连续按绽放记录计算', () => {
    const share = buildShareMonth([
      record('2026-12-01', 'blue', ''),
      record('2026-12-02', 'blue', ''),
      record('2026-12-04', 'blue', '')
    ], '2026-12');
    expect(share.longestStreak).toBe(2);
  });

  it('备注默认不进长图，显式勾选才带最多 3 条', () => {
    const share = buildShareMonth([record('2026-12-01', 'blue', '私密备注')], '2026-12');
    expect(shareCaption(share, false)).not.toContain('私密备注');
    expect(shareCaption(share, true)).toContain('私密备注');
  });
});
