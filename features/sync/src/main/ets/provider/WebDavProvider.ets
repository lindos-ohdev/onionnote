import { http } from '@kit.NetworkKit';
import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { RemoteEntry, RemoteTrashStatus, SyncConfig, SyncPathGuard, SyncProvider } from '@ohos/domain';
import { Logger } from '@ohos/common';
import { STREAM_HARD_CAP_BYTES, SyncOversizedError, isDeclaredOverCap, isStreamOverCap } from '../SyncLimits';
import { PropfindItem, WebDavFileRaw, WebDavManifestRaw, assertMultistatusPayload,
  buildBaseUrl, computeRetryDelayMs, contentLengthOf, describeCode, describeNetworkError,
  destinationPathOf, dirnameOf, encodePath, etagOf, extractLastModifiedMs, headerValueOf, hrefToRelative, isNetworkErrorCode,
  isNonRetryableNetworkCode, isRetryableStatus, isTransientHttpCode, lastNameOf, mergeManifestEntry, parseManifest,
  parseMultistatus, trimTrailingSlashes, urlPathOf } from './WebDavProtocol';

const LOG: Logger = new Logger('OnionNoteWebDav');

/** BFS 枚举队列元素：待枚举的远端目录。 */
class PropfindQueueDir {
  dir: string = '';
  depth: number = 0;
}

/** 单个远端目录的 PROPFIND 枚举结果。 */
class PropfindDirResult {
  subDirs: string[] = [];
  files: RemoteEntry[] = [];
}

/** 全库 PROPFIND 枚举结果（区分服务端明确不支持 405/501 与真实异常）。 */
class PropfindResult {
  supported: boolean = true;
  entries: RemoteEntry[] = [];
}

/** 标记服务端明确不支持 PROPFIND（405 / 501）。 */
class PropfindUnsupportedError extends Error {
  constructor(code: number) {
    super(`propfind unsupported (${code})`);
  }
}

/** 单次流式请求的结果：HTTP 状态码与实际接收的累计字节数。 */
class StreamFetchOutcome {
  responseCode: number = 0;
  totalBytes: number = 0;
  lastModifiedMs: number = 0;
}

/**
 * WebDAV 同步供应方。
 *
 * 清单的读写走 @ohos.http，优先存放在隐藏目录 `.onionnote/manifest.json`
 * （只读回退兼容改名前 `.mysidian/manifest.json` 与更早的根目录
 * `mysidian-manifest.json`，旧清单绝不写入/删除），避免污染 Obsidian 文件树；
 * 目录真实枚举优先 Depth: infinity 单请求全库 PROPFIND（fnOS 实测支持，
 * 把每轮同步的带认证请求降到 1 个），不支持时回退逐层 Depth:1；
 * 严格屏蔽 `.obsidian`、`.trash`、`conflicts` 及非同步扩展名；
 * 远端删除优先通过 WebDAV `MOVE` 移入 `.trash/`，绝不发出裸 HTTP `DELETE`。
 */
export class WebDavProvider implements SyncProvider {
  private static readonly MANIFEST: string = '.onionnote/manifest.json';
  private static readonly MANIFEST_DIR: string = '.onionnote';
  /**
   * 改名前（MySidian）的清单位置：只读回退，绝不写入或删除——
   * 旧版应用若仍在他处使用，其清单与远端数据必须原样保留。
   */
  private static readonly OLD_MANIFEST: string = '.mysidian/manifest.json';
  private static readonly LEGACY_MANIFEST: string = 'mysidian-manifest.json';
  private static readonly MAX_PROPFIND_DEPTH: number = 8;
  private static readonly PROPFIND_CONCURRENCY: number = 1;
  /** 受控单点扩展：http.RequestMethod 枚举运行时即字符串，WebDAV 标准 PROPFIND 方法。 */
  private static readonly PROPFIND_METHOD: http.RequestMethod = 'PROPFIND' as http.RequestMethod;
  /** 受控单点扩展：http.RequestMethod 枚举运行时即字符串，WebDAV 标准 MKCOL 方法。 */
  private static readonly MKCOL_METHOD: http.RequestMethod = 'MKCOL' as http.RequestMethod;
  /** 受控单点扩展：http.RequestMethod 枚举运行时即字符串，WebDAV 标准 MOVE 方法（用于软删除）。 */
  private static readonly MOVE_METHOD: http.RequestMethod = 'MOVE' as http.RequestMethod;
  private static readonly PROPFIND_BODY: string =
    '<?xml version="1.0" encoding="utf-8"?>' +
    '<d:propfind xmlns:d="DAV:">' +
    '<d:prop><d:resourcetype/><d:getcontentlength/><d:getlastmodified/><d:getetag/></d:prop>' +
    '</d:propfind>';
  private static readonly MAX_RETRY_ATTEMPTS: number = 3;
  /** 429 自适应请求间距上限（毫秒），对齐 sync-engine 插件 rate-limiter 惩罚策略。 */
  private static readonly MAX_PACING_PENALTY_MS: number = 2000;
  private config: SyncConfig = new SyncConfig();
  /** PUT 文本（笔记/清单/元数据）的显式 Content-Type：buildHeaders 不再默认注入。 */
  private static readonly TEXT_PUT_HEADERS: Record<string, string> = {
    'Content-Type': 'text/plain; charset=utf-8'
  };
  /** PUT 二进制（附件）的显式 Content-Type。 */
  private static readonly BINARY_PUT_HEADERS: Record<string, string> = {
    'Content-Type': 'application/octet-stream'
  };
  private baseUrl: string = '';
  private createdDirs: Set<string> = new Set<string>();
  private primaryManifestFound: boolean = false;
  private manifestSnapshotKey: string = '';
  private pacingPenaltyMs: number = 0;
  private lastRequestFinishedAt: number = 0;
  /** 网关拒绝绝对 URL Destination（502）后置 true，本连接内后续 MOVE 直接用纯路径形式。 */
  private preferPathDestination: boolean = false;

  public async connect(config: SyncConfig): Promise<void> {
    this.config = config;
    this.baseUrl = buildBaseUrl(config.serverUrl, config.remoteRoot);
    this.createdDirs.clear();
    this.primaryManifestFound = false;
    this.manifestSnapshotKey = '';
    this.pacingPenaltyMs = 0;
    this.lastRequestFinishedAt = 0;
    this.preferPathDestination = false;
    LOG.info(`webdav connected: ${this.baseUrl}`);
  }

