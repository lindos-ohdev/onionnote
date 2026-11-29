/**
 * 仓库收藏（书签）领域模型与无冲突合并编解码（LWW-Element-Set CRDT）。
 *
 * 收藏数据随仓库存放在 `<vaultRoot>/.onionnote/bookmarks.json` 并经由 WebDAV 同步，
 * 避免依赖本机 preferences 与自增 vaultId 导致导出/导入、换机或重建同步后收藏丢失。
 */

export class BookmarkRecord {
  path: string = '';
  bookmarked: boolean = true;
  updatedAt: number = 0;
}

export class BookmarkDocument {
  version: number = 1;
  updatedAt: number = 0;
  items: BookmarkRecord[] = [];
}

export class BookmarkMergeResult {
  merged: BookmarkDocument = new BookmarkDocument();
  localChanged: boolean = false;
  remoteChanged: boolean = false;
}

interface RawBookmarkRecord {
  path?: string;
  bookmarked?: boolean;
  updatedAt?: number;
}

interface RawBookmarkDocument {
  version?: number;
  updatedAt?: number;
  items?: RawBookmarkRecord[];
}

interface RawObsidianBookmarkItem {
  type?: string;
  path?: string;
  items?: RawObsidianBookmarkItem[];
}

interface RawObsidianBookmarksFile {
  items?: RawObsidianBookmarkItem[];
}

export class BookmarkCodec {
  /** 仓库内及 WebDAV 远端的收藏元数据路径（位于 .onionnote/ 下，不污染文件树与 Obsidian 配置）。 */
  public static readonly RELATIVE_PATH: string = '.onionnote/bookmarks.json';
  /** Obsidian 桌面端书签文件路径（仅只读兼容导入，绝不回写）。 */
  public static readonly OBSIDIAN_RELATIVE_PATH: string = '.obsidian/bookmarks.json';
  private static readonly CURRENT_VERSION: number = 1;
  /** 仅在数量较大且极久远时清理墓碑，防止离线数月后同步导致取消收藏复活。 */
  private static readonly TOMBSTONE_COMPACT_THRESHOLD: number = 500;
  private static readonly TOMBSTONE_TTL_MS: number = 180 * 24 * 60 * 60 * 1000;

  /** 规范化仓库相对路径：统一正斜杠、剥离前导 `./` 与 `/`，拒绝路径穿越。 */
  public static normalizePath(raw: string): string {
    let cleaned: string = raw.trim().replace(/\\/g, '/');
    while (cleaned.startsWith('./')) {
      cleaned = cleaned.substring(2);
    }
    while (cleaned.startsWith('/')) {
      cleaned = cleaned.substring(1);
    }
    while (cleaned.endsWith('/')) {
      cleaned = cleaned.substring(0, cleaned.length - 1);
    }
    if (cleaned.length === 0) {
      return '';
    }
    const segs: string[] = cleaned.split('/');
    for (const seg of segs) {
      if (seg.length === 0 || seg === '.' || seg === '..') {
        return '';
      }
    }
    return cleaned;
  }

  /** 由旧版路径数组构建初始收藏文档（保留原先后顺序）。 */
  public static fromPathList(paths: string[], baseTimestamp: number): BookmarkDocument {
    const doc: BookmarkDocument = new BookmarkDocument();
    doc.version = BookmarkCodec.CURRENT_VERSION;
    const seen: Set<string> = new Set<string>();
    const total: number = paths.length;
    let maxTs: number = 0;
    for (let i: number = 0; i < total; i++) {
      const norm: string = BookmarkCodec.normalizePath(paths[i]);
      if (norm.length === 0 || seen.has(norm)) {
        continue;
      }
      seen.add(norm);
      const rec: BookmarkRecord = new BookmarkRecord();
      rec.path = norm;
      rec.bookmarked = true;
      // 保留列表靠前（较新收藏）拥有更大时间戳，与 activePaths 降序一致。
      rec.updatedAt = Math.max(1, baseTimestamp - i);
      if (rec.updatedAt > maxTs) {
        maxTs = rec.updatedAt;
      }
      doc.items.push(rec);
    }
    doc.updatedAt = maxTs;
    return BookmarkCodec.canonicalize(doc);
  }

