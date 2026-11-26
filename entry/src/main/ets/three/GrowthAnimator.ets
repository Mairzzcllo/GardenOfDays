/**
 * M3 生长动画驱动（docs/M3-花园与生长接口.md §7.2）。
 *
 * 约束：
 * - 只用 setInterval(100ms) 时钟推进，不在花园内做 displaySync 每帧写入（模拟器实测黑屏）。
 * - 不提供 skip/速度参数；完整仪式（full）期间 isBlocking() 恒 true，暂停也不解除。
 * - clip 模式完成由时钟判定，不依赖 target 的动画回调；target 只负责姿态/播放。
 */
import { GrowMode, GrowState } from './Garden3D';
import { GrowClock, clampGrowDuration, progressOf, transitionDuration } from './pure/growthTiming';

/** 姿态表插值 / 时钟采样步进。 */
const TICK_MS: number = 100;
/** 看门狗宽限：有效墙钟超过 duration + 3000ms 仍未完成即失败。 */
const WATCHDOG_GRACE_MS: number = 3000;
const ERR_GROW_FAILED: string = 'garden-grow-failed';

/** 动画宿主：由 3D 实现提供；animator 不解析业务、不碰 Scene。 */
export interface GrowTarget {
  /** 姿态表插值 t ∈ 0..1（manual 与阶段过渡使用）。 */
  setPose(dayKey: string, t: number): void;
  /** 0 = clip 不可用。 */
  clipDurationMs(dayKey: string): number;
  /** true = 已开始播放；false = 调用方改走 manual。 */
  playClip(dayKey: string): boolean;
  pauseClip(dayKey: string): void;
  seekClip(dayKey: string, progress: number): void;
  resumeClip(dayKey: string): void;
  /** 落到最终姿态（绽放/枯萎），并释放该次生长占用。 */
  settle(dayKey: string): void;
}

export interface GrowCallbacks {
  onState(state: GrowState): void;
  onFinished(dayKey: string, state: GrowState): void;
  onFailed(dayKey: string, reason: string): void;
}

function idleState(): GrowState {
  const state: GrowState = {
    dayKey: '',
    phase: 'idle',
    mode: 'full',
    progress: 0,
    manual: false
  };
  return state;
}

function idleClock(): GrowClock {
  const clock: GrowClock = {
    durationMs: 0,
    elapsedBeforePauseMs: 0,
    startedAtMs: 0,
    paused: true
  };
  return clock;
}

export class GrowthAnimator {
  private target: GrowTarget;
  private callbacks: GrowCallbacks;
  private growState: GrowState = idleState();
  private clock: GrowClock = idleClock();
  private timerId: number = -1;

  constructor(target: GrowTarget, callbacks: GrowCallbacks) {
    this.target = target;
    this.callbacks = callbacks;
  }

  /**
   * 开始一段生长。
   * - full：clamp 后的完整仪式，阻断输入；
   * - stage：调用方已先 setPose 起始姿态，这里只按 duration 推进 0→1，不阻断输入。
   *   stage 的 prev/next 可选：省略时按 0→0（=1200ms 下限）处理。
   */
  begin(dayKey: string, mode: GrowMode, prevStage: number = 0, nextStage: number = 0): Promise<void> {
    this.stopTimer();
    let durationMs: number = transitionDuration(prevStage, nextStage);
    let manual: boolean = mode === 'stage';
    if (mode === 'full') {
      const clipMs: number = this.target.clipDurationMs(dayKey);
      durationMs = clampGrowDuration(clipMs);
      if (clipMs <= 0) {
        manual = true;
      } else if (!this.target.playClip(dayKey)) {
        manual = true;
      }
    }
    const clock: GrowClock = {
      durationMs: durationMs,
      elapsedBeforePauseMs: 0,
      startedAtMs: Date.now(),
      paused: false
    };
    this.clock = clock;
    this.growState = {
      dayKey: dayKey,
      phase: 'playing',
      mode: mode,
      progress: 0,
      manual: manual
    };
    if (manual) {
      this.target.setPose(dayKey, 0);
    }
    this.emitState();
    this.startTimer();
    return Promise.resolve();
  }

