// 纯 TS 视觉目录：逻辑键 → 资源路径的唯一映射。不得 import @kit.*。
import { AnimationKeys, DayStatus, MOOD_COLOR_IDS, FlowerRarity } from '../data/Dto';
import { FLOWER_DEFS, FLOWER_IDS, FlowerContentDef, flowerContentOf } from '../data/FlowerDefs';
import { FlowerVisual } from './Garden3D';

export interface FlowerVisualEntry {
  flowerId: string;
  name: string;
  meaning: string;
  rarity: FlowerRarity;
  lodFiles: string[];
  materialKey: string;
  glowKey: string;
  animKeys: AnimationKeys;
}

export const PLACEHOLDER_FLOWER_ID: string = 'flower_placeholder';

const VARIANT_COUNT: number = 3;

const WITHERED_MATERIAL_KEY: string = 'mat_daisy_withered';

/** 3 色变体按档位拆分 GLB（M5 雏菊资产）；枯萎为独立资产。 */
function variantLodFiles(variant: number): string[] {
  const out: string[] = [];
  for (let lod = 0; lod < 3; lod++) {
    out.push(`models/flower_daisy_c${variant}_lod${lod}.glb`);
  }
  return out;
}

function witheredLodFiles(): string[] {
  const out: string[] = [];
  for (let lod = 0; lod < 3; lod++) {
    out.push(`models/flower_daisy_withered_lod${lod}.glb`);
  }
  return out;
}

const PLACEHOLDER_LOD_FILES: string[] = variantLodFiles(0);

const PLACEHOLDER_GLOW_KEY: string = 'glow_placeholder';

const PLACEHOLDER_ANIM_KEYS: AnimationKeys = {
  grow: 'grow',
  idle: 'idle',
  withered: 'withered'
};

function copyStrings(values: string[]): string[] {
  const out: string[] = [];
  for (const value of values) {
    out.push(value);
  }
  return out;
}

function copyAnimKeys(keys: AnimationKeys): AnimationKeys {
  return { grow: keys.grow, idle: keys.idle, withered: keys.withered };
}

/** 3 色材质变体键；GLB 已按变体拆文件，材质键与文件名保持一致。 */
function materialKeyOf(variant: number): string {
  return `mat_daisy_c${variant}`;
}

function placeholderEntry(): FlowerVisualEntry {
  return {
    flowerId: PLACEHOLDER_FLOWER_ID,
    name: '光之花',
    meaning: '把今天种成花',
    rarity: 'common',
    lodFiles: copyStrings(PLACEHOLDER_LOD_FILES),
    materialKey: materialKeyOf(0),
    glowKey: PLACEHOLDER_GLOW_KEY,
    animKeys: copyAnimKeys(PLACEHOLDER_ANIM_KEYS)
  };
}

/** M4 内容品种：名称/花语/稀有度取自 FlowerDefs，视觉资源复用雏菊 GLB。 */
function contentEntry(content: FlowerContentDef): FlowerVisualEntry {
  return {
    flowerId: content.id,
    name: content.name,
    meaning: content.meaning,
    rarity: content.rarity,
    lodFiles: copyStrings(PLACEHOLDER_LOD_FILES),
    materialKey: materialKeyOf(0),
    glowKey: PLACEHOLDER_GLOW_KEY,
    animKeys: copyAnimKeys(PLACEHOLDER_ANIM_KEYS)
  };
}

const ENTRIES: Map<string, FlowerVisualEntry> = new Map<string, FlowerVisualEntry>();
for (const def of FLOWER_DEFS) {
  ENTRIES.set(def.id, contentEntry(flowerContentOf(def.id)));
}

/** 旧记录与内存演示数据仍使用占位 flowerId：按已知视觉别称处理，但不进入 ids()。 */
function isKnownFlower(flowerId: string): boolean {
  return flowerId === PLACEHOLDER_FLOWER_ID || ENTRIES.has(flowerId);
}

export class FlowerVisualCatalog {
  private static fallbackLogged: boolean = false;

  /** 未知品种回落到占位条目；不抛错，只记一次日志。 */
  static entry(flowerId: string): FlowerVisualEntry {
    if (flowerId === PLACEHOLDER_FLOWER_ID) {
      return placeholderEntry();
    }
    const found: FlowerVisualEntry | undefined = ENTRIES.get(flowerId);
    if (found !== undefined) {
      return found;
    }
    FlowerVisualCatalog.logFallback();
    return placeholderEntry();
  }

  static resolve(flowerId: string, colorId: string): FlowerVisual {
    return FlowerVisualCatalog.resolveFor(flowerId, colorId, 'bloomed');
  }

  /** 枯萎走独立资产（几何已下垂），不再叠加姿态插值。 */
  static resolveFor(flowerId: string, colorId: string, status: DayStatus): FlowerVisual {
    const knownFlower: boolean = isKnownFlower(flowerId);
    const entry: FlowerVisualEntry = FlowerVisualCatalog.entry(flowerId);
    const knownColor: boolean = MOOD_COLOR_IDS.indexOf(colorId) >= 0;
    if (!knownColor) {
      FlowerVisualCatalog.logFallback();
    }
    const variant: number = knownFlower && knownColor ? FlowerVisualCatalog.variantOf(colorId) : 0;
    const withered: boolean = status === 'withered';
    const files: string[] = withered ? witheredLodFiles() : variantLodFiles(variant);
    return {
      flowerId: entry.flowerId,
      glbKey: files[0],
      lodKeys: files,
      materialKey: withered ? WITHERED_MATERIAL_KEY : materialKeyOf(variant),
      glowKey: entry.glowKey,
      animKeys: copyAnimKeys(entry.animKeys),
      colorId: colorId
    };
  }

  /** 12 个内容品种，顺序与 FlowerDefs/FLOWER_IDS 一致；不含占位别称。 */
  static ids(): string[] {
    return copyStrings(FLOWER_IDS);
  }

  /** 12 色按 MOOD_COLOR_IDS 顺序均分到 0..2；未知色回落 0，不读时间/随机。 */
  static variantOf(colorId: string): number {
    const index: number = MOOD_COLOR_IDS.indexOf(colorId);
    if (index < 0) {
      return 0;
    }
    const variant: number = Math.floor((index * VARIANT_COUNT) / MOOD_COLOR_IDS.length);
    if (variant < 0) {
      return 0;
    }
    if (variant >= VARIANT_COUNT) {
      return VARIANT_COUNT - 1;
    }
    return variant;
  }

  private static logFallback(): void {
    if (FlowerVisualCatalog.fallbackLogged) {
      return;
    }
    FlowerVisualCatalog.fallbackLogged = true;
    console.log('[GOD] visual fallback');
  }
}
