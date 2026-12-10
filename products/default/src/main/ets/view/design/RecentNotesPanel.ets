import { RecentNoteItem, VaultViewModel } from '../../viewmodel/VaultViewModel';

/**
 * Material 3 最近访问浮层：顶部居中模态，按访问时间倒序列出笔记。
 */
@ComponentV2
export struct RecentNotesPanel {
  @Param vm: VaultViewModel = new VaultViewModel();
  @Event onOpenNote: (path: string) => void = (path: string): void => {};
  @Event onClose: () => void = (): void => {};

  aboutToAppear(): void {
    this.vm.loadRecentNotes();
  }

  build() {
      Column() {
        Row({ space: 10 }) {
          SymbolGlyph($r('sys.symbol.clock'))
            .fontSize(18)
            .fontColor([$r('app.color.design_accent')])
            .width(20)
            .height(20)
          Text($r('app.string.recent_notes_title'))
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.design_text_primary'))
            .layoutWeight(1)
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
          .backgroundColor($r('app.color.design_elevated'))
          .alignContent(Alignment.Center)
          .onClick(() => {
            this.onClose();
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: 20, right: 20, top: 18, bottom: 12 })

        Divider()
          .color($r('app.color.design_divider'))

        if (this.vm.recentNotes.length === 0) {
          Column() {
            Text($r('app.string.recent_notes_empty'))
              .fontSize(14)
              .fontColor($r('app.color.design_text_secondary'))
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          List() {
            ForEach(this.vm.recentNotes, (item: RecentNoteItem) => {
              ListItem() {
                Column() {
                  Text(item.title)
                    .fontSize(15)
                    .fontColor($r('app.color.design_text_primary'))
                    .width('100%')
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Row() {
                    Text(item.path)
                      .fontSize(12)
                      .fontColor($r('app.color.design_text_secondary'))
                      .layoutWeight(1)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(this.formatTime(item.openedAt))
                      .fontSize(12)
                      .fontColor($r('app.color.design_text_secondary'))
                      .padding({ left: 8 })
                  }
                  .width('100%')
                  .margin({ top: 2 })
                }
                .width('100%')
                .alignItems(HorizontalAlign.Start)
                .padding({ left: 14, right: 14, top: 10, bottom: 10 })
                .borderRadius(14)
                .onClick(() => {
                  this.onOpenNote(item.path);
                })
              }
            }, (item: RecentNoteItem): string => `recent_${item.path}`)
          }
          .layoutWeight(1)
          .width('100%')
          .padding(8)
          .nestedScroll({
            scrollForward: NestedScrollMode.PARENT_FIRST,
            scrollBackward: NestedScrollMode.SELF_FIRST
          })
        }
      }
      .width('100%')
      .height('100%')
      .alignItems(HorizontalAlign.Start)
  }

  /** 访问时间文案：今天只显示时间，其余显示月-日 时间。 */
  private formatTime(stamp: number): string {
    const date: Date = new Date(stamp);
    const now: Date = new Date();
    const pad = (value: number): string => value < 10 ? `0${value}` : `${value}`;
    const time: string = `${pad(date.getHours())}:${pad(date.getMinutes())}`;
    if (date.getFullYear() === now.getFullYear() && date.getMonth() === now.getMonth() &&
      date.getDate() === now.getDate()) {
      return time;
    }
    return `${pad(date.getMonth() + 1)}-${pad(date.getDate())} ${time}`;
  }
}
