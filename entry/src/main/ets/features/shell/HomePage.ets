import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppButton, ButtonVariant } from '../../components/AppButton';
import { PROBE_ENABLED } from '../../core/BuildFlags';
import { DataService } from '../../core/DataService';
import {
  NavigationController,
  ROUTE_PROBE_3D,
  ROUTE_PROBE_M1,
  ROUTE_PROBE_UI
} from '../../core/NavigationController';
import { SafeArea, SafeAreaInsets } from '../../core/SafeArea';
import { ThemeColor, ThemeFont, ThemeMoodColor, ThemeRadius, ThemeSpace } from '../../core/Theme';
import { DayMode, DayRecord, DayStatus } from '../../data/Dto';
import { FlowerContentDef, flowerContentOf } from '../../data/FlowerDefs';
import { IDataRepository } from '../../data/RepositoryPort';
import { toDayKey } from '../../domain/dateKey';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';
const FALLBACK_TOP_VP: number = 28;
const FALLBACK_BOTTOM_VP: number = 20;
const PANEL_BORDER_WIDTH: number = 1;
const HALO_SIZE_VP: number = 46;
const HALO_OPACITY: number = 0.28;

function stageText(stage: number): string {
  if (stage <= 0) {
    return '种子';
  }
  if (stage === 1) {
    return '发芽';
  }
  if (stage === 2) {
    return '长叶';
  }
  if (stage === 3) {
    return '花苞';
  }
  return '绽放';
}

function statusText(status: DayStatus): string {
  if (status === 'withered') {
    return '已枯萎';
  }
  if (status === 'repaired') {
    return '已补救';
  }
  if (status === 'growing') {
    return '生长中';
  }
  return '已绽放';
}

function modeText(mode: DayMode): string {
  if (mode === 'habit') {
    return '自定义习惯';
  }
  if (mode === 'task') {
    return '每日任务';
  }
  if (mode === 'mood') {
    return '心情记录';
  }
  return '每日打卡';
}

function formatToday(now: Date): string {
  return `${now.getMonth() + 1} 月 ${now.getDate()} 日`;
}

/**
 * M4 产品首页：Navigation 根内容。
 * 只读 DataService（今日状态 + 花肥），写操作全部交给种花/设置等页面。
 */
@Component
export struct HomePage {
  onPlant: () => void = () => {
  };
  onGarden: () => void = () => {
  };
  onCatalog: () => void = () => {
  };
  onSettings: () => void = () => {
  };

  @State insets: SafeAreaInsets = new SafeAreaInsets();
  @State repoReady: boolean = false;
  @State hasToday: boolean = false;
  @State flowerName: string = '';
  @State flowerMeaning: string = '';
  @State flowerColor: string = ThemeColor.ACCENT;
  @State stageLabel: string = '';
  @State statusLabel: string = '';
  @State modeLabel: string = '';
  @State fertilizer: number = 0;
  @State todayLabel: string = '';

  private readonly nav: NavigationController = NavigationController.getInstance();

  aboutToAppear(): void {
    this.measureSafeArea();
    this.refresh();
  }

  private async measureSafeArea(): Promise<void> {
    this.insets = await SafeArea.measure(this.getUIContext());
  }

  /** 只读快照：今日记录、花名/阶段/状态、花肥库存。 */
  private refresh(): void {
    this.todayLabel = formatToday(new Date());
    const repo: IDataRepository | null = DataService.getRepository();
    if (repo === null) {
      this.repoReady = false;
      this.hasToday = false;
      this.fertilizer = 0;
      hilog.warn(DOMAIN, TAG, '%{public}s', '[GOD] home refresh skipped, repo=null');
      return;
    }
    this.repoReady = true;
    try {
      this.fertilizer = repo.getWallet().fertilizer;
      const today: DayRecord | null = repo.getDay(toDayKey(new Date()));
      if (today === null) {
        this.hasToday = false;
        this.flowerName = '';
        this.flowerMeaning = '';
        this.stageLabel = '';
        this.statusLabel = '';
        this.modeLabel = '';
        return;
      }
      const content: FlowerContentDef = flowerContentOf(today.flowerId);
      this.hasToday = true;
      this.flowerName = content.name;
      this.flowerMeaning = content.meaning;
      this.flowerColor = ThemeMoodColor.colorOf(today.colorId);
      this.stageLabel = stageText(today.stage);
      this.statusLabel = statusText(today.status);
      this.modeLabel = modeText(today.mode);
      hilog.info(DOMAIN, TAG, '[GOD] home today flower=%{public}s stage=%{public}d status=%{public}s',
        content.id, today.stage, today.status);
    } catch (err) {
      this.repoReady = false;
      hilog.error(DOMAIN, TAG, '[GOD] home refresh failed: %{public}s', (err as Error).message);
    }
  }

  private topPadding(): number {
    return this.insets.top > 0 ? this.insets.top + ThemeSpace.XL : FALLBACK_TOP_VP;
  }

  private bottomPadding(): number {
    return this.insets.bottom > 0 ? this.insets.bottom + ThemeSpace.SECTION : FALLBACK_BOTTOM_VP;
  }

  private emptyHint(): string {
    return this.repoReady ? '种下今天，第一朵花会在这里发光' : '数据未就绪，稍后重试';
  }

  build() {
    Stack() {
      Text('')
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 165,
          colors: [
            [ThemeColor.BG_ROOT, 0.0],
            [ThemeColor.BG_SURFACE_ALT, 0.55],
            [ThemeColor.BG_ROOT, 1.0]
          ]
        })
        .hitTestBehavior(HitTestMode.None)

