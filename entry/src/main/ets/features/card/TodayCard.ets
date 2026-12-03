// M8 桌面卡片 UI：只渲染 formBindingData 注入的字段，不 import 业务、不读存储。
// 色值来自 Mint Sunshine（Theme.ets）；卡片进程隔离，故在此本地保留一份。
let storage: LocalStorage = new LocalStorage();

@Entry(storage)
@Component
struct GardenTodayCard {
  @LocalStorageProp('dateLabel') dateLabel: string = '今天';
  @LocalStorageProp('statusText') statusText: string = '今天的花还没种';
  @LocalStorageProp('flowerName') flowerName: string = '';
  @LocalStorageProp('flowerColor') flowerColor: string = '#A4BD82';
  @LocalStorageProp('streakText') streakText: string = '从今天开始';
  @LocalStorageProp('monthText') monthText: string = '本月 0 朵';
  @LocalStorageProp('reminderText') reminderText: string = '提醒未开';
  @LocalStorageProp('ctaText') ctaText: string = '去种花';
  @LocalStorageProp('planted') planted: boolean = false;

  private openPlant(): void {
    postCardAction(this, {
      action: 'router',
      abilityName: 'EntryAbility',
      params: { target: 'plant' }
    });
  }

  build() {
    Column() {
      Row() {
        Text(this.dateLabel)
          .fontSize(12)
          .fontColor('#55745A')
          .layoutWeight(1)
          .maxLines(1)
        Text(this.monthText)
          .fontSize(11)
          .fontColor('#80634D')
          .maxLines(1)
      }
      .width('100%')

      Row({ space: 10 }) {
        Image($r('app.media.ic_flower'))
          .width(34)
          .height(34)
          .padding(7)
          .borderRadius(17)
          .backgroundColor('#FFF0D7')
          .objectFit(ImageFit.Contain)
          .fillColor(this.flowerColor)
        Column({ space: 2 }) {
          Text(this.statusText)
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor('#55745A')
            .maxLines(1)
          Text(this.planted ? this.flowerName : this.reminderText)
            .fontSize(11)
            .fontColor('#80634D')
            .maxLines(1)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
      .layoutWeight(1)
      .alignItems(VerticalAlign.Center)

      Row({ space: 6 }) {
        Text(this.streakText)
          .fontSize(10)
          .fontColor('#80634D')
          .layoutWeight(1)
          .maxLines(1)
        // 迷你版七层按钮：投影留白 → 底部厚度 → 外描边 → 主体 → 内描边 → 顶部高光 → 文字。
        // 色值对应 ThemeButtonSkin.MINT（#B8D9B4 / #8FB287 / #A3C99B / #3F5B46）。
        Row() {
          Row() {
            Row() {
              Text(this.ctaText)
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor('#3F5B46')
                .maxLines(1)
            }
            .height('100%')
            .padding({ left: 14, right: 14 })
            .border({ width: 0.8, color: '#99FFFFFF' })
            .borderRadius(14)
          }
          .height('100%')
          .padding(1)
          .borderRadius(14)
          .border({ width: 1, color: '#A3C99B' })
          .backgroundColor('#B8D9B4')
          .linearGradient({
            angle: 180,
            colors: [
              ['#8FFFFFFF', 0.0],
              ['#00FFFFFF', 0.6]
            ]
          })
        }
        .height(30)
        .padding({ bottom: 2 })
        .borderRadius(14)
        .backgroundColor('#8FB287')
        .onClick(() => {
          this.openPlant();
        })
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding(14)
    .backgroundColor('#FFF9EB')
    .borderRadius(20)
    .border({ width: 1, color: '#F1D9B8' })
  }
}
