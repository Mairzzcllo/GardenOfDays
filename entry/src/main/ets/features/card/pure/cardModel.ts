// M8 卡片展示模型纯逻辑：records + settings → CardView。不得 import @kit.*。
// 卡片页只消费这里算好的字符串/布尔值，不自行推导业务。
import { DayRecord, Settings } from '../../../data/Dto';
import { colorwayHexOf, colorwayIdFor } from '../../../data/FlowerColorways';
import { flowerContentOf } from '../../../data/FlowerDefs';
import { assertDayKey, prevDayKey } from '../../../domain/dateKey';
import { monthOf } from '../../../domain/monthKey';
import { computeStreak } from '../../../domain/streak';
import { reminderMinutesOf, reminderTimeLabel } from '../../settings/pure/reminderPlan';

const WEEKDAYS: string[] = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
const FALLBACK_COLOR: string = '#A4BD82';
const TEXT_NOT_PLANTED: string = '今天的花还没种';
const TEXT_GROWING: string = '今天正在生长';
const TEXT_BLOOMED: string = '今天已绽放';
const TEXT_REPAIRED: string = '今天已补救';
const TEXT_WITHERED: string = '今天的花枯萎了';
const TEXT_STREAK_START: string = '从今天开始';
const TEXT_REMINDER_OFF: string = '提醒未开';

export interface CardView {
  dateLabel: string;
  statusText: string;
  flowerName: string;
  flowerColor: string;
  streakText: string;
  monthText: string;
  reminderText: string;
  ctaText: string;
  planted: boolean;
}

export interface CardInput {
  todayKey: string;
  records: DayRecord[];
  settings: Settings;
}

function isDayKey(value: string): boolean {
  try {
    assertDayKey(value);
    return true;
  } catch (err) {
    return false;
  }
}

function dateLabelOf(todayKey: string): string {
  const parts: string[] = todayKey.split('-');
  if (parts.length !== 3) {
    return todayKey;
  }
  const year: number = Number(parts[0]);
  const month: number = Number(parts[1]);
  const day: number = Number(parts[2]);
  if (!Number.isInteger(year) || !Number.isInteger(month) || !Number.isInteger(day) ||
    month < 1 || month > 12 || day < 1 || day > 31) {
    return todayKey;
  }
  const weekday: number = new Date(year, month - 1, day).getDay();
  return `${month} 月 ${day} 日 · ${WEEKDAYS[weekday]}`;
}

function findToday(records: DayRecord[], todayKey: string): DayRecord | null {
  for (const record of records) {
    if (record.dateKey === todayKey) {
      return record;
    }
  }
  return null;
}

function statusOf(record: DayRecord | null): string {
  if (record === null) {
    return TEXT_NOT_PLANTED;
  }
  if (record.status === 'growing') {
    return TEXT_GROWING;
  }
  if (record.status === 'withered') {
    return TEXT_WITHERED;
  }
  if (record.status === 'repaired') {
    return TEXT_REPAIRED;
  }
  return TEXT_BLOOMED;
}

function bloomedInMonth(records: DayRecord[], month: string): number {
  let count: number = 0;
  for (const record of records) {
    if (record.status !== 'bloomed' && record.status !== 'repaired') {
      continue;
    }
    if (monthOf(record.dateKey) === month) {
      count += 1;
    }
  }
  return count;
}

/** 今天已种取今天；未种取昨天；都没有则“从今天开始”（不展示断签）。 */
function streakTextOf(records: DayRecord[], todayKey: string): string {
  const current: number = computeStreak(records, todayKey).current;
  if (current > 0) {
    return `连续 ${current} 天`;
  }
  const previous: number = computeStreak(records, prevDayKey(todayKey)).current;
  if (previous > 0) {
    return `已连续 ${previous} 天`;
  }
  return TEXT_STREAK_START;
}

function flowerColorOf(record: DayRecord | null): string {
  if (record === null) {
    return FALLBACK_COLOR;
  }
  const colorwayId: string = colorwayIdFor(record.flowerId, record.colorId);
  const hex: string = colorwayHexOf(record.flowerId, colorwayId);
  return hex.length > 0 ? `#${hex}` : FALLBACK_COLOR;
}

export function buildCardView(input: CardInput): CardView {
  const todayKey: string = input.todayKey;
  const settings: Settings = input.settings;
  const today: DayRecord | null = findToday(input.records, todayKey);
  const planted: boolean = today !== null;
  const flowerName: string = today === null ? '' : flowerContentOf(today.flowerId).name;
  const minutes: number = reminderMinutesOf(settings);
  const reminderText: string = settings.reminderOn === true ?
    `每晚 ${reminderTimeLabel(minutes)}` : TEXT_REMINDER_OFF;
  const validDayKey: boolean = isDayKey(todayKey);

  return {
    dateLabel: dateLabelOf(todayKey),
    statusText: statusOf(today),
    flowerName: flowerName,
    flowerColor: flowerColorOf(today),
    streakText: validDayKey ? streakTextOf(input.records, todayKey) : TEXT_STREAK_START,
    monthText: validDayKey ? `本月 ${bloomedInMonth(input.records, monthOf(todayKey))} 朵` : '本月 0 朵',
    reminderText: reminderText,
    ctaText: planted ? '去看看' : '去种花',
    planted: planted
  };
}
