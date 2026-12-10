import { NoteRow } from '@ohos/domain';
import { SearchViewModel } from '../../viewmodel/SearchViewModel';

/**
 * Material 3 快速切换器浮层：顶部居中模态，输入笔记名即时过滤。
 * 数据与过滤逻辑归 SearchViewModel（quickKeyword / quickItems）。
 */
@ComponentV2
export struct QuickSwitcher {
  @Param searchVm: SearchViewModel = new SearchViewModel();
  @Event onOpenNote: (path: string) => void = (path: string): void => {};
  @Event onClose: () => void = (): void => {};

  build() {
      Column() {
        Row({ space: 10 }) {
          SymbolGlyph($r('sys.symbol.doc_plaintext'))
            .fontSize(18)
            .fontColor([$r('app.color.design_accent')])
            .width(20)
            .height(20)
          TextInput({
            placeholder: $r('app.string.quick_placeholder'),
            text: this.searchVm.quickKeyword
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
              this.searchVm.updateQuickKeyword(value);
            })
          if (this.searchVm.quickKeyword.length > 0) {
            SymbolGlyph($r('sys.symbol.xmark_circle_fill'))
              .fontSize(16)
              .fontColor([$r('app.color.design_text_secondary')])
              .width(18)
              .height(18)
              .onClick(() => {
                this.searchVm.updateQuickKeyword('');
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
          ForEach(this.searchVm.quickItems, (note: NoteRow) => {
            ListItem() {
              Column() {
                Text(note.title)
                  .fontSize(15)
                  .fontColor($r('app.color.design_text_primary'))
                  .width('100%')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(note.path)
                  .fontSize(12)
                  .fontColor($r('app.color.design_text_secondary'))
                  .width('100%')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .padding({ left: 14, right: 14, top: 10, bottom: 10 })
              .borderRadius(14)
              .onClick(() => {
                this.onOpenNote(note.path);
              })
            }
          }, (note: NoteRow): string => `quick_${note.path}`)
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
}