  public async list(remoteDir: string): Promise<RemoteEntry[]> {
    const manifestEntries: RemoteEntry[] = await this.listManifest();
    const propResult: PropfindResult = await this.propfindEntries();
    if (!propResult.supported) {
      return manifestEntries;
    }
    const realEntries: RemoteEntry[] = propResult.entries;
    // 以 PROPFIND 的真实文件为准；清单提供已知内容哈希，用于三方比较。
    const manifestByPath: Map<string, RemoteEntry> = new Map<string, RemoteEntry>();
    for (const entry of manifestEntries) { manifestByPath.set(entry.path, entry); }
    const result: RemoteEntry[] = [];
    for (const real of realEntries) { result.push(mergeManifestEntry(real, manifestByPath.get(real.path))); }
    LOG.info(`webdav list: manifest=${manifestEntries.length}, real=${realEntries.length}`);
    return result;
  }

  public async readRemote(path: string): Promise<string> {
    WebDavProvider.assertSafeSyncPath(path);
    const url: string = `${this.baseUrl}/${encodePath(path)}`;
    const response: http.HttpResponse = await this.request(url, http.RequestMethod.GET,
      http.HttpDataType.STRING);
    if (response.responseCode !== 200) {
      throw new Error(describeCode(response.responseCode, 'webdav GET readRemote'));
    }
    return WebDavProvider.extractTextPayload(response.result, 'webdav file response is not text');
  }

  public async pull(entry: RemoteEntry, destPath: string): Promise<void> {
    WebDavProvider.assertSafeSyncPath(entry.path);
    await this.streamToPath(`${this.baseUrl}/${encodePath(entry.path)}`, destPath, 'webdav pull', entry);
  }

  public async push(localPath: string, entry: RemoteEntry): Promise<string> {
    WebDavProvider.assertSafeSyncPath(entry.path);
    const url: string = `${this.baseUrl}/${encodePath(entry.path)}`;
    const content: string = WebDavProvider.readText(localPath);
    const response: http.HttpResponse = await this.request(url, http.RequestMethod.PUT,
      http.HttpDataType.STRING, content, WebDavProvider.TEXT_PUT_HEADERS);
    if (response.responseCode === 403 || response.responseCode === 404 ||
      response.responseCode === 409) {
      // 父目录不存在：fnOS 等服务端返回 403（而非标准 409），先建目录再重试一次。
      const dir: string = dirnameOf(entry.path);
      if (dir.length > 0) {
        await this.mkdirRemote(dir);
        const retry: http.HttpResponse = await this.request(url, http.RequestMethod.PUT,
          http.HttpDataType.STRING, content, WebDavProvider.TEXT_PUT_HEADERS);
        if (retry.responseCode >= 200 && retry.responseCode < 300) {
          return etagOf(retry.header);
        }
        throw new Error(describeCode(retry.responseCode, 'webdav PUT push'));
      }
      throw new Error(`远端目录不存在(409)，请先在 WebDAV 服务端创建目录: ${this.baseUrl}`);
    }
    if (response.responseCode < 200 || response.responseCode >= 300) {
      throw new Error(describeCode(response.responseCode, 'webdav PUT push'));
    }
    return etagOf(response.header);
  }

  /** 拉取远端二进制文件（图片等附件）到本地沙箱路径。 */
  public async pullBinary(entry: RemoteEntry, destPath: string): Promise<void> {
    WebDavProvider.assertSafeSyncPath(entry.path);
    await this.streamToPath(`${this.baseUrl}/${encodePath(entry.path)}`, destPath, 'webdav pullBinary', entry);
  }

  /** 推送本地二进制文件（图片等附件），返回上传后的服务器版本标识。 */
  public async pushBinary(localPath: string, entry: RemoteEntry): Promise<string> {
    WebDavProvider.assertSafeSyncPath(entry.path);
    const url: string = `${this.baseUrl}/${encodePath(entry.path)}`;
    const data: ArrayBuffer = WebDavProvider.readBytes(localPath);
    const response: http.HttpResponse = await this.request(url, http.RequestMethod.PUT,
      http.HttpDataType.STRING, data, WebDavProvider.BINARY_PUT_HEADERS);
    if (response.responseCode === 403 || response.responseCode === 404 ||
      response.responseCode === 409) {
      // 父目录不存在（fnOS 以 403 表达）：先建目录再重试一次。
      const dir: string = dirnameOf(entry.path);
      if (dir.length > 0) {
        await this.mkdirRemote(dir);
        const retry: http.HttpResponse = await this.request(url, http.RequestMethod.PUT,
          http.HttpDataType.STRING, data, WebDavProvider.BINARY_PUT_HEADERS);
        if (retry.responseCode >= 200 && retry.responseCode < 300) {
          return etagOf(retry.header);
        }
        if (retry.responseCode === 409) {
          throw new Error(`远端目录不存在(409)，请先在 WebDAV 服务端创建目录: ${this.baseUrl}`);
        }
        throw new Error(describeCode(retry.responseCode, 'webdav PUT pushBinary'));
      }
      throw new Error(`远端目录不存在(409)，请先在 WebDAV 服务端创建目录: ${this.baseUrl}`);
    }
    if (response.responseCode < 200 || response.responseCode >= 300) {
      throw new Error(describeCode(response.responseCode, 'webdav PUT pushBinary'));
    }
    return etagOf(response.header);
  }

  /** 在远端创建目录（幂等：已存在视为成功；缓存本次连接已验证目录并兼容尾部斜杠差异）。 */
  public async mkdirRemote(remoteDir: string): Promise<void> {
    const trimmed: string = remoteDir.replace(/^\/+/, '').replace(/\/+$/, '');
    if (trimmed.length === 0) {
      return;
    }
    await this.mkdirSequential(this.baseUrl, trimmed, this.createdDirs);
  }

  /** 若用户配置了尚未建好的远端根目录，在服务端根下逐级尝试创建。 */
  private async ensureRemoteRoot(): Promise<boolean> {
    const rootTrimmed: string = this.config.remoteRoot.trim().replace(/^\/+/, '').replace(/\/+$/, '');
    if (rootTrimmed.length === 0) {
      return false;
    }
    const serverBase: string = trimTrailingSlashes(this.config.serverUrl.replace(/\s+/g, ''));
    const dummyCache: Set<string> = new Set<string>();
    try {
      await this.mkdirSequential(serverBase, rootTrimmed, dummyCache);
      return true;
    } catch (error) {
      LOG.warn(`auto create remoteRoot failed: ${rootTrimmed}`);
      return false;
    }
  }

