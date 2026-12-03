import { describe, expect, it } from 'vitest';
import type { DayRecord, DayStatus } from '../../entry/src/main/ets/data/Dto';
import type { ReviewTone } from '../../entry/src/main/ets/data/AiDto';
import {
  buildMonthFacts,
  buildReviewPrompt,
  buildYearFacts,
  evidenceGroups,
  extractJsonObject,
  factsPayload,
  factsReady,
  isKeyShapeValid,
  maskApiKey,
  parseAiReview,
  quoteIsGrounded,
  readinessHint,
  staticRecap
} from '../../entry/src/main/ets/domain/aiReview';

function record(dateKey: string, status: DayStatus, flowerId: string = 'daisy', note: string = ''): DayRecord {
  return {
    dateKey,
    mode: 'checkin',
    stage: 4,
    status,
    flowerId,
    colorId: 'amber',
    habitIds: [],
    taskIds: [],
    totalCount: 0,
    completedIds: [],
    moodId: null,
    note,
    createdAt: 0,
    updatedAt: 0
  };
}

const MONTH_RECORDS: DayRecord[] = [
  record('2026-12-01', 'bloomed', 'daisy'),
  record('2026-12-02', 'bloomed', 'tulip', '把月度报表收尾了，回家路上买了热豆浆。'),
  record('2026-12-03', 'withered', 'tulip', '加班到十点，只浇了水。'),
  record('2026-12-05', 'bloomed', 'daisy'),
  record('2026-12-06', 'repaired', 'cosmos', '补记：昨天的事今天补上。'),
  record('2026-11-30', 'bloomed', 'daisy')
];

describe('aiReview · facts', () => {
  it('按月聚合天数、状态与连续', () => {
    const facts = buildMonthFacts(MONTH_RECORDS, '2026-12');
    expect(facts.days).toBe(5);
    expect(facts.bloomed).toBe(4);
    expect(facts.withered).toBe(1);
    expect(facts.repaired).toBe(1);
    expect(facts.longestStreak).toBe(2);
    expect(facts.notes.length).toBe(3);
  });

  it('最常见的花按出现次数取第一', () => {
    const facts = buildMonthFacts(MONTH_RECORDS, '2026-12');
    expect(facts.topFlower).toBe('白雏菊');
    expect(facts.topFlowerCount).toBe(2);
  });

  it('不足 3 天判为数据不足', () => {
    const thin = buildMonthFacts([record('2026-12-01', 'bloomed')], '2026-12');
    expect(factsReady(thin)).toBe(false);
    expect(readinessHint(thin)).toContain('1 天');
    expect(factsReady(buildMonthFacts(MONTH_RECORDS, '2026-12'))).toBe(true);
  });

  it('年度按月计数、四季与活跃月份', () => {
    const year = buildYearFacts([
      record('2026-01-10', 'bloomed'),
      record('2026-01-11', 'bloomed'),
      record('2026-04-02', 'withered'),
      record('2026-12-01', 'bloomed')
    ], '2026');
    expect(year.monthDays[0]).toBe(2);
    expect(year.monthDays[3]).toBe(1);
    expect(year.monthsActive).toBe(3);
    // 冬季 = 12 月 + 1 月 + 2 月：1 月两天 + 12 月一天
    expect(year.seasonDays[0]).toBe(3);
    expect(factsReady(year)).toBe(true);
  });

  it('年度少于 3 个月时给提示', () => {
    const year = buildYearFacts([record('2026-01-10', 'bloomed')], '2026');
    expect(factsReady(year)).toBe(false);
    expect(readinessHint(year)).toContain('至少需要 3 个月');
  });

  it('送入模型的事实会截断备注并限量', () => {
    const long = '一'.repeat(80);
    const records: DayRecord[] = [];
    for (let i = 1; i <= 20; i++) {
      const day = i < 10 ? `0${i}` : `${i}`;
      records.push(record(`2026-12-${day}`, 'bloomed', 'daisy', long));
    }
    const payload = factsPayload(buildMonthFacts(records, '2026-12'));
    expect(payload.notes.length).toBe(12);
    expect(payload.notes[0].note.length).toBe(40);
  });
});

