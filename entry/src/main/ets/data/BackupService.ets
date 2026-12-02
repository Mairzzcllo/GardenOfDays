// 平台层：把 BackupPack 生成的文本文件写入缓存、压缩为 ZIP，经系统文件选择器保存。
// 导出只读：不写 Preferences、不 flush、不改任何内存状态。
import { common } from '@kit.AbilityKit';
import { BusinessError, zlib } from '@kit.BasicServicesKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BackupBuildInput, BackupBuildResult, buildBackup } from './BackupPack';
import { RepositorySnapshot } from './RepositoryPort';
import { toDayKey } from '../domain/dateKey';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';
const APP_VERSION_FALLBACK: string = '1.0.0';
const CACHE_DIR_NAME: string = 'god_backup';
const ERR_NO_SPACE: number = 13900025;
const ERR_QUOTA: number = 13900041;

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
