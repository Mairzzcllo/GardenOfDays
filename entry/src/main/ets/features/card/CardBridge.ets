// M8 卡片桥：主进程把最新 CardView 推给所有已加桌卡片。
// 卡片刷新失败只记日志，绝不影响种花/提醒/导入主流程。
import { formBindingData, formInfo, formProvider } from '@kit.FormKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { IDataRepository } from '../../data/RepositoryPort';
import { toDayKey } from '../../domain/dateKey';
import { buildCardView, CardView } from './pure/cardModel';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';

export class CardBridge {
  static viewOf(repo: IDataRepository): CardView {
    return buildCardView({
      todayKey: toDayKey(new Date()),
      records: repo.listDays(),
      settings: repo.getSettings()
    });
  }

  /** 枚举所有运行中的卡片并推送同一份展示数据；无卡片/接口失败时静默返回。 */
  static async refreshAll(repo: IDataRepository | null): Promise<void> {
    if (repo === null) {
      return;
    }
    try {
      const view: CardView = CardBridge.viewOf(repo);
      const data: formBindingData.FormBindingData = formBindingData.createFormBindingData(view);
      const infos: formInfo.RunningFormInfo[] = await formProvider.getPublishedRunningFormInfos();
      for (const info of infos) {
        try {
          await formProvider.updateForm(info.formId, data);
        } catch (err) {
          const error: BusinessError = err as BusinessError;
          hilog.warn(DOMAIN, TAG, '[GOD] card update skipped form=%{public}s code=%{public}d',
            info.formId, error.code);
        }
      }
      hilog.info(DOMAIN, TAG, '[GOD] card refresh pushed=%{public}d', infos.length);
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      if (error.code === 16500100) {
        // 没有已加桌卡片时 FormMgr 无法给出配置信息，属正常空态。
        hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] no running card to refresh');
        return;
      }
      hilog.warn(DOMAIN, TAG, '[GOD] card refresh failed code=%{public}d: %{public}s',
        error.code, error.message);
    }
  }
}
