import { MdBlock, MdBlockType, MdInline, MdInlineType } from '@ohos/domain';

/** 单个代码块切片估算的最大视觉行数（320vp 宽扣除左侧行号栏后约 26 字符/行）：确保低于 2in1 等矮窗口高度，防止静默裁切。 */
export const MAX_SHARE_CODE_VISUAL_LINES: number = 18;
/** 代码块单行估算折行宽度（字符数，扣除行号栏与竖线间距）。 */
export const SHARE_CODE_WRAP_CHARS: number = 26;
/** 单个段落允许的最大字符数：超出则按换行/空白/定长切片。 */
export const MAX_SHARE_PARAGRAPH_CHARS: number = 500;

function djb2Hash(text: string): number {
  let hash: number = 5381;
  for (let i = 0; i < text.length; i++) {
    hash = ((hash << 5) + hash + text.charCodeAt(i)) | 0;
  }
  return hash;
}

function estimateCodeVisualLines(line: string): number {
  return Math.max(1, Math.ceil(line.length / SHARE_CODE_WRAP_CHARS));
}

function collectPlainText(inlines: MdInline[]): string {
  let out: string = '';
  for (const node of inlines) {
    if (node.type === MdInlineType.BREAK) {
      out += '\n';
    } else if (node.children.length > 0) {
      out += collectPlainText(node.children);
    } else if (node.text.length > 0) {
      out += node.text;
    } else if (node.alias.length > 0) {
      out += node.alias;
    } else if (node.target.length > 0) {
      out += node.target;
    }
  }
  return out;
}

function splitCodeBlock(block: MdBlock): MdBlock[] {
  const lines: string[] = block.rawContent.split('\n');
  let totalVisual: number = 0;
  for (const line of lines) {
    totalVisual += estimateCodeVisualLines(line);
  }
  if (totalVisual <= MAX_SHARE_CODE_VISUAL_LINES) {
    return [block];
  }
  const result: MdBlock[] = [];
  let bucket: string[] = [];
  let bucketVisual: number = 0;
  let partIdx: number = 0;
  let lineCursor: number = block.codeLineStart >= 1 ? Math.floor(block.codeLineStart) : 1;
  let bucketStartLine: number = lineCursor;
  const flush = (): void => {
    if (bucket.length === 0) {
      return;
    }
    const partText: string = bucket.join('\n');
    const slice: MdBlock = new MdBlock();
    slice.type = MdBlockType.CODE;
    slice.lang = block.lang;
    slice.rawContent = partText;
    slice.codeLineStart = bucketStartLine;
    slice.keyHash = djb2Hash(`code_${partIdx}_${bucketStartLine}_${partText}`);
    slice.blankLinesBefore = partIdx === 0 ? block.blankLinesBefore : 0;
    result.push(slice);
    bucket = [];
    bucketVisual = 0;
    bucketStartLine = lineCursor;
    partIdx++;
  };
  for (const line of lines) {
    const cost: number = estimateCodeVisualLines(line);
    if (bucket.length > 0 && bucketVisual + cost > MAX_SHARE_CODE_VISUAL_LINES) {
      flush();
    }
    bucket.push(line);
    bucketVisual += cost;
    lineCursor++;
  }
  flush();
  return result;
}

function splitParagraphBlock(block: MdBlock): MdBlock[] {
  const text: string = block.rawContent.length > 0 ? block.rawContent : collectPlainText(block.inlines);
  if (text.length <= MAX_SHARE_PARAGRAPH_CHARS) {
    return [block];
  }
  const result: MdBlock[] = [];
  let cursor: number = 0;
  let partIdx: number = 0;
  while (cursor < text.length) {
    let end: number = Math.min(text.length, cursor + MAX_SHARE_PARAGRAPH_CHARS);
    if (end < text.length) {
      const nl: number = text.lastIndexOf('\n', end);
      if (nl > cursor + Math.floor(MAX_SHARE_PARAGRAPH_CHARS / 2)) {
        end = nl + 1;
      } else {
        const sp: number = text.lastIndexOf(' ', end);
        if (sp > cursor + Math.floor(MAX_SHARE_PARAGRAPH_CHARS / 2)) {
          end = sp + 1;
        }
      }
    }
    const seg: string = text.substring(cursor, end);
    const inline: MdInline = new MdInline();
    inline.type = MdInlineType.TEXT;
    inline.text = seg;
    const slice: MdBlock = new MdBlock();
    slice.type = MdBlockType.PARAGRAPH;
    slice.inlines = [inline];
    slice.rawContent = seg;
    slice.keyHash = djb2Hash(`para_${partIdx}_${seg}`);
    slice.blankLinesBefore = partIdx === 0 ? block.blankLinesBefore : 0;
    result.push(slice);
    cursor = end;
    partIdx++;
  }
  return result;
}

/**
 * 分享长图预处理：将超长代码块（按估算折行视觉行数）或超长段落切分为多个小块，
 * 避免单个离屏快照超过宿主窗口高度导致 `createFromBuilder` 静默截断。
 */
export function splitOversizedBlocks(blocks: MdBlock[]): MdBlock[] {
  const out: MdBlock[] = [];
  for (const block of blocks) {
    if (block.type === MdBlockType.CODE) {
      const parts: MdBlock[] = splitCodeBlock(block);
      for (const p of parts) {
        out.push(p);
      }
    } else if (block.type === MdBlockType.PARAGRAPH) {
      const parts: MdBlock[] = splitParagraphBlock(block);
      for (const p of parts) {
        out.push(p);
      }
    } else {
      out.push(block);
    }
  }
  return out;
}
