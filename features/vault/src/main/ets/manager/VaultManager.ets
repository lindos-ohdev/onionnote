import { fileIo, fileUri, hash } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { FileNode, NoteRow, VaultInfo } from '@ohos/domain';
import { Logger } from '@ohos/common';
import { DbHelper } from '../db/DbHelper';
import { NoteDao } from '../db/NoteDao';
import { VaultDao } from '../db/VaultDao';
import { SyncStateDao } from '../db/SyncStateDao';
import { VaultPath } from './VaultPath';
import { FsMeta, RepoFs, RepoFsFactory } from './RepoFs';
import { ScannedEntry, VaultTreeScanner, VaultTreeSnapshot } from './VaultTreeScanner';
import { ZipTransfer } from './ZipTransfer';
import { DemoNote, DemoVaultContent } from './DemoVaultContent';
import { FileHistory } from './FileHistory';
import { TemplateEngine, TemplatePreset } from './TemplateEngine';
import { TemplateStorage } from './TemplateStorage';

const LOG: Logger = new Logger('OnionNoteVault');

/**
 * 仓库管理器：负责沙箱内的仓库目录、文件读写、导入导出与元数据索引。
 * 所有数据均保存在应用沙箱（context.filesDir/vaults）内。
 */
export class VaultManager {
  /** 回收站目录名：以 '.' 开头，天然被文件树、索引与同步忽略。 */
  public static readonly TRASH_DIR: string = '.trash';
  /** 附件目录名：非隐藏目录，图片附件会参与 WebDAV 同步。 */
  public static readonly ATTACHMENT_DIR: string = 'attachments';
  private readonly context: common.Context;
  private readonly vaultsRoot: string;

  private constructor(context: common.Context) {
    this.context = context;
    this.vaultsRoot = `${context.filesDir}/vaults`;
  }

  /** 按仓库位置类型解析其文件系统抽象（沙箱 / 用户自选目录）。 */
  private repo(vault: VaultInfo): RepoFs {
    return RepoFsFactory.forVault(vault.rootPath, vault.locationType, vault.rootUri);
  }

  /** 创建管理器并初始化数据库与仓库根目录。 */
  public static async create(context: common.Context): Promise<VaultManager> {
    await DbHelper.init(context);
    const manager: VaultManager = new VaultManager(context);
    manager.ensureVaultsRoot();
    return manager;
  }

  /** 查询全部仓库。 */
  public async listVaults(): Promise<VaultInfo[]> {
    const vaults: VaultInfo[] = await VaultDao.list(this.context);
    const valid: VaultInfo[] = [];
    for (const vault of vaults) {
      if (this.repo(vault).rootAvailable()) {
        valid.push(vault);
      }
    }
    return valid;
  }

  /** 新建空仓库。 */
  public async createVault(name: string): Promise<VaultInfo> {
    const now: number = Date.now();
    const safeName: string = VaultPath.sanitizeName(name);
    const root: string = `${this.vaultsRoot}/${now}_${safeName}`;
    fileIo.mkdirSync(root, true);
    const info: VaultInfo = new VaultInfo();
    info.name = safeName;
    info.rootPath = root;
    info.createdAt = now;
    info.updatedAt = now;
    info.id = await VaultDao.insert(this.context, info);
    LOG.info(`created vault ${info.name} at ${root}`);
    return info;
  }

  /** 列出目录已不存在的仓库记录（用于提示用户重新定位或删除）。 */
  public async listMissingVaults(): Promise<VaultInfo[]> {
    const vaults: VaultInfo[] = await VaultDao.list(this.context);
    const missing: VaultInfo[] = [];
    for (const vault of vaults) {
      if (!this.repo(vault).rootAvailable()) {
        missing.push(vault);
      }
    }
    return missing;
  }

  /** 纳管已存在的目录为仓库：目录必须存在，并立即建立索引。 */
  public async attachVaultAt(name: string, baseDir: string): Promise<VaultInfo> {
    if (baseDir.length === 0) {
      throw new Error('vault base dir is empty');
    }
    const safeName: string = VaultPath.sanitizeName(name);
    const root: string = `${baseDir}/${safeName}`;
    if (!fileIo.accessSync(root)) {
      throw new Error(`vault folder not found: ${root}`);
    }
    const now: number = Date.now();
    const info: VaultInfo = new VaultInfo();
    info.name = safeName;
    info.rootPath = root;
    info.createdAt = now;
    info.updatedAt = now;
    info.id = await VaultDao.insert(this.context, info);
    await this.scanVault(info);
    LOG.info(`attached vault ${info.name} at ${root}`);
    return info;
  }

  /** 在指定父目录（如下载/文档等公共目录）下新建仓库文件夹；目录已存在时复用。 */
  public async createVaultAt(name: string, baseDir: string): Promise<VaultInfo> {
    if (baseDir.length === 0 || !fileIo.accessSync(baseDir)) {
      throw new Error(`vault base dir not accessible: ${baseDir}`);
    }
    const now: number = Date.now();
    const safeName: string = VaultPath.sanitizeName(name);
    const root: string = `${baseDir}/${safeName}`;
    if (!fileIo.accessSync(root)) {
      fileIo.mkdirSync(root, true);
    }
    const info: VaultInfo = new VaultInfo();
    info.name = safeName;
    info.rootPath = root;
    info.createdAt = now;
    info.updatedAt = now;
    info.id = await VaultDao.insert(this.context, info);
    LOG.info(`created vault ${info.name} at ${root}`);
    return info;
  }

  /** 以用户自选目录 uri 新建仓库：目录即仓库根（可能已有笔记，立即建立索引）。 */
  public async createVaultFromFolderUri(name: string, folderUri: string): Promise<VaultInfo> {
    return this.adoptFolderUriVault(name, folderUri);
  }

  private async adoptFolderUriVault(name: string, folderUri: string): Promise<VaultInfo> {
    if (folderUri.length === 0) {
      throw new Error('vault folder uri is empty');
    }
    // 同一目录重复纳管会产生两个仓库索引同一批文件（重复笔记、双写风险）：已存在则直接复用。
    const existing: VaultInfo[] = await VaultDao.list(this.context);
    for (const vault of existing) {
      if (vault.rootUri.length > 0 && vault.rootUri === folderUri) {
        LOG.info(`user-dir vault already adopted, reuse existing: ${vault.name}`);
        return vault;
      }
    }
    const now: number = Date.now();
    const safeName: string = VaultPath.sanitizeName(name);
    const info: VaultInfo = new VaultInfo();
    info.name = safeName.length > 0 ? safeName : 'Vault';
    info.rootPath = '';
    info.rootUri = folderUri;
    info.locationType = 'userDir';
    info.createdAt = now;
    info.updatedAt = now;
    if (!this.repo(info).rootAvailable()) {
      throw new Error(`vault folder uri not accessible: ${folderUri}`);
    }
    info.id = await VaultDao.insert(this.context, info);
    try {
      await this.scanVault(info);
    } catch (error) {
      // 索引失败时回滚库记录，避免留下「存在但永远空」的僵尸仓库。
      await VaultDao.remove(this.context, info.id);
      throw error as Error;
    }
    LOG.info(`adopted user-dir vault ${info.name}`);
    return info;
  }

