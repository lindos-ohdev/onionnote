import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { FormQuickTaskPrefs } from '../../form/FormQuickTaskPrefs';
import { FormRefreshService } from '../../form/FormRefreshService';

/**
 * 设置页「快捷待办标签 & 卡片已完成显示」独立配置卡片（从 SettingsSheet 抽出以遵守文件行数棘轮上限）。
 * 从桌面卡片新增待办到今日日记「## 待办事项」标题下时，自动追加该标签（默认 `#task`）。
 */
@ComponentV2
export struct QuickTaskTagSetting {
  @Local tagInput: string = FormQuickTaskPrefs.DEFAULT_TAG;
  @Local savedTag: string = FormQuickTaskPrefs.DEFAULT_TAG;
  @Local headingInput: string = FormQuickTaskPrefs.DEFAULT_HEADING;
  @Local insertTop: boolean = false;
  @Local showCompleted: boolean = false;

  aboutToAppear(): void {
    const ctx: common.UIAbilityContext | undefined = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (ctx === undefined) {
      return;
    }
    FormQuickTaskPrefs.loadTag(ctx).then((tag: string): void => {
      this.savedTag = tag;
      this.tagInput = tag;
    });
    FormQuickTaskPrefs.loadHeading(ctx).then((heading: string): void => {
      this.headingInput = heading;
    });
    FormQuickTaskPrefs.loadInsertTop(ctx).then((top: boolean): void => {
      this.insertTop = top;
    });
    FormQuickTaskPrefs.loadShowCompleted(ctx).then((show: boolean): void => {
      this.showCompleted = show;
    });
  }

  private saveHeading(raw: string): void {
    const ctx: common.UIAbilityContext | undefined = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (ctx === undefined) {
      return;
    }
    FormQuickTaskPrefs.saveHeading(ctx, raw).then((clean: string): void => {
      this.headingInput = clean;
      try {
        promptAction.showToast({ message: $r('app.string.settings_quick_task_heading_saved') });
      } catch (_err) {
      }
    });
  }

  private setInsertTop(top: boolean): void {
    const ctx: common.UIAbilityContext | undefined = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (ctx === undefined) {
      return;
    }
    this.insertTop = top;
    FormQuickTaskPrefs.saveInsertTop(ctx, top);
  }

  private toggleShowCompleted(isOn: boolean): void {
    const ctx: common.UIAbilityContext | undefined = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (ctx === undefined) {
      return;
    }
    this.showCompleted = isOn;
    FormQuickTaskPrefs.saveShowCompleted(ctx, isOn).then((): void => {
      FormRefreshService.refreshAllForms(ctx);
    });
  }

  private saveTag(raw: string): void {
    const ctx: common.UIAbilityContext | undefined = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (ctx === undefined) {
      return;
    }
    FormQuickTaskPrefs.saveTag(ctx, raw).then((normalized: string): void => {
      this.savedTag = normalized;
      this.tagInput = normalized;
      FormRefreshService.refreshAllForms(ctx);
      try {
        promptAction.showToast({ message: $r('app.string.settings_quick_task_tag_saved') });
      } catch (_err) {
      }
    });
  }

