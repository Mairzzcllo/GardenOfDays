/**
 * M1 设计 token 契约：颜色、字号、间距、圆角、时长集中定义。
 * 页面不得硬编码色值/字号；新增 token 先改本文件，再同步资源文件。
 * 设计基准：Penpot 原型「日历花园」浅色云朵风格（薄荷天空 → 暖阳云海）。
 * 表面色带 alpha，用于让云朵背景透出（#AARRGGBB）。
 */
export class ThemeColor {
  /** 云朵背景加载失败时的兜底底色（薄荷天空）。 */
  static readonly BG_ROOT: string = '#CFE6D8';
  static readonly BG_SURFACE: string = '#E0FBF4E6';
  static readonly BG_SURFACE_ALT: string = '#E6FDF9EF';
  static readonly BG_RAISED: string = '#F2FFFCF4';
  static readonly BG_CONTROL: string = '#E6F3ECDB';
  static readonly BG_EDGE: string = '#CBDDCE';
  static readonly BG_SELECTED: string = '#E6F7E7C0';
  static readonly BG_ACCENT_SOFT: string = '#F0F8E6BC';
  /** 覆盖层药丸底色（日期标签/调试 HUD），半透明白。 */
  static readonly BG_OVERLAY: string = '#D9FFFAF0';

  static readonly BORDER: string = '#D8CBB0';
  static readonly BORDER_SOFT: string = '#E6DAC2';
  static readonly BORDER_ACCENT: string = '#E8C079';
  /** 弹窗遮罩（唯一）：半透明深色。 */
  static readonly MASK: string = '#66000000';

  static readonly TEXT_PRIMARY: string = '#3E5A48';
  static readonly TEXT_ON_PRIMARY: string = '#FFF9ED';
  static readonly TEXT_SECONDARY: string = '#5E7866';
  static readonly TEXT_TERTIARY: string = '#6E8877';
  static readonly TEXT_MUTED: string = '#86A48F';
  static readonly TEXT_FAINT: string = '#9AAE9E';
  static readonly TEXT_DIM: string = '#A6B8A8';
  static readonly TEXT_DISABLED: string = '#B8C8B9';

  /** 可读的金色文本；SUN 用于填充（太阳、选中点）。 */
  static readonly ACCENT: string = '#BC8E44';
  static readonly ACCENT_DIM: string = '#CDA35A';
  static readonly SUN: string = '#F5D78E';
  static readonly SUN_CORE: string = '#FBE9B9';
  static readonly PRIMARY: string = '#6E9B7E';
  static readonly SUCCESS: string = '#5D9E78';
  static readonly DANGER: string = '#C9705E';
  static readonly WARNING: string = '#C99A4E';
}

/** 12 色板（与 data/Dto.MOOD_COLOR_IDS 顺序一致）；页面只经 colorOf 取色。 */
export class ThemeMoodColor {
  static readonly AMBER: string = '#F5D78E';
  static readonly AQUA: string = '#9FD8CD';
  static readonly BLUE: string = '#A9C4D9';
  static readonly CORAL: string = '#E6A9A0';
  static readonly VIOLET: string = '#C3AEDC';
  static readonly MINT: string = '#8FC9A8';
  static readonly PEACH: string = '#F3C4A6';
  static readonly LILAC: string = '#D6B4E6';
  static readonly SKY: string = '#AED6EA';
  static readonly ROSE: string = '#EDB4C6';
  static readonly SAND: string = '#E6D3A8';
  static readonly SAGE: string = '#BFD6B2';

  static colorOf(colorId: string): string {
    if (colorId === 'amber') {
      return ThemeMoodColor.AMBER;
    }
    if (colorId === 'aqua') {
      return ThemeMoodColor.AQUA;
    }
    if (colorId === 'blue') {
      return ThemeMoodColor.BLUE;
    }
    if (colorId === 'coral') {
      return ThemeMoodColor.CORAL;
    }
    if (colorId === 'violet') {
      return ThemeMoodColor.VIOLET;
    }
    if (colorId === 'mint') {
      return ThemeMoodColor.MINT;
    }
    if (colorId === 'peach') {
      return ThemeMoodColor.PEACH;
    }
    if (colorId === 'lilac') {
      return ThemeMoodColor.LILAC;
    }
    if (colorId === 'sky') {
      return ThemeMoodColor.SKY;
    }
    if (colorId === 'rose') {
      return ThemeMoodColor.ROSE;
    }
    if (colorId === 'sand') {
      return ThemeMoodColor.SAND;
    }
    if (colorId === 'sage') {
      return ThemeMoodColor.SAGE;
    }
    return ThemeMoodColor.AMBER;
  }
}

export class ThemeFont {
  static readonly DISPLAY: number = 30;
  static readonly TITLE: number = 20;
  static readonly HEADLINE: number = 17;
  static readonly BODY: number = 14;
  static readonly LABEL: number = 13;
  static readonly CAPTION: number = 12;
  static readonly MICRO: number = 11;
  static readonly TINY: number = 10;
}

export class ThemeSpace {
  static readonly XS: number = 2;
  static readonly SM: number = 4;
  static readonly MD: number = 6;
  static readonly LG: number = 8;
  static readonly XL: number = 10;
  static readonly XXL: number = 12;
  static readonly SECTION: number = 16;
  static readonly PAGE: number = 16;
  static readonly PAGE_WIDE: number = 20;
}

export class ThemeRadius {
  static readonly SM: number = 8;
  static readonly MD: number = 12;
  static readonly LG: number = 16;
  static readonly PILL: number = 999;
}

export class ThemeDuration {
  /** 页面转场：门禁区间 150–250ms。 */
  static readonly NAV_TRANSITION_MS: number = 200;
  /** 弹窗内容退场，必须短于遮罩。 */
  static readonly DIALOG_CONTENT_MS: number = 140;
  static readonly DIALOG_MASK_MS: number = 240;
  /** 导航/弹窗重复触发拦截窗口。 */
  static readonly PUSH_GUARD_MS: number = 300;
  /** 数据批量写入防抖。 */
  static readonly WRITE_DEBOUNCE_MS: number = 200;
  /** 生长动画门禁区间。 */
  static readonly GROW_MIN_MS: number = 3000;
  static readonly GROW_MAX_MS: number = 5000;
  /** 同日阶段推进。 */
  static readonly STAGE_MIN_MS: number = 1200;
  static readonly STAGE_MAX_MS: number = 1800;
}

export class ThemeLayout {
  static readonly DESIGN_WIDTH: number = 750;
  static readonly DESIGN_HEIGHT: number = 1334;
  static readonly ROW_HEIGHT: number = 64;
  static readonly LIST_CACHE_COUNT: number = 3;
}
