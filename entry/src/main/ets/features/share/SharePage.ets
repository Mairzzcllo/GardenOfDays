// F8 月度长图：预览 + 保存 PNG。分享走系统能力，当前先落盘到应用目录。
import { common } from '@kit.AbilityKit';
import { componentSnapshot } from '@kit.ArkUI';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppButton } from '../../components/AppButton';
import { NavBackButton } from '../../components/NavBackButton';
import { SoftCard } from '../../components/SoftCard';
import { DataService } from '../../core/DataService';
import { DialogManager, DialogOptions } from '../../core/DialogManager';
import { NavigationController } from '../../core/NavigationController';
import { SafeArea, SafeAreaInsets } from '../../core/SafeArea';
import {
  ThemeColor,
  ThemeFont,
  ThemeMoodColor,
  ThemeRadius,
  ThemeSpace
} from '../../core/Theme';
import { DayRecord } from '../../data/Dto';
import { IDataRepository } from '../../data/RepositoryPort';
import { toDayKey } from '../../domain/dateKey';
import { monthOf } from '../../domain/monthKey';
import { buildShareMonth, shareCaption, ShareDay, ShareMonth } from './pure/shareModel';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';
const DIALOG_TOKEN: string = 'share';
const FALLBACK_TOP_VP: number = 28;
const FALLBACK_BOTTOM_VP: number = 20;

@Component
export struct SharePage {
  initialMonth: string = '';

  @State month: ShareMonth | null = null;
  @State showNotes: boolean = false;
  @State saving: boolean = false;
  @State insets: SafeAreaInsets = new SafeAreaInsets();

  private readonly nav: NavigationController = NavigationController.getInstance();
  private readonly dialog: DialogManager = DialogManager.getInstance();
  private monthKey: string = '';

  aboutToAppear(): void {
    this.dialog.attach(this.getUIContext(), DIALOG_TOKEN);
    this.measureSafeArea();
    const today: string = toDayKey(new Date());
    this.monthKey = this.initialMonth.length === 7 ? this.initialMonth : monthOf(today);
    this.load();
    hilog.info(DOMAIN, TAG, '[GOD] share page appear month=%{public}s', this.monthKey);
  }

  aboutToDisappear(): void {
    this.dialog.dismissAll();
    this.dialog.detach(DIALOG_TOKEN);
  }

  private async measureSafeArea(): Promise<void> {
    const insets: SafeAreaInsets = await SafeArea.measure(this.getUIContext());
    if (insets.top >= 0) {
      this.insets = insets;
    }
  }

  private load(): void {
    const repo: IDataRepository | null = DataService.getRepository();
    const records: DayRecord[] = repo === null ? [] : repo.listDays();
    this.month = buildShareMonth(records, this.monthKey);
  }

  private topPadding(): number {
    return this.insets.top > 0 ? this.insets.top + ThemeSpace.LG : FALLBACK_TOP_VP;
  }

  private bottomPadding(): number {
    return this.insets.bottom > 0 ? this.insets.bottom + ThemeSpace.PAGE : FALLBACK_BOTTOM_VP;
  }

  private cellColor(day: ShareDay): string {
    if (!day.hasRecord) {
      return ThemeColor.BG_EDGE;
    }
    return ThemeMoodColor.colorOf(day.colorId);
  }

  /** 生成 PNG 并写入应用文件目录；返回绝对路径。 */
  private async writeImage(): Promise<string> {
    const pixelMap: image.PixelMap = await componentSnapshot.get('shareCard');
    const packer: image.ImagePacker = image.createImagePacker();
    const buffer: ArrayBuffer = await packer.packing(pixelMap, { format: 'image/png', quality: 100 });
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    const path: string = `${context.filesDir}/GardenOfDays-${this.monthKey}.png`;
    const file = fileIo.openSync(path,
      fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
    fileIo.writeSync(file.fd, buffer);
    fileIo.closeSync(file);
    return path;
  }

  private async saveImage(): Promise<void> {
    if (this.saving) {
      return;
    }
    this.saving = true;
    try {
      const path: string = await this.writeImage();
      hilog.info(DOMAIN, TAG, '[GOD] share image saved path=%{public}s', path);
      this.showSaved(path);
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] share image save failed: %{public}s', (err as Error).message);
      this.showMessage('保存失败', '图片生成失败，请重试');
    } finally {
      this.saving = false;
    }
  }

