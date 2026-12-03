import { common, wantConstant, Want } from '@kit.AbilityKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { fileUri } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { systemShare } from '@kit.ShareKit';
import { AppButton, ButtonVariant } from '../../components/AppButton';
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
  BACKUP_EXPORT_REPO_MISSING,
  BACKUP_EXPORT_ZIP_FAILED,
  BACKUP_IMPORT_COPY_FAILED,
  BACKUP_IMPORT_COMMIT_FAILED,
  BACKUP_IMPORT_DAMAGED_ZIP,
  BACKUP_IMPORT_PICKER_FAILED,
  BACKUP_IMPORT_READ_FAILED,
  BACKUP_IMPORT_TOO_LARGE,
  BACKUP_IMPORT_ZIP_FAILED,
  BackupExportResult,
  BackupImportResult,
  exportBackup,
  pickAndParseBackup
} from '../../data/BackupService';
import {
  BACKUP_ERR_BAD_MANIFEST,
  BACKUP_ERR_EMPTY,
  BACKUP_ERR_MISSING_MANIFEST,
  BACKUP_ERR_NEWER_SCHEMA,
  BACKUP_ERR_NOT_BACKUP,
  BACKUP_ERR_PATH_TRAVERSAL,
  BACKUP_ERR_UNSUPPORTED_FORMAT,
  BackupRestorePlan
} from '../../data/BackupPack';
import { Settings } from '../../data/Dto';
import { IDataRepository } from '../../data/RepositoryPort';
import { CardBridge } from '../card/CardBridge';
import { ReminderService } from './ReminderService';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';
const SHELL_RESET_KEY: string = 'god_shell_reset';

/**
 * 设置页「数据备份」卡片：导出 ZIP 并拉起系统分享面板，或从 ZIP 导入。
 * 只读 snapshot，不写 Preferences；失败走 DialogManager。
 */
@Component
export struct BackupCard {
  @Prop isEnabled: boolean = true;
  onBusyChange: (busy: boolean) => void = () => {
  };

  @State busy: boolean = false;
  @State actionLabel: string = '';
  private readonly dialog: DialogManager = DialogManager.getInstance();

