import { picker } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { VaultInfo } from '@ohos/domain';
import { Logger } from '@ohos/common';
import { SyncViewModel } from '../../viewmodel/SyncViewModel';
import { VaultViewModel } from '../../viewmodel/VaultViewModel';
import { MissingVaultHelper } from '../../viewmodel/MissingVaultHelper';

const LOG: Logger = new Logger('VaultManagerSheet');

/**
 * Material 3 仓库管理浮层：仓库卡片列表（打开 / 导出 / 删除）+
 * 导入 zip 与新建仓库入口。替代旧 vaultsTab 的全部能力。
 */
@ComponentV2
export struct VaultManagerSheet {
  @Param vm: VaultViewModel = new VaultViewModel();
  @Param syncVm: SyncViewModel = new SyncViewModel();
  @Event onCreateVault: () => void = (): void => {};
  @Event onClose: () => void = (): void => {};

  /** 目录已丢失的仓库记录（listVaults 会过滤，需单独提示）。 */
  @Local missingVaults: VaultInfo[] = [];

  aboutToAppear(): void {
    this.loadMissingVaults();
  }

  private loadMissingVaults(): void {
    const context = this.getUIContext().getHostContext();
    if (context === undefined) {
      return;
    }
    MissingVaultHelper.list(context).then((vaults: VaultInfo[]): void => {
      this.missingVaults = vaults;
    }).catch((): void => {
    });
  }

  private removeMissingVault(vault: VaultInfo): void {
    const context = this.getUIContext().getHostContext();
    if (context === undefined) {
      return;
    }
    MissingVaultHelper.remove(context, vault).then((): void => {
      this.loadMissingVaults();
    }).catch((): void => {
    });
  }

