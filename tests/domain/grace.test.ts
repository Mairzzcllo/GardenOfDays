import { describe, expect, it } from 'vitest';
import {
  backfillDeadlineLabel,
  backfillHoursLeft,
  isLateRecord,
  resolveBackfillTarget,
  resolveEmptySlot
} from '../../entry/src/main/ets/domain/grace';
import { DayRecord } from '../../entry/src/main/ets/data/Dto';

const TODAY: string = '2026-12-02';

function at(hour: number, minute: number, second: number = 0): number {
  return new Date(2026, 11, 2, hour, minute, second, 0).getTime();
}

function record(late: boolean): DayRecord {
  return {
    dateKey: '2026-12-01',
    mode: 'checkin',
    stage: 4,
    status: 'bloomed',
    flowerId: 'daisy',
    colorId: 'sand',
    habitIds: [],
    taskIds: [],
    totalCount: 0,
    completedIds: [],
    moodId: null,
    note: '',
    createdAt: 1,
    updatedAt: 1,
    late: late
  };
}

describe('resolveBackfillTarget', () => {
  it('次日 11:59:59 仍允许补昨天', () => {
    const out = resolveBackfillTarget(at(11, 59, 59), TODAY, false);
    expect(out.allowed).toBe(true);
    expect(out.targetKey).toBe('2026-12-01');
    expect(out.reason).toBe('allowed');
  });

  it('次日 12:00:00 起截止', () => {
    const out = resolveBackfillTarget(at(12, 0, 0), TODAY, false);
    expect(out.allowed).toBe(false);
    expect(out.reason).toBe('out-of-window');
  });

  it('已有记录时幂等拒绝，不覆盖', () => {
    const out = resolveBackfillTarget(at(9, 0), TODAY, true);
    expect(out.allowed).toBe(false);
    expect(out.reason).toBe('already-recorded');
  });

  it('截止文案是当天 12:00', () => {
    expect(backfillDeadlineLabel(TODAY)).toBe('12 月 2 日 12:00');
  });

  it('剩余小时数向上取整，过点归零', () => {
    expect(backfillHoursLeft(at(9, 0), TODAY)).toBe(3);
    expect(backfillHoursLeft(at(12, 0), TODAY)).toBe(0);
  });
});

describe('resolveEmptySlot', () => {
  it('今天空槽 → today', () => {
    expect(resolveEmptySlot(at(9, 0), TODAY, TODAY, false).kind).toBe('today');
  });

  it('昨天宽限内 → backfill；过点 → expired', () => {
    expect(resolveEmptySlot(at(9, 0), TODAY, '2026-12-01', false).kind).toBe('backfill');
    expect(resolveEmptySlot(at(13, 0), TODAY, '2026-12-01', false).kind).toBe('expired');
  });

  it('前天及更早 → earlier；未来 → future', () => {
    expect(resolveEmptySlot(at(9, 0), TODAY, '2026-11-30', false).kind).toBe('earlier');
    expect(resolveEmptySlot(at(9, 0), TODAY, '2026-12-03', false).kind).toBe('future');
  });

  it('有记录 → recorded（交给日详情）', () => {
    expect(resolveEmptySlot(at(9, 0), TODAY, '2026-11-30', true).kind).toBe('recorded');
  });

  it('跨月补种：12 月 1 日点昨天是 11 月 30 日', () => {
    const out = resolveEmptySlot(new Date(2026, 11, 1, 9, 0).getTime(), '2026-12-01',
      '2026-11-30', false);
    expect(out.kind).toBe('backfill');
  });
});

describe('isLateRecord', () => {
  it('只有显式 late=true 才算补记', () => {
    expect(isLateRecord(record(true))).toBe(true);
    expect(isLateRecord(record(false))).toBe(false);
  });
});