  private async mkdirSequential(basePrefix: string, relativeDir: string,
    cache: Set<string>): Promise<void> {
    const segments: string[] = relativeDir.split('/');
    let current: string = '';
    for (const segment of segments) {
      if (segment.length === 0) {
        continue;
      }
      current = current.length === 0 ? segment : `${current}/${segment}`;
      if (cache.has(current)) {
        continue;
      }
      const baseSegmentUrl: string = `${basePrefix}/${encodePath(current)}`;
      // RFC 4918 集合资源推荐带尾斜杠；若遇不识别尾斜杠或重定向的服务端，回退无尾斜杠重试一次。
      const response: http.HttpResponse = await this.request(`${baseSegmentUrl}/`,
        WebDavProvider.MKCOL_METHOD, http.HttpDataType.STRING);
      if ((response.responseCode >= 200 && response.responseCode < 300) ||
        response.responseCode === 405) {
        cache.add(current);
        continue;
      }
      const code: number = response.responseCode;
      if (code === 301 || code === 302 || code === 307 || code === 308 ||
        code === 400 || code === 403 || code === 404 || code === 409) {
        const fallback: http.HttpResponse = await this.request(baseSegmentUrl,
          WebDavProvider.MKCOL_METHOD, http.HttpDataType.STRING);
        if ((fallback.responseCode >= 200 && fallback.responseCode < 300) ||
          fallback.responseCode === 405 || fallback.responseCode === 301) {
          cache.add(current);
          continue;
        }
        throw new Error(describeCode(fallback.responseCode, 'webdav MKCOL mkdir'));
      }
      throw new Error(describeCode(code, 'webdav MKCOL mkdir'));
    }
  }

  /**
   * 软删除远端文件：通过 WebDAV MOVE 移入 `.trash/`，绝不发出 HTTP DELETE。
   * 服务端不支持 MOVE 或目标/反向代理拒绝时返回 UNSUPPORTED，保留远端文件不动。
   */
  public async trashRemote(path: string, trashPath: string): Promise<RemoteTrashStatus> {
    WebDavProvider.assertSafeSyncPath(path);
    if (!SyncPathGuard.isValidTrashPath(trashPath)) {
      throw new Error(`非法远端回收站路径已拦截: ${trashPath}`);
    }
    try {
      const dir: string = dirnameOf(trashPath);
      if (dir.length > 0) {
        await this.mkdirRemote(dir);
      }
      const sourceUrl: string = `${this.baseUrl}/${encodePath(path)}`;
      let response: http.HttpResponse = await this.request(sourceUrl,
        WebDavProvider.MOVE_METHOD, http.HttpDataType.STRING, undefined, {
          'Destination': this.destinationHeaderOf(trashPath),
          'Overwrite': 'F'
        });
      if ((response.responseCode === 502 || response.responseCode === 400) && !this.preferPathDestination) {
        // 部分网关（如 fnOS 中继）拒绝绝对 URL 形式的 Destination（实测返回 502，
        // 纯路径形式 201）；部分严格网关对绝对 URL Destination 报 400 Bad Request。
        // 降级为路径形式重试一次，成功后本连接内后续 MOVE 直接用路径形式。
        LOG.warn(`webdav MOVE got ${response.responseCode} with absolute Destination, retrying with path-only`);
        response = await this.request(sourceUrl,
          WebDavProvider.MOVE_METHOD, http.HttpDataType.STRING, undefined, {
            'Destination': destinationPathOf(this.baseUrl, trashPath),
            'Overwrite': 'F'
          });
        this.preferPathDestination = response.responseCode >= 200 && response.responseCode < 300;
      }
      let lastCode: number = response.responseCode;
      if (lastCode >= 200 && lastCode < 300) {
        return RemoteTrashStatus.MOVED;
      }
      if (lastCode === 404) {
        return RemoteTrashStatus.NOT_FOUND;
      }
      if (lastCode === 412) {
        const retryTrashPath: string = WebDavProvider.withCollisionSuffix(trashPath);
        const retryDestination: string = this.preferPathDestination
          ? destinationPathOf(this.baseUrl, retryTrashPath)
          : this.destinationHeaderOf(retryTrashPath);
        const retry: http.HttpResponse = await this.request(sourceUrl,
          WebDavProvider.MOVE_METHOD, http.HttpDataType.STRING, undefined, {
            'Destination': retryDestination,
            'Overwrite': 'F'
          });
        lastCode = retry.responseCode;
        if (lastCode >= 200 && lastCode < 300) {
          return RemoteTrashStatus.MOVED;
        }
      }
      if (isTransientHttpCode(lastCode)) {
        // 认证过期/限流/服务端 5xx 是瞬时故障：抛错让引擎保留原 synced 基线，下轮重试软删；
        // 吞成 UNSUPPORTED 会写 local_deleted 墓碑，删除传播从此被永久跳过。
        throw new Error(describeCode(lastCode, 'webdav MOVE'));
      }
      LOG.warn(`webdav MOVE to .trash skipped (code=${lastCode}): ${path}`);
      return RemoteTrashStatus.UNSUPPORTED;
    } catch (error) {
      const err = error as BusinessError;
      // 不能把瞬时故障（401/403 中途封禁、超时、MKCOL 失败）吞成 UNSUPPORTED：
      // UNSUPPORTED 会写永久 local_deleted 墓碑，导致删除永不被重试、
      // 且远端后续修改会把已删文件复活。向上抛出由引擎按可重试错误处理。
      LOG.warn(`webdav MOVE failed, rethrowing for retry (${path}): ${err.message}`);
      throw error as Error;
    }
  }

  /** 兼容保留接口：生产同步路径禁用直接 HTTP DELETE，防止误删 Obsidian 远端文件。 */
  public async deleteRemote(path: string): Promise<void> {
    WebDavProvider.assertSafeSyncPath(path);
    throw new Error('直接 HTTP DELETE 已被禁用，请使用移入 .trash/ 软删除或手动保留远端');
  }

  public async stat(path: string): Promise<RemoteEntry | null> {
    WebDavProvider.assertSafeSyncPath(path);
    const url: string = `${this.baseUrl}/${encodePath(path)}`;
    const response: http.HttpResponse = await this.request(url, http.RequestMethod.HEAD,
      http.HttpDataType.STRING);
    if (response.responseCode === 404) {
      return null;
    }
    const entry: RemoteEntry = new RemoteEntry();
    entry.path = path;
    entry.isDir = false;
    if (response.responseCode >= 200 && response.responseCode < 300) {
      entry.serverTag = headerValueOf(response.header,
        ['getetag', 'GetETag', 'GETETAG']);
      const sizeText: string = headerValueOf(response.header,
        ['content-length', 'Content-Length', 'CONTENT-LENGTH']).trim();
      const size: number = Number(sizeText);
      if (!Number.isNaN(size) && size > 0) {
        entry.size = size;
      }
      return entry;
    }
    // 服务器不支持 HEAD 或其他异常状态：保守视为远端仍存在，交由调用方跳过本地删除。
    LOG.warn(`webdav stat unexpected code (${response.responseCode}): ${path}`);
    return entry;
  }

