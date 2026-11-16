import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';

export default class EntryAbility extends UIAbility {
  // init once per process
  private static initLogged: boolean = false;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    if (!EntryAbility.initLogged) {
      EntryAbility.initLogged = true;
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] app init once');
    }
  }

  onDestroy(): void {
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] ability destroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] window stage create');

    windowStage.loadContent('pages/Probe3DRoot', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, '[GOD] load content failed: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] load content succeeded');
    });

    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] set color mode failed: %{public}s', JSON.stringify(err));
    }
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] window stage destroy');
  }

  onForeground(): void {
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] ability foreground');
  }

  onBackground(): void {
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] ability background');
  }
}
