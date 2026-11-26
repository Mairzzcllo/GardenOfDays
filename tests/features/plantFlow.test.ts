import { describe, expect, it } from 'vitest';
import {
  CatalogEntry,
  DayMode,
  DayRecord,
  DailyTask,
  Habit,
  MoodOption,
  Settings,
  Wallet,
  createDefaultCatalog,
  createDefaultSettings
} from '../../entry/src/main/ets/data/Dto';
import { FLOWER_IDS } from '../../entry/src/main/ets/data/FlowerDefs';
import { PlantError } from '../../entry/src/main/ets/domain/planting';
import {
  PlantContext,
  PlantSubmitPlan,
  buildPlantInput,
  colorIdForPlant,
  flowerIdForMode,
  planNoteEdit,
  planPlantSubmit
} from '../../entry/src/main/ets/features/plant/pure/plantFlow';

const NOW: number = new Date(2026, 10, 16, 9, 30, 0).getTime();
const TODAY: string = '2026-11-16';

function habit(
  id: string,
  name: string,
  colorId: string,
  order: number,
  enabled: boolean
): Habit {
  return { id: id, name: name, colorId: colorId, enabled: enabled, order: order, createdAt: NOW };
}

function task(
  id: string,
  name: string,
  colorId: string,
  order: number,
  enabled: boolean
): DailyTask {
  return { id: id, name: name, colorId: colorId, enabled: enabled, order: order, createdAt: NOW };
}

function palette(): MoodOption[] {
  const out: MoodOption[] = [];
  for (const option of createDefaultSettings().moodPalette) {
    out.push({ id: option.id, name: option.name, colorId: option.colorId });
  }
  return out;
}

function makeSettings(
  mode: DayMode,
  habits: Habit[],
  tasks: DailyTask[]
): Settings {
  return {
    currentMode: mode,
    habits: habits,
    tasks: tasks,
    moodPalette: palette(),
    soundOn: true,
    powerSave: false,
    onboardingDone: true
  };
}

function makeRecord(
  dateKey: string,
  mode: DayMode,
  stage: number,
  habitIds: string[],
  taskIds: string[],
  completedIds: string[]
): DayRecord {
  return {
    dateKey: dateKey,
    mode: mode,
    stage: stage,
    status: stage === 4 ? 'bloomed' : 'growing',
    flowerId: 'clover',
    colorId: 'mint',
    habitIds: habitIds,
    taskIds: taskIds,
    totalCount: habitIds.length + taskIds.length,
    completedIds: completedIds,
    moodId: null,
    note: '',
    createdAt: NOW,
    updatedAt: NOW
  };
}

