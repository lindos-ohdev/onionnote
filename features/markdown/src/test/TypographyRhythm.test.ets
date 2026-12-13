import { describe, it, expect } from '@ohos/hypium';
import { TypographyRhythm } from '../main/ets/render/TypographyRhythm';

/**
 * 排版韵律单一事实源单测：锁定编辑态/阅读态共用的字号阶梯、行高钳制与段距系数，
 * 防止两侧再次各自漂移（issue #7 的根因）。
 */
export default function typographyRhythmTest() {
  describe('TypographyRhythmTest', () => {
    it('headingScaleIsMonotonicAndDistinct', 0, () => {
      const base: number = 16;
      const h1: number = TypographyRhythm.headingFontSize(1, base);
      const h2: number = TypographyRhythm.headingFontSize(2, base);
      const h3: number = TypographyRhythm.headingFontSize(3, base);
      const h4: number = TypographyRhythm.headingFontSize(4, base);
      const h5: number = TypographyRhythm.headingFontSize(5, base);
      const h6: number = TypographyRhythm.headingFontSize(6, base);
      expect(h1).assertEqual(26);
      expect(h2).assertEqual(23);
      expect(h3).assertEqual(21);
      expect(h4).assertEqual(19);
      expect(h5).assertEqual(18);
      expect(h6).assertEqual(17);
      expect(h1 > h2 && h2 > h3 && h3 > h4 && h4 > h5 && h5 > h6).assertTrue();
      expect(h6 > base).assertTrue();
    });

    it('lineHeightClampsToSupportedRange', 0, () => {
      expect(TypographyRhythm.lineHeightPx(16, 1.6)).assertEqual(26);
      expect(TypographyRhythm.lineHeightPx(16, 0.5)).assertEqual(19);
      expect(TypographyRhythm.lineHeightPx(16, 3.0)).assertEqual(38);
      expect(TypographyRhythm.lineHeightPx(20, 1.6)).assertEqual(32);
    });

    it('codeLineHeightUsesMonoSizeAndTighterCap', 0, () => {
      expect(TypographyRhythm.monoFontSize(16)).assertEqual(15);
      expect(TypographyRhythm.monoFontSize(10)).assertEqual(12);
      expect(TypographyRhythm.codeLineHeightPx(16, 2.0)).assertEqual(23);
      expect(TypographyRhythm.codeLineHeightPx(16, 1.0)).assertEqual(18);
    });

    it('paragraphGapsFollowSharedRatios', 0, () => {
      expect(TypographyRhythm.bodyGapVp(16, 1.0)).assertEqual(12);
      expect(TypographyRhythm.listQuoteGapVp(16, 1.0)).assertEqual(10);
      expect(TypographyRhythm.tightGapVp(16, 1.0)).assertEqual(3);
      expect(TypographyRhythm.headingGapVp(16, false, 1.0)).assertEqual(8);
      expect(TypographyRhythm.headingGapVp(16, true, 1.0)).assertEqual(6);
      expect(TypographyRhythm.hrGapVp(16, 1.0)).assertEqual(14);
    });

    it('paragraphGapScaleIsClamped', 0, () => {
      expect(TypographyRhythm.bodyGapVp(16, 5.0)).assertEqual(24);
      expect(TypographyRhythm.bodyGapVp(16, 0.1)).assertEqual(6);
    });

    it('listIndentScalesWithDepth', 0, () => {
      expect(TypographyRhythm.listIndentVp(0)).assertEqual(0);
      expect(TypographyRhythm.listIndentVp(1)).assertEqual(18);
      expect(TypographyRhythm.listIndentVp(3)).assertEqual(54);
      expect(TypographyRhythm.listIndentVp(-2)).assertEqual(0);
    });
  });
}
