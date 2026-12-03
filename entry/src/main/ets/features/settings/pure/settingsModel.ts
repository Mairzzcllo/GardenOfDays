// M4 设置纯逻辑：习惯/任务增删改移、模式、心情色、花肥流水。不得 import @kit.*。
import {
  DailyTask,
  DayMode,
  Habit,
  LIST_MAX_COUNT,
  MoodOption,
  Settings,
  Wallet,
  WalletEntry
} from '../../../data/Dto';
import { isMoodColorId } from '../../../domain/mood';

export const NAME_MAX_CODE_POINTS: number = 20;

export type SettingsErrorCode = 'settings-limit' | 'settings-invalid-name' | 'settings-not-found';

export class SettingsError extends Error {
  readonly code: SettingsErrorCode;

  constructor(code: SettingsErrorCode, message: string) {
    super(message);
    this.code = code;
  }
}

export interface HabitPatch {
  name?: string;
  colorId?: string;
  enabled?: boolean;
}

export interface TaskPatch {
  name?: string;
  colorId?: string;
  enabled?: boolean;
}

export interface WalletLedgerRow {
  at: number;
  delta: number;
  reason: string;
  label: string;
}

const LEDGER_LABEL_STARTER: string = '初始赠送';
const LEDGER_LABEL_BLOOM: string = '每日绽放';
const LEDGER_LABEL_REPAIR: string = '断签补救';

function codePointLength(text: string): number {
  let count: number = 0;
  let index: number = 0;
  while (index < text.length) {
    const code: number = text.charCodeAt(index);
    const paired: boolean =
      code >= 0xd800 &&
      code <= 0xdbff &&
      index + 1 < text.length &&
      text.charCodeAt(index + 1) >= 0xdc00 &&
      text.charCodeAt(index + 1) <= 0xdfff;
    index += paired ? 2 : 1;
    count += 1;
  }
  return count;
}

function normalizeName(name: string): string {
  const trimmed: string = typeof name === 'string' ? name.trim() : '';
  if (trimmed.length === 0 || codePointLength(trimmed) > NAME_MAX_CODE_POINTS) {
    throw new SettingsError(
      'settings-invalid-name',
      `Invalid name: expected 1-${NAME_MAX_CODE_POINTS} code points`
    );
  }
  return trimmed;
}

function clonePalette(palette: MoodOption[]): MoodOption[] {
  const out: MoodOption[] = [];
  if (!Array.isArray(palette)) {
    return out;
  }
  for (const option of palette) {
    out.push({ id: option.id, name: option.name, colorId: option.colorId });
  }
  return out;
}

function cloneHabits(habits: Habit[]): Habit[] {
  const out: Habit[] = [];
  if (!Array.isArray(habits)) {
    return out;
  }
  for (const item of habits) {
    out.push({
      id: item.id,
      name: item.name,
      colorId: item.colorId,
      enabled: item.enabled,
      order: item.order,
      createdAt: item.createdAt
    });
  }
  return out;
}

function cloneTasks(tasks: DailyTask[]): DailyTask[] {
  const out: DailyTask[] = [];
  if (!Array.isArray(tasks)) {
    return out;
  }
  for (const item of tasks) {
    out.push({
      id: item.id,
      name: item.name,
      colorId: item.colorId,
      enabled: item.enabled,
      order: item.order,
      createdAt: item.createdAt
    });
  }
  return out;
}

function cloneSettings(settings: Settings): Settings {
  return {
    currentMode: settings.currentMode,
    habits: cloneHabits(settings.habits),
    tasks: cloneTasks(settings.tasks),
    moodPalette: clonePalette(settings.moodPalette),
    soundOn: settings.soundOn,
    powerSave: settings.powerSave,
    onboardingDone: settings.onboardingDone,
    reminderOn: settings.reminderOn === true,
    reminderMinutes: settings.reminderMinutes,
    reminderId: settings.reminderId
  };
}

function indexOfHabit(habits: Habit[], id: string): number {
  for (let i: number = 0; i < habits.length; i++) {
    if (habits[i].id === id) {
      return i;
    }
  }
  return -1;
}

