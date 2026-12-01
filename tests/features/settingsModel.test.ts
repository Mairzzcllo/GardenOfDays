import { describe, expect, it } from 'vitest';
import {
  DEFAULT_MOOD_PALETTE,
  DailyTask,
  DayMode,
  Habit,
  MoodOption,
  Settings,
  Wallet,
  WalletEntry
} from '../../entry/src/main/ets/data/Dto';
import {
  HabitPatch,
  SettingsError,
  TaskPatch,
  addHabit,
  addTask,
  ledgerRows,
  moveHabit,
  moveTask,
  removeHabit,
  removeTask,
  setMode,
  setMoodColor,
  setOnboardingDone,
  updateHabit,
  updateTask
} from '../../entry/src/main/ets/features/settings/pure/settingsModel';

const NOW: number = new Date(2026, 10, 16, 9, 30, 0).getTime();

function habit(id: string, name: string, order: number, enabled: boolean): Habit {
  return {
    id: id,
    name: name,
    colorId: 'mint',
    enabled: enabled,
    order: order,
    createdAt: NOW
  };
}

function task(id: string, name: string, order: number, enabled: boolean): DailyTask {
  return {
    id: id,
    name: name,
    colorId: 'peach',
    enabled: enabled,
    order: order,
    createdAt: NOW
  };
}

function palette(): MoodOption[] {
  const out: MoodOption[] = [];
  for (const option of DEFAULT_MOOD_PALETTE) {
    out.push({ id: option.id, name: option.name, colorId: option.colorId });
  }
  return out;
}

function settingsWith(habits: Habit[], tasks: DailyTask[]): Settings {
  return {
    currentMode: 'checkin',
    habits: habits,
    tasks: tasks,
    moodPalette: palette(),
    soundOn: true,
    powerSave: false,
    onboardingDone: true
  };
}

function fiveHabits(): Habit[] {
  const out: Habit[] = [];
  for (let i: number = 0; i < 5; i++) {
    out.push(habit(`h${i}`, `习惯${i}`, i, true));
  }
  return out;
}

function errorCodeOf(run: () => void): string {
  try {
    run();
  } catch (error) {
    if (error instanceof SettingsError) {
      return error.code;
    }
    throw error;
  }
  return 'no-error';
}

function ordersOf(items: Habit[] | DailyTask[]): number[] {
  const out: number[] = [];
  for (const item of items) {
    out.push(item.order);
  }
  return out;
}

function idsOf(items: Habit[] | DailyTask[]): string[] {
  const out: string[] = [];
  for (const item of items) {
    out.push(item.id);
  }
  return out;
}

describe('addHabit', () => {
  it('追加到末尾并保持 order 连续', () => {
    const base: Settings = settingsWith([habit('h0', '冥想', 0, true)], []);
    const next: Settings = addHabit(base, '  跑步  ', 'sage', NOW);
    expect(next.habits.length).toBe(2);
    expect(next.habits[1].name).toBe('跑步');
    expect(next.habits[1].colorId).toBe('sage');
    expect(next.habits[1].enabled).toBe(true);
    expect(next.habits[1].order).toBe(1);
    expect(next.habits[1].createdAt).toBe(NOW);
    expect(ordersOf(next.habits)).toEqual([0, 1]);
    expect(base.habits.length).toBe(1);
  });

  it('id 唯一且不改入参', () => {
    const base: Settings = settingsWith([], []);
    const first: Settings = addHabit(base, 'a', 'mint', NOW);
    const second: Settings = addHabit(first, 'b', 'mint', NOW);
    expect(idsOf(first.habits)).not.toEqual(idsOf(second.habits));
    expect(base.habits.length).toBe(0);
  });

  it('超过 5 项抛 settings-limit', () => {
    const base: Settings = settingsWith(fiveHabits(), []);
    expect(errorCodeOf(() => addHabit(base, '第六', 'mint', NOW))).toBe('settings-limit');
  });

  it('名称空白或超 20 码点抛 settings-invalid-name', () => {
    const base: Settings = settingsWith([], []);
    expect(errorCodeOf(() => addHabit(base, '   ', 'mint', NOW))).toBe('settings-invalid-name');
    expect(errorCodeOf(() => addHabit(base, '花'.repeat(21), 'mint', NOW)))
      .toBe('settings-invalid-name');
    expect(addHabit(base, '花'.repeat(20), 'mint', NOW).habits[0].name.length).toBe(20);
  });

  it('新增时非法颜色回落 amber', () => {
    const base: Settings = settingsWith([], []);
    expect(addHabit(base, '跑步', 'not-a-color', NOW).habits[0].colorId).toBe('amber');
    expect(addTask(base, '阅读', 'not-a-color', NOW).tasks[0].colorId).toBe('amber');
  });
});

