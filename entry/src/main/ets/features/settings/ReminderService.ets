// F2 每晚提醒：系统日历型提醒（应用不运行也能触发）。
// 设置页只调用本服务；提醒失败返回明确 reason，由页面回弹开关，不静默。
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Settings } from '../../data/Dto';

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

/** 默认 21:30；旧数据/非法值回落到默认。 */
export function reminderMinutesOf(settings: Settings): number {
  const value: number = settings.reminderMinutes === undefined ? 21 * 60 + 30 : settings.reminderMinutes;
  if (!Number.isFinite(value) || value < 0 || value >= 24 * 60) {
    return 21 * 60 + 30;
  }
  return Math.trunc(value);
}

/** `1290` → `21:30`。 */
export function reminderTimeLabel(minutes: number): string {
  const hour: number = Math.floor(minutes / 60);
  const minute: number = minutes % 60;
  return `${hour < 10 ? '0' : ''}${hour}:${minute < 10 ? '0' : ''}${minute}`;
}

export class ReminderService {
  /** 发布/重发每日提醒；已开启时先取消旧 id，避免一天多条。 */
  static async sync(settings: Settings, context: common.Context): Promise<ReminderResult> {
    const previousId: number = settings.reminderId === undefined ? -1 : settings.reminderId;
    if (settings.reminderOn !== true) {
      await ReminderService.cancel(previousId);
      return { ok: true, reminderId: -1, reason: 'disabled' };
    }
    try {
      const enabled: boolean = await notificationManager.isNotificationEnabled();
      if (!enabled) {
        await notificationManager.requestEnableNotification(context as common.UIAbilityContext);
      }
      const granted: boolean = await notificationManager.isNotificationEnabled();
      if (!granted) {
        return { ok: false, reminderId: previousId, reason: 'denied' };
      }
      await ReminderService.cancel(previousId);
      const minutes: number = reminderMinutesOf(settings);
      const abilityContext: common.UIAbilityContext = context as common.UIAbilityContext;
      const request: reminderAgentManager.ReminderRequestAlarm = {
        reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_ALARM,
        hour: Math.floor(minutes / 60),
        minute: minutes % 60,
        daysOfWeek: [1, 2, 3, 4, 5, 6, 7],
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
      hilog.info(DOMAIN, TAG, '[GOD] reminder published id=%{public}d time=%{public}s',
        id, reminderTimeLabel(minutes));
      return { ok: true, reminderId: id, reason: 'ok' };
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, '[GOD] reminder publish failed code=%{public}d: %{public}s',
        error.code, error.message);
      return { ok: false, reminderId: previousId, reason: 'failed' };
    }
  }

  /** 关闭/改时间时取消旧提醒；失败只记日志。 */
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
