import { FormExtensionAbility as BaseFormExtensionAbility, formBindingData, formInfo, formProvider }
  from '@kit.FormKit';
import { Want } from '@kit.AbilityKit';
import { MdDocument, NoteRow, VaultInfo } from '@ohos/domain';
import { Logger } from '@ohos/common';
import { MarkdownParser } from '@ohos/markdown';
import { BlockDao, ExtensionBridge, FormTaskItem, IndexPipeline, NoteDao, VaultManager,
  VaultPath } from '@ohos/vault';
import { FormTaskHelper, FormTaskToggleEvent } from './FormTaskHelper';

const LOG: Logger = new Logger('OnionNoteForm');

/** 服务卡片数据：今日日记摘要 + 未完成任务。 */
class FormCardData {
  /** 卡片标题。 */
  title: string = '';
  /** 今日日记摘要。 */
  dailyNote: string = '';
  /** 未完成任务（换行分隔，最多 5 条）。 */
  tasks: string = '';
  /** 未完成任务结构化清单（JSON，供卡片点击勾选回写携带路径与行原文）。 */
  taskItemsJson: string = '[]';
  /** 数据更新时间。 */
  updatedAt: string = '';
}

/**
 * 桌面服务卡片供应方（对齐 Obsidian 移动端插件生态的「今日待办」卡片）。
 *
 * 卡片基于 RDB 索引查询当前活跃仓库的今日日记摘要与未完成任务；
 * 卡片上的勾选动作会精确回写到源笔记文件并通知主进程刷新。
 */
export default class FormExtensionAbility extends BaseFormExtensionAbility {
  /** 添加卡片：先返回占位数据，随后异步刷新真实内容。 */
  onAddForm(want: Want): formBindingData.FormBindingData {
    const parameters = want.parameters;
    // 卡片唯一标识的系统键为 FormParam.IDENTITY_KEY，而非裸 'formId'。
    const formId: string = parameters === undefined ? '' :
      String(parameters[formInfo.FormParam.IDENTITY_KEY]);
    const bindingData: formBindingData.FormBindingData = this.buildPlaceholder();
    this.refreshForm(formId);
    return bindingData;
  }

  /** 卡片刷新（系统定时或手动刷新）。 */
  onUpdateForm(formId: string, _wantParams?: Record<string, Object>): void {
    this.refreshForm(formId);
  }

  /** 卡片交互（勾选任务回写源文件并刷新卡片）。 */
  onFormEvent(formId: string, message: string): void {
    LOG.info(`form event: ${message}`);
    const toggleEvent: FormTaskToggleEvent | null = FormTaskHelper.parseFormEvent(message);
    if (toggleEvent !== null) {
      this.handleToggleTask(formId, toggleEvent).catch((): void => {
        LOG.warn('handle form toggle task failed');
        this.refreshForm(formId);
      });
      return;
    }
    this.refreshForm(formId);
  }

  /** 将卡片勾选的未完成任务精确回写源笔记并同步索引。 */
  private async handleToggleTask(formId: string, ev: FormTaskToggleEvent): Promise<void> {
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
    this.refreshForm(formId);
  }

  /** 异步构建卡片数据并发布。 */
  private refreshForm(formId: string): void {
    this.buildRealData().then((data: FormCardData): void => {
      const bindingData: formBindingData.FormBindingData = formBindingData.createFormBindingData(data);
      formProvider.updateForm(formId, bindingData).catch(() => {
        LOG.warn('update form failed');
      });
    }).catch(() => {
      LOG.warn('build form data failed');
    });
  }

  /** 占位数据（同步返回，避免卡片空白）。 */
  private buildPlaceholder(): formBindingData.FormBindingData {
    const data: FormCardData = new FormCardData();
    data.title = '洋葱笔记';
    data.dailyNote = '加载中…';
    return formBindingData.createFormBindingData(data);
  }

  /** 读取活跃仓库：RDB 定位今日日记 + RDB 索引直查未完成任务（避免全仓 O(N) 扫盘）。 */
  private async buildRealData(): Promise<FormCardData> {
    const data: FormCardData = new FormCardData();
    data.title = '洋葱笔记';
    const now: Date = new Date();
    const pad = (value: number): string => value < 10 ? `0${value}` : `${value}`;
    data.updatedAt = `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())} ` +
      `${pad(now.getHours())}:${pad(now.getMinutes())}`;
    const context = this.context;
    if (context === undefined) {
      return data;
    }
    const manager: VaultManager = await VaultManager.create(context);
    const vaults: VaultInfo[] = await manager.listVaults();
    const vault: VaultInfo | null = await ExtensionBridge.resolveActiveVault(context, vaults);
    if (vault === null) {
      data.dailyNote = '今天还没有写日记';
      return data;
    }
    const todayKey: string = `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())}`;
    const dailyCandidates: string[] = VaultPath.dailyNoteCandidates(todayKey);
    for (const candidate of dailyCandidates) {
      const row: NoteRow | null = await NoteDao.findByPath(context, vault.id, candidate);
      if (row !== null) {
        const content: string = await manager.readNote(vault, candidate);
        if (content.length > 0) {
          data.dailyNote = content.substring(0, 120).replace(/\n/g, ' ');
          break;
        }
      }
    }
    const taskItems: FormTaskItem[] = await BlockDao.findUncompletedTasks(context, vault.id, 5);
    const taskTexts: string[] = [];
    for (const item of taskItems) {
      taskTexts.push(item.text);
    }
    data.tasks = taskTexts.join('\n');
    data.taskItemsJson = JSON.stringify(taskItems);
    if (data.dailyNote.length === 0) {
      data.dailyNote = '今天还没有写日记';
    }
    return data;
  }
}
