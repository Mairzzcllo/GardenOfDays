// F2 每晚提醒：系统日历型一次性提醒（应用不运行也能触发）。
// 当天已有记录 → 下一次为明天；冷启动/回前台/种花/导入后由 rearm 重挂。
// 设置页只调用本服务；失败返回明确 reason，由页面回弹开关，不静默。
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Settings } from '../../data/Dto';
import { IDataRepository } from '../../data/RepositoryPort';
import { toDayKey } from '../../domain/dateKey';
import { nextReminderAt, reminderMinutesOf, reminderTimeLabel } from './pure/reminderPlan';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';
const NOTIFICATION_ID: number = 2048;
const REMINDER_TITLE: string = '今天的花还没种';
const REMINDER_CONTENT: string = '30 秒就够，种完就停';

export interface ReminderResult {
  ok: boolean;
  reminderId: number;
  reason: 'ok' | 'denied' | 'failed' | 'disabled';
}

function withReminderId(settings: Settings, reminderId: number): Settings {
  return {
    currentMode: settings.currentMode,
    habits: settings.habits,
    tasks: settings.tasks,
    moodPalette: settings.moodPalette,
    soundOn: settings.soundOn,
    powerSave: settings.powerSave,
    onboardingDone: settings.onboardingDone,
    reminderOn: settings.reminderOn === true,
    reminderMinutes: reminderMinutesOf(settings),
    reminderId: reminderId
  };
}

export class ReminderService {
  /** 串行化发布/取消：设置页 sync 与自动 rearm 不能交叉，否则会残留旧提醒。 */
  private static lock: Promise<void> = Promise.resolve();

  private static async exclusive<T>(task: () => Promise<T>): Promise<T> {
    const previous: Promise<void> = ReminderService.lock;
    let release: () => void = (): void => {
    };
    ReminderService.lock = new Promise<void>((resolve: () => void): void => {
      release = resolve;
    });
    await previous;
    try {
      return await task();
    } finally {
      release();
    }
  }

  /**
   * 发布/重发下一次提醒；已开启时先取消旧 id，避免两次并存。
   * hasTodayRecord 决定下一次是今天还是明天；requestPermission=false 用于自动重挂。
   */
  static sync(settings: Settings, context: common.Context, hasTodayRecord: boolean,
    requestPermission: boolean = true): Promise<ReminderResult> {
    return ReminderService.exclusive((): Promise<ReminderResult> => {
      return ReminderService.syncInternal(settings, context, hasTodayRecord, requestPermission);
    });
  }

  private static async syncInternal(settings: Settings, context: common.Context,
    hasTodayRecord: boolean, requestPermission: boolean): Promise<ReminderResult> {
    const previousId: number = settings.reminderId === undefined ? -1 : settings.reminderId;
    if (settings.reminderOn !== true) {
      await ReminderService.cancel(previousId);
      return { ok: true, reminderId: -1, reason: 'disabled' };
    }
    try {
      if (requestPermission) {
        const enabled: boolean = await notificationManager.isNotificationEnabled();
        if (!enabled) {
          await notificationManager.requestEnableNotification(context as common.UIAbilityContext);
        }
      }
      const granted: boolean = await notificationManager.isNotificationEnabled();
      if (!granted) {
        return { ok: false, reminderId: previousId, reason: 'denied' };
      }
      const minutes: number = reminderMinutesOf(settings);
      const nextAt: number = nextReminderAt(Date.now(), minutes, hasTodayRecord);
      const when: Date = new Date(nextAt);
      const abilityContext: common.UIAbilityContext = context as common.UIAbilityContext;
      const request: reminderAgentManager.ReminderRequestCalendar = {
        reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_CALENDAR,
        dateTime: {
          year: when.getFullYear(),
          month: when.getMonth() + 1,
          day: when.getDate(),
          hour: when.getHours(),
          minute: when.getMinutes(),
          second: 0
        },
        title: REMINDER_TITLE,
        content: REMINDER_CONTENT,
        notificationId: NOTIFICATION_ID,
        ringDuration: 0,
        snoozeTimes: 0,
        tapDismissed: true,
        wantAgent: {
          pkgName: abilityContext.abilityInfo.bundleName,
          abilityName: abilityContext.abilityInfo.name
        }
      };
      const id: number = await reminderAgentManager.publishReminder(request);
      // 发布成功后再取消旧 id：发布失败（如配额满）时仍保留原提醒。
      await ReminderService.cancel(previousId);
      hilog.info(DOMAIN, TAG, '[GOD] reminder published id=%{public}d at=%{public}s',
        id, `${when.getMonth() + 1}-${when.getDate()} ${reminderTimeLabel(minutes)}`);
      return { ok: true, reminderId: id, reason: 'ok' };
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, '[GOD] reminder publish failed code=%{public}d: %{public}s',
        error.code, error.message);
      return { ok: false, reminderId: previousId, reason: 'failed' };
    }
  }

  /**
   * 自动重挂：按当前记录与设置计算下一次，成功才把新 id 写盘。
   * 失败/通知被拒只记日志，不打断启动、种花或导入。
   */
  static rearm(repo: IDataRepository, context: common.Context): Promise<void> {
    return ReminderService.exclusive((): Promise<void> => {
      return ReminderService.rearmInternal(repo, context);
    });
  }

  private static async rearmInternal(repo: IDataRepository, context: common.Context): Promise<void> {
    try {
      const settings: Settings = repo.getSettings();
      const hasTodayRecord: boolean = repo.getDay(toDayKey(new Date())) !== null;
      const result: ReminderResult = await ReminderService.syncInternal(settings, context,
        hasTodayRecord, false);
      if (!result.ok) {
        hilog.warn(DOMAIN, TAG, '[GOD] reminder rearm skipped reason=%{public}s', result.reason);
        return;
      }
      // 发布期间设置可能被清除/导入/改写：只在新值仍与读到的值一致时落盘，
      // 否则撤销刚发布的那条，避免把已清除的提醒“复活”。
      const current: Settings = repo.getSettings();
      const unchanged: boolean = current.reminderOn === settings.reminderOn &&
        reminderMinutesOf(current) === reminderMinutesOf(settings) &&
        (current.reminderId === undefined ? -1 : current.reminderId) ===
        (settings.reminderId === undefined ? -1 : settings.reminderId);
      if (!unchanged) {
        await ReminderService.cancel(result.reminderId);
        hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] reminder rearm discarded, settings changed');
        return;
      }
      const previousId: number = settings.reminderId === undefined ? -1 : settings.reminderId;
      const nextId: number = settings.reminderOn === true ? result.reminderId : -1;
      if (nextId !== previousId) {
        await repo.saveSettings(withReminderId(settings, nextId));
        await repo.flush();
        hilog.info(DOMAIN, TAG, '[GOD] reminder rearm id=%{public}d (was %{public}d)',
          nextId, previousId);
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] reminder rearm failed: %{public}s', (err as Error).message);
    }
  }

  /** 关闭/改时间/重挂时取消旧提醒；失败只记日志。 */
  static async cancel(reminderId: number): Promise<void> {
    if (reminderId === undefined || reminderId <= 0) {
      return;
    }
    try {
      await reminderAgentManager.cancelReminder(reminderId);
      hilog.info(DOMAIN, TAG, '[GOD] reminder cancelled id=%{public}d', reminderId);
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, '[GOD] reminder cancel failed id=%{public}d code=%{public}d',
        reminderId, error.code);
    }
  }
}
