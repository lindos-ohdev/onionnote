import { FormExtensionAbility as BaseFormExtensionAbility, formBindingData, formInfo }
  from '@kit.FormKit';
import { Want } from '@kit.AbilityKit';
import { MdDocument, NoteRow, VaultInfo } from '@ohos/domain';
import { Logger } from '@ohos/common';
import { MarkdownParser } from '@ohos/markdown';
import { ExtensionBridge, IndexPipeline, VaultManager } from '@ohos/vault';
import { FormTaskHelper, FormTaskToggleEvent } from './FormTaskHelper';
import { FormRefreshService } from './FormRefreshService';

const LOG: Logger = new Logger('OnionNoteForm');

/**
 * 桌面服务卡片供应方（Ceramic Washi 今日待办卡片，支持 1*2 / 2*2 / 2*4 / 4*4 四尺寸）。
 * 数据构建与主动刷新统一收敛至 FormRefreshService，本类只处理生命周期与勾选回写。
 */
export default class FormExtensionAbility extends BaseFormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const parameters = want.parameters;
    const formId: string = parameters === undefined ? '' :
      String(parameters[formInfo.FormParam.IDENTITY_KEY]);
    const dimRaw: Object | undefined = parameters === undefined ? undefined :
      parameters[formInfo.FormParam.DIMENSION_KEY];
    const dimension: string = FormTaskHelper.normalizeDimension(dimRaw);
    const context = this.context;
    if (context !== undefined && formId.length > 0) {
      FormRefreshService.registerForm(context, formId, dimension).then((): void => {
        FormRefreshService.refreshForm(context, formId, dimension);
      }).catch((): void => {
        FormRefreshService.refreshForm(context, formId, dimension);
      });
    }
    return FormRefreshService.buildPlaceholder(dimension);
  }

  onRemoveForm(formId: string): void {
    const context = this.context;
    if (context !== undefined && formId.length > 0) {
      FormRefreshService.unregisterForm(context, formId);
    }
  }

  onUpdateForm(formId: string, _wantParams?: Record<string, Object>): void {
    const context = this.context;
    if (context !== undefined && formId.length > 0) {
      FormRefreshService.refreshForm(context, formId);
    }
  }

  onFormEvent(formId: string, message: string): void {
    LOG.info(`form event: ${message}`);
    const context = this.context;
    if (context === undefined) {
      return;
    }
    if (FormTaskHelper.isToggleScopeEvent(message)) {
      FormRefreshService.toggleFormScope(context, formId).catch((): void => {
        LOG.warn('toggle form scope failed');
        FormRefreshService.refreshForm(context, formId);
      });
      return;
    }
    const toggleEvent: FormTaskToggleEvent | null = FormTaskHelper.parseFormEvent(message);
    if (toggleEvent !== null) {
      this.handleToggleTask(formId, toggleEvent).catch((): void => {
        LOG.warn('handle form toggle task failed');
        FormRefreshService.refreshForm(context, formId);
      });
      return;
    }
    FormRefreshService.refreshForm(context, formId);
  }

  /** 将卡片勾选的未完成任务精确回写源笔记、重建索引并立即刷新所有桌面卡片。 */
  private async handleToggleTask(_formId: string, ev: FormTaskToggleEvent): Promise<void> {
    const context = this.context;
    if (context === undefined) {
      return;
    }
    const manager: VaultManager = await VaultManager.create(context);
    const vaults: VaultInfo[] = await manager.listVaults();
    const vault: VaultInfo | null = await ExtensionBridge.resolveActiveVault(context, vaults);
    if (vault === null) {
      return;
    }
    const content: string = await manager.readNote(vault, ev.path);
    const updated: string | null = FormTaskHelper.applyFormTaskToggle(content, ev.rawLine);
    if (updated !== null) {
      await manager.writeNote(vault, ev.path, updated);
      const refreshedRow: NoteRow | null = await manager.refreshNote(vault, ev.path);
      if (refreshedRow !== null) {
        const doc: MdDocument = MarkdownParser.parse(updated);
        await IndexPipeline.indexNote(context, refreshedRow, doc);
      }
      await ExtensionBridge.markShareSaved(context, vault.id, ev.path);
      LOG.info(`form task toggled: vaultId=${vault.id}, path=${ev.path}`);
    }
    await FormRefreshService.refreshAllForms(context);
  }
}
