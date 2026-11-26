import { describe, expect, it } from 'vitest';
import {
  PlantError,
  advanceDay,
  createDay,
  mapStageByRatio,
  normalizeNote,
  plantDay
} from '../../entry/src/main/ets/domain/planting';
import type { PlantInput } from '../../entry/src/main/ets/domain/planting';
import type { DayMode } from '../../entry/src/main/ets/data/Dto';

const NOW: number = new Date(2026, 10, 16, 9, 30, 0).getTime();
const TODAY: string = '2026-11-16';
const LATER: number = NOW + 60 * 60 * 1000;

function baseInput(mode: DayMode): PlantInput {
  return {
    nowMs: NOW,
    mode,
    flowerId: 'clover',
    colorId: 'sage',
    habitIds: [],
    taskIds: [],
    completedIds: [],
    moodId: null,
    note: ''
  };
}

function errorCodeOf(run: () => void): string {
  try {
    run();
  } catch (error) {
    if (error instanceof PlantError) {
      return error.code;
    }
    throw error;
  }
  return 'no-error';
}

describe('mapStageByRatio', () => {
  it('契约边界表 total 1–5', () => {
    const rows: { total: number; stages: number[] }[] = [
      { total: 1, stages: [4] },
      { total: 2, stages: [2, 4] },
      { total: 3, stages: [2, 3, 4] },
      { total: 4, stages: [1, 2, 3, 4] },
      { total: 5, stages: [1, 2, 3, 4, 4] }
    ];
    for (const row of rows) {
      for (let completed: number = 1; completed <= row.total; completed++) {
        expect(mapStageByRatio(completed, row.total)).toBe(row.stages[completed - 1]);
      }
    }
  });

  it('0 项完成或空总量抛 no-progress', () => {
    expect(errorCodeOf(() => mapStageByRatio(0, 3))).toBe('no-progress');
    expect(errorCodeOf(() => mapStageByRatio(0, 0))).toBe('no-progress');
    expect(errorCodeOf(() => mapStageByRatio(-1, 5))).toBe('no-progress');
    expect(errorCodeOf(() => mapStageByRatio(3, 0))).toBe('no-progress');
    expect(errorCodeOf(() => mapStageByRatio(Number.NaN, 3))).toBe('no-progress');
    expect(errorCodeOf(() => mapStageByRatio(3, Number.NaN))).toBe('no-progress');
  });

  it('超过总量时封顶 4、1 项时保底 1', () => {
    expect(mapStageByRatio(9, 2)).toBe(4);
    expect(mapStageByRatio(1, 100)).toBe(1);
  });
});

