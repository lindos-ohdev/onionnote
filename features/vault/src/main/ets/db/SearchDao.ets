import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { SearchHit, SearchQuery, SearchTerm } from '@ohos/domain';
import { ParsedSearchText, SearchTextParser } from '@ohos/markdown';
import { DbHelper } from './DbHelper';
import { Tokenizer } from '../indexer/Tokenizer';

/**
 * 全文检索。
 * 优先使用 FTS5 虚表（MATCH）+ 块级精准校验（支持空格组合 AND / OR / -排除 / 引号短语 / path: / #标签），
 * 平台不支持 FTS5 或 FTS 未覆盖路径字段时退化为块级 LIKE 扫描。
 */
export class SearchDao {
  /** 片段补齐时按笔记主键分批查询的批大小。 */
  private static readonly SNIPPET_BATCH: number = 200;
  /** 片段 SQL 检索最多拼接的高亮词数量，防参数过多。 */
  private static readonly MAX_SNIPPET_TERMS: number = 8;

  /** 执行检索。 */
  public static async search(context: common.Context, vaultId: number,
    query: SearchQuery): Promise<SearchHit[]> {
    // 解析搜索框组合语法（空格 AND / OR / -排除 / 引号短语 / path: / #标签）。
    const parsed: ParsedSearchText = SearchTextParser.parse(query.text);
    query.text = parsed.keyword;
    query.termGroups = parsed.termGroups;
    query.termExcludes = parsed.termExcludes;
    query.pathFilters = parsed.pathFilters;
    query.pathExcludes = parsed.pathExcludes;
    query.tagGroups = parsed.tagGroups;
    query.tagExcludes = parsed.tagExcludes;

    const hasPositiveTerms: boolean = query.termGroups.length > 0;
    const hasAnyCondition: boolean = hasPositiveTerms ||
      query.termExcludes.length > 0 ||
      query.path.length > 0 ||
      query.pathFilters.length > 0 ||
      query.pathExcludes.length > 0 ||
      query.tag.length > 0 ||
      query.tagGroups.length > 0 ||
      query.tagExcludes.length > 0 ||
      query.propKey.length > 0 ||
      query.propValue.length > 0;
    if (!hasAnyCondition) {
      return [];
    }

    const highlightTerms: string[] = parsed.highlightTerms();
    const ftsExpr: string = Tokenizer.buildQueryFtsExpression(query.termGroups);
    let hits: SearchHit[] = [];

    // 平台支持 FTS5 且（无正向词 或 能产出有效 FTS 表达式）时优先走 FTS5 + 块级精准校验；
    // 若正向词仅命中 path（未写入 note_fts），FTS 返回 0 后由 searchByLike 兜底。
    if (DbHelper.isFtsReady() && (!hasPositiveTerms || ftsExpr.length > 0)) {
      try {
        hits = await SearchDao.searchByFts(vaultId, query, ftsExpr);
      } catch (error) {
        hits = [];
      }
      if (hits.length > 0 || !hasPositiveTerms) {
        await SearchDao.fillSnippets(hits, highlightTerms);
        await SearchDao.fillPropSnippets(hits, query);
        return hits;
      }
    }

    const fallback: SearchHit[] = await SearchDao.searchByLike(vaultId, query);
    await SearchDao.fillSnippets(fallback, highlightTerms);
    await SearchDao.fillPropSnippets(fallback, query);
    return fallback;
  }

  private static async searchByFts(vaultId: number, query: SearchQuery,
    expression: string): Promise<SearchHit[]> {
    const store = await DbHelper.getStore();
    const args: Array<relationalStore.ValueType> = [];
    let sql: string = 'SELECT n.id, n.path, n.title FROM note_fts f JOIN note n ON n.id = f.rowid ';
    if (expression.length > 0) {
      sql += 'WHERE note_fts MATCH ? ';
      args.push(expression);
    } else {
      sql += 'WHERE 1 = 1 ';
    }
    sql += 'AND n.vault_id = ? ';
    args.push(vaultId);
    sql = SearchDao.appendPathFilters(sql, args, query, 'n.path');
    sql = SearchDao.appendTermFilters(sql, args, query, 'n.title', 'n.path', 'n.id');
    sql = SearchDao.appendTagFilters(sql, args, query, 'n.id');
    sql = SearchDao.appendPropFilter(sql, args, query, 'n');
    // 有 FTS 匹配时按 BM25 相关度排序（标题权重 10 倍于正文词），同分按最近修改；否则按最近修改。
    sql += expression.length > 0 ? 'ORDER BY bm25(note_fts, 10.0, 1.0) ASC, n.mtime DESC LIMIT ?' :
      'ORDER BY n.mtime DESC LIMIT ?';
    args.push(query.limit);
    const result = await store.querySql(sql, args);
    const hits: SearchHit[] = [];
    if (result.goToFirstRow()) {
      do {
        const hit: SearchHit = new SearchHit();
        hit.noteId = result.getLong(0);
        hit.path = result.getString(1);
        hit.title = result.getString(2);
        hit.score = 1;
        hits.push(hit);
      } while (result.goToNextRow());
    }
    result.close();
    return hits;
  }

