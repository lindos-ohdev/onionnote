import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { Logger } from '@ohos/common';
import { FormTaskHelper } from './FormTaskHelper';

const LOG: Logger = new Logger('FormQuickTaskPrefs');
// 独立于主应用 onionnote_preferences，杜绝主进程 flush() 覆盖 :form 进程写入的卡片状态
const PREF_STORE: string = 'onionnote_form_prefs';
const QUICK_TASK_TAG_KEY: string = 'quick_task_tag';
const SHOW_COMPLETED_KEY: string = 'quick_task_show_completed';
const QUICK_TASK_HEADING_KEY: string = 'quick_task_heading';
const QUICK_TASK_INSERT_TOP_KEY: string = 'quick_task_insert_top';

/**
 * 桌面卡片快捷待办偏好（标签默认 `#task`；插入标题默认 `待办事项`；默认追加段末；显示已完成默认 `false`）。
 */
export class FormQuickTaskPrefs {
  public static readonly DEFAULT_TAG: string = '#task';
  public static readonly DEFAULT_HEADING: string = '待办事项';

  private static async getFreshPrefs(context: common.Context): Promise<preferences.Preferences> {
    try {
      await preferences.removePreferencesFromCache(context, PREF_STORE);
    } catch (_err) {
    }
    return await preferences.getPreferences(context, PREF_STORE);
  }

  public static async loadTag(context: common.Context): Promise<string> {
    try {
      const store: preferences.Preferences = await FormQuickTaskPrefs.getFreshPrefs(context);
      const saved: preferences.ValueType = await store.get(QUICK_TASK_TAG_KEY, FormQuickTaskPrefs.DEFAULT_TAG);
      if (typeof saved === 'string') {
        return FormTaskHelper.normalizeTaskTag(saved);
      }
    } catch (_err) {
      LOG.warn('load quick task tag failed');
    }
    return FormQuickTaskPrefs.DEFAULT_TAG;
  }

  public static async saveTag(context: common.Context, rawTag: string): Promise<string> {
    const normalized: string = FormTaskHelper.normalizeTaskTag(rawTag);
    try {
      const store: preferences.Preferences = await FormQuickTaskPrefs.getFreshPrefs(context);
      await store.put(QUICK_TASK_TAG_KEY, normalized);
      await store.flush();
    } catch (_err) {
      LOG.warn('save quick task tag failed');
    }
    return normalized;
  }

  public static async loadShowCompleted(context: common.Context): Promise<boolean> {
    try {
      const store: preferences.Preferences = await FormQuickTaskPrefs.getFreshPrefs(context);
      const saved: preferences.ValueType = await store.get(SHOW_COMPLETED_KEY, false);
      return saved === true;
    } catch (_err) {
      LOG.warn('load show completed pref failed');
    }
    return false;
  }

  public static async saveShowCompleted(context: common.Context, show: boolean): Promise<boolean> {
    try {
      const store: preferences.Preferences = await FormQuickTaskPrefs.getFreshPrefs(context);
      await store.put(SHOW_COMPLETED_KEY, show);
      await store.flush();
    } catch (_err) {
      LOG.warn('save show completed pref failed');
    }
    return show;
  }

  public static async loadHeading(context: common.Context): Promise<string> {
    try {
      const store: preferences.Preferences = await FormQuickTaskPrefs.getFreshPrefs(context);
      const saved: preferences.ValueType = await store.get(QUICK_TASK_HEADING_KEY, FormQuickTaskPrefs.DEFAULT_HEADING);
      if (typeof saved === 'string' && saved.trim().length > 0) {
        return saved.trim();
      }
    } catch (_err) {
      LOG.warn('load quick task heading failed');
    }
    return FormQuickTaskPrefs.DEFAULT_HEADING;
  }

  public static async saveHeading(context: common.Context, raw: string): Promise<string> {
    const clean: string = FormTaskHelper.parseHeadingPath(raw).join('/');
    try {
      const store: preferences.Preferences = await FormQuickTaskPrefs.getFreshPrefs(context);
      await store.put(QUICK_TASK_HEADING_KEY, clean);
      await store.flush();
    } catch (_err) {
      LOG.warn('save quick task heading failed');
    }
    return clean;
  }

  public static async loadInsertTop(context: common.Context): Promise<boolean> {
    try {
      const store: preferences.Preferences = await FormQuickTaskPrefs.getFreshPrefs(context);
      const saved: preferences.ValueType = await store.get(QUICK_TASK_INSERT_TOP_KEY, false);
      return saved === true;
    } catch (_err) {
      LOG.warn('load quick task insert top failed');
    }
    return false;
  }

  public static async saveInsertTop(context: common.Context, insertTop: boolean): Promise<boolean> {
    try {
      const store: preferences.Preferences = await FormQuickTaskPrefs.getFreshPrefs(context);
      await store.put(QUICK_TASK_INSERT_TOP_KEY, insertTop);
      await store.flush();
    } catch (_err) {
      LOG.warn('save quick task insert top failed');
    }
    return insertTop;
  }
}