  /** 切后台/失焦暂停（reason 供调用方语义标注）；elapsedBeforePauseMs 只累计前台播放时间。full 仍阻断输入。 */
  pause(_reason: string): void {
    if (this.growState.phase !== 'playing') {
      return;
    }
    const nowMs: number = Date.now();
    const progress: number = progressOf(this.clock, nowMs);
    this.growState.progress = progress;
    this.clock.elapsedBeforePauseMs = progress * this.clock.durationMs;
    this.clock.startedAtMs = 0;
    this.clock.paused = true;
    this.growState.phase = 'paused';
    if (!this.growState.manual && this.growState.mode === 'full') {
      this.target.pauseClip(this.growState.dayKey);
    }
    this.stopTimer();
    this.emitState();
  }

  /** 回前台从暂停点继续，不重播。 */
  resume(nowMs: number): void {
    if (this.growState.phase !== 'paused') {
      return;
    }
    const dayKey: string = this.growState.dayKey;
    const savedProgress: number = progressOf(this.clock, nowMs);
    this.growState.phase = 'playing';
    this.growState.progress = savedProgress;
    this.clock.paused = false;
    this.clock.startedAtMs = nowMs;
    if (this.growState.manual) {
      this.target.setPose(dayKey, savedProgress);
    } else {
      this.target.seekClip(dayKey, savedProgress);
      this.target.resumeClip(dayKey);
    }
    this.startTimer();
    this.emitState();
  }

  /** 时钟推进：更新进度、manual 写姿态、完成/看门狗判定。 */
  tick(nowMs: number): void {
    if (this.growState.phase !== 'playing') {
      return;
    }
    const elapsedMs: number = this.clock.elapsedBeforePauseMs +
      Math.max(0, nowMs - this.clock.startedAtMs);
    if (elapsedMs > this.clock.durationMs + WATCHDOG_GRACE_MS) {
      this.fail();
      return;
    }
    const progress: number = progressOf(this.clock, nowMs);
    this.growState.progress = progress;
    if (this.growState.manual) {
      this.target.setPose(this.growState.dayKey, progress);
    }
    if (progress >= 1) {
      this.complete();
      return;
    }
    this.emitState();
  }

  state(): GrowState {
    const snapshot: GrowState = {
      dayKey: this.growState.dayKey,
      phase: this.growState.phase,
      mode: this.growState.mode,
      progress: this.growState.progress,
      manual: this.growState.manual
    };
    return snapshot;
  }

  /** full 仪式在 playing/paused 期间不可跳过；stage 过渡不阻断。 */
  isBlocking(): boolean {
    if (this.growState.mode !== 'full') {
      return false;
    }
    return this.growState.phase === 'playing' || this.growState.phase === 'paused';
  }

  /** 释放定时器；重复调用安全。 */
  dispose(): void {
    this.stopTimer();
    this.clock = idleClock();
    this.growState = idleState();
  }

  private complete(): void {
    const dayKey: string = this.growState.dayKey;
    if (this.growState.manual) {
      this.target.setPose(dayKey, 1);
    }
    this.growState.progress = 1;
    this.growState.phase = 'finished';
    this.stopTimer();
    this.target.settle(dayKey);
    const snapshot: GrowState = this.state();
    this.callbacks.onState(snapshot);
    this.callbacks.onFinished(dayKey, snapshot);
  }

  /** 看门狗超时：失败不等于完成，不调 settle。 */
  private fail(): void {
    const dayKey: string = this.growState.dayKey;
    this.growState.phase = 'failed';
    this.stopTimer();
    this.emitState();
    this.callbacks.onFailed(dayKey, ERR_GROW_FAILED);
  }

  private emitState(): void {
    this.callbacks.onState(this.state());
  }

  private startTimer(): void {
    if (this.timerId >= 0) {
      return;
    }
    this.timerId = setInterval(() => {
      this.tick(Date.now());
    }, TICK_MS);
  }

  private stopTimer(): void {
    if (this.timerId >= 0) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
  }
}
