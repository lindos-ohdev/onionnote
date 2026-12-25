import { hash } from '@kit.CoreFileKit';
import { SyncPathGuard, VaultInfo } from '@ohos/domain';
import { Logger } from '@ohos/common';
import { FsMeta, RepoFs, RepoFsFactory } from '@ohos/vault';
import { SyncTempFile } from './SyncTempFile';
import { SyncMtimeHelper } from './SyncMtimeHelper';

const LOG: Logger = new Logger('OnionNoteConflict');

/**
 * 冲突处理：在保持远端不动的前提下，把远端冲突版本另存为本地冲突副本，
 * 并自动去重（避免周期自动同步在未处理期间重复生成内容完全一致的副本）。
 * 全部落盘通过 RepoFs，兼容沙箱与用户自选目录仓库。
 */
export class ConflictResolver {
  private static readonly FOLDER: string = 'conflicts';

  private static repoOf(vault: VaultInfo): RepoFs {
    return RepoFsFactory.forVault(vault.rootPath, vault.locationType, vault.rootUri);
  }

  /**
   * 写入文本冲突副本；若 conflicts/ 内已存在同文件名且内容完全相同的副本，则直接复用。
   * @returns 冲突副本在仓库内的相对路径
   */
  public static async saveCopy(vault: VaultInfo, remotePath: string,
    remoteContent: string): Promise<string> {
    const repo: RepoFs = ConflictResolver.repoOf(vault);
    repo.mkdir(ConflictResolver.FOLDER, true);
    const name: string = ConflictResolver.copyNameOf(remotePath);
    const existing: string | null = ConflictResolver.findMatchingTextCopy(repo, name, remoteContent);
    if (existing !== null) {
      return existing;
    }
    const relative: string = ConflictResolver.buildUniqueRelative(repo, name);
    await repo.writeText(relative, remoteContent);
    LOG.info(`conflict copy saved: ${relative}`);
    return relative;
  }

  /** 为临时下载二进制远端副本分配临时绝对路径（真实可写缓存目录，调用方下载后交给 commitBinaryCopy 去重转正）。 */
  public static prepareBinaryTempPath(vault: VaultInfo, remotePath: string,
    tempDir: string): string {
    const name: string = ConflictResolver.copyNameOf(remotePath);
    const base: string = tempDir.endsWith('/') ? tempDir.substring(0, tempDir.length - 1) : tempDir;
    return `${base}/.tmp_${ConflictResolver.timestamp()}_${name}`;
  }

  /**
   * 校验临时二进制冲突副本：若 conflicts/ 内已存在同文件名且 sha256 相同的副本，
   * 删除临时文件并返回已有副本相对路径；否则落盘为正式冲突副本。
   */
  public static async commitBinaryCopy(vault: VaultInfo, remotePath: string,
    tempAbsPath: string): Promise<string> {
    const repo: RepoFs = ConflictResolver.repoOf(vault);
    repo.mkdir(ConflictResolver.FOLDER, true);
    const name: string = ConflictResolver.copyNameOf(remotePath);
    const tempHash: string = await hash.hash(tempAbsPath, 'sha256');
    const existing: string | null = await ConflictResolver.findMatchingBinaryCopy(repo, name, tempHash);
    if (existing !== null) {
      SyncTempFile.removeSafe(tempAbsPath, 'conflict dup');
      return existing;
    }
    const relative: string = ConflictResolver.buildUniqueRelative(repo, name);
    const bytes: ArrayBuffer = SyncTempFile.readFileBytes(tempAbsPath);
    await repo.writeBytes(relative, bytes);
    SyncTempFile.removeSafe(tempAbsPath, 'conflict commit');
    LOG.info(`binary conflict copy saved: ${relative}`);
    return relative;
  }

  private static copyNameOf(remotePath: string): string {
    const idx: number = remotePath.lastIndexOf('/');
    const base: string = idx < 0 ? remotePath : remotePath.substring(idx + 1);
    if (idx <= 0) {
      return base;
    }
    const dir: string = remotePath.substring(0, idx).replace(/\/+/g, '_');
    return `${dir}_${base}`;
  }

  private static findMatchingTextCopy(repo: RepoFs, name: string,
    remoteContent: string): string | null {
    const suffix: string = `_${name}`;
    const metas: FsMeta[] = repo.list(ConflictResolver.FOLDER);
    for (const meta of metas) {
      const item: string = meta.name;
      if (SyncPathGuard.isHiddenName(item) || !item.endsWith(suffix) || meta.isDir) {
        continue;
      }
      try {
        if (repo.readText(meta.relPath) === remoteContent) {
          return meta.relPath;
        }
      } catch (error) {
        continue;
      }
    }
    return null;
  }

  private static async findMatchingBinaryCopy(repo: RepoFs, name: string,
    targetHash: string): Promise<string | null> {
    const suffix: string = `_${name}`;
    const metas: FsMeta[] = repo.list(ConflictResolver.FOLDER);
    for (const meta of metas) {
      const item: string = meta.name;
      if (SyncPathGuard.isHiddenName(item) || !item.endsWith(suffix) || meta.isDir) {
        continue;
      }
      try {
        const itemHash: string = await hash.hash(repo.locate(meta.relPath), 'sha256');
        if (SyncMtimeHelper.sameHash(itemHash, targetHash)) {
          return meta.relPath;
        }
      } catch (error) {
        continue;
      }
    }
    return null;
  }

  private static buildUniqueRelative(repo: RepoFs, name: string): string {
    const stamp: string = ConflictResolver.timestamp();
    let candidate: string = `${stamp}_${name}`;
    let seq: number = 1;
    while (repo.exists(`${ConflictResolver.FOLDER}/${candidate}`)) {
      candidate = `${stamp}_${seq}_${name}`;
      seq++;
    }
    return `${ConflictResolver.FOLDER}/${candidate}`;
  }

  private static timestamp(): string {
    const now: Date = new Date();
    const pad: (value: number) => string = (value: number): string => {
      return value < 10 ? `0${value}` : `${value}`;
    };
    return `${now.getFullYear()}${pad(now.getMonth() + 1)}${pad(now.getDate())}` +
      `${pad(now.getHours())}${pad(now.getMinutes())}${pad(now.getSeconds())}`;
  }
}
