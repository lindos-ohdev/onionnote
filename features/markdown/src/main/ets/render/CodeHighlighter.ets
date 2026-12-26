/** 代码语法着色 Token 类型。 */
export enum CodeTokenKind {
  PLAIN = 'plain',
  KEYWORD = 'keyword',
  STRING = 'string',
  COMMENT = 'comment',
  NUMBER = 'number',
  TYPE = 'type'
}

/** 排版引擎返回的视觉行字符索引区间（供单 Text + LayoutManager 行号栏对齐）。 */
export class CodeLineRange {
  startIndex: number = 0;
  endIndex: number = 0;

  constructor(startIndex: number = 0, endIndex: number = 0) {
    this.startIndex = startIndex;
    this.endIndex = endIndex;
  }
}

/** 代码语法着色切分片段。 */
export class CodeToken {
  kind: CodeTokenKind = CodeTokenKind.PLAIN;
  text: string = '';

  constructor(kind: CodeTokenKind = CodeTokenKind.PLAIN, text: string = '') {
    this.kind = kind;
    this.text = text;
  }
}

/**
 * 纯 ArkTS 轻量级多语言代码语法分词器。
 * 支持 ArkTS / TS / JS / Python / Java / Kotlin / C / C++ / Go / Rust / SQL / Shell / JSON / YAML，
 * 相邻普通字符自动合并，控制 Span 数量以保证长代码块流畅渲染。
 */
export class CodeHighlighter {
  private static readonly KEYWORDS: Set<string> = new Set<string>([
    'abstract', 'and', 'as', 'assert', 'async', 'await', 'break', 'case', 'catch', 'class',
    'const', 'continue', 'def', 'default', 'del', 'delete', 'do', 'else', 'elif', 'enum',
    'except', 'export', 'extends', 'false', 'finally', 'fn', 'for', 'from', 'fun', 'func',
    'function', 'global', 'if', 'impl', 'implements', 'import', 'in', 'interface', 'is',
    'lambda', 'let', 'loop', 'match', 'module', 'mut', 'namespace', 'new', 'nil', 'none',
    'None', 'nonlocal', 'not', 'null', 'of', 'or', 'override', 'package', 'pass', 'private',
    'protected', 'pub', 'public', 'raise', 'readonly', 'return', 'self', 'static', 'struct',
    'super', 'switch', 'then', 'this', 'throw', 'throws', 'trait', 'true', 'True', 'False',
    'try', 'type', 'typeof', 'undefined', 'use', 'val', 'var', 'void', 'where', 'while',
    'with', 'yield',
    'SELECT', 'FROM', 'WHERE', 'JOIN', 'LEFT', 'RIGHT', 'INNER', 'ON', 'GROUP', 'BY', 'ORDER',
    'ASC', 'DESC', 'LIMIT', 'INSERT', 'INTO', 'VALUES', 'UPDATE', 'SET', 'DELETE', 'CREATE',
    'TABLE', 'ALTER', 'DROP', 'AND', 'OR', 'NOT', 'IN', 'IS', 'NULL', 'AS', 'DISTINCT', 'COUNT'
  ]);

  private static readonly BUILTIN_TYPES: Set<string> = new Set<string>([
    'string', 'number', 'boolean', 'bigint', 'symbol', 'object', 'never', 'int', 'float',
    'double', 'char', 'byte', 'short', 'long', 'usize', 'isize', 'u8', 'u16', 'u32', 'u64',
    'i8', 'i16', 'i32', 'i64', 'f32', 'f64', 'bool', 'str', 'list', 'dict', 'tuple', 'set',
    'Map', 'Set', 'Array', 'Promise', 'Record', 'Date', 'RegExp', 'Error', 'Resource',
    'ResourceStr', 'ResourceColor'
  ]);

