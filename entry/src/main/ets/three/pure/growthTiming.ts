/**
 * M3 生长时序纯逻辑（docs/M3-花园与生长接口.md §7.1）。
 * 纯 TS：不 import @kit.*，不读系统时间；所有时间均由调用方传入。
 */
import { DayRecord } from '../../data/Dto';

/** 完整生长仪式时长门禁。 */
export const GROW_MIN_MS: number = 3000;
export const GROW_MAX_MS: number = 5000;
/** 同日阶段推进时长门禁。 */
export const STAGE_MIN_MS: number = 1200;
export const STAGE_MAX_MS: number = 1800;

/** clip 时长缺失/非法时的兜底，落在 3000–5000 中点。 */
const GROW_FALLBACK_MS: number = 4000;

/** 生长时钟：elapsedBeforePauseMs 只累计前台播放时间；paused 时冻结。 */
export interface GrowClock {
  durationMs: number;
  elapsedBeforePauseMs: number;
  startedAtMs: number;
  paused: boolean;
}

/** 把 clip 时长钳到 3000–5000ms；非有限值或 <=0 取 4000ms。 */
export function clampGrowDuration(clipMs: number): number {
  if (!Number.isFinite(clipMs) || clipMs <= 0) {
    return GROW_FALLBACK_MS;
  }
  if (clipMs < GROW_MIN_MS) {
    return GROW_MIN_MS;
  }
  if (clipMs > GROW_MAX_MS) {
    return GROW_MAX_MS;
  }
  return clipMs;
}

/**
 * 阶段过渡时长：1200 + 600 × min(1, |Δ|/4)，四舍五入到整 ms。
 * 相同阶段 → 1200ms；跨 4 档 → 1800ms。
 */
export function transitionDuration(prevStage: number, nextStage: number): number {
  const delta: number = Math.abs(nextStage - prevStage);
  if (!Number.isFinite(delta)) {
    return STAGE_MIN_MS;
  }
  const ratio: number = Math.min(1, delta / 4);
  return Math.round(STAGE_MIN_MS + (STAGE_MAX_MS - STAGE_MIN_MS) * ratio);
}

/** 当前进度 0..1；暂停时冻结在 elapsedBeforePauseMs，超时钳到 1。 */
export function progressOf(clock: GrowClock, nowMs: number): number {
  if (!Number.isFinite(clock.durationMs) || clock.durationMs <= 0) {
    return 0;
  }
  let elapsedMs: number = clock.elapsedBeforePauseMs;
  if (!clock.paused) {
    elapsedMs += Math.max(0, nowMs - clock.startedAtMs);
  }
  if (!Number.isFinite(elapsedMs)) {
    return 0;
  }
  if (elapsedMs <= 0) {
    return 0;
  }
  if (elapsedMs >= clock.durationMs) {
    return 1;
  }
  return elapsedMs / clock.durationMs;
}

/** 冷启动不重播完整仪式：持久化记录直接按 stage/status 落姿态。 */
export function shouldReplayOnColdStart(_record: DayRecord): boolean {
  return false;
}
