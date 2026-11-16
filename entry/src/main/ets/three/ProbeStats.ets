import { displaySync } from '@kit.ArkGraphics2D';
import { hidebug, hilog } from '@kit.PerformanceAnalysisKit';
import { Node, NodeType } from '@kit.ArkGraphics3D';
import { FrameStats, NodeCount } from './ProbeTypes';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';
const MAX_SAMPLES: number = 2048;
const FRAME_METHOD: string = 'displaySync 帧回调时间戳差（UI 合成帧间隔，非 GPU 帧时长）';
const MEMORY_METHOD: string = 'hidebug.getPss()（KB→MB，主线程按需快照）';

/**
 * best-effort 帧间隔采集：displaySync 每帧回调给出纳秒时间戳，
 * 差值为 UI 合成帧间隔；它不等于 GPU/3D 帧时长，HUD 必须带方法标注。
 */
export class FrameSampler {
  private ds: displaySync.DisplaySync | null = null;
  private lastTsNs: number = 0;
  private samples: number[] = [];
  private frameHandler: ((tsMs: number) => void) | null = null;
  private intervalHandler: ((info: displaySync.IntervalInfo) => void) | null = null;
  private active: boolean = false;

  start(onFrame: (tsMs: number) => void): boolean {
    if (this.active) {
      return true;
    }
    this.frameHandler = onFrame;
    try {
      const ds: displaySync.DisplaySync = displaySync.create();
      const range: ExpectedFrameRateRange = { min: 0, max: 120, expected: 60 };
      ds.setExpectedFrameRateRange(range);
      const handler = (info: displaySync.IntervalInfo): void => {
        const tsMs: number = info.timestamp / 1000000;
        if (this.lastTsNs > 0) {
          const dtMs: number = (info.timestamp - this.lastTsNs) / 1000000;
          // 丢弃后台恢复后的超长间隔，避免污染分布。
          if (dtMs > 0 && dtMs < 500) {
            this.samples.push(dtMs);
            if (this.samples.length > MAX_SAMPLES) {
              this.samples.splice(0, this.samples.length - MAX_SAMPLES);
            }
          }
        }
        this.lastTsNs = info.timestamp;
        const cb: ((tsMs: number) => void) | null = this.frameHandler;
        if (cb !== null) {
          cb(tsMs);
        }
      };
      this.intervalHandler = handler;
      ds.on('frame', handler);
      ds.start();
      this.ds = ds;
      this.active = true;
      hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] frame sampler started (displaySync)');
      return true;
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] frame sampler unavailable: %{public}s', (err as Error).message);
      this.ds = null;
      this.active = false;
      return false;
    }
  }

  reset(): void {
    this.samples = [];
    this.lastTsNs = 0;
  }

  stop(): void {
    const ds: displaySync.DisplaySync | null = this.ds;
    const handler: ((info: displaySync.IntervalInfo) => void) | null = this.intervalHandler;
    if (ds !== null) {
      try {
        if (handler !== null) {
          ds.off('frame', handler);
        }
        ds.stop();
      } catch (err) {
        hilog.warn(DOMAIN, TAG, '[GOD] frame sampler stop failed: %{public}s', (err as Error).message);
      }
    }
    this.ds = null;
    this.intervalHandler = null;
    this.active = false;
  }

  isActive(): boolean {
    return this.active;
  }

  stats(): FrameStats {
    const count: number = this.samples.length;
    if (count === 0) {
      const empty: FrameStats = { p50: -1, p95: -1, samples: 0, method: FRAME_METHOD };
      return empty;
    }
    const sorted: number[] = this.samples.slice(0);
    sorted.sort((a: number, b: number): number => a - b);
    const p50Index: number = Math.min(count - 1, Math.floor(count * 0.5));
    const p95Index: number = Math.min(count - 1, Math.floor(count * 0.95));
    const stats: FrameStats = {
      p50: sorted[p50Index],
      p95: sorted[p95Index],
      samples: count,
      method: FRAME_METHOD
    };
    return stats;
  }
}

export class NodeCounter {
  static count(root: Node | null): NodeCount {
    const result: NodeCount = { visible: 0, total: 0, meshes: 0 };
    if (root === null) {
      return result;
    }
    NodeCounter.walk(root, true, result, 0);
    return result;
  }

  private static walk(node: Node, parentVisible: boolean, result: NodeCount, depth: number): void {
    if (depth > 64 || result.total > 20000) {
      return;
    }
    const selfVisible: boolean = parentVisible && node.visible;
    result.total += 1;
    if (selfVisible) {
      result.visible += 1;
      if (node.nodeType === NodeType.GEOMETRY) {
        result.meshes += 1;
      }
    }
    const count: number = node.children.count();
    for (let i = 0; i < count; i++) {
      const child: Node | null = node.children.get(i);
      if (child !== null) {
        NodeCounter.walk(child, selfVisible, result, depth + 1);
      }
    }
  }
}

export interface MemorySample {
  mb: number;
  method: string;
}

export class MemoryProbe {
  static sample(): MemorySample {
    try {
      const kb: bigint = hidebug.getPss();
      const mb: number = Number(kb.toString()) / 1024;
      const sample: MemorySample = { mb: mb, method: MEMORY_METHOD };
      return sample;
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] memory sample failed: %{public}s', (err as Error).message);
      const empty: MemorySample = { mb: -1, method: '待测（hidebug.getPss 不可用）' };
      return empty;
    }
  }
}
