/**
 * 纯 TS 数据清洗与迁移：不 import 任何 @kit.*，可被 Vitest 直接测试。
 * 输入是已用 JSON.parse 收窄过的 DTO，输出一定是合法 DTO。
 * 结构性字段（dateKey/stage）无法安全推测，非法时抛 REPO_ERR_INVALID_DTO；
 * 枚举/数组/数值/字符串就地修正（mode/status 回落 checkin/growing），避免静默丢整条记录。
 */
import {
  CatalogEntry,
  DailyTask,
  DEFAULT_MOOD_PALETTE,
  DayMode,
  DayRecord,
  DayStatus,
  Habit,
  isDayMode,
  isDayStatus,
  isValidStage,
  LIST_MAX_COUNT,
  Meta,
  MoodOption,
  MOOD_COLOR_IDS,
  SCHEMA_VERSION,
  Settings,
  Wallet,
  WalletEntry
} from './Dto';
import { assertDayKey } from '../domain/dateKey';
import { normalizeNote, trimLedger } from '../domain/text';
import { REPO_ERR_INVALID_DTO, RepositoryError } from './RepositoryPort';

const MAX_LIST_ITEMS: number = LIST_MAX_COUNT;

function isPlainObject(value: Object): boolean {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

function asString(value: string): string {
  return typeof value === 'string' ? value : '';
}

function asBoolean(value: boolean, fallback: boolean): boolean {
  return typeof value === 'boolean' ? value : fallback;
}

/** 截断为整数；非数字/非有限值/负数一律回落。 */
function asNonNegativeInt(value: number, fallback: number): number {
  if (typeof value !== 'number' || !Number.isFinite(value)) {
    return fallback;
  }
  const truncated: number = Math.trunc(value);
  return truncated < 0 ? fallback : truncated;
}

/** 截断为整数；允许负数（花肥账本 delta）。 */
function asInt(value: number, fallback: number): number {
  if (typeof value !== 'number' || !Number.isFinite(value)) {
    return fallback;
  }
  return Math.trunc(value);
}

function asStringArray(value: string[]): string[] {
  const out: string[] = [];
  if (!Array.isArray(value)) {
    return out;
  }
  for (const item of value) {
    if (typeof item === 'string') {
      out.push(item);
    }
  }
  return out;
}

function copyMoodPalette(input: MoodOption[]): MoodOption[] {
  const out: MoodOption[] = [];
  for (const item of input) {
    out.push({ id: item.id, name: item.name, colorId: item.colorId });
  }
  return out;
}

function sanitizeHabits(input: Habit[], nowMs: number): Habit[] {
  const out: Habit[] = [];
  if (!Array.isArray(input)) {
    return out;
  }
  for (const item of input) {
    if (out.length >= MAX_LIST_ITEMS) {
      break;
    }
    if (!isPlainObject(item)) {
      continue;
    }
    out.push({
      id: asString(item.id),
      name: asString(item.name),
      colorId: asString(item.colorId),
      enabled: asBoolean(item.enabled, true),
      order: out.length,
      createdAt: asNonNegativeInt(item.createdAt, nowMs)
    });
  }
  return out;
}

function sanitizeTasks(input: DailyTask[], nowMs: number): DailyTask[] {
  const out: DailyTask[] = [];
  if (!Array.isArray(input)) {
    return out;
  }
  for (const item of input) {
    if (out.length >= MAX_LIST_ITEMS) {
      break;
    }
    if (!isPlainObject(item)) {
      continue;
    }
    out.push({
      id: asString(item.id),
      name: asString(item.name),
      colorId: asString(item.colorId),
      enabled: asBoolean(item.enabled, true),
      order: out.length,
      createdAt: asNonNegativeInt(item.createdAt, nowMs)
    });
  }
  return out;
}

function defaultMoodColorOf(moodId: string): string {
  for (const option of DEFAULT_MOOD_PALETTE) {
    if (option.id === moodId) {
      return option.colorId;
    }
  }
  return DEFAULT_MOOD_PALETTE[0].colorId;
}

function sanitizeMoodPalette(input: MoodOption[]): MoodOption[] {
  const out: MoodOption[] = [];
  if (Array.isArray(input)) {
    for (const item of input) {
      if (!isPlainObject(item)) {
        continue;
      }
      const id: string = asString(item.id);
      if (id === '') {
        continue;
      }
      const colorId: string = asString(item.colorId);
      out.push({
        id: id,
        name: asString(item.name),
        colorId: MOOD_COLOR_IDS.indexOf(colorId) >= 0 ? colorId : defaultMoodColorOf(id)
      });
    }
  }
  if (out.length === 0) {
    return copyMoodPalette(DEFAULT_MOOD_PALETTE);
  }
  return out;
}

export function sanitizeSettings(input: Settings, nowMs: number): Settings {
  const currentMode: DayMode = isDayMode(input.currentMode) ? input.currentMode : 'checkin';
  const out: Settings = {
    currentMode: currentMode,
    habits: sanitizeHabits(input.habits, nowMs),
    tasks: sanitizeTasks(input.tasks, nowMs),
    moodPalette: sanitizeMoodPalette(input.moodPalette),
    soundOn: asBoolean(input.soundOn, true),
    powerSave: asBoolean(input.powerSave, false),
    onboardingDone: asBoolean(input.onboardingDone, false),
    reminderOn: asBoolean(input.reminderOn, false),
    reminderMinutes: asNonNegativeInt(input.reminderMinutes, 21 * 60 + 30),
    reminderId: asInt(input.reminderId, -1)
  };
  return out;
}

function invalidDto(message: string): RepositoryError {
  return new RepositoryError(REPO_ERR_INVALID_DTO, message);
}

export function sanitizeDayRecord(input: DayRecord): DayRecord {
  let dateKey: string = '';
  try {
    dateKey = assertDayKey(asString(input.dateKey));
  } catch (err) {
    throw invalidDto(`invalid dateKey: ${(err as Error).message}`);
  }
  if (!isValidStage(input.stage)) {
    throw invalidDto(`invalid stage: ${input.stage}`);
  }
  const mode: DayMode = isDayMode(input.mode) ? input.mode : 'checkin';
  const status: DayStatus = isDayStatus(input.status) ? input.status : 'growing';
  const moodId: string | null = typeof input.moodId === 'string' ? input.moodId : null;
  const out: DayRecord = {
    dateKey: dateKey,
    mode: mode,
    stage: input.stage,
    status: status,
    flowerId: asString(input.flowerId),
    colorId: asString(input.colorId),
    habitIds: asStringArray(input.habitIds),
    taskIds: asStringArray(input.taskIds),
    totalCount: asNonNegativeInt(input.totalCount, 0),
    completedIds: asStringArray(input.completedIds),
    moodId: moodId,
    note: normalizeNote(asString(input.note)),
    createdAt: asNonNegativeInt(input.createdAt, 0),
    updatedAt: asNonNegativeInt(input.updatedAt, 0)
  };
  if (input.late === true) {
    out.late = true;
  }
  return out;
}

export function sanitizeWallet(input: Wallet): Wallet {
  const ledger: WalletEntry[] = [];
  const rawLedger: WalletEntry[] = input.ledger;
  if (Array.isArray(rawLedger)) {
    for (const item of rawLedger) {
      if (!isPlainObject(item)) {
        continue;
      }
      ledger.push({
        at: asNonNegativeInt(item.at, 0),
        delta: asInt(item.delta, 0),
        reason: asString(item.reason)
      });
    }
  }
  const out: Wallet = {
    fertilizer: asNonNegativeInt(input.fertilizer, 0),
    ledger: trimLedger(ledger)
  };
  return out;
}

export function sanitizeCatalog(input: CatalogEntry[]): CatalogEntry[] {
  const out: CatalogEntry[] = [];
  if (!Array.isArray(input)) {
    return out;
  }
  for (const item of input) {
    if (!isPlainObject(item)) {
      continue;
    }
    const flowerId: string = asString(item.flowerId);
    if (flowerId === '') {
      continue;
    }
    out.push({
      flowerId: flowerId,
      unlocked: asBoolean(item.unlocked, false),
      firstUnlockedAt: asNonNegativeInt(item.firstUnlockedAt, 0),
      seen: asBoolean(item.seen, false)
    });
  }
  return out;
}

/** v1 无字段变更：只保证版本号与时间戳合法；更高版本视为不可读。 */
export function migrateMeta(input: Meta, nowMs: number): Meta {
  const version: number = asNonNegativeInt(input.schemaVersion, 0);
  if (version > SCHEMA_VERSION) {
    throw invalidDto('schema newer than app');
  }
  const out: Meta = {
    schemaVersion: SCHEMA_VERSION,
    createdAt: asNonNegativeInt(input.createdAt, nowMs),
    lastOpenAt: asNonNegativeInt(input.lastOpenAt, nowMs)
  };
  return out;
}

/** 持久化形态固定为 dateKey → DayRecord 的 JSON 对象，按 dateKey 升序输出。 */
export function encodeDays(records: DayRecord[]): string {
  const byKey: Map<string, DayRecord> = new Map<string, DayRecord>();
  for (const record of records) {
    byKey.set(record.dateKey, record);
  }
  const keys: string[] = [];
  byKey.forEach((_record: DayRecord, key: string) => {
    keys.push(key);
  });
  keys.sort();

  const parts: string[] = [];
  for (const key of keys) {
    const record: DayRecord | undefined = byKey.get(key);
    if (record === undefined) {
      continue;
    }
    parts.push(`${JSON.stringify(key)}:${JSON.stringify(record)}`);
  }
  return `{${parts.join(',')}}`;
}

function readString(record: Record<string, Object>, key: string): string {
  const value: Object = record[key];
  return typeof value === 'string' ? value as string : '';
}

function readNumber(record: Record<string, Object>, key: string): number {
  const value: Object = record[key];
  return typeof value === 'number' ? value as number : 0;
}

function readBoolean(record: Record<string, Object>, key: string): boolean {
  const value: Object = record[key];
  return typeof value === 'boolean' ? value as boolean : false;
}

function readNullableString(record: Record<string, Object>, key: string): string | null {
  const value: Object = record[key];
  return typeof value === 'string' ? value as string : null;
}

function readStringArray(record: Record<string, Object>, key: string): string[] {
  const out: string[] = [];
  const value: Object = record[key];
  if (!Array.isArray(value)) {
    return out;
  }
  const items: Object[] = value as Object[];
  for (const item of items) {
    if (typeof item === 'string') {
      out.push(item as string);
    }
  }
  return out;
}

function narrowDayRecord(dateKey: string, value: Object): DayRecord {
  const record: Record<string, Object> = value as Record<string, Object>;
  const out: DayRecord = {
    dateKey: dateKey,
    mode: readString(record, 'mode') as DayMode,
    stage: readNumber(record, 'stage'),
    status: readString(record, 'status') as DayStatus,
    flowerId: readString(record, 'flowerId'),
    colorId: readString(record, 'colorId'),
    habitIds: readStringArray(record, 'habitIds'),
    taskIds: readStringArray(record, 'taskIds'),
    totalCount: readNumber(record, 'totalCount'),
    completedIds: readStringArray(record, 'completedIds'),
    moodId: readNullableString(record, 'moodId'),
    note: readString(record, 'note'),
    createdAt: readNumber(record, 'createdAt'),
    updatedAt: readNumber(record, 'updatedAt')
  };
  if (readBoolean(record, 'late')) {
    out.late = true;
  }
  return out;
}

/** 逐项收窄并校验；坏项跳过，好项保留（例如旧版本残留或手工改坏的键）。 */
export function decodeDays(raw: Object | null): DayRecord[] {
  const out: DayRecord[] = [];
  if (raw === null || typeof raw !== 'object' || Array.isArray(raw)) {
    return out;
  }
  const bag: Record<string, Object> = raw as Record<string, Object>;
  const keys: string[] = Object.keys(bag);
  for (const key of keys) {
    const value: Object = bag[key];
    if (value === null || typeof value !== 'object' || Array.isArray(value)) {
      continue;
    }
    try {
      out.push(sanitizeDayRecord(narrowDayRecord(key, value)));
    } catch (err) {
      continue;
    }
  }
  return out;
}

export function encodeJson(value: Object): string {
  return JSON.stringify(value);
}
