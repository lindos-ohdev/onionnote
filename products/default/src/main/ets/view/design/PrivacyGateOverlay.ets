/**
 * 隐私政策浮层：
 * - 首次启动（viewOnly=false）：强制阅读，未同意前不初始化任何数据与网络；
 * - 设置内查看（viewOnly=true）：仅展示政策全文，右上角关闭。
 * 上架合规要求：隐私政策必须首启可读、应用内可持续访问。
 */
@ComponentV2
export struct PrivacyGateOverlay {
  @Param viewOnly: boolean = false;
  @Param topInset: number = 0;
  @Param bottomInset: number = 0;
  @Event onAgree: () => void = (): void => {};
  @Event onDisagree: () => void = (): void => {};
  @Event onClose: () => void = (): void => {};

  build() {
    Column() {
      Row() {
        Text($r('app.string.privacy_gate_title'))
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.design_text_primary'))
          .layoutWeight(1)
        if (this.viewOnly) {
          Row() {
            SymbolGlyph($r('sys.symbol.xmark'))
              .fontSize(16)
              .fontColor([$r('app.color.design_text_primary')])
          }
          .width(36)
          .height(36)
          .borderRadius(18)
          .backgroundColor($r('app.color.design_glass_bg'))
          .backgroundBlurStyle(BlurStyle.Thin)
          .border({ width: 1, color: $r('app.color.design_glass_stroke') })
          .justifyContent(FlexAlign.Center)
          .onClick(() => {
            this.onClose();
          })
        }
      }
      .width('100%')
      .margin({ bottom: 10 })

      if (!this.viewOnly) {
        Text($r('app.string.privacy_gate_notice'))
          .fontSize(14)
          .fontColor($r('app.color.design_text_primary'))
          .lineHeight(22)
          .width('100%')
          .padding(14)
          .borderRadius(16)
          .backgroundColor($r('app.color.design_surface_solid'))
          .border({ width: 1, color: $r('app.color.design_stroke') })
          .margin({ bottom: 12 })
      }

      Scroll() {
        Column() {
          Text($r('app.string.privacy_policy_doc_title'))
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.design_text_primary'))
            .width('100%')
            .margin({ bottom: 4 })
          Text($r('app.string.privacy_policy_updated'))
            .fontSize(12)
            .fontColor($r('app.color.design_text_secondary'))
            .width('100%')
            .margin({ bottom: 12 })
          Text($r('app.string.privacy_policy_intro'))
            .fontSize(13)
            .fontColor($r('app.color.design_text_secondary'))
            .lineHeight(20)
            .width('100%')
            .margin({ bottom: 12 })
          this.policySection($r('app.string.privacy_p1_title'), $r('app.string.privacy_p1_body'))
          this.policySection($r('app.string.privacy_p2_title'), $r('app.string.privacy_p2_body'))
          this.policySection($r('app.string.privacy_p3_title'), $r('app.string.privacy_p3_body'))
          this.policySection($r('app.string.privacy_p4_title'), $r('app.string.privacy_p4_body'))
          Text($r('app.string.privacy_policy_effective'))
            .fontSize(12)
            .fontColor($r('app.color.design_text_secondary'))
            .width('100%')
            .margin({ top: 4 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)

      if (!this.viewOnly) {
        Column({ space: 10 }) {
          Row() {
            Text($r('app.string.privacy_gate_agree'))
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.design_surface_solid'))
          }
          .width('100%')
          .height(50)
          .borderRadius(25)
          .backgroundColor($r('app.color.design_text_primary'))
          .justifyContent(FlexAlign.Center)
          .onClick(() => {
            this.onAgree();
          })

          Row() {
            Text($r('app.string.privacy_gate_disagree'))
              .fontSize(14)
              .fontColor($r('app.color.design_text_secondary'))
          }
          .width('100%')
          .height(42)
          .justifyContent(FlexAlign.Center)
          .onClick(() => {
            this.onDisagree();
          })
        }
        .width('100%')
        .margin({ top: 12 })
      }
    }
    .width('100%')
    .height('100%')
    .padding({
      left: 20,
      right: 20,
      top: this.topInset + 12,
      bottom: this.bottomInset + 12
    })
    .backgroundColor($r('app.color.design_bg'))
    .onClick((): void => {})
  }

  /** 政策段落：小标题 + 正文。 */
  @Builder
  policySection(title: Resource, body: Resource) {
    Column({ space: 6 }) {
      Text(title)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.design_text_primary'))
      Text(body)
        .fontSize(13)
        .fontColor($r('app.color.design_text_secondary'))
        .lineHeight(20)
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .margin({ bottom: 12 })
  }
}
