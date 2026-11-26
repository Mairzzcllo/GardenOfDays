// 纯 TS 领域函数：文本与流水上限清洗。不得 import ArkUI/3D/Preferences。
import { LEDGER_MAX_ENTRIES, NOTE_MAX_LENGTH, WalletEntry } from '../data/Dto';

/** 备注归一：去首尾空白、折行为单空格、按码点截断到 100 字符（不切开代理对）。 */
export function normalizeNote(note: string): string {
  if (typeof note !== 'string') {
    return '';
  }
  const singleLine: string = note.replace(/[\r\n\t]+/g, ' ').trim();
  return truncateByCodePoint(singleLine, NOTE_MAX_LENGTH);
}

function truncateByCodePoint(text: string, max: number): string {
  let count: number = 0;
  let index: number = 0;
  while (index < text.length && count < max) {
    const code: number = text.charCodeAt(index);
    const paired: boolean =
      code >= 0xd800 &&
      code <= 0xdbff &&
      index + 1 < text.length &&
      text.charCodeAt(index + 1) >= 0xdc00 &&
      text.charCodeAt(index + 1) <= 0xdfff;
    index += paired ? 2 : 1;
    count += 1;
  }
  return text.slice(0, index);
}

/**
 * 只保留最近 max 条流水；不修改入参数组。
 * 首次赠送 `starter` 永不被裁剪，否则长期运行后会被误判为“未赠送”而重复发奖。
 */
export function trimLedger(ledger: WalletEntry[], max: number = LEDGER_MAX_ENTRIES): WalletEntry[] {
  const out: WalletEntry[] = [];
  if (!Array.isArray(ledger)) {
    return out;
  }
  const limit: number = Number.isInteger(max) && max >= 0 ? max : LEDGER_MAX_ENTRIES;
  if (limit === 0) {
    return out;
  }
  let starter: WalletEntry | null = null;
  const rest: WalletEntry[] = [];
  for (const item of ledger) {
    if (starter === null && item.reason === 'starter') {
      starter = { at: item.at, delta: item.delta, reason: item.reason };
    } else {
      rest.push(item);
    }
  }
  const keep: number = starter === null ? limit : limit - 1;
  const start: number = rest.length > keep ? rest.length - keep : 0;
  if (starter !== null) {
    out.push(starter);
  }
  for (let i: number = start; i < rest.length; i++) {
    const item: WalletEntry = rest[i];
    out.push({ at: item.at, delta: item.delta, reason: item.reason });
  }
  return out;
}
