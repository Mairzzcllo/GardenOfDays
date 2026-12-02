import { describe, expect, it } from 'vitest';
import {
  BACKUP_ERR_BAD_MANIFEST,
  BACKUP_ERR_EMPTY,
  BACKUP_ERR_MISSING_MANIFEST,
  BACKUP_ERR_NEWER_SCHEMA,
  BACKUP_ERR_NOT_BACKUP,
  BACKUP_ERR_PATH_TRAVERSAL,
  BACKUP_ERR_UNSUPPORTED_FORMAT,
  BackupBuildResult,
  BackupFile,
  BackupParseOptions,
  buildBackup,
  parseBackup,
  utf8ByteLength
} from '../../entry/src/main/ets/data/BackupPack';
import {
  CatalogEntry,
  createDefaultMeta,
  createDefaultSettings,
  createDefaultWallet,
  DayRecord,
  SCHEMA_VERSION,
  Settings,
  Wallet
} from '../../entry/src/main/ets/data/Dto';
import { RepositorySnapshot } from '../../entry/src/main/ets/data/RepositoryPort';

function makeRecord(dateKey: string, status: DayRecord['status'] = 'bloomed', flowerId: string = 'lavender'): DayRecord {
  return {
    dateKey: dateKey,
    mode: 'mood',
    stage: 4,
    status: status,
    flowerId: flowerId,
    colorId: 'violet',
    habitIds: [],
    taskIds: [],
    totalCount: 1,
    completedIds: [],
    moodId: 'calm',
    note: '今天很安静',
    createdAt: 1000,
    updatedAt: 1000
  };
}

function snapshotWith(days: DayRecord[]): RepositorySnapshot {
  return {
    meta: createDefaultMeta(5000),
    days: days,
    settings: createDefaultSettings(),
    wallet: createDefaultWallet(),
    catalog: []
  };
}

function build(snapshot: RepositorySnapshot): BackupBuildResult {
  return buildBackup({
    snapshot: snapshot,
    appVersion: '1.0.0',
    todayKey: '2026-12-01',
    nowMs: 1796110200000,
    timezoneOffsetMinutes: 480
  });
}

function options(): BackupParseOptions {
  const localSettings: Settings = createDefaultSettings();
  localSettings.onboardingDone = true;
  return {
    schemaVersion: SCHEMA_VERSION,
    nowMs: 1796110300000,
    todayKey: '2026-12-01',
    localMeta: createDefaultMeta(42),
    localSettings: localSettings
  };
}

function cloneFiles(files: BackupFile[]): BackupFile[] {
  const out: BackupFile[] = [];
  for (const file of files) {
    out.push({ path: file.path, content: file.content, bytes: file.bytes });
  }
  return out;
}

function findFile(files: BackupFile[], path: string): BackupFile {
  const file = files.find((item) => item.path === path);
  if (file === undefined) {
    throw new Error(`file not found: ${path}`);
  }
  return file;
}

function editManifest(files: BackupFile[], editor: (bag: Record<string, Object>) => void): void {
  const manifest = findFile(files, 'manifest.json');
  const bag = JSON.parse(manifest.content) as Record<string, Object>;
  editor(bag);
  manifest.content = JSON.stringify(bag, null, 2);
  manifest.bytes = utf8ByteLength(manifest.content);
}

describe('BackupPack.parseBackup round-trip', () => {
  it('导出后可完整解析并保留设备级字段', () => {
    const wallet: Wallet = { fertilizer: 3, ledger: [{ at: 10, delta: 3, reason: 'starter' }] };
    const catalog: CatalogEntry[] = [
      { flowerId: 'daisy', unlocked: true, firstUnlockedAt: 20, seen: true }
    ];
    const snapshot: RepositorySnapshot = {
      meta: createDefaultMeta(5000),
      days: [makeRecord('2026-11-01'), makeRecord('2026-11-02', 'repaired')],
      settings: createDefaultSettings(),
      wallet: wallet,
      catalog: catalog
    };
    const built = build(snapshot);
    const plan = parseBackup(cloneFiles(built.files), options());

    expect(plan.snapshot.days.map((record) => record.dateKey)).toEqual(['2026-11-01', '2026-11-02']);
    expect(plan.snapshot.wallet.fertilizer).toBe(3);
    expect(plan.snapshot.catalog[0].flowerId).toBe('daisy');
    expect(plan.snapshot.settings.onboardingDone).toBe(true);
    expect(plan.snapshot.meta.createdAt).toBe(42);
    expect(plan.snapshot.meta.lastOpenAt).toBe(1796110300000);
    expect(plan.snapshot.meta.schemaVersion).toBe(SCHEMA_VERSION);
    expect(plan.counts.days).toBe(2);
    expect(plan.counts.repaired).toBe(1);
    expect(plan.warnings).toEqual([]);
  });

  it('带顶层文件夹前缀也能解析', () => {
    const built = build(snapshotWith([makeRecord('2026-11-01')]));
    const prefixed: BackupFile[] = [];
    for (const file of built.files) {
      prefixed.push({ path: `${built.folderName}/${file.path}`, content: file.content, bytes: file.bytes });
    }
    const plan = parseBackup(prefixed, options());
    expect(plan.snapshot.days.length).toBe(1);
  });
});

