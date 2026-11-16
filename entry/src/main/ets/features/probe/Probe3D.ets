import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { Scene } from '@kit.ArkGraphics3D';
import { PROBE_ENABLED } from '../../core/BuildFlags';
import { NavigationController } from '../../core/NavigationController';
import { SceneHost } from '../../core/SceneHost';
import { Garden3DProbe } from '../../three/Garden3DProbe';
import { ProbeMode, ProbeSnapshot } from '../../three/ProbeTypes';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';

const INITIAL_SNAPSHOT: ProbeSnapshot = {
  status: 'init',
  modeLabel: 'single',
  lodLabel: 'LOD0',
  growLabel: 'pending',
  growing: false,
  totalDays: 365,
  visibleFlowers: 0,
  chunkLabel: '-',
  nodesVisible: 0,
  nodesTotal: 0,
  triangles: 0,
  frameP50: -1,
  frameP95: -1,
  frameSamples: 0,
  frameMethod: 'displaySync (UI frame, not GPU)',
  memoryMb: -1,
  memoryMethod: 'pending',
  hitLabel: 'no hit',
  pickMethod: 'idle',
  hierarchy: [],
  capability: []
};

function fmtMs(value: number): string {
  return value < 0 ? 'NA' : value.toFixed(1);
}

function fmtMb(value: number): string {
  return value < 0 ? 'NA' : `${value.toFixed(1)} MB`;
}

@Component
export struct Probe3D {
  @State scene: Scene | null = null;
  @State snap: ProbeSnapshot = INITIAL_SNAPSHOT;
  @State showPanel: boolean = false;
  @State autoOrbit: boolean = true;
  @State stress: boolean = false;
  @State gardenMode: boolean = false;

  private readonly nav: NavigationController = NavigationController.getInstance();
  private probe: Garden3DProbe | null = null;
  private windowRef: window.Window | null = null;
  private windowHandler: ((visible: boolean) => void) | null = null;
  private widthVp: number = 0;
  private heightVp: number = 0;
  private destroyed: boolean = false;
  private releaseTimerId: number = -1;

  aboutToAppear(): void {
    this.destroyed = false;
    const probe: Garden3DProbe = new Garden3DProbe((snap: ProbeSnapshot) => {
      this.snap = snap;
      const current: Scene | null = this.probe !== null ? this.probe.scene : null;
      if (current !== null && this.scene !== current) {
        this.scene = current;
        SceneHost.getInstance().attach(current);
      }
    });
    this.probe = probe;
    this.bindWindow();
    this.prepareSandbox(probe).then(() => {
      if (this.destroyed) {
        return;
      }
      probe.init().then(() => {
        if (this.destroyed) {
          return;
        }
        this.scene = probe.scene;
        if (probe.scene !== null) {
          SceneHost.getInstance().attach(probe.scene);
        }
      }).catch((err: Error) => {
        hilog.error(DOMAIN, TAG, '[GOD] probe init failed: %{public}s', err.message);
      });
    });
  }

  aboutToDisappear(): void {
    this.destroyed = true;
    this.unbindWindow();
    this.scene = null;
    SceneHost.getInstance().attach(null);
    if (this.releaseTimerId < 0 && this.probe !== null) {
      this.releaseTimerId = setTimeout(() => {
        this.releaseTimerId = -1;
        this.releaseProbe();
      }, 1200);
    }
  }

  private releaseProbe(): void {
    if (this.releaseTimerId >= 0) {
      clearTimeout(this.releaseTimerId);
      this.releaseTimerId = -1;
    }
    const probe: Garden3DProbe | null = this.probe;
    this.probe = null;
    if (probe !== null) {
      probe.destroy();
    }
  }

