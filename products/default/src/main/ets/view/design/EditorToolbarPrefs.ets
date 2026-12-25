import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const PREF_STORE: string = 'onionnote_preferences';
const PREF_CONFIG_KEY: string = 'editor_toolbar_config_v1';

/** 持久化在 preferences 中的编辑器快捷工具栏配置。 */
export interface EditorToolbarConfig {
  /** 可配置命令的显示顺序（不含固定右侧的 undo/redo）。 */
  order: string[];
  /** 被隐藏的命令 key 列表。 */
  hidden: string[];
  /** 收纳到「⋯」更多菜单中的命令 key 列表。 */
  overflow: string[];
  /** 各命令点击次数（用于「按使用频率重排」）。 */
  counts: Record<string, number>;
  /** 是否保持默认分组分割线（用户自定义排序/重排后置为 false）。 */
  useDefaultDividers: boolean;
}

/** 全部可自定义排序的命令默认顺序（undo/redo 固定在右侧，不参与滚动排序）。 */
export const TOOLBAR_DEFAULT_ORDER: string[] = [
  'bold',
  'italic',
  'strike',
  'highlight',
  'code',
  'codeblock',
  'heading',
  'quote',
  'bullet',
  'ordered',
  'task',
  'indent',
  'outdent',
  'hr',
  'wikilink',
  'tag',
  'image',
  'attachment',
  'template',
  'table'
];

/** 默认收纳进「⋯」更多菜单的低频插入命令。 */
export const TOOLBAR_DEFAULT_OVERFLOW: string[] = [
  'image',
  'attachment',
  'template',
  'table'
];

/**
 * 编辑器快捷工具栏偏好存储与纯函数工具。
 * - 支持自定义顺序、显隐、收纳进「⋯」更多菜单；
 * - 后台记录点击频次，提供手动「按使用频率重排」，不在打字过程中自动跳位。
 */
export class EditorToolbarPrefs {
  private static cachedConfig: EditorToolbarConfig | null = null;
  private static listeners: Array<() => void> = [];
  private static flushTimer: number = -1;

  /** 订阅配置变更（Settings 保存后即时通知编辑器工具栏刷新）。 */
  public static subscribe(listener: () => void): void {
    if (!EditorToolbarPrefs.listeners.includes(listener)) {
      EditorToolbarPrefs.listeners.push(listener);
    }
  }

  /** 取消订阅。 */
  public static unsubscribe(listener: () => void): void {
    EditorToolbarPrefs.listeners = EditorToolbarPrefs.listeners.filter(
      (fn: () => void): boolean => fn !== listener);
  }

  private static notify(): void {
    for (const fn of EditorToolbarPrefs.listeners) {
      fn();
    }
  }

  /** 构建默认配置副本。 */
  public static createDefaultConfig(): EditorToolbarConfig {
    const cfg: EditorToolbarConfig = {
      order: TOOLBAR_DEFAULT_ORDER.slice(),
      hidden: [],
      overflow: TOOLBAR_DEFAULT_OVERFLOW.slice(),
      counts: {},
      useDefaultDividers: true
    };
    return cfg;
  }

  /** 归一化任意已保存配置，自动补齐新增命令（如 codeblock）并过滤失效 key。 */
  public static normalizeConfig(raw: Partial<EditorToolbarConfig> | null): EditorToolbarConfig {
    if (raw === null) {
      return EditorToolbarPrefs.createDefaultConfig();
    }
    const validSet: Set<string> = new Set<string>(TOOLBAR_DEFAULT_ORDER);
    const order: string[] = [];
    if (Array.isArray(raw.order)) {
      for (const key of raw.order) {
        if (typeof key === 'string' && validSet.has(key) && !order.includes(key)) {
          order.push(key);
        }
      }
    }
    for (const key of TOOLBAR_DEFAULT_ORDER) {
      if (!order.includes(key)) {
        // 将新增命令尽量插入默认位置附近（如 codeblock 插到 code 后）
        const defaultIdx: number = TOOLBAR_DEFAULT_ORDER.indexOf(key);
        if (defaultIdx > 0) {
          const prevKey: string = TOOLBAR_DEFAULT_ORDER[defaultIdx - 1];
          const prevPos: number = order.indexOf(prevKey);
          if (prevPos >= 0) {
            order.splice(prevPos + 1, 0, key);
            continue;
          }
        }
        order.push(key);
      }
    }
    const hidden: string[] = [];
    if (Array.isArray(raw.hidden)) {
      for (const key of raw.hidden) {
        if (typeof key === 'string' && validSet.has(key) && !hidden.includes(key)) {
          hidden.push(key);
        }
      }
    }
    const overflow: string[] = [];
    if (Array.isArray(raw.overflow)) {
      for (const key of raw.overflow) {
        if (typeof key === 'string' && validSet.has(key) && !overflow.includes(key)) {
          overflow.push(key);
        }
      }
    }
    const counts: Record<string, number> = {};
    if (raw.counts !== undefined && raw.counts !== null && typeof raw.counts === 'object') {
      const keys: string[] = Object.keys(raw.counts);
      for (const key of keys) {
        const val: number = Number(raw.counts[key]);
        if (validSet.has(key) && !isNaN(val) && val > 0) {
          counts[key] = Math.floor(val);
        }
      }
    }
    const useDefaultDividers: boolean = raw.useDefaultDividers === true;
    const cfg: EditorToolbarConfig = {
      order: order,
      hidden: hidden,
      overflow: overflow,
      counts: counts,
      useDefaultDividers: useDefaultDividers
    };
    return cfg;
  }