  private static async searchByLike(vaultId: number, query: SearchQuery): Promise<SearchHit[]> {
    const store = await DbHelper.getStore();
    const args: Array<relationalStore.ValueType> = [vaultId];
    let sql: string = 'SELECT id, path, title FROM note WHERE vault_id = ? ';
    sql = SearchDao.appendPathFilters(sql, args, query, 'path');
    sql = SearchDao.appendTermFilters(sql, args, query, 'title', 'path', 'id');
    sql = SearchDao.appendTagFilters(sql, args, query, 'id');
    sql = SearchDao.appendPropFilter(sql, args, query, '');
    sql += 'ORDER BY mtime DESC LIMIT ?';
    args.push(query.limit);
    const result = await store.querySql(sql, args);
    const hits: SearchHit[] = [];
    if (result.goToFirstRow()) {
      do {
        const hit: SearchHit = new SearchHit();
        hit.noteId = result.getLong(0);
        hit.path = result.getString(1);
        hit.title = result.getString(2);
        hit.score = 1;
        hits.push(hit);
      } while (result.goToNextRow());
    }
    result.close();
    return hits;
  }

  /** 拼接路径筛选与排除子句（query.path + pathFilters + pathExcludes）。 */
  private static appendPathFilters(sql: string, args: Array<relationalStore.ValueType>,
    query: SearchQuery, pathCol: string): string {
    let result: string = sql;
    if (query.path.length > 0) {
      result += `AND ${pathCol} LIKE ? ESCAPE '\\' `;
      args.push(`%${SearchDao.escapeLike(query.path)}%`);
    }
    for (const p of query.pathFilters) {
      result += `AND ${pathCol} LIKE ? ESCAPE '\\' `;
      args.push(`%${SearchDao.escapeLike(p)}%`);
    }
    for (const ex of query.pathExcludes) {
      result += `AND ${pathCol} NOT LIKE ? ESCAPE '\\' `;
      args.push(`%${SearchDao.escapeLike(ex)}%`);
    }
    return result;
  }

  /**
   * 拼接组合关键词精准校验子句（标题 / 路径 / 块正文任一命中）：
   * - termGroups：组内 OR、组间 AND；
   * - termExcludes：任意命中即排除（含标题、路径、所有正文块）。
   */
  private static appendTermFilters(sql: string, args: Array<relationalStore.ValueType>,
    query: SearchQuery, titleCol: string, pathCol: string, idCol: string): string {
    let result: string = sql;
    for (const group of query.termGroups) {
      if (group.length === 0) {
        continue;
      }
      const orSql: string[] = [];
      for (const term of group) {
        const cleaned: string = term.text.trim();
        if (cleaned.length === 0) {
          continue;
        }
        const pattern: string = `%${SearchDao.escapeLike(cleaned)}%`;
        orSql.push(`(${titleCol} LIKE ? ESCAPE '\\' OR ${pathCol} LIKE ? ESCAPE '\\' ` +
          `OR EXISTS (SELECT 1 FROM block b WHERE b.note_id = ${idCol} AND b.block_text LIKE ? ESCAPE '\\'))`);
        args.push(pattern);
        args.push(pattern);
        args.push(pattern);
      }
      if (orSql.length > 0) {
        result += `AND (${orSql.join(' OR ')}) `;
      }
    }
    for (const ex of query.termExcludes) {
      const cleaned: string = ex.text.trim();
      if (cleaned.length === 0) {
        continue;
      }
      const pattern: string = `%${SearchDao.escapeLike(cleaned)}%`;
      result += `AND NOT (${titleCol} LIKE ? ESCAPE '\\' OR ${pathCol} LIKE ? ESCAPE '\\' ` +
        `OR EXISTS (SELECT 1 FROM block b WHERE b.note_id = ${idCol} AND b.block_text LIKE ? ESCAPE '\\')) `;
      args.push(pattern);
      args.push(pattern);
      args.push(pattern);
    }
    return result;
  }

