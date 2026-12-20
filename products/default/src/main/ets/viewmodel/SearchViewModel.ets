import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { NoteRow, SearchHit, SearchQuery, TagRef } from '@ohos/domain';
import { Logger } from '@ohos/common';
import { HighlightSegment, SearchTextParser } from '@ohos/markdown';
import { FuzzyMatcher, NoteDao, SearchDao, TagDao } from '@ohos/vault';

const LOG: Logger = new Logger('OnionNoteSearchVM');

/**
 * 搜索与导航视图模型：全文搜索、快速切换器。
 * 搜索模式：0 全文 / 1 标签 / 2 属性（frontmatter）。
 */
export class TagSortMode {
  static readonly COUNT_DESC: number = 0;
  static readonly NAME_ASC: number = 1;
}

/** 搜索结果高亮行（由 SearchViewModel 单源派生，供首页列表渲染）。 */
export class SearchResultRow {
  keyId: string;
  path: string;
  titleSegments: HighlightSegment[];
  bodySegments: HighlightSegment[];

  constructor(keyId: string, path: string, titleSegments: HighlightSegment[],
    bodySegments: HighlightSegment[]) {
    this.keyId = keyId;
    this.path = path;
    this.titleSegments = titleSegments;
    this.bodySegments = bodySegments;
  }
}

/** 解析当前搜索输入对应的多关键词高亮列表（全文走组合语法提取，属性按键值拆词）。 */
export function extractSearchHighlightTerms(keyword: string, searchMode: number): string[] {
  const trimmed: string = keyword.trim();
  if (trimmed.length === 0) {
    return [];
  }
  if (searchMode === 2) {
    const colon: number = trimmed.indexOf(':');
    if (colon >= 0) {
      const terms: string[] = [];
      const k: string = trimmed.substring(0, colon).trim();
      const v: string = trimmed.substring(colon + 1).trim();
      if (k.length > 0) {
        terms.push(k);
      }
      if (v.length > 0) {
        terms.push(v);
      }
      return terms;
    }
    return [trimmed];
  }
  if (searchMode === 1) {
    return [];
  }
  return SearchTextParser.parse(trimmed).highlightTerms();
}

@ObservedV2
export class SearchViewModel {
  @Trace keyword: string = '';
  @Trace hits: SearchHit[] = [];
  @Trace rows: SearchResultRow[] = [];
  @Trace busy: boolean = false;
  @Trace searchMode: number = 0;
  @Trace tagChips: TagRef[] = [];
  /** 标签排序方式：0 按数量从多到少（默认）/ 1 按名称 A→Z。 */
  @Trace tagSortMode: number = TagSortMode.COUNT_DESC;
  @Trace activeTag: string = '';
  @Trace quickKeyword: string = '';
  @Trace quickItems: NoteRow[] = [];

  private context: common.Context | null = null;
  private notes: NoteRow[] = [];
  private searchSeq: number = 0;

  public setContext(context: common.Context): void {
    this.context = context;
  }

  /** 重置搜索状态并作废在途请求（切仓或清空时调用）。 */
  public reset(): void {
    this.searchSeq++;
    this.keyword = '';
    this.activeTag = '';
    this.hits = [];
    this.rows = [];
    this.tagChips = [];
    this.busy = false;
  }

  /** 更新命中结果并同步派生高亮行。 */
  private setHits(hits: SearchHit[]): void {
    this.hits = hits;
    const rows: SearchResultRow[] = [];
    const terms: string[] = extractSearchHighlightTerms(this.keyword, this.searchMode);
    for (const hit of hits) {
      const titleSegments: HighlightSegment[] = SearchTextParser.splitHighlightSegments(hit.title, terms);
      const rawBody: string = hit.snippet.trim().length > 0 ? hit.snippet : hit.path;
      const snippet: string = rawBody.replace(/\n/g, ' ');
      const bodySegments: HighlightSegment[] = SearchTextParser.splitHighlightSegments(snippet, terms);
      rows.push(new SearchResultRow(`${hit.noteId}-${rows.length}`, hit.path,
        titleSegments, bodySegments));
    }
    this.rows = rows;
  }

  /** 切换搜索模式并重置结果。 */
  public async setMode(vaultId: number, mode: number): Promise<void> {
    this.searchMode = mode;
    this.keyword = '';
    this.activeTag = '';
    this.setHits([]);
    this.tagChips = [];
    await this.search(vaultId, '');
  }

  /** 执行搜索（按当前模式分发）。 */
  public async search(vaultId: number, keyword: string): Promise<void> {
    const seq: number = ++this.searchSeq;
    this.keyword = keyword;
    const context: common.Context | null = this.context;
    if (context === null) {
      return;
    }
    this.busy = true;
    try {
      if (this.searchMode === 1) {
        await this.searchTags(context, vaultId, keyword, seq);
        return;
      }
      if (this.searchMode === 2) {
        await this.searchProps(vaultId, keyword, seq);
        return;
      }
      const query: SearchQuery = new SearchQuery();
      query.text = keyword;
      const hits: SearchHit[] = await SearchDao.search(context, vaultId, query);
      if (seq !== this.searchSeq) {
        return;
      }
      this.setHits(hits);
    } catch (error) {
      const err = error as BusinessError;
      LOG.error(`search failed, code=${err.code}, message=${err.message}`);
    } finally {
      if (seq === this.searchSeq) {
        this.busy = false;
      }
    }
  }

