/**
 * 聚焦过渡纯逻辑：种花/进度/补救后的镜头推近时序。
 * 不 import @kit.*；由 Vitest 覆盖。
 *
 * 约束（M3 spike）：禁止 displaySync 每帧写相机；这里是 40ms/步的有限步进，
 * 由调用方用 setTimeout 驱动，可被手势/新聚焦/dispose 取消。
 */

/** 全景 → 今日花特写的默认过渡时长；放慢到 1.2s 让推近更平滑。 */
export const CAMERA_CLOSEUP_TWEEN_MS: number = 1200;
/** 单步间隔；1200ms / 40ms = 30 次相机写入。 */
export const CAMERA_TWEEN_STEP_MS: number = 40;

/** easeInOutCubic：起止都缓、中段快，端点固定为 0/1；非有限值返回 0。 */
export function easeInOutCubic(t: number): number {
  if (!Number.isFinite(t)) {
    return 0;
  }
  const clamped: number = t <= 0 ? 0 : (t >= 1 ? 1 : t);
  if (clamped < 0.5) {
    return 4 * clamped * clamped * clamped;
  }
  const inverse: number = -2 * clamped + 2;
  return 1 - (inverse * inverse * inverse) / 2;
}

/** 过渡采样步数：非法/<=0 返回 0（调用方走瞬时聚焦）。 */
export function cameraTweenStepCount(durationMs: number): number {
  if (!Number.isFinite(durationMs) || durationMs <= 0) {
    return 0;
  }
  return Math.max(1, Math.ceil(durationMs / CAMERA_TWEEN_STEP_MS));
}
