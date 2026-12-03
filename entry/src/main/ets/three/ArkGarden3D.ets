import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  Animation,
  Camera,
  CameraParameters,
  EnvironmentBackgroundType,
  Image,
  Light,
  LightType,
  Mat4x4,
  Node,
  Position3,
  PostProcessSettings,
  Quaternion,
  RaycastParameters,
  RaycastResult,
  RenderingPipelineType,
  Scene,
  ToneMappingType,
  Vec2,
  Vec3
} from '@kit.ArkGraphics3D';
import {
  CameraBounds,
  DayLabel,
  FlowerVisual,
  Garden3DHit,
  Garden3DM3,
  GardenCamera,
  GardenFlowerInput,
  GardenHitListener,
  GardenOptions,
  GardenStatsV2,
  GrowMode,
  GrowPhase,
  GrowState
} from './Garden3D';
import { DayStatus } from '../data/Dto';
import {
  GardenCell,
  GardenLayout,
  visibleChunkIndices,
  WINDOW_DAYS
} from './pure/layout';
import {
  buildMonthlyLayout,
  MONTHLY_CENTER_X,
  MONTHLY_CENTER_Z,
  MONTHLY_SOIL_TOP_Y
} from './pure/monthlySlots';
import { FlowerSlot } from './ProbeTypes';
import { LodManager } from './LodManager';
import { GardenEnvCatalog, GardenEnvPart } from './GardenEnvCatalog';
import {
  buildEnvChunks,
  decorationOffsets,
  EnvChunk,
  envLodForDistance,
  envLodForPart,
  envTileScaleZ,
  ridgePosition
} from './pure/envLayout';
import { applyGrownPose, applyPose } from './FlowerPose';
import { PLACEHOLDER_FLOWER_ID } from './FlowerVisualCatalog';
import { PickCandidate, ScreenPick, ScreenPickResult } from './ScreenPick';
import { ProbeMath } from './ProbeMath';
import { GardenRenderStyle } from './pure/renderStyle';
import { transitionDuration } from './pure/growthTiming';
import { CAMERA_TWEEN_STEP_MS, cameraTweenStepCount, easeInOutCubic } from './pure/cameraTiming';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';

const CAMERA_FOV: number = GardenRenderStyle.CAMERA_FOV;
// ArkGraphics3D 的 Camera 只暴露透视 fov，没有正交投影开关（API 26 SDK 仅有 fov/near/far）。
// 2.5D 等距正交观感用“长焦远距”近似：视高固定为 2*distance*tan(CAMERA_FOV/2)，
// 相机推到 ORTHO_CAMERA_DISTANCE 并同步收窄 fov；全岛前后景尺寸差约 2.5%，近大远小几乎消失。
// ISO_DIR = 左前上方 45°/45° 等距视角（-X 左、+Z 前、Y 上），同时看到顶面、正面和侧面。
const ORTHO_CAMERA_DISTANCE: number = GardenRenderStyle.TELEPHOTO_DISTANCE;
const ISO_DIR_X: number = GardenRenderStyle.ISO_DIR_X;
const ISO_DIR_Y: number = GardenRenderStyle.ISO_DIR_Y;
const ISO_DIR_Z: number = GardenRenderStyle.ISO_DIR_Z;
const CAMERA_NEAR_PLANE: number = GardenRenderStyle.CAMERA_NEAR;
const CAMERA_FAR_PLANE: number = GardenRenderStyle.CAMERA_FAR;
// FORWARD + Bloom 为受控默认；创建失败或实测黑屏/超预算时改为 false 并只保留 ACES。
const ENABLE_FORWARD_BLOOM: boolean = true;
// 月度岛屿固定 31 个种植槽，每个槽只放一朵花，节点预算随之收口到 31。
const SLOT_CAP: number = 31;
const GROW_ASSET_FILE: string = 'models/flower_daisy_c0_lod0.glb';
const MONTHLY_ASSET_FILE: string = 'models/monthly_garden.glb';
const MONTHLY_ASSET_ROOT: string = 'GardenOfDays_MonthlyGarden';
// 月度岛屿只有 31 朵花，自动 LOD 最多降一档，避免默认远距离下花瓣被压成 LOD2。
const MONTHLY_LOD_CAP: number = 1;
// 含 glow 面片的新资产三角面（M0 探针的 244/140/54 保持不变）。
const FLOWER_TRIS: number[] = [270, 142, 56];
// ArkGraphics3D 模拟器对 BLEND 双面面片的 alpha 未按预期生效（实测为不透明方块）；
// 在排序/混合能力验证前关闭 glow 面片，保留节点与预算统计位。
const GLOW_ENABLED: boolean = false;
const GROW_MIN_MS: number = 3000;
const GROW_MAX_MS: number = 5000;
const MANUAL_GROW_MS: number = 4000;
const GROW_WATCHDOG_EXTRA_MS: number = 3000;
const MANUAL_STEP_MS: number = 80;
const CLIP_PROGRESS_STEP_MS: number = 250;
const CLIP_STALL_TIMEOUT_MS: number = 3000;
const CLIP_LOG_INTERVAL_MS: number = 1000;
const STAGE_TRANSITION_MS: number = 1500;
const STAGE_STEP_MS: number = 100;
const PICK_NDC_RADIUS: number = 0.075;
const PICK_NDC_RADIUS_MAX: number = 0.3;
const PICK_ANCHOR_HEIGHTS_M: number[] = [0.16, 0.34, 0.52, 0.70];
const LABEL_MAX_DEPTH_M: number = 12;
const LABEL_SCREEN_MARGIN_VP: number = 48;
const LABEL_MAX: number = 12;
// 月度岛屿宽 12m、深 8m；默认镜头拉远到能看到种植网格与部分岛屿，最大可 Zoom 到全岛。
// 最小视高距离 2.5（约 2.9m 视高）用于贴近单朵花；最大 30 用于看全岛。
const MIN_CAMERA_DISTANCE: number = GardenRenderStyle.DISTANCE_MIN;
const MAX_CAMERA_DISTANCE: number = GardenRenderStyle.DISTANCE_MAX;
const DEFAULT_CAMERA_DISTANCE: number = GardenRenderStyle.DISTANCE_DEFAULT;
const CLOSEUP_DISTANCE: number = GardenRenderStyle.DISTANCE_CLOSEUP;
const BASE_LOOK_Y: number = 0.2;
/** 特写视点高度（0.45m）：整株花居中入镜并避开顶部按钮。 */
const CLOSEUP_LOOK_Y: number = 0.45;
const DEFAULT_VIEWPORT_HEIGHT_VP: number = 780;
const FALLBACK_ASPECT: number = 0.46;
const BOUNDS_MARGIN_X: number = 0.9;
const BOUNDS_MARGIN_Z: number = 1.2;
const DISPOSE_DELAY_MS: number = 300;

interface SlotCandidate {
  input: GardenFlowerInput;
  cell: GardenCell;
  world: Position3;
  distance: number;
}

interface ViewportSize {
  widthVp: number;
  heightVp: number;
}

interface BaseSceneLoad {
  scene: Scene;
  key: string;
}

interface GardenSlot extends FlowerSlot {
  templateKey: string;
  bakedPose: boolean;
}

interface GardenEnvNode {
  part: GardenEnvPart;
  chunkIndex: number;
  node: Node;
  lod: number;
  tris: number;
}

function clampValue(value: number, min: number, max: number): number {
  if (value < min) {
    return min;
  }
  if (value > max) {
    return max;
  }
  return value;
}

function pos(x: number, y: number, z: number): Position3 {
  const value: Position3 = { x: x, y: y, z: z };
  return value;
}

function vec(x: number, y: number, z: number): Vec3 {
  const value: Vec3 = { x: x, y: y, z: z };
  return value;
}

function identityQuat(): Quaternion {
  const value: Quaternion = { x: 0, y: 0, z: 0, w: 1 };
  return value;
}

