import { describe, it, expect } from '@ohos/hypium';
import { RemoteEntry } from '@ohos/domain';
import { PropfindItem, assertMultistatusPayload, buildBaseUrl, contentLengthOf,
  decodePathSafe, describeCode, describeNetworkError, destinationPathOf, dirnameOf,
  encodePath, etagOf, extractLastModifiedMs, headerValueOf, hrefToRelative, isNonRetryableNetworkCode,
  isSafeRelativePath, isTransientHttpCode, isTransientNetworkCode, lastNameOf, mergeManifestEntry,
  networkErrorHint, parseManifest, parseMultistatus, urlPathOf } from '@ohos/sync';

/** 模拟 netstack BusinessError 的最小结构（仅 code/message 参与文案生成）。 */
class FakeNetworkError {
  code: number;
  message: string;

  constructor(code: number, message: string) {
    this.code = code;
    this.message = message;
  }
}

export default function webDavProtocolTest() {
  describe('WebDavProtocolTest', () => {
    it('parses multistatus with uppercase D: namespace prefix', 0, () => {
      const xml: string = '<D:multistatus xmlns:D="DAV:">' +
        '<D:response><D:href>/dav/notes/a.md</D:href>' +
        '<D:propstat><D:prop><D:resourcetype/><D:getcontentlength>12</D:getcontentlength>' +
        '<D:getlastmodified>Mon, 30 Nov 2026 10:00:00 GMT</D:getlastmodified>' +
        '<D:getetag>"etag-a"</D:getetag></D:prop></D:propstat></D:response>' +
        '</D:multistatus>';
      const items: PropfindItem[] = parseMultistatus(xml);
      expect(items.length).assertEqual(1);
      expect(items[0].href).assertEqual('/dav/notes/a.md');
      expect(items[0].isDir).assertFalse();
      expect(items[0].size).assertEqual(12);
      expect(items[0].mtime).assertEqual('Mon, 30 Nov 2026 10:00:00 GMT');
      expect(items[0].etag).assertEqual('"etag-a"');
    });

    it('parses multistatus with lowercase d: prefix and collection flag', 0, () => {
      const xml: string = '<d:multistatus xmlns:d="DAV:">' +
        '<d:response><d:href>/dav/notes/sub/</d:href>' +
        '<d:propstat><d:prop><d:resourcetype><d:collection/></d:resourcetype>' +
        '</d:prop></d:propstat></d:response></d:multistatus>';
      const items: PropfindItem[] = parseMultistatus(xml);
      expect(items.length).assertEqual(1);
      expect(items[0].href).assertEqual('/dav/notes/sub/');
      expect(items[0].isDir).assertTrue();
    });

    it('parses multistatus without namespace prefix', 0, () => {
      const xml: string = '<multistatus xmlns="DAV:">' +
        '<response><href>/dav/notes/b.md</href>' +
        '<propstat><prop><getcontentlength>34</getcontentlength>' +
        '<getetag>"etag-b"</getetag></prop></propstat></response></multistatus>';
      const items: PropfindItem[] = parseMultistatus(xml);
      expect(items.length).assertEqual(1);
      expect(items[0].href).assertEqual('/dav/notes/b.md');
      expect(items[0].size).assertEqual(34);
      expect(items[0].etag).assertEqual('"etag-b"');
    });

    it('unescapes xml entities in href', 0, () => {
      const xml: string = '<multistatus><response><href>/dav/notes/a&amp;b.md</href>' +
        '</response></multistatus>';
      const items: PropfindItem[] = parseMultistatus(xml);
      expect(items.length).assertEqual(1);
      expect(items[0].href).assertEqual('/dav/notes/a&b.md');
    });

    it('filters empty getetag from 404 propstat', 0, () => {
      const xml: string = '<D:multistatus><D:response>' +
        '<D:href>/dav/notes/missing.md</D:href>' +
        '<D:propstat><D:prop><D:getetag>""</D:getetag></D:prop>' +
        '<D:status>HTTP/1.1 404 Not Found</D:status></D:propstat>' +
        '</D:response></D:multistatus>';
      const items: PropfindItem[] = parseMultistatus(xml);
      expect(items.length).assertEqual(1);
      expect(items[0].etag).assertEqual('');
    });

    it('rejects html error page via assertMultistatusPayload', 0, () => {
      let threw: boolean = false;
      try {
        assertMultistatusPayload('<html><body>502 Bad Gateway</body></html>');
      } catch (error) {
        threw = true;
      }
      expect(threw).assertTrue();
    });

    it('accepts real multistatus payload', 0, () => {
      let threw: boolean = false;
      try {
        assertMultistatusPayload('<D:multistatus xmlns:D="DAV:"></D:multistatus>');
      } catch (error) {
        threw = true;
      }
      expect(threw).assertFalse();
    });

    it('maps absolute url href to relative path', 0, () => {
      const rel: string | null = hrefToRelative('https://dav.example.com/dav/notes/sub/a.md',
        'https://dav.example.com/dav/notes', 'notes');
      expect(rel).assertEqual('sub/a.md');
    });

    it('maps path href under decoded base path', 0, () => {
      const rel: string | null = hrefToRelative('/dav/notes/sub/a.md',
        'https://dav.example.com/dav/notes', 'notes');
      expect(rel).assertEqual('sub/a.md');
    });

    it('decodes chinese and space in href', 0, () => {
      const rel: string | null = hrefToRelative('/dav/notes/%E4%B8%AD%E6%96%87%20note.md',
        'https://dav.example.com/dav/notes', 'notes');
      expect(rel).assertEqual('中文 note.md');
    });

    it('strips trailing slash of collection href', 0, () => {
      const rel: string | null = hrefToRelative('/dav/notes/sub/',
        'https://dav.example.com/dav/notes', 'notes');
      expect(rel).assertEqual('sub');
    });

    it('blocks dotdot traversal href', 0, () => {
      const rel: string | null = hrefToRelative('/dav/notes/../secret.md',
        'https://dav.example.com/dav/notes', 'notes');
      expect(rel === null).assertTrue();
    });

    it('blocks backslash href', 0, () => {
      const rel: string | null = hrefToRelative('/dav/notes/a\\b.md',
        'https://dav.example.com/dav/notes', 'notes');
      expect(rel === null).assertTrue();
    });

    it('maps relative href via root segment matching', 0, () => {
      const rel: string | null = hrefToRelative('notes/sub/a.md',
        'https://dav.example.com/dav/notes', 'notes');
      expect(rel).assertEqual('sub/a.md');
    });

    it('rejects sibling directory whose name contains remoteRoot as substring', 0, () => {
      const rel: string | null = hrefToRelative('notes2026/a.md',
        'https://dav.example.com/dav/notes', 'notes');
      expect(rel === null).assertTrue();
    });

    it('builds base url with remote root normalization', 0, () => {
      expect(buildBaseUrl('https://dav.example.com/dav/', 'notes'))
        .assertEqual('https://dav.example.com/dav/notes');
      expect(buildBaseUrl('https://dav.example.com/dav', '/notes/'))
        .assertEqual('https://dav.example.com/dav/notes');
      expect(buildBaseUrl('https://dav.example.com/dav', '/'))
        .assertEqual('https://dav.example.com/dav');
      expect(buildBaseUrl(' https://dav.example.com/dav ', 'notes'))
        .assertEqual('https://dav.example.com/dav/notes');
      expect(buildBaseUrl('https://dav.example.com/dav', '笔记'))
        .assertEqual('https://dav.example.com/dav/%E7%AC%94%E8%AE%B0');
    });

    it('rejects empty or non-http server url', 0, () => {
      let threwEmpty: boolean = false;
      try {
        buildBaseUrl('', 'notes');
      } catch (error) {
        threwEmpty = true;
      }
      expect(threwEmpty).assertTrue();
      let threwScheme: boolean = false;
      try {
        buildBaseUrl('ftp://dav.example.com', 'notes');
      } catch (error) {
        threwScheme = true;
      }
      expect(threwScheme).assertTrue();
    });

    it('encodes path segments preserving separators', 0, () => {
      expect(encodePath('a b/中文.md')).assertEqual('a%20b/%E4%B8%AD%E6%96%87.md');
      expect(encodePath('/x//y/')).assertEqual('x/y');
    });

    it('matches header names case-insensitively via candidates', 0, () => {
      const header: Record<string, string> = { 'ETag': '"v1"' };
      expect(etagOf(header)).assertEqual('"v1"');
      expect(headerValueOf(header, ['etag', 'Etag', 'ETag'])).assertEqual('"v1"');
    });

    it('returns empty string for missing header', 0, () => {
      const header: Record<string, string> = { 'Content-Type': 'text/plain' };
      expect(etagOf(header)).assertEqual('');
      expect(headerValueOf(header, ['retry-after', 'Retry-After'])).assertEqual('');
    });

    it('extracts content length with fallbacks for abnormal values', 0, () => {
      const ok: Record<string, string> = { 'Content-Length': '2048' };
      expect(contentLengthOf(ok)).assertEqual(2048);
      const lower: Record<string, string> = { 'content-length': '64' };
      expect(contentLengthOf(lower)).assertEqual(64);
      const bad: Record<string, string> = { 'Content-Length': 'abc' };
      expect(contentLengthOf(bad)).assertEqual(0);
      const negative: Record<string, string> = { 'Content-Length': '-5' };
      expect(contentLengthOf(negative)).assertEqual(0);
      const unrelated: Record<string, string> = { 'Content-Type': 'text/xml' };
      expect(contentLengthOf(unrelated)).assertEqual(0);
    });

    it('classifies transient http codes', 0, () => {
      expect(isTransientHttpCode(401)).assertTrue();
      expect(isTransientHttpCode(423)).assertTrue();
      expect(isTransientHttpCode(429)).assertTrue();
      expect(isTransientHttpCode(500)).assertTrue();
      expect(isTransientHttpCode(501)).assertFalse();
      expect(isTransientHttpCode(400)).assertFalse();
      expect(isTransientHttpCode(404)).assertFalse();
    });

    it('validates relative path safety', 0, () => {
      expect(isSafeRelativePath('a/b.md')).assertTrue();
      expect(isSafeRelativePath('')).assertFalse();
      expect(isSafeRelativePath('/a.md')).assertFalse();
      expect(isSafeRelativePath('a/../b.md')).assertFalse();
      expect(isSafeRelativePath('a//b.md')).assertFalse();
      expect(isSafeRelativePath('a\\b.md')).assertFalse();
    });

    it('splits dir and file name of relative path', 0, () => {
      expect(dirnameOf('a/b/c.md')).assertEqual('a/b');
      expect(dirnameOf('a.md')).assertEqual('');
      expect(lastNameOf('a/b/c.md')).assertEqual('c.md');
      expect(lastNameOf('c.md')).assertEqual('c.md');
    });

    it('extracts url path and decodes safely', 0, () => {
      expect(urlPathOf('https://dav.example.com/dav/notes')).assertEqual('/dav/notes');
      expect(urlPathOf('https://dav.example.com')).assertEqual('');
      expect(decodePathSafe('%E4%B8%AD.md')).assertEqual('中.md');
      expect(decodePathSafe('%E4%B8')).assertEqual('%E4%B8');
    });

    it('parses manifest entries', 0, () => {
      const entries: RemoteEntry[] = parseManifest(
        '{"version":"1","files":[{"path":"a.md","hash":"h1","mtime":10,"size":20},' +
        '{"path":"sub/b.md","hash":"h2","mtime":11,"size":21}]}');
      expect(entries.length).assertEqual(2);
      expect(entries[0].path).assertEqual('a.md');
      expect(entries[0].etag).assertEqual('h1');
      expect(entries[0].size).assertEqual(20);
      expect(entries[1].path).assertEqual('sub/b.md');
    });

    it('filters protected paths from manifest', 0, () => {
      const entries: RemoteEntry[] = parseManifest(
        '{"version":"1","files":[{"path":".obsidian/config","hash":"h"},' +
        '{"path":"a.md","hash":"h1"}]}');
      expect(entries.length).assertEqual(1);
      expect(entries[0].path).assertEqual('a.md');
    });

    it('returns empty for invalid manifest json', 0, () => {
      expect(parseManifest('not-json{').length).assertEqual(0);
      expect(parseManifest('').length).assertEqual(0);
    });

    it('describes status codes with action context', 0, () => {
      expect(describeCode(404, 'webdav list').includes('webdav list')).assertTrue();
      expect(describeCode(405, 'webdav propfind').includes('webdav propfind')).assertTrue();
      expect(describeCode(999, 'webdav readRemote'))
        .assertEqual('webdav readRemote failed with code 999');
      // 修复后所有已知码文案统一携带 [action] 标签，便于日志排障定位方法/阶段。
      expect(describeCode(400, 'webdav PUT push').includes('[webdav PUT push]')).assertTrue();
      expect(describeCode(401, 'webdav PROPFIND').includes('[webdav PROPFIND]')).assertTrue();
      expect(describeCode(403, 'webdav MOVE').includes('[webdav MOVE]')).assertTrue();
      expect(describeCode(404, 'webdav GET list').includes('[webdav GET list]')).assertTrue();
      expect(describeCode(405, 'webdav MKCOL mkdir').includes('[webdav MKCOL mkdir]')).assertTrue();
      expect(describeCode(423, 'webdav PUT push').includes('[webdav PUT push]')).assertTrue();
      expect(describeCode(429, 'webdav GET pull').includes('[webdav GET pull]')).assertTrue();
      expect(describeCode(502, 'webdav PUT manifest').includes('[webdav PUT manifest]')).assertTrue();
    });

    it('describes connection failure with proxy hint, code and raw message', 0, () => {
      const text: string = describeNetworkError(
        new FakeNetworkError(2300007, 'Failed to connect to the server.'),
        'GET /dav/onionnote/.onionnote/manifest.json');
      expect(text.startsWith('网络错误：')).assertTrue();
      expect(text.includes('代理/VPN')).assertTrue();
      expect(text.includes('2300007')).assertTrue();
      expect(text.includes('[GET /dav/onionnote/.onionnote/manifest.json]')).assertTrue();
      expect(text.includes('Failed to connect to the server.')).assertTrue();
    });

    it('describes tls and plain-http interception with actionable hints', 0, () => {
      expect(networkErrorHint(2300060).includes('证书')).assertTrue();
      expect(networkErrorHint(2300997).includes('https://')).assertTrue();
      const tlsText: string = describeNetworkError(
        new FakeNetworkError(2300060, 'SSL peer certificate or SSH remote key was not OK'),
        'PROPFIND /dav');
      expect(tlsText.includes('2300060')).assertTrue();
    });

    it('falls back to raw message for unknown network code', 0, () => {
      const text: string = describeNetworkError(
        new FakeNetworkError(2300404, 'some internal failure'), 'PUT /dav/a.md');
      expect(text.includes('some internal failure')).assertTrue();
      expect(text.includes('2300404')).assertTrue();
      expect(text.includes('[PUT /dav/a.md]')).assertTrue();
    });

    it('classifies transient network codes for retry decisions', 0, () => {
      expect(isTransientNetworkCode(2300007)).assertTrue();
      expect(isTransientNetworkCode(2300028)).assertTrue();
      expect(isTransientNetworkCode(2300997)).assertFalse();
      expect(isTransientNetworkCode(2300060)).assertFalse();
      expect(isNonRetryableNetworkCode(2300997)).assertTrue();
      expect(isNonRetryableNetworkCode(2300007)).assertFalse();
    });

    it('builds path-only move destination from base url', 0, () => {
      expect(destinationPathOf('https://dav.example.com/webdav/obsidian', '.trash/a.md'))
        .assertEqual('/webdav/obsidian/.trash/a.md');
      expect(destinationPathOf('https://dav.example.com', 'notes/a.md'))
        .assertEqual('/notes/a.md');
    });

    it('extracts Last-Modified header and merges manifest mtime safely', 0, () => {
      const h1: Record<string, string> = { 'Last-Modified': 'Sat, 10 May 2025 10:30:00 GMT' };
      expect(extractLastModifiedMs(h1)).assertEqual(Date.parse('Sat, 10 May 2025 10:30:00 GMT'));
      const h2: Record<string, string> = { 'last-modified': 'invalid-date' };
      expect(extractLastModifiedMs(h2)).assertEqual(0);
      const hEmpty: Record<string, string> = {};
      expect(extractLastModifiedMs(hEmpty)).assertEqual(0);

      // PROPFIND 缺失 mtime 时回退 manifestMtime（秒级自动转毫秒）
      const realNoMtime: RemoteEntry = new RemoteEntry();
      realNoMtime.path = 'a.md';
      realNoMtime.size = 100;
      realNoMtime.mtime = 0;
      realNoMtime.serverTag = '"tag-1"';
      const man: RemoteEntry = new RemoteEntry();
      man.path = 'a.md';
      man.etag = 'sha-abc';
      man.mtime = 1710493200;
      const merged1: RemoteEntry = mergeManifestEntry(realNoMtime, man);
      expect(merged1.etag).assertEqual('sha-abc');
      expect(merged1.serverTag).assertEqual('"tag-1"');
      expect(merged1.manifestMtime).assertEqual(1710493200);
      expect(merged1.mtime).assertEqual(1710493200000);

      // PROPFIND 有 mtime 时保留 PROPFIND 值并透传 manifestMtime 供 sha256 校验
      const realWithMtime: RemoteEntry = new RemoteEntry();
      realWithMtime.path = 'a.md';
      realWithMtime.size = 100;
      realWithMtime.mtime = 1798223000000;
      realWithMtime.serverTag = '"tag-2"';
      const merged2: RemoteEntry = mergeManifestEntry(realWithMtime, man);
      expect(merged2.mtime).assertEqual(1798223000000);
      expect(merged2.manifestMtime).assertEqual(1710493200);
      expect(merged2.serverTag).assertEqual('"tag-2"');

      // 极端时间戳（NaN / 负值 / 浮点）安全归零或取整
      const realBad: RemoteEntry = new RemoteEntry();
      realBad.path = 'bad.md';
      realBad.mtime = -500;
      const manBad: RemoteEntry = new RemoteEntry();
      manBad.path = 'bad.md';
      manBad.mtime = NaN;
      const mergedBad: RemoteEntry = mergeManifestEntry(realBad, manBad);
      expect(mergedBad.mtime).assertEqual(0);
      expect(mergedBad.manifestMtime).assertEqual(0);
    });
  });
}