function indexOfTask(tasks: DailyTask[], id: string): number {
  for (let i: number = 0; i < tasks.length; i++) {
    if (tasks[i].id === id) {
      return i;
    }
  }
  return -1;
}

function nextId(prefix: string, existingIds: string[], nowMs: number): string {
  let seq: number = existingIds.length + 1;
  let candidate: string = `${prefix}-${nowMs}-${seq}`;
  while (existingIds.indexOf(candidate) >= 0) {
    seq += 1;
    candidate = `${prefix}-${nowMs}-${seq}`;
  }
  return candidate;
}

function habitIdsOf(habits: Habit[]): string[] {
  const ids: string[] = [];
  for (const item of habits) {
    ids.push(item.id);
  }
  return ids;
}

function taskIdsOf(tasks: DailyTask[]): string[] {
  const ids: string[] = [];
  for (const item of tasks) {
    ids.push(item.id);
  }
  return ids;
}

function assertUnderLimit(count: number): void {
  if (count >= LIST_MAX_COUNT) {
    throw new SettingsError('settings-limit', `List limit is ${LIST_MAX_COUNT}`);
  }
}

function normalizeDelta(delta: number): number {
  if (!Number.isFinite(delta)) {
    return 0;
  }
  return Math.trunc(delta);
}

function clampIndex(index: number, length: number): number {
  if (index < 0) {
    return 0;
  }
  if (index > length - 1) {
    return length - 1;
  }
  return index;
}

export function addHabit(
  settings: Settings,
  name: string,
  colorId: string,
  nowMs: number
): Settings {
  assertUnderLimit(settings.habits.length);
  const normalized: string = normalizeName(name);
  const next: Settings = cloneSettings(settings);
  next.habits.push({
    id: nextId('habit', habitIdsOf(next.habits), nowMs),
    name: normalized,
    colorId: isMoodColorId(colorId) ? colorId : 'amber',
    enabled: true,
    order: next.habits.length,
    createdAt: nowMs
  });
  return next;
}

export function updateHabit(settings: Settings, id: string, patch: HabitPatch): Settings {
  const index: number = indexOfHabit(settings.habits, id);
  if (index < 0) {
    throw new SettingsError('settings-not-found', `Unknown habit id: ${id}`);
  }
  const next: Settings = cloneSettings(settings);
  const target: Habit = next.habits[index];
  const name: string | undefined = patch.name;
  if (name !== undefined) {
    target.name = normalizeName(name);
  }
  const colorId: string | undefined = patch.colorId;
  if (colorId !== undefined && isMoodColorId(colorId)) {
    target.colorId = colorId;
  }
  const enabled: boolean | undefined = patch.enabled;
  if (enabled !== undefined) {
    target.enabled = enabled;
  }
  return next;
}

export function removeHabit(settings: Settings, id: string): Settings {
  if (indexOfHabit(settings.habits, id) < 0) {
    throw new SettingsError('settings-not-found', `Unknown habit id: ${id}`);
  }
  const next: Settings = cloneSettings(settings);
  const kept: Habit[] = [];
  for (const item of next.habits) {
    if (item.id === id) {
      continue;
    }
    item.order = kept.length;
    kept.push(item);
  }
  next.habits = kept;
  return next;
}

export function moveHabit(settings: Settings, id: string, delta: number): Settings {
  const index: number = indexOfHabit(settings.habits, id);
  if (index < 0) {
    throw new SettingsError('settings-not-found', `Unknown habit id: ${id}`);
  }
  const next: Settings = cloneSettings(settings);
  const target: number = clampIndex(index + normalizeDelta(delta), next.habits.length);
  if (target !== index) {
    const moved: Habit[] = next.habits.splice(index, 1);
    next.habits.splice(target, 0, moved[0]);
  }
  for (let i: number = 0; i < next.habits.length; i++) {
    next.habits[i].order = i;
  }
  return next;
}

export function addTask(
  settings: Settings,
  name: string,
  colorId: string,
  nowMs: number
): Settings {
  assertUnderLimit(settings.tasks.length);
  const normalized: string = normalizeName(name);
  const next: Settings = cloneSettings(settings);
  next.tasks.push({
    id: nextId('task', taskIdsOf(next.tasks), nowMs),
    name: normalized,
    colorId: isMoodColorId(colorId) ? colorId : 'amber',
    enabled: true,
    order: next.tasks.length,
    createdAt: nowMs
  });
  return next;
}