  /**
   * 拼接标签过滤子句（大小写不敏感，含子标签：搜 #项目 命中 #项目/进行中）。
   * query.tag 为单标签精确过滤；tagGroups 组内 OR、组间 AND；tagExcludes 全部排除。
   * noteIdExpr 为笔记主键表达式（如 n.id / id）。
   */
  private static appendTagFilters(sql: string, args: Array<relationalStore.ValueType>,
    query: SearchQuery, noteIdExpr: string): string {
    let result: string = sql;
    if (query.tag.length > 0) {
      const tag: string = query.tag.toLowerCase();
      result += `AND ${noteIdExpr} IN (SELECT note_id FROM tag ` +
        `WHERE tag = ? COLLATE NOCASE OR tag LIKE ? ESCAPE '\\') `;
      args.push(tag);
      args.push(`${SearchDao.escapeLike(`${tag}/`)}%`);
    }
    for (const group of query.tagGroups) {
      const conditions: string[] = [];
      for (const tag of group) {
        conditions.push('tag = ? COLLATE NOCASE');
        conditions.push(`tag LIKE ? ESCAPE '\\'`);
      }
      result += `AND ${noteIdExpr} IN (SELECT note_id FROM tag WHERE ${conditions.join(' OR ')}) `;
      for (const tag of group) {
        args.push(tag);
        args.push(`${SearchDao.escapeLike(`${tag}/`)}%`);
      }
    }
    for (const tag of query.tagExcludes) {
      result += `AND ${noteIdExpr} NOT IN (SELECT note_id FROM tag ` +
        `WHERE tag = ? COLLATE NOCASE OR tag LIKE ? ESCAPE '\\') `;
      args.push(tag);
      args.push(`${SearchDao.escapeLike(`${tag}/`)}%`);
    }
    return result;
  }

  /** 拼接属性（frontmatter）过滤子句，返回新的 SQL。noteAlias 为笔记表别名或空串。 */
  private static appendPropFilter(sql: string, args: Array<relationalStore.ValueType>,
    query: SearchQuery, noteAlias: string): string {
    let result: string = sql;
    if (query.propKey.length > 0 || query.propValue.length > 0) {
      const idColumn: string = noteAlias.length > 0 ? `${noteAlias}.id` : 'id';
      result += `AND ${idColumn} IN (SELECT note_id FROM prop ` +
        `WHERE prop_key LIKE ? ESCAPE '\\' AND prop_value LIKE ? ESCAPE '\\') `;
      args.push(`%${SearchDao.escapeLike(query.propKey)}%`);
      args.push(`%${SearchDao.escapeLike(query.propValue)}%`);
    }
    return result;
  }

  /** 用块索引补齐命中片段：同块多词命中优先，分散在不同段落时自动拼接多处上下文。 */
  private static async fillSnippets(hits: SearchHit[], highlightTerms: string[]): Promise<void> {
    if (highlightTerms.length === 0 || hits.length === 0) {
      return;
    }
    const terms: string[] = highlightTerms.slice(0, SearchDao.MAX_SNIPPET_TERMS);
    const lowerTerms: string[] = terms.map((t: string): string => t.toLowerCase());
    const store = await DbHelper.getStore();
    const byNote: Map<number, SearchHit> = new Map<number, SearchHit>();
    const blocksByNote: Map<number, string[]> = new Map<number, string[]>();
    for (const hit of hits) {
      byNote.set(hit.noteId, hit);
      blocksByNote.set(hit.noteId, []);
    }
    const likeParts: string[] = [];
    for (let i: number = 0; i < terms.length; i++) {
      likeParts.push("block_text LIKE ? ESCAPE '\\'");
    }
    const orClause: string = likeParts.join(' OR ');
    const ids: number[] = Array.from(byNote.keys());
    for (let start: number = 0; start < ids.length; start += SearchDao.SNIPPET_BATCH) {
      const batch: number[] = ids.slice(start, start + SearchDao.SNIPPET_BATCH);
      const marks: string = batch.map((): string => '?').join(',');
      const args: Array<relationalStore.ValueType> = [];
      for (const id of batch) {
        args.push(id);
      }
      for (const term of terms) {
        args.push(`%${SearchDao.escapeLike(term)}%`);
      }
      const result = await store.querySql(
        `SELECT note_id, block_text FROM block WHERE note_id IN (${marks}) ` +
        `AND (${orClause}) ORDER BY note_id, ordinal`, args);
      if (result.goToFirstRow()) {
        do {
          const noteId: number = result.getLong(0);
          const list: string[] | undefined = blocksByNote.get(noteId);
          if (list !== undefined && list.length < 30) {
            list.push(result.getString(1));
          }
        } while (result.goToNextRow());
      }
      result.close();
    }

    for (const hit of hits) {
      if (hit.snippet.length > 0) {
        continue;
      }
      const blocks: string[] | undefined = blocksByNote.get(hit.noteId);
      if (blocks === undefined || blocks.length === 0) {
        continue;
      }
      hit.snippet = SearchDao.pickBestSnippet(blocks, lowerTerms);
    }
  }

