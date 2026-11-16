import { describe, expect, it } from 'vitest';
import { fertilizerCostForGap } from '../../entry/src/main/ets/domain/fertilizer';

describe('fertilizerCostForGap', () => {
  it('1–3 天：1 个花肥', () => {
    expect(fertilizerCostForGap(1)).toBe(1);
    expect(fertilizerCostForGap(2)).toBe(1);
    expect(fertilizerCostForGap(3)).toBe(1);
  });

  it('4–7 天：2 个花肥', () => {
    expect(fertilizerCostForGap(4)).toBe(2);
    expect(fertilizerCostForGap(5)).toBe(2);
    expect(fertilizerCostForGap(6)).toBe(2);
    expect(fertilizerCostForGap(7)).toBe(2);
  });

  it('8–30 天：3 个花肥', () => {
    expect(fertilizerCostForGap(8)).toBe(3);
    expect(fertilizerCostForGap(15)).toBe(3);
    expect(fertilizerCostForGap(29)).toBe(3);
    expect(fertilizerCostForGap(30)).toBe(3);
  });

  it('30 天以上：5 个花肥', () => {
    expect(fertilizerCostForGap(31)).toBe(5);
    expect(fertilizerCostForGap(32)).toBe(5);
    expect(fertilizerCostForGap(365)).toBe(5);
    expect(fertilizerCostForGap(10000)).toBe(5);
  });

  it('阶梯边界 3/4、7/8、30/31 精确切换', () => {
    expect([3, 4, 7, 8, 30, 31].map((d: number) => fertilizerCostForGap(d))).toEqual([
      1, 2, 2, 3, 3, 5
    ]);
  });

  it('成本随天数非递减，且只取 1/2/3/5 四档', () => {
    const allowed: number[] = [1, 2, 3, 5];
    let previous: number = 1;
    for (let days: number = 1; days <= 400; days++) {
      const cost: number = fertilizerCostForGap(days);
      expect(allowed).toContain(cost);
      expect(cost).toBeGreaterThanOrEqual(previous);
      previous = cost;
    }
  });

  it('0 天与负数抛 RangeError', () => {
    expect(() => fertilizerCostForGap(0)).toThrow(RangeError);
    expect(() => fertilizerCostForGap(-1)).toThrow(RangeError);
    expect(() => fertilizerCostForGap(-30)).toThrow(RangeError);
  });

  it('非整数抛 RangeError', () => {
    expect(() => fertilizerCostForGap(1.5)).toThrow(RangeError);
    expect(() => fertilizerCostForGap(3.0001)).toThrow(RangeError);
    expect(() => fertilizerCostForGap(30.5)).toThrow(RangeError);
    expect(() => fertilizerCostForGap(Number.NaN)).toThrow(RangeError);
  });

  it('非有限数抛 RangeError', () => {
    expect(() => fertilizerCostForGap(Number.POSITIVE_INFINITY)).toThrow(RangeError);
    expect(() => fertilizerCostForGap(Number.NEGATIVE_INFINITY)).toThrow(RangeError);
  });

  it('错误信息明确指出非法 gap', () => {
    expect(() => fertilizerCostForGap(0)).toThrow(/Invalid gap "0": expected at least 1 day/);
    expect(() => fertilizerCostForGap(2.5)).toThrow(/expected an integer number of days/);
  });

  it('运行时非 number 输入同样拒绝', () => {
    expect(() => fertilizerCostForGap('4' as unknown as number)).toThrow(RangeError);
    expect(() => fertilizerCostForGap(null as unknown as number)).toThrow(RangeError);
    expect(() => fertilizerCostForGap(undefined as unknown as number)).toThrow(RangeError);
  });
});