  /** 创建预填示例笔记的仓库（引导页首次新建仓库时调用）。 */
  public async createDemoVault(name: string): Promise<VaultInfo> {
    const vault: VaultInfo = await this.createVault(name.length > 0 ? name : '示例仓库');
    const notes: DemoNote[] = DemoVaultContent.notes();
    for (const note of notes) {
      await this.writeNote(vault, note.path, note.content);
    }
    await this.scanVault(vault);
    LOG.info('seeded demo vault');
    return vault;
  }

  /** 导入 zip 仓库。 */
  public async importVault(uri: string, name: string): Promise<VaultInfo> {
    const now: number = Date.now();
    const safeName: string = VaultPath.sanitizeName(name);
    const root: string = `${this.vaultsRoot}/${now}_${safeName}`;
    fileIo.mkdirSync(root, true);
    const info: VaultInfo = new VaultInfo();
    try {
      await ZipTransfer.importZip(this.context, uri, root);
      const realRoot: string = this.resolveImportRoot(root);
      info.name = safeName;
      info.rootPath = realRoot;
      info.createdAt = now;
      info.updatedAt = now;
      info.id = await VaultDao.insert(this.context, info);
      await this.scanVault(info);
      LOG.info(`imported vault ${info.name} from archive`);
      return info;
    } catch (error) {
      const err = error as BusinessError;
      LOG.error(`import vault failed, code=${err.code}, message=${err.message}, root=${root}`);
      if (info.id > 0) {
        try {
          await VaultDao.remove(this.context, info.id);
        } catch (_ignored) {
          // 清理幽灵仓库行失败不应掩盖原始导入异常
        }
      }
      this.removeDirectory(root);
      throw new Error(`vault import failed, code=${err.code}, message=${err.message}`);
    }
  }

  /** 导出仓库为 zip（仅沙箱/公共目录绝对路径仓库；用户自选目录 uri 暂不支持打包）。 */
  public async exportVault(vault: VaultInfo, uri: string): Promise<void> {
    if (vault.rootPath.length === 0) {
      throw new Error('export unsupported for user directory vault');
    }
    await ZipTransfer.exportZip(this.context, vault.rootPath, uri);
  }

  /** 创建当前仓库的本地 zip 备份快照，并按上限清理旧备份（兼容沙箱与 Documents/自选目录仓库）。 */
  public async createBackup(vault: VaultInfo, maxKeep: number = 5): Promise<string> {
    const repo: RepoFs = this.repo(vault);
    if (!repo.rootAvailable()) {
      LOG.warn(`createBackup skipped: vault root unavailable, id=${vault.id}`);
      return '';
    }
    const backupsDir: string = `${this.context.filesDir}/backups`;
    if (!fileIo.accessSync(backupsDir)) {
      fileIo.mkdirSync(backupsDir, true);
    }
    const now: number = Date.now();
    const fileName: string = `vault_${vault.id}_${now}.zip`;
    const destPath: string = `${backupsDir}/${fileName}`;
    const hasRawRoot: boolean = vault.rootPath.length > 0 && fileIo.accessSync(vault.rootPath);
    if (hasRawRoot) {
      await ZipTransfer.compressToFile(vault.rootPath, destPath);
    } else {
      const stageDir: string = `${this.context.cacheDir}/backup_${vault.id}_${now}`;
      try {
        fileIo.mkdirSync(stageDir, true);
        const copied: number = this.stageRepoFiles(repo, stageDir);
        if (copied === 0) {
          LOG.warn(`createBackup skipped: no readable files staged, id=${vault.id}`);
          return '';
        }
        await ZipTransfer.compressToFile(stageDir, destPath);
      } finally {
        this.removeDirectory(stageDir);
      }
    }
    const all: VaultBackupInfo[] = this.listBackups(vault);
    for (let i = maxKeep; i < all.length; i++) {
      try {
        if (fileIo.accessSync(all[i].path)) {
          fileIo.unlinkSync(all[i].path);
        }
      } catch (error) {
        LOG.warn(`prune backup failed: ${all[i].name}`);
      }
    }
    return fileName;
  }

  /** 将 RepoFs（如 Documents/自选目录 uri 仓库）内所有文件暂存到沙箱目录以便 zlib 打包备份。 */
  private stageRepoFiles(repo: RepoFs, stageDir: string): number {
    const relFiles: string[] = repo.listFilesRecursive('', 12);
    let copied: number = 0;
    for (const rel of relFiles) {
      const norm: string = VaultPath.normalize(rel);
      if (norm.length === 0 || norm.startsWith('.history/') || norm.startsWith('.trash/')) {
        continue;
      }
      const destFile: string = `${stageDir}/${norm}`;
      const parentDir: string = VaultPath.dirname(destFile);
      if (parentDir.length > 0 && !fileIo.accessSync(parentDir)) {
        fileIo.mkdirSync(parentDir, true);
      }
      try {
        ZipTransfer.copyUriToFile(repo.locate(norm), destFile);
        copied++;
      } catch (error) {
        LOG.warn(`stage backup file failed: rel=${norm}`);
      }
    }
    return copied;
  }

  /** 列出指定仓库的本地备份快照（按创建时间倒序）。 */
  public listBackups(vault: VaultInfo): VaultBackupInfo[] {
    const backupsDir: string = `${this.context.filesDir}/backups`;
    const list: VaultBackupInfo[] = [];
    if (!fileIo.accessSync(backupsDir)) {
      return list;
    }
    const prefix: string = `vault_${vault.id}_`;
    const names: string[] = fileIo.listFileSync(backupsDir);
    for (const name of names) {
      if (!name.startsWith(prefix) || !name.endsWith('.zip')) {
        continue;
      }
      const fullPath: string = `${backupsDir}/${name}`;
      const stat = fileIo.statSync(fullPath);
      if (stat.isDirectory()) {
        continue;
      }
      const stampStr: string = name.substring(prefix.length, name.length - 4);
      const stamp: number = Number(stampStr);
      const info: VaultBackupInfo = new VaultBackupInfo();
      info.name = name;
      info.path = fullPath;
      info.createdAt = Number.isNaN(stamp) ? stat.mtime * 1000 : stamp;
      info.sizeBytes = stat.size;
      list.push(info);
    }
    list.sort((a: VaultBackupInfo, b: VaultBackupInfo): number => b.createdAt - a.createdAt);
    return list;
  }

