import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { RemoteEntry, SyncPathGuard } from '@ohos/domain';
import { Logger } from '@ohos/common';

const LOG: Logger = new Logger('OnionNoteWebDav');

/**
 * WebDAV 纯协议层：不依赖网络与文件 IO 的数据模型、XML / 清单解析、
 * URL / 路径处理、Header / 错误描述与重试策略。自 WebDavProvider.ets
 * 抽离（2026-12-13），供 provider 与单元测试共用；修改解析逻辑必须
 * 同步补齐 / 跑通 WebDavProtocol.test.ets 再提交。
 */

/** 远端清单文件（JSON）原始结构。 */
export class WebDavManifestRaw {
  version?: string = '';
  files?: WebDavFileRaw[] = [];
}

/** 远端清单条目原始结构。 */
export class WebDavFileRaw {
  path?: string = '';
  hash?: string = '';
  mtime?: number = 0;
  size?: number = 0;
}

/** PROPFIND 多状态响应中的单个条目解析结果。 */
export class PropfindItem {
  href: string = '';
  isDir: boolean = false;
  size: number = 0;
  mtime: string = '';
  etag: string = '';
}

/**
 * 瞬时故障判定：认证过期/封禁（401/403/407）、超时（408）、资源被临时锁定（423，
 * 部分服务器在并发写入/整理期间短暂返回）、限流（429）、
 * 服务端错误（5xx，501「未实现」除外）。此类失败应重试而非永久跳过。
 */
export function isTransientHttpCode(code: number): boolean {
  return code === 401 || code === 403 || code === 407 || code === 408 ||
    code === 423 || code === 429 || (code >= 500 && code !== 501);
}

/** 取路径最后一段名称。 */
export function lastNameOf(path: string): string {
  const idx: number = path.lastIndexOf('/');
  return idx < 0 ? path : path.substring(idx + 1);
}

/** 取相对路径的目录部分（不含末尾分隔符）。 */
export function dirnameOf(path: string): string {
  const index: number = path.lastIndexOf('/');
  return index <= 0 ? '' : path.substring(0, index);
}

/** 将 multistatus XML 中的 href 转为相对 baseUrl 的路径；无法映射时返回 null。 */
export function hrefToRelative(href: string, baseUrl: string, remoteRoot: string): string | null {
  if (href.length === 0) {
    return null;
  }
  const rawBasePath: string = urlPathOf(baseUrl);
  const decodedBasePath: string = decodePathSafe(rawBasePath);
  let rawHref: string = href;
  if (rawHref.startsWith('http://') || rawHref.startsWith('https://')) {
    rawHref = urlPathOf(rawHref);
  }
  let path: string = decodePathSafe(rawHref);
  if (decodedBasePath.length > 0 && path.startsWith(decodedBasePath)) {
    path = path.substring(decodedBasePath.length);
  } else if (rawBasePath.length > 0 && path.startsWith(rawBasePath)) {
    path = path.substring(rawBasePath.length);
  } else {
    // 部分服务端返回相对 href：回退按路径段匹配远端根目录。
    // 用整段比较而非 indexOf 子串定位，避免根目录名是其它路径段
    // 的子串时（如 notes2026/）解析错位。
    const rootName: string = remoteRoot.trim();
    const rootSegs: string[] = rootName.split('/').filter(
      (seg: string): boolean => seg.length > 0);
    if (rootSegs.length > 0) {
      const segs: string[] = path.split('/');
      let found: number = -1;
      for (let i = segs.length - rootSegs.length; i >= 0; i--) {
        let matched: boolean = true;
        for (let k = 0; k < rootSegs.length; k++) {
          if (segs[i + k] !== rootSegs[k]) {
            matched = false;
            break;
          }
        }
        if (matched) {
          found = i;
          break;
        }
      }
      if (found < 0) {
        return null;
      }
      path = segs.slice(found + rootSegs.length).join('/');
    }
    // rootSegs 为空：远端根即服务器根，href 路径本身就是相对路径，
    // 直接走下方去斜杠与安全校验（此前返回 null 会把整个远端判空，
    // 触发全量盲推送覆盖远端文件）。
  }
  while (path.startsWith('/')) {
    path = path.substring(1);
  }
  // 目录 href 通常带尾斜杠，与文件路径统一为无尾斜杠形式，
  // 避免目录被误判为新子目录而重复递归枚举。
  while (path.endsWith('/')) {
    path = path.substring(0, path.length - 1);
  }
  // 路径穿越防护：任何路径段不得为 ".."/"."，防止异常/恶意
  // 服务端响应让 pull 把文件写到 vault 沙箱之外。
  if (!isSafeRelativePath(path)) {
    return null;
  }
  return path;
}

