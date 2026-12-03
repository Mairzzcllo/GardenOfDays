import { describe, expect, it } from 'vitest';
import {
  decodeDays,
  encodeDays,
  encodeJson,
  migrateMeta,
  sanitizeCatalog,
  sanitizeDayRecord,
  sanitizeSettings,
  sanitizeWallet
} from '../../entry/src/main/ets/data/Migration';
import {
  CatalogEntry,
  DEFAULT_MOOD_PALETTE,
  DayRecord,
  SCHEMA_VERSION,
  Settings,
  Wallet
} from '../../entry/src/main/ets/data/Dto';
import {
  REPO_ERR_INVALID_DTO,
  RepositoryError
} from '../../entry/src/main/ets/data/RepositoryPort';

function baseSettings(): Settings {
  return {
    currentMode: 'checkin',
    habits: [],
    tasks: [],
    moodPalette: DEFAULT_MOOD_PALETTE,
    soundOn: true,
    powerSave: false,
    onboardingDone: false
  };
}

function baseDay(): DayRecord {
  return {
    dateKey: '2024-03-05',
    mode: 'checkin',
    stage: 2,
    status: 'growing',
    flowerId: 'daisy',
    colorId: 'amber',
    habitIds: ['h1'],
    taskIds: [],
    totalCount: 1,
    completedIds: [],
    moodId: null,
    note: 'ok',
    createdAt: 1000,
    updatedAt: 2000
  };
}

function expectRepoError(run: () => void, code: string): void {
  let caught: Error | null = null;
  try {
    run();
  } catch (err) {
    caught = err as Error;
  }
  expect(caught).toBeInstanceOf(RepositoryError);
  expect((caught as RepositoryError).code).toBe(code);
}

describe('sanitizeSettings', () => {
  it('缺字段时回落默认值', () => {
    const out = sanitizeSettings({} as Settings, 1234);
    expect(out.currentMode).toBe('checkin');
    expect(out.habits).toEqual([]);
    expect(out.tasks).toEqual([]);
    expect(out.moodPalette).toEqual(DEFAULT_MOOD_PALETTE);
    expect(out.soundOn).toBe(true);
    expect(out.powerSave).toBe(false);
    expect(out.onboardingDone).toBe(false);
  });

  it('保留合法字段，非法枚举回落', () => {
    const input = {
      ...baseSettings(),
      currentMode: 'flying',
      soundOn: 'yes',
      powerSave: 1,
      onboardingDone: null
    } as unknown as Settings;
    const out = sanitizeSettings(input, 1234);
    expect(out.currentMode).toBe('checkin');
    expect(out.soundOn).toBe(true);
    expect(out.powerSave).toBe(false);
    expect(out.onboardingDone).toBe(false);
  });

  it('habits/tasks 超过 5 项时截断并重排 order 为 0..n-1', () => {
    const habits = [];
    for (let i = 0; i < 7; i++) {
      habits.push({
        id: `h${i}`,
        name: `H${i}`,
        colorId: 'mint',
        enabled: true,
        order: i + 3,
        createdAt: 100
      });
    }
    const out = sanitizeSettings({ ...baseSettings(), habits }, 777);
    expect(out.habits.length).toBe(5);
    expect(out.habits.map((item) => item.id)).toEqual(['h0', 'h1', 'h2', 'h3', 'h4']);
    expect(out.habits.map((item) => item.order)).toEqual([0, 1, 2, 3, 4]);
  });

  it('order 乱序时按数组顺序重排，非法 enabled/createdAt 就地修正', () => {
    const input = {
      ...baseSettings(),
      habits: [
        { id: 'a', name: 'A', colorId: 'mint', enabled: 'on', order: 5, createdAt: -1 },
        { id: 'b', name: 'B', colorId: 'mint', enabled: true, order: 2, createdAt: 42 }
      ]
    } as unknown as Settings;
    const out = sanitizeSettings(input, 999);
    expect(out.habits.map((item) => item.order)).toEqual([0, 1]);
    expect(out.habits[0].enabled).toBe(true);
    expect(out.habits[0].createdAt).toBe(999);
    expect(out.habits[1].createdAt).toBe(42);
  });

  it('moodPalette 非法或缺失时回落默认色板，且返回副本', () => {
    const empty = sanitizeSettings({ ...baseSettings(), moodPalette: [] }, 1);
    expect(empty.moodPalette).toEqual(DEFAULT_MOOD_PALETTE);
    expect(empty.moodPalette).not.toBe(DEFAULT_MOOD_PALETTE);

    const missing = sanitizeSettings({ ...baseSettings(), moodPalette: undefined } as unknown as Settings, 1);
    expect(missing.moodPalette).toEqual(DEFAULT_MOOD_PALETTE);

    const custom = sanitizeSettings({
      ...baseSettings(),
      moodPalette: [
        { id: 'joy', name: 'Joy', colorId: 'amber' },
        { id: 42, name: 'Bad', colorId: 'mint' }
      ]
    } as unknown as Settings, 1);
    expect(custom.moodPalette).toEqual([{ id: 'joy', name: 'Joy', colorId: 'amber' }]);
  });

  it('habits 不是数组时回落空数组', () => {
    const out = sanitizeSettings({ ...baseSettings(), habits: 'nope' } as unknown as Settings, 1);
    expect(out.habits).toEqual([]);
  });
});

