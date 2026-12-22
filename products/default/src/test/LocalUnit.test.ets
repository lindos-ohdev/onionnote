import { describe, it, expect } from '@ohos/hypium';
import { TagRef } from '@ohos/domain';
import { CompletionCandidate, EditorTextUtils, ListContinuation, noteTitleFromPath } from '../main/ets/viewmodel/EditorTextUtils';
import { SearchViewModel, TagSortMode } from '../main/ets/viewmodel/SearchViewModel';
import { SourceFormatActions, SourceTextEdit } from '../main/ets/viewmodel/SourceFormatActions';

export default function editorTextUtilsTest() {
  describe('EditorTextUtilsTest', () => {
    it('continuesUnorderedList', 0, () => {
      const result: ListContinuation | null =
        EditorTextUtils.computeListContinuation('- item', '- item\n', 6);
      expect(result !== null).assertTrue();
      if (result !== null) {
        expect(result.endList).assertFalse();
        expect(result.insertText).assertEqual('- ');
        expect(result.deleteFrom).assertEqual(7);
      }
    });

    it('continuesOrderedListWithNextOrdinal', 0, () => {
      const result: ListContinuation | null =
        EditorTextUtils.computeListContinuation('1. item', '1. item\n', 7);
      expect(result !== null).assertTrue();
      if (result !== null) {
        expect(result.insertText).assertEqual('2. ');
      }
    });

    it('continuesTaskList', 0, () => {
      const result: ListContinuation | null =
        EditorTextUtils.computeListContinuation('- [ ] todo', '- [ ] todo\n', 10);
      expect(result !== null).assertTrue();
      if (result !== null) {
        expect(result.insertText).assertEqual('- [ ] ');
      }
    });

    it('endsListOnEmptyItem', 0, () => {
      const result: ListContinuation | null =
        EditorTextUtils.computeListContinuation('text\n- ', 'text\n- \n', 7);
      expect(result !== null).assertTrue();
      if (result !== null) {
        expect(result.endList).assertTrue();
        expect(result.deleteFrom).assertEqual(5);
        expect(result.deleteTo).assertEqual(8);
      }
    });

    it('ignoresPlainParagraph', 0, () => {
      const result: ListContinuation | null =
        EditorTextUtils.computeListContinuation('普通文本', '普通文本\n', 4);
      expect(result === null).assertTrue();
    });

    it('ignoresMultiCharacterChange', 0, () => {
      const result: ListContinuation | null =
        EditorTextUtils.computeListContinuation('- item', '- itemabc', 9);
      expect(result === null).assertTrue();
    });

    it('ignoresNonNewlineInsertion', 0, () => {
      const result: ListContinuation | null =
        EditorTextUtils.computeListContinuation('- item', '- itemx', 7);
      expect(result === null).assertTrue();
    });

    it('findsWikiCompletionCandidates', 0, () => {
      const titles: string[] = ['笔记甲', '笔记乙', '其他'];
      const candidates: CompletionCandidate[] =
        EditorTextUtils.getWikiCompletionCandidates('见 [[笔记', 5, titles);
      expect(candidates.length).assertEqual(2);
      expect(candidates[0].title).assertEqual('笔记甲');
      // 候选项整体替换已输入的查询串，因此插入文本是完整标题 + 右括号。
      expect(candidates[0].insertText).assertEqual('笔记甲]]');
      expect(candidates[0].replaceFrom).assertEqual(4);
    });

    it('returnsNoCandidatesOutsideWikiLink', 0, () => {
      const titles: string[] = ['笔记甲'];
      const candidates: CompletionCandidate[] =
        EditorTextUtils.getWikiCompletionCandidates('普通文本', 4, titles);
      expect(candidates.length).assertEqual(0);
    });

    it('returnsNoCandidatesForClosedLink', 0, () => {
      const titles: string[] = ['笔记甲'];
      const candidates: CompletionCandidate[] =
        EditorTextUtils.getWikiCompletionCandidates('[[笔记甲]]', 8, titles);
      expect(candidates.length).assertEqual(0);
    });

    it('limitsCandidateCount', 0, () => {
      const titles: string[] = ['a1', 'a2', 'a3', 'a4', 'a5', 'a6', 'a7', 'a8', 'a9', 'a10'];
      const candidates: CompletionCandidate[] =
        EditorTextUtils.getWikiCompletionCandidates('[[a', 3, titles);
      expect(candidates.length).assertEqual(8);
    });

    it('matchesContainsAfterPrefix', 0, () => {
      const titles: string[] = ['2026-读书笔记', '读书笔记'];
      const candidates: CompletionCandidate[] =
        EditorTextUtils.getWikiCompletionCandidates('[[读书', 4, titles);
      expect(candidates.length).assertEqual(2);
      // 前缀命中排在前面。
      expect(candidates[0].title).assertEqual('读书笔记');
      expect(candidates[0].insertText).assertEqual('读书笔记]]');
      // 包含命中排在后面，补全时整体替换已输入的查询串。
      expect(candidates[1].title).assertEqual('2026-读书笔记');
      expect(candidates[1].insertText).assertEqual('2026-读书笔记]]');
      expect(candidates[1].replaceFrom).assertEqual(2);
    });

    it('findsTagCompletionCandidates', 0, () => {
      const tags: string[] = ['语法', '示例'];
      const candidates: CompletionCandidate[] =
        EditorTextUtils.getTagCompletionCandidates('正文 #语', 5, tags);
      expect(candidates.length).assertEqual(1);
      expect(candidates[0].title).assertEqual('语法');
      expect(candidates[0].insertText).assertEqual('语法');
      expect(candidates[0].replaceFrom).assertEqual(4);
    });

    it('returnsNoTagCandidatesWithoutHash', 0, () => {
      const tags: string[] = ['语法'];
      const candidates: CompletionCandidate[] =
        EditorTextUtils.getTagCompletionCandidates('普通文本', 4, tags);
      expect(candidates.length).assertEqual(0);
    });

    it('extractsDisplayTitleFromRelativePath', 0, () => {
      expect(noteTitleFromPath('日记/2026-11/2026-11-15.md')).assertEqual('2026-11-15');
      expect(noteTitleFromPath('Note.MD')).assertEqual('Note');
      expect(noteTitleFromPath('notes/guide.markdown')).assertEqual('guide');
      expect(noteTitleFromPath('v1.2')).assertEqual('v1.2');
      expect(noteTitleFromPath('日记/2026-11')).assertEqual('2026-11');
      expect(noteTitleFromPath('')).assertEqual('');
    });

    it('sortsTagsByCountDescendingThenName', 0, () => {
      const makeTag = (tag: string, count: number): TagRef => {
        const ref: TagRef = new TagRef();
        ref.tag = tag;
        ref.count = count;
        return ref;
      };
      const items: TagRef[] = [
        makeTag('delta', 1),
        makeTag('beta', 2),
        makeTag('gamma', 5),
        makeTag('alpha', 2)
      ];
      const byCount: TagRef[] = SearchViewModel.sortTags(items, TagSortMode.COUNT_DESC);
      expect(byCount[0].tag).assertEqual('gamma');
      expect(byCount[0].count).assertEqual(5);
      expect(byCount[1].tag).assertEqual('alpha');
      expect(byCount[2].tag).assertEqual('beta');
      expect(byCount[3].tag).assertEqual('delta');

      const byName: TagRef[] = SearchViewModel.sortTags(items, TagSortMode.NAME_ASC);
      expect(byName[0].tag).assertEqual('alpha');
      expect(byName[1].tag).assertEqual('beta');
      expect(byName[2].tag).assertEqual('delta');
      expect(byName[3].tag).assertEqual('gamma');
    });

    it('indentsAndOutdentsSelectionInSourceMode', 0, () => {
      // 列表行行中按 Tab 在行首增加 2 空格，Shift+Tab 减回去。
      const listIn: SourceTextEdit = SourceFormatActions.indentSelection('- item', 4, 4, 1);
      expect(listIn.text).assertEqual('  - item');
      expect(listIn.selStart).assertEqual(6);
      const listOut: SourceTextEdit = SourceFormatActions.indentSelection(listIn.text, 6, 6, -1);
      expect(listOut.text).assertEqual('- item');
      expect(listOut.selStart).assertEqual(4);

      // 多行选区整体缩进与反缩进（含 \t 与无缩进边界）。
      const multiIn: SourceTextEdit = SourceFormatActions.indentSelection('alpha\nbeta', 1, 8, 1);
      expect(multiIn.text).assertEqual('  alpha\n  beta');
      expect(multiIn.selStart).assertEqual(3);
      expect(multiIn.selEnd).assertEqual(12);
      const multiOut: SourceTextEdit = SourceFormatActions.indentSelection('\talpha\nbeta', 2, 10, -1);
      expect(multiOut.text).assertEqual('alpha\nbeta');
      expect(multiOut.selStart).assertEqual(1);
      expect(multiOut.selEnd).assertEqual(9);

      // 普通行行中按 Tab 在光标处插入 2 空格。
      const midLine: SourceTextEdit = SourceFormatActions.indentSelection('hello world', 5, 5, 1);
      expect(midLine.text).assertEqual('hello   world');
      expect(midLine.selStart).assertEqual(7);
    });
  });
}
