import { taskpool } from '@kit.ArkTS';
import { fileIo } from '@kit.CoreFileKit';
import { FileNode } from '@ohos/domain';
import { FsMeta, RepoFs } from './RepoFs';

/** 跨线程传输的轻量目录条目（纯字段，无原型方法，适配 TaskPool 结构化克隆）。 */
export interface ScannedEntry {
  relPath: string;
  name: string;
  isDir: boolean;
  size: number;
  mtime: number;
}

/** 单遍扫描生成的完整仓库快照（同时提供树结构、扁平文件列表与元数据缓存）。 */
export class VaultTreeSnapshot {
  tree: FileNode[] = [];
  files: string[] = [];
  stats: Map<string, FsMeta> = new Map<string, FsMeta>();
  mtimeMap: Map<string, number> = new Map<string, number>();
}

/**
 * 在 TaskPool 子线程执行的纯路径目录遍历函数（无 HAR 单例依赖，使用迭代栈防深目录爆栈）。
 * skipHidden 为 true 时直接跳过 `.` 前缀条目（如 .history/.trash），避免 statSync 数千份历史快照。
 */
@Concurrent
function scanDirectoryEntries(rootPath: string, skipHidden: boolean, maxDepth: number): ScannedEntry[] {
  const results: ScannedEntry[] = [];
  const normalizedRoot: string = rootPath.endsWith('/') && rootPath.length > 1
    ? rootPath.substring(0, rootPath.length - 1)
    : rootPath;
  const absStack: string[] = [normalizedRoot];
  const relStack: string[] = [''];
  const depthStack: number[] = [0];

  while (absStack.length > 0) {
    const absDir: string | undefined = absStack.pop();
    const relDir: string | undefined = relStack.pop();
    const depth: number | undefined = depthStack.pop();
    if (absDir === undefined || relDir === undefined || depth === undefined) {
      continue;
    }
    if (depth > maxDepth) {
      continue;
    }
    let names: string[] = [];
    try {
      names = fileIo.listFileSync(absDir);
    } catch (_e) {
      continue;
    }
    for (let i: number = 0; i < names.length; i++) {
      const name: string = names[i];
      if (skipHidden && name.startsWith('.')) {
        continue;
      }
      const childAbs: string = `${absDir}/${name}`;
      const childRel: string = relDir.length === 0 ? name : `${relDir}/${name}`;
      let isDir: boolean = false;
      let size: number = 0;
      let mtime: number = 0;
      try {
        const s: fileIo.Stat = fileIo.statSync(childAbs);
        isDir = s.isDirectory();
        size = s.size;
        mtime = s.mtime;
      } catch (_e) {
        continue;
      }
      const entry: ScannedEntry = {
        relPath: childRel,
        name: name,
        isDir: isDir,
        size: size,
        mtime: mtime
      };
      results.push(entry);
      if (isDir && depth < maxDepth) {
        absStack.push(childAbs);
        relStack.push(childRel);
        depthStack.push(depth + 1);
      }
    }
  }
  return results;
}

/** 仓库目录单遍扫描器：路径仓库走 TaskPool 离主线程遍历，URI 仓库分片让帧防冻屏。 */
export class VaultTreeScanner {
  private static readonly YIELD_BUDGET_MS: number = 12;

  /**
   * 对真实文件系统根路径执行离主线程扫描。
   * 单测或 TaskPool 不可用时自动退化为当前线程执行同一迭代函数。
   */
  public static async scanPathOffThread(rootPath: string, skipHidden: boolean = true,
    maxDepth: number = 64): Promise<ScannedEntry[]> {
    if (rootPath.length === 0) {
      return [];
    }
    try {
      const raw: Object = await taskpool.execute(scanDirectoryEntries, rootPath, skipHidden, maxDepth);
      return raw as ScannedEntry[];
    } catch (_e) {
      return scanDirectoryEntries(rootPath, skipHidden, maxDepth);
    }
  }

