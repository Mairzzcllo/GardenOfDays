// 备份包纯逻辑：生成 manifest / 月份 JSON / settings / wallet / catalog / dictionary / CSV / README。
// 不 import @kit.*，不读文件系统；写入与压缩由 data/BackupService.ets 负责。
import {
  CatalogEntry,
  DailyTask,
  DayMode,
  DayRecord,
  DayStatus,
  DEFAULT_MOOD_PALETTE,
  Habit,
  Meta,
  MoodOption,
  SCHEMA_VERSION,
  Settings,
  Wallet,
  WalletEntry
} from './Dto';
import { canonicalFlowerId, FLOWER_DEFS, FlowerContentDef, flowerContentOf } from './FlowerDefs';
import { RepositorySnapshot } from './RepositoryPort';
import { modeLabel, stageLabel, statusLabel } from '../domain/labels';
import { isYearMonth, monthOf } from '../domain/monthKey';
import { sanitizeCatalog, sanitizeDayRecord, sanitizeSettings, sanitizeWallet } from './Migration';

export const BACKUP_FORMAT: string = 'garden-of-days-backup';
export const BACKUP_FORMAT_VERSION: number = 1;
export const BACKUP_FOLDER_PREFIX: string = 'GardenOfDays-backup-';

export interface BackupFile {
  /** 相对备份根目录的路径，统一正斜杠。 */
  path: string;
  content: string;
  /** UTF-8 字节数。 */
  bytes: number;
}

export interface BackupManifestFile {
  path: string;
  bytes: number;
  days?: number;
}

export interface BackupManifestRange {
  firstDayKey: string;
  lastDayKey: string;
}

export interface BackupManifestCounts {
  months: number;
  days: number;
  bloomed: number;
  withered: number;
  repaired: number;
  growing: number;
  catalogUnlocked: number;
}

export interface BackupManifest {
  format: string;
  formatVersion: number;
  appVersion: string;
  schemaVersion: number;
  exportedAt: number;
  exportedAtLocal: string;
  todayKey: string;
  range: BackupManifestRange;
  counts: BackupManifestCounts;
  files: BackupManifestFile[];
  excluded: string[];
}

export interface BackupBuildInput {
  snapshot: RepositorySnapshot;
  appVersion: string;
  todayKey: string;
  nowMs: number;
  /** 本地时区相对 UTC 的分钟数，东八区为 480；显式传入以保证测试可复现。 */
  timezoneOffsetMinutes: number;
}

export interface BackupBuildResult {
  folderName: string;
  /** 含 manifest.json，按写入顺序排列。 */
  files: BackupFile[];
  manifest: BackupManifest;
}

const EXCLUDED: string[] = [
  'settings.onboardingDone',
  'meta.lastOpenAt',
  '3D 模型与贴图（App 自带，不随备份分发）'
];

