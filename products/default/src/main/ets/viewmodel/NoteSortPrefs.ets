import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { intl } from '@kit.LocalizationKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '@ohos/common';

const LOG: Logger = new Logger('NoteSortPrefs');
let cachedCollator: intl.Collator | null | undefined = undefined;

function compareLocalized(a: string, b: string): number {
  if (a === b) {
    return 0;
  }
  if (cachedCollator === undefined) {
    try {
      const probe: intl.Collator = new intl.Collator();
      const check: number = probe.compare('a', 'b');
      cachedCollator = (typeof check === 'number' && check < 0) ? probe : null;
    } catch (_e) {
      cachedCollator = null;
    }
  }
  if (cachedCollator !== null) {
    const res: number = cachedCollator.compare(a, b);
    if (typeof res === 'number' && !Number.isNaN(res)) {
      return res;
    }
  }
  return a < b ? -1 : 1;
}

/** 首页笔记列表排序偏好（出厂默认「最近修改↓」，支持时间/文件名双向切换并持久化）。 */
export class NoteSortPrefs {
  public static readonly DEFAULT_ORDER: number = 0;
  public static readonly MTIME_DESC: number = 1; // 时间新→旧（出厂默认）
  public static readonly NAME_ASC: number = 2;   // 文件名 A→Z
  public static readonly MTIME_ASC: number = 3;  // 时间旧→新
  public static readonly NAME_DESC: number = 4;  // 文件名 Z→A

  /** 排序方向指示：0 未选中 / 1 降序 / 2 升序（字形见 sort_dir_desc|sort_dir_asc 资源）。 */
  public static readonly DIR_NONE: number = 0;
  public static readonly DIR_DESC: number = 1;
  public static readonly DIR_ASC: number = 2;

  private static readonly STORE: string = 'onionnote_preferences';
  private static readonly KEY: string = 'files_sort_mode';
  private static writeGeneration: number = 0;

  /** 将任意持久化值或输入规范化为合法排序档位；非法值回退为「最近修改↓」。 */
  public static normalize(raw: number | string | boolean | undefined | null): number {
    if (typeof raw === 'number' && !Number.isNaN(raw)) {
      if (raw === NoteSortPrefs.DEFAULT_ORDER ||
        raw === NoteSortPrefs.MTIME_DESC ||
        raw === NoteSortPrefs.NAME_ASC ||
        raw === NoteSortPrefs.MTIME_ASC ||
        raw === NoteSortPrefs.NAME_DESC) {
        return raw;
      }
    }
    return NoteSortPrefs.MTIME_DESC;
  }

  public static isMtimeMode(mode: number): boolean {
    return mode === NoteSortPrefs.MTIME_DESC || mode === NoteSortPrefs.MTIME_ASC;
  }

  public static isNameMode(mode: number): boolean {
    return mode === NoteSortPrefs.NAME_ASC || mode === NoteSortPrefs.NAME_DESC;
  }

  public static isChipSelected(current: number, chipKind: number): boolean {
    if (chipKind === NoteSortPrefs.MTIME_DESC) {
      return NoteSortPrefs.isMtimeMode(current);
    }
    if (chipKind === NoteSortPrefs.NAME_ASC) {
      return NoteSortPrefs.isNameMode(current);
    }
    return current === NoteSortPrefs.DEFAULT_ORDER;
  }

  /** 计算点击某排序芯片后的目标档位：已选中时间/文件名时原地翻转升降序。 */
  public static nextMode(current: number, clickedKind: number): number {
    if (clickedKind === NoteSortPrefs.DEFAULT_ORDER) {
      return NoteSortPrefs.DEFAULT_ORDER;
    }
    if (clickedKind === NoteSortPrefs.MTIME_DESC) {
      return current === NoteSortPrefs.MTIME_DESC ? NoteSortPrefs.MTIME_ASC : NoteSortPrefs.MTIME_DESC;
    }
    if (clickedKind === NoteSortPrefs.NAME_ASC) {
      return current === NoteSortPrefs.NAME_ASC ? NoteSortPrefs.NAME_DESC : NoteSortPrefs.NAME_ASC;
    }
    return NoteSortPrefs.MTIME_DESC;
  }

