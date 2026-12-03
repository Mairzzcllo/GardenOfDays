import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { LocalRepository } from '../../entry/src/main/ets/data/LocalRepository';
import {
  REPO_ERR_INVALID_DTO,
  REPO_ERR_NOT_INIT,
  REPO_ERR_STORE_READ,
  REPO_ERR_STORE_WRITE,
  RepositoryError,
  StorePort
} from '../../entry/src/main/ets/data/RepositoryPort';
import {
  DEFAULT_MOOD_PALETTE,
  DayRecord,
  SCHEMA_VERSION,
  Settings,
  StorageKey
} from '../../entry/src/main/ets/data/Dto';

class FakeStore implements StorePort {
  readonly data: Map<string, string> = new Map<string, string>();
  readonly failPutKeys: Set<string> = new Set<string>();
  failFlush: boolean = false;
  putGate: Promise<void> | null = null;

  async getString(key: string, defaultValue: string): Promise<string> {
    const value: string | undefined = this.data.get(key);
    return value === undefined ? defaultValue : value;
  }

  async putString(key: string, value: string): Promise<void> {
    if (this.putGate !== null) {
      await this.putGate;
    }
    if (this.failPutKeys.has(key)) {
      throw new Error(`put failed for ${key}`);
    }
    this.data.set(key, value);
  }

  async remove(key: string): Promise<void> {
    this.data.delete(key);
  }

  async flush(): Promise<void> {
    if (this.failFlush) {
      throw new Error('flush failed');
    }
  }

  async clear(): Promise<void> {
    this.data.clear();
  }
}

function makeDay(dateKey: string, stage: number): DayRecord {
  return {
    dateKey,
    mode: 'checkin',
    stage,
    status: 'growing',
    flowerId: 'daisy',
    colorId: 'amber',
    habitIds: [],
    taskIds: [],
    totalCount: 0,
    completedIds: [],
    moodId: null,
    note: '',
    createdAt: 1000,
    updatedAt: 1000
  };
}

async function newRepo(nowMs: number = 1700000000000): Promise<{
  store: FakeStore;
  repo: LocalRepository;
}> {
  const store = new FakeStore();
  const repo = new LocalRepository(store);
  await repo.init(nowMs);
  return { store, repo };
}

beforeEach(() => {
  vi.useFakeTimers();
});

afterEach(() => {
  vi.useRealTimers();
});

describe('LocalRepository.init', () => {
  it('空存储时写入并返回默认值', async () => {
    const { store, repo } = await newRepo(1700000000000);

    expect(repo.getMeta().schemaVersion).toBe(SCHEMA_VERSION);
    expect(repo.getMeta().createdAt).toBe(1700000000000);
    expect(repo.getMeta().lastOpenAt).toBe(1700000000000);
    expect(repo.listDays()).toEqual([]);
    expect(repo.getSettings().currentMode).toBe('checkin');
    expect(repo.getSettings().onboardingDone).toBe(false);
    expect(repo.getWallet()).toEqual({ fertilizer: 0, ledger: [] });
    expect(repo.getCatalog()).toEqual([]);

    expect(store.data.has(StorageKey.META)).toBe(true);
    expect(store.data.has(StorageKey.DAYS)).toBe(true);
    expect(store.data.has(StorageKey.SETTINGS)).toBe(true);
    expect(store.data.has(StorageKey.WALLET)).toBe(true);
    expect(store.data.has(StorageKey.CATALOG)).toBe(true);
  });

  it('读取已有数据并修正坏项', async () => {
    const store = new FakeStore();
    store.data.set(
      StorageKey.DAYS,
      JSON.stringify({
        '2024-01-01': makeDay('2024-01-01', 4),
        '2024-01-02': { ...makeDay('2024-01-02', 1), stage: 99 },
        'bad-key': makeDay('bad-key', 1)
      })
    );
    store.data.set(
      StorageKey.SETTINGS,
      JSON.stringify({ currentMode: 'task', onboardingDone: true, habits: null })
    );
    store.data.set(StorageKey.META, JSON.stringify({ schemaVersion: 0, createdAt: 10, lastOpenAt: 20 }));

    const repo = new LocalRepository(store);
    await repo.init(1700000000000);

    expect(repo.listDays().map((item) => item.dateKey)).toEqual(['2024-01-01']);
    expect(repo.getSettings().currentMode).toBe('task');
    expect(repo.getSettings().onboardingDone).toBe(true);
    expect(repo.getMeta().schemaVersion).toBe(SCHEMA_VERSION);
    expect(repo.getMeta().lastOpenAt).toBe(1700000000000);
  });

  it('存储读取失败抛 store-write-failed', async () => {
    const store = new FakeStore();
    store.getString = async (): Promise<string> => {
      throw new Error('read boom');
    };
    const repo = new LocalRepository(store);
    await expect(repo.init(1)).rejects.toMatchObject({ code: REPO_ERR_STORE_READ });
  });
});

