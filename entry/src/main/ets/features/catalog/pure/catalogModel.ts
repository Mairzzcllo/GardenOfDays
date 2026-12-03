// M4 图鉴纯逻辑：卡片模型、解锁提示、已读标记。不得 import @kit.*。
import { CatalogEntry, DayMode, DayRecord, FlowerRarity } from '../../../data/Dto';
import { colorwayNameOf } from '../../../data/FlowerColorways';
import {
  canonicalFlowerId,
  canonicalizeCatalog,
  FLOWER_IDS,
  FlowerContentDef,
  flowerContentOf
} from '../../../data/FlowerDefs';
import { UNLOCK_RULES } from '../../../domain/unlockRules';

export const UNKNOWN_UNLOCK_HINT: string = '神秘的相遇';

export interface RareProgress {
  current: number;
  target: number;
  remaining: number;
}

export interface CatalogCardModel {
  flowerId: string;
  name: string;
  meaning: string;
  rarity: FlowerRarity;
  unlocked: boolean;
  showName: boolean;
  showHint: boolean;
  hint: string;
  /** 三态中的“已种到”：由 records 派生，不新增存储字段。 */
  planted: boolean;
  firstPlantedDayKey: string;
  /** 该花在记录里出现过的语义色名（去重、稳定顺序）。 */
  colorNames: string[];
  /** 稀有花进度；非稀有/已解锁为 null。 */
  rareProgress: RareProgress | null;
}

function firstModeAction(mode: DayMode | null): string {
  if (mode === 'checkin') {
    return '打卡';
  }
  if (mode === 'habit') {
    return '完成习惯';
  }
  if (mode === 'task') {
    return '完成任务';
  }
  if (mode === 'mood') {
    return '记录心情';
  }
  return '坚持';
}

function moodNameOf(moodId: string | null): string {
  if (moodId === 'joy') {
    return '喜悦';
  }
  if (moodId === 'calm') {
    return '平静';
  }
  if (moodId === 'sad') {
    return '难过';
  }
  if (moodId === 'angry') {
    return '生气';
  }
  if (moodId === 'tired') {
    return '疲惫';
  }
  return '某个心情';
}

/** 稀有花的连续天数目标；非稀有返回 0。 */
export function rareTargetOf(flowerId: string): number {
  const canonical: string = canonicalFlowerId(flowerId);
  for (const rule of UNLOCK_RULES) {
    if (rule.flowerId === canonical && rule.kind === 'streak') {
      return rule.streakDays;
    }
  }
  return 0;
}

/** 从 UNLOCK_RULES 生成中文解锁提示；未知 id 返回神秘提示。 */
export function describeUnlock(flowerId: string): string {
  const canonical: string = canonicalFlowerId(flowerId);
  for (const rule of UNLOCK_RULES) {
    if (rule.flowerId !== canonical) {
      continue;
    }
    if (rule.kind === 'first-mode') {
      return `首次${firstModeAction(rule.mode)}`;
    }
    if (rule.kind === 'streak') {
      return `连续 ${rule.streakDays} 天`;
    }
    return `${moodNameOf(rule.moodId)} + 连续 ${rule.minStreak} 天`;
  }
  return UNKNOWN_UNLOCK_HINT;
}

function isKnownFlower(flowerId: string): boolean {
  return FLOWER_IDS.indexOf(flowerId) >= 0;
}

function colorNameOf(colorId: string): string {
  if (colorId === 'mint') {
    return '薄荷';
  }
  if (colorId === 'sage') {
    return '鼠尾草';
  }
  return colorwayNameOf(colorId);
}

interface PlantedInfo {
  planted: boolean;
  firstDayKey: string;
  colors: string[];
}

/** records 派生“已种到 / 首次种到 / 见过的颜色”，不写存储。 */
function plantedInfoOf(flowerId: string, records: DayRecord[]): PlantedInfo {
  let first: string = '';
  const colors: string[] = [];
  const seen: Set<string> = new Set<string>();
  for (const record of records) {
    if (canonicalFlowerId(record.flowerId) !== flowerId) {
      continue;
    }
    if (first.length === 0 || record.dateKey < first) {
      first = record.dateKey;
    }
    const colorName: string = colorNameOf(record.colorId);
    if (colorName.length > 0 && !seen.has(colorName)) {
      seen.add(colorName);
      colors.push(colorName);
    }
  }
  return { planted: first.length > 0, firstDayKey: first, colors: colors };
}

/**
 * 图鉴三态：未解锁 common（剪影 + 条件）/ 未解锁 rare（? + 进度）/
 * 已解锁（名称、稀有度、已种到日期、见过的颜色）。
 * 旧 id 先归一到新品种并去重；规则表外的未知条目按未解锁 common 处理。
 */
export function buildCatalogCards(
  entries: CatalogEntry[],
  records: DayRecord[] = [],
  streak: number = 0
): CatalogCardModel[] {
  const cards: CatalogCardModel[] = [];
  const normalized: CatalogEntry[] = canonicalizeCatalog(entries);
  for (const entry of normalized) {
    const flowerId: string = entry.flowerId;
    const known: boolean = isKnownFlower(flowerId);
    const def: FlowerContentDef = flowerContentOf(flowerId);
    const unlocked: boolean = known && entry.unlocked === true;
    const info: PlantedInfo = plantedInfoOf(flowerId, records);
    const target: number = def.rarity === 'rare' ? rareTargetOf(flowerId) : 0;
    let hint: string = '';
    if (!unlocked) {
      hint = describeUnlock(flowerId);
    } else if (!info.planted) {
      hint = '已解锁 · 尚未种到';
    } else {
      hint = `已种到 ${info.firstDayKey.substring(5, 7)}-${info.firstDayKey.substring(8, 10)}`;
    }
    cards.push({
      flowerId: flowerId,
      name: def.name,
      meaning: def.meaning,
      rarity: def.rarity,
      unlocked: unlocked,
      showName: unlocked,
      showHint: hint.length > 0,
      hint: hint,
      planted: info.planted,
      firstPlantedDayKey: info.firstDayKey,
      colorNames: info.colors,
      rareProgress: target > 0 && !unlocked ? {
        current: Math.max(0, streak),
        target: target,
        remaining: Math.max(0, target - streak)
      } : null
    });
  }
  return cards;
}

/** 仅当条目存在且 seen=false 时返回置 read 的新数组，否则 null。 */
export function markSeen(entries: CatalogEntry[], flowerId: string): CatalogEntry[] | null {
  let target: CatalogEntry | null = null;
  for (const entry of entries) {
    if (entry.flowerId === flowerId) {
      target = entry;
      break;
    }
  }
  if (target === null || target.seen) {
    return null;
  }
  const out: CatalogEntry[] = [];
  for (const entry of entries) {
    if (entry.flowerId === flowerId) {
      out.push({
        flowerId: entry.flowerId,
        unlocked: entry.unlocked,
        firstUnlockedAt: entry.firstUnlockedAt,
        seen: true
      });
    } else {
      out.push({
        flowerId: entry.flowerId,
        unlocked: entry.unlocked,
        firstUnlockedAt: entry.firstUnlockedAt,
        seen: entry.seen
      });
    }
  }
  return out;
}