  /** 将源码按语法切分为着色片段列表。 */
  public static tokenize(code: string, lang: string = ''): CodeToken[] {
    if (code.length === 0) {
      return [];
    }
    const lowerLang: string = lang.trim().toLowerCase();
    const hashComment: boolean = lowerLang === 'py' || lowerLang === 'python' ||
      lowerLang === 'sh' || lowerLang === 'bash' || lowerLang === 'shell' ||
      lowerLang === 'zsh' || lowerLang === 'yaml' || lowerLang === 'yml' ||
      lowerLang === 'ruby' || lowerLang === 'rb';
    const sqlComment: boolean = lowerLang === 'sql';

    const tokens: CodeToken[] = [];
    let plainBuffer: string = '';
    const flushPlain = (): void => {
      if (plainBuffer.length > 0) {
        tokens.push(new CodeToken(CodeTokenKind.PLAIN, plainBuffer));
        plainBuffer = '';
      }
    };

    let i: number = 0;
    const len: number = code.length;
    while (i < len) {
      const ch: string = code.charAt(i);
      const next: string = i + 1 < len ? code.charAt(i + 1) : '';

      // 1. 单行注释 // 或 -- 或 #
      if ((ch === '/' && next === '/') || (sqlComment && ch === '-' && next === '-') ||
        (hashComment && ch === '#')) {
        flushPlain();
        let end: number = code.indexOf('\n', i);
        if (end < 0) {
          end = len;
        }
        tokens.push(new CodeToken(CodeTokenKind.COMMENT, code.substring(i, end)));
        i = end;
        continue;
      }

      // 2. 块注释 /* ... */
      if (ch === '/' && next === '*') {
        flushPlain();
        let end: number = code.indexOf('*/', i + 2);
        if (end < 0) {
          end = len;
        } else {
          end += 2;
        }
        tokens.push(new CodeToken(CodeTokenKind.COMMENT, code.substring(i, end)));
        i = end;
        continue;
      }

      // 3. 字符串字面量 "..." / '...' / `...`
      if (ch === '"' || ch === '\'' || ch === '`') {
        flushPlain();
        const quote: string = ch;
        let j: number = i + 1;
        while (j < len) {
          const c: string = code.charAt(j);
          if (c === '\\') {
            j += 2;
            continue;
          }
          if (c === quote) {
            j++;
            break;
          }
          if (quote !== '`' && c === '\n') {
            break;
          }
          j++;
        }
        tokens.push(new CodeToken(CodeTokenKind.STRING, code.substring(i, j)));
        i = j;
        continue;
      }

      // 4. 装饰器 / 注解 @ComponentV2, @Local 等
      if (ch === '@' && i + 1 < len && CodeHighlighter.isIdentStart(code.charAt(i + 1))) {
        flushPlain();
        let j: number = i + 1;
        while (j < len && CodeHighlighter.isIdentPart(code.charAt(j))) {
          j++;
        }
        tokens.push(new CodeToken(CodeTokenKind.KEYWORD, code.substring(i, j)));
        i = j;
        continue;
      }

      // 5. 数字字面量
      if (CodeHighlighter.isDigit(ch) &&
        (i === 0 || !CodeHighlighter.isIdentPart(code.charAt(i - 1)))) {
        flushPlain();
        let j: number = i;
        if (ch === '0' && (next === 'x' || next === 'X')) {
          j += 2;
          while (j < len && CodeHighlighter.isHexDigit(code.charAt(j))) {
            j++;
          }
        } else {
          while (j < len && (CodeHighlighter.isDigit(code.charAt(j)) || code.charAt(j) === '.')) {
            j++;
          }
        }
        tokens.push(new CodeToken(CodeTokenKind.NUMBER, code.substring(i, j)));
        i = j;
        continue;
      }

      // 6. 标识符 / 关键字 / 类型
      if (CodeHighlighter.isIdentStart(ch)) {
        let j: number = i + 1;
        while (j < len && CodeHighlighter.isIdentPart(code.charAt(j))) {
          j++;
        }
        const word: string = code.substring(i, j);
        if (CodeHighlighter.KEYWORDS.has(word)) {
          flushPlain();
          tokens.push(new CodeToken(CodeTokenKind.KEYWORD, word));
        } else if (CodeHighlighter.BUILTIN_TYPES.has(word) ||
          (ch >= 'A' && ch <= 'Z' && word.length > 1)) {
          flushPlain();
          tokens.push(new CodeToken(CodeTokenKind.TYPE, word));
        } else {
          plainBuffer += word;
        }
        i = j;
        continue;
      }

      plainBuffer += ch;
      i++;
    }
    flushPlain();
    return tokens;
  }

  /**
   * 按逻辑行切分语法着色 Token：先对整段源码做单次 `tokenize`（保证跨行块注释、
   * 模板字符串在后续行不丢着色），再按 `\n` 拆分并剥离行尾 `\r`。
   * 返回空数组仅当 `code` 为空串；空逻辑行保留为空 Token 数组 `[]` 以维持行号连续。
   */
  public static tokenizeLines(code: string, lang: string = ''): CodeToken[][] {
    if (code.length === 0) {
      return [];
    }
    const tokens: CodeToken[] = CodeHighlighter.tokenize(code, lang);
    const lines: CodeToken[][] = [[]];
    for (const token of tokens) {
      const parts: string[] = token.text.split('\n');
      for (let i: number = 0; i < parts.length; i++) {
        if (i > 0) {
          lines.push([]);
        }
        const raw: string = parts[i];
        const clean: string = raw.endsWith('\r') ? raw.substring(0, raw.length - 1) : raw;
        if (clean.length > 0) {
          lines[lines.length - 1].push(new CodeToken(token.kind, clean));
        }
      }
    }
    return lines;
  }

