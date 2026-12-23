import { BookmarkCodec, BookmarkDocument, VaultInfo } from '@ohos/domain';
import { Logger } from '@ohos/common';
import { RepoFs, RepoFsFactory } from './RepoFs';

const LOG: Logger = new Logger('OnionNoteBookmarks');

/**
 * 仓库内收藏元数据持久化（`<vaultRoot>/.onionnote/bookmarks.json`）。
 *
 * 位于仓库目录内，天然随 ZIP 导出/导入与本地快照备份/恢复流转；
 * 目录名以 `.` 开头，天然被文件树与笔记索引忽略；
 * 落盘统一走 RepoFs（沙箱绝对路径 / 用户自选目录 uri），原子写入由实现保证。
 */
export class BookmarkStorage {
  private static repoOf(vault: VaultInfo): RepoFs | null {
    if (vault.rootPath.length === 0 && vault.rootUri.length === 0) {
      return null;
    }
    return RepoFsFactory.forVault(vault.rootPath, vault.locationType, vault.rootUri);
  }

  /** 读取仓库内 `.onionnote/bookmarks.json`；文件不存在时返回 null。 */
  public static read(vault: VaultInfo): BookmarkDocument | null {
    const repo: RepoFs | null = BookmarkStorage.repoOf(vault);
    if (repo === null) {
      return null;
    }
    try {
      if (!repo.exists(BookmarkCodec.RELATIVE_PATH)) {
        return null;
      }
      return BookmarkCodec.parse(repo.readText(BookmarkCodec.RELATIVE_PATH));
    } catch (error) {
      LOG.warn(`read bookmarks file failed: ${BookmarkCodec.RELATIVE_PATH}`);
      return null;
    }
  }

  /** 只读兼容读取 Obsidian 仓库的 `.obsidian/bookmarks.json`；不存在或无有效条目返回 null。 */
  public static readObsidianFallback(vault: VaultInfo): BookmarkDocument | null {
    const repo: RepoFs | null = BookmarkStorage.repoOf(vault);
    if (repo === null) {
      return null;
    }
    try {
      if (!repo.exists(BookmarkCodec.OBSIDIAN_RELATIVE_PATH)) {
        return null;
      }
      const parsed: BookmarkDocument = BookmarkCodec.parseObsidian(repo.readText(BookmarkCodec.OBSIDIAN_RELATIVE_PATH));
      return parsed.items.length > 0 ? parsed : null;
    } catch (error) {
      LOG.warn('read obsidian bookmarks fallback failed');
      return null;
    }
  }

  /** 原子写入 `<vaultRoot>/.onionnote/bookmarks.json`。 */
  public static async write(vault: VaultInfo, doc: BookmarkDocument): Promise<boolean> {
    const repo: RepoFs | null = BookmarkStorage.repoOf(vault);
    if (repo === null) {
      return false;
    }
    try {
      await repo.writeText(BookmarkCodec.RELATIVE_PATH, BookmarkCodec.serialize(doc));
      return true;
    } catch (error) {
      LOG.warn(`write bookmarks file failed: ${BookmarkCodec.RELATIVE_PATH}`);
      return false;
    }
  }
}
