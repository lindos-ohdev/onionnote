import { fileIo } from '@kit.CoreFileKit';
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
  public abstract readText(rel: string): string;
  /** 原子写入文本（open→write→fsync→rename）；返回是否成功。 */
  public abstract writeText(rel: string, content: string): Promise<void>;
  /** 原子写入二进制。 */
  public abstract writeBytes(rel: string, data: ArrayBuffer): Promise<void>;
  /** 读取文件元数据；不存在返回 null。 */
  public abstract stat(rel: string): FsMeta | null;
  /** 非递归列出目录下条目（只返回名称与是否目录）。 */
  public abstract list(rel: string): FsMeta[];
  /** 递归列出目录下所有文件（相对仓库根的路径）。 */
  public abstract listFilesRecursive(rel: string, maxDepth: number): string[];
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
    const abs: string = this.abs(rel);
    const dir: string = VaultPath.dirname(abs);
    if (dir.length > 0 && !fileIo.accessSync(dir)) {
      fileIo.mkdirSync(dir, true);
    }
    const tempPath: string = `${abs}.tmp`;
    const file = fileIo.openSync(tempPath,
      fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
    try {
      try {
        fileIo.writeSync(file.fd, content);
        fileIo.fsyncSync(file.fd);
      } finally {
        fileIo.closeSync(file);
      }
    } catch (error) {
      if (fileIo.accessSync(tempPath)) {
        fileIo.unlinkSync(tempPath);
      }
      throw error as Error;
    }
    try {
      fileIo.renameSync(tempPath, abs);
    } catch (error) {
      if (fileIo.accessSync(tempPath)) {
        fileIo.unlinkSync(tempPath);
      }
      throw error as Error;
    }
  }

  public async writeBytes(rel: string, data: ArrayBuffer): Promise<void> {
    const abs: string = this.abs(rel);
    const dir: string = VaultPath.dirname(abs);
    if (dir.length > 0 && !fileIo.accessSync(dir)) {
      fileIo.mkdirSync(dir, true);
    }
    const file = fileIo.openSync(abs,
      fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
    try {
      fileIo.writeSync(file.fd, data);
      fileIo.fsyncSync(file.fd);
    } finally {
      fileIo.closeSync(file);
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

  public listFilesRecursive(rel: string, maxDepth: number): string[] {
    const out: string[] = [];
    this.walk(this.abs(rel), rel, out, 0, maxDepth);
    return out;
  }

  private walk(absDir: string, relDir: string, out: string[], depth: number, maxDepth: number): void {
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
      const childAbs: string = `${absDir}/${name}`;
      const childRel: string = relDir.length === 0 ? name : `${relDir}/${name}`;
      let isDir: boolean = false;
      try {
        isDir = fileIo.statSync(childAbs).isDirectory();
      } catch (_e) {
        continue;
      }
      if (isDir) {
        this.walk(childAbs, childRel, out, depth + 1, maxDepth);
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
    const toAbs: string = this.abs(toRel);
    const dir: string = VaultPath.dirname(toAbs);
    if (dir.length > 0 && !fileIo.accessSync(dir)) {
      fileIo.mkdirSync(dir, true);
    }
    fileIo.renameSync(this.abs(fromRel), toAbs);
  }

  public utimes(rel: string, mtimeMs: number): void {
    try {
      fileIo.utimes(this.abs(rel), mtimeMs);
    } catch (_e) {
      // 忽略：mtime 回写失败不影响内容正确性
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

  constructor(rootUri: string) {
    super();
    this.rootUri = rootUri.endsWith('/') ? rootUri.substring(0, rootUri.length - 1) : rootUri;
  }

  private uri(rel: string): string {
    const norm: string = VaultPath.normalize(rel);
    return norm.length === 0 ? this.rootUri : RepoUri.join(this.rootUri, norm);
  }

  public exists(rel: string): boolean {
    try {
      const f = fileIo.openSync(this.uri(rel), fileIo.OpenMode.READ_ONLY);
      fileIo.closeSync(f);
      return true;
    } catch (_e) {
      return false;
    }
  }

  public readText(rel: string): string {
    let f: fileIo.File | null = null;
    try {
      f = fileIo.openSync(this.uri(rel), fileIo.OpenMode.READ_ONLY);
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
    } catch (_e) {
      return '';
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
    const file = fileIo.openSync(this.uri(rel),
      fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
    try {
      fileIo.writeSync(file.fd, content);
      fileIo.fsyncSync(file.fd);
    } finally {
      fileIo.closeSync(file);
    }
  }

  public async writeBytes(rel: string, data: ArrayBuffer): Promise<void> {
    const file = fileIo.openSync(this.uri(rel),
      fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
    try {
      fileIo.writeSync(file.fd, data);
      fileIo.fsyncSync(file.fd);
    } finally {
      fileIo.closeSync(file);
    }
  }

  public stat(rel: string): FsMeta | null {
    let f: fileIo.File | null = null;
    try {
      f = fileIo.openSync(this.uri(rel), fileIo.OpenMode.READ_ONLY);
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

  public list(rel: string): FsMeta[] {
    const out: FsMeta[] = [];
    try {
      const names: string[] = fileIo.listFileSync(this.uri(rel));
      for (const name of names) {
        const childRel: string = rel.length === 0 ? name : `${rel}/${name}`;
        const meta: FsMeta | null = this.stat(childRel);
        if (meta !== null) {
          out.push(meta);
        }
      }
    } catch (_e) {
      return out;
    }
    return out;
  }

  public listFilesRecursive(rel: string, maxDepth: number): string[] {
    const out: string[] = [];
    this.walk(rel, out, 0, maxDepth);
    return out;
  }

  private walk(relDir: string, out: string[], depth: number, maxDepth: number): void {
    if (depth > maxDepth) {
      return;
    }
    const entries: FsMeta[] = this.list(relDir);
    for (const entry of entries) {
      if (entry.isDir) {
        this.walk(entry.relPath, out, depth + 1, maxDepth);
      } else {
        out.push(entry.relPath);
      }
    }
  }

  public mkdir(rel: string, _recursive: boolean): void {
    try {
      fileIo.mkdirSync(this.uri(rel), true);
    } catch (error) {
      const err = error as BusinessError;
      LOG.warn(`uri mkdir failed, code=${err.code}, rel=${rel}`);
    }
  }

  public remove(rel: string): void {
    try {
      fileIo.unlinkSync(this.uri(rel));
    } catch (error) {
      const err = error as BusinessError;
      LOG.warn(`uri unlink failed, code=${err.code}, rel=${rel}`);
    }
  }

  public removeDir(rel: string): void {
    try {
      fileIo.rmdirSync(this.uri(rel));
    } catch (error) {
      const err = error as BusinessError;
      LOG.warn(`uri rmdir failed, code=${err.code}, rel=${rel}`);
    }
  }

  public rename(fromRel: string, toRel: string): void {
    fileIo.renameSync(this.uri(fromRel), this.uri(toRel));
  }

  public utimes(rel: string, mtimeMs: number): void {
    try {
      fileIo.utimes(this.uri(rel), mtimeMs);
    } catch (error) {
      const err = error as BusinessError;
      LOG.warn(`uri utimes failed, code=${err.code}, rel=${rel}`);
    }
  }

  public copy(fromRel: string, toRel: string): void {
    const src = fileIo.openSync(this.uri(fromRel), fileIo.OpenMode.READ_ONLY);
    try {
      const dst = fileIo.openSync(this.uri(toRel),
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      try {
        fileIo.copyFileSync(src.fd, dst.fd);
      } finally {
        fileIo.closeSync(dst);
      }
    } finally {
      fileIo.closeSync(src);
    }
  }

  public locate(rel: string): string {
    return this.uri(rel);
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

  /** 由 uri 与沙箱路径推导：uri 以 file:// 开头视作 userDir。 */
  public static fromUriOrPath(uri: string): RepoFs {
    if (uri.startsWith('file://')) {
      return new UriRepoFs(uri);
    }
    return new SandboxRepoFs(uri);
  }
}