  /** 计算字符串的 UTF-8 字节长度（处理 UTF-16 代理对）。 */
  public static utf8ByteLength(text: string): number {
    let bytes: number = 0;
    let i: number = 0;
    const len: number = text.length;
    while (i < len) {
      const code: number = text.charCodeAt(i);
      if (code < 0x80) {
        bytes += 1;
        i += 1;
      } else if (code < 0x800) {
        bytes += 2;
        i += 1;
      } else if (code >= 0xD800 && code <= 0xDBFF && i + 1 < len) {
        const next: number = text.charCodeAt(i + 1);
        if (next >= 0xDC00 && next <= 0xDFFF) {
          bytes += 4;
          i += 2;
        } else {
          bytes += 3;
          i += 1;
        }
      } else {
        bytes += 3;
        i += 1;
      }
    }
    return bytes;
  }

  /** 将 UTF-8 字节偏移数组一次性映射为 UTF-16 字符索引（线性 O(N)）。 */
  private static mapUtf8OffsetsToUtf16(text: string, offsets: number[]): number[] {
    const out: number[] = new Array<number>(offsets.length);
    const len: number = text.length;
    let i: number = 0;
    let bytePos: number = 0;
    let oi: number = 0;
    while (oi < offsets.length) {
      const target: number = offsets[oi];
      if (target <= 0) {
        out[oi] = 0;
        oi++;
        continue;
      }
      while (i < len && bytePos < target) {
        const code: number = text.charCodeAt(i);
        if (code < 0x80) {
          bytePos += 1;
          i += 1;
        } else if (code < 0x800) {
          bytePos += 2;
          i += 1;
        } else if (code >= 0xD800 && code <= 0xDBFF && i + 1 < len) {
          const next: number = text.charCodeAt(i + 1);
          if (next >= 0xDC00 && next <= 0xDFFF) {
            bytePos += 4;
            i += 2;
          } else {
            bytePos += 3;
            i += 1;
          }
        } else {
          bytePos += 3;
          i += 1;
        }
      }
      out[oi] = i;
      oi++;
    }
    return out;
  }

  /**
   * 依据排版引擎返回的视觉行区间生成与代码 `Text` 一一对应的行号栏文本：
   * - 仅当视觉行 `0` 或上一字符为 `\n`（真实换行）时输出递增逻辑行号；
   * - 自动软折行的续行输出空行（`""`），保持与单 `Text` 正文像素级对齐；
   * - 自动兼容 UTF-16 与 UTF-8 两种 `LineMetrics` 索引口径（含中文与 ZWJ Emoji）。
   */
  public static buildGutterText(rawCode: string, lineRanges: CodeLineRange[], startLine: number = 1): string {
    if (rawCode.length === 0 || lineRanges.length === 0) {
      return '';
    }
    const baseLine: number = startLine >= 1 ? Math.floor(startLine) : 1;
    const utf16Len: number = rawCode.length;
    const utf8Len: number = CodeHighlighter.utf8ByteLength(rawCode);
    const maxEnd: number = lineRanges[lineRanges.length - 1].endIndex;
    const useUtf8: boolean = utf8Len !== utf16Len && maxEnd > utf16Len && maxEnd <= utf8Len;

    let starts: number[] = [];
    if (useUtf8) {
      const rawStarts: number[] = lineRanges.map((r: CodeLineRange): number => r.startIndex);
      starts = CodeHighlighter.mapUtf8OffsetsToUtf16(rawCode, rawStarts);
    } else {
      starts = lineRanges.map((r: CodeLineRange): number => r.startIndex);
    }

    const gutterLines: string[] = [];
    let logicalLine: number = baseLine;
    for (let i: number = 0; i < starts.length; i++) {
      if (i === 0) {
        gutterLines.push(`${logicalLine}`);
        continue;
      }
      const pos: number = starts[i];
      if (pos > 0 && pos <= utf16Len && rawCode.charAt(pos - 1) === '\n') {
        logicalLine++;
        gutterLines.push(`${logicalLine}`);
      } else {
        gutterLines.push('');
      }
    }
    return gutterLines.join('\n');
  }

  /** 统计代码文本的逻辑行数（按 `\n` 计数，空串返回 0）。 */
  public static countLogicalLines(rawCode: string): number {
    if (rawCode.length === 0) {
      return 0;
    }
    let count: number = 1;
    for (let i: number = 0; i < rawCode.length; i++) {
      if (rawCode.charAt(i) === '\n') {
        count++;
      }
    }
    return count;
  }

  private static isIdentStart(ch: string): boolean {
    return (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || ch === '_';
  }

  private static isIdentPart(ch: string): boolean {
    return CodeHighlighter.isIdentStart(ch) || CodeHighlighter.isDigit(ch);
  }

  private static isDigit(ch: string): boolean {
    return ch >= '0' && ch <= '9';
  }

  private static isHexDigit(ch: string): boolean {
    return CodeHighlighter.isDigit(ch) || (ch >= 'a' && ch <= 'f') || (ch >= 'A' && ch <= 'F');
  }
}
