/**
 * 多选状态纯函数工具：搜索结果页与笔记列表共用，
 * 避免同一份"切换勾选/批量回收站"逻辑在 DesignIndex 里重复两份。
 */
export class SelectionUtil {
  /** 切换某个路径的勾选状态，返回新数组（保证引用变化触发刷新）。 */
  public static toggle(list: string[], path: string): string[] {
    const next: string[] = [];
    let existed: boolean = false;
    for (const item of list) {
      if (item === path) {
        existed = true;
      } else {
        next.push(item);
      }
    }
    if (!existed) {
      next.push(path);
    }
    return next;
  }

  /** 全选/取消全选：全部候选均已勾选则清空，否则选中全部候选。 */
  public static selectAll(all: string[], selected: string[]): string[] {
    let allSelected: boolean = all.length > 0;
    for (const path of all) {
      if (!selected.includes(path)) {
        allSelected = false;
        break;
      }
    }
    if (allSelected) {
      return [];
    }
    return all.slice();
  }

  /** 逐条执行回收站操作。 */
  public static async trashAll(paths: string[],
    trash: (path: string) => Promise<void>): Promise<void> {
    for (const path of paths) {
      await trash(path);
    }
  }
}
