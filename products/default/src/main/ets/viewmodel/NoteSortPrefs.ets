import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

/** 首页笔记列表排序偏好（出厂默认「最近修改↓」，支持时间/文件名双向切换并持久化）。 */
export class NoteSortPrefs {
  public static readonly DEFAULT_ORDER: number = 0;
  public static readonly MTIME_DESC: number = 1; // 时间新→旧（出厂默认）
  public static readonly NAME_ASC: number = 2;   // 文件名 A→Z
  public static readonly MTIME_ASC: number = 3;  // 时间旧→新
  public static readonly NAME_DESC: number = 4;  // 文件名 Z→A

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

  /** 返回当前选中芯片的紧凑方向指示符（未选中返回空串）。 */
  public static directionArrow(current: number, chipKind: number): string {
    if (chipKind === NoteSortPrefs.MTIME_DESC) {
      if (current === NoteSortPrefs.MTIME_DESC) {
        return '↓';
      }
      if (current === NoteSortPrefs.MTIME_ASC) {
        return '↑';
      }
      return '';
    }
    if (chipKind === NoteSortPrefs.NAME_ASC) {
      if (current === NoteSortPrefs.NAME_ASC) {
        return '↑';
      }
      if (current === NoteSortPrefs.NAME_DESC) {
        return '↓';
      }
      return '';
    }
    return '';
  }

  public static compareMtime(ma: number, mb: number, pathA: string, pathB: string, mode: number): number {
    if (ma !== mb) {
      return mode === NoteSortPrefs.MTIME_ASC ? ma - mb : mb - ma;
    }
    return pathA.localeCompare(pathB);
  }

  public static compareName(titleA: string, titleB: string, pathA: string, pathB: string, mode: number): number {
    const byTitle: number = mode === NoteSortPrefs.NAME_DESC
      ? titleB.localeCompare(titleA) : titleA.localeCompare(titleB);
    if (byTitle !== 0) {
      return byTitle;
    }
    return mode === NoteSortPrefs.NAME_DESC
      ? pathB.localeCompare(pathA) : pathA.localeCompare(pathB);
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
    } catch (_err) {
    }
  }
}
