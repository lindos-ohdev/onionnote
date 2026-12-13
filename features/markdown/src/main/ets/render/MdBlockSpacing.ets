import { MdBlock, MdBlockType } from '@ohos/domain';
import { TypographyRhythm } from './TypographyRhythm';

/**
 * 阅读态块级垂直韵律与轻量换行占位计算。
 * 实现 CSS Margin Collapsing 语义、标题邻近律、字号等比缩放及纯 <br/> 占位识别。
 */
export class MdBlockSpacing {
  private static readonly MIN_FONT_SIZE: number = 12;
  private static readonly MAX_EXTRA_BLANK_LINES: number = 2;
  private static readonly MAX_BREAK_LINES: number = 6;

  /** 识别纯 <br/> 组成的 HTML 块，返回其中 <br> 标签的数量；含其他内容返回 0。 */
  public static pureBreakCount(rawContent: string): number {
    const trimmed: string = rawContent.trim();
    if (trimmed.length === 0) {
      return 0;
    }
    if (!/^(?:\s*<br\s*\/?>\s*)+$/i.test(trimmed)) {
      return 0;
    }
    const matches: RegExpMatchArray | null = trimmed.match(/<br\s*\/?>/gi);
    return matches !== null ? matches.length : 0;
  }

  /** 判断块是否为纯 <br/> HTML 块。 */
  public static isPureBreakBlock(block: MdBlock | null): boolean {
    return block !== null && block.type === MdBlockType.HTML &&
      MdBlockSpacing.pureBreakCount(block.rawContent) > 0;
  }

  /** 纯 <br/> 占位高度（按字号缩放并封顶，避免拉起 ArkWeb 占用 100vp）。 */
  public static breakSpacerHeight(breakCount: number, fontSize: number): number {
    if (breakCount <= 0) {
      return 0;
    }
    const safeFont: number = Math.max(MdBlockSpacing.MIN_FONT_SIZE, fontSize);
    const capped: number = Math.min(breakCount, MdBlockSpacing.MAX_BREAK_LINES);
    return capped * Math.round(safeFont * 1.15);
  }

  /** 块理想上外边距（vp）。 */
  public static marginTop(block: MdBlock, fontSize: number): number {
    const safeFont: number = Math.max(MdBlockSpacing.MIN_FONT_SIZE, fontSize);
    if (MdBlockSpacing.isPureBreakBlock(block)) {
      return 0;
    }
    if (block.type === MdBlockType.HEADING) {
      return block.level <= 2
        ? Math.round(safeFont * TypographyRhythm.HEADING_TOP_RATIO_MAJOR)
        : Math.round(safeFont * TypographyRhythm.HEADING_TOP_RATIO_MINOR);
    }
    if (block.type === MdBlockType.PARAGRAPH) {
      return TypographyRhythm.bodyGapVp(safeFont, 1.0);
    }
    if (block.type === MdBlockType.LIST) {
      return Math.round(safeFont * TypographyRhythm.LIST_GAP_RATIO);
    }
    if (block.type === MdBlockType.QUOTE) {
      return TypographyRhythm.listQuoteGapVp(safeFont, 1.0);
    }
    if (block.type === MdBlockType.THEMATIC_BREAK) {
      return TypographyRhythm.hrGapVp(safeFont, 1.0);
    }
    return TypographyRhythm.bodyGapVp(safeFont, 1.0);
  }

  /** 块理想下外边距（vp）。 */
  public static marginBottom(block: MdBlock, fontSize: number): number {
    const safeFont: number = Math.max(MdBlockSpacing.MIN_FONT_SIZE, fontSize);
    if (MdBlockSpacing.isPureBreakBlock(block)) {
      return 0;
    }
    if (block.type === MdBlockType.HEADING) {
      return block.level <= 2
        ? Math.round(safeFont * TypographyRhythm.HEADING_GAP_RATIO)
        : Math.round(safeFont * TypographyRhythm.HEADING_TIGHT_GAP_RATIO);
    }
    if (block.type === MdBlockType.PARAGRAPH) {
      return TypographyRhythm.bodyGapVp(safeFont, 1.0);
    }
    if (block.type === MdBlockType.LIST || block.type === MdBlockType.QUOTE) {
      return TypographyRhythm.listQuoteGapVp(safeFont, 1.0);
    }
    if (block.type === MdBlockType.THEMATIC_BREAK) {
      return TypographyRhythm.hrGapVp(safeFont, 1.0);
    }
    return TypographyRhythm.bodyGapVp(safeFont, 1.0);
  }

  /** 计算相邻块之间的塌陷顶部间距（vp），支持阅读/所见共用段距倍率。 */
  public static topGap(prev: MdBlock | null, curr: MdBlock, fontSize: number,
    hasFrontmatterAbove: boolean = false, paragraphSpacingScale: number = 1.0): number {
    const safeFont: number = Math.max(MdBlockSpacing.MIN_FONT_SIZE, fontSize);
    const safeScale: number = TypographyRhythm.clampParagraphScale(paragraphSpacingScale);
    if (prev === null) {
      if (hasFrontmatterAbove && !MdBlockSpacing.isPureBreakBlock(curr)) {
        return Math.round(safeFont * TypographyRhythm.HR_GAP_RATIO * safeScale);
      }
      return 0;
    }
    if (MdBlockSpacing.isPureBreakBlock(prev) || MdBlockSpacing.isPureBreakBlock(curr)) {
      return 0;
    }
    let baseGap: number = 0;
    if (prev.type === MdBlockType.HEADING &&
      (curr.type === MdBlockType.PARAGRAPH || curr.type === MdBlockType.LIST)) {
      baseGap = MdBlockSpacing.marginBottom(prev, safeFont);
    } else if (prev.type === MdBlockType.HEADING && curr.type === MdBlockType.HEADING) {
      baseGap = Math.round(safeFont * TypographyRhythm.BODY_GAP_RATIO);
    } else if (prev.type === MdBlockType.PARAGRAPH && curr.type === MdBlockType.LIST &&
      curr.blankLinesBefore === 0) {
      baseGap = Math.round(safeFont * TypographyRhythm.PARAGRAPH_LIST_TIGHT_RATIO);
    } else {
      baseGap = Math.max(MdBlockSpacing.marginBottom(prev, safeFont),
        MdBlockSpacing.marginTop(curr, safeFont));
    }
    const extraBlanks: number = curr.blankLinesBefore > 1
      ? Math.min(curr.blankLinesBefore - 1, MdBlockSpacing.MAX_EXTRA_BLANK_LINES)
      : 0;
    const extraGap: number = extraBlanks * TypographyRhythm.bodyGapVp(safeFont, 1.0);
    return Math.round((baseGap + extraGap) * safeScale);
  }
}
