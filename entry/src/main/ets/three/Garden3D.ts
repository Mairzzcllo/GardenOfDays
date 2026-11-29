/**
 * M1 Garden3D 接口契约（M3 以 Garden3DM3 叠加扩展）。
 * 3D 层只接收“视觉参数 + 位置由分块计算 + 状态”，不解析业务规则。
 * 入口：M3 spike 已验证 `pages/Index` 根页 if/else 互斥渲染（同一时刻只挂 Navigation 或 Component3D）。
 */
import { AnimationKeys, DayStatus } from '../data/Dto';

/** 视觉参数：只含逻辑键，不含资源绝对路径。 */
export interface FlowerVisual {
  flowerId: string;
  glbKey: string;
  lodKeys: string[];
  materialKey: string;
  glowKey: string;
  animKeys: AnimationKeys;
  colorId: string;
}

/** 花园输入：一朵花所需的全部只读信息。 */
export interface GardenFlowerInput {
  dayKey: string;
  stage: number;
  status: DayStatus;
  visual: FlowerVisual;
}

/** raycast 命中结果；无命中返回 null。 */
export interface Garden3DHit {
  dayKey: string;
  distance: number;
}

/** 当前可视统计，供 HUD 与门禁记录。 */
export interface GardenStats {
  visibleFlowers: number;
  visibleChunks: number;
  nodes: number;
  triangles: number;
  lodLevel: number;
}

export type GardenHitListener = (hit: Garden3DHit) => void;

/**
 * 花园渲染接口。
 * - load 只负责可视范围数据（分块由实现负责）；
 * - playGrow 播放 3000–5000ms `grow` clip，不可跳过；
 * - 不提供解锁/花肥/每日唯一等业务能力。
 */
export interface Garden3D {
  load(flowers: GardenFlowerInput[]): Promise<void>;
  playGrow(dayKey: string): Promise<void>;
  pause(): void;
  resume(): void;

  /** 只保留可视 ±radius 块。 */
  setVisibleChunkRadius(radius: number): void;
  /** -1 自动；0/1/2 强制高/中/低 LOD。 */
  forceLod(level: number): void;

  hitTest(xVp: number, yVp: number): Garden3DHit | null;
  onHit(listener: GardenHitListener | null): void;

  stats(): GardenStats;
  dispose(): void;
}

// ---------------------------------------------------------------------------
// M3 扩展（docs/M3-花园与生长接口.md §3）：基础签名不变，叠加花园交互与标签能力。
// ---------------------------------------------------------------------------

export type GrowPhase = 'idle' | 'playing' | 'paused' | 'finished' | 'failed';

export type GrowMode = 'full' | 'stage';

/** 生长状态：manual=true 表示未拿到 clip，按姿态表插值（HUD 必须标注）。 */
export interface GrowState {
  dayKey: string;
  phase: GrowPhase;
  mode: GrowMode;
  progress: number;
  manual: boolean;
}

/** 日期 Label 的屏幕投影（vp）；页面按 depth 取最近若干条绘制。 */
export interface DayLabel {
  dayKey: string;
  xVp: number;
  yVp: number;
  depth: number;
}

/** 布局/预算配置；endDayKey 变更即重算布局，不重载 GLB。 */
export interface GardenOptions {
  endDayKey: string;
  windowDays: number;
  visibleChunkRadius: number;
  powerSave: boolean;
}

export interface CameraBounds {
  minX: number;
  maxX: number;
  minZ: number;
  maxZ: number;
  minDistance: number;
  maxDistance: number;
}

export interface GardenCamera {
  focusX: number;
  focusZ: number;
  distance: number;
}

export interface GardenStatsV2 extends GardenStats {
  glowQuads: number;
  labels: number;
  slotCap: number;
  manualGrow: boolean;
  envNodes: number;
  envTris: number;
}

/**
 * 花园渲染扩展接口。不提供解锁/花肥/每日唯一等业务能力。
 * 约束（模拟器实测）：花园内不得用 displaySync 每帧写相机，否则 Component3D 黑屏。
 */
export interface Garden3DM3 extends Garden3D {
  configure(options: GardenOptions): void;
  setQuality(powerSave: boolean): void;

  focusDay(dayKey: string): void;
  focusLatest(): void;
  /**
   * 平滑推近到指定日的花：聚焦该槽位并把视高距离推到特写。
   * durationMs<=0 或非法值直接切；手势/新聚焦/configure/dispose 取消过渡。
   * 生长动画结束后保持特写，不自动拉回全景。
   */
  focusDayCloseup(dayKey: string, durationMs: number): Promise<void>;
  panBy(dxVp: number, dyVp: number): void;
  zoomBy(scale: number): void;
  camera(): GardenCamera;
  cameraBounds(): CameraBounds;

  labels(): DayLabel[];
  /** 完整生长前隐藏该日槽位花，避免特写先露出已绽放的花再消失；playGrow/settle 恢复。 */
  prepareGrow(dayKey: string): void;
  advanceStage(dayKey: string, stage: number, status: DayStatus): Promise<void>;

  onGrowState(listener: ((state: GrowState) => void) | null): void;
  isInputBlocked(): boolean;

  stats(): GardenStatsV2;
}
