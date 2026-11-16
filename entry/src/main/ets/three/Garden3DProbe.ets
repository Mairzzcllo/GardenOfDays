import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  Animation,
  Camera,
  CubeGeometry,
  EnvironmentBackgroundType,
  Geometry,
  Light,
  LightType,
  Material,
  MaterialType,
  MeshResource,
  Node,
  NodeType,
  Position3,
  RaycastParameters,
  RaycastResult,
  Scene,
  SceneResourceFactory,
  SubMesh,
  UnlitMaterial,
  Vec3
} from '@kit.ArkGraphics3D';
import {
  CapabilityEntry,
  DayFlower,
  FLOWER_ASSETS,
  FlowerSlot,
  FrameStats,
  NODE_BUDGET,
  NodeCount,
  PARTS_PER_FLOWER,
  ProbeMode,
  ProbeSnapshot
} from './ProbeTypes';
import { ChunkManager, todayKey, VISIBLE_CHUNK_RADIUS } from './ChunkManager';
import { applyGrownPose, applyPose } from './FlowerPose';
import { LodManager } from './LodManager';
import { FrameSampler, MemoryProbe, MemorySample, NodeCounter } from './ProbeStats';
import { ProbeMath } from './ProbeMath';
import { PickCandidate, ScreenPick, ScreenPickResult } from './ScreenPick';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';

const CAMERA_FOV: number = 1.05;
// (400 节点预算 - 55 开销[根/块标记/模板/相机/灯]) / 13 部件 ≈ 26 个槽位。
const SLOT_CAP_BUDGET: number = 26;
const SLOT_CAP_STRESS: number = 54;
const PICK_NDC_RADIUS: number = 0.16;
const UI_PUSH_INTERVAL_MS: number = 500;
const GROW_WATCHDOG_EXTRA_MS: number = 3000;
function indentOf(depth: number): string {
  let out: string = '';
  for (let i = 0; i < depth; i++) {
    out += '  ';
  }
  return out;
}

function materialTypeName(type: MaterialType): string {
  if (type === MaterialType.SHADER) {
    return 'SHADER';
  }
  if (type === MaterialType.METALLIC_ROUGHNESS) {
    return 'METALLIC_ROUGHNESS';
  }
  if (type === MaterialType.UNLIT) {
    return 'UNLIT';
  }
  if (type === MaterialType.OCCLUSION) {
    return 'OCCLUSION';
  }
  return `UNKNOWN(${type})`;
}

function nodeTypeName(type: NodeType): string {
  if (type === NodeType.NODE) {
    return 'NODE';
  }
  if (type === NodeType.GEOMETRY) {
    return 'GEOMETRY';
  }
  if (type === NodeType.CAMERA) {
    return 'CAMERA';
  }
  if (type === NodeType.LIGHT) {
    return 'LIGHT';
  }
  return 'CUSTOM';
}

/**
 * M0-A2 / G2：glTF 花 + 生长动画 + raycast + 365 克隆（分块/裁剪/上限/复用）+ 三档 LOD。
 *
 * 设计约束：
 * - 克隆节点有硬上限（默认 26，与 400 节点预算对齐），槽位复用，不随日期增长。
 * - 克隆花不播放 clip（Animation 不暴露目标节点），按 grow 末帧姿态静态实例化；
 *   只有“单花”模式的那一朵播放真实 clip。
 * - 失败一律降级并写入能力矩阵，不在 UI 上伪造“已支持/已播放”。
 */
export class Garden3DProbe {
  private readonly onUpdate: (snap: ProbeSnapshot) => void;
  private frames: FrameSampler = new FrameSampler();

  private sceneValue: Scene | null = null;
  private cameraValue: Camera | null = null;
  private lightValue: Light | null = null;
  private originalFlower: Node | null = null;
  private gardenRoot: Node | null = null;
  private chunkNodes: Node[] = [];
  private templates: Array<Node | null> = [null, null, null];
  private templateScenes: Array<Scene | null> = [null, null, null];
  private slots: FlowerSlot[] = [];

  private mode: ProbeMode = ProbeMode.SINGLE;
  private chunkManager: ChunkManager | null = null;
  private chunkTarget: number = 0;
  private slotCap: number = SLOT_CAP_BUDGET;
  private forcedLod: number = -1;
  private stressMode: boolean = false;
  private autoOrbit: boolean = true;
  private orbitAngle: number = 0;

  private growAnim: Animation | null = null;
  private growCallbacksBound: boolean = false;
  private growing: boolean = false;
  private paused: boolean = false;
  private manualDriver: boolean = false;
  private growStartMs: number = 0;
  private growDurationMs: number = 4000;
  private manualElapsedMs: number = 0;
  private playedBeforePauseMs: number = 0;
  private savedProgress: number = 0;
  private growLabel: string = '待播放';
  private watchdogNotified: boolean = false;

  private aspect: number = 0.5;
  private visibleFlowers: number = 0;
  private culledFlowers: number = 0;
  private chunkLabel: string = '—（单花）';
  private triangles: number = 0;
  private memoryMb: number = -1;
  private memoryMethod: string = '待测';
  private hitLabel: string = '未命中（未点选）';
  private pickMethod: string = '未执行';
  private status: string = '初始化中…';
  private hierarchy: string[] = [];
  private capability: CapabilityEntry[] = [];

  private lastFrameTsMs: number = 0;
  private lastPushMs: number = 0;
  private lastMetricsLogMs: number = 0;
  private disposed: boolean = false;
  private lodRebuildSupported: boolean = true;
  private loadAsPath: boolean = false;
  private sandboxRoot: string = '';

  setSandboxRoot(root: string): void {
    this.sandboxRoot = root;
  }

  private resolveAsset(file: string): string {
    if (this.sandboxRoot.length === 0) {
      return file;
    }
    return `${this.sandboxRoot}/${file.replace(/\//g, '_')}`;
  }

  constructor(onUpdate: (snap: ProbeSnapshot) => void) {
    this.onUpdate = onUpdate;
  }

  get scene(): Scene | null {
    return this.sceneValue;
  }

  get isGrowing(): boolean {
    return this.growing;
  }

  async init(): Promise<void> {
    this.disposed = false;
    this.frames.reset();
    const frameOk: boolean = this.frames.start((tsMs: number) => {
      this.handleFrame(tsMs);
    });
    this.addCapability('帧回调 displaySync', frameOk,
      frameOk ? 'best-effort：UI 合成帧间隔，非 GPU 帧时长' : '不可用：帧时长记“待测”');
    this.update(true);
    this.loadAsPath = false;
    await this.openScene(FLOWER_ASSETS[0].file);
  }

  // ---------------------------------------------------------------- 场景

  private resetSceneState(): void {
    this.originalFlower = null;
    this.gardenRoot = null;
    this.growAnim = null;
    this.growCallbacksBound = false;
    this.growing = false;
    this.paused = false;
    this.manualDriver = false;
    this.watchdogNotified = false;
    this.hierarchy = [];
    this.capability = [];
    this.templates = [null, null, null];
    this.templateScenes = [null, null, null];
    this.status = '初始化中…';
  }

  reloadWith(file: string): void {
    if (this.growing) {
      this.status = '生长中不可切换资产';
      this.update(true);
      return;
    }
    const old: Scene | null = this.sceneValue;
    this.loadAsPath = false;
    this.sceneValue = null;
    this.cameraValue = null;
    this.lightValue = null;
    this.resetSceneState();
    this.status = `切换资产：${file}`;
    this.update(true);
    setTimeout(() => {
      if (this.disposed) {
        return;
      }
      if (old !== null) {
        try {
          old.destroy();
        } catch (err) {
          hilog.warn(DOMAIN, TAG, '[GOD] old scene destroy failed: %{public}s', (err as Error).message);
        }
      }
      this.openScene(file).catch((err: Error) => {
        hilog.error(DOMAIN, TAG, '[GOD] reload failed: %{public}s', err.message);
      });
    }, 600);
  }

