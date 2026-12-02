// 平台层：导出时把 BackupPack 生成的文本写入缓存并压缩为 ZIP；
// 导入时选择 ZIP、复制到沙箱、限体积、解压并读取文本，再交给纯逻辑解析。
// 导出只读；导入在 UI 确认后才调用 replaceAll。
import { common } from '@kit.AbilityKit';
import { BusinessError, zlib } from '@kit.BasicServicesKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  BACKUP_ERR_BAD_MANIFEST,
  BackupBuildInput,
  BackupBuildResult,
  BackupDataError,
  BackupFile,
  BackupRestorePlan,
  buildBackup,
  parseBackup,
  utf8ByteLength
} from './BackupPack';
import { IDataRepository, RepositorySnapshot } from './RepositoryPort';
import { SCHEMA_VERSION } from './Dto';
import { toDayKey } from '../domain/dateKey';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';
const APP_VERSION_FALLBACK: string = '1.0.0';
const CACHE_DIR_NAME: string = 'god_backup';
const IMPORT_DIR_NAME: string = 'god_import';
const ERR_NO_SPACE: number = 13900025;
const ERR_QUOTA: number = 13900041;
const ERR_DAMAGED_ZIP: number = 900003;
/** 解压前限制原始体积，避免 zip 炸弹。 */
const IMPORT_MAX_BYTES: number = 50 * 1024 * 1024;

/** 导出结果：成功、用户取消、失败三态；失败带稳定错误码供 UI 映射文案。 */
export class BackupExportResult {
  readonly ok: boolean;
  readonly cancelled: boolean;
  readonly fileName: string;
  readonly errorCode: string;

  constructor(ok: boolean, cancelled: boolean, fileName: string, errorCode: string) {
    this.ok = ok;
    this.cancelled = cancelled;
    this.fileName = fileName;
    this.errorCode = errorCode;
  }

  static success(fileName: string): BackupExportResult {
    return new BackupExportResult(true, false, fileName, '');
  }

  static cancel(): BackupExportResult {
    return new BackupExportResult(false, true, '', 'picker-cancelled');
  }

  static failure(code: string): BackupExportResult {
    return new BackupExportResult(false, false, '', code);
  }
}

export const BACKUP_EXPORT_REPO_MISSING: string = 'repo-missing';
export const BACKUP_EXPORT_PICKER_CANCELLED: string = 'picker-cancelled';
export const BACKUP_EXPORT_ZIP_FAILED: string = 'zip-failed';
export const BACKUP_EXPORT_WRITE_FAILED: string = 'write-failed';
export const BACKUP_EXPORT_NO_SPACE: string = 'no-space';

export const BACKUP_IMPORT_PICKER_FAILED: string = 'picker-failed';
export const BACKUP_IMPORT_COPY_FAILED: string = 'copy-failed';
export const BACKUP_IMPORT_TOO_LARGE: string = 'too-large';
export const BACKUP_IMPORT_DAMAGED_ZIP: string = 'damaged-zip';
export const BACKUP_IMPORT_ZIP_FAILED: string = 'import-zip-failed';
export const BACKUP_IMPORT_READ_FAILED: string = 'read-failed';
export const BACKUP_IMPORT_COMMIT_FAILED: string = 'commit-failed';

/** 选择并解析备份后的结果；成功时 plan 交由 UI 确认后提交。 */
export class BackupImportResult {
  readonly ok: boolean;
  readonly cancelled: boolean;
  readonly fileName: string;
  readonly errorCode: string;
  readonly plan: BackupRestorePlan | null;

  constructor(ok: boolean, cancelled: boolean, fileName: string, errorCode: string,
    plan: BackupRestorePlan | null) {
    this.ok = ok;
    this.cancelled = cancelled;
    this.fileName = fileName;
    this.errorCode = errorCode;
    this.plan = plan;
  }

  static success(fileName: string, plan: BackupRestorePlan): BackupImportResult {
    return new BackupImportResult(true, false, fileName, '', plan);
  }

  static cancel(): BackupImportResult {
    return new BackupImportResult(false, true, '', 'picker-cancelled', null);
  }

  static failure(code: string): BackupImportResult {
    return new BackupImportResult(false, false, '', code, null);
  }
}

function isNoSpace(err: Object): boolean {
  const code: number = (err as BusinessError).code;
  return code === ERR_NO_SPACE || code === ERR_QUOTA;
}

function removeRecursive(path: string): void {
  try {
    const stat: fileIo.Stat = fileIo.statSync(path);
    if (!stat.isDirectory()) {
      fileIo.unlinkSync(path);
      return;
    }
  } catch (err) {
    return;
  }
  let names: string[] = [];
  try {
    names = fileIo.listFileSync(path);
  } catch (err) {
    return;
  }
  for (const name of names) {
    removeRecursive(`${path}/${name}`);
  }
  try {
    fileIo.rmdirSync(path);
  } catch (err) {
    hilog.warn(DOMAIN, TAG, '[GOD] backup cleanup rmdir failed: %{public}s', (err as Error).message);
  }
}

