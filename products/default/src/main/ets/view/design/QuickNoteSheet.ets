import { VaultViewModel } from '../../viewmodel/VaultViewModel';

/**
 * Material 3 快速闪念浮层：一句话速记，保存后追加到当天日记。
 */
@ComponentV2
export struct QuickNoteSheet {
  @Param vm: VaultViewModel = new VaultViewModel();
  @Event onClose: () => void = (): void => {};
  @Event onNoteMutated: () => void = (): void => {};

  @Local noteText: string = '';

  build() {
      Column() {
        Row() {
          Text($r('app.string.share_title'))
            .fontSize(18)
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
        .margin({ bottom: 12 })

        TextArea({
          placeholder: $r('app.string.share_hint'),
          text: this.noteText
        })
          .width('100%')
          .height(140)
          .fontSize(15)
          .padding(14)
          .borderRadius(16)
          .backgroundColor($r('app.color.design_elevated'))
          .placeholderColor($r('app.color.design_text_secondary'))
          .fontColor($r('app.color.design_text_primary'))
          .caretColor($r('app.color.design_accent'))
          .onChange((value: string): void => {
            this.noteText = value;
          })

        Row() {
          Button($r('app.string.dialog_cancel'))
            .type(ButtonType.Capsule)
            .height(40)
            .fontSize(16)
            .backgroundColor($r('app.color.design_elevated'))
            .fontColor($r('app.color.design_text_primary'))
            .layoutWeight(1)
            .onClick(() => {
              this.onClose();
            })
          Button($r('app.string.share_save'))
            .type(ButtonType.Capsule)
            .height(40)
            .fontSize(16)
            .backgroundColor($r('app.color.design_accent'))
            .fontColor($r('app.color.design_on_accent'))
            .layoutWeight(1)
            .margin({ left: 12 })
            .onClick(() => {
              this.saveQuickNote();
            })
        }
        .width('100%')
        .margin({ top: 16 })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 18, bottom: 20 })
  }

  /** 保存快速闪念到当天日记。 */
  private saveQuickNote(): void {
    const text: string = this.noteText.trim();
    this.onClose();
    if (text.length === 0) {
      return;
    }
    this.vm.appendQuickNote(text).then((ok: boolean): void => {
      if (ok) {
        this.toast($r('app.string.msg_share_saved'));
        this.onNoteMutated();
      }
    });
  }

  /** 轻提示（使用 UIContext 的 PromptAction，避免全局 promptAction 的弃用告警）。 */
  private toast(message: ResourceStr): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }
}