describe('sanitizeDayRecord', () => {
  it('保留合法记录', () => {
    const out = sanitizeDayRecord(baseDay());
    expect(out).toEqual(baseDay());
  });

  it('stage 越界或非整数抛 invalid-dto', () => {
    expectRepoError(() => sanitizeDayRecord({ ...baseDay(), stage: -1 }), REPO_ERR_INVALID_DTO);
    expectRepoError(() => sanitizeDayRecord({ ...baseDay(), stage: 5 }), REPO_ERR_INVALID_DTO);
    expectRepoError(() => sanitizeDayRecord({ ...baseDay(), stage: 2.5 }), REPO_ERR_INVALID_DTO);
  });

  it('非法 dateKey 抛 invalid-dto', () => {
    expectRepoError(() => sanitizeDayRecord({ ...baseDay(), dateKey: '2024-13-01' }), REPO_ERR_INVALID_DTO);
    expectRepoError(() => sanitizeDayRecord({ ...baseDay(), dateKey: 'today' }), REPO_ERR_INVALID_DTO);
    expectRepoError(() => sanitizeDayRecord({ ...baseDay(), dateKey: '' }), REPO_ERR_INVALID_DTO);
  });

  it('非法 mode/status 回落为 checkin/growing，合法值保留', () => {
    const bad = sanitizeDayRecord({ ...baseDay(), mode: 'flying', status: 'sleeping' } as unknown as DayRecord);
    expect(bad.mode).toBe('checkin');
    expect(bad.status).toBe('growing');

    const good = sanitizeDayRecord({ ...baseDay(), mode: 'mood', status: 'bloomed' });
    expect(good.mode).toBe('mood');
    expect(good.status).toBe('bloomed');
  });

  it('数组缺失或类型错误时回落空数组', () => {
    const out = sanitizeDayRecord({
      ...baseDay(),
      habitIds: undefined,
      taskIds: null,
      completedIds: 'h1,h2'
    } as unknown as DayRecord);
    expect(out.habitIds).toEqual([]);
    expect(out.taskIds).toEqual([]);
    expect(out.completedIds).toEqual([]);

    const filtered = sanitizeDayRecord({
      ...baseDay(),
      habitIds: ['a', 42, 'b']
    } as unknown as DayRecord);
    expect(filtered.habitIds).toEqual(['a', 'b']);
  });

  it('note/moodId/totalCount/时间戳就地修正', () => {
    const out = sanitizeDayRecord({
      ...baseDay(),
      note: 42,
      moodId: 7,
      totalCount: -3,
      createdAt: -1,
      updatedAt: 'later'
    } as unknown as DayRecord);
    expect(out.note).toBe('');
    expect(out.moodId).toBeNull();
    expect(out.totalCount).toBe(0);
    expect(out.createdAt).toBe(0);
    expect(out.updatedAt).toBe(0);

    const kept = sanitizeDayRecord({ ...baseDay(), moodId: 'joy', totalCount: 2.9 });
    expect(kept.moodId).toBe('joy');
    expect(kept.totalCount).toBe(2);
  });
});

describe('sanitizeWallet', () => {
  it('花肥数量非负，账本丢弃非法项并保留负 delta', () => {
    const input = {
      fertilizer: -3,
      ledger: [
        { at: 100, delta: -1, reason: 'repair' },
        { at: -1, delta: 2.7, reason: 5 },
        null,
        'bad'
      ]
    } as unknown as Wallet;
    const out = sanitizeWallet(input);
    expect(out.fertilizer).toBe(0);
    expect(out.ledger.length).toBe(2);
    expect(out.ledger[0]).toEqual({ at: 100, delta: -1, reason: 'repair' });
    expect(out.ledger[1].at).toBe(0);
    expect(out.ledger[1].delta).toBe(2);
    expect(out.ledger[1].reason).toBe('');
  });

  it('ledger 缺失时回落空数组', () => {
    expect(sanitizeWallet({ fertilizer: 4 } as unknown as Wallet)).toEqual({ fertilizer: 4, ledger: [] });
  });
});