describe('createDay', () => {
  it('checkin 直达 4，快照为空', () => {
    const input = baseInput('checkin');
    const record = createDay(input);
    expect(record.mode).toBe('checkin');
    expect(record.stage).toBe(4);
    expect(record.status).toBe('bloomed');
    expect(record.totalCount).toBe(0);
    expect(record.habitIds).toEqual([]);
    expect(record.taskIds).toEqual([]);
    expect(record.completedIds).toEqual([]);
    expect(record.moodId).toBeNull();
    expect(record.dateKey).toBe(TODAY);
    expect(record.createdAt).toBe(NOW);
    expect(record.updatedAt).toBe(NOW);
  });

  it('mood 直达 4 并记录 moodId 与调用方算好的 colorId', () => {
    const input = baseInput('mood');
    input.moodId = 'joy';
    input.colorId = 'amber';
    const record = createDay(input);
    expect(record.mode).toBe('mood');
    expect(record.stage).toBe(4);
    expect(record.status).toBe('bloomed');
    expect(record.moodId).toBe('joy');
    expect(record.colorId).toBe('amber');
    expect(record.totalCount).toBe(0);
  });

  it('habit 按完成比例推进且只保留习惯快照', () => {
    const input = baseInput('habit');
    input.habitIds = ['h1', 'h2', 'h3'];
    input.taskIds = ['t1'];
    input.completedIds = ['h1'];
    const record = createDay(input);
    expect(record.stage).toBe(2);
    expect(record.status).toBe('growing');
    expect(record.habitIds).toEqual(['h1', 'h2', 'h3']);
    expect(record.taskIds).toEqual([]);
    expect(record.totalCount).toBe(3);
    expect(record.completedIds).toEqual(['h1']);
  });

  it('task 按完成比例推进且只保留任务快照', () => {
    const input = baseInput('task');
    input.taskIds = ['t1', 't2'];
    input.habitIds = ['h1'];
    input.completedIds = ['t1', 't2'];
    const record = createDay(input);
    expect(record.stage).toBe(4);
    expect(record.status).toBe('bloomed');
    expect(record.taskIds).toEqual(['t1', 't2']);
    expect(record.habitIds).toEqual([]);
    expect(record.totalCount).toBe(2);
    expect(record.completedIds).toEqual(['t1', 't2']);
  });

  it('completedIds 去重并丢弃快照外 ID', () => {
    const input = baseInput('habit');
    input.habitIds = ['h1', 'h2', 'h3'];
    input.completedIds = ['h1', 'nope', 'h1', 'h2', 'h2'];
    const record = createDay(input);
    expect(record.completedIds).toEqual(['h1', 'h2']);
    expect(record.stage).toBe(3);
  });

  it('note 去首尾空白、折行并截断', () => {
    const input = baseInput('checkin');
    input.note = '  今天\n很好\t ';
    expect(createDay(input).note).toBe('今天 很好');
    input.note = 'x'.repeat(120);
    expect(createDay(input).note.length).toBe(100);
  });

  it('mood 的 moodId 为 null 抛 invalid-mode-input', () => {
    expect(errorCodeOf(() => createDay(baseInput('mood')))).toBe('invalid-mode-input');
  });

  it('flowerId 为空抛 invalid-mode-input', () => {
    const input = baseInput('checkin');
    input.flowerId = '   ';
    expect(errorCodeOf(() => createDay(input))).toBe('invalid-mode-input');
  });

  it('未知 mode 抛 invalid-mode-input', () => {
    const input = baseInput('bogus' as unknown as DayMode);
    expect(errorCodeOf(() => createDay(input))).toBe('invalid-mode-input');
  });

  it('habit/task 空快照抛 empty-snapshot', () => {
    const habit = baseInput('habit');
    habit.completedIds = ['h1'];
    expect(errorCodeOf(() => createDay(habit))).toBe('empty-snapshot');
    const task = baseInput('task');
    task.completedIds = ['t1'];
    expect(errorCodeOf(() => createDay(task))).toBe('empty-snapshot');
  });

  it('habit/task 命中 0 项抛 no-progress', () => {
    const habit = baseInput('habit');
    habit.habitIds = ['h1'];
    expect(errorCodeOf(() => createDay(habit))).toBe('no-progress');
    const task = baseInput('task');
    task.taskIds = ['t1'];
    task.completedIds = ['t2'];
    expect(errorCodeOf(() => createDay(task))).toBe('no-progress');
  });

  it('dateKey 取注入时间的本地日历日', () => {
    const input = baseInput('checkin');
    input.nowMs = new Date(2026, 0, 1, 23, 59, 59).getTime();
    expect(createDay(input).dateKey).toBe('2026-01-01');
    input.nowMs = new Date(2026, 0, 2, 0, 0, 1).getTime();
    expect(createDay(input).dateKey).toBe('2026-01-02');
  });
});

describe('plantDay 创建', () => {
  it('existing 为 null 时创建并返回 created=true', () => {
    const input = baseInput('task');
    input.taskIds = ['t1'];
    input.completedIds = ['t1'];
    const result = plantDay(input, null);
    expect(result.created).toBe(true);
    expect(result.changed).toBe(true);
    expect(result.lockedMode).toBe('task');
    expect(result.record.stage).toBe(4);
    expect(result.record.dateKey).toBe(TODAY);
  });
});