  private async prepareSandbox(probe: Garden3DProbe): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const files: string[] = [
        'models/flower_placeholder_lod0.glb',
        'models/flower_placeholder_lod1.glb',
        'models/flower_placeholder_lod2.glb'
      ];
      for (let i = 0; i < files.length; i++) {
        const file: string = files[i];
        const raw: Uint8Array = await context.resourceManager.getRawFileContent(file);
        const name: string = file.replace(/\//g, '_');
        const path: string = `${context.filesDir}/${name}`;
        const handle = fileIo.openSync(path,
          fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC | fileIo.OpenMode.WRITE_ONLY);
        fileIo.writeSync(handle.fd, raw.buffer.slice(raw.byteOffset, raw.byteOffset + raw.byteLength));
        fileIo.closeSync(handle);
        hilog.info(DOMAIN, TAG, '[GOD] sandbox asset %{public}s bytes=%{public}d', path, raw.byteLength);
      }
      probe.setSandboxRoot(context.filesDir);
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] sandbox prepare failed: %{public}s', (err as Error).message);
    }
  }

  private async loadSandbox(): Promise<void> {
    const probe: Garden3DProbe | null = this.probe;
    if (probe === null) {
      return;
    }
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const file: string = 'models/flower_placeholder_lod0.glb';
      const raw: Uint8Array = await context.resourceManager.getRawFileContent(file);
      const path: string = `${context.filesDir}/flower_probe.glb`;
      const handle = fileIo.openSync(path,
        fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC | fileIo.OpenMode.WRITE_ONLY);
      fileIo.writeSync(handle.fd, raw.buffer.slice(raw.byteOffset, raw.byteOffset + raw.byteLength));
      fileIo.closeSync(handle);
      probe.reloadFromPath(path);
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] sandbox reload failed: %{public}s', (err as Error).message);
    }
  }

  private async bindWindow(): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const win: window.Window = await window.getLastWindow(context);
      if (this.destroyed) {
        hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] window listener skipped: page destroyed');
        return;
      }
      this.windowRef = win;
      const handler = (visible: boolean): void => {
        const probe: Garden3DProbe | null = this.probe;
        if (probe !== null) {
          probe.setWindowVisible(visible);
        }
      };
      this.windowHandler = handler;
      win.on('windowVisibilityChange', handler);
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] window visibility listener bound');
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] window visibility listener unavailable: %{public}s',
        (err as Error).message);
    }
  }

  private unbindWindow(): void {
    const win: window.Window | null = this.windowRef;
    const handler: ((visible: boolean) => void) | null = this.windowHandler;
    if (win !== null && handler !== null) {
      try {
        win.off('windowVisibilityChange', handler);
      } catch (err) {
        hilog.warn(DOMAIN, TAG, '[GOD] window listener unbind failed: %{public}s',
          (err as Error).message);
      }
    }
    this.windowRef = null;
    this.windowHandler = null;
  }

  private handleTouch(event: TouchEvent): void {
    if (event.type !== TouchType.Down || event.touches.length === 0) {
      return;
    }
    const probe: Garden3DProbe | null = this.probe;
    if (probe === null || this.widthVp <= 0 || this.heightVp <= 0) {
      return;
    }
    const x: number = event.touches[0].x;
    const y: number = event.touches[0].y;
    probe.pick((x / this.widthVp) * 2 - 1, 1 - (y / this.heightVp) * 2);
  }

  private onBack(): void {
    const probe: Garden3DProbe | null = this.probe;
    if (probe !== null && probe.isGrowing) {
      hilog.warn(DOMAIN, TAG, '%{public}s', '[GOD] back blocked during grow');
      return;
    }
    this.nav.pop();
  }

  @Builder
  controlButton(label: string, action: () => void, enabled: boolean) {
    Button(label)
      .height(30)
      .fontSize(12)
      .enabled(enabled)
      .onClick(action)
  }

  @Builder
  metricLine(text: string, color: string) {
    Text(text)
      .fontSize(12)
      .fontColor(color)
      .width('100%')
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.TopStart }) {
        if (this.scene === null) {
          Text(this.snap.status)
            .fontSize(14)
            .fontColor('#8FA6C4')
            .width('100%')
            .textAlign(TextAlign.Center)
            .position({ x: 0, y: '45%' })
        }

        if (PROBE_ENABLED) {
          Column({ space: 6 }) {
            Row({ space: 8 }) {
              Button('Back')
                .height(30)
                .fontSize(12)
                .enabled(!this.snap.growing)
                .onClick(() => {
                  this.onBack();
                })
              Text('G2 - GLB / grow / raycast / LOD')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor('#E6F0FF')
              Blank()
              Button(this.gardenMode ? 'Garden' : 'Single')
                .height(30)
                .fontSize(12)
                .enabled(!this.snap.growing)
                .onClick(() => {
                  const probe: Garden3DProbe | null = this.probe;
                  if (probe === null) {
                    return;
                  }
                  this.gardenMode = !this.gardenMode;
                  probe.switchMode(this.gardenMode ? ProbeMode.GARDEN : ProbeMode.SINGLE);
                })
            }
            .width('100%')

            Column({ space: 1 }) {
              this.metricLine(this.snap.status, '#B8CBE4')
              this.metricLine(`mode ${this.snap.modeLabel} / ${this.snap.lodLabel} / visible ${this.snap.visibleFlowers}/${this.snap.totalDays}`, '#9FB6D4')
              this.metricLine(`nodes ${this.snap.nodesVisible}/${this.snap.nodesTotal} / tris ${this.snap.triangles} (meta)`, '#9FB6D4')
              this.metricLine(`frame P50 ${fmtMs(this.snap.frameP50)}ms P95 ${fmtMs(this.snap.frameP95)}ms n=${this.snap.frameSamples}`, '#9FB6D4')
              this.metricLine(`mem ${fmtMb(this.snap.memoryMb)} / ${this.snap.memoryMethod}`, '#9FB6D4')
              this.metricLine(this.snap.chunkLabel, '#9FB6D4')
              this.metricLine(`grow ${this.snap.growLabel}`, this.snap.growing ? '#FFD27A' : '#9FB6D4')
              this.metricLine(`hit ${this.snap.hitLabel}`, '#A9E5C0')
              this.metricLine(`pick ${this.snap.pickMethod}`, '#7F94AE')
              this.metricLine(`frame method ${this.snap.frameMethod}`, '#7F94AE')
            }
            .width('100%')
            .padding(8)
            .backgroundColor('#99000000')
            .borderRadius(8)

            Scroll() {
              Row({ space: 6 }) {
                this.controlButton('Sandbox', () => {
                  this.loadSandbox();
                }, !this.snap.growing)
                this.controlButton('Replay', () => {
                  const probe: Garden3DProbe | null = this.probe;
                  if (probe !== null) {
                    probe.replayGrow();
                  }
                }, !this.snap.growing && !this.gardenMode)
                this.controlButton('Pause', () => {
                  const probe: Garden3DProbe | null = this.probe;
                  if (probe !== null) {
                    probe.togglePause();
                  }
                }, this.snap.growing)
                this.controlButton('LOD', () => {
                  const probe: Garden3DProbe | null = this.probe;
                  if (probe !== null) {
                    probe.setLodMode(probe.nextLodMode());
                  }
                }, this.gardenMode)
                this.controlButton('Ray', () => {
                  const probe: Garden3DProbe | null = this.probe;
                  if (probe !== null) {
                    probe.pick(0, 0);
                  }
                }, !this.snap.growing)
                this.controlButton('Mem', () => {
                  const probe: Garden3DProbe | null = this.probe;
                  if (probe !== null) {
                    probe.sampleMemory('manual');
                  }
                }, true)
                this.controlButton(this.autoOrbit ? 'Orbit:on' : 'Orbit:off', () => {
                  this.autoOrbit = !this.autoOrbit;
                  const probe: Garden3DProbe | null = this.probe;
                  if (probe !== null) {
                    probe.setAutoOrbit(this.autoOrbit);
                  }
                }, true)
                this.controlButton(this.stress ? 'Cap:54' : 'Cap:26', () => {
                  this.stress = !this.stress;
                  const probe: Garden3DProbe | null = this.probe;
                  if (probe !== null) {
                    probe.setStressMode(this.stress);
                  }
                }, this.gardenMode)
                this.controlButton('Prev', () => {
                  const probe: Garden3DProbe | null = this.probe;
                  if (probe !== null) {
                    probe.shiftChunk(-1);
                  }
                }, this.gardenMode)
                this.controlButton('Next', () => {
                  const probe: Garden3DProbe | null = this.probe;
                  if (probe !== null) {
                    probe.shiftChunk(1);
                  }
                }, this.gardenMode)
                this.controlButton(this.showPanel ? 'Hide' : 'Matrix', () => {
                  this.showPanel = !this.showPanel;
                }, true)
                this.controlButton('Procedural', () => {
                  const probe: Garden3DProbe | null = this.probe;
                  if (probe !== null) {
                    probe.reloadProcedural();
                  }
                }, !this.snap.growing)
              }
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            .width('100%')

            if (this.showPanel) {
              Scroll() {
                Column({ space: 3 }) {
                  Text('capability matrix (runtime)')
                    .fontSize(11)
                    .fontColor('#FFD27A')
                  ForEach(this.snap.capability, (line: string) => {
                    Text(line)
                      .fontSize(10)
                      .fontColor('#C7D6E8')
                      .width('100%')
                  })
                  Text('hierarchy')
                    .fontSize(11)
                    .fontColor('#FFD27A')
                  ForEach(this.snap.hierarchy, (line: string) => {
                    Text(line)
                      .fontSize(10)
                      .fontColor('#C7D6E8')
                      .width('100%')
                  })
                }
                .width('100%')
                .padding(8)
                .backgroundColor('#B0000000')
                .borderRadius(8)
              }
              .constraintSize({ maxHeight: '45%' })
              .width('100%')
            }
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 28 })
          .alignItems(HorizontalAlign.Start)
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Transparent)
      .onAreaChange((_oldArea: Area, newArea: Area) => {
        this.widthVp = Number(newArea.width);
        this.heightVp = Number(newArea.height);
        const probe: Garden3DProbe | null = this.probe;
        if (probe !== null) {
          probe.setAspect(this.widthVp, this.heightVp);
        }
      })
      .onTouch((event: TouchEvent) => {
        this.handleTouch(event);
      })
    }
    .hideTitleBar(true)
    .backgroundColor(Color.Transparent)
    .onBackPressed(() => {
      const probe: Garden3DProbe | null = this.probe;
      if (probe !== null && probe.isGrowing) {
        hilog.warn(DOMAIN, TAG, '%{public}s', '[GOD] hardware back blocked during grow');
        return true;
      }
      return false;
    })
  }
}
