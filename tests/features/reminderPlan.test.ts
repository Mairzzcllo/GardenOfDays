import { describe, expect, it } from 'vitest';
import { createDefaultSettings, Settings } from '../../entry/src/main/ets/data/Dto';
import {
  DEFAULT_REMINDER_MINUTES,
  nextReminderAt,
  reminderMinutesOf,
  reminderTimeLabel
} from '../../entry/src/main/ets/features/settings/pure/reminderPlan';

function settingsWith(minutes?: number): Settings {
  const settings: Settings = createDefaultSettings();
  settings.reminderOn = true;
  if (minutes === undefined) {
    delete settings.reminderMinutes;
  } else {
    settings.reminderMinutes = minutes;
  }
  return settings;
}

function at(year: number, month: number, day: number, hour: number, minute: number): number {
  return new Date(year, month - 1, day, hour, minute, 0, 0).getTime();
}

describe('reminderPlan', () => {
  it('缺省/非法分钟回落到 21:30', () => {
    expect(reminderMinutesOf(settingsWith(undefined))).toBe(DEFAULT_REMINDER_MINUTES);
    expect(reminderMinutesOf(settingsWith(-1))).toBe(DEFAULT_REMINDER_MINUTES);
    expect(reminderMinutesOf(settingsWith(24 * 60))).toBe(DEFAULT_REMINDER_MINUTES);
    expect(reminderMinutesOf(settingsWith(Number.NaN))).toBe(DEFAULT_REMINDER_MINUTES);
  });

  it('保留合法分钟并格式化为 HH:MM', () => {
    expect(reminderMinutesOf(settingsWith(0))).toBe(0);
    expect(reminderMinutesOf(settingsWith(1290))).toBe(1290);
    expect(reminderTimeLabel(0)).toBe('00:00');
    expect(reminderTimeLabel(1290)).toBe('21:30');
    expect(reminderTimeLabel(1439)).toBe('23:59');
  });

  it('今天未种且未到点 → 今天 21:30', () => {
    const next: number = nextReminderAt(at(2026, 12, 3, 10, 0), 1290, false);
    expect(new Date(next).getFullYear()).toBe(2026);
    expect(new Date(next).getMonth()).toBe(11);
    expect(new Date(next).getDate()).toBe(3);
    expect(new Date(next).getHours()).toBe(21);
    expect(new Date(next).getMinutes()).toBe(30);
  });

  it('今天未种但已过点 → 明天 21:30', () => {
    const next: number = nextReminderAt(at(2026, 12, 3, 22, 0), 1290, false);
    expect(new Date(next).getDate()).toBe(4);
    expect(new Date(next).getHours()).toBe(21);
  });

  it('今天已种 → 明天，即使还没到点', () => {
    const next: number = nextReminderAt(at(2026, 12, 3, 10, 0), 1290, true);
    expect(new Date(next).getDate()).toBe(4);
    expect(new Date(next).getHours()).toBe(21);
  });

  it('恰好等于提醒时刻 → 明天，避免刚点完又响', () => {
    const next: number = nextReminderAt(at(2026, 12, 3, 21, 30), 1290, false);
    expect(new Date(next).getDate()).toBe(4);
  });

  it('跨月/跨年由 Date 处理', () => {
    const next: number = nextReminderAt(at(2026, 12, 31, 22, 0), 1290, false);
    expect(new Date(next).getFullYear()).toBe(2027);
    expect(new Date(next).getMonth()).toBe(0);
    expect(new Date(next).getDate()).toBe(1);
  });

  it('非法分钟用默认值计算', () => {
    const next: number = nextReminderAt(at(2026, 12, 3, 10, 0), 2000, false);
    expect(new Date(next).getDate()).toBe(3);
    expect(new Date(next).getHours()).toBe(21);
    expect(new Date(next).getMinutes()).toBe(30);
  });
});