describe('plantDay 每日唯一与模式锁定', () => {
  it('同日已有花：created=false、dateKey 不变、忽略入参模式', () => {
    const first = baseInput('habit');
    first.habitIds = ['h1', 'h2'];
    first.completedIds = ['h1'];
    const existing = createDay(first);

    const second = baseInput('mood');
    second.moodId = 'joy';
    second.flowerId = 'lotus';
    second.colorId = 'amber';
    second.completedIds = ['h1', 'h2'];
    const result = plantDay(second, existing);

    expect(result.created).toBe(false);
    expect(result.lockedMode).toBe('habit');
    expect(result.record.mode).toBe('habit');
    expect(result.record.dateKey).toBe(TODAY);
    expect(result.record.flowerId).toBe('clover');
    expect(result.record.colorId).toBe('sage');
    expect(result.record.moodId).toBeNull();
    expect(result.record.stage).toBe(4);
  });

  it('existing.dateKey 与注入日不一致抛 stale-day', () => {
    const old = baseInput('checkin');
    old.nowMs = new Date(2026, 10, 15, 9, 0, 0).getTime();
    const existing = createDay(old);
    expect(() => plantDay(baseInput('checkin'), existing)).toThrow(PlantError);
    expect(() => plantDay(baseInput('checkin'), existing)).toThrow(/2026-11-15/);
    expect(errorCodeOf(() => plantDay(baseInput('checkin'), existing))).toBe('stale-day');
  });

  it('已有记录时忽略入参模式（含非法值）', () => {
    const existing = createDay(baseInput('checkin'));
    const weird = baseInput('checkin');
    weird.mode = 'flying' as unknown as DayMode;
    const result = plantDay(weird, existing);
    expect(result.created).toBe(false);
    expect(result.lockedMode).toBe('checkin');
    expect(result.record.dateKey).toBe(TODAY);
  });

  it('快照固定：配置变化不改写 habitIds/totalCount', () => {
    const first = baseInput('habit');
    first.habitIds = ['h1', 'h2'];
    first.completedIds = ['h1'];
    const existing = createDay(first);

    const second = baseInput('task');
    second.habitIds = ['h1', 'h2', 'h3'];
    second.completedIds = ['h1', 'h2', 'h3'];
    second.note = '新备注';
    const result = plantDay(second, existing);

    expect(result.record.habitIds).toEqual(['h1', 'h2']);
    expect(result.record.taskIds).toEqual([]);
    expect(result.record.totalCount).toBe(2);
    expect(result.record.completedIds).toEqual(['h1', 'h2']);
    expect(result.record.note).toBe('');
    expect(result.changed).toBe(true);
  });

  it('同日推进：stage 上升、不降级、updatedAt 更新', () => {
    const first = baseInput('habit');
    first.habitIds = ['h1', 'h2', 'h3'];
    first.completedIds = ['h1'];
    const existing = createDay(first);
    expect(existing.stage).toBe(2);

    const more = baseInput('habit');
    more.nowMs = LATER;
    more.completedIds = ['h1', 'h2'];
    const advanced = plantDay(more, existing);
    expect(advanced.record.stage).toBe(3);
    expect(advanced.record.updatedAt).toBe(LATER);
    expect(advanced.changed).toBe(true);

    const fewer = baseInput('habit');
    fewer.nowMs = LATER + 1000;
    fewer.completedIds = ['h1'];
    const kept = plantDay(fewer, advanced.record);
    expect(kept.record.stage).toBe(3);
    expect(kept.record.completedIds).toEqual(['h1', 'h2']);
  });

  it('重复提交同一完成集 changed=false，仍不创建第二朵', () => {
    const first = baseInput('task');
    first.taskIds = ['t1', 't2'];
    first.completedIds = ['t1'];
    const existing = createDay(first);

    const repeat = baseInput('task');
    repeat.completedIds = ['t1'];
    const result = plantDay(repeat, existing);
    expect(result.created).toBe(false);
    expect(result.changed).toBe(false);
    expect(result.record.stage).toBe(existing.stage);
    expect(result.record.completedIds).toEqual(['t1']);
  });

  it('推进时丢弃快照外与重复 ID', () => {
    const first = baseInput('habit');
    first.habitIds = ['h1', 'h2'];
    first.completedIds = ['h1'];
    const existing = createDay(first);

    const next = baseInput('habit');
    next.completedIds = ['h2', 'zzz', 'h2', 'h1'];
    const result = plantDay(next, existing);
    expect(result.record.completedIds).toEqual(['h1', 'h2']);
    expect(result.record.stage).toBe(4);
  });

  it('checkin/mood 已有记录：原样返回且 changed=false', () => {
    const existing = createDay(baseInput('checkin'));
    const next = baseInput('checkin');
    next.completedIds = ['whatever'];
    const result = plantDay(next, existing);
    expect(result.changed).toBe(false);
    expect(result.record.stage).toBe(4);
    expect(result.record.updatedAt).toBe(NOW);
    expect(result.record.completedIds).toEqual([]);
    expect(result.record).not.toBe(existing);
  });
});

