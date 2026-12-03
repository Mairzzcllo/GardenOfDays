import { describe, expect, it } from 'vitest';
import { normalizeNote, trimLedger } from '../../entry/src/main/ets/domain/text';

describe('normalizeNote', () => {
  it('去首尾空白并折行为单空格', () => {
    expect(normalizeNote('  今天 很好  ')).toBe('今天 很好');
    expect(normalizeNote('第一行\n第二行')).toBe('第一行 第二行');
    expect(normalizeNote('a\r\nb\rc\td')).toBe('a b c d');
  });

  it('空串与纯空白归一为空串', () => {
    expect(normalizeNote('')).toBe('');
    expect(normalizeNote('   \n\t ')).toBe('');
  });

  it('超过 200 字符截断到上限', () => {
    expect(normalizeNote('x'.repeat(240)).length).toBe(200);
    expect(normalizeNote('x'.repeat(200))).toBe('x'.repeat(200));
  });

  it('按码点截断，不切开代理对（emoji）', () => {
    const emoji = '🌻';
    const out = normalizeNote(emoji.repeat(240));
    expect(Array.from(out).length).toBe(200);
    expect(out).toBe(emoji.repeat(200));
    expect(out.length).toBe(400);
  });

  it('非字符串输入回落空串', () => {
    expect(normalizeNote(42 as unknown as string)).toBe('');
    expect(normalizeNote(null as unknown as string)).toBe('');
  });
});

describe('trimLedger', () => {
  it('不足上限时原样复制', () => {
    const ledger = [{ at: 1, delta: -1, reason: 'a' }];
    const out = trimLedger(ledger);
    expect(out).toEqual(ledger);
    expect(out).not.toBe(ledger);
    expect(out[0]).not.toBe(ledger[0]);
  });

  it('超过下限时保留最近 N 条', () => {
    const ledger = [];
    for (let i = 0; i < 10; i++) {
      ledger.push({ at: i, delta: 1, reason: `r${i}` });
    }
    const out = trimLedger(ledger, 3);
    expect(out.map((item) => item.at)).toEqual([7, 8, 9]);
  });

  it('默认上限 200 条', () => {
    const ledger = [];
    for (let i = 0; i < 250; i++) {
      ledger.push({ at: i, delta: 1, reason: 'r' });
    }
    const out = trimLedger(ledger);
    expect(out.length).toBe(200);
    expect(out[0].at).toBe(50);
    expect(out[199].at).toBe(249);
  });

  it('starter 永不被裁剪，保证赠送幂等', () => {
    const ledger = [{ at: 0, delta: 3, reason: 'starter' }];
    for (let i = 1; i < 205; i++) {
      ledger.push({ at: i, delta: 1, reason: `r${i}` });
    }
    const out = trimLedger(ledger, 200);
    expect(out.length).toBe(200);
    expect(out[0].reason).toBe('starter');
    expect(out[1].at).toBe(6);
    expect(out[199].at).toBe(204);
    expect(trimLedger(ledger, 1).map((item) => item.reason)).toEqual(['starter']);
  });

  it('非法上限回落默认值，非数组输入返回空数组', () => {
    const ledger = [{ at: 1, delta: 1, reason: 'a' }];
    expect(trimLedger(ledger, -1)).toEqual(ledger);
    expect(trimLedger(ledger, 1.5)).toEqual(ledger);
    expect(trimLedger(null as unknown as never[])).toEqual([]);
  });

  it('上限 0 返回空数组', () => {
    const ledger = [{ at: 1, delta: 1, reason: 'a' }];
    expect(trimLedger(ledger, 0)).toEqual([]);
  });
});