describe('aiReview · prompt & parse', () => {
  const facts = buildMonthFacts(MONTH_RECORDS, '2026-12');

  it('提示词包含语气规则与 JSON 结构', () => {
    const prompt = buildReviewPrompt(facts, 'witty', 'long');
    expect(prompt.system).toContain('只输出一个 JSON 对象');
    expect(prompt.system).toContain('幽默');
    expect(prompt.user).toContain('"sections"');
    expect(prompt.user).toContain('2026 年 12 月');
  });

  it('能从代码块里取出 JSON', () => {
    const raw = '好的，如下：\n```json\n{"a":1}\n```\n以上。';
    expect(extractJsonObject(raw)).toBe('{"a":1}');
  });

  it('正常输出可解析', () => {
    const raw = JSON.stringify({
      title: '十二月，你把日子种成了花',
      lede: '这个月你有 5 天种下了花。',
      sections: [
        { heading: '这个月的节奏', body: '月初到月中你几乎每天都会来。' },
        { heading: '开着的和谢了的', body: '白雏菊开了两次。' }
      ],
      quote: { dateKey: '2026-12-02', text: '回家路上买了热豆浆' },
      flowerName: '白雏菊',
      keywords: ['稳定的清晨', '白雏菊'],
      closing: '把每天种下，花园会记得。'
    });
    const out = parseAiReview(raw, facts, 'gentle', 'one', 1000);
    expect(out.review).not.toBeNull();
    expect(out.review?.title).toContain('十二月');
    expect(out.review?.quote?.dateKey).toBe('2026-12-02');
    expect(out.review?.quote?.flowerName).toBe('郁金香');
    expect(out.review?.generatedAt).toBe(1000);
    expect(out.review?.sourceDays).toBe(5);
  });

  it('引用必须能在当天备注里找到', () => {
    expect(quoteIsGrounded('回家路上买了热豆浆', '2026-12-02', facts)).toBe(true);
    expect(quoteIsGrounded('我升职了', '2026-12-02', facts)).toBe(false);
    expect(quoteIsGrounded('加班到十点', '2026-12-02', facts)).toBe(false);
  });

  it('编造的引用被丢弃，其余字段保留', () => {
    const raw = JSON.stringify({
      title: '十二月',
      lede: '导语',
      sections: [{ heading: '节奏', body: '正文' }],
      quote: { dateKey: '2026-12-03', text: '我去海边看了日出' }
    });
    const out = parseAiReview(raw, facts, 'gentle', 'one', 1);
    expect(out.review).not.toBeNull();
    expect(out.review?.quote).toBeNull();
    expect(out.review?.flowerName).toBe('白雏菊');
  });

  it('缺标题或缺段落视为解析失败', () => {
    expect(parseAiReview('{"title":"x"}', facts, 'gentle', 'one', 1).review).toBeNull();
    expect(parseAiReview('不是 JSON', facts, 'gentle', 'one', 1).review).toBeNull();
    expect(parseAiReview('```json\n{}\n```', facts, 'gentle', 'one', 1).reason).toBe('missing-fields');
  });

  it('超长字段被截断', () => {
    const raw = JSON.stringify({
      title: '标'.repeat(50),
      lede: '导'.repeat(200),
      sections: [{ heading: '小'.repeat(30), body: '正'.repeat(600) }],
      keywords: ['一', '二', '三', '四', '五']
    });
    const out = parseAiReview(raw, facts, 'gentle', 'one', 1);
    expect(out.review?.title.length).toBe(24);
    expect(out.review?.lede.length).toBe(80);
    expect(out.review?.sections[0].heading.length).toBe(10);
    expect(out.review?.sections[0].body.length).toBe(240);
    expect(out.review?.keywords.length).toBe(3);
  });
});

describe('aiReview · evidence & helpers', () => {
  const facts = buildMonthFacts(MONTH_RECORDS, '2026-12');

  it('依据分组给出引用 / 只取数字 / 未用到', () => {
    const raw = JSON.stringify({
      title: '十二月',
      lede: '导语',
      sections: [{ heading: '节奏', body: '正文' }],
      quote: { dateKey: '2026-12-02', text: '回家路上买了热豆浆' }
    });
    const out = parseAiReview(raw, facts, 'gentle', 'one', 1);
    const groups = evidenceGroups(out.review!, facts);
    expect(groups.quoted.length).toBe(1);
    expect(groups.quoted[0].dateKey).toBe('2026-12-02');
    expect(groups.numeric.length).toBe(4);
    expect(groups.unused).toBe(0);
  });

  it('Key 掩码与形态校验', () => {
    expect(maskApiKey('sk-1234567890abcdef')).toBe('····cdef');
    expect(maskApiKey('')).toBe('');
    expect(maskApiKey('short')).toBe('····');
    expect(isKeyShapeValid('sk-1234567890abcdef')).toBe(true);
    expect(isKeyShapeValid('abc')).toBe(false);
  });

  it('静态事实兜底三行', () => {
    const lines = staticRecap(facts);
    expect(lines[0]).toBe('5 天有记录，4 朵开了');
    expect(lines[1]).toBe('最长连续 2 天');
    expect(lines[2]).toContain('白雏菊');
  });

  it('语气参数被写进提示词', () => {
    const tones: ReviewTone[] = ['gentle', 'direct', 'witty'];
    for (const tone of tones) {
      const prompt = buildReviewPrompt(facts, tone, 'one');
      expect(prompt.system.length).toBeGreaterThan(50);
    }
  });
});