describe('LocalRepository.saveDay', () => {
  it('同 dateKey 覆盖而非追加', async () => {
    const { store, repo } = await newRepo();
    const first = makeDay('2024-05-01', 1);
    const second = { ...makeDay('2024-05-01', 3), updatedAt: 2000 };

    await repo.saveDay(first);
    await repo.saveDay(second);

    expect(repo.listDays().length).toBe(1);
    expect(repo.getDay('2024-05-01')?.stage).toBe(3);
    expect(repo.getDay('2024-05-01')?.updatedAt).toBe(2000);
    expect(repo.getDay('2024-05-02')).toBeNull();

    await repo.flush();
    const persisted = JSON.parse(store.data.get(StorageKey.DAYS) as string) as Record<string, Object>;
    expect(Object.keys(persisted)).toEqual(['2024-05-01']);
  });

  it('listDays 按 dateKey 升序返回新数组', async () => {
    const { repo } = await newRepo();
    await repo.saveDay(makeDay('2024-06-02', 1));
    await repo.saveDay(makeDay('2024-05-31', 2));
    await repo.saveDay(makeDay('2024-06-01', 3));

    const list = repo.listDays();
    expect(list.map((item) => item.dateKey)).toEqual(['2024-05-31', '2024-06-01', '2024-06-02']);
    list.pop();
    expect(repo.listDays().length).toBe(3);
  });

  it('非法 DTO 拒绝且不写入内存', async () => {
    const { repo } = await newRepo();
    await expect(repo.saveDay({ ...makeDay('2024-05-01', 1), stage: 9 })).rejects.toMatchObject({
      code: 'invalid-dto'
    });
    expect(repo.listDays()).toEqual([]);
  });
});

describe('LocalRepository 防抖与 flush', () => {
  it('saveDay 后 200ms 内不落盘，到期后自动 flush', async () => {
    const { store, repo } = await newRepo();
    await repo.saveDay(makeDay('2024-05-01', 2));

    expect(store.data.get(StorageKey.DAYS)).toBe('{}');
    await vi.advanceTimersByTimeAsync(199);
    expect(store.data.get(StorageKey.DAYS)).toBe('{}');

    await vi.advanceTimersByTimeAsync(1);
    const persisted = JSON.parse(store.data.get(StorageKey.DAYS) as string) as Record<string, Object>;
    expect(Object.keys(persisted)).toEqual(['2024-05-01']);
  });

  it('连续写入合并为一次落盘（防抖重置）', async () => {
    const { store, repo } = await newRepo();
    await repo.saveDay(makeDay('2024-05-01', 1));
    await vi.advanceTimersByTimeAsync(150);
    await repo.saveDay(makeDay('2024-05-02', 1));

    await vi.advanceTimersByTimeAsync(150);
    expect(store.data.get(StorageKey.DAYS)).toBe('{}');

    await vi.advanceTimersByTimeAsync(50);
    const persisted = JSON.parse(store.data.get(StorageKey.DAYS) as string) as Record<string, Object>;
    expect(Object.keys(persisted)).toEqual(['2024-05-01', '2024-05-02']);
  });

  it('测试钩子可缩短防抖窗口', async () => {
    const { store, repo } = await newRepo();
    repo.setDebounceMsForTest(20);
    await repo.saveDay(makeDay('2024-05-01', 1));
    await vi.advanceTimersByTimeAsync(20);
    const persisted = JSON.parse(store.data.get(StorageKey.DAYS) as string) as Record<string, Object>;
    expect(Object.keys(persisted)).toEqual(['2024-05-01']);
  });

  it('flush 期间的新写入不会被脏标记清理吞掉', async () => {
    const { store, repo } = await newRepo();
    const base = repo.getWallet();
    await repo.saveWallet({ fertilizer: base.fertilizer + 1, ledger: base.ledger.slice() });
    await repo.flush();

    let release: () => void = (): void => {
    };
    store.putGate = new Promise<void>((resolve: () => void) => {
      release = resolve;
    });
    const second = repo.getWallet();
    await repo.saveWallet({ fertilizer: second.fertilizer + 1, ledger: second.ledger.slice() });
    const inFlight: Promise<void> = repo.flush();

    const third = repo.getWallet();
    await repo.saveWallet({ fertilizer: third.fertilizer + 1, ledger: third.ledger.slice() });
    release();
    await inFlight;

    store.putGate = null;
    await repo.flush();
    const persisted = JSON.parse(store.data.get(StorageKey.WALLET) as string) as Record<string, Object>;
    expect(persisted['fertilizer']).toBe(3);
    expect(repo.getWallet().fertilizer).toBe(3);
  });

  it('flush 写入失败时回滚内存并抛 store-write-failed', async () => {
    const { store, repo } = await newRepo();
    await repo.saveDay(makeDay('2024-05-01', 2));
    store.failPutKeys.add(StorageKey.DAYS);

    await expect(repo.flush()).rejects.toMatchObject({ code: REPO_ERR_STORE_WRITE });
    expect(repo.getDay('2024-05-01')).toBeNull();
    expect(repo.listDays()).toEqual([]);

    store.failPutKeys.clear();
    await repo.flush();
    expect(store.data.get(StorageKey.DAYS)).toBe('{}');
  });

  it('settings 写入失败也回滚到旧值', async () => {
    const { store, repo } = await newRepo();
    const next = { ...repo.getSettings(), onboardingDone: true };
    await repo.saveSettings(next);
    store.failPutKeys.add(StorageKey.SETTINGS);

    await expect(repo.flush()).rejects.toMatchObject({ code: REPO_ERR_STORE_WRITE });
    expect(repo.getSettings().onboardingDone).toBe(false);
  });

  it('flush 的存储层 flush 失败也回滚', async () => {
    const { store, repo } = await newRepo();
    await repo.saveDay(makeDay('2024-05-01', 2));
    store.failFlush = true;

    await expect(repo.flush()).rejects.toMatchObject({ code: REPO_ERR_STORE_WRITE });
    expect(repo.getDay('2024-05-01')).toBeNull();
  });
});