function findEntry(catalog: CatalogEntry[], flowerId: string): CatalogEntry {
  for (const entry of catalog) {
    if (entry.flowerId === flowerId) {
      return entry;
    }
  }
  throw new Error(`missing catalog entry: ${flowerId}`);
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

const THREE_HABITS: Habit[] = [
  habit('h1', '冥想', 'mint', 0, true),
  habit('h2', '跑步', 'sage', 1, true),
  habit('h3', '读书', 'sky', 2, true)
];

const MIXED_HABITS: Habit[] = [
  habit('h3', '读书', 'sky', 2, true),
  habit('h1', '冥想', 'mint', 0, true),
  habit('h2', '跑步', 'sage', 1, false)
];

const TWO_TASKS: DailyTask[] = [
  task('t2', '整理', 'lilac', 1, true),
  task('t1', '复习', 'peach', 0, true)
];

describe('flowerIdForMode', () => {
  it('四模式映射固定花', () => {
    expect(flowerIdForMode('checkin')).toBe('morning_glory');
    expect(flowerIdForMode('habit')).toBe('clover');
    expect(flowerIdForMode('task')).toBe('marigold');
    expect(flowerIdForMode('mood')).toBe('lotus');
  });
});

describe('colorIdForPlant', () => {
  it('checkin 固定 amber', () => {
    const settings: Settings = makeSettings('checkin', [], []);
    expect(colorIdForPlant('checkin', settings, [], null)).toBe('amber');
  });

  it('mood 用心情映射色，未知心情回落首个非空心情色', () => {
    const settings: Settings = makeSettings('mood', [], []);
    expect(colorIdForPlant('mood', settings, [], 'sad')).toBe('blue');
    expect(colorIdForPlant('mood', settings, [], null)).toBe('amber');
    expect(colorIdForPlant('mood', settings, [], 'nope')).toBe('amber');
  });

  it('mood 首个心情色为空时跳到下一个非空色', () => {
    const emptyPalette: MoodOption[] = [
      { id: 'joy', name: '喜悦', colorId: '' },
      { id: 'calm', name: '平静', colorId: 'aqua' }
    ];
    const settings: Settings = {
      currentMode: 'mood',
      habits: [],
      tasks: [],
      moodPalette: emptyPalette,
      soundOn: true,
      powerSave: false,
      onboardingDone: true
    };
    expect(colorIdForPlant('mood', settings, [], null)).toBe('aqua');
  });

  it('habit 取首个已完成项的配置色，其次首个启用项，最后 amber', () => {
    const settings: Settings = makeSettings('habit', MIXED_HABITS, []);
    expect(colorIdForPlant('habit', settings, ['h3', 'h1'], null)).toBe('sky');
    expect(colorIdForPlant('habit', settings, ['unknown'], null)).toBe('mint');
    const disabled: Settings = makeSettings('habit', [habit('h9', '无', 'rose', 0, false)], []);
    expect(colorIdForPlant('habit', disabled, [], null)).toBe('amber');
  });

  it('task 按同一规则选色', () => {
    const settings: Settings = makeSettings('task', [], TWO_TASKS);
    expect(colorIdForPlant('task', settings, ['t1'], null)).toBe('peach');
    expect(colorIdForPlant('task', settings, [], null)).toBe('peach');
    const disabled: Settings = makeSettings('task', [], [task('t9', '无', 'rose', 0, false)]);
    expect(colorIdForPlant('task', disabled, [], null)).toBe('amber');
  });
});

describe('buildPlantInput', () => {
  function ctxOf(
    settings: Settings,
    existing: DayRecord | null,
    completedIds: string[],
    moodId: string | null,
    note: string
  ): PlantContext {
    return {
      settings: settings,
      existing: existing,
      completedIds: completedIds,
      moodId: moodId,
      note: note,
      nowMs: NOW
    };
  }

  it('checkin 快照两侧为空、花为晨光', () => {
    const input = buildPlantInput(ctxOf(makeSettings('checkin', THREE_HABITS, TWO_TASKS), null, [], null, '好'));
    expect(input.mode).toBe('checkin');
    expect(input.flowerId).toBe('morning_glory');
    expect(input.colorId).toBe('amber');
    expect(input.habitIds).toEqual([]);
    expect(input.taskIds).toEqual([]);
    expect(input.moodId).toBeNull();
    expect(input.note).toBe('好');
    expect(input.nowMs).toBe(NOW);
  });

  it('habit 快照按 order 升序取启用项', () => {
    const input = buildPlantInput(
      ctxOf(makeSettings('habit', MIXED_HABITS, TWO_TASKS), null, ['h1'], null, '')
    );
    expect(input.flowerId).toBe('clover');
    expect(input.habitIds).toEqual(['h1', 'h3']);
    expect(input.taskIds).toEqual([]);
    expect(input.completedIds).toEqual(['h1']);
    expect(input.moodId).toBeNull();
  });

  it('task 快照按 order 升序，habit 侧为空', () => {
    const input = buildPlantInput(
      ctxOf(makeSettings('task', THREE_HABITS, TWO_TASKS), null, ['t2'], null, '')
    );
    expect(input.flowerId).toBe('marigold');
    expect(input.taskIds).toEqual(['t1', 't2']);
    expect(input.habitIds).toEqual([]);
    expect(input.completedIds).toEqual(['t2']);
  });

  it('快照最多 5 项', () => {
    const many: Habit[] = [];
    for (let i: number = 6; i >= 0; i--) {
      many.push(habit(`h${i}`, `习惯${i}`, 'mint', i, true));
    }
    const input = buildPlantInput(ctxOf(makeSettings('habit', many, []), null, [], null, ''));
    expect(input.habitIds).toEqual(['h0', 'h1', 'h2', 'h3', 'h4']);
  });

  it('mood 记录 moodId，色取映射', () => {
    const input = buildPlantInput(
      ctxOf(makeSettings('mood', [], []), null, [], 'joy', '开心')
    );
    expect(input.flowerId).toBe('lotus');
    expect(input.colorId).toBe('amber');
    expect(input.moodId).toBe('joy');
    expect(input.habitIds).toEqual([]);
    expect(input.taskIds).toEqual([]);
  });
});

describe('planPlantSubmit', () => {
  function ctxOf(
    settings: Settings,
    existing: DayRecord | null,
    completedIds: string[],
    moodId: string | null
  ): PlantContext {
    return {
      settings: settings,
      existing: existing,
      completedIds: completedIds,
      moodId: moodId,
      note: '',
      nowMs: NOW
    };
  }

  it('checkin 创建：grow full、绽放奖励、解锁晨光', () => {
    const wallet: Wallet = { fertilizer: 3, ledger: [] };
    const catalog: CatalogEntry[] = createDefaultCatalog(FLOWER_IDS);
    const plan: PlantSubmitPlan = planPlantSubmit(
      ctxOf(makeSettings('checkin', [], []), null, [], null),
      wallet,
      catalog,
      []
    );
    expect(plan.result.created).toBe(true);
    expect(plan.result.record.stage).toBe(4);
    expect(plan.grow).toEqual({ dayKey: TODAY, mode: 'full' });
    expect(plan.nextWallet).not.toBeNull();
    expect((plan.nextWallet as Wallet).fertilizer).toBe(4);
    expect((plan.nextWallet as Wallet).ledger[0].reason).toBe('bloom:2026-11-16');
    expect(plan.catalog).not.toBeNull();
    expect(findEntry(plan.catalog as CatalogEntry[], 'morning_glory').unlocked).toBe(true);
    expect(wallet.fertilizer).toBe(3);
    expect(findEntry(catalog, 'morning_glory').unlocked).toBe(false);
  });

  it('habit 部分完成：grow full、无绽放奖励、无解锁', () => {
    const wallet: Wallet = { fertilizer: 3, ledger: [] };
    const plan: PlantSubmitPlan = planPlantSubmit(
      ctxOf(makeSettings('habit', THREE_HABITS, []), null, ['h1'], null),
      wallet,
      createDefaultCatalog(FLOWER_IDS),
      []
    );
    expect(plan.result.record.stage).toBe(2);
    expect(plan.result.record.status).toBe('growing');
    expect(plan.grow).toEqual({ dayKey: TODAY, mode: 'full' });
    expect(plan.nextWallet).toBeNull();
    expect(plan.catalog).toBeNull();
  });

  it('habit 推进到 4：grow stage、解锁三叶、绽放奖励', () => {
    const existing: DayRecord = makeRecord(TODAY, 'habit', 2, ['h1', 'h2', 'h3'], [], ['h1']);
    const wallet: Wallet = { fertilizer: 3, ledger: [] };
    const plan: PlantSubmitPlan = planPlantSubmit(
      ctxOf(makeSettings('habit', THREE_HABITS, []), existing, ['h1', 'h2', 'h3'], null),
      wallet,
      createDefaultCatalog(FLOWER_IDS),
      [existing]
    );
    expect(plan.result.created).toBe(false);
    expect(plan.result.changed).toBe(true);
    expect(plan.result.record.stage).toBe(4);
    expect(plan.grow).toEqual({ dayKey: TODAY, mode: 'stage' });
    expect(plan.nextWallet).not.toBeNull();
    expect(plan.catalog).not.toBeNull();
    expect(findEntry(plan.catalog as CatalogEntry[], 'clover').unlocked).toBe(true);
  });

  it('已完成纪录再次提交：grow null、钱包不再奖励（幂等）', () => {
    const existing: DayRecord = makeRecord(TODAY, 'habit', 4, ['h1', 'h2', 'h3'], [], ['h1', 'h2', 'h3']);
    const wallet: Wallet = {
      fertilizer: 4,
      ledger: [{ at: NOW - 1000, delta: 1, reason: 'bloom:2026-11-16' }]
    };
    const catalog: CatalogEntry[] = createDefaultCatalog(FLOWER_IDS);
    const plan: PlantSubmitPlan = planPlantSubmit(
      ctxOf(makeSettings('habit', THREE_HABITS, []), existing, ['h1', 'h2', 'h3'], null),
      wallet,
      catalog,
      [existing]
    );
    expect(plan.result.changed).toBe(false);
    expect(plan.grow).toBeNull();
    expect(plan.nextWallet).toBeNull();
  });

  it('0 项完成抛 no-progress', () => {
    const settings: Settings = makeSettings('habit', THREE_HABITS, []);
    expect(
      errorCodeOf(() => {
        planPlantSubmit(ctxOf(settings, null, [], null), { fertilizer: 0, ledger: [] },
          createDefaultCatalog(FLOWER_IDS), []);
      })
    ).toBe('no-progress');
  });

  it('无启用习惯抛 empty-snapshot', () => {
    const settings: Settings = makeSettings('habit', [habit('h1', '冥想', 'mint', 0, false)], []);
    expect(
      errorCodeOf(() => {
        planPlantSubmit(ctxOf(settings, null, ['h1'], null), { fertilizer: 0, ledger: [] },
          createDefaultCatalog(FLOWER_IDS), []);
      })
    ).toBe('empty-snapshot');
  });

  it('跨日残留抛 stale-day', () => {
    const stale: DayRecord = makeRecord('2026-11-15', 'habit', 2, ['h1'], [], []);
    expect(
      errorCodeOf(() => {
        planPlantSubmit(ctxOf(makeSettings('habit', THREE_HABITS, []), stale, ['h1'], null),
          { fertilizer: 0, ledger: [] }, createDefaultCatalog(FLOWER_IDS), [stale]);
      })
    ).toBe('stale-day');
  });

  it('mood 创建解锁静莲', () => {
    const plan: PlantSubmitPlan = planPlantSubmit(
      ctxOf(makeSettings('mood', [], []), null, [], 'calm'),
      { fertilizer: 0, ledger: [] },
      createDefaultCatalog(FLOWER_IDS),
      []
    );
    expect(plan.result.record.colorId).toBe('aqua');
    expect(plan.grow).toEqual({ dayKey: TODAY, mode: 'full' });
    expect(findEntry(plan.catalog as CatalogEntry[], 'lotus').unlocked).toBe(true);
  });
});

describe('planNoteEdit', () => {
  function recordWithNote(note: string): DayRecord {
    const record: DayRecord = makeRecord(TODAY, 'checkin', 4, [], [], []);
    record.note = note;
    return record;
  }

  it('备注变化时返回归一后的新记录', () => {
    const record: DayRecord = recordWithNote('旧备注');
    const edited: DayRecord | null = planNoteEdit(record, '  新备注\n第二行  ', NOW + 1000);
    expect(edited).not.toBeNull();
    const next: DayRecord = edited as DayRecord;
    expect(next.note).toBe('新备注 第二行');
    expect(next.updatedAt).toBe(NOW + 1000);
    expect(next.createdAt).toBe(record.createdAt);
    expect(next.stage).toBe(record.stage);
    expect(record.note).toBe('旧备注');
  });

  it('备注未变化返回 null', () => {
    const record: DayRecord = recordWithNote('一样');
    expect(planNoteEdit(record, '  一样 ', NOW + 1000)).toBeNull();
  });

  it('超长备注按码点截断到 100', () => {
    const record: DayRecord = recordWithNote('');
    const long: string = '花'.repeat(120);
    const edited: DayRecord = planNoteEdit(record, long, NOW + 1) as DayRecord;
    expect(edited.note.length).toBe(100);
  });

  it('跨日后不允许改写昨天记录', () => {
    const record: DayRecord = recordWithNote('昨天');
    expect(planNoteEdit(record, '今天才改', NOW + 86400000)).toBeNull();
  });
});