describe('updateHabit', () => {
  it('patch 只改提供的字段', () => {
    const base: Settings = settingsWith([habit('h0', '冥想', 0, true)], []);
    const patch: HabitPatch = { name: ' 早睡 ', enabled: false };
    const next: Settings = updateHabit(base, 'h0', patch);
    expect(next.habits[0].name).toBe('早睡');
    expect(next.habits[0].enabled).toBe(false);
    expect(next.habits[0].colorId).toBe('mint');
    expect(base.habits[0].name).toBe('冥想');
  });

  it('非法颜色保持不变', () => {
    const base: Settings = settingsWith([habit('h0', '冥想', 0, true)], []);
    const next: Settings = updateHabit(base, 'h0', { colorId: 'not-a-color' });
    expect(next.habits[0].colorId).toBe('mint');
  });

  it('合法颜色生效', () => {
    const base: Settings = settingsWith([habit('h0', '冥想', 0, true)], []);
    expect(updateHabit(base, 'h0', { colorId: 'rose' }).habits[0].colorId).toBe('rose');
  });

  it('未知 id 抛 settings-not-found', () => {
    const base: Settings = settingsWith([habit('h0', '冥想', 0, true)], []);
    expect(errorCodeOf(() => updateHabit(base, 'nope', { name: 'x' })))
      .toBe('settings-not-found');
  });

  it('非法名称抛 settings-invalid-name', () => {
    const base: Settings = settingsWith([habit('h0', '冥想', 0, true)], []);
    expect(errorCodeOf(() => updateHabit(base, 'h0', { name: '  ' })))
      .toBe('settings-invalid-name');
  });
});

describe('removeHabit / moveHabit', () => {
  it('删除后 order 重排 0..n-1', () => {
    const base: Settings = settingsWith(fiveHabits(), []);
    const next: Settings = removeHabit(base, 'h1');
    expect(idsOf(next.habits)).toEqual(['h0', 'h2', 'h3', 'h4']);
    expect(ordersOf(next.habits)).toEqual([0, 1, 2, 3]);
    expect(base.habits.length).toBe(5);
  });

  it('未知 id 抛 settings-not-found', () => {
    const base: Settings = settingsWith(fiveHabits(), []);
    expect(errorCodeOf(() => removeHabit(base, 'nope'))).toBe('settings-not-found');
    expect(errorCodeOf(() => moveHabit(base, 'nope', 1))).toBe('settings-not-found');
  });

  it('上/下移交换位置并保持 order 连续', () => {
    const base: Settings = settingsWith([habit('a', 'A', 0, true), habit('b', 'B', 1, true),
      habit('c', 'C', 2, true)], []);
    const down: Settings = moveHabit(base, 'a', 1);
    expect(idsOf(down.habits)).toEqual(['b', 'a', 'c']);
    expect(ordersOf(down.habits)).toEqual([0, 1, 2]);

    const up: Settings = moveHabit(base, 'c', -1);
    expect(idsOf(up.habits)).toEqual(['a', 'c', 'b']);

    const clampTop: Settings = moveHabit(base, 'a', -5);
    expect(idsOf(clampTop.habits)).toEqual(['a', 'b', 'c']);

    const clampBottom: Settings = moveHabit(base, 'c', 5);
    expect(idsOf(clampBottom.habits)).toEqual(['a', 'b', 'c']);
    expect(base.habits[0].id).toBe('a');
  });
});

