import { describe, it, expect } from '@ohos/hypium';
import { MdBlock, MdBlockType, MdInline, MdInlineType } from '@ohos/domain';
import {
  MAX_SHARE_CODE_VISUAL_LINES,
  MAX_SHARE_PARAGRAPH_CHARS,
  SHARE_CODE_WRAP_CHARS,
  splitOversizedBlocks
} from '../main/ets/view/design/ShareBlockSplitter';

export default function shareBlockSplitterTest() {
  describe('ShareBlockSplitterTest', () => {
    it('keepsNormalBlocksUnchanged', 0, () => {
      const h: MdBlock = new MdBlock();
      h.type = MdBlockType.HEADING;
      h.level = 1;
      const c: MdBlock = new MdBlock();
      c.type = MdBlockType.CODE;
      c.rawContent = 'const a = 1;\nconst b = 2;';
      const out: MdBlock[] = splitOversizedBlocks([h, c]);
      expect(out.length).assertEqual(2);
      expect(out[0]).assertEqual(h);
      expect(out[1]).assertEqual(c);
    });

    it('splitsGiantCodeBlockByVisualLines', 0, () => {
      const lines: string[] = [];
      for (let i = 1; i <= 50; i++) {
        lines.push(`const line_${i}: string = 'long content for wrapping test #${i}';`);
      }
      const c: MdBlock = new MdBlock();
      c.type = MdBlockType.CODE;
      c.lang = 'typescript';
      c.rawContent = lines.join('\n');
      const out: MdBlock[] = splitOversizedBlocks([c]);
      expect(out.length >= 6).assertTrue();
      let expectedStart: number = 1;
      for (const b of out) {
        expect(b.lang).assertEqual('typescript');
        expect(b.codeLineStart).assertEqual(expectedStart);
        const chunkLines: string[] = b.rawContent.split('\n');
        let visual: number = 0;
        for (const ln of chunkLines) {
          visual += Math.max(1, Math.ceil(ln.length / SHARE_CODE_WRAP_CHARS));
        }
        expect(visual <= MAX_SHARE_CODE_VISUAL_LINES).assertTrue();
        expectedStart += chunkLines.length;
      }
      expect(expectedStart).assertEqual(51);
      expect(out.map((b: MdBlock): string => b.rawContent).join('\n')).assertEqual(c.rawContent);
    });

    it('splitsGiantParagraphPreservingAllText', 0, () => {
      const inline: MdInline = new MdInline();
      inline.type = MdInlineType.TEXT;
      const sentence: string = '这是一段用于测试超长段落自动切片的长文本。 ';
      let full: string = '';
      while (full.length <= MAX_SHARE_PARAGRAPH_CHARS * 2 + 100) {
        full += sentence;
      }
      inline.text = full;
      const p: MdBlock = new MdBlock();
      p.type = MdBlockType.PARAGRAPH;
      p.inlines = [inline];
      const out: MdBlock[] = splitOversizedBlocks([p]);
      expect(out.length >= 3).assertTrue();
      let rebuilt: string = '';
      for (const b of out) {
        expect(b.type).assertEqual(MdBlockType.PARAGRAPH);
        expect(b.rawContent.length <= MAX_SHARE_PARAGRAPH_CHARS).assertTrue();
        rebuilt += b.rawContent;
      }
      expect(rebuilt).assertEqual(full);
    });

    it('handlesEmptyInput', 0, () => {
      expect(splitOversizedBlocks([]).length).assertEqual(0);
    });

    it('preservesNonDefaultCodeLineStartAcrossChunks', 0, () => {
      const lines: string[] = [];
      for (let i = 1; i <= 25; i++) {
        lines.push(`const v_${i} = 'xxxxxxxxxxxxxxxxxxxx';`);
      }
      const c: MdBlock = new MdBlock();
      c.type = MdBlockType.CODE;
      c.lang = 'ts';
      c.codeLineStart = 10;
      c.rawContent = lines.join('\n');
      const out: MdBlock[] = splitOversizedBlocks([c]);
      expect(out.length >= 2).assertTrue();
      expect(out[0].codeLineStart).assertEqual(10);
      let cursor: number = 10;
      for (const part of out) {
        expect(part.codeLineStart).assertEqual(cursor);
        cursor += part.rawContent.split('\n').length;
      }
      expect(cursor).assertEqual(35);
    });
  });
}