  public async putManifest(entries: RemoteEntry[]): Promise<void> {
    const files: WebDavFileRaw[] = [];
    for (const entry of entries) {
      if (!SyncPathGuard.isSafeSyncPath(entry.path)) {
        continue;
      }
      const item: WebDavFileRaw = new WebDavFileRaw();
      item.path = entry.path;
      item.hash = entry.etag;
      item.mtime = entry.mtime;
      item.size = entry.size;
      files.push(item);
    }
    const nextKey: string = WebDavProvider.manifestKeyOfRaw(files);
    if (this.primaryManifestFound && nextKey === this.manifestSnapshotKey) {
      LOG.info('manifest unchanged, skip PUT');
      return;
    }
    const manifest: WebDavManifestRaw = new WebDavManifestRaw();
    manifest.version = '1';
    manifest.files = files;
    const body: string = JSON.stringify(manifest);
    const url: string = `${this.baseUrl}/${encodePath(WebDavProvider.MANIFEST)}`;
    const response: http.HttpResponse = await this.request(url, http.RequestMethod.PUT,
      http.HttpDataType.STRING, body, WebDavProvider.TEXT_PUT_HEADERS);
    if (response.responseCode === 403 || response.responseCode === 404 ||
      response.responseCode === 409) {
      await this.mkdirRemote(WebDavProvider.MANIFEST_DIR);
        const retry: http.HttpResponse = await this.request(url, http.RequestMethod.PUT,
          http.HttpDataType.STRING, body, WebDavProvider.TEXT_PUT_HEADERS);
      if (retry.responseCode >= 200 && retry.responseCode < 300) {
        this.primaryManifestFound = true;
        this.manifestSnapshotKey = nextKey;
        return;
      }
      if (retry.responseCode === 409) {
        throw new Error(`远端目录不存在(409)，请先在 WebDAV 服务端创建目录: ${this.baseUrl}`);
      }
      throw new Error(describeCode(retry.responseCode, 'webdav PUT manifest'));
    }
    if (response.responseCode < 200 || response.responseCode >= 300) {
      throw new Error(describeCode(response.responseCode, 'webdav PUT manifest'));
    }
    this.primaryManifestFound = true;
    this.manifestSnapshotKey = nextKey;
  }

  /** 增量更新 `.onionnote/manifest.json` 中的单个条目（冲突确认覆盖远端后调用）。 */
  public async patchManifestEntry(entry: RemoteEntry): Promise<void> {
    WebDavProvider.assertSafeSyncPath(entry.path);
    const current: RemoteEntry[] = await this.listManifest();
    const updated: RemoteEntry[] = [];
    let replaced: boolean = false;
    for (const item of current) {
      if (item.path === entry.path) {
        updated.push(entry);
        replaced = true;
      } else {
        updated.push(item);
      }
    }
    if (!replaced) {
      updated.push(entry);
    }
    this.manifestSnapshotKey = '';
    await this.putManifest(updated);
  }

  /** 读取 `.onionnote/` 下的应用元数据文件（如收藏列表），404 返回 null。 */
  public async readRemoteMetadata(relativePath: string): Promise<string | null> {
    WebDavProvider.assertAllowedMetadataPath(relativePath);
    const url: string = `${this.baseUrl}/${encodePath(relativePath)}`;
    const response: http.HttpResponse = await this.request(url, http.RequestMethod.GET,
      http.HttpDataType.STRING);
    if (response.responseCode === 404) {
      return null;
    }
    if (response.responseCode !== 200) {
      throw new Error(describeCode(response.responseCode, 'webdav GET metadata'));
    }
    return WebDavProvider.extractTextPayload(
      response.result, 'webdav metadata response is not text');
  }

  /** 写入 `.onionnote/` 下的应用元数据文件（自动创建 `.onionnote/` 目录）。 */
  public async writeRemoteMetadata(relativePath: string, content: string): Promise<void> {
    WebDavProvider.assertAllowedMetadataPath(relativePath);
    const url: string = `${this.baseUrl}/${encodePath(relativePath)}`;
    const response: http.HttpResponse = await this.request(url, http.RequestMethod.PUT,
      http.HttpDataType.STRING, content);
    if (response.responseCode === 403 || response.responseCode === 404 ||
      response.responseCode === 409) {
      await this.mkdirRemote(WebDavProvider.MANIFEST_DIR);
        const retry: http.HttpResponse = await this.request(url, http.RequestMethod.PUT,
          http.HttpDataType.STRING, content, WebDavProvider.TEXT_PUT_HEADERS);
      if (retry.responseCode >= 200 && retry.responseCode < 300) {
        return;
      }
      throw new Error(describeCode(retry.responseCode, 'webdav PUT metadata'));
    }
    if (response.responseCode < 200 || response.responseCode >= 300) {
      throw new Error(describeCode(response.responseCode, 'webdav PUT metadata'));
    }
  }

  /** 严格白名单校验：仅允许读写 `.onionnote/<name>.json`，严禁触碰 `.obsidian/`、`.trash/` 或越界路径。 */
  private static assertAllowedMetadataPath(relativePath: string): void {
    const prefix: string = `${WebDavProvider.MANIFEST_DIR}/`;
    if (!relativePath.startsWith(prefix) || !relativePath.endsWith('.json') ||
      relativePath.includes('\\') || relativePath.includes('..')) {
      throw new Error(`unsafe metadata path: ${relativePath}`);
    }
    const name: string = relativePath.substring(prefix.length);
    if (name.length === 0 || name.includes('/') || name.startsWith('.')) {
      throw new Error(`unsafe metadata filename: ${relativePath}`);
    }
  }

  /**
   * 读取远端清单条目；优先 `.onionnote/manifest.json`，不存在时依次只读回退
   * 旧版 `.mysidian/manifest.json`（改名前应用写入）与更早的根目录
   * `mysidian-manifest.json`。回退源只用于读取已知内容哈希（三方比较与
   * 跨版本共存），写入一律走新位置，旧清单保持原样。
   */
  private async listManifest(): Promise<RemoteEntry[]> {
    const primaryUrl: string = `${this.baseUrl}/${encodePath(WebDavProvider.MANIFEST)}`;
    let response: http.HttpResponse = await this.request(primaryUrl, http.RequestMethod.GET,
      http.HttpDataType.STRING);
    let fromPrimary: boolean = response.responseCode === 200;
    if (response.responseCode === 404) {
      const oldUrl: string = `${this.baseUrl}/${encodePath(WebDavProvider.OLD_MANIFEST)}`;
      response = await this.request(oldUrl, http.RequestMethod.GET, http.HttpDataType.STRING);
    }
    if (response.responseCode === 404) {
      const legacyUrl: string = `${this.baseUrl}/${encodePath(WebDavProvider.LEGACY_MANIFEST)}`;
      response = await this.request(legacyUrl, http.RequestMethod.GET, http.HttpDataType.STRING);
    }
    if (response.responseCode === 404) {
      this.primaryManifestFound = false;
      this.manifestSnapshotKey = '';
      return [];
    }
    if (response.responseCode !== 200) {
      throw new Error(describeCode(response.responseCode, 'webdav GET list'));
    }
    const payload: string = WebDavProvider.extractTextPayload(
      response.result, 'webdav manifest response is not text');
    const parsed: RemoteEntry[] = parseManifest(payload);
    this.primaryManifestFound = fromPrimary;
    this.manifestSnapshotKey = fromPrimary ? WebDavProvider.manifestKeyOfEntries(parsed) : '';
    return parsed;
  }

