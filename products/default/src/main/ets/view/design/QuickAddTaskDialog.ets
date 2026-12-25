import { ComponentContent, PromptAction, UIContext } from '@kit.ArkUI';
import { DesignTokens } from '../../viewmodel/DesignTokens';

/** 快速新增待办弹窗参数（由桌面卡片「+」按钮拉起，写入今日日记）。 */
export class QuickAddTaskDialogParams {
  public onSubmit: (text: string) => void = (_text: string): void => {};
  public onClose: () => void = (): void => {};
}

@ComponentV2
struct QuickAddTaskBody {
  @Param params: QuickAddTaskDialogParams = new QuickAddTaskDialogParams();
  @Local draft: string = '';

  private submit(): void {
    const clean: string = this.draft.trim();
    if (clean.length === 0) {
      return;
    }
    this.params.onSubmit(clean);
    this.params.onClose();
  }

  build() {
    Column({ space: 14 }) {
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.checkmark_circle'))
          .fontSize(18)
          .fontColor([$r('app.color.design_accent')])
        Text('新增今日待办')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.design_text_primary'))
          .layoutWeight(1)
        Text('写入今日日记')
          .fontSize(11)
          .fontColor($r('app.color.design_tint_violet_fg'))
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .borderRadius(8)
          .backgroundColor($r('app.color.design_tint_violet_bg'))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      TextInput({ placeholder: '例如：回复项目邮件、准备周报…', text: this.draft })
        .defaultFocus(true)
        .height(44)
        .fontSize(14)
        .fontColor($r('app.color.design_text_primary'))
        .placeholderColor($r('app.color.design_text_secondary'))
        .backgroundColor($r('app.color.design_elevated'))
        .borderRadius(12)
        .padding({ left: 12, right: 12 })
        .enterKeyType(EnterKeyType.Done)
        .onChange((val: string): void => {
          this.draft = val;
        })
        .onSubmit((): void => {
          this.submit();
        })

      Row({ space: 10 }) {
        Button('取消')
          .layoutWeight(1)
          .height(40)
          .fontSize(14)
          .fontColor($r('app.color.design_text_secondary'))
          .backgroundColor($r('app.color.design_elevated'))
          .borderRadius(20)
          .onClick((): void => {
            this.params.onClose();
          })

        Button('添加')
          .layoutWeight(1)
          .height(40)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.design_on_accent'))
          .backgroundColor($r('app.color.design_accent'))
          .borderRadius(20)
          .enabled(this.draft.trim().length > 0)
          .onClick((): void => {
            this.submit();
          })
      }
      .width('100%')
    }
    .width('100%')
    .constraintSize({ maxWidth: 380 })
    .padding(18)
    .borderRadius(DesignTokens.RADIUS_XL)
    .backgroundColor($r('app.color.design_surface_solid'))
    .border({ width: 0.5, color: $r('app.color.design_stroke') })
    .shadow({ radius: 24, color: $r('app.color.design_shadow'), offsetX: 0, offsetY: 8 })
  }
}

@Builder
function buildQuickAddTaskDialog(params: QuickAddTaskDialogParams) {
  QuickAddTaskBody({ params: params })
}

/** 打开系统自定义「新增今日待办」弹窗（红线 5：复用 promptAction.openCustomDialog）。 */
export function openQuickAddTaskDialog(uiContext: UIContext, onSubmit: (text: string) => void): void {
  const prompt: PromptAction = uiContext.getPromptAction();
  const params: QuickAddTaskDialogParams = new QuickAddTaskDialogParams();
  let contentNode: ComponentContent<QuickAddTaskDialogParams> | null = null;
  params.onClose = (): void => {
    if (contentNode !== null) {
      prompt.closeCustomDialog(contentNode).catch((): void => {});
      contentNode = null;
    }
  };
  params.onSubmit = onSubmit;
  contentNode = new ComponentContent(uiContext, wrapBuilder(buildQuickAddTaskDialog), params);
  prompt.openCustomDialog(contentNode, {
    alignment: DialogAlignment.Center,
    autoCancel: true,
    onWillDismiss: (action: DismissDialogAction): void => {
      params.onClose();
      action.dismiss();
    }
  }).catch((): void => {});
}
