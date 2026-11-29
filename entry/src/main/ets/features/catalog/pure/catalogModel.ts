// M4 图鉴纯逻辑：卡片模型、解锁提示、已读标记。不得 import @kit.*。
import { CatalogEntry, DayMode, FlowerRarity } from '../../../data/Dto';
import {
  canonicalFlowerId,
  canonicalizeCatalog,
  FLOWER_IDS,
  FlowerContentDef,
  flowerContentOf
} from '../../../data/FlowerDefs';
import { UNLOCK_RULES } from '../../../domain/unlockRules';

export const UNKNOWN_UNLOCK_HINT: string = '神秘的相遇';

export interface CatalogCardModel {
  flowerId: string;
  name: string;
  meaning: string;
  rarity: FlowerRarity;
  unlocked: boolean;
  showName: boolean;
  showHint: boolean;
  hint: string;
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

/**
 * 未解锁 common：剪影 + 提示；未解锁 rare：`?` 占位且不提示；
 * 已解锁：名称 + 稀有度。旧 id 先归一到新品种并去重；规则表外的未知条目按未解锁 common 处理。
 */
export function buildCatalogCards(entries: CatalogEntry[]): CatalogCardModel[] {
  const cards: CatalogCardModel[] = [];
  const normalized: CatalogEntry[] = canonicalizeCatalog(entries);
  for (const entry of normalized) {
    const flowerId: string = entry.flowerId;
    const known: boolean = isKnownFlower(flowerId);
    const def: FlowerContentDef = flowerContentOf(flowerId);
    const unlocked: boolean = known && entry.unlocked === true;
    const showName: boolean = unlocked;
    const showHint: boolean = !unlocked && def.rarity === 'common';
    cards.push({
      flowerId: flowerId,
      name: def.name,
      meaning: def.meaning,
      rarity: def.rarity,
      unlocked: unlocked,
      showName: showName,
      showHint: showHint,
      hint: showHint ? describeUnlock(flowerId) : ''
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
