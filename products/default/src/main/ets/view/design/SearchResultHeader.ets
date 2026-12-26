/**
 * 搜索结果计数行 + 多选入口/操作条。
 * 从 DesignIndex 提取为独立组件，避免 God-file 继续膨胀。
 */
@ComponentV2
export struct SearchResultHeader {
  @Param countLabel: ResourceStr = '';
  @Param selecting: boolean = false;
  @Param selectedCount: number = 0;
  @Param totalCount: number = 0;
  @Param hasResults: boolean = false;
  @Event onStartSelect: () => void = (): void => {};
  @Event onCancel: () => void = (): void => {};
  @Event onSelectAll: () => void = (): void => {};
  @Event onMove: () => void = (): void => {};
  @Event onTrash: () => void = (): void => {};

  build() {
    if (this.selecting) {
      Flex({
        wrap: FlexWrap.Wrap,
        justifyContent: FlexAlign.End,
        alignItems: ItemAlign.Center
      }) {
        Text(this.selectedCount >= this.totalCount && this.totalCount > 0 ?
          $r('app.string.action_deselect_all') : $r('app.string.action_select_all'))
          .fontSize(12)
          .fontColor($r('app.color.design_accent'))
          .padding({ left: 8, right: 8, top: 5, bottom: 5 })
          .margin({ left: 4, top: 2, bottom: 2 })
          .onClick(() => {
            this.onSelectAll();
          })
        Text($r('app.string.action_cancel'))
          .fontSize(12)
          .fontColor($r('app.color.design_text_primary'))
          .padding({ left: 9, right: 9, top: 5, bottom: 5 })
          .borderRadius(12)
          .backgroundColor($r('app.color.design_elevated'))
          .margin({ left: 4, top: 2, bottom: 2 })
          .onClick(() => {
            this.onCancel();
          })
        Text($r('app.string.action_move'))
          .fontSize(12)
          .fontColor($r('app.color.design_text_primary'))
          .padding({ left: 9, right: 9, top: 5, bottom: 5 })
          .borderRadius(12)
          .backgroundColor($r('app.color.design_elevated'))
          .margin({ left: 4, top: 2, bottom: 2 })
          .enabled(this.selectedCount > 0)
          .opacity(this.selectedCount > 0 ? 1 : 0.4)
          .onClick(() => {
            this.onMove();
          })
        Text($r('app.string.action_trash'))
          .fontSize(12)
          .fontColor($r('app.color.design_on_accent'))
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .borderRadius(12)
          .backgroundColor($r('app.color.design_accent'))
          .margin({ left: 4, top: 2, bottom: 2 })
          .enabled(this.selectedCount > 0)
          .opacity(this.selectedCount > 0 ? 1 : 0.4)
          .onClick(() => {
            this.onTrash();
          })
      }
      .width('100%')
    } else {
      Row({ space: 8 }) {
        Text(this.countLabel)
          .fontSize(12)
          .fontColor($r('app.color.design_text_secondary'))
          .layoutWeight(1)
        if (this.hasResults) {
          Text($r('app.string.search_select'))
            .fontSize(12)
            .fontColor($r('app.color.design_accent'))
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .onClick(() => {
              this.onStartSelect();
            })
        }
      }
      .width('100%')
    }
  }
}