describe('LocalRepository.clearAll', () => {
  it('清空存储并重置内存为默认，取消待落盘', async () => {
    const { store, repo } = await newRepo();
    await repo.saveDay(makeDay('2024-05-01', 4));
    await repo.saveSettings({ ...repo.getSettings(), onboardingDone: true });
    await repo.flush();
    expect(store.data.size).toBe(5);

    await repo.clearAll();

    expect(store.data.size).toBe(0);
    expect(repo.listDays()).toEqual([]);
    expect(repo.getSettings().onboardingDone).toBe(false);
    expect(repo.getWallet().fertilizer).toBe(0);
    expect(repo.getCatalog()).toEqual([]);
    expect(repo.getMeta().schemaVersion).toBe(SCHEMA_VERSION);

    await vi.advanceTimersByTimeAsync(500);
    expect(store.data.size).toBe(0);
  });
});

describe('LocalRepository 未初始化', () => {
  it('读接口抛 not-initialized', () => {
    const repo = new LocalRepository(new FakeStore());
    let caught: Error | null = null;
    try {
      repo.getMeta();
    } catch (err) {
      caught = err as Error;
    }
    expect(caught).toBeInstanceOf(RepositoryError);
    expect((caught as RepositoryError).code).toBe(REPO_ERR_NOT_INIT);

    expect(() => repo.listDays()).toThrowError(RepositoryError);
    expect(() => repo.getDay('2024-01-01')).toThrowError(RepositoryError);
    expect(() => repo.snapshot()).toThrowError(RepositoryError);
  });

  it('写接口 reject not-initialized', async () => {
    const repo = new LocalRepository(new FakeStore());
    await expect(repo.saveDay(makeDay('2024-01-01', 1))).rejects.toMatchObject({
      code: REPO_ERR_NOT_INIT
    });
    const settings: Settings = {
      currentMode: 'checkin',
      habits: [],
      tasks: [],
      moodPalette: DEFAULT_MOOD_PALETTE,
      soundOn: true,
      powerSave: false,
      onboardingDone: false
    };
    await expect(repo.saveSettings(settings)).rejects.toMatchObject({ code: REPO_ERR_NOT_INIT });
    await expect(repo.flush()).rejects.toMatchObject({ code: REPO_ERR_NOT_INIT });
  });
});