  /** 解析 `.onionnote/bookmarks.json`（兼容新版结构与纯字符串数组）。 */
  public static parse(raw: string): BookmarkDocument {
    const trimmed: string = raw.trim();
    if (trimmed.length === 0) {
      return new BookmarkDocument();
    }
    try {
      if (trimmed.startsWith('[')) {
        const arr: string[] = JSON.parse(trimmed) as string[];
        if (!Array.isArray(arr)) {
          return new BookmarkDocument();
        }
        const paths: string[] = [];
        for (const el of arr) {
          if (typeof el === 'string' && el.trim().length > 0) {
            paths.push(el);
          }
        }
        return BookmarkCodec.fromPathList(paths, paths.length + 1);
      }
      const rawDoc: RawBookmarkDocument = JSON.parse(trimmed) as RawBookmarkDocument;
      if (rawDoc === null || typeof rawDoc !== 'object') {
        return new BookmarkDocument();
      }
      const doc: BookmarkDocument = new BookmarkDocument();
      doc.version = typeof rawDoc.version === 'number' && rawDoc.version >= 1
        ? rawDoc.version : BookmarkCodec.CURRENT_VERSION;
      doc.updatedAt = typeof rawDoc.updatedAt === 'number' && rawDoc.updatedAt >= 0
        ? rawDoc.updatedAt : 0;
      if (Array.isArray(rawDoc.items)) {
        for (const item of rawDoc.items) {
          if (typeof item.path !== 'string') {
            continue;
          }
          const norm: string = BookmarkCodec.normalizePath(item.path);
          if (norm.length === 0) {
            continue;
          }
          const rec: BookmarkRecord = new BookmarkRecord();
          rec.path = norm;
          rec.bookmarked = item.bookmarked !== false;
          rec.updatedAt = typeof item.updatedAt === 'number' && item.updatedAt >= 0
            ? item.updatedAt : doc.updatedAt;
          doc.items.push(rec);
        }
      }
      return BookmarkCodec.canonicalize(doc);
    } catch (_error) {
      return new BookmarkDocument();
    }
  }

  /** 只读解析 Obsidian `.obsidian/bookmarks.json` 中的文件书签（递归展开分组）。 */
  public static parseObsidian(raw: string): BookmarkDocument {
    const trimmed: string = raw.trim();
    if (trimmed.length === 0) {
      return new BookmarkDocument();
    }
    try {
      const parsed: RawObsidianBookmarksFile = JSON.parse(trimmed) as RawObsidianBookmarksFile;
      if (!Array.isArray(parsed.items)) {
        return new BookmarkDocument();
      }
      const paths: string[] = [];
      BookmarkCodec.collectObsidianFiles(parsed.items, paths);
      // 采用较低基础时间戳，保证任意显式用户操作时间戳（Date.now）严格高于导入默认值。
      return BookmarkCodec.fromPathList(paths, Math.max(1000, paths.length + 10));
    } catch (_error) {
      return new BookmarkDocument();
    }
  }

  private static collectObsidianFiles(items: RawObsidianBookmarkItem[], output: string[]): void {
    for (const item of items) {
      if (item.type === 'file' && typeof item.path === 'string') {
        const norm: string = BookmarkCodec.normalizePath(item.path);
        if (norm.length > 0) {
          output.push(norm);
        }
      } else if (item.type === 'group' && Array.isArray(item.items)) {
        BookmarkCodec.collectObsidianFiles(item.items, output);
      }
    }
  }

  /** 序列化为确定性格式 JSON，便于去重比对与人工审阅。 */
  public static serialize(doc: BookmarkDocument): string {
    const canon: BookmarkDocument = BookmarkCodec.canonicalize(doc);
    return JSON.stringify(canon, null, 2);
  }

  /** 返回当前激活的收藏路径列表（按收藏更新时间倒序，最新收藏排前）。 */
  public static activePaths(doc: BookmarkDocument): string[] {
    const canon: BookmarkDocument = BookmarkCodec.canonicalize(doc);
    const out: string[] = [];
    for (const rec of canon.items) {
      if (rec.bookmarked) {
        out.push(rec.path);
      }
    }
    return out;
  }

  /** 深拷贝文档。 */
  public static clone(doc: BookmarkDocument): BookmarkDocument {
    const copy: BookmarkDocument = new BookmarkDocument();
    copy.version = doc.version;
    copy.updatedAt = doc.updatedAt;
    for (const item of doc.items) {
      const rec: BookmarkRecord = new BookmarkRecord();
      rec.path = item.path;
      rec.bookmarked = item.bookmarked;
      rec.updatedAt = item.updatedAt;
      copy.items.push(rec);
    }
    return copy;
  }

