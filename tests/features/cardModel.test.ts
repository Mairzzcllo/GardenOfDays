import { describe, expect, it } from 'vitest';
import {
  DayRecord,
  DayStatus,
  Settings,
  STAGE_BLOOM,
  createDefaultSettings
} from '../../entry/src/main/ets/data/Dto';
import { buildCardView, CardView } from '../../entry/src/main/ets/features/card/pure/cardModel';

const TODAY: string = '2026-12-03';

function record(dateKey: string, status: DayStatus, flowerId: string = 'daisy',
  colorId: string = 'rose'): DayRecord {
  return {
    dateKey: dateKey,
    mode: 'checkin',
    stage: STAGE_BLOOM,
    status: status,
    flowerId: flowerId,
    colorId: colorId,
    habitIds: [],
    taskIds: [],
    totalCount: 0,
    completedIds: [],
    moodId: null,
    note: '',
    createdAt: 0,
    updatedAt: 0
  };
}

function settingsWithReminder(on: boolean, minutes: number): Settings {
  const settings: Settings = createDefaultSettings();
  settings.reminderOn = on;
  settings.reminderMinutes = minutes;
  return settings;
}

function viewOf(records: DayRecord[], settings: Settings = settingsWithReminder(true, 1290)): CardView {
  return buildCardView({ todayKey: TODAY, records: records, settings: settings });
}

describe('cardModel', () => {
  it('今天没有记录：提示去种花，进度不施压', () => {
    const view: CardView = viewOf([]);
    expect(view.dateLabel).toBe('12 月 3 日 · 周四');
    expect(view.statusText).toBe('今天的花还没种');
    expect(view.planted).toBe(false);
    expect(view.flowerName).toBe('');
    expect(view.monthText).toBe('本月 0 朵');
    expect(view.streakText).toBe('从今天开始');
    expect(view.ctaText).toBe('去种花');
    expect(view.reminderText).toBe('每晚 21:30');
  });

  it('今天已绽放：花名、花色、连续天数与本月朵数', () => {
    const view: CardView = viewOf([
      record('2026-12-02', 'bloomed'),
      record('2026-12-03', 'bloomed')
    ]);
    expect(view.statusText).toBe('今天已绽放');
    expect(view.planted).toBe(true);
    expect(view.flowerName).toBe('白雏菊');
    expect(view.flowerColor).toBe('#F3AAA3');
    expect(view.streakText).toBe('连续 2 天');
    expect(view.monthText).toBe('本月 2 朵');
    expect(view.ctaText).toBe('去看看');
  });

  it('今天生长中：仍算已种；连续天数取昨天', () => {
    const view: CardView = viewOf([
      record('2026-12-02', 'bloomed'),
      record('2026-12-03', 'growing')
    ]);
    expect(view.statusText).toBe('今天正在生长');
    expect(view.planted).toBe(true);
    expect(view.streakText).toBe('已连续 1 天');
    expect(view.ctaText).toBe('去看看');
  });

  it('本月朵数只计绽放/补救，排除枯萎与其他月份', () => {
    const view: CardView = viewOf([
      record('2026-11-30', 'bloomed'),
      record('2026-12-01', 'bloomed'),
      record('2026-12-02', 'withered'),
      record('2026-12-03', 'repaired')
    ]);
    expect(view.monthText).toBe('本月 2 朵');
  });

  it('补救态显示已补救', () => {
    const view: CardView = viewOf([record('2026-12-03', 'repaired')]);
    expect(view.statusText).toBe('今天已补救');
  });

  it('枯萎态显示枯萎文案', () => {
    const view: CardView = viewOf([record('2026-12-03', 'withered')]);
    expect(view.statusText).toBe('今天的花枯萎了');
  });

  it('提醒关闭与自定义时间', () => {
    expect(viewOf([], settingsWithReminder(false, 1290)).reminderText).toBe('提醒未开');
    expect(viewOf([], settingsWithReminder(true, 1320)).reminderText).toBe('每晚 22:00');
  });

  it('未知品种/原色无 hex 时回落鼠尾草绿', () => {
    const view: CardView = viewOf([record('2026-12-03', 'bloomed', 'flower_placeholder', 'rose')]);
    expect(view.flowerColor).toBe('#A4BD82');
  });

  it('未知日期键原样显示，不崩溃', () => {
    const view: CardView = buildCardView({
      todayKey: 'not-a-day',
      records: [],
      settings: settingsWithReminder(false, 1290)
    });
    expect(view.dateLabel).toBe('not-a-day');
  });
});
