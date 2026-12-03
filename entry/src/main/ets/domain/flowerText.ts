// 纯 TS：花名/花色中文文案。不得 import @kit.*。
import { colorwayNameOf } from '../data/FlowerColorways';
import { flowerContentOf, FlowerContentDef } from '../data/FlowerDefs';

/** 语义色 → 中文名；mint/sage 是旧 12 色，仍给可读名，未知色回落色键。 */
export function flowerColorNameOf(colorId: string): string {
  if (colorId.length === 0) {
    return '原色';
  }
  if (colorId === 'mint') {
    return '薄荷';
  }
  if (colorId === 'sage') {
    return '鼠尾草';
  }
  const name: string = colorwayNameOf(colorId);
  return name === '原色' ? colorId : name;
}

/** `白雏菊 · 雾蓝`；花名与花色都可解释。 */
export function flowerTitleOf(flowerId: string, colorId: string): string {
  return `${flowerContentOf(flowerId).name} · ${flowerColorNameOf(colorId)}`;
}

export function flowerContent(flowerId: string): FlowerContentDef {
  return flowerContentOf(flowerId);
}

const WEEK_LABELS: string[] = ['日', '一', '二', '三', '四', '五', '六'];

/** `2026-12-01` → `12 月 1 日 · 周二`。 */
export function dayTitleOf(dayKey: string): string {
  const year: number = Number(dayKey.substring(0, 4));
  const month: number = Number(dayKey.substring(5, 7));
  const day: number = Number(dayKey.substring(8, 10));
  const date: Date = new Date(year, month - 1, day, 12, 0, 0, 0);
  return `${month} 月 ${day} 日 · 周${WEEK_LABELS[date.getDay()]}`;
}
