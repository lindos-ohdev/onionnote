import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { formBindingData, formProvider } from '@kit.FormKit';
import { VaultInfo } from '@ohos/domain';
import { Logger } from '@ohos/common';
import { BlockDao, ExtensionBridge, FormTaskItem, VaultManager } from '@ohos/vault';
import { NoteTimeFormatter, NoteTimeLabel } from '../viewmodel/NoteTimeFormatter';
import { FormTaskHelper } from './FormTaskHelper';
import { FormQuickTaskPrefs } from './FormQuickTaskPrefs';

const LOG: Logger = new Logger('FormRefresh');
// 独立于主应用 onionnote_preferences，杜绝主进程 flush() 覆盖 :form 进程写入的 form_dim_*/form_scope_*/active_form_ids
const PREF_STORE: string = 'onionnote_form_prefs';
const FORM_IDS_KEY: string = 'active_form_ids';
const FORM_DIM_PREFIX: string = 'form_dim_';
const FORM_SCOPE_PREFIX: string = 'form_scope_';
const MAX_CARD_TASKS: number = 30;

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
  locateText: string = '';
  source: string = '';
  done: boolean = false;
}

/** 桌面服务卡片数据构建与主动刷新服务（单一事实源）。 */
export class FormRefreshService {
  /** 串行化本进程内对 onionnote_form_prefs 的读改写，避免并发 removePreferencesFromCache 相互覆盖。 */
  private static prefQueue: Promise<void> = Promise.resolve();

  private static runSerialized(task: () => Promise<void>): Promise<void> {
    const next: Promise<void> = FormRefreshService.prefQueue.then(task, task);
    FormRefreshService.prefQueue = next.catch((): void => {});
    return next;
  }

  private static async getFreshPrefs(context: common.Context): Promise<preferences.Preferences> {
    // 主应用与 :form 独立进程共享 preferences 文件；每次读前清本进程缓存避免读到旧值覆盖维度/范围
    try {
      await preferences.removePreferencesFromCache(context, PREF_STORE);
    } catch (_err) {
    }
    return await preferences.getPreferences(context, PREF_STORE);
  }

