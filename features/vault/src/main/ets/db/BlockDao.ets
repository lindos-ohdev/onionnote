import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { MdBlock, MdBlockType, MdInline, MdListItem, OutlineEntry } from '@ohos/domain';
import { DbHelper } from './DbHelper';

/** 桌面卡片/速览待办条目（源自 RDB 块索引）。 */
export class FormTaskItem {
  path: string = '';
  rawLine: string = '';
  text: string = '';
  done: boolean = false;
  mtime: number = 0;
}

/** 块级索引数据访问（大纲来源于此）。 */
export class BlockDao {
  /** 覆盖写入一篇笔记的块索引。 */
  public static async replaceForNote(context: common.Context, noteId: number,
    blocks: MdBlock[]): Promise<void> {
    const store = await DbHelper.getStore();
    const args: Array<relationalStore.ValueType> = [noteId];
    await store.executeSql('DELETE FROM block WHERE note_id = ?', args);
    let ordinal: number = 0;
    for (const block of blocks) {
      const insertArgs: Array<relationalStore.ValueType> = [
        noteId,
        ordinal,
        block.type,
        BlockDao.plainText(block),
        block.level,
        block.lang
      ];
      await store.executeSql(
        'INSERT INTO block (note_id, ordinal, type, block_text, level, lang) VALUES (?, ?, ?, ?, ?, ?)',
        insertArgs);
      ordinal++;
    }
  }

  /** 统计一篇笔记的块数量（用于判断是否已建立索引）。 */
  public static async countOfNote(context: common.Context, noteId: number): Promise<number> {
    const store = await DbHelper.getStore();
    const args: Array<relationalStore.ValueType> = [noteId];
    const result = await store.querySql('SELECT COUNT(*) FROM block WHERE note_id = ?', args);
    let count: number = 0;
    if (result.goToFirstRow()) {
      count = result.getLong(0);
    }
    result.close();
    return count;
  }

  /** 批量统计一个仓库下每篇笔记的块数量（noteId -> count），
   *  一次 GROUP BY 替代逐篇 COUNT，供全库索引比对使用。 */
  public static async countsForVault(context: common.Context,
    vaultId: number): Promise<Map<number, number>> {
    const store = await DbHelper.getStore();
    const args: Array<relationalStore.ValueType> = [vaultId];
    const result = await store.querySql(
      'SELECT b.note_id, COUNT(*) FROM block b JOIN note n ON n.id = b.note_id ' +
      'WHERE n.vault_id = ? GROUP BY b.note_id', args);
    const map: Map<number, number> = new Map<number, number>();
    if (result.goToFirstRow()) {
      do {
        map.set(result.getLong(0), result.getLong(1));
      } while (result.goToNextRow());
    }
    result.close();
    return map;
  }

  /** 查询笔记的大纲（标题块）。 */
  public static async outline(context: common.Context, noteId: number): Promise<OutlineEntry[]> {
    const store = await DbHelper.getStore();
    const args: Array<relationalStore.ValueType> = [noteId, MdBlockType.HEADING];
    const result = await store.querySql(
      'SELECT ordinal, level, block_text FROM block WHERE note_id = ? AND type = ? ORDER BY ordinal ASC',
      args);
    const entries: OutlineEntry[] = [];
    if (result.goToFirstRow()) {
      do {
        const entry: OutlineEntry = new OutlineEntry();
        entry.ordinal = result.getLong(0);
        entry.level = result.getLong(1);
        entry.text = result.getString(2);
        entries.push(entry);
      } while (result.goToNextRow());
    }
    result.close();
    return entries;
  }

  /**
   * 在块索引中批量检索包含指定标题文本的笔记及首个命中块文本，
   * 供「未链接提及」直接走 RDB 索引，避免逐篇读文件。
   */
  public static async findMentions(context: common.Context, vaultId: number,
    keyword: string, excludePath: string): Promise<Map<string, string>> {
    const map: Map<string, string> = new Map<string, string>();
    if (keyword.length === 0) {
      return map;
    }
    const store = await DbHelper.getStore();
    const escaped: string = keyword.replace(/\\/g, '\\\\').replace(/%/g, '\\%').replace(/_/g, '\\_');
    const args: Array<relationalStore.ValueType> = [vaultId, excludePath, `%${escaped}%`];
    const result = await store.querySql(
      'SELECT n.path, b.block_text FROM block b JOIN note n ON n.id = b.note_id ' +
      'WHERE n.vault_id = ? AND n.path != ? AND b.block_text LIKE ? ESCAPE \'\\\' ' +
      'ORDER BY n.path ASC, b.ordinal ASC', args);
    if (result.goToFirstRow()) {
      do {
        const notePath: string = result.getString(0);
        if (!map.has(notePath)) {
          map.set(notePath, result.getString(1));
        }
      } while (result.goToNextRow());
    }
    result.close();
    return map;
  }

  /**
   * 批量查询指定路径集合（如当月日记 YYYY-MM-DD.md）的列表块文本，
   * 供日历视图直接从 RDB 统计未完成任务数。
   */
  public static async listBlocksByPaths(context: common.Context, vaultId: number,
    paths: string[]): Promise<Map<string, string>> {
    const map: Map<string, string> = new Map<string, string>();
    if (paths.length === 0) {
      return map;
    }
    const store = await DbHelper.getStore();
    const placeholders: string = paths.map((): string => '?').join(',');
    const args: Array<relationalStore.ValueType> = [vaultId, MdBlockType.LIST];
    for (const p of paths) {
      args.push(p);
    }
    const result = await store.querySql(
      `SELECT n.path, b.block_text FROM block b JOIN note n ON n.id = b.note_id ` +
      `WHERE n.vault_id = ? AND b.type = ? AND n.path IN (${placeholders}) ` +
      `ORDER BY n.path ASC, b.ordinal ASC`, args);
    if (result.goToFirstRow()) {
      do {
        const notePath: string = result.getString(0);
        const text: string = result.getString(1);
        const prev: string | undefined = map.get(notePath);
        map.set(notePath, prev === undefined ? text : `${prev}\n${text}`);
      } while (result.goToNextRow());
    }
    result.close();
    return map;
  }

