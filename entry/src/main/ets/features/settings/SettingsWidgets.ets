// M4 设置页展示组件：色点/色板、心情映射行、偏好开关行、内联编辑面板。
// 全部颜色经 ThemeMoodColor.colorOf 取色，字号取 ThemeFont。
import { AppButton, ButtonVariant } from '../../components/AppButton';
import { ThemeColor, ThemeFont, ThemeMoodColor, ThemeRadius, ThemeSpace } from '../../core/Theme';
import { MOOD_COLOR_IDS } from '../../data/Dto';
import { NAME_MAX_CODE_POINTS } from './pure/settingsModel';

const DOT_SIZE: number = 20;
const INPUT_HEIGHT: number = 40;

/** 单色圆点；选中时描边加粗，避免只靠颜色区分。 */
@Component
export struct ColorDot {
  @Prop colorId: string = 'amber';
  @Prop selected: boolean = false;
  @Prop dotSize: number = DOT_SIZE;
  onTap: () => void = () => {
  };

  build() {
    Row()
      .width(this.dotSize)
      .height(this.dotSize)
      .borderRadius(this.dotSize / 2)
      .backgroundColor(ThemeMoodColor.colorOf(this.colorId))
      .border({
        width: this.selected ? 2 : 1,
        color: this.selected ? ThemeColor.TEXT_PRIMARY : ThemeColor.BORDER_SOFT
      })
      .accessibilityText(this.selected ? `${this.colorId}（已选）` : this.colorId)
      .onClick(() => {
        this.onTap();
      })
  }
}

/**
 * 12 色板单选。
 * 平台坑：ForEach 键不变时不会重建条目，选中态必须进入键，否则色点描边不刷新。
 */
@Component
export struct ColorPickerRow {
  @Prop selectedId: string = 'amber';
  @Prop dotSize: number = DOT_SIZE;
  onPick: (colorId: string) => void = () => {
  };

  build() {
    Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
      ForEach(MOOD_COLOR_IDS, (colorId: string) => {
        ColorDot({
          colorId: colorId,
          selected: colorId === this.selectedId,
          dotSize: this.dotSize,
          onTap: (): void => {
            this.onPick(colorId);
          }
        })
          .margin({ right: ThemeSpace.SM, bottom: ThemeSpace.SM })
      }, (colorId: string) => `${colorId}:${colorId === this.selectedId}`)
    }
    .width('100%')
  }
}

/** 心情映射行：心情名 + 当前色点 + 12 色单选。 */
@Component
export struct MoodMappingRow {
  @Prop moodName: string = '';
  @Prop colorId: string = 'amber';
  onPick: (colorId: string) => void = () => {
  };

  build() {
    Column({ space: ThemeSpace.SM }) {
      Row({ space: ThemeSpace.LG }) {
        Row()
          .width(DOT_SIZE)
          .height(DOT_SIZE)
          .borderRadius(DOT_SIZE / 2)
          .backgroundColor(ThemeMoodColor.colorOf(this.colorId))
        Text(this.moodName)
          .fontSize(ThemeFont.LABEL)
          .fontColor(ThemeColor.TEXT_SECONDARY)
          .layoutWeight(1)
      }
      .width('100%')

      ColorPickerRow({
        selectedId: this.colorId,
        onPick: (colorId: string): void => {
          this.onPick(colorId);
        }
      })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: ThemeSpace.MD, bottom: ThemeSpace.MD })
  }
}

/**
 * 偏好开关行：标题 + 说明 + 原生 Switch。
 * Switch 视觉态由本地 @State 持有；写入被拒时 revision 变化会把它拉回权威值。
 */
@Component
export struct PreferenceRow {
  @Prop @Watch('onAuthoritativeChanged') value: boolean = false;
  @Prop @Watch('onAuthoritativeChanged') revision: number = 0;
  @Prop label: string = '';
  @Prop hint: string = '';
  @Prop isEnabled: boolean = true;
  onToggle: (value: boolean) => void = () => {
  };

  @State switchOn: boolean = false;

  aboutToAppear(): void {
    this.switchOn = this.value;
  }

  private onAuthoritativeChanged(): void {
    this.switchOn = this.value;
  }