describe('advanceDay', () => {
  it('stage 只增不减并更新 updatedAt', () => {
    const first = baseInput('habit');
    first.habitIds = ['h1', 'h2', 'h3', 'h4'];
    first.completedIds = ['h1'];
    const record = createDay(first);
    expect(record.stage).toBe(1);

    const advanced = advanceDay(record, ['h2', 'h1'], LATER);
    expect(advanced.stage).toBe(2);
    expect(advanced.updatedAt).toBe(LATER);
    expect(advanced.createdAt).toBe(NOW);
    expect(advanced.completedIds).toEqual(['h1', 'h2']);
    expect(advanced.status).toBe('growing');

    const regressed = advanceDay(advanced, ['h1'], LATER + 1);
    expect(regressed.stage).toBe(2);
    expect(regressed.completedIds).toEqual(['h1', 'h2']);
  });

  it('只保留快照内 ID 并去重', () => {
    const first = baseInput('task');
    first.taskIds = ['t1', 't2'];
    first.completedIds = ['t1'];
    const record = createDay(first);
    const advanced = advanceDay(record, ['t2', 'ghost', 't2', 't1'], LATER);
    expect(advanced.completedIds).toEqual(['t1', 't2']);
    expect(advanced.stage).toBe(4);
  });

  it('checkin/mood 原样返回（深拷贝）', () => {
    const input = baseInput('mood');
    input.moodId = 'calm';
    const record = createDay(input);
    const copy = advanceDay(record, ['x'], LATER);
    expect(copy).not.toBe(record);
    expect(copy.updatedAt).toBe(record.updatedAt);
    expect(copy.stage).toBe(record.stage);
    expect(copy.completedIds).not.toBe(record.completedIds);
    expect(copy.completedIds).toEqual(record.completedIds);
  });

  it('推进到 4 阶段时状态升为 bloomed', () => {
    const first = baseInput('habit');
    first.habitIds = ['h1', 'h2'];
    first.completedIds = ['h1'];
    const record = createDay(first);
    expect(record.stage).toBe(2);
    expect(record.status).toBe('growing');

    const bloomed = advanceDay(record, ['h2'], LATER);
    expect(bloomed.stage).toBe(4);
    expect(bloomed.status).toBe('bloomed');
  });

  it('repaired 记录同日推进保持 repaired', () => {
    const first = baseInput('task');
    first.taskIds = ['t1', 't2'];
    first.completedIds = ['t1'];
    const record = createDay(first);
    record.status = 'repaired';
    record.stage = 4;
    const advanced = advanceDay(record, ['t2'], LATER);
    expect(advanced.status).toBe('repaired');
  });

  it('withered 记录同日推进不复活', () => {
    const first = baseInput('task');
    first.taskIds = ['t1', 't2'];
    first.completedIds = ['t1'];
    const record = createDay(first);
    record.status = 'withered';
    const advanced = advanceDay(record, ['t2'], LATER);
    expect(advanced.stage).toBe(4);
    expect(advanced.status).toBe('withered');
  });

  it('habit 快照为空抛 empty-snapshot', () => {
    const record = createDay(baseInput('checkin'));
    record.mode = 'habit';
    record.habitIds = [];
    record.totalCount = 0;
    expect(errorCodeOf(() => advanceDay(record, ['h1'], LATER))).toBe('empty-snapshot');
  });
});

describe('深拷贝与引用隔离', () => {
  it('createDay 返回值不与入参共享数组', () => {
    const input = baseInput('habit');
    input.habitIds = ['h1', 'h2'];
    input.completedIds = ['h1'];
    const record = createDay(input);
    expect(record.habitIds).not.toBe(input.habitIds);
    expect(record.completedIds).not.toBe(input.completedIds);

    record.habitIds.push('h9');
    record.completedIds.push('h2');
    expect(input.habitIds).toEqual(['h1', 'h2']);
    expect(input.completedIds).toEqual(['h1']);
  });

  it('plantDay 推进结果不与 existing 共享数组', () => {
    const first = baseInput('habit');
    first.habitIds = ['h1', 'h2'];
    first.completedIds = ['h1'];
    const existing = createDay(first);

    const result = plantDay(baseInput('habit'), existing);
    expect(result.record).not.toBe(existing);
    expect(result.record.habitIds).not.toBe(existing.habitIds);
    expect(result.record.taskIds).not.toBe(existing.taskIds);
    expect(result.record.completedIds).not.toBe(existing.completedIds);

    result.record.habitIds.push('h9');
    result.record.completedIds.push('h2');
    expect(existing.habitIds).toEqual(['h1', 'h2']);
    expect(existing.completedIds).toEqual(['h1']);
  });
});

describe('时间注入与可重复性', () => {
  it('同一 nowMs 多次调用结果完全一致', () => {
    const input = baseInput('habit');
    input.habitIds = ['h1', 'h2'];
    input.completedIds = ['h1'];
    const a = createDay(input);
    const b = createDay(input);
    expect(b).toEqual(a);
    expect(b).not.toBe(a);
    expect(plantDay(input, null).record).toEqual(a);
  });

  it('不同 nowMs 同日推进 updatedAt，dateKey 不变', () => {
    const input = baseInput('task');
    input.taskIds = ['t1'];
    input.completedIds = ['t1'];
    const existing = createDay(input);
    const later = baseInput('task');
    later.nowMs = LATER;
    later.completedIds = ['t1'];
    const result = plantDay(later, existing);
    expect(result.record.dateKey).toBe(TODAY);
    expect(result.record.updatedAt).toBe(LATER);
  });
});

describe('normalizeNote 转发', () => {
  it('与 text.ts 规则一致', () => {
    expect(normalizeNote('  a\nb  ')).toBe('a b');
    expect(normalizeNote('y'.repeat(150)).length).toBe(100);
  });
});