  /** 从本地备份快照恢复仓库内容并重新扫描索引（兼容沙箱与 Documents/自选目录仓库）。 */
  public async restoreBackup(vault: VaultInfo, backupName: string): Promise<boolean> {
    const backupsDir: string = `${this.context.filesDir}/backups`;
    const backupFile: string = `${backupsDir}/${backupName}`;
    if (!fileIo.accessSync(backupFile)) {
      return false;
    }
    const repo: RepoFs = this.repo(vault);
    if (!repo.rootAvailable()) {
      return false;
    }
    const hasRawRoot: boolean = vault.rootPath.length > 0 && fileIo.accessSync(vault.rootPath);
    const tempDir: string = `${this.context.cacheDir}/restore_${Date.now()}`;
    const stashDir: string = `${this.context.cacheDir}/stash_${Date.now()}`;
    fileIo.mkdirSync(tempDir, true);
    /** false = stash 内仍可能保有仓库内容的唯一副本，外层 finally 绝不能删除。 */
    let stashConsumed: boolean = false;
    try {
      await ZipTransfer.decompressFromFile(backupFile, tempDir);
      const extractedRoot: string = this.resolveImportRoot(tempDir);
      if (!hasRawRoot) {
        // Documents/自选目录仓库：先写回全部解压文件并重扫索引（不粗暴清空用户目录）。
        await this.writeDirectoryIntoRepo(extractedRoot, '', repo);
        await NoteDao.removeByVault(this.context, vault.id);
        await this.scanVault(vault);
        stashConsumed = true;
        return true;
      }
      // 现行内容先整体挪进 stash 再拷入备份内容：恢复中途失败可原样搬回。
      // 旧实现"先清空后拷贝"一旦失败会把仓库留在半空状态（数据丢失）。
      fileIo.mkdirSync(stashDir, true);
      let restored: boolean = false;
      // stash 搬移本身也可能中途失败：必须在内层保护之内，失败同样触发回滚，
      // 且此时只做搬回合并、不能先清空仓库（未搬走的文件还留在仓库里）。
      let stashMoveDone: boolean = false;
      try {
        this.moveDirectoryContent(vault.rootPath, stashDir);
        stashMoveDone = true;
        this.copyDirectoryContent(extractedRoot, vault.rootPath);
        await NoteDao.removeByVault(this.context, vault.id);
        await this.scanVault(vault);
        restored = true;
        stashConsumed = true;
      } finally {
        if (!restored) {
          LOG.warn('restore backup failed, rolling back vault content from stash');
          stashConsumed = this.rollbackStashIntoVault(vault.rootPath, stashDir, stashMoveDone);
        }
      }
      return restored;
    } catch (error) {
      LOG.error('restore backup failed');
      return false;
    } finally {
      this.removeDirectory(tempDir);
      // 回滚失败时保留 stash 供人工恢复：删除它等于销毁仓库唯一副本。
      if (stashConsumed) {
        this.removeDirectory(stashDir);
      } else {
        LOG.error(`stash kept for manual recovery: ${stashDir}`);
      }
    }
  }

  /**
   * 恢复失败后把 stash 中的原仓库内容搬回。
   * stashMoveDone=false（搬移中途失败）：只合并搬回——未搬走的文件仍在仓库里，
   * 先清空会把它们销毁；stashMoveDone=true（备份拷入阶段失败）：仓库里是
   * 残缺备份内容，须清空后整体搬回。任何一步失败返回 false，stash 保留。
   */
  private rollbackStashIntoVault(rootPath: string, stashDir: string, stashMoveDone: boolean): boolean {
    try {
      if (stashMoveDone) {
        this.removeDirectoryContent(rootPath);
      }
      this.moveDirectoryContent(stashDir, rootPath);
      return true;
    } catch (error) {
      LOG.error('rollback from stash failed, stash kept for manual recovery');
      return false;
    }
  }

  private async writeDirectoryIntoRepo(srcDir: string, relPrefix: string, repo: RepoFs): Promise<void> {
    const entries: string[] = fileIo.listFileSync(srcDir);
    for (const name of entries) {
      const srcPath: string = `${srcDir}/${name}`;
      const relPath: string = relPrefix.length === 0 ? name : `${relPrefix}/${name}`;
      const stat: fileIo.Stat = fileIo.statSync(srcPath);
      if (stat.isDirectory()) {
        repo.mkdir(relPath, true);
        await this.writeDirectoryIntoRepo(srcPath, relPath, repo);
      } else {
        const f: fileIo.File = fileIo.openSync(srcPath, fileIo.OpenMode.READ_ONLY);
        try {
          const buf: ArrayBuffer = new ArrayBuffer(stat.size);
          let offset: number = 0;
          while (offset < stat.size) {
            const read: number = fileIo.readSync(f.fd, buf, { offset: offset, length: stat.size - offset });
            if (read <= 0) {
              break;
            }
            offset += read;
          }
          const payload: ArrayBuffer = offset === stat.size ? buf : buf.slice(0, offset);
          await repo.writeBytes(relPath, payload);
        } finally {
          fileIo.closeSync(f);
        }
      }
    }
  }

  private copyDirectoryContent(srcDir: string, dstDir: string): void {
    if (!fileIo.accessSync(dstDir)) {
      fileIo.mkdirSync(dstDir, true);
    }
    const names: string[] = fileIo.listFileSync(srcDir);
    for (const name of names) {
      const sFull: string = `${srcDir}/${name}`;
      const dFull: string = `${dstDir}/${name}`;
      if (fileIo.statSync(sFull).isDirectory()) {
        this.copyDirectoryContent(sFull, dFull);
      } else {
        fileIo.copyFileSync(sFull, dFull);
      }
    }
  }

  /** 把 srcDir 全部内容移动到 dstDir：rename 优先（同卷瞬时完成），失败退化为拷贝+删除。 */
  private moveDirectoryContent(srcDir: string, dstDir: string): void {
    if (!fileIo.accessSync(srcDir)) {
      return;
    }
    if (!fileIo.accessSync(dstDir)) {
      fileIo.mkdirSync(dstDir, true);
    }
    const names: string[] = fileIo.listFileSync(srcDir);
    for (const name of names) {
      const sFull: string = `${srcDir}/${name}`;
      const dFull: string = `${dstDir}/${name}`;
      if (!fileIo.statSync(sFull).isDirectory()) {
        try {
          fileIo.renameSync(sFull, dFull);
        } catch (error) {
          fileIo.copyFileSync(sFull, dFull);
          fileIo.unlinkSync(sFull);
        }
        continue;
      }
      try {
        fileIo.renameSync(sFull, dFull);
      } catch (error) {
        this.copyDirectoryContent(sFull, dFull);
        this.removeDirectory(sFull);
      }
    }
  }

  /**
   * 删除仓库：清理索引与元数据；仅沙箱/公共目录仓库连同磁盘目录一起删除。
   * 用户自选目录仓库只从应用中移除，绝不删除用户磁盘上的原始文件（目录由用户自行管理）。
   */
  public async deleteVault(vault: VaultInfo): Promise<void> {
    await NoteDao.removeByVault(this.context, vault.id);
    await SyncStateDao.clear(this.context, vault.id);
    await VaultDao.remove(this.context, vault.id);
    if (vault.locationType !== 'userDir' && vault.rootPath.length > 0) {
      this.removeDirectory(vault.rootPath);
    }
    LOG.info(`deleted vault ${vault.name} (locationType=${vault.locationType})`);
  }

