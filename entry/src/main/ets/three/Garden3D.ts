/**
 * M1 Garden3D 接口契约（实现可先为空）。
 * 3D 层只接收“视觉参数 + 位置由分块计算 + 状态”，不解析业务规则。
 * 真实实现见 M3：ArkGraphics3D 独立根页面；x86_64 模拟器上 3D 不与 Navigation 同页。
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