  /** 稳定按点击频次降序重排（频次相同保留原相对顺序）。 */
  public static sortOrderByFrequency(order: string[], counts: Record<string, number>): string[] {
    const indexed: Array<[string, number, number]> = [];
    for (let i = 0; i < order.length; i++) {
      const key: string = order[i];
      const count: number = counts[key] !== undefined ? counts[key] : 0;
      indexed.push([key, count, i]);
    }
    indexed.sort((a: [string, number, number], b: [string, number, number]): number => {
      if (b[1] !== a[1]) {
        return b[1] - a[1];
      }
      return a[2] - b[2];
    });
    const result: string[] = [];
    for (const entry of indexed) {
      result.push(entry[0]);
    }
    return result;
  }

  /** 清空内存缓存并通知订阅者重新加载（用于云端配置恢复后即时生效）。 */
  public static invalidateCache(): void {
    EditorToolbarPrefs.cachedConfig = null;
    EditorToolbarPrefs.notify();
  }

  /** 读取当前配置（优先内存缓存）。 */
  public static async load(context: common.Context | null): Promise<EditorToolbarConfig> {
    if (EditorToolbarPrefs.cachedConfig !== null) {
      return EditorToolbarPrefs.cloneConfig(EditorToolbarPrefs.cachedConfig);
    }
    if (context === null) {
      return EditorToolbarPrefs.createDefaultConfig();
    }
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, PREF_STORE);
      const raw: preferences.ValueType = await store.get(PREF_CONFIG_KEY, '');
      if (typeof raw === 'string' && raw.length > 0) {
        const parsed: Partial<EditorToolbarConfig> = JSON.parse(raw) as Partial<EditorToolbarConfig>;
        EditorToolbarPrefs.cachedConfig = EditorToolbarPrefs.normalizeConfig(parsed);
        return EditorToolbarPrefs.cloneConfig(EditorToolbarPrefs.cachedConfig);
      }
    } catch (_err) {
    }
    EditorToolbarPrefs.cachedConfig = EditorToolbarPrefs.createDefaultConfig();
    return EditorToolbarPrefs.cloneConfig(EditorToolbarPrefs.cachedConfig);
  }

  /** 保存配置并立即广播刷新。 */
  public static async save(context: common.Context | null, config: EditorToolbarConfig): Promise<void> {
    const normalized: EditorToolbarConfig = EditorToolbarPrefs.normalizeConfig(config);
    EditorToolbarPrefs.cachedConfig = normalized;
    EditorToolbarPrefs.notify();
    if (context === null) {
      return;
    }
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, PREF_STORE);
      await store.put(PREF_CONFIG_KEY, JSON.stringify(normalized));
      await store.flush();
    } catch (_err) {
    }
  }

  /** 恢复默认配置（保留历史点击统计可选，此处彻底重置）。 */
  public static async reset(context: common.Context | null): Promise<EditorToolbarConfig> {
    const def: EditorToolbarConfig = EditorToolbarPrefs.createDefaultConfig();
    await EditorToolbarPrefs.save(context, def);
    return EditorToolbarPrefs.cloneConfig(def);
  }

  /** 记录一次命令点击（仅更新内存计数并防抖落盘，绝不打乱当前按钮顺序）。 */
  public static recordUse(context: common.Context | null, key: string): void {
    if (!TOOLBAR_DEFAULT_ORDER.includes(key)) {
      return;
    }
    if (EditorToolbarPrefs.cachedConfig === null) {
      EditorToolbarPrefs.cachedConfig = EditorToolbarPrefs.createDefaultConfig();
    }
    const cfg: EditorToolbarConfig = EditorToolbarPrefs.cachedConfig;
    const prev: number = cfg.counts[key] !== undefined ? cfg.counts[key] : 0;
    cfg.counts[key] = prev + 1;
    if (context === null) {
      return;
    }
    if (EditorToolbarPrefs.flushTimer >= 0) {
      clearTimeout(EditorToolbarPrefs.flushTimer);
    }
    EditorToolbarPrefs.flushTimer = setTimeout((): void => {
      EditorToolbarPrefs.flushTimer = -1;
      const snap: EditorToolbarConfig | null = EditorToolbarPrefs.cachedConfig;
      if (snap === null) {
        return;
      }
      preferences.getPreferences(context, PREF_STORE).then((store: preferences.Preferences): Promise<void> => {
        return store.put(PREF_CONFIG_KEY, JSON.stringify(snap)).then((): Promise<void> => store.flush());
      }).catch((): void => {
      });
    }, 1200);
  }

  private static cloneConfig(src: EditorToolbarConfig): EditorToolbarConfig {
    const countsCopy: Record<string, number> = {};
    const keys: string[] = Object.keys(src.counts);
    for (const key of keys) {
      countsCopy[key] = src.counts[key];
    }
    const copy: EditorToolbarConfig = {
      order: src.order.slice(),
      hidden: src.hidden.slice(),
      overflow: src.overflow.slice(),
      counts: countsCopy,
      useDefaultDividers: src.useDefaultDividers
    };
    return copy;
  }
}