  /** 单遍扫描构建仓库快照（路径仓库走 TaskPool 离主线程，URI 仓库分片让帧）。 */
  public async buildSnapshot(vault: VaultInfo): Promise<VaultTreeSnapshot> {
    const repo: RepoFs = this.repo(vault);
    if (!repo.rootAvailable()) {
      return new VaultTreeSnapshot();
    }
    const rootPath: string = repo.getRootPath();
    const entries: ScannedEntry[] = rootPath.length > 0
      ? await VaultTreeScanner.scanPathOffThread(rootPath, true, 64)
      : await VaultTreeScanner.scanRepoChunked(repo, true, 64);
    return VaultTreeScanner.buildSnapshotFromEntries(entries);
  }

  /** 构建仓库文件树。 */
  public async buildTree(vault: VaultInfo): Promise<FileNode[]> {
    const snapshot: VaultTreeSnapshot = await this.buildSnapshot(vault);
    return snapshot.tree;
  }

  /** 读取笔记内容。 */
  public async readNote(vault: VaultInfo, relativePath: string): Promise<string> {
    return this.repo(vault).readText(relativePath);
  }

  /** 原子写入笔记内容。 */
  public async writeNote(vault: VaultInfo, relativePath: string, content: string): Promise<void> {
    const repo: RepoFs = this.repo(vault);
    // 覆盖前保留历史快照（本地文件历史；仅沙箱仓库支持）。
    if (vault.locationType !== 'userDir' && repo.exists(relativePath)) {
      await FileHistory.snapshot(this.context, vault, relativePath);
    }
    await repo.writeText(relativePath, content);
    await VaultDao.touch(this.context, vault.id);
  }

  /**
   * 清理同路径原子写崩溃残留的 `<path>.tmp`（正常路径由 rename 消费不留残留；
   * 残留对笔记索引与双向同步均不可见，仅在删除/搬移主文件时随主文件一并清掉）。
   */
  private removeStaleTempFile(absolute: string): void {
    const tempPath: string = `${absolute}.tmp`;
    if (fileIo.accessSync(tempPath)) {
      try {
        fileIo.unlinkSync(tempPath);
      } catch (_ignored) {
        // 清理失败不阻断主流程；残留下次写入自愈
      }
    }
  }

  /** 在仓库内创建目录（已存在时返回 false）。 */
  public async createFolder(vault: VaultInfo, relativePath: string): Promise<boolean> {
    const trimmed: string = VaultPath.normalize(relativePath);
    if (trimmed.length === 0) {
      return false;
    }
    const repo: RepoFs = this.repo(vault);
    if (repo.exists(trimmed)) {
      return false;
    }
    repo.mkdir(trimmed, true);
    await VaultDao.touch(this.context, vault.id);
    return true;
  }

  /**
   * 删除笔记：移入 .trash 回收站。
   * 文件名加时间戳前缀，避免同名笔记互相覆盖；返回回收站内相对路径。
   */
  public async trashNote(vault: VaultInfo, relativePath: string): Promise<string> {
    const repo: RepoFs = this.repo(vault);
    if (!repo.exists(relativePath)) {
      return '';
    }
    const trashRel: string = this.moveFileToTrashDir(repo, relativePath, VaultPath.basename(relativePath));
    await NoteDao.removeByPath(this.context, vault.id, relativePath);
    await VaultDao.touch(this.context, vault.id);
    return trashRel;
  }

  /**
   * 删除文件夹：把目录内全部可见文件移入 .trash 回收站并移除该目录（含索引记录清理）。
   * 返回结果包含是否执行成功及被移入回收站的相对文件路径集合。
   */
  public async trashFolder(vault: VaultInfo, relativeDir: string): Promise<TrashFolderResult> {
    const result: TrashFolderResult = new TrashFolderResult();
    const trimmed: string = VaultPath.normalize(relativeDir).replace(/\/+$/, '');
    if (trimmed.length === 0 || trimmed === '.' || trimmed === VaultManager.TRASH_DIR ||
      trimmed.startsWith(`${VaultManager.TRASH_DIR}/`) || trimmed.split('/').includes('..')) {
      return result;
    }
    const repo: RepoFs = this.repo(vault);
    const meta = repo.stat(trimmed);
    if (meta === null || !meta.isDir) {
      return result;
    }
    const files: string[] = repo.listFilesRecursive(trimmed, 64);
    for (const file of files) {
      if (repo.exists(file)) {
        const trashRel: string = this.moveFileToTrashDir(repo, file, VaultPath.basename(file));
        const record: TrashMoveRecord = new TrashMoveRecord();
        record.trashPath = trashRel;
        record.originalPath = file;
        result.moves.push(record);
      }
      await NoteDao.removeByPath(this.context, vault.id, file);
    }
    this.removeRepoDirRecursive(repo, trimmed);
    await VaultDao.touch(this.context, vault.id);
    result.ok = true;
    result.files = files;
    return result;
  }

  /** 递归删除仓库内目录（先清空后删目录）。 */
  private removeRepoDirRecursive(repo: RepoFs, rel: string): void {
    const entries: FsMeta[] = repo.list(rel);
    for (const entry of entries) {
      if (entry.isDir) {
        this.removeRepoDirRecursive(repo, entry.relPath);
      } else {
        repo.remove(entry.relPath);
      }
    }
    repo.removeDir(rel);
  }

  /** 把单个相对路径文件改名移入 .trash 回收站，返回回收站相对路径。 */
  private moveFileToTrashDir(repo: RepoFs, relativePath: string, basename: string): string {
    const trashDir: string = VaultManager.TRASH_DIR;
    if (!repo.exists(trashDir)) {
      repo.mkdir(trashDir, true);
    }
    // 时间戳前缀防同名覆盖；同一毫秒内连续删除同名文件（批量删除）时
    // 追加序号，避免 rename 静默覆盖先删的那份。
    let name: string = `${Date.now()}_${basename}`;
    let suffix: number = 1;
    while (repo.exists(`${trashDir}/${name}`)) {
      name = `${Date.now()}_${suffix}_${basename}`;
      suffix++;
    }
    repo.rename(relativePath, `${trashDir}/${name}`);
    return `${trashDir}/${name}`;
  }

  /** 从回收站恢复笔记到仓库根目录，返回恢复后的相对路径。 */
  public async restoreNote(vault: VaultInfo, trashRelativePath: string): Promise<string> {
    const repo: RepoFs = this.repo(vault);
    if (!repo.exists(trashRelativePath)) {
      return '';
    }
    const restored: string = VaultManager.uniqueRestoredName(repo,
      VaultManager.stripTrashStamp(VaultPath.basename(trashRelativePath)));
    repo.rename(trashRelativePath, restored);
    await this.refreshNote(vault, restored);
    await VaultDao.touch(this.context, vault.id);
    return restored;
  }

