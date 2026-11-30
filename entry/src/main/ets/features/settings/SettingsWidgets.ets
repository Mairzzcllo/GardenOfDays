// M4 设置页展示组件：色块/花瓣色板、心情映射行、偏好开关行、内联编辑面板。
// 全部颜色经 ThemeMoodColor.colorOf 取色，字号取 ThemeFont；材质取 ThemePaper。
import { AppButton, ButtonVariant } from '../../components/AppButton';
import { ColorPetal } from '../../components/ColorPetal';
import {
  ThemeColor,
  ThemeFont,
  ThemeMoodColor,
  ThemePaper,
  ThemeRadius,
  ThemeShadow,
  ThemeSpace
} from '../../core/Theme';
import { MOOD_PICKER_COLOR_IDS } from '../../data/Dto';
import { NAME_MAX_CODE_POINTS } from './pure/settingsModel';

const DOT_SIZE: number = 18;
const PICK_SIZE: number = 24;
const INPUT_HEIGHT: number = 42;

/** 当前选中的色块：陶瓷底 + 内圈颜色。 */
@Component
export struct ColorDot {
  @Prop colorId: string = 'amber';
  @Prop selected: boolean = false;
  @Prop dotSize: number = DOT_SIZE;
  onTap: () => void = () => {
  };

  build() {
    ColorPetal({
      color: ThemeMoodColor.colorOf(this.colorId),
      selected: this.selected,
      petalSize: this.dotSize,
      onTap: (): void => {
        this.onTap();
      }
    })
      .accessibilityText(this.selected ? `${this.colorId}（已选）` : this.colorId)
  }
}

/**
 * 色板单选（10 色，已去掉 mint / sage 两个绿色）。
 * 平台坑：ForEach 键不变时不会重建条目，选中态必须进入键，否则色块描边不刷新。
 */
@Component
export struct ColorPickerRow {
  @Prop selectedId: string = 'amber';
  @Prop dotSize: number = DOT_SIZE;
  onPick: (colorId: string) => void = () => {
  };

  /** 历史数据可能仍映射到绿色：把当前色补到列表首位，避免「选中不可见」。 */
  private pickerIds(): string[] {
    const ids: string[] = [];
    if (MOOD_PICKER_COLOR_IDS.indexOf(this.selectedId) < 0) {
      ids.push(this.selectedId);
    }
    for (const colorId of MOOD_PICKER_COLOR_IDS) {
      ids.push(colorId);
    }
    return ids;
  }

  build() {
    Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
      ForEach(this.pickerIds(), (colorId: string) => {
        ColorPetal({
          color: ThemeMoodColor.colorOf(colorId),
          selected: colorId === this.selectedId,
          petalSize: this.dotSize,
          onTap: (): void => {
            this.onPick(colorId);
          }
        })
          .margin({ right: ThemeSpace.SM, bottom: ThemeSpace.SM })
          .accessibilityText(colorId === this.selectedId ? `${colorId}（已选）` : colorId)
      }, (colorId: string) => `${colorId}:${colorId === this.selectedId}`)
    }
    .width('100%')
  }
}

/** 心情映射行：心情名 + 当前色块 + 12 色单选（手账行样式，无独立卡片）。 */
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
          .width(PICK_SIZE)
          .height(PICK_SIZE)
          .borderRadius(ThemeRadius.PILL)
          .backgroundColor(ThemeMoodColor.colorOf(this.colorId))
          .border({ width: 2, color: ThemePaper.BODY })
          .shadow(ThemeShadow.NONE)
        Text(this.moodName)
          .fontSize(ThemeFont.LABEL)
          .fontColor(ThemeColor.TEXT_SECONDARY)
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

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
        .selectedColor(ThemeColor.MINT)
        .switchPointColor(ThemeColor.CREAM_CARD)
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
  @State nameFocused: boolean = false;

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
        .caretColor(ThemeColor.PRIMARY_DEEP)
        .placeholderColor(ThemeColor.TEXT_DIM)
        .placeholderFont({ size: ThemeFont.LABEL })
        .backgroundColor(ThemeColor.CREAM_SURFACE)
        .borderRadius(ThemeRadius.INPUT)
        .border({
          width: this.nameFocused ? 1.5 : 1,
          color: this.nameFocused ? ThemeColor.MINT : ThemePaper.OUTLINE
        })
        .padding({ left: ThemeSpace.XL, right: ThemeSpace.XL })
        .accessibilityText('名称输入')
        .onFocus(() => {
          this.nameFocused = true;
        })
        .onBlur(() => {
          this.nameFocused = false;
        })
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
    .backgroundColor(ThemePaper.BODY)
    .borderRadius(ThemeRadius.LG)
    .border({ width: 1, color: ThemeColor.BORDER_ACCENT })
    .shadow(ThemeShadow.PAPER)
  }
}