  build() {
      Column() {
        Row() {
          Text($r('app.string.tab_vaults'))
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
        .margin({ bottom: 10 })
        .flexShrink(0)

        if (this.missingVaults.length > 0) {
          Column({ space: 6 }) {
            Text($r('app.string.vault_missing_title', this.missingVaults.length))
              .fontSize(12)
              .fontColor($r('app.color.design_danger'))
              .width('100%')
            ForEach(this.missingVaults, (vault: VaultInfo) => {
              Row({ space: 8 }) {
                Text(vault.name)
                  .fontSize(13)
                  .fontColor($r('app.color.design_text_primary'))
                  .layoutWeight(1)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text($r('app.string.vault_remove_record'))
                  .fontSize(12)
                  .fontColor($r('app.color.design_danger'))
                  .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                  .borderRadius(12)
                  .backgroundColor($r('app.color.design_elevated'))
                  .onClick(() => {
                    this.removeMissingVault(vault);
                  })
              }
              .width('100%')
            }, (vault: VaultInfo): string => `missing_${vault.id}`)
            Text($r('app.string.vault_missing_hint'))
              .fontSize(11)
              .fontColor($r('app.color.design_text_secondary'))
              .width('100%')
          }
          .width('100%')
          .padding(10)
          .borderRadius(12)
          .border({ width: 1, color: $r('app.color.design_danger') })
          .margin({ bottom: 8 })
        }

        Column() {
          ForEach(this.vm.vaults, (vault: VaultInfo) => {
            this.vaultCard(vault)
          }, (vault: VaultInfo): string => `vault_${vault.id}_${vault.name}`)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Row({ space: 8 }) {
          Button($r('app.string.action_import_vault_short'))
            .type(ButtonType.Capsule)
            .height(40)
            .fontSize(14)
            .layoutWeight(1)
            .backgroundColor($r('app.color.design_elevated'))
            .fontColor($r('app.color.design_text_primary'))
            .onClick(() => {
              this.importVault();
            })
          Button($r('app.string.action_create_vault_short'))
            .type(ButtonType.Capsule)
            .height(40)
            .fontSize(14)
            .layoutWeight(1)
            .backgroundColor($r('app.color.design_accent'))
            .fontColor($r('app.color.design_on_accent'))
            .onClick(() => {
              this.onCreateVault();
            })
        }
        .width('100%')
        .margin({ top: 12 })
        .flexShrink(0)
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 4, bottom: 20 })
      .alignItems(HorizontalAlign.Start)
  }

  /** 单个仓库卡片：名称 + 路径 + 当前标记 + 操作按钮。 */
  @Builder
  vaultCard(vault: VaultInfo) {
    Column() {
      Row() {
        SymbolGlyph($r('sys.symbol.folder'))
          .fontSize(20)
          .fontColor([$r('app.color.design_accent')])
          .width(20)
          .height(20)
        Text(vault.name)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.design_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .margin({ left: 8 })
        if (this.syncVm.isVaultConfigured(vault.id)) {
          Text($r('app.string.vault_card_synced'))
            .fontSize(11)
            .fontColor($r('app.color.design_text_secondary'))
            .backgroundColor($r('app.color.design_surface_solid'))
            .border({ width: 0.8, color: $r('app.color.design_stroke') })
            .borderRadius(10)
            .padding({ left: 7, right: 7, top: 3, bottom: 3 })
            .margin({ left: 6 })
        }
        if (vault.id === this.vm.currentVault.id) {
          Text($r('app.string.vault_card_current'))
            .fontSize(12)
            .fontColor($r('app.color.design_accent'))
            .backgroundColor($r('app.color.design_accent_weak'))
            .borderRadius(10)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .margin({ left: 6 })
        }
      }
      .width('100%')

      Text(vault.rootPath)
        .fontSize(12)
        .fontColor($r('app.color.design_text_secondary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ top: 4, left: 28 })

      Row({ space: 8 }) {
        if (vault.id !== this.vm.currentVault.id) {
          Button($r('app.string.vault_card_open'))
            .type(ButtonType.Capsule)
            .height(32)
            .fontSize(13)
            .backgroundColor($r('app.color.design_accent'))
            .fontColor($r('app.color.design_on_accent'))
            .onClick(() => {
              this.openVault(vault);
            })
        }
        Button($r('app.string.vault_card_export'))
          .type(ButtonType.Capsule)
          .height(32)
          .fontSize(13)
          .backgroundColor($r('app.color.design_elevated'))
          .fontColor($r('app.color.design_text_primary'))
          .onClick(() => {
            this.exportVault(vault);
          })
        Button($r('app.string.vault_card_delete'))
          .type(ButtonType.Capsule)
          .height(32)
          .fontSize(13)
          .backgroundColor($r('app.color.design_elevated'))
          .fontColor($r('app.color.design_danger'))
          .onClick(() => {
            this.confirmDeleteVault(vault);
          })
      }
      .margin({ top: 12 })
    }
    .width('100%')
    .padding(14)
    .borderRadius(18)
    .backgroundColor($r('app.color.design_elevated'))
    .border({ width: 1, color: $r('app.color.design_stroke') })
    .margin({ top: 6, bottom: 6 })
    .alignItems(HorizontalAlign.Start)
  }

  /** 打开仓库（切换后关闭浮层）。 */
  private async openVault(vault: VaultInfo): Promise<void> {
    try {
      await this.vm.selectVault(vault);
      this.onClose();
    } catch (error) {
      const err = error as BusinessError;
      LOG.error(`open vault failed, code=${err.code}, message=${err.message}`);
    }
  }

  /** 导入 zip 仓库。 */
  private async importVault(): Promise<void> {
    const context = this.getUIContext().getHostContext();
    if (context === undefined) {
      return;
    }
    try {
      const documentPicker = new picker.DocumentViewPicker(context);
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      const uris: string[] = await documentPicker.select(options);
      if (uris.length === 0) {
        return;
      }
      await this.vm.importVault(uris[0], 'imported');
    } catch (error) {
      const err = error as BusinessError;
      LOG.error(`import vault failed, code=${err.code}, message=${err.message}`);
      this.toast($r('app.string.msg_import_failed'));
    }
  }

  /** 导出仓库为 zip。 */
  private async exportVault(vault: VaultInfo): Promise<void> {
    const context = this.getUIContext().getHostContext();
    if (context === undefined) {
      return;
    }
    try {
      const documentPicker = new picker.DocumentViewPicker(context);
      const options = new picker.DocumentSaveOptions();
      options.newFileNames = [`${vault.name}.zip`];
      const uris: string[] = await documentPicker.save(options);
      if (uris.length === 0) {
        return;
      }
      await this.vm.exportVault(vault, uris[0]);
    } catch (error) {
      const err = error as BusinessError;
      LOG.error(`export vault failed, code=${err.code}, message=${err.message}`);
      this.toast($r('app.string.msg_export_failed'));
    }
  }

  /** 删除仓库二次确认。 */
  private confirmDeleteVault(vault: VaultInfo): void {
    this.getUIContext().showAlertDialog({
      title: $r('app.string.dialog_delete_vault_title'),
      message: $r('app.string.dialog_delete_vault_msg'),
      primaryButton: {
        value: $r('app.string.dialog_cancel'),
        action: (): void => {
        }
      },
      secondaryButton: {
        value: $r('app.string.vault_card_delete'),
        fontColor: $r('app.color.design_danger'),
        action: (): void => {
          this.deleteVault(vault);
        }
      },
      alignment: DialogAlignment.Bottom
    });
  }

  /** 删除仓库。 */
  private async deleteVault(vault: VaultInfo): Promise<void> {
    try {
      await this.vm.deleteVault(vault);
    } catch (error) {
      const err = error as BusinessError;
      LOG.error(`delete vault failed, code=${err.code}, message=${err.message}`);
      this.toast($r('app.string.msg_delete_failed'));
    }
  }

  /** 轻提示（使用 UIContext 的 PromptAction，避免全局 promptAction 的弃用告警）。 */
  private toast(message: ResourceStr): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }
}
