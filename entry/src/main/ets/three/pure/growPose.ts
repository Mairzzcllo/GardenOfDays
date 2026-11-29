/**
 * 九种真实花没有统一命名的 `grow` 节点，生长用整体根节点缩放表达：
 * 从土壤处的小芽长到完整株高。旧占位雏菊仍走 `grow` clip / 姿态表。
 */
const SEED_SCALE: number = 0.08;
const GROWN_SCALE: number = 1.0;

/** t=0 返回 0.08，t=1 返回 1；越界夹到 0..1，非有限值按 0。 */
export function speciesGrowScale(t: number): number {
  const safe: number = Number.isFinite(t) ? t : 0;
  const clamped: number = safe < 0 ? 0 : (safe > 1 ? 1 : safe);
  return SEED_SCALE + (GROWN_SCALE - SEED_SCALE) * clamped;
}
