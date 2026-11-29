// 图鉴内容单一事实来源：9 个 flowerId、名称、花语、稀有度与旧 id 别名。
// 不得 import @kit.*；视觉键 → GLB/图鉴图映射由 three/FlowerVisualCatalog 负责。
import { CatalogEntry, FlowerRarity } from './Dto';

export interface FlowerContentDef {
  id: string;
  name: string;
  meaning: string;
  rarity: FlowerRarity;
}

/** 顺序与 docs/M4-页面与内容接口.md §6 表、九套 2.5D 资产一致。 */
export const FLOWER_DEFS: FlowerContentDef[] = [
  { id: 'daisy', name: '白雏菊', meaning: '清晨向光，简单盛开', rarity: 'common' },
  { id: 'tulip', name: '郁金香', meaning: '把喜悦说给春天听', rarity: 'common' },
  { id: 'cosmos', name: '波斯菊', meaning: '风一来，就轻轻摇', rarity: 'common' },
  { id: 'lavender', name: '薰衣草', meaning: '平静是最长久的香', rarity: 'common' },
  { id: 'lily', name: '铃兰', meaning: '小声也要开出花来', rarity: 'common' },
  { id: 'camellia', name: '山茶', meaning: '疲惫时也好好盛开', rarity: 'rare' },
  { id: 'forget_me_not', name: '勿忘我', meaning: '被记得，也记得自己', rarity: 'common' },
  { id: 'sakura', name: '樱花', meaning: '短暂也要认真灿烂', rarity: 'rare' },
  { id: 'bellflower', name: '风铃草', meaning: '把心事轻轻摇响', rarity: 'common' }
];

function collectFlowerIds(): string[] {
  const ids: string[] = [];
  for (const def of FLOWER_DEFS) {
    ids.push(def.id);
  }
  return ids;
}

/** 图鉴补齐与解锁规则使用的固定顺序。 */
export const FLOWER_IDS: string[] = collectFlowerIds();

/** M4 十二种占位花 id → 九种真实花 id；旧记录/旧图鉴读取时统一到这里。 */
const LEGACY_FLOWER_ALIASES: Map<string, string> = new Map<string, string>([
  ['morning_glory', 'daisy'],
  ['marigold', 'lavender'],
  ['clover', 'cosmos'],
  ['lotus', 'lily'],
  ['sunflower', 'forget_me_not'],
  ['rose', 'camellia'],
  ['moonflower', 'sakura'],
  ['bluebell', 'bellflower'],
  ['poppy', 'camellia']
]);

const PLACEHOLDER_NAME: string = '未知的花';
const PLACEHOLDER_MEANING: string = '继续坚持，会遇见它';
const LEGACY_PLACEHOLDER_ID: string = 'flower_placeholder';

function placeholderOf(flowerId: string): FlowerContentDef {
  return {
    id: flowerId,
    name: PLACEHOLDER_NAME,
    meaning: PLACEHOLDER_MEANING,
    rarity: 'common'
  };
}

/** 旧图鉴/旧记录 id → 当前九种花 id；未知 id 原样返回。 */
export function canonicalFlowerId(flowerId: string): string {
  const alias: string | undefined = LEGACY_FLOWER_ALIASES.get(flowerId);
  return alias === undefined ? flowerId : alias;
}

/** 已知花返回内容定义；M3 旧记录 flower_placeholder 兼容为「光之花」。 */
export function flowerContentOf(flowerId: string): FlowerContentDef {
  if (flowerId === LEGACY_PLACEHOLDER_ID) {
    return {
      id: flowerId,
      name: '光之花',
      meaning: '把今天种成花',
      rarity: 'common'
    };
  }
  const canonical: string = canonicalFlowerId(flowerId);
  for (const def of FLOWER_DEFS) {
    if (def.id === canonical) {
      return def;
    }
  }
  return placeholderOf(flowerId);
}

/**
 * 旧图鉴迁移：同一品种的旧 id 合并到新 id，保留解锁、最早解锁时间与已读标记。
 * 不修改入参；未知 id 原样保留，由 mergeCatalog 决定补位/留尾。
 */
export function canonicalizeCatalog(entries: CatalogEntry[]): CatalogEntry[] {
  const output: CatalogEntry[] = [];
  const indexById: Map<string, number> = new Map<string, number>();
  for (const entry of entries) {
    const flowerId: string = canonicalFlowerId(entry.flowerId);
    const existingIndex: number | undefined = indexById.get(flowerId);
    if (existingIndex === undefined) {
      indexById.set(flowerId, output.length);
      output.push({
        flowerId: flowerId,
        unlocked: entry.unlocked,
        firstUnlockedAt: entry.firstUnlockedAt,
        seen: entry.seen
      });
      continue;
    }
    const existing: CatalogEntry = output[existingIndex];
    if (entry.unlocked && !existing.unlocked) {
      existing.unlocked = true;
      existing.firstUnlockedAt = entry.firstUnlockedAt;
    } else if (entry.unlocked && existing.unlocked) {
      const candidate: number = entry.firstUnlockedAt;
      if (candidate > 0 && (existing.firstUnlockedAt <= 0 || candidate < existing.firstUnlockedAt)) {
        existing.firstUnlockedAt = candidate;
      }
    }
    existing.seen = existing.seen || entry.seen;
  }
  return output;
}
