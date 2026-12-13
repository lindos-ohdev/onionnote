/**
 * 搜索结果计数行 + 多选入口/操作条。
 * 从 DesignIndex 提取为独立组件，避免 God-file 继续膨胀。
 */
@ComponentV2
export struct SearchResultHeader {
  @Param countLabel: ResourceStr = '';
  @Param selecting: boolean = false;
  @Param selectedCount: number = 0;
  @Param hasResults: boolean = false;
  @Event onStartSelect: () => void = (): void => {};
  @Event onCancel: () => void = (): void => {};
  @Event onTrash: () => void = (): void => {};

  build() {
    Row({ space: 8 }) {
      Text(this.countLabel)
        .fontSize(12)
        .fontColor($r('app.color.design_text_secondary'))
        .layoutWeight(1)
      if (this.selecting) {
        Text($r('app.string.search_selected_count', this.selectedCount))
          .fontSize(12)
          .fontColor($r('app.color.design_text_secondary'))
        Text($r('app.string.action_cancel'))
          .fontSize(12)
          .fontColor($r('app.color.design_text_primary'))
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .borderRadius(12)
          .backgroundColor($r('app.color.design_elevated'))
          .onClick(() => {
            this.onCancel();
          })
        Text($r('app.string.action_trash'))
          .fontSize(12)
          .fontColor($r('app.color.design_on_accent'))
          .padding({ left: 12, right: 12, top: 5, bottom: 5 })
          .borderRadius(12)
          .backgroundColor($r('app.color.design_accent'))
          .onClick(() => {
            this.onTrash();
          })
      } else if (this.hasResults) {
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
