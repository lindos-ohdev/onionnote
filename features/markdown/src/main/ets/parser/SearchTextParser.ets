/**
 * 搜索框组合查询解析（Obsidian / Google 风格）：
 * - 默认空白分隔：AND 组合（`A B` 同时命中 A 与 B）；
 * - `A OR B`：任一命中即可；`A B OR C` → `A AND (B OR C)`；
 * - `-词` / `-"短语"`：排除含该词或短语的笔记；
 * - `"精确短语"` / `“精确短语”`：引号内视为整体短语（保留内部空格）；
 * - `path:目录` / `-path:目录`：按路径包含/排除；
 * - `tag:#工作` / `#工作` / `-tag:#已完成` / `-#已完成`：标签过滤（支持 `OR`/`AND`）。
 */
import { SearchTerm } from '@ohos/domain';
import { TagRules } from './TagRules';

/** 多词高亮切分片段。 */
export class HighlightSegment {
  text: string = '';
  hit: boolean = false;

  constructor(text: string = '', hit: boolean = false) {
    this.text = text;
    this.hit = hit;
  }
}

export class SearchTextParser {
  private static readonly OP_AND: number = 0;
  private static readonly OP_OR: number = 1;
  private static readonly LAST_NONE: number = 0;
  private static readonly LAST_TERM: number = 1;
  private static readonly LAST_TAG: number = 2;

  public static parse(input: string): ParsedSearchText {
    const result: ParsedSearchText = new ParsedSearchText();
    const rawTokens: RawSearchToken[] = SearchTextParser.tokenizeInput(input);
    const keywordParts: string[] = [];
    let lastOperator: number = SearchTextParser.OP_AND;
    let lastKind: number = SearchTextParser.LAST_NONE;

    for (const raw of rawTokens) {
      const token: string = raw.text;
      if (token.length === 0) {
        continue;
      }
      if (!raw.quoted) {
        const upper: string = token.toUpperCase();
        if (upper === 'AND') {
          lastOperator = SearchTextParser.OP_AND;
          continue;
        }
        if (upper === 'OR') {
          if (lastKind !== SearchTextParser.LAST_NONE) {
            lastOperator = SearchTextParser.OP_OR;
          }
          continue;
        }
        if (token === '-') {
          continue;
        }
        const tagClause: TagClause | null = SearchTextParser.parseTagClause(token);
        if (tagClause !== null) {
          if (tagClause.exclude) {
            result.tagExcludes.push(tagClause.tag);
            lastKind = SearchTextParser.LAST_NONE;
          } else if (lastOperator === SearchTextParser.OP_OR &&
            lastKind === SearchTextParser.LAST_TAG && result.tagGroups.length > 0) {
            result.tagGroups[result.tagGroups.length - 1].push(tagClause.tag);
            lastKind = SearchTextParser.LAST_TAG;
          } else {
            result.tagGroups.push([tagClause.tag]);
            lastKind = SearchTextParser.LAST_TAG;
          }
          lastOperator = SearchTextParser.OP_AND;
          continue;
        }
        const pathClause: PathClause | null = SearchTextParser.parsePathClause(token);
        if (pathClause !== null) {
          if (pathClause.exclude) {
            result.pathExcludes.push(pathClause.path);
          } else {
            result.pathFilters.push(pathClause.path);
          }
          lastKind = SearchTextParser.LAST_NONE;
          lastOperator = SearchTextParser.OP_AND;
          continue;
        }
      }

      if (raw.exclude) {
        result.termExcludes.push(new SearchTerm(token, raw.quoted));
        lastKind = SearchTextParser.LAST_NONE;
        lastOperator = SearchTextParser.OP_AND;
        continue;
      }

      let termText: string = token;
      let exact: boolean = raw.quoted;
      if (!raw.quoted && token.startsWith('-') && token.length > 1) {
        termText = token.substring(1);
        result.termExcludes.push(new SearchTerm(termText, false));
        lastKind = SearchTextParser.LAST_NONE;
        lastOperator = SearchTextParser.OP_AND;
        continue;
      }

      const term: SearchTerm = new SearchTerm(termText, exact);
      keywordParts.push(termText);
      if (lastOperator === SearchTextParser.OP_OR &&
        lastKind === SearchTextParser.LAST_TERM && result.termGroups.length > 0) {
        result.termGroups[result.termGroups.length - 1].push(term);
      } else {
        result.termGroups.push([term]);
      }
      lastKind = SearchTextParser.LAST_TERM;
      lastOperator = SearchTextParser.OP_AND;
    }

    result.keyword = keywordParts.join(' ');
    return result;
  }