  /**
   * 对 URI 仓库（无可用真实路径）执行分片迭代遍历：
   * 跳过 `.` 前缀隐藏目录，每累计 ≥12ms 主动让帧给 UI 事件循环，避免主线程冻屏。
   */
  public static async scanRepoChunked(repo: RepoFs, skipHidden: boolean = true,
    maxDepth: number = 64): Promise<ScannedEntry[]> {
    const results: ScannedEntry[] = [];
    const relStack: string[] = [''];
    const depthStack: number[] = [0];
    let lastYieldMs: number = Date.now();

    while (relStack.length > 0) {
      const relDir: string | undefined = relStack.pop();
      const depth: number | undefined = depthStack.pop();
      if (relDir === undefined || depth === undefined || depth > maxDepth) {
        continue;
      }
      const metas: FsMeta[] = repo.list(relDir);
      for (let i: number = 0; i < metas.length; i++) {
        const meta: FsMeta = metas[i];
        if (skipHidden && meta.name.startsWith('.')) {
          continue;
        }
        const entry: ScannedEntry = {
          relPath: meta.relPath,
          name: meta.name,
          isDir: meta.isDir,
          size: meta.size,
          mtime: meta.mtime
        };
        results.push(entry);
        if (meta.isDir && depth < maxDepth) {
          relStack.push(meta.relPath);
          depthStack.push(depth + 1);
        }
      }
      if (Date.now() - lastYieldMs >= VaultTreeScanner.YIELD_BUDGET_MS) {
        await VaultTreeScanner.yieldToUi();
        lastYieldMs = Date.now();
      }
    }
    return results;
  }

  /** 由扁平条目列表单遍构造排序后的文件树、扁平文件列表与元数据映射（纯函数）。 */
  public static buildSnapshotFromEntries(entries: ScannedEntry[]): VaultTreeSnapshot {
    const snapshot: VaultTreeSnapshot = new VaultTreeSnapshot();
    const dirMap: Map<string, FileNode> = new Map<string, FileNode>();
    const childrenByParent: Map<string, FileNode[]> = new Map<string, FileNode[]>();
    const rootChildren: FileNode[] = [];
    childrenByParent.set('', rootChildren);

    for (let i: number = 0; i < entries.length; i++) {
      const entry: ScannedEntry = entries[i];
      const node: FileNode = new FileNode();
      node.name = entry.name;
      node.path = entry.relPath;
      node.isDir = entry.isDir;
      node.size = entry.size;
      node.mtime = entry.mtime;

      if (entry.isDir) {
        dirMap.set(entry.relPath, node);
        if (!childrenByParent.has(entry.relPath)) {
          childrenByParent.set(entry.relPath, node.children);
        }
      } else {
        const meta: FsMeta = new FsMeta();
        meta.name = entry.name;
        meta.relPath = entry.relPath;
        meta.isDir = false;
        meta.size = entry.size;
        meta.mtime = entry.mtime;
        snapshot.files.push(entry.relPath);
        snapshot.stats.set(entry.relPath, meta);
        snapshot.mtimeMap.set(entry.relPath, entry.mtime);
      }

      const slash: number = entry.relPath.lastIndexOf('/');
      const parentRel: string = slash > 0 ? entry.relPath.substring(0, slash) : '';
      let list: FileNode[] | undefined = childrenByParent.get(parentRel);
      if (list === undefined) {
        list = [];
        childrenByParent.set(parentRel, list);
      }
      list.push(node);
    }

    // 把孤儿节点列表接回对应目录节点（兼容乱序条目输入）
    dirMap.forEach((dirNode: FileNode, path: string): void => {
      const assigned: FileNode[] | undefined = childrenByParent.get(path);
      if (assigned !== undefined && assigned !== dirNode.children) {
        for (const child of assigned) {
          dirNode.children.push(child);
        }
      }
    });

    VaultTreeScanner.sortNodesRecursive(rootChildren);
    snapshot.tree = rootChildren;
    return snapshot;
  }

  private static sortNodesRecursive(nodes: FileNode[]): void {
    nodes.sort((a: FileNode, b: FileNode): number => a.name < b.name ? -1 : (a.name > b.name ? 1 : 0));
    for (let i: number = 0; i < nodes.length; i++) {
      if (nodes[i].isDir && nodes[i].children.length > 0) {
        VaultTreeScanner.sortNodesRecursive(nodes[i].children);
      }
    }
  }

  /** 向主线程事件循环让出一个宏任务槽位，保证触摸与帧绘制优先响应。 */
  public static yieldToUi(): Promise<void> {
    return new Promise<void>((resolve: () => void): void => {
      setTimeout((): void => {
        resolve();
      }, 0);
    });
  }
}
