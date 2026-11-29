import { ThemeColor, ThemeFont, ThemeRadius, ThemeSpace } from '../core/Theme';

/** 按钮变体取值，避免页面直接写字符串。 */
export class ButtonVariant {
  static readonly PRIMARY: string = 'primary';
  static readonly GHOST: string = 'ghost';
  static readonly DANGER: string = 'danger';
}

const BUTTON_HEIGHT: number = 48;
const BUTTON_COMPACT_HEIGHT: number = 34;

/**
 * 通用按钮：浅色云朵风格的胶囊按钮，颜色/字号/圆角全部取 Theme token。
 * 宽度由调用方按需要设置（AppButton(...).width('100%')）。
 *
 * 命名约束：成员不能叫 enabled / background —— 与 CustomComponent 继承的通用属性同名，
 * ArkTS 会报 “is not assignable to the same property in base type 'CustomComponent'”。
 * 故启用态为 isEnabled，取色方法为 resolveBackground / resolveForeground。
 */
@Component
export struct AppButton {
  @Prop label: string = '';
  @Prop isEnabled: boolean = true;
  @Prop variant: string = ButtonVariant.PRIMARY;
  @Prop compact: boolean = false;
  onTap: () => void = () => {
  };

  private resolveBackground(): string {
    if (this.variant === ButtonVariant.GHOST) {
      return ThemeColor.BG_SURFACE;
    }
    if (this.variant === ButtonVariant.DANGER) {
      return ThemeColor.DANGER;
    }
    return ThemeColor.PRIMARY;
  }

  private resolveForeground(): string {
    if (!this.isEnabled) {
      return ThemeColor.TEXT_DISABLED;
    }
    if (this.variant === ButtonVariant.GHOST) {
      return ThemeColor.TEXT_SECONDARY;
    }
    return ThemeColor.TEXT_ON_PRIMARY;
  }

  build() {
    Button(this.label)
      .height(this.compact ? BUTTON_COMPACT_HEIGHT : BUTTON_HEIGHT)
      .fontSize(this.compact ? ThemeFont.LABEL : ThemeFont.BODY)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.resolveForeground())
      .backgroundColor(this.resolveBackground())
      .borderRadius(ThemeRadius.PILL)
      .border({ width: this.variant === ButtonVariant.GHOST ? 1 : 0, color: ThemeColor.BORDER_SOFT })
      .padding({ left: ThemeSpace.PAGE_WIDE, right: ThemeSpace.PAGE_WIDE })
      .opacity(this.isEnabled ? 1 : 0.6)
      .enabled(this.isEnabled)
      .onClick(() => {
        if (this.isEnabled) {
          this.onTap();
        }
      })
  }
}
