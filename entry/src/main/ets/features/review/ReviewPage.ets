// AI 回顾页：月度 / 年度共用一套骨架，状态按原型 19 / 19a / 19b / 19c 切换。
// 只读 Repository 与 AiReviewService；不直接读写存储、不接触 http。
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppButton, ButtonVariant } from '../../components/AppButton';
import { NavBackButton } from '../../components/NavBackButton';
import { AiReviewService, ReviewResult, ReviewStatus } from '../../core/AiReviewService';
import { DataService } from '../../core/DataService';
import { NavigationController } from '../../core/NavigationController';
import { SafeArea, SafeAreaInsets } from '../../core/SafeArea';
import {
  ThemeColor,
  ThemeFont,
  ThemePaper,
  ThemeRadius,
  ThemeShadow,
  ThemeSpace
} from '../../core/Theme';
import { AiReview, ReviewKind, ReviewSection } from '../../data/AiDto';
import { IDataRepository } from '../../data/RepositoryPort';
import {
  DayFact,
  EvidenceGroups,
  ReviewFacts,
  evidenceGroups,
  lengthLabelOf,
  staticRecap,
  statusLabelOf,
  toneLabelOf
} from '../../domain/aiReview';

const DOMAIN: number = 0x0000;
const TAG: string = 'GOD';
const FALLBACK_TOP_VP: number = 28;
const FALLBACK_BOTTOM_VP: number = 20;
/** 正文行高（14vp 字号 × 1.7 左右）。 */
const BODY_LINE_HEIGHT: number = 24;

class ReviewPhase {
  static readonly IDLE: string = 'idle';
  static readonly LOADING: string = 'loading';
  static readonly READY: string = 'ready';
  static readonly THIN: string = 'thin';
  static readonly NO_KEY: string = 'no-key';
  static readonly ERROR: string = 'error';
}

function quoteAttribution(review: AiReview | null): string {
  if (review === null || review.quote === null) {
    return '';
  }
  const dateKey: string = review.quote.dateKey;
  if (dateKey.length < 10) {
    return '';
  }
  const month: number = Number(dateKey.substring(5, 7));
  const day: number = Number(dateKey.substring(8, 10));
  const flower: string = review.quote.flowerName;
  const prefix: string = `${month} 月 ${day} 日`;
  return flower.length > 0 ? `${prefix} · ${flower} · 原文摘录` : `${prefix} · 原文摘录`;
}

/**
 * 回顾正文一屏。scope 为 `2026-12`（月度）或 `2026`（年度）。
 * 已生成过的直接展示；没有的显示「让花园写一篇」，由用户手动触发（不自动请求）。
 */
@Component
export struct ReviewPage {
  initialScope: string = '';
  kind: string = 'month';
  onOpenSettings: () => void = (): void => {
  };
  onOpenShare: (month: string) => void = (_month: string): void => {
  };
  onOpenList: () => void = (): void => {
  };

  @State phase: string = ReviewPhase.IDLE;
  @State review: AiReview | null = null;
  @State facts: ReviewFacts | null = null;
  @State errorText: string = '';
  @State evidenceOpen: boolean = false;
  @State insets: SafeAreaInsets = new SafeAreaInsets();

  private readonly nav: NavigationController = NavigationController.getInstance();
  private disposed: boolean = false;

  aboutToAppear(): void {
    this.disposed = false;
    this.measureSafeArea();
    this.reload();
  }

  aboutToDisappear(): void {
    this.disposed = true;
  }

  private async measureSafeArea(): Promise<void> {
    const insets: SafeAreaInsets = await SafeArea.measure(this.getUIContext());
    if (!this.disposed) {
      this.insets = insets;
    }
  }

  private topPadding(): number {
    return this.insets.top > 0 ? this.insets.top + ThemeSpace.LG : FALLBACK_TOP_VP;
  }

  private bottomPadding(): number {
    return this.insets.bottom > 0 ? this.insets.bottom + ThemeSpace.PAGE : FALLBACK_BOTTOM_VP;
  }