function pad2(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

function pad4(value: number): string {
  if (value >= 1000) {
    return `${value}`;
  }
  if (value >= 100) {
    return `0${value}`;
  }
  if (value >= 10) {
    return `00${value}`;
  }
  return `000${value}`;
}

/** UTF-8 字节数；JSON/CSV 落盘前用于 manifest.files[].bytes。 */
export function utf8ByteLength(text: string): number {
  let bytes: number = 0;
  for (let i: number = 0; i < text.length; i++) {
    const code: number = text.charCodeAt(i);
    if (code < 0x80) {
      bytes += 1;
    } else if (code < 0x800) {
      bytes += 2;
    } else if (code >= 0xD800 && code <= 0xDBFF && i + 1 < text.length) {
      const next: number = text.charCodeAt(i + 1);
      if (next >= 0xDC00 && next <= 0xDFFF) {
        bytes += 4;
        i += 1;
      } else {
        bytes += 3;
      }
    } else {
      bytes += 3;
    }
  }
  return bytes;
}

function prettyJson(value: Object): string {
  return JSON.stringify(value, null, 2);
}

function formatOffset(offsetMinutes: number): string {
  const sign: string = offsetMinutes >= 0 ? '+' : '-';
  const abs: number = Math.abs(Math.trunc(offsetMinutes));
  return `${sign}${pad2(Math.floor(abs / 60))}:${pad2(abs % 60)}`;
}

function localDate(nowMs: number, offsetMinutes: number): Date {
  return new Date(nowMs + offsetMinutes * 60000);
}

/** 导出时间戳：2026-12-01T15:30:00+08:00。 */
export function formatExportedAtLocal(nowMs: number, offsetMinutes: number): string {
  const date: Date = localDate(nowMs, offsetMinutes);
  const y: number = date.getUTCFullYear();
  const mo: number = date.getUTCMonth() + 1;
  const d: number = date.getUTCDate();
  const h: number = date.getUTCHours();
  const mi: number = date.getUTCMinutes();
  const s: number = date.getUTCSeconds();
  return `${pad4(y)}-${pad2(mo)}-${pad2(d)}T${pad2(h)}:${pad2(mi)}:${pad2(s)}${formatOffset(offsetMinutes)}`;
}

/** 文件夹/文件名：GardenOfDays-backup-2026-12-01_1530。 */
export function backupBaseName(nowMs: number, offsetMinutes: number): string {
  const date: Date = localDate(nowMs, offsetMinutes);
  const y: number = date.getUTCFullYear();
  const mo: number = date.getUTCMonth() + 1;
  const d: number = date.getUTCDate();
  const h: number = date.getUTCHours();
  const mi: number = date.getUTCMinutes();
  return `${BACKUP_FOLDER_PREFIX}${pad4(y)}-${pad2(mo)}-${pad2(d)}_${pad2(h)}${pad2(mi)}`;
}

function csvEscape(value: string): string {
  const text: string = value === null || value === undefined ? '' : value;
  if (text.indexOf(',') >= 0 || text.indexOf('"') >= 0 ||
    text.indexOf('\n') >= 0 || text.indexOf('\r') >= 0) {
    return `"${text.replace(/"/g, '""')}"`;
  }
  return text;
}

function moodNameOf(settings: Settings, moodId: string | null): string {
  if (moodId === null || moodId.length === 0) {
    return '';
  }
  const palette: MoodOption[] = settings.moodPalette.length > 0 ?
    settings.moodPalette : DEFAULT_MOOD_PALETTE;
  for (const mood of palette) {
    if (mood.id === moodId) {
      return mood.name;
    }
  }
  return moodId;
}

function sortedDays(records: DayRecord[]): DayRecord[] {
  const out: DayRecord[] = records.slice();
  out.sort((a: DayRecord, b: DayRecord): number => {
    if (a.dateKey < b.dateKey) {
      return -1;
    }
    if (a.dateKey > b.dateKey) {
      return 1;
    }
    return 0;
  });
  return out;
}

function groupByMonth(records: DayRecord[]): Map<string, DayRecord[]> {
  const groups: Map<string, DayRecord[]> = new Map<string, DayRecord[]>();
  for (const record of sortedDays(records)) {
    const month: string = monthOf(record.dateKey);
    if (month.length === 0) {
      continue;
    }
    const group: DayRecord[] | undefined = groups.get(month);
    if (group === undefined) {
      groups.set(month, [record]);
    } else {
      group.push(record);
    }
  }
  return groups;
}

function sortedMonthKeys(groups: Map<string, DayRecord[]>): string[] {
  const keys: string[] = [];
  groups.forEach((_records: DayRecord[], month: string) => {
    keys.push(month);
  });
  keys.sort();
  return keys;
}

function encodeDayRecord(record: DayRecord): Object {
  return {
    dateKey: record.dateKey,
    mode: record.mode,
    stage: record.stage,
    status: record.status,
    flowerId: record.flowerId,
    colorId: record.colorId,
    habitIds: record.habitIds.slice(),
    taskIds: record.taskIds.slice(),
    totalCount: record.totalCount,
    completedIds: record.completedIds.slice(),
    moodId: record.moodId,
    note: record.note,
    createdAt: record.createdAt,
    updatedAt: record.updatedAt,
    late: record.late === true
  };
}

function encodeMonthFile(month: string, records: DayRecord[]): string {
  const days: Map<string, Object> = new Map<string, Object>();
  for (const record of records) {
    days.set(record.dateKey, encodeDayRecord(record));
  }
  const ordered: Record<string, Object> = {};
  days.forEach((value: Object, key: string) => {
    ordered[key] = value;
  });
  return `{\n  "month": ${JSON.stringify(month)},\n  "days": ${JSON.stringify(ordered, null, 2).replace(/\n/g, '\n  ')}\n}`;
}

function encodeSettings(settings: Settings): string {
  const habits: Object[] = [];
  for (const habit of settings.habits) {
    habits.push({
      id: habit.id,
      name: habit.name,
      colorId: habit.colorId,
      enabled: habit.enabled,
      order: habit.order,
      createdAt: habit.createdAt
    });
  }
  const tasks: Object[] = [];
  for (const task of settings.tasks) {
    tasks.push({
      id: task.id,
      name: task.name,
      colorId: task.colorId,
      enabled: task.enabled,
      order: task.order,
      createdAt: task.createdAt
    });
  }
  const palette: Object[] = [];
  for (const mood of settings.moodPalette) {
    palette.push({ id: mood.id, name: mood.name, colorId: mood.colorId });
  }
  return prettyJson({
    currentMode: settings.currentMode,
    habits: habits,
    tasks: tasks,
    moodPalette: palette,
    soundOn: settings.soundOn,
    powerSave: settings.powerSave,
    onboardingDone: settings.onboardingDone,
    reminderOn: settings.reminderOn === true,
    reminderMinutes: settings.reminderMinutes === undefined ? 1290 : settings.reminderMinutes,
    // 系统提醒 id 是设备级字段，导出固定 -1，导入后由本地重挂。
    reminderId: -1
  });
}

function encodeWallet(wallet: Wallet): string {
  const ledger: Object[] = [];
  for (const entry of wallet.ledger) {
    ledger.push({ at: entry.at, delta: entry.delta, reason: entry.reason });
  }
  return prettyJson({ fertilizer: wallet.fertilizer, ledger: ledger });
}

function encodeCatalog(catalog: CatalogEntry[]): string {
  const sorted: CatalogEntry[] = catalog.slice();
  sorted.sort((a: CatalogEntry, b: CatalogEntry): number => {
    if (a.flowerId < b.flowerId) {
      return -1;
    }
    if (a.flowerId > b.flowerId) {
      return 1;
    }
    return 0;
  });
  const entries: Object[] = [];
  for (const entry of sorted) {
    entries.push({
      flowerId: entry.flowerId,
      unlocked: entry.unlocked,
      firstUnlockedAt: entry.firstUnlockedAt,
      seen: entry.seen
    });
  }
  return prettyJson(entries);
}

function encodeDictionary(settings: Settings): string {
  const flowers: Object[] = [];
  for (const def of FLOWER_DEFS) {
    flowers.push({ id: def.id, name: def.name, meaning: def.meaning, rarity: def.rarity });
  }
  const modes: Object[] = [
    { id: 'checkin', name: '每日打卡' },
    { id: 'habit', name: '自定义习惯' },
    { id: 'task', name: '每日任务' },
    { id: 'mood', name: '心情记录' }
  ];
  const statuses: Object[] = [
    { id: 'growing', name: '生长中' },
    { id: 'bloomed', name: '已绽放' },
    { id: 'withered', name: '已枯萎' },
    { id: 'repaired', name: '已补救' }
  ];
  const stages: Object[] = [
    { value: 0, name: '种子' },
    { value: 1, name: '发芽' },
    { value: 2, name: '长叶' },
    { value: 3, name: '花苞' },
    { value: 4, name: '绽放' }
  ];
  const palette: MoodOption[] = settings.moodPalette.length > 0 ?
    settings.moodPalette : DEFAULT_MOOD_PALETTE;
  const moods: Object[] = [];
  for (const mood of palette) {
    moods.push({ id: mood.id, name: mood.name });
  }
  return prettyJson({
    flowers: flowers,
    modes: modes,
    statuses: statuses,
    stages: stages,
    moods: moods
  });
}

function buildDaysCsv(records: DayRecord[], settings: Settings): string {
  const lines: string[] = [];
  lines.push('dateKey,flowerId,flowerName,colorId,mode,modeLabel,status,statusLabel,stage,stageLabel,' +
    'moodId,moodName,note,completedCount,totalCount,late');
  for (const record of sortedDays(records)) {
    const flower: FlowerContentDef = flowerContentOf(record.flowerId);
    const values: string[] = [
      record.dateKey,
      record.flowerId,
      flower.name,
      record.colorId,
      record.mode,
      modeLabel(record.mode),
      record.status,
      statusLabel(record.status),
      `${record.stage}`,
      stageLabel(record.stage),
      record.moodId === null ? '' : record.moodId,
      moodNameOf(settings, record.moodId),
      record.note,
      `${record.completedIds.length}`,
      `${record.totalCount}`,
      record.late === true ? '1' : '0'
    ];
    const escaped: string[] = [];
    for (const value of values) {
      escaped.push(csvEscape(value));
    }
    lines.push(escaped.join(','));
  }
  // UTF-8 BOM + CRLF：Windows Excel 中文不乱码。
  return '\uFEFF' + lines.join('\r\n');
}

function buildReadme(input: BackupBuildInput, folderName: string): string {
  const lines: string[] = [];
  lines.push('日历花园 · 数据备份');
  lines.push('');
  lines.push(`备份文件夹：${folderName}`);
  lines.push(`导出时间：${formatExportedAtLocal(input.nowMs, input.timezoneOffsetMinutes)}`);
  lines.push(`格式版本：${BACKUP_FORMAT_VERSION}`);
  lines.push(`数据版本 schemaVersion：${SCHEMA_VERSION}`);
  lines.push('');
  lines.push('文件说明：');
  lines.push('- manifest.json：本次备份的清单与统计；');
  lines.push('- days/YYYY-MM.json：按月份保存的全部每日记录，JSON 是恢复数据的唯一权威来源；');
  lines.push('- settings.json / wallet.json / catalog.json：设置、花肥账本与图鉴；');
  lines.push('- dictionary.json：花名、模式、状态、阶段、心情的对照表；');
  lines.push('- days.csv：与 JSON 等价的表格视图，仅用于阅读，不用于恢复。');
  lines.push('');
  lines.push('注意：');
  lines.push('- 备份是明文 ZIP，包含备注与心情，请妥善保管；');
  lines.push('- 3D 模型与贴图由 App 自带，不包含在备份中；');
  lines.push('- 导入时设置中的引导完成标记取本地值，不使用备份中的值。');
  lines.push('');
  return lines.join('\n');
}

function countOf(records: DayRecord[]): BackupManifestCounts {
  const counts: BackupManifestCounts = {
    months: 0,
    days: 0,
    bloomed: 0,
    withered: 0,
    repaired: 0,
    growing: 0,
    catalogUnlocked: 0
  };
  const months: Set<string> = new Set<string>();
  for (const record of records) {
    counts.days += 1;
    const month: string = monthOf(record.dateKey);
    if (month.length > 0) {
      months.add(month);
    }
    if (record.status === 'bloomed') {
      counts.bloomed += 1;
    } else if (record.status === 'withered') {
      counts.withered += 1;
    } else if (record.status === 'repaired') {
      counts.repaired += 1;
    } else if (record.status === 'growing') {
      counts.growing += 1;
    }
  }
  counts.months = months.size;
  return counts;
}

function firstLastDay(records: DayRecord[]): BackupManifestRange {
  let first: string = '';
  let last: string = '';
  for (const record of records) {
    if (record.dateKey.length !== 10) {
      continue;
    }
    if (first.length === 0 || record.dateKey < first) {
      first = record.dateKey;
    }
    if (last.length === 0 || record.dateKey > last) {
      last = record.dateKey;
    }
  }
  return { firstDayKey: first, lastDayKey: last };
}

/**
 * 生成备份包（纯逻辑）。files 含 manifest，顺序固定：
 * manifest.json → days/*.json（月份升序）→ settings/wallet/catalog/dictionary → days.csv → README.txt。
 */
export function buildBackup(input: BackupBuildInput): BackupBuildResult {
  const folderName: string = backupBaseName(input.nowMs, input.timezoneOffsetMinutes);
  const groups: Map<string, DayRecord[]> = groupByMonth(input.snapshot.days);
  const monthKeys: string[] = sortedMonthKeys(groups);

  const dayFiles: BackupFile[] = [];
  const manifestDayFiles: BackupManifestFile[] = [];
  for (const month of monthKeys) {
    const records: DayRecord[] | undefined = groups.get(month);
    const content: string = encodeMonthFile(month, records === undefined ? [] : records);
    const file: BackupFile = {
      path: `days/${month}.json`,
      content: content,
      bytes: utf8ByteLength(content)
    };
    dayFiles.push(file);
    manifestDayFiles.push({
      path: file.path,
      bytes: file.bytes,
      days: records === undefined ? 0 : records.length
    });
  }

  const settingsFile: BackupFile = {
    path: 'settings.json',
    content: encodeSettings(input.snapshot.settings),
    bytes: 0
  };
  settingsFile.bytes = utf8ByteLength(settingsFile.content);
  const walletFile: BackupFile = {
    path: 'wallet.json',
    content: encodeWallet(input.snapshot.wallet),
    bytes: 0
  };
  walletFile.bytes = utf8ByteLength(walletFile.content);
  const catalogFile: BackupFile = {
    path: 'catalog.json',
    content: encodeCatalog(input.snapshot.catalog),
    bytes: 0
  };
  catalogFile.bytes = utf8ByteLength(catalogFile.content);
  const dictionaryFile: BackupFile = {
    path: 'dictionary.json',
    content: encodeDictionary(input.snapshot.settings),
    bytes: 0
  };
  dictionaryFile.bytes = utf8ByteLength(dictionaryFile.content);
  const csvFile: BackupFile = {
    path: 'days.csv',
    content: buildDaysCsv(input.snapshot.days, input.snapshot.settings),
    bytes: 0
  };
  csvFile.bytes = utf8ByteLength(csvFile.content);
  const readmeFile: BackupFile = {
    path: 'README.txt',
    content: buildReadme(input, folderName),
    bytes: 0
  };
  readmeFile.bytes = utf8ByteLength(readmeFile.content);

  const counts: BackupManifestCounts = countOf(input.snapshot.days);
  for (const entry of input.snapshot.catalog) {
    if (entry.unlocked) {
      counts.catalogUnlocked += 1;
    }
  }
  const range: BackupManifestRange = firstLastDay(input.snapshot.days);

  const manifestFiles: BackupManifestFile[] = [];
  for (const entry of manifestDayFiles) {
    manifestFiles.push(entry);
  }
  manifestFiles.push({ path: settingsFile.path, bytes: settingsFile.bytes });
  manifestFiles.push({ path: walletFile.path, bytes: walletFile.bytes });
  manifestFiles.push({ path: catalogFile.path, bytes: catalogFile.bytes });
  manifestFiles.push({ path: dictionaryFile.path, bytes: dictionaryFile.bytes });
  manifestFiles.push({ path: csvFile.path, bytes: csvFile.bytes });
  manifestFiles.push({ path: readmeFile.path, bytes: readmeFile.bytes });

  const manifest: BackupManifest = {
    format: BACKUP_FORMAT,
    formatVersion: BACKUP_FORMAT_VERSION,
    appVersion: input.appVersion,
    schemaVersion: SCHEMA_VERSION,
    exportedAt: input.nowMs,
    exportedAtLocal: formatExportedAtLocal(input.nowMs, input.timezoneOffsetMinutes),
    todayKey: input.todayKey,
    range: range,
    counts: counts,
    files: manifestFiles,
    excluded: EXCLUDED
  };
  const manifestContent: string = prettyJson(manifest);

  const files: BackupFile[] = [];
  files.push({ path: 'manifest.json', content: manifestContent, bytes: utf8ByteLength(manifestContent) });
  for (const file of dayFiles) {
    files.push(file);
  }
  files.push(settingsFile);
  files.push(walletFile);
  files.push(catalogFile);
  files.push(dictionaryFile);
  files.push(csvFile);
  files.push(readmeFile);

  return { folderName: folderName, files: files, manifest: manifest };
}

// ------------------------------------------------------------------ 导入解析（纯逻辑）

export const BACKUP_ERR_NOT_BACKUP: string = 'not-backup';
export const BACKUP_ERR_UNSUPPORTED_FORMAT: string = 'unsupported-format';
export const BACKUP_ERR_NEWER_SCHEMA: string = 'newer-schema';
export const BACKUP_ERR_MISSING_MANIFEST: string = 'missing-manifest';
export const BACKUP_ERR_BAD_MANIFEST: string = 'bad-manifest';
export const BACKUP_ERR_PATH_TRAVERSAL: string = 'path-traversal';
export const BACKUP_ERR_EMPTY: string = 'empty-backup';

export class BackupDataError extends Error {
  readonly code: string;

  constructor(code: string, message: string) {
    super(message);
    this.code = code;
  }
}

export interface BackupParseOptions {
  /** 当前 App 的 SCHEMA_VERSION；备份更高则拒绝。 */
  schemaVersion: number;
  nowMs: number;
  todayKey: string;
  localMeta: Meta;
  localSettings: Settings;
}

export interface BackupRestorePlan {
  snapshot: RepositorySnapshot;
  warnings: string[];
  skippedDays: number;
  unknownFlowers: string[];
  counts: BackupManifestCounts;
}

interface ParsedManifest {
  formatVersion: number;
  schemaVersion: number;
  counts: BackupManifestCounts | null;
  files: BackupManifestFile[];
}

function bad(code: string, message: string): BackupDataError {
  return new BackupDataError(code, message);
}

function asObject(value: Object | null | undefined): Record<string, Object> | null {
  if (value === null || value === undefined || typeof value !== 'object' || Array.isArray(value)) {
    return null;
  }
  return value as Record<string, Object>;
}

function asArray(value: Object | null | undefined): Object[] {
  return Array.isArray(value) ? value as Object[] : [];
}

function readStr(record: Record<string, Object>, key: string): string {
  const value: Object = record[key];
  return typeof value === 'string' ? value as string : '';
}

function readNum(record: Record<string, Object>, key: string): number {
  const value: Object = record[key];
  return typeof value === 'number' && Number.isFinite(value) ? value as number : 0;
}

function readBool(record: Record<string, Object>, key: string, fallback: boolean): boolean {
  const value: Object = record[key];
  return typeof value === 'boolean' ? value as boolean : fallback;
}

function readStrArray(record: Record<string, Object>, key: string): string[] {
  const out: string[] = [];
  for (const item of asArray(record[key])) {
    if (typeof item === 'string') {
      out.push(item as string);
    }
  }
  return out;
}

function safeRelativePath(path: string): boolean {
  if (path.length === 0 || path.indexOf('\\') >= 0 || path.indexOf(':') >= 0 || path.startsWith('/')) {
    return false;
  }
  const segments: string[] = path.split('/');
  for (const segment of segments) {
    if (segment.length === 0 || segment === '.' || segment === '..') {
      return false;
    }
  }
  return true;
}

function narrowHabit(value: Object): Habit {
  const record: Record<string, Object> = value as Record<string, Object>;
  return {
    id: readStr(record, 'id'),
    name: readStr(record, 'name'),
    colorId: readStr(record, 'colorId'),
    enabled: readBool(record, 'enabled', true),
    order: readNum(record, 'order'),
    createdAt: readNum(record, 'createdAt')
  };
}

function narrowTask(value: Object): DailyTask {
  const record: Record<string, Object> = value as Record<string, Object>;
  return {
    id: readStr(record, 'id'),
    name: readStr(record, 'name'),
    colorId: readStr(record, 'colorId'),
    enabled: readBool(record, 'enabled', true),
    order: readNum(record, 'order'),
    createdAt: readNum(record, 'createdAt')
  };
}

function narrowMood(value: Object): MoodOption {
  const record: Record<string, Object> = value as Record<string, Object>;
  return {
    id: readStr(record, 'id'),
    name: readStr(record, 'name'),
    colorId: readStr(record, 'colorId')
  };
}

function narrowSettings(bag: Record<string, Object>): Settings {
  const habits: Habit[] = [];
  for (const item of asArray(bag.habits)) {
    if (asObject(item) !== null) {
      habits.push(narrowHabit(item));
    }
  }
  const tasks: DailyTask[] = [];
  for (const item of asArray(bag.tasks)) {
    if (asObject(item) !== null) {
      tasks.push(narrowTask(item));
    }
  }
  const palette: MoodOption[] = [];
  for (const item of asArray(bag.moodPalette)) {
    if (asObject(item) !== null) {
      palette.push(narrowMood(item));
    }
  }
  return {
    currentMode: readStr(bag, 'currentMode') as DayMode,
    habits: habits,
    tasks: tasks,
    moodPalette: palette,
    soundOn: readBool(bag, 'soundOn', true),
    powerSave: readBool(bag, 'powerSave', false),
    onboardingDone: readBool(bag, 'onboardingDone', false),
    reminderOn: readBool(bag, 'reminderOn', false),
    reminderMinutes: readNum(bag, 'reminderMinutes') > 0 ?
      readNum(bag, 'reminderMinutes') : 21 * 60 + 30,
    reminderId: -1
  };
}

function narrowWallet(bag: Record<string, Object>): Wallet {
  const ledger: WalletEntry[] = [];
  for (const item of asArray(bag.ledger)) {
    const record: Record<string, Object> | null = asObject(item);
    if (record === null) {
      continue;
    }
    ledger.push({
      at: readNum(record, 'at'),
      delta: readNum(record, 'delta'),
      reason: readStr(record, 'reason')
    });
  }
  return { fertilizer: readNum(bag, 'fertilizer'), ledger: ledger };
}

function narrowCatalog(items: Object[]): CatalogEntry[] {
  const out: CatalogEntry[] = [];
  for (const item of items) {
    const record: Record<string, Object> | null = asObject(item);
    if (record === null) {
      continue;
    }
    out.push({
      flowerId: readStr(record, 'flowerId'),
      unlocked: readBool(record, 'unlocked', false),
      firstUnlockedAt: readNum(record, 'firstUnlockedAt'),
      seen: readBool(record, 'seen', false)
    });
  }
  return out;
}

function narrowDayRecord(dateKey: string, value: Object): DayRecord {
  const record: Record<string, Object> = value as Record<string, Object>;
  const moodId: Object = record['moodId'];
  return {
    dateKey: dateKey,
    mode: readStr(record, 'mode') as DayMode,
    stage: readNum(record, 'stage'),
    status: readStr(record, 'status') as DayStatus,
    flowerId: readStr(record, 'flowerId'),
    colorId: readStr(record, 'colorId'),
    habitIds: readStrArray(record, 'habitIds'),
    taskIds: readStrArray(record, 'taskIds'),
    totalCount: readNum(record, 'totalCount'),
    completedIds: readStrArray(record, 'completedIds'),
    moodId: typeof moodId === 'string' ? moodId as string : null,
    note: readStr(record, 'note'),
    createdAt: readNum(record, 'createdAt'),
    updatedAt: readNum(record, 'updatedAt'),
    late: readBool(record, 'late', false)
  };
}

function parseManifest(content: string, options: BackupParseOptions): ParsedManifest {
  let parsed: Object | null = null;
  try {
    parsed = JSON.parse(content) as Object;
  } catch (err) {
    throw bad(BACKUP_ERR_BAD_MANIFEST, 'manifest.json 不是合法 JSON');
  }
  const bag: Record<string, Object> | null = asObject(parsed);
  if (bag === null) {
    throw bad(BACKUP_ERR_BAD_MANIFEST, 'manifest.json 结构非法');
  }
  if (readStr(bag, 'format') !== BACKUP_FORMAT) {
    throw bad(BACKUP_ERR_NOT_BACKUP, '不是日历花园备份');
  }
  const formatVersion: number = readNum(bag, 'formatVersion');
  if (formatVersion !== BACKUP_FORMAT_VERSION) {
    throw bad(BACKUP_ERR_UNSUPPORTED_FORMAT,
      formatVersion > BACKUP_FORMAT_VERSION ? '备份格式更高，请升级 App' : '备份格式非法');
  }
  const schemaVersion: number = readNum(bag, 'schemaVersion');
  if (schemaVersion > options.schemaVersion) {
    throw bad(BACKUP_ERR_NEWER_SCHEMA, '备份来自更高版本的数据结构');
  }
  if (schemaVersion < 1) {
    throw bad(BACKUP_ERR_BAD_MANIFEST, 'manifest.schemaVersion 非法');
  }

  let counts: BackupManifestCounts | null = null;
  const countsBag: Record<string, Object> | null = asObject(bag['counts']);
  if (countsBag !== null) {
    counts = {
      months: readNum(countsBag, 'months'),
      days: readNum(countsBag, 'days'),
      bloomed: readNum(countsBag, 'bloomed'),
      withered: readNum(countsBag, 'withered'),
      repaired: readNum(countsBag, 'repaired'),
      growing: readNum(countsBag, 'growing'),
      catalogUnlocked: readNum(countsBag, 'catalogUnlocked')
    };
  }
  const files: BackupManifestFile[] = [];
  for (const item of asArray(bag['files'])) {
    const record: Record<string, Object> | null = asObject(item);
    if (record === null) {
      continue;
    }
    const path: string = readStr(record, 'path');
    if (!safeRelativePath(path)) {
      throw bad(BACKUP_ERR_PATH_TRAVERSAL, `manifest 文件路径非法：${path}`);
    }
    const entry: BackupManifestFile = {
      path: path,
      bytes: readNum(record, 'bytes')
    };
    if (typeof record['days'] === 'number') {
      entry.days = readNum(record, 'days');
    }
    files.push(entry);
  }
  return { formatVersion: formatVersion, schemaVersion: schemaVersion, counts: counts, files: files };
}

/**
 * 解析已解压的文本文件。files 的 path 可带备份顶层文件夹前缀；
 * manifest 通过 basename 递归定位，不依赖顶层文件夹名。
 */
export function parseBackup(files: BackupFile[], options: BackupParseOptions): BackupRestorePlan {
  if (files.length === 0) {
    throw bad(BACKUP_ERR_MISSING_MANIFEST, '压缩包为空');
  }
  const warnings: string[] = [];
  const byPath: Map<string, string> = new Map<string, string>();
  for (const file of files) {
    if (!safeRelativePath(file.path)) {
      throw bad(BACKUP_ERR_PATH_TRAVERSAL, `文件路径非法：${file.path}`);
    }
    if (byPath.has(file.path)) {
      warnings.push(`重复文件路径，后者覆盖：${file.path}`);
    }
    byPath.set(file.path, file.content);
  }

  const manifestPaths: string[] = [];
  byPath.forEach((_content: string, path: string) => {
    if (path === 'manifest.json' || path.endsWith('/manifest.json')) {
      manifestPaths.push(path);
    }
  });
  if (manifestPaths.length === 0) {
    throw bad(BACKUP_ERR_MISSING_MANIFEST, '未找到 manifest.json');
  }
  if (manifestPaths.length > 1) {
    throw bad(BACKUP_ERR_BAD_MANIFEST, '存在多个 manifest.json');
  }
  const manifestPath: string = manifestPaths[0];
  const manifestContent: string | undefined = byPath.get(manifestPath);
  if (manifestContent === undefined) {
    throw bad(BACKUP_ERR_MISSING_MANIFEST, 'manifest.json 内容缺失');
  }
  const manifest: ParsedManifest = parseManifest(manifestContent, options);
  const rootPrefix: string = manifestPath === 'manifest.json' ?
    '' : manifestPath.substring(0, manifestPath.length - 'manifest.json'.length);

  const relative: Map<string, string> = new Map<string, string>();
  byPath.forEach((content: string, path: string) => {
    if (path === manifestPath) {
      return;
    }
    const key: string = rootPrefix.length > 0 && path.startsWith(rootPrefix) ?
      path.substring(rootPrefix.length) : path;
    if (!safeRelativePath(key)) {
      throw bad(BACKUP_ERR_PATH_TRAVERSAL, `备份内路径非法：${key}`);
    }
    if (relative.has(key)) {
      warnings.push(`解压后路径重复：${key}`);
    }
    relative.set(key, content);
  });

  // manifest 声明的文件必须存在；字节数不符只警告。
  for (const entry of manifest.files) {
    const key: string = rootPrefix.length > 0 && entry.path.startsWith(rootPrefix) ?
      entry.path.substring(rootPrefix.length) : entry.path;
    if (!safeRelativePath(key)) {
      throw bad(BACKUP_ERR_PATH_TRAVERSAL, `manifest 文件路径非法：${key}`);
    }
    const content: string | undefined = relative.get(key);
    if (content === undefined) {
      throw bad(BACKUP_ERR_BAD_MANIFEST, `manifest 声明的文件缺失：${key}`);
    }
    const actual: number = utf8ByteLength(content);
    if (entry.bytes > 0 && entry.bytes !== actual) {
      warnings.push(`文件字节数不符：${key}（声明 ${entry.bytes}，实际 ${actual}）`);
    }
  }

  function requireText(path: string): string {
    const content: string | undefined = relative.get(path);
    if (content === undefined) {
      throw bad(BACKUP_ERR_BAD_MANIFEST, `缺少必需文件：${path}`);
    }
    return content;
  }

  function parseObjectText(path: string): Record<string, Object> {
    const content: string = requireText(path);
    let parsed: Object | null = null;
    try {
      parsed = JSON.parse(content) as Object;
    } catch (err) {
      throw bad(BACKUP_ERR_BAD_MANIFEST, `${path} 不是合法 JSON`);
    }
    const bag: Record<string, Object> | null = asObject(parsed);
    if (bag === null) {
      throw bad(BACKUP_ERR_BAD_MANIFEST, `${path} 结构非法`);
    }
    return bag;
  }

  const settingsBag: Record<string, Object> = parseObjectText('settings.json');
  const settings: Settings = sanitizeSettings(narrowSettings(settingsBag), options.nowMs);
  settings.onboardingDone = options.localSettings.onboardingDone;
  const wallet: Wallet = sanitizeWallet(narrowWallet(parseObjectText('wallet.json')));
  const catalogText: string = requireText('catalog.json');
  let catalogParsed: Object | null = null;
  try {
    catalogParsed = JSON.parse(catalogText) as Object;
  } catch (err) {
    throw bad(BACKUP_ERR_BAD_MANIFEST, 'catalog.json 不是合法 JSON');
  }
  if (!Array.isArray(catalogParsed)) {
    throw bad(BACKUP_ERR_BAD_MANIFEST, 'catalog.json 必须是数组');
  }
  const catalog: CatalogEntry[] = sanitizeCatalog(narrowCatalog(catalogParsed as Object[]));

  const dayFiles: string[] = [];
  relative.forEach((_content: string, path: string) => {
    if (path.startsWith('days/') && path.endsWith('.json')) {
      const month: string = path.substring('days/'.length, path.length - '.json'.length);
      if (!isYearMonth(month) || path !== `days/${month}.json`) {
        throw bad(BACKUP_ERR_BAD_MANIFEST, `月份文件名非法：${path}`);
      }
      dayFiles.push(path);
    }
  });
  if (dayFiles.length === 0) {
    throw bad(BACKUP_ERR_EMPTY, '备份中没有每日记录');
  }
  dayFiles.sort();

  const knownFlowers: Set<string> = new Set<string>();
  for (const def of FLOWER_DEFS) {
    knownFlowers.add(def.id);
  }
  const unknownFlowers: Set<string> = new Set<string>();
  const records: Map<string, DayRecord> = new Map<string, DayRecord>();
  let skippedDays: number = 0;
  let futureDays: number = 0;
  let duplicates: number = 0;

  for (const path of dayFiles) {
    const month: string = path.substring('days/'.length, path.length - '.json'.length);
    const bag: Record<string, Object> = parseObjectText(path);
    if (readStr(bag, 'month') !== month) {
      throw bad(BACKUP_ERR_BAD_MANIFEST, `${path} 的 month 与文件名不一致`);
    }
    const daysBag: Record<string, Object> | null = asObject(bag['days']);
    if (daysBag === null) {
      throw bad(BACKUP_ERR_BAD_MANIFEST, `${path} 缺少 days 对象`);
    }
    const keys: string[] = Object.keys(daysBag);
    for (const key of keys) {
      if (monthOf(key) !== month) {
        skippedDays += 1;
        continue;
      }
      const value: Object = daysBag[key];
      if (asObject(value) === null) {
        skippedDays += 1;
        continue;
      }
      let clean: DayRecord;
      try {
        clean = sanitizeDayRecord(narrowDayRecord(key, value));
      } catch (err) {
        skippedDays += 1;
        continue;
      }
      if (records.has(key)) {
        duplicates += 1;
      }
      records.set(key, clean);
      if (key > options.todayKey) {
        futureDays += 1;
      }
      const flowerId: string = canonicalFlowerId(clean.flowerId);
      if (flowerId !== 'flower_placeholder' && !knownFlowers.has(flowerId)) {
        unknownFlowers.add(clean.flowerId);
      }
    }
  }

  if (records.size === 0) {
    throw bad(BACKUP_ERR_EMPTY, '备份中没有有效的每日记录');
  }

  const days: DayRecord[] = [];
  records.forEach((record: DayRecord) => {
    days.push(record);
  });
  days.sort((a: DayRecord, b: DayRecord): number => {
    if (a.dateKey < b.dateKey) {
      return -1;
    }
    if (a.dateKey > b.dateKey) {
      return 1;
    }
    return 0;
  });

  const counts: BackupManifestCounts = countOf(days);
  for (const entry of catalog) {
    if (entry.unlocked) {
      counts.catalogUnlocked += 1;
    }
  }
  if (manifest.counts !== null && manifest.counts.days !== counts.days) {
    warnings.push(`manifest 记录数不符（声明 ${manifest.counts.days}，实际 ${counts.days}）`);
  }
  if (skippedDays > 0) {
    warnings.push(`跳过 ${skippedDays} 条非法记录`);
  }
  if (duplicates > 0) {
    warnings.push(`${duplicates} 条重复日期记录已由后者覆盖`);
  }
  if (futureDays > 0) {
    warnings.push(`${futureDays} 条未来日期记录已保留`);
  }
  const unknownList: string[] = [];
  unknownFlowers.forEach((flowerId: string) => {
    unknownList.push(flowerId);
  });
  if (unknownList.length > 0) {
    warnings.push(`未知花 id：${unknownList.join(', ')}`);
  }

  const snapshot: RepositorySnapshot = {
    meta: {
      schemaVersion: options.schemaVersion,
      createdAt: options.localMeta.createdAt,
      lastOpenAt: options.nowMs
    },
    days: days,
    settings: settings,
    wallet: wallet,
    catalog: catalog
  };
  return {
    snapshot: snapshot,
    warnings: warnings,
    skippedDays: skippedDays,
    unknownFlowers: unknownList,
    counts: counts
  };
}
