import { DialogManager, DialogOptions } from '../../core/DialogManager';
import { CatalogEntry } from '../../data/Dto';
import { toDayKey } from '../../domain/dateKey';
import { CatalogCardModel, describeUnlock } from './pure/catalogModel';

const LOCKED_TITLE_COMMON: string = '尚未解锁';
const CONFIRM_LABEL: string = '知道了';
const DATE_FALLBACK: string = '—';

function firstUnlockedText(entry: CatalogEntry | null): string {
  if (entry === null || entry.firstUnlockedAt <= 0) {
    return DATE_FALLBACK;
  }
  // 本地时区日期键：与记录/连续天数口径一致。
  return toDayKey(new Date(entry.firstUnlockedAt));
}

/** 详情正文：花语 + 解锁条件 + 首次解锁 + 三态/花色。 */
export function formatCatalogDetail(card: CatalogCardModel, entry: CatalogEntry | null): string {
  const lines: string[] = [];
  lines.push(`花语：${card.meaning}`);
  lines.push(`解锁条件：${describeUnlock(card.flowerId)}`);
  lines.push(`首次解锁：${firstUnlockedText(entry)}`);
  lines.push(card.planted ? `首次种到：${card.firstPlantedDayKey}` : '首次种到：—');
  if (card.colorNames.length > 0) {
    lines.push(`见过的颜色：${card.colorNames.join(' / ')}`);
  } else {
    lines.push('见过的颜色：—');
  }
  if (card.rareProgress !== null) {
    lines.push(`连续进度：${card.rareProgress.current} / ${card.rareProgress.target} 天`);
    lines.push(card.rareProgress.remaining > 0 ?
      `还差 ${card.rareProgress.remaining} 天` : '今天会开');
  }
  return lines.join('\n');
}

/** 稀有未解锁：可点看连续进度与获得路径（原型 07b）。 */
export function showCatalogRareHint(dialog: DialogManager, card: CatalogCardModel): boolean {
  const options: DialogOptions = new DialogOptions();
  options.key = `catalog-rare-${card.flowerId}`;
  options.title = card.name;
  options.message = formatCatalogDetail(card, null);
  options.primaryText = CONFIRM_LABEL;
  options.hasSecondary = false;
  options.dismissOnMask = true;
  return dialog.show(options);
}

/** 未解锁 common 点击：提示解锁条件（rare 不提供提示，调用方直接忽略）。 */
export function showCatalogLockedHint(dialog: DialogManager, card: CatalogCardModel): boolean {
  const options: DialogOptions = new DialogOptions();
  options.key = `catalog-locked-${card.flowerId}`;
  options.title = LOCKED_TITLE_COMMON;
  const hint: string = card.hint.length > 0 ? card.hint : describeUnlock(card.flowerId);
  options.message = `解锁条件：${hint}`;
  options.primaryText = CONFIRM_LABEL;
  options.hasSecondary = false;
  options.dismissOnMask = true;
  return dialog.show(options);
}

/** 已解锁详情；主按钮关闭后由调用方标记 seen 并持久化。 */
export function showCatalogDetail(dialog: DialogManager, card: CatalogCardModel,
  entry: CatalogEntry | null, onConfirm: () => void): boolean {
  const options: DialogOptions = new DialogOptions();
  options.key = `catalog-detail-${card.flowerId}`;
  options.title = card.name;
  options.message = formatCatalogDetail(card, entry);
  options.primaryText = CONFIRM_LABEL;
  options.hasSecondary = false;
  options.dismissOnMask = true;
  options.onConfirm = onConfirm;
  // 返回键/遮罩关闭也算“看过”，与契约“关闭后 seen=true”一致。
  options.onCancel = onConfirm;
  return dialog.show(options);
}
