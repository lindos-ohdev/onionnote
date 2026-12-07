import { DesignMotion } from '@ohos/common';
import { TemplateRenderResult } from '@ohos/vault';
import { VaultViewModel } from '../../viewmodel/VaultViewModel';

/** 模板显示名：去掉路径前缀与 .md / .markdown 扩展名。 */
function templateDisplayName(path: string): string {
  const index: number = path.lastIndexOf('/');
  const name: string = index >= 0 ? path.substring(index + 1) : path;
  if (name.toLowerCase().endsWith('.markdown')) {
    return name.substring(0, name.length - 9);
  }
  if (name.toLowerCase().endsWith('.md')) {
    return name.substring(0, name.length - 3);
  }
  return name;
}

/** 模板所在子目录（相对模板根目录，无子目录时返回空串）。 */
function templateSubDir(path: string, templateFolder: string): string {
  const prefix: string = templateFolder.length > 0 ? `${templateFolder}/` : '';
  const inner: string = prefix.length > 0 && path.startsWith(prefix)
    ? path.substring(prefix.length) : path;
  const slash: number = inner.lastIndexOf('/');
  return slash > 0 ? inner.substring(0, slash) : '';
}

/**
 * Material 3 模板中心浮层（对齐 Obsidian 核心模板工作流）：
 * - 支持两种使用模式：'create'（从模板新建笔记）与 'insert'（向当前笔记光标处插入模板）
 * - 支持原位新建模板、一键导入预置模板、编辑/删除已有模板、配置模板目录与日期/时间格式
 */
@ComponentV2
export struct TemplateSheet {
  @Param vm: VaultViewModel = new VaultViewModel();
  /** 'create' 从模板新建笔记 | 'insert' 插入到当前笔记光标处。 */
  @Param mode: string = 'create';
  @Event onClose: () => void = (): void => {};
  @Event onNoteMutated: () => void = (): void => {};
  /** 从模板新建笔记 / 编辑模板 / 新建模板落盘并打开后触发，通知宿主进入工作台。 */
  @Event onOpenNoteResult: () => void = (): void => {};
  @Event onInsertRendered: (rendered: TemplateRenderResult) => void =
    (_rendered: TemplateRenderResult): void => {};

  @Local templateList: string[] = [];
  @Local viewMode: string = 'list';
  @Local showNewForm: boolean = false;
  @Local newTemplateName: string = '';
  @Local noteTitleInput: string = '';
  @Local searchKeyword: string = '';
  @Local folderInput: string = '';
  @Local dateFormatInput: string = '';
  @Local timeFormatInput: string = '';
  @Local vaultDirs: string[] = [];
  @Local busy: boolean = false;
  @Local viewportHeightVp: number = 0;

  private scrollMaxHeightVp(): number {
    if (this.viewportHeightVp <= 0) {
      return 360;
    }
    return Math.max(80, Math.floor(this.viewportHeightVp * 0.84) - 88);
  }

  @Computed
  get filteredTemplates(): string[] {
    const q: string = this.searchKeyword.trim().toLowerCase();
    if (q.length === 0) {
      return this.templateList;
    }
    const out: string[] = [];
    for (const item of this.templateList) {
      if (templateDisplayName(item).toLowerCase().includes(q) ||
        item.toLowerCase().includes(q)) {
        out.push(item);
      }
    }
    return out;
  }

  aboutToAppear(): void {
    this.reloadTemplates();
  }

  private reloadTemplates(): void {
    this.vm.listTemplates().then((list: string[]): void => {
      this.templateList = list;
    });
  }

  private openSettingsView(): void {
    this.folderInput = this.vm.templateFolder;
    this.dateFormatInput = this.vm.templateDateFormat;
    this.timeFormatInput = this.vm.templateTimeFormat;
    const dirs: string[] = this.vm.listDirs();
    if (!dirs.includes('Templates')) {
      dirs.unshift('Templates');
    }
    this.vaultDirs = dirs;
    this.viewMode = 'settings';
  }