export function decodePathSafe(raw: string): string {
  try {
    return decodeURIComponent(raw);
  } catch (error) {
    return raw;
  }
}

/**
 * 相对路径安全校验：拒绝绝对路径、反斜杠、空段与 "."/".." 穿越段。
 */
export function isSafeRelativePath(path: string): boolean {
  if (path.length === 0 || path.startsWith('/') || path.includes('\\')) {
    return false;
  }
  const segments: string[] = path.split('/');
  for (const seg of segments) {
    if (seg === '..' || seg === '.' || seg.length === 0) {
      return false;
    }
  }
  return true;
}

/** 取 URL 的路径部分（不含协议与主机）。 */
export function urlPathOf(url: string): string {
  const schemeIdx: number = url.indexOf('://');
  let rest: string = schemeIdx < 0 ? url : url.substring(schemeIdx + 3);
  const slashIdx: number = rest.indexOf('/');
  return slashIdx < 0 ? '' : rest.substring(slashIdx);
}

/**
 * XML 命名实体反转义。文件名中的 & 在 multistatus 响应中为 &amp;，
 * 未反转义会导致 GET 路径与真实文件名不符（404）。&amp; 必须最后处理。
 */
export function xmlUnescape(text: string): string {
  let out: string = text;
  out = out.replaceAll('&lt;', '<');
  out = out.replaceAll('&gt;', '>');
  out = out.replaceAll('&quot;', '"');
  out = out.replaceAll('&apos;', "'");
  out = out.replaceAll('&amp;', '&');
  return out;
}

/**
 * 校验 PROPFIND 响应体确为 multistatus：网关/代理可能以 200 返回 HTML 错误页，
 * 若按空远端处理，本地整库会被误判为"远端已删"而批量进回收站——必须中止本轮同步。
 */
export function assertMultistatusPayload(payload: string): void {
  if (!/multistatus/i.test(payload)) {
    throw new Error('webdav propfind 响应不是 multistatus 内容（可能是网关错误页），已中止本轮同步以防误判远端为空');
  }
}

/**
 * 解析 PROPFIND multistatus 响应。WebDAV 命名空间前缀不固定（D:/d:/无前缀），
 * 采用对前缀不敏感的正则提取 response/href/collection/getcontentlength/getlastmodified。
 */
export function parseMultistatus(text: string): PropfindItem[] {
  const items: PropfindItem[] = [];
  const responseRe: RegExp = /<(?:[A-Za-z0-9_.-]+:)?response(?:\s[^>]*)?>([\s\S]*?)<\/(?:[A-Za-z0-9_.-]+:)?response>/g;
  let match: RegExpExecArray | null = responseRe.exec(text);
  while (match !== null) {
    const block: string = match[1];
    const item: PropfindItem = new PropfindItem();
    const hrefMatch: RegExpExecArray | null =
      /<(?:[A-Za-z0-9_.-]+:)?href(?:\s[^>]*)?>([\s\S]*?)<\/(?:[A-Za-z0-9_.-]+:)?href>/.exec(block);
    if (hrefMatch !== null) {
      item.href = xmlUnescape(hrefMatch[1].trim());
    }
    item.isDir = /<(?:[A-Za-z0-9_.-]+:)?collection[\s/>]/.test(block);
    const sizeMatch: RegExpExecArray | null =
      /<(?:[A-Za-z0-9_.-]+:)?getcontentlength(?:\s[^>]*)?>([\s\S]*?)<\/(?:[A-Za-z0-9_.-]+:)?getcontentlength>/.exec(block);
    if (sizeMatch !== null) {
      const parsed: number = Number(sizeMatch[1].trim());
      item.size = Number.isNaN(parsed) ? 0 : parsed;
    }
    const mtimeMatch: RegExpExecArray | null =
      /<(?:[A-Za-z0-9_.-]+:)?getlastmodified(?:\s[^>]*)?>([\s\S]*?)<\/(?:[A-Za-z0-9_.-]+:)?getlastmodified>/.exec(block);
    if (mtimeMatch !== null) {
      item.mtime = xmlUnescape(mtimeMatch[1].trim());
    }
    const etagMatch: RegExpExecArray | null =
      /<(?:[A-Za-z0-9_.-]+:)?getetag(?:\s[^>]*)?>([^<]*)<\/(?:[A-Za-z0-9_.-]+:)?getetag>/.exec(block);
    if (etagMatch !== null) {
      const etagText: string = xmlUnescape(etagMatch[1].trim());
      // 部分服务器（如 fnOS）在 404 propstat 中返回空 getetag，视为无值。
      if (etagText.length > 2 && etagText !== '""') {
        item.etag = etagText;
      }
    }
    if (item.href.length > 0) {
      items.push(item);
    }
    match = responseRe.exec(text);
  }
  return items;
}