  private static manifestKeyOfRaw(files: WebDavFileRaw[]): string {
    const pairs: string[] = [];
    for (const item of files) {
      pairs.push(`${item.path ?? ''}\t${(item.hash ?? '').toLowerCase()}`);
    }
    pairs.sort();
    return pairs.join('\n');
  }

  private static manifestKeyOfEntries(entries: RemoteEntry[]): string {
    const pairs: string[] = [];
    for (const item of entries) {
      pairs.push(`${item.path}\t${item.etag.toLowerCase()}`);
    }
    pairs.sort();
    return pairs.join('\n');
  }

  /**
   * 通过 PROPFIND 枚举远端真实同步条目。
   * 优先尝试 Depth: infinity 单请求全库枚举（fnOS 等服务端支持，把每轮同步的
   * 带认证请求从几十个降到 1 个，从根本上避免认证突发限流/防暴力破解）；
   * 服务端明确拒绝 infinity 时回退逐层 Depth:1 BFS。
   * 仅当服务端明确返回 405/501 不支持 PROPFIND 时才回退清单模式；
   * 任何鉴权、网络或子目录枚举失败都必须向上抛出中止本轮同步，
   * 防止用残缺清单误判远端或本地删除。
   */
  private async propfindEntries(): Promise<PropfindResult> {
    const out: PropfindResult = new PropfindResult();
    try {
      const fast: RemoteEntry[] | null = await this.propfindRecursive();
      if (fast !== null) {
        out.supported = true;
        out.entries = fast;
        return out;
      }
      const queue: PropfindQueueDir[] = [];
      const rootItem: PropfindQueueDir = new PropfindQueueDir();
      queue.push(rootItem);
      const visitedDirs: Set<string> = new Set<string>(['']);
      const seenFiles: Set<string> = new Set<string>();
      const files: RemoteEntry[] = [];
      while (queue.length > 0) {
        const take: number = Math.min(queue.length, WebDavProvider.PROPFIND_CONCURRENCY);
        const batch: PropfindQueueDir[] = queue.splice(0, take);
        const results: PropfindDirResult[] = await Promise.all(batch.map(
          (item: PropfindQueueDir): Promise<PropfindDirResult> => {
            return this.propfindOneDir(item);
          }));
        for (let r = 0; r < results.length; r++) {
          const result: PropfindDirResult = results[r];
          const parent: PropfindQueueDir = batch[r];
          for (const sub of result.subDirs) {
            if (!visitedDirs.has(sub)) {
              visitedDirs.add(sub);
              const next: PropfindQueueDir = new PropfindQueueDir();
              next.dir = sub;
              next.depth = parent.depth + 1;
              queue.push(next);
            }
          }
          for (const file of result.files) {
            if (!seenFiles.has(file.path)) {
              seenFiles.add(file.path);
              files.push(file);
            }
          }
        }
      }
      out.supported = true;
      out.entries = files;
      return out;
    } catch (error) {
      if (error instanceof PropfindUnsupportedError) {
        LOG.info(`propfind unsupported by server, fallback to manifest: ${error.message}`);
        out.supported = false;
        return out;
      }
      throw error as Error;
    }
  }

  /**
   * Depth: infinity 单请求全库枚举（fnOS 实测支持，LAN 与中继均 207）。
   * 仅鉴权失败（401）直接上抛——不浪费认证尝试，防止喂大防暴力破解计数；
   * 其余非 2xx（400/403/404/405/500/501/502/507 等）一律返回 null 回退逐层
   * Depth:1 BFS：首轮目录未建（404）由 BFS 的 ensureRemoteRoot() 自愈，
   * 网关拒绝大递归（500/502）也能走通，BFS 内真实错误仍会照常上抛。
   * 部分服务端（坚果云实测）对 infinity 静默按 Depth:1 处理：仍返回 207，
   * 但只含一级条目。若响应里出现子目录却没有任何嵌套文件，判定为降级，
   * 返回 null 回退逐层 BFS；全空目录树的误判只会多做几次无害请求。
   */
  private async propfindRecursive(): Promise<RemoteEntry[] | null> {
    let response: http.HttpResponse = await this.sendPropfind(this.baseUrl, 'infinity');
    if (response.responseCode === 301 || response.responseCode === 302 ||
      response.responseCode === 307 || response.responseCode === 308) {
      const slashUrl: string = this.baseUrl.endsWith('/') ? this.baseUrl : `${this.baseUrl}/`;
      response = await this.sendPropfind(slashUrl, 'infinity');
    }
    if (response.responseCode !== 207 && response.responseCode !== 200) {
      if (response.responseCode === 401) {
        LOG.error(`propfind depth-infinity 401 on ${this.baseUrl}`);
        throw new Error(describeCode(response.responseCode, 'webdav PROPFIND'));
      }
      LOG.info(`propfind depth-infinity failed (${response.responseCode}), fallback to depth-1 bfs`);
      return null;
    }
    const payload: string = WebDavProvider.extractTextPayload(
      response.result, 'propfind response is not text');
    assertMultistatusPayload(payload);
    const items: PropfindItem[] = parseMultistatus(payload);
    const files: RemoteEntry[] = [];
    let sawDir = false;
    let sawNestedFile = false;
    for (const it of items) {
      const rel: string | null = hrefToRelative(it.href, this.baseUrl, this.config.remoteRoot);
      if (rel === null || rel.length === 0) {
        continue;
      }
      if (it.isDir) {
        sawDir = true;
        continue;
      }
      if (rel.includes('/')) {
        sawNestedFile = true;
      }
      if (WebDavProvider.hasIgnoredSegment(rel) ||
        rel === WebDavProvider.MANIFEST || rel === WebDavProvider.LEGACY_MANIFEST) {
        continue;
      }
      if (!SyncPathGuard.isSafeSyncPath(rel)) {
        continue;
      }
      const entry: RemoteEntry = new RemoteEntry();
      entry.path = rel;
      entry.etag = '';
      entry.size = it.size;
      const parsedMtime: number = Date.parse(it.mtime);
      entry.mtime = Number.isNaN(parsedMtime) || parsedMtime <= 0 ? 0 : parsedMtime;
      entry.serverTag = it.etag.length > 0 ? it.etag : `${entry.mtime}~${entry.size}`;
      entry.isDir = false;
      files.push(entry);
    }
    if (sawDir && !sawNestedFile) {
      LOG.info('propfind depth-infinity silently degraded (dirs present but no nested files), fallback to depth-1 bfs');
      return null;
    }
    LOG.info(`propfind depth-infinity ok: ${items.length} responses, ${files.length} sync files`);
    return files;
  }

