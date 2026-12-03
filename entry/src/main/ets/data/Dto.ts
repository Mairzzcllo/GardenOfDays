/**
 * M1 数据契约：DTO、存储键、默认值与 schemaVersion。
 * 本文件只含纯类型与纯函数，不 import 任何系统能力，可被 Vitest 直接测试。
 * 字段定义以 docs/技术路线与约束.md §7 为准。
 */

export type DayMode = 'checkin' | 'habit' | 'task' | 'mood';
export type DayStatus = 'growing' | 'bloomed' | 'withered' | 'repaired';
export type FlowerRarity = 'common' | 'rare';

export interface DayRecord {
  dateKey: string;
  mode: DayMode;
  stage: number;
  status: DayStatus;
  flowerId: string;
  colorId: string;
  habitIds: string[];
  taskIds: string[];
  totalCount: number;
  completedIds: string[];
  moodId: string | null;
  note: string;
  createdAt: number;
  updatedAt: number;
  /** F1 补记：仅“次日宽限内补种昨天”为 true；旧数据/实时种花缺省 false。 */
  late?: boolean;
}

export interface Habit {
  id: string;
  name: string;
  colorId: string;
  enabled: boolean;
  order: number;
  createdAt: number;
}

export interface DailyTask {
  id: string;
  name: string;
  colorId: string;
  enabled: boolean;
  order: number;
  createdAt: number;
}

export interface MoodOption {
  id: string;
  name: string;
  colorId: string;
}

export interface AnimationKeys {
  grow: string;
  idle: string;
  withered: string;
}

/** 领域层只存视觉逻辑键；资源路径由 FlowerVisualCatalog 维护。 */
export interface FlowerDef {
  id: string;
  name: string;
  meaning: string;
  rarity: FlowerRarity;
  glbKey: string;
  lodKeys: string[];
  materialKey: string;
  glowKey: string;
  animKeys: AnimationKeys;
}

export interface CatalogEntry {
  flowerId: string;
  unlocked: boolean;
  firstUnlockedAt: number;
  seen: boolean;
}

export interface Settings {
  currentMode: DayMode;
  habits: Habit[];
  tasks: DailyTask[];
  moodPalette: MoodOption[];
  soundOn: boolean;
  powerSave: boolean;
  onboardingDone: boolean;
  /** F2 每晚提醒；默认关，旧数据缺省按 false。 */
  reminderOn?: boolean;
  /** 提醒时间（本地时区，分钟数 0–1439）；默认 21:30。 */
  reminderMinutes?: number;
  /** 系统提醒 id（设备级）；-1/缺省表示未发布，导入/清除后由本地重挂。 */
  reminderId?: number;
}

export interface WalletEntry {
  at: number;
  delta: number;
  reason: string;
}

export interface Wallet {
  fertilizer: number;
  ledger: WalletEntry[];
}

export interface Meta {
  schemaVersion: number;
  createdAt: number;
  lastOpenAt: number;
}

/** 0 种子 / 1 发芽 / 2 长叶 / 3 花苞 / 4 绽放。 */
export const STAGE_SEED: number = 0;
export const STAGE_SPROUT: number = 1;
export const STAGE_LEAF: number = 2;
export const STAGE_BUD: number = 3;
export const STAGE_BLOOM: number = 4;
export const STAGE_MIN: number = STAGE_SEED;
export const STAGE_MAX: number = STAGE_BLOOM;

/** 当前存储 schema 版本；v2 为 F1 新增可选 late 字段（v1 可读）。 */
export const SCHEMA_VERSION: number = 2;

/** 备注为单行短文本，超长截断（F4/D7 决议：100 → 200）。 */
export const NOTE_MAX_LENGTH: number = 200;
/** 花肥流水只保留最近 200 条，超出丢弃最旧（M2 决议）。 */
export const LEDGER_MAX_ENTRIES: number = 200;
/** 习惯/任务配置上限 5 项，超出按 order 截断（M2 决议）。 */
export const LIST_MAX_COUNT: number = 5;

