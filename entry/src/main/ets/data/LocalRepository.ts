/**
 * 纯 TS 数据层：只依赖 StorePort 接口、Dto 与 Migration，可被 Vitest 直接测试。
 * 并发语义：
 * - save*() 先清洗 DTO，再更新内存并标脏，随后立即 resolve（200ms 防抖后自动落盘）；
 * - 防抖落盘失败无法拒绝已经 resolve 的 save*，错误记录在 lastFlushErrorForTest()；
 * - 需要确定落盘结果时显式 flush()：失败会回滚本次批量内存改动并 reject。
 */
import {
  CatalogEntry,
  DailyTask,
  DayMode,
  DayRecord,
  DayStatus,
  Habit,
  Meta,
  MoodOption,
  SCHEMA_VERSION,
  Settings,
  StorageKey,
  Wallet,
  WalletEntry,
  createDefaultMeta,
  createDefaultSettings,
  createDefaultWallet
} from './Dto';
import {
  IDataRepository,
  REPO_ERR_NOT_INIT,
  REPO_ERR_STORE_READ,
  REPO_ERR_STORE_WRITE,
  RepositoryError,
  RepositorySnapshot,
  StorePort
} from './RepositoryPort';
import {
  decodeDays,
  encodeDays,
  encodeJson,
  migrateMeta,
  sanitizeCatalog,
  sanitizeDayRecord,
  sanitizeSettings,
  sanitizeWallet
} from './Migration';
import {
  AiReview,
  AiSettings,
  REVIEW_MAX_KEPT,
  ReviewLength,
  ReviewQuote,
  ReviewSection,
  ReviewTone,
  copyAiSettings,
  copyReview,
  createDefaultAiSettings,
  isReviewTone,
  isReviewLength,
  sanitizeAiSettings
} from './AiDto';

/** 与 ThemeDuration.WRITE_DEBOUNCE_MS 对齐；此处内联避免纯 TS 依赖 core/Theme.ets。 */
const DEBOUNCE_MS: number = 200;
/** 落盘失败后的重试退避，避免存储异常时高频重试。 */
const RETRY_DELAY_MS: number = 2000;