  build() {
    Column({ space: 8 }) {
      Text($r('app.string.settings_quick_task_tag'))
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.design_text_primary'))
        .width('100%')

      Text($r('app.string.settings_quick_task_tag_hint'))
        .fontSize(12)
        .fontColor($r('app.color.design_text_secondary'))
        .width('100%')

      Row({ space: 8 }) {
        TextInput({
          placeholder: $r('app.string.settings_quick_task_tag_placeholder'),
          text: this.tagInput
        })
          .layoutWeight(1)
          .height(36)
          .fontSize(13)
          .padding({ left: 12, right: 12 })
          .borderRadius(12)
          .backgroundColor($r('app.color.design_elevated'))
          .fontColor($r('app.color.design_text_primary'))
          .placeholderColor($r('app.color.design_text_secondary'))
          .caretColor($r('app.color.design_accent'))
          .onChange((val: string): void => {
            this.tagInput = val;
          })
          .onSubmit(() => {
            this.saveTag(this.tagInput);
          })

        Text($r('app.string.props_save'))
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.design_on_accent'))
          .padding({ left: 14, right: 14, top: 9, bottom: 9 })
          .borderRadius(12)
          .backgroundColor($r('app.color.design_accent'))
          .flexShrink(0)
          .onClick(() => {
            this.saveTag(this.tagInput);
          })
      }
      .width('100%')

      Row({ space: 6 }) {
        Text('#task')
          .fontSize(11)
          .fontColor(this.savedTag === '#task'
            ? $r('app.color.design_accent') : $r('app.color.design_text_secondary'))
          .padding({ left: 9, right: 9, top: 4, bottom: 4 })
          .borderRadius(10)
          .backgroundColor(this.savedTag === '#task'
            ? $r('app.color.design_accent_weak') : $r('app.color.design_elevated'))
          .onClick(() => {
            this.saveTag('#task');
          })

        Text($r('app.string.settings_quick_task_tag_none'))
          .fontSize(11)
          .fontColor(this.savedTag.length === 0
            ? $r('app.color.design_accent') : $r('app.color.design_text_secondary'))
          .padding({ left: 9, right: 9, top: 4, bottom: 4 })
          .borderRadius(10)
          .backgroundColor(this.savedTag.length === 0
            ? $r('app.color.design_accent_weak') : $r('app.color.design_elevated'))
          .onClick(() => {
            this.saveTag('');
          })
      }
      .width('100%')

      Divider()
        .color($r('app.color.design_stroke'))
        .margin({ top: 6, bottom: 2 })

      Text($r('app.string.settings_quick_task_heading'))
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.design_text_primary'))
        .width('100%')

      Text($r('app.string.settings_quick_task_heading_hint'))
        .fontSize(12)
        .fontColor($r('app.color.design_text_secondary'))
        .width('100%')

      Row({ space: 8 }) {
        TextInput({
          placeholder: $r('app.string.settings_quick_task_heading_placeholder'),
          text: this.headingInput
        })
          .layoutWeight(1)
          .height(36)
          .fontSize(13)
          .padding({ left: 12, right: 12 })
          .borderRadius(12)
          .backgroundColor($r('app.color.design_elevated'))
          .fontColor($r('app.color.design_text_primary'))
          .placeholderColor($r('app.color.design_text_secondary'))
          .caretColor($r('app.color.design_accent'))
          .onChange((val: string): void => {
            this.headingInput = val;
          })
          .onSubmit(() => {
            this.saveHeading(this.headingInput);
          })

        Text($r('app.string.props_save'))
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.design_on_accent'))
          .padding({ left: 14, right: 14, top: 9, bottom: 9 })
          .borderRadius(12)
          .backgroundColor($r('app.color.design_accent'))
          .flexShrink(0)
          .onClick(() => {
            this.saveHeading(this.headingInput);
          })
      }
      .width('100%')

      Row({ space: 6 }) {
        Text($r('app.string.settings_quick_task_order_end'))
          .fontSize(11)
          .fontColor(!this.insertTop
            ? $r('app.color.design_accent') : $r('app.color.design_text_secondary'))
          .padding({ left: 9, right: 9, top: 4, bottom: 4 })
          .borderRadius(10)
          .backgroundColor(!this.insertTop
            ? $r('app.color.design_accent_weak') : $r('app.color.design_elevated'))
          .onClick(() => {
            this.setInsertTop(false);
          })

        Text($r('app.string.settings_quick_task_order_top'))
          .fontSize(11)
          .fontColor(this.insertTop
            ? $r('app.color.design_accent') : $r('app.color.design_text_secondary'))
          .padding({ left: 9, right: 9, top: 4, bottom: 4 })
          .borderRadius(10)
          .backgroundColor(this.insertTop
            ? $r('app.color.design_accent_weak') : $r('app.color.design_elevated'))
          .onClick(() => {
            this.setInsertTop(true);
          })
      }
      .width('100%')

      Divider()
        .color($r('app.color.design_stroke'))
        .margin({ top: 6, bottom: 2 })

      Row({ space: 10 }) {
        Column({ space: 3 }) {
          Text($r('app.string.settings_card_show_completed'))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.design_text_primary'))
          Text($r('app.string.settings_card_show_completed_desc'))
            .fontSize(12)
            .fontColor($r('app.color.design_text_secondary'))
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Toggle({ type: ToggleType.Switch, isOn: this.showCompleted })
          .selectedColor($r('app.color.design_accent'))
          .onChange((isOn: boolean): void => {
            this.toggleShowCompleted(isOn);
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(16)
    .margin({ top: 10 })
    .borderRadius(20)
    .backgroundColor($r('app.color.design_surface_solid'))
    .border({ width: 1, color: $r('app.color.design_stroke') })
  }
}