/**
 * 可重试状态集合，对齐 sync-engine 插件：401 不在其中——认证失败立即上抛
 * （由 SyncViewModel 冷却机制暂停自动同步），绝不重试以免喂大 fnOS 等
 * 服务器的防暴力破解计数；425/500 一并纳入瞬时故障重试。
 */
export function isRetryableStatus(code: number): boolean {
  return code === 408 || code === 425 || code === 429 ||
    code === 500 || code === 502 || code === 503 || code === 504;
}

/** 从 headersReceive 回调对象提取 Content-Length（大小写不敏感），无法解析时返回 0 交由累计熔断兜底。 */
export function contentLengthOf(header: Object): number {
  const map: Record<string, string> = header as Record<string, string>;
  if (map === undefined || map === null) {
    return 0;
  }
  const keys: string[] = Object.keys(map);
  for (const key of keys) {
    if (key.toLowerCase() === 'content-length') {
      const value: string | undefined = map[key];
      if (value !== undefined && typeof value === 'string') {
        const parsed: number = Number(value.trim());
        if (!Number.isNaN(parsed) && parsed >= 0) {
          return parsed;
        }
      }
      return 0;
    }
  }
  return 0;
}

/** 全抖动指数退避（对齐 sync-engine 插件 retryDelay）：random × min(1000×2^n, 30s)。 */
export function computeRetryDelayMs(attempt: number, response: http.HttpResponse | null): number {
  if (response !== null) {
    const retryAfterRaw: string = headerValueOf(
      response.header, ['retry-after', 'Retry-After', 'RETRY-AFTER']);
    const seconds: number = Number(retryAfterRaw.trim());
    if (!Number.isNaN(seconds) && seconds > 0) {
      return Math.min(Math.max(Math.round(seconds * 1000), 300), 30000);
    }
  }
  const baseMs: number = Math.min(1000 * Math.pow(2, attempt), 30000);
  return Math.max(100, Math.round(Math.random() * baseMs));
}

/** 将 HTTP 状态码翻译为带排查建议的中文提示；所有文案统一携带 action（阶段/方法）便于排障。 */
export function describeCode(code: number, action: string): string {
  if (code === 400) {
    return `服务器拒绝请求(400) [${action}]：若使用明文 http://，请确认端口没有指向 HTTPS 服务（nginx 会返回 400）`;
  }
  if (code === 401) {
    return `认证失败(401) [${action}]：请检查 WebDAV 用户名与应用密码；` +
      `若凭据无误，可能已触发服务器防暴力破解保护，请稍候数分钟再试` +
      `（期间已暂停自动同步，可稍后手动重试）`;
  }
  if (code === 403) {
    return `无权限(403) [${action}]，该账号可能没有此目录的读写权限`;
  }
  if (code === 404) {
    return `远端路径不存在(404) [${action}]，请检查 WebDAV 远端目录配置`;
  }
  if (code === 405) {
    return `方法不被允许(405) [${action}]，服务端可能不支持此方法`;
  }
  if (code === 423) {
    return `远端文件被锁定(423) [${action}]，可能正在被桌面端同步占用`;
  }
  if (code === 429) {
    return `WebDAV 请求过于频繁(429) [${action}]，已自动退避重试但仍被限流，请稍后再试`;
  }
  if (code === 500 || code === 502 || code === 503 || code === 504) {
    return `WebDAV 服务端暂时不可用(${code}) [${action}]，网络稳定后将自动恢复`;
  }
  return `${action} failed with code ${code}`;
}

/**
 * 网络层瞬时错误码：DNS/连接/收发/超时类，值得退避重试。
 * 其余错误码（证书、明文 http 被拦截、域名被禁止等）属配置或系统策略问题，
 * 重试无意义，应立刻上抛让用户看到明确原因。
 */
