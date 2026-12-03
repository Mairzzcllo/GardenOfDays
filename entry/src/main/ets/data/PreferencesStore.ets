/**
 * Preferences 适配层：把系统 Preferences 收敛为 StorePort。
 * UI 不得直接使用本文件；只由装配层（EntryAbility / Bootstrap）创建并注入 LocalRepository。
 */
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { REPO_ERR_STORE_WRITE, RepositoryError, StorePort } from './RepositoryPort';

const STORE_NAME: string = 'god_store';

function writeError(action: string, err: Error): RepositoryError {
  return new RepositoryError(REPO_ERR_STORE_WRITE, `preferences ${action} failed: ${err.message}`);
}

export class PreferencesStore implements StorePort {
  private readonly prefs: preferences.Preferences;

  constructor(prefs: preferences.Preferences) {
    this.prefs = prefs;
  }

  async getString(key: string, defaultValue: string): Promise<string> {
    try {
      const value: preferences.ValueType = await this.prefs.get(key, defaultValue);
      return typeof value === 'string' ? value : defaultValue;
    } catch (err) {
      throw writeError('get', err as Error);
    }
  }

  async putString(key: string, value: string): Promise<void> {
    try {
      await this.prefs.put(key, value);
    } catch (err) {
      throw writeError('put', err as Error);
    }
  }

  async remove(key: string): Promise<void> {
    try {
      await this.prefs.delete(key);
    } catch (err) {
      throw writeError('delete', err as Error);
    }
  }

  async flush(): Promise<void> {
    try {
      await this.prefs.flush();
    } catch (err) {
      throw writeError('flush', err as Error);
    }
  }

  async clear(): Promise<void> {
    try {
      await this.prefs.clear();
    } catch (err) {
      throw writeError('clear', err as Error);
    }
  }
}

/** 打开 `god_store`（名称见本文件常量）并包装为 StorePort 实现。 */
export async function openPreferencesStore(context: common.Context): Promise<PreferencesStore> {
  try {
    const options: preferences.Options = { name: STORE_NAME };
    const prefs: preferences.Preferences = await preferences.getPreferences(context, options);
    return new PreferencesStore(prefs);
  } catch (err) {
    throw writeError('open', err as Error);
  }
}

/**
 * 卡片进程专用：先清 Preferences 缓存再打开，避免读到主进程写入前的旧值。
 * 主应用进程不要调用，避免打断自身缓存。
 */
export async function openPreferencesStoreFresh(context: common.Context): Promise<PreferencesStore> {
  const options: preferences.Options = { name: STORE_NAME };
  try {
    await preferences.removePreferencesFromCache(context, options);
  } catch (err) {
    // 清理失败继续用当前缓存，卡片更新失败只记日志，不影响主应用。
  }
  return openPreferencesStore(context);
}