  /**
   * 从回收站把笔记恢复到原相对路径（撤销删除用；父目录不存在时重建）。
   * 目标同名已存在时在原目录内追加序号，避免覆盖；返回恢复后的相对路径。
   */
  public async restoreNoteTo(vault: VaultInfo, trashRelativePath: string,
    originalRelativePath: string): Promise<string> {
    const repo: RepoFs = this.repo(vault);
    if (!repo.exists(trashRelativePath)) {
      return '';
    }
    const normalized: string = VaultPath.normalize(originalRelativePath);
    if (normalized.length === 0 || normalized === '.' || normalized === VaultManager.TRASH_DIR ||
      normalized.startsWith(`${VaultManager.TRASH_DIR}/`) || normalized.split('/').includes('..')) {
      return '';
    }
    const lastSlash: number = normalized.lastIndexOf('/');
    if (lastSlash > 0) {
      const parentRel: string = normalized.substring(0, lastSlash);
      if (!repo.exists(parentRel)) {
        repo.mkdir(parentRel, true);
      }
    }
    const target: string = VaultManager.uniqueRestoredName(repo, normalized);
    repo.rename(trashRelativePath, target);
    await this.refreshNote(vault, target);
    await VaultDao.touch(this.context, vault.id);
    return target;
  }

  /** 清空回收站：删除 .trash 下所有内容，返回删除的文件数。 */
  public async emptyTrash(vault: VaultInfo): Promise<number> {
    const repo: RepoFs = this.repo(vault);
    if (!repo.exists(VaultManager.TRASH_DIR)) {
      return 0;
    }
    const metas: FsMeta[] = repo.list(VaultManager.TRASH_DIR);
    let removed: number = 0;
    for (const meta of metas) {
      if (meta.isDir) {
        this.removeRepoDirRecursive(repo, meta.relPath);
      } else {
        repo.remove(meta.relPath);
      }
      removed++;
    }
    await VaultDao.touch(this.context, vault.id);
    return removed;
  }

  /** 列出回收站内的文件相对路径。 */
  public async listTrash(vault: VaultInfo): Promise<string[]> {
    const repo: RepoFs = this.repo(vault);
    const items: string[] = [];
    if (!repo.exists(VaultManager.TRASH_DIR)) {
      return items;
    }
    const metas: FsMeta[] = repo.list(VaultManager.TRASH_DIR);
    for (const meta of metas) {
      items.push(meta.relPath);
    }
    return items;
  }

  /**
   * 重命名笔记（保持笔记主键不变）。
   * 只改文件与 note 表路径，双链正文重写由上层（视图模型）驱动。
   */
  public async renameNote(vault: VaultInfo, relativePath: string,
    newRelativePath: string): Promise<boolean> {
    return this.relocateNote(vault, relativePath, newRelativePath);
  }

  /**
   * 移动笔记到目标目录（保持笔记主键不变）。
   * 仓库内 wiki 链接按文件名解析，移动目录不影响既有链接，无需重写正文。
   */
  public async moveNote(vault: VaultInfo, relativePath: string,
    newRelativePath: string): Promise<boolean> {
    return this.relocateNote(vault, relativePath, newRelativePath);
  }

  /** 解析仓库附件存储目录：优先使用已存在的 attachments / attachment，否则新建 attachments。 */
  public static resolveAttachmentDir(vaultRoot: string): string {
    const pluralAbs: string = VaultPath.absolute(vaultRoot, VaultManager.ATTACHMENT_DIR);
    if (fileIo.accessSync(pluralAbs)) {
      return VaultManager.ATTACHMENT_DIR;
    }
    const singularAbs: string = VaultPath.absolute(vaultRoot, 'attachment');
    if (fileIo.accessSync(singularAbs)) {
      return 'attachment';
    }
    return VaultManager.ATTACHMENT_DIR;
  }

  /** 把图片二进制写入仓库附件目录，返回相对路径。 */
  public async importImageBuffer(vault: VaultInfo, data: ArrayBuffer,
    extension: string): Promise<string> {
    const repo: RepoFs = this.repo(vault);
    const attachDir: string = VaultManager.ATTACHMENT_DIR;
    if (!repo.exists(attachDir)) {
      repo.mkdir(attachDir, true);
    }
    let ext: string = extension.trim().toLowerCase();
    if (ext.startsWith('.')) {
      ext = ext.substring(1);
    }
    const suffix: string = ext.length > 0 ? `.${ext}` : '.png';
    const name: string = `${Date.now()}_${Math.floor(Math.random() * 100000)}${suffix}`;
    await repo.writeBytes(`${attachDir}/${name}`, data);
    await VaultDao.touch(this.context, vault.id);
    return `${attachDir}/${name}`;
  }

  /** 从 uri 读取全部二进制（供附件/图片导入落到用户目录仓库）。 */
  private readUriBytes(uri: string): ArrayBuffer {
    const file = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
    try {
      const s: fileIo.Stat = fileIo.statSync(file.fd);
      const size: number = s.size > 0 ? s.size : 0;
      const buf: ArrayBuffer = new ArrayBuffer(size);
      let offset: number = 0;
      while (offset < size) {
        const read: number = fileIo.readSync(file.fd, buf, { offset: offset, length: size - offset });
        if (read <= 0) {
          break;
        }
        offset += read;
      }
      return buf;
    } finally {
      fileIo.closeSync(file);
    }
  }