  reloadFromPath(path: string): void {
    if (this.growing) {
      this.status = '生长中不可切换资产';
      this.update(true);
      return;
    }
    const old: Scene | null = this.sceneValue;
    this.loadAsPath = true;
    this.sceneValue = null;
    this.cameraValue = null;
    this.lightValue = null;
    this.resetSceneState();
    this.status = `沙箱路径加载：${path}`;
    this.update(true);
    setTimeout(() => {
      if (this.disposed) {
        return;
      }
      if (old !== null) {
        try {
          old.destroy();
        } catch (err) {
          hilog.warn(DOMAIN, TAG, '[GOD] old scene destroy failed: %{public}s', (err as Error).message);
        }
      }
      this.openScene(path).catch((err: Error) => {
        hilog.error(DOMAIN, TAG, '[GOD] sandbox reload failed: %{public}s', err.message);
      });
    }, 600);
  }

  reloadProcedural(): void {
    if (this.growing) {
      this.status = '生长中不可切换资产';
      this.update(true);
      return;
    }
    const old: Scene | null = this.sceneValue;
    this.sceneValue = null;
    this.cameraValue = null;
    this.lightValue = null;
    this.resetSceneState();
    this.status = '切换：程序化立方体';
    this.update(true);
    setTimeout(() => {
      if (this.disposed) {
        return;
      }
      if (old !== null) {
        try {
          old.destroy();
        } catch (err) {
          hilog.warn(DOMAIN, TAG, '[GOD] old scene destroy failed: %{public}s', (err as Error).message);
        }
      }
      this.openProcedural().catch((err: Error) => {
        hilog.error(DOMAIN, TAG, '[GOD] procedural failed: %{public}s', err.message);
      });
    }, 600);
  }

