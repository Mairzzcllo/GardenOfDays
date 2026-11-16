// 纯 TS 领域函数：花肥阶梯成本。不得 import ArkUI/3D/Preferences。

/**
 * 断签间隔天数（gap）对应的花肥成本。
 * 1–3 天 = 1；4–7 天 = 2；8–30 天 = 3；>30 天 = 5。
 * gap 必须为 >= 1 的整数，否则抛出 RangeError。
 */
export function fertilizerCostForGap(days: number): number {
  if (typeof days !== 'number' || !Number.isFinite(days) || !Number.isInteger(days)) {
    throw new RangeError(`Invalid gap "${String(days)}": expected an integer number of days`);
  }
  if (days < 1) {
    throw new RangeError(`Invalid gap "${days}": expected at least 1 day`);
  }
  if (days <= 3) {
    return 1;
  }
  if (days <= 7) {
    return 2;
  }
  if (days <= 30) {
    return 3;
  }
  return 5;
}