  /**
   * 当前选中芯片的排序方向指示（0 未选中 / 1 降序 / 2 升序）。
   * 只返回语义，具体字形由资源 `sort_dir_desc|sort_dir_asc` 提供（用户可见文案不硬编码在代码里）。
   */
  public static directionIndicator(current: number, chipKind: number): number {
    if (chipKind === NoteSortPrefs.MTIME_DESC) {
      if (current === NoteSortPrefs.MTIME_DESC) {
        return NoteSortPrefs.DIR_DESC;
      }
      if (current === NoteSortPrefs.MTIME_ASC) {
        return NoteSortPrefs.DIR_ASC;
      }
      return NoteSortPrefs.DIR_NONE;
    }
    if (chipKind === NoteSortPrefs.NAME_ASC) {
      if (current === NoteSortPrefs.NAME_ASC) {
        return NoteSortPrefs.DIR_ASC;
      }
      if (current === NoteSortPrefs.NAME_DESC) {
        return NoteSortPrefs.DIR_DESC;
      }
      return NoteSortPrefs.DIR_NONE;
    }
    return NoteSortPrefs.DIR_NONE;
  }

  public static compareMtime(ma: number, mb: number, pathA: string, pathB: string, mode: number): number {
    if (ma !== mb) {
      return mode === NoteSortPrefs.MTIME_ASC ? ma - mb : mb - ma;
    }
    return compareLocalized(pathA, pathB);
  }

  public static compareName(titleA: string, titleB: string, pathA: string, pathB: string, mode: number): number {
    const byTitle: number = mode === NoteSortPrefs.NAME_DESC
      ? compareLocalized(titleB, titleA) : compareLocalized(titleA, titleB);
    if (byTitle !== 0) {
      return byTitle;
    }
    return mode === NoteSortPrefs.NAME_DESC
      ? compareLocalized(pathB, pathA) : compareLocalized(pathA, pathB);
  }

  /** 判断当前 load 返回值是否未被更新的 user save 覆盖（测试可验证代际逻辑）。 */
  public static shouldApplyLoaded(startGeneration: number): boolean {
    return startGeneration === NoteSortPrefs.writeGeneration;
  }

  public static currentGeneration(): number {
    return NoteSortPrefs.writeGeneration;
  }

  public static markUserWrite(): number {
    NoteSortPrefs.writeGeneration++;
    return NoteSortPrefs.writeGeneration;
  }

  public static async load(context: common.Context): Promise<number> {
    const startGen: number = NoteSortPrefs.writeGeneration;
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, NoteSortPrefs.STORE);
      const raw: preferences.ValueType = await store.get(NoteSortPrefs.KEY, NoteSortPrefs.MTIME_DESC);
      if (!NoteSortPrefs.shouldApplyLoaded(startGen)) {
        return -1;
      }
      if (typeof raw === 'number' || typeof raw === 'string' || typeof raw === 'boolean') {
        return NoteSortPrefs.normalize(raw);
      }
      return NoteSortPrefs.MTIME_DESC;
    } catch (_err) {
      return NoteSortPrefs.shouldApplyLoaded(startGen) ? NoteSortPrefs.MTIME_DESC : -1;
    }
  }

  public static saveFromContext(context: common.Context | undefined, mode: number): void {
    if (context !== undefined) {
      NoteSortPrefs.save(context, mode);
    }
  }

  public static async save(context: common.Context, mode: number): Promise<void> {
    NoteSortPrefs.markUserWrite();
    const normalized: number = NoteSortPrefs.normalize(mode);
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, NoteSortPrefs.STORE);
      await store.put(NoteSortPrefs.KEY, normalized);
      await store.flush();
    } catch (error) {
      // 本次会话内存态已生效；落盘失败只影响下次启动的初始排序，需留痕而不是静默吞掉。
      const err: BusinessError = error as BusinessError;
      LOG.warn(`persist sort mode failed, code=${err.code}, mode=${normalized}`);
    }
  }
}