describe('LocalRepository.replaceAll', () => {
  it('整包替换并保留设备级字段', async () => {
    const { store, repo } = await newRepo(1000);
    await repo.saveDay(makeDay('2024-05-01', 4));
    await repo.saveSettings({ ...repo.getSettings(), onboardingDone: true });
    await repo.saveAiSettings({ ...repo.getAiSettings(), apiKey: 'sk-local-key-123456' });
    await repo.saveReview({
      scope: '2026-12',
      kind: 'month',
      title: '十二月',
      lede: '',
      sections: [{ heading: '节奏', body: '正文' }],
      quote: null,
      flowerName: '白雏菊',
      keywords: [],
      closing: '',
      tone: 'gentle',
      length: 'one',
      generatedAt: 10,
      sourceDays: 3,
      sourceKeys: ['2026-12-01'],
      quotedKeys: []
    });
    await repo.flush();
    const before = repo.snapshot();

    const next = repo.snapshot();
    next.days = [makeDay('2025-01-01', 4), makeDay('2025-01-02', 2)];
    next.settings = {
      currentMode: 'mood',
      habits: [],
      tasks: [],
      moodPalette: DEFAULT_MOOD_PALETTE,
      soundOn: false,
      powerSave: true,
      onboardingDone: false
    };
    next.wallet = { fertilizer: 7, ledger: [{ at: 10, delta: 7, reason: 'import' }] };
    next.catalog = [{ flowerId: 'daisy', unlocked: true, firstUnlockedAt: 20, seen: true }];
    next.meta = { schemaVersion: 99, createdAt: 1, lastOpenAt: 2 };

    await repo.replaceAll(next);

    expect(repo.listDays().map((record) => record.dateKey)).toEqual(['2025-01-01', '2025-01-02']);
    expect(repo.getDay('2024-05-01')).toBeNull();
    expect(repo.getSettings().currentMode).toBe('mood');
    expect(repo.getSettings().onboardingDone).toBe(true);
    expect(repo.getWallet().fertilizer).toBe(7);
    expect(repo.getCatalog()[0].flowerId).toBe('daisy');
    expect(repo.getMeta().schemaVersion).toBe(SCHEMA_VERSION);
    expect(repo.getMeta().createdAt).toBe(before.meta.createdAt);
    // 导入只替换业务数据：本机 Key 保留，旧记录派生的回顾清空。
    expect(repo.getAiSettings().apiKey).toBe('sk-local-key-123456');
    expect(repo.listReviews()).toEqual([]);
    expect(store.data.size).toBe(7);
    expect(store.data.has(StorageKey.DAYS)).toBe(true);
  });

  it('flush 失败回滚到替换前', async () => {
    const { store, repo } = await newRepo(1000);
    await repo.saveDay(makeDay('2024-05-01', 4));
    await repo.flush();
    const beforeDays = repo.listDays();
    const beforeWallet = repo.getWallet();

    const next = repo.snapshot();
    next.days = [makeDay('2025-01-01', 4)];
    next.wallet = { fertilizer: 9, ledger: [] };
    store.failFlush = true;

    await expect(repo.replaceAll(next)).rejects.toMatchObject({ code: REPO_ERR_STORE_WRITE });

    expect(repo.listDays()).toEqual(beforeDays);
    expect(repo.getDay('2025-01-01')).toBeNull();
    expect(repo.getWallet()).toEqual(beforeWallet);
  });

  it('非法记录直接拒绝，内存不变', async () => {
    const { repo } = await newRepo(1000);
    await repo.saveDay(makeDay('2024-05-01', 4));
    const before = repo.listDays();

    const next = repo.snapshot();
    next.days = [makeDay('bad-key', 4)];

    await expect(repo.replaceAll(next)).rejects.toMatchObject({ code: REPO_ERR_INVALID_DTO });
    expect(repo.listDays()).toEqual(before);
  });
});

describe('LocalRepository.snapshot', () => {
  it('返回深拷贝，调用方不能改内部状态', async () => {
    const { repo } = await newRepo();
    await repo.saveDay(makeDay('2024-05-01', 2));

    const snap = repo.snapshot();
    snap.days[0].stage = 0;
    snap.settings.onboardingDone = true;
    snap.wallet.fertilizer = 99;

    expect(repo.getDay('2024-05-01')?.stage).toBe(2);
    expect(repo.getSettings().onboardingDone).toBe(false);
    expect(repo.getWallet().fertilizer).toBe(0);

    await repo.flush();
  });

  it('markOnboardingDone 走 saveSettings', async () => {
    const { store, repo } = await newRepo();
    await repo.markOnboardingDone();
    expect(repo.getSettings().onboardingDone).toBe(true);

    await repo.flush();
    const persistedSettings = JSON.parse(store.data.get(StorageKey.SETTINGS) as string) as Record<string, Object>;
    expect(persistedSettings.onboardingDone).toBe(true);
  });
});
