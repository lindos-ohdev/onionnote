import { SearchTerm } from '@ohos/domain';

/**
 * 中英文分词器。
 * 平台 FTS 默认使用 unicode61 分词器，不切分中文，
 * 因此在应用层完成切分：中文按二元组（bigram）、英文与数字按单词。
 */
export class Tokenizer {
  /** 切分为检索词。 */
  public static tokenize(text: string): string[] {
    const tokens: string[] = [];
    const lower: string = text.toLowerCase();
    let index: number = 0;
    while (index < lower.length) {
      const code: number = lower.charCodeAt(index);
      if (Tokenizer.isCjk(code)) {
        const next: number = index + 1 < lower.length ? lower.charCodeAt(index + 1) : 0;
        if (index + 1 < lower.length && Tokenizer.isCjk(next)) {
          tokens.push(lower.substring(index, index + 2));
          index++;
          continue;
        }
        tokens.push(lower.charAt(index));
        index++;
        continue;
      }
      if (Tokenizer.isWordChar(code)) {
        let end: number = index;
        while (end < lower.length && Tokenizer.isWordChar(lower.charCodeAt(end))) {
          end++;
        }
        tokens.push(lower.substring(index, end));
        index = end;
        continue;
      }
      index++;
    }
    return tokens;
  }

  /** 生成写入 FTS 的空格分隔词串。 */
  public static buildTerms(text: string): string {
    return Tokenizer.tokenize(text).join(' ');
  }

  /** 生成 MATCH 表达式：所有词以 AND 连接，末词支持前缀匹配。 */
  public static buildMatchExpression(text: string): string {
    const tokens: string[] = Tokenizer.tokenize(text);
    if (tokens.length === 0) {
      return '';
    }
    const parts: string[] = [];
    for (let index: number = 0; index < tokens.length; index++) {
      if (index === tokens.length - 1) {
        parts.push(`${tokens[index]}*`);
      } else {
        parts.push(tokens[index]);
      }
    }
    return parts.join(' ');
  }

  /**
   * 为单个查询词生成 FTS5 安全词元列表：
   * - 连续 CJK 串长度 >= 2 时仅输出重叠二元组（不输出孤立尾字，否则与前词组合查询必失效）；
   * - 单个 CJK 字输出 `"x"*` 前缀通配；
   * - ASCII 单词/数字输出 `"word"*`（引号包裹防 `and/or/not/near` 触发 FTS5 保留字语法错误）。
   */
  public static tokenizeQueryTerm(term: string): string[] {
    const tokens: string[] = [];
    const lower: string = term.toLowerCase();
    let index: number = 0;
    while (index < lower.length) {
      const code: number = lower.charCodeAt(index);
      if (Tokenizer.isCjk(code)) {
        let end: number = index;
        while (end < lower.length && Tokenizer.isCjk(lower.charCodeAt(end))) {
          end++;
        }
        const run: string = lower.substring(index, end);
        if (run.length === 1) {
          tokens.push(`"${run}"*`);
        } else {
          for (let k: number = 0; k < run.length - 1; k++) {
            tokens.push(`"${run.substring(k, k + 2)}"`);
          }
        }
        index = end;
        continue;
      }
      if (Tokenizer.isWordChar(code)) {
        let end: number = index;
        while (end < lower.length && Tokenizer.isWordChar(lower.charCodeAt(end))) {
          end++;
        }
        const word: string = lower.substring(index, end);
        tokens.push(`"${word}"*`);
        index = end;
        continue;
      }
      index++;
    }
    return tokens;
  }

  /** 为单个查询词构建 FTS5 MATCH 子表达式（多词元用 AND 连接）。 */
  public static buildTermFtsExpression(term: string): string {
    const tokens: string[] = Tokenizer.tokenizeQueryTerm(term);
    if (tokens.length === 0) {
      return '';
    }
    if (tokens.length === 1) {
      return tokens[0];
    }
    return `(${tokens.join(' AND ')})`;
  }

  /**
   * 为组合查询合取范式（组内 OR、组间 AND）构建 FTS5 MATCH 表达式。
   * 若某 OR 分组中存在无法分词的词（如纯标点），则跳过该组对 FTS 的限制并交由 SQL 精准校验。
   */
  public static buildQueryFtsExpression(termGroups: SearchTerm[][]): string {
    const groupExprs: string[] = [];
    for (const group of termGroups) {
      const orParts: string[] = [];
      let hasEmptyTerm: boolean = false;
      for (const term of group) {
        const expr: string = Tokenizer.buildTermFtsExpression(term.text);
        if (expr.length === 0) {
          hasEmptyTerm = true;
          break;
        }
        orParts.push(expr);
      }
      if (hasEmptyTerm || orParts.length === 0) {
        continue;
      }
      if (orParts.length === 1) {
        groupExprs.push(orParts[0]);
      } else {
        groupExprs.push(`(${orParts.join(' OR ')})`);
      }
    }
    return groupExprs.join(' AND ');
  }

  private static isCjk(code: number): boolean {
    return (code >= 0x4E00 && code <= 0x9FFF) ||
      (code >= 0x3400 && code <= 0x4DBF) ||
      (code >= 0x3040 && code <= 0x30FF) ||
      (code >= 0xAC00 && code <= 0xD7AF);
  }

  private static isWordChar(code: number): boolean {
    return (code >= 48 && code <= 57) ||
      (code >= 65 && code <= 90) ||
      (code >= 97 && code <= 122) ||
      code === 95;
  }
}
