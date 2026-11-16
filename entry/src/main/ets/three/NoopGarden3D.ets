import { hilog } from '@kit.PerformanceAnalysisKit';
import { Garden3D, Garden3DHit, GardenFlowerInput, GardenHitListener, GardenStats } from './Garden3D';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';

/**
 * M1 占位实现：只记录调用，不渲染。
 * M3 由 ArkGraphics3D 实现替换；调用方只依赖 Garden3D 接口。
 */
export class NoopGarden3D implements Garden3D {
  private listener: GardenHitListener | null = null;
  private visibleFlowers: number = 0;
  private visibleChunkRadius: number = 1;
  private forcedLod: number = -1;
  private paused: boolean = false;

  async load(flowers: GardenFlowerInput[]): Promise<void> {
    this.visibleFlowers = flowers.length;
    hilog.info(DOMAIN, TAG, '[GOD] noop garden load flowers=%{public}d', flowers.length);
  }

  async playGrow(dayKey: string): Promise<void> {
    hilog.info(DOMAIN, TAG, '[GOD] noop garden grow day=%{public}s', dayKey);
  }

  pause(): void {
    this.paused = true;
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] noop garden pause');
  }

  resume(): void {
    this.paused = false;
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] noop garden resume');
  }

  setVisibleChunkRadius(radius: number): void {
    this.visibleChunkRadius = radius;
  }

  forceLod(level: number): void {
    this.forcedLod = level;
  }

  hitTest(_xVp: number, _yVp: number): Garden3DHit | null {
    return null;
  }

  onHit(listener: GardenHitListener | null): void {
    this.listener = listener;
  }

  stats(): GardenStats {
    return {
      visibleFlowers: this.paused ? 0 : this.visibleFlowers,
      visibleChunks: this.visibleChunkRadius,
      nodes: 0,
      triangles: 0,
      lodLevel: this.forcedLod
    };
  }

  dispose(): void {
    this.listener = null;
    this.visibleFlowers = 0;
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] noop garden dispose');
  }
}

export function createGarden3D(): Garden3D {
  return new NoopGarden3D();
}