function pad2(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

/**
 * M3 花园渲染实现（docs/M3-花园与生长接口.md §3）。
 *
 * 硬约束：
 * - 不使用 displaySync；相机只在 configure/focus/pan/zoom/advanceStage 写入。
 * - 布局唯一来源是 three/pure/layout；槽位复用 + 销毁重建不超过 30 个。
 * - 克隆花用 FlowerPose 姿态实例化；grow clip 不可用时降级 MANUAL，不伪造完成。
 */
export class ArkGarden3D implements Garden3DM3 {
  private readonly context: common.Context;
  private ready: Promise<void> = Promise.resolve();

  private sceneValue: Scene | null = null;
  private cameraValue: Camera | null = null;
  private lightValue: Light | null = null;
  private skyImage: Image | null = null;
  private forwardPipeline: boolean = false;
  private styleFallbackLogged: boolean = false;
  private gardenRoot: Node | null = null;
  private growNode: Node | null = null;
  private growAnchor: Node | null = null;
  private growAnchored: boolean = false;
  private growAnchorInGarden: boolean = false;
  private activeGrowNode: Node | null = null;
  private activeGrowAnim: Animation | null = null;
  private activeGrowAnchored: boolean = false;
  private speciesGrowNodes: Map<string, Node> = new Map<string, Node>();
  private speciesGrowAnims: Map<string, Animation> = new Map<string, Animation>();
  private speciesGrowScenes: Scene[] = [];
  private knownSpeciesAnims: Set<Animation> = new Set<Animation>();
  private templateSets: Map<string, Array<Node | null>> = new Map<string, Array<Node | null>>();
  private bakedKeys: Set<string> = new Set<string>();
  private templateRetryKeys: Set<string> = new Set<string>();
  private templateScenes: Scene[] = [];
  private templateSeq: number = 0;
  private envTemplates: Map<string, Node> = new Map<string, Node>();
  private envLoading: Set<string> = new Set<string>();
  private envTemplateScenes: Scene[] = [];
  private islandScene: Scene | null = null;
  private islandNode: Node | null = null;
  private islandLoadFailedLogged: boolean = false;
  private envNodes: GardenEnvNode[] = [];
  private envLoadStarted: boolean = false;
  private envFailedLogged: boolean = false;
  private envSeq: number = 0;
  private slots: GardenSlot[] = [];
  private growAnim: Animation | null = null;

  private layout: GardenLayout | null = null;
  private endDayKey: string = '';
  private windowDays: number = WINDOW_DAYS;
  private visibleRadius: number = 1;
  private forcedLod: number = -1;
  private powerSave: boolean = false;
  private slotCapValue: number = SLOT_CAP;

  private inputByDay: Map<string, GardenFlowerInput> = new Map<string, GardenFlowerInput>();
  private stageByDay: Map<string, number> = new Map<string, number>();
  private poseT: Map<string, number> = new Map<string, number>();

  private focusX: number = 0;
  private focusZ: number = 0;
  private lookY: number = BASE_LOOK_Y;
  private distance: number = DEFAULT_CAMERA_DISTANCE;
  private focusDayKey: string = '';
  private focusInitialized: boolean = false;
  private userCamera: boolean = false;
  private bounds: CameraBounds = {
    minX: -2,
    maxX: 2,
    minZ: -2,
    maxZ: 2,
    minDistance: MIN_CAMERA_DISTANCE,
    maxDistance: MAX_CAMERA_DISTANCE
  };

  private viewportWidthVp: number = 0;
  private viewportHeightVp: number = 0;
  private viewportExplicit: boolean = false;

  private visibleChunkCount: number = 0;
  private visibleChunks: number[] = [];
  private targetChunkValue: number = 0;

  private nodeDestroySupported: boolean = true;
  private destroyFailureLogged: boolean = false;
  private detachFailureLogged: boolean = false;
  private glowFailureLogged: boolean = false;
  private assetPaths: Map<string, string> = new Map<string, string>();

  private disposed: boolean = false;
  private loadFailed: boolean = false;
  private pausedValue: boolean = false;

  private growPhase: GrowPhase = 'idle';
  private growMode: GrowMode = 'full';
  private growDay: string = '';
  private growManual: boolean = false;
  private growProgress: number = 0;
  private growResolve: ((value: void) => void) | null = null;
  private growListener: ((state: GrowState) => void) | null = null;
  private hitListener: GardenHitListener | null = null;
  private growNodeActive: boolean = false;
  private growPrepareDay: string = '';
  private clipProgress: number = 0;
  private lastClipProgress: number = 0;
  private lastProgressAdvanceMs: number = 0;
  private lastClipLogMs: number = 0;
  private manualStartMs: number = 0;
  private manualElapsedMs: number = 0;

  private manualTimer: number = -1;
  private clipTimer: number = -1;
  private seekClipTimer: number = -1;
  private seekAnim: Animation | null = null;
  private seekStartMs: number = 0;
  private seekElapsedMs: number = 0;
  private seekDurationMs: number = 0;
  private lastSeekLogMs: number = 0;
  private watchdogTimer: number = -1;
  private lodRefreshTimer: number = -1;
  private stageTimers: Set<number> = new Set<number>();
  private cameraTweenTimer: number = -1;
  private cameraTweenResolve: (() => void) | null = null;
  private cameraTweenGeneration: number = 0;

  constructor(context: common.Context) {
    this.context = context;
    this.ready = this.boot();
  }

  async init(): Promise<void> {
    await this.ready;
  }

  get scene(): Scene | null {
    return this.sceneValue;
  }

  /**
   * 页面容器尺寸（vp）。投影 Label 与命中换算需要真实视口；
   * 未设置时按相机投影矩阵比例 + 默认高度估算。
   */
  setViewport(widthVp: number, heightVp: number): void {
    if (widthVp > 1 && heightVp > 1) {
      this.viewportWidthVp = widthVp;
      this.viewportHeightVp = heightVp;
      this.viewportExplicit = true;
    }
  }

  // ---------------------------------------------------------------- 启动 / 场景

  private async boot(): Promise<void> {
    let scene: Scene | null = null;
    try {
      const base: BaseSceneLoad = await this.openBaseScene();
      if (this.disposed) {
        base.scene.destroy();
        return;
      }
      scene = base.scene;
      await this.applyEnvironment(scene);
      this.cameraValue = await this.createCamera(scene);
      if (this.disposed) {
        scene.destroy();
        return;
      }
      this.lightValue = await this.createLight(scene);
      if (this.disposed) {
        scene.destroy();
        return;
      }
      this.collectAnimations(scene);

      const source: Node | null = this.findFlowerNode(scene);
      if (source === null) {
        throw new Error('flower-node-missing');
      }
      const root: Node = await scene.getResourceFactory().createNode({ name: 'gardenRoot' });
      if (this.disposed) {
        scene.destroy();
        return;
      }
      const sceneRoot: Node | null = scene.root;
      if (root.parent === null && sceneRoot !== null) {
        sceneRoot.children.append(root);
      }
      this.gardenRoot = root;
      this.growNode = source;
      const anchor: Node = await scene.getResourceFactory().createNode({ name: 'grow_anchor' });
      if (this.disposed) {
        scene.destroy();
        return;
      }
      this.growAnchor = anchor;
      let anchorInGarden: boolean = false;
      if (anchor.parent === null) {
        const anchorParent: Node = sceneRoot !== null ? sceneRoot : root;
        anchorParent.children.append(anchor);
        anchorInGarden = anchorParent === root;
      }
      this.growAnchorInGarden = anchorInGarden || anchor.parent === root;
      anchor.scale = { x: 1, y: 1, z: 1 };
      anchor.rotation = identityQuat();
      anchor.position = pos(0, 0, 0);
      anchor.visible = false;
      applyGrownPose(source);
      if (source !== sceneRoot) {
        this.growAnchored = this.attachGrowToAnchor(scene, source, anchor);
      }
      if (this.growAnchored) {
        source.position = pos(0, 0, 0);
      }
      hilog.info(DOMAIN, TAG,
        '[GOD] garden grow anchor ready anchored=%{public}s inGarden=%{public}s',
        `${this.growAnchored}`, `${this.growAnchorInGarden}`);
      const bootTemplateName: string = `template_${this.templateSeq}_lod0`;
      this.templateSeq += 1;
      const template0: Node | null = this.buildTemplate(scene, source, bootTemplateName);
      if (template0 === null) {
        throw new Error('template-lod0-missing');
      }
      this.templateSets.set(base.key, [template0, null, null]);
      if (this.isBakedKey(base.key)) {
        this.bakedKeys.add(base.key);
      }
      hilog.info(DOMAIN, TAG,
        '[GOD] garden template ready variant=%{public}s lod=%{public}d tris=%{public}d',
        base.key, 0, FLOWER_TRIS[0]);
      source.visible = false;
      this.applyGlowVisibility(source, GLOW_ENABLED && !this.powerSave);
      this.disableAnimations(scene);
      await this.loadIsland(scene);
      if (this.disposed) {
        scene.destroy();
        return;
      }
      this.sceneValue = scene;
      this.applyInitialView();
      hilog.info(DOMAIN, TAG,
        '[GOD] garden scene ready templates=%{public}d slots=%{public}d focus=%{public}s',
        this.templateSets.size, this.slotCapValue, this.focusDayKey);
    } catch (err) {
      this.loadFailed = true;
      this.sceneValue = null;
      this.cameraValue = null;
      this.lightValue = null;
      this.gardenRoot = null;
      this.growNode = null;
      this.growAnchor = null;
      this.growAnchored = false;
      this.growAnchorInGarden = false;
      this.templateSets.clear();
      this.bakedKeys.clear();
      this.templateRetryKeys.clear();
      this.templateScenes = [];
      this.templateSeq = 0;
      this.growAnim = null;
      this.slots = [];
      this.visibleChunkCount = 0;
      const message: string = (err as Error).message;
      if (scene !== null) {
        try {
          scene.destroy();
        } catch (destroyErr) {
          hilog.warn(DOMAIN, TAG, '[GOD] garden failed scene destroy: %{public}s',
            (destroyErr as Error).message);
        }
      }
      hilog.error(DOMAIN, TAG, '[GOD] garden load failed garden-load-failed reason=%{public}s', message);
    }
  }

  private async openBaseScene(): Promise<BaseSceneLoad> {
    try {
      const path: string = await this.copyAsset(GROW_ASSET_FILE);
      const scene: Scene = await Scene.load(path);
      const loaded: BaseSceneLoad = { scene: scene, key: GROW_ASSET_FILE };
      return loaded;
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden base asset fallback: %{public}s',
        (err as Error).message);
      const fallbackFile: string = LodManager.assetForLod(0).file;
      const path: string = await this.copyAsset(fallbackFile);
      const scene: Scene = await Scene.load(path);
      const loaded: BaseSceneLoad = { scene: scene, key: fallbackFile };
      return loaded;
    }
  }

  private async copyAsset(file: string): Promise<string> {
    const cached: string | undefined = this.assetPaths.get(file);
    if (cached !== undefined) {
      return cached;
    }
    const raw: Uint8Array = await this.context.resourceManager.getRawFileContent(file);
    const path: string = `${this.context.filesDir}/garden_${file.replace(/\//g, '_')}`;
    const handle = fileIo.openSync(path,
      fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC | fileIo.OpenMode.WRITE_ONLY);
    try {
      fileIo.writeSync(handle.fd, raw.buffer.slice(raw.byteOffset, raw.byteOffset + raw.byteLength));
    } finally {
      fileIo.closeSync(handle);
    }
    this.assetPaths.set(file, path);
    return path;
  }

  /**
   * 把 monthly_garden.glb 的整座岛屿导入主场景，作为花园的静态环境底座。
   * 岛屿挂在 scene.root（而非 gardenRoot），raycast 仍只命中花朵。
   */
  private async loadIsland(scene: Scene): Promise<void> {
    let islandScene: Scene | null = null;
    try {
      islandScene = await Scene.load(await this.copyAsset(MONTHLY_ASSET_FILE));
      if (this.disposed) {
        islandScene.destroy();
        return;
      }
      const sceneRoot: Node | null = scene.root;
      if (sceneRoot === null) {
        islandScene.destroy();
        this.logIslandFailure('scene-root-missing');
        return;
      }
      const source: Node | null = this.findNamedNode(islandScene, MONTHLY_ASSET_ROOT);
      const sourceNode: Node | null = source !== null ? source : islandScene.root;
      if (sourceNode === null) {
        islandScene.destroy();
        this.logIslandFailure('island-node-missing');
        return;
      }
      const imported: Node = scene.importNode('monthly_island', sourceNode, sceneRoot);
      imported.position = pos(0, 0, 0);
      imported.rotation = identityQuat();
      imported.scale = { x: 1, y: 1, z: 1 };
      imported.visible = true;
      this.islandNode = imported;
      this.islandScene = islandScene;
      hilog.info(DOMAIN, TAG, '[GOD] garden island ready root=%{public}s', MONTHLY_ASSET_ROOT);
    } catch (err) {
      if (islandScene !== null) {
        try {
          islandScene.destroy();
        } catch (destroyErr) {
          hilog.warn(DOMAIN, TAG, '[GOD] garden island scene destroy failed: %{public}s',
            (destroyErr as Error).message);
        }
      }
      this.logIslandFailure((err as Error).message);
    }
  }

  private logIslandFailure(reason: string): void {
    if (this.islandLoadFailedLogged) {
      return;
    }
    this.islandLoadFailedLogged = true;
    hilog.error(DOMAIN, TAG,
      '[GOD] garden island load failed garden-island-load-failed reason=%{public}s', reason);
  }

  private async applyEnvironment(scene: Scene): Promise<void> {
    try {
      const environment = scene.environment;
      environment.backgroundType = EnvironmentBackgroundType.BACKGROUND_NONE;
      const diffuse = GardenRenderStyle.INDIRECT_DIFFUSE;
      const specular = GardenRenderStyle.INDIRECT_SPECULAR;
      environment.indirectDiffuseFactor = { x: diffuse.r, y: diffuse.g, z: diffuse.b, w: 1.0 };
      environment.indirectSpecularFactor = { x: specular.r, y: specular.g, z: specular.b, w: 1.0 };
      try {
        const skyPath: string = await this.copyAsset('textures/garden_sky.png');
        const image: Image = await scene.getResourceFactory()
          .createImage({ name: 'gardenSky', uri: skyPath });
        this.skyImage = image;
        environment.environmentImage = image;
        environment.backgroundType = EnvironmentBackgroundType.BACKGROUND_IMAGE;
        environment.environmentMapFactor = { x: 1.0, y: 1.0, z: 1.0, w: 1.0 };
        hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] garden sky image ready');
      } catch (skyErr) {
        this.skyImage = null;
        environment.backgroundType = EnvironmentBackgroundType.BACKGROUND_NONE;
        hilog.warn(DOMAIN, TAG, '[GOD] garden sky image failed: %{public}s',
          (skyErr as Error).message);
      }
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden environment unavailable: %{public}s',
        (err as Error).message);
    }
  }

  private async createCamera(scene: Scene): Promise<Camera> {
    const factory = scene.getResourceFactory();
    let camera: Camera | null = null;
    if (ENABLE_FORWARD_BLOOM) {
      try {
        const params: CameraParameters = {
          msaa: !this.powerSave,
          renderingPipeline: RenderingPipelineType.FORWARD
        };
        camera = await factory.createCamera({ name: 'gardenCamera' }, params);
        this.forwardPipeline = true;
      } catch (err) {
        this.forwardPipeline = false;
        this.logStyleFallback(`forward-camera: ${(err as Error).message}`);
      }
    }
    if (camera === null) {
      camera = await factory.createCamera({ name: 'gardenCamera' });
      this.forwardPipeline = false;
    }
    this.configureCamera(camera);
    return camera;
  }

  private configureCamera(camera: Camera): void {
    camera.fov = this.orthographicFov(this.distance);
    camera.nearPlane = CAMERA_NEAR_PLANE;
    camera.farPlane = CAMERA_FAR_PLANE;
    const clear = GardenRenderStyle.CLEAR_COLOR;
    camera.clearColor = { r: clear.r, g: clear.g, b: clear.b, a: 1.0 };
    camera.enabled = true;
    this.applyPostProcess(camera);
    hilog.info(DOMAIN, TAG, '[GOD] garden style forward=%{public}s bloom=%{public}s powerSave=%{public}s',
      `${this.forwardPipeline}`, `${this.forwardPipeline && !this.powerSave}`, `${this.powerSave}`);
  }

  private applyPostProcess(camera: Camera): void {
    const style = GardenRenderStyle.postProcess(this.powerSave);
    const settings: PostProcessSettings = {
      toneMapping: { type: ToneMappingType.ACES, exposure: style.exposure }
    };
    if (this.forwardPipeline) {
      if (style.bloomEnabled) {
        settings.bloom = {
          thresholdSoft: style.bloomThresholdSoft,
          thresholdHard: style.bloomThresholdHard,
          scaleFactor: style.bloomScaleFactor,
          scatter: style.bloomScatter
        };
      }
      if (style.vignetteEnabled) {
        settings.vignette = {
          roundness: style.vignetteRoundness,
          intensity: style.vignetteIntensity
        };
      }
      settings.colorFringe = { intensity: style.colorFringeIntensity };
    }
    try {
      camera.postProcess = settings;
    } catch (err) {
      this.logStyleFallback(`postprocess: ${(err as Error).message}`);
      try {
        camera.postProcess = {
          toneMapping: { type: ToneMappingType.ACES, exposure: style.exposure },
          colorFringe: { intensity: 0 }
        };
      } catch (toneErr) {
        this.logStyleFallback(`tonemap: ${(toneErr as Error).message}`);
      }
    }
  }

  private logStyleFallback(reason: string): void {
    if (this.styleFallbackLogged) {
      return;
    }
    this.styleFallbackLogged = true;
    hilog.warn(DOMAIN, TAG, '[GOD] garden style fallback reason=%{public}s', reason);
  }

  private async createLight(scene: Scene): Promise<Light> {
    const factory = scene.getResourceFactory();
    const key: Light = await factory.createLight({ name: 'gardenKeyLight' }, LightType.DIRECTIONAL);
    key.rotation = ProbeMath.quatFromLookAt(pos(-6, 10, 8), pos(0, 0, 0));
    key.color = {
      r: GardenRenderStyle.KEY_LIGHT_COLOR.r,
      g: GardenRenderStyle.KEY_LIGHT_COLOR.g,
      b: GardenRenderStyle.KEY_LIGHT_COLOR.b,
      a: 1.0
    };
    key.intensity = GardenRenderStyle.KEY_LIGHT_INTENSITY;
    key.shadowEnabled = false;
    key.enabled = true;

    const fill: Light = await factory.createLight({ name: 'gardenFillLight' }, LightType.DIRECTIONAL);
    fill.rotation = ProbeMath.quatFromLookAt(pos(7, 6, -4), pos(0, 0, 0));
    fill.color = {
      r: GardenRenderStyle.FILL_LIGHT_COLOR.r,
      g: GardenRenderStyle.FILL_LIGHT_COLOR.g,
      b: GardenRenderStyle.FILL_LIGHT_COLOR.b,
      a: 1.0
    };
    fill.intensity = GardenRenderStyle.FILL_LIGHT_INTENSITY;
    fill.shadowEnabled = false;
    fill.enabled = true;

    const rim: Light = await factory.createLight({ name: 'gardenRimLight' }, LightType.DIRECTIONAL);
    rim.rotation = ProbeMath.quatFromLookAt(pos(0, 6, -9), pos(0, 0, 0));
    rim.color = {
      r: GardenRenderStyle.RIM_LIGHT_COLOR.r,
      g: GardenRenderStyle.RIM_LIGHT_COLOR.g,
      b: GardenRenderStyle.RIM_LIGHT_COLOR.b,
      a: 1.0
    };
    rim.intensity = GardenRenderStyle.RIM_LIGHT_INTENSITY;
    rim.shadowEnabled = false;
    rim.enabled = true;
    return key;
  }

  /** 新九套花资产根节点为 `<Species>_Root`；M5 占位资产根节点为 `flower`。 */
  private isFlowerRootName(name: string): boolean {
    return name === 'flower' || name.endsWith('_Root');
  }

  private findFlowerNode(scene: Scene): Node | null {
    const root: Node | null = scene.root;
    if (root === null) {
      return null;
    }
    if (this.isFlowerRootName(root.name)) {
      return root;
    }
    const queue: Node[] = [root];
    let guard: number = 0;
    while (queue.length > 0 && guard < 4096) {
      guard += 1;
      const node: Node = queue.shift() as Node;
      if (this.isFlowerRootName(node.name)) {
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

  private collectAnimations(scene: Scene): void {
    try {
      const animations: Animation[] = scene.animations;
      this.growAnim = null;
      for (let i = 0; i < animations.length; i++) {
        const anim: Animation = animations[i];
        if (anim.name.indexOf('grow') >= 0 && this.growAnim === null) {
          this.growAnim = anim;
        }
        anim.enabled = false;
      }
      const grow: Animation | null = this.growAnim;
      if (grow === null) {
        hilog.warn(DOMAIN, TAG, '%{public}s', '[GOD] garden grow clip missing: MANUAL fallback');
        return;
      }
      grow.onFinished(() => {
        this.handleClipFinished();
      });
      hilog.info(DOMAIN, TAG, '[GOD] garden grow clip duration=%{public}dms',
        Math.round(grow.duration * 1000));
    } catch (err) {
      this.growAnim = null;
      hilog.warn(DOMAIN, TAG, '[GOD] garden animations unavailable: %{public}s',
        (err as Error).message);
    }
  }

  private disableAnimations(scene: Scene): void {
    try {
      const animations: Animation[] = scene.animations;
      for (let i = 0; i < animations.length; i++) {
        animations[i].enabled = false;
      }
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden disable animations failed: %{public}s',
        (err as Error).message);
    }
  }

  private buildTemplate(scene: Scene, source: Node, name: string): Node | null {
    const parent: Node | null = this.gardenRoot;
    if (parent === null) {
      return null;
    }
    try {
      const cloned: Node | null = scene.cloneNode(source, parent, name);
      if (cloned !== null) {
        this.prepareTemplate(cloned);
        return cloned;
      }
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden cloneNode template failed: %{public}s',
        (err as Error).message);
    }
    try {
      const imported: Node = scene.importNode(name, source, parent);
      this.prepareTemplate(imported);
      return imported;
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden importNode template failed: %{public}s',
        (err as Error).message);
      return null;
    }
  }

  private prepareTemplate(node: Node): void {
    node.visible = false;
    node.scale = { x: 1, y: 1, z: 1 };
    node.rotation = identityQuat();
    node.position = pos(0, 0, 0);
    applyGrownPose(node);
  }

  /**
   * 把带 clip 的原始花挂到空 anchor 下：clip 写的是花根局部位移，世界坐标由 anchor 承载。
   * 失败时把花复位到原父节点，调用方退回“直接写 growNode.position”的兼容路径。
   */
  private attachGrowToAnchor(scene: Scene, source: Node, anchor: Node): boolean {
    const oldParent: Node | null = source.parent;
    try {
      if (oldParent !== null) {
        oldParent.children.remove(source);
      }
      anchor.children.append(source);
      source.position = pos(0, 0, 0);
      if (source.parent === anchor) {
        return true;
      }
      hilog.warn(DOMAIN, TAG, '[GOD] garden grow anchor parent mismatch, fallback');
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden grow reparent failed: %{public}s',
        (err as Error).message);
    }
    try {
      if (source.parent !== null) {
        source.parent.children.remove(source);
      }
      const restoreParent: Node | null = oldParent !== null ? oldParent : this.gardenRoot;
      if (restoreParent !== null) {
        restoreParent.children.append(source);
      } else {
        const sceneRoot: Node | null = scene.root;
        if (sceneRoot !== null) {
          sceneRoot.children.append(source);
        }
      }
      source.visible = false;
    } catch (rollbackErr) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden grow reparent rollback failed: %{public}s',
        (rollbackErr as Error).message);
    }
    return false;
  }

  private templateKeyOf(visual: FlowerVisual): string {
    if (visual.glbKey.length > 0) {
      return visual.glbKey;
    }
    if (visual.lodKeys.length > 0 && visual.lodKeys[0].length > 0) {
      return visual.lodKeys[0];
    }
    return LodManager.assetForLod(0).file;
  }

  private isBakedKey(key: string): boolean {
    return key.indexOf('withered') >= 0;
  }

  private visualLodPath(visual: FlowerVisual, lod: number): string {
    if (lod >= 0 && lod < visual.lodKeys.length && visual.lodKeys[lod].length > 0) {
      return visual.lodKeys[lod];
    }
    return LodManager.assetForLod(lod).file;
  }

  private templateSetFor(key: string): Array<Node | null> {
    let set: Array<Node | null> | undefined = this.templateSets.get(key);
    if (set === undefined) {
      set = [null, null, null];
      this.templateSets.set(key, set);
    }
    return set;
  }

  private hasAllTemplates(key: string): boolean {
    const set: Array<Node | null> | undefined = this.templateSets.get(key);
    if (set === undefined) {
      return false;
    }
    for (let lod = 0; lod < set.length; lod++) {
      if (set[lod] === null) {
        return false;
      }
    }
    return true;
  }

  private templateNodeAt(key: string, lod: number): Node | null {
    const set: Array<Node | null> | undefined = this.templateSets.get(key);
    if (set === undefined || lod < 0 || lod >= set.length) {
      return null;
    }
    return set[lod];
  }

  private async preloadVisualTemplates(flowers: GardenFlowerInput[]): Promise<void> {
    const scene: Scene | null = this.sceneValue;
    if (scene === null) {
      return;
    }
    const seen: Set<string> = new Set<string>();
    for (let i = 0; i < flowers.length; i++) {
      const visual: FlowerVisual = flowers[i].visual;
      const key: string = this.templateKeyOf(visual);
      if (seen.has(key)) {
        continue;
      }
      seen.add(key);
      await this.ensureVisualTemplates(scene, visual);
      if (this.disposed) {
        return;
      }
    }
  }

  private async ensureVisualTemplates(scene: Scene, visual: FlowerVisual): Promise<void> {
    const key: string = this.templateKeyOf(visual);
    if (this.isBakedKey(key)) {
      this.bakedKeys.add(key);
    }
    if (this.hasAllTemplates(key)) {
      return;
    }
    const lod0Path: string = this.visualLodPath(visual, 0);
    for (let lod = 0; lod < 3; lod++) {
      if (this.disposed) {
        return;
      }
      const set: Array<Node | null> = this.templateSetFor(key);
      if (set[lod] !== null) {
        continue;
      }
      // 90 色 colorway 没有单独 LOD：同一文件只加载一次，其余档位复用同一模板。
      if (lod > 0 && set[0] !== null && this.visualLodPath(visual, lod) === lod0Path) {
        set[lod] = set[0];
        continue;
      }
      await this.ensureVisualTemplate(scene, key, visual, lod, set);
    }
  }

  private async ensureVisualTemplate(scene: Scene, key: string, visual: FlowerVisual,
    lod: number, set: Array<Node | null>): Promise<void> {
    const primary: string = this.visualLodPath(visual, lod);
    const fallback: string = LodManager.assetForLod(lod).file;
    let sourceScene: Scene | null = null;
    try {
      sourceScene = await Scene.load(await this.copyAsset(primary));
    } catch (err) {
      hilog.warn(DOMAIN, TAG,
        '[GOD] garden template primary failed variant=%{public}s lod=%{public}d: %{public}s',
        key, lod, (err as Error).message);
      if (primary === fallback || this.isBakedKey(key)) {
        if (this.isBakedKey(key)) {
          hilog.error(DOMAIN, TAG,
            '[GOD] garden visual fallback garden-visual-fallback variant=%{public}s lod=%{public}d',
            key, lod);
        }
        return;
      }
      try {
        sourceScene = await Scene.load(await this.copyAsset(fallback));
        hilog.info(DOMAIN, TAG,
          '[GOD] garden template fallback variant=%{public}s lod=%{public}d file=%{public}s',
          key, lod, fallback);
      } catch (fallbackErr) {
        hilog.warn(DOMAIN, TAG,
          '[GOD] garden template fallback failed variant=%{public}s lod=%{public}d: %{public}s',
          key, lod, (fallbackErr as Error).message);
        return;
      }
    }
    if (sourceScene === null) {
      return;
    }
    if (this.disposed) {
      sourceScene.destroy();
      return;
    }
    try {
      const flower: Node | null = this.findFlowerNode(sourceScene);
      if (flower === null) {
        sourceScene.destroy();
        hilog.warn(DOMAIN, TAG,
          '[GOD] garden template flower missing variant=%{public}s lod=%{public}d', key, lod);
        return;
      }
      if (!this.isBakedKey(key)) {
        applyGrownPose(flower);
      }
      if (set[lod] !== null) {
        sourceScene.destroy();
        return;
      }
      const name: string = `template_${this.templateSeq}_lod${lod}`;
      this.templateSeq += 1;
      const imported: Node = scene.importNode(name, flower, this.gardenRoot);
      imported.visible = false;
      imported.position = pos(0, 0, 0);
      set[lod] = imported;
      this.templateScenes.push(sourceScene);
      hilog.info(DOMAIN, TAG,
        '[GOD] garden template ready variant=%{public}s lod=%{public}d tris=%{public}d',
        key, lod, FLOWER_TRIS[lod]);
    } catch (err) {
      try {
        sourceScene.destroy();
      } catch (destroyErr) {
        hilog.warn(DOMAIN, TAG, '[GOD] garden template scene destroy failed: %{public}s',
          (destroyErr as Error).message);
      }
      hilog.warn(DOMAIN, TAG,
        '[GOD] garden template failed variant=%{public}s lod=%{public}d: %{public}s',
        key, lod, (err as Error).message);
    }
  }

  private templateCountFor(key: string): number {
    const set: Array<Node | null> | undefined = this.templateSets.get(key);
    if (set === undefined) {
      return 0;
    }
    let count: number = 0;
    for (let lod = 0; lod < set.length; lod++) {
      if (set[lod] !== null) {
        count += 1;
      }
    }
    return count;
  }

  private requestVisualTemplates(visual: FlowerVisual): void {
    const key: string = this.templateKeyOf(visual);
    const scene: Scene | null = this.sceneValue;
    if (scene === null || this.templateRetryKeys.has(key)) {
      return;
    }
    this.templateRetryKeys.add(key);
    const before: number = this.templateCountFor(key);
    this.ensureVisualTemplates(scene, visual).then(() => {
      this.templateRetryKeys.delete(key);
      if (this.disposed) {
        return;
      }
      if (this.templateCountFor(key) > before) {
        this.rebuildSlots();
      }
    }).catch((err: Error) => {
      this.templateRetryKeys.delete(key);
      hilog.warn(DOMAIN, TAG, '[GOD] garden template retry failed variant=%{public}s: %{public}s',
        key, err.message);
    });
  }

  private applyGlowVisibility(root: Node, show: boolean): void {
    const stack: Node[] = [root];
    let guard: number = 0;
    while (stack.length > 0 && guard < 4096) {
      guard += 1;
      const node: Node = stack.pop() as Node;
      if (node.name === 'glow') {
        try {
          node.visible = show;
        } catch (err) {
          if (!this.glowFailureLogged) {
            this.glowFailureLogged = true;
            hilog.warn(DOMAIN, TAG, '[GOD] garden glow toggle failed: %{public}s',
              (err as Error).message);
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
  }

  private templateLodFor(key: string, desired: number): number {
    const set: Array<Node | null> | undefined = this.templateSets.get(key);
    if (set === undefined) {
      return -1;
    }
    if (desired >= 0 && desired < set.length && set[desired] !== null) {
      return desired;
    }
    for (let lod = desired - 1; lod >= 0; lod--) {
      if (set[lod] !== null) {
        return lod;
      }
    }
    for (let lod = desired + 1; lod < set.length; lod++) {
      if (set[lod] !== null) {
        return lod;
      }
    }
    return -1;
  }

  // ---------------------------------------------------------------- 配置 / 数据

  configure(options: GardenOptions): void {
    if (this.disposed) {
      return;
    }
    this.cancelCameraTween();
    try {
      if (!this.setLayout(options.endDayKey, options.windowDays)) {
        return;
      }
      this.visibleRadius = Number.isFinite(options.visibleChunkRadius) ?
        Math.max(0, Math.floor(options.visibleChunkRadius)) : 1;
      this.powerSave = options.powerSave;
      const configuredGrow: Node | null = this.growNode;
      if (configuredGrow !== null) {
        this.applyGlowVisibility(configuredGrow, GLOW_ENABLED && !this.powerSave);
      }
      if (!this.focusInitialized || this.userCamera === false ||
        this.cellFor(this.focusDayKey) === null) {
        this.focusLatestInternal();
      } else {
        this.focusX = clampValue(this.focusX, this.bounds.minX, this.bounds.maxX);
        this.focusZ = clampValue(this.focusZ, this.bounds.minZ, this.bounds.maxZ);
      }
      this.applyCamera();
      this.rebuildSlots();
      hilog.info(DOMAIN, TAG,
        '[GOD] garden configure end=%{public}s days=%{public}d radius=%{public}d powerSave=%{public}s',
        this.endDayKey, this.windowDays, this.visibleRadius, `${this.powerSave}`);
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] garden configure failed garden-layout-invalid: %{public}s',
        (err as Error).message);
    }
  }

  setQuality(powerSave: boolean): void {
    if (this.disposed || this.powerSave === powerSave) {
      return;
    }
    this.powerSave = powerSave;
    const grow: Node | null = this.growNode;
    if (grow !== null) {
      this.applyGlowVisibility(grow, GLOW_ENABLED && !powerSave);
    }
    const camera: Camera | null = this.cameraValue;
    if (camera !== null) {
      this.applyPostProcess(camera);
      const scene: Scene | null = this.sceneValue;
      if (scene !== null) {
        try {
          scene.renderFrame({ alwaysRender: true });
        } catch (err) {
          hilog.warn(DOMAIN, TAG, '[GOD] garden quality render failed: %{public}s',
            (err as Error).message);
        }
      }
    }
    this.rebuildSlots();
    hilog.info(DOMAIN, TAG, '[GOD] garden quality powerSave=%{public}s', `${powerSave}`);
  }

  async load(flowers: GardenFlowerInput[]): Promise<void> {
    if (this.disposed) {
      return;
    }
    this.cancelCameraTween();
    this.growPrepareDay = '';
    try {
      this.inputByDay.clear();
      this.stageByDay.clear();
      this.poseT.clear();
      for (let i = 0; i < flowers.length; i++) {
        const flower: GardenFlowerInput = flowers[i];
        this.inputByDay.set(flower.dayKey, flower);
        this.stageByDay.set(flower.dayKey, flower.stage);
        this.poseT.set(flower.dayKey, this.poseForInput(flower));
      }
      if (this.layout === null) {
        hilog.error(DOMAIN, TAG, '%{public}s', '[GOD] garden load failed garden-layout-invalid: configure required');
        return;
      }
      await this.ready;
      if (this.disposed) {
        return;
      }
      if (this.sceneValue === null) {
        hilog.error(DOMAIN, TAG, '%{public}s', '[GOD] garden load failed garden-load-failed');
        return;
      }
      await this.preloadVisualTemplates(flowers);
      if (this.disposed) {
        return;
      }
      if (!this.focusInitialized || this.userCamera === false) {
        this.focusLatestInternal();
      }
      this.applyCamera();
      this.rebuildSlots();
      hilog.info(DOMAIN, TAG, '[GOD] garden load flowers=%{public}d visible=%{public}d chunks=%{public}d',
        flowers.length, this.visibleFlowerCount(), this.visibleChunkCount);
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] garden load failed: %{public}s', (err as Error).message);
    }
  }

  setVisibleChunkRadius(radius: number): void {
    if (this.disposed) {
      return;
    }
    const next: number = Number.isFinite(radius) ? Math.max(0, Math.floor(radius)) : 1;
    if (next === this.visibleRadius) {
      return;
    }
    this.visibleRadius = next;
    this.rebuildSlots();
  }

  forceLod(level: number): void {
    if (this.disposed) {
      return;
    }
    if (level !== -1 && level !== 0 && level !== 1 && level !== 2) {
      return;
    }
    this.forcedLod = level;
    hilog.info(DOMAIN, TAG, '[GOD] garden forceLod level=%{public}d', level);
    this.rebuildSlots();
  }

  private setLayout(endDayKey: string, windowDays: number): boolean {
    try {
      const layout: GardenLayout = buildMonthlyLayout(endDayKey);
      this.layout = layout;
      this.endDayKey = endDayKey;
      this.windowDays = windowDays;
      this.recomputeBounds();
      return true;
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] garden layout invalid garden-layout-invalid: %{public}s',
        (err as Error).message);
      return false;
    }
  }

  private recomputeBounds(): void {
    const layout: GardenLayout | null = this.layout;
    if (layout === null || layout.cells.length === 0) {
      this.bounds = {
        minX: -2,
        maxX: 2,
        minZ: -2,
        maxZ: 2,
        minDistance: MIN_CAMERA_DISTANCE,
        maxDistance: MAX_CAMERA_DISTANCE
      };
      return;
    }
    let minX: number = layout.cells[0].x;
    let maxX: number = layout.cells[0].x;
    let minZ: number = layout.cells[0].z;
    let maxZ: number = layout.cells[0].z;
    for (let i = 1; i < layout.cells.length; i++) {
      const cell: GardenCell = layout.cells[i];
      minX = Math.min(minX, cell.x);
      maxX = Math.max(maxX, cell.x);
      minZ = Math.min(minZ, cell.z);
      maxZ = Math.max(maxZ, cell.z);
    }
    this.bounds = {
      minX: minX - BOUNDS_MARGIN_X,
      maxX: maxX + BOUNDS_MARGIN_X,
      minZ: minZ - BOUNDS_MARGIN_Z,
      maxZ: maxZ + BOUNDS_MARGIN_Z,
      minDistance: MIN_CAMERA_DISTANCE,
      maxDistance: MAX_CAMERA_DISTANCE
    };
  }

  private poseForInput(input: GardenFlowerInput): number {
    if (input.status === 'withered') {
      return 1;
    }
    if (input.status === 'growing') {
      return ProbeMath.clamp01(input.stage / 4);
    }
    return 1;
  }

  // ---------------------------------------------------------------- 槽位 / LOD

  private rebuildSlots(): void {
    try {
      const scene: Scene | null = this.sceneValue;
      const layout: GardenLayout | null = this.layout;
      const root: Node | null = this.gardenRoot;
      if (scene === null || layout === null || root === null) {
        return;
      }
      this.ensureSlotCapacity();
      this.targetChunkValue = this.resolveTargetChunk();
      this.visibleChunks = visibleChunkIndices(layout.chunkLabels.length,
        this.targetChunkValue, this.visibleRadius);
      this.visibleChunkCount = this.visibleChunks.length;
      this.rebuildEnv();
      if (this.inputByDay.size === 0) {
        this.clearSlots();
        this.visibleChunkCount = 0;
        this.logRebuild();
        return;
      }
      const candidates: SlotCandidate[] = this.collectCandidates(layout);
      const cap: number = Math.min(this.slotCapValue, candidates.length);
      const assigned: Array<SlotCandidate | null> = this.planAssignment(candidates, cap);
      for (let i = 0; i < this.slotCapValue; i++) {
        const slot: GardenSlot = this.slots[i];
        if (i >= cap) {
          this.releaseSlot(slot, true);
          continue;
        }
        const candidate: SlotCandidate | null = assigned[i];
        if (candidate === null) {
          this.releaseSlot(slot, true);
          continue;
        }
        try {
          this.assignSlot(slot, candidate, root);
        } catch (err) {
          hilog.warn(DOMAIN, TAG, '[GOD] garden slot assign failed index=%{public}d: %{public}s',
            i, (err as Error).message);
          this.releaseSlot(slot, true);
        }
      }
      for (let i = this.slotCapValue; i < this.slots.length; i++) {
        this.releaseSlot(this.slots[i], true);
      }
      this.logRebuild();
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] garden rebuild failed: %{public}s', (err as Error).message);
    }
  }

  private logRebuild(): void {
    const stats: GardenStatsV2 = this.stats();
    const lodText: string = this.forcedLod >= 0 ?
      `${this.forcedLod}` : `auto(${stats.lodLevel})`;
    hilog.info(DOMAIN, TAG,
      '[GOD] garden rebuild lod=%{public}s slots=%{public}d nodes=%{public}d tris=%{public}d',
      lodText, stats.visibleFlowers, stats.nodes, stats.triangles);
  }

  private ensureSlotCapacity(): void {
    while (this.slots.length < this.slotCapValue) {
      const slot: GardenSlot = {
        index: this.slots.length,
        dayKey: '',
        node: null,
        nodeLod: -1,
        lod: 0,
        world: pos(0, 0, 0),
        chunkIndex: 0,
        templateKey: '',
        bakedPose: false
      };
      this.slots.push(slot);
    }
  }

  /** 目标块跟随相机焦点最近的花位（pan 改变焦点、focusDay 改变焦点都走这里）。 */
  private resolveTargetChunk(): number {
    const layout: GardenLayout | null = this.layout;
    if (layout === null || layout.cells.length === 0) {
      return 0;
    }
    let best: GardenCell = layout.cells[0];
    let bestDistance: number = Number.POSITIVE_INFINITY;
    for (let i = 0; i < layout.cells.length; i++) {
      const cell: GardenCell = layout.cells[i];
      const dx: number = cell.x - this.focusX;
      const dz: number = cell.z - this.focusZ;
      const distance: number = dx * dx + dz * dz;
      if (distance < bestDistance) {
        bestDistance = distance;
        best = cell;
      }
    }
    return best.chunkIndex;
  }

  private collectCandidates(layout: GardenLayout): SlotCandidate[] {
    const eye: Position3 = this.referenceEye();
    const out: SlotCandidate[] = [];
    for (let i = 0; i < layout.cells.length; i++) {
      const cell: GardenCell = layout.cells[i];
      if (this.visibleChunks.indexOf(cell.chunkIndex) < 0) {
        continue;
      }
      const input: GardenFlowerInput | undefined = this.inputByDay.get(cell.dayKey);
      if (input === undefined) {
        continue;
      }
      const world: Position3 = pos(cell.x, MONTHLY_SOIL_TOP_Y, cell.z);
      const candidate: SlotCandidate = {
        input: input,
        cell: cell,
        world: world,
        distance: this.distanceTo(eye, world)
      };
      out.push(candidate);
    }
    out.sort((a: SlotCandidate, b: SlotCandidate): number => {
      if (a.distance !== b.distance) {
        return a.distance - b.distance;
      }
      return a.input.dayKey < b.input.dayKey ? -1 : 1;
    });
    return out;
  }

  private planAssignment(candidates: SlotCandidate[], cap: number): Array<SlotCandidate | null> {
    const assigned: Array<SlotCandidate | null> = [];
    for (let i = 0; i < cap; i++) {
      assigned.push(null);
    }
    const existing: Map<string, number> = new Map<string, number>();
    for (let i = 0; i < this.slots.length && i < cap; i++) {
      const slot: FlowerSlot = this.slots[i];
      if (slot.node !== null && slot.dayKey.length > 0) {
        existing.set(slot.dayKey, slot.index);
      }
    }
    const pending: SlotCandidate[] = [];
    for (let i = 0; i < candidates.length; i++) {
      const candidate: SlotCandidate = candidates[i];
      const previousIndex: number | undefined = existing.get(candidate.input.dayKey);
      if (previousIndex !== undefined && previousIndex < cap && assigned[previousIndex] === null) {
        assigned[previousIndex] = candidate;
      } else {
        pending.push(candidate);
      }
    }
    let cursor: number = 0;
    for (let i = 0; i < pending.length && cursor < cap; i++) {
      while (cursor < cap && assigned[cursor] !== null) {
        cursor += 1;
      }
      if (cursor >= cap) {
        break;
      }
      assigned[cursor] = pending[i];
    }
    return assigned;
  }

  private assignSlot(slot: GardenSlot, candidate: SlotCandidate, root: Node): void {
    const key: string = this.templateKeyOf(candidate.input.visual);
    if (this.forcedLod >= 0 && this.templateNodeAt(key, this.forcedLod) === null) {
      this.requestVisualTemplates(candidate.input.visual);
    }
    const autoLod: number = LodManager.resolveWithHysteresis(
      slot.dayKey === candidate.input.dayKey ? slot.lod : 0, candidate.distance);
    const cappedLod: number = autoLod > MONTHLY_LOD_CAP ? MONTHLY_LOD_CAP : autoLod;
    const desired: number = this.forcedLod >= 0 ? this.forcedLod : cappedLod;
    const shifted: number = this.powerSave ? Math.min(2, desired + 1) : desired;
    const actualLod: number = this.templateLodFor(key, shifted);
    if (actualLod < 0) {
      this.requestVisualTemplates(candidate.input.visual);
      this.releaseSlot(slot, true);
      return;
    }
    const template: Node | null = this.templateNodeAt(key, actualLod);
    if (template === null) {
      this.requestVisualTemplates(candidate.input.visual);
      this.releaseSlot(slot, true);
      return;
    }
    const baked: boolean = this.bakedKeys.has(key) || this.isBakedKey(key);
    const previousKey: string = slot.templateKey;
    const previousLod: number = slot.nodeLod;
    slot.dayKey = candidate.input.dayKey;
    slot.world = candidate.world;
    slot.lod = shifted;
    slot.chunkIndex = candidate.cell.chunkIndex;
    slot.templateKey = key;
    slot.bakedPose = baked;
    const storedPose: number | undefined = this.poseT.get(candidate.input.dayKey);
    const t: number = storedPose === undefined ? 1 : storedPose;
    const hiddenForGrow: boolean = (this.growNodeActive && this.growDay === slot.dayKey) ||
      this.growPrepareDay === candidate.input.dayKey;
    if (slot.node !== null && previousLod === actualLod && previousKey === key) {
      slot.node.name = `f_${slot.dayKey}`;
      slot.node.position = candidate.world;
      slot.node.visible = !hiddenForGrow;
      if (!baked) {
        try {
          applyPose(slot.node, t);
        } catch (err) {
          hilog.warn(DOMAIN, TAG, '[GOD] garden slot pose failed: %{public}s',
            (err as Error).message);
        }
      }
      this.applyGlowVisibility(slot.node, GLOW_ENABLED && !this.powerSave);
      return;
    }
    const clone: Node | null = this.cloneSlotNode(template, root, `f_${slot.dayKey}`, candidate.world);
    if (clone === null) {
      this.releaseSlot(slot, true);
      return;
    }
    const previous: Node | null = slot.node;
    slot.node = clone;
    slot.nodeLod = actualLod;
    clone.visible = !hiddenForGrow;
    if (!baked) {
      try {
        applyPose(clone, t);
      } catch (err) {
        hilog.warn(DOMAIN, TAG, '[GOD] garden slot pose failed: %{public}s',
          (err as Error).message);
      }
    }
    this.applyGlowVisibility(clone, GLOW_ENABLED && !this.powerSave);
    if (previous !== null) {
      this.destroyNode(previous);
    }
  }

  private cloneSlotNode(template: Node, parent: Node, name: string, world: Position3): Node | null {
    const scene: Scene | null = this.sceneValue;
    if (scene === null) {
      return null;
    }
    try {
      const cloned: Node | null = scene.cloneNode(template, parent, name);
      if (cloned !== null) {
        this.prepareSlotRoot(cloned, world);
        return cloned;
      }
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden cloneNode slot failed: %{public}s',
        (err as Error).message);
    }
    try {
      const imported: Node = scene.importNode(name, template, parent);
      this.prepareSlotRoot(imported, world);
      return imported;
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden importNode slot failed: %{public}s',
        (err as Error).message);
      return null;
    }
  }

  private prepareSlotRoot(node: Node, world: Position3): void {
    node.visible = true;
    node.scale = { x: 1, y: 1, z: 1 };
    node.rotation = identityQuat();
    node.position = world;
  }

  private releaseSlot(slot: GardenSlot, destroy: boolean): void {
    const node: Node | null = slot.node;
    slot.node = null;
    slot.dayKey = '';
    slot.nodeLod = -1;
    slot.templateKey = '';
    slot.bakedPose = false;
    if (node === null) {
      return;
    }
    if (destroy) {
      this.destroyNode(node);
      return;
    }
    this.detachNode(node);
  }

  /** 先从父节点摘除并隐藏，保证即使 destroy 无效也不会留下可统计/可渲染的旧克隆。 */
  private detachNode(node: Node): void {
    this.hideNode(node);
    this.detachFromParent(node);
  }

  private hideNode(node: Node): void {
    try {
      node.visible = false;
    } catch (err) {
      if (!this.detachFailureLogged) {
        this.detachFailureLogged = true;
        hilog.warn(DOMAIN, TAG, '[GOD] garden detach hide failed: %{public}s',
          (err as Error).message);
      }
    }
  }

  private detachFromParent(node: Node): void {
    try {
      const parent: Node | null = node.parent;
      if (parent === null) {
        return;
      }
      parent.children.remove(node);
    } catch (err) {
      if (!this.detachFailureLogged) {
        this.detachFailureLogged = true;
        hilog.warn(DOMAIN, TAG, '[GOD] garden detach remove failed: %{public}s',
          (err as Error).message);
      }
    }
  }

  private destroyNode(node: Node): void {
    this.hideNode(node);
    this.detachFromParent(node);
    if (!this.nodeDestroySupported) {
      return;
    }
    try {
      node.destroy();
    } catch (err) {
      this.nodeDestroySupported = false;
      if (!this.destroyFailureLogged) {
        this.destroyFailureLogged = true;
        hilog.warn(DOMAIN, TAG,
          '[GOD] garden destroy failed, detach-only mode: %{public}s',
          (err as Error).message);
      }
    }
  }

  private clearSlots(): void {
    for (let i = 0; i < this.slots.length; i++) {
      this.releaseSlot(this.slots[i], true);
    }
  }

  private slotNodeFor(dayKey: string): Node | null {
    for (let i = 0; i < this.slots.length; i++) {
      const slot: FlowerSlot = this.slots[i];
      if (slot.dayKey === dayKey && slot.node !== null) {
        return slot.node;
      }
    }
    return null;
  }

  private slotForDay(dayKey: string): GardenSlot | null {
    for (let i = 0; i < this.slots.length; i++) {
      const slot: GardenSlot = this.slots[i];
      if (slot.dayKey === dayKey) {
        return slot;
      }
    }
    return null;
  }

  private cellFor(dayKey: string): GardenCell | null {
    const layout: GardenLayout | null = this.layout;
    if (layout === null) {
      return null;
    }
    for (let i = 0; i < layout.cells.length; i++) {
      if (layout.cells[i].dayKey === dayKey) {
        return layout.cells[i];
      }
    }
    return null;
  }

  private worldForDay(dayKey: string): Position3 | null {
    const slot: FlowerSlot | null = this.slotForDay(dayKey);
    if (slot !== null) {
      return slot.world;
    }
    const cell: GardenCell | null = this.cellFor(dayKey);
    if (cell === null) {
      return null;
    }
    return pos(cell.x, MONTHLY_SOIL_TOP_Y, cell.z);
  }

  private growWorldPosition(): Position3 | null {
    const anchor: Node | null = this.growAnchor;
    if ((this.activeGrowAnchored || this.growAnchored) && anchor !== null) {
      return anchor.position;
    }
    const grow: Node | null = this.activeGrowNode !== null ? this.activeGrowNode : this.growNode;
    if (grow !== null) {
      return grow.position;
    }
    return null;
  }

  private positionText(value: Position3): string {
    return `${value.x.toFixed(2)},${value.y.toFixed(2)},${value.z.toFixed(2)}`;
  }

  private distanceTo(a: Position3, b: Position3): number {
    const dx: number = b.x - a.x;
    const dy: number = b.y - a.y;
    const dz: number = b.z - a.z;
    return Math.sqrt(dx * dx + dy * dy + dz * dz);
  }

  private visibleFlowerCount(): number {
    let count: number = 0;
    for (let i = 0; i < this.slots.length; i++) {
      const slot: FlowerSlot = this.slots[i];
      if (slot.node !== null && slot.dayKey.length > 0 && slot.node.visible) {
        count += 1;
      }
    }
    return count;
  }

  // ---------------------------------------------------------------- 相机

  private applyInitialView(): void {
    if (this.layout === null) {
      return;
    }
    if (!this.focusInitialized) {
      this.focusCenterInternal();
    }
    this.applyCamera();
    this.rebuildSlots();
  }

  focusDay(dayKey: string): void {
    if (this.disposed) {
      return;
    }
    this.cancelCameraTween();
    this.userCamera = true;
    if (!this.focusDayInternal(dayKey)) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden focus skipped day=%{public}s', dayKey);
      return;
    }
    this.rebuildSlots();
  }

  /**
   * 种花特写：先聚焦该日槽位，再把视高距离从当前值平滑推到 CLOSEUP_DISTANCE。
   * 有限步进（40ms/步），不使用 displaySync；手势/新聚焦/configure/dispose 取消。
   */
  focusDayCloseup(dayKey: string, durationMs: number): Promise<void> {
    if (this.disposed) {
      return Promise.resolve();
    }
    const cell: GardenCell | null = this.cellFor(dayKey);
    if (cell === null) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden closeup skipped day=%{public}s', dayKey);
      return Promise.resolve();
    }
    this.cancelCameraTween();
    this.userCamera = true;
    this.focusDayKey = dayKey;
    this.focusInitialized = true;
    const targetX: number = clampValue(cell.x, this.bounds.minX, this.bounds.maxX);
    const targetZ: number = clampValue(cell.z, this.bounds.minZ, this.bounds.maxZ);
    const targetDistance: number = clampValue(CLOSEUP_DISTANCE,
      this.bounds.minDistance, this.bounds.maxDistance);
    const targetLookY: number = CLOSEUP_LOOK_Y;
    const fromX: number = this.focusX;
    const fromZ: number = this.focusZ;
    const fromDistance: number = this.distance;
    const fromLookY: number = this.lookY;
    const duration: number = Number.isFinite(durationMs) ? Math.max(0, durationMs) : 0;
    const steps: number = cameraTweenStepCount(duration);
    if (steps === 0 ||
      (Math.abs(targetX - fromX) < 0.001 && Math.abs(targetZ - fromZ) < 0.001 &&
        Math.abs(targetDistance - fromDistance) < 0.001 &&
        Math.abs(targetLookY - fromLookY) < 0.001)) {
      this.focusX = targetX;
      this.focusZ = targetZ;
      this.distance = targetDistance;
      this.lookY = targetLookY;
      this.applyCamera();
      this.rebuildSlots();
      return Promise.resolve();
    }
    this.cameraTweenGeneration += 1;
    const generation: number = this.cameraTweenGeneration;
    const startMs: number = Date.now();
    hilog.info(DOMAIN, TAG,
      '[GOD] garden closeup start day=%{public}s from=%{public}s/%{public}s/%{public}s to=%{public}s/%{public}s/%{public}s steps=%{public}d',
      dayKey, this.positionText(pos(fromX, fromLookY, fromZ)), fromDistance.toFixed(2),
      fromLookY.toFixed(2), this.positionText(pos(targetX, targetLookY, targetZ)),
      targetDistance.toFixed(2), targetLookY.toFixed(2), steps);
    return new Promise<void>((resolve: (value: void) => void): void => {
      this.cameraTweenResolve = resolve;
      const step = (): void => {
        if (this.disposed || generation !== this.cameraTweenGeneration) {
          return;
        }
        const progress: number = Math.min(1, (Date.now() - startMs) / duration);
        const eased: number = easeInOutCubic(progress);
        this.focusX = fromX + (targetX - fromX) * eased;
        this.focusZ = fromZ + (targetZ - fromZ) * eased;
        this.distance = fromDistance + (targetDistance - fromDistance) * eased;
        this.lookY = fromLookY + (targetLookY - fromLookY) * eased;
        this.applyCamera();
        if (progress >= 1) {
          this.focusX = targetX;
          this.focusZ = targetZ;
          this.distance = targetDistance;
          this.lookY = targetLookY;
          this.applyCamera();
          this.rebuildSlots();
          this.finishCameraTween(generation);
          return;
        }
        this.cameraTweenTimer = setTimeout(step, CAMERA_TWEEN_STEP_MS);
      };
      this.cameraTweenTimer = setTimeout(step, CAMERA_TWEEN_STEP_MS);
    });
  }

  /** 正常结束当前过渡：清定时器并 resolve 等待方。 */
  private finishCameraTween(generation: number): void {
    if (generation !== this.cameraTweenGeneration) {
      return;
    }
    if (this.cameraTweenTimer !== -1) {
      clearTimeout(this.cameraTweenTimer);
      this.cameraTweenTimer = -1;
    }
    const resolve: (() => void) | null = this.cameraTweenResolve;
    this.cameraTweenResolve = null;
    if (resolve !== null) {
      resolve();
    }
  }

  /** 取消过渡：停在当前机位；await 方立即返回，避免悬空 Promise。 */
  private cancelCameraTween(): void {
    if (this.cameraTweenTimer === -1 && this.cameraTweenResolve === null) {
      return;
    }
    this.cameraTweenGeneration += 1;
    if (this.cameraTweenTimer !== -1) {
      clearTimeout(this.cameraTweenTimer);
      this.cameraTweenTimer = -1;
    }
    const resolve: (() => void) | null = this.cameraTweenResolve;
    this.cameraTweenResolve = null;
    if (resolve !== null) {
      resolve();
    }
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] garden closeup cancelled');
  }

  /** 月度花园主视图：镜头对准种植网格中心，而非最新一朵花。 */
  focusCenter(): void {
    if (this.disposed) {
      return;
    }
    this.cancelCameraTween();
    this.userCamera = true;
    this.focusCenterInternal();
    this.applyCamera();
    this.rebuildSlots();
  }

  private focusCenterInternal(): void {
    this.focusX = clampValue(MONTHLY_CENTER_X, this.bounds.minX, this.bounds.maxX);
    this.focusZ = clampValue(MONTHLY_CENTER_Z, this.bounds.minZ, this.bounds.maxZ);
    this.lookY = BASE_LOOK_Y;
    this.focusInitialized = true;
    this.focusDayKey = this.cellFor(this.endDayKey) !== null ? this.endDayKey : '';
  }

  focusLatest(): void {
    if (this.disposed) {
      return;
    }
    this.cancelCameraTween();
    this.userCamera = true;
    if (!this.focusLatestInternal()) {
      return;
    }
    this.rebuildSlots();
  }

  private focusLatestInternal(): boolean {
    if (this.layout === null) {
      return false;
    }
    let latest: string = '';
    this.inputByDay.forEach((value: GardenFlowerInput, key: string) => {
      if (key > latest && this.cellFor(key) !== null) {
        latest = key;
      }
    });
    if (latest.length === 0) {
      latest = this.endDayKey;
    }
    if (this.focusDayInternal(latest)) {
      return true;
    }
    return this.focusDayInternal(this.endDayKey);
  }

  private focusDayInternal(dayKey: string): boolean {
    const cell: GardenCell | null = this.cellFor(dayKey);
    if (cell === null) {
      return false;
    }
    this.focusDayKey = dayKey;
    this.focusX = cell.x;
    this.focusZ = cell.z;
    this.lookY = BASE_LOOK_Y;
    this.focusInitialized = true;
    this.applyCamera();
    return true;
  }

  private applyCamera(): void {
    const camera: Camera | null = this.cameraValue;
    if (camera === null) {
      return;
    }
    try {
      this.focusX = clampValue(this.focusX, this.bounds.minX, this.bounds.maxX);
      this.focusZ = clampValue(this.focusZ, this.bounds.minZ, this.bounds.maxZ);
      camera.fov = this.orthographicFov(this.distance);
      const eye: Position3 = pos(
        this.focusX + ISO_DIR_X * ORTHO_CAMERA_DISTANCE,
        this.lookY + ISO_DIR_Y * ORTHO_CAMERA_DISTANCE,
        this.focusZ + ISO_DIR_Z * ORTHO_CAMERA_DISTANCE
      );
      camera.position = eye;
      camera.rotation = ProbeMath.quatFromLookAt(eye, pos(this.focusX, this.lookY, this.focusZ));
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden camera write failed: %{public}s',
        (err as Error).message);
    }
  }

  /** 长焦远距近似的 fov：保持原透视相机的视高，距离越远 fov 越窄。 */
  private orthographicFov(distance: number): number {
    return GardenRenderStyle.orthographicFov(distance);
  }

  /** LOD/Label 的参考视点：保留原透视相机的距离语义与同一等距角度，不受远距近似影响。 */
  private referenceEye(): Position3 {
    return pos(
      this.focusX + ISO_DIR_X * this.distance,
      this.lookY + ISO_DIR_Y * this.distance,
      this.focusZ + ISO_DIR_Z * this.distance
    );
  }

  panBy(dxVp: number, dyVp: number): void {
    if (this.disposed || !Number.isFinite(dxVp) || !Number.isFinite(dyVp)) {
      return;
    }
    this.cancelCameraTween();
    this.userCamera = true;
    const before: number = this.resolveTargetChunk();
    const size: ViewportSize = this.viewportSize();
    const metersPerVp: number = (2 * this.distance * Math.tan(CAMERA_FOV * 0.5)) /
      Math.max(1, size.heightVp);
    // 等距相机有 45° 偏航，拖拽必须沿屏幕右/下在地面的投影，而不是世界 X/Z，否则方向会歪。
    let rightX: number = 1;
    let rightZ: number = 0;
    let downX: number = 0;
    let downZ: number = 1;
    const camera: Camera | null = this.cameraValue;
    if (camera !== null) {
      const camRight: Vec3 = ProbeMath.rotate(camera.rotation, vec(1, 0, 0));
      const camUp: Vec3 = ProbeMath.rotate(camera.rotation, vec(0, 1, 0));
      const rightLen: number = Math.sqrt(camRight.x * camRight.x + camRight.z * camRight.z);
      const upLen: number = Math.sqrt(camUp.x * camUp.x + camUp.z * camUp.z);
      if (rightLen > 0.001) {
        rightX = camRight.x / rightLen;
        rightZ = camRight.z / rightLen;
      }
      if (upLen > 0.001) {
        downX = -camUp.x / upLen;
        downZ = -camUp.z / upLen;
      }
    }
    this.focusX = clampValue(this.focusX - (dxVp * rightX + dyVp * downX) * metersPerVp,
      this.bounds.minX, this.bounds.maxX);
    this.focusZ = clampValue(this.focusZ - (dxVp * rightZ + dyVp * downZ) * metersPerVp,
      this.bounds.minZ, this.bounds.maxZ);
    this.applyCamera();
    if (this.resolveTargetChunk() !== before) {
      this.rebuildSlots();
    } else {
      this.scheduleLodRefresh();
    }
  }

  zoomBy(scale: number): void {
    if (this.disposed || !Number.isFinite(scale) || scale <= 0) {
      return;
    }
    this.cancelCameraTween();
    this.userCamera = true;
    const next: number = clampValue(this.distance / scale,
      this.bounds.minDistance, this.bounds.maxDistance);
    if (next === this.distance) {
      return;
    }
    this.distance = next;
    this.applyCamera();
    this.scheduleLodRefresh();
  }

  /** 手势结束后一次性重算 LOD/槽位，避免手势过程中反复重建节点。 */
  private scheduleLodRefresh(): void {
    if (this.lodRefreshTimer !== -1) {
      clearTimeout(this.lodRefreshTimer);
      this.lodRefreshTimer = -1;
    }
    this.lodRefreshTimer = setTimeout(() => {
      this.lodRefreshTimer = -1;
      if (this.disposed) {
        return;
      }
      this.rebuildSlots();
    }, 320);
  }

  camera(): GardenCamera {
    const camera: GardenCamera = {
      focusX: this.focusX,
      focusZ: this.focusZ,
      distance: this.distance
    };
    return camera;
  }

  cameraBounds(): CameraBounds {
    const bounds: CameraBounds = {
      minX: this.bounds.minX,
      maxX: this.bounds.maxX,
      minZ: this.bounds.minZ,
      maxZ: this.bounds.maxZ,
      minDistance: this.bounds.minDistance,
      maxDistance: this.bounds.maxDistance
    };
    return bounds;
  }

  // ---------------------------------------------------------------- 投影 / 命中

  private projectedAspect(): number {
    const camera: Camera | null = this.cameraValue;
    if (camera === null) {
      return FALLBACK_ASPECT;
    }
    try {
      const matrix: Mat4x4 = camera.getProjectionMatrix();
      const m00: number = matrix.x.x;
      const m11: number = matrix.y.y;
      if (Math.abs(m00) > 0.0001 && Math.abs(m11) > 0.0001) {
        const aspect: number = Math.abs(m11 / m00);
        if (Number.isFinite(aspect) && aspect > 0.1 && aspect < 5) {
          return aspect;
        }
      }
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden projection matrix unavailable: %{public}s',
        (err as Error).message);
    }
    return FALLBACK_ASPECT;
  }

  private viewportSize(): ViewportSize {
    if (this.viewportExplicit && this.viewportWidthVp > 1 && this.viewportHeightVp > 1) {
      const explicit: ViewportSize = {
        widthVp: this.viewportWidthVp,
        heightVp: this.viewportHeightVp
      };
      return explicit;
    }
    const aspect: number = this.projectedAspect();
    const estimated: ViewportSize = {
      widthVp: DEFAULT_VIEWPORT_HEIGHT_VP * aspect,
      heightVp: DEFAULT_VIEWPORT_HEIGHT_VP
    };
    return estimated;
  }

  labels(): DayLabel[] {
    try {
      return this.computeLabels();
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden labels failed: %{public}s', (err as Error).message);
      const empty: DayLabel[] = [];
      return empty;
    }
  }

  private computeLabels(): DayLabel[] {
    const out: DayLabel[] = [];
    const camera: Camera | null = this.cameraValue;
    if (this.disposed || camera === null || this.powerSave) {
      return out;
    }
    const size: ViewportSize = this.viewportSize();
    const aspect: number = size.widthVp / size.heightVp;
    const forward: Vec3 = ProbeMath.rotate(camera.rotation, vec(0, 0, -1));
    for (let i = 0; i < this.slots.length; i++) {
      const slot: FlowerSlot = this.slots[i];
      if (slot.node === null || slot.dayKey.length === 0 || !slot.node.visible) {
        continue;
      }
      const world: Vec3 = vec(slot.world.x, slot.world.y, slot.world.z);
      this.appendLabel(out, slot.dayKey, world, camera, size, forward, aspect);
    }
    const grow: Node | null = this.activeGrowNode !== null ? this.activeGrowNode : this.growNode;
    if (this.growNodeActive && this.growDay.length > 0 && grow !== null && grow.visible) {
      const p: Position3 | null = this.growWorldPosition();
      if (p !== null) {
        const growWorld: Vec3 = vec(p.x, p.y, p.z);
        this.appendLabel(out, this.growDay, growWorld, camera, size, forward, aspect);
      }
    }
    out.sort((a: DayLabel, b: DayLabel): number => a.depth - b.depth);
    if (out.length > LABEL_MAX) {
      out.splice(LABEL_MAX);
    }
    return out;
  }

  private appendLabel(out: DayLabel[], dayKey: string, world: Vec3, camera: Camera,
    size: ViewportSize, forward: Vec3, aspect: number): void {
    const referenceEye: Position3 = this.referenceEye();
    const depth: number = ProbeMath.dot(ProbeMath.sub(world, referenceEye), forward);
    if (depth <= 0 || depth > LABEL_MAX_DEPTH_M) {
      return;
    }
    const ndc: Vec2 | null =
      ScreenPick.projectPoint(camera.position, camera.rotation, camera.fov, aspect, world);
    if (ndc === null) {
      return;
    }
    const label: DayLabel = {
      dayKey: dayKey,
      xVp: (ndc.x * 0.5 + 0.5) * size.widthVp,
      yVp: (0.5 - ndc.y * 0.5) * size.heightVp,
      depth: depth
    };
    // 只有落在视口内（含少量边距）的花才返回 Label，避免“最近但离屏”的花挤占 12 个名额。
    if (label.xVp < -LABEL_SCREEN_MARGIN_VP || label.xVp > size.widthVp + LABEL_SCREEN_MARGIN_VP ||
      label.yVp < -LABEL_SCREEN_MARGIN_VP || label.yVp > size.heightVp + LABEL_SCREEN_MARGIN_VP) {
      return;
    }
    out.push(label);
  }

  hitTest(xVp: number, yVp: number): Garden3DHit | null {
    if (this.disposed || this.isInputBlocked() ||
      !Number.isFinite(xVp) || !Number.isFinite(yVp)) {
      return null;
    }
    const camera: Camera | null = this.cameraValue;
    if (camera === null) {
      return null;
    }
    const size: ViewportSize = this.viewportSize();
    const ndcX: number = (xVp / size.widthVp) * 2 - 1;
    const ndcY: number = 1 - (yVp / size.heightVp) * 2;
    let fallback: Garden3DHit | null = null;
    try {
      fallback = this.projectionPick(ndcX, ndcY, size);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden projection pick failed: %{public}s',
        (err as Error).message);
      fallback = null;
    }
    this.requestRaycast(ndcX, ndcY, fallback === null ? '' : fallback.dayKey);
    return fallback;
  }

  private projectionPick(ndcX: number, ndcY: number, size: ViewportSize): Garden3DHit | null {
    const camera: Camera | null = this.cameraValue;
    if (camera === null) {
      return null;
    }
    const aspect: number = size.widthVp / size.heightVp;
    const candidates: PickCandidate[] = [];
    const maxDelta: number = this.pickNdcRadius();
    for (let i = 0; i < this.slots.length; i++) {
      const slot: FlowerSlot = this.slots[i];
      if (slot.node !== null && slot.dayKey.length > 0 && slot.node.visible) {
        // 花株较高：沿茎/花头放多个锚点，放大后点击花头也能命中。
        for (let h = 0; h < PICK_ANCHOR_HEIGHTS_M.length; h++) {
          const candidate: PickCandidate = {
            dayKey: slot.dayKey,
            world: vec(slot.world.x, slot.world.y + PICK_ANCHOR_HEIGHTS_M[h], slot.world.z)
          };
          candidates.push(candidate);
        }
      }
    }
    const result: ScreenPickResult | null = ScreenPick.nearest(camera.position, camera.rotation,
      camera.fov, aspect, ndcX, ndcY, candidates, maxDelta);
    if (result === null) {
      // F1：没有花时也要能点到空槽；先让花优先，再单独命中土壤格。
      return this.emptySlotPick(camera, aspect, ndcX, ndcY, maxDelta);
    }
    const slot: FlowerSlot | null = this.slotForDay(result.dayKey);
    const distance: number = slot !== null ? this.distanceTo(this.referenceEye(), slot.world) : result.delta;
    const hit: Garden3DHit = { dayKey: result.dayKey, distance: distance };
    return hit;
  }

  /** 空槽投影命中：layout.cells 含当月每个日号，土壤面作为可点区域。 */
  private emptySlotPick(camera: Camera, aspect: number, ndcX: number, ndcY: number,
    maxDelta: number): Garden3DHit | null {
    const layout: GardenLayout | null = this.layout;
    if (layout === null) {
      return null;
    }
    const candidates: PickCandidate[] = [];
    for (let i: number = 0; i < layout.cells.length; i++) {
      const cell: GardenCell = layout.cells[i];
      if (cell.dayKey.length === 0) {
        continue;
      }
      candidates.push({
        dayKey: cell.dayKey,
        world: pos(cell.x, MONTHLY_SOIL_TOP_Y, cell.z)
      });
    }
    const result: ScreenPickResult | null = ScreenPick.nearest(camera.position, camera.rotation,
      camera.fov, aspect, ndcX, ndcY, candidates, maxDelta);
    if (result === null) {
      return null;
    }
    const slot: FlowerSlot | null = this.slotForDay(result.dayKey);
    const distance: number = slot !== null ? this.distanceTo(this.referenceEye(), slot.world) : result.delta;
    const hit: Garden3DHit = { dayKey: result.dayKey, distance: distance };
    return hit;
  }

  /** 远景用固定 NDC 半径；放大后按 sqrt(基准/当前) 增大，覆盖整株花而不误选邻花。 */
  private pickNdcRadius(): number {
    const safeDistance: number = Math.max(0.2, this.distance);
    const scaled: number = PICK_NDC_RADIUS * Math.sqrt(DEFAULT_CAMERA_DISTANCE / safeDistance);
    return clampValue(scaled, PICK_NDC_RADIUS, PICK_NDC_RADIUS_MAX);
  }

  /**
   * Camera.raycast 是异步的，hitTest 必须同步返回；
   * 因此投影候选先返回，raycast 结果仅在“与投影不同或投影未命中”时经 onHit 通知。
   */
  private requestRaycast(ndcX: number, ndcY: number, fallbackKey: string): void {
    const listener: GardenHitListener | null = this.hitListener;
    const camera: Camera | null = this.cameraValue;
    if (listener === null || camera === null || this.isInputBlocked()) {
      return;
    }
    const root: Node | null = this.gardenRoot;
    const params: RaycastParameters = root !== null ? { rootNode: root } : {};
    camera.raycast({ x: ndcX, y: ndcY }, params).then((results: RaycastResult[]) => {
      if (this.disposed || results.length === 0) {
        return;
      }
      const dayKey: string | null = this.dayKeyFromNode(results[0].node);
      if (dayKey === null || dayKey === fallbackKey) {
        return;
      }
      const active: GardenHitListener | null = this.hitListener;
      if (active === null) {
        return;
      }
      const hit: Garden3DHit = { dayKey: dayKey, distance: results[0].centerDistance };
      active(hit);
    }).catch((err: Error) => {
      hilog.info(DOMAIN, TAG, '[GOD] garden pick fallback garden-pick-unsupported: %{public}s',
        err.message);
    });
  }

  private dayKeyFromNode(node: Node): string | null {
    let current: Node | null = node;
    let guard: number = 0;
    while (current !== null && guard < 32) {
      guard += 1;
      if (current.name.indexOf('f_') === 0) {
        return current.name.substring(2);
      }
      current = current.parent;
    }
    return null;
  }

  onHit(listener: GardenHitListener | null): void {
    this.hitListener = listener;
  }

  // ---------------------------------------------------------------- 生长（GrowTarget）

  onGrowState(listener: ((state: GrowState) => void) | null): void {
    this.growListener = listener;
  }

  /**
   * 完整生长前隐藏该日槽位花：避免特写推近时先露出已绽放的花，再瞬间消失。
   * 恢复时机：playClip/startManualGrow 接管、settle 落回槽位、load 重建。
   */
  prepareGrow(dayKey: string): void {
    if (this.disposed || dayKey.length === 0) {
      return;
    }
    if (this.growPhase === 'playing' || this.growPhase === 'paused') {
      return;
    }
    if (this.growPrepareDay.length > 0 && this.growPrepareDay !== dayKey) {
      this.restorePreparedGrow();
    }
    this.growPrepareDay = dayKey;
    const node: Node | null = this.slotNodeFor(dayKey);
    if (node !== null) {
      try {
        node.visible = false;
      } catch (err) {
        hilog.warn(DOMAIN, TAG, '[GOD] garden grow prepare hide failed: %{public}s',
          (err as Error).message);
      }
    }
    hilog.info(DOMAIN, TAG, '[GOD] garden grow prepare day=%{public}s hidden=%{public}s',
      dayKey, `${node !== null}`);
  }

  /** playGrow 早退时恢复被 prepareGrow 隐藏的槽位，避免花一直不显示。 */
  private restorePreparedGrow(): void {
    const day: string = this.growPrepareDay;
    this.growPrepareDay = '';
    if (day.length === 0) {
      return;
    }
    const node: Node | null = this.slotNodeFor(day);
    if (node === null) {
      return;
    }
    try {
      node.visible = true;
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden grow prepare restore failed: %{public}s',
        (err as Error).message);
    }
  }

  isInputBlocked(): boolean {
    return this.growPhase === 'playing' || this.growPhase === 'paused';
  }

  /**
   * 把真实花 GLB 作为独立 Scene 导入主场景，`importScene` 会把资产自带的
   * 120 帧 `Animation` 一并复制到主场景，之后即可按普通 Animation 播放。
   * 同一品种只导入一次，节点与动画缓存复用。
   */
  private async ensureSpeciesGrowClip(dayKey: string): Promise<boolean> {
    const input: GardenFlowerInput | undefined = this.inputByDay.get(dayKey);
    const scene: Scene | null = this.sceneValue;
    const anchor: Node | null = this.growAnchor;
    if (input === undefined || scene === null || anchor === null) {
      return false;
    }
    const flowerId: string = input.visual.flowerId;
    if (flowerId === PLACEHOLDER_FLOWER_ID) {
      return false;
    }
    if (this.speciesGrowNodes.has(flowerId)) {
      return true;
    }
    const file: string = input.visual.glbKey.length > 0 ? input.visual.glbKey :
      (input.visual.lodKeys.length > 0 ? input.visual.lodKeys[0] : '');
    if (file.length === 0) {
      return false;
    }
    let source: Scene | null = null;
    try {
      source = await Scene.load(await this.copyAsset(file));
      if (this.disposed) {
        source.destroy();
        return false;
      }
      let sourceAnim: Animation | null = null;
      const sourceAnims: Animation[] = source.animations;
      for (let i: number = 0; i < sourceAnims.length; i++) {
        if (sourceAnims[i].name === 'Animation') {
          sourceAnim = sourceAnims[i];
          break;
        }
      }
      if (sourceAnim === null) {
        source.destroy();
        return false;
      }
      const imported: Node = scene.importScene(`grow_${flowerId}`, source, anchor);
      let importedAnim: Animation | null = null;
      const anims: Animation[] = scene.animations;
      for (let i: number = 0; i < anims.length; i++) {
        const candidate: Animation = anims[i];
        if (this.knownSpeciesAnims.has(candidate)) {
          continue;
        }
        if (candidate.name === sourceAnim.name &&
          Math.abs(candidate.duration - sourceAnim.duration) < 0.01) {
          importedAnim = candidate;
          break;
        }
      }
      if (importedAnim === null) {
        imported.visible = false;
        this.destroyNode(imported);
        source.destroy();
        hilog.warn(DOMAIN, TAG, '[GOD] garden species grow anim missing id=%{public}s', flowerId);
        return false;
      }
      imported.visible = false;
      imported.position = pos(0, 0, 0);
      imported.scale = { x: 1, y: 1, z: 1 };
      imported.rotation = identityQuat();
      importedAnim.enabled = false;
      importedAnim.onFinished(() => {
        this.handleClipFinished();
      });
      this.knownSpeciesAnims.add(importedAnim);
      this.speciesGrowNodes.set(flowerId, imported);
      this.speciesGrowAnims.set(flowerId, importedAnim);
      this.speciesGrowScenes.push(source);
      hilog.info(DOMAIN, TAG,
        '[GOD] garden species grow ready id=%{public}s file=%{public}s dur=%{public}dms',
        flowerId, file, Math.round(importedAnim.duration * 1000));
      return true;
    } catch (err) {
      if (source !== null) {
        source.destroy();
      }
      hilog.warn(DOMAIN, TAG, '[GOD] garden species grow failed id=%{public}s: %{public}s',
        flowerId, (err as Error).message);
      return false;
    }
  }

  private clearActiveGrowClip(): void {
    this.activeGrowNode = null;
    this.activeGrowAnim = null;
    this.activeGrowAnchored = false;
    this.seekAnim = null;
    this.seekDurationMs = 0;
    this.seekElapsedMs = 0;
  }

  async playGrow(dayKey: string): Promise<void> {
    try {
      await this.ready;
      if (this.disposed) {
        return;
      }
      if (this.sceneValue === null || this.growNode === null) {
        this.restorePreparedGrow();
        hilog.error(DOMAIN, TAG, '[GOD] garden grow failed garden-grow-failed: scene unavailable');
        return;
      }
      if (this.growPhase === 'playing' || this.growPhase === 'paused') {
        if (this.growDay !== dayKey) {
          this.restorePreparedGrow();
        }
        hilog.warn(DOMAIN, TAG, '%{public}s', '[GOD] garden grow ignored: already running');
        return;
      }
      if (this.worldForDay(dayKey) === null) {
        this.restorePreparedGrow();
        hilog.error(DOMAIN, TAG, '[GOD] garden grow failed garden-grow-failed day=%{public}s', dayKey);
        return;
      }
      this.growDay = dayKey;
      this.growMode = 'full';
      this.growManual = false;
      this.growProgress = 0;
      this.pausedValue = false;
      this.growPhase = 'playing';
      const dayInput: GardenFlowerInput | undefined = this.inputByDay.get(dayKey);
      const isSpecies: boolean = dayInput !== undefined &&
        dayInput.visual.flowerId !== PLACEHOLDER_FLOWER_ID;
      let speciesClipReady: boolean = false;
      if (isSpecies && dayInput !== undefined) {
        speciesClipReady = await this.ensureSpeciesGrowClip(dayKey);
        if (this.disposed) {
          this.clearActiveGrowClip();
          return;
        }
        if (speciesClipReady) {
          const node: Node | undefined = this.speciesGrowNodes.get(dayInput.visual.flowerId);
          const anim: Animation | undefined = this.speciesGrowAnims.get(dayInput.visual.flowerId);
          if (node !== undefined && anim !== undefined) {
            this.activeGrowNode = node;
            this.activeGrowAnim = anim;
            this.activeGrowAnchored = true;
          } else {
            speciesClipReady = false;
          }
        }
      }
      await new Promise<void>((resolve: (value: void) => void) => {
        this.growResolve = resolve;
        if (isSpecies && !speciesClipReady) {
          hilog.info(DOMAIN, TAG, '[GOD] garden grow species fallback day=%{public}s dur=%{public}dms',
            dayKey, MANUAL_GROW_MS);
          this.startManualGrow(dayKey, 'species-clip-unavailable');
          return;
        }
        const clipMs: number = this.clipDurationMs(dayKey);
        if (clipMs > 0 && this.playClip(dayKey)) {
          if (this.growPhase !== 'playing') {
            return;
          }
          this.growProgress = 0;
          if (speciesClipReady) {
            this.startClipSeekTimer(clipMs);
          } else {
            this.startClipProgressTimer();
          }
          this.emitGrowState();
          hilog.info(DOMAIN, TAG, '[GOD] garden grow clip day=%{public}s dur=%{public}dms',
            dayKey, clipMs);
          return;
        }
        if (this.activeGrowNode !== null) {
          this.activeGrowNode.visible = false;
        }
        this.clearActiveGrowClip();
        this.startManualGrow(dayKey, 'clip unavailable');
      });
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] garden grow failed garden-grow-failed: %{public}s',
        (err as Error).message);
      this.restorePreparedGrow();
      this.growPhase = 'failed';
      this.clearGrowTimers();
      this.emitGrowState();
      this.resolveGrow();
    }
  }

  setPose(dayKey: string, t: number): void {
    const slot: GardenSlot | null = this.slotForDay(dayKey);
    if (slot !== null && slot.bakedPose) {
      return;
    }
    const clamped: number = ProbeMath.clamp01(t);
    this.poseT.set(dayKey, clamped);
    const node: Node | null = this.slotNodeFor(dayKey);
    if (node !== null) {
      try {
        applyPose(node, clamped);
      } catch (err) {
        hilog.warn(DOMAIN, TAG, '[GOD] garden setPose failed: %{public}s', (err as Error).message);
      }
      return;
    }
    if (this.growNode !== null && this.growNodeActive && this.growDay === dayKey) {
      try {
        applyPose(this.growNode, clamped);
      } catch (err) {
        hilog.warn(DOMAIN, TAG, '[GOD] garden grow setPose failed: %{public}s',
          (err as Error).message);
      }
    }
  }

  clipDurationMs(_dayKey: string): number {
    const anim: Animation | null = this.activeGrowAnim !== null ? this.activeGrowAnim : this.growAnim;
    if (anim === null) {
      return 0;
    }
    try {
      const ms: number = Math.round(anim.duration * 1000);
      if (ms < GROW_MIN_MS || ms > GROW_MAX_MS) {
        return 0;
      }
      return ms;
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden clip duration failed: %{public}s',
        (err as Error).message);
      return 0;
    }
  }

  playClip(dayKey: string): boolean {
    const speciesClip: boolean = this.activeGrowAnim !== null && this.activeGrowNode !== null;
    const anim: Animation | null = speciesClip ? this.activeGrowAnim : this.growAnim;
    const grow: Node | null = speciesClip ? this.activeGrowNode : this.growNode;
    const anchored: boolean = this.activeGrowAnchored || this.growAnchored;
    const world: Position3 | null = this.worldForDay(dayKey);
    if (anim === null || grow === null || world === null) {
      return false;
    }
    const slot: FlowerSlot | null = this.slotForDay(dayKey);
    try {
      if (slot !== null && slot.node !== null) {
        slot.node.visible = false;
      }
      const anchor: Node | null = this.growAnchor;
      if (anchored && anchor !== null) {
        anchor.position = world;
        anchor.visible = true;
      } else if (anchor !== null) {
        anchor.visible = false;
      }
      grow.visible = true;
      this.applyGlowVisibility(grow, GLOW_ENABLED && !this.powerSave);
      const baseScale: number = speciesClip ? GardenRenderStyle.FLOWER_SCALE : 1;
      grow.scale = { x: baseScale, y: baseScale, z: baseScale };
      grow.rotation = identityQuat();
      if (!speciesClip) {
        applyPose(grow, 0);
      }
      if (anchored) {
        grow.position = pos(0, 0, 0);
      } else {
        grow.position = world;
      }
      this.poseT.set(dayKey, 1);
      this.growNodeActive = true;
      this.growPrepareDay = '';
      this.clipProgress = 0;
      const scaleText: string =
        `${grow.scale.x.toFixed(2)}/${grow.scale.y.toFixed(2)}/${grow.scale.z.toFixed(2)}`;
      const worldNow: Position3 | null = this.growWorldPosition();
      const anchorText: string = worldNow !== null ? this.positionText(worldNow) : 'none';
      hilog.info(DOMAIN, TAG,
        '[GOD] garden grow clip start day=%{public}s anchor=%{public}s visible=%{public}s scale=%{public}s',
        dayKey, anchorText, `${grow.visible}`, scaleText);
      anim.enabled = true;
      anim.stop();
      anim.seek(0);
      // 保持引擎播放以持续渲染；真实花的时长由 40ms 实时 seek 校正到约 4s。
      anim.start();
      return true;
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden playClip failed: %{public}s', (err as Error).message);
      this.restoreAfterClipFailure(dayKey);
      return false;
    }
  }

  pauseClip(_dayKey: string): void {
    if (!this.growNodeActive) {
      return;
    }
    const anim: Animation | null = this.activeGrowAnim !== null ? this.activeGrowAnim : this.growAnim;
    if (anim === null) {
      return;
    }
    try {
      this.clipProgress = ProbeMath.clamp01(anim.progress);
      anim.pause();
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden pauseClip failed: %{public}s', (err as Error).message);
    }
  }

  seekClip(_dayKey: string, progress: number): void {
    const anim: Animation | null = this.activeGrowAnim !== null ? this.activeGrowAnim : this.growAnim;
    if (anim === null) {
      return;
    }
    const clamped: number = ProbeMath.clamp01(progress);
    try {
      anim.seek(clamped);
      this.clipProgress = clamped;
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden seekClip failed: %{public}s', (err as Error).message);
    }
  }

  resumeClip(_dayKey: string): void {
    if (!this.growNodeActive) {
      return;
    }
    const anim: Animation | null = this.activeGrowAnim !== null ? this.activeGrowAnim : this.growAnim;
    if (anim === null) {
      return;
    }
    try {
      anim.enabled = true;
      anim.seek(this.clipProgress);
      anim.start();
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden resumeClip failed: %{public}s',
        (err as Error).message);
    }
  }

  settle(dayKey: string): void {
    if (this.growNodeActive) {
      this.stopGrowNode();
    }
    const slot: GardenSlot | null = this.slotForDay(dayKey);
    if (slot !== null && slot.bakedPose) {
      const bakedNode: Node | null = slot.node;
      if (bakedNode !== null) {
        try {
          bakedNode.visible = true;
        } catch (err) {
          hilog.warn(DOMAIN, TAG, '[GOD] garden settle baked failed: %{public}s',
            (err as Error).message);
        }
      }
      return;
    }
    const node: Node | null = this.slotNodeFor(dayKey);
    if (node === null) {
      return;
    }
    const stored: number | undefined = this.poseT.get(dayKey);
    const t: number = stored === undefined ? 1 : stored;
    try {
      applyPose(node, t);
      node.visible = true;
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden settle failed: %{public}s', (err as Error).message);
    }
  }

  private startManualGrow(dayKey: string, reason: string): void {
    const node: Node | null = this.slotNodeFor(dayKey);
    if (node === null) {
      this.failGrow('no-slot-node');
      return;
    }
    this.growPhase = 'playing';
    this.growManual = true;
    this.growProgress = 0;
    this.growPrepareDay = '';
    this.manualStartMs = Date.now();
    this.manualElapsedMs = 0;
    this.poseT.set(dayKey, 0);
    try {
      node.visible = true;
      applyPose(node, 0);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden manual seed pose failed: %{public}s',
        (err as Error).message);
    }
    hilog.warn(DOMAIN, TAG,
      '[GOD] garden grow MANUAL day=%{public}s reason=%{public}s total=%{public}dms',
      dayKey, reason, MANUAL_GROW_MS);
    this.startManualTimer();
    this.startWatchdog(MANUAL_GROW_MS + GROW_WATCHDOG_EXTRA_MS);
    this.emitGrowState();
  }

  private startManualTimer(): void {
    this.clearManualTimer();
    this.manualTimer = setInterval(() => {
      if (this.disposed || this.growPhase !== 'playing' || !this.growManual) {
        return;
      }
      const elapsed: number = Date.now() - this.manualStartMs;
      const t: number = ProbeMath.clamp01(elapsed / MANUAL_GROW_MS);
      this.setPose(this.growDay, t);
      this.growProgress = t;
      this.emitGrowState();
      if (t >= 1) {
        this.finishManualGrow();
      }
    }, MANUAL_STEP_MS);
  }

  private startClipProgressTimer(): void {
    this.clearClipTimer();
    this.lastClipProgress = 0;
    this.lastProgressAdvanceMs = Date.now();
    this.lastClipLogMs = 0;
    this.clipTimer = setInterval(() => {
      if (this.disposed || this.growPhase !== 'playing' || this.growManual) {
        return;
      }
      const anim: Animation | null = this.activeGrowAnim !== null ? this.activeGrowAnim : this.growAnim;
      if (anim === null) {
        return;
      }
      const nowMs: number = Date.now();
      let progress: number = 0;
      try {
        progress = ProbeMath.clamp01(anim.progress);
      } catch (err) {
        progress = this.lastClipProgress;
      }
      if (!Number.isFinite(progress)) {
        progress = this.lastClipProgress;
      }
      this.growProgress = progress;
      if (progress - this.lastClipProgress >= 0.001) {
        this.lastClipProgress = progress;
        this.lastProgressAdvanceMs = nowMs;
      }
      if (progress >= 0.999) {
        this.handleClipFinished();
        return;
      }
      if (nowMs - this.lastProgressAdvanceMs > CLIP_STALL_TIMEOUT_MS) {
        this.failGrow('progress-stalled');
        return;
      }
      this.logClipSample(progress, nowMs);
      this.emitGrowState();
    }, CLIP_PROGRESS_STEP_MS);
  }

  /** 真实花 clip 的 4s 时长由实时 seek 保证，不依赖引擎逐帧推进速度。 */
  private startClipSeekTimer(durationMs: number): void {
    this.clearSeekTimer();
    this.seekAnim = this.activeGrowAnim;
    if (this.seekAnim === null) {
      this.startClipProgressTimer();
      return;
    }
    this.seekDurationMs = durationMs;
    this.seekElapsedMs = 0;
    this.seekStartMs = Date.now();
    this.lastSeekLogMs = 0;
    this.clipProgress = 0;
    this.startSeekTicker();
  }

  private startSeekTicker(): void {
    this.clearSeekTimer();
    this.seekClipTimer = setInterval(() => {
      if (this.disposed || this.growPhase !== 'playing' || this.growManual ||
        this.seekAnim === null) {
        return;
      }
      const elapsed: number = Date.now() - this.seekStartMs;
      const t: number = ProbeMath.clamp01(elapsed / this.seekDurationMs);
      const nowMs: number = Date.now();
      this.seekElapsedMs = elapsed;
      this.clipProgress = t;
      this.growProgress = t;
      try {
        this.seekAnim.seek(t);
      } catch (err) {
        hilog.warn(DOMAIN, TAG, '[GOD] garden seek species clip failed: %{public}s',
          (err as Error).message);
      }
      if (this.lastSeekLogMs === 0 || nowMs - this.lastSeekLogMs >= CLIP_LOG_INTERVAL_MS) {
        this.lastSeekLogMs = nowMs;
        hilog.info(DOMAIN, TAG, '[GOD] garden species grow progress=%{public}s',
          t.toFixed(3));
      }
      this.emitGrowState();
      if (t >= 1) {
        this.handleClipFinished();
      }
    }, 40);
  }

  private logClipSample(progress: number, nowMs: number): void {
    if (this.lastClipLogMs !== 0 && nowMs - this.lastClipLogMs < CLIP_LOG_INTERVAL_MS) {
      return;
    }
    this.lastClipLogMs = nowMs;
    const grow: Node | null = this.activeGrowNode !== null ? this.activeGrowNode : this.growNode;
    if (grow === null) {
      return;
    }
    const scaleText: string =
      `${grow.scale.x.toFixed(2)}/${grow.scale.y.toFixed(2)}/${grow.scale.z.toFixed(2)}`;
    const worldNow: Position3 | null = this.growWorldPosition();
    const anchorText: string = worldNow !== null ? this.positionText(worldNow) : 'none';
    hilog.info(DOMAIN, TAG,
      '[GOD] garden grow clip progress=%{public}s visible=%{public}s scale=%{public}s anchor=%{public}s',
      progress.toFixed(3), `${grow.visible}`, scaleText, anchorText);
  }

  private startWatchdog(ms: number): void {
    this.clearWatchdog();
    this.watchdogTimer = setTimeout(() => {
      this.watchdogTimer = -1;
      if (this.disposed) {
        return;
      }
      if (this.growPhase === 'paused') {
        this.startWatchdog(GROW_WATCHDOG_EXTRA_MS);
        return;
      }
      if (this.growPhase === 'playing') {
        this.failGrow('watchdog-timeout');
      }
    }, ms);
  }

  private finishManualGrow(): void {
    if (this.growPhase !== 'playing') {
      return;
    }
    // 完整仪式结束落回记录当前阶段，避免部分完成的 habit/task 被显示成绽放后再回缩。
    const baseline: number = this.baselinePoseFor(this.growDay);
    this.setPose(this.growDay, baseline);
    this.poseT.set(this.growDay, baseline);
    this.growProgress = 1;
    this.settle(this.growDay);
    this.growPhase = 'finished';
    this.clearGrowTimers();
    this.emitGrowState();
    this.resolveGrow();
    hilog.info(DOMAIN, TAG, '[GOD] garden grow MANUAL finished day=%{public}s', this.growDay);
  }

  private handleClipFinished(): void {
    if (this.disposed) {
      return;
    }
    if (this.growPhase !== 'playing' && this.growPhase !== 'paused') {
      return;
    }
    if (this.growDay.length === 0) {
      return;
    }
    const baseline: number = this.baselinePoseFor(this.growDay);
    this.poseT.set(this.growDay, baseline);
    this.growProgress = 1;
    this.growPhase = 'finished';
    this.clearGrowTimers();
    this.settle(this.growDay);
    this.emitGrowState();
    this.resolveGrow();
    hilog.info(DOMAIN, TAG, '[GOD] garden grow finished day=%{public}s clip=true', this.growDay);
  }

  private failGrow(reason: string): void {
    hilog.error(DOMAIN, TAG,
      '[GOD] garden grow failed garden-grow-failed day=%{public}s reason=%{public}s',
      this.growDay, reason);
    this.growPhase = 'failed';
    this.clearGrowTimers();
    if (this.growDay.length > 0) {
      this.abortGrow(this.growDay);
    } else {
      this.emitGrowState();
    }
    this.resolveGrow();
  }

  private baselinePoseFor(dayKey: string): number {
    const input: GardenFlowerInput | undefined = this.inputByDay.get(dayKey);
    if (input === undefined) {
      return 1;
    }
    return this.poseForInput(input);
  }

  /** 失败/中止后回到 load() 数据对应的姿态，避免停在种子或中间帧。 */
  private restoreDayPose(dayKey: string): void {
    this.stopGrowNode();
    const slot: GardenSlot | null = this.slotForDay(dayKey);
    const baked: boolean = slot !== null && slot.bakedPose;
    const t: number = this.baselinePoseFor(dayKey);
    if (!baked) {
      this.poseT.set(dayKey, t);
    }
    const node: Node | null = slot !== null ? slot.node : null;
    if (node === null) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden restore skipped day=%{public}s no-slot', dayKey);
    } else {
      try {
        if (!baked) {
          applyPose(node, t);
        }
        node.visible = true;
      } catch (err) {
        hilog.warn(DOMAIN, TAG, '[GOD] garden restore pose failed: %{public}s',
          (err as Error).message);
      }
    }
    this.emitGrowState();
    const stats: GardenStatsV2 = this.stats();
    hilog.info(DOMAIN, TAG,
      '[GOD] garden stats after restore day=%{public}s visible=%{public}d tris=%{public}d nodes=%{public}d',
      dayKey, stats.visibleFlowers, stats.triangles, stats.nodes);
  }

  private abortGrow(dayKey: string): void {
    this.restoreDayPose(dayKey);
  }

  private restoreAfterClipFailure(dayKey: string): void {
    this.restoreDayPose(dayKey);
  }

  private stopGrowNode(): void {
    const anim: Animation | null = this.activeGrowAnim !== null ? this.activeGrowAnim : this.growAnim;
    if (anim !== null) {
      try {
        anim.stop();
        anim.enabled = false;
      } catch (err) {
        hilog.warn(DOMAIN, TAG, '[GOD] garden stop clip failed: %{public}s',
          (err as Error).message);
      }
    }
    const grow: Node | null = this.activeGrowNode !== null ? this.activeGrowNode : this.growNode;
    if (grow !== null) {
      try {
        grow.visible = false;
      } catch (err) {
        hilog.warn(DOMAIN, TAG, '[GOD] garden hide grow node failed: %{public}s',
          (err as Error).message);
      }
      this.applyGlowVisibility(grow, GLOW_ENABLED && !this.powerSave);
    }
    const anchor: Node | null = this.growAnchor;
    if (anchor !== null) {
      try {
        anchor.visible = false;
      } catch (err) {
        hilog.warn(DOMAIN, TAG, '[GOD] garden hide grow anchor failed: %{public}s',
          (err as Error).message);
      }
    }
    this.clearActiveGrowClip();
    this.growNodeActive = false;
    this.growPrepareDay = '';
  }

  async advanceStage(dayKey: string, stage: number, status: DayStatus): Promise<void> {
    try {
      await this.ready;
      if (this.disposed || this.sceneValue === null) {
        return;
      }
      if (this.growDay === dayKey &&
        (this.growPhase === 'playing' || this.growPhase === 'paused')) {
        hilog.warn(DOMAIN, TAG, '[GOD] garden stage skipped during grow day=%{public}s', dayKey);
        return;
      }
      const stageSlot: GardenSlot | null = this.slotForDay(dayKey);
      if (stageSlot === null) {
        hilog.warn(DOMAIN, TAG, '[GOD] garden stage skipped day=%{public}s', dayKey);
        return;
      }
      if (stageSlot.bakedPose) {
        hilog.info(DOMAIN, TAG, '[GOD] garden stage skipped baked day=%{public}s', dayKey);
        return;
      }
      const previousStage: number | undefined = this.stageByDay.get(dayKey);
      const targetT: number = ProbeMath.clamp01(stage / 4);
      let fromT: number = targetT;
      if (previousStage !== undefined) {
        fromT = ProbeMath.clamp01(previousStage / 4);
      }
      const stageMs: number = transitionDuration(previousStage === undefined ? stage : previousStage, stage);
      this.stageByDay.set(dayKey, stage);
      const startMs: number = Date.now();
      await new Promise<void>((resolve: (value: void) => void) => {
        let timer: number = -1;
        const step = (): void => {
          this.stageTimers.delete(timer);
          if (this.disposed) {
            resolve();
            return;
          }
          const p: number = Math.min(1, (Date.now() - startMs) / stageMs);
          this.setPose(dayKey, fromT + (targetT - fromT) * p);
          if (p >= 1) {
            this.stageTimers.delete(timer);
            this.poseT.set(dayKey, targetT);
            this.settle(dayKey);
            hilog.info(DOMAIN, TAG,
              '[GOD] garden stage done day=%{public}s stage=%{public}d status=%{public}s',
              dayKey, stage, status);
            resolve();
            return;
          }
          timer = setTimeout(step, STAGE_STEP_MS);
          this.stageTimers.add(timer);
        };
        timer = setTimeout(step, STAGE_STEP_MS);
        this.stageTimers.add(timer);
      });
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] garden stage failed: %{public}s', (err as Error).message);
    }
  }

  pause(): void {
    this.setPaused(true);
  }

  resume(): void {
    this.setPaused(false);
  }

  private setPaused(value: boolean): void {
    if (this.disposed || this.pausedValue === value) {
      return;
    }
    this.pausedValue = value;
    if (value) {
      if (this.growPhase !== 'playing') {
        return;
      }
      this.growPhase = 'paused';
      if (this.seekAnim !== null) {
        this.seekElapsedMs = Math.max(0, Date.now() - this.seekStartMs);
        this.clearSeekTimer();
      } else if (this.growManual) {
        this.manualElapsedMs = Math.max(0, Date.now() - this.manualStartMs);
        this.clearManualTimer();
      } else {
        this.pauseClip(this.growDay);
      }
      this.emitGrowState();
      hilog.info(DOMAIN, TAG, '[GOD] garden grow paused manual=%{public}s', `${this.growManual}`);
      return;
    }
    if (this.growPhase !== 'paused') {
      return;
    }
    this.growPhase = 'playing';
    if (this.seekAnim !== null) {
      this.seekStartMs = Date.now() - this.seekElapsedMs;
      this.startSeekTicker();
    } else if (this.growManual) {
      this.manualStartMs = Date.now() - this.manualElapsedMs;
      this.startManualTimer();
    } else {
      this.resumeClip(this.growDay);
      this.lastClipProgress = this.clipProgress;
      this.lastProgressAdvanceMs = Date.now();
      this.lastClipLogMs = 0;
    }
    this.emitGrowState();
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] garden grow resumed');
  }

  private emitGrowState(): void {
    const listener: ((state: GrowState) => void) | null = this.growListener;
    if (listener === null) {
      return;
    }
    const state: GrowState = {
      dayKey: this.growDay,
      phase: this.growPhase,
      mode: this.growMode,
      progress: ProbeMath.clamp01(this.growProgress),
      manual: this.growManual
    };
    try {
      listener(state);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] garden grow listener failed: %{public}s',
        (err as Error).message);
    }
  }

  private resolveGrow(): void {
    const resolver: ((value: void) => void) | null = this.growResolve;
    this.growResolve = null;
    if (resolver !== null) {
      resolver();
    }
  }

  // ---------------------------------------------------------------- 统计 / 生命周期

  // ---------------------------------------------------------------- 环境场景

  private envKey(part: GardenEnvPart, lod: number): string {
    return `${part}:${lod}`;
  }

  private logEnvFailure(reason: string): void {
    if (this.envFailedLogged) {
      return;
    }
    this.envFailedLogged = true;
    hilog.error(DOMAIN, TAG,
      '[GOD] env load failed garden-env-load-failed reason=%{public}s', reason);
  }

  private startEnvTemplates(scene: Scene): void {
    if (this.envLoadStarted) {
      return;
    }
    this.envLoadStarted = true;
    this.loadEnvTemplates(scene).then(() => {
      if (this.disposed) {
        return;
      }
      this.rebuildEnv();
    }).catch((err: Error) => {
      this.logEnvFailure(err.message);
    });
  }

  private async loadEnvTemplates(scene: Scene): Promise<void> {
    const parts: GardenEnvPart[] = GardenEnvCatalog.parts();
    for (let i = 0; i < parts.length; i++) {
      await this.ensureEnvTemplate(scene, parts[i], 0);
      if (this.disposed) {
        return;
      }
    }
    hilog.info(DOMAIN, TAG, '[GOD] garden env templates ready count=%{public}d',
      this.envTemplates.size);
  }

  private async ensureEnvTemplate(scene: Scene, part: GardenEnvPart,
    lod: number): Promise<void> {
    const key: string = this.envKey(part, lod);
    if (this.envTemplates.has(key) || this.envLoading.has(key)) {
      return;
    }
    this.envLoading.add(key);
    try {
      await this.loadEnvTemplate(scene, part, lod);
    } finally {
      this.envLoading.delete(key);
    }
  }

  private async loadEnvTemplate(scene: Scene, part: GardenEnvPart,
    lod: number): Promise<void> {
    const key: string = this.envKey(part, lod);
    if (this.envTemplates.has(key)) {
      return;
    }
    const file: string = GardenEnvCatalog.fileFor(part, lod);
    let sourceScene: Scene | null = null;
    try {
      sourceScene = await Scene.load(await this.copyAsset(file));
    } catch (err) {
      this.logEnvFailure(`${part}:${lod}:${(err as Error).message}`);
      return;
    }
    if (this.disposed) {
      sourceScene.destroy();
      return;
    }
    const loaded: Scene = sourceScene;
    try {
      const nodeName: string = GardenEnvCatalog.entry(part).nodeName;
      const source: Node | null = this.findNamedNode(loaded, nodeName);
      if (source === null) {
        throw new Error('env-node-missing');
      }
      const name: string = `template_env_${part}_lod${lod}`;
      const imported: Node = scene.importNode(name, source, this.gardenRoot);
      imported.visible = false;
      imported.position = pos(0, 0, 0);
      imported.rotation = identityQuat();
      imported.scale = { x: 1, y: 1, z: 1 };
      this.envTemplates.set(key, imported);
      this.envTemplateScenes.push(loaded);
      hilog.info(DOMAIN, TAG,
        '[GOD] garden env template part=%{public}s lod=%{public}d tris=%{public}d',
        part, lod, GardenEnvCatalog.trisFor(part, lod));
    } catch (err) {
      try {
        loaded.destroy();
      } catch (destroyErr) {
        hilog.warn(DOMAIN, TAG, '[GOD] garden env template destroy failed: %{public}s',
          (destroyErr as Error).message);
      }
      this.logEnvFailure(`${part}:${lod}:${(err as Error).message}`);
    }
  }

  private requestEnvTemplate(part: GardenEnvPart, lod: number): void {
    const scene: Scene | null = this.sceneValue;
    if (scene === null || this.disposed || lod <= 0) {
      return;
    }
    if (this.envTemplates.has(this.envKey(part, lod))) {
      return;
    }
    this.ensureEnvTemplate(scene, part, lod).then(() => {
      if (!this.disposed) {
        this.rebuildEnv();
      }
    }).catch((err: Error) => {
      this.logEnvFailure(err.message);
    });
  }

  private findNamedNode(scene: Scene, name: string): Node | null {
    const root: Node | null = scene.root;
    if (root === null) {
      return null;
    }
    if (root.name === name) {
      return root;
    }
    const queue: Node[] = [root];
    let guard: number = 0;
    while (queue.length > 0 && guard < 4096) {
      guard += 1;
      const node: Node = queue.shift() as Node;
      if (node.name === name) {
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

  private envTemplateFor(part: GardenEnvPart, lod: number): Node | null {
    for (let level = lod; level >= 0; level--) {
      const node: Node | undefined = this.envTemplates.get(this.envKey(part, level));
      if (node !== undefined) {
        return node;
      }
    }
    return null;
  }

  private envLodUsed(part: GardenEnvPart, lod: number): number {
    for (let level = lod; level >= 0; level--) {
      if (this.envTemplates.has(this.envKey(part, level))) {
        return level;
      }
    }
    return 0;
  }

  private envChunkDistance(chunk: EnvChunk): number {
    const eye: Position3 = this.referenceEye();
    const eyeX: number = eye.x;
    const eyeZ: number = eye.z;
    const dz: number = chunk.centerZ - eyeZ;
    const dx: number = 0 - eyeX;
    return Math.sqrt(dx * dx + dz * dz);
  }

  private clearEnvNodes(): void {
    for (let i = 0; i < this.envNodes.length; i++) {
      this.destroyNode(this.envNodes[i].node);
    }
    this.envNodes = [];
  }

  private rebuildEnv(): void {
    try {
      this.clearEnvNodes();
      const scene: Scene | null = this.sceneValue;
      const layout: GardenLayout | null = this.layout;
      const root: Node | null = this.gardenRoot;
      if (scene === null || layout === null || root === null || this.envTemplates.size === 0) {
        return;
      }
      const chunks: EnvChunk[] = buildEnvChunks(layout);
      if (chunks.length === 0) {
        return;
      }
      for (let i = 0; i < this.visibleChunks.length; i++) {
        const chunk: EnvChunk | undefined = chunks[this.visibleChunks[i]];
        if (chunk === undefined) {
          continue;
        }
        const lod: number = this.forcedLod >= 0 ? this.forcedLod :
          envLodForDistance(this.envChunkDistance(chunk));
        const offsets = decorationOffsets(chunk.index, chunk.depthZ);
        this.placeEnvTemplate('lawn', chunk,
          envLodForPart('lawn', lod, this.powerSave), 0, 0, scene, root);
        this.placeEnvTemplate('bed', chunk,
          envLodForPart('bed', lod, this.powerSave), 0, 0, scene, root);
        if (this.powerSave) {
          continue;
        }
        this.placeEnvTemplate('tuft', chunk, lod,
          offsets.tufts[0].x, offsets.tufts[0].z, scene, root);
        this.placeEnvTemplate('tuft', chunk, lod,
          offsets.tufts[1].x, offsets.tufts[1].z, scene, root);
        this.placeEnvTemplate('stone', chunk, lod,
          offsets.stone.x, offsets.stone.z, scene, root);
        this.placeEnvTemplate('marker', chunk, lod,
          offsets.marker.x, offsets.marker.z, scene, root);
      }
      if (!this.powerSave) {
        this.placeRidge(layout, scene, root);
      }
      let tris: number = 0;
      for (let i = 0; i < this.envNodes.length; i++) {
        tris += this.envNodes[i].tris;
      }
      hilog.info(DOMAIN, TAG,
        '[GOD] garden env rebuild chunks=%{public}d nodes=%{public}d tris=%{public}d',
        this.visibleChunkCount, this.envNodes.length, tris);
    } catch (err) {
      this.logEnvFailure((err as Error).message);
    }
  }

  private placeEnvTemplate(part: GardenEnvPart, chunk: EnvChunk, lod: number,
    dx: number, dz: number, scene: Scene, root: Node): void {
    const node: Node | null = this.envTemplateFor(part, lod);
    if (node === null) {
      this.requestEnvTemplate(part, lod);
      return;
    }
    const usedLod: number = this.envLodUsed(part, lod);
    if (usedLod < lod) {
      this.requestEnvTemplate(part, lod);
    }
    try {
      const name: string = `env_${part}_${chunk.index}_${this.envSeq}`;
      this.envSeq += 1;
      const placed: Node | null = scene.cloneNode(node, root, name);
      if (placed === null) {
        return;
      }
      placed.visible = true;
      placed.rotation = identityQuat();
      placed.position = pos(dx, 0, chunk.centerZ + dz);
      if (part === 'lawn' || part === 'bed') {
        placed.scale = { x: 1, y: 1, z: envTileScaleZ(chunk.depthZ) };
      } else {
        placed.scale = { x: 1, y: 1, z: 1 };
      }
      this.envNodes.push({
        part: part,
        chunkIndex: chunk.index,
        node: placed,
        lod: usedLod,
        tris: GardenEnvCatalog.trisFor(part, usedLod)
      });
    } catch (err) {
      this.logEnvFailure((err as Error).message);
    }
  }

  private placeRidge(layout: GardenLayout, scene: Scene, root: Node): void {
    const template: Node | null = this.envTemplateFor('ridge', 0);
    if (template === null) {
      return;
    }
    let minZ: number = layout.cells[0].z;
    for (let i = 1; i < layout.cells.length; i++) {
      minZ = Math.min(minZ, layout.cells[i].z);
    }
    const anchor = ridgePosition(minZ);
    try {
      const name: string = `env_ridge_${this.envSeq}`;
      this.envSeq += 1;
      const placed: Node | null = scene.cloneNode(template, root, name);
      if (placed === null) {
        return;
      }
      placed.visible = true;
      placed.rotation = identityQuat();
      placed.position = pos(anchor.x, 0, anchor.z);
      placed.scale = { x: 1, y: 1, z: 1 };
      this.envNodes.push({
        part: 'ridge',
        chunkIndex: -1,
        node: placed,
        lod: 0,
        tris: GardenEnvCatalog.trisFor('ridge', 0)
      });
    } catch (err) {
      this.logEnvFailure((err as Error).message);
    }
  }

  stats(): GardenStatsV2 {
    if (this.disposed || this.sceneValue === null || this.loadFailed) {
      return this.emptyStats();
    }
    try {
      const lodCounts: number[] = [0, 0, 0];
      let visible: number = 0;
      let triangles: number = 0;
      for (let i = 0; i < this.slots.length; i++) {
        const slot: GardenSlot = this.slots[i];
        if (slot.node === null || slot.dayKey.length === 0 || !slot.node.visible) {
          continue;
        }
        visible += 1;
        const usedLod: number = slot.nodeLod >= 0 ? slot.nodeLod : slot.lod;
        triangles += this.triForLod(usedLod);
        if (usedLod >= 0 && usedLod < lodCounts.length) {
          lodCounts[usedLod] += 1;
        }
      }
      let dominant: number = 0;
      for (let lod = 1; lod < lodCounts.length; lod++) {
        if (lodCounts[lod] > lodCounts[dominant]) {
          dominant = lod;
        }
      }
      if (this.growNodeActive && this.growDay.length > 0) {
        visible += 1;
        triangles += this.triForLod(0);
        lodCounts[0] += 1;
        for (let lod = 1; lod < lodCounts.length; lod++) {
          if (lodCounts[lod] > lodCounts[dominant]) {
            dominant = lod;
          }
        }
      }
      let nodes: number = this.gardenRoot !== null ? this.countVisibleNodes(this.gardenRoot) : 0;
      const grow: Node | null = this.activeGrowNode !== null ? this.activeGrowNode : this.growNode;
      if (this.growNodeActive && grow !== null && grow.visible && !this.growAnchorInGarden) {
        nodes += this.countVisibleNodes(grow);
        const anchor: Node | null = this.growAnchor;
        if (anchor !== null && anchor.visible) {
          nodes += 1;
        }
      }
      let envNodes: number = 0;
      let envTris: number = 0;
      for (let i = 0; i < this.envNodes.length; i++) {
        const env: GardenEnvNode = this.envNodes[i];
        if (!env.node.visible) {
          continue;
        }
        envNodes += 1;
        envTris += env.tris;
      }
      triangles += envTris;
      const result: GardenStatsV2 = {
        visibleFlowers: visible,
        visibleChunks: this.visibleChunkCount,
        nodes: nodes,
        triangles: triangles,
        lodLevel: dominant,
        glowQuads: GLOW_ENABLED && !this.powerSave ? visible : 0,
        labels: this.labels().length,
        slotCap: this.slotCapValue,
        manualGrow: this.growManual,
        envNodes: envNodes,
        envTris: envTris
      };
      return result;
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] garden stats failed: %{public}s', (err as Error).message);
      return this.emptyStats();
    }
  }

  private triForLod(lod: number): number {
    if (lod >= 0 && lod < FLOWER_TRIS.length) {
      return FLOWER_TRIS[lod];
    }
    return 0;
  }

  private emptyStats(): GardenStatsV2 {
    const empty: GardenStatsV2 = {
      visibleFlowers: 0,
      visibleChunks: 0,
      nodes: 0,
      triangles: 0,
      lodLevel: 0,
      glowQuads: 0,
      labels: 0,
      slotCap: 0,
      manualGrow: false,
      envNodes: 0,
      envTris: 0
    };
    return empty;
  }

  /**
   * 按可见祖先链计数：父节点不可见时整棵子树都不下探；
   * 模板节点（template_lod*）永不进入 garden 可见节点统计。
   */
  private countVisibleNodes(root: Node): number {
    let count: number = 0;
    const stack: Node[] = [root];
    let guard: number = 0;
    while (stack.length > 0 && guard < 4096) {
      guard += 1;
      const node: Node = stack.pop() as Node;
      if (!node.visible) {
        continue;
      }
      if (node.name.indexOf('template_') === 0) {
        continue;
      }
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

  private clearManualTimer(): void {
    if (this.manualTimer !== -1) {
      clearInterval(this.manualTimer);
      this.manualTimer = -1;
    }
  }

  private clearClipTimer(): void {
    if (this.clipTimer !== -1) {
      clearInterval(this.clipTimer);
      this.clipTimer = -1;
    }
  }

  private clearSeekTimer(): void {
    if (this.seekClipTimer !== -1) {
      clearInterval(this.seekClipTimer);
      this.seekClipTimer = -1;
    }
  }

  private clearWatchdog(): void {
    if (this.watchdogTimer !== -1) {
      clearTimeout(this.watchdogTimer);
      this.watchdogTimer = -1;
    }
  }

  private clearGrowTimers(): void {
    this.clearManualTimer();
    this.clearClipTimer();
    this.clearSeekTimer();
    this.clearWatchdog();
  }

  dispose(): void {
    if (this.disposed) {
      return;
    }
    this.disposed = true;
    this.cancelCameraTween();
    this.clearGrowTimers();
    if (this.lodRefreshTimer !== -1) {
      clearTimeout(this.lodRefreshTimer);
      this.lodRefreshTimer = -1;
    }
    this.stageTimers.forEach((timer: number) => {
      clearTimeout(timer);
    });
    this.stageTimers.clear();
    this.stopGrowNode();
    this.resolveGrow();
    const scene: Scene | null = this.sceneValue;
    const slotNodes: Node[] = [];
    for (let i = 0; i < this.slots.length; i++) {
      const slotNode: Node | null = this.slots[i].node;
      if (slotNode !== null) {
        this.detachNode(slotNode);
        slotNodes.push(slotNode);
      }
    }
    const templateScenes: Scene[] = this.templateScenes;
    const envNodes: GardenEnvNode[] = this.envNodes;
    const envScenes: Scene[] = this.envTemplateScenes;
    const speciesScenes: Scene[] = this.speciesGrowScenes;
    const growAnchor: Node | null = this.growAnchor;
    const islandNode: Node | null = this.islandNode;
    const islandScene: Scene | null = this.islandScene;
    this.sceneValue = null;
    this.cameraValue = null;
    this.lightValue = null;
    this.gardenRoot = null;
    this.growNode = null;
    this.growAnchor = null;
    this.growAnchored = false;
    this.growAnchorInGarden = false;
    this.growAnim = null;
    this.clearActiveGrowClip();
    this.speciesGrowNodes.clear();
    this.speciesGrowAnims.clear();
    this.speciesGrowScenes = [];
    this.knownSpeciesAnims.clear();
    this.templateSets.clear();
    this.bakedKeys.clear();
    this.templateRetryKeys.clear();
    this.templateScenes = [];
    this.envNodes = [];
    this.envTemplateScenes = [];
    this.envTemplates.clear();
    this.envLoading.clear();
    this.envLoadStarted = false;
    this.islandNode = null;
    this.islandScene = null;
    this.slots = [];
    this.inputByDay.clear();
    this.stageByDay.clear();
    this.poseT.clear();
    this.assetPaths.clear();
    this.visibleChunkCount = 0;
    this.visibleChunks = [];
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] garden dispose');
    setTimeout(() => {
      if (growAnchor !== null) {
        try {
          growAnchor.destroy();
        } catch (err) {
          hilog.warn(DOMAIN, TAG, '[GOD] garden dispose anchor destroy failed: %{public}s',
            (err as Error).message);
        }
      }
      for (let i = 0; i < slotNodes.length; i++) {
        this.destroyNode(slotNodes[i]);
      }
      for (let i = 0; i < envNodes.length; i++) {
        this.destroyNode(envNodes[i].node);
      }
      if (islandNode !== null) {
        this.destroyNode(islandNode);
      }
      if (islandScene !== null) {
        try {
          islandScene.destroy();
        } catch (err) {
          hilog.warn(DOMAIN, TAG, '[GOD] garden dispose island scene failed: %{public}s',
            (err as Error).message);
        }
      }
      for (let i = 0; i < envScenes.length; i++) {
        const envScene: Scene = envScenes[i];
        try {
          envScene.destroy();
        } catch (err) {
          hilog.warn(DOMAIN, TAG, '[GOD] garden dispose env scene failed: %{public}s',
            (err as Error).message);
        }
      }
      for (let i = 0; i < templateScenes.length; i++) {
        const extra: Scene = templateScenes[i];
        try {
          extra.destroy();
        } catch (err) {
          hilog.warn(DOMAIN, TAG, '[GOD] garden dispose template scene failed: %{public}s',
            (err as Error).message);
        }
      }
      for (let i = 0; i < speciesScenes.length; i++) {
        const speciesScene: Scene = speciesScenes[i];
        try {
          speciesScene.destroy();
        } catch (err) {
          hilog.warn(DOMAIN, TAG, '[GOD] garden dispose species scene failed: %{public}s',
            (err as Error).message);
        }
      }
      if (scene !== null) {
        try {
          scene.destroy();
        } catch (err) {
          hilog.warn(DOMAIN, TAG, '[GOD] garden dispose scene failed: %{public}s',
            (err as Error).message);
        }
      }
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] garden resources released');
    }, DISPOSE_DELAY_MS);
  }
}
