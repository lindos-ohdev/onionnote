import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { formBindingData, formProvider } from '@kit.FormKit';
import { NoteRow, VaultInfo } from '@ohos/domain';
import { Logger } from '@ohos/common';
import { BlockDao, ExtensionBridge, FormTaskItem, NoteDao, VaultManager, VaultPath } from '@ohos/vault';
import { FormTaskHelper } from './FormTaskHelper';

const LOG: Logger = new Logger('FormRefresh');
const PREF_STORE: string = 'onionnote_preferences';
const FORM_IDS_KEY: string = 'active_form_ids';
const FORM_DIM_PREFIX: string = 'form_dim_';
const FORM_SCOPE_PREFIX: string = 'form_scope_';
const MAX_CARD_TASKS: number = 7;

/** 服务卡片渲染数据（供 FormExtensionAbility 与主应用主动刷新共用）。 */
export class FormCardData {
  title: string = '今日待办';
  scope: string = FormTaskHelper.SCOPE_TODAY;
  vaultName: string = '洋葱笔记';
  todayDay: string = '';
  todayMonth: string = '';
  weekday: string = '';
  dimension: string = FormTaskHelper.DIM_2X2;
  dailyNote: string = '';
  taskCount: number = 0;
  tasks: string = '';
  taskItemsJson: string = '[]';
  updatedAt: string = '';
}

class CardPayloadTaskItem {
  path: string = '';
  rawLine: string = '';
  text: string = '';
  source: string = '';
}

