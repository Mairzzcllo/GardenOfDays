// 纯 TS：模式 / 状态 / 阶段中文名单一来源。
// 详情弹窗与备份包（CSV、dictionary）共用，避免两套文案漂移。
import { DayMode, DayStatus } from '../data/Dto';

export function modeLabel(mode: DayMode): string {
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

export function statusLabel(status: DayStatus): string {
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

export function stageLabel(stage: number): string {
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
