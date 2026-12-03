// 纯逻辑：已生成回顾列表的行装配。可被 Vitest 覆盖，不 import @kit.*。
import { AiReview } from '../../../data/AiDto';

export interface ReviewRow {
  scope: string;
  kind: string;
  label: string;
  title: string;
  dateText: string;
}

/** `2026-12` → `12 月`；`2026` → `2026 年`。 */
export function reviewRowLabel(scope: string, kind: string): string {
  if (kind === 'year') {
    return `${scope} 年`;
  }
  if (scope.length < 7) {
    return scope;
  }
  const month: number = Number(scope.substring(5, 7));
  return `${month} 月`;
}

/** 行首的类型胶囊：月度 / 年度。 */
export function reviewKindLabel(kind: string): string {
  return kind === 'year' ? '年度' : '月度';
}

export function reviewDateText(generatedAt: number): string {
  if (generatedAt <= 0) {
    return '';
  }
  const date: Date = new Date(generatedAt);
  return `${date.getMonth() + 1} 月 ${date.getDate()} 日`;
}

/** 已生成的回顾，按生成时间倒序；标题取 AI 写的那句。 */
export function buildReviewRows(reviews: AiReview[]): ReviewRow[] {
  const sorted: AiReview[] = reviews.slice().sort((a: AiReview, b: AiReview) =>
    b.generatedAt - a.generatedAt);
  const rows: ReviewRow[] = [];
  for (const review of sorted) {
    rows.push({
      scope: review.scope,
      kind: review.kind,
      label: reviewRowLabel(review.scope, review.kind),
      title: review.title,
      dateText: reviewDateText(review.generatedAt)
    });
  }
  return rows;
}

/** 列表副标题：`6 篇 · 只保存在这台设备上`。 */
export function reviewListCaption(count: number): string {
  return `${count} 篇 · 只保存在这台设备上`;
}
