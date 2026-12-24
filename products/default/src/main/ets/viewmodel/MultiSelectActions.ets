import { RecentNoteItem } from './VaultViewModel';
import { SearchResultRow } from './SearchViewModel';

/**
 * 多选「全选」所需的路径收集纯函数：搜索结果行与笔记列表项都只取 path，
 * 抽到此处让 DesignIndex 不再承载 map 循环（god-file 棘轮）。
 * 全选/取消全选的集合运算统一由 SelectionUtil.selectAll 提供，此处不再二次包装。
 */
export class MultiSelectActions {
  /** 搜索结果全部可勾选路径。 */
  public static searchPaths(rows: SearchResultRow[]): string[] {
    return rows.map((row: SearchResultRow): string => row.path);
  }

  /** 笔记列表全部可勾选路径。 */
  public static listPaths(notes: RecentNoteItem[]): string[] {
    return notes.map((note: RecentNoteItem): string => note.path);
  }
}
