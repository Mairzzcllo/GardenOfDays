// M4 内容单一事实来源：12 个 flowerId、名称、花语、稀有度。
// 不得 import @kit.*；视觉键 → 占位 GLB 映射仍由 three/FlowerVisualCatalog 负责。
import { FlowerRarity } from './Dto';

export interface FlowerContentDef {
  id: string;
  name: string;
  meaning: string;
  rarity: FlowerRarity;
}

/** 顺序与 docs/M4-页面与内容接口.md §6 表一致。 */
export const FLOWER_DEFS: FlowerContentDef[] = [
  { id: 'morning_glory', name: '晨光', meaning: '清晨醒来，向光生长', rarity: 'common' },
  { id: 'clover', name: '三叶', meaning: '微小坚持，也有幸运', rarity: 'common' },
  { id: 'marigold', name: '金盏', meaning: '把琐事做成金色的花', rarity: 'common' },
  { id: 'lotus', name: '静莲', meaning: '心里安静，花就开了', rarity: 'common' },
  { id: 'sunflower', name: '向日葵', meaning: '追着光，认真过每天', rarity: 'common' },
  { id: 'rose', name: '玫瑰', meaning: '热烈的日子值得纪念', rarity: 'rare' },
  { id: 'moonflower', name: '月见草', meaning: '长夜之后，仍会开花', rarity: 'rare' },
  { id: 'tulip', name: '郁金香', meaning: '把喜悦说给春天听', rarity: 'common' },
  { id: 'lavender', name: '薰衣草', meaning: '平静是最长久的香', rarity: 'common' },
  { id: 'bluebell', name: '蓝铃', meaning: '难过也会开出花来', rarity: 'common' },
  { id: 'poppy', name: '虞美人', meaning: '把生气种成一场风', rarity: 'rare' },
  { id: 'camellia', name: '山茶', meaning: '疲惫时也要好好盛开', rarity: 'rare' }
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
  for (const def of FLOWER_DEFS) {
    if (def.id === flowerId) {
      return def;
    }
  }
  return placeholderOf(flowerId);
}
