import { describe, it, expect } from '@ohos/hypium';
import { BookmarkCodec, BookmarkDocument, BookmarkMergeResult, SearchTerm } from '@ohos/domain';
import { FuzzyMatcher } from '../main/ets/manager/FuzzyMatcher';
import { Tokenizer } from '../main/ets/indexer/Tokenizer';
import { LinkRewriter } from '../main/ets/manager/LinkRewriter';
import { AttachmentResolver } from '../main/ets/manager/AttachmentResolver';
import { TemplateEngine, TemplateRenderResult } from '../main/ets/manager/TemplateEngine';
import { TemplateSettings, TemplateStorage } from '../main/ets/manager/TemplateStorage';
import { VaultPath } from '../main/ets/manager/VaultPath';
import { RepoFsFactory, RepoUri, UriRepoFs, SandboxRepoFs, RepoLocationType } from '../main/ets/manager/RepoFs';
import { SearchDao } from '../main/ets/db/SearchDao';

export default function vaultUtilTest() {
  describe('VaultUtilTest', () => {
    it('tokenizesMixedText', 0, () => {
      const tokens: string[] = Tokenizer.tokenize('中文abc123');
      expect(tokens.length).assertEqual(3);
      expect(tokens[0]).assertEqual('中文');
      expect(tokens[1]).assertEqual('文');
      expect(tokens[2]).assertEqual('abc123');
    });

    it('buildsMatchExpression', 0, () => {
      expect(Tokenizer.buildMatchExpression('note')).assertEqual('note*');
      expect(Tokenizer.buildMatchExpression('my note')).assertEqual('my note*');
      expect(Tokenizer.buildMatchExpression('   ')).assertEqual('');
    });

    it('buildsTerms', 0, () => {
      expect(Tokenizer.buildTerms('Hello World')).assertEqual('hello world');
    });

    it('buildsCompoundQueryFtsExpressionsWithoutIsolatedTrailingCjk', 0, () => {
      // 中文双字词不产出孤立尾字（防止「欢迎 同步」生成孤立「迎」导致零命中）
      const tokensA: string[] = Tokenizer.tokenizeQueryTerm('欢迎');
      expect(tokensA.length).assertEqual(1);
      expect(tokensA[0]).assertEqual('"欢迎"');

      // 三字中文词产出连续二元组
      const tokens3: string[] = Tokenizer.tokenizeQueryTerm('笔记本');
      expect(tokens3.length).assertEqual(2);
      expect(tokens3[0]).assertEqual('"笔记"');
      expect(tokens3[1]).assertEqual('"记本"');

      // 单字中文词前缀通配
      const tokens1: string[] = Tokenizer.tokenizeQueryTerm('书');
      expect(tokens1.length).assertEqual(1);
      expect(tokens1[0]).assertEqual('"书"*');

      // FTS5 保留字安全转义
      const kwTokens: string[] = Tokenizer.tokenizeQueryTerm('NOT');
      expect(kwTokens[0]).assertEqual('"not"*');

      // 组间 AND + 组内 OR
      const expr: string = Tokenizer.buildQueryFtsExpression([
        [new SearchTerm('欢迎')],
        [new SearchTerm('同步'), new SearchTerm('webdav')]
      ]);
      expect(expr).assertEqual('"欢迎" AND ("同步" OR "webdav"*)');

      // 纯标点组跳过 FTS 过滤（交由 SQL 精准校验）
      const punctExpr: string = Tokenizer.buildQueryFtsExpression([
        [new SearchTerm('欢迎')],
        [new SearchTerm('???')]
      ]);
      expect(punctExpr).assertEqual('"欢迎"');
    });

    it('matchesSubstring', 0, () => {
      expect(FuzzyMatcher.score('note', 'My Note') > 0).assertTrue();
      expect(FuzzyMatcher.score('note', 'Notes') > 0).assertTrue();
    });

    it('rejectsNonMatch', 0, () => {
      expect(FuzzyMatcher.score('xyz', 'abc')).assertEqual(-1);
    });

    it('prefersPrefix', 0, () => {
      const prefix: number = FuzzyMatcher.score('note', 'Note.md');
      const middle: number = FuzzyMatcher.score('note', 'My Note.md');
      expect(prefix > middle).assertTrue();
    });

    it('rewritesPlainWikiLink', 0, () => {
      expect(LinkRewriter.rewriteWikiLinks('见 [[旧名]] 结束', '旧名', '新名'))
        .assertEqual('见 [[新名]] 结束');
    });

    it('rewritesWikiLinkWithAlias', 0, () => {
      expect(LinkRewriter.rewriteWikiLinks('[[旧名|显示名]]', '旧名', '新名'))
        .assertEqual('[[新名|显示名]]');
    });

    it('rewritesWikiLinkWithAnchor', 0, () => {
      expect(LinkRewriter.rewriteWikiLinks('[[旧名#小节]]', '旧名', '新名'))
        .assertEqual('[[新名#小节]]');
    });

    it('keepsUnrelatedLinks', 0, () => {
      expect(LinkRewriter.rewriteWikiLinks('[[旧名后缀]] 与 [[别的]]', '旧名', '新名'))
        .assertEqual('[[旧名后缀]] 与 [[别的]]');
    });

    it('keepsTextWithoutLinks', 0, () => {
      expect(LinkRewriter.rewriteWikiLinks('普通正文 旧名', '旧名', '新名'))
        .assertEqual('普通正文 旧名');
    });

    it('rewritesCaseInsensitively', 0, () => {
      expect(LinkRewriter.rewriteWikiLinks('[[oldname]]', 'OldName', '新名'))
        .assertEqual('[[新名]]');
    });

    it('escapesRegexMetaCharacters', 0, () => {
      expect(LinkRewriter.rewriteWikiLinks('[[a.b*c]]', 'a.b*c', 'ok'))
        .assertEqual('[[ok]]');
    });

    it('resolvesAttachmentByRelativePath', 0, () => {
      const files: string[] = ['attachments/a.png', 'b.md'];
      expect(AttachmentResolver.resolve('attachments/a.png', 'b.md', files))
        .assertEqual('attachments/a.png');
    });

    it('resolvesAttachmentByBaseName', 0, () => {
      const files: string[] = ['attachments/a.png', 'b.md'];
      expect(AttachmentResolver.resolve('a.png', 'b.md', files))
        .assertEqual('attachments/a.png');
    });

    it('resolvesAttachmentRelativeToNoteDirectory', 0, () => {
      const files: string[] = ['sub/a.png', 'b.md'];
      expect(AttachmentResolver.resolve('a.png', 'sub/b.md', files))
        .assertEqual('sub/a.png');
    });

    it('returnsEmptyForMissingAttachment', 0, () => {
      const files: string[] = ['b.md'];
      expect(AttachmentResolver.resolve('missing.png', 'b.md', files)).assertEqual('');
    });

    it('removesCursorTokenCompletely', 0, () => {
      const result: TemplateRenderResult = TemplateEngine.render('标题：{{title}}\n正文\n{{cursor}}', '读书',
        new Date(2026, 10, 11));
      expect(result.content.includes('{{cursor}}')).assertFalse();
      // 占位符整体被移除，不得残留右花括号。
      expect(result.content.includes('}')).assertFalse();
      expect(result.cursorOffset).assertEqual(result.content.length);
    });

    it('keepsCursorOffsetInMiddle', 0, () => {
      const result: TemplateRenderResult = TemplateEngine.render('前{{cursor}}后', 'x', new Date(2026, 10, 11));
      expect(result.content).assertEqual('前后');
      expect(result.cursorOffset).assertEqual(1);
    });

    it('rendersTemplatePlaceholders', 0, () => {
      const result: TemplateRenderResult = TemplateEngine.render('{{title}} {{date}} {{time}}',
        '笔记', new Date(2026, 10, 11, 9, 30));
      expect(result.content).assertEqual('笔记 2026-11-11 09:30');
    });

    it('computesIsoWeekKey', 0, () => {
      expect(TemplateEngine.weekKey(new Date(2026, 10, 11))).assertEqual('2026-W46');
    });

    it('usesIsoWeekYearForCrossYearWeek', 0, () => {
      // 2024-12-30 属于 ISO 2025-W01。
      expect(TemplateEngine.weekKey(new Date(2024, 11, 30))).assertEqual('2025-W01');
    });

    it('buildsNestedMonthlyDailyNotePath', 0, () => {
      expect(VaultPath.dailyNotePath('2026-11-15')).assertEqual('日记/2026-11/2026-11-15.md');
      expect(VaultPath.dailyNotePath('2016-12-03.md')).assertEqual('日记/2016-12/2016-12-03.md');
      const candidates: string[] = VaultPath.dailyNoteCandidates('2026-11-15');
      expect(candidates.length).assertEqual(3);
      expect(candidates[0]).assertEqual('日记/2026-11/2026-11-15.md');
      expect(candidates[1]).assertEqual('日记/2026-11-15.md');
      expect(candidates[2]).assertEqual('2026-11-15.md');
    });

    it('preservesLeadingSlashForAbsoluteDirname', 0, () => {
      expect(VaultPath.dirname('/data/storage/el2/vault/日记/2026-11/2026-11-15.md'))
        .assertEqual('/data/storage/el2/vault/日记/2026-11');
      expect(VaultPath.dirname('日记/2026-11/2026-11-15.md')).assertEqual('日记/2026-11');
      expect(VaultPath.dirname('top.md')).assertEqual('');
    });

    it('normalizesAndValidatesBookmarkPaths', 0, () => {
      expect(BookmarkCodec.normalizePath('./日记\\2026.md')).assertEqual('日记/2026.md');
      expect(BookmarkCodec.normalizePath('/a/b.md/')).assertEqual('a/b.md');
      expect(BookmarkCodec.normalizePath('../secret.md')).assertEqual('');
      expect(BookmarkCodec.normalizePath('a/../b.md')).assertEqual('');
      expect(BookmarkCodec.normalizePath('   ')).assertEqual('');
    });

    it('parsesAndSerializesBookmarkDocumentRoundTrip', 0, () => {
      const legacy: BookmarkDocument = BookmarkCodec.parse('["a.md", "sub/b.md", "a.md"]');
      const legacyPaths: string[] = BookmarkCodec.activePaths(legacy);
      expect(legacyPaths.length).assertEqual(2);
      expect(legacyPaths[0]).assertEqual('a.md');
      expect(legacyPaths[1]).assertEqual('sub/b.md');

      const serialized: string = BookmarkCodec.serialize(legacy);
      const reparsed: BookmarkDocument = BookmarkCodec.parse(serialized);
      expect(BookmarkCodec.activePaths(reparsed).length).assertEqual(2);
      expect(BookmarkCodec.activePaths(reparsed)[0]).assertEqual('a.md');
      expect(BookmarkCodec.parse('not-json').items.length).assertEqual(0);
    });

    it('parsesObsidianBookmarksRecursively', 0, () => {
      const raw: string = '{"items":[' +
        '{"type":"file","path":"欢迎.md"},' +
        '{"type":"search","query":"tag:#work"},' +
        '{"type":"group","items":[' +
        '{"type":"file","path":"项目/计划.md"},' +
        '{"type":"folder","path":"项目"}' +
        ']}]}';
      const doc: BookmarkDocument = BookmarkCodec.parseObsidian(raw);
      const paths: string[] = BookmarkCodec.activePaths(doc);
      expect(paths.length).assertEqual(2);
      expect(paths[0]).assertEqual('欢迎.md');
      expect(paths[1]).assertEqual('项目/计划.md');
    });

    it('togglesRenamesAndDeletesBookmarksWithMonotonicTimestamps', 0, () => {
      const doc: BookmarkDocument = new BookmarkDocument();
      expect(BookmarkCodec.applyToggle(doc, 'a.md', 1000)).assertTrue();
      expect(BookmarkCodec.applyToggle(doc, 'a.md', 1000)).assertFalse();
      expect(doc.items[0].updatedAt).assertEqual(1001);
      expect(BookmarkCodec.applyToggle(doc, 'a.md', 1000)).assertTrue();
      expect(doc.items[0].updatedAt).assertEqual(1002);

      expect(BookmarkCodec.applyRename(doc, 'a.md', 'dir/a2.md', 2000)).assertTrue();
      const afterRename: string[] = BookmarkCodec.activePaths(doc);
      expect(afterRename.length).assertEqual(1);
      expect(afterRename[0]).assertEqual('dir/a2.md');

      expect(BookmarkCodec.applyDelete(doc, (p: string): boolean => p.startsWith('dir/'), 3000)).assertTrue();
      expect(BookmarkCodec.activePaths(doc).length).assertEqual(0);
    });

    it('mergesBookmarksAcrossDevicesWithoutLossOrResurrection', 0, () => {
      const devA: BookmarkDocument = new BookmarkDocument();
      BookmarkCodec.applyToggle(devA, 'shared.md', 1000);
      BookmarkCodec.applyToggle(devA, 'only-a.md', 1500);

      const devB: BookmarkDocument = BookmarkCodec.clone(devA);
      // 设备 B 取消收藏 shared.md，同时新收藏 only-b.md
      BookmarkCodec.applyToggle(devB, 'shared.md', 2000);
      BookmarkCodec.applyToggle(devB, 'only-b.md', 2100);
      // 设备 A 离线新收藏 another-a.md
      BookmarkCodec.applyToggle(devA, 'another-a.md', 2200);

      const merged: BookmarkMergeResult = BookmarkCodec.merge(devA, devB, 2500);
      expect(merged.localChanged).assertTrue();
      expect(merged.remoteChanged).assertTrue();
      const active: string[] = BookmarkCodec.activePaths(merged.merged);
      expect(active.length).assertEqual(3);
      expect(active.includes('only-a.md')).assertTrue();
      expect(active.includes('only-b.md')).assertTrue();
      expect(active.includes('another-a.md')).assertTrue();
      // shared.md 墓碑时间戳更高，不得复活
      expect(active.includes('shared.md')).assertFalse();

      // 幂等合并：两端一致后不再触发写盘或推送
      const second: BookmarkMergeResult = BookmarkCodec.merge(merged.merged, merged.merged, 2600);
      expect(second.localChanged).assertFalse();
      expect(second.remoteChanged).assertFalse();
    });

    it('prefersBookmarkedOnSameMillisecondTie', 0, () => {
      const starred: BookmarkDocument = new BookmarkDocument();
      BookmarkCodec.applyToggle(starred, 'tie.md', 5000);

      const unstarred: BookmarkDocument = new BookmarkDocument();
      BookmarkCodec.applyToggle(unstarred, 'tie.md', 4999);
      BookmarkCodec.applyToggle(unstarred, 'tie.md', 5000);

      const res1: BookmarkMergeResult = BookmarkCodec.merge(starred, unstarred, 6000);
      const res2: BookmarkMergeResult = BookmarkCodec.merge(unstarred, starred, 6000);
      expect(BookmarkCodec.activePaths(res1.merged).includes('tie.md')).assertTrue();
      expect(BookmarkCodec.activePaths(res2.merged).includes('tie.md')).assertTrue();
    });

    it('recognizesBothMdAndMarkdownExtensions', 0, () => {
      expect(VaultPath.isMarkdown('note.md')).assertTrue();
      expect(VaultPath.isMarkdown('NOTE.MARKDOWN')).assertTrue();
      expect(VaultPath.isMarkdown('image.png')).assertFalse();
    });

    it('detectsHiddenDotPathsAcrossSegments', 0, () => {
      expect(VaultPath.isHiddenPath('.history/日记__2026-12__2026-12-25.md')).assertTrue();
      expect(VaultPath.isHiddenPath('.trash/old.md')).assertTrue();
      expect(VaultPath.isHiddenPath('.obsidian/workspace.json')).assertTrue();
      expect(VaultPath.isHiddenPath('.onionnote/settings.json')).assertTrue();
      expect(VaultPath.isHiddenPath('日记/.sub/hidden.md')).assertTrue();
      expect(VaultPath.isHiddenPath('.DS_Store')).assertTrue();
      expect(VaultPath.isHiddenPath('./普通笔记.md')).assertFalse();
      expect(VaultPath.isHiddenPath('日记/2026-12/2026-12-25.md')).assertFalse();
      expect(VaultPath.isHiddenPath('foo.bar.md')).assertFalse();
      expect(VaultPath.isHiddenPath('')).assertFalse();
    });

    it('rendersCustomDateAndTimeFormatsSafely', 0, () => {
      // 2026-12-07 09:05:08 Monday
      const now: Date = new Date(2026, 11, 7, 9, 5, 8);
      const result: TemplateRenderResult = TemplateEngine.render(
        '{{date}} | {{time}} | {{date:YYYY年M月D日 dddd}} | {{time:HH:mm:ss}} | {{date:YY/MM/DD ddd}} | Monday',
        '周会', now, 'YYYY/MM/DD', 'HH:mm:ss');
      expect(result.content).assertEqual(
        '2026/12/07 | 09:05:08 | 2026年12月7日 星期一 | 09:05:08 | 26/12/07 周一 | Monday');
    });

    it('removesDuplicateCursorTokensAndTracksFirstOffset', 0, () => {
      const result: TemplateRenderResult = TemplateEngine.render(
        'A{{cursor}}B{{cursor}}C', 'test', new Date(2026, 11, 7));
      expect(result.content).assertEqual('ABC');
      expect(result.cursorOffset).assertEqual(1);
    });

    it('sanitizesAndParsesTemplateSettings', 0, () => {
      expect(TemplateStorage.sanitizeFolder(' /模板/会议/ ')).assertEqual('模板/会议');
      expect(TemplateStorage.sanitizeFolder('../secret')).assertEqual('Templates');
      expect(TemplateStorage.sanitizeFolder('.obsidian/templates')).assertEqual('Templates');
      expect(TemplateStorage.sanitizeFolder('.trash')).assertEqual('Templates');
      expect(TemplateStorage.sanitizeFolder('Templates/.hidden')).assertEqual('Templates');
      expect(TemplateStorage.sanitizeFolder('conflicts')).assertEqual('Templates');

      const parsed: TemplateSettings | null = TemplateStorage.parse(
        '{"folder":"00-模板/日常","dateFormat":"YYYY年M月D日","timeFormat":"HH:mm:ss"}');
      expect(parsed !== null).assertTrue();
      if (parsed !== null) {
        expect(parsed.folder).assertEqual('00-模板/日常');
        expect(parsed.dateFormat).assertEqual('YYYY年M月D日');
        expect(parsed.timeFormat).assertEqual('HH:mm:ss');
      }
      expect(TemplateStorage.parse('not-json') === null).assertTrue();
    });

    it('resolvesCustomDailyFoldersAndFallbacks', 0, () => {
      expect(VaultPath.dailyNotePath('2026-12-12')).assertEqual('日记/2026-12/2026-12-12.md');
      expect(VaultPath.dailyNotePath('2026-12-12', 'Daily Notes', false))
        .assertEqual('Daily Notes/2026-12-12.md');
      expect(VaultPath.dailyNotePath('2026-12-12', '', false)).assertEqual('2026-12-12.md');

      const cands: string[] = VaultPath.dailyNoteCandidates('2026-12-12', 'Journal', true);
      expect(cands[0]).assertEqual('Journal/2026-12/2026-12-12.md');
      expect(cands.includes('Journal/2026-12-12.md')).assertTrue();
      expect(cands.includes('日记/2026-12/2026-12-12.md')).assertTrue();
      expect(cands.includes('2026-12-12.md')).assertTrue();
    });

    it('escapesLikeWildcardsForPropQueries', 0, () => {
      expect(SearchDao.escapeLike('100%')).assertEqual('100\\%');
      expect(SearchDao.escapeLike('a_b')).assertEqual('a\\_b');
      expect(SearchDao.escapeLike('a\\b_%')).assertEqual('a\\\\b\\_\\%');
      expect(SearchDao.escapeLike('normal')).assertEqual('normal');
    });

    it('joinsRepoUriHandlingTrailingSlash', 0, () => {
      expect(RepoUri.join('file://docs/a', 'b/c.md')).assertEqual('file://docs/a/b/c.md');
      expect(RepoUri.join('file://docs/a/', 'b/c.md')).assertEqual('file://docs/a/b/c.md');
      expect(RepoUri.join('file://docs/a/', '/b/c.md')).assertEqual('file://docs/a/b/c.md');
      expect(RepoUri.join('file://docs/a', '')).assertEqual('file://docs/a');
    });

    it('selectsRepoFsByLocationType', 0, () => {
      const uriFs = RepoFsFactory.forVault('/sandbox/x', RepoLocationType.USER_DIR, 'file://docs/a');
      expect(uriFs instanceof UriRepoFs).assertTrue();
      const sandboxFs = RepoFsFactory.forVault('/sandbox/x', RepoLocationType.SANDBOX, '');
      expect(sandboxFs instanceof SandboxRepoFs).assertTrue();
      // userDir 但 rootUri 为空时回退沙箱，避免空 uri 崩溃。
      const fallback = RepoFsFactory.forVault('/sandbox/x', RepoLocationType.USER_DIR, '');
      expect(fallback instanceof SandboxRepoFs).assertTrue();
    });

    it('stripsEscapeSegmentsBeforeBuildingRepoPaths', 0, () => {
      // 红线 3：`..` 必须在拼接前被消费，任何输入都不得逃出仓库根。
      expect(VaultPath.normalize('../../etc/passwd')).assertEqual('etc/passwd');
      expect(VaultPath.normalize('a/../../b.md')).assertEqual('a/b.md');
      expect(VaultPath.normalize('/abs/note.md')).assertEqual('abs/note.md');
      expect(VaultPath.normalize('./sub/x.md')).assertEqual('sub/x.md');
      expect(VaultPath.join('/root/vault', '../x.md')).assertEqual('/root/vault/x.md');
      // RepoUri 拼接同样不会产生越出根 uri 的路径段。
      const joined: string = RepoUri.join('file://docs/root', VaultPath.normalize('../a/../../b.md'));
      expect(joined.indexOf('..') < 0).assertTrue();
      expect(joined.startsWith('file://docs/root/')).assertTrue();
    });

    it('rendersUserDirVaultLocationFromUri', 0, () => {
      // 仓库管理页展示：userDir 仓库 rootPath 为空，须从 uri 得到可读路径而非空白。
      expect(RepoUri.displayPath('file://docs/storage/Users/currentUser/Documents/我的笔记'))
        .assertEqual('/docs/storage/Users/currentUser/Documents/我的笔记');
      expect(RepoUri.displayPath('file://docs/storage/Users/currentUser/Documents/a%20b'))
        .assertEqual('/docs/storage/Users/currentUser/Documents/a b');
      expect(RepoUri.displayPath('')).assertEqual('');
      // 非 file:// 前缀同样归一为绝对路径，不抛异常。
      expect(RepoUri.displayPath('/storage/x')).assertEqual('/storage/x');
    });
  });
}
