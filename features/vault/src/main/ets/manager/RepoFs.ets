import { fileIo, fileUri } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '@ohos/common';
import { VaultPath } from './VaultPath';

const LOG: Logger = new Logger('OnionNoteRepoFs');

/** 仓库根位置类型。 */
export enum RepoLocationType {
  SANDBOX = 'sandbox',
  USER_DIR = 'userDir'
}

/** 文件元数据（相对路径 + 大小 + mtime 秒）。 */
export class FsMeta {
  name: string = '';
  relPath: string = '';
  isDir: boolean = false;
  size: number = 0;
  mtime: number = 0;
}

/** 统一的 URI 拼接工具：处理末尾斜杠不一致导致的 `//` 或漏斜杠。 */
export class RepoUri {
  /** 拼接父 uri 与子名，避免出现双斜杠。 */
  public static join(parent: string, child: string): string {
    if (child.length === 0) {
      return parent;
    }
    const base: string = parent.endsWith('/') ? parent.substring(0, parent.length - 1) : parent;
    const useChild: string = child.startsWith('/') ? child.substring(1) : child;
    return `${base}/${useChild}`;
  }

  /**
   * 把目录 uri 转为可读路径文案（去掉 `file://` 前缀并解码百分号转义），
   * 供仓库管理页展示用户自选目录的位置；空串或解析失败时尽量原样返回，不抛异常。
   */
  public static displayPath(uri: string): string {
    let p: string = uri.trim();
    if (p.length === 0) {
      return '';
    }
    if (p.startsWith('file://')) {
      p = p.substring('file://'.length);
    }
    if (!p.startsWith('/')) {
      p = `/${p}`;
    }
    try {
      return decodeURIComponent(p);
    } catch (_e) {
      return p;
    }
  }
}

/**
 * 仓库文件系统抽象：所有操作以「相对仓库根的路径」为参数，
 * 上层（同步引擎 / 仓库管理器 / 视图模型）不感知底层是沙箱路径还是用户 URI。
 *
 * - SandboxRepoFs：绝对路径 + fileIo 路径 API（现有行为）
 * - UriRepoFs：文件 share URI + open→fd→list/fstat→close（用户自选目录）
 */
export abstract class RepoFs {
  /** 判断相对路径是否存在。 */
  public abstract exists(rel: string): boolean;
  /** 读取文件内容为文本；不存在返回空串。 */
  /**
   * 读取文本。契约（两个实现一致）：文件不存在返回空串；其余读取失败（权限/IO）记 warn 后抛出，
   * 交由调用方（收藏/模板/历史/同步均有 try 降级）决定是否继续——避免把「读失败」静默变成空内容，
   * 进而在自动保存时覆盖掉原笔记。
   */
  public abstract readText(rel: string): string;
  /** 原子写入文本（open→write→fsync→rename）；返回是否成功。 */
  public abstract writeText(rel: string, content: string): Promise<void>;
  /** 原子写入二进制。 */
  public abstract writeBytes(rel: string, data: ArrayBuffer): Promise<void>;
  /** 读取文件元数据；不存在返回 null。 */
  public abstract stat(rel: string): FsMeta | null;
  /** 非递归列出目录下条目（只返回名称与是否目录）。 */
  public abstract list(rel: string): FsMeta[];
  /** 递归列出目录下所有文件（相对仓库根的路径）；skipHidden=true 时跳过 `.` 前缀隐藏条目。 */
  public abstract listFilesRecursive(rel: string, maxDepth: number, skipHidden?: boolean): string[];
  /** 可用于真实路径/TaskPool 扫描的根目录绝对路径；纯 URI 仓库无可用真实路径时返回空串。 */
  public getRootPath(): string {
    return '';
  }
  /** 创建目录（recursive 时逐级创建）。 */
  public abstract mkdir(rel: string, recursive: boolean): void;
  /** 删除文件。 */
  public abstract remove(rel: string): void;
  /** 删除目录（递归）。 */
  public abstract removeDir(rel: string): void;
  /** 重命名 / 移动（同一仓库内）。 */
  public abstract rename(fromRel: string, toRel: string): void;
  /** 回写文件修改时间（毫秒）。不支持时静默忽略。 */
  public abstract utimes(rel: string, mtimeMs: number): void;
  /** 复制文件。 */
  public abstract copy(fromRel: string, toRel: string): void;
  /** 把实际节点定位串（沙箱为绝对路径、uri 为 uri 串）交给文件选择器等外部 API 用；仅调试/兼容用途。 */
  public abstract locate(rel: string): string;
  /** 仓库根当下是否可访问（用于「仓库不可用」降级判断）。 */
  public abstract rootAvailable(): boolean;
}

