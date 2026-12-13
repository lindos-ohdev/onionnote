/**
 * 排版韵律单一事实源。
 *
 * 背景：编辑态（RichEditor 富文本 span）与阅读态（Text/Span 渲染）曾各自维护一套
 * 字号阶梯、行高倍率与段距系数，长期漂移（标题 +10/+7/+5/+3/+2/+1 对 +8/+5/+2/0；
 * 行高一侧钳制 1.8、另一侧不钳制；段距一侧固定 12/4/3/2、另一侧字号相对），
 * 导致所见即所得失真。本类只承载纯数值函数，两侧共用，禁止再各写一份。
 *
 * 注意：RichEditor 与 Text 是两套排版引擎，本模块保证「数值模型一致」，
 * 引擎固有差异（字重合成、断行策略）不在此范围内。
 */
export class TypographyRhythm {
  /** 行高倍率钳制区间（正文与标题共用）。 */
  public static readonly MIN_LINE_SCALE: number = 1.2;
  public static readonly MAX_LINE_SCALE: number = 2.4;
  /** 代码行高上限倍率：代码块需要比正文更紧凑。 */
  public static readonly MAX_CODE_LINE_SCALE: number = 1.5;
  /** 段距倍率钳制区间。 */
  public static readonly MIN_PARAGRAPH_SCALE: number = 0.5;
  public static readonly MAX_PARAGRAPH_SCALE: number = 2.0;
  /** 列表每级缩进（vp）。 */
  public static readonly LIST_INDENT_VP: number = 18;

  /** 正文段落间距系数（相对正文字号）。 */
  public static readonly BODY_GAP_RATIO: number = 0.75;
  /** 列表/引用段落间距系数。 */
  public static readonly LIST_QUOTE_GAP_RATIO: number = 0.625;
  /** 列表上外边距系数。 */
  public static readonly LIST_GAP_RATIO: number = 0.5;
  /** 段落紧接列表（无空行）间距系数。 */
  public static readonly PARAGRAPH_LIST_TIGHT_RATIO: number = 0.375;
  /** 单换行紧密续段间距系数。 */
  public static readonly TIGHT_GAP_RATIO: number = 0.1875;
  /** 标题后段落间距系数。 */
  public static readonly HEADING_GAP_RATIO: number = 0.5;
  /** 标题上外边距系数（h1/h2）。 */
  public static readonly HEADING_TOP_RATIO_MAJOR: number = 1.25;
  /** 标题上外边距系数（h3+）。 */
  public static readonly HEADING_TOP_RATIO_MINOR: number = 1.0;
  /** 标题后紧跟内容（紧凑换行）间距系数。 */
  public static readonly HEADING_TIGHT_GAP_RATIO: number = 0.375;
  /** 分隔线前后间距系数。 */
  public static readonly HR_GAP_RATIO: number = 0.875;
  /** 代码/公式/HTML 块紧凑间距（vp）。 */
  public static readonly CODE_GAP_VP: number = 2;

  /** 行高倍率钳制。 */
  public static clampLineScale(scale: number): number {
    return Math.max(TypographyRhythm.MIN_LINE_SCALE, Math.min(TypographyRhythm.MAX_LINE_SCALE, scale));
  }

  /** 段距倍率钳制。 */
  public static clampParagraphScale(scale: number): number {
    return Math.max(TypographyRhythm.MIN_PARAGRAPH_SCALE,
      Math.min(TypographyRhythm.MAX_PARAGRAPH_SCALE, scale));
  }

  /** 标题字号阶梯：h1..h6 相对正文字号的增量（编辑态与阅读态共用）。 */
  public static headingFontSize(level: number, baseFontSize: number): number {
    if (level <= 1) {
      return baseFontSize + 10;
    }
    if (level === 2) {
      return baseFontSize + 7;
    }
    if (level === 3) {
      return baseFontSize + 5;
    }
    if (level === 4) {
      return baseFontSize + 3;
    }
    if (level === 5) {
      return baseFontSize + 2;
    }
    return baseFontSize + 1;
  }

  /** 等宽字号（代码/公式/HTML）：比正文小 1vp，下限 12vp。 */
  public static monoFontSize(baseFontSize: number): number {
    return Math.max(12, baseFontSize - 1);
  }

  /** 行高像素值（vp）：字号 × 钳制后的倍率，四舍五入。 */
  public static lineHeightPx(size: number, lineHeightScale: number): number {
    return Math.round(size * TypographyRhythm.clampLineScale(lineHeightScale));
  }

  /** 代码行高像素值（vp）：等宽字号 × 更紧凑的钳制倍率。 */
  public static codeLineHeightPx(baseFontSize: number, lineHeightScale: number): number {
    const mono: number = TypographyRhythm.monoFontSize(baseFontSize);
    const scale: number = Math.max(TypographyRhythm.MIN_LINE_SCALE,
      Math.min(TypographyRhythm.MAX_CODE_LINE_SCALE, lineHeightScale));
    return Math.round(mono * scale);
  }

  /** 正文段落间距（vp）。 */
  public static bodyGapVp(baseFontSize: number, paragraphSpacingScale: number): number {
    return Math.round(baseFontSize * TypographyRhythm.BODY_GAP_RATIO *
      TypographyRhythm.clampParagraphScale(paragraphSpacingScale));
  }

  /** 列表/引用段落间距（vp）。 */
  public static listQuoteGapVp(baseFontSize: number, paragraphSpacingScale: number): number {
    return Math.round(baseFontSize * TypographyRhythm.LIST_QUOTE_GAP_RATIO *
      TypographyRhythm.clampParagraphScale(paragraphSpacingScale));
  }

  /** 紧密续段间距（vp）。 */
  public static tightGapVp(baseFontSize: number, paragraphSpacingScale: number): number {
    return Math.round(baseFontSize * TypographyRhythm.TIGHT_GAP_RATIO *
      TypographyRhythm.clampParagraphScale(paragraphSpacingScale));
  }

  /** 标题后间距（vp）：紧跟内容更紧凑。 */
  public static headingGapVp(baseFontSize: number, tightBreakAfter: boolean,
    paragraphSpacingScale: number): number {
    const ratio: number = tightBreakAfter
      ? TypographyRhythm.HEADING_TIGHT_GAP_RATIO : TypographyRhythm.HEADING_GAP_RATIO;
    return Math.round(baseFontSize * ratio * TypographyRhythm.clampParagraphScale(paragraphSpacingScale));
  }

  /** 分隔线间距（vp）。 */
  public static hrGapVp(baseFontSize: number, paragraphSpacingScale: number): number {
    return Math.round(baseFontSize * TypographyRhythm.HR_GAP_RATIO *
      TypographyRhythm.clampParagraphScale(paragraphSpacingScale));
  }

  /** 列表缩进（vp）。 */
  public static listIndentVp(depth: number): number {
    return Math.max(0, depth) * TypographyRhythm.LIST_INDENT_VP;
  }
}
