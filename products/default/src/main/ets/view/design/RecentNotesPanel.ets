import { RecentNoteItem, VaultViewModel } from '../../viewmodel/VaultViewModel';
import { formatNoteDisplayTime } from './NoteActionHelper';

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
                    Text(formatNoteDisplayTime(item.openedAt))
                      .fontSize(12)
                      .fontColor($r('app.color.design_text_secondary'))
                      .padding({ left: 8 })
                      .maxLines(1)
                      .flexShrink(0)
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
}
