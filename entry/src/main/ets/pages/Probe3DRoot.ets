import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  Animation,
  Camera,
  EnvironmentBackgroundType,
  Light,
  LightType,
  Node,
  NodeType,
  Scene,
  SceneResourceFactory
} from '@kit.ArkGraphics3D';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';

@Entry
@Component
struct Probe3DRoot {
  @State scene: Scene | null = null;
  @State status: string = 'preparing';
  @State nodesText: string = '0';
  @State growText: string = 'pending';
  @State error: string = '';
  private anim: Animation | null = null;

  aboutToAppear(): void {
    this.loadFlower();
  }

  aboutToDisappear(): void {
    if (this.scene !== null) {
      try {
        this.scene.destroy();
      } catch (err) {
        hilog.warn(DOMAIN, TAG, '[GOD] root probe destroy failed: %{public}s', (err as Error).message);
      }
      this.scene = null;
    }
  }

  private async loadFlower(): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const raw: Uint8Array = await context.resourceManager.getRawFileContent('models/flower_placeholder_lod0.glb');
      const path: string = `${context.filesDir}/flower_probe.glb`;
      const file = fileIo.openSync(path,
        fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC | fileIo.OpenMode.WRITE_ONLY);
      fileIo.writeSync(file.fd, raw.buffer.slice(raw.byteOffset, raw.byteOffset + raw.byteLength));
      fileIo.closeSync(file);
      hilog.info(DOMAIN, TAG, '[GOD] root flower bytes=%{public}d path=%{public}s',
        raw.byteLength, path);

      const scene: Scene = await Scene.load(path);
      scene.environment.backgroundType = EnvironmentBackgroundType.BACKGROUND_NONE;
      scene.environment.indirectDiffuseFactor = { x: 0.6, y: 0.6, z: 0.6, w: 1.0 };

      const factory: SceneResourceFactory = scene.getResourceFactory();
      const camera: Camera = await factory.createCamera({ name: 'RootCamera' });
      camera.position = { x: 0, y: 0.35, z: 1.1 };
      camera.rotation = { x: -0.1305, y: 0, z: 0, w: 0.9914 };
      camera.fov = 1.05;
      camera.nearPlane = 0.01;
      camera.farPlane = 100;
      camera.clearColor = { r: 0.04, g: 0.06, b: 0.10, a: 1.0 };
      camera.enabled = true;

      const light: Light = await factory.createLight({ name: 'RootLight' }, LightType.DIRECTIONAL);
      light.rotation = { x: -0.9239, y: 0, z: 0, w: 0.3827 };
      light.color = { r: 1.0, g: 0.98, b: 0.94, a: 1.0 };
      light.intensity = 3.0;
      light.shadowEnabled = false;
      light.enabled = true;

      const flower: Node | null = this.findFlower(scene.root);
      if (flower === null) {
        this.status = 'flower node missing';
        this.error = 'scene loaded but flower not found';
        this.scene = scene;
        return;
      }
      this.nodesText = `${this.countNodes(flower)} nodes`;
      this.logTree(scene.root, 0);

      let grow: Animation | null = null;
      for (let i = 0; i < scene.animations.length; i++) {
        const anim: Animation = scene.animations[i];
        hilog.info(DOMAIN, TAG, '[GOD] root animation %{public}s duration=%{public}s',
          anim.name, `${anim.duration}`);
        if (anim.name.indexOf('grow') >= 0) {
          grow = anim;
        }
      }
      if (grow !== null) {
        this.anim = grow;
        grow.onStarted(() => {
          this.growText = 'started';
          hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] root grow started');
        });
        grow.onFinished(() => {
          this.growText = 'finished';
          hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] root grow finished');
        });
        grow.start();
        this.growText = 'playing';
      } else {
        this.growText = 'no grow clip';
      }

      this.scene = scene;
      this.status = `ready: ${flower.name}`;
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] root flower ready');
    } catch (err) {
      this.error = (err as Error).message;
      this.status = 'failed';
      hilog.error(DOMAIN, TAG, '[GOD] root flower failed: %{public}s', this.error);
    }
  }

  private findFlower(root: Node | null): Node | null {
    if (root === null) {
      return null;
    }
    const queue: Node[] = [root];
    let guard: number = 0;
    while (queue.length > 0 && guard < 4096) {
      guard += 1;
      const node: Node = queue.shift() as Node;
      if (node.name === 'flower') {
        return node;
      }
      const count: number = node.children.count();
      for (let i = 0; i < count; i++) {
        const child: Node | null = node.children.get(i);
        if (child !== null) {
          queue.push(child);
        }
      }
    }
    return null;
  }

  private countNodes(root: Node): number {
    let count: number = 1;
    const queue: Node[] = [root];
    let guard: number = 0;
    while (queue.length > 0 && guard < 4096) {
      guard += 1;
      const node: Node = queue.shift() as Node;
      const childCount: number = node.children.count();
      for (let i = 0; i < childCount; i++) {
        const child: Node | null = node.children.get(i);
        if (child !== null) {
          count += 1;
          queue.push(child);
        }
      }
    }
    return count;
  }

  private logTree(root: Node | null, depth: number): void {
    if (root === null || depth > 6) {
      return;
    }
    const kind: string = root.nodeType === NodeType.GEOMETRY ? 'G' : 'N';
    hilog.info(DOMAIN, TAG, '[GOD] tree %{public}s%{public}s %{public}s',
      '  '.repeat(depth), kind, root.name);
    const count: number = root.children.count();
    for (let i = 0; i < count; i++) {
      this.logTree(root.children.get(i), depth + 1);
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.scene !== null) {
        Component3D({ scene: this.scene as Scene, modelType: ModelType.TEXTURE })
          .width('100%')
          .height('100%')
      }
      Column({ space: 6 }) {
        Text('ROOT 3D FLOWER')
          .fontSize(18)
          .fontColor('#E6F0FF')
        Text(this.status)
          .fontSize(12)
          .fontColor('#8FA6C4')
        Text(`${this.nodesText} / ${this.growText}`)
          .fontSize(12)
          .fontColor('#9FB6D4')
        if (this.error.length > 0) {
          Text(this.error)
            .fontSize(12)
            .fontColor('#FFB4B4')
        }
      }
      .width('100%')
      .padding(16)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#0B1220')
  }
}