  /**
   * 切换指定路径收藏状态（返回切换后是否处于已收藏）。
   * 保证单调递增时间戳，即使同毫秒内连续切换也能严格胜出旧状态。
   */
  public static applyToggle(doc: BookmarkDocument, rawPath: string, now: number): boolean {
    const path: string = BookmarkCodec.normalizePath(rawPath);
    if (path.length === 0) {
      return false;
    }
    let existing: BookmarkRecord | null = null;
    for (const item of doc.items) {
      if (item.path === path) {
        existing = item;
        break;
      }
    }
    if (existing !== null) {
      const nextState: boolean = !existing.bookmarked;
      const nextTs: number = Math.max(now, existing.updatedAt + 1);
      existing.bookmarked = nextState;
      existing.updatedAt = nextTs;
      if (nextTs > doc.updatedAt) {
        doc.updatedAt = nextTs;
      }
      BookmarkCodec.sortInPlace(doc);
      return nextState;
    }
    const rec: BookmarkRecord = new BookmarkRecord();
    rec.path = path;
    rec.bookmarked = true;
    rec.updatedAt = Math.max(1, now);
    doc.items.push(rec);
    if (rec.updatedAt > doc.updatedAt) {
      doc.updatedAt = rec.updatedAt;
    }
    BookmarkCodec.sortInPlace(doc);
    return true;
  }

  /** 笔记重命名或移动时迁移收藏记录（旧路径写入墓碑，新路径继承收藏）。返回是否发生变更。 */
  public static applyRename(doc: BookmarkDocument, rawOldPath: string, rawNewPath: string,
    now: number): boolean {
    const oldPath: string = BookmarkCodec.normalizePath(rawOldPath);
    const newPath: string = BookmarkCodec.normalizePath(rawNewPath);
    if (oldPath.length === 0 || newPath.length === 0 || oldPath === newPath) {
      return false;
    }
    let oldRec: BookmarkRecord | null = null;
    let newRec: BookmarkRecord | null = null;
    for (const item of doc.items) {
      if (item.path === oldPath) {
        oldRec = item;
      } else if (item.path === newPath) {
        newRec = item;
      }
    }
    if (oldRec === null || !oldRec.bookmarked) {
      return false;
    }
    const oldNextTs: number = Math.max(now, oldRec.updatedAt + 1);
    oldRec.bookmarked = false;
    oldRec.updatedAt = oldNextTs;
    const newNextTs: number = newRec !== null ? Math.max(now, newRec.updatedAt + 1) : Math.max(1, now);
    if (newRec !== null) {
      newRec.bookmarked = true;
      newRec.updatedAt = newNextTs;
    } else {
      const created: BookmarkRecord = new BookmarkRecord();
      created.path = newPath;
      created.bookmarked = true;
      created.updatedAt = newNextTs;
      doc.items.push(created);
    }
    const maxTs: number = Math.max(oldNextTs, newNextTs);
    if (maxTs > doc.updatedAt) {
      doc.updatedAt = maxTs;
    }
    BookmarkCodec.sortInPlace(doc);
    return true;
  }

  /** 删除笔记或目录时为命中且处于收藏态的路径写入墓碑。返回是否发生变更。 */
  public static applyDelete(doc: BookmarkDocument, matcher: (path: string) => boolean,
    now: number): boolean {
    let changed: boolean = false;
    for (const item of doc.items) {
      if (item.bookmarked && matcher(item.path)) {
        const nextTs: number = Math.max(now, item.updatedAt + 1);
        item.bookmarked = false;
        item.updatedAt = nextTs;
        if (nextTs > doc.updatedAt) {
          doc.updatedAt = nextTs;
        }
        changed = true;
      }
    }
    if (changed) {
      BookmarkCodec.sortInPlace(doc);
    }
    return changed;
  }

