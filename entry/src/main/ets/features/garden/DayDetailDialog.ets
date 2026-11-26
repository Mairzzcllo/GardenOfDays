import { DialogManager, DialogOptions } from '../../core/DialogManager';
import {
  DayMode,
  DayRecord,
  DayStatus,
  DEFAULT_MOOD_PALETTE,
  MoodOption
} from '../../data/Dto';
import { FlowerVisualCatalog, FlowerVisualEntry } from '../../three/FlowerVisualCatalog';

function modeLabel(mode: DayMode): string {
  if (mode === 'habit') {
    return '自定义习惯';
  }
  if (mode === 'task') {
    return '每日任务';
  }
  if (mode === 'mood') {
    return '心情记录';
  }
  return '每日打卡';
}

function statusLabel(status: DayStatus): string {
  if (status === 'withered') {
    return '已枯萎';
  }
  if (status === 'repaired') {
    return '已补救';
  }
  if (status === 'growing') {
    return '生长中';
  }
  return '已绽放';
}

function stageLabel(stage: number): string {
  if (stage <= 0) {
    return '种子';
  }
  if (stage === 1) {
    return '发芽';
  }
  if (stage === 2) {
    return '长叶';
  }
  if (stage === 3) {
    return '花苞';
  }
  return '绽放';
}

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

/** 详情正文：花名/花语/模式/心情/备注/状态；只做展示格式化，不做业务判定。 */
export function formatDayDetail(record: DayRecord): string {
  const entry: FlowerVisualEntry = FlowerVisualCatalog.entry(record.flowerId);
  const note: string = record.note.trim();
  const lines: string[] = [];
  lines.push(`花名：${entry.name}`);
  lines.push(`花语：${entry.meaning}`);
  lines.push(`模式：${modeLabel(record.mode)}`);
  lines.push(`心情：${moodLabel(record.moodId)}`);
  lines.push(`备注：${note.length > 0 ? note : '无'}`);
  lines.push(`状态：${statusLabel(record.status)} · ${stageLabel(record.stage)}`);
  return lines.join('\n');
}

/**
 * 详情弹窗配置：枯萎花主按钮为「补救」，其余为「关闭」。
 * onRepair 在弹窗关闭完成后由 DialogManager 回调，可安全打开二次确认。
 */
export function buildDayDetailOptions(record: DayRecord, onRepair?: () => void): DialogOptions {
  const withered: boolean = record.status === 'withered';
  const options: DialogOptions = new DialogOptions();
  options.key = `garden-day-${record.dateKey}`;
  options.title = record.dateKey;
  options.message = formatDayDetail(record);
  options.primaryText = withered ? '补救' : '关闭';
  options.secondaryText = '取消';
  options.hasSecondary = withered;
  options.dismissOnMask = true;
  options.onConfirm = withered && onRepair !== undefined ? onRepair : null;
  return options;
}

/** 经 DialogManager 展示详情；返回 false 表示被未注册 UIContext 或重复打开拦下。 */
export function showDayDetail(dialog: DialogManager, record: DayRecord,
  onRepair?: () => void): boolean {
  return dialog.show(buildDayDetailOptions(record, onRepair));
}