  private errorMessage(code: string): string {
    if (code === BACKUP_EXPORT_NO_SPACE) {
      return '存储空间不足，请清理后重试';
    }
    if (code === BACKUP_EXPORT_ZIP_FAILED) {
      return '打包失败，请重试';
    }
    if (code === BACKUP_IMPORT_DAMAGED_ZIP || code === BACKUP_IMPORT_ZIP_FAILED) {
      return 'ZIP 文件损坏或格式不正确';
    }
    if (code === BACKUP_EXPORT_REPO_MISSING) {
      return '数据未就绪，请重启应用后重试';
    }
    if (code === BACKUP_IMPORT_PICKER_FAILED) {
      return '无法打开文件选择器，请重试';
    }
    if (code === BACKUP_IMPORT_COPY_FAILED) {
      return '无法读取所选文件，请重试';
    }
    if (code === BACKUP_IMPORT_TOO_LARGE) {
      return '备份包超过 50MB，已拒绝导入';
    }
    if (code === BACKUP_IMPORT_READ_FAILED) {
      return '解压后的备份文件无法读取';
    }
    if (code === BACKUP_IMPORT_COMMIT_FAILED) {
      return '写入失败，原数据已保留，请重试';
    }
    if (code === BACKUP_ERR_NOT_BACKUP) {
      return '这不是日历花园的备份包';
    }
    if (code === BACKUP_ERR_UNSUPPORTED_FORMAT) {
      return '备份格式不兼容，请升级 App';
    }
    if (code === BACKUP_ERR_NEWER_SCHEMA) {
      return '备份来自更高版本，请升级 App';
    }
    if (code === BACKUP_ERR_EMPTY) {
      return '备份里没有可导入的每日记录';
    }
    if (code === BACKUP_ERR_PATH_TRAVERSAL) {
      return '备份包路径非法，已拒绝导入';
    }
    if (code === BACKUP_ERR_MISSING_MANIFEST || code === BACKUP_ERR_BAD_MANIFEST) {
      return '备份包结构不完整或已损坏';
    }
    return '操作失败，请重试';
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
    this.actionLabel = '正在打包…';
    this.onBusyChange(true);
    try {
      const result: BackupExportResult = await exportBackup(context, repo.snapshot());
      if (!result.ok) {
        this.showMessage('导出失败', this.errorMessage(result.errorCode));
        return;
      }
      await this.shareBackup(result);
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] backup export crashed: %{public}s', (err as Error).message);
      this.showMessage('导出失败', this.errorMessage(''));
    } finally {
      this.busy = false;
      this.actionLabel = '';
      this.onBusyChange(false);
    }
  }

  /** 导出后直接拉起 ShareKit 分享面板；面板不可用时回落到「用其他应用打开」。 */
  private async shareBackup(result: BackupExportResult): Promise<void> {
    const context: common.UIAbilityContext =
      this.getUIContext().getHostContext() as common.UIAbilityContext;
    try {
      const data: systemShare.SharedData = new systemShare.SharedData({
        utd: utd.getUniformDataTypeByFilenameExtension('.zip', utd.UniformDataType.ARCHIVE),
        uri: fileUri.getUriFromPath(result.filePath),
        title: result.fileName,
        description: '日历花园数据备份 · 明文，含备注与心情，请妥善保管'
      });
      const controller: systemShare.ShareController = new systemShare.ShareController(data);
      controller.on('shareCompleted', (channel: systemShare.ShareOperationResult): void => {
        hilog.info(DOMAIN, TAG, '[GOD] backup share channel=%{public}s', channel.targetAbilityInfo.name);
      });
      await controller.show(context, {
        selectionMode: systemShare.SelectionMode.SINGLE,
        previewMode: systemShare.SharePreviewMode.DETAIL
      });
      hilog.info(DOMAIN, TAG, '[GOD] backup share panel shown file=%{public}s', result.fileName);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, '[GOD] backup share panel unavailable: %{public}s', (err as Error).message);
      await this.openWithBackup(context, result);
    }
  }

  private async openWithBackup(context: common.UIAbilityContext, result: BackupExportResult): Promise<void> {
    try {
      const want: Want = {
        action: 'ohos.want.action.viewData',
        uri: fileUri.getUriFromPath(result.filePath),
        type: utd.getUniformDataTypeByFilenameExtension('.zip', utd.UniformDataType.ARCHIVE),
        flags: wantConstant.Flags.FLAG_AUTH_READ_URI_PERMISSION,
        parameters: { 'ohos.ability.params.showDefaultPicker': true }
      };
      await context.startAbility(want);
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] backup open-with unavailable: %{public}s', (err as Error).message);
      this.showMessage('无法分享备份', '系统分享不可用，请重试');
    }
  }

  // ---------------------------------------------------------------- 导入

  private async runImport(): Promise<void> {
    if (this.busy || !this.isEnabled) {
      return;
    }
    const repo: IDataRepository | null = DataService.getRepository();
    if (repo === null) {
      this.showMessage('导入失败', this.errorMessage(BACKUP_EXPORT_REPO_MISSING));
      return;
    }
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    this.busy = true;
    this.actionLabel = '正在读取…';
    this.onBusyChange(true);
    try {
      const result: BackupImportResult = await pickAndParseBackup(context, repo);
      if (result.cancelled) {
        hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] backup import cancelled');
        return;
      }
      if (!result.ok || result.plan === null) {
        this.showMessage('导入失败', this.errorMessage(result.errorCode));
        return;
      }
      this.confirmImport(result);
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] backup import crashed: %{public}s', (err as Error).message);
      this.showMessage('导入失败', this.errorMessage(''));
    } finally {
      this.busy = false;
      this.actionLabel = '';
      this.onBusyChange(false);
    }
  }

  private importSummary(plan: BackupRestorePlan): string {
    const records: number = plan.snapshot.days.length;
    const first: string = records > 0 ? plan.snapshot.days[0].dateKey : '—';
    const last: string = records > 0 ? plan.snapshot.days[records - 1].dateKey : '—';
    const lines: string[] = [];
    lines.push(`备份范围：${first} ~ ${last}，共 ${plan.counts.days} 天`);
    lines.push(`绽放 ${plan.counts.bloomed} · 枯萎 ${plan.counts.withered} · ` +
      `补救 ${plan.counts.repaired} · 生长中 ${plan.counts.growing}`);
    lines.push(`花肥将变为 ${plan.snapshot.wallet.fertilizer}，图鉴 ${plan.counts.catalogUnlocked}/9`);
    lines.push('');
    lines.push('导入会整包覆盖当前的记录、设置、花肥与图鉴，建议先导出当前数据。');
    lines.push('导入后历史未完成的花会结算为枯萎。');
    if (plan.warnings.length > 0) {
      const shown: string = plan.warnings.slice(0, 3).join('；');
      const more: string = plan.warnings.length > 3 ? '…' : '';
      lines.push(`校验提示：${shown}${more}`);
    }
    return lines.join('\n');
  }

  private confirmImport(result: BackupImportResult): void {
    const plan: BackupRestorePlan | null = result.plan;
    if (plan === null) {
      return;
    }
    const options: DialogOptions = new DialogOptions();
    options.key = 'settings-import-confirm';
    options.title = '导入备份';
    options.message = `文件：${result.fileName}\n${this.importSummary(plan)}`;
    options.primaryText = '覆盖导入';
    options.secondaryText = '取消';
    options.hasSecondary = true;
    options.dismissOnMask = false;
    options.onConfirm = (): void => {
      this.commitImport(plan);
    };
    const shown: boolean = this.dialog.show(options);
    hilog.info(DOMAIN, TAG, '[GOD] backup import confirm shown=%{public}d', shown ? 1 : 0);
  }

  private async commitImport(plan: BackupRestorePlan): Promise<void> {
    const repo: IDataRepository | null = DataService.getRepository();
    if (repo === null) {
      this.showMessage('导入失败', this.errorMessage(BACKUP_EXPORT_REPO_MISSING));
      return;
    }
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    this.busy = true;
    this.actionLabel = '正在写入…';
    this.onBusyChange(true);
    try {
      const previousSettings: Settings = repo.getSettings();
      const previousReminderId: number = previousSettings.reminderId === undefined ?
        -1 : previousSettings.reminderId;
      await ReminderService.cancel(previousReminderId);
      await repo.replaceAll(plan.snapshot);
      await repo.flush();
      await ReminderService.rearm(repo, context);
      await CardBridge.refreshAll(repo);
      hilog.info(DOMAIN, TAG, '[GOD] backup import committed days=%{public}d',
        plan.snapshot.days.length);
      this.showImportSuccess(plan.counts.days);
    } catch (err) {
      hilog.error(DOMAIN, TAG, '[GOD] backup import commit failed: %{public}s',
        (err as Error).message);
      this.showMessage('导入失败', this.errorMessage(BACKUP_IMPORT_COMMIT_FAILED));
    } finally {
      this.busy = false;
      this.actionLabel = '';
      this.onBusyChange(false);
    }
  }

  private showImportSuccess(days: number): void {
    const options: DialogOptions = new DialogOptions();
    options.key = 'settings-import-success';
    options.title = '导入成功';
    options.message = `已导入 ${days} 天记录，正在重新载入花园。`;
    options.primaryText = '重新载入';
    options.hasSecondary = false;
    options.dismissOnMask = false;
    options.onConfirm = (): void => {
      this.resetShell();
    };
    options.onCancel = (): void => {
      this.resetShell();
    };
    const shown: boolean = this.dialog.show(options);
    if (!shown) {
      this.resetShell();
    }
  }

  private resetShell(): void {
    AppStorage.setOrCreate<number>(SHELL_RESET_KEY, Date.now());
    hilog.info(DOMAIN, TAG, '%{public}s', '[GOD] backup import reload signalled');
  }

  build() {
    SoftCard({
      title: '数据备份',
      subtitle: '导出 ZIP 分享，或导入全部记录、花肥、图鉴与设置',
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
        Text('导入为整包覆盖，建议先导出一份当前数据')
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
        label: this.busy ? this.actionLabel : '导出并分享 ZIP',
        isEnabled: this.isEnabled && !this.busy,
        onTap: (): void => {
          this.runExport();
        }
      })
        .width('100%')
        .margin({ top: ThemeSpace.MD })

      AppButton({
        label: this.busy ? this.actionLabel : '导入数据（ZIP）',
        variant: ButtonVariant.GHOST,
        isEnabled: this.isEnabled && !this.busy,
        onTap: (): void => {
          this.runImport();
        }
      })
        .width('100%')
        .margin({ top: ThemeSpace.SM })
    }
  }
}