  /** PROPFIND 单个远端目录（Depth:1），返回受信任的子目录与同步文件。 */
  private async propfindOneDir(item: PropfindQueueDir): Promise<PropfindDirResult> {
    const result: PropfindDirResult = new PropfindDirResult();
    if (item.depth > WebDavProvider.MAX_PROPFIND_DEPTH) {
      // 不能静默返回空结果：超出深度上限的文件会从远端清单中消失，
      // 本地同名文件会被误判为新增而盲推送覆盖远端。向上抛出中止本轮
      // 同步，由上层按同步失败处理（与"枚举失败必须中止"的策略一致）。
      throw new Error(`webdav bfs depth exceeded (${item.depth} > ${WebDavProvider.MAX_PROPFIND_DEPTH}): ${item.dir}`);
    }
    const url: string = item.dir.length === 0 ? this.baseUrl
      : `${this.baseUrl}/${encodePath(item.dir)}`;
    let response: http.HttpResponse = await this.sendPropfind(url);
    if (response.responseCode === 301 || response.responseCode === 302 ||
      response.responseCode === 307 || response.responseCode === 308 ||
      response.responseCode === 404) {
      const slashUrl: string = url.endsWith('/') ? url : `${url}/`;
      if (slashUrl !== url) {
        const retrySlash: http.HttpResponse = await this.sendPropfind(slashUrl);
        // 仅当尾斜杠重试真正成功（207/200）才采纳；失败时保留原响应，
        // 让下方 404 根目录恢复与错误路径按原状态码继续判断。
        if (retrySlash.responseCode === 207 || retrySlash.responseCode === 200) {
          response = retrySlash;
        }
      }
    }
    if (response.responseCode === 404 && item.dir.length === 0 &&
      this.config.remoteRoot.trim().length > 0 && await this.ensureRemoteRoot()) {
      const rootUrl: string = url.endsWith('/') ? url : `${url}/`;
      response = await this.sendPropfind(rootUrl);
    }
    if (response.responseCode !== 207 && response.responseCode !== 200) {
      LOG.error(`propfind ${response.responseCode} on ${url}`);
      if (item.dir.length === 0 &&
        (response.responseCode === 405 || response.responseCode === 501)) {
        throw new PropfindUnsupportedError(response.responseCode);
      }
      throw new Error(describeCode(response.responseCode, 'webdav PROPFIND'));
    }
    const payload: string = WebDavProvider.extractTextPayload(
      response.result, 'propfind response is not text');
    assertMultistatusPayload(payload);
    const items: PropfindItem[] = parseMultistatus(payload);
    for (const it of items) {
      const rel: string | null = hrefToRelative(it.href, this.baseUrl, this.config.remoteRoot);
      if (rel === null || rel.length === 0) {
        continue;
      }
      if (rel === item.dir) {
        continue;
      }
      const name: string = lastNameOf(rel);
      if (it.isDir) {
        if (WebDavProvider.hasIgnoredSegment(rel) || SyncPathGuard.isIgnoredDirName(name)) {
          continue;
        }
        result.subDirs.push(rel);
        continue;
      }
      if (rel === WebDavProvider.MANIFEST || rel === WebDavProvider.LEGACY_MANIFEST) {
        continue;
      }
      if (!SyncPathGuard.isSafeSyncPath(rel)) {
        continue;
      }
      const entry: RemoteEntry = new RemoteEntry();
      entry.path = rel;
      entry.etag = '';
      entry.size = it.size;
      const parsedMtime: number = Date.parse(it.mtime);
      entry.mtime = Number.isNaN(parsedMtime) || parsedMtime <= 0 ? 0 : parsedMtime;
      entry.serverTag = it.etag.length > 0 ? it.etag : `${entry.mtime}~${entry.size}`;
      entry.isDir = false;
      result.files.push(entry);
    }
    return result;
  }

  private static assertSafeSyncPath(path: string): void {
    if (!SyncPathGuard.isSafeSyncPath(path)) {
      throw new Error(`受保护或非同步路径已拦截: ${path}`);
    }
  }

  private static hasIgnoredSegment(path: string): boolean {
    const segs: string[] = path.split('/');
    for (const seg of segs) {
      if (SyncPathGuard.isIgnoredDirName(seg)) {
        return true;
      }
    }
    return false;
  }

  private static withCollisionSuffix(trashPath: string): string {
    const slash: number = trashPath.lastIndexOf('/');
    const dir: string = slash >= 0 ? trashPath.substring(0, slash + 1) : '';
    const file: string = slash >= 0 ? trashPath.substring(slash + 1) : trashPath;
    const dot: number = file.lastIndexOf('.');
    const suffix: string = `_${Date.now()}`;
    if (dot <= 0) {
      return `${dir}${file}${suffix}`;
    }
    return `${dir}${file.substring(0, dot)}${suffix}${file.substring(dot)}`;
  }

  private async sendPropfind(targetUrl: string, depth: string = '1'): Promise<http.HttpResponse> {
    return this.request(targetUrl, WebDavProvider.PROPFIND_METHOD,
      http.HttpDataType.STRING, WebDavProvider.PROPFIND_BODY,
      { 'Depth': depth, 'Content-Type': 'application/xml;charset=utf-8' });
  }

  public async disconnect(): Promise<void> {
    // 请求实例已按次创建/销毁，无长生命周期资源需要释放。
  }

