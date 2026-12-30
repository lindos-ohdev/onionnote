import { bundleManager, ConfigurationConstant } from '@kit.AbilityKit';
import { VaultBackupInfo } from '@ohos/vault';
import { VaultViewModel } from '../../viewmodel/VaultViewModel';
import { FontImportStatus } from '../../viewmodel/TypographyFontHelper';
import { SystemFontPicker } from './SystemFontPicker';
import { LanguagePicker } from './LanguagePicker';
import { QuickTaskTagSetting } from './QuickTaskTagSetting';
import { EditorToolbarSetting } from './EditorToolbarSetting';

export enum SettingsSheetMode {
  NONE = -1,
  APPEARANCE = 0,
  MAINTENANCE = 1,
  ABOUT = 2,
  EDITOR = 3
}

/**
 * Material 3 偏好与维护浮层（融合鸿蒙原生分组白底卡片 + 内缩分割线设计）：
 * 按 mode 单一职责呈现「外观与阅读」（字号 / 主题）、「编辑与新建」（默认新建位置 / 双击编辑）、
 * 「备份与维护」（重建索引 / 本地快照）或「关于」，避免嵌套弹窗与职责膨胀。
 */
@ComponentV2
export struct SettingsSheet {
  private static readonly GITHUB_URL: string = 'https://github.com/lindos-ohdev/onionnote';
  private static readonly LICENSE_URL: string = 'https://github.com/lindos-ohdev/onionnote/blob/main/LICENSE';
  // AGC 协议中心托管版隐私政策（应用市场标准化隐私弹窗即展示此协议；应用内入口跳转网页查看）
  private static readonly PRIVACY_POLICY_URL: string =
    'https://agreement-drcn.hispace.dbankcloud.cn/index.html?lang=zh&agreementId=2105396087023002048';

  @Param vm: VaultViewModel = new VaultViewModel();
  @Param mode: number = SettingsSheetMode.APPEARANCE;
  @Event onClose: () => void = (): void => {};
  @Local versionName: string = '';
  @Local newNoteFolderInput: string = '';
  @Local dailyNoteFolderInput: string = '';

