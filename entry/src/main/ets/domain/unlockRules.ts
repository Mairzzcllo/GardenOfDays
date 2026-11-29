// 纯 TS 领域常量：花朵解锁规则表。不得 import ArkUI/3D/Preferences。
import { DayMode } from '../data/Dto';

export type UnlockRuleKind = 'first-mode' | 'streak' | 'mood-combo';

export interface UnlockRule {
  flowerId: string;
  kind: UnlockRuleKind;
  mode: DayMode | null;
  streakDays: number;
  moodId: string | null;
  minStreak: number;
}

/** 顺序与 FLOWER_DEFS / 图鉴网格一致。 */
export const UNLOCK_RULES: UnlockRule[] = [
  {
    flowerId: 'daisy',
    kind: 'first-mode',
    mode: 'checkin',
    streakDays: 0,
    moodId: null,
    minStreak: 0
  },
  {
    flowerId: 'tulip',
    kind: 'mood-combo',
    mode: null,
    streakDays: 0,
    moodId: 'joy',
    minStreak: 3
  },
  {
    flowerId: 'cosmos',
    kind: 'first-mode',
    mode: 'habit',
    streakDays: 0,
    moodId: null,
    minStreak: 0
  },
  {
    flowerId: 'lavender',
    kind: 'first-mode',
    mode: 'task',
    streakDays: 0,
    moodId: null,
    minStreak: 0
  },
  {
    flowerId: 'lily',
    kind: 'first-mode',
    mode: 'mood',
    streakDays: 0,
    moodId: null,
    minStreak: 0
  },
  {
    flowerId: 'camellia',
    kind: 'streak',
    mode: null,
    streakDays: 30,
    moodId: null,
    minStreak: 0
  },
  {
    flowerId: 'forget_me_not',
    kind: 'mood-combo',
    mode: null,
    streakDays: 0,
    moodId: 'calm',
    minStreak: 3
  },
  {
    flowerId: 'sakura',
    kind: 'streak',
    mode: null,
    streakDays: 100,
    moodId: null,
    minStreak: 0
  },
  {
    flowerId: 'bellflower',
    kind: 'mood-combo',
    mode: null,
    streakDays: 0,
    moodId: 'sad',
    minStreak: 3
  }
];