  /**
   * 发送 HTTP 请求（对齐 sync-engine 插件的重试与限流策略：
   * 401 不重试——认证失败立即上抛，不喂服务器防暴力破解计数，由冷却机制接管；
   * 408/425/429/5xx/网络异常用全抖动指数退避重试；429 触发自适应请求间距惩罚，
   * 成功响应逐步衰减）。每次尝试创建独立 HttpRequest 实例并在完成后销毁，
   * 防止并发认证头竞态丢失。体积熔断错误（SyncOversizedError）属持续性策略
   * 状态，不参与瞬时错误重试。
   */
  private async request(url: string, method: http.RequestMethod, expect: http.HttpDataType,
    body?: string | ArrayBuffer, extraHeaders?: Record<string, string>): Promise<http.HttpResponse> {
    if (this.baseUrl.length === 0) {
      throw new Error('webdav provider is not connected');
    }
    let attempt: number = 0;
    while (true) {
      try {
        const response: http.HttpResponse = await this.sendOnce(
          url, method, expect, body, extraHeaders);
        this.applyResponsePacing(response.responseCode);
        if (isRetryableStatus(response.responseCode) &&
          attempt < WebDavProvider.MAX_RETRY_ATTEMPTS) {
          const waitMs: number = computeRetryDelayMs(attempt, response);
          attempt++;
          LOG.warn(`webdav HTTP ${response.responseCode}, retry #${attempt} after ${waitMs}ms`);
          await WebDavProvider.delay(waitMs);
          continue;
        }
        return response;
      } catch (error) {
        if (error instanceof SyncOversizedError) {
          throw error;
        }
        const err = error as BusinessError;
        const code: number = err.code === undefined ? 0 : err.code;
        if (!isNetworkErrorCode(code)) {
          throw error as Error;
        }
        const action: string = `${method} ${urlPathOf(url)}`;
        if (isNonRetryableNetworkCode(code) || attempt >= WebDavProvider.MAX_RETRY_ATTEMPTS) {
          LOG.error(`webdav ${action} failed: code=${code}, message=${err.message}`);
          throw new Error(describeNetworkError(error, action));
        }
        const waitMs: number = computeRetryDelayMs(attempt, null);
        attempt++;
        LOG.warn(`webdav transient error (${code}), retry #${attempt} after ${waitMs}ms: ${err.message}`);
        await WebDavProvider.delay(waitMs);
        continue;
      }
    }
  }

  /** 429 自适应请求间距惩罚：被限流翻倍抬升，成功与其余状态逐步衰减。 */
  private applyResponsePacing(responseCode: number): void {
    if (responseCode === 429) {
      this.pacingPenaltyMs = Math.min(Math.max(this.pacingPenaltyMs * 2, 10),
        WebDavProvider.MAX_PACING_PENALTY_MS);
    } else {
      // 成功（2xx）与其余错误状态都衰减：惩罚只应在持续被限流时保留，
      // 若成功请求不衰减，一次 429 会拖慢整个会话的每个后续请求。
      this.pacingPenaltyMs = Math.floor(this.pacingPenaltyMs / 2);
      if (this.pacingPenaltyMs < 1) {
        this.pacingPenaltyMs = 0;
      }
    }
  }

  /** 请求发出前的限流间距等待（对齐 pacingPenaltyMs 惩罚窗口）。 */
  private async waitPacingGap(): Promise<void> {
    if (this.pacingPenaltyMs > 0) {
      const elapsedMs: number = Date.now() - this.lastRequestFinishedAt;
      const waitMs: number = this.pacingPenaltyMs - elapsedMs;
      if (waitMs > 0) {
        await WebDavProvider.delay(waitMs);
      }
    }
  }

  private async sendOnce(url: string, method: http.RequestMethod, expect: http.HttpDataType,
    body?: string | ArrayBuffer, extraHeaders?: Record<string, string>): Promise<http.HttpResponse> {
    await this.waitPacingGap();
    const request: http.HttpRequest = http.createHttp();
    try {
      const headers: Record<string, string> = this.buildHeaders();
      if (extraHeaders !== undefined) {
        const keys: string[] = Object.keys(extraHeaders);
        for (const key of keys) {
          const value: string | undefined = extraHeaders[key];
          if (value !== undefined) {
            headers[key] = value;
          }
        }
      }
      const options: http.HttpRequestOptions = {
        method: method,
        expectDataType: expect,
        header: headers,
        // 显式禁用系统 HTTP 缓存（默认 true）：避免读到旧 manifest.json、
        // 旧版笔记或过期的 302 重定向结果。
        usingCache: false,
        // 缓冲式请求的响应体积上限（后备防线）：默认仅 5MB，PROPFIND/清单/
        // readRemote 等大响应会被 netstack 以 2300023/2300063 截断；显式抬到
        // 64MB+1MB——与流式读取熔断同一上限，任何缓冲响应都无法无界膨胀。
        maxLimit: STREAM_HARD_CAP_BYTES,
        readTimeout: 30000,
        connectTimeout: 15000
      };
      if (this.config.skipCertVerify) {
        options.remoteValidation = 'skip';
      } else if (this.config.caCertPath.length > 0) {
        options.caPath = this.config.caCertPath;
      }
      // 空字符串 body 不能赋给 extraData：OH http 模块会抛 401 Parameter error
      // （推送 0 字节笔记曾被误判为认证失败触发 300s 冷却）；空 body 直接省略。
      if (body !== undefined && (typeof body !== 'string' || body.length > 0)) {
        options.extraData = body;
      }
      let response: http.HttpResponse;
      try {
        response = await request.request(url, options);
      } catch (error) {
        const err = error as BusinessError;
        if (err.code === 2300023 || err.code === 2300063) {
          // 响应超出 maxLimit 后备上限（2300023 写入失败 / 2300063 超最大体积）。
          throw new SyncOversizedError(STREAM_HARD_CAP_BYTES, url);
        }
        throw error as Error;
      }
      this.lastRequestFinishedAt = Date.now();
      return response;
    } finally {
      request.destroy();
    }
  }