describe('BackupPack.parseBackup 版本与结构校验', () => {
  it('format 不符拒绝', () => {
    const files = build(snapshotWith([makeRecord('2026-11-01')])).files;
    editManifest(files, (bag) => {
      bag.format = 'other-backup';
    });
    expect(() => parseBackup(files, options())).toThrowError(expect.objectContaining({
      code: BACKUP_ERR_NOT_BACKUP
    }));
  });

  it('formatVersion 过高拒绝', () => {
    const files = build(snapshotWith([makeRecord('2026-11-01')])).files;
    editManifest(files, (bag) => {
      bag.formatVersion = 2;
    });
    expect(() => parseBackup(files, options())).toThrowError(expect.objectContaining({
      code: BACKUP_ERR_UNSUPPORTED_FORMAT
    }));
  });

  it('schemaVersion 过高拒绝', () => {
    const files = build(snapshotWith([makeRecord('2026-11-01')])).files;
    editManifest(files, (bag) => {
      bag.schemaVersion = 99;
    });
    expect(() => parseBackup(files, options())).toThrowError(expect.objectContaining({
      code: BACKUP_ERR_NEWER_SCHEMA
    }));
  });

  it('缺少 manifest 拒绝', () => {
    const files = build(snapshotWith([makeRecord('2026-11-01')])).files
      .filter((file) => file.path !== 'manifest.json');
    expect(() => parseBackup(files, options())).toThrowError(expect.objectContaining({
      code: BACKUP_ERR_MISSING_MANIFEST
    }));
  });

  it('路径穿越拒绝', () => {
    const files = build(snapshotWith([makeRecord('2026-11-01')])).files;
    editManifest(files, (bag) => {
      const list = bag.files as Object[];
      (list[0] as Record<string, Object>).path = '../evil.json';
    });
    expect(() => parseBackup(files, options())).toThrowError(expect.objectContaining({
      code: BACKUP_ERR_PATH_TRAVERSAL
    }));
  });

  it('声明文件缺失拒绝', () => {
    const files = build(snapshotWith([makeRecord('2026-11-01')])).files
      .filter((file) => file.path !== 'settings.json');
    expect(() => parseBackup(files, options())).toThrowError(expect.objectContaining({
      code: BACKUP_ERR_BAD_MANIFEST
    }));
  });

  it('空备份拒绝', () => {
    const files = build(snapshotWith([])).files;
    expect(() => parseBackup(files, options())).toThrowError(expect.objectContaining({
      code: BACKUP_ERR_EMPTY
    }));
  });
});

describe('BackupPack.parseBackup 数据容错', () => {
  it('坏记录跳过并计数', () => {
    const built = build(snapshotWith([makeRecord('2026-11-01')]));
    const dayFile = findFile(built.files, 'days/2026-11.json');
    const bag = JSON.parse(dayFile.content) as Record<string, Object>;
    const days = bag.days as Record<string, Object>;
    days['2026-11-02'] = { dateKey: '2026-11-02', stage: 99 };
    dayFile.content = JSON.stringify(bag, null, 2);
    dayFile.bytes = utf8ByteLength(dayFile.content);
    editManifest(built.files, (manifest) => {
      const files = manifest.files as Object[];
      for (const item of files) {
        const entry = item as Record<string, Object>;
        if (entry.path === 'days/2026-11.json') {
          entry.bytes = dayFile.bytes;
        }
      }
    });

    const plan = parseBackup(built.files, options());
    expect(plan.snapshot.days.length).toBe(1);
    expect(plan.skippedDays).toBe(1);
    expect(plan.warnings.some((warning) => warning.indexOf('跳过 1 条') >= 0)).toBe(true);
  });

  it('未知花 id 与未来日期给出警告', () => {
    const plan = parseBackup(build(snapshotWith([
      makeRecord('2026-12-02', 'bloomed', 'mystery_flower')
    ])).files, options());
    expect(plan.unknownFlowers).toEqual(['mystery_flower']);
    expect(plan.warnings.some((warning) => warning.indexOf('未知花') >= 0)).toBe(true);
    expect(plan.warnings.some((warning) => warning.indexOf('未来日期') >= 0)).toBe(true);
  });

  it('字节数不符只警告', () => {
    const built = build(snapshotWith([makeRecord('2026-11-01')]));
    editManifest(built.files, (bag) => {
      const files = bag.files as Object[];
      for (const item of files) {
        const entry = item as Record<string, Object>;
        if (entry.path === 'settings.json') {
          entry.bytes = 1;
        }
      }
    });
    const plan = parseBackup(built.files, options());
    expect(plan.warnings.some((warning) => warning.indexOf('字节数不符') >= 0)).toBe(true);
  });
});