  /**
   * 按多关键词把文本切分为普通/高亮交替片段（大小写不敏感、贪心最长匹配）。
   * 无匹配或关键词为空时返回单段非高亮文本。
   */
  public static splitHighlightSegments(source: string, terms: string[]): HighlightSegment[] {
    if (source.length === 0 || terms.length === 0) {
      return [new HighlightSegment(source, false)];
    }
    const normalizedTerms: string[] = SearchTextParser.uniqueLowerTermsDesc(terms);
    if (normalizedTerms.length === 0) {
      return [new HighlightSegment(source, false)];
    }
    const lowerSource: string = source.toLowerCase();
    const segments: HighlightSegment[] = [];
    let cursor: number = 0;

    while (cursor < source.length) {
      let bestStart: number = -1;
      let bestLen: number = 0;
      for (const kw of normalizedTerms) {
        const idx: number = lowerSource.indexOf(kw, cursor);
        if (idx < 0) {
          continue;
        }
        if (bestStart < 0 || idx < bestStart || (idx === bestStart && kw.length > bestLen)) {
          bestStart = idx;
          bestLen = kw.length;
        }
      }
      if (bestStart < 0 || bestLen <= 0) {
        segments.push(new HighlightSegment(source.substring(cursor), false));
        break;
      }
      if (bestStart > cursor) {
        segments.push(new HighlightSegment(source.substring(cursor, bestStart), false));
      }
      segments.push(new HighlightSegment(source.substring(bestStart, bestStart + bestLen), true));
      cursor = bestStart + bestLen;
    }

    if (segments.length === 0) {
      return [new HighlightSegment(source, false)];
    }
    return segments;
  }

  /** 去重并按长度降序排列高亮关键词（小写），保证前缀重叠时优先命中更长词。 */
  private static uniqueLowerTermsDesc(terms: string[]): string[] {
    const seen: Set<string> = new Set<string>();
    const list: string[] = [];
    for (const raw of terms) {
      const cleaned: string = raw.trim().toLowerCase();
      if (cleaned.length === 0 || seen.has(cleaned)) {
        continue;
      }
      seen.add(cleaned);
      list.push(cleaned);
    }
    list.sort((a: string, b: string): number => b.length - a.length);
    return list;
  }

  /** 状态机词法切分：支持引号短语、"..." / “...”、`-"..."`、`path:"..."` 与未闭合尾引号兜底。 */
  private static tokenizeInput(input: string): RawSearchToken[] {
    const tokens: RawSearchToken[] = [];
    let i: number = 0;
    const len: number = input.length;

    while (i < len) {
      while (i < len && SearchTextParser.isWhitespace(input.charAt(i))) {
        i++;
      }
      if (i >= len) {
        break;
      }

      const ch: string = input.charAt(i);
      if (SearchTextParser.isQuoteChar(ch)) {
        const closeQuote: string = SearchTextParser.matchingCloseQuote(ch);
        i++;
        const start: number = i;
        while (i < len && !SearchTextParser.isClosingQuote(input.charAt(i), closeQuote)) {
          i++;
        }
        const phrase: string = input.substring(start, i).trim();
        if (i < len) {
          i++;
        }
        if (phrase.length > 0) {
          tokens.push(new RawSearchToken(phrase, true, false));
        }
        continue;
      }

      if (ch === '-' && i + 1 < len && SearchTextParser.isQuoteChar(input.charAt(i + 1))) {
        const openQuote: string = input.charAt(i + 1);
        const closeQuote: string = SearchTextParser.matchingCloseQuote(openQuote);
        i += 2;
        const start: number = i;
        while (i < len && !SearchTextParser.isClosingQuote(input.charAt(i), closeQuote)) {
          i++;
        }
        const phrase: string = input.substring(start, i).trim();
        if (i < len) {
          i++;
        }
        if (phrase.length > 0) {
          tokens.push(new RawSearchToken(phrase, true, true));
        }
        continue;
      }

      // 普通词元或 path:"带空格目录"
      let buf: string = '';
      while (i < len && !SearchTextParser.isWhitespace(input.charAt(i))) {
        const cur: string = input.charAt(i);
        if (SearchTextParser.isQuoteChar(cur) &&
          (buf.toLowerCase() === 'path:' || buf.toLowerCase() === '-path:')) {
          const closeQuote: string = SearchTextParser.matchingCloseQuote(cur);
          i++;
          const qStart: number = i;
          while (i < len && !SearchTextParser.isClosingQuote(input.charAt(i), closeQuote)) {
            i++;
          }
          buf += input.substring(qStart, i);
          if (i < len) {
            i++;
          }
          break;
        }
        buf += cur;
        i++;
      }
      const trimmed: string = buf.trim();
      if (trimmed.length > 0) {
        tokens.push(new RawSearchToken(trimmed, false, false));
      }
    }
    return tokens;
  }

