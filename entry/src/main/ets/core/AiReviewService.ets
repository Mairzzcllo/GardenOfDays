/**
 * AI 回顾服务：把「记录 → 事实 → 提示词 → HTTP → 校验 → 落库」串起来。
 * UI 只拿 ReviewResult，不接触 http 与 Key。
 */
import { http } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AiReview, AiSettings, ReviewKind } from '../data/AiDto';
import { IDataRepository } from '../data/RepositoryPort';
import {
  ParseOutcome,
  ReviewFacts,
  ReviewPrompt,
  buildMonthFacts,
  buildReviewPrompt,
  buildYearFacts,
  factsReady,
  parseAiReview,
  readinessHint
} from '../domain/aiReview';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';
const CONNECT_TIMEOUT_MS: number = 15000;
const READ_TIMEOUT_MS: number = 60000;

export class ReviewStatus {
  static readonly OK: string = 'ok';
  static readonly NO_KEY: string = 'no-key';
  static readonly THIN: string = 'thin';
  static readonly NETWORK: string = 'network';
  static readonly HTTP: string = 'http';
  static readonly PARSE: string = 'parse';
}

export interface ReviewResult {
  status: string;
  review: AiReview | null;
  facts: ReviewFacts;
  /** 人话错误说明；OK 时为空。 */
  message: string;
}

interface ChatMessage {
  role: string;
  content: string;
}

interface JsonFormat {
  type: string;
}

interface ChatBody {
  model: string;
  messages: ChatMessage[];
  temperature: number;
  max_tokens: number;
  response_format: JsonFormat;
}

class HttpOutcome {
  ok: boolean = false;
  status: number = 0;
  body: string = '';
  error: string = '';
}

function factsFor(repo: IDataRepository, kind: ReviewKind, scope: string): ReviewFacts {
  const records = repo.listDays();
  if (kind === 'year') {
    return buildYearFacts(records, scope);
  }
  return buildMonthFacts(records, scope);
}

export class AiReviewService {
  /** 只算事实，不联网；用于页面先出数字与「数据不足」判断。 */
  static loadFacts(repo: IDataRepository, kind: ReviewKind, scope: string): ReviewFacts {
    return factsFor(repo, kind, scope);
  }

  static readinessMessage(facts: ReviewFacts): string {
    return readinessHint(facts);
  }

  static async generate(repo: IDataRepository, kind: ReviewKind, scope: string,
    nowMs: number): Promise<ReviewResult> {
    const facts: ReviewFacts = factsFor(repo, kind, scope);
    const settings: AiSettings = repo.getAiSettings();
    if (settings.apiKey.length === 0) {
      return { status: ReviewStatus.NO_KEY, review: null, facts: facts, message: '还没添加 API Key' };
    }
    if (!factsReady(facts)) {
      return {
        status: ReviewStatus.THIN,
        review: null,
        facts: facts,
        message: readinessHint(facts)
      };
    }

    const prompt: ReviewPrompt = buildReviewPrompt(facts, settings.tone, settings.length);
    const outcome: HttpOutcome = await AiReviewService.requestCompletion(settings, prompt);
    if (!outcome.ok) {
      hilog.error(DOMAIN, TAG, '[GOD] review http failed status=%{public}d err=%{public}s',
        outcome.status, outcome.error);
      return {
        status: outcome.status === 0 ? ReviewStatus.NETWORK : ReviewStatus.HTTP,
        review: null,
        facts: facts,
        message: AiReviewService.httpMessage(outcome.status, outcome.error)
      };
    }

    const content: string = AiReviewService.extractContent(outcome.body);
    if (content.length === 0) {
      return { status: ReviewStatus.PARSE, review: null, facts: facts, message: '返回内容为空' };
    }
    const parsed: ParseOutcome = parseAiReview(content, facts, settings.tone, settings.length, nowMs);
    if (parsed.review === null) {
      hilog.error(DOMAIN, TAG, '[GOD] review parse failed reason=%{public}s', parsed.reason);
      return { status: ReviewStatus.PARSE, review: null, facts: facts, message: '回顾格式不对' };
    }
    await repo.saveReview(parsed.review);
    hilog.info(DOMAIN, TAG, '[GOD] review saved scope=%{public}s sections=%{public}d',
      parsed.review.scope, parsed.review.sections.length);
    return { status: ReviewStatus.OK, review: parsed.review, facts: facts, message: '' };
  }

  private static async requestCompletion(settings: AiSettings, prompt: ReviewPrompt): Promise<HttpOutcome> {
    const request = http.createHttp();
    const systemMessage: ChatMessage = { role: 'system', content: prompt.system };
    const userMessage: ChatMessage = { role: 'user', content: prompt.user };
    const messages: ChatMessage[] = [systemMessage, userMessage];
    const format: JsonFormat = { type: 'json_object' };
    const body: ChatBody = {
      model: settings.model,
      messages: messages,
      temperature: 0.75,
      max_tokens: 900,
      response_format: format
    };
    const headers: Record<string, string> = {
      'Content-Type': 'application/json',
      'Authorization': `Bearer ${settings.apiKey}`
    };
    const options: http.HttpRequestOptions = {
      method: http.RequestMethod.POST,
      header: headers,
      extraData: JSON.stringify(body),
      expectDataType: http.HttpDataType.STRING,
      connectTimeout: CONNECT_TIMEOUT_MS,
      readTimeout: READ_TIMEOUT_MS
    };
    const outcome: HttpOutcome = new HttpOutcome();
    try {
      const response = await request.request(settings.endpoint, options);
      outcome.status = response.responseCode;
      outcome.ok = response.responseCode >= 200 && response.responseCode < 300;
      const raw: Object = response.result;
      outcome.body = typeof raw === 'string' ? raw as string : '';
      if (!outcome.ok && outcome.body.length === 0) {
        outcome.error = `HTTP ${response.responseCode}`;
      }
    } catch (err) {
      outcome.ok = false;
      outcome.status = 0;
      outcome.error = (err as Error).message;
    } finally {
      request.destroy();
    }
    return outcome;
  }

  /** OpenAI 兼容返回：choices[0].message.content。 */
  private static extractContent(body: string): string {
    if (body.length === 0) {
      return '';
    }
    try {
      const parsed: Object | null = JSON.parse(body) as Object | null;
      if (parsed === null || typeof parsed !== 'object') {
        return '';
      }
      const bag: Record<string, Object> = parsed as Record<string, Object>;
      const choices: Object = bag['choices'];
      if (!Array.isArray(choices)) {
        return '';
      }
      const items: Object[] = choices as Object[];
      if (items.length === 0) {
        return '';
      }
      const first: Object = items[0];
      if (first === null || typeof first !== 'object') {
        return '';
      }
      const choiceBag: Record<string, Object> = first as Record<string, Object>;
      const message: Object = choiceBag['message'];
      if (message === null || message === undefined || typeof message !== 'object') {
        return '';
      }
      const messageBag: Record<string, Object> = message as Record<string, Object>;
      const content: Object = messageBag['content'];
      return typeof content === 'string' ? content as string : '';
    } catch (err) {
      return '';
    }
  }

  private static httpMessage(status: number, error: string): string {
    if (status === 401 || status === 403) {
      return 'Key 无效或没有权限';
    }
    if (status === 429) {
      return '请求太频繁，等一会儿再试';
    }
    if (status >= 500) {
      return '服务商暂时不可用';
    }
    if (status === 0) {
      return error.length > 0 ? `网络不通：${error}` : '网络不通';
    }
    return `请求失败（HTTP ${status}）`;
  }
}