  private repo(): IDataRepository | null {
    return DataService.getRepository();
  }

  private reviewKind(): ReviewKind {
    return this.kind === 'year' ? 'year' : 'month';
  }

  private reload(): void {
    const repo: IDataRepository | null = this.repo();
    if (repo === null) {
      this.phase = ReviewPhase.ERROR;
      this.errorText = '数据还没准备好';
      return;
    }
    this.facts = AiReviewService.loadFacts(repo, this.reviewKind(), this.initialScope);
    const existing: AiReview | null = repo.getReview(this.initialScope);
    if (existing !== null) {
      this.review = existing;
      this.phase = ReviewPhase.READY;
      return;
    }
    if (!this.factsReady()) {
      this.phase = ReviewPhase.THIN;
      return;
    }
    this.phase = repo.getAiSettings().apiKey.length === 0 ? ReviewPhase.NO_KEY : ReviewPhase.IDLE;
  }

  private factsReady(): boolean {
    const facts: ReviewFacts | null = this.facts;
    if (facts === null) {
      return false;
    }
    return this.reviewKind() === 'year' ? facts.monthsActive >= 3 : facts.days >= 3;
  }

  private generate(): void {
    const repo: IDataRepository | null = this.repo();
    if (repo === null || this.phase === ReviewPhase.LOADING) {
      return;
    }
    this.phase = ReviewPhase.LOADING;
    this.errorText = '';
    AiReviewService.generate(repo, this.reviewKind(), this.initialScope, Date.now())
      .then((result: ReviewResult): void => {
        if (this.disposed) {
          return;
        }
        this.facts = result.facts;
        if (result.status === ReviewStatus.OK && result.review !== null) {
          this.review = result.review;
          this.phase = ReviewPhase.READY;
          return;
        }
        if (result.status === ReviewStatus.THIN) {
          this.phase = ReviewPhase.THIN;
          return;
        }
        if (result.status === ReviewStatus.NO_KEY) {
          this.phase = ReviewPhase.NO_KEY;
          return;
        }
        this.phase = ReviewPhase.ERROR;
        this.errorText = result.message;
        hilog.error(DOMAIN, TAG, '[GOD] review generate failed status=%{public}s', result.status);
      })
      .catch((err: Error): void => {
        if (!this.disposed) {
          this.phase = ReviewPhase.ERROR;
          this.errorText = err.message;
        }
      });
  }

  private titleText(): string {
    if (this.reviewKind() === 'year') {
      return `${this.initialScope} 年度回顾`;
    }
    const month: number = Number(this.initialScope.substring(5, 7));
    return `${month} 月回顾`;
  }

  private chipText(): string {
    if (this.phase === ReviewPhase.LOADING) {
      return '生成中';
    }
    if (this.phase === ReviewPhase.NO_KEY) {
      return '需要 Key';
    }
    if (this.phase === ReviewPhase.ERROR) {
      return '未完成';
    }
    return 'AI 撰写';
  }

  private chipColor(): string {
    return this.phase === ReviewPhase.ERROR ? ThemeColor.DANGER : ThemeColor.ACCENT;
  }

  private chipBackground(): string {
    return this.phase === ReviewPhase.ERROR ? ThemeColor.BG_SURFACE : ThemeColor.BG_ACCENT_SOFT;
  }

  private scopeCaption(): string {
    const facts: ReviewFacts | null = this.facts;
    const days: number = facts === null ? 0 : facts.days;
    if (this.reviewKind() === 'year') {
      return `${this.initialScope} 年 · ${days} 天有记录`;
    }
    const month: number = Number(this.initialScope.substring(5, 7));
    return `${this.initialScope.substring(0, 4)} 年 ${month} 月 · ${days} 天有记录`;
  }