  /**
   * 流式下载远端文件到本地路径（requestInStream）：响应分块直写临时文件，
   * 完成后 fsync + rename 原子替换。体积安全不依赖服务器自报 size，而是
   * 在消费点强制：Content-Length 前置校验（headersReceive）+ 分块累计熔断
   * （dataReceive）双防线，任一超限立即 destroy 连接并抛 SyncOversizedError，
   * 谎报体积/无 Content-Length（chunked）的服务端同样被兜住。
   * 瞬时错误（429/5xx/网络异常）沿用全抖动退避重试，每次尝试重建临时文件。
   */
  private async streamToPath(url: string, destPath: string, action: string, entry?: RemoteEntry): Promise<void> {
    if (this.baseUrl.length === 0) {
      throw new Error('webdav provider is not connected');
    }
    const tempPath: string = `${destPath}.sync-tmp`;
    let attempt: number = 0;
    while (true) {
      const file = fileIo.openSync(tempPath,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      let closed: boolean = false;
      try {
        const outcome: StreamFetchOutcome = await this.streamFetchOnce(url,
          (chunk: ArrayBuffer): void => {
            fileIo.writeSync(file.fd, chunk);
          });
        this.applyResponsePacing(outcome.responseCode);
        this.lastRequestFinishedAt = Date.now();
        if (isRetryableStatus(outcome.responseCode) &&
          attempt < WebDavProvider.MAX_RETRY_ATTEMPTS) {
          fileIo.closeSync(file);
          closed = true;
          const waitMs: number = computeRetryDelayMs(attempt, null);
          attempt++;
          LOG.warn(`webdav ${action} HTTP ${outcome.responseCode}, retry #${attempt} after ${waitMs}ms`);
          await WebDavProvider.delay(waitMs);
          continue;
        }
        if (outcome.responseCode !== 200) {
          throw new Error(describeCode(outcome.responseCode, action));
        }
        fileIo.fsyncSync(file.fd);
        fileIo.closeSync(file);
        closed = true;
        fileIo.renameSync(tempPath, destPath);
        if (entry !== undefined && entry.mtime <= 0 && outcome.lastModifiedMs > 0) { entry.mtime = outcome.lastModifiedMs; }
        return;
      } catch (error) {
        if (!closed) {
          fileIo.closeSync(file);
        }
        WebDavProvider.removeTempFileSafe(tempPath);
        if (error instanceof SyncOversizedError) {
          throw error;
        }
        const err = error as BusinessError;
        const code: number = err.code === undefined ? 0 : err.code;
        if (!isNetworkErrorCode(code)) {
          throw error as Error;
        }
        const label: string = `${action} ${urlPathOf(url)}`;
        if (isNonRetryableNetworkCode(code) || attempt >= WebDavProvider.MAX_RETRY_ATTEMPTS) {
          LOG.error(`webdav ${label} failed: code=${code}, message=${err.message}`);
          throw new Error(describeNetworkError(error, label));
        }
        const waitMs: number = computeRetryDelayMs(attempt, null);
        attempt++;
        LOG.warn(`webdav ${label} transient error (${code}), retry #${attempt} after ${waitMs}ms: ${err.message}`);
        await WebDavProvider.delay(waitMs);
        continue;
      }
    }
  }

  /**
   * 单次流式 GET（requestInStream）。事件订阅必须在发起请求前同步完成，
   * 每次调用新建并销毁独立 HttpRequest 实例（官方 FAQ：复用会偶发丢失
   * headersReceive 回调）。熔断状态以 fuseBytes 记录（0 = 未熔断），
   * 便于在 throw 点构造确定的 Error 实例。
   */
  private async streamFetchOnce(url: string,
    sink: (chunk: ArrayBuffer) => void): Promise<StreamFetchOutcome> {
    await this.waitPacingGap();
    const httpRequest: http.HttpRequest = http.createHttp();
    const outcome: StreamFetchOutcome = new StreamFetchOutcome();
    let fuseBytes: number = 0;
    const dataEnd: Promise<void> = new Promise<void>((resolve: () => void): void => {
      httpRequest.on('dataEnd', (): void => {
        resolve();
      });
    });
    try {
      httpRequest.on('headersReceive', (header: Object): void => {
        const declared: number = contentLengthOf(header);
        if (isDeclaredOverCap(declared)) {
          fuseBytes = declared;
          httpRequest.destroy();
          return;
        }
        outcome.lastModifiedMs = extractLastModifiedMs(header);
      });
      httpRequest.on('dataReceive', (chunk: ArrayBuffer): void => {
        if (fuseBytes > 0) {
          return;
        }
        outcome.totalBytes += chunk.byteLength;
        if (isStreamOverCap(outcome.totalBytes)) {
          fuseBytes = outcome.totalBytes;
          httpRequest.destroy();
          return;
        }
        sink(chunk);
      });
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.GET,
        header: this.buildHeaders(),
        // 显式禁用系统 HTTP 缓存：拉取必须总是命中服务端最新内容。
        usingCache: false,
        // 大文件慢链路放宽读取超时（官方建议：流式传输较大数据时增大该值）。
        readTimeout: 300000,
        connectTimeout: 15000
      };
      if (this.config.skipCertVerify) {
        options.remoteValidation = 'skip';
      } else if (this.config.caCertPath.length > 0) {
        options.caPath = this.config.caCertPath;
      }
      outcome.responseCode = await httpRequest.requestInStream(url, options);
      if (fuseBytes > 0) {
        throw new SyncOversizedError(fuseBytes, url);
      }
      // 等待响应体完整接收（requestInStream 的 resolve 语义未承诺晚于
      // dataEnd），保证 rename 前临时文件内容完整。
      await dataEnd;
      if (fuseBytes > 0) {
        throw new SyncOversizedError(fuseBytes, url);
      }
      return outcome;
    } catch (error) {
      if (fuseBytes > 0) {
        throw new SyncOversizedError(fuseBytes, url);
      }
      throw error as Error;
    } finally {
      httpRequest.destroy();
    }
  }

  private static async delay(ms: number): Promise<void> {
    return new Promise<void>((resolve: () => void): void => {
      setTimeout((): void => {
        resolve();
      }, ms);
    });
  }

  /** 仅注入 Authorization：Content-Type 不默认携带，由各调用方按方法显式传入
      （PUT 文本/二进制、PROPFIND XML），GET/HEAD/MKCOL/MOVE 不带，避免严格
      网关或 CDN 签名校验拒收无意义 Content-Type 的请求。 */
  private buildHeaders(): Record<string, string> {
    const headers: Record<string, string> = {};
    if (this.config.username.length > 0) {
      const raw: string = `${this.config.username}:${this.config.password}`;
      const encoder: util.TextEncoder = util.TextEncoder.create();
      const encoded: string = new util.Base64Helper().encodeToStringSync(encoder.encodeInto(raw));
      headers['Authorization'] = `Basic ${encoded}`;
    }
    return headers;
  }

  /** MOVE Destination 头：默认 RFC 4918 绝对 URL；网关拒绝（502）后改用纯路径形式。 */
  private destinationHeaderOf(remotePath: string): string {
    if (this.preferPathDestination) {
      return destinationPathOf(this.baseUrl, remotePath);
    }
    return `${this.baseUrl}/${encodePath(remotePath)}`;
  }

  /** 删除遗留临时文件（写失败时清理，存在才删，删除失败不掩盖原异常）。 */
  private static removeTempFileSafe(path: string): void {
    try {
      if (fileIo.accessSync(path)) {
        fileIo.unlinkSync(path);
      }
    } catch (error) {
      LOG.warn(`remove temp file failed: ${path}`);
    }
  }

  /** 读取沙箱文件的二进制内容。 */
  private static readBytes(path: string): ArrayBuffer {
    const source = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
    const stat = fileIo.statSync(path);
    const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
    try {
      fileIo.readSync(source.fd, buffer);
    } finally {
      fileIo.closeSync(source);
    }
    return buffer;
  }

  /** 提取文本响应体：支持直接 string 及 UTF-8 ArrayBuffer（兼容 octet-stream MIME 返回）。 */
  private static extractTextPayload(payload: string | Object | ArrayBuffer,
    errorMessage: string): string {
    if (typeof payload === 'string') {
      return payload;
    }
    if (payload instanceof ArrayBuffer) {
      const decoder: util.TextDecoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });
      return decoder.decodeToString(new Uint8Array(payload));
    }
    throw new Error(errorMessage);
  }

  private static readText(path: string): string {
    return fileIo.readTextSync(path);
  }
}
