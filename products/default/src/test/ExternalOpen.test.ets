import { describe, it, expect } from '@ohos/hypium';
import { MdDocument, OutlineEntry } from '@ohos/domain';
import { MarkdownParser } from '@ohos/markdown';
import { ExtensionBridge, IndexPipeline, VaultManager, VaultNewNoteLocation } from '@ohos/vault';
import { ShareDraftItem, ShareNoteHelper } from '../main/ets/share/ShareNoteHelper';

export default function externalOpenTest() {
  describe('ExternalMarkdownOpenTest', () => {
    it('extracts file name from encoded external uri and strips query', 0, () => {
      const encoded: string = 'content://com.provider/docs/%E6%B5%8B%E8%AF%95%E7%AC%94%E8%AE%B0.md?mime=text/markdown';
      expect(VaultManager.extractUriFileName(encoded)).assertEqual('测试笔记.md');
      expect(VaultManager.extractUriFileName('/sdcard/Documents/readme.markdown')).assertEqual('readme.markdown');
      expect(VaultManager.extractUriFileName('   ')).assertEqual('外部笔记.md');
    });

    it('collects in-memory outline and deduplicated tags for external readonly preview', 0, () => {
      const md: string = '---\nauthor: tester\ntags:\n  - 外部打开\n---\n# 一级标题\n正文包含 #HarmonyOS #Markdown #外部打开\n## 二级清单\n- [ ] 任务包含 #待办\n';
      const doc: MdDocument = MarkdownParser.parse(md);
      const outline: OutlineEntry[] = IndexPipeline.collectOutline(doc);
      expect(outline.length).assertEqual(2);
      expect(outline[0].level).assertEqual(1);
      expect(outline[0].text).assertEqual('一级标题');
      expect(outline[1].level).assertEqual(2);
      expect(outline[1].text).assertEqual('二级清单');

      const tags: string[] = IndexPipeline.collectTags(doc);
      expect(tags.includes('外部打开')).assertTrue();
      expect(tags.includes('harmonyos')).assertTrue();
      expect(tags.includes('markdown')).assertTrue();
      expect(tags.includes('待办')).assertTrue();
    });

    it('sanitizes relative folders and rejects traversal/hidden/conflicts', 0, () => {
      expect(ShareNoteHelper.sanitizeRelativeFolder('收件箱/2026/')).assertEqual('收件箱/2026');
      expect(ShareNoteHelper.sanitizeRelativeFolder('Inbox\\Clips')).assertEqual('Inbox/Clips');
      expect(ShareNoteHelper.sanitizeRelativeFolder('../secret')).assertEqual('');
      expect(ShareNoteHelper.sanitizeRelativeFolder('a/../b')).assertEqual('');
      expect(ShareNoteHelper.sanitizeRelativeFolder('.trash/notes')).assertEqual('');
      expect(ShareNoteHelper.sanitizeRelativeFolder('conflicts/sub')).assertEqual('');
      expect(ShareNoteHelper.sanitizeRelativeFolder('a:b/c')).assertEqual('');
      expect(ShareNoteHelper.sanitizeRelativeFolder('   ')).assertEqual('');
    });

    it('sanitizes base names and enforces max character cap', 0, () => {
      expect(ShareNoteHelper.sanitizeNoteBaseName('测试.md')).assertEqual('测试');
      expect(ShareNoteHelper.sanitizeNoteBaseName('笔记.TXT')).assertEqual('笔记');
      expect(ShareNoteHelper.sanitizeNoteBaseName('a/b:c*d?#e[f]')).assertEqual('a_b_c_d__e_f_');
      expect(ShareNoteHelper.sanitizeNoteBaseName('...')).assertEqual('分享内容');
      const longTitle: string = '字'.repeat(120) + '.md';
      expect(ShareNoteHelper.sanitizeNoteBaseName(longTitle).length)
        .assertEqual(ShareNoteHelper.MAX_BASE_NAME_CHARS);
    });

    it('appends timestamp only on case-insensitive collision and deduplicates batches', 0, () => {
      const fixedNow: Date = new Date(2026, 11, 28, 22, 15, 30);
      const first: string = ShareNoteHelper.buildUniqueNotePath('Readme.txt', 'Inbox', ['other.md'], fixedNow);
      expect(first).assertEqual('Inbox/Readme.md');

      const existing: string[] = ['Inbox/readme.md'];
      const second: string = ShareNoteHelper.buildUniqueNotePath('Readme.txt', 'Inbox', existing, fixedNow);
      expect(second).assertEqual('Inbox/Readme-20261228221530.md');

      existing.push(second);
      const third: string = ShareNoteHelper.buildUniqueNotePath('Readme.txt', 'Inbox', existing, fixedNow);
      expect(third).assertEqual('Inbox/Readme-20261228221530-2.md');
    });

    it('composes markdown header only when missing and handles BOM and H2', 0, () => {
      expect(ShareNoteHelper.hasMarkdownHeader('---\ntitle: a\n---')).assertTrue();
      expect(ShareNoteHelper.hasMarkdownHeader('\uFEFF# 标题')).assertTrue();
      expect(ShareNoteHelper.hasMarkdownHeader('## 二级标题\n内容')).assertTrue();
      expect(ShareNoteHelper.hasMarkdownHeader('普通正文')).assertFalse();
      expect(ShareNoteHelper.composeNoteContent('纯文本.txt', '第一行')).assertEqual('# 纯文本\n\n第一行\n');
      expect(ShareNoteHelper.composeNoteContent('原稿.md', '## 已有标题\n正文')).assertEqual('## 已有标题\n正文');
    });

    it('extracts sorted visible folders and formats byte sizes and previews', 0, () => {
      const folders: string[] = ShareNoteHelper.extractFoldersFromPaths([
        'root.md',
        '工作/周报/2026.md',
        '工作/会议.md',
        '.history/abc.md',
        'conflicts/x.md',
        'Inbox/clip.md'
      ]);
      expect(folders.length).assertEqual(3);
      expect(folders[0]).assertEqual('Inbox');
      expect(folders[1]).assertEqual('工作');
      expect(folders[2]).assertEqual('工作/周报');

      expect(ShareNoteHelper.formatByteSize(0)).assertEqual('0 B');
      expect(ShareNoteHelper.formatByteSize(512)).assertEqual('512 B');
      expect(ShareNoteHelper.formatByteSize(2048)).assertEqual('2.0 KB');
      expect(ShareNoteHelper.formatByteSize(2 * 1024 * 1024)).assertEqual('2.00 MB');
      expect(ShareNoteHelper.buildPreviewText('a\nb\nc\nd', 2, 100)).assertEqual('a\nb\n…');

      const mdItem: ShareDraftItem = new ShareDraftItem();
      mdItem.fileName = 'a.md';
      expect(ShareNoteHelper.detectTypeLabel(mdItem)).assertEqual('MD');
      const txtItem: ShareDraftItem = new ShareDraftItem();
      txtItem.fileName = 'a.txt';
      expect(ShareNoteHelper.detectTypeLabel(txtItem)).assertEqual('TXT');
    });

    it('round-trips cross-process new note location safely via ExtensionBridge', 0, () => {
      const encFolder: string = ExtensionBridge.encodeNewNoteLocation('folder', 'Inbox\\2026/');
      const parsedFolder: VaultNewNoteLocation = ExtensionBridge.parseNewNoteLocation(encFolder);
      expect(parsedFolder.mode).assertEqual('folder');
      expect(parsedFolder.folder).assertEqual('Inbox/2026');

      const encBad: string = ExtensionBridge.encodeNewNoteLocation('folder', '../escape');
      const parsedBad: VaultNewNoteLocation = ExtensionBridge.parseNewNoteLocation(encBad);
      expect(parsedBad.mode).assertEqual('root');
      expect(parsedBad.folder).assertEqual('');

      const parsedCur: VaultNewNoteLocation = ExtensionBridge.parseNewNoteLocation('current|anything');
      expect(parsedCur.mode).assertEqual('current');
      expect(parsedCur.folder).assertEqual('');

      expect(ExtensionBridge.parseNewNoteLocation('malformed').mode).assertEqual('root');
    });
  });
}