  private readinessText(): string {
    const facts: ReviewFacts | null = this.facts;
    if (facts === null) {
      return '';
    }
    if (this.reviewKind() === 'year') {
      return `今年只有 ${facts.monthsActive} 个月有记录，至少需要 3 个月`;
    }
    return `这个月只有 ${facts.days} 天记录，回顾至少要 3 天`;
  }

  private sectionsOf(): ReviewSection[] {
    const review: AiReview | null = this.review;
    return review === null ? [] : review.sections;
  }

  private recapLines(): string[] {
    const facts: ReviewFacts | null = this.facts;
    return facts === null ? [] : staticRecap(facts);
  }

  private factsCount(field: string): number {
    const facts: ReviewFacts | null = this.facts;
    if (facts === null) {
      return 0;
    }
    if (field === 'bloomed') {
      return facts.bloomed;
    }
    if (field === 'withered') {
      return facts.withered;
    }
    if (field === 'streak') {
      return facts.longestStreak;
    }
    return facts.days;
  }

  private evidence(): EvidenceGroups {
    const review: AiReview | null = this.review;
    const facts: ReviewFacts | null = this.facts;
    if (review === null || facts === null) {
      return { quoted: [], numeric: [], unused: 0 };
    }
    return evidenceGroups(review, facts);
  }

  private evidenceSummary(): string {
    const groups: EvidenceGroups = this.evidence();
    return `${groups.quoted.length + groups.numeric.length} 条记录 · 引用 ${groups.quoted.length} 条 · 未用到 ${groups.unused} 条`;
  }

  // ---------------------------------------------------------------- 片段

  @Builder
  statCell(label: string, value: number, index: number) {
    Row() {
      if (index > 0) {
        Column()
          .width(1)
          .height(36)
          .backgroundColor(ThemePaper.DIVIDER)
      }
      Column({ space: ThemeSpace.XS }) {
        Text(`${value}`)
          .fontSize(ThemeFont.TITLE)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColor.TEXT_PRIMARY)
        Text(label)
          .fontSize(ThemeFont.TINY)
          .fontColor(ThemeColor.TEXT_FAINT)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Center)
    }
    .layoutWeight(1)
    .height('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  statStrip() {
    Row() {
      this.statCell('记录', this.factsCount('days'), 0)
      this.statCell('绽放', this.factsCount('bloomed'), 1)
      this.statCell('枯萎', this.factsCount('withered'), 2)
      this.statCell('连续', this.factsCount('streak'), 3)
    }
    .width('100%')
    .height(88)
    .backgroundColor(ThemePaper.BODY)
    .borderRadius(ThemeRadius.LG)
    .border({ width: 1, color: ThemePaper.OUTLINE })
    .shadow(ThemeShadow.PAPER)
  }