  aboutToAppear(): void {
    this.newNoteFolderInput = this.vm.newNoteFolder;
    this.dailyNoteFolderInput = this.vm.dailyNoteFolder;
    try {
      const info: bundleManager.BundleInfo = bundleManager.getBundleInfoForSelfSync(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
      this.versionName = info.versionName;
    } catch (error) {
      this.versionName = '';
    }
  }

  build() {
      Column() {
        Row() {
          Text(this.sheetTitle())
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.design_text_primary'))
            .layoutWeight(1)
          Row() {
            SymbolGlyph($r('sys.symbol.xmark'))
              .fontSize(16)
              .fontColor([$r('app.color.design_text_primary')])
              .width(18)
              .height(18)
          }
          .width(40)
          .height(40)
          .borderRadius(20)
          .backgroundColor($r('app.color.design_glass_bg'))
          .backgroundBlurStyle(BlurStyle.Thin)
          .border({ width: 1, color: $r('app.color.design_glass_stroke') })
          .justifyContent(FlexAlign.Center)
          .hoverEffect(HoverEffect.Highlight)
          .accessibilityText($r('app.string.action_cancel'))
          .onClick(() => {
            this.onClose();
          })
        }
        .width('100%')
        .margin({ bottom: 10 })

        Column() {
            if (this.mode === SettingsSheetMode.APPEARANCE) {
              this.sectionLabel($r('app.string.settings_appearance'))

              Column() {
                Row() {
                  Text($r('app.string.settings_font_size'))
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.design_text_primary'))
                  Blank()
                  Text(`${this.vm.fontSize} fp`)
                    .fontSize(13)
                    .fontColor($r('app.color.design_accent'))
                    .margin({ right: 4 })
                }
                .width('100%')

                Slider({
                  value: this.vm.fontSize,
                  min: 12,
                  max: 28,
                  step: 1
                })
                  .selectedColor($r('app.color.design_accent'))
                  .trackColor($r('app.color.design_elevated'))
                  .blockColor($r('app.color.design_accent'))
                  .width('100%')
                  .margin({ top: 6 })
                  .onChange((value: number) => {
                    this.vm.setFontSize(Math.round(value));
                  })

                Divider()
                  .color($r('app.color.design_divider'))
                  .margin({ top: 10, bottom: 10 })

                Row() {
                  Text($r('app.string.settings_line_height'))
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.design_text_primary'))
                  Blank()
                  Text(`${this.vm.lineHeightScale.toFixed(1)}×`)
                    .fontSize(13)
                    .fontColor($r('app.color.design_accent'))
                    .margin({ right: 4 })
                }
                .width('100%')

                Slider({
                  value: Math.round(this.vm.lineHeightScale * 10),
                  min: 12,
                  max: 22,
                  step: 1
                })
                  .selectedColor($r('app.color.design_accent'))
                  .trackColor($r('app.color.design_elevated'))
                  .blockColor($r('app.color.design_accent'))
                  .width('100%')
                  .margin({ top: 4 })
                  .onChange((value: number) => {
                    this.vm.setLineHeightScale(Math.round(value) / 10);
                  })

                Row() {
                  Text($r('app.string.settings_paragraph_spacing'))
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.design_text_primary'))
                  Blank()
                  Text(`${this.vm.paragraphSpacingScale.toFixed(1)}×`)
                    .fontSize(13)
                    .fontColor($r('app.color.design_accent'))
                    .margin({ right: 4 })
                }
                .width('100%')
                .margin({ top: 6 })

                Slider({
                  value: Math.round(this.vm.paragraphSpacingScale * 10),
                  min: 5,
                  max: 20,
                  step: 1
                })
                  .selectedColor($r('app.color.design_accent'))
                  .trackColor($r('app.color.design_elevated'))
                  .blockColor($r('app.color.design_accent'))
                  .width('100%')
                  .margin({ top: 4 })
                  .onChange((value: number) => {
                    this.vm.setParagraphSpacingScale(Math.round(value) / 10);
                  })

                Row() {
                  Text($r('app.string.settings_letter_spacing'))
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.design_text_primary'))
                  Blank()
                  Text(`${this.vm.letterSpacing.toFixed(1)} fp`)
                    .fontSize(13)
                    .fontColor($r('app.color.design_accent'))
                    .margin({ right: 4 })
                }
                .width('100%')
                .margin({ top: 6 })

                Slider({
                  value: Math.round(this.vm.letterSpacing * 10),
                  min: -5,
                  max: 30,
                  step: 1
                })
                  .selectedColor($r('app.color.design_accent'))
                  .trackColor($r('app.color.design_elevated'))
                  .blockColor($r('app.color.design_accent'))
                  .width('100%')
                  .margin({ top: 4 })
                  .onChange((value: number) => {
                    this.vm.setLetterSpacing(Math.round(value) / 10);
                  })

                Divider()
                  .color($r('app.color.design_divider'))
                  .margin({ top: 8, bottom: 10 })

                Row({ space: 8 }) {
                  Column({ space: 2 }) {
                    Text($r('app.string.settings_custom_font'))
                      .fontSize(14)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.design_text_primary'))
                    Text(this.vm.customFontName.length > 0
                      ? this.vm.customFontName
                      : $r('app.string.settings_custom_font_default'))
                      .fontSize(12)
                      .fontColor($r('app.color.design_text_secondary'))
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)

                  if (this.vm.customFontName.length > 0) {
                    Text($r('app.string.settings_custom_font_reset'))
                      .fontSize(12)
                      .fontColor($r('app.color.design_text_secondary'))
                      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                      .borderRadius(12)
                      .backgroundColor($r('app.color.design_elevated'))
                      .flexShrink(0)
                      .onClick(() => {
                        this.vm.resetCustomFont();
                      })
                  }
                  Text($r('app.string.settings_custom_font_pick'))
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.design_accent'))
                    .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                    .borderRadius(12)
                    .backgroundColor($r('app.color.design_accent_weak'))
                    .flexShrink(0)
                    .onClick(() => {
                      this.vm.importCustomFont().then((status: FontImportStatus): void => {
                        if (status === FontImportStatus.SUCCESS) {
                          this.toast($r('app.string.settings_custom_font_imported'));
                        } else if (status === FontImportStatus.BUSY) {
                          this.toast($r('app.string.settings_custom_font_busy'));
                        } else if (status === FontImportStatus.INVALID_FORMAT) {
                          this.toast($r('app.string.settings_custom_font_invalid'));
                        } else if (status === FontImportStatus.TOO_LARGE) {
                          this.toast($r('app.string.settings_custom_font_too_large'));
                        } else if (status === FontImportStatus.FAILED) {
                          this.toast($r('app.string.settings_custom_font_failed'));
                        }
                      });
                    })
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)

                SystemFontPicker({
                  current: this.vm.customFontFamily,
                  onPick: (family: string): void => { this.vm.useSystemFont(family); }
                })

                Column({ space: Math.round(12 * this.vm.paragraphSpacingScale) }) {
                  Text($r('app.string.settings_font_preview_label'))
                    .fontSize(11)
                    .fontColor($r('app.color.design_text_secondary'))
                  Text($r('app.string.settings_font_preview_sample')).fontSize(this.vm.fontSize)
                    .lineHeight(Math.round(this.vm.fontSize * this.vm.lineHeightScale))
                    .letterSpacing(this.vm.letterSpacing).fontFamily(this.vm.customFontFamily)
                    .fontColor($r('app.color.design_text_primary'))
                  Text($r('app.string.settings_font_preview_second_para')).fontSize(this.vm.fontSize)
                    .lineHeight(Math.round(this.vm.fontSize * this.vm.lineHeightScale))
                    .letterSpacing(this.vm.letterSpacing).fontFamily(this.vm.customFontFamily)
                    .fontColor($r('app.color.design_text_primary'))
                }
                .width('100%').alignItems(HorizontalAlign.Start)
                .padding({ left: 12, right: 12, top: 10, bottom: 10 }).margin({ top: 10 })
                .borderRadius(14).backgroundColor($r('app.color.design_elevated'))

                Divider().color($r('app.color.design_divider')).margin({ top: 10, bottom: 10 })

                Row() {
                  Text($r('app.string.settings_theme'))
                    .fontSize(15).fontWeight(FontWeight.Medium).fontColor($r('app.color.design_text_primary'))
                  Blank()
                  Row({ space: 6 }) {
                    this.themeChip($r('app.string.settings_theme_system'), ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET)
                    this.themeChip($r('app.string.settings_theme_light'), ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT)
                    this.themeChip($r('app.string.settings_theme_dark'), ConfigurationConstant.ColorMode.COLOR_MODE_DARK)
                  }
                }
                .width('100%').alignItems(VerticalAlign.Center)

                Divider().color($r('app.color.design_divider')).margin({ top: 10, bottom: 10 })
                LanguagePicker()
            }
            .width('100%')
            .padding(16)
            .borderRadius(20)
            .backgroundColor($r('app.color.design_surface_solid'))
            .border({ width: 1, color: $r('app.color.design_stroke') })
          } else if (this.mode === SettingsSheetMode.EDITOR) {
            this.sectionLabel($r('app.string.settings_editor_vault_section', this.vm.currentVault.name))

            Column() {
              Text($r('app.string.settings_new_note_location'))
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.design_text_primary'))
                .width('100%')

              Row({ space: 6 }) {
                this.newNoteModeChip($r('app.string.settings_new_note_root'), 'root')
                this.newNoteModeChip($r('app.string.settings_new_note_current'), 'current')
                this.newNoteModeChip($r('app.string.settings_new_note_folder'), 'folder')
              }
              .width('100%')
              .margin({ top: 10 })

              if (this.vm.newNoteLocationMode === 'folder') {
                Row({ space: 8 }) {
                  TextInput({
                    placeholder: $r('app.string.settings_new_note_folder_placeholder'),
                    text: this.newNoteFolderInput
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
                      this.newNoteFolderInput = val;
                    })
                    .onSubmit(() => {
                      this.applyNewNoteFolderInput();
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
                      this.applyNewNoteFolderInput();
                    })
                }
                .width('100%')
                .margin({ top: 10 })

                if (this.quickFolderChoices(this.newNoteFolderInput, this.vm.newNoteFolder).length > 0) {
                  Flex({ wrap: FlexWrap.Wrap }) {
                    ForEach(this.quickFolderChoices(this.newNoteFolderInput, this.vm.newNoteFolder), (folderPath: string) => {
                      Text(folderPath)
                        .fontSize(11)
                        .fontColor(this.vm.newNoteFolder === folderPath
                          ? $r('app.color.design_accent') : $r('app.color.design_text_secondary'))
                        .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                        .borderRadius(10)
                        .backgroundColor(this.vm.newNoteFolder === folderPath
                          ? $r('app.color.design_accent_weak') : $r('app.color.design_elevated'))
                        .margin({ right: 6, top: 6 })
                        .onClick(() => {
                          this.newNoteFolderInput = folderPath;
                          this.vm.setNewNoteLocation('folder', folderPath);
                          this.toast($r('app.string.settings_new_note_folder_saved'));
                        })
                    }, (folderPath: string): string => folderPath)
                  }
                  .width('100%')
                  .margin({ top: 4 })
                }
              }
            }
            .width('100%')
            .padding(16)
            .borderRadius(20)
            .backgroundColor($r('app.color.design_surface_solid'))
            .border({ width: 1, color: $r('app.color.design_stroke') })

            Column() {
              Text($r('app.string.settings_daily_note_location'))
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.design_text_primary'))
                .width('100%')

              Row({ space: 8 }) {
                TextInput({
                  placeholder: $r('app.string.settings_daily_note_folder_placeholder'),
                  text: this.dailyNoteFolderInput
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
                    this.dailyNoteFolderInput = val;
                  })
                  .onSubmit(() => {
                    this.applyDailyNoteFolderInput();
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
                    this.applyDailyNoteFolderInput();
                  })
              }
              .width('100%')
              .margin({ top: 10 })

              Flex({ wrap: FlexWrap.Wrap }) {
                Text($r('app.string.settings_daily_note_root'))
                  .fontSize(11)
                  .fontColor(this.vm.dailyNoteFolder.length === 0
                    ? $r('app.color.design_accent') : $r('app.color.design_text_secondary'))
                  .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                  .borderRadius(10)
                  .backgroundColor(this.vm.dailyNoteFolder.length === 0
                    ? $r('app.color.design_accent_weak') : $r('app.color.design_elevated'))
                  .margin({ right: 6, top: 6 })
                  .onClick(() => {
                    this.dailyNoteFolderInput = '';
                    this.vm.setDailyNoteLocation('', this.vm.dailyNoteMonthlySubdir);
                    this.toast($r('app.string.settings_daily_note_saved'));
                  })

                ForEach(this.quickDailyFolderChoices(this.dailyNoteFolderInput, this.vm.dailyNoteFolder), (folderPath: string) => {
                  Text(folderPath)
                    .fontSize(11)
                    .fontColor(this.vm.dailyNoteFolder === folderPath
                      ? $r('app.color.design_accent') : $r('app.color.design_text_secondary'))
                    .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                    .borderRadius(10)
                    .backgroundColor(this.vm.dailyNoteFolder === folderPath
                      ? $r('app.color.design_accent_weak') : $r('app.color.design_elevated'))
                    .margin({ right: 6, top: 6 })
                    .onClick(() => {
                      this.dailyNoteFolderInput = folderPath;
                      this.vm.setDailyNoteLocation(folderPath, this.vm.dailyNoteMonthlySubdir);
                      this.toast($r('app.string.settings_daily_note_saved'));
                    })
                }, (folderPath: string): string => `daily_${folderPath}`)
              }
              .width('100%')
              .margin({ top: 4 })

              Divider()
                .color($r('app.color.design_divider'))
                .margin({ top: 10, bottom: 10 })

              Row({ space: 10 }) {
                Column({ space: 3 }) {
                  Text($r('app.string.settings_daily_note_monthly'))
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.design_text_primary'))
                  Text($r('app.string.settings_daily_note_monthly_desc'))
                    .fontSize(12)
                    .fontColor($r('app.color.design_text_secondary'))
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                Toggle({ type: ToggleType.Switch, isOn: this.vm.dailyNoteMonthlySubdir })
                  .selectedColor($r('app.color.design_accent'))
                  .onChange((isOn: boolean): void => {
                    this.vm.setDailyNoteLocation(this.dailyNoteFolderInput, isOn);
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

            QuickTaskTagSetting()
            EditorToolbarSetting()

            this.sectionLabel($r('app.string.settings_editor_interaction_section'))

            Column() {
              Row({ space: 10 }) {
                this.toggleSettingLabel($r('app.string.settings_double_tap_edit'),
                  $r('app.string.settings_double_tap_edit_desc'))
                Toggle({ type: ToggleType.Switch, isOn: this.vm.doubleTapToEdit })
                  .selectedColor($r('app.color.design_accent'))
                  .onChange((isOn: boolean): void => { this.vm.setDoubleTapToEdit(isOn); })
              }.width('100%').alignItems(VerticalAlign.Center)
              Divider().color($r('app.color.design_stroke')).margin({ top: 14, bottom: 14 })
              Row({ space: 10 }) {
                this.toggleSettingLabel($r('app.string.settings_load_remote_images'),
                  $r('app.string.settings_load_remote_images_desc'))
                Toggle({ type: ToggleType.Switch, isOn: this.vm.loadRemoteImages })
                  .selectedColor($r('app.color.design_accent'))
                  .onChange((isOn: boolean): void => { this.vm.setLoadRemoteImages(isOn); })
              }.width('100%').alignItems(VerticalAlign.Center)
              Divider().color($r('app.color.design_stroke')).margin({ top: 14, bottom: 14 })
              Row({ space: 10 }) {
                this.toggleSettingLabel($r('app.string.settings_show_code_line_numbers'),
                  $r('app.string.settings_show_code_line_numbers_desc'))
                Toggle({ type: ToggleType.Switch, isOn: this.vm.showCodeLineNumbers })
                  .selectedColor($r('app.color.design_accent'))
                  .onChange((isOn: boolean): void => { this.vm.setShowCodeLineNumbers(isOn); })
              }.width('100%').alignItems(VerticalAlign.Center)
            }
            .width('100%')
            .padding(16)
            .borderRadius(20)
            .backgroundColor($r('app.color.design_surface_solid'))
            .border({ width: 1, color: $r('app.color.design_stroke') })
          } else if (this.mode === SettingsSheetMode.ABOUT) {
            this.aboutContent()
          } else {
              this.sectionLabel($r('app.string.settings_maintenance'))

              Column() {
                this.groupedRow($r('sys.symbol.arrow_clockwise'), $r('app.string.settings_reindex'),
                  '', (): void => {
                    this.vm.rescanVault();
                    this.toast($r('app.string.msg_reindex_done'));
                  })
              }
              .width('100%')
              .borderRadius(20)
              .backgroundColor($r('app.color.design_surface_solid'))
              .border({ width: 1, color: $r('app.color.design_stroke') })
              .clip(true)

              this.sectionLabel($r('app.string.backup_section'))

              Column() {
                this.groupedRow($r('sys.symbol.doc_zipper'), $r('app.string.backup_create'),
                  '', (): void => {
                    this.vm.createBackup().then((name: string): void => {
                      if (name.length > 0) {
                        this.toast($r('app.string.msg_backup_created'));
                      }
                    });
                  })

                if (this.vm.backups.length === 0) {
                  this.insetDivider()
                  Text($r('app.string.backup_empty'))
                    .fontSize(12)
                    .fontColor($r('app.color.design_text_secondary'))
                    .width('100%')
                    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
                } else {
                  ForEach(this.vm.backups, (item: VaultBackupInfo) => {
                    Column() {
                      this.insetDivider()
                      this.backupRow(item)
                    }
                    .width('100%')
                  }, (item: VaultBackupInfo) => item.name)
                }
              }
              .width('100%')
              .borderRadius(20)
              .backgroundColor($r('app.color.design_surface_solid'))
              .border({ width: 1, color: $r('app.color.design_stroke') })
              .clip(true)
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ bottom: 8 })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 4, bottom: 20 })
      .alignItems(HorizontalAlign.Start)
  }

  /** 关于内容：应用标识 + 简介 + 开源入口 + 版权。 */
  @Builder
  aboutContent() {
    Column() {
      Row({ space: 14 }) {
        Image($r('app.media.startIcon'))
          .width(56)
          .height(56)
          .borderRadius(14)
          .border({ width: 1, color: $r('app.color.design_stroke') })
        Column({ space: 2 }) {
          Text('洋葱笔记')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.design_text_primary'))
          Text(this.versionName.length > 0 ? `v${this.versionName}` : '')
            .fontSize(12)
            .fontColor($r('app.color.design_text_secondary'))
        }
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .padding({ top: 8, bottom: 4 })

      Column({ space: 8 }) {
        Text($r('app.string.about_desc'))
          .fontSize(13)
          .fontColor($r('app.color.design_text_primary'))
          .lineHeight(20)
        Text($r('app.string.about_data_note'))
          .fontSize(12)
          .fontColor($r('app.color.design_text_secondary'))
          .lineHeight(18)
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .padding(16)
      .borderRadius(20)
      .backgroundColor($r('app.color.design_surface_solid'))
      .border({ width: 1, color: $r('app.color.design_stroke') })
      .margin({ top: 14 })

      this.sectionLabel($r('app.string.about_open_source'))

      Column() {
        this.groupedRow($r('sys.symbol.doc_text'), $r('app.string.about_github'), '', (): void => {
          this.vm.openExternalLink(SettingsSheet.GITHUB_URL);
        })
        this.insetDivider()
        this.groupedRow($r('sys.symbol.doc_plaintext'), $r('app.string.about_license'), '', (): void => {
          this.vm.openExternalLink(SettingsSheet.LICENSE_URL);
        })
        this.insetDivider()
        this.groupedRow($r('sys.symbol.lock_shield'), $r('app.string.about_privacy'), '', (): void => {
          this.vm.openExternalLink(SettingsSheet.PRIVACY_POLICY_URL);
        })
      }
      .width('100%')
      .borderRadius(20)
      .backgroundColor($r('app.color.design_surface_solid'))
      .border({ width: 1, color: $r('app.color.design_stroke') })
      .clip(true)

      Text($r('app.string.about_copyright'))
        .fontSize(11)
        .fontColor($r('app.color.design_text_secondary'))
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ top: 18 })
    }
    .width('100%')
  }

  /** 新建笔记默认位置单选胶囊。 */
  @Builder
  newNoteModeChip(label: ResourceStr, mode: string) {
    Text(label)
      .fontSize(12)
      .fontWeight(this.vm.newNoteLocationMode === mode ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.vm.newNoteLocationMode === mode ? $r('app.color.design_accent') :
        $r('app.color.design_text_secondary'))
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .borderRadius(14)
      .backgroundColor(this.vm.newNoteLocationMode === mode ? $r('app.color.design_accent_weak') :
        $r('app.color.design_elevated'))
      .hoverEffect(HoverEffect.Highlight)
      .onClick(() => {
        this.vm.setNewNoteLocation(mode,
          mode === 'folder' ? this.newNoteFolderInput : undefined);
      })
  }

  private applyNewNoteFolderInput(): void {
    const clean: string = VaultViewModel.sanitizeRelativeFolder(this.newNoteFolderInput);
    this.newNoteFolderInput = clean;
    this.vm.setNewNoteLocation('folder', clean);
    this.toast($r('app.string.settings_new_note_folder_saved'));
  }

  private applyDailyNoteFolderInput(): void {
    const trimmed: string = this.dailyNoteFolderInput.trim();
    const clean: string = trimmed.length === 0 ? '' : VaultViewModel.sanitizeRelativeFolder(trimmed);
    this.dailyNoteFolderInput = clean;
    this.vm.setDailyNoteLocation(clean, this.vm.dailyNoteMonthlySubdir);
    this.toast($r('app.string.settings_daily_note_saved'));
  }

  private quickDailyFolderChoices(query: string = '', saved: string = ''): string[] {
    const q: string = query.trim().toLowerCase();
    if (q.length === 0 || q === saved.trim().toLowerCase()) { return []; }
    const result: string[] = '日记'.indexOf(q) >= 0 ? ['日记'] : [];
    for (const f of this.quickFolderChoices(query, saved)) { if (!result.includes(f)) { result.push(f); } }
    return result;
  }

  private quickFolderChoices(query: string = '', saved: string = ''): string[] {
    const q: string = query.trim().toLowerCase();
    if (q.length === 0 || q === saved.trim().toLowerCase()) { return []; }
    return this.vm.listAllFolders().filter((f: string): boolean => f.toLowerCase().indexOf(q) >= 0);
  }

  /** 主题模式单选胶囊。 */
  @Builder
  themeChip(label: ResourceStr, mode: number) {
    Text(label)
      .fontSize(12)
      .fontWeight(this.vm.themeMode === mode ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.vm.themeMode === mode ? $r('app.color.design_accent') :
        $r('app.color.design_text_secondary'))
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .borderRadius(14)
      .backgroundColor(this.vm.themeMode === mode ? $r('app.color.design_accent_weak') :
        $r('app.color.design_elevated'))
      .hoverEffect(HoverEffect.Highlight)
      .onClick(() => {
        this.vm.setThemeMode(mode);
      })
  }

  private sheetTitle(): Resource {
    if (this.mode === SettingsSheetMode.MAINTENANCE) {
      return $r('app.string.design_more_backup');
    }
    if (this.mode === SettingsSheetMode.ABOUT) {
      return $r('app.string.design_more_about');
    }
    if (this.mode === SettingsSheetMode.EDITOR) {
      return $r('app.string.settings_editor_section');
    }
    return $r('app.string.design_more_appearance');
  }

  /** 分组标题。 */
  @Builder
  toggleSettingLabel(title: ResourceStr, desc: ResourceStr) {
    Column({ space: 3 }) {
      Text(title)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.design_text_primary'))
      Text(desc)
        .fontSize(12)
        .fontColor($r('app.color.design_text_secondary'))
    }
    .alignItems(HorizontalAlign.Start)
    .layoutWeight(1)
  }

  @Builder
  sectionLabel(label: ResourceStr) {
    Text(label)
      .fontSize(12)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.design_text_secondary'))
      .width('100%')
      .padding({ left: 6 })
      .margin({ top: 14, bottom: 6 })
  }

  /** 分组卡片内缩分割线。 */
  @Builder
  insetDivider() {
    Divider()
      .color($r('app.color.design_divider'))
      .margin({ left: 48, right: 16 })
  }

  /** 分组卡片内操作行：图标 + 标题 + 右侧值 + 箭头。 */
  @Builder
  groupedRow(icon: Resource, label: ResourceStr, trailing: string, action: () => void) {
    Row({ space: 12 }) {
      SymbolGlyph(icon)
        .fontSize(18)
        .fontColor([$r('app.color.design_accent')])
        .width(24)
        .height(24)
      Text(label)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.design_text_primary'))
        .layoutWeight(1)
      if (trailing.length > 0) {
        Text(trailing)
          .fontSize(13)
          .fontColor($r('app.color.design_text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 150 })
      }
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(14)
        .fontColor([$r('app.color.design_text_secondary')])
        .width(16)
        .height(16)
        .opacity(0.6)
    }
    .width('100%')
    .height(52)
    .padding({ left: 16, right: 16 })
    .hoverEffect(HoverEffect.Highlight)
    .onClick(() => {
      action();
    })
  }

  /** 轻提示（使用 UIContext 的 PromptAction，避免全局 promptAction 的弃用告警）。 */
  private toast(message: ResourceStr): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  /** 本地快照行：时间与体积 + 恢复按钮。 */
  @Builder
  backupRow(item: VaultBackupInfo) {
    Row({ space: 10 }) {
      Column({ space: 2 }) {
        Text(this.formatBackupTime(item.createdAt))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.design_text_primary'))
        Text(`${Math.max(1, Math.round(item.sizeBytes / 1024))} KB`)
          .fontSize(11)
          .fontColor($r('app.color.design_text_secondary'))
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Text($r('app.string.backup_restore'))
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.design_accent'))
        .padding({ left: 12, right: 12, top: 6, bottom: 6 })
        .borderRadius(14)
        .backgroundColor($r('app.color.design_accent_weak'))
        .hoverEffect(HoverEffect.Highlight)
        .onClick(() => {
          this.vm.restoreBackup(item.name).then((ok: boolean): void => {
            if (ok) {
              this.toast($r('app.string.msg_backup_restored'));
            }
          });
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
  }

  private formatBackupTime(ts: number): string {
    const d: Date = new Date(ts);
    const pad = (v: number): string => v < 10 ? `0${v}` : `${v}`;
    return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}:${pad(d.getSeconds())}`;
  }
}