/** 存储键统一 `god:` 前缀。 */
export class StorageKey {
  static readonly PREFIX: string = 'god:';
  static readonly META: string = 'god:meta';
  static readonly DAYS: string = 'god:days';
  static readonly SETTINGS: string = 'god:settings';
  static readonly WALLET: string = 'god:wallet';
  static readonly CATALOG: string = 'god:catalog';
  static readonly ONBOARDING: string = 'god:onboarding';
  /** AI 回顾设置（含 API Key）：设备级，不进入数据备份。 */
  static readonly AI_SETTINGS: string = 'god:ai_settings';
  /** 已生成的 AI 回顾：派生结果，不进入数据备份。 */
  static readonly AI_REVIEWS: string = 'god:ai_reviews';
}

/** 固定 5 种心情。 */
export const MOOD_JOY: string = 'joy';
export const MOOD_CALM: string = 'calm';
export const MOOD_SAD: string = 'sad';
export const MOOD_ANGRY: string = 'angry';
export const MOOD_TIRED: string = 'tired';

export const DEFAULT_MOOD_PALETTE: MoodOption[] = [
  { id: MOOD_JOY, name: '喜悦', colorId: 'amber' },
  { id: MOOD_CALM, name: '平静', colorId: 'peach' },
  { id: MOOD_SAD, name: '难过', colorId: 'blue' },
  { id: MOOD_ANGRY, name: '生气', colorId: 'coral' },
  { id: MOOD_TIRED, name: '疲惫', colorId: 'violet' }
];

/** 11 色板键；具体色值由视觉层映射。存储与校验用，UI 取色排除重复的绿色。 */
export const MOOD_COLOR_IDS: string[] = [
  'amber', 'blue', 'coral', 'violet', 'mint',
  'peach', 'lilac', 'sky', 'rose', 'sand', 'sage'
];

/**
 * 取色器色板：去掉 mint / sage 两个绿色。
 * 心情页与设置页整体已是绿色调，再出现绿色色块会与界面混淆、且更难分辨。
 * 历史数据里已选绿色的心情仍按原色渲染，取色时会把该色临时补进列表。
 */
export const MOOD_PICKER_COLOR_IDS: string[] = [
  'amber', 'blue', 'coral', 'violet',
  'peach', 'lilac', 'sky', 'rose', 'sand'
];

export function createDefaultSettings(): Settings {
  const palette: MoodOption[] = [];
  for (const mood of DEFAULT_MOOD_PALETTE) {
    palette.push({ id: mood.id, name: mood.name, colorId: mood.colorId });
  }
  return {
    currentMode: 'checkin',
    habits: [],
    tasks: [],
    moodPalette: palette,
    soundOn: true,
    powerSave: false,
    onboardingDone: false,
    reminderOn: false,
    reminderMinutes: 21 * 60 + 30,
    reminderId: -1
  };
}

export function createDefaultWallet(): Wallet {
  return { fertilizer: 0, ledger: [] };
}

export function createDefaultMeta(nowMs: number): Meta {
  return { schemaVersion: SCHEMA_VERSION, createdAt: nowMs, lastOpenAt: nowMs };
}

export function createDefaultCatalog(flowerIds: string[]): CatalogEntry[] {
  const entries: CatalogEntry[] = [];
  for (let i = 0; i < flowerIds.length; i++) {
    entries.push({
      flowerId: flowerIds[i],
      unlocked: false,
      firstUnlockedAt: 0,
      seen: false
    });
  }
  return entries;
}

/** 每日记录集合的持久化形态：dateKey → DayRecord。 */
export class DayRecordStore {
  records: Map<string, DayRecord> = new Map<string, DayRecord>();
}

export function isValidStage(stage: number): boolean {
  return Number.isInteger(stage) && stage >= STAGE_MIN && stage <= STAGE_MAX;
}

export function isDayMode(value: string): boolean {
  return value === 'checkin' || value === 'habit' || value === 'task' || value === 'mood';
}

export function isDayStatus(value: string): boolean {
  return value === 'growing' || value === 'bloomed' || value === 'withered' || value === 'repaired';
}