  @Builder
  heroBlock() {
    Column({ space: ThemeSpace.MD }) {
      Text(this.review === null ? '' : this.review.title)
        .fontSize(ThemeFont.TITLE + 2)
        .fontWeight(FontWeight.Bold)
        .fontColor(ThemeColor.TEXT_PRIMARY)
        .lineHeight(32)
        .width('100%')
      if (this.review !== null && this.review.lede.length > 0) {
        Text(this.review.lede)
          .fontSize(ThemeFont.BODY)
          .fontColor(ThemeColor.TEXT_SECONDARY)
          .width('100%')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  sectionList() {
    ForEach(this.sectionsOf(), (section: ReviewSection) => {
      Column({ space: ThemeSpace.SM }) {
        Text(section.heading)
          .fontSize(ThemeFont.LABEL)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.TEXT_PRIMARY)
          .width('100%')
        Text(section.body)
          .fontSize(ThemeFont.BODY)
          .fontColor(ThemeColor.TEXT_SECONDARY)
          .lineHeight(BODY_LINE_HEIGHT)
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .margin({ bottom: ThemeSpace.SECTION })
    }, (section: ReviewSection) => section.heading)
  }

  @Builder
  quoteCard() {
    Row({ space: ThemeSpace.MD }) {
      Column()
        .width(3)
        .height(46)
        .borderRadius(2)
        .backgroundColor(ThemeColor.SUNSHINE)
      Column({ space: ThemeSpace.SM }) {
        Text(this.review === null || this.review.quote === null ? '' :
          `「${this.review.quote.text}」`)
          .fontSize(ThemeFont.BODY)
          .fontColor(ThemeColor.TEXT_PRIMARY)
          .lineHeight(22)
          .width('100%')
        Text(quoteAttribution(this.review))
          .fontSize(ThemeFont.TINY)
          .fontColor(ThemeColor.TEXT_MUTED)
          .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding(ThemeSpace.SECTION)
    .alignItems(VerticalAlign.Center)
    .backgroundColor(ThemePaper.BODY)
    .borderRadius(ThemeRadius.LG)
    .border({ width: 1, color: ThemePaper.OUTLINE })
    .shadow(ThemeShadow.PAPER)
  }

  @Builder
  evidenceLink() {
    Row({ space: ThemeSpace.MD }) {
      Text(this.review === null ? '' :
        `用到了 ${this.review.sourceDays} 条记录，引用了 ${this.review.quotedKeys.length} 条原文`)
        .fontSize(ThemeFont.MICRO)
        .fontColor(ThemeColor.TEXT_MUTED)
        .layoutWeight(1)
      Text('查看依据 ›')
        .fontSize(ThemeFont.MICRO)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeColor.ACCENT)
        .onClick((): void => {
          this.evidenceOpen = true;
        })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  readyActions() {
    Row({ space: ThemeSpace.XXL }) {
      AppButton({
        label: '换一篇',
        compact: true,
        variant: ButtonVariant.GHOST,
        onTap: (): void => {
          this.generate();
        }
      })
        .layoutWeight(1)
      if (this.reviewKind() !== 'year') {
        AppButton({
          label: '存成回顾长图',
          onTap: (): void => {
            this.onOpenShare(this.initialScope);
          }
        })
          .layoutWeight(2)
      } else {
        AppButton({
          label: '已生成的回顾',
          variant: ButtonVariant.GHOST,
          onTap: (): void => {
            this.onOpenList();
          }
        })
          .layoutWeight(2)
      }
    }
    .width('100%')
  }

  @Builder
  skeletonBar(width: string, height: number) {
    Column()
      .width(width)
      .height(height)
      .borderRadius(height / 2)
      .backgroundColor(ThemePaper.DIVIDER)
  }

  @Builder
  loadingBlock() {
    Column({ space: ThemeSpace.SECTION }) {
      Column({ space: ThemeSpace.MD }) {
        this.skeletonBar('86%', 26)
        this.skeletonBar('55%', 26)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      this.statStrip()

      Column({ space: ThemeSpace.MD }) {
        Text('正在读这个月的记录')
          .fontSize(ThemeFont.CAPTION)
          .fontColor(ThemeColor.TEXT_MUTED)
          .width('100%')
        this.skeletonBar('100%', 13)
        this.skeletonBar('72%', 13)
        this.skeletonBar('86%', 13)
        this.skeletonBar('55%', 13)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Text('数字已经算好，文字还在路上')
        .fontSize(ThemeFont.MICRO)
        .fontColor(ThemeColor.TEXT_FAINT)
        .width('100%')
        .textAlign(TextAlign.Center)
    }
    .width('100%')
  }

  @Builder
  idleBlock() {
    Column({ space: ThemeSpace.SECTION }) {
      this.statStrip()
      Column({ space: ThemeSpace.SM }) {
        Text('让花园写一篇回顾')
          .fontSize(ThemeFont.HEADLINE)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.TEXT_PRIMARY)
          .width('100%')
        Text(`读这 ${this.factsCount('days')} 天的记录，写成一页小结。`)
          .fontSize(ThemeFont.CAPTION)
          .fontColor(ThemeColor.TEXT_MUTED)
          .width('100%')
        Text('数字由本地计算，文字由 AI 写成；备注原文只在你点生成时发出。')
          .fontSize(ThemeFont.MICRO)
          .fontColor(ThemeColor.TEXT_FAINT)
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(ThemeSpace.SECTION)
      .backgroundColor(ThemeColor.BG_SURFACE)
      .borderRadius(ThemeRadius.LG)
      .border({ width: 1, color: ThemeColor.BORDER_SOFT })

      AppButton({
        label: '生成回顾',
        onTap: (): void => {
          this.generate();
        }
      })
        .width('100%')
    }
    .width('100%')
  }

  @Builder
  thinBlock() {
    Column({ space: ThemeSpace.SECTION }) {
      this.statStrip()
      Column({ space: ThemeSpace.SM }) {
        Text('太早了，还写不成一篇')
          .fontSize(ThemeFont.HEADLINE)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.TEXT_PRIMARY)
          .width('100%')
        Text(this.readinessText())
          .fontSize(ThemeFont.CAPTION)
          .fontColor(ThemeColor.TEXT_MUTED)
          .width('100%')
        Text('等记录多一点再来，花园会把这段时间攒着。')
          .fontSize(ThemeFont.MICRO)
          .fontColor(ThemeColor.TEXT_FAINT)
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(ThemeSpace.SECTION)
      .backgroundColor(ThemeColor.BG_SURFACE)
      .borderRadius(ThemeRadius.LG)
      .border({ width: 1, color: ThemeColor.BORDER_SOFT })

      AppButton({
        label: '回到花园',
        onTap: (): void => {
          this.nav.pop();
        }
      })
        .width('100%')
    }
    .width('100%')
  }

  @Builder
  noticeCard(barColor: string, title: string, body: string, sub: string) {
    Row({ space: ThemeSpace.SM }) {
      Column().width(3).height(38).borderRadius(2).backgroundColor(barColor)
      Column({ space: ThemeSpace.XS }) {
        Text(title)
          .fontSize(ThemeFont.BODY + 1)
          .fontWeight(FontWeight.Medium)
          .fontColor(ThemeColor.TEXT_PRIMARY)
          .width('100%')
        Text(body)
          .fontSize(ThemeFont.MICRO)
          .fontColor(ThemeColor.TEXT_FAINT)
          .width('100%')
        if (sub.length > 0) {
          Text(sub)
            .fontSize(ThemeFont.TINY)
            .fontColor(ThemeColor.TEXT_FAINT)
            .width('100%')
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding(ThemeSpace.SECTION)
    .alignItems(VerticalAlign.Center)
    .backgroundColor(ThemePaper.BODY)
    .borderRadius(ThemeRadius.LG)
    .border({ width: 1, color: ThemePaper.OUTLINE })
    .shadow(ThemeShadow.PAPER)
  }

  @Builder
  keyBlock() {
    Column({ space: ThemeSpace.SECTION }) {
      this.noticeCard(ThemeColor.SAKURA, '还没添加 API Key',
        '回顾要用你的 Key 才能写，添加只需一次。', '数字已经算好，先看看这个月。')
      this.statStrip()
      this.factList()
      Text('添加后回到这里点「重试」，就会接着写。')
        .fontSize(ThemeFont.MICRO)
        .fontColor(ThemeColor.TEXT_MUTED)
        .width('100%')
      AppButton({
        label: '去设置添加 Key',
        onTap: (): void => {
          this.onOpenSettings();
        }
      })
        .width('100%')
      AppButton({
        label: '这月先不写了',
        compact: true,
        variant: ButtonVariant.GHOST,
        onTap: (): void => {
          this.nav.pop();
        }
      })
        .width('100%')
    }
    .width('100%')
  }

  @Builder
  errorBlock() {
    Column({ space: ThemeSpace.SECTION }) {
      this.noticeCard(ThemeColor.SAKURA, '文字没写完',
        this.errorText.length > 0 ? this.errorText : '网络不太稳，回顾没写完。', '')
      this.statStrip()
      this.factList()
      Text('重试只会补上文字，不会改动你的记录和花肥。')
        .fontSize(ThemeFont.MICRO)
        .fontColor(ThemeColor.TEXT_MUTED)
        .width('100%')
      AppButton({
        label: '重试',
        onTap: (): void => {
          this.generate();
        }
      })
        .width('100%')
      AppButton({
        label: '这月先不写了',
        compact: true,
        variant: ButtonVariant.GHOST,
        onTap: (): void => {
          this.nav.pop();
        }
      })
        .width('100%')
    }
    .width('100%')
  }

  @Builder
  factList() {
    Column({ space: ThemeSpace.SM }) {
      Text(this.reviewKind() === 'year' ? '这一年，花园记得这些' : '这个月，花园记得这些')
        .fontSize(ThemeFont.LABEL)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeColor.TEXT_PRIMARY)
        .width('100%')
      ForEach(this.recapLines(), (line: string) => {
        Row({ space: ThemeSpace.MD }) {
          Column().width(4).height(4).borderRadius(2).backgroundColor(ThemeColor.SUNSHINE)
          Text(line)
            .fontSize(ThemeFont.CAPTION)
            .fontColor(ThemeColor.TEXT_SECONDARY)
            .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }, (line: string) => line)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  evidenceGroup(title: string, rows: DayFact[], quoted: boolean) {
    if (rows.length > 0) {
      Column({ space: ThemeSpace.SM }) {
        Row() {
          Text(title)
            .fontSize(ThemeFont.TINY)
            .fontWeight(FontWeight.Medium)
            .fontColor(quoted ? ThemeColor.ACCENT : ThemeColor.TEXT_MUTED)
            .layoutWeight(1)
          Text(`${rows.length} 条`)
            .fontSize(ThemeFont.TINY)
            .fontColor(ThemeColor.TEXT_FAINT)
        }
        .width('100%')
        ForEach(rows.slice(0, 6), (fact: DayFact) => {
          Row({ space: ThemeSpace.MD }) {
            if (quoted) {
              Column().width(3).height(30).borderRadius(2).backgroundColor(ThemeColor.SUNSHINE)
            }
            Column({ space: 2 }) {
              Text(`${fact.dateKey.substring(5, 7)} 月 ${fact.day} 日 · ${fact.flowerName} · ${statusLabelOf(fact.status)}`)
                .fontSize(ThemeFont.CAPTION)
                .fontColor(ThemeColor.TEXT_PRIMARY)
                .width('100%')
              if (quoted && fact.note.length > 0) {
                Text(`「${fact.note}」`)
                  .fontSize(ThemeFont.TINY)
                  .fontColor(ThemeColor.TEXT_MUTED)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
              }
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }, (fact: DayFact) => fact.dateKey)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  evidenceSheet() {
    Column({ space: ThemeSpace.LG }) {
      Column()
        .width(36)
        .height(4)
        .borderRadius(2)
        .backgroundColor(ThemePaper.OPTION_EDGE)
      Text('这篇回顾用到了')
        .fontSize(ThemeFont.HEADLINE)
        .fontWeight(FontWeight.Bold)
        .fontColor(ThemeColor.TEXT_PRIMARY)
        .width('100%')
      Text(this.evidenceSummary())
        .fontSize(ThemeFont.MICRO)
        .fontColor(ThemeColor.TEXT_MUTED)
        .width('100%')
      this.evidenceGroup('被引用的', this.evidence().quoted, true)
      this.evidenceGroup('只取数字的', this.evidence().numeric, false)
      Text(`没被用到的 ${this.evidence().unused} 条`)
        .fontSize(ThemeFont.TINY)
        .fontColor(ThemeColor.TEXT_FAINT)
        .width('100%')
      Text('回顾只引用你写下的内容，不会补写没发生的事。')
        .fontSize(ThemeFont.MICRO)
        .fontColor(ThemeColor.TEXT_MUTED)
        .width('100%')
      AppButton({
        label: '看完了',
        onTap: (): void => {
          this.evidenceOpen = false;
        }
      })
        .width('100%')
        .margin({ top: ThemeSpace.SM })
    }
    .width('100%')
    .padding(ThemeSpace.PAGE_WIDE)
    .backgroundColor(ThemeColor.BG_RAISED)
    .borderRadius({ topLeft: ThemeRadius.DIALOG, topRight: ThemeRadius.DIALOG })
    .shadow(ThemeShadow.POP)
  }

  @Builder
  header() {
    Row({ space: ThemeSpace.MD }) {
      NavBackButton({
        onTap: (): void => {
          this.nav.pop();
        }
      })
      Text(this.titleText())
        .fontSize(ThemeFont.TITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(ThemeColor.TEXT_PRIMARY)
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(this.chipText())
        .fontSize(ThemeFont.TINY)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.chipColor())
        .padding({
          left: ThemeSpace.XL,
          right: ThemeSpace.XL,
          top: ThemeSpace.SM,
          bottom: ThemeSpace.SM
        })
        .backgroundColor(this.chipBackground())
        .borderRadius(ThemeRadius.PILL)
        .border({ width: 1, color: ThemeColor.BORDER_ACCENT })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: ThemeSpace.PAGE, right: ThemeSpace.PAGE })
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Bottom }) {
        Column() {
          this.header()

          Scroll() {
            Column({ space: ThemeSpace.SECTION }) {
              Text(this.scopeCaption())
                .fontSize(ThemeFont.MICRO)
                .fontColor(ThemeColor.TEXT_MUTED)
                .width('100%')
                .padding({ top: ThemeSpace.SM })

              if (this.phase === ReviewPhase.READY && this.review !== null) {
                this.heroBlock()
                this.statStrip()
                this.sectionList()
                if (this.review.quote !== null) {
                  this.quoteCard()
                }
                this.evidenceLink()
                Text(`由 AI 根据你的记录写成 · ${toneLabelOf(this.review.tone)} · ${lengthLabelOf(this.review.length)}`)
                  .fontSize(ThemeFont.TINY)
                  .fontColor(ThemeColor.TEXT_FAINT)
                  .width('100%')
                  .textAlign(TextAlign.Center)
                this.readyActions()
                Text('数字由花园本地计算')
                  .fontSize(ThemeFont.TINY)
                  .fontColor(ThemeColor.TEXT_FAINT)
                  .width('100%')
                  .textAlign(TextAlign.Center)
              } else if (this.phase === ReviewPhase.LOADING) {
                this.loadingBlock()
              } else if (this.phase === ReviewPhase.THIN) {
                this.thinBlock()
              } else if (this.phase === ReviewPhase.NO_KEY) {
                this.keyBlock()
              } else if (this.phase === ReviewPhase.ERROR) {
                this.errorBlock()
              } else {
                this.idleBlock()
              }

              Row().height(this.bottomPadding())
            }
            .width('100%')
            .padding({ left: ThemeSpace.PAGE, right: ThemeSpace.PAGE })
            .alignItems(HorizontalAlign.Start)
          }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
        }
        .width('100%')
        .height('100%')
        .padding({ top: this.topPadding() })

        if (this.evidenceOpen) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(ThemeColor.MASK)
            .onClick((): void => {
              this.evidenceOpen = false;
            })
          Column() {
            this.evidenceSheet()
          }
          .width('100%')
          .padding({ bottom: this.insets.bottom })
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(ThemeColor.BG_ROOT)
      .backgroundImage($r('app.media.god_cloud_bg'))
      .backgroundImageSize(ImageSize.Cover)
    }
    .hideTitleBar(true)
    .onBackPressed((): boolean => {
      if (this.evidenceOpen) {
        this.evidenceOpen = false;
        return true;
      }
      this.nav.pop();
      return true;
    })
  }
}
