import { PROBE_ENABLED } from '../core/BuildFlags';
import { NavigationController, ROUTE_PROBE_3D, ROUTE_PROBE_M1, ROUTE_PROBE_UI } from '../core/NavigationController';
import { ThemeColor, ThemeFont, ThemeSpace } from '../core/Theme';
import { Probe3D } from '../features/probe/Probe3D';
import { ProbeM1 } from '../features/probe/ProbeM1';
import { ProbeUI } from '../features/probe/ProbeUI';

@Entry
@Component
struct Index {
  private readonly nav: NavigationController = NavigationController.getInstance();

  @Builder
  routeMap(name: string) {
    if (PROBE_ENABLED) {
      if (name === ROUTE_PROBE_3D) {
        Probe3D()
      } else if (name === ROUTE_PROBE_M1) {
        ProbeM1()
      } else if (name === ROUTE_PROBE_UI) {
        ProbeUI()
      }
    }
  }

  build() {
    Navigation(this.nav.pathStack) {
      Column({ space: ThemeSpace.SECTION }) {
        Text('Garden of Days')
          .fontSize(ThemeFont.DISPLAY)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColor.TEXT_PRIMARY)
        Text('M1 工程骨架 · 冒烟入口')
          .fontSize(ThemeFont.BODY)
          .fontColor(ThemeColor.TEXT_MUTED)
        if (PROBE_ENABLED) {
          Button('ProbeM1 - 骨架冒烟')
            .width('70%')
            .onClick(() => {
              this.nav.push(ROUTE_PROBE_M1);
            })
          Button('Probe3D - Component3D')
            .width('70%')
            .onClick(() => {
              this.nav.push(ROUTE_PROBE_3D);
            })
          Button('ProbeUI - ArkUI')
            .width('70%')
            .onClick(() => {
              this.nav.push(ROUTE_PROBE_UI);
            })
        }
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .backgroundColor(Color.Transparent)
    }
    .navDestination(this.routeMap)
    .mode(NavigationMode.Stack)
    .hideTitleBar(true)
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeColor.BG_ROOT)
  }
}