  /** 注册已添加的桌面卡片及其尺寸。 */
  public static async registerForm(context: common.Context, formId: string, dimension: string): Promise<void> {
    if (formId.length === 0 || formId === 'undefined' || formId === 'null') {
      return;
    }
    await FormRefreshService.runSerialized(async (): Promise<void> => {
      try {
        const store: preferences.Preferences = await FormRefreshService.getFreshPrefs(context);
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
    });
  }

  /** 移除已从桌面删除的卡片记录。 */
  public static async unregisterForm(context: common.Context, formId: string): Promise<void> {
    if (formId.length === 0) {
      return;
    }
    await FormRefreshService.runSerialized(async (): Promise<void> => {
      try {
        const store: preferences.Preferences = await FormRefreshService.getFreshPrefs(context);
        const ids: string[] = FormRefreshService.parseIdList(await store.get(FORM_IDS_KEY, '[]'));
        const next: string[] = ids.filter((id: string): boolean => id !== formId);
        await store.put(FORM_IDS_KEY, JSON.stringify(next));
        await store.delete(`${FORM_DIM_PREFIX}${formId}`);
        await store.delete(`${FORM_SCOPE_PREFIX}${formId}`);
        await store.flush();
      } catch (_err) {
        LOG.warn('unregister form id failed');
      }
    });
  }

  /** 切换单张卡片的待办范围（今日待办 ↔ 全库待办）并立即刷新。 */
  public static async toggleFormScope(context: common.Context, formId: string): Promise<void> {
    if (formId.length === 0 || formId === 'undefined' || formId === 'null') {
      return;
    }
    let nextScope: string = FormTaskHelper.SCOPE_ALL;
    await FormRefreshService.runSerialized(async (): Promise<void> => {
      try {
        const store: preferences.Preferences = await FormRefreshService.getFreshPrefs(context);
        const saved: preferences.ValueType = await store.get(`${FORM_SCOPE_PREFIX}${formId}`, FormTaskHelper.SCOPE_TODAY);
        const current: string = FormTaskHelper.normalizeScope(saved);
        nextScope = FormTaskHelper.toggleScope(current);
        await store.put(`${FORM_SCOPE_PREFIX}${formId}`, nextScope);
        await store.flush();
      } catch (_err) {
        LOG.warn('persist form scope failed');
      }
    });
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
    const hasDimOverride: boolean = dimOverride !== undefined && dimOverride.length > 0;
    const hasScopeOverride: boolean = scopeOverride !== undefined && scopeOverride.length > 0;
    let dim: string = hasDimOverride ? FormTaskHelper.normalizeDimension(dimOverride) : '';
    let scope: string = hasScopeOverride ? FormTaskHelper.normalizeScope(scopeOverride) : FormTaskHelper.SCOPE_TODAY;
    if (!hasDimOverride || !hasScopeOverride) {
      try {
        const store: preferences.Preferences = await FormRefreshService.getFreshPrefs(context);
        if (!hasDimOverride) {
          const savedDim: preferences.ValueType = await store.get(`${FORM_DIM_PREFIX}${formId}`, '');
          if (typeof savedDim === 'string' && savedDim.length > 0) {
            dim = FormTaskHelper.normalizeDimension(savedDim);
          }
        }
        if (!hasScopeOverride) {
          const savedScope: preferences.ValueType = await store.get(`${FORM_SCOPE_PREFIX}${formId}`, FormTaskHelper.SCOPE_TODAY);
          scope = FormTaskHelper.normalizeScope(savedScope);
        }
      } catch (_err) {
      }
    }
    try {
      const data: FormCardData = await FormRefreshService.buildRealData(context, dim.length > 0 ? dim : FormTaskHelper.DIM_2X2, scope);
      const payload: Record<string, Object> = {
        'title': data.title,
        'scope': data.scope,
        'vaultName': data.vaultName,
        'todayDay': data.todayDay,
        'todayMonth': data.todayMonth,
        'weekday': data.weekday,
        'dailyNote': data.dailyNote,
        'taskCount': data.taskCount,
        'tasks': data.tasks,
        'taskItemsJson': data.taskItemsJson,
        'updatedAt': data.updatedAt
      };
      // 仅在明确知道卡片真实尺寸时下发 dimension，防止 preferences 缺失时把 4*4/2*4 卡片覆盖成 2*2
      if (dim.length > 0) {
        payload['dimension'] = dim;
      }
      const binding: formBindingData.FormBindingData = formBindingData.createFormBindingData(payload);
      await formProvider.updateForm(formId, binding);
    } catch (_err) {
      LOG.warn(`update form failed: ${formId}`);
    }
  }

  /** 确保 formId 已登记在 active_form_ids 中（不覆盖已有尺寸与范围）。 */
  public static async ensureFormRegistered(context: common.Context, formId: string): Promise<void> {
    if (formId.length === 0 || formId === 'undefined' || formId === 'null') {
      return;
    }
    await FormRefreshService.runSerialized(async (): Promise<void> => {
      try {
        const store: preferences.Preferences = await FormRefreshService.getFreshPrefs(context);
        const ids: string[] = FormRefreshService.parseIdList(await store.get(FORM_IDS_KEY, '[]'));
        if (!ids.includes(formId)) {
          ids.push(formId);
          await store.put(FORM_IDS_KEY, JSON.stringify(ids));
          await store.flush();
        }
      } catch (_err) {
        LOG.warn('ensure form registered failed');
      }
    });
  }

  /** 主动刷新所有已登记的桌面卡片（可选跳过已单独刷新过的 formId）。 */
  public static async refreshAllForms(context: common.Context, excludeFormId: string = ''): Promise<void> {
    let ids: string[] = [];
    try {
      const store: preferences.Preferences = await FormRefreshService.getFreshPrefs(context);
      ids = FormRefreshService.parseIdList(await store.get(FORM_IDS_KEY, '[]'));
    } catch (_err) {
      return;
    }
    for (const id of ids) {
      if (excludeFormId.length > 0 && id === excludeFormId) {
        continue;
      }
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

    const showCompleted: boolean = await FormQuickTaskPrefs.loadShowCompleted(context);
    const configuredTag: string = await FormQuickTaskPrefs.loadTag(context);
    const currentYear: number = now.getFullYear();
    const pathFilter: string = scope === FormTaskHelper.SCOPE_TODAY ? todayKey : '';
    const rawItems: FormTaskItem[] = await BlockDao.findUncompletedTasks(
      context, vault.id, 60, showCompleted, pathFilter);
    const payloadItems: CardPayloadTaskItem[] = [];
    const texts: string[] = [];
    let pendingMatched: number = 0;
    for (const item of rawItems) {
      if (item.text.trim().length === 0 || FormTaskHelper.isTemplatePath(item.path)) {
        continue;
      }
      if (scope === FormTaskHelper.SCOPE_TODAY && !FormTaskHelper.isTodayDailyPath(item.path, todayKey)) {
        continue;
      }
      if (!item.done) {
        pendingMatched++;
      }
      if (payloadItems.length >= MAX_CARD_TASKS) {
        continue;
      }
      const displayText: string = FormTaskHelper.formatDisplayText(item.text, configuredTag, currentYear);
      const p: CardPayloadTaskItem = new CardPayloadTaskItem();
      p.path = item.path;
      p.rawLine = item.rawLine;
      p.text = displayText.length > 0 ? displayText : item.text;
      p.locateText = item.text;
      const timeLabel: NoteTimeLabel = NoteTimeFormatter.format(
        NoteTimeFormatter.effectiveNoteTimeMs(item.mtime, 0), now.getTime());
      p.source = timeLabel.isYesterday ? '昨天' : timeLabel.text;
      p.done = item.done;
      payloadItems.push(p);
      texts.push(p.text);
    }
    data.taskCount = pendingMatched;
    data.tasks = texts.join('\n');
    data.taskItemsJson = JSON.stringify(payloadItems);
    if (payloadItems.length === 0) {
      data.dailyNote = scope === FormTaskHelper.SCOPE_ALL ? '全库暂无待办事项' : '今天没有待办事项';
    } else {
      data.dailyNote = scope === FormTaskHelper.SCOPE_ALL
        ? `全库共有 ${pendingMatched} 项待办事项`
        : `今日共有 ${pendingMatched} 项待办事项`;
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
        return parsed.filter((v: string): boolean =>
          typeof v === 'string' && v.length > 0 && v !== 'undefined' && v !== 'null');
      }
    } catch (_err) {
    }
    return [];
  }
}