export function isTransientNetworkCode(code: number): boolean {
  return code === 2300005 || code === 2300006 || code === 2300007 ||
    code === 2300008 || code === 2300018 || code === 2300028 ||
    code === 2300052 || code === 2300055 || code === 2300056 ||
    code === 2300999;
}

/** netstack 网络层错误码区间（2300000–2300999）。 */
export function isNetworkErrorCode(code: number): boolean {
  return code >= 2300000 && code <= 2300999;
}

/** 网络错误是否不可重试：证书/URL/系统拦截类问题，重试只会掩盖真实原因。 */
export function isNonRetryableNetworkCode(code: number): boolean {
  return isNetworkErrorCode(code) && !isTransientNetworkCode(code);
}

/** 网络层错误码 → 带排查方向的中文原因（含代理/VPN 场景）。 */
export function networkErrorHint(code: number): string {
  if (code === 2300005) {
    return '代理服务器域名解析失败，请检查系统代理/VPN 设置';
  }
  if (code === 2300006) {
    return '无法解析服务器域名，请检查网络与 DNS，以及系统代理/VPN 是否可用';
  }
  if (code === 2300007) {
    return '无法连接服务器，请检查网络、系统代理/VPN，以及服务器地址与端口是否正确';
  }
  if (code === 2300008) {
    return '服务器返回非法数据，可能被代理/网关拦截或端口并非 HTTP 服务，请检查代理设置';
  }
  if (code === 2300018) {
    return '服务器返回数据不完整（连接可能被中断），请检查网络与代理稳定性';
  }
  if (code === 2300028) {
    return '请求超时，请检查网络、系统代理/VPN 是否稳定';
  }
  if (code === 2300052) {
    return '服务器未返回内容，可能被代理/网关拦截';
  }
  if (code === 2300055 || code === 2300056) {
    return '网络收发失败，连接可能被代理/VPN 或防火墙中断';
  }
  if (code === 2300058 || code === 2300060 || code === 2300077) {
    return 'HTTPS 证书校验失败，请在同步设置中导入正确 CA 证书，或确认系统时间与代理证书未被篡改';
  }
  if (code === 2300094) {
    return '身份校验失败，请重新检查 WebDAV 账号与应用密码';
  }
  if (code === 2300997) {
    return '明文 HTTP 请求被系统拦截，请改用 https:// 地址，或关闭会改写请求的代理';
  }
  if (code === 2300998) {
    return '系统禁止访问该域名，请检查网络管控/代理策略';
  }
  return '';
}

/**
 * 将网络层异常翻译为「网络错误：原因(错误码) [阶段]；原始信息」的统一文案。
 * 原始信息保留 netstack 英文描述，便于对照日志与提交 issue 时定位。
 */
export function describeNetworkError(error: Object, action: string): string {
  const err = error as BusinessError;
  const code: number = err.code === undefined ? 0 : err.code;
  const detail: string = err.message === undefined || err.message.length === 0 ? '' : err.message;
  const hint: string = networkErrorHint(code);
  if (hint.length === 0) {
    const fallback: string = detail.length > 0 ? detail : '网络请求失败';
    return `网络错误：${fallback}${code > 0 ? `(错误码 ${code})` : ''} [${action}]`;
  }
  const codeText: string = code > 0 ? `(错误码 ${code})` : '';
  const rawText: string = detail.length > 0 ? `；原始信息：${detail}` : '';
  return `网络错误：${hint}${codeText} [${action}]${rawText}`;
}

/** 从 baseUrl 提取 URL 路径前缀，拼出纯路径形式的 Destination（如 /webdav/obsidian/.trash/x.md）。 */
export function destinationPathOf(baseUrl: string, remotePath: string): string {
  let rest: string = baseUrl;
  const schemeIdx: number = rest.indexOf('://');
  if (schemeIdx >= 0) {
    rest = rest.substring(schemeIdx + 3);
  }
  const slashIdx: number = rest.indexOf('/');
  const basePath: string = slashIdx >= 0 ? rest.substring(slashIdx) : '';
  return `${basePath}/${encodePath(remotePath)}`;
}

export function trimTrailingSlashes(url: string): string {
  let trimmed: string = url;
  while (trimmed.endsWith('/')) {
    trimmed = trimmed.substring(0, trimmed.length - 1);
  }
  return trimmed;
}

