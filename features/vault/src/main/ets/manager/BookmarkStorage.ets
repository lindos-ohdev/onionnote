import { fileIo } from '@kit.CoreFileKit';
import { BookmarkCodec, BookmarkDocument } from '@ohos/domain';
import { Logger } from '@ohos/common';
import { VaultPath } from './VaultPath';

const LOG: Logger = new Logger('OnionNoteBookmarks');

/**
 * 仓库内收藏元数据持久化（`<vaultRoot>/.onionnote/bookmarks.json`）。
 *
 * 位于仓库目录内，天然随 ZIP 导出/导入与本地快照备份/恢复流转；
 * 目录名以 `.` 开头，天然被文件树与笔记索引忽略；
 * 写盘采用同线程 `.tmp` → fsync → rename 原子替换契约。
 */
export class BookmarkStorage {
  /** 读取仓库内 `.onionnote/bookmarks.json`；文件不存在时返回 null。 */
  public static read(vaultRoot: string): BookmarkDocument | null {
    if (vaultRoot.length === 0) {
      return null;
    }
    const target: string = VaultPath.absolute(vaultRoot, BookmarkCodec.RELATIVE_PATH);
    try {
      if (!fileIo.accessSync(target)) {
        return null;
      }
      const raw: string = fileIo.readTextSync(target);
      return BookmarkCodec.parse(raw);
    } catch (error) {
      LOG.warn(`read bookmarks file failed: ${target}`);
      return null;
    }
  }

  /** 只读兼容读取 Obsidian 仓库的 `.obsidian/bookmarks.json`；不存在或无有效条目返回 null。 */
  public static readObsidianFallback(vaultRoot: string): BookmarkDocument | null {
    if (vaultRoot.length === 0) {
      return null;
    }
    const target: string = VaultPath.absolute(vaultRoot, BookmarkCodec.OBSIDIAN_RELATIVE_PATH);
    try {
      if (!fileIo.accessSync(target)) {
        return null;
      }
      const raw: string = fileIo.readTextSync(target);
      const parsed: BookmarkDocument = BookmarkCodec.parseObsidian(raw);
      return parsed.items.length > 0 ? parsed : null;
    } catch (error) {
      LOG.warn('read obsidian bookmarks fallback failed');
      return null;
    }
  }

  /** 原子写入 `<vaultRoot>/.onionnote/bookmarks.json`。 */
  public static write(vaultRoot: string, doc: BookmarkDocument): boolean {
    if (vaultRoot.length === 0) {
      return false;
    }
    const target: string = VaultPath.absolute(vaultRoot, BookmarkCodec.RELATIVE_PATH);
    const dir: string = VaultPath.dirname(target);
    const tempPath: string = `${target}.tmp`;
    try {
      if (dir.length > 0 && !fileIo.accessSync(dir)) {
        fileIo.mkdirSync(dir, true);
      }
      const payload: string = BookmarkCodec.serialize(doc);
      const file = fileIo.openSync(tempPath,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      try {
        fileIo.writeSync(file.fd, payload);
        fileIo.fsyncSync(file.fd);
      } finally {
        fileIo.closeSync(file);
      }
      fileIo.renameSync(tempPath, target);
      return true;
    } catch (error) {
      try {
        if (fileIo.accessSync(tempPath)) {
          fileIo.unlinkSync(tempPath);
        }
      } catch (_ignored) {
        // 清理临时文件失败不影响外层告警
      }
      LOG.warn(`write bookmarks file failed: ${target}`);
      return false;
    }
  }
}
