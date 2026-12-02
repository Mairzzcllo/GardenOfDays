import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppButton } from '../../components/AppButton';
import { SoftCard } from '../../components/SoftCard';
import { DataService } from '../../core/DataService';
import { DialogManager, DialogOptions } from '../../core/DialogManager';
import {
  ThemeColor,
  ThemeFont,
  ThemeRadius,
  ThemeSpace
} from '../../core/Theme';
import {
  BACKUP_EXPORT_NO_SPACE,
  BACKUP_EXPORT_PICKER_CANCELLED,
  BACKUP_EXPORT_REPO_MISSING,
  BACKUP_EXPORT_ZIP_FAILED,
  BackupExportResult,
  exportBackup
} from '../../data/BackupService';
import { IDataRepository } from '../../data/RepositoryPort';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';

/**
 * 设置页「数据备份」卡片：导出全部数据（ZIP + 明文提示）。
 * 只读 snapshot，不写 Preferences；成功/失败走 DialogManager，取消不弹窗。
 */
@Component
export struct BackupCard {
  @Prop isEnabled: boolean = true;
  onBusyChange: (busy: boolean) => void = () => {
  };

  @State busy: boolean = false;
  private readonly dialog: DialogManager = DialogManager.getInstance();

  private errorMessage(code: string): string {
    if (code === BACKUP_EXPORT_NO_SPACE) {
      return '存储空间不足，请清理后重试';
    }
    if (code === BACKUP_EXPORT_ZIP_FAILED) {
      return '打包失败，请重试';
    }
    if (code === BACKUP_EXPORT_REPO_MISSING) {
      return '数据未就绪，请重启应用后重试';
    }
    if (code === BACKUP_EXPORT_PICKER_CANCELLED) {
      return '';
    }
    return '写入文件失败，请重试';
  }

  private showMessage(title: string, message: string): void {
    const options: DialogOptions = new DialogOptions();
    options.title = title;
    options.message = message;
    options.primaryText = '知道了';
    options.hasSecondary = false;
    options.dismissOnMask = true;
    const shown: boolean = this.dialog.show(options);
    if (!shown) {
      hilog.warn(DOMAIN, TAG, '%{public}s', '[GOD] backup dialog ignored, no ui context');
    }
  }

  private async runExport(): Promise<void> {
    if (this.busy || !this.isEnabled) {
      return;
    }
    const repo: IDataRepository | null = DataService.getRepository();
    if (repo === null) {
      this.showMessage('导出失败', this.errorMessage(BACKUP_EXPORT_REPO_MISSING));
      return;
    }
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    this.busy = true;
    this.onBusyChange(true);
    try {
      const result: BackupExportResult = await exportBackup(context, repo.snapshot());
      if (result.cancelled) {
        hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] backup export cancelled');
        return;
      }
      if (result.ok) {
        this.showMessage('导出成功',
          `已保存 ${result.fileName}\n明文备份，请妥善保管。`);
      } else {
        this.showMessage('导出失败', this.errorMessage(result.errorCode));
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] backup export crashed: %{public}s', (err as Error).message);
      this.showMessage('导出失败', this.errorMessage(''));
    } finally {
      this.busy = false;
      this.onBusyChange(false);
    }
  }

  build() {
    SoftCard({
      title: '数据备份',
      subtitle: '导出全部记录、花肥、图鉴与设置（ZIP）',
      icon: $r('app.media.ic_export')
    }) {
      Column({ space: ThemeSpace.SM }) {
        Text('记录与备注 · 花肥流水 · 图鉴 · 设置')
          .fontSize(ThemeFont.MICRO)
          .fontColor(ThemeColor.TEXT_SECONDARY)
          .width('100%')
        Text('另附 days.csv，可用 Excel 打开查看')
          .fontSize(ThemeFont.MICRO)
          .fontColor(ThemeColor.TEXT_SECONDARY)
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Text('明文备份，含备注与心情，请妥善保管')
        .fontSize(ThemeFont.MICRO)
        .fontColor(ThemeColor.ACCENT)
        .width('100%')
        .padding({
          left: ThemeSpace.XXL,
          right: ThemeSpace.XXL,
          top: ThemeSpace.XL,
          bottom: ThemeSpace.XL
        })
        .backgroundColor(ThemeColor.BG_ACCENT_SOFT)
        .borderRadius(ThemeRadius.MD)
        .margin({ top: ThemeSpace.SM })

      AppButton({
        label: this.busy ? '正在打包…' : '导出全部数据',
        isEnabled: this.isEnabled && !this.busy,
        onTap: (): void => {
          this.runExport();
        }
      })
        .width('100%')
        .margin({ top: ThemeSpace.MD })
    }
  }
}
