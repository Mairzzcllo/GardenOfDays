// 纯 TS 领域函数：心情映射与色板归一。不得 import ArkUI/3D/Preferences。
import {
  DEFAULT_MOOD_PALETTE,
  MOOD_ANGRY,
  MOOD_CALM,
  MOOD_COLOR_IDS,
  MOOD_JOY,
  MOOD_SAD,
  MOOD_TIRED,
  MoodOption
} from '../data/Dto';

const MOOD_ORDER: string[] = [MOOD_JOY, MOOD_CALM, MOOD_SAD, MOOD_ANGRY, MOOD_TIRED];

/** colorId 是否为 12 种固定心情色之一。 */
export function isMoodColorId(colorId: string): boolean {
  return MOOD_COLOR_IDS.indexOf(colorId) >= 0;
}

/** 按色板查固定心情对应的颜色；未找到或颜色为空返回 null，不做默认色兜底。 */
export function colorIdForMood(palette: MoodOption[], moodId: string): string | null {
  if (!Array.isArray(palette)) {
    return null;
  }
  for (const option of palette) {
    if (option === null || option === undefined) {
      continue;
    }
    if (option.id === moodId) {
      if (typeof option.colorId === 'string' && option.colorId.length > 0) {
        return option.colorId;
      }
      return null;
    }
  }
  return null;
}

function defaultOptionFor(moodId: string): MoodOption {
  for (const option of DEFAULT_MOOD_PALETTE) {
    if (option.id === moodId) {
      return option;
    }
  }
  return { id: moodId, name: moodId, colorId: MOOD_COLOR_IDS[0] };
}

function findOption(palette: MoodOption[], moodId: string): MoodOption | null {
  for (const option of palette) {
    if (option === null || option === undefined) {
      continue;
    }
    if (option.id === moodId) {
      return option;
    }
  }
  return null;
}

/** 归一为固定 5 项、固定顺序；非法色与空名回落默认值，返回全新对象。 */
export function normalizeMoodPalette(palette: MoodOption[]): MoodOption[] {
  const source: MoodOption[] = Array.isArray(palette) ? palette : [];
  const out: MoodOption[] = [];
  for (const moodId of MOOD_ORDER) {
    const fallback: MoodOption = defaultOptionFor(moodId);
    const found: MoodOption | null = findOption(source, moodId);
    let name: string = fallback.name;
    let colorId: string = fallback.colorId;
    if (found !== null) {
      if (typeof found.name === 'string' && found.name.trim().length > 0) {
        name = found.name;
      }
      if (isMoodColorId(found.colorId)) {
        colorId = found.colorId;
      }
    }
    out.push({ id: moodId, name: name, colorId: colorId });
  }
  return out;
}