export function buildBaseUrl(serverUrl: string, remoteRoot: string): string {
  const base: string = serverUrl.replace(/\s+/g, '');
  if (base.length === 0) {
    throw new Error('服务器地址为空：请填写以 http:// 或 https:// 开头的完整地址');
  }
  const trimmed: string = trimTrailingSlashes(base);
  if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
    throw new Error(`服务器地址无效：请以 http:// 或 https:// 开头，` +
      `如 https://dav.jianguoyun.com/dav（当前填写 "${serverUrl.trim()}"）`);
  }
  // 去掉根目录首尾斜杠（remoteRoot="/" 归一为空，避免拼出 "//" 请求路径）。
  const root: string = trimTrailingSlashes(
    remoteRoot.trim().replace(/^\/+/, ''));
  if (root.length === 0) {
    return trimmed;
  }
  return `${trimmed}/${encodePath(root)}`;
}

/** 按路径段做 URL 编码，支持中文/空格文件名。 */
export function encodePath(path: string): string {
  const segments: string[] = path.split('/');
  const encoded: string[] = [];
  for (const segment of segments) {
    if (segment.length > 0) {
      encoded.push(encodeURIComponent(segment));
    }
  }
  return encoded.join('/');
}

export function parseManifest(payload: string): RemoteEntry[] {
  const entries: RemoteEntry[] = [];
  if (payload.trim().length === 0) {
    return entries;
  }
  let raw: WebDavManifestRaw;
  try {
    raw = JSON.parse(payload) as WebDavManifestRaw;
  } catch (error) {
    LOG.warn('manifest json parse failed, rebuilding from PROPFIND');
    return entries;
  }
  if (raw === undefined || raw === null || raw.files === undefined) {
    return entries;
  }
  for (const item of raw.files) {
    if (item === undefined || item.path === undefined || item.path.length === 0) {
      continue;
    }
    // 统一经由路径安全防火墙校验，拦截隐藏目录（.obsidian/.trash/.git）及非同步文件。
    if (!SyncPathGuard.isSafeSyncPath(item.path)) {
      LOG.warn(`manifest entry skipped (protected or unsupported): ${item.path}`);
      continue;
    }
    const entry: RemoteEntry = new RemoteEntry();
    entry.path = item.path;
    entry.etag = item.hash === undefined ? '' : item.hash;
    entry.mtime = item.mtime === undefined ? 0 : item.mtime;
    entry.size = item.size === undefined ? 0 : item.size;
    entry.isDir = false;
    entries.push(entry);
  }
  return entries;
}

/** 按候选头名列表提取字符串响应头值（大小写不敏感匹配）。 */
export function headerValueOf(header: Object, keys: string[]): string {
  const headerMap: Record<string, string> = header as Record<string, string>;
  if (headerMap === undefined || headerMap === null) {
    return '';
  }
  for (const key of keys) {
    const value: string | undefined = headerMap[key];
    if (value !== undefined && typeof value === 'string') {
      return value;
    }
  }
  return '';
}

/** 提取响应头中的 ETag（大小写不敏感）。 */
export function etagOf(header: Object): string {
  return headerValueOf(header, ['etag', 'Etag', 'ETag']);
}

/** 提取并解析 HTTP Last-Modified 响应头（毫秒）；缺失或无效返回 0。 */
export function extractLastModifiedMs(header: Object): number {
  const raw: string = headerValueOf(header, ['last-modified', 'Last-Modified', 'LAST-MODIFIED']).trim();
  if (raw.length === 0) {
    return 0;
  }
  const parsed: number = Date.parse(raw);
  return Number.isNaN(parsed) || parsed <= 0 ? 0 : parsed;
}

/** 合并 PROPFIND 真实条目与清单元数据（保留 serverTag 源自 PROPFIND，同时携带 manifestMtime 供 sha256 校验还原）。 */
export function mergeManifestEntry(real: RemoteEntry, manifest?: RemoteEntry): RemoteEntry {
  const entry: RemoteEntry = new RemoteEntry();
  entry.path = real.path;
  entry.etag = manifest !== undefined ? manifest.etag : '';
  entry.size = real.size;
  entry.manifestMtime = manifest !== undefined && Number.isFinite(manifest.mtime) ? manifest.mtime : 0;
  const manifestMs: number = entry.manifestMtime > 100000000000 ? Math.floor(entry.manifestMtime)
    : (entry.manifestMtime > 1000000000 ? Math.floor(entry.manifestMtime * 1000) : 0);
  entry.mtime = Number.isFinite(real.mtime) && real.mtime > 0 ? Math.floor(real.mtime) : manifestMs;
  entry.serverTag = real.serverTag;
  entry.isDir = false;
  return entry;
}