function ensureDir(path: string): void {
  try {
    const stat: fileIo.Stat = fileIo.statSync(path);
    if (stat.isDirectory()) {
      return;
    }
  } catch (err) {
    // 不存在时继续创建；其他错误交给 mkdir 抛出。
  }
  fileIo.mkdirSync(path, true);
}

function ensureParent(path: string): void {
  const slash: number = path.lastIndexOf('/');
  if (slash > 0) {
    ensureDir(path.substring(0, slash));
  }
}

function writeText(path: string, content: string): void {
  ensureParent(path);
  const file: fileIo.File = fileIo.openSync(path,
    fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
  try {
    fileIo.writeSync(file.fd, content);
  } finally {
    fileIo.closeSync(file);
  }
}

function copyToUri(source: string, uri: string): void {
  const dest: fileIo.File = fileIo.openSync(uri,
    fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
  try {
    fileIo.copyFileSync(source, dest.fd);
  } finally {
    fileIo.closeSync(dest);
  }
}

/**
 * 导出全部数据。snapshot 由调用方在点击时读取（内存深拷贝），
 * 导出过程不再访问 Repository。
 */
export async function exportBackup(context: common.Context, snapshot: RepositorySnapshot,
  appVersion: string = APP_VERSION_FALLBACK): Promise<BackupExportResult> {
  const nowMs: number = Date.now();
  const todayKey: string = toDayKey(new Date());
  const timezoneOffsetMinutes: number = -new Date().getTimezoneOffset();
  const input: BackupBuildInput = {
    snapshot: snapshot,
    appVersion: appVersion,
    todayKey: todayKey,
    nowMs: nowMs,
    timezoneOffsetMinutes: timezoneOffsetMinutes
  };
  let built: BackupBuildResult;
  try {
    built = buildBackup(input);
  } catch (err) {
    hilog.error(DOMAIN, TAG, '[GOD] backup build failed: %{public}s', (err as Error).message);
    return BackupExportResult.failure(BACKUP_EXPORT_WRITE_FAILED);
  }

  const rootDir: string = `${context.cacheDir}/${CACHE_DIR_NAME}`;
  // 压缩「stage」父目录：默认不保留顶层源目录，于是 folderName 成为 ZIP 顶层的唯一文件夹。
  // 这样不依赖 API 26 的 keepTopLevelFolder，API 24 也能得到同样的目录结构。
  const stageDir: string = `${rootDir}/stage`;
  const folderPath: string = `${stageDir}/${built.folderName}`;
  const zipPath: string = `${rootDir}/${built.folderName}.zip`;
  const zipName: string = `${built.folderName}.zip`;
  let phase: string = 'write';

  try {
    removeRecursive(rootDir);
    ensureDir(folderPath);
    for (const file of built.files) {
      writeText(`${folderPath}/${file.path}`, file.content);
    }

    phase = 'zip';
    await zlib.compressFile(stageDir, zipPath, {});

    phase = 'picker';
    const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
    const uris: string[] = await documentPicker.save({ newFileNames: [zipName] });
    if (uris.length === 0) {
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] backup export cancelled by picker');
      return BackupExportResult.cancel();
    }

    phase = 'copy';
    copyToUri(zipPath, uris[0]);
    hilog.info(DOMAIN, TAG, '[GOD] backup export ok file=%{public}s bytes=%{public}d',
      zipName, built.files.length);
    return BackupExportResult.success(zipName);
  } catch (err) {
    const error: Error = err as Error;
    const code: string = isNoSpace(error) ? BACKUP_EXPORT_NO_SPACE :
      (phase === 'zip' ? BACKUP_EXPORT_ZIP_FAILED : BACKUP_EXPORT_WRITE_FAILED);
    hilog.error(DOMAIN, TAG, '[GOD] backup export failed phase=%{public}s code=%{public}s: %{public}s',
      phase, code, error.message);
    return BackupExportResult.failure(code);
  } finally {
    removeRecursive(rootDir);
  }
}

// ------------------------------------------------------------------ 导入（选择 → 解压 → 解析）

function copyUriToPath(uri: string, destPath: string): void {
  const source: fileIo.File = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
  try {
    const dest: fileIo.File = fileIo.openSync(destPath,
      fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
    try {
      fileIo.copyFileSync(source.fd, dest.fd);
    } finally {
      fileIo.closeSync(dest);
    }
  } finally {
    fileIo.closeSync(source);
  }
}

function readBackupFiles(rootDir: string): BackupFile[] {
  const files: BackupFile[] = [];
  collectBackupFiles(rootDir, '', files);
  return files;
}

function collectBackupFiles(dir: string, prefix: string, out: BackupFile[]): void {
  const names: string[] = fileIo.listFileSync(dir);
  for (const name of names) {
    const full: string = `${dir}/${name}`;
    const stat: fileIo.Stat = fileIo.statSync(full);
    if (stat.isDirectory()) {
      collectBackupFiles(full, `${prefix}${name}/`, out);
      continue;
    }
    const content: string = fileIo.readTextSync(full);
    out.push({
      path: `${prefix}${name}`,
      content: content,
      bytes: utf8ByteLength(content)
    });
  }
}

function fileNameFromUri(uri: string): string {
  const clean: string = uri.split('?')[0];
  const slash: number = clean.lastIndexOf('/');
  const raw: string = slash >= 0 ? clean.substring(slash + 1) : clean;
  try {
    return decodeURIComponent(raw);
  } catch (err) {
    return raw;
  }
}

function importErrorCode(err: Object, phase: string): string {
  const businessCode: number = (err as BusinessError).code;
  if (businessCode === ERR_DAMAGED_ZIP) {
    return BACKUP_IMPORT_DAMAGED_ZIP;
  }
  if (businessCode === ERR_NO_SPACE || businessCode === ERR_QUOTA) {
    return BACKUP_EXPORT_NO_SPACE;
  }
  const dataCode: string = (err as BackupDataError).code;
  if (typeof dataCode === 'string' && dataCode.length > 0) {
    return dataCode;
  }
  if (phase === 'picker') {
    return BACKUP_IMPORT_PICKER_FAILED;
  }
  if (phase === 'copy') {
    return BACKUP_IMPORT_COPY_FAILED;
  }
  if (phase === 'unzip') {
    return BACKUP_IMPORT_ZIP_FAILED;
  }
  if (phase === 'read') {
    return BACKUP_IMPORT_READ_FAILED;
  }
  return BACKUP_ERR_BAD_MANIFEST;
}

/**
 * 用户选择 ZIP → 复制到沙箱 → 限体积 → 解压 → 读取文本 → 纯逻辑解析。
 * 返回的 plan 只含内存数据，缓存目录在返回前清理；提交由 UI 二次确认后调用 replaceAll。
 */
export async function pickAndParseBackup(context: common.Context,
  repo: IDataRepository): Promise<BackupImportResult> {
  const rootDir: string = `${context.cacheDir}/${IMPORT_DIR_NAME}`;
  let phase: string = 'picker';
  let fileName: string = '备份.zip';
  try {
    const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
    const uris: string[] = await documentPicker.select({
      maxSelectNumber: 1,
      fileSuffixFilters: ['.zip']
    });
    if (uris.length === 0) {
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] backup import cancelled by picker');
      return BackupImportResult.cancel();
    }
    fileName = fileNameFromUri(uris[0]);

    removeRecursive(rootDir);
    ensureDir(rootDir);
    const zipPath: string = `${rootDir}/backup.zip`;
    phase = 'copy';
    copyUriToPath(uris[0], zipPath);

    phase = 'size';
    const originalBytes: number = await zlib.getOriginalSize(zipPath);
    if (originalBytes > IMPORT_MAX_BYTES) {
      hilog.warn(DOMAIN, TAG, '[GOD] backup import too large bytes=%{public}d', originalBytes);
      return BackupImportResult.failure(BACKUP_IMPORT_TOO_LARGE);
    }

    const outDir: string = `${rootDir}/out`;
    ensureDir(outDir);
    phase = 'unzip';
    await zlib.decompressFile(zipPath, outDir, {});

    phase = 'read';
    const files: BackupFile[] = readBackupFiles(outDir);
    phase = 'parse';
    const nowMs: number = Date.now();
    const plan: BackupRestorePlan = parseBackup(files, {
      schemaVersion: SCHEMA_VERSION,
      nowMs: nowMs,
      todayKey: toDayKey(new Date()),
      localMeta: repo.getMeta(),
      localSettings: repo.getSettings()
    });
    hilog.info(DOMAIN, TAG, '[GOD] backup import parsed file=%{public}s days=%{public}d warnings=%{public}d',
      fileName, plan.snapshot.days.length, plan.warnings.length);
    return BackupImportResult.success(fileName, plan);
  } catch (err) {
    const code: string = importErrorCode(err as Object, phase);
    hilog.error(DOMAIN, TAG, '[GOD] backup import failed phase=%{public}s code=%{public}s: %{public}s',
      phase, code, (err as Error).message);
    return BackupImportResult.failure(code);
  } finally {
    removeRecursive(rootDir);
  }
}