  build() {
    Stack() {
      Column() {
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.design_dim'))
      .backgroundBlurStyle(BlurStyle.Thin)
      .transition(DesignMotion.sheetBackdropTransition())
      .onClick(() => {
        this.onClose();
      })

      Column() {
        Row({ space: 8 }) {
          Text(this.viewMode === 'settings' ? $r('app.string.template_settings_title') :
            (this.mode === 'insert' ? $r('app.string.template_insert_title') :
              $r('app.string.design_more_templates')))
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.design_text_primary'))
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          if (this.viewMode === 'list') {
            Stack() {
              SymbolGlyph($r('sys.symbol.plus'))
                .fontSize(16)
                .fontColor([this.showNewForm ? $r('app.color.design_on_accent') :
                  $r('app.color.design_text_primary')])
                .width(18)
                .height(18)
            }
            .width(32)
            .height(32)
            .borderRadius(16)
            .backgroundColor(this.showNewForm ? $r('app.color.design_accent') :
              $r('app.color.design_elevated'))
            .alignContent(Alignment.Center)
            .hoverEffect(HoverEffect.Highlight)
            .accessibilityText($r('app.string.template_new_action'))
            .onClick(() => {
              this.showNewForm = !this.showNewForm;
            })

            Stack() {
              SymbolGlyph($r('sys.symbol.gearshape'))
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
            .hoverEffect(HoverEffect.Highlight)
            .accessibilityText($r('app.string.template_settings_title'))
            .onClick(() => {
              this.openSettingsView();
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
          .backgroundColor($r('app.color.design_elevated'))
          .alignContent(Alignment.Center)
          .hoverEffect(HoverEffect.Highlight)
          .onClick(() => {
            this.onClose();
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .margin({ bottom: 10 })
        .flexShrink(0)

        Scroll() {
          Column() {
            if (this.viewMode === 'settings') {
              this.settingsContent()
            } else {
              this.listContent()
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .align(Alignment.Top)
        .flexShrink(1)
        .constraintSize({ maxHeight: this.scrollMaxHeightVp() })
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
      .width('90%')
      .constraintSize({ maxWidth: 480, maxHeight: '84%' })
      .padding(20)
      .borderRadius(28)
      .backgroundColor($r('app.color.design_surface_solid'))
      .border({ width: 1, color: $r('app.color.design_stroke') })
      .shadow({ radius: 32, color: $r('app.color.design_shadow'), offsetY: 10 })
      .alignItems(HorizontalAlign.Start)
      .transition(DesignMotion.sheetCardTransition(0.92))
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_oldArea: Area, newArea: Area): void => {
      const h: number = Number(newArea.height);
      if (h > 0 && Math.abs(h - this.viewportHeightVp) >= 1) {
        this.viewportHeightVp = h;
      }
    })
  }

  /** 原位列表视图：新建模板表单 + 空态引导 / 模板列表 + 变量速查。 */
  @Builder
  listContent() {
    Column({ space: 10 }) {
      if (this.showNewForm) {
        Column({ space: 8 }) {
          Text($r('app.string.template_new_hint_title'))
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.design_text_secondary'))
          Row({ space: 8 }) {
            TextInput({
              placeholder: $r('app.string.template_new_name_hint'),
              text: this.newTemplateName
            })
              .layoutWeight(1)
              .height(38)
              .fontSize(14)
              .padding({ left: 12, right: 12 })
              .borderRadius(10)
              .backgroundColor($r('app.color.design_surface_solid'))
              .border({ width: 1, color: $r('app.color.design_stroke') })
              .placeholderColor($r('app.color.design_text_secondary'))
              .fontColor($r('app.color.design_text_primary'))
              .caretColor($r('app.color.design_accent'))
              .onChange((value: string) => {
                this.newTemplateName = value;
              })
            Button($r('app.string.template_create_edit'))
              .type(ButtonType.Capsule)
              .height(38)
              .fontSize(13)
              .enabled(!this.busy)
              .backgroundColor($r('app.color.design_accent'))
              .fontColor($r('app.color.design_on_accent'))
              .onClick(() => {
                this.createNewTemplate();
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .padding(12)
        .borderRadius(14)
        .backgroundColor($r('app.color.design_elevated'))
        .border({ width: 1, color: $r('app.color.design_stroke') })
        .alignItems(HorizontalAlign.Start)
      }

      if (this.templateList.length === 0) {
        Column({ space: 10 }) {
          SymbolGlyph($r('sys.symbol.doc_text_on_doc_text'))
            .fontSize(32)
            .fontColor([$r('app.color.design_accent')])
            .opacity(0.85)
          Text($r('app.string.template_empty_title', this.vm.templateFolder))
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.design_text_primary'))
            .textAlign(TextAlign.Center)
          Text($r('app.string.template_empty_guide'))
            .fontSize(12)
            .lineHeight(18)
            .fontColor($r('app.color.design_text_secondary'))
            .textAlign(TextAlign.Center)

          Row({ space: 8 }) {
            Button($r('app.string.template_new_action'))
              .type(ButtonType.Capsule)
              .height(36)
              .fontSize(13)
              .layoutWeight(1)
              .backgroundColor($r('app.color.design_accent'))
              .fontColor($r('app.color.design_on_accent'))
              .onClick(() => {
                this.showNewForm = true;
              })
            Button($r('app.string.template_install_presets'))
              .type(ButtonType.Capsule)
              .height(36)
              .fontSize(13)
              .layoutWeight(1)
              .enabled(!this.busy)
              .backgroundColor($r('app.color.design_surface_solid'))
              .fontColor($r('app.color.design_text_primary'))
              .border({ width: 1, color: $r('app.color.design_stroke') })
              .onClick(() => {
                this.installPresets();
              })
          }
          .width('100%')
          .margin({ top: 4 })

          Text($r('app.string.template_change_folder'))
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.design_accent'))
            .padding({ top: 4, bottom: 2, left: 10, right: 10 })
            .onClick(() => {
              this.openSettingsView();
            })
        }
        .width('100%')
        .padding({ top: 22, bottom: 20, left: 16, right: 16 })
        .borderRadius(16)
        .backgroundColor($r('app.color.design_elevated'))
        .alignItems(HorizontalAlign.Center)
      } else {
        if (this.mode === 'create') {
          TextInput({
            placeholder: $r('app.string.template_note_title_hint'),
            text: this.noteTitleInput
          })
            .width('100%')
            .height(38)
            .fontSize(14)
            .padding({ left: 12, right: 12 })
            .borderRadius(12)
            .backgroundColor($r('app.color.design_elevated'))
            .placeholderColor($r('app.color.design_text_secondary'))
            .fontColor($r('app.color.design_text_primary'))
            .caretColor($r('app.color.design_accent'))
            .onChange((value: string) => {
              this.noteTitleInput = value;
            })
        }

        if (this.templateList.length >= 6) {
          TextInput({
            placeholder: $r('app.string.template_search_hint'),
            text: this.searchKeyword
          })
            .width('100%')
            .height(36)
            .fontSize(13)
            .padding({ left: 12, right: 12 })
            .borderRadius(12)
            .backgroundColor($r('app.color.design_elevated'))
            .placeholderColor($r('app.color.design_text_secondary'))
            .fontColor($r('app.color.design_text_primary'))
            .caretColor($r('app.color.design_accent'))
            .onChange((value: string) => {
              this.searchKeyword = value;
            })
        }

        Column({ space: 4 }) {
          ForEach(this.filteredTemplates, (item: string) => {
            this.templateRow(item)
          }, (item: string): string => `tpl_${item}`)
        }
        .width('100%')

        Column({ space: 4 }) {
          Row() {
            Text($r('app.string.template_folder_badge', this.vm.templateFolder))
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.design_accent'))
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text($r('app.string.template_change_folder'))
              .fontSize(11)
              .fontColor($r('app.color.design_text_secondary'))
          }
          .width('100%')
          .onClick(() => {
            this.openSettingsView();
          })
          Text($r('app.string.template_vars_hint'))
            .fontSize(11)
            .lineHeight(15)
            .fontColor($r('app.color.design_text_secondary'))
            .width('100%')
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
        .borderRadius(12)
        .backgroundColor($r('app.color.design_elevated'))
        .alignItems(HorizontalAlign.Start)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** 原位设置视图：配置当前仓库模板目录与默认日期/时间格式。 */
  @Builder
  settingsContent() {
    Column({ space: 8 }) {
      Text($r('app.string.template_folder_label'))
        .fontSize(12)
        .fontColor($r('app.color.design_text_secondary'))
      TextInput({
        placeholder: 'Templates',
        text: this.folderInput
      })
        .width('100%')
        .height(40)
        .fontSize(14)
        .padding({ left: 12, right: 12 })
        .borderRadius(12)
        .backgroundColor($r('app.color.design_elevated'))
        .placeholderColor($r('app.color.design_text_secondary'))
        .fontColor($r('app.color.design_text_primary'))
        .caretColor($r('app.color.design_accent'))
        .onChange((value: string) => {
          this.folderInput = value;
        })

      if (this.vaultDirs.length > 0) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.vaultDirs, (dir: string) => {
            Text(dir)
              .fontSize(11)
              .fontColor(this.folderInput.trim() === dir ?
                $r('app.color.design_on_accent') : $r('app.color.design_text_secondary'))
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .borderRadius(12)
              .backgroundColor(this.folderInput.trim() === dir ?
                $r('app.color.design_accent') : $r('app.color.design_elevated'))
              .margin({ right: 6, bottom: 6 })
              .onClick(() => {
                this.folderInput = dir;
              })
          }, (dir: string): string => `dir_${dir}`)
        }
        .width('100%')
      }

      Text($r('app.string.template_date_format_label'))
        .fontSize(12)
        .fontColor($r('app.color.design_text_secondary'))
      TextInput({
        placeholder: 'YYYY-MM-DD',
        text: this.dateFormatInput
      })
        .width('100%')
        .height(40)
        .fontSize(14)
        .padding({ left: 12, right: 12 })
        .borderRadius(12)
        .backgroundColor($r('app.color.design_elevated'))
        .placeholderColor($r('app.color.design_text_secondary'))
        .fontColor($r('app.color.design_text_primary'))
        .caretColor($r('app.color.design_accent'))
        .onChange((value: string) => {
          this.dateFormatInput = value;
        })

      Text($r('app.string.template_time_format_label'))
        .fontSize(12)
        .fontColor($r('app.color.design_text_secondary'))
      TextInput({
        placeholder: 'HH:mm',
        text: this.timeFormatInput
      })
        .width('100%')
        .height(40)
        .fontSize(14)
        .padding({ left: 12, right: 12 })
        .borderRadius(12)
        .backgroundColor($r('app.color.design_elevated'))
        .placeholderColor($r('app.color.design_text_secondary'))
        .fontColor($r('app.color.design_text_primary'))
        .caretColor($r('app.color.design_accent'))
        .onChange((value: string) => {
          this.timeFormatInput = value;
        })

      Text($r('app.string.template_format_hint'))
        .fontSize(11)
        .lineHeight(16)
        .fontColor($r('app.color.design_text_secondary'))
        .width('100%')

      Row({ space: 10 }) {
        Button($r('app.string.action_back'))
          .type(ButtonType.Capsule)
          .height(38)
          .fontSize(14)
          .layoutWeight(1)
          .backgroundColor($r('app.color.design_elevated'))
          .fontColor($r('app.color.design_text_primary'))
          .onClick(() => {
            this.viewMode = 'list';
          })
        Button($r('app.string.action_save'))
          .type(ButtonType.Capsule)
          .height(38)
          .fontSize(14)
          .layoutWeight(1)
          .backgroundColor($r('app.color.design_accent'))
          .fontColor($r('app.color.design_on_accent'))
          .onClick(() => {
            this.saveSettings();
          })
      }
      .width('100%')
      .margin({ top: 6 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** 模板条目：点击套用/插入，右侧提供编辑与删除入口。 */
  @Builder
  templateRow(item: string) {
    Row({ space: 8 }) {
      SymbolGlyph($r('sys.symbol.doc_plaintext'))
        .fontSize(16)
        .fontColor([$r('app.color.design_accent')])
        .width(20)
        .height(20)
      Column({ space: 1 }) {
        Text(templateDisplayName(item))
          .fontSize(14.5)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.design_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (templateSubDir(item, this.vm.templateFolder).length > 0) {
          Text(templateSubDir(item, this.vm.templateFolder))
            .fontSize(11)
            .fontColor($r('app.color.design_text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Stack() {
        SymbolGlyph($r('sys.symbol.square_and_pencil'))
          .fontSize(15)
          .fontColor([$r('app.color.design_text_secondary')])
          .width(17)
          .height(17)
      }
      .width(30)
      .height(30)
      .borderRadius(15)
      .alignContent(Alignment.Center)
      .hoverEffect(HoverEffect.Highlight)
      .accessibilityText($r('app.string.action_edit'))
      .onClick(() => {
        this.editTemplateFile(item);
      })

      Stack() {
        SymbolGlyph($r('sys.symbol.trash'))
          .fontSize(15)
          .fontColor([$r('app.color.design_text_secondary')])
          .width(17)
          .height(17)
      }
      .width(30)
      .height(30)
      .borderRadius(15)
      .alignContent(Alignment.Center)
      .hoverEffect(HoverEffect.Highlight)
      .accessibilityText($r('app.string.action_trash'))
      .onClick(() => {
        this.confirmDeleteTemplate(item);
      })
    }
    .width('100%')
    .constraintSize({ minHeight: 44 })
    .padding({ left: 10, right: 6, top: 6, bottom: 6 })
    .borderRadius(12)
    .backgroundColor($r('app.color.design_elevated'))
    .alignItems(VerticalAlign.Center)
    .hoverEffect(HoverEffect.Highlight)
    .onClick(() => {
      this.applyTemplate(item);
    })
  }

  private applyTemplate(path: string): void {
    if (this.busy) {
      return;
    }
    this.busy = true;
    if (this.mode === 'insert') {
      const targetTitle: string = this.vm.noteTitle.length > 0 ? this.vm.noteTitle : '未命名';
      this.vm.renderTemplate(path, targetTitle).then((rendered: TemplateRenderResult): void => {
        this.busy = false;
        this.onClose();
        this.onInsertRendered(rendered);
      }).catch((): void => {
        this.busy = false;
      });
      return;
    }
    const desiredTitle: string = this.noteTitleInput.trim();
    this.vm.createNoteWithTemplate(path, desiredTitle).then((): void => {
      this.busy = false;
      this.toast($r('app.string.msg_template_applied'));
      this.onNoteMutated();
      this.onClose();
      if (this.vm.selectedPath.length > 0) {
        this.onOpenNoteResult();
      }
    }).catch((): void => {
      this.busy = false;
      this.toast($r('app.string.msg_create_failed'));
    });
  }

  private editTemplateFile(path: string): void {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.vm.openNote(path).then((): void => {
      this.busy = false;
      this.onClose();
      if (this.vm.selectedPath.length > 0) {
        this.vm.startEdit();
        this.onOpenNoteResult();
      }
    }).catch((): void => {
      this.busy = false;
    });
  }

  private createNewTemplate(): void {
    const name: string = this.newTemplateName.trim();
    if (name.length === 0) {
      this.toast($r('app.string.msg_template_name_empty'));
      return;
    }
    this.busy = true;
    this.vm.createTemplate(name).then((createdPath: string): void => {
      this.busy = false;
      if (createdPath.length === 0) {
        this.toast($r('app.string.msg_template_create_failed'));
        return;
      }
      this.newTemplateName = '';
      this.showNewForm = false;
      this.toast($r('app.string.msg_template_created'));
      this.onNoteMutated();
      this.onClose();
      if (this.vm.selectedPath.length > 0) {
        this.onOpenNoteResult();
      }
    }).catch((): void => {
      this.busy = false;
      this.toast($r('app.string.msg_template_create_failed'));
    });
  }

  private installPresets(): void {
    this.busy = true;
    this.vm.installPresetTemplates().then((count: number): void => {
      this.busy = false;
      this.reloadTemplates();
      if (count > 0) {
        this.onNoteMutated();
        this.toast($r('app.string.msg_presets_installed', count));
      } else {
        this.toast($r('app.string.msg_presets_already_exist'));
      }
    }).catch((): void => {
      this.busy = false;
    });
  }

  private confirmDeleteTemplate(path: string): void {
    this.getUIContext().showAlertDialog({
      title: $r('app.string.action_trash'),
      message: $r('app.string.template_delete_confirm', templateDisplayName(path)),
      primaryButton: {
        value: $r('app.string.dialog_cancel'),
        action: (): void => {}
      },
      secondaryButton: {
        value: $r('app.string.action_trash'),
        fontColor: $r('app.color.design_danger'),
        action: (): void => {
          this.vm.deleteTemplate(path).then((ok: boolean): void => {
            if (ok) {
              this.reloadTemplates();
              this.onNoteMutated();
              this.toast($r('app.string.msg_trash_done'));
            }
          });
        }
      },
      alignment: DialogAlignment.Bottom
    });
  }

  private saveSettings(): void {
    this.vm.updateTemplateSettings(
      this.folderInput, this.dateFormatInput, this.timeFormatInput).then((ok: boolean): void => {
      if (ok) {
        this.viewMode = 'list';
        this.reloadTemplates();
        this.toast($r('app.string.msg_template_settings_saved'));
      }
    });
  }

  private toast(message: ResourceStr): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }
}
