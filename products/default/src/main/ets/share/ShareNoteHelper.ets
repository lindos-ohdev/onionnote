import { SyncFileFilter } from '@ohos/domain';
import { VaultPath } from '@ohos/vault';

/** 系统分享待保存条目（由 ShareExtensionAbility 解析并通过 LocalStorage 传给分享详情页）。 */
export class ShareDraftItem {
  title: string = '';
  fileName: string = '';
  content: string = '';
  byteSize: number = 0;
  isTruncated: boolean = false;
  isFromFile: boolean = false;
  utd: string = '';
}

/** 分享/外部导入命名、目录净化与内容组装单源工具（供 ShareDetailPage 与 VaultViewModel 共用）。 */
export class ShareNoteHelper {
  public static readonly MAX_BASE_NAME_CHARS: number = 80;
  private static readonly EXTRA_EXT_PATTERN: RegExp = /\.(txt|text|log|html?|org)$/i;
  private static readonly ILLEGAL_CHARS: RegExp = /[\\/:*?"<>|#\[\]\u0000-\u001F]/g;

  /**
   * 净化新建/导入笔记的相对子目录（在 normalize 之前拦截 `..` 逃逸、隐藏目录与 conflicts）。
   * 返回空串表示仓库根目录。
   */
  public static sanitizeRelativeFolder(folder: string): string {
    const rawSlash: string = folder.trim().replace(/\\/g, '/');
    if (rawSlash.length === 0) {
      return '';
    }
    const rawSegments: string[] = rawSlash.split('/');
    for (const seg of rawSegments) {
      if (seg === '..') {
        return '';
      }
    }
    let cleaned: string = VaultPath.normalize(rawSlash);
    while (cleaned.endsWith('/')) {
      cleaned = cleaned.substring(0, cleaned.length - 1);
    }
    if (cleaned.length === 0 || cleaned === '.') {
      return '';
    }
    const segments: string[] = cleaned.split('/');
    if (segments[0] === 'conflicts') {
      return '';
    }
    for (const seg of segments) {
      if (seg.length === 0 || seg.startsWith('.') || seg.includes(':') || seg.includes('*') ||
        seg.includes('?') || seg.includes('"') || seg.includes('<') || seg.includes('>') || seg.includes('|')) {
        return '';
      }
    }
    return cleaned;
  }

  /**
   * 清洗笔记基础文件名（不含 .md 扩展名）：去除已知文档扩展名、非法路径字符、首尾点/空白，
   * 并按字符上限截断（避免超长中文文件名触碰 255 字节上限）。
   */
  public static sanitizeNoteBaseName(rawTitle: string, fallback: string = '分享内容'): string {
    const stripped: string = SyncFileFilter.stripMarkdownExtension(rawTitle.trim())
      .replace(ShareNoteHelper.EXTRA_EXT_PATTERN, '')
      .trim();
    let cleaned: string = stripped.replace(ShareNoteHelper.ILLEGAL_CHARS, '_')
      .replace(/\s+/g, ' ')
      .replace(/^\.+|\.+$/g, '')
      .trim();
    if (cleaned.length > ShareNoteHelper.MAX_BASE_NAME_CHARS) {
      cleaned = cleaned.substring(0, ShareNoteHelper.MAX_BASE_NAME_CHARS).trim();
    }
    return cleaned.length > 0 ? cleaned : fallback;
  }

  /** 格式化 YYYYMMDDHHmmss 时间戳。 */
  public static formatTimestamp(date: Date): string {
    const pad = (v: number): string => v < 10 ? `0${v}` : `${v}`;
    return `${date.getFullYear()}${pad(date.getMonth() + 1)}${pad(date.getDate())}` +
      `${pad(date.getHours())}${pad(date.getMinutes())}${pad(date.getSeconds())}`;
  }

  /** 判断候选相对路径是否已被占用（忽略大小写，兼容跨平台文件系统）。 */
  public static isPathOccupied(candidate: string, existingFiles: string[]): boolean {
    const targetLower: string = candidate.toLowerCase();
    for (const existing of existingFiles) {
      if (existing.toLowerCase() === targetLower) {
        return true;
      }
    }
    return false;
  }

  /**
   * 生成目标仓库内的唯一相对路径：
   * - 无同名冲突时直接保留原名（`[folder/]<base>.md`）；
   * - 仅在同名冲突时追加 `-YYYYMMDDHHmmss`（同秒批内再冲突时追加 `-2`、`-3`...）。
   */
  public static buildUniqueNotePath(rawTitle: string, folder: string,
    existingFiles: string[], now: Date = new Date(), fallback: string = '分享内容'): string {
    const safeFolder: string = ShareNoteHelper.sanitizeRelativeFolder(folder);
    const safeName: string = ShareNoteHelper.sanitizeNoteBaseName(rawTitle, fallback);
    const prefix: string = safeFolder.length > 0 ? `${safeFolder}/` : '';
    const primary: string = `${prefix}${safeName}.md`;
    if (!ShareNoteHelper.isPathOccupied(primary, existingFiles)) {
      return primary;
    }
    const stamp: string = ShareNoteHelper.formatTimestamp(now);
    const stamped: string = `${prefix}${safeName}-${stamp}.md`;
    if (!ShareNoteHelper.isPathOccupied(stamped, existingFiles)) {
      return stamped;
    }
    let seq: number = 2;
    while (seq < 1000) {
      const candidate: string = `${prefix}${safeName}-${stamp}-${seq}.md`;
      if (!ShareNoteHelper.isPathOccupied(candidate, existingFiles)) {
        return candidate;
      }
      seq++;
    }
    return `${prefix}${safeName}-${stamp}-${Date.now()}.md`;
  }

  /** 判断文本开头是否已自带 YAML frontmatter 或 Markdown 标题（`#`–`######`）。 */
  public static hasMarkdownHeader(text: string): boolean {
    const trimmed: string = text.replace(/^\uFEFF/, '').trimStart();
    if (trimmed.startsWith('---')) {
      return true;
    }
    return /^#{1,6}\s+/.test(trimmed);
  }

  /** 组装最终写入仓库的 Markdown 正文（若无标题头则补 `# <baseName>`）。 */
  public static composeNoteContent(rawTitle: string, rawText: string,
    fallback: string = '分享内容'): string {
    if (ShareNoteHelper.hasMarkdownHeader(rawText)) {
      return rawText;
    }
    const baseName: string = ShareNoteHelper.sanitizeNoteBaseName(rawTitle, fallback);
    const trailing: string = rawText.endsWith('\n') ? '' : '\n';
    return `# ${baseName}\n\n${rawText}${trailing}`;
  }

  /** 从仓库全部笔记路径中提取排序去重后的可见目录相对路径列表。 */
  public static extractFoldersFromPaths(paths: string[]): string[] {
    const seen: Set<string> = new Set<string>();
    for (const p of paths) {
      const normalized: string = VaultPath.normalize(p);
      const parts: string[] = normalized.split('/');
      if (parts.length <= 1) {
        continue;
      }
      let current: string = '';
      for (let i: number = 0; i < parts.length - 1; i++) {
        const seg: string = parts[i];
        if (seg.length === 0 || seg.startsWith('.')) {
          break;
        }
        current = current.length === 0 ? seg : `${current}/${seg}`;
        if (current === 'conflicts') {
          break;
        }
        seen.add(current);
      }
    }
    const result: string[] = [];
    seen.forEach((folder: string): void => {
      result.push(folder);
    });
    result.sort();
    return result;
  }

  /** 格式化字节数为人类可读文本。 */
  public static formatByteSize(bytes: number): string {
    if (!Number.isFinite(bytes) || bytes <= 0) {
      return '0 B';
    }
    if (bytes < 1024) {
      return `${Math.round(bytes)} B`;
    }
    const kb: number = bytes / 1024;
    if (kb < 1024) {
      return `${kb < 10 ? kb.toFixed(1) : Math.round(kb)} KB`;
    }
    const mb: number = kb / 1024;
    return `${mb.toFixed(2)} MB`;
  }

  /** 提取预览摘要文本（限制行数与字符数，避免超长文本拖慢分享页首帧）。 */
  public static buildPreviewText(text: string, maxLines: number = 10, maxChars: number = 600): string {
    const normalized: string = text.replace(/\r\n/g, '\n').replace(/\r/g, '\n').trim();
    if (normalized.length === 0) {
      return '';
    }
    const lines: string[] = normalized.split('\n');
    const keptLines: string[] = [];
    for (let i: number = 0; i < lines.length && i < maxLines; i++) {
      keptLines.push(lines[i]);
    }
    let preview: string = keptLines.join('\n');
    let truncated: boolean = lines.length > maxLines;
    if (preview.length > maxChars) {
      preview = preview.substring(0, maxChars);
      truncated = true;
    }
    return truncated ? `${preview}\n…` : preview;
  }

  /** 返回展示用类型角标（MD / TXT / TEXT）。 */
  public static detectTypeLabel(item: ShareDraftItem): string {
    const lower: string = item.fileName.trim().toLowerCase();
    if (lower.endsWith('.md') || lower.endsWith('.markdown') || item.utd === 'general.markdown') {
      return 'MD';
    }
    if (lower.endsWith('.txt') || lower.endsWith('.text') || lower.endsWith('.log')) {
      return 'TXT';
    }
    if (item.isFromFile) {
      return 'FILE';
    }
    return 'TEXT';
  }
}