/** 沙箱（应用内）仓库：绝对路径 + fileIo 路径 API。 */
export class SandboxRepoFs extends RepoFs {
  private readonly root: string;

  constructor(root: string) {
    super();
    this.root = root.endsWith('/') ? root.substring(0, root.length - 1) : root;
  }

  private abs(rel: string): string {
    return VaultPath.absolute(this.root, rel);
  }

  public exists(rel: string): boolean {
    try {
      return fileIo.accessSync(this.abs(rel));
    } catch (_e) {
      return false;
    }
  }

  public readText(rel: string): string {
    const p: string = this.abs(rel);
    if (!fileIo.accessSync(p)) {
      return '';
    }
    return fileIo.readTextSync(p);
  }

  public async writeText(rel: string, content: string): Promise<void> {
    this.writeAtomic(rel, (tempPath: string): void => {
      const file = fileIo.openSync(tempPath,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      try {
        fileIo.writeSync(file.fd, content);
        fileIo.fsyncSync(file.fd);
      } finally {
        fileIo.closeSync(file);
      }
    });
  }

  public async writeBytes(rel: string, data: ArrayBuffer): Promise<void> {
    this.writeAtomic(rel, (tempPath: string): void => {
      const file = fileIo.openSync(tempPath,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      try {
        fileIo.writeSync(file.fd, data);
        fileIo.fsyncSync(file.fd);
      } finally {
        fileIo.closeSync(file);
      }
    });
  }

  /**
   * 原子写入：先写同目录 `<target>.tmp` 并 fsync，再 rename 覆盖目标。
   * 在 HarmonyOS `Documents/` 等受限公共目录下 `renameSync` 会返回 -13（EACCES），
   * 此时降级为 `copyFileSync` 覆盖目标并在 finally 中清理临时文件，保证不产生半写入态。
   */
  private writeAtomic(rel: string, writeTemp: (tempPath: string) => void): void {
    const abs: string = this.abs(rel);
    const dir: string = VaultPath.dirname(abs);
    if (dir.length > 0 && !fileIo.accessSync(dir)) {
      fileIo.mkdirSync(dir, true);
    }
    const tempPath: string = `${abs}.tmp`;
    try {
      writeTemp(tempPath);
      try {
        fileIo.renameSync(tempPath, abs);
        return;
      } catch (_e) {
        // Documents/ 等公共目录禁止 renameSync（-13 EACCES），降级为拷贝已完整 fsync 的临时文件
      }
      fileIo.copyFileSync(tempPath, abs);
    } finally {
      try {
        if (fileIo.accessSync(tempPath)) {
          fileIo.unlinkSync(tempPath);
        }
      } catch (_e2) {
        LOG.warn(`sandbox cleanup temp file skipped: ${tempPath}`);
      }
    }
  }

  public stat(rel: string): FsMeta | null {
    const abs: string = this.abs(rel);
    try {
      if (!fileIo.accessSync(abs)) {
        return null;
      }
      const s: fileIo.Stat = fileIo.statSync(abs);
      const meta: FsMeta = new FsMeta();
      meta.name = VaultPath.basename(rel);
      meta.relPath = rel;
      meta.isDir = s.isDirectory();
      meta.size = s.size;
      meta.mtime = s.mtime;
      return meta;
    } catch (_e) {
      return null;
    }
  }

  public list(rel: string): FsMeta[] {
    const abs: string = this.abs(rel);
    const out: FsMeta[] = [];
    if (!fileIo.accessSync(abs)) {
      return out;
    }
    const names: string[] = fileIo.listFileSync(abs);
    for (const name of names) {
      const childRel: string = rel.length === 0 ? name : `${rel}/${name}`;
      const childAbs: string = `${abs}/${name}`;
      try {
        const s: fileIo.Stat = fileIo.statSync(childAbs);
        const meta: FsMeta = new FsMeta();
        meta.name = name;
        meta.relPath = childRel;
        meta.isDir = s.isDirectory();
        meta.size = s.size;
        meta.mtime = s.mtime;
        out.push(meta);
      } catch (_e) {
        // 并发删除跳过
      }
    }
    return out;
  }

  public override getRootPath(): string {
    return this.root;
  }

  public listFilesRecursive(rel: string, maxDepth: number, skipHidden: boolean = false): string[] {
    const out: string[] = [];
    this.walk(this.abs(rel), rel, out, 0, maxDepth, skipHidden);
    return out;
  }

  private walk(absDir: string, relDir: string, out: string[], depth: number, maxDepth: number,
    skipHidden: boolean): void {
    if (depth > maxDepth) {
      return;
    }
    let names: string[] = [];
    try {
      names = fileIo.listFileSync(absDir);
    } catch (_e) {
      return;
    }
    for (const name of names) {
      if (skipHidden && name.startsWith('.')) {
        continue;
      }
      const childAbs: string = `${absDir}/${name}`;
      const childRel: string = relDir.length === 0 ? name : `${relDir}/${name}`;
      let isDir: boolean = false;
      try {
        isDir = fileIo.statSync(childAbs).isDirectory();
      } catch (_e) {
        continue;
      }
      if (isDir) {
        this.walk(childAbs, childRel, out, depth + 1, maxDepth, skipHidden);
      } else {
        out.push(childRel);
      }
    }
  }

  public mkdir(rel: string, recursive: boolean): void {
    const abs: string = this.abs(rel);
    if (!fileIo.accessSync(abs)) {
      fileIo.mkdirSync(abs, recursive);
    }
  }

  public remove(rel: string): void {
    const abs: string = this.abs(rel);
    if (fileIo.accessSync(abs)) {
      fileIo.unlinkSync(abs);
    }
  }

  public removeDir(rel: string): void {
    const abs: string = this.abs(rel);
    if (fileIo.accessSync(abs)) {
      fileIo.rmdirSync(abs);
    }
  }

  public rename(fromRel: string, toRel: string): void {
    const fromAbs: string = this.abs(fromRel);
    const toAbs: string = this.abs(toRel);
    const dir: string = VaultPath.dirname(toAbs);
    if (dir.length > 0 && !fileIo.accessSync(dir)) {
      fileIo.mkdirSync(dir, true);
    }
    try {
      fileIo.renameSync(fromAbs, toAbs);
    } catch (_e) {
      // Documents/ 等公共目录禁止 renameSync（-13 EACCES），退化为拷贝后删除
      const isDir: boolean = fileIo.statSync(fromAbs).isDirectory();
      if (isDir) {
        this.moveDirFallback(fromAbs, toAbs);
      } else {
        fileIo.copyFileSync(fromAbs, toAbs);
        fileIo.unlinkSync(fromAbs);
      }
    }
  }

  private moveDirFallback(srcAbs: string, dstAbs: string): void {
    if (!fileIo.accessSync(dstAbs)) {
      fileIo.mkdirSync(dstAbs, true);
    }
    const names: string[] = fileIo.listFileSync(srcAbs);
    for (const name of names) {
      const s: string = `${srcAbs}/${name}`;
      const d: string = `${dstAbs}/${name}`;
      if (fileIo.statSync(s).isDirectory()) {
        this.moveDirFallback(s, d);
      } else {
        fileIo.copyFileSync(s, d);
        fileIo.unlinkSync(s);
      }
    }
    fileIo.rmdirSync(srcAbs);
  }

  public utimes(rel: string, mtimeMs: number): void {
    if (!Number.isFinite(mtimeMs) || mtimeMs <= 0) {
      return;
    }
    try {
      fileIo.utimes(this.abs(rel), Math.floor(mtimeMs));
    } catch (error) {
      const err = error as BusinessError;
      LOG.warn(`sandbox utimes failed, code=${err.code}, msg=${err.message}, rel=${rel}`);
    }
  }

  public copy(fromRel: string, toRel: string): void {
    const toAbs: string = this.abs(toRel);
    const dir: string = VaultPath.dirname(toAbs);
    if (dir.length > 0 && !fileIo.accessSync(dir)) {
      fileIo.mkdirSync(dir, true);
    }
    fileIo.copyFileSync(this.abs(fromRel), toAbs);
  }

  public locate(rel: string): string {
    return this.abs(rel);
  }

  public rootAvailable(): boolean {
    try {
      return this.root.length > 0 && fileIo.accessSync(this.root);
    } catch (_e) {
      return false;
    }
  }
}

/**
 * 用户自选目录仓库：以文件 share URI 为根，所有操作用 open→fd→list/fstat→close。
 * 说明：本类仅实现本地读写原语；授权（persist/activate）由 Upper 层管理。
 */
export class UriRepoFs extends RepoFs {
  private readonly rootUri: string;
  /** 由 uri 解析出的真实文件系统路径（若可解析且可访问）。 */
  private readonly rootPath: string;
  private readonly pathUsable: boolean;

  constructor(rootUri: string) {
    super();
    this.rootUri = rootUri.endsWith('/') ? rootUri.substring(0, rootUri.length - 1) : rootUri;
    this.rootPath = UriRepoFs.resolvePath(this.rootUri);
    this.pathUsable = UriRepoFs.canAccess(this.rootPath);
    if (!this.pathUsable) {
      LOG.warn(`uri vault has no accessible raw path, uri-only mode: uri=${this.rootUri} path=${this.rootPath}`);
    }
  }

  /** 把目录 uri 解析为其真实路径（file://docs/storage/... → /storage/...）；失败返回空串。 */
  private static resolvePath(uri: string): string {
    try {
      const p: string = new fileUri.FileUri(uri).path;
      return p.length > 1 && p.endsWith('/') ? p.substring(0, p.length - 1) : p;
    } catch (_e) {
      return '';
    }
  }

  private static canAccess(path: string): boolean {
    if (path.length === 0) {
      return false;
    }
    try {
      const f = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
      fileIo.closeSync(f);
      return true;
    } catch (_e) {
      return false;
    }
  }

  /** 相对路径的真实文件系统路径；根路径不可用时返回空串。 */
  private pathOf(rel: string): string {
    if (!this.pathUsable) {
      return '';
    }
    const norm: string = VaultPath.normalize(rel);
    if (norm.length === 0) {
      return this.rootPath;
    }
    return this.rootPath.endsWith('/') ? `${this.rootPath}${norm}` : `${this.rootPath}/${norm}`;
  }

  private uri(rel: string): string {
    const norm: string = VaultPath.normalize(rel);
    return norm.length === 0 ? this.rootUri : RepoUri.join(this.rootUri, norm);
  }

  /** 打开只读句柄：优先按真实路径（fileIo 的 listFile/stat 更可靠），回退到 uri。 */
  private openRead(rel: string): fileIo.File {
    const path: string = this.pathOf(rel);
    if (path.length > 0) {
      try {
        return fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
      } catch (_e) {
        // 回退 uri
      }
    }
    return fileIo.openSync(this.uri(rel), fileIo.OpenMode.READ_ONLY);
  }

  public exists(rel: string): boolean {
    try {
      const f: fileIo.File = this.openRead(rel);
      fileIo.closeSync(f);
      return true;
    } catch (_e) {
      return false;
    }
  }

  public readText(rel: string): string {
    let f: fileIo.File | null = null;
    try {
      f = this.openRead(rel);
      const s: fileIo.Stat = fileIo.statSync(f.fd);
      if (s.size <= 0) {
        return '';
      }
      const buf: ArrayBuffer = new ArrayBuffer(s.size);
      let offset: number = 0;
      while (offset < s.size) {
        const read: number = fileIo.readSync(f.fd, buf, { offset: offset, length: s.size - offset });
        if (read <= 0) {
          break;
        }
        offset += read;
      }
      const decoder = new util.TextDecoder();
      return decoder.decodeToString(new Uint8Array(buf, 0, offset));
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      // 13900002 = No such file：按「文件不存在」返回空串，与沙箱实现一致。
      if (err.code === 13900002) {
        return '';
      }
      LOG.warn(`uri readText failed: rel=${rel} code=${err.code}`);
      throw error as Error;
    } finally {
      if (f !== null) {
        try {
          fileIo.closeSync(f);
        } catch (_e2) {
        }
      }
    }
  }

  public async writeText(rel: string, content: string): Promise<void> {
    this.writeAtomic(rel, (tmpRel: string): void => {
      const file: fileIo.File = this.openWrite(tmpRel);
      try {
        fileIo.writeSync(file.fd, content);
        fileIo.fsyncSync(file.fd);
      } finally {
        fileIo.closeSync(file);
      }
    });
  }

  public async writeBytes(rel: string, data: ArrayBuffer): Promise<void> {
    this.writeAtomic(rel, (tmpRel: string): void => {
      const file: fileIo.File = this.openWrite(tmpRel);
      try {
        fileIo.writeSync(file.fd, data);
        fileIo.fsyncSync(file.fd);
      } finally {
        fileIo.closeSync(file);
      }
    });
  }

  /**
   * 原子写入：先写同目录 `<target>.tmp`，再 rename 覆盖目标（与 SandboxRepoFs 语义一致）。
   * uri 通道下 rename 不受支持时降级为 copy 临时文件到目标后删除临时文件，
   * 保证目标文件不会出现「写到一半被截断」的中间态。
   */
  private writeAtomic(rel: string, writeTemp: (tmpRel: string) => void): void {
    const norm: string = VaultPath.normalize(rel);
    const tmpRel: string = `${norm}.tmp`;
    const tmpPath: string = this.pathOf(tmpRel);
    const dstPath: string = this.pathOf(norm);
    try {
      writeTemp(tmpRel);
      if (tmpPath.length > 0 && dstPath.length > 0) {
        try {
          fileIo.renameSync(tmpPath, dstPath);
          return;
        } catch (_e) {
          // 真实路径 rename 失败（跨设备/权限），降级 copy
        }
      }
      if (tmpPath.length > 0 && dstPath.length > 0) {
        fileIo.copyFileSync(tmpPath, dstPath);
      } else {
        fileIo.copyFileSync(this.uri(tmpRel), this.uri(norm));
      }
    } finally {
      try {
        if (tmpPath.length > 0) {
          if (fileIo.accessSync(tmpPath)) {
            fileIo.unlinkSync(tmpPath);
          }
        } else {
          // 纯 uri 模式：临时文件也按 uri 删除，避免用户目录残留 .tmp。
          fileIo.unlinkSync(this.uri(tmpRel));
        }
      } catch (_e2) {
        LOG.warn(`cleanup temp file skipped: ${tmpRel}`);
      }
    }
  }

  /** 打开可写句柄：优先真实路径（必要时建父目录），回退 uri。 */
  private openWrite(rel: string): fileIo.File {
    const path: string = this.pathOf(rel);
    if (path.length > 0) {
      try {
        const dir: string = VaultPath.dirname(path);
        if (dir.length > 0 && dir !== this.rootPath && !fileIo.accessSync(dir)) {
          fileIo.mkdirSync(dir, true);
        }
        return fileIo.openSync(path,
          fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      } catch (_e) {
        // 回退 uri
      }
    }
    return fileIo.openSync(this.uri(rel),
      fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
  }

  public stat(rel: string): FsMeta | null {
    let f: fileIo.File | null = null;
    try {
      f = this.openRead(rel);
      const s: fileIo.Stat = fileIo.statSync(f.fd);
      const meta: FsMeta = new FsMeta();
      meta.name = VaultPath.basename(rel);
      meta.relPath = rel;
      meta.isDir = s.isDirectory();
      meta.size = s.size;
      meta.mtime = s.mtime;
      return meta;
    } catch (_e) {
      return null;
    } finally {
      if (f !== null) {
        try {
          fileIo.closeSync(f);
        } catch (_e2) {
        }
      }
    }
  }

  public override getRootPath(): string {
    return this.pathUsable ? this.rootPath : '';
  }

  public list(rel: string): FsMeta[] {
    const out: FsMeta[] = [];
    const dirPath: string = this.pathOf(rel);
    const names: string[] = this.listNames(rel);
    for (const name of names) {
      const childRel: string = rel.length === 0 ? name : `${rel}/${name}`;
      if (dirPath.length > 0) {
        try {
          const childAbs: string = dirPath.endsWith('/') ? `${dirPath}${name}` : `${dirPath}/${name}`;
          const s: fileIo.Stat = fileIo.statSync(childAbs);
          const meta: FsMeta = new FsMeta();
          meta.name = name;
          meta.relPath = childRel;
          meta.isDir = s.isDirectory();
          meta.size = s.size;
          meta.mtime = s.mtime;
          out.push(meta);
          continue;
        } catch (_e) {
          // 真实路径 stat 失败时回退 open→fstat→close
        }
      }
      const meta: FsMeta | null = this.stat(childRel);
      if (meta !== null) {
        out.push(meta);
      }
    }
    return out;
  }

  /**
   * 目录条目名：listFileSync 官方只接受真实（沙箱/已授权）路径，不接受 uri，
   * 因此这里只用真实路径；路径不可用或读取失败时返回空列表并记一次告警
   * （不再保留已知必然失败的 uri 回退分支，避免空目录也刷假告警）。
   */
  private listNames(rel: string): string[] {
    const path: string = this.pathOf(rel);
    if (path.length === 0) {
      LOG.warn(`uri list skipped: no raw path for rel=${rel} uri=${this.uri(rel)}`);
      return [];
    }
    try {
      return fileIo.listFileSync(path);
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      LOG.warn(`uri list failed: rel=${rel} path=${path} code=${err.code}`);
      return [];
    }
  }

  public listFilesRecursive(rel: string, maxDepth: number, skipHidden: boolean = false): string[] {
    const out: string[] = [];
    this.walk(rel, out, 0, maxDepth, skipHidden);
    return out;
  }

  private walk(relDir: string, out: string[], depth: number, maxDepth: number,
    skipHidden: boolean): void {
    if (depth > maxDepth) {
      return;
    }
    const entries: FsMeta[] = this.list(relDir);
    for (const entry of entries) {
      if (skipHidden && entry.name.startsWith('.')) {
        continue;
      }
      if (entry.isDir) {
        this.walk(entry.relPath, out, depth + 1, maxDepth, skipHidden);
      } else {
        out.push(entry.relPath);
      }
    }
  }

  public mkdir(rel: string, _recursive: boolean): void {
    const path: string = this.pathOf(rel);
    if (path.length > 0) {
      try {
        fileIo.mkdirSync(path, true);
        return;
      } catch (_e) {
        // 回退 uri
      }
    }
    try {
      fileIo.mkdirSync(this.uri(rel), true);
    } catch (error) {
      const err = error as BusinessError;
      LOG.warn(`uri mkdir failed, code=${err.code}, rel=${rel}`);
    }
  }

  public remove(rel: string): void {
    const path: string = this.pathOf(rel);
    try {
      fileIo.unlinkSync(path.length > 0 ? path : this.uri(rel));
    } catch (error) {
      const err = error as BusinessError;
      LOG.warn(`uri unlink failed, code=${err.code}, rel=${rel}`);
    }
  }

  public removeDir(rel: string): void {
    const path: string = this.pathOf(rel);
    try {
      fileIo.rmdirSync(path.length > 0 ? path : this.uri(rel));
    } catch (error) {
      const err = error as BusinessError;
      LOG.warn(`uri rmdir failed, code=${err.code}, rel=${rel}`);
    }
  }

  public rename(fromRel: string, toRel: string): void {
    const fromPath: string = this.pathOf(fromRel);
    const toPath: string = this.pathOf(toRel);
    if (fromPath.length > 0 && toPath.length > 0) {
      try {
        fileIo.renameSync(fromPath, toPath);
        return;
      } catch (_e) {
        // 回退 uri
      }
    }
    fileIo.renameSync(this.uri(fromRel), this.uri(toRel));
  }

  public utimes(rel: string, mtimeMs: number): void {
    if (!Number.isFinite(mtimeMs) || mtimeMs <= 0) {
      return;
    }
    const path: string = this.pathOf(rel);
    if (path.length === 0) {
      LOG.warn(`uri utimes skipped (no raw path): rel=${rel}`);
      return;
    }
    try {
      fileIo.utimes(path, Math.floor(mtimeMs));
    } catch (error) {
      const err = error as BusinessError;
      LOG.warn(`uri utimes failed, code=${err.code}, msg=${err.message}, rel=${rel}`);
    }
  }

  public copy(fromRel: string, toRel: string): void {
    const src: fileIo.File = this.openRead(fromRel);
    try {
      const dst: fileIo.File = this.openWrite(toRel);
      try {
        fileIo.copyFileSync(src.fd, dst.fd);
      } finally {
        fileIo.closeSync(dst);
      }
    } finally {
      fileIo.closeSync(src);
    }
  }

  /** 供外部（hash / WebDAV 读取）使用的定位串：真实路径可用时返回路径，否则返回 uri。 */
  public locate(rel: string): string {
    const path: string = this.pathOf(rel);
    return path.length > 0 ? path : this.uri(rel);
  }

  public rootAvailable(): boolean {
    return this.exists('');
  }
}

/** 仓库根工厂：按仓库位置类型构造对应 RepoFs。 */
export class RepoFsFactory {
  /** 由持久化字段构造：userDir 走 UriRepoFs，其余走 SandboxRepoFs。 */
  public static forVault(rootPath: string, locationType: string, rootUri: string): RepoFs {
    if (locationType === RepoLocationType.USER_DIR && rootUri.length > 0) {
      return new UriRepoFs(rootUri);
    }
    return new SandboxRepoFs(rootPath);
  }
}
