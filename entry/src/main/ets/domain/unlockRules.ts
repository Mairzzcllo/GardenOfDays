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

export const UNLOCK_RULES: UnlockRule[] = [
  {
    flowerId: 'morning_glory',
    kind: 'first-mode',
    mode: 'checkin',
    streakDays: 0,
    moodId: null,
    minStreak: 0
  },
  {
    flowerId: 'clover',
    kind: 'first-mode',
    mode: 'habit',
    streakDays: 0,
    moodId: null,
    minStreak: 0
  },
  {
    flowerId: 'marigold',
    kind: 'first-mode',
    mode: 'task',
    streakDays: 0,
    moodId: null,
    minStreak: 0
  },
  {
    flowerId: 'lotus',
    kind: 'first-mode',
    mode: 'mood',
    streakDays: 0,
    moodId: null,
    minStreak: 0
  },
  {
    flowerId: 'sunflower',
    kind: 'streak',
    mode: null,
    streakDays: 7,
    moodId: null,
    minStreak: 0
  },
  {
    flowerId: 'rose',
    kind: 'streak',
    mode: null,
    streakDays: 30,
    moodId: null,
    minStreak: 0
  },
  {
    flowerId: 'moonflower',
    kind: 'streak',
    mode: null,
    streakDays: 100,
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
    flowerId: 'lavender',
    kind: 'mood-combo',
    mode: null,
    streakDays: 0,
    moodId: 'calm',
    minStreak: 3
  },
  {
    flowerId: 'bluebell',
    kind: 'mood-combo',
    mode: null,
    streakDays: 0,
    moodId: 'sad',
    minStreak: 3
  },
  {
    flowerId: 'poppy',
    kind: 'mood-combo',
    mode: null,
    streakDays: 0,
    moodId: 'angry',
    minStreak: 3
  },
  {
    flowerId: 'camellia',
    kind: 'mood-combo',
    mode: null,
    streakDays: 0,
    moodId: 'tired',
    minStreak: 3
  }
];
