/**
 * 全应用统一的云朵天空背景。
 * 使用原型导出的云海贴图铺满整屏，再叠一层极淡的薄荷→暖阳渐变统一色调。
 * 仅作背景，不参与命中测试；页面内容叠在其上（Stack 首子节点）。
 */
@Component
export struct AppBackground {
  build() {
    Stack() {
      Image($r('app.media.god_cloud_bg'))
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
        .interpolation(ImageInterpolation.High)
        .hitTestBehavior(HitTestMode.None)

      Text('')
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 180,
          colors: [
            ['#26CFE9DE', 0.0],
            ['#00EAF0DA', 0.42],
            ['#1FF8EFD6', 1.0]
          ]
        })
        .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .height('100%')
  }
}