  private static isWhitespace(ch: string): boolean {
    return ch === ' ' || ch === '\t' || ch === '\n' || ch === '\r';
  }

  private static isQuoteChar(ch: string): boolean {
    return ch === '"' || ch === '“';
  }

  private static matchingCloseQuote(open: string): string {
    return open === '“' ? '”' : '"';
  }

  private static isClosingQuote(ch: string, expectedClose: string): boolean {
    return ch === expectedClose || ch === '"';
  }

  /** 解析路径过滤子句（path:xxx / -path:xxx）。 */
  private static parsePathClause(token: string): PathClause | null {
    let rest: string = token;
    let exclude: boolean = false;
    if (rest.startsWith('-')) {
      exclude = true;
      rest = rest.substring(1);
    }
    if (!rest.toLowerCase().startsWith('path:')) {
      return null;
    }
    const value: string = rest.substring('path:'.length).trim();
    if (value.length === 0) {
      return null;
    }
    const clause: PathClause = new PathClause();
    clause.path = value;
    clause.exclude = exclude;
    return clause;
  }

  /** 解析单个标签子句词元；非标签子句返回 null（交回关键词）。 */
  private static parseTagClause(token: string): TagClause | null {
    let rest: string = token;
    let exclude: boolean = false;
    if (rest.startsWith('-')) {
      exclude = true;
      rest = rest.substring(1);
    }
    if (rest.startsWith('tag:')) {
      rest = rest.substring('tag:'.length);
    } else if (!rest.startsWith('#')) {
      return null;
    }
    if (rest.startsWith('#')) {
      rest = rest.substring(1);
    }
    if (rest.length === 0 || !TagRules.isTagBody(rest)) {
      return null;
    }
    const clause: TagClause = new TagClause();
    clause.tag = rest.toLowerCase();
    clause.exclude = exclude;
    return clause;
  }
}

/** 解析结果：关键词分组（组内 OR、组间 AND）+ 排除词 + 路径过滤 + 标签过滤。 */
export class ParsedSearchText {
  keyword: string = '';
  termGroups: SearchTerm[][] = [];
  termExcludes: SearchTerm[] = [];
  pathFilters: string[] = [];
  pathExcludes: string[] = [];
  tagGroups: string[][] = [];
  tagExcludes: string[] = [];

  /** 提取全部正向搜索词文本（去重），用于正文摘要提取与多词高亮。 */
  public highlightTerms(): string[] {
    const terms: string[] = [];
    const seen: Set<string> = new Set<string>();
    for (const group of this.termGroups) {
      for (const term of group) {
        const cleaned: string = term.text.trim();
        const lower: string = cleaned.toLowerCase();
        if (cleaned.length > 0 && !seen.has(lower)) {
          seen.add(lower);
          terms.push(cleaned);
        }
      }
    }
    return terms;
  }
}

/** 词法切分结果单元。 */
class RawSearchToken {
  text: string;
  quoted: boolean;
  exclude: boolean;

  constructor(text: string, quoted: boolean, exclude: boolean) {
    this.text = text;
    this.quoted = quoted;
    this.exclude = exclude;
  }
}

/** 单个标签子句。 */
class TagClause {
  tag: string = '';
  exclude: boolean = false;
}

/** 单个路径子句。 */
class PathClause {
  path: string = '';
  exclude: boolean = false;
}