  /**
   * 直接从 RDB 块索引查询待办任务（按笔记 mtime 倒序），
   * 避免桌面卡片刷新时全仓 O(N) 磁盘扫盘。
   * includeCompleted=true 时同时返回已完成条目（未完成排在前）。
   */
  public static async findUncompletedTasks(context: common.Context, vaultId: number,
    limit: number = 5, includeCompleted: boolean = false, pathFilter: string = ''): Promise<FormTaskItem[]> {
    const items: FormTaskItem[] = [];
    if (vaultId <= 0 || limit <= 0) {
      return items;
    }
    const store = await DbHelper.getStore();
    const fetchLimit: number = Math.max(limit * 10, 120);
    const hasFilter: boolean = pathFilter.length > 0;
    const pathClause: string = hasFilter ? 'AND n.path LIKE ? ' : '';
    const args: Array<relationalStore.ValueType> = includeCompleted
      ? (hasFilter
        ? [vaultId, MdBlockType.LIST, '%[ ] %', '%[x] %', '%[X] %', `%${pathFilter}%`, fetchLimit]
        : [vaultId, MdBlockType.LIST, '%[ ] %', '%[x] %', '%[X] %', fetchLimit])
      : (hasFilter
        ? [vaultId, MdBlockType.LIST, '%[ ] %', `%${pathFilter}%`, fetchLimit]
        : [vaultId, MdBlockType.LIST, '%[ ] %', fetchLimit]);
    const sql: string = includeCompleted
      ? 'SELECT n.path, b.block_text, n.mtime FROM block b JOIN note n ON n.id = b.note_id ' +
        `WHERE n.vault_id = ? AND b.type = ? AND (b.block_text LIKE ? OR b.block_text LIKE ? OR b.block_text LIKE ?) ${pathClause}` +
        'ORDER BY n.mtime DESC, b.ordinal ASC LIMIT ?'
      : 'SELECT n.path, b.block_text, n.mtime FROM block b JOIN note n ON n.id = b.note_id ' +
        `WHERE n.vault_id = ? AND b.type = ? AND b.block_text LIKE ? ${pathClause}` +
        'ORDER BY n.mtime DESC, b.ordinal ASC LIMIT ?';
    const result = await store.querySql(sql, args);
    const taskPattern: RegExp = includeCompleted
      ? /^\s*(?:[-*+]|\d+[.)])\s+\[([ xX])\]\s/
      : /^\s*(?:[-*+]|\d+[.)])\s+\[ \]\s/;
    const pendingItems: FormTaskItem[] = [];
    const doneItems: FormTaskItem[] = [];
    try {
      if (result.goToFirstRow()) {
        do {
          const notePath: string = result.getString(0);
          const blockText: string = result.getString(1);
          const noteMtime: number = result.getLong(2);
          const lines: string[] = blockText.split('\n');
          for (const raw of lines) {
            const cleanLine: string = raw.endsWith('\r') ? raw.substring(0, raw.length - 1) : raw;
            const match: RegExpMatchArray | null = cleanLine.match(taskPattern);
            if (match === null) {
              continue;
            }
            const isDone: boolean = includeCompleted && (match[1] === 'x' || match[1] === 'X');
            const taskText: string = cleanLine.trim().replace(/^(?:[-*+]|\d+[.)])\s+\[[ xX]\]\s*/, '').trim();
            if (taskText.length === 0) {
              continue;
            }
            const entry: FormTaskItem = new FormTaskItem();
            entry.path = notePath;
            entry.rawLine = cleanLine;
            entry.text = taskText;
            entry.done = isDone;
            entry.mtime = noteMtime;
            if (isDone) {
              doneItems.push(entry);
            } else {
              pendingItems.push(entry);
            }
          }
        } while (result.goToNextRow());
      }
    } finally {
      result.close();
    }
    for (const entry of pendingItems) {
      items.push(entry);
      if (items.length >= limit) {
        return items;
      }
    }
    for (const entry of doneItems) {
      items.push(entry);
      if (items.length >= limit) {
        return items;
      }
    }
    return items;
  }

  /** 提取块内纯文本（含列表块的所有列表项源码行）。 */
  public static plainTextOfBlock(block: MdBlock): string {
    if (block.inlines.length === 0) {
      if (block.items.length > 0) {
        return BlockDao.itemsText(block.items);
      }
      return block.rawContent;
    }
    let text: string = '';
    for (const inline of block.inlines) {
      text += BlockDao.inlineText(inline);
    }
    return text;
  }

  private static itemsText(items: MdListItem[]): string {
    const lines: string[] = [];
    for (const item of items) {
      if (item.rawLine.length > 0) {
        lines.push(item.rawLine);
      }
      if (item.children.length > 0) {
        const childText: string = BlockDao.itemsText(item.children);
        if (childText.length > 0) {
          lines.push(childText);
        }
      }
    }
    return lines.join('\n');
  }

  private static plainText(block: MdBlock): string {
    return BlockDao.plainTextOfBlock(block);
  }

  private static inlineText(inline: MdInline): string {
    if (inline.children.length > 0) {
      let text: string = '';
      for (const child of inline.children) {
        text += BlockDao.inlineText(child);
      }
      return text;
    }
    return inline.text;
  }
}
