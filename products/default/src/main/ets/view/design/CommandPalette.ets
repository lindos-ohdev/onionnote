import { AppCommand } from '../../viewmodel/AppCommand';

/**
 * Material 3 命令面板浮层：顶部模态，模糊蒙层 + 圆角卡片。
 * 关键词过滤在组件内部完成（命令列表为静态数据）。
 */
@ComponentV2
export struct CommandPalette {
  @Param commands: AppCommand[] = [];
  @Event onRun: (command: AppCommand) => void = (command: AppCommand): void => {};
  @Event onClose: () => void = (): void => {};

  @Local keyword: string = '';

  build() {
      Column() {
        Row({ space: 10 }) {
          SymbolGlyph($r('sys.symbol.arrow_left_arrow_right_and_rectangle_portrait'))
            .fontSize(18)
            .fontColor([$r('app.color.design_accent')])
            .width(20)
            .height(20)
          TextInput({
            placeholder: $r('app.string.command_placeholder'),
            text: this.keyword
          })
            .layoutWeight(1)
            .backgroundColor(Color.Transparent)
            .padding({ left: 0, right: 8 })
            .height(44)
            .fontSize(16)
            .placeholderColor($r('app.color.design_text_secondary'))
            .placeholderFont({ size: 15 })
            .fontColor($r('app.color.design_text_primary'))
            .caretColor($r('app.color.design_accent'))
            .onChange((value: string) => {
              this.keyword = value;
            })
          if (this.keyword.length > 0) {
            SymbolGlyph($r('sys.symbol.xmark_circle_fill'))
              .fontSize(16)
              .fontColor([$r('app.color.design_text_secondary')])
              .width(18)
              .height(18)
              .onClick(() => {
                this.keyword = '';
              })
          }
          Stack() {
            SymbolGlyph($r('sys.symbol.xmark'))
              .fontSize(16)
              .fontColor([$r('app.color.design_text_secondary')])
              .width(18)
              .height(18)
          }
          .width(32)
          .height(32)
          .borderRadius(16)
          .backgroundColor($r('app.color.design_surface_solid'))
          .alignContent(Alignment.Center)
          .onClick(() => {
            this.onClose();
          })
        }
        .width('100%')
        .padding({ left: 16, right: 12, top: 4, bottom: 4 })
        .backgroundColor($r('app.color.design_elevated'))

        Divider()
          .color($r('app.color.design_divider'))

        List() {
          ForEach(this.filteredCommands(), (command: AppCommand) => {
            ListItem() {
              Row({ space: 10 }) {
                SymbolGlyph($r('sys.symbol.chevron_right'))
                  .fontSize(14)
                  .fontColor([$r('app.color.design_text_secondary')])
                  .width(16)
                  .height(16)
                Text(command.title)
                  .fontSize(15)
                  .fontColor($r('app.color.design_text_primary'))
                  .layoutWeight(1)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                if (command.hint.length > 0) {
                  Text(command.hint)
                    .fontSize(12)
                    .fontColor($r('app.color.design_text_secondary'))
                }
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 12, bottom: 12 })
              .borderRadius(14)
              .onClick(() => {
                this.onRun(command);
              })
            }
          }, (command: AppCommand): string => `cmd_${command.id}`)
        }
        .layoutWeight(1)
        .width('100%')
        .padding(8)
        .nestedScroll({
          scrollForward: NestedScrollMode.PARENT_FIRST,
          scrollBackward: NestedScrollMode.SELF_FIRST
        })
      }
      .width('100%')
      .height('100%')
      .alignItems(HorizontalAlign.Start)
  }

  /** 按关键词过滤命令。 */
  private filteredCommands(): AppCommand[] {
    const keyword: string = this.keyword.trim().toLowerCase();
    if (keyword.length === 0) {
      return this.commands;
    }
    const result: AppCommand[] = [];
    for (const command of this.commands) {
      if (command.title.toLowerCase().includes(keyword)) {
        result.push(command);
      }
    }
    return result;
  }
}