  /** 交给系统分享面板；设备没有图片分享目标时回落到“已保存”提示。 */
  private async shareImage(): Promise<void> {
    if (this.saving) {
      return;
    }
    this.saving = true;
    try {
      const path: string = await this.writeImage();
      const context: common.UIAbilityContext =
        this.getUIContext().getHostContext() as common.UIAbilityContext;
      await context.startAbility({
        action: 'ohos.want.action.sendData',
        type: 'image/png',
        uri: fileUri.getUriFromPath(path)
      });
      this.showMessage('已打开系统分享', '选择应用发送这张月度长图');
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] share sheet unavailable: %{public}s', (err as Error).message);
      this.showMessage('已保存长图', '系统分享未打开，可到应用文件中取图');
    } finally {
      this.saving = false;
    }
  }

  private showSaved(path: string): void {
    const options: DialogOptions = new DialogOptions();
    options.key = 'share-saved';
    options.title = '已保存长图';
    options.message = `${path}\n默认不含备注原文；勾选「显示我的备注」后重新保存。`;
    options.primaryText = '知道了';
    options.hasSecondary = false;
    options.dismissOnMask = true;
    this.dialog.show(options);
  }

  private showMessage(title: string, message: string): void {
    const options: DialogOptions = new DialogOptions();
    options.key = `share-msg-${Date.now()}`;
    options.title = title;
    options.message = message;
    options.primaryText = '知道了';
    options.hasSecondary = false;
    options.dismissOnMask = true;
    this.dialog.show(options);
  }

  build() {
    NavDestination() {
      Column() {
        Row({ space: ThemeSpace.MD }) {
          NavBackButton({
            onTap: (): void => {
              this.nav.pop();
            }
          })
          Text('分享长图')
            .fontSize(ThemeFont.TITLE)
            .fontWeight(FontWeight.Bold)
            .fontColor(ThemeColor.TEXT_PRIMARY)
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: ThemeSpace.PAGE, right: ThemeSpace.PAGE, top: this.topPadding() })

        Scroll() {
          Column({ space: ThemeSpace.SECTION }) {
            if (this.month !== null) {
              Column({ space: ThemeSpace.LG }) {
                Column({ space: ThemeSpace.XS }) {
                  Text(this.month.label)
                    .fontSize(ThemeFont.HEADLINE)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(ThemeColor.TEXT_PRIMARY)
                    .width('100%')
                  Text('月度花园俯视图')
                    .fontSize(ThemeFont.MICRO)
                    .fontColor(ThemeColor.TEXT_MUTED)
                    .width('100%')
                }
                .width('100%')

                Grid() {
                  ForEach(this.month.days, (day: ShareDay) => {
                    GridItem() {
                      Column({ space: 2 }) {
                        Row()
                          .width(26)
                          .height(26)
                          .borderRadius(13)
                          .backgroundColor(this.cellColor(day))
                          .border({ width: 1, color: day.hasRecord ? ThemeColor.BG_SURFACE : ThemeColor.BORDER_SOFT })
                        Text(`${day.day}`)
                          .fontSize(ThemeFont.TINY)
                          .fontColor(day.hasRecord ? ThemeColor.TEXT_SECONDARY : ThemeColor.TEXT_DIM)
                      }
                      .width('100%')
                      .alignItems(HorizontalAlign.Center)
                    }
                    .height(46)
                  }, (day: ShareDay) => `${this.monthKey}:${day.day}`)
                }
                .width('100%')
                .height(46 * 5 + 8 * 4)
                .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr')
                .rowsGap(ThemeSpace.LG)
                .scrollBar(BarState.Off)

                Row() {
                  Column({ space: ThemeSpace.XS }) {
                    Text(`${this.month.recordDays}`)
                      .fontSize(ThemeFont.TITLE)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(ThemeColor.TEXT_PRIMARY)
                    Text('记录')
                      .fontSize(ThemeFont.TINY)
                      .fontColor(ThemeColor.TEXT_FAINT)
                  }
                  .layoutWeight(1)
                  Column({ space: ThemeSpace.XS }) {
                    Text(`${this.month.bloomed}`)
                      .fontSize(ThemeFont.TITLE)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(ThemeColor.TEXT_PRIMARY)
                    Text('绽放')
                      .fontSize(ThemeFont.TINY)
                      .fontColor(ThemeColor.TEXT_FAINT)
                  }
                  .layoutWeight(1)
                  Column({ space: ThemeSpace.XS }) {
                    Text(`${this.month.longestStreak}`)
                      .fontSize(ThemeFont.TITLE)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(ThemeColor.TEXT_PRIMARY)
                    Text('最长连续')
                      .fontSize(ThemeFont.TINY)
                      .fontColor(ThemeColor.TEXT_FAINT)
                  }
                  .layoutWeight(1)
                }
                .width('100%')

                Text(shareCaption(this.month, this.showNotes))
                  .fontSize(ThemeFont.CAPTION)
                  .fontColor(ThemeColor.TEXT_SECONDARY)
                  .width('100%')

                Text('日历花园 · Garden of Days')
                  .fontSize(ThemeFont.TINY)
                  .fontColor(ThemeColor.TEXT_FAINT)
                  .width('100%')
              }
              .width('100%')
              .padding(ThemeSpace.SECTION)
              .backgroundColor(ThemeColor.CREAM_BG)
              .borderRadius(ThemeRadius.CARD)
              .border({ width: 1, color: ThemeColor.BORDER_SOFT })
              .id('shareCard')

              SoftCard({ contentPadding: ThemeSpace.SECTION }) {
                Row({ space: ThemeSpace.LG }) {
                  Column({ space: ThemeSpace.XS }) {
                    Text('显示我的备注')
                      .fontSize(ThemeFont.BODY)
                      .fontColor(ThemeColor.TEXT_PRIMARY)
                      .width('100%')
                    Text('默认不带备注原文，勾选后长图会显示')
                      .fontSize(ThemeFont.MICRO)
                      .fontColor(ThemeColor.TEXT_FAINT)
                      .width('100%')
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)
                  Toggle({ type: ToggleType.Switch, isOn: this.showNotes })
                    .width(44)
                    .height(24)
                    .selectedColor(ThemeColor.MINT)
                    .switchPointColor(ThemeColor.CREAM_CARD)
                    .onChange((isOn: boolean): void => {
                      this.showNotes = isOn;
                    })
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)
              }

              Row({ space: ThemeSpace.MD }) {
                AppButton({
                  label: this.saving ? '正在生成…' : '保存图片',
                  compact: true,
                  isEnabled: !this.saving,
                  onTap: (): void => {
                    this.saveImage();
                  }
                })
                  .layoutWeight(1)
                AppButton({
                  label: '分享',
                  compact: true,
                  isEnabled: !this.saving,
                  onTap: (): void => {
                    this.shareImage();
                  }
                })
                  .layoutWeight(1)
              }
              .width('100%')

              Text('长图含本月花园与三项统计 · 备注默认隐藏')
                .fontSize(ThemeFont.TINY)
                .fontColor(ThemeColor.TEXT_FAINT)
                .width('100%')
                .textAlign(TextAlign.Center)
            }
          }
          .width('100%')
          .padding({
            left: ThemeSpace.PAGE,
            right: ThemeSpace.PAGE,
            top: ThemeSpace.LG,
            bottom: this.bottomPadding()
          })
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(ThemeColor.BG_ROOT)
      .backgroundImage($r('app.media.god_cloud_bg'))
      .backgroundImageSize(ImageSize.Cover)
    }
    .hideTitleBar(true)
    .onBackPressed((): boolean => {
      if (this.dialog.isOpen()) {
        this.dialog.dismissTop('返回键');
        return true;
      }
      this.nav.pop();
      return true;
    })
  }
}