  /** 标签模式：刷新标签候选；已选中标签时展示该标签的笔记。 */
  private async searchTags(context: common.Context, vaultId: number, keyword: string,
    seq: number): Promise<void> {
    const all: TagRef[] = await TagDao.listAll(context, vaultId);
    if (seq !== this.searchSeq) {
      return;
    }
    const filter: string = keyword.trim().toLowerCase();
    const filtered: TagRef[] = [];
    for (const ref of all) {
      if (filter.length === 0 || ref.tag.toLowerCase().includes(filter)) {
        filtered.push(ref);
      }
    }
    this.tagChips = SearchViewModel.sortTags(filtered, this.tagSortMode);
    if (this.activeTag.length === 0) {
      this.setHits([]);
      return;
    }
    const query: SearchQuery = new SearchQuery();
    query.tag = this.activeTag;
    const hits: SearchHit[] = await SearchDao.search(context, vaultId, query);
    if (seq !== this.searchSeq) {
      return;
    }
    this.setHits(hits);
  }

  /** 属性模式：输入「属性名:属性值」（任一段可空）检索笔记。 */
  private async searchProps(vaultId: number, keyword: string, seq: number): Promise<void> {
    const context: common.Context | null = this.context;
    if (context === null) {
      return;
    }
    const input: string = keyword.trim();
    const query: SearchQuery = new SearchQuery();
    const separator: number = input.indexOf(':');
    if (separator >= 0) {
      query.propKey = input.substring(0, separator).trim();
      query.propValue = input.substring(separator + 1).trim();
    } else {
      query.propValue = input;
    }
    if (query.propKey.length === 0 && query.propValue.length === 0) {
      this.setHits([]);
      return;
    }
    const hits: SearchHit[] = await SearchDao.search(context, vaultId, query);
    if (seq !== this.searchSeq) {
      return;
    }
    this.setHits(hits);
  }

  /** 切换标签排序方式（数量从多到少 / 按名称）并立即重排已加载标签。 */
  public setTagSortMode(mode: number): void {
    const normalized: number = mode === TagSortMode.NAME_ASC ?
      TagSortMode.NAME_ASC : TagSortMode.COUNT_DESC;
    if (this.tagSortMode === normalized) {
      return;
    }
    this.tagSortMode = normalized;
    this.tagChips = SearchViewModel.sortTags(this.tagChips, normalized);
  }

  /** 对标签集合排序：0 按引用数降序（同数按名称升序），1 按名称升序。 */
  public static sortTags(items: TagRef[], mode: number): TagRef[] {
    const sorted: TagRef[] = items.slice();
    sorted.sort((left: TagRef, right: TagRef): number => {
      if (mode === TagSortMode.COUNT_DESC && left.count !== right.count) {
        return right.count - left.count;
      }
      return left.tag.localeCompare(right.tag);
    });
    return sorted;
  }

  /** 选中或取消选中一个标签，展示使用该标签的笔记（统一小写，#Tag/#tag 同一标签）。 */
  public async selectTag(vaultId: number, tag: string): Promise<void> {
    const normalized: string = tag.toLowerCase();
    this.activeTag = this.activeTag === normalized ? '' : normalized;
    await this.search(vaultId, this.keyword);
  }

  /** 载入仓库全部笔记，供快速切换器使用。 */
  public async loadNotes(vaultId: number): Promise<void> {
    const context: common.Context | null = this.context;
    if (context === null) {
      return;
    }
    this.notes = await NoteDao.listByVault(context, vaultId);
    this.applyQuickFilter();
  }

  /** 更新快速切换器关键字。 */
  public updateQuickKeyword(keyword: string): void {
    this.quickKeyword = keyword;
    this.applyQuickFilter();
  }

  private applyQuickFilter(): void {
    const keyword: string = this.quickKeyword.trim();
    if (keyword.length === 0) {
      this.quickItems = this.notes.slice(0, 20);
      return;
    }
    const scored: ScoredNote[] = [];
    for (const note of this.notes) {
      const score: number = Math.max(
        FuzzyMatcher.score(keyword, note.title),
        FuzzyMatcher.score(keyword, note.path) - 50);
      if (score >= 0) {
        const item: ScoredNote = new ScoredNote();
        item.note = note;
        item.score = score;
        scored.push(item);
      }
    }
    scored.sort((left: ScoredNote, right: ScoredNote): number => right.score - left.score);
    const result: NoteRow[] = [];
    for (const item of scored) {
      result.push(item.note);
      if (result.length >= 20) {
        break;
      }
    }
    this.quickItems = result;
  }
}

/** 模糊匹配打分项。 */
export class ScoredNote {
  note: NoteRow = new NoteRow();
  score: number = 0;
}