  /**
   * 双向无冲突合并（LWW-Element-Set）：
   * - 按路径取 updatedAt 更大者；
   * - 同毫秒冲突时偏向保留收藏（bookmarked=true），遵循「收藏不丢」原则；
   * - 返回合并后文档以及本地/远端是否需要落盘推送。
   */
  public static merge(local: BookmarkDocument, remote: BookmarkDocument,
    now: number = Date.now()): BookmarkMergeResult {
    const canonLocal: BookmarkDocument = BookmarkCodec.canonicalize(local);
    const canonRemote: BookmarkDocument = BookmarkCodec.canonicalize(remote);
    const mergedMap: Map<string, BookmarkRecord> = new Map<string, BookmarkRecord>();

    for (const item of canonLocal.items) {
      const rec: BookmarkRecord = new BookmarkRecord();
      rec.path = item.path;
      rec.bookmarked = item.bookmarked;
      rec.updatedAt = item.updatedAt;
      mergedMap.set(item.path, rec);
    }
    for (const item of canonRemote.items) {
      const prev: BookmarkRecord | undefined = mergedMap.get(item.path);
      if (prev === undefined) {
        const rec: BookmarkRecord = new BookmarkRecord();
        rec.path = item.path;
        rec.bookmarked = item.bookmarked;
        rec.updatedAt = item.updatedAt;
        mergedMap.set(item.path, rec);
      } else if (BookmarkCodec.shouldPrefer(item, prev)) {
        prev.bookmarked = item.bookmarked;
        prev.updatedAt = item.updatedAt;
      }
    }

    const merged: BookmarkDocument = new BookmarkDocument();
    merged.version = BookmarkCodec.CURRENT_VERSION;
    let maxTs: number = Math.max(canonLocal.updatedAt, canonRemote.updatedAt);
    const totalCount: number = mergedMap.size;
    mergedMap.forEach((rec: BookmarkRecord): void => {
      if (!rec.bookmarked && totalCount > BookmarkCodec.TOMBSTONE_COMPACT_THRESHOLD &&
        now > 0 && now - rec.updatedAt > BookmarkCodec.TOMBSTONE_TTL_MS) {
        return;
      }
      if (rec.updatedAt > maxTs) {
        maxTs = rec.updatedAt;
      }
      merged.items.push(rec);
    });
    merged.updatedAt = maxTs;
    const canonMerged: BookmarkDocument = BookmarkCodec.canonicalize(merged);

    const result: BookmarkMergeResult = new BookmarkMergeResult();
    result.merged = canonMerged;
    result.localChanged = !BookmarkCodec.recordsEqual(canonLocal.items, canonMerged.items);
    result.remoteChanged = !BookmarkCodec.recordsEqual(canonRemote.items, canonMerged.items);
    return result;
  }

  /** 判断候选记录是否胜出当前记录：时间戳大者胜；同毫秒时已收藏胜出。 */
  private static shouldPrefer(candidate: BookmarkRecord, current: BookmarkRecord): boolean {
    if (candidate.updatedAt !== current.updatedAt) {
      return candidate.updatedAt > current.updatedAt;
    }
    return candidate.bookmarked && !current.bookmarked;
  }

  /** 按路径去重并确定性排序（先活跃收藏按时间降序，后墓碑按时间降序，同时间按路径字典序）。 */
  private static canonicalize(doc: BookmarkDocument): BookmarkDocument {
    const byPath: Map<string, BookmarkRecord> = new Map<string, BookmarkRecord>();
    let maxTs: number = doc.updatedAt;
    for (const item of doc.items) {
      const norm: string = BookmarkCodec.normalizePath(item.path);
      if (norm.length === 0) {
        continue;
      }
      const clean: BookmarkRecord = new BookmarkRecord();
      clean.path = norm;
      clean.bookmarked = item.bookmarked;
      clean.updatedAt = item.updatedAt >= 0 ? item.updatedAt : 0;
      const prev: BookmarkRecord | undefined = byPath.get(norm);
      if (prev === undefined || BookmarkCodec.shouldPrefer(clean, prev)) {
        byPath.set(norm, clean);
      }
      if (clean.updatedAt > maxTs) {
        maxTs = clean.updatedAt;
      }
    }
    const out: BookmarkDocument = new BookmarkDocument();
    out.version = BookmarkCodec.CURRENT_VERSION;
    out.updatedAt = maxTs;
    byPath.forEach((rec: BookmarkRecord): void => {
      out.items.push(rec);
    });
    BookmarkCodec.sortInPlace(out);
    return out;
  }

  private static sortInPlace(doc: BookmarkDocument): void {
    doc.items.sort((a: BookmarkRecord, b: BookmarkRecord): number => {
      if (a.bookmarked !== b.bookmarked) {
        return a.bookmarked ? -1 : 1;
      }
      if (a.updatedAt !== b.updatedAt) {
        return b.updatedAt - a.updatedAt;
      }
      return a.path.localeCompare(b.path);
    });
  }

  private static recordsEqual(left: BookmarkRecord[], right: BookmarkRecord[]): boolean {
    if (left.length !== right.length) {
      return false;
    }
    for (let i: number = 0; i < left.length; i++) {
      if (left[i].path !== right[i].path ||
        left[i].bookmarked !== right[i].bookmarked ||
        left[i].updatedAt !== right[i].updatedAt) {
        return false;
      }
    }
    return true;
  }
}
