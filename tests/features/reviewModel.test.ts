import { describe, expect, it } from 'vitest';
import type { AiReview } from '../../entry/src/main/ets/data/AiDto';
import {
  buildReviewRows,
  reviewDateText,
  reviewListCaption,
  reviewRowLabel
} from '../../entry/src/main/ets/features/review/pure/reviewModel';

function review(scope: string, kind: 'month' | 'year', generatedAt: number): AiReview {
  return {
    scope,
    kind,
    title: `${scope} 的标题`,
    lede: '',
    sections: [{ heading: '节奏', body: '正文' }],
    quote: null,
    flowerName: '白雏菊',
    keywords: [],
    closing: '',
    tone: 'gentle',
    length: 'one',
    generatedAt,
    sourceDays: 3,
    sourceKeys: [],
    quotedKeys: []
  };
}

describe('reviewModel', () => {
  it('月份与年份的行标签', () => {
    expect(reviewRowLabel('2026-12', 'month')).toBe('12 月');
    expect(reviewRowLabel('2026-01', 'month')).toBe('1 月');
    expect(reviewRowLabel('2026', 'year')).toBe('2026 年');
  });

  it('生成日期按本地时区格式化', () => {
    const at: number = new Date(2026, 11, 14, 9, 0, 0).getTime();
    expect(reviewDateText(at)).toBe('12 月 14 日');
    expect(reviewDateText(0)).toBe('');
  });

  it('列表按 scope 倒序（新的在前）', () => {
    const rows = buildReviewRows([
      review('2026-10', 'month', 10),
      review('2026-12', 'month', 30),
      review('2026', 'year', 20)
    ]);
    expect(rows.map((row) => row.scope)).toEqual(['2026-12', '2026', '2026-10']);
    expect(rows[0].label).toBe('12 月');
    expect(rows[1].kind).toBe('year');
  });

  it('列表副标题带篇数', () => {
    expect(reviewListCaption(0)).toBe('0 篇 · 只保存在这台设备上');
    expect(reviewListCaption(6)).toContain('6 篇');
  });
});
