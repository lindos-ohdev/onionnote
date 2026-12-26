import { describe, it, expect } from '@ohos/hypium';
import { MdBlockType, MdInlineType, MdListItem } from '@ohos/domain';
import { MarkdownParser } from '../main/ets/parser/MarkdownParser';
import { BlockParser } from '../main/ets/parser/BlockParser';
import { DataViewQuery } from '../main/ets/parser/DataViewQuery';
import { HighlightSegment, SearchTextParser } from '../main/ets/parser/SearchTextParser';
import { TaskMetadata } from '../main/ets/parser/TaskMetadata';
import { MdBlockSpacing } from '../main/ets/render/MdBlockSpacing';
import { CodeHighlighter, CodeLineRange, CodeTokenKind } from '../main/ets/render/CodeHighlighter';
import { MdInlineFlattener } from '../main/ets/render/MdInlineFlattener';
import { MermaidFlow } from '../main/ets/render/MermaidFlow';
import { MathRenderer } from '../main/ets/render/MathRenderer';
import { HrLineMetrics, WysiwygTriggers } from '../main/ets/editor/WysiwygTriggers';
import { WysiwygCodec } from '../main/ets/editor/WysiwygCodec';
import { WysiwygBlockKind, WysiwygDocument } from '../main/ets/editor/WysiwygModel';

/** 确定性伪随机数（LCG）：对抗性语料测试需要固定种子保证可复现。 */
class SeedRandom {
  private state: number = 0;

  constructor(seed: number) {
    this.state = seed >>> 0;
  }

  public nextInt(bound: number): number {
    this.state = (this.state * 1664525 + 1013904223) >>> 0;
    return Math.floor((this.state / 4294967296) * bound);
  }
}

/**
 * 对抗性语料行池（2026-12-12 复盘沉淀）：刻意混排块级触发符、Unicode 空白
 * （NBSP/全角/em 空白）、行内语法与嵌套缩进，逼近真机输入法产出的边界组合。
 * Nova 14 OOM（jscrash 20261211172557）证明手写用例覆盖不到这类组合。
 */
const ADVERSARIAL_LINES: string[] = [
  '# 标题', '## h2 ##', '- 列表项', '-\u00A0NBSP 列表', '1.\u3000全角有序', '-', '*',
  '> 引用', '> [!NOTE] 提示', '```ts', 'code line', '```', '|a|b|', '|---|---|',
  '$$x=1$$', '---', '***', '  缩进段', '\tTab 行', '![[x.png]]', '[[双链]]',
  '![](u.png?v=2)', 'text **bold** *it*', '<div>html</div>', '<!--注释-->',
  '\\*转义\\*', '✅emoji 行', '\u2003\u2002空白行？', '5. 第五', '   - 嵌套',
  '- [ ] 任务', '1. 有序', '', '    ', '\u00A0', '- \u3000混合空白'
];

function buildAdversarialDoc(rand: SeedRandom, lineCount: number): string {
  const parts: string[] = [];
  for (let i = 0; i < lineCount; i++) {
    parts.push(ADVERSARIAL_LINES[rand.nextInt(ADVERSARIAL_LINES.length)]);
  }
  return parts.join('\n');
}

/** 重复拼接构造大文档（ArkTS 下避免依赖 String.repeat 的兼容性）。 */
function buildRepeatedDoc(base: string, times: number): string {
  const parts: string[] = [];
  for (let i = 0; i < times; i++) {
    parts.push(base);
  }
  return parts.join('');
}

