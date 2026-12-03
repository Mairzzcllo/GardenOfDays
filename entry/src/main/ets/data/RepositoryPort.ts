/**
 * M1 数据层契约：Preferences 适配端口与 Repository 唯一入口。
 * UI 只依赖 IDataRepository，不得直接调用 Preferences。
 */
import { CatalogEntry, DayRecord, Meta, Settings, Wallet } from './Dto';
import { AiReview, AiSettings } from './AiDto';

/** Preferences 的最小适配面；实现见 data/PreferencesStore.ets。 */
export interface StorePort {
  getString(key: string, defaultValue: string): Promise<string>;
  putString(key: string, value: string): Promise<void>;
  remove(key: string): Promise<void>;
  flush(): Promise<void>;
  clear(): Promise<void>;
}

/** 内存快照：供只读展示与测试断言。 */
export interface RepositorySnapshot {
  meta: Meta;
  days: DayRecord[];
  settings: Settings;
  wallet: Wallet;
  catalog: CatalogEntry[];
}

/**
 * Repository 唯一数据入口。
 * - init() 一次性加载并迁移，之后 getter 同步读内存；
 * - save*() 先校验，写失败回滚内存；
 * - 批量写入 200ms 防抖，flush() 强制落盘（切后台/退出前调用）。
 */
export interface IDataRepository {
  init(nowMs: number): Promise<void>;
  flush(): Promise<void>;

  snapshot(): RepositorySnapshot;

  getMeta(): Meta;
  touchLastOpen(nowMs: number): Promise<void>;

  listDays(): DayRecord[];
  getDay(dayKey: string): DayRecord | null;
  saveDay(record: DayRecord): Promise<void>;

  getSettings(): Settings;
  saveSettings(settings: Settings): Promise<void>;
  markOnboardingDone(): Promise<void>;

  getWallet(): Wallet;
  saveWallet(wallet: Wallet): Promise<void>;

  getCatalog(): CatalogEntry[];
  saveCatalog(entries: CatalogEntry[]): Promise<void>;

  /** AI 回顾设置（Key/语气/篇幅）：设备级，不随备份导出。 */
  getAiSettings(): AiSettings;
  saveAiSettings(settings: AiSettings): Promise<void>;

  /** 已生成的回顾，按生成时间倒序；同 scope 覆盖。 */
  listReviews(): AiReview[];
  getReview(scope: string): AiReview | null;
  saveReview(review: AiReview): Promise<void>;
  removeReview(scope: string): Promise<void>;

  /** 清空全部 `god:` 数据，回到首次启动状态。 */
  clearAll(): Promise<void>;

  /**
   * 整包替换（导入用）：内存先换、五键全部标脏；flush 失败回滚到替换前。
   * 设备级字段保留本地：settings.onboardingDone、settings.reminderId（强制 -1 后重挂）、
   * meta.createdAt、meta.lastOpenAt。
   */
  replaceAll(snapshot: RepositorySnapshot): Promise<void>;
}

export class RepositoryError extends Error {
  readonly code: string;

  constructor(code: string, message: string) {
    super(message);
    this.code = code;
  }
}

export const REPO_ERR_NOT_INIT: string = 'not-initialized';
export const REPO_ERR_INVALID_DTO: string = 'invalid-dto';
export const REPO_ERR_STORE_READ: string = 'store-read-failed';
export const REPO_ERR_STORE_WRITE: string = 'store-write-failed';
