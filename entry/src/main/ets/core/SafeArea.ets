import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { UIContext, window } from '@kit.ArkUI';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';

/**
 * 安全区测量结果，数值单位统一为 vp。
 * 只提供数据，不改页面布局；页面按需把 top/bottom 作为 padding。
 */
export class SafeAreaInsets {
  top: number = 0;
  bottom: number = 0;
  gesture: number = 0;
  cutoutVisible: boolean = false;
  cutoutText: string = '未测量';

  static none(): SafeAreaInsets {
    const insets: SafeAreaInsets = new SafeAreaInsets();
    insets.top = 0;
    insets.bottom = 0;
    insets.gesture = 0;
    insets.cutoutVisible = false;
    insets.cutoutText = '未测量';
    return insets;
  }
}

/**
 * 状态栏 / 导航条 / 手势区 / 挖孔测量。
 * 失败不抛异常：返回 none() 并记 hilog.warn，页面保持可用。
 */
export class SafeArea {
  static async measure(ui: UIContext): Promise<SafeAreaInsets> {
    try {
      const context: common.UIAbilityContext = ui.getHostContext() as common.UIAbilityContext;
      const win: window.Window = await window.getLastWindow(context);
      const system: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const navBar: window.AvoidArea =
        win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const gesture: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM_GESTURE);
      const cutout: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);

      const insets: SafeAreaInsets = new SafeAreaInsets();
      insets.top = ui.px2vp(system.topRect.height);
      insets.bottom = ui.px2vp(navBar.bottomRect.height);
      insets.gesture = ui.px2vp(gesture.bottomRect.height);
      insets.cutoutVisible = cutout.visible;
      if (cutout.visible) {
        const left: number = ui.px2vp(cutout.leftRect.width);
        const top: number = ui.px2vp(cutout.topRect.height);
        const right: number = ui.px2vp(cutout.rightRect.width);
        insets.cutoutText = `可见 left=${left.toFixed(1)}vp top=${top.toFixed(1)}vp right=${right.toFixed(1)}vp`;
      } else {
        insets.cutoutText = '无（visible=false）';
      }
      hilog.info(DOMAIN, TAG, '[GOD] safe area top=%{public}s bottom=%{public}s gesture=%{public}s',
        insets.top.toFixed(1), insets.bottom.toFixed(1), insets.gesture.toFixed(1));
      return insets;
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] safe area measure failed: %{public}s', (err as Error).message);
      return SafeAreaInsets.none();
    }
  }
}