  /**
   * 为单篇笔记挑选最能体现多词命中的摘要：
   * 1. 若存在同一块内命中多个词的段落，优先选覆盖词数最多且最早出现的块；
   * 2. 若命中词分散在不同段落，取前 2 个不同词的最早命中块裁剪窗口并以 ` ··· ` 拼接。
   */
  private static pickBestSnippet(blocks: string[], lowerTerms: string[]): string {
    let bestBlock: string = blocks[0];
    let bestCover: number = 0;
    let bestFirstTerm: string = lowerTerms[0];
    const firstBlockForTerm: Map<string, string> = new Map<string, string>();

    for (const blockText of blocks) {
      const lowerBlock: string = blockText.toLowerCase();
      let cover: number = 0;
      let firstTermInBlock: string = '';
      for (const term of lowerTerms) {
        if (lowerBlock.includes(term)) {
          cover++;
          if (firstTermInBlock.length === 0) {
            firstTermInBlock = term;
          }
          if (!firstBlockForTerm.has(term)) {
            firstBlockForTerm.set(term, blockText);
          }
        }
      }
      if (cover > bestCover) {
        bestCover = cover;
        bestBlock = blockText;
        if (firstTermInBlock.length > 0) {
          bestFirstTerm = firstTermInBlock;
        }
      }
    }

    if (bestCover >= 2 || firstBlockForTerm.size <= 1) {
      return SearchDao.extractWindow(bestBlock, bestFirstTerm, 96);
    }

    const parts: string[] = [];
    for (const term of lowerTerms) {
      const blk: string | undefined = firstBlockForTerm.get(term);
      if (blk === undefined) {
        continue;
      }
      parts.push(SearchDao.extractWindow(blk, term, 48));
      if (parts.length >= 2) {
        break;
      }
    }
    return parts.join(' ··· ');
  }

  /** 围绕首个命中词裁剪上下文窗口，过长文本避免前置省略把命中词裁出 2 行预览之外。 */
  private static extractWindow(text: string, lowerTerm: string, maxLen: number): string {
    const clean: string = text.replace(/\s+/g, ' ').trim();
    if (clean.length <= maxLen) {
      return clean;
    }
    const idx: number = clean.toLowerCase().indexOf(lowerTerm);
    if (idx < 0) {
      return `${clean.substring(0, maxLen)}…`;
    }
    const half: number = Math.floor((maxLen - lowerTerm.length) / 2);
    let start: number = Math.max(0, idx - half);
    let end: number = Math.min(clean.length, start + maxLen);
    if (end - start < maxLen && start > 0) {
      start = Math.max(0, end - maxLen);
    }
    const prefix: string = start > 0 ? '…' : '';
    const suffix: string = end < clean.length ? '…' : '';
    return `${prefix}${clean.substring(start, end)}${suffix}`;
  }

  /** 转义 LIKE 通配符，使用户输入的 % _ \ 按字面匹配。 */
  public static escapeLike(text: string): string {
    return text.replace(/\\/g, '\\\\').replace(/%/g, '\\%').replace(/_/g, '\\_');
  }

  /** 属性过滤时，用命中的属性行补齐片段。 */
  private static async fillPropSnippets(hits: SearchHit[], query: SearchQuery): Promise<void> {
    if (query.propKey.length === 0 && query.propValue.length === 0) {
      return;
    }
    const store = await DbHelper.getStore();
    for (const hit of hits) {
      if (hit.snippet.length > 0) {
        continue;
      }
      const args: Array<relationalStore.ValueType> =
        [hit.noteId, `%${SearchDao.escapeLike(query.propKey)}%`, `%${SearchDao.escapeLike(query.propValue)}%`];
      const result = await store.querySql(
        'SELECT prop_key, prop_value FROM prop WHERE note_id = ? ' +
        'AND prop_key LIKE ? ESCAPE \'\\\' AND prop_value LIKE ? ESCAPE \'\\\' LIMIT 1', args);
      if (result.goToFirstRow()) {
        hit.snippet = `${result.getString(0)}: ${result.getString(1)}`;
      }
      result.close();
    }
  }
}