/** 桌面服务卡片数据构建与主动刷新服务（单一事实源）。 */
export class FormRefreshService {
  /** 注册已添加的桌面卡片及其尺寸。 */
  public static async registerForm(context: common.Context, formId: string, dimension: string): Promise<void> {
    if (formId.length === 0) {
      return;
    }
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, PREF_STORE);
      const ids: string[] = FormRefreshService.parseIdList(await store.get(FORM_IDS_KEY, '[]'));
      if (!ids.includes(formId)) {
        ids.push(formId);
        await store.put(FORM_IDS_KEY, JSON.stringify(ids));
      }
      await store.put(`${FORM_DIM_PREFIX}${formId}`, FormTaskHelper.normalizeDimension(dimension));
      await store.flush();
    } catch (_err) {
      LOG.warn('register form id failed');
    }
  }

  /** 移除已从桌面删除的卡片记录。 */
  public static async unregisterForm(context: common.Context, formId: string): Promise<void> {
    if (formId.length === 0) {
      return;
    }
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, PREF_STORE);
      const ids: string[] = FormRefreshService.parseIdList(await store.get(FORM_IDS_KEY, '[]'));
      const next: string[] = ids.filter((id: string): boolean => id !== formId);
      await store.put(FORM_IDS_KEY, JSON.stringify(next));
      await store.delete(`${FORM_DIM_PREFIX}${formId}`);
      await store.delete(`${FORM_SCOPE_PREFIX}${formId}`);
      await store.flush();
    } catch (_err) {
      LOG.warn('unregister form id failed');
    }
  }

  /** 切换单张卡片的待办范围（今日待办 ↔ 全库待办）并立即刷新。 */
  public static async toggleFormScope(context: common.Context, formId: string): Promise<void> {
    if (formId.length === 0) {
      return;
    }
    let nextScope: string = FormTaskHelper.SCOPE_ALL;
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, PREF_STORE);
      const saved: preferences.ValueType = await store.get(`${FORM_SCOPE_PREFIX}${formId}`, FormTaskHelper.SCOPE_TODAY);
      const current: string = FormTaskHelper.normalizeScope(saved);
      nextScope = FormTaskHelper.toggleScope(current);
      await store.put(`${FORM_SCOPE_PREFIX}${formId}`, nextScope);
      await store.flush();
    } catch (_err) {
      LOG.warn('persist form scope failed');
    }
    await FormRefreshService.refreshForm(context, formId, undefined, nextScope);
  }

  /** 刷新单张桌面卡片（若未传 dimension/scope 则读取已保存值）。 */
  public static async refreshForm(
    context: common.Context,
    formId: string,
    dimOverride?: string,
    scopeOverride?: string
  ): Promise<void> {
    if (formId.length === 0) {
      return;
    }
    let dim: string = FormTaskHelper.DIM_2X2;
    let scope: string = FormTaskHelper.SCOPE_TODAY;
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, PREF_STORE);
      if (dimOverride !== undefined && dimOverride.length > 0) {
        dim = FormTaskHelper.normalizeDimension(dimOverride);
      } else {
        const savedDim: preferences.ValueType = await store.get(`${FORM_DIM_PREFIX}${formId}`, FormTaskHelper.DIM_2X2);
        dim = FormTaskHelper.normalizeDimension(savedDim);
      }
      if (scopeOverride !== undefined && scopeOverride.length > 0) {
        scope = FormTaskHelper.normalizeScope(scopeOverride);
      } else {
        const savedScope: preferences.ValueType = await store.get(`${FORM_SCOPE_PREFIX}${formId}`, FormTaskHelper.SCOPE_TODAY);
        scope = FormTaskHelper.normalizeScope(savedScope);
      }
    } catch (_err) {
      if (dimOverride !== undefined && dimOverride.length > 0) {
        dim = FormTaskHelper.normalizeDimension(dimOverride);
      }
      if (scopeOverride !== undefined && scopeOverride.length > 0) {
        scope = FormTaskHelper.normalizeScope(scopeOverride);
      }
    }
    try {
      const data: FormCardData = await FormRefreshService.buildRealData(context, dim, scope);
      const binding: formBindingData.FormBindingData = formBindingData.createFormBindingData(data);
      await formProvider.updateForm(formId, binding);
    } catch (_err) {
      LOG.warn(`update form failed: ${formId}`);
    }
  }

  /** 主动刷新所有已登记的桌面卡片（主应用新增/勾选待办后调用）。 */
  public static async refreshAllForms(context: common.Context): Promise<void> {
    let ids: string[] = [];
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, PREF_STORE);
      ids = FormRefreshService.parseIdList(await store.get(FORM_IDS_KEY, '[]'));
    } catch (_err) {
      return;
    }
    for (const id of ids) {
      await FormRefreshService.refreshForm(context, id);
    }
  }

  /** 构建占位数据（同步返回，避免添加瞬间空白）。 */
  public static buildPlaceholder(dimension: string): formBindingData.FormBindingData {
    const data: FormCardData = FormRefreshService.createDateStampedData(dimension);
    data.dailyNote = '加载中…';
    return formBindingData.createFormBindingData(data);
  }

  /** 从活跃仓库 RDB 直查未完成待办（支持今日待办 / 全库待办切换）。 */
  public static async buildRealData(
    context: common.Context,
    dimension: string,
    scopeInput: string = FormTaskHelper.SCOPE_TODAY
  ): Promise<FormCardData> {
    const scope: string = FormTaskHelper.normalizeScope(scopeInput);
    const data: FormCardData = FormRefreshService.createDateStampedData(dimension);
    data.scope = scope;
    data.title = scope === FormTaskHelper.SCOPE_ALL ? '全库待办' : '今日待办';
    const now: Date = new Date();
    const pad = (v: number): string => v < 10 ? `0${v}` : `${v}`;
    const todayKey: string = `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())}`;

    const manager: VaultManager = await VaultManager.create(context);
    const vaults: VaultInfo[] = await manager.listVaults();
    const vault: VaultInfo | null = await ExtensionBridge.resolveActiveVault(context, vaults);
    if (vault === null) {
      data.dailyNote = scope === FormTaskHelper.SCOPE_ALL ? '全库暂无待办事项' : '今天没有待办事项';
      return data;
    }
    data.vaultName = vault.name.length > 0 ? vault.name : '洋葱笔记';

    let dailySummary: string = '';
    const dailyCandidates: string[] = VaultPath.dailyNoteCandidates(todayKey);
    for (const candidate of dailyCandidates) {
      const row: NoteRow | null = await NoteDao.findByPath(context, vault.id, candidate);
      if (row !== null) {
        const content: string = await manager.readNote(vault, candidate);
        const summary: string = FormTaskHelper.formatDailySummary(content, 96);
        if (summary.length > 0) {
          dailySummary = summary;
          break;
        }
      }
    }

    const rawItems: FormTaskItem[] = await BlockDao.findUncompletedTasks(context, vault.id, 60);
    const payloadItems: CardPayloadTaskItem[] = [];
    const texts: string[] = [];
    let totalMatched: number = 0;
    for (const item of rawItems) {
      if (FormTaskHelper.isTemplatePath(item.path)) {
        continue;
      }
      if (scope === FormTaskHelper.SCOPE_TODAY && !FormTaskHelper.isTodayDailyPath(item.path, todayKey)) {
        continue;
      }
      totalMatched++;
      if (payloadItems.length >= MAX_CARD_TASKS) {
        continue;
      }
      const p: CardPayloadTaskItem = new CardPayloadTaskItem();
      p.path = item.path;
      p.rawLine = item.rawLine;
      p.text = item.text;
      p.source = FormTaskHelper.shortSourceLabel(item.path, todayKey);
      payloadItems.push(p);
      texts.push(item.text);
    }
    data.taskCount = totalMatched;
    data.tasks = texts.join('\n');
    data.taskItemsJson = JSON.stringify(payloadItems);
    if (totalMatched === 0) {
      data.dailyNote = scope === FormTaskHelper.SCOPE_ALL ? '全库暂无待办事项' : '今天没有待办事项';
    } else if (dailySummary.length > 0) {
      data.dailyNote = dailySummary;
    } else {
      data.dailyNote = scope === FormTaskHelper.SCOPE_ALL
        ? `全库共有 ${totalMatched} 项待办事项`
        : `今日共有 ${totalMatched} 项待办事项`;
    }
    return data;
  }

  private static createDateStampedData(dimension: string): FormCardData {
    const data: FormCardData = new FormCardData();
    const now: Date = new Date();
    const pad = (v: number): string => v < 10 ? `0${v}` : `${v}`;
    data.dimension = FormTaskHelper.normalizeDimension(dimension);
    data.todayDay = `${now.getDate()}`;
    data.todayMonth = `${now.getMonth() + 1}月`;
    data.weekday = FormTaskHelper.weekdayLabel(now.getDay());
    data.updatedAt = `${pad(now.getHours())}:${pad(now.getMinutes())}`;
    return data;
  }

  private static parseIdList(raw: preferences.ValueType): string[] {
    if (typeof raw !== 'string' || raw.length === 0) {
      return [];
    }
    try {
      const parsed: string[] = JSON.parse(raw) as string[];
      if (Array.isArray(parsed)) {
        return parsed.filter((v: string): boolean => typeof v === 'string' && v.length > 0);
      }
    } catch (_err) {
    }
    return [];
  }
}
