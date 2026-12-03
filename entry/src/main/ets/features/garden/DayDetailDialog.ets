import { DialogManager, DialogOptions } from '../../core/DialogManager';
import { DayRecord, DEFAULT_MOOD_PALETTE, MoodOption } from '../../data/Dto';
import { daysBetweenDayKeys, toDayKey } from '../../domain/dateKey';
import { flowerContentOf } from '../../data/FlowerDefs';
import { flowerColorNameOf, dayTitleOf } from '../../domain/flowerText';
import { modeLabel, stageLabel, statusLabel } from '../../domain/labels';

function moodLabel(moodId: string | null): string {
  if (moodId === null || moodId.length === 0) {
    return '未记录';
  }
  for (let i = 0; i < DEFAULT_MOOD_PALETTE.length; i++) {
    const option: MoodOption = DEFAULT_MOOD_PALETTE[i];
    if (option.id === moodId) {
      return option.name;
    }
  }
  return moodId;
}

/** 备注窗口：今天及之前 7 天可改（F4/D4）。 */
export function canEditNote(record: DayRecord, nowMs: number): boolean {
  const todayKey: string = toDayKey(new Date(nowMs));
  const gap: number = daysBetweenDayKeys(record.dateKey, todayKey);
  return gap >= 0 && gap <= 7;
}

/** 详情正文：花名+花色 / 花语 / 模式 / 心情 / 状态 / 备注 / 补记。 */
export function formatDayDetail(record: DayRecord, nowMs: number): string {
  const flower = flowerContentOf(record.flowerId);
  const note: string = record.note.trim();
  const lines: string[] = [];
  lines.push(`${flower.name} · ${flowerColorNameOf(record.colorId)}`);
  lines.push(`花语：${flower.meaning}`);
  lines.push(`模式：${modeLabel(record.mode)}`);
  lines.push(`心情：${moodLabel(record.moodId)}`);
  lines.push(`状态：${statusLabel(record.status)} · ${stageLabel(record.stage)}` +
    (record.late === true ? ' · 补记' : ''));
  lines.push(`备注：${note.length > 0 ? note : '无'}`);
  if (canEditNote(record, nowMs)) {
    lines.push('7 天内可改，之后只读 · 会用于月度回顾');
  }
  return lines.join('\n');
}

export interface DayDetailActions {
  onRepair?: () => void;
  onEditNote?: () => void;
}

/**
 * 详情弹窗：枯萎 → 补救；7 天内 → 改备注；其余只读关闭。
 * 主按钮执行主操作，次按钮/遮罩只关闭。
 */
export function buildDayDetailOptions(record: DayRecord, nowMs: number,
  actions?: DayDetailActions): DialogOptions {
  const withered: boolean = record.status === 'withered';
  const editable: boolean = canEditNote(record, nowMs);
  const options: DialogOptions = new DialogOptions();
  options.key = `garden-day-${record.dateKey}`;
  options.title = dayTitleOf(record.dateKey);
  options.message = formatDayDetail(record, nowMs);
  options.dismissOnMask = true;
  if (withered && actions !== undefined && actions.onRepair !== undefined) {
    options.primaryText = '补救';
    options.secondaryText = '关闭';
    options.hasSecondary = true;
    options.onConfirm = actions.onRepair;
    return options;
  }
  if (editable && actions !== undefined && actions.onEditNote !== undefined) {
    options.primaryText = '改备注';
    options.secondaryText = '关闭';
    options.hasSecondary = true;
    options.onConfirm = actions.onEditNote;
    return options;
  }
  options.primaryText = '关闭';
  options.hasSecondary = false;
  return options;
}

/** 经 DialogManager 展示详情；返回 false 表示被未注册 UIContext 或重复打开拦下。 */
export function showDayDetail(dialog: DialogManager, record: DayRecord,
  nowMs: number, actions?: DayDetailActions): boolean {
  return dialog.show(buildDayDetailOptions(record, nowMs, actions));
}
