/**
 * AI 回顾数据契约：设置与生成产物。
 * 与业务记录分键存储（god:ai_settings / god:ai_reviews），不进入数据备份 ZIP：
 * API Key 属于设备级凭证，回顾产物是派生结果，都不应随备份跨设备复制。
 */
export type ReviewKind = 'month' | 'year';
export type ReviewTone = 'gentle' | 'direct' | 'witty';
export type ReviewLength = 'one' | 'long';

export interface AiSettings {
  /** 用户自带的 API Key；空串表示未添加。 */
  apiKey: string;
  tone: ReviewTone;
  length: ReviewLength;
  /** OpenAI 兼容的 chat/completions 端点；默认 DeepSeek。 */
  endpoint: string;
  model: string;
}

export interface ReviewSection {
  heading: string;
  body: string;
}

export interface ReviewQuote {
  dateKey: string;
  text: string;
  flowerName: string;
}

export interface AiReview {
  /** `2026-12` 或 `2026`。 */
  scope: string;
  kind: ReviewKind;
  title: string;
  lede: string;
  sections: ReviewSection[];
  quote: ReviewQuote | null;
  flowerName: string;
  keywords: string[];
  closing: string;
  tone: ReviewTone;
  length: ReviewLength;
  generatedAt: number;
  sourceDays: number;
  /** 参与生成的记录日期（依据面板用）。 */
  sourceKeys: string[];
  quotedKeys: string[];
}

export const REVIEW_TONES: ReviewTone[] = ['gentle', 'direct', 'witty'];
export const REVIEW_LENGTHS: ReviewLength[] = ['one', 'long'];

export const DEFAULT_AI_ENDPOINT: string = 'https://api.deepseek.com/chat/completions';
export const DEFAULT_AI_MODEL: string = 'deepseek-chat';

/** 月度回顾最少记录天数；不足时给「数据不足」态而不是硬写。 */
export const REVIEW_MIN_MONTH_DAYS: number = 3;
/** 年度回顾最少有记录的月份数。 */
export const REVIEW_MIN_YEAR_MONTHS: number = 3;
/** 本地最多保留的回顾篇数，超出丢弃最旧。 */
export const REVIEW_MAX_KEPT: number = 24;

/** 单段正文与整篇的字符上限，用于裁剪模型输出。 */
export const REVIEW_TITLE_MAX: number = 24;
export const REVIEW_LEDE_MAX: number = 80;
export const REVIEW_SECTION_BODY_MAX: number = 240;
export const REVIEW_CLOSING_MAX: number = 60;
export const REVIEW_SECTIONS_MAX: number = 3;
export const REVIEW_KEYWORDS_MAX: number = 3;
/** API Key 允许的最大长度，防止误粘贴整段 JSON。 */
export const API_KEY_MAX_LENGTH: number = 200;

export function createDefaultAiSettings(): AiSettings {
  return {
    apiKey: '',
    tone: 'gentle',
    length: 'one',
    endpoint: DEFAULT_AI_ENDPOINT,
    model: DEFAULT_AI_MODEL
  };
}

export function isReviewTone(value: string): boolean {
  return REVIEW_TONES.indexOf(value as ReviewTone) >= 0;
}

export function isReviewLength(value: string): boolean {
  return REVIEW_LENGTHS.indexOf(value as ReviewLength) >= 0;
}

/** 清洗 API Key：去空白与换行，长度截断。 */
export function sanitizeApiKey(raw: string): string {
  if (raw.length === 0) {
    return '';
  }
  const trimmed: string = raw.replace(/\s+/g, '').trim();
  return trimmed.length > API_KEY_MAX_LENGTH ? trimmed.substring(0, API_KEY_MAX_LENGTH) : trimmed;
}

export function sanitizeAiSettings(input: AiSettings, fallback: AiSettings): AiSettings {
  const endpoint: string = input.endpoint.trim().length > 0 ? input.endpoint.trim() : fallback.endpoint;
  const model: string = input.model.trim().length > 0 ? input.model.trim() : fallback.model;
  return {
    apiKey: sanitizeApiKey(input.apiKey),
    tone: isReviewTone(input.tone) ? input.tone : fallback.tone,
    length: isReviewLength(input.length) ? input.length : fallback.length,
    endpoint: endpoint,
    model: model
  };
}

export function copyAiSettings(input: AiSettings): AiSettings {
  return {
    apiKey: input.apiKey,
    tone: input.tone,
    length: input.length,
    endpoint: input.endpoint,
    model: input.model
  };
}

export function copyReview(input: AiReview): AiReview {
  const sections: ReviewSection[] = [];
  for (const section of input.sections) {
    sections.push({ heading: section.heading, body: section.body });
  }
  const quote: ReviewQuote | null = input.quote === null ? null : {
    dateKey: input.quote.dateKey,
    text: input.quote.text,
    flowerName: input.quote.flowerName
  };
  return {
    scope: input.scope,
    kind: input.kind,
    title: input.title,
    lede: input.lede,
    sections: sections,
    quote: quote,
    flowerName: input.flowerName,
    keywords: input.keywords.slice(),
    closing: input.closing,
    tone: input.tone,
    length: input.length,
    generatedAt: input.generatedAt,
    sourceDays: input.sourceDays,
    sourceKeys: input.sourceKeys.slice(),
    quotedKeys: input.quotedKeys.slice()
  };
}
