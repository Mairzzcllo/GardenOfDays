import { Scene } from '@kit.ArkGraphics3D';
import { PROBE_ENABLED } from '../core/BuildFlags';
import { NavigationController, ROUTE_PROBE_3D, ROUTE_PROBE_UI } from '../core/NavigationController';
import { SceneHost } from '../core/SceneHost';
import { Probe3D } from '../features/probe/Probe3D';
import { ProbeUI } from '../features/probe/ProbeUI';

@Entry
@Component
struct Index {
  @State hostedScene: Scene | null = null;
  private readonly nav: NavigationController = NavigationController.getInstance();

  aboutToAppear(): void {
    SceneHost.getInstance().setListener((scene: Scene | null) => {
      this.hostedScene = scene;
    });
  }

  aboutToDisappear(): void {
    SceneHost.getInstance().setListener(null);
  }

  @Builder
  routeMap(name: string) {
    if (PROBE_ENABLED) {
      if (name === ROUTE_PROBE_3D) {
        Probe3D()
      } else if (name === ROUTE_PROBE_UI) {
        ProbeUI()
      }
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Navigation(this.nav.pathStack) {
        Column({ space: 16 }) {
          Text('Garden of Days')
            .fontSize(32)
            .fontWeight(FontWeight.Bold)
            .fontColor('#E6F0FF')
          Text('M0-A1 / G1 baseline')
            .fontSize(16)
            .fontColor('#8FA6C4')
          if (PROBE_ENABLED) {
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
      .backgroundColor(Color.Transparent)

      if (this.hostedScene !== null) {
        Component3D({ scene: this.hostedScene as Scene, modelType: ModelType.TEXTURE })
          .width('100%')
          .height('100%')
          .hitTestBehavior(HitTestMode.None)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#0B1220')
  }
}