  importExternal(file: string): void {
    const scene: Scene | null = this.sceneValue;
    if (scene === null) {
      this.status = '导入前需要先有场景';
      this.update(true);
      return;
    }
    this.status = `createScene 导入：${file}`;
    this.update(true);
    scene.getResourceFactory().createScene($rawfile(file)).then((content: Scene) => {
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] createScene resolved');
      this.logSceneTree(content, `content:${file}`);
      const node: Node | null = scene.importScene('flower_imported', content, scene.root);
      this.logSceneTree(scene, `after-import:${file}`);
      let flower: Node | null = this.findFlowerNode(scene);
      if (flower === null && node !== null) {
        flower = node;
      }
      if (flower === null) {
        this.status = 'createScene 成功但导入节点为空';
        this.addCapability('createScene/importScene', false, '节点为空');
        this.update(true);
        return;
      }
      this.originalFlower = flower;
      this.templates[0] = flower;
      this.buildHierarchyLines(flower);
      this.addCapability('createScene/importScene', true, `导入 ${this.countSubtree(flower)} 节点`);
      this.collectAnimations(scene);
      this.placeSingleCamera();
      this.startGrow();
      this.status = 'createScene 导入完成';
      this.update(true);
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] createScene import ready');
    }).catch((err: Error) => {
      this.status = `createScene 失败：${err.message}`;
      this.addCapability('createScene/importScene', false, err.message);
      hilog.error(DOMAIN, TAG, '[GOD] createScene failed: %{public}s', err.message);
      this.update(true);
    });
  }

  private async openProcedural(): Promise<void> {
    this.resetSceneState();
    try {
      const scene: Scene = await Scene.load();
      if (this.disposed) {
        scene.destroy();
        return;
      }
      this.sceneValue = scene;
      this.addCapability('程序化场景 Scene.load()', true, '空场景 + 内置 CubeGeometry');
      this.applyEnvironment(scene);
      await this.createCamera(scene);
      await this.createLight(scene);
      const factory: SceneResourceFactory = scene.getResourceFactory();
      const cubeShape: CubeGeometry = new CubeGeometry();
      cubeShape.size = { x: 0.4, y: 0.4, z: 0.4 };
      const mesh: MeshResource = await factory.createMesh({ name: 'ProbeCubeMesh' }, cubeShape);
      const cube: Geometry = await factory.createGeometry({ name: 'ProbeCube' }, mesh);
      cube.position = { x: 0, y: 0.2, z: 0 };
      const material: UnlitMaterial =
        await factory.createMaterial({ name: 'ProbeCubeMaterial' }, MaterialType.UNLIT) as UnlitMaterial;
      material.baseColor.factor = { x: 0.95, y: 0.72, z: 0.35, w: 1.0 };
      cube.mesh.materialOverride = material;
      this.originalFlower = cube;
      this.hierarchy = ['ProceduralCube: GEOMETRY'];
      this.addCapability('节点层级', true, '程序化 CubeGeometry 1 个');
      this.collectAnimations(scene);
      this.placeSingleCamera();
      this.update(true);
      this.status = '程序化立方体已创建';
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] procedural cube ready');
    } catch (err) {
      const message: string = (err as Error).message;
      this.status = `程序化场景失败：${message}`;
      hilog.error(DOMAIN, TAG, '[GOD] procedural scene failed: %{public}s', message);
      this.update(true);
    }
  }

  private async openScene(file: string): Promise<void> {
    const asPath: boolean = this.loadAsPath;
    this.resetSceneState();
    try {
      hilog.info(DOMAIN, TAG, '[GOD] g2 scene load start file=%{public}s asPath=%{public}s',
        file, `${asPath}`);
      const scene: Scene = asPath
        ? await Scene.load(file)
        : (this.sandboxRoot.length > 0
          ? await Scene.load(this.resolveAsset(file))
          : await Scene.load($rawfile(file)));
      if (this.disposed) {
        scene.destroy();
        return;
      }
      this.sceneValue = scene;
      this.addCapability('GLB 加载 Scene.load($rawfile)', true, file);
      this.applyEnvironment(scene);
      await this.createCamera(scene);
      await this.createLight(scene);

      this.logSceneTree(scene, file);
      setTimeout(() => {
        if (!this.disposed && this.sceneValue === scene) {
          this.logSceneTree(scene, `${file}@3s`);
        }
      }, 3000);
      let flower: Node | null = this.findFlowerNode(scene);
      if (flower === null) {
        // 部分 3D 加载器会丢弃空父节点（本资产的 flower 是 Empty）。
        // 若场景根已有几何体后代，则把 scene.root 当作花根，避免整朵被丢弃。
        const sceneRoot: Node | null = scene.root;
        if (sceneRoot !== null && this.hasGeometryDescendant(sceneRoot)) {
          flower = sceneRoot;
          this.addCapability('节点层级', true, '降级：flower 根缺失，使用 scene.root 作为花根');
        }
      }
      if (flower === null) {
        this.status = 'GLB 已加载，但未找到可渲染节点';
        this.addCapability('节点层级', false, '未找到 flower 根节点，且 scene.root 无几何体后代');
      } else {
        this.originalFlower = flower;
        this.templates[0] = flower;
        this.buildHierarchyLines(flower);
        this.addCapability('节点层级 / 材质', true, `根节点 flower，共 ${this.countSubtree(flower)} 节点`);
        this.addCapability('材质读取 mesh.subMeshes', true, this.materialSummary(flower));
        this.addCapability('双面材质 cullMode（GLB doubleSided 证据）', true, this.cullSummary(flower));
        this.addCapability('透明面片排序', true,
          '不适用：当前资产无 alpha/贴图透明材质，未启用加色面片与 renderSort');
        this.addCapability('三角面统计接口', false,
          '运行时不暴露三角面：HUD 三角面按 GLB 资源元数据（LOD0 244 / LOD1 140 / LOD2 54 每朵）');
      }

      this.collectAnimations(scene);
      this.placeSingleCamera();
      this.update(true);
      this.sampleMemory('场景就绪');
      this.startGrow();
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] g2 scene ready');
    } catch (err) {
      const message: string = (err as Error).message;
      this.status = `GLB 加载失败：${message}`;
      this.addCapability('GLB 加载 Scene.load($rawfile)', false, message);
      hilog.error(DOMAIN, TAG, '[GOD] g2 scene load failed: %{public}s', message);
      this.update(true);
    }
  }

  private applyEnvironment(scene: Scene): void {
    try {
      const environment = scene.environment;
      environment.backgroundType = EnvironmentBackgroundType.BACKGROUND_NONE;
      environment.indirectDiffuseFactor = { x: 0.6, y: 0.6, z: 0.6, w: 1.0 };
      environment.indirectSpecularFactor = { x: 0.3, y: 0.3, z: 0.3, w: 1.0 };
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] environment unavailable: %{public}s', (err as Error).message);
    }
  }

  private async createCamera(scene: Scene): Promise<void> {
    const camera: Camera = await scene.getResourceFactory().createCamera({ name: 'G2Camera' });
    camera.fov = CAMERA_FOV;
    camera.nearPlane = 0.01;
    camera.farPlane = 200;
    camera.clearColor = { r: 0.04, g: 0.06, b: 0.10, a: 1.0 };
    camera.enabled = true;
    this.cameraValue = camera;
  }

  private async createLight(scene: Scene): Promise<void> {
    const light: Light = await scene.getResourceFactory()
      .createLight({ name: 'G2Light' }, LightType.DIRECTIONAL);
    light.rotation = { x: -0.9239, y: 0, z: 0, w: 0.3827 };
    light.color = { r: 1.0, g: 0.98, b: 0.94, a: 1.0 };
    light.intensity = 3.0;
    light.shadowEnabled = false;
    light.enabled = true;
    this.lightValue = light;
  }

  private findFlowerNode(scene: Scene): Node | null {
    const root: Node | null = scene.root;
    if (root === null) {
      return null;
    }
    if (root.name === 'flower') {
      return root;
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

  private hasGeometryDescendant(root: Node): boolean {
    const queue: Node[] = [root];
    let guard: number = 0;
    while (queue.length > 0 && guard < 4096) {
      guard += 1;
      const node: Node = queue.shift() as Node;
      if (node.nodeType === NodeType.GEOMETRY) {
        return true;
      }
      const count: number = node.children.count();
      for (let i = 0; i < count; i++) {
        const child: Node | null = node.children.get(i);
        if (child !== null) {
          queue.push(child);
        }
      }
    }
    return false;
  }

  private logSceneTree(scene: Scene, file: string): void {
    const root: Node | null = scene.root;
    if (root === null) {
      hilog.warn(DOMAIN, TAG, '[GOD] g2 tree file=%{public}s root=null', file);
      return;
    }
    const names: string[] = [];
    const queue: Node[] = [root];
    let guard: number = 0;
    while (queue.length > 0 && guard < 80) {
      guard += 1;
      const node: Node = queue.shift() as Node;
      names.push(`${nodeTypeName(node.nodeType)}:${node.name}[${node.children.count()}]`);
      const count: number = node.children.count();
      for (let i = 0; i < count; i++) {
        const child: Node | null = node.children.get(i);
        if (child !== null) {
          queue.push(child);
        }
      }
    }
    hilog.info(DOMAIN, TAG, '[GOD] g2 tree file=%{public}s root=%{public}s count=%{public}d nodes=%{public}s',
      file, root.name, root.children.count(), names.join(' | '));
  }

  private collectAnimations(scene: Scene): void {
    try {
      const animations: Animation[] = scene.animations;
      this.growAnim = null;
      const names: string[] = [];
      for (let i = 0; i < animations.length; i++) {
        names.push(`${animations[i].name}(${animations[i].duration.toFixed(2)}s)`);
        if (animations[i].name.indexOf('grow') >= 0 && this.growAnim === null) {
          this.growAnim = animations[i];
        }
      }
      if (animations.length === 0) {
        this.addCapability('动画 clip 枚举 scene.animations', false, '场景未提供动画');
      } else {
        this.addCapability('动画 clip 枚举 scene.animations', true, names.join(', '));
      }
      if (this.growAnim !== null) {
        this.growDurationMs = Math.max(1, Math.round(this.growAnim.duration * 1000));
        this.growLabel = `待播放（clip ${this.growAnim.duration.toFixed(2)}s）`;
        this.addCapability('动画 API（start/pause/seek/onFinished）', true, '接口存在，运行结果见播放日志');
      } else {
        this.growLabel = '无 grow clip';
        this.addCapability('动画 API（start/pause/seek/onFinished）', false, '未找到 grow clip');
      }
    } catch (err) {
      this.addCapability('动画 clip 枚举 scene.animations', false, (err as Error).message);
      this.growLabel = '动画不可用';
    }
  }

  // ---------------------------------------------------------------- 相机

  private placeSingleCamera(): void {
    this.applySingleCamera();
  }

  private applySingleCamera(): void {
    const camera: Camera | null = this.cameraValue;
    if (camera === null) {
      return;
    }
    const radius: number = 1.1;
    const eye: Vec3 = ProbeMath.vec(
      Math.sin(this.orbitAngle) * radius,
      0.35,
      Math.cos(this.orbitAngle) * radius
    );
    camera.position = eye;
    camera.rotation = { x: -0.1305, y: 0, z: 0, w: 0.9914 };
  }

  private placeGardenCamera(): void {
    const camera: Camera | null = this.cameraValue;
    const manager: ChunkManager | null = this.chunkManager;
    if (camera === null || manager === null) {
      return;
    }
    const focusZ: number = manager.centerZOfChunk(this.chunkTarget);
    const eye: Vec3 = ProbeMath.vec(0, 2.7, focusZ + 3.4);
    camera.position = eye;
    camera.rotation = ProbeMath.quatFromLookAt(eye, ProbeMath.vec(0, 0.2, focusZ));
  }

  // ---------------------------------------------------------------- 模式

  async switchMode(mode: ProbeMode): Promise<void> {
    if (this.growing) {
      this.status = '生长动画进行中：模式切换被阻断（不可跳过）';
      hilog.warn(DOMAIN, TAG, '%{public}s', '[GOD] mode switch blocked: growing');
      this.update(true);
      return;
    }
    if (this.mode === mode) {
      return;
    }
    this.mode = mode;
    if (mode === ProbeMode.GARDEN) {
      await this.prepareGarden();
    } else {
      this.prepareSingle();
    }
    this.update(true);
  }

  private prepareSingle(): void {
    if (this.originalFlower !== null) {
      this.originalFlower.visible = true;
    }
    if (this.gardenRoot !== null) {
      this.gardenRoot.visible = false;
    }
    this.placeSingleCamera();
    this.status = '单花模式：加载 GLB + 透视环绕 + grow clip';
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] mode single');
  }

  private async prepareGarden(): Promise<void> {
    const scene: Scene | null = this.sceneValue;
    if (scene === null || this.originalFlower === null) {
      this.status = '花园模式不可用：GLB 场景未就绪';
      return;
    }
    if (this.chunkManager === null) {
      this.chunkManager = new ChunkManager(new Date());
      // 默认停在倒数第二个月：可视 ±1 块都有数据（最后一个月只有 2 块）。
      this.chunkTarget = this.chunkManager.clampChunk(this.chunkManager.chunkCount() - 2);
    }
    await this.ensureTemplate(1);
    await this.ensureTemplate(2);

    if (this.gardenRoot === null) {
      try {
        const root: Node = await scene.getResourceFactory().createNode({ name: 'gardenRoot' });
        this.gardenRoot = root;
        const sceneRoot: Node | null = scene.root;
        if (root.parent === null && sceneRoot !== null) {
          // createNode 若未自动挂到场景根，则显式挂载；否则克隆节点不会参与渲染。
          sceneRoot.children.append(root);
        }
        this.addCapability('节点创建 createNode', true,
          `gardenRoot parent=${root.parent === null ? 'null' : 'scene'}`);
        await this.createChunkMarkers(scene);
      } catch (err) {
        this.gardenRoot = null;
        this.addCapability('节点创建 createNode', false, (err as Error).message);
      }
    }
    if (this.gardenRoot === null) {
      this.status = '花园模式不可用：无法创建根节点';
      return;
    }
    this.gardenRoot.visible = true;
    this.originalFlower.visible = false;
    this.disableAnimations();
    this.placeGardenCamera();
    this.assignSlots(true);
    this.status = '花园模式：365 数据 / 月块裁剪 ±1 / 槽位复用';
    hilog.info(DOMAIN, TAG, '[GOD] mode garden visible=%{public}d cap=%{public}d',
      this.visibleFlowers, this.slotCap);
  }

  private async createChunkMarkers(scene: Scene): Promise<void> {
    const manager: ChunkManager | null = this.chunkManager;
    if (manager === null) {
      return;
    }
    this.chunkNodes = [];
    for (let i = 0; i < manager.chunkCount(); i++) {
      try {
        const node: Node = await scene.getResourceFactory().createNode({ name: `chunk_${manager.labelOfChunk(i)}` });
        this.chunkNodes.push(node);
      } catch (err) {
        hilog.warn(DOMAIN, TAG, '[GOD] chunk marker failed: %{public}s', (err as Error).message);
        break;
      }
    }
    this.addCapability('月块标记节点', this.chunkNodes.length === manager.chunkCount(),
      `${this.chunkNodes.length}/${manager.chunkCount()}（空节点，仅结构标记）`);
  }

  private disableAnimations(): void {
    const scene: Scene | null = this.sceneValue;
    if (scene === null) {
      return;
    }
    try {
      const animations: Animation[] = scene.animations;
      for (let i = 0; i < animations.length; i++) {
        animations[i].enabled = false;
      }
      this.addCapability('批量禁用 clip（克隆静态）', true, `animations=${animations.length}`);
    } catch (err) {
      this.addCapability('批量禁用 clip（克隆静态）', false, (err as Error).message);
    }
  }

  private async ensureTemplate(lod: number): Promise<Node | null> {
    if (lod === 0) {
      return this.templates[0];
    }
    const existing: Node | null = this.templates[lod];
    if (existing !== null) {
      return existing;
    }
    const scene: Scene | null = this.sceneValue;
    if (scene === null) {
      return null;
    }
    const assetInfo = LodManager.assetForLod(lod);
    try {
      hilog.info(DOMAIN, TAG, '[GOD] load lod%{public}d template %{public}s', lod, assetInfo.file);
        const source: Scene = this.sandboxRoot.length > 0
          ? await Scene.load(this.resolveAsset(assetInfo.file))
          : await Scene.load($rawfile(assetInfo.file));
      const flower: Node | null = this.findFlowerNode(source);
      if (flower === null || this.disposed) {
        source.destroy();
        this.addCapability(`LOD${lod} 模板`, false, '未找到 flower 节点');
        return null;
      }
      applyGrownPose(flower);
      const imported: Node = scene.importNode(`template_lod${lod}`, flower, null);
      imported.visible = false;
      this.templates[lod] = imported;
      this.templateScenes[lod] = source;
      this.addCapability(`LOD${lod} 模板`, true,
        `importNode 自独立场景（${assetInfo.tris} tris）`);
      return imported;
    } catch (err) {
      this.addCapability(`LOD${lod} 模板`, false, (err as Error).message);
      return null;
    }
  }

  // ---------------------------------------------------------------- 槽位 / LOD

  private ensureSlotRecord(index: number): FlowerSlot {
    while (this.slots.length <= index) {
      const slot: FlowerSlot = {
        index: this.slots.length,
        dayKey: '',
        node: null,
        nodeLod: -1,
        lod: 0,
        world: { x: 0, y: 0, z: 0 },
        chunkIndex: 0
      };
      this.slots.push(slot);
    }
    return this.slots[index];
  }

  private assignSlots(forceRebuild: boolean): void {
    const manager: ChunkManager | null = this.chunkManager;
    const camera: Camera | null = this.cameraValue;
    if (manager === null || camera === null || this.gardenRoot === null) {
      return;
    }
    const focusZ: number = manager.centerZOfChunk(this.chunkTarget);
    const visibleChunks: number[] = manager.visibleChunks(this.chunkTarget, VISIBLE_CHUNK_RADIUS);
    const totalInChunks: number = manager.totalDaysInChunks(visibleChunks);
    const candidates: DayFlower[] = manager.interleavedOrder(visibleChunks, focusZ, this.slotCap);
    const cap: number = Math.min(this.slotCap, candidates.length);
    const eye: Position3 = camera.position;
    const chunkLabels: string[] = [];
    for (let i = 0; i < visibleChunks.length; i++) {
      chunkLabels.push(manager.labelOfChunk(visibleChunks[i]));
    }
    this.visibleFlowers = 0;
    let tris: number = 0;
    let lod0: number = 0;
    let lod1: number = 0;
    let lod2: number = 0;
    for (let i = 0; i < this.slotCap; i++) {
      const slot: FlowerSlot = this.ensureSlotRecord(i);
      if (i >= cap) {
        this.releaseSlot(slot);
        continue;
      }
      const day: DayFlower = candidates[i];
      const world: Position3 = { x: day.x, y: 0, z: day.z };
      const distance: number = this.distanceTo(eye, world);
      const lod: number = this.forcedLod >= 0 ? this.forcedLod :
        LodManager.resolveWithHysteresis(slot.lod, distance);
      slot.dayKey = day.dayKey;
      slot.world = world;
      slot.lod = lod;
      slot.chunkIndex = this.findChunkIndex(manager, day.monthLabel);
      if (this.syncSlotNode(slot, forceRebuild)) {
        this.visibleFlowers += 1;
        const usedLod: number = slot.nodeLod >= 0 ? slot.nodeLod : slot.lod;
        tris += LodManager.triForLod(usedLod);
        if (usedLod === 0) {
          lod0 += 1;
        } else if (usedLod === 1) {
          lod1 += 1;
        } else {
          lod2 += 1;
        }
      }
    }
    this.culledFlowers = Math.max(0, totalInChunks - cap);
    this.triangles = tris;
    // 压力上限回落到预算值时，销毁多余的槽位节点，避免隐藏节点继续占用预算。
    for (let i = this.slotCap; i < this.slots.length; i++) {
      this.destroySlotNode(this.slots[i]);
    }
    this.chunkLabel = `可视块 ${visibleChunks.length}/${manager.chunkCount()} · ${chunkLabels.join('/')}` +
      ` · 数据 365 / 槽位 ${this.visibleFlowers}/${this.slotCap} / 块内裁剪 ${this.culledFlowers}` +
      ` · LOD 分布 ${lod0}/${lod1}/${lod2}`;
  }

  private findChunkIndex(manager: ChunkManager, label: string): number {
    for (let i = 0; i < manager.chunks.length; i++) {
      if (manager.chunks[i].label === label) {
        return i;
      }
    }
    return 0;
  }

  /** 目标 LOD 模板缺失时回退到最近可用档，避免整株花消失（面数按实际档记账）。 */
  private templateLodFor(desired: number): number {
    if (this.templates[desired] !== null) {
      return desired;
    }
    for (let lod = desired - 1; lod >= 0; lod--) {
      if (this.templates[lod] !== null) {
        return lod;
      }
    }
    for (let lod = desired + 1; lod < this.templates.length; lod++) {
      if (this.templates[lod] !== null) {
        return lod;
      }
    }
    return -1;
  }

  private syncSlotNode(slot: FlowerSlot, forceRebuild: boolean): boolean {
    const actualLod: number = this.templateLodFor(slot.lod);
    if (actualLod < 0) {
      return false;
    }
    const template: Node | null = this.templates[actualLod];
    if (template === null) {
      return false;
    }
    if (slot.node !== null && slot.nodeLod === actualLod && !forceRebuild) {
      slot.node.name = `f_${slot.dayKey}`;
      slot.node.position = slot.world;
      slot.node.visible = true;
      return true;
    }
    if (slot.node !== null && !this.lodRebuildSupported) {
      // destroy 不可用时禁止重建，否则隐藏节点会无界累积；保持原档并标注。
      slot.node.name = `f_${slot.dayKey}`;
      slot.node.position = slot.world;
      slot.node.visible = true;
      return true;
    }
    const previous: Node | null = slot.node;
    const clone: Node | null = this.cloneTemplate(template, `f_${slot.dayKey}`, slot.world);
    if (clone === null) {
      return false;
    }
    slot.node = clone;
    slot.nodeLod = actualLod;
    if (previous !== null) {
      this.destroyNode(previous);
    }
    return true;
  }

  private cloneTemplate(template: Node, name: string, world: Position3): Node | null {
    const scene: Scene | null = this.sceneValue;
    const parent: Node | null = this.gardenRoot;
    if (scene === null || parent === null) {
      return null;
    }
    try {
      const cloned: Node | null = scene.cloneNode(template, parent, name);
      if (cloned !== null) {
        this.addCapability('节点克隆 Scene.cloneNode', true,
          `API 23+，副本子树 ${this.countSubtree(cloned)} 节点`);
        this.prepareCloneRoot(cloned, world);
        return cloned;
      }
    } catch (err) {
      this.addCapability('节点克隆 Scene.cloneNode', false, (err as Error).message);
    }
    try {
      const imported: Node = scene.importNode(name, template, parent);
      this.addCapability('节点克隆（回退 importNode）', true, 'Scene.cloneNode 未返回节点');
      this.prepareCloneRoot(imported, world);
      return imported;
    } catch (err) {
      this.addCapability('节点克隆（回退 importNode）', false, (err as Error).message);
      return null;
    }
  }

  private prepareCloneRoot(clone: Node, world: Position3): void {
    // cloneNode 会把根节点改名（不再是 flower），因此根缩放/位置必须显式写回。
    clone.visible = true;
    clone.scale = { x: 1, y: 1, z: 1 };
    clone.rotation = { x: 0, y: 0, z: 0, w: 1 };
    clone.position = world;
    applyGrownPose(clone);
    clone.position = world;
  }

  private releaseSlot(slot: FlowerSlot): void {
    if (slot.node !== null) {
      slot.node.visible = false;
    }
    slot.dayKey = '';
  }

  private destroySlotNode(slot: FlowerSlot): void {
    const node: Node | null = slot.node;
    slot.node = null;
    slot.nodeLod = -1;
    slot.dayKey = '';
    if (node !== null) {
      this.destroyNode(node);
    }
  }

  private destroyNode(node: Node): void {
    try {
      node.destroy();
      this.addCapability('节点销毁 SceneResource.destroy', true, 'LOD 切换/释放使用');
    } catch (err) {
      node.visible = false;
      this.lodRebuildSupported = false;
      this.addCapability('节点销毁 SceneResource.destroy', false,
        `destroy 失败，改为仅隐藏并锁定原 LOD：${(err as Error).message}`);
    }
  }

  private distanceTo(eye: Position3, world: Position3): number {
    const dx: number = world.x - eye.x;
    const dy: number = world.y - eye.y;
    const dz: number = world.z - eye.z;
    return Math.sqrt(dx * dx + dy * dy + dz * dz);
  }

  // ---------------------------------------------------------------- 生长动画

  startGrow(): void {
    if (this.mode !== ProbeMode.SINGLE) {
      return;
    }
    const anim: Animation | null = this.growAnim;
    if (anim === null) {
      this.startManualGrowth('场景无 grow clip');
      return;
    }
    this.growing = true;
    this.paused = false;
    this.manualDriver = false;
    this.watchdogNotified = false;
    this.playedBeforePauseMs = 0;
    this.growStartMs = Date.now();
    this.growDurationMs = Math.max(1, Math.round(anim.duration * 1000));
    this.growLabel = `播放中（clip ${(this.growDurationMs / 1000).toFixed(2)}s）`;
    this.hitLabel = '生长中：点选已阻断';
    if (!this.growCallbacksBound) {
      this.growCallbacksBound = true;
      try {
        anim.onStarted(() => {
          hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] grow started callback (clip)');
        });
        anim.onFinished(() => {
          if (!this.growing) {
            return;
          }
          const elapsedMs: number = this.effectivePlayedMs();
          this.growing = false;
          this.paused = false;
          this.growLabel = '完成（clip onFinished）';
          this.hitLabel = '可点选：grow 已完成';
          this.addCapability('动画 clip 播放', true,
            `onFinished 触发，完整播放 ${(this.growDurationMs / 1000).toFixed(2)}s`);
          // 末帧姿态与 GLB grow clip 的最后一帧一致：锁定，避免部分实现结束后姿态回落。
          const finishedFlower: Node | null = this.originalFlower;
          if (finishedFlower !== null) {
            applyGrownPose(finishedFlower);
          }
          hilog.info(DOMAIN, TAG, '[GOD] grow finished callback elapsed=%{public}dms', elapsedMs);
          this.update(true);
        });
      } catch (err) {
        this.addCapability('动画回调 onStarted/onFinished', false, (err as Error).message);
      }
    }
    try {
      anim.enabled = true;
      anim.stop();
      anim.start();
      hilog.info(DOMAIN, TAG, '[GOD] grow start requested dur=%{public}dms', this.growDurationMs);
    } catch (err) {
      this.addCapability('动画 start()', false, (err as Error).message);
      this.startManualGrowth('Animation.start() 抛出异常');
      return;
    }
    setTimeout(() => {
      this.verifyClipProgress(anim);
    }, 500);
    setTimeout(() => {
      this.verifyClipPose();
    }, 2500);
    this.update(true);
  }

  /** 观测 grow clip 的 scale 通道是否写回 Node 属性（渲染值可能不同，需截图交叉验证）。 */
  private verifyClipPose(): void {
    if (this.disposed || !this.growing || this.paused || this.manualDriver) {
      return;
    }
    const flower: Node | null = this.originalFlower;
    if (flower === null) {
      return;
    }
    try {
      const scaleX: number = flower.scale.x;
      const moved: boolean = scaleX > 0.5;
      this.addCapability('grow scale 通道（2.5s 观测）', moved,
        `Node.scale.x=${scaleX.toFixed(3)}（GLB 期望 0.02→1.0；` +
          `属性读取不必然等于渲染值，需截图交叉验证）`);
      hilog.info(DOMAIN, TAG, '[GOD] grow scale probe t=2.5s scaleX=%{public}s', scaleX.toFixed(3));
    } catch (err) {
      this.addCapability('grow scale 通道（2.5s 观测）', false, (err as Error).message);
    }
  }

  private verifyClipProgress(anim: Animation): void {
    if (this.disposed || !this.growing || this.paused || this.manualDriver) {
      return;
    }
    try {
      const running: boolean = anim.running;
      const progress: number = anim.progress;
      if (!running && progress < 0.05) {
        this.startManualGrowth(`running=${running} progress=${progress.toFixed(3)}`);
      } else {
        hilog.info(DOMAIN, TAG, '[GOD] grow progress check running=%{public}s progress=%{public}s',
          `${running}`, progress.toFixed(3));
        this.addCapability('动画 clip 推进', true,
          `500ms 后 running=${running} progress=${progress.toFixed(3)}`);
      }
    } catch (err) {
      this.startManualGrowth(`progress 读取失败：${(err as Error).message}`);
    }
  }

  private startManualGrowth(reason: string): void {
    const flower: Node | null = this.originalFlower;
    this.manualDriver = true;
    this.paused = false;
    this.growing = true;
    this.playedBeforePauseMs = 0;
    this.growStartMs = Date.now();
    this.manualElapsedMs = 0;
    this.growLabel = 'MANUAL 时间驱动（clip 不可用）';
    this.addCapability('动画 clip 播放', false, `系统 clip 不可用：${reason}；已切换 MANUAL 时间驱动`);
    hilog.warn(DOMAIN, TAG, '[GOD] grow fallback MANUAL driver reason=%{public}s', reason);
    if (flower !== null) {
      applyPose(flower, 0);
    }
    this.update(true);
  }

  replayGrow(): void {
    if (this.growing) {
      this.status = '生长动画进行中：不可重播/跳过';
      this.update(true);
      return;
    }
    if (this.mode !== ProbeMode.SINGLE) {
      this.status = '重播仅在单花模式可用';
      this.update(true);
      return;
    }
    const flower: Node | null = this.originalFlower;
    const anim: Animation | null = this.growAnim;
    this.manualDriver = false;
    if (flower !== null) {
      applyPose(flower, 0);
    }
    if (anim !== null) {
      try {
        anim.enabled = true;
      } catch (err) {
        hilog.warn(DOMAIN, TAG, '[GOD] replay enable failed: %{public}s', (err as Error).message);
      }
    }
    this.startGrow();
  }

  pauseGrow(reason: string): void {
    if (!this.growing || this.paused) {
      return;
    }
    this.paused = true;
    if (this.manualDriver) {
      this.manualElapsedMs = Date.now() - this.growStartMs;
      this.playedBeforePauseMs = this.manualElapsedMs;
      this.growLabel = `暂停（MANUAL，${(this.manualElapsedMs / 1000).toFixed(2)}s）`;
      hilog.info(DOMAIN, TAG, '[GOD] grow paused (manual) at=%{public}dms', this.manualElapsedMs);
    } else {
      const anim: Animation | null = this.growAnim;
      if (anim !== null) {
        try {
          this.playedBeforePauseMs = Math.max(0, Date.now() - this.growStartMs);
          this.savedProgress = anim.progress;
          anim.pause();
          this.growLabel = `暂停（progress=${this.savedProgress.toFixed(3)}）`;
          hilog.info(DOMAIN, TAG, '[GOD] grow paused progress=%{public}s reason=%{public}s',
            this.savedProgress.toFixed(3), reason);
        } catch (err) {
          this.addCapability('动画 pause()', false, (err as Error).message);
          this.growLabel = '暂停失败';
        }
      }
    }
    this.update(true);
  }

  resumeGrow(): void {
    if (!this.growing || !this.paused) {
      return;
    }
    if (this.manualDriver) {
      this.growStartMs = Date.now() - this.manualElapsedMs;
      this.growLabel = '恢复（MANUAL）';
    } else {
      // 用有效播放时长回填起点：后台暂停期间不应计入 grow 进度。
      this.growStartMs = Date.now() - this.playedBeforePauseMs;
      const anim: Animation | null = this.growAnim;
      if (anim !== null) {
        try {
          anim.seek(this.savedProgress);
          anim.start();
          this.growLabel = `恢复（progress=${this.savedProgress.toFixed(3)}）`;
          hilog.info(DOMAIN, TAG, '[GOD] grow resumed from progress=%{public}s elapsed=%{public}dms',
            this.savedProgress.toFixed(3), this.playedBeforePauseMs);
        } catch (err) {
          this.addCapability('动画 seek()+start() 恢复', false, (err as Error).message);
          this.growLabel = '恢复失败';
        }
      }
    }
    this.paused = false;
    this.update(true);
  }

  /** 有效播放时长：暂停期间冻结在暂停点，恢复后按回填的 growStartMs 继续累计。 */
  private effectivePlayedMs(): number {
    if (this.paused) {
      return this.playedBeforePauseMs;
    }
    return Math.max(0, Date.now() - this.growStartMs);
  }

  setWindowVisible(visible: boolean): void {
    hilog.info(DOMAIN, TAG, '[GOD] window visibility=%{public}s', `${visible}`);
    if (!visible) {
      this.pauseGrow('window hidden');
    } else {
      this.resumeGrow();
    }
  }

  // ---------------------------------------------------------------- 交互

  setAspect(width: number, height: number): void {
    if (width > 1 && height > 1) {
      this.aspect = width / height;
    }
  }

  setAutoOrbit(on: boolean): void {
    this.autoOrbit = on;
    this.update(true);
  }

  isAutoOrbit(): boolean {
    return this.autoOrbit;
  }

  /** LOD 手动循环：自动 → 0 → 1 → 2 → 自动。 */
  nextLodMode(): number {
    if (this.forcedLod < 0) {
      return 0;
    }
    if (this.forcedLod === 0) {
      return 1;
    }
    if (this.forcedLod === 1) {
      return 2;
    }
    return -1;
  }

  togglePause(): void {
    if (!this.growing) {
      return;
    }
    if (this.paused) {
      this.resumeGrow();
    } else {
      this.pauseGrow('manual button');
    }
  }

  setLodMode(lod: number): void {
    if (this.mode !== ProbeMode.GARDEN) {
      this.status = 'LOD 自动切换仅在花园模式；单花固定 LOD0（动画源）';
      this.update(true);
      return;
    }
    this.forcedLod = lod;
    this.assignSlots(true);
    this.status = lod < 0 ? 'LOD：按距离自动（带 15% 回差）' : `LOD：强制 LOD${lod}`;
    hilog.info(DOMAIN, TAG, '[GOD] lod mode=%{public}d', lod);
    this.update(true);
  }

  setStressMode(on: boolean): void {
    this.stressMode = on;
    this.slotCap = on ? SLOT_CAP_STRESS : SLOT_CAP_BUDGET;
    if (this.mode === ProbeMode.GARDEN) {
      this.assignSlots(true);
    }
    this.status = on ?
      `测压：可见 ${this.slotCap} 朵 ≈ ${this.slotCap * PARTS_PER_FLOWER} 节点（超 ${NODE_BUDGET} 预算）` :
      `预算内：可见 ${this.slotCap} 朵 ≈ ${this.slotCap * PARTS_PER_FLOWER} 节点`;
    this.update(true);
  }

  isStressMode(): boolean {
    return this.stressMode;
  }

  shiftChunk(delta: number): void {
    const manager: ChunkManager | null = this.chunkManager;
    if (manager === null || this.mode !== ProbeMode.GARDEN) {
      return;
    }
    const next: number = manager.clampChunk(this.chunkTarget + delta);
    if (next === this.chunkTarget) {
      return;
    }
    this.chunkTarget = next;
    this.placeGardenCamera();
    this.assignSlots(false);
    hilog.info(DOMAIN, TAG, '[GOD] chunk target=%{public}d label=%{public}s',
      next, manager.labelOfChunk(next));
    this.update(true);
  }

  async pick(ndcX: number, ndcY: number): Promise<void> {
    if (this.growing) {
      this.hitLabel = '生长动画进行中：点选已阻断（不可跳过）';
      this.update(true);
      return;
    }
    const camera: Camera | null = this.cameraValue;
    if (camera === null) {
      return;
    }
    try {
      const rootNode: Node | null = this.mode === ProbeMode.GARDEN ? this.gardenRoot : this.originalFlower;
      const params: RaycastParameters = rootNode !== null ? { rootNode: rootNode } : {};
      const results: RaycastResult[] = await camera.raycast({ x: ndcX, y: ndcY }, params);
      this.addCapability('Camera.raycast', true, 'API 20+，返回 RaycastResult[]');
      if (results.length > 0) {
        const node: Node = results[0].node;
        const dayKey: string | null = this.dayKeyFromNode(node);
        if (dayKey !== null) {
          this.hitLabel = `命中 ${dayKey}（节点 ${node.name}，中心距 ${results[0].centerDistance.toFixed(2)}m）`;
          this.pickMethod = 'Camera.raycast（原生）';
        } else {
          this.hitLabel = `命中 ${node.name}，但无法映射 dayKey`;
          this.pickMethod = 'Camera.raycast（映射失败）';
        }
      } else {
        this.hitLabel = 'raycast 空结果';
        this.pickMethod = 'Camera.raycast（空）';
        this.runFallbackPick(ndcX, ndcY, 'raycast 空结果');
      }
    } catch (err) {
      this.addCapability('Camera.raycast', false, (err as Error).message);
      this.runFallbackPick(ndcX, ndcY, 'raycast 不可用');
    }
    hilog.info(DOMAIN, TAG, '[GOD] pick ndc=(%{public}s,%{public}s) -> %{public}s',
      ndcX.toFixed(3), ndcY.toFixed(3), this.hitLabel);
    this.update(true);
  }

  private dayKeyFromNode(node: Node): string | null {
    let current: Node | null = node;
    let guard: number = 0;
    while (current !== null && guard < 32) {
      guard += 1;
      if (current.name.indexOf('f_') === 0) {
        return current.name.substring(2);
      }
      if (current.name === 'flower' && this.mode === ProbeMode.SINGLE) {
        return todayKey();
      }
      current = current.parent;
    }
    return null;
  }

  private runFallbackPick(ndcX: number, ndcY: number, why: string): void {
    const camera: Camera | null = this.cameraValue;
    if (camera === null) {
      return;
    }
    const candidates: PickCandidate[] = [];
    if (this.mode === ProbeMode.SINGLE) {
      const single: PickCandidate = { dayKey: todayKey(), world: { x: 0, y: 0.16, z: 0 } };
      candidates.push(single);
    } else {
      for (let i = 0; i < this.slots.length; i++) {
        const slot: FlowerSlot = this.slots[i];
        if (slot.node !== null && slot.dayKey.length > 0) {
          const candidate: PickCandidate = {
            dayKey: slot.dayKey,
            world: { x: slot.world.x, y: 0.16, z: slot.world.z }
          };
          candidates.push(candidate);
        }
      }
    }
    const result: ScreenPickResult | null = ScreenPick.nearest(camera.position, camera.rotation,
      camera.fov, this.aspect, ndcX, ndcY, candidates, PICK_NDC_RADIUS);
    if (result !== null) {
      this.hitLabel = `${why} → 降级投影命中 ${result.dayKey}（NDC 偏差 ${result.delta.toFixed(3)}）`;
      this.pickMethod = '降级：屏幕投影最近邻（自算视图/投影）';
    } else {
      this.hitLabel = `${why} → 降级投影无候选命中`;
      this.pickMethod = '降级：屏幕投影最近邻';
    }
    this.addCapability('屏幕投影点选（降级）', true, `候选 ${candidates.length} 个，阈值 ${PICK_NDC_RADIUS}`);
  }

  // ---------------------------------------------------------------- 帧循环 / 指标

  private handleFrame(tsMs: number): void {
    if (this.disposed) {
      return;
    }
    if (this.lastFrameTsMs > 0) {
      const dtMs: number = Math.min(100, Math.max(0, tsMs - this.lastFrameTsMs));
      if (this.autoOrbit && this.mode === ProbeMode.SINGLE && this.cameraValue !== null) {
        this.orbitAngle += dtMs * 0.00035;
        this.applySingleCamera();
      }
    }
    this.lastFrameTsMs = tsMs;

    if (this.growing && !this.paused) {
      if (this.manualDriver) {
        const elapsed: number = Date.now() - this.growStartMs;
        const t: number = elapsed / this.growDurationMs;
        const flower: Node | null = this.originalFlower;
        if (flower !== null) {
          applyPose(flower, t);
        }
        if (t >= 1) {
          this.growing = false;
          this.growLabel = '完成（MANUAL 时间驱动，非 clip）';
          hilog.info(DOMAIN, TAG, '[GOD] grow finished (MANUAL driver) elapsed=%{public}dms', elapsed);
          this.update(true);
        }
      } else if (!this.watchdogNotified &&
        this.effectivePlayedMs() > this.growDurationMs + GROW_WATCHDOG_EXTRA_MS) {
        this.watchdogNotified = true;
        const anim: Animation | null = this.growAnim;
        let progress: number = -1;
        try {
          progress = anim !== null ? anim.progress : -1;
        } catch (err) {
          progress = -1;
        }
        this.growing = false;
        this.paused = false;
        if (progress >= 0.99) {
          this.growLabel = '完成（progress≈1，onFinished 未触发）';
          this.addCapability('动画完成回调', false, 'onFinished 未触发；以 progress 轮询判定完成');
          this.addCapability('动画 clip 播放', true, 'progress 到 1，但依赖轮询而非完成回调');
          const polledFlower: Node | null = this.originalFlower;
          if (polledFlower !== null) {
            applyGrownPose(polledFlower);
          }
          hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] grow completed by progress polling');
        } else {
          this.growLabel = `超时未收到完成回调（progress=${progress}，未视为完成）`;
          this.addCapability('动画完成回调', false,
            `watchdog：${this.growDurationMs + GROW_WATCHDOG_EXTRA_MS}ms 未完成`);
        }
        hilog.warn(DOMAIN, TAG, '[GOD] grow watchdog fired progress=%{public}s', `${progress}`);
        this.update(true);
      }
    }

    if (tsMs - this.lastPushMs > UI_PUSH_INTERVAL_MS) {
      this.lastPushMs = tsMs;
      this.update(false);
    }
    // 每 5s 落一条指标日志，人工验证清单可直接抄录（模拟器口径）。
    if (tsMs - this.lastMetricsLogMs > 5000) {
      this.lastMetricsLogMs = tsMs;
      const stats: FrameStats = this.frames.stats();
      const nodes: NodeCount = NodeCounter.count(this.sceneValue !== null ? this.sceneValue.root : null);
      hilog.info(DOMAIN, TAG,
        '[GOD] metrics mode=%{public}s nodes=%{public}d/%{public}d tris=%{public}d p50=%{public}s p95=%{public}s n=%{public}d memMB=%{public}s',
        this.mode === ProbeMode.SINGLE ? 'single' : 'garden',
        nodes.visible, nodes.total, this.trianglesForSnapshot(),
        stats.p50 < 0 ? 'NA' : stats.p50.toFixed(1),
        stats.p95 < 0 ? 'NA' : stats.p95.toFixed(1),
        stats.samples,
        this.memoryMb < 0 ? 'NA' : this.memoryMb.toFixed(1));
    }
  }

  private trianglesForSnapshot(): number {
    return this.mode === ProbeMode.SINGLE ? LodManager.triForLod(0) : this.triangles;
  }

  sampleMemory(label: string): void {
    const sample: MemorySample = MemoryProbe.sample();
    this.memoryMb = sample.mb;
    this.memoryMethod = sample.method;
    if (sample.mb > 0) {
      this.addCapability('应用内存 hidebug.getPss', true, `${sample.mb.toFixed(1)} MB @ ${label}`);
      hilog.info(DOMAIN, TAG, '[GOD] memory pss=%{public}sMB label=%{public}s',
        sample.mb.toFixed(1), label);
    } else {
      this.addCapability('应用内存 hidebug.getPss', false, '取不到，HUD 显示待测');
    }
    this.update(true);
  }

  private addCapability(name: string, ok: boolean, note: string): void {
    // 能力矩阵同时落日志，便于人工清单直接从 hilog 取证（前缀统一 [GOD]）。
    hilog.info(DOMAIN, TAG, '[GOD] cap %{public}s ok=%{public}s note=%{public}s',
      name, `${ok}`, note);
    for (let i = 0; i < this.capability.length; i++) {
      if (this.capability[i].name === name) {
        this.capability[i].ok = ok;
        this.capability[i].note = note;
        return;
      }
    }
    const entry: CapabilityEntry = { name: name, ok: ok, note: note };
    this.capability.push(entry);
  }

  private buildHierarchyLines(root: Node): void {
    this.hierarchy = [];
    this.walkHierarchy(root, 0, 0);
    this.hierarchy.push('— 结构说明：flower(根) / stem / leaf_01..02 / petal_01..08 / center');
  }

  private walkHierarchy(node: Node, depth: number, guard: number): void {
    if (guard > 64 || this.hierarchy.length > 60) {
      return;
    }
    let line: string = `${indentOf(depth)}${node.name} · ${nodeTypeName(node.nodeType)}` +
      ` · vis=${node.visible ? 1 : 0}`;
    if (node.nodeType === NodeType.GEOMETRY) {
      const geometry: Geometry = node as Geometry;
      const subMeshes: SubMesh[] = geometry.mesh.subMeshes;
      line += ` · sub=${subMeshes.length}`;
      if (subMeshes.length > 0) {
        line += ` · mat=${subMeshes[0].material.name}(${materialTypeName(subMeshes[0].material.materialType)})`;
      }
    }
    this.hierarchy.push(line);
    const count: number = node.children.count();
    for (let i = 0; i < count; i++) {
      const child: Node | null = node.children.get(i);
      if (child !== null) {
        this.walkHierarchy(child, depth + 1, guard + 1);
      }
    }
  }

  private countSubtree(root: Node): number {
    let count: number = 0;
    const stack: Node[] = [root];
    let guard: number = 0;
    while (stack.length > 0 && guard < 4096) {
      guard += 1;
      const node: Node = stack.pop() as Node;
      count += 1;
      const childCount: number = node.children.count();
      for (let i = 0; i < childCount; i++) {
        const child: Node | null = node.children.get(i);
        if (child !== null) {
          stack.push(child);
        }
      }
    }
    return count;
  }

  private cullSummary(root: Node): string {
    const parts: string[] = [];
    const stack: Node[] = [root];
    let guard: number = 0;
    while (stack.length > 0 && guard < 2048) {
      guard += 1;
      const node: Node = stack.pop() as Node;
      if (node.nodeType === NodeType.GEOMETRY) {
        const geometry: Geometry = node as Geometry;
        const subs: SubMesh[] = geometry.mesh.subMeshes;
        for (let i = 0; i < subs.length; i++) {
          const material: Material = subs[i].material;
          const cull: number | undefined = material.cullMode;
          const label: string = `${material.name}:cull=${cull === undefined ? 'undefined' : `${cull}`}`;
          if (parts.indexOf(label) < 0) {
            parts.push(label);
          }
        }
      }
      const childCount: number = node.children.count();
      for (let i = 0; i < childCount; i++) {
        const child: Node | null = node.children.get(i);
        if (child !== null) {
          stack.push(child);
        }
      }
    }
    return parts.join(' / ');
  }

  private materialSummary(root: Node): string {
    const names: string[] = [];
    const stack: Node[] = [root];
    let guard: number = 0;
    while (stack.length > 0 && guard < 2048) {
      guard += 1;
      const node: Node = stack.pop() as Node;
      if (node.nodeType === NodeType.GEOMETRY) {
        const geometry: Geometry = node as Geometry;
        const subs: SubMesh[] = geometry.mesh.subMeshes;
        for (let i = 0; i < subs.length; i++) {
          const label: string = `${subs[i].material.name}(${materialTypeName(subs[i].material.materialType)})`;
          if (names.indexOf(label) < 0) {
            names.push(label);
          }
        }
      }
      const childCount: number = node.children.count();
      for (let i = 0; i < childCount; i++) {
        const child: Node | null = node.children.get(i);
        if (child !== null) {
          stack.push(child);
        }
      }
    }
    return `${names.length} 个材质：${names.join(' / ')}`;
  }

  private update(force: boolean): void {
    if (this.disposed) {
      return;
    }
    const stats: FrameStats = this.frames.stats();
    const nodes: NodeCount = NodeCounter.count(this.sceneValue !== null ? this.sceneValue.root : null);
    const snappedTriangles: number = this.trianglesForSnapshot();
    const snap: ProbeSnapshot = {
      status: this.status,
      modeLabel: this.mode === ProbeMode.SINGLE ? '单花' : '花园 365',
      lodLabel: this.mode === ProbeMode.SINGLE ? 'LOD0（动画源）' :
        (this.forcedLod < 0 ? '自动（距离）' : `强制 LOD${this.forcedLod}`),
      growLabel: this.growLabel,
      growing: this.growing,
      totalDays: 365,
      visibleFlowers: this.mode === ProbeMode.SINGLE ? (this.originalFlower !== null ? 1 : 0) : this.visibleFlowers,
      chunkLabel: this.mode === ProbeMode.SINGLE ? '—（单花）' : this.chunkLabel,
      nodesVisible: nodes.visible,
      nodesTotal: nodes.total,
      triangles: snappedTriangles,
      frameP50: stats.p50,
      frameP95: stats.p95,
      frameSamples: stats.samples,
      frameMethod: stats.method,
      memoryMb: this.memoryMb,
      memoryMethod: this.memoryMethod,
      hitLabel: this.hitLabel,
      pickMethod: this.pickMethod,
      hierarchy: this.hierarchy.slice(0),
      capability: this.capabilityLines()
    };
    this.onUpdate(snap);
  }

  private capabilityLines(): string[] {
    const lines: string[] = [];
    for (let i = 0; i < this.capability.length; i++) {
      const entry: CapabilityEntry = this.capability[i];
      let mark: string = entry.ok ? '✔ 支持' : '✘ 不支持/受限';
      if (entry.note.indexOf('不适用') === 0) {
        mark = '— 不适用';
      }
      lines.push(`${mark} · ${entry.name} · ${entry.note}`);
    }
    return lines;
  }

  destroy(): void {
    if (this.disposed) {
      return;
    }
    this.disposed = true;
    this.frames.stop();
    const anim: Animation | null = this.growAnim;
    if (anim !== null) {
      try {
        anim.stop();
        anim.enabled = false;
      } catch (err) {
        hilog.warn(DOMAIN, TAG, '[GOD] grow stop failed: %{public}s', (err as Error).message);
      }
    }
    this.slots = [];
    this.chunkNodes = [];
    this.templates = [null, null, null];
    this.originalFlower = null;
    this.gardenRoot = null;
    this.cameraValue = null;
    this.lightValue = null;
    this.growAnim = null;
    const scene: Scene | null = this.sceneValue;
    this.sceneValue = null;
    const extraScenes: Array<Scene | null> = this.templateScenes;
    this.templateScenes = [null, null, null];
    // 等 Component3D 卸载后再释放原生资源，避免组件仍持有已销毁的 Scene。
    setTimeout(() => {
      if (scene !== null) {
        try {
          scene.destroy();
          hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] g2 scene destroyed');
        } catch (err) {
          hilog.warn(DOMAIN, TAG, '[GOD] scene destroy failed: %{public}s', (err as Error).message);
        }
      }
      for (let i = 0; i < extraScenes.length; i++) {
        const extra: Scene | null = extraScenes[i];
        if (extra !== null) {
          try {
            extra.destroy();
          } catch (err) {
            hilog.warn(DOMAIN, TAG, '[GOD] template scene destroy failed: %{public}s',
              (err as Error).message);
          }
        }
      }
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] g2 probe resources released');
    }, 300);
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] g2 probe destroyed');
  }
}