export default function markdownParserTest() {
  describe('MarkdownParserTest', () => {
    it('parsesHeading', 0, () => {
      const document = MarkdownParser.parse('# Title\n\ntext');
      expect(document.blocks.length).assertEqual(2);
      expect(document.blocks[0].type).assertEqual(MdBlockType.HEADING);
      expect(document.blocks[0].level).assertEqual(1);
      expect(document.blocks[0].inlines[0].text).assertEqual('Title');
      expect(document.title).assertEqual('Title');
    });

    it('parsesParagraphAndEmphasis', 0, () => {
      const document = MarkdownParser.parse('hello **world** and *italic*');
      const inlines = document.blocks[0].inlines;
      expect(document.blocks[0].type).assertEqual(MdBlockType.PARAGRAPH);
      expect(inlines.length).assertEqual(4);
      expect(inlines[1].type).assertEqual(MdInlineType.STRONG);
      expect(inlines[1].children[0].text).assertEqual('world');
      expect(inlines[3].type).assertEqual(MdInlineType.EMPHASIS);
    });

    it('parsesWikiLink', 0, () => {
      const document = MarkdownParser.parse('see [[Target Note]] and [[Other#Section|alias]]');
      const inlines = document.blocks[0].inlines;
      expect(inlines[1].type).assertEqual(MdInlineType.WIKI_LINK);
      expect(inlines[1].target).assertEqual('Target Note');
      expect(inlines[3].type).assertEqual(MdInlineType.WIKI_LINK);
      expect(inlines[3].target).assertEqual('Other');
      expect(inlines[3].heading).assertEqual('Section');
      expect(inlines[3].alias).assertEqual('alias');
    });

    it('parsesEmbed', 0, () => {
      // 独占一行的 ![[image.png]] 现在解析为图片块（见 parsesImageBlock）。
      const document = MarkdownParser.parse('正文 ![[image.png]] 结尾');
      expect(document.blocks[0].type).assertEqual(MdBlockType.PARAGRAPH);
      expect(document.blocks[0].inlines[1].type).assertEqual(MdInlineType.EMBED);
      expect(document.blocks[0].inlines[1].target).assertEqual('image.png');
    });

    it('parsesImageBlock', 0, () => {
      const document = MarkdownParser.parse('![[photo.png]]');
      expect(document.blocks.length).assertEqual(1);
      expect(document.blocks[0].type).assertEqual(MdBlockType.IMAGE);
      expect(document.blocks[0].target).assertEqual('photo.png');
    });

    it('parsesImageBlockWithWidth', 0, () => {
      const document = MarkdownParser.parse('![[photo.png|300]]');
      expect(document.blocks[0].type).assertEqual(MdBlockType.IMAGE);
      expect(document.blocks[0].target).assertEqual('photo.png');
      expect(document.blocks[0].imageWidth).assertEqual(300);
    });

    it('parsesMarkdownImageBlock', 0, () => {
      const document = MarkdownParser.parse('![说明](attachments/a.png)');
      expect(document.blocks.length).assertEqual(1);
      expect(document.blocks[0].type).assertEqual(MdBlockType.IMAGE);
      expect(document.blocks[0].target).assertEqual('attachments/a.png');
    });

    it('parsesRemoteMarkdownImageBlockWithQuery', 0, () => {
      // shields.io 徽章：带查询串且无图片扩展名，仍应按媒体语法判为图片块。
      const document = MarkdownParser.parse('![npm](https://img.shields.io/npm/v/bb-browser?color=CB3837&logo=npm&logoColor=white)');
      expect(document.blocks.length).assertEqual(1);
      expect(document.blocks[0].type).assertEqual(MdBlockType.IMAGE);
      expect(document.blocks[0].target).assertEqual('https://img.shields.io/npm/v/bb-browser?color=CB3837&logo=npm&logoColor=white');
    });

    it('parsesRemoteWikiImageBlockWithSvgQuery', 0, () => {
      const document = MarkdownParser.parse('![[https://img.shields.io/badge/License-MIT-blue.svg?style=flat]]');
      expect(document.blocks.length).assertEqual(1);
      expect(document.blocks[0].type).assertEqual(MdBlockType.IMAGE);
      expect(document.blocks[0].target).assertEqual('https://img.shields.io/badge/License-MIT-blue.svg?style=flat');
    });

    it('isImageTargetStripsQueryAndFragment', 0, () => {
      expect(BlockParser.isImageTarget('https://example.com/badge.svg?color=red')).assertTrue();
      expect(BlockParser.isImageTarget('https://example.com/a.png#anchor')).assertTrue();
      expect(BlockParser.isImageTarget('https://img.shields.io/npm/v/pkg?color=CB3837')).assertFalse();
      expect(BlockParser.isImageTarget('notes/todo.md')).assertFalse();
    });

    it('parsesEmbedBlockForNote', 0, () => {
      const document = MarkdownParser.parse('![[另一篇笔记]]');
      expect(document.blocks.length).assertEqual(1);
      expect(document.blocks[0].type).assertEqual(MdBlockType.EMBED);
      expect(document.blocks[0].target).assertEqual('另一篇笔记');
    });

    it('keepsInlineImageInsideParagraph', 0, () => {
      const document = MarkdownParser.parse('前缀 ![[photo.png]] 后缀');
      expect(document.blocks[0].type).assertEqual(MdBlockType.PARAGRAPH);
      expect(document.blocks[0].inlines[1].type).assertEqual(MdInlineType.EMBED);
    });

    it('flattensWikiLinkWithAnchor', 0, () => {
      const document = MarkdownParser.parse('see [[Target Note]] and [[Other#Section|alias]]');
      const first = MdInlineFlattener.flatten(document.blocks[0].inlines);
      expect(first[1].linkTarget).assertEqual('Target Note');
      expect(first[1].linkKind).assertEqual('wiki');
      // 锚点被拼回目标串，上层再拆分解析。
      expect(first[3].linkTarget).assertEqual('Other#Section');
    });

    it('flattensSamePageAnchor', 0, () => {
      const document = MarkdownParser.parse('[[#小节标题]]');
      const segments = MdInlineFlattener.flatten(document.blocks[0].inlines);
      expect(segments[0].linkTarget).assertEqual('#小节标题');
    });

    it('parsesTag', 0, () => {
      const document = MarkdownParser.parse('tag #project/alpha here');
      const inlines = document.blocks[0].inlines;
      expect(inlines[1].type).assertEqual(MdInlineType.TAG);
      expect(inlines[1].text).assertEqual('project/alpha');
    });

    it('rejectsNumericAndHexColorAsTag', 0, () => {
      // 设计令牌表常见误报：纯数字（#2026）与十六进制色值（#1A1A2E、#FFFFFF、#FFF）
      // 不是标签；含非十六进制字母的（#0day）与中文标签仍是标签。
      const document = MarkdownParser.parse('颜色 #1A1A2E 与 #FFFFFF 和 #FFF 及 #2026 不是标签，#0day 与 #开源情报 是标签');
      const segments = MdInlineFlattener.flatten(document.blocks[0].inlines);
      const tags: string[] = [];
      for (const segment of segments) {
        if (segment.tag.length > 0) {
          tags.push(segment.tag);
        }
      }
      expect(tags.length).assertEqual(2);
      expect(tags.includes('0day')).assertTrue();
      expect(tags.includes('开源情报')).assertTrue();
    });

    it('rejectsCjkPunctuationInTag', 0, () => {
      // 标签体仅允许字母/数字/_-/与 CJK 文字：
      // 全角标点（）、逗号，句号。不属于标签体，#10）与 #1a1a2e）导航 不是标签。
      const document = MarkdownParser.parse('数据 #10）统计 与 #1a1a2e）导航 及 #9，deepseek 和 #7933）。');
      const segments = MdInlineFlattener.flatten(document.blocks[0].inlines);
      const tags: string[] = [];
      for (const segment of segments) {
        if (segment.tag.length > 0) {
          tags.push(segment.tag);
        }
      }
      expect(tags.length).assertEqual(0);
    });

    it('parsesUnderscoreTag', 0, () => {
      // Obsidian 标签名允许下划线：#to_do 是一个完整标签，不被截断为 #to。
      const document = MarkdownParser.parse('todo #to_do and #to-do done');
      const inlines = document.blocks[0].inlines;
      expect(inlines[1].type).assertEqual(MdInlineType.TAG);
      expect(inlines[1].text).assertEqual('to_do');
      expect(inlines[3].type).assertEqual(MdInlineType.TAG);
      expect(inlines[3].text).assertEqual('to-do');
    });

    it('matchesNestedTagHierarchy', 0, () => {
      // 嵌套标签：FROM #项目 命中 #项目 与 #项目/进行中，不命中 #项目2。
      const query = DataViewQuery.parse('LIST FROM #项目');
      expect(query.matchesPage('正文 #项目 说明', [], 'a.md', '')).assertTrue();
      expect(query.matchesPage('正文 #项目/进行中 说明', [], 'a.md', '')).assertTrue();
      expect(query.matchesPage('正文 #项目2 说明', [], 'a.md', '')).assertFalse();
      expect(query.matchesPage('tags', ['项目/进行中'], 'a.md', '')).assertTrue();
      expect(query.matchesPage('tags', ['别的'], 'a.md', '')).assertFalse();
    });

    it('matchesTagCaseInsensitive', 0, () => {
      // 大小写不敏感：#Tag 与 #tag 视为同一标签。
      const query = DataViewQuery.parse('LIST FROM #Tag');
      expect(query.fromTag).assertEqual('tag');
      expect(query.matchesPage('body #tag here', [], 'a.md', '')).assertTrue();
      expect(query.matchesPage('tags', ['Tag'], 'a.md', '')).assertTrue();
    });

    it('parsesSearchTextTagClauses', 0, () => {
      // tag:#a AND tag:#b → 两组分别要求。
      const andParsed = SearchTextParser.parse('tag:#工作 AND tag:#重要');
      expect(andParsed.keyword).assertEqual('');
      expect(andParsed.tagGroups.length).assertEqual(2);
      expect(andParsed.tagGroups[0][0]).assertEqual('工作');
      expect(andParsed.tagGroups[1][0]).assertEqual('重要');
      // tag:#a OR tag:#b → 同组备选。
      const orParsed = SearchTextParser.parse('tag:#学习 OR tag:#研究');
      expect(orParsed.tagGroups.length).assertEqual(1);
      expect(orParsed.tagGroups[0].length).assertEqual(2);
      expect(orParsed.tagGroups[0][0]).assertEqual('学习');
      expect(orParsed.tagGroups[0][1]).assertEqual('研究');
      // -tag:#x 排除。
      const excludeParsed = SearchTextParser.parse('tag:#工作 -tag:#已完成');
      expect(excludeParsed.tagGroups.length).assertEqual(1);
      expect(excludeParsed.tagExcludes.length).assertEqual(1);
      expect(excludeParsed.tagExcludes[0]).assertEqual('已完成');
      // 裸 #标签 也按标签子句处理，剩余词保留为关键词；大小写归一。
      const mixed = SearchTextParser.parse('#工作 周报 记录');
      expect(mixed.keyword).assertEqual('周报 记录');
      expect(mixed.tagGroups.length).assertEqual(1);
      const upper = SearchTextParser.parse('tag:#Tag');
      expect(upper.tagGroups.length).assertEqual(1);
      expect(upper.tagGroups[0][0]).assertEqual('tag');
      // 嵌套标签可作子句。
      const nested = SearchTextParser.parse('tag:#项目/进行中');
      expect(nested.tagGroups[0][0]).assertEqual('项目/进行中');
    });

    it('parsesCompoundFullTextQueryAndHighlightSegments', 0, () => {
      // 默认空格 AND + 显式 AND
      const spaceAnd = SearchTextParser.parse('欢迎 同步');
      expect(spaceAnd.termGroups.length).assertEqual(2);
      expect(spaceAnd.termGroups[0][0].text).assertEqual('欢迎');
      expect(spaceAnd.termGroups[1][0].text).assertEqual('同步');

      // OR 结合：A B OR C -> A AND (B OR C)
      const mixedOr = SearchTextParser.parse('欢迎 日记 OR 周报');
      expect(mixedOr.termGroups.length).assertEqual(2);
      expect(mixedOr.termGroups[0].length).assertEqual(1);
      expect(mixedOr.termGroups[0][0].text).assertEqual('欢迎');
      expect(mixedOr.termGroups[1].length).assertEqual(2);
      expect(mixedOr.termGroups[1][0].text).assertEqual('日记');
      expect(mixedOr.termGroups[1][1].text).assertEqual('周报');

      // -tag:#x 与 -词、英文/中文引号短语、path:/-path:、未闭合尾引号与孤立 -/悬空 OR
      const complex = SearchTextParser.parse('OR 笔记 -"待办 清单" “工作 流” -过期 path:日记/2026 -path:Templates - #工作 "未闭合 短语');
      expect(complex.termGroups.length).assertEqual(3);
      expect(complex.termGroups[0][0].text).assertEqual('笔记');
      expect(complex.termGroups[1][0].text).assertEqual('工作 流');
      expect(complex.termGroups[1][0].exact).assertTrue();
      expect(complex.termGroups[2][0].text).assertEqual('未闭合 短语');
      expect(complex.termGroups[2][0].exact).assertTrue();
      expect(complex.termExcludes.length).assertEqual(2);
      expect(complex.termExcludes[0].text).assertEqual('待办 清单');
      expect(complex.termExcludes[0].exact).assertTrue();
      expect(complex.termExcludes[1].text).assertEqual('过期');
      expect(complex.pathFilters.length).assertEqual(1);
      expect(complex.pathFilters[0]).assertEqual('日记/2026');
      expect(complex.pathExcludes.length).assertEqual(1);
      expect(complex.pathExcludes[0]).assertEqual('Templates');
      expect(complex.tagGroups.length).assertEqual(1);
      expect(complex.tagGroups[0][0]).assertEqual('工作');

      // highlightTerms 去重 + splitHighlightSegments 多词高亮（大小写不敏感、长词优先、无命中）
      const hlTerms: string[] = SearchTextParser.parse('欢迎 同步 欢迎').highlightTerms();
      expect(hlTerms.length).assertEqual(2);
      const segs: HighlightSegment[] = SearchTextParser.splitHighlightSegments('欢迎使用 WebDAV 同步笔记', ['Web', 'WebDAV', '同步']);
      expect(segs.length).assertEqual(5);
      expect(segs[0].text).assertEqual('欢迎使用 ');
      expect(segs[0].hit).assertFalse();
      expect(segs[1].text).assertEqual('WebDAV');
      expect(segs[1].hit).assertTrue();
      expect(segs[2].text).assertEqual(' ');
      expect(segs[2].hit).assertFalse();
      expect(segs[3].text).assertEqual('同步');
      expect(segs[3].hit).assertTrue();
      expect(segs[4].text).assertEqual('笔记');
      expect(segs[4].hit).assertFalse();

      const noHit: HighlightSegment[] = SearchTextParser.splitHighlightSegments('普通文本', ['不存在']);
      expect(noHit.length).assertEqual(1);
      expect(noHit[0].hit).assertFalse();
    });

    it('parsesListAndTask', 0, () => {
      const document = MarkdownParser.parse('- first\n- [ ] todo\n- [x] done');
      const block = document.blocks[0];
      expect(block.type).assertEqual(MdBlockType.LIST);
      expect(block.items.length).assertEqual(3);
      expect(block.items[0].inlines[0].text).assertEqual('first');
      expect(block.items[1].isTask).assertEqual(true);
      expect(block.items[1].checked).assertEqual(false);
      expect(block.items[2].checked).assertEqual(true);
      // rawContent 记录列表原始行：勾选任务后 rawContent 变化，
      // 参与阅读视图 ForEach key 哈希，防止块节点被复用停留在旧状态。
      expect(block.rawContent).assertEqual('- first\n- [ ] todo\n- [x] done');
    });

    it('parsesCodeBlock', 0, () => {
      const document = MarkdownParser.parse('```ts\nconst a = 1;\n```');
      const block = document.blocks[0];
      expect(block.type).assertEqual(MdBlockType.CODE);
      expect(block.lang).assertEqual('ts');
      expect(block.rawContent).assertEqual('const a = 1;');
    });

    it('parsesTripleEmphasis', 0, () => {
      const document = MarkdownParser.parse('***粗斜体***');
      const inlines = document.blocks[0].inlines;
      expect(inlines[0].type).assertEqual(MdInlineType.STRONG);
      expect(inlines[0].children.length).assertEqual(1);
      expect(inlines[0].children[0].type).assertEqual(MdInlineType.EMPHASIS);
      expect(inlines[0].children[0].children[0].text).assertEqual('粗斜体');
    });

    it('rejectsEmphasisAfterSpace', 0, () => {
      const document = MarkdownParser.parse('3 * 4 * 5');
      const inlines = document.blocks[0].inlines;
      expect(inlines.length).assertEqual(1);
      expect(inlines[0].text).assertEqual('3 * 4 * 5');
    });

    it('parsesMarkdownLinkLabel', 0, () => {
      const document = MarkdownParser.parse('click [label](https://a.com) here');
      const inlines = document.blocks[0].inlines;
      expect(inlines[1].type).assertEqual(MdInlineType.LINK);
      expect(inlines[1].text).assertEqual('label');
      expect(inlines[1].url).assertEqual('https://a.com');
    });

    it('parsesNestedEmphasisInsideEmphasis', 0, () => {
      // *a **b** c*：外层斜体包住内层粗体，不再拆散为独立块。
      const document = MarkdownParser.parse('*a **b** c*');
      const inlines = document.blocks[0].inlines;
      expect(inlines[0].type).assertEqual(MdInlineType.EMPHASIS);
      expect(inlines[0].children[1].type).assertEqual(MdInlineType.STRONG);
      expect(inlines[0].children[1].children[0].text).assertEqual('b');
    });

    it('parsesMultiBacktickCodeSpan', 0, () => {
      // ``code`` 是双反引号代码（内容不含反引号），不再吞并后续 `single`。
      const document = MarkdownParser.parse('``code`` and `single`');
      const inlines = document.blocks[0].inlines;
      expect(inlines[0].type).assertEqual(MdInlineType.INLINE_CODE);
      expect(inlines[0].text).assertEqual('code');
      expect(inlines[2].type).assertEqual(MdInlineType.INLINE_CODE);
      expect(inlines[2].text).assertEqual('single');
    });

    it('rejectsIntrawordUnderscoreEmphasis', 0, () => {
      // CommonMark：词内下划线 _snake_case_ 不成强调，独立 _em_ 仍是斜体。
      const document = MarkdownParser.parse('_snake_case_var and _em_');
      const inlines = document.blocks[0].inlines;
      expect(inlines[0].type).assertEqual(MdInlineType.TEXT);
      expect(inlines[0].text).assertEqual('_snake_case_var and ');
      expect(inlines[1].type).assertEqual(MdInlineType.EMPHASIS);
      expect(inlines[1].children[0].text).assertEqual('em');
    });

    it('parsesInlineImageLabelWithoutBracket', 0, () => {
      // 行内 ![alt](img.png) 的 alt 不应带上多余的 '['（曾导致 WYSIWYG 往返损坏为 ![[alt](img.png)）。
      const document = MarkdownParser.parse('text ![alt](img.png) end');
      const inlines = document.blocks[0].inlines;
      expect(inlines[1].type).assertEqual(MdInlineType.IMAGE);
      expect(inlines[1].text).assertEqual('alt');
      expect(inlines[1].url).assertEqual('img.png');
    });

    it('parsesStrikethrough', 0, () => {
      const document = MarkdownParser.parse('~~已删除~~');
      expect(document.blocks[0].inlines[0].type).assertEqual(MdInlineType.STRIKETHROUGH);
    });

    it('parsesTableKeepingInlineSyntax', 0, () => {
      const document = MarkdownParser.parse('| **加粗** | `code` |\n| --- | :---: |\n| [[笔记]] | #标签 |');
      const block = document.blocks[0];
      expect(block.type).assertEqual(MdBlockType.TABLE);
      expect(block.headers[0]).assertEqual('**加粗**');
      expect(block.aligns[1]).assertEqual('center');
      expect(block.rows[0][0]).assertEqual('[[笔记]]');
    });

    it('parsesCallout', 0, () => {
      const document = MarkdownParser.parse('> [!warning] Careful\n> body');
      const block = document.blocks[0];
      expect(block.type).assertEqual(MdBlockType.CALLOUT);
      expect(block.calloutType).assertEqual('WARNING');
      expect(block.rawContent).assertEqual('Careful\nbody');
    });

    it('parsesQuote', 0, () => {
      const document = MarkdownParser.parse('> quoted text');
      expect(document.blocks[0].type).assertEqual(MdBlockType.QUOTE);
    });

    it('parsesPdfAttachmentEmbed', 0, () => {
      // ![[报告.pdf]]：文档附件嵌入渲染为附件卡片，而非笔记嵌入。
      const document = MarkdownParser.parse('![[参考资料/年度报告.pdf]]');
      const block = document.blocks[0];
      expect(block.type).assertEqual(MdBlockType.ATTACHMENT);
      expect(block.target).assertEqual('参考资料/年度报告.pdf');
      // 图片嵌入不受附件判定影响。
      const image = MarkdownParser.parse('![[照片.png]]');
      expect(image.blocks[0].type).assertEqual(MdBlockType.IMAGE);
      // 笔记嵌入不受附件判定影响。
      const embed = MarkdownParser.parse('![[子笔记]]');
      expect(embed.blocks[0].type).assertEqual(MdBlockType.EMBED);
    });

    it('parsesTable', 0, () => {
      const document = MarkdownParser.parse('| a | b |\n| --- | ---: |\n| 1 | 2 |');
      const block = document.blocks[0];
      expect(block.type).assertEqual(MdBlockType.TABLE);
      expect(block.headers.length).assertEqual(2);
      expect(block.headers[0]).assertEqual('a');
      expect(block.aligns[1]).assertEqual('right');
      expect(block.rows.length).assertEqual(1);
      expect(block.rows[0][1]).assertEqual('2');
    });

    it('parsesTableEscapedPipe', 0, () => {
      // GFM 表格内 `\|` 转义为字面竖线，不参与列切分。
      const document = MarkdownParser.parse('| a \\| b | c |\n| --- | --- |\n| x \\| y | z |');
      const block = document.blocks[0];
      expect(block.type).assertEqual(MdBlockType.TABLE);
      expect(block.headers.length).assertEqual(2);
      expect(block.headers[0]).assertEqual('a | b');
      expect(block.headers[1]).assertEqual('c');
      expect(block.rows[0][0]).assertEqual('x | y');
      expect(block.rows[0][1]).assertEqual('z');
    });

    it('parsesHeadingAndTableRawContentForKey', 0, () => {
      // ATX / Setext 标题、表格、媒体块的 rawContent 参与渲染层 ForEach key，
      // 编辑内容后 key 必须变化，否则节点复用停留在旧状态。
      const atx = MarkdownParser.parse('# 标题');
      expect(atx.blocks[0].rawContent).assertEqual('# 标题');
      const setext = MarkdownParser.parse('标题\n===');
      expect(setext.blocks[0].type).assertEqual(MdBlockType.HEADING);
      expect(setext.blocks[0].level).assertEqual(1);
      expect(setext.blocks[0].rawContent).assertEqual('标题\n===');
      const image = MarkdownParser.parse('![[photo.png|300]]');
      expect(image.blocks[0].rawContent).assertEqual('![[photo.png|300]]');
      const table = MarkdownParser.parse('| a |\n| --- |\n| 1 |');
      expect(table.blocks[0].rawContent).assertEqual('| a |\n| --- |\n| 1 |');
    });

    it('computesBlockKeyHashAtParseTime', 0, () => {
      // 解析期统一计算 keyHash：内容不同的同名块 keyHash 不同。
      const doc1 = MarkdownParser.parse('# Title A');
      const doc2 = MarkdownParser.parse('# Title B');
      expect(doc1.blocks[0].keyHash > 0).assertTrue();
      expect(doc1.blocks[0].keyHash !== doc2.blocks[0].keyHash).assertTrue();
      const t1 = MarkdownParser.parse('| a |\n| --- |\n| 1 |');
      const t2 = MarkdownParser.parse('| a |\n| --- |\n| 2 |');
      expect(t1.blocks[0].keyHash !== t2.blocks[0].keyHash).assertTrue();
    });

    it('parsesListSoftWrapContinuation', 0, () => {
      // 软换行续行并入上一列表项，不再被拆成独立段落。
      const document = MarkdownParser.parse('- item one\n  continued line\n- second');
      expect(document.blocks.length).assertEqual(1);
      const block = document.blocks[0];
      expect(block.type).assertEqual(MdBlockType.LIST);
      expect(block.items.length).assertEqual(2);
      let joined: string = '';
      for (const seg of MdInlineFlattener.flatten(block.items[0].inlines)) {
        joined += seg.text;
      }
      expect(joined.includes('continued line')).assertTrue();
    });

    it('keepsTaskFlagWithSoftWrapContinuation', 0, () => {
      const document = MarkdownParser.parse('- [ ] task\n  note text');
      const item = document.blocks[0].items[0];
      expect(item.isTask).assertTrue();
      expect(item.checked).assertFalse();
      let joined: string = '';
      for (const seg of MdInlineFlattener.flatten(item.inlines)) {
        joined += seg.text;
      }
      expect(joined.includes('note text')).assertTrue();
    });

    it('doesNotSwallowBlockStartAsContinuation', 0, () => {
      // 续行合并不吞并标题等块起始行。
      const document = MarkdownParser.parse('- item\n# Heading\nmore');
      expect(document.blocks.length).assertEqual(3);
      expect(document.blocks[0].type).assertEqual(MdBlockType.LIST);
      expect(document.blocks[1].type).assertEqual(MdBlockType.HEADING);
      expect(document.blocks[2].type).assertEqual(MdBlockType.PARAGRAPH);
    });

    it('breaksListContinuationAtBlankLine', 0, () => {
      // 空行即列表边界：空行后的普通文本不并入上一项。
      const document = MarkdownParser.parse('- item\n\ncontinued paragraph');
      expect(document.blocks.length).assertEqual(2);
      expect(document.blocks[0].type).assertEqual(MdBlockType.LIST);
      expect(document.blocks[1].type).assertEqual(MdBlockType.PARAGRAPH);
    });

    it('splitsMixedOrderedUnorderedListAtSameIndent', 0, () => {
      // c35cd82：同缩进下有序 ↔ 无序切换必须断开为两个列表块（不得并入上一项）。
      const mixed = MarkdownParser.parse('- a\n- b\n1. c\n2. d');
      expect(mixed.blocks.length).assertEqual(2);
      expect(mixed.blocks[0].type).assertEqual(MdBlockType.LIST);
      expect(mixed.blocks[1].type).assertEqual(MdBlockType.LIST);
      expect(mixed.blocks[0].ordered).assertFalse();
      expect(mixed.blocks[1].ordered).assertTrue();
      expect(mixed.blocks[0].items.length).assertEqual(2);
      expect(mixed.blocks[1].items.length).assertEqual(2);
      // 缩进切换类型（子项）仍归属同一列表，不误拆。
      const nested = MarkdownParser.parse('- a\n  1. nested\n- b');
      expect(nested.blocks.length).assertEqual(1);
      expect(nested.blocks[0].type).assertEqual(MdBlockType.LIST);
    });

    it('parsesFrontmatter', 0, () => {
      const document = MarkdownParser.parse(
        '---\ntitle: My Note\ntags: [a, b]\n---\n\n# Heading\n');
      expect(document.frontmatter.properties.length).assertEqual(2);
      expect(document.frontmatter.properties[0].key).assertEqual('title');
      expect(document.frontmatter.properties[0].value).assertEqual('My Note');
      expect(document.frontmatter.tags.length).assertEqual(2);
      expect(document.blocks.length).assertEqual(1);
      expect(document.title).assertEqual('My Note');
    });

    it('parsesFrontmatterInlineTags', 0, () => {
      const document = MarkdownParser.parse(
        '---\ntags: #知识库 #Obsidian #笔记管理 #实践记录\n---\n\n# Heading\n');
      expect(document.frontmatter.tags.length).assertEqual(4);
      expect(document.frontmatter.tags[0]).assertEqual('知识库');
      expect(document.frontmatter.tags[1]).assertEqual('Obsidian');
      expect(document.frontmatter.tags[2]).assertEqual('笔记管理');
      expect(document.frontmatter.tags[3]).assertEqual('实践记录');
    });

    it('parsesFrontmatterHashListTags', 0, () => {
      const document = MarkdownParser.parse('---\ntags:\n  - #a\n  - b\n---\n');
      expect(document.frontmatter.tags.length).assertEqual(2);
      expect(document.frontmatter.tags[0]).assertEqual('a');
      expect(document.frontmatter.tags[1]).assertEqual('b');
    });

    it('parsesFrontmatterTagsWithoutSpaces', 0, () => {
      const document = MarkdownParser.parse('---\ntags: #知识库#Obsidian#笔记管理\n---\n');
      expect(document.frontmatter.tags.length).assertEqual(3);
      expect(document.frontmatter.tags[0]).assertEqual('知识库');
      expect(document.frontmatter.tags[1]).assertEqual('Obsidian');
      expect(document.frontmatter.tags[2]).assertEqual('笔记管理');
    });

    it('parsesFrontmatterListItemsWithMultipleHashes', 0, () => {
      const document = MarkdownParser.parse('---\ntags:\n  - #a #b\n  - #c#d\n---\n');
      expect(document.frontmatter.tags.length).assertEqual(4);
      expect(document.frontmatter.tags[0]).assertEqual('a');
      expect(document.frontmatter.tags[1]).assertEqual('b');
      expect(document.frontmatter.tags[2]).assertEqual('c');
      expect(document.frontmatter.tags[3]).assertEqual('d');
    });

    it('parsesFrontmatterCommaSeparatedTags', 0, () => {
      const document = MarkdownParser.parse('---\ntags: 知识库, Obsidian，笔记管理\n---\n');
      expect(document.frontmatter.tags.length).assertEqual(3);
      expect(document.frontmatter.tags[0]).assertEqual('知识库');
      expect(document.frontmatter.tags[2]).assertEqual('笔记管理');
    });

    it('parsesThematicBreak', 0, () => {
      const document = MarkdownParser.parse('a\n\n---\n\nb');
      expect(document.blocks[0].type).assertEqual(MdBlockType.PARAGRAPH);
      expect(document.blocks[1].type).assertEqual(MdBlockType.THEMATIC_BREAK);
      expect(document.blocks[2].type).assertEqual(MdBlockType.PARAGRAPH);
    });

    it('parsesTaskMetadata', 0, () => {
      const item = new MdListItem();
      const rest = TaskMetadata.apply(item,
        '写周报 📅 2026-11-09 ⏳ 2026-11-08 ➕ 2026-11-01 🔁 every week ⏫');
      expect(item.dueDate).assertEqual('2026-11-09');
      expect(item.scheduledDate).assertEqual('2026-11-08');
      expect(item.createdDate).assertEqual('2026-11-01');
      expect(item.recurrence).assertEqual('every week');
      expect(item.priority).assertEqual('⏫');
      expect(rest).assertEqual('写周报');
    });

    it('togglesTaskDoneDate', 0, () => {
      const raw = '- [ ] 写周报 📅 2026-11-09';
      const checked = TaskMetadata.toggle(raw, true);
      expect(checked.startsWith('- [x] 写周报 📅 2026-11-09 ✅ ')).assertTrue();
      const unchecked = TaskMetadata.toggle(checked, false);
      expect(unchecked).assertEqual(raw);
    });

    it('togglesOrderedTask', 0, () => {
      const raw = '1. [ ] 任务';
      expect(TaskMetadata.toggle(raw, true).startsWith('1. [x] 任务 ✅ ')).assertTrue();
    });

    it('parsesDataViewTaskQuery', 0, () => {
      const query = DataViewQuery.parse(
        'TASK\nWHERE !completed AND contains(tags, "#task") ' +
        'AND file.name != this.file.name\nGROUP BY file.link');
      expect(query.isTaskQuery()).assertTrue();
      expect(query.requireIncomplete).assertTrue();
      expect(query.requireCompleted).assertFalse();
      expect(query.excludeCurrent).assertTrue();
      expect(query.groupByFile).assertTrue();
      expect(query.requiredTags.length).assertEqual(1);
      expect(query.requiredTags[0]).assertEqual('task');
      expect(query.matches('- [ ] 买菜 #task', false)).assertTrue();
      expect(query.matches('- [x] 买菜 #task', true)).assertFalse();
      expect(query.matches('- [ ] 买菜', false)).assertFalse();
    });

    it('parsesDataViewCompletedAndTextQuery', 0, () => {
      const query = DataViewQuery.parse(
        'TASK\nWHERE completed AND contains(text, "周报")');
      expect(query.requireCompleted).assertTrue();
      expect(query.containsText).assertEqual('周报');
      expect(query.matches('- [x] 写周报', true)).assertTrue();
      expect(query.matches('- [x] 开会', true)).assertFalse();
      expect(query.matches('- [ ] 写周报', false)).assertFalse();
    });

    it('parsesDataViewNonTaskQueryAsCode', 0, () => {
      const query = DataViewQuery.parse('TABLE file.size\nWHERE file.ext = "md"');
      expect(query.isTaskQuery()).assertFalse();
    });

    it('parsesDataViewLiveTableQuery', 0, () => {
      const query = DataViewQuery.parse('TABLE author, tags\nFROM #欢迎\nWHERE contains(tags, "指南")');
      expect(query.isTableQuery()).assertTrue();
      expect(query.live).assertTrue();
      expect(query.parsedOk).assertTrue();
      expect(query.fromTag).assertEqual('欢迎');
      expect(query.tableProps.length).assertEqual(2);
      expect(query.tableProps[0]).assertEqual('author');
      expect(query.tableColumns.length).assertEqual(3);
      expect(query.tableColumns[0]).assertEqual('File');
      expect(query.tableColumns[1]).assertEqual('author');
      expect(query.requiredTags.length).assertEqual(1);
      expect(query.requiredTags[0]).assertEqual('指南');
      expect(query.matchesPage('---\ntags: [欢迎, 指南]\n---\n正文', ['欢迎', '指南'], '欢迎.md', ''))
        .assertTrue();
      expect(query.matchesPage('正文 #欢迎', ['欢迎'], '欢迎.md', '')).assertFalse();
    });

    it('parsesDataViewLiveListQueryFromFolder', 0, () => {
      const query = DataViewQuery.parse('LIST\nFROM "示例"\nWHERE file.name != this.file.name');
      expect(query.isListQuery()).assertTrue();
      expect(query.live).assertTrue();
      expect(query.parsedOk).assertTrue();
      expect(query.fromFolder).assertEqual('示例');
      expect(query.excludeCurrent).assertTrue();
      expect(query.matchesPage('x', [], '示例/a.md', '')).assertTrue();
      expect(query.matchesPage('x', [], '其他/a.md', '')).assertFalse();
      expect(query.matchesPage('x', [], '示例/a.md', '示例/a.md')).assertFalse();
    });

    it('parsesDataViewListWithPropAndInlineFrom', 0, () => {
      const query = DataViewQuery.parse('LIST status FROM #任务');
      expect(query.live).assertTrue();
      expect(query.listProp).assertEqual('status');
      expect(query.fromTag).assertEqual('任务');
    });

    it('parsesDataViewTableWithoutId', 0, () => {
      const query = DataViewQuery.parse('TABLE WITHOUT ID author FROM #x');
      expect(query.withoutId).assertTrue();
      expect(query.tableColumns.length).assertEqual(1);
      expect(query.tableColumns[0]).assertEqual('author');
    });

    it('keepsStaticTableFallbackWithoutFrom', 0, () => {
      const query = DataViewQuery.parse('TABLE\n| a | b |\n| 1 | 2 |');
      expect(query.live).assertFalse();
      expect(query.parsedOk).assertTrue();
      expect(query.tableColumns.length).assertEqual(2);
      expect(query.tableRows.length).assertEqual(1);
      expect(query.tableRows[0][0]).assertEqual('1');
    });

    it('parsesMermaidGraphWithoutCrash', 0, () => {
      const graph = MermaidFlow.parse('graph TD\nA[开始] --> B[处理]\nB --> C[结束]');
      expect(graph.valid).assertTrue();
      expect(graph.nodes.length).assertEqual(3);
      expect(graph.nodes[0].label).assertEqual('开始');
      expect(graph.nodes[1].label).assertEqual('处理');
      expect(graph.edges.length).assertEqual(2);
    });

    it('keepsMermaidInvalidSourceSafe', 0, () => {
      const graph = MermaidFlow.parse('not a graph');
      expect(graph.valid).assertFalse();
      expect(graph.nodes.length).assertEqual(0);
    });

    it('laysOutVerticalMermaidChainCompactlyAndCentered', 0, () => {
      const src = [
        'graph TD',
        'A[安装 Skill] --> B[说"我要写论文"]',
        'B --> C[7轮问答]',
        'C --> D[确定题目/背景/方法/结构]',
        'D --> E[生成 chapters/ 框架]',
        'E --> F[逐章写作]',
        'F --> G[生成图表脚本]',
        'G --> H[自审清单]',
        'H --> I[投稿/提交]'
      ].join('\n');
      const graph = MermaidFlow.parse(src);
      expect(graph.valid).assertTrue();
      expect(graph.nodes.length).assertEqual(9);
      expect(graph.edges.length).assertEqual(8);
      // 9 个纵向节点总高度应紧凑（约 650vp），不应被 nodeWidth 撑到 2000+vp
      expect(graph.graphHeight < 800).assertTrue();
      // 同一纵列中每个节点的中心 X 应完全对齐（垂直箭头直线）
      const center0 = graph.nodes[0].x + graph.nodes[0].nodeWidth / 2;
      for (const node of graph.nodes) {
        const c = node.x + node.nodeWidth / 2;
        expect(Math.abs(c - center0) < 0.5).assertTrue();
      }
    });

    it('separatesParallelMermaidNodesWithoutOverlap', 0, () => {
      const src = 'graph TD\nA[开始] --> B[非常长的左侧节点标签]\nA --> C[非常长的右侧节点标签]';
      const graph = MermaidFlow.parse(src);
      expect(graph.valid).assertTrue();
      const b = graph.nodes[1];
      const c = graph.nodes[2];
      expect(c.x >= b.x + b.nodeWidth).assertTrue();
    });

    it('stripsOuterQuotesButKeepsInnerQuotesInMermaidLabel', 0, () => {
      const src = 'graph LR\nA["外层引号"] --> B[说"我要写论文"]';
      const graph = MermaidFlow.parse(src);
      expect(graph.valid).assertTrue();
      expect(graph.nodes[0].label).assertEqual('外层引号');
      expect(graph.nodes[1].label).assertEqual('说"我要写论文"');
      expect(graph.horizontal).assertTrue();
      expect(graph.nodes[1].x > graph.nodes[0].x + graph.nodes[0].nodeWidth).assertTrue();
    });

    it('parsesMermaidStadiumNodesWithQuotesAndParens', 0, () => {
      const src = [
        'graph TD',
        'S(["开始"]) --> A([步骤一])',
        'A --> B(["阶段 (v1)"])',
        'B --> C([说"完成"])',
        'C --> D((结束))'
      ].join('\n');
      const graph = MermaidFlow.parse(src);
      expect(graph.valid).assertTrue();
      expect(graph.nodes.length).assertEqual(5);
      expect(graph.nodes[0].label).assertEqual('开始');
      expect(graph.nodes[0].shape).assertEqual('rounded');
      expect(graph.nodes[1].label).assertEqual('步骤一');
      expect(graph.nodes[2].label).assertEqual('阶段 (v1)');
      expect(graph.nodes[3].label).assertEqual('说"完成"');
      expect(graph.nodes[4].label).assertEqual('结束');
      expect(graph.nodes[4].shape).assertEqual('circle');
    });

    it('rendersMathToPlainText', 0, () => {
      expect(MathRenderer.toPlain('a^2 + b^2 = c^2')).assertEqual('a² + b² = c²');
      expect(MathRenderer.toPlain('\\frac{1}{2}')).assertEqual('(1)/(2)');
      expect(MathRenderer.toPlain('\\sqrt{x}')).assertEqual('√(x)');
      expect(MathRenderer.toPlain('\\alpha + \\beta')).assertEqual('α + β');
    });

    it('flattensInlineMath', 0, () => {
      const document = MarkdownParser.parse('inline $x^2$ here');
      const segments = MdInlineFlattener.flatten(document.blocks[0].inlines);
      expect(segments[1].text).assertEqual('x²');
    });

    it('parsesMathBlockFirstLineContent', 0, () => {
      // 开栏 $$ 与内容同行：首行内容不得被吞。
      const document = MarkdownParser.parse('$$x = 1\ny = 2$$');
      expect(document.blocks[0].type).assertEqual(MdBlockType.MATH);
      expect(document.blocks[0].rawContent).assertEqual('x = 1\ny = 2');

      // 单行块 $$...$$ 保持原行为。
      const single = MarkdownParser.parse('$$x = 1$$');
      expect(single.blocks[0].type).assertEqual(MdBlockType.MATH);
      expect(single.blocks[0].rawContent).assertEqual('x = 1');
    });

    it('keepsFrontmatterKeysAfterListProperty', 0, () => {
      const document = MarkdownParser.parse(
        '---\nstatus: 进行中\ntags:\n  - 功能验证\ndue: 2026-11-20\n---\n\n# 标题');
      const properties = document.frontmatter.properties;
      expect(properties.length).assertEqual(3);
      expect(properties[0].key).assertEqual('status');
      expect(properties[1].key).assertEqual('tags');
      expect(properties[2].key).assertEqual('due');
      expect(properties[2].value).assertEqual('2026-11-20');
    });

    it('recordsBlankLinesBeforeBlocks', 0, () => {
      const docSingleBlank = MarkdownParser.parse('第一段\n\n第二段');
      expect(docSingleBlank.blocks.length).assertEqual(2);
      expect(docSingleBlank.blocks[0].blankLinesBefore).assertEqual(0);
      expect(docSingleBlank.blocks[1].blankLinesBefore).assertEqual(1);

      const docMultiBlank = MarkdownParser.parse('第一段\n   \n\t\n\n第二段');
      expect(docMultiBlank.blocks.length).assertEqual(2);
      expect(docMultiBlank.blocks[1].blankLinesBefore).assertEqual(3);

      const docSoftWrap = MarkdownParser.parse('同段第一行\n同段第二行\n\n下一段');
      expect(docSoftWrap.blocks.length).assertEqual(2);
      expect(docSoftWrap.blocks[0].type).assertEqual(MdBlockType.PARAGRAPH);
      expect(docSoftWrap.blocks[0].rawContent).assertEqual('同段第一行\n同段第二行');
      expect(docSoftWrap.blocks[1].blankLinesBefore).assertEqual(1);

      const docListAndHeading = MarkdownParser.parse('- item 1\n\n\n段落\n\n标题\n===');
      expect(docListAndHeading.blocks.length).assertEqual(3);
      expect(docListAndHeading.blocks[0].type).assertEqual(MdBlockType.LIST);
      expect(docListAndHeading.blocks[1].type).assertEqual(MdBlockType.PARAGRAPH);
      expect(docListAndHeading.blocks[1].blankLinesBefore).assertEqual(2);
      expect(docListAndHeading.blocks[2].type).assertEqual(MdBlockType.HEADING);
      expect(docListAndHeading.blocks[2].blankLinesBefore).assertEqual(1);
    });

    it('computesCollapsedBlockSpacingAndHeadingProximity', 0, () => {
      const doc = MarkdownParser.parse(
        '# H1\n\n第一段\n\n第二段\n\n\n第三段\n\n\n\n\n\n第四段\n\n# H1B\n## H2\n正文\n- 列表\n\n```ts\nconst a = 1;\n```\n\n尾段');
      const blocks = doc.blocks;
      expect(blocks.length).assertEqual(11);

      // 首块：无 frontmatter 为 0，有 frontmatter 为 14。
      expect(MdBlockSpacing.topGap(null, blocks[0], 16, false)).assertEqual(0);
      expect(MdBlockSpacing.topGap(null, blocks[0], 16, true)).assertEqual(14);

      // H1 -> P：标题紧密领起正文 = 8vp。
      expect(MdBlockSpacing.topGap(blocks[0], blocks[1], 16)).assertEqual(8);
      // P -> P（1 空行）：标准段距 12vp。
      expect(MdBlockSpacing.topGap(blocks[1], blocks[2], 16)).assertEqual(12);
      // P -> P（2 空行）：额外 +1 个段距 = 24vp。
      expect(MdBlockSpacing.topGap(blocks[2], blocks[3], 16)).assertEqual(24);
      // P -> P（5 空行）：上限封顶（+2 个段距）= 36vp。
      expect(MdBlockSpacing.topGap(blocks[3], blocks[4], 16)).assertEqual(36);
      // P -> H1：标题上距占主导 = 20vp。
      expect(MdBlockSpacing.topGap(blocks[4], blocks[5], 16)).assertEqual(20);
      // H1 -> H2：连续标题不过大 = 12vp。
      expect(MdBlockSpacing.topGap(blocks[5], blocks[6], 16)).assertEqual(12);
      // H2 -> P：8vp。
      expect(MdBlockSpacing.topGap(blocks[6], blocks[7], 16)).assertEqual(8);
      // 紧贴的 P -> LIST = 6vp，空行隔开的 P -> LIST = 12vp，LIST -> P/CODE = 12vp。
      expect(MdBlockSpacing.topGap(blocks[7], blocks[8], 16)).assertEqual(6);
      expect(MdBlockSpacing.topGap(blocks[8], blocks[9], 16)).assertEqual(12);
      expect(MdBlockSpacing.topGap(blocks[9], blocks[10], 16)).assertEqual(12);
      const pAfterListDoc = MarkdownParser.parse('段\n\n- 项1\n\n段');
      expect(MdBlockSpacing.topGap(pAfterListDoc.blocks[0], pAfterListDoc.blocks[1], 16)).assertEqual(12);
      expect(MdBlockSpacing.topGap(pAfterListDoc.blocks[1], pAfterListDoc.blocks[2], 16)).assertEqual(12);
      // P -> CODE 与 CODE -> P 对称。
      const pCodeP = MarkdownParser.parse('前\n\n```\ncode\n```\n\n后');
      expect(MdBlockSpacing.topGap(pCodeP.blocks[0], pCodeP.blocks[1], 16)).assertEqual(12);
      expect(MdBlockSpacing.topGap(pCodeP.blocks[1], pCodeP.blocks[2], 16)).assertEqual(12);

      // 随字号等比缩放（20sp 下 P->P = 15）。
      expect(MdBlockSpacing.topGap(blocks[1], blocks[2], 20)).assertEqual(15);
    });

    it('treatsPureBrHtmlAsLightweightSpacer', 0, () => {
      expect(MdBlockSpacing.pureBreakCount('<br>')).assertEqual(1);
      expect(MdBlockSpacing.pureBreakCount('<br/>')).assertEqual(1);
      expect(MdBlockSpacing.pureBreakCount('  <BR />  ')).assertEqual(1);
      expect(MdBlockSpacing.pureBreakCount('<br/>\n<br/>')).assertEqual(2);
      expect(MdBlockSpacing.pureBreakCount('<br/><br/>')).assertEqual(2);
      expect(MdBlockSpacing.pureBreakCount('<br/> text')).assertEqual(0);
      expect(MdBlockSpacing.pureBreakCount('<div><br/></div>')).assertEqual(0);
      expect(MdBlockSpacing.pureBreakCount('')).assertEqual(0);

      expect(MdBlockSpacing.breakSpacerHeight(1, 16)).assertEqual(18);
      expect(MdBlockSpacing.breakSpacerHeight(2, 16)).assertEqual(36);
      // 上限 6 行封顶。
      expect(MdBlockSpacing.breakSpacerHeight(10, 16)).assertEqual(108);

      const doc = MarkdownParser.parse('第一段\n\n<br/>\n\n第二段');
      expect(doc.blocks.length).assertEqual(3);
      expect(doc.blocks[1].type).assertEqual(MdBlockType.HTML);
      expect(MdBlockSpacing.isPureBreakBlock(doc.blocks[1])).assertTrue();
      // 纯 <br/> 块前后 topGap 均为 0，不叠加双倍段距。
      expect(MdBlockSpacing.topGap(doc.blocks[0], doc.blocks[1], 16)).assertEqual(0);
      expect(MdBlockSpacing.topGap(doc.blocks[1], doc.blocks[2], 16)).assertEqual(0);
    });

    it('parsesEmptyListItemsAndPreservesSpaces', 0, () => {
      // 空列表项 `- ` / `-` / `1. ` 必须解析为 LIST，不得退化为字面 `-` 段落。
      const emptyBullets = MarkdownParser.parse('- \n-\n\n正文\n\n1. ');
      expect(emptyBullets.blocks.length).assertEqual(3);
      expect(emptyBullets.blocks[0].type).assertEqual(MdBlockType.LIST);
      expect(emptyBullets.blocks[0].items.length).assertEqual(2);
      expect(emptyBullets.blocks[1].type).assertEqual(MdBlockType.PARAGRAPH);
      expect(emptyBullets.blocks[2].type).assertEqual(MdBlockType.LIST);
      expect(emptyBullets.blocks[2].ordered).assertTrue();
      expect(emptyBullets.blocks[2].items.length).assertEqual(1);

      // 段落行首/行内空格与列表/引用引导空格之后的多余空格必须保留。
      const spaced = MarkdownParser.parse('  前导空格  中间空格\n\n-   多项空格\n\n>   引用多空格');
      expect(spaced.blocks.length).assertEqual(3);
      expect(spaced.blocks[0].inlines[0].text).assertEqual('  前导空格  中间空格');
      expect(spaced.blocks[1].items[0].inlines[0].text).assertEqual('  多项空格');
      expect(spaced.blocks[2].inlines[0].text).assertEqual('  引用多空格');
    });

    it('doesNotHangOnListMarkerWithUnicodeWhitespace', 0, () => {
      // 回归测试（Nova 14 真机 OOM 根因）：`-` / `1.` 后接 NBSP(\u00A0) 或全角空格(\u3000) 时，
      // isListItem 与 parseList 必须一致按普通段落消费，不得死循环分配内存。
      const md: string = '-\u00A0不换行空格列表\n1.\u3000全角空格有序\n-\n*\tTab 列表\n\n> 正文';
      const doc = MarkdownParser.parse(md);
      expect(doc.blocks.length >= 3).assertTrue();
      expect(doc.blocks[0].type).assertEqual(MdBlockType.PARAGRAPH);
    });

    it('parsesSeededAdversarialCorpusWithoutHangOrThrow', 0, () => {
      // 对抗性语料回归（2026-12-12 复盘）：解析器消费不可信输入（真机输入法可产
      // NBSP/全角空白等 Unicode 变体），手写用例覆盖不到的组合由固定种子语料兜底。
      // 不变量：① 解析必须有限步内完成且不抛异常（步进不变量兜底）；② 同种子两次
      // 运行结果一致（防解析器实例状态泄漏导致的非确定性）。
      const rand: SeedRandom = new SeedRandom(20261212);
      let parsedBlocks: number = 0;
      for (let docIndex = 0; docIndex < 120; docIndex++) {
        const doc = MarkdownParser.parse(buildAdversarialDoc(rand, 40));
        expect(doc.blocks.length >= 1).assertTrue();
        parsedBlocks += doc.blocks.length;
      }
      expect(parsedBlocks >= 120).assertTrue();
      const rerun: SeedRandom = new SeedRandom(20261212);
      let rerunBlocks: number = 0;
      for (let rerunIndex = 0; rerunIndex < 120; rerunIndex++) {
        rerunBlocks += MarkdownParser.parse(buildAdversarialDoc(rerun, 40)).blocks.length;
      }
      expect(rerunBlocks).assertEqual(parsedBlocks);
    });

    it('parsesLargeDocumentsWithinLooseTimeBudget', 0, () => {
      // 解析性能基线（2026-12-12 复盘后续）：VaultViewModel 在 UI 线程同步调用
      // MarkdownParser.parse 共 22 处，大文档打开存在 jank 风险。本用例建立
      // 10KB/200KB/600KB 三档耗时基线：断言只防 O(n²)/死循环级回归（宽松上界），
      // 真实基线数值以 console.info 输出记录于 DEVELOPMENT.md，为后续是否
      // TaskPool 卸载提供决策依据（红线 7：不为假问题引入机制）。
      const unit: string = '# 标题\n\n- 列表项甲\n- 列表项乙\n  - 嵌套项\n\n' +
        '正文段落 **加粗** [[双链]] #tag 与行内 `code`。\n\n> 引用一行\n\n' +
        '|a|b|\n|---|---|\n|1|2|\n\n```ts\nconst x: number = 1;\n```\n\n---\n\n';
      const smallDoc: string = buildRepeatedDoc(unit, 80);      // ~10KB
      const mediumDoc: string = buildRepeatedDoc(unit, 1600);   // ~200KB
      const largeDoc: string = buildRepeatedDoc(unit, 4800);    // ~600KB
      const t0: number = Date.now();
      const smallParsed = MarkdownParser.parse(smallDoc);
      const smallMs: number = Date.now() - t0;
      const t1: number = Date.now();
      const mediumParsed = MarkdownParser.parse(mediumDoc);
      const mediumMs: number = Date.now() - t1;
      const t2: number = Date.now();
      const largeParsed = MarkdownParser.parse(largeDoc);
      const largeMs: number = Date.now() - t2;
      // 块数随规模近似线性增长（健全性）。
      expect(smallParsed.blocks.length > 0).assertTrue();
      expect(mediumParsed.blocks.length > smallParsed.blocks.length).assertTrue();
      expect(largeParsed.blocks.length > mediumParsed.blocks.length).assertTrue();
      // 宽松上界：600KB 文档 15s 内必须完成（只拦病态回归，不卡 CI 抖动）。
      expect(largeMs < 15000).assertTrue();
      // 近似线性判定：600KB 耗时不应超 200KB 的 10 倍（2s 地板防 Date.now 抖动误杀）。
      expect(largeMs < Math.max(mediumMs * 10, 2000)).assertTrue();
      console.info(`parse baseline: small=${smallMs}ms medium=${mediumMs}ms large=${largeMs}ms`);
    });

    it('scalesBlockTopGapWithParagraphSpacingMultiplier', 0, () => {
      const doc = MarkdownParser.parse('第一段\n\n第二段\n\n<br/>\n\n第三段');
      expect(MdBlockSpacing.topGap(doc.blocks[0], doc.blocks[1], 16, false, 1.5)).assertEqual(18);
      expect(MdBlockSpacing.topGap(doc.blocks[0], doc.blocks[1], 16, false, 0.5)).assertEqual(6);
      // 钳制到 0.5..2.0 且纯 <br/> 仍保持 0。
      expect(MdBlockSpacing.topGap(doc.blocks[0], doc.blocks[1], 16, false, 3.0)).assertEqual(24);
      expect(MdBlockSpacing.topGap(doc.blocks[1], doc.blocks[2], 16, false, 1.5)).assertEqual(0);
    });

    it('fitsHrMetricsWithinNarrowAndLargeScreens', 0, () => {
      // 窄屏（320vp，用户正文字号 28fp）必须缩放字号与负字距，确保 20 个 ─ 不折行。
      const phone: HrLineMetrics = WysiwygTriggers.computeHrMetrics(28, 320);
      expect(phone.fontSize <= 14).assertTrue();
      expect(phone.letterSpacing < 0).assertTrue();
      const approxWidth: number = WysiwygTriggers.HR_DISPLAY.length * phone.fontSize +
        (WysiwygTriggers.HR_DISPLAY.length - 1) * phone.letterSpacing;
      expect(approxWidth < 304).assertTrue();

      // 宽屏（900vp，正文字号 16fp）保持 16fp 正常线高视觉。
      const tablet: HrLineMetrics = WysiwygTriggers.computeHrMetrics(16, 900);
      expect(tablet.fontSize).assertEqual(16);
    });

    it('parsesCalloutWithAlignedDisplayMathBlock', 0, () => {
      const md: string =
        '> [!info]- 点击查看解析\n' +
        '> 解 $12a^2x^3+6abx^2y-15acx^2$ 即有\n' +
        '> $$\n' +
        '> \\begin{aligned}\n' +
        '> &12a^2x^3+6abx^2y-15acx^2\\\\\n' +
        '> =&3ax^2\\cdot4ax+3ax^2\\cdot2by+3ax^2\\cdot(-5c)\\\\\n' +
        '> =&3ax^2(4ax+2by-5c)\n' +
        '> \\end{aligned}\n' +
        '> $$';
      const doc = MarkdownParser.parse(md);
      expect(doc.blocks.length).assertEqual(1);
      const co = doc.blocks[0];
      expect(co.type).assertEqual(MdBlockType.CALLOUT);
      expect(co.calloutFolded).assertTrue();
      expect(co.children.length).assertEqual(2);
      expect(co.children[0].type).assertEqual(MdBlockType.PARAGRAPH);
      expect(co.children[1].type).assertEqual(MdBlockType.MATH);
      const plain: string = MathRenderer.toPlain(co.children[1].rawContent);
      expect(plain.includes('aligned')).assertFalse();
      expect(plain.includes('&')).assertFalse();
      expect(plain.includes('12a²x³+6abx²y-15acx²')).assertTrue();
      expect(plain.includes('=3ax²·4ax+3ax²·2by+3ax²·(-5c)')).assertTrue();
      expect(plain.includes('=3ax²(4ax+2by-5c)')).assertTrue();
    });

    it('rendersMathAlignedWithSingleBackslashLineBreak', 0, () => {
      const latex: string = '\\begin{aligned}\n&12a^2x^3\\\n=&3ax^2(4ax)\n\\end{aligned}';
      const plain: string = MathRenderer.toPlain(latex);
      expect(plain).assertEqual('12a²x³\n=3ax²(4ax)');
    });

    it('parsesInlineDoubleDollarMathWithoutStrayDollar', 0, () => {
      const doc = MarkdownParser.parse('前文 $$a^2+b^2$$ 后文');
      expect(doc.blocks.length).assertEqual(1);
      expect(doc.blocks[0].inlines.length).assertEqual(3);
      expect(doc.blocks[0].inlines[1].type).assertEqual(MdInlineType.MATH);
      expect(doc.blocks[0].inlines[1].text).assertEqual('a^2+b^2');
    });

    it('parsesAndRoundTripsListItemHeadings', 0, () => {
      const md: string = '- ## 今日计划\n1. ### 步骤一\n- [ ] ## 重要任务';
      const doc = MarkdownParser.parse(md);
      expect(doc.blocks.length).assertEqual(3);
      expect(doc.blocks[0].ordered).assertFalse();
      expect(doc.blocks[0].items.length).assertEqual(1);
      expect(doc.blocks[0].items[0].headingLevel).assertEqual(2);
      expect(doc.blocks[0].items[0].inlines[0].text).assertEqual('今日计划');
      expect(doc.blocks[1].ordered).assertTrue();
      expect(doc.blocks[1].items.length).assertEqual(1);
      expect(doc.blocks[1].items[0].ordinal).assertEqual(1);
      expect(doc.blocks[1].items[0].headingLevel).assertEqual(3);
      expect(doc.blocks[1].items[0].inlines[0].text).assertEqual('步骤一');
      expect(doc.blocks[2].ordered).assertFalse();
      expect(doc.blocks[2].items.length).assertEqual(1);
      expect(doc.blocks[2].items[0].isTask).assertTrue();
      expect(doc.blocks[2].items[0].headingLevel).assertEqual(2);
      expect(doc.blocks[2].items[0].inlines[0].text).assertEqual('重要任务');

      const wDoc: WysiwygDocument = WysiwygCodec.parse(md);
      expect(wDoc.paragraphs.length).assertEqual(3);
      expect(wDoc.paragraphs[0].kind).assertEqual(WysiwygBlockKind.BULLET);
      expect(wDoc.paragraphs[0].level).assertEqual(2);
      expect(wDoc.paragraphs[1].kind).assertEqual(WysiwygBlockKind.ORDERED);
      expect(wDoc.paragraphs[1].level).assertEqual(3);
      expect(wDoc.paragraphs[2].kind).assertEqual(WysiwygBlockKind.TASK);
      expect(wDoc.paragraphs[2].level).assertEqual(2);
      expect(WysiwygCodec.serialize(wDoc)).assertEqual(md);
    });

    it('roundTripsCalloutDisplayMathWithoutEscapingDollars', 0, () => {
      const md: string =
        '> [!info]- 点击查看解析\n' +
        '> $$\n' +
        '> \\begin{aligned}\n' +
        '> f(x) &= x^2 \\\\\n' +
        '> &= a * b\n' +
        '> \\end{aligned}\n' +
        '> $$';
      const wDoc: WysiwygDocument = WysiwygCodec.parse(md);
      const serialized: string = WysiwygCodec.serialize(wDoc);
      expect(serialized.includes('\\$\\$')).assertFalse();
      expect(serialized.includes('> $$')).assertTrue();
      expect(serialized.includes('f(x) &= x^2 \\\\')).assertTrue();
      expect(serialized.includes('&= a * b')).assertTrue();
      const reparsed = MarkdownParser.parse(serialized);
      expect(reparsed.blocks.length).assertEqual(1);
      expect(reparsed.blocks[0].type).assertEqual(MdBlockType.CALLOUT);
      expect(reparsed.blocks[0].children.length).assertEqual(1);
      expect(reparsed.blocks[0].children[0].type).assertEqual(MdBlockType.MATH);
    });

    it('roundTripsNumberedHeadingWithoutEscapingDot', 0, () => {
      const md: string = '## 1. Callout 标题\n\n### 2) 小节';
      const wDoc: WysiwygDocument = WysiwygCodec.parse(md);
      const serialized: string = WysiwygCodec.serialize(wDoc);
      expect(serialized).assertEqual(md);
      expect(serialized.includes('1\\.')).assertFalse();
      expect(serialized.includes('2\\)')).assertFalse();
    });

    it('matchesInlineTriggersWithoutLoopingOnSimpleReplacement', 0, () => {
      const samples: string[] = [
        '**bold**',
        '*italic*',
        '~~strike~~',
        '==highlight==',
        '`code`',
        '[[note]]',
        '[title](https://example.com)'
      ];
      for (let i: number = 0; i < samples.length; i++) {
        const s: string = samples[i];
        const trig = WysiwygTriggers.matchInlineSyntax(s);
        expect(trig !== null).assertTrue();
        if (trig !== null) {
          const replaced: string =
            `${s.substring(0, trig.startOffset)}${trig.text}${trig.trailingChar}${s.substring(trig.endOffset)}`;
          expect(WysiwygTriggers.matchInlineSyntax(replaced) === null).assertTrue();
        }
      }
      // #tag + 空格是文本不动点（仅替换 Span 样式，纯文本仍为 "#tag "）：
      // 这正是引擎必须用 programmaticDepth / runProgrammaticMutation 拦截同步重入的原因。
      const tagSample: string = '#tag ';
      const tagTrig = WysiwygTriggers.matchInlineSyntax(tagSample);
      expect(tagTrig !== null).assertTrue();
      if (tagTrig !== null) {
        const replacedTag: string =
          `${tagSample.substring(0, tagTrig.startOffset)}${tagTrig.text}${tagTrig.trailingChar}` +
          `${tagSample.substring(tagTrig.endOffset)}`;
        expect(replacedTag).assertEqual(tagSample);
        expect(WysiwygTriggers.matchInlineSyntax(replacedTag) !== null).assertTrue();
      }
    });

    it('terminatesRepeatedInlineTriggerMatchingOnNestedDelimiters', 0, () => {
      const adversarial: string[] = ['**a****', '~~a~~~~', '==a====', '[[[[a]]]]', '***a***'];
      for (let i: number = 0; i < adversarial.length; i++) {
        let cur: string = adversarial[i];
        let steps: number = 0;
        while (steps < 16) {
          const trig = WysiwygTriggers.matchInlineSyntax(cur);
          if (trig === null) {
            break;
          }
          const next: string =
            `${cur.substring(0, trig.startOffset)}${trig.text}${trig.trailingChar}${cur.substring(trig.endOffset)}`;
          expect(next.length < cur.length).assertTrue();
          cur = next;
          steps++;
        }
        expect(steps < 16).assertTrue();
      }
    });

    it('keepsIntrawordStarMultiplicationAndPreservesCjkAndNestedEmphasis', 0, () => {
      // 词内/算式单星号必须保持纯文本（不得把 2*3*4 吃成斜体 234）
      const literalCases: string[] = ['2*3*4', '1920*1080*60', 'a*b*c', 'foo*bar*baz'];
      for (const sample of literalCases) {
        const doc = MarkdownParser.parse(sample);
        expect(doc.blocks.length).assertEqual(1);
        expect(doc.blocks[0].inlines.length).assertEqual(1);
        expect(doc.blocks[0].inlines[0].type).assertEqual(MdInlineType.TEXT);
        expect(doc.blocks[0].inlines[0].text).assertEqual(sample);
      }
      // 粗体包裹算式：外层粗体保留，内层 2*3*4 不误成斜体
      const boldMath = MarkdownParser.parse('**2*3*4**');
      expect(boldMath.blocks[0].inlines[0].type).assertEqual(MdInlineType.STRONG);
      expect(boldMath.blocks[0].inlines[0].children[0].type).assertEqual(MdInlineType.TEXT);
      expect(boldMath.blocks[0].inlines[0].children[0].text).assertEqual('2*3*4');
      // 斜体包裹算式：findMarkerEnd 跳过词内 *，匹配最外层闭合
      const italicMath = MarkdownParser.parse('*2*3*4*');
      expect(italicMath.blocks[0].inlines[0].type).assertEqual(MdInlineType.EMPHASIS);
      expect(italicMath.blocks[0].inlines[0].children[0].type).assertEqual(MdInlineType.TEXT);
      expect(italicMath.blocks[0].inlines[0].children[0].text).assertEqual('2*3*4');
      // 中文无空格斜体与 ** 词内粗体不得受影响
      const cjkEm = MarkdownParser.parse('中文*强调*中文');
      expect(cjkEm.blocks[0].inlines.some((n) => n.type === MdInlineType.EMPHASIS)).assertTrue();
      const boldWord = MarkdownParser.parse('**BoldWord**N**ormalWord**');
      expect(boldWord.blocks[0].inlines.filter((n) => n.type === MdInlineType.STRONG).length).assertEqual(2);
    });

    it('splitsCodeTokensByLinePreservingMultilineCommentsStringsEmptyLinesAndCrlf', 0, () => {
      // 空串返回空数组
      expect(CodeHighlighter.tokenizeLines('').length).assertEqual(0);
      // 单行
      const single = CodeHighlighter.tokenizeLines('const x = 1;', 'ts');
      expect(single.length).assertEqual(1);
      expect(single[0][0].kind).assertEqual(CodeTokenKind.KEYWORD);
      // 空行与末尾换行均保持连续逻辑行号（CRLF 不得残留 \r）
      const withBlanks = CodeHighlighter.tokenizeLines('a\r\n\r\nb\r\n', 'ts');
      expect(withBlanks.length).assertEqual(4);
      expect(withBlanks[0][0].text).assertEqual('a');
      expect(withBlanks[1].length).assertEqual(0);
      expect(withBlanks[2][0].text).assertEqual('b');
      expect(withBlanks[3].length).assertEqual(0);
      // 跨行块注释：第二、三行必须依然保持 COMMENT 着色
      const multiComment = CodeHighlighter.tokenizeLines('/* line1\nline2\nline3 */', 'ts');
      expect(multiComment.length).assertEqual(3);
      expect(multiComment[0][0].kind).assertEqual(CodeTokenKind.COMMENT);
      expect(multiComment[1][0].kind).assertEqual(CodeTokenKind.COMMENT);
      expect(multiComment[1][0].text).assertEqual('line2');
      expect(multiComment[2][0].kind).assertEqual(CodeTokenKind.COMMENT);
      // 跨行模板字符串：第二行保持 STRING 着色
      const multiStr = CodeHighlighter.tokenizeLines('const s = `first\nsecond`;', 'ts');
      expect(multiStr.length).assertEqual(2);
      expect(multiStr[1][0].kind).assertEqual(CodeTokenKind.STRING);
      expect(multiStr[1][0].text).assertEqual('second`');
      // 120 行超大计数连续无丢失
      const many: string[] = [];
      for (let i: number = 1; i <= 120; i++) {
        many.push(`line_${i}`);
      }
      const manyLines = CodeHighlighter.tokenizeLines(many.join('\n'), 'txt');
      expect(manyLines.length).assertEqual(120);
      expect(manyLines[119][0].text).assertEqual('line_120');

      // 极端奇葩代码：emoji/ZWJ/制表符/连续空行/未闭合块注释/未闭合模板串/420 行超上限
      const weird: string = '\tconst x = "🚀👨‍👩‍👧‍👦";   \r\n\r\n\r\n/* unclosed\nstill comment\n`unclosed';
      const weirdLines = CodeHighlighter.tokenizeLines(weird, 'ts');
      expect(weirdLines.length).assertEqual(6);
      expect(weirdLines[1].length).assertEqual(0);
      expect(weirdLines[2].length).assertEqual(0);
      expect(weirdLines[3][0].kind).assertEqual(CodeTokenKind.COMMENT);
      expect(weirdLines[4][0].kind).assertEqual(CodeTokenKind.COMMENT);
      expect(weirdLines[5][0].kind).assertEqual(CodeTokenKind.COMMENT);
      const huge: string[] = [];
      for (let i: number = 1; i <= 420; i++) {
        huge.push(`log_${i}`);
      }
      expect(CodeHighlighter.tokenizeLines(huge.join('\n'), 'log').length).assertEqual(420);
    });

    it('buildsAlignedGutterTextForSoftWrapsBlankLinesUtf8AndUtf16Offsets', 0, () => {
      expect(CodeHighlighter.buildGutterText('', [], 1)).assertEqual('');
      expect(CodeHighlighter.countLogicalLines('')).assertEqual(0);
      expect(CodeHighlighter.countLogicalLines('a\n\nb')).assertEqual(3);

      // UTF-16 口径：行 0 折成 2 条视觉行，紧接 2 个空行，再接最后一行
      const sample: string = 'abcdef\n\n\nxyz';
      const utf16Ranges: CodeLineRange[] = [
        new CodeLineRange(0, 3),   // "abc" -> 1
        new CodeLineRange(3, 7),   // "def\n" -> ""
        new CodeLineRange(7, 8),   // "\n" -> 2
        new CodeLineRange(8, 9),   // "\n" -> 3
        new CodeLineRange(9, 12)   // "xyz" -> 4
      ];
      expect(CodeHighlighter.buildGutterText(sample, utf16Ranges, 1)).assertEqual('1\n\n2\n3\n4');
      expect(CodeHighlighter.buildGutterText(sample, utf16Ranges, 10)).assertEqual('10\n\n11\n12\n13');

      // UTF-8 口径（含中文 + ZWJ 家庭 Emoji）：自动识别并无损映射字节偏移
      const cjkEmoji: string = '🚀中文\n第二行\n末';
      // UTF-8 字节: 🚀(4)+中(3)+文(3)+\n(1)=11; 第(3)+二(3)+行(3)+\n(1)=10 -> 21; 末(3) -> 24
      expect(CodeHighlighter.utf8ByteLength(cjkEmoji)).assertEqual(24);
      const utf8Ranges: CodeLineRange[] = [
        new CodeLineRange(0, 7),    // "🚀中" -> 1
        new CodeLineRange(7, 11),   // "文\n" -> ""
        new CodeLineRange(11, 21),  // "第二行\n" -> 2
        new CodeLineRange(21, 24)   // "末" -> 3
      ];
      expect(CodeHighlighter.buildGutterText(cjkEmoji, utf8Ranges, 1)).assertEqual('1\n\n2\n3');
      // 仅含单行的 \n 不在 endIndex 的兼容场景（start=7 之前仍为 \n）
      const noNlEnd: CodeLineRange[] = [
        new CodeLineRange(0, 3),    // "abc" -> 1
        new CodeLineRange(3, 6),    // "def" -> ""
        new CodeLineRange(7, 7),    // "" (after \n) -> 2
        new CodeLineRange(8, 8),    // "" (after \n) -> 3
        new CodeLineRange(9, 12)    // "xyz" -> 4
      ];
      expect(CodeHighlighter.buildGutterText(sample, noNlEnd, 1)).assertEqual('1\n\n2\n3\n4');
    });
  });
}