export function updateTask(settings: Settings, id: string, patch: TaskPatch): Settings {
  const index: number = indexOfTask(settings.tasks, id);
  if (index < 0) {
    throw new SettingsError('settings-not-found', `Unknown task id: ${id}`);
  }
  const next: Settings = cloneSettings(settings);
  const target: DailyTask = next.tasks[index];
  const name: string | undefined = patch.name;
  if (name !== undefined) {
    target.name = normalizeName(name);
  }
  const colorId: string | undefined = patch.colorId;
  if (colorId !== undefined && isMoodColorId(colorId)) {
    target.colorId = colorId;
  }
  const enabled: boolean | undefined = patch.enabled;
  if (enabled !== undefined) {
    target.enabled = enabled;
  }
  return next;
}

export function removeTask(settings: Settings, id: string): Settings {
  if (indexOfTask(settings.tasks, id) < 0) {
    throw new SettingsError('settings-not-found', `Unknown task id: ${id}`);
  }
  const next: Settings = cloneSettings(settings);
  const kept: DailyTask[] = [];
  for (const item of next.tasks) {
    if (item.id === id) {
      continue;
    }
    item.order = kept.length;
    kept.push(item);
  }
  next.tasks = kept;
  return next;
}

export function moveTask(settings: Settings, id: string, delta: number): Settings {
  const index: number = indexOfTask(settings.tasks, id);
  if (index < 0) {
    throw new SettingsError('settings-not-found', `Unknown task id: ${id}`);
  }
  const next: Settings = cloneSettings(settings);
  const target: number = clampIndex(index + normalizeDelta(delta), next.tasks.length);
  if (target !== index) {
    const moved: DailyTask[] = next.tasks.splice(index, 1);
    next.tasks.splice(target, 0, moved[0]);
  }
  for (let i: number = 0; i < next.tasks.length; i++) {
    next.tasks[i].order = i;
  }
  return next;
}

/** 切换模式只影响之后创建的花；不回溯历史快照。 */
export function setMode(settings: Settings, mode: DayMode): Settings {
  const next: Settings = cloneSettings(settings);
  next.currentMode = mode;
  return next;
}

/**
 * 标记引导完成状态。
 * 重看引导时置 false，外壳重启后按此值决定是否播放引导；不动任何记录。
 */
export function setOnboardingDone(settings: Settings, done: boolean): Settings {
  const next: Settings = cloneSettings(settings);
  next.onboardingDone = done;
  return next;
}

/** 更新心情映射色；非法颜色保持原值，未知心情抛 settings-not-found。 */
export function setMoodColor(settings: Settings, moodId: string, colorId: string): Settings {
  const next: Settings = cloneSettings(settings);
  let found: number = -1;
  for (let i: number = 0; i < next.moodPalette.length; i++) {
    if (next.moodPalette[i].id === moodId) {
      found = i;
      break;
    }
  }
  if (found < 0) {
    throw new SettingsError('settings-not-found', `Unknown mood id: ${moodId}`);
  }
  if (isMoodColorId(colorId)) {
    next.moodPalette[found].colorId = colorId;
  }
  return next;
}

function labelOf(reason: string): string {
  if (reason === 'starter') {
    return LEDGER_LABEL_STARTER;
  }
  if (reason.indexOf('bloom:') === 0) {
    return LEDGER_LABEL_BLOOM;
  }
  if (reason.indexOf('repair:') === 0) {
    return LEDGER_LABEL_REPAIR;
  }
  return reason;
}

/** 流水倒序（最新在前）并映射中文原因；未知原因原样输出。 */
export function ledgerRows(wallet: Wallet): WalletLedgerRow[] {
  const rows: WalletLedgerRow[] = [];
  if (!Array.isArray(wallet.ledger)) {
    return rows;
  }
  for (let i: number = wallet.ledger.length - 1; i >= 0; i--) {
    const item: WalletEntry = wallet.ledger[i];
    rows.push({
      at: item.at,
      delta: item.delta,
      reason: item.reason,
      label: labelOf(item.reason)
    });
  }
  return rows;
}