  build() {
    Row({ space: ThemeSpace.LG }) {
      Column({ space: ThemeSpace.XS }) {
        Text(this.label)
          .fontSize(ThemeFont.BODY)
          .fontColor(ThemeColor.TEXT_PRIMARY)
          .width('100%')
        if (this.hint.length > 0) {
          Text(this.hint)
            .fontSize(ThemeFont.MICRO)
            .fontColor(ThemeColor.TEXT_FAINT)
            .width('100%')
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Toggle({ type: ToggleType.Switch, isOn: this.switchOn })
        .width(44)
        .height(24)
        .selectedColor(ThemeColor.PRIMARY)
        .enabled(this.isEnabled)
        .accessibilityText(this.label)
        .onChange((isOn: boolean) => {
          this.switchOn = isOn;
          if (isOn !== this.value) {
            this.onToggle(isOn);
          }
        })
    }
    .width('100%')
    .padding({ top: ThemeSpace.MD, bottom: ThemeSpace.MD })
  }
}

/** 只读信息行（引导完成标记等）。 */
@Component
export struct SettingsStaticRow {
  @Prop label: string = '';
  @Prop value: string = '';

  build() {
    Row({ space: ThemeSpace.LG }) {
      Text(this.label)
        .fontSize(ThemeFont.BODY)
        .fontColor(ThemeColor.TEXT_PRIMARY)
        .layoutWeight(1)
      Text(this.value)
        .fontSize(ThemeFont.LABEL)
        .fontColor(ThemeColor.TEXT_TERTIARY)
    }
    .width('100%')
    .padding({ top: ThemeSpace.MD, bottom: ThemeSpace.MD })
  }
}

/**
 * 习惯/任务内联编辑器：原生 TextInput（maxLength 20）+ 12 色 + 保存/取消。
 * 名称由子组件持有草稿，父组件只在保存时校验，避免每次输入重建页面。
 */
@Component
export struct ItemEditor {
  @Prop @Watch('onSeedChanged') seedName: string = '';
  @Prop @Watch('onSeedChanged') seedColor: string = 'amber';
  @Prop @Watch('onSeedChanged') seedTick: number = 0;
  @Prop title: string = '';
  @Prop errorText: string = '';
  @Prop isBusy: boolean = false;
  onSave: (name: string, colorId: string) => void = () => {
  };
  onCancel: () => void = () => {
  };

  @State name: string = '';
  @State colorId: string = 'amber';

  aboutToAppear(): void {
    this.name = this.seedName;
    this.colorId = this.seedColor;
  }

  private onSeedChanged(): void {
    this.name = this.seedName;
    this.colorId = this.seedColor;
  }

  build() {
    Column({ space: ThemeSpace.MD }) {
      Text(this.title)
        .fontSize(ThemeFont.LABEL)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeColor.ACCENT)
        .width('100%')

      TextInput({ text: this.name, placeholder: `名称（1–${NAME_MAX_CODE_POINTS} 字）` })
        .maxLength(NAME_MAX_CODE_POINTS)
        .height(INPUT_HEIGHT)
        .fontSize(ThemeFont.BODY)
        .fontColor(ThemeColor.TEXT_PRIMARY)
        .caretColor(ThemeColor.ACCENT)
        .placeholderColor(ThemeColor.TEXT_DIM)
        .placeholderFont({ size: ThemeFont.LABEL })
        .backgroundColor(ThemeColor.BG_SURFACE_ALT)
        .borderRadius(ThemeRadius.SM)
        .border({ width: 1, color: ThemeColor.BORDER_SOFT })
        .padding({ left: ThemeSpace.XL, right: ThemeSpace.XL })
        .accessibilityText('名称输入')
        .onChange((value: string) => {
          this.name = value;
        })

      Text('颜色')
        .fontSize(ThemeFont.MICRO)
        .fontColor(ThemeColor.TEXT_FAINT)
        .width('100%')

      ColorPickerRow({
        selectedId: this.colorId,
        onPick: (colorId: string): void => {
          this.colorId = colorId;
        }
      })

      if (this.errorText.length > 0) {
        Text(this.errorText)
          .fontSize(ThemeFont.MICRO)
          .fontColor(ThemeColor.DANGER)
          .width('100%')
      }

      Row({ space: ThemeSpace.LG }) {
        AppButton({
          label: '取消',
          compact: true,
          variant: ButtonVariant.GHOST,
          isEnabled: !this.isBusy,
          onTap: (): void => {
            this.onCancel();
          }
        })
          .layoutWeight(1)
        AppButton({
          label: '保存',
          compact: true,
          isEnabled: !this.isBusy,
          onTap: (): void => {
            this.onSave(this.name, this.colorId);
          }
        })
          .layoutWeight(1)
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(ThemeSpace.XXL)
    .backgroundColor(ThemeColor.BG_RAISED)
    .borderRadius(ThemeRadius.MD)
    .border({ width: 1, color: ThemeColor.BORDER_ACCENT })
  }
}