describe('task 等价操作', () => {
  it('add/update/remove/move 与习惯一致', () => {
    const base: Settings = settingsWith([], [task('t0', '复习', 0, true)]);
    const added: Settings = addTask(base, ' 整理 ', 'lilac', NOW);
    expect(idsOf(added.tasks).length).toBe(2);
    expect(added.tasks[1].name).toBe('整理');
    expect(ordersOf(added.tasks)).toEqual([0, 1]);

    const addedId: string = added.tasks[1].id;

    const patch: TaskPatch = { enabled: false };
    const updated: Settings = updateTask(added, 't0', patch);
    expect(updated.tasks[0].enabled).toBe(false);
    expect(updated.tasks[1].enabled).toBe(true);

    const moved: Settings = moveTask(updated, addedId, -1);
    expect(moved.tasks[0].id).toBe(addedId);
    expect(ordersOf(moved.tasks)).toEqual([0, 1]);

    const removed: Settings = removeTask(moved, addedId);
    expect(idsOf(removed.tasks)).toEqual(['t0']);
    expect(ordersOf(removed.tasks)).toEqual([0]);
  });

  it('上限与名称校验同样适用', () => {
    const full: DailyTask[] = [];
    for (let i: number = 0; i < 5; i++) {
      full.push(task(`t${i}`, `任务${i}`, i, true));
    }
    const base: Settings = settingsWith([], full);
    expect(errorCodeOf(() => addTask(base, '第六', 'mint', NOW))).toBe('settings-limit');
    expect(errorCodeOf(() => addTask(settingsWith([], []), '', 'mint', NOW)))
      .toBe('settings-invalid-name');
    expect(errorCodeOf(() => updateTask(base, 'nope', { name: 'x' })))
      .toBe('settings-not-found');
    expect(errorCodeOf(() => removeTask(base, 'nope'))).toBe('settings-not-found');
    expect(errorCodeOf(() => moveTask(base, 'nope', 1))).toBe('settings-not-found');
  });
});

describe('setMode', () => {
  it('切换模式返回新对象', () => {
    const base: Settings = settingsWith([], []);
    const next: Settings = setMode(base, 'mood');
    expect(next.currentMode).toBe('mood');
    expect(base.currentMode).toBe('checkin');
  });

  it('四模式均可设置', () => {
    const modes: DayMode[] = ['checkin', 'habit', 'task', 'mood'];
    for (const mode of modes) {
      expect(setMode(settingsWith([], []), mode).currentMode).toBe(mode);
    }
  });
});

describe('setOnboardingDone', () => {
  it('置 false 后其余字段不变，且不修改原对象', () => {
    const base: Settings = setMode(settingsWith([habit('h1', '喝水', 0, true)], []), 'habit');
    const done: Settings = setOnboardingDone(base, true);
    const replayed: Settings = setOnboardingDone(done, false);
    expect(replayed.onboardingDone).toBe(false);
    expect(replayed.currentMode).toBe('habit');
    expect(replayed.habits.length).toBe(1);
    expect(done.onboardingDone).toBe(true);
  });

  it('习惯/任务/心情调色板为新数组，改一处不影响旧值', () => {
    const base: Settings = settingsWith([], []);
    const next: Settings = setOnboardingDone(base, false);
    next.habits.push(habit('h2', '散步', 0, true));
    next.moodPalette[0].colorId = 'rose';
    expect(base.habits.length).toBe(0);
    expect(base.moodPalette[0].colorId).not.toBe('rose');
  });
});

describe('setMoodColor', () => {  it('更新指定心情颜色', () => {
    const base: Settings = settingsWith([], []);
    const next: Settings = setMoodColor(base, 'joy', 'rose');
    const joy: MoodOption = next.moodPalette[0];
    expect(joy.id).toBe('joy');
    expect(joy.colorId).toBe('rose');
    expect(base.moodPalette[0].colorId).toBe('amber');
    expect(next.moodPalette.length).toBe(5);
  });

  it('非法颜色保持原值', () => {
    const base: Settings = settingsWith([], []);
    const next: Settings = setMoodColor(base, 'joy', 'nope');
    expect(next.moodPalette[0].colorId).toBe('amber');
  });

  it('未知心情抛 settings-not-found', () => {
    const base: Settings = settingsWith([], []);
    expect(errorCodeOf(() => setMoodColor(base, 'nope', 'rose'))).toBe('settings-not-found');
  });
});

describe('ledgerRows', () => {
  it('倒序并映射中文原因', () => {
    const ledger: WalletEntry[] = [
      { at: 1, delta: 3, reason: 'starter' },
      { at: 2, delta: 1, reason: 'bloom:2026-11-15' },
      { at: 3, delta: -2, reason: 'repair:2026-11-14' },
      { at: 4, delta: 1, reason: 'other' }
    ];
    const wallet: Wallet = { fertilizer: 3, ledger: ledger };
    const rows = ledgerRows(wallet);
    expect(rows.length).toBe(4);
    expect(rows[0].at).toBe(4);
    expect(rows[0].label).toBe('other');
    expect(rows[1].label).toBe('断签补救');
    expect(rows[2].label).toBe('每日绽放');
    expect(rows[3].label).toBe('初始赠送');
    expect(rows[1].delta).toBe(-2);
    expect(rows[1].reason).toBe('repair:2026-11-14');
  });

  it('空流水返回空数组', () => {
    expect(ledgerRows({ fertilizer: 0, ledger: [] })).toEqual([]);
  });
});
