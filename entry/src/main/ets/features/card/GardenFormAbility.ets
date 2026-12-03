// M8 卡片生命周期：只读快照 → buildCardView → updateForm。
// 卡片进程与主应用共享沙箱，但读盘前清缓存；本文件不写任何数据。
import { FormExtensionAbility, formBindingData, formInfo, formProvider } from '@kit.FormKit';
import { Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { createDefaultSettings } from '../../data/Dto';
import { LocalRepository } from '../../data/LocalRepository';
import { openPreferencesStoreFresh } from '../../data/PreferencesStore';
import { toDayKey } from '../../domain/dateKey';
import { buildCardView, CardView } from './pure/cardModel';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';

function placeholderView(): CardView {
  return buildCardView({
    todayKey: toDayKey(new Date()),
    records: [],
    settings: createDefaultSettings()
  });
}

export default class GardenFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const formId: string = this.formIdOf(want);
    this.refresh(formId);
    return formBindingData.createFormBindingData(placeholderView());
  }

  onUpdateForm(formId: string): void {
    this.refresh(formId);
  }

  onFormEvent(formId: string, message: string): void {
    hilog.info(DOMAIN, TAG, '[GOD] card event form=%{public}s size=%{public}d',
      formId, message.length);
    this.refresh(formId);
  }

  onRemoveForm(formId: string): void {
    hilog.info(DOMAIN, TAG, '[GOD] card removed form=%{public}s', formId);
  }

  private formIdOf(want: Want): string {
    if (want.parameters === undefined) {
      return '';
    }
    const value: Object = want.parameters[formInfo.FormParam.IDENTITY_KEY];
    return typeof value === 'string' ? value : '';
  }

  private refresh(formId: string): void {
    if (formId.length === 0) {
      hilog.warn(DOMAIN, TAG, '%{public}s', '[GOD] card refresh skipped, empty formId');
      return;
    }
    this.loadView().then((view: CardView): Promise<void> => {
      return formProvider.updateForm(formId, formBindingData.createFormBindingData(view));
    }).then((): void => {
      hilog.info(DOMAIN, TAG, '[GOD] card refreshed form=%{public}s', formId);
    }).catch((err: BusinessError): void => {
      hilog.warn(DOMAIN, TAG, '[GOD] card refresh failed form=%{public}s code=%{public}d',
        formId, err.code);
    });
  }

  private async loadView(): Promise<CardView> {
    const store = await openPreferencesStoreFresh(this.context);
    const repo: LocalRepository = new LocalRepository(store);
    await repo.init(Date.now(), true);
    return buildCardView({
      todayKey: toDayKey(new Date()),
      records: repo.listDays(),
      settings: repo.getSettings()
    });
  }
}
