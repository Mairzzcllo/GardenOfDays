import { describe, expect, it } from 'vitest';
import {
  BACKUP_FORMAT,
  BACKUP_FORMAT_VERSION,
  BackupBuildInput,
  BackupBuildResult,
  backupBaseName,
  buildBackup,
  formatExportedAtLocal,
  utf8ByteLength
} from '../../entry/src/main/ets/data/BackupPack';
import {
  CatalogEntry,
  createDefaultMeta,
  createDefaultSettings,
  createDefaultWallet,
  DayRecord,
  DayStatus,
  SCHEMA_VERSION,
  Settings,
  Wallet
} from '../../entry/src/main/ets/data/Dto';
import { RepositorySnapshot } from '../../entry/src/main/ets/data/RepositoryPort';

function makeRecord(dateKey: string, status: DayStatus = 'bloomed', note: string = '今天很安静'): DayRecord {
  return {
    dateKey: dateKey,
    mode: 'mood',
    stage: 4,
    status: status,
    flowerId: 'lavender',
    colorId: 'violet',
    habitIds: [],
    taskIds: [],
    totalCount: 1,
    completedIds: [],
    moodId: 'calm',
    note: note,
    createdAt: 1793462400000,
    updatedAt: 1793462400000
  };
}

function makeSnapshot(days: DayRecord[], settings?: Settings, wallet?: Wallet,
  catalog?: CatalogEntry[]): RepositorySnapshot {
  return {
    meta: createDefaultMeta(1700000000000),
    days: days,
    settings: settings === undefined ? createDefaultSettings() : settings,
    wallet: wallet === undefined ? createDefaultWallet() : wallet,
    catalog: catalog === undefined ? [] : catalog
  };
}

function makeInput(snapshot: RepositorySnapshot): BackupBuildInput {
  return {
    snapshot: snapshot,
    appVersion: '1.0.0',
    todayKey: '2026-12-01',
    nowMs: 1796110200000,
    timezoneOffsetMinutes: 480
  };
}

describe('BackupPack.utf8ByteLength', () => {
  it('按 UTF-8 计算 ASCII / 中文 / emoji', () => {
    expect(utf8ByteLength('abc')).toBe(3);
    expect(utf8ByteLength('中')).toBe(3);
    expect(utf8ByteLength('🌱')).toBe(4);
    expect(utf8ByteLength('a中🌱')).toBe(8);
  });
});

describe('BackupPack 时间与文件名', () => {
  it('导出时间带本地偏移', () => {
    expect(formatExportedAtLocal(1796110200000, 480)).toBe('2026-12-01T15:30:00+08:00');
    expect(formatExportedAtLocal(1796110200000, -300)).toBe('2026-12-01T02:30:00-05:00');
  });

  it('文件夹名使用本地时间', () => {
    expect(backupBaseName(1796110200000, 480)).toBe('GardenOfDays-backup-2026-12-01_1530');
  });
});

describe('BackupPack.buildBackup', () => {
  it('空数据也生成完整容器', () => {
    const result: BackupBuildResult = buildBackup(makeInput(makeSnapshot([])));
    expect(result.folderName).toBe('GardenOfDays-backup-2026-12-01_1530');
    expect(result.files.map((file) => file.path)).toEqual([
      'manifest.json',
      'settings.json',
      'wallet.json',
      'catalog.json',
      'dictionary.json',
      'days.csv',
      'README.txt'
    ]);
    expect(result.manifest.format).toBe(BACKUP_FORMAT);
    expect(result.manifest.formatVersion).toBe(BACKUP_FORMAT_VERSION);
    expect(result.manifest.schemaVersion).toBe(SCHEMA_VERSION);
    expect(result.manifest.range).toEqual({ firstDayKey: '', lastDayKey: '' });
    expect(result.manifest.counts).toEqual({
      months: 0,
      days: 0,
      bloomed: 0,
      withered: 0,
      repaired: 0,
      growing: 0,
      catalogUnlocked: 0
    });
    expect(result.manifest.files.length).toBe(6);
  });

  it('跨年按月份升序生成 day 文件并统计', () => {
    const records: DayRecord[] = [
      makeRecord('2026-01-02', 'withered'),
      makeRecord('2025-11-30', 'repaired'),
      makeRecord('2026-01-01', 'growing'),
      makeRecord('2025-12-01', 'bloomed')
    ];
    const catalog: CatalogEntry[] = [
      { flowerId: 'daisy', unlocked: true, firstUnlockedAt: 1, seen: true },
      { flowerId: 'tulip', unlocked: false, firstUnlockedAt: 0, seen: false }
    ];
    const result: BackupBuildResult = buildBackup(makeInput(makeSnapshot(records, undefined, undefined, catalog)));
    expect(result.files.map((file) => file.path)).toEqual([
      'manifest.json',
      'days/2025-11.json',
      'days/2025-12.json',
      'days/2026-01.json',
      'settings.json',
      'wallet.json',
      'catalog.json',
      'dictionary.json',
      'days.csv',
      'README.txt'
    ]);
    expect(result.manifest.counts.months).toBe(3);
    expect(result.manifest.counts.days).toBe(4);
    expect(result.manifest.counts.bloomed).toBe(1);
    expect(result.manifest.counts.withered).toBe(1);
    expect(result.manifest.counts.repaired).toBe(1);
    expect(result.manifest.counts.growing).toBe(1);
    expect(result.manifest.counts.catalogUnlocked).toBe(1);
    expect(result.manifest.range).toEqual({ firstDayKey: '2025-11-30', lastDayKey: '2026-01-02' });

    const marchFile = result.files.find((file) => file.path === 'days/2026-01.json');
    expect(marchFile).toBeDefined();
    expect(marchFile?.bytes).toBe(utf8ByteLength(marchFile?.content ?? ''));
  });

  it('day JSON 键顺序固定，且 month 与文件名一致', () => {
    const result: BackupBuildResult = buildBackup(makeInput(makeSnapshot([
      makeRecord('2026-11-01')
    ])));
    const file = result.files.find((item) => item.path === 'days/2026-11.json');
    expect(file).toBeDefined();
    const text: string = file?.content ?? '';
    expect(text.indexOf('"month": "2026-11"')).toBeGreaterThanOrEqual(0);
    expect(text.indexOf('"dateKey"')).toBeLessThan(text.indexOf('"mode"'));
    expect(text.indexOf('"mode"')).toBeLessThan(text.indexOf('"stage"'));
    expect(text.indexOf('"createdAt"')).toBeLessThan(text.indexOf('"updatedAt"'));
    expect(text).toContain('"moodId": "calm"');
    expect(text).toContain('"habitIds": []');
  });

  it('manifest 列出全部文件且字节数一致', () => {
    const result: BackupBuildResult = buildBackup(makeInput(makeSnapshot([
      makeRecord('2026-11-01')
    ])));
    for (const entry of result.manifest.files) {
      const file = result.files.find((item) => item.path === entry.path);
      expect(file).toBeDefined();
      expect(entry.bytes).toBe(file?.bytes);
      expect(entry.bytes).toBe(utf8ByteLength(file?.content ?? ''));
    }
    expect(result.manifest.files.some((entry) => entry.path === 'days/2026-11.json')).toBe(true);
    expect(result.manifest.files.some((entry) => entry.path === 'manifest.json')).toBe(false);
  });
});

