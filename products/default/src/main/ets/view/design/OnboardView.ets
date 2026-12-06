/**
 * Material 3 零仓库首启全屏门户：顶部安全操作栏（2in1 拖动热区 + 外观/关于入口）+
 * 品牌欢迎视觉 + 三入口分组卡片（新建本地仓库 / 导入 zip 仓库 / 从 WebDAV 同步恢复）。
 */
@ComponentV2
export struct OnboardView {
  @Param topInset: number = 0;
  @Param bottomInset: number = 0;
  @Param decorAvoidWidthVp: number = 0;
  /** WebDAV 是否已保存配置（影响同步恢复入口描述文案）。 */
  @Param syncConfigured: boolean = false;
  @Event onCreateVault: () => void = (): void => {};
  @Event onImportVault: () => void = (): void => {};
  @Event onSyncRestore: () => void = (): void => {};
  @Event onOpenAppearance: () => void = (): void => {};
  @Event onOpenAbout: () => void = (): void => {};
  @Event onStartWindowMove: () => void = (): void => {};

  build() {
    Column() {
      Row({ space: 8 }) {
        Blank()
          .layoutWeight(1)
          .height('100%')
          .onTouch((event: TouchEvent) => {
            if (event.type === TouchType.Down) {
              this.onStartWindowMove();
            }
          })

        Stack() {
          SymbolGlyph($r('sys.symbol.paintbrush'))
            .fontSize(18)
            .fontColor([$r('app.color.design_text_primary')])
            .width(20)
            .height(20)
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor($r('app.color.design_glass_bg'))
        .backgroundBlurStyle(BlurStyle.Thin)
        .border({ width: 1, color: $r('app.color.design_glass_stroke') })
        .alignContent(Alignment.Center)
        .hoverEffect(HoverEffect.Highlight)
        .accessibilityText($r('app.string.design_more_appearance'))
        .onClick(() => {
          this.onOpenAppearance();
        })

        Stack() {
          SymbolGlyph($r('sys.symbol.info_circle'))
            .fontSize(18)
            .fontColor([$r('app.color.design_text_primary')])
            .width(20)
            .height(20)
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor($r('app.color.design_glass_bg'))
        .backgroundBlurStyle(BlurStyle.Thin)
        .border({ width: 1, color: $r('app.color.design_glass_stroke') })
        .alignContent(Alignment.Center)
        .hoverEffect(HoverEffect.Highlight)
        .accessibilityText($r('app.string.design_more_about'))
        .onClick(() => {
          this.onOpenAbout();
        })
      }
      .width('100%')
      .height(this.topInset + 52)
      .padding({ top: this.topInset + 4, left: 16, right: 16 + this.decorAvoidWidthVp })
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column() {
          Blank()
            .layoutWeight(1)

          Column() {
            Column() {
              SymbolGlyph($r('sys.symbol.doc_plaintext'))
                .fontSize(48)
                .fontColor([$r('app.color.design_accent')])
                .width(48)
                .height(48)
            }
            .width(96)
            .height(96)
            .borderRadius(28)
            .backgroundColor($r('app.color.design_elevated'))
            .justifyContent(FlexAlign.Center)

            Text($r('app.string.welcome_title'))
              .fontSize(26)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.design_text_primary'))
              .margin({ top: 24 })
            Text($r('app.string.welcome_desc'))
              .fontSize(14)
              .lineHeight(21)
              .fontColor($r('app.color.design_text_secondary'))
              .textAlign(TextAlign.Center)
              .margin({ top: 8 })
              .padding({ left: 16, right: 16 })
          }
          .width('100%')
          .constraintSize({ maxWidth: 440 })
          .alignItems(HorizontalAlign.Center)

          Blank()
            .layoutWeight(1.2)

          Column() {
            this.onboardRow($r('sys.symbol.square_and_pencil'), $r('app.string.onboard_create_title'),
              $r('app.string.onboard_create_desc'), 0)
            Divider()
              .color($r('app.color.design_divider'))
              .margin({ left: 66, right: 14 })
            this.onboardRow($r('sys.symbol.folder'), $r('app.string.onboard_import_title'),
              $r('app.string.onboard_import_desc'), 1)
            Divider()
              .color($r('app.color.design_divider'))
            this.onboardRow($r('sys.symbol.arrow_clockwise'), $r('app.string.onboard_sync_title'),
              this.syncConfigured ? $r('app.string.onboard_sync_done')
                : $r('app.string.onboard_sync_desc'), 2)
          }
          .width('100%')
          .constraintSize({ maxWidth: 440 })
          .padding(6)
          .borderRadius(24)
          .backgroundColor($r('app.color.design_surface_solid'))
          .border({ width: 1, color: $r('app.color.design_stroke') })
          .shadow({ radius: 24, color: $r('app.color.design_shadow'), offsetY: 8 })
          .margin({ top: 24 })
        }
        .width('100%')
        .constraintSize({ minHeight: '100%' })
        .alignItems(HorizontalAlign.Center)
        .padding({ left: 24, right: 24, top: 8, bottom: this.bottomInset + 24 })
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.design_bg'))
  }

  /** 引导操作行。action：0 新建仓库 / 1 导入仓库 / 2 从 WebDAV 同步恢复。 */
  @Builder
  onboardRow(icon: Resource, title: ResourceStr, desc: ResourceStr, action: number) {
    Row() {
      Column() {
        SymbolGlyph(icon)
          .fontSize(22)
          .fontColor([$r('app.color.design_accent')])
          .width(24)
          .height(24)
      }
      .width(44)
      .height(44)
      .borderRadius(22)
      .backgroundColor($r('app.color.design_elevated'))
      .justifyContent(FlexAlign.Center)

      Column() {
        Text(title)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.design_text_primary'))
          .maxLines(1)
        Text(desc)
          .fontSize(12)
          .fontColor($r('app.color.design_text_secondary'))
          .maxLines(2)
          .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ left: 12, right: 8 })

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([$r('app.color.design_text_secondary')])
        .width(18)
        .height(18)
    }
    .width('100%')
    .padding({ top: 10, bottom: 10, left: 10, right: 14 })
    .borderRadius(18)
    .alignItems(VerticalAlign.Center)
    .hoverEffect(HoverEffect.Highlight)
    .onClick(() => {
      if (action === 0) {
        this.onCreateVault();
      } else if (action === 1) {
        this.onImportVault();
      } else {
        this.onSyncRestore();
      }
    })
  }
}