describe('sanitizeCatalog', () => {
  it('丢弃无 flowerId 的项，布尔与时间戳兜底', () => {
    const input = [
      { flowerId: 'daisy', unlocked: true, firstUnlockedAt: 500, seen: false },
      { flowerId: 'rose', unlocked: 'yes', firstUnlockedAt: -9, seen: 1 },
      { flowerId: '', unlocked: true, firstUnlockedAt: 1, seen: true },
      null
    ] as unknown as CatalogEntry[];
    const out = sanitizeCatalog(input);
    expect(out.length).toBe(2);
    expect(out[0]).toEqual({ flowerId: 'daisy', unlocked: true, firstUnlockedAt: 500, seen: false });
    expect(out[1]).toEqual({ flowerId: 'rose', unlocked: false, firstUnlockedAt: 0, seen: false });
  });

  it('非数组输入返回空数组', () => {
    expect(sanitizeCatalog(undefined as unknown as CatalogEntry[])).toEqual([]);
  });
});

describe('migrateMeta', () => {
  it('旧版本补齐 schemaVersion 并修正时间戳', () => {
    const out = migrateMeta({ schemaVersion: 0, createdAt: 500, lastOpenAt: -2 }, 9000);
    expect(out.schemaVersion).toBe(SCHEMA_VERSION);
    expect(out.createdAt).toBe(500);
    expect(out.lastOpenAt).toBe(9000);
  });

  it('当前版本保留合法时间戳', () => {
    const out = migrateMeta({ schemaVersion: SCHEMA_VERSION, createdAt: 100, lastOpenAt: 200 }, 9000);
    expect(out).toEqual({ schemaVersion: SCHEMA_VERSION, createdAt: 100, lastOpenAt: 200 });
  });

  it('schemaVersion 高于当前版本抛 invalid-dto', () => {
    expectRepoError(
      () => migrateMeta({ schemaVersion: SCHEMA_VERSION + 1, createdAt: 1, lastOpenAt: 1 }, 1),
      REPO_ERR_INVALID_DTO
    );
  });
});

describe('encodeDays / decodeDays', () => {
  it('encodeDays 按 dateKey 升序输出持久化对象', () => {
    const early = { ...baseDay(), dateKey: '2024-01-01' };
    const late = { ...baseDay(), dateKey: '2024-02-01', stage: 4, status: 'bloomed' as const };
    const encoded = encodeDays([late, early]);
    expect(encoded).toBe(`{"2024-01-01":${JSON.stringify(early)},"2024-02-01":${JSON.stringify(late)}}`);
  });

  it('decodeDays 跳过非法项，保留好项', () => {
    const good = baseDay();
    const raw: Object = {
      '2024-03-05': good,
      '2024-03-06': { ...good, dateKey: '2024-03-06', stage: 9 },
      'bad-key': { ...good, dateKey: 'bad-key' },
      '2024-03-07': 42,
      '2024-03-08': { ...good, dateKey: '2024-03-08', mode: 'mood', status: 'bloomed' }
    };
    const out = decodeDays(raw);
    expect(out.map((item) => item.dateKey)).toEqual(['2024-03-05', '2024-03-08']);
    expect(out[1].mode).toBe('mood');
  });

  it('decodeDays(null) 返回空数组', () => {
    expect(decodeDays(null)).toEqual([]);
  });

  it('encode/decode 往返一致', () => {
    const day = baseDay();
    const parsed = JSON.parse(encodeDays([day])) as Object;
    expect(decodeDays(parsed)).toEqual([day]);
  });
});

describe('encodeJson', () => {
  it('序列化为紧凑 JSON', () => {
    const value: Object = { a: 1, b: ['x'] };
    expect(encodeJson(value)).toBe('{"a":1,"b":["x"]}');
  });
});

describe('sanitizeDayRecord note 归一（M2 决议）', () => {
  it('折行为单空格、去首尾空白', () => {
    const out = sanitizeDayRecord({ ...baseDay(), note: '  今天\n很\r\n好  ' });
    expect(out.note).toBe('今天 很 好');
  });

  it('超过 200 字符截断', () => {
    const out = sanitizeDayRecord({ ...baseDay(), note: 'a'.repeat(250) });
    expect(out.note.length).toBe(200);
    expect(out.note).toBe('a'.repeat(200));
  });
});

describe('sanitizeWallet 流水上限（M2 决议）', () => {
  it('超过 200 条保留最近 200 条', () => {
    const ledger = [];
    for (let i = 0; i < 250; i++) {
      ledger.push({ at: i, delta: -1, reason: `r${i}` });
    }
    const out = sanitizeWallet({ fertilizer: 10, ledger });
    expect(out.ledger.length).toBe(200);
    expect(out.ledger[0].at).toBe(50);
    expect(out.ledger[199].at).toBe(249);
  });
});