function isPlainObject(value: Object): boolean {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

function isTimestamp(value: number): boolean {
  return typeof value === 'number' && Number.isFinite(value);
}

function asTimestamp(value: number): number {
  if (!isTimestamp(value)) {
    return 0;
  }
  return Math.max(0, Math.trunc(value));
}

function copyDayRecord(input: DayRecord): DayRecord {
  const out: DayRecord = {
    dateKey: input.dateKey,
    mode: input.mode,
    stage: input.stage,
    status: input.status,
    flowerId: input.flowerId,
    colorId: input.colorId,
    habitIds: input.habitIds.slice(),
    taskIds: input.taskIds.slice(),
    totalCount: input.totalCount,
    completedIds: input.completedIds.slice(),
    moodId: input.moodId,
    note: input.note,
    createdAt: input.createdAt,
    updatedAt: input.updatedAt
  };
  if (input.late === true) {
    out.late = true;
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

function copyHabits(input: Habit[]): Habit[] {
  const out: Habit[] = [];
  for (const item of input) {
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

function copyTasks(input: DailyTask[]): DailyTask[] {
  const out: DailyTask[] = [];
  for (const item of input) {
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

function copySettings(input: Settings): Settings {
  const out: Settings = {
    currentMode: input.currentMode,
    habits: copyHabits(input.habits),
    tasks: copyTasks(input.tasks),
    moodPalette: copyMoodPalette(input.moodPalette),
    soundOn: input.soundOn,
    powerSave: input.powerSave,
    onboardingDone: input.onboardingDone,
    reminderOn: input.reminderOn === true,
    reminderMinutes: input.reminderMinutes === undefined ? 21 * 60 + 30 : input.reminderMinutes,
    reminderId: input.reminderId === undefined ? -1 : input.reminderId
  };
  return out;
}

function copyWallet(input: Wallet): Wallet {
  const ledger: WalletEntry[] = [];
  for (const item of input.ledger) {
    ledger.push({ at: item.at, delta: item.delta, reason: item.reason });
  }
  const out: Wallet = { fertilizer: input.fertilizer, ledger: ledger };
  return out;
}

function copyCatalog(input: CatalogEntry[]): CatalogEntry[] {
  const out: CatalogEntry[] = [];
  for (const item of input) {
    out.push({
      flowerId: item.flowerId,
      unlocked: item.unlocked,
      firstUnlockedAt: item.firstUnlockedAt,
      seen: item.seen
    });
  }
  return out;
}

function copyMeta(input: Meta): Meta {
  const out: Meta = {
    schemaVersion: input.schemaVersion,
    createdAt: input.createdAt,
    lastOpenAt: input.lastOpenAt
  };
  return out;
}

/** 把 JSON.parse 的结果收窄为对象袋；数组/标量/非法 JSON 一律视为缺失。 */
function parseStoredObject(raw: string): Record<string, Object> | null {
  if (raw === '') {
    return null;
  }
  try {
    const parsed: Object | null = JSON.parse(raw) as Object | null;
    if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) {
      return null;
    }
    return parsed as Record<string, Object>;
  } catch (err) {
    return null;
  }
}

/** 图鉴持久化形态是 CatalogEntry 数组；数组/非法 JSON 视为缺失。 */
function parseStoredArray(raw: string): Object[] | null {
  if (raw === '') {
    return null;
  }
  try {
    const parsed: Object | null = JSON.parse(raw) as Object | null;
    if (!Array.isArray(parsed)) {
      return null;
    }
    return parsed as Object[];
  } catch (err) {
    return null;
  }
}

function readString(record: Record<string, Object>, key: string): string {
  const value: Object = record[key];
  return typeof value === 'string' ? value as string : '';
}

function readNumber(record: Record<string, Object>, key: string): number {
  const value: Object = record[key];
  return typeof value === 'number' ? value as number : 0;
}

function readBoolean(record: Record<string, Object>, key: string, fallback: boolean): boolean {
  const value: Object = record[key];
  return typeof value === 'boolean' ? value as boolean : fallback;
}

function readObjectArray(record: Record<string, Object>, key: string): Object[] {
  const value: Object = record[key];
  return Array.isArray(value) ? value as Object[] : [];
}

function narrowHabit(value: Object): Habit {
  const record: Record<string, Object> = value as Record<string, Object>;
  const out: Habit = {
    id: readString(record, 'id'),
    name: readString(record, 'name'),
    colorId: readString(record, 'colorId'),
    enabled: readBoolean(record, 'enabled', true),
    order: readNumber(record, 'order'),
    createdAt: readNumber(record, 'createdAt')
  };
  return out;
}

function narrowTask(value: Object): DailyTask {
  const record: Record<string, Object> = value as Record<string, Object>;
  const out: DailyTask = {
    id: readString(record, 'id'),
    name: readString(record, 'name'),
    colorId: readString(record, 'colorId'),
    enabled: readBoolean(record, 'enabled', true),
    order: readNumber(record, 'order'),
    createdAt: readNumber(record, 'createdAt')
  };
  return out;
}

function narrowMood(value: Object): MoodOption {
  const record: Record<string, Object> = value as Record<string, Object>;
  const out: MoodOption = {
    id: readString(record, 'id'),
    name: readString(record, 'name'),
    colorId: readString(record, 'colorId')
  };
  return out;
}

function narrowSettings(bag: Record<string, Object>): Settings {
  const habits: Habit[] = [];
  for (const item of readObjectArray(bag, 'habits')) {
    if (isPlainObject(item)) {
      habits.push(narrowHabit(item));
    }
  }
  const tasks: DailyTask[] = [];
  for (const item of readObjectArray(bag, 'tasks')) {
    if (isPlainObject(item)) {
      tasks.push(narrowTask(item));
    }
  }
  const moodPalette: MoodOption[] = [];
  for (const item of readObjectArray(bag, 'moodPalette')) {
    if (isPlainObject(item)) {
      moodPalette.push(narrowMood(item));
    }
  }
  const out: Settings = {
    currentMode: readString(bag, 'currentMode') as DayMode,
    habits: habits,
    tasks: tasks,
    moodPalette: moodPalette,
    soundOn: readBoolean(bag, 'soundOn', true),
    powerSave: readBoolean(bag, 'powerSave', false),
    onboardingDone: readBoolean(bag, 'onboardingDone', false),
    reminderOn: readBoolean(bag, 'reminderOn', false),
    reminderMinutes: readNumber(bag, 'reminderMinutes') > 0 ? readNumber(bag, 'reminderMinutes') : 21 * 60 + 30,
    reminderId: readNumber(bag, 'reminderId') > 0 ? readNumber(bag, 'reminderId') : -1
  };
  return out;
}

function narrowWallet(bag: Record<string, Object>): Wallet {
  const ledger: WalletEntry[] = [];
  for (const item of readObjectArray(bag, 'ledger')) {
    if (!isPlainObject(item)) {
      continue;
    }
    const record: Record<string, Object> = item as Record<string, Object>;
    ledger.push({
      at: readNumber(record, 'at'),
      delta: readNumber(record, 'delta'),
      reason: readString(record, 'reason')
    });
  }
  const out: Wallet = {
    fertilizer: readNumber(bag, 'fertilizer'),
    ledger: ledger
  };
  return out;
}

function narrowCatalog(items: Object[]): CatalogEntry[] {
  const out: CatalogEntry[] = [];
  for (const item of items) {
    if (!isPlainObject(item)) {
      continue;
    }
    const record: Record<string, Object> = item as Record<string, Object>;
    out.push({
      flowerId: readString(record, 'flowerId'),
      unlocked: readBoolean(record, 'unlocked', false),
      firstUnlockedAt: readNumber(record, 'firstUnlockedAt'),
      seen: readBoolean(record, 'seen', false)
    });
  }
  return out;
}

function narrowMeta(bag: Record<string, Object>): Meta {
  const out: Meta = {
    schemaVersion: readNumber(bag, 'schemaVersion'),
    createdAt: readNumber(bag, 'createdAt'),
    lastOpenAt: readNumber(bag, 'lastOpenAt')
  };
  return out;
}

function readStringArray(record: Record<string, Object>, key: string): string[] {
  const value: Object = record[key];
  const out: string[] = [];
  if (!Array.isArray(value)) {
    return out;
  }
  for (const item of value as Object[]) {
    if (typeof item === 'string') {
      out.push(item as string);
    }
  }
  return out;
}

function narrowAiSettings(bag: Record<string, Object>): AiSettings {
  const toneRaw: string = readString(bag, 'tone');
  const lengthRaw: string = readString(bag, 'length');
  const out: AiSettings = {
    apiKey: readString(bag, 'apiKey'),
    tone: isReviewTone(toneRaw) ? toneRaw as ReviewTone : 'gentle',
    length: isReviewLength(lengthRaw) ? lengthRaw as ReviewLength : 'one',
    endpoint: readString(bag, 'endpoint'),
    model: readString(bag, 'model')
  };
  return sanitizeAiSettings(out, createDefaultAiSettings());
}

function narrowReview(value: Object): AiReview | null {
  if (!isPlainObject(value)) {
    return null;
  }
  const bag: Record<string, Object> = value as Record<string, Object>;
  const scope: string = readString(bag, 'scope');
  const title: string = readString(bag, 'title');
  if (scope.length === 0 || title.length === 0) {
    return null;
  }
  const sections: ReviewSection[] = [];
  for (const item of readObjectArray(bag, 'sections')) {
    if (!isPlainObject(item)) {
      continue;
    }
    const sectionBag: Record<string, Object> = item as Record<string, Object>;
    const heading: string = readString(sectionBag, 'heading');
    const body: string = readString(sectionBag, 'body');
    if (heading.length > 0 && body.length > 0) {
      sections.push({ heading: heading, body: body });
    }
  }
  if (sections.length === 0) {
    return null;
  }
  let quote: ReviewQuote | null = null;
  const quoteValue: Object = bag['quote'];
  if (isPlainObject(quoteValue)) {
    const quoteBag: Record<string, Object> = quoteValue as Record<string, Object>;
    const dateKey: string = readString(quoteBag, 'dateKey');
    const text: string = readString(quoteBag, 'text');
    if (dateKey.length > 0 && text.length > 0) {
      quote = { dateKey: dateKey, text: text, flowerName: readString(quoteBag, 'flowerName') };
    }
  }
  const kindRaw: string = readString(bag, 'kind');
  const toneRaw: string = readString(bag, 'tone');
  const lengthRaw: string = readString(bag, 'length');
  const review: AiReview = {
    scope: scope,
    kind: kindRaw === 'year' ? 'year' : 'month',
    title: title,
    lede: readString(bag, 'lede'),
    sections: sections,
    quote: quote,
    flowerName: readString(bag, 'flowerName'),
    keywords: readStringArray(bag, 'keywords'),
    closing: readString(bag, 'closing'),
    tone: isReviewTone(toneRaw) ? toneRaw as ReviewTone : 'gentle',
    length: isReviewLength(lengthRaw) ? lengthRaw as ReviewLength : 'one',
    generatedAt: readNumber(bag, 'generatedAt'),
    sourceDays: readNumber(bag, 'sourceDays'),
    sourceKeys: readStringArray(bag, 'sourceKeys'),
    quotedKeys: readStringArray(bag, 'quotedKeys')
  };
  return review;
}

export class LocalRepository implements IDataRepository {
  private readonly store: StorePort;

  private meta: Meta = createDefaultMeta(0);
  private days: Map<string, DayRecord> = new Map<string, DayRecord>();
  private settings: Settings = createDefaultSettings();
  private wallet: Wallet = createDefaultWallet();
  private catalog: CatalogEntry[] = [];
  private aiSettings: AiSettings = createDefaultAiSettings();
  private reviews: AiReview[] = [];
  private inited: boolean = false;

  // 脏键与“上一次成功落盘”的快照；flush 失败时按快照回滚内存。
  private dirty: Set<string> = new Set<string>();
  private oldMeta: Meta | null = null;
  private oldSettings: Settings | null = null;
  private oldWallet: Wallet | null = null;
  private oldCatalog: CatalogEntry[] | null = null;
  private oldDays: Map<string, DayRecord | null> = new Map<string, DayRecord | null>();
  private oldAiSettings: AiSettings | null = null;
  private oldReviews: AiReview[] | null = null;

  private debounceTimer: number = -1;
  private debounceMs: number = DEBOUNCE_MS;
  private lastFlushError: Error | null = null;
  private writeGeneration: number = 0;

  constructor(store: StorePort) {
    this.store = store;
  }

  /**
   * readOnly=true 供卡片进程使用：解析/迁移只在内存完成，不写回、不启动防抖落盘。
   * 主应用必须用默认 false。
   */
  async init(nowMs: number, readOnly: boolean = false): Promise<void> {
    const now: number = asTimestamp(nowMs);
    let rawMeta: string = '';
    let rawDays: string = '';
    let rawSettings: string = '';
    let rawWallet: string = '';
    let rawCatalog: string = '';
    let rawAiSettings: string = '';
    let rawReviews: string = '';
    try {
      rawMeta = await this.store.getString(StorageKey.META, '');
      rawDays = await this.store.getString(StorageKey.DAYS, '');
      rawSettings = await this.store.getString(StorageKey.SETTINGS, '');
      rawWallet = await this.store.getString(StorageKey.WALLET, '');
      rawCatalog = await this.store.getString(StorageKey.CATALOG, '');
      rawAiSettings = await this.store.getString(StorageKey.AI_SETTINGS, '');
      rawReviews = await this.store.getString(StorageKey.AI_REVIEWS, '');
    } catch (err) {
      this.inited = false;
      throw new RepositoryError(REPO_ERR_STORE_READ, `init read failed: ${(err as Error).message}`);
    }

    const metaBag: Record<string, Object> | null = parseStoredObject(rawMeta);
    const migratedMeta: Meta =
      metaBag === null ? createDefaultMeta(now) : migrateMeta(narrowMeta(metaBag), now);
    this.meta = copyMeta(migratedMeta);
    this.meta.lastOpenAt = now;

    const daysBag: Record<string, Object> | null = parseStoredObject(rawDays);
    this.days = new Map<string, DayRecord>();
    if (daysBag !== null) {
      for (const record of decodeDays(daysBag)) {
        this.days.set(record.dateKey, record);
      }
    }

    const settingsBag: Record<string, Object> | null = parseStoredObject(rawSettings);
    this.settings =
      settingsBag === null
        ? createDefaultSettings()
        : sanitizeSettings(narrowSettings(settingsBag), now);

    const walletBag: Record<string, Object> | null = parseStoredObject(rawWallet);
    this.wallet =
      walletBag === null ? createDefaultWallet() : sanitizeWallet(narrowWallet(walletBag));

    const catalogItems: Object[] | null = parseStoredArray(rawCatalog);
    this.catalog = catalogItems === null ? [] : sanitizeCatalog(narrowCatalog(catalogItems));

    const aiBag: Record<string, Object> | null = parseStoredObject(rawAiSettings);
    this.aiSettings = aiBag === null ? createDefaultAiSettings() : narrowAiSettings(aiBag);
    const reviewItems: Object[] | null = parseStoredArray(rawReviews);
    this.reviews = [];
    if (reviewItems !== null) {
      for (const item of reviewItems) {
        const review: AiReview | null = narrowReview(item);
        if (review !== null) {
          this.reviews.push(review);
        }
      }
    }
    this.reviews.sort((a: AiReview, b: AiReview) => b.generatedAt - a.generatedAt);

    // 只写回缺失/损坏/被清洗过的键，避免每次启动全量重写（meta 每次都要更新 lastOpenAt）。
    const needWrite: string[] = [StorageKey.META];
    if (rawDays === '' || daysBag === null || encodeDays(this.collectDays()) !== rawDays) {
      needWrite.push(StorageKey.DAYS);
    }
    if (
      rawSettings === '' ||
      settingsBag === null ||
      encodeJson(this.settings) !== rawSettings
    ) {
      needWrite.push(StorageKey.SETTINGS);
    }
    if (rawWallet === '' || walletBag === null || encodeJson(this.wallet) !== rawWallet) {
      needWrite.push(StorageKey.WALLET);
    }
    if (
      rawCatalog === '' ||
      catalogItems === null ||
      encodeJson(this.catalog) !== rawCatalog
    ) {
      needWrite.push(StorageKey.CATALOG);
    }
    // AI 键默认不落盘：没有 Key/回顾时保持缺失，避免无意义写入。
    if (rawAiSettings !== '' && encodeJson(this.aiSettings) !== rawAiSettings) {
      needWrite.push(StorageKey.AI_SETTINGS);
    }
    if (rawReviews !== '' && encodeJson(this.reviews) !== rawReviews) {
      needWrite.push(StorageKey.AI_REVIEWS);
    }

    this.inited = true;
    if (readOnly) {
      this.dirty.clear();
      return;
    }
    try {
      for (const key of needWrite) {
        await this.store.putString(key, this.serializeKey(key));
      }
      await this.store.flush();
    } catch (err) {
      this.inited = false;
      throw new RepositoryError(REPO_ERR_STORE_WRITE, `init write failed: ${(err as Error).message}`);
    }
  }

  async flush(): Promise<void> {
    this.ensureInited();
    this.cancelScheduledFlush();
    const generation: number = this.writeGeneration;

    const keys: string[] = [];
    this.dirty.forEach((key: string) => {
      keys.push(key);
    });
    keys.sort();
    if (keys.length === 0) {
      return;
    }

    try {
      for (const key of keys) {
        await this.store.putString(key, this.serializeKey(key));
      }
      await this.store.flush();
    } catch (err) {
      // 整个批次回滚到上一次成功落盘的状态；脏标记保留，退避后重试。
      this.rollbackPending();
      this.scheduleFlush(RETRY_DELAY_MS);
      this.lastFlushError = err as Error;
      throw new RepositoryError(REPO_ERR_STORE_WRITE, `flush failed: ${(err as Error).message}`);
    }

    if (this.writeGeneration === generation) {
      this.dirty.clear();
    } else {
      // flush 期间又有新写入：保留脏标记，下一次落盘写入新值。
      this.scheduleFlush();
    }
    this.dropSnapshots();
    this.lastFlushError = null;
  }

  snapshot(): RepositorySnapshot {
    this.ensureInited();
    const out: RepositorySnapshot = {
      meta: copyMeta(this.meta),
      days: this.listDays(),
      settings: copySettings(this.settings),
      wallet: copyWallet(this.wallet),
      catalog: copyCatalog(this.catalog)
    };
    return out;
  }

  getMeta(): Meta {
    this.ensureInited();
    return copyMeta(this.meta);
  }

  async touchLastOpen(nowMs: number): Promise<void> {
    this.ensureInited();
    if (this.oldMeta === null) {
      this.oldMeta = copyMeta(this.meta);
    }
    this.meta = {
      schemaVersion: this.meta.schemaVersion,
      createdAt: this.meta.createdAt,
      lastOpenAt: asTimestamp(nowMs)
    };
    this.markDirty(StorageKey.META);
  }

  listDays(): DayRecord[] {
    this.ensureInited();
    const out: DayRecord[] = [];
    this.days.forEach((record: DayRecord) => {
      out.push(copyDayRecord(record));
    });
    out.sort((a: DayRecord, b: DayRecord) => {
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

  getDay(dayKey: string): DayRecord | null {
    this.ensureInited();
    const record: DayRecord | undefined = this.days.get(dayKey);
    return record === undefined ? null : copyDayRecord(record);
  }

  async saveDay(record: DayRecord): Promise<void> {
    this.ensureInited();
    const clean: DayRecord = sanitizeDayRecord(record);
    const previous: DayRecord | undefined = this.days.get(clean.dateKey);
    if (!this.oldDays.has(clean.dateKey)) {
      this.oldDays.set(clean.dateKey, previous === undefined ? null : copyDayRecord(previous));
    }
    this.days.set(clean.dateKey, clean);
    this.markDirty(StorageKey.DAYS);
  }

  getSettings(): Settings {
    this.ensureInited();
    return copySettings(this.settings);
  }

  async saveSettings(settings: Settings): Promise<void> {
    this.ensureInited();
    const clean: Settings = sanitizeSettings(settings, Date.now());
    if (this.oldSettings === null) {
      this.oldSettings = copySettings(this.settings);
    }
    this.settings = clean;
    this.markDirty(StorageKey.SETTINGS);
  }

  async markOnboardingDone(): Promise<void> {
    this.ensureInited();
    const next: Settings = copySettings(this.settings);
    next.onboardingDone = true;
    await this.saveSettings(next);
  }

  getWallet(): Wallet {
    this.ensureInited();
    return copyWallet(this.wallet);
  }

  async saveWallet(wallet: Wallet): Promise<void> {
    this.ensureInited();
    const clean: Wallet = sanitizeWallet(wallet);
    if (this.oldWallet === null) {
      this.oldWallet = copyWallet(this.wallet);
    }
    this.wallet = clean;
    this.markDirty(StorageKey.WALLET);
  }

  getCatalog(): CatalogEntry[] {
    this.ensureInited();
    return copyCatalog(this.catalog);
  }

  async saveCatalog(entries: CatalogEntry[]): Promise<void> {
    this.ensureInited();
    const clean: CatalogEntry[] = sanitizeCatalog(entries);
    if (this.oldCatalog === null) {
      this.oldCatalog = copyCatalog(this.catalog);
    }
    this.catalog = clean;
    this.markDirty(StorageKey.CATALOG);
  }

  getAiSettings(): AiSettings {
    this.ensureInited();
    return copyAiSettings(this.aiSettings);
  }

  async saveAiSettings(settings: AiSettings): Promise<void> {
    this.ensureInited();
    const clean: AiSettings = sanitizeAiSettings(settings, this.aiSettings);
    if (this.oldAiSettings === null) {
      this.oldAiSettings = copyAiSettings(this.aiSettings);
    }
    this.aiSettings = clean;
    this.markDirty(StorageKey.AI_SETTINGS);
  }

  listReviews(): AiReview[] {
    this.ensureInited();
    const out: AiReview[] = [];
    for (const review of this.reviews) {
      out.push(copyReview(review));
    }
    return out;
  }

  getReview(scope: string): AiReview | null {
    this.ensureInited();
    for (const review of this.reviews) {
      if (review.scope === scope) {
        return copyReview(review);
      }
    }
    return null;
  }

  async saveReview(review: AiReview): Promise<void> {
    this.ensureInited();
    if (this.oldReviews === null) {
      this.oldReviews = [];
      for (const item of this.reviews) {
        this.oldReviews.push(copyReview(item));
      }
    }
    const next: AiReview[] = [];
    for (const item of this.reviews) {
      if (item.scope !== review.scope) {
        next.push(item);
      }
    }
    next.push(copyReview(review));
    next.sort((a: AiReview, b: AiReview) => b.generatedAt - a.generatedAt);
    this.reviews = next.length > REVIEW_MAX_KEPT ? next.slice(0, REVIEW_MAX_KEPT) : next;
    this.markDirty(StorageKey.AI_REVIEWS);
  }

  async removeReview(scope: string): Promise<void> {
    this.ensureInited();
    if (this.oldReviews === null) {
      this.oldReviews = [];
      for (const item of this.reviews) {
        this.oldReviews.push(copyReview(item));
      }
    }
    const next: AiReview[] = [];
    for (const item of this.reviews) {
      if (item.scope !== scope) {
        next.push(item);
      }
    }
    this.reviews = next;
    this.markDirty(StorageKey.AI_REVIEWS);
  }

  async clearAll(): Promise<void> {
    this.cancelScheduledFlush();
    try {
      await this.store.clear();
      await this.store.flush();
    } catch (err) {
      throw new RepositoryError(REPO_ERR_STORE_WRITE, `clear failed: ${(err as Error).message}`);
    }
    this.dirty.clear();
    this.dropSnapshots();
    this.lastFlushError = null;
    this.meta = createDefaultMeta(asTimestamp(Date.now()));
    this.days = new Map<string, DayRecord>();
    this.settings = createDefaultSettings();
    this.wallet = createDefaultWallet();
    this.catalog = [];
    this.aiSettings = createDefaultAiSettings();
    this.reviews = [];
    this.inited = true;
  }

  /**
   * 整包替换：导入的唯一提交入口。
   * 先清洗全部新数据（任一记录非法则不改内存），再保存旧值、替换、五键标脏、flush。
   * flush 失败时 flush() 已按 old* 快照回滚内存，这里只向上抛错。
   */
  async replaceAll(snapshot: RepositorySnapshot): Promise<void> {
    this.ensureInited();
    const nextDays: Map<string, DayRecord> = new Map<string, DayRecord>();
    for (const record of snapshot.days) {
      const clean: DayRecord = sanitizeDayRecord(record);
      nextDays.set(clean.dateKey, clean);
    }
    const now: number = asTimestamp(Date.now());
    const nextSettings: Settings = sanitizeSettings(snapshot.settings, now);
    // 引导状态与系统提醒 id 属设备级：永远使用本地值，不采用备份里的值。
    nextSettings.onboardingDone = this.settings.onboardingDone;
    nextSettings.reminderId = -1;
    const nextWallet: Wallet = sanitizeWallet(snapshot.wallet);
    const nextCatalog: CatalogEntry[] = sanitizeCatalog(snapshot.catalog);
    const nextMeta: Meta = {
      schemaVersion: SCHEMA_VERSION,
      createdAt: this.meta.createdAt,
      lastOpenAt: now
    };

    this.cancelScheduledFlush();
    this.oldMeta = copyMeta(this.meta);
    this.oldSettings = copySettings(this.settings);
    this.oldWallet = copyWallet(this.wallet);
    this.oldCatalog = copyCatalog(this.catalog);
    this.oldDays.clear();
    this.days.forEach((record: DayRecord, key: string) => {
      this.oldDays.set(key, copyDayRecord(record));
    });
    // 新包里被删除的日期必须记录为 null，回滚时才能恢复“原本不存在”。
    nextDays.forEach((_record: DayRecord, key: string) => {
      if (!this.oldDays.has(key)) {
        this.oldDays.set(key, null);
      }
    });

    this.meta = nextMeta;
    this.days = nextDays;
    this.settings = nextSettings;
    this.wallet = nextWallet;
    this.catalog = nextCatalog;

    // AI 回顾由旧记录派生，导入后清空；本机 Key/语气保留（设备级凭证不随包走）。
    this.oldAiSettings = copyAiSettings(this.aiSettings);
    this.oldReviews = [];
    for (const item of this.reviews) {
      this.oldReviews.push(copyReview(item));
    }
    this.reviews = [];

    this.markDirty(StorageKey.META);
    this.markDirty(StorageKey.DAYS);
    this.markDirty(StorageKey.SETTINGS);
    this.markDirty(StorageKey.WALLET);
    this.markDirty(StorageKey.CATALOG);
    this.markDirty(StorageKey.AI_REVIEWS);
    await this.flush();
  }

  /** 仅供测试缩短防抖；生产调用方不要使用。 */
  setDebounceMsForTest(ms: number): void {
    this.debounceMs = Math.max(0, Math.trunc(ms));
  }

  /** 防抖落盘失败不会拒绝已 resolve 的 save*，通过此钩子读取最近一次错误。 */
  lastFlushErrorForTest(): Error | null {
    return this.lastFlushError;
  }

  private ensureInited(): void {
    if (!this.inited) {
      throw new RepositoryError(REPO_ERR_NOT_INIT, 'repository not initialized');
    }
  }

  private markDirty(key: string): void {
    this.dirty.add(key);
    this.writeGeneration += 1;
    this.scheduleFlush();
  }

  private scheduleFlush(delayMs: number = this.debounceMs): void {
    this.cancelScheduledFlush();
    this.debounceTimer = setTimeout(() => {
      this.debounceTimer = -1;
      this.flush().catch((err: Error) => {
        this.lastFlushError = err;
      });
    }, delayMs);
  }

  private cancelScheduledFlush(): void {
    if (this.debounceTimer !== -1) {
      clearTimeout(this.debounceTimer);
      this.debounceTimer = -1;
    }
  }

  private collectDays(): DayRecord[] {
    const out: DayRecord[] = [];
    this.days.forEach((record: DayRecord) => {
      out.push(record);
    });
    return out;
  }

  private serializeKey(key: string): string {
    if (key === StorageKey.DAYS) {
      return encodeDays(this.collectDays());
    }
    if (key === StorageKey.SETTINGS) {
      return encodeJson(this.settings);
    }
    if (key === StorageKey.WALLET) {
      return encodeJson(this.wallet);
    }
    if (key === StorageKey.CATALOG) {
      return encodeJson(this.catalog);
    }
    if (key === StorageKey.AI_SETTINGS) {
      return encodeJson(this.aiSettings);
    }
    if (key === StorageKey.AI_REVIEWS) {
      return encodeJson(this.reviews);
    }
    return encodeJson(this.meta);
  }

  private rollbackPending(): void {
    if (this.oldMeta !== null) {
      this.meta = this.oldMeta;
    }
    if (this.oldSettings !== null) {
      this.settings = this.oldSettings;
    }
    if (this.oldWallet !== null) {
      this.wallet = this.oldWallet;
    }
    if (this.oldCatalog !== null) {
      this.catalog = this.oldCatalog;
    }
    if (this.oldAiSettings !== null) {
      this.aiSettings = this.oldAiSettings;
    }
    if (this.oldReviews !== null) {
      this.reviews = this.oldReviews;
    }
    this.oldDays.forEach((value: DayRecord | null, key: string) => {
      if (value === null) {
        this.days.delete(key);
      } else {
        this.days.set(key, value);
      }
    });
    this.dropSnapshots();
  }

  private dropSnapshots(): void {
    this.oldMeta = null;
    this.oldSettings = null;
    this.oldWallet = null;
    this.oldCatalog = null;
    this.oldAiSettings = null;
    this.oldReviews = null;
    this.oldDays.clear();
  }
}
