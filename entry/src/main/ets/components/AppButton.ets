import { ButtonSkin, ThemeButtonSkin, ThemeColor, ThemeDuration, ThemeFont, ThemeIcon, ThemeRadius, ThemeShadow, ThemeSpace } from '../core/Theme';

/** 按钮变体取值，避免页面直接写字符串。 */
export class ButtonVariant {
  static readonly PRIMARY: string = 'primary';
  static readonly GHOST: string = 'ghost';
  /** 阳光金：奖励、成就、特殊操作。 */
  static readonly GOLD: string = 'gold';
  static readonly DANGER: string = 'danger';
}

const BUTTON_HEIGHT: number = 48;
const BUTTON_COMPACT_HEIGHT: number = 34;
const BUTTON_DEPTH: number = 4;
const BUTTON_COMPACT_DEPTH: number = 3;
const ICON_SIZE: number = 20;
const ICON_SIZE_COMPACT: number = 17;
/** 外描边 / 内描边宽度，与参考稿一致（2px 视口比例）。 */
const OUTLINE_WIDTH: number = 1.5;
const INNER_WIDTH: number = 1.2;

/**
 * 通用按钮：七层柔光质感（环境投影 / 底部厚度 / 外描边 / 主体 / 内描边 / 顶部高光 / 内容）。
 * 层色全部来自 ThemeButtonSkin，尺寸来自当前 compact 档位。
 *
 * 实现要点：用嵌套 Row 而不是绝对定位，宽度由内容撑开，
 * 这样调用方无需给固定宽度也能得到完整的厚度层与描边。
 *
 * 命名约束：成员不能叫 enabled / background / width / height —— 与 CustomComponent
 * 继承的通用属性同名，ArkTS 会报 “is not assignable to the same property in base type”。
 */
@Component
export struct AppButton {
  @Prop label: string = '';
  @Prop isEnabled: boolean = true;
  @Prop variant: string = ButtonVariant.PRIMARY;
  @Prop compact: boolean = false;
  /** 可选前置图标，传 $r('app.media.ic_xxx')；不传则只渲染文字。 */
  icon: Resource | null = null;
  /** 最小宽度：内容宽度不足时按钮撑到该宽度（原型稿的定宽胶囊），内容居中。 */
  @Prop minWidth: number = 0;
  onTap: () => void = () => {
  };
  @State pressed: boolean = false;

  private resolveSkin(): ButtonSkin {
    if (!this.isEnabled) {
      return ThemeButtonSkin.DISABLED;
    }
    if (this.variant === ButtonVariant.GHOST) {
      return ThemeButtonSkin.CREAM;
    }
    if (this.variant === ButtonVariant.GOLD) {
      return ThemeButtonSkin.GOLD;
    }
    if (this.variant === ButtonVariant.DANGER) {
      return ThemeButtonSkin.CORAL;
    }
    return ThemeButtonSkin.MINT;
  }

  private resolveHeight(): number {
    return this.compact ? BUTTON_COMPACT_HEIGHT : BUTTON_HEIGHT;
  }

  private resolveDepth(): number {
    return this.compact ? BUTTON_COMPACT_DEPTH : BUTTON_DEPTH;
  }

  private resolvePad(): number {
    return this.compact ? ThemeSpace.XXL : ThemeSpace.PAGE_WIDE;
  }

  private resolveGap(): number {
    return this.compact ? ThemeSpace.MD : ThemeSpace.LG;
  }

  private resolveFontSize(): number {
    return this.compact ? ThemeFont.LABEL : ThemeFont.BODY;
  }

  private resolveIconSize(): number {
    return this.compact ? ICON_SIZE_COMPACT : ICON_SIZE;
  }

  /** minWidth 指整颗按钮宽度；内层要扣掉两侧外描边，否则会多出描边厚度。 */
  private resolveMinInnerWidth(): number {
    const inner: number = this.minWidth - 2 * OUTLINE_WIDTH;
    return inner > 0 ? inner : 0;
  }

  build() {
    // 02 底部厚度层：底色深一档，靠底部内边距露出厚度
    Row() {
      // 03 外描边 + 04 主体填充 + 06 顶部高光（白色渐隐叠加）
      Row() {
        // 05 内描边：细腻白色高光边缘
        Row({ space: this.resolveGap() }) {
          // 07 内容层
          if (this.icon !== null) {
            Image(this.icon)
              .width(this.resolveIconSize())
              .height(this.resolveIconSize())
              .objectFit(ImageFit.Contain)
              .draggable(false)
          }
          if (this.label.length > 0) {
            Text(this.label)
              .fontSize(this.resolveFontSize())
              .fontWeight(FontWeight.Medium)
              .fontColor(this.resolveSkin().text)
              .maxLines(1)
          }
        }
        .height('100%')
        .alignItems(VerticalAlign.Center)
        .justifyContent(FlexAlign.Center)
        .padding({ left: this.resolvePad(), right: this.resolvePad() })
        .constraintSize({ minWidth: this.resolveMinInnerWidth() })
        .border({ width: INNER_WIDTH, color: '#99FFFFFF' })
        .borderRadius(ThemeRadius.PILL)
      }
      .height('100%')
      .alignItems(VerticalAlign.Center)
      .justifyContent(FlexAlign.Center)
      .padding(OUTLINE_WIDTH)
      .borderRadius(ThemeRadius.PILL)
      .border({ width: OUTLINE_WIDTH, color: this.resolveSkin().outline })
      .backgroundColor(this.resolveSkin().body)
      .linearGradient({
        angle: 180,
        colors: [
          ['#A0FFFFFF', 0.0],
          ['#00FFFFFF', 0.5]
        ]
      })
    }
    .height(this.resolveHeight() + this.resolveDepth())
    .padding({ bottom: this.resolveDepth() })
    .borderRadius(ThemeRadius.PILL)
    .backgroundColor(this.resolveSkin().depth)
    .shadow(this.isEnabled ? ThemeShadow.SOFT : ThemeShadow.NONE)
    .opacity(this.isEnabled ? 1 : 0.9)
    .scale({ x: this.pressed ? 0.972 : 1, y: this.pressed ? 0.972 : 1 })
    .translate({ y: this.pressed ? 1 : 0 })
    .animation({ duration: ThemeDuration.TAP_MS, curve: Curve.EaseOut })
    .onTouch((event: TouchEvent) => {
      if (!this.isEnabled) {
        return;
      }
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .accessibilityText(this.label)
    .onClick(() => {
      if (this.isEnabled) {
        this.onTap();
      }
    })
  }
}