describe('BackupPack CSV', () => {
  it('带 BOM、CRLF，并转义逗号/引号/换行', () => {
    const record: DayRecord = makeRecord('2026-11-01', 'repaired', '含,逗号"引号"\n换行');
    const result: BackupBuildResult = buildBackup(makeInput(makeSnapshot([record])));
    const csv = result.files.find((file) => file.path === 'days.csv')?.content ?? '';
    expect(csv.charCodeAt(0)).toBe(0xFEFF);
    expect(csv).toContain('\r\n');
    expect(csv).toContain('dateKey,flowerId,flowerName,colorId,mode,modeLabel,status,statusLabel,stage,stageLabel,moodId,moodName,note,completedCount,totalCount,late');
    expect(csv).toContain('2026-11-01,lavender,薰衣草,violet,mood,心情记录,repaired,已补救,4,绽放,calm,平静,"含,逗号""引号""\n换行",0,1,0');
  });

  it('心情为空时 mood 两列为空', () => {
    const record: DayRecord = makeRecord('2026-11-02', 'bloomed', '');
    record.moodId = null;
    const result = buildBackup(makeInput(makeSnapshot([record])));
    const csv = result.files.find((file) => file.path === 'days.csv')?.content ?? '';
    expect(csv).toContain('2026-11-02,lavender,薰衣草,violet,mood,心情记录,bloomed,已绽放,4,绽放,,,,0,1,0');
  });
});

describe('BackupPack 其他文件', () => {
  it('settings / wallet / catalog / dictionary 结构稳定', () => {
    const wallet: Wallet = {
      fertilizer: 4,
      ledger: [{ at: 1000, delta: 3, reason: 'starter' }]
    };
    const result = buildBackup(makeInput(makeSnapshot([], undefined, wallet, [
      { flowerId: 'tulip', unlocked: false, firstUnlockedAt: 0, seen: false }
    ])));
    const settings = result.files.find((file) => file.path === 'settings.json')?.content ?? '';
    expect(settings).toContain('"onboardingDone": false');
    const walletText = result.files.find((file) => file.path === 'wallet.json')?.content ?? '';
    expect(walletText).toContain('"fertilizer": 4');
    expect(walletText).toContain('"reason": "starter"');
    const catalog = result.files.find((file) => file.path === 'catalog.json')?.content ?? '';
    expect(catalog).toContain('"flowerId": "tulip"');
    const dictionary = result.files.find((file) => file.path === 'dictionary.json')?.content ?? '';
    expect(dictionary).toContain('"flowers"');
    expect(dictionary).toContain('"moods"');
    expect(dictionary).toContain('"value": 4');
  });

  it('README 提示明文与 3D 资源不含', () => {
    const result = buildBackup(makeInput(makeSnapshot([])));
    const readme = result.files.find((file) => file.path === 'README.txt')?.content ?? '';
    expect(readme).toContain('明文');
    expect(readme).toContain('3D');
    expect(readme).toContain('schemaVersion');
  });
});