  /** 导入附件（图片 / PDF / DOCX 等）到附件目录，返回仓库相对路径。 */
  public async importAttachment(vault: VaultInfo, sourceUri: string,
    extension: string, preferredName: string = ''): Promise<string> {
    const repo: RepoFs = this.repo(vault);
    const attachDir: string = VaultManager.ATTACHMENT_DIR;
    if (!repo.exists(attachDir)) {
      repo.mkdir(attachDir, true);
    }
    let ext: string = extension.trim().toLowerCase();
    if (ext.startsWith('.')) {
      ext = ext.substring(1);
    }
    const suffix: string = ext.length > 0 ? `.${ext}` : '';
    const cleanedPref: string = preferredName.trim().replace(/[/\\:*?"<>|]/g, '_');
    let relTarget: string = `${attachDir}/${Date.now()}_${Math.floor(Math.random() * 100000)}${suffix}`;
    if (cleanedPref.length > 0 && cleanedPref !== '.' && cleanedPref !== '..') {
      const candidateName: string = cleanedPref.includes('.') ? cleanedPref : `${cleanedPref}${suffix}`;
      relTarget = VaultManager.uniqueRestoredName(repo, `${attachDir}/${candidateName}`);
    }
    try {
      const bytes: ArrayBuffer = this.readUriBytes(sourceUri);
      await repo.writeBytes(relTarget, bytes);
    } catch (error) {
      const err = error as BusinessError;
      LOG.error(`import attachment failed, code=${err.code}, message=${err.message}`);
      return '';
    }
    await VaultDao.touch(this.context, vault.id);
    return relTarget;
  }

  /** 列出仓库内全部可见文件的相对路径（直接跳过隐藏目录，避免遍历 .history/.trash）。 */
  public async listVaultFiles(vault: VaultInfo): Promise<string[]> {
    return this.repo(vault).listFilesRecursive('', 64, true)
      .filter((path: string): boolean => !VaultPath.isHiddenPath(path));
  }

  /** 读取文件的修改时间与大小（检测外部改动）。 */
  public statFile(vault: VaultInfo, relativePath: string): FileStatInfo | null {
    const meta = this.repo(vault).stat(relativePath);
    if (meta === null) {
      return null;
    }
    const info: FileStatInfo = new FileStatInfo();
    info.mtime = meta.mtime;
    info.size = meta.size;
    return info;
  }

  /** 列出模板文件（支持配置目录或 Obsidian 自动探测，递归扫描 Markdown 文件）。 */
  public async listTemplates(vault: VaultInfo, folder?: string): Promise<string[]> {
    const repo: RepoFs = this.repo(vault);
    const effectiveFolder: string = folder !== undefined && folder.trim().length > 0
      ? TemplateStorage.sanitizeFolder(folder)
      : TemplateStorage.resolve(vault).folder;
    const meta = repo.stat(effectiveFolder);
    if (meta === null || !meta.isDir) {
      return [];
    }
    const allFiles: string[] = repo.listFilesRecursive(effectiveFolder, 64, true);
    const templates: string[] = [];
    for (const path of allFiles) {
      if (VaultPath.isHiddenPath(path)) {
        continue;
      }
      if (VaultPath.isMarkdown(path)) {
        templates.push(path);
      }
    }
    templates.sort();
    return templates;
  }

  /** 在模板目录内新建模板文件（不覆盖已有同名模板），返回新建的相对路径，失败或重名返回空串。 */
  public async createTemplate(vault: VaultInfo, name: string, content: string,
    folder?: string): Promise<string> {
    const repo: RepoFs = this.repo(vault);
    let cleaned: string = name.trim().replace(/[/\\:*?"<>|]/g, '_');
    if (cleaned.toLowerCase().endsWith('.md')) {
      cleaned = cleaned.substring(0, cleaned.length - 3).trim();
    } else if (cleaned.toLowerCase().endsWith('.markdown')) {
      cleaned = cleaned.substring(0, cleaned.length - 9).trim();
    }
    if (cleaned.length === 0 || cleaned === '.' || cleaned === '..') {
      return '';
    }
    const effectiveFolder: string = folder !== undefined && folder.trim().length > 0
      ? TemplateStorage.sanitizeFolder(folder)
      : TemplateStorage.resolve(vault).folder;
    const relPath: string = `${effectiveFolder}/${cleaned}.md`;
    if (repo.exists(relPath)) {
      return '';
    }
    await this.writeNote(vault, relPath, content);
    await this.refreshNote(vault, relPath);
    return relPath;
  }

  /** 向模板目录导入预置常用模板（跳过已存在文件，绝不覆盖用户模板），返回新导入数量。 */
  public async installPresetTemplates(vault: VaultInfo, folder?: string): Promise<number> {
    const repo: RepoFs = this.repo(vault);
    const effectiveFolder: string = folder !== undefined && folder.trim().length > 0
      ? TemplateStorage.sanitizeFolder(folder)
      : TemplateStorage.resolve(vault).folder;
    if (!repo.exists(effectiveFolder)) {
      repo.mkdir(effectiveFolder, true);
    }
    const presets: TemplatePreset[] = TemplateEngine.presetTemplates();
    let installed: number = 0;
    for (const preset of presets) {
      const relPath: string = `${effectiveFolder}/${preset.fileName}`;
      if (repo.exists(relPath)) {
        continue;
      }
      await this.writeNote(vault, relPath, preset.content);
      await this.refreshNote(vault, relPath);
      installed++;
    }
    return installed;
  }

  /** 为新笔记生成不与现有文件冲突的唯一相对路径（支持可选子目录）。 */
  public uniqueNotePath(vault: VaultInfo, baseTitle: string, folder: string = ''): string {
    let stem: string = baseTitle.trim().replace(/[/\\:*?"<>|]/g, '_');
    if (stem.toLowerCase().endsWith('.md')) {
      stem = stem.substring(0, stem.length - 3).trim();
    } else if (stem.toLowerCase().endsWith('.markdown')) {
      stem = stem.substring(0, stem.length - 9).trim();
    }
    if (stem.length === 0 || stem === '.' || stem === '..') {
      stem = '未命名';
    }
    const cleanFolder: string = VaultPath.normalize(folder).replace(/\/+$/, '');
    const relCandidate: string = cleanFolder.length > 0 ? `${cleanFolder}/${stem}.md` : `${stem}.md`;
    if (vault.rootPath.length === 0) {
      return relCandidate;
    }
    return VaultManager.uniqueRestoredName(this.repo(vault), relCandidate);
  }

  /** 读取模板内容。 */
  public async readTemplate(vault: VaultInfo, relativePath: string): Promise<string> {
    return this.repo(vault).readText(relativePath);
  }

  /** 移动 / 重命名笔记的公共实现：改文件 + 更新 note 表路径（主键不变）。 */
  private async relocateNote(vault: VaultInfo, relativePath: string,
    newRelativePath: string): Promise<boolean> {
    const repo: RepoFs = this.repo(vault);
    if (!repo.exists(relativePath) || relativePath === newRelativePath) {
      return false;
    }
    if (repo.exists(newRelativePath)) {
      return false;
    }
    const dir: string = VaultPath.dirname(newRelativePath);
    if (dir.length > 0 && !repo.exists(dir)) {
      repo.mkdir(dir, true);
    }
    repo.rename(relativePath, newRelativePath);
    if (vault.locationType !== 'userDir') {
      this.removeStaleTempFile(VaultPath.absolute(vault.rootPath, relativePath));
    }
    await NoteDao.updatePath(this.context, vault.id, relativePath, newRelativePath,
      VaultPath.basenameWithoutExt(newRelativePath));
    await this.refreshNote(vault, newRelativePath);
    await VaultDao.touch(this.context, vault.id);
    return true;
  }

  /** 去掉回收站文件名的时间戳（及同毫秒防重名附加的序号）前缀。 */
  private static stripTrashStamp(name: string): string {
    let rest: string = name;
    let stampDigits: number = 0;
    // 最多剥离两段纯数字前缀：时间戳 + 同毫秒防重名序号。
    for (let round = 0; round < 2; round++) {
      // 第二段序号仅在第一段确实是 13 位 Date.now() 时间戳时才剥离，
      // 否则 `2024_年度总结.md` 这类自带数字前缀的文件名会被误伤。
      if (round === 1 && stampDigits !== 13) {
        return rest;
      }
      const index: number = rest.indexOf('_');
      if (index <= 0) {
        return rest;
      }
      const prefix: string = rest.substring(0, index);
      for (let i = 0; i < prefix.length; i++) {
        const code: number = prefix.charCodeAt(i);
        if (code < 48 || code > 57) {
          return rest;
        }
      }
      if (round === 0) {
        stampDigits = prefix.length;
      }
      rest = rest.substring(index + 1);
    }
    return rest;
  }

  /** 恢复时若目标同名已存在，追加序号避免覆盖。 */
  private static uniqueRestoredName(repo: RepoFs, name: string): string {
    if (!repo.exists(name)) {
      return name;
    }
    const dot: number = name.lastIndexOf('.');
    const stem: string = dot > 0 ? name.substring(0, dot) : name;
    const ext: string = dot > 0 ? name.substring(dot) : '';
    for (let i = 1; i < 100; i++) {
      const candidate: string = `${stem}-${i}${ext}`;
      if (!repo.exists(candidate)) {
        return candidate;
      }
    }
    return `${stem}-${Date.now()}${ext}`;
  }

  /**
   * 增量扫描仓库并刷新笔记元数据索引，返回本次索引到的笔记数量。
   * 改进：① 单遍离主线程/分片扫描并跳过隐藏目录；② 差异更新（不先清空整表，中途被杀不丢索引）；
   * ③ 未变化文件（mtime+size 相同且已有 hash）跳过 sha256 重算；④ 按 12ms 时间预算让帧防冻屏。
   */
  public async scanVault(vault: VaultInfo): Promise<number> {
    const repo: RepoFs = this.repo(vault);
    if (!repo.rootAvailable()) {
      LOG.warn(`scan skipped, vault root unavailable: ${vault.name}`);
      return 0;
    }
    const snapshot: VaultTreeSnapshot = await this.buildSnapshot(vault);
    const existing: NoteRow[] = await NoteDao.listByVault(this.context, vault.id);
    const known: Map<string, NoteRow> = new Map<string, NoteRow>();
    for (const row of existing) {
      known.set(row.path, row);
    }
    const seenPaths: Set<string> = new Set<string>();
    const rootPath: string = repo.getRootPath();
    let count: number = 0;
    let lastYieldMs: number = Date.now();
    for (const relative of snapshot.files) {
      if (!VaultPath.isMarkdown(relative) || VaultPath.isHiddenPath(relative) ||
        relative === 'conflicts' || relative.startsWith('conflicts/')) {
        continue;
      }
      seenPaths.add(relative);
      try {
        const meta: FsMeta | undefined = snapshot.stats.get(relative);
        if (meta === undefined) {
          continue;
        }
        const prev: NoteRow | undefined = known.get(relative);
        if (prev !== undefined && prev.mtime === meta.mtime && prev.size === meta.size && prev.hash.length > 0) {
          count++;
          continue;
        }
        const row: NoteRow = new NoteRow();
        row.vaultId = vault.id;
        row.path = relative;
        row.ext = VaultPath.extension(relative);
        row.title = VaultPath.basenameWithoutExt(relative);
        row.mtime = meta.mtime;
        row.size = meta.size;
        row.hash = rootPath.length > 0 ? await this.hashFile(repo.locate(relative)) : '';
        await NoteDao.upsert(this.context, row);
        count++;
      } catch (error) {
        LOG.warn(`scan skip file (may be deleted concurrently): ${relative}`);
      }
      if (Date.now() - lastYieldMs >= 12) {
        await VaultTreeScanner.yieldToUi();
        lastYieldMs = Date.now();
      }
    }
    for (const row of existing) {
      if (!seenPaths.has(row.path) || VaultPath.isHiddenPath(row.path) ||
        row.path === 'conflicts' || row.path.startsWith('conflicts/')) {
        await NoteDao.removeByPath(this.context, vault.id, row.path);
      }
    }
    await VaultDao.touch(this.context, vault.id);
    LOG.info(`scanned vault ${vault.name}, ${count} notes`);
    return count;
  }

  /** 刷新单篇笔记的元数据（保存后调用）。 */
  public async refreshNote(vault: VaultInfo, relativePath: string): Promise<NoteRow | null> {
    const repo: RepoFs = this.repo(vault);
    const meta = repo.stat(relativePath);
    if (meta === null) {
      return null;
    }
    const row: NoteRow = new NoteRow();
    row.vaultId = vault.id;
    row.path = relativePath;
    row.ext = VaultPath.extension(relativePath);
    row.title = VaultPath.basenameWithoutExt(relativePath);
    row.mtime = meta.mtime;
    row.size = meta.size;
    row.hash = await this.hashFile(repo.locate(relativePath));
    row.id = await NoteDao.upsert(this.context, row);
    return row;
  }

  private async hashFile(absolutePath: string): Promise<string> {
    try {
      return await hash.hash(absolutePath, 'sha256');
    } catch (error) {
      LOG.warn(`hash failed for ${absolutePath}`);
      return '';
    }
  }

  private ensureVaultsRoot(): void {
    if (!fileIo.accessSync(this.vaultsRoot)) {
      fileIo.mkdirSync(this.vaultsRoot, true);
    }
  }

  /** 解压后若根目录下只有一个非隐藏子目录（忽略 __MACOSX），则以该子目录作为仓库根。 */
  private resolveImportRoot(root: string): string {
    const names: string[] = fileIo.listFileSync(root);
    const realEntries: string[] = [];
    for (const name of names) {
      if (name !== '__MACOSX') {
        realEntries.push(name);
      }
    }
    if (realEntries.length !== 1) {
      return root;
    }
    const only: string = realEntries[0];
    if (only.startsWith('.')) {
      return root;
    }
    const full: string = `${root}/${only}`;
    if (fileIo.accessSync(full) && fileIo.statSync(full).isDirectory()) {
      return full;
    }
    return root;
  }

  private removeDirectory(path: string): void {
    if (path.length === 0 || !fileIo.accessSync(path)) {
      return;
    }
    this.removeDirectoryContent(path);
    fileIo.rmdirSync(path);
  }

  private removeDirectoryContent(dir: string): void {
    const names: string[] = fileIo.listFileSync(dir);
    for (const name of names) {
      const full: string = `${dir}/${name}`;
      if (fileIo.statSync(full).isDirectory()) {
        this.removeDirectoryContent(full);
        fileIo.rmdirSync(full);
      } else {
        fileIo.unlinkSync(full);
      }
    }
  }

  /** 基于 RepoFs 递归构建文件树（忽略隐藏条目）。 */
  private buildChildrenRepo(repo: RepoFs, relativePath: string): FileNode[] {
    const nodes: FileNode[] = [];
    const metas: FsMeta[] = repo.list(relativePath);
    metas.sort((a: FsMeta, b: FsMeta): number => a.name < b.name ? -1 : (a.name > b.name ? 1 : 0));
    for (const meta of metas) {
      if (meta.name.startsWith('.')) {
        continue;
      }
      const node: FileNode = new FileNode();
      node.name = meta.name;
      node.path = meta.relPath;
      node.isDir = meta.isDir;
      node.size = meta.size;
      node.mtime = meta.mtime;
      if (meta.isDir) {
        node.children = this.buildChildrenRepo(repo, meta.relPath);
      }
      nodes.push(node);
    }
    return nodes;
  }

  /**
   * 列出指定相对目录下的直接可见子目录相对路径（忽略隐藏与 conflicts 目录）。
   */
  public listDirectFolders(vault: VaultInfo, relativeDir: string = ''): string[] {
    const out: string[] = [];
    try {
      const metas: FsMeta[] = this.repo(vault).list(relativeDir);
      for (const meta of metas) {
        if (!meta.isDir || meta.name.startsWith('.') || meta.relPath === 'conflicts') {
          continue;
        }
        out.push(meta.relPath);
      }
    } catch (_ignored) {
      // 目录不存在或权限异常时返回空数组
    }
    out.sort();
    return out;
  }

  /**
   * 列出指定相对目录下的直接文件名（用于写入前磁盘级防重名校验，避免漏检未索引文件）。
   */
  public listDirectFilePaths(vault: VaultInfo, relativeDir: string = ''): string[] {
    const out: string[] = [];
    try {
      const metas: FsMeta[] = this.repo(vault).list(relativeDir);
      for (const meta of metas) {
        if (!meta.isDir) {
          out.push(meta.relPath);
        }
      }
    } catch (_ignored) {
      // 目录尚未创建时视为无冲突文件
    }
    return out;
  }

  /** 外部 Markdown 文件只读上限（10 MB），防止超大非文本文件造成内存溢出。 */
  private static readonly MAX_EXTERNAL_FILE_BYTES: number = 10 * 1024 * 1024;
  private static readonly EXTERNAL_READ_CHUNK: number = 65536;

  /**
   * 按只读文件描述符从外部 URI 读取 UTF-8 文本及元信息（总字节数、是否因超限被截断）；
   * 失败返回 null，空文件返回 text=''。全程不改动外部原文件。
   */
  public static readUriTextDetailed(uri: string): ExternalTextReadResult | null {
    const trimmed: string = uri.trim();
    if (trimmed.length === 0) {
      return null;
    }
    let file: fileIo.File | undefined = undefined;
    try {
      file = fileIo.openSync(trimmed, fileIo.OpenMode.READ_ONLY);
      let fileSize: number = -1;
      try {
        fileSize = fileIo.statSync(file.fd).size;
      } catch (_ignored) {
        fileSize = -1;
      }
      const buffer: ArrayBuffer = new ArrayBuffer(VaultManager.EXTERNAL_READ_CHUNK);
      const decoder: util.TextDecoder = util.TextDecoder.create('utf-8', { ignoreBOM: false });
      const parts: string[] = [];
      let total: number = 0;
      let hitLimit: boolean = false;
      while (total < VaultManager.MAX_EXTERNAL_FILE_BYTES) {
        const readBytes: number = fileIo.readSync(file.fd, buffer);
        if (readBytes <= 0) {
          break;
        }
        total += readBytes;
        const slice: Uint8Array = new Uint8Array(buffer, 0, readBytes);
        const chunk: string = decoder.decodeToString(slice, { stream: true });
        if (chunk.length > 0) {
          parts.push(chunk);
        }
        if (total >= VaultManager.MAX_EXTERNAL_FILE_BYTES) {
          hitLimit = fileSize > VaultManager.MAX_EXTERNAL_FILE_BYTES || readBytes === VaultManager.EXTERNAL_READ_CHUNK;
          break;
        }
      }
      const tail: string = decoder.decodeToString(new Uint8Array(0), { stream: false });
      if (tail.length > 0) {
        parts.push(tail);
      }
      const res: ExternalTextReadResult = new ExternalTextReadResult();
      res.text = parts.join('');
      res.byteSize = fileSize >= 0 ? fileSize : total;
      res.truncated = hitLimit;
      return res;
    } catch (error) {
      const err = error as BusinessError;
      LOG.error(`read uri text failed, code=${err.code}, message=${err.message}`);
      return null;
    } finally {
      if (file !== undefined) {
        try {
          fileIo.closeSync(file.fd);
        } catch (_ignored) {
          // 忽略关闭异常，避免覆盖正常读结果
        }
      }
    }
  }

  /**
   * 按只读文件描述符从外部 URI 读取 UTF-8 文本；失败返回 null，空文件返回空串。
   * 全程不改动外部原文件，也不隐式写入任何仓库。
   */
  public static readUriText(uri: string): string | null {
    const detailed: ExternalTextReadResult | null = VaultManager.readUriTextDetailed(uri);
    return detailed === null ? null : detailed.text;
  }

  /**
   * 从外部文件 URI 提取文件名（优先调用 FileUri，失败时按路径末段解码兜底）。
   */
  public static extractUriFileName(uri: string): string {
    const trimmed: string = uri.trim();
    if (trimmed.length === 0) {
      return '外部笔记.md';
    }
    try {
      const parsed: fileUri.FileUri = new fileUri.FileUri(trimmed);
      if (parsed.name.length > 0) {
        return parsed.name;
      }
    } catch (_ignored) {
      // content:// / datashare:// 等非标准 URI 退回路径分段解析
    }
    const qMark: number = trimmed.indexOf('?');
    const clean: string = qMark >= 0 ? trimmed.substring(0, qMark) : trimmed;
    const slash: number = clean.lastIndexOf('/');
    const rawName: string = slash >= 0 ? clean.substring(slash + 1) : clean;
    if (rawName.length === 0) {
      return '外部笔记.md';
    }
    try {
      return decodeURIComponent(rawName);
    } catch (_ignored) {
      return rawName;
    }
  }
}

/** 文件状态信息（修改时间与大小，用于检测外部改动）。 */
export class FileStatInfo {
  /** 修改时间（秒）。 */
  mtime: number = 0;
  /** 文件大小（字节）。 */
  size: number = 0;
}

/** 仓库本地 zip 备份快照信息。 */
export class VaultBackupInfo {
  name: string = '';
  path: string = '';
  createdAt: number = 0;
  sizeBytes: number = 0;
}

/** 外部文本 URI 读取结果（附带总字节数与截断标记，供分享详情页透明展示）。 */
export class ExternalTextReadResult {
  text: string = '';
  byteSize: number = 0;
  truncated: boolean = false;
}

/** 单个文件的回收站移动记录：撤销删除时按 originalPath 原路恢复。 */
export class TrashMoveRecord {
  trashPath: string = '';
  originalPath: string = '';
}

/** 删除文件夹结果：成功标志、被移入回收站的相对文件路径集合及可撤销的移动记录。 */
export class TrashFolderResult {
  ok: boolean = false;
  files: string[] = [];
  moves: TrashMoveRecord[] = [];
}