      Scroll() {
        Column({ space: ThemeSpace.SECTION }) {
          Row({ space: ThemeSpace.LG }) {
            Column({ space: ThemeSpace.XS }) {
              Text('日历花园')
                .fontSize(ThemeFont.DISPLAY)
                .fontWeight(FontWeight.Bold)
                .fontColor(ThemeColor.TEXT_PRIMARY)
              Text('Garden of Days')
                .fontSize(ThemeFont.MICRO)
                .fontColor(ThemeColor.TEXT_MUTED)
                .letterSpacing(2)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            Column({ space: ThemeSpace.XS }) {
              Text(`${this.fertilizer}`)
                .fontSize(ThemeFont.TITLE)
                .fontWeight(FontWeight.Medium)
                .fontColor(ThemeColor.ACCENT)
              Text('花肥')
                .fontSize(ThemeFont.TINY)
                .fontColor(ThemeColor.TEXT_TERTIARY)
            }
            .alignItems(HorizontalAlign.End)
          }
          .width('100%')

          Column({ space: ThemeSpace.MD }) {
            Row({ space: ThemeSpace.LG }) {
              Text('今日')
                .fontSize(ThemeFont.LABEL)
                .fontColor(ThemeColor.TEXT_TERTIARY)
              Blank()
              Text(this.todayLabel)
                .fontSize(ThemeFont.MICRO)
                .fontColor(ThemeColor.TEXT_DIM)
            }
            .width('100%')

            if (this.hasToday) {
              Row({ space: ThemeSpace.XXL }) {
                Stack({ alignContent: Alignment.Center }) {
                  Circle({ width: HALO_SIZE_VP, height: HALO_SIZE_VP })
                    .fill(this.flowerColor)
                    .opacity(HALO_OPACITY)
                  Circle({ width: 18, height: 18 })
                    .fill(this.flowerColor)
                }
                .width(HALO_SIZE_VP)
                .height(HALO_SIZE_VP)

                Column({ space: ThemeSpace.XS }) {
                  Text('今日已种花')
                    .fontSize(ThemeFont.HEADLINE)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.flowerColor)
                  Text(`${this.flowerName} · ${this.flowerMeaning}`)
                    .fontSize(ThemeFont.CAPTION)
                    .fontColor(ThemeColor.TEXT_SECONDARY)
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(`${this.statusLabel} · ${this.stageLabel} · ${this.modeLabel}`)
                    .fontSize(ThemeFont.MICRO)
                    .fontColor(ThemeColor.TEXT_TERTIARY)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
            } else {
              Column({ space: ThemeSpace.XS }) {
                Text('今天还未种花')
                  .fontSize(ThemeFont.HEADLINE)
                  .fontColor(ThemeColor.TEXT_SECONDARY)
                Text(this.emptyHint())
                  .fontSize(ThemeFont.CAPTION)
                  .fontColor(ThemeColor.TEXT_MUTED)
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(ThemeSpace.SECTION)
          .backgroundColor(ThemeColor.BG_SURFACE)
          .borderRadius(ThemeRadius.MD)
          .border({ width: PANEL_BORDER_WIDTH, color: ThemeColor.BORDER })

          Column({ space: ThemeSpace.XXL }) {
            AppButton({
              label: '今日种花',
              onTap: (): void => {
                this.onPlant();
              }
            })
              .width('100%')

            Row({ space: ThemeSpace.LG }) {
              AppButton({
                label: '花园',
                variant: ButtonVariant.GHOST,
                onTap: (): void => {
                  this.onGarden();
                }
              })
                .layoutWeight(1)
              AppButton({
                label: '图鉴',
                variant: ButtonVariant.GHOST,
                onTap: (): void => {
                  this.onCatalog();
                }
              })
                .layoutWeight(1)
              AppButton({
                label: '设置',
                variant: ButtonVariant.GHOST,
                onTap: (): void => {
                  this.onSettings();
                }
              })
                .layoutWeight(1)
            }
            .width('100%')

            Text('花园里，每一天都是一朵会发光的花')
              .fontSize(ThemeFont.MICRO)
              .fontColor(ThemeColor.TEXT_DIM)
              .width('100%')
              .textAlign(TextAlign.Center)
          }
          .width('100%')

          if (PROBE_ENABLED) {
            Column({ space: ThemeSpace.MD }) {
              Text('调试 · 探针')
                .fontSize(ThemeFont.MICRO)
                .fontColor(ThemeColor.TEXT_DIM)
                .width('100%')
              Row({ space: ThemeSpace.LG }) {
                AppButton({
                  label: 'ProbeM1',
                  compact: true,
                  variant: ButtonVariant.GHOST,
                  onTap: (): void => {
                    this.nav.push(ROUTE_PROBE_M1);
                  }
                })
                  .layoutWeight(1)
                AppButton({
                  label: 'Probe3D',
                  compact: true,
                  variant: ButtonVariant.GHOST,
                  onTap: (): void => {
                    this.nav.push(ROUTE_PROBE_3D);
                  }
                })
                  .layoutWeight(1)
                AppButton({
                  label: 'ProbeUI',
                  compact: true,
                  variant: ButtonVariant.GHOST,
                  onTap: (): void => {
                    this.nav.push(ROUTE_PROBE_UI);
                  }
                })
                  .layoutWeight(1)
              }
              .width('100%')
            }
            .width('100%')
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({
          left: ThemeSpace.PAGE,
          right: ThemeSpace.PAGE,
          top: this.topPadding(),
          bottom: this.bottomPadding()
        })
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeColor.BG_ROOT)
    .onVisibleAreaChange([0.0, 1.0], (isVisible: boolean, _ratio: number): void => {
      if (isVisible) {
        this.refresh();
      }
    })
  }
}
