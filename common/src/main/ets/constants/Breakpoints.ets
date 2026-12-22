/**
 * 全局窗口宽度断点常量与判定（单一事实源，供 DesignIndex 与 DesignMotion 共用）。
 */
export class Breakpoints {
  public static readonly STORAGE_KEY: string = 'currentBreakpoint';
  public static readonly SM: string = 'sm';
  public static readonly MD: string = 'md';
  public static readonly LG: string = 'lg';
  public static readonly XL: string = 'xl';
  public static readonly MD_MIN_VP: number = 600;
  public static readonly LG_MIN_VP: number = 840;

  /** 按窗口宽度（vp）映射三档断点（sm <600 / md <840 / lg ≥840）。 */
  public static fromWidthVp(widthVp: number): string {
    if (widthVp >= Breakpoints.LG_MIN_VP) {
      return Breakpoints.LG;
    }
    if (widthVp >= Breakpoints.MD_MIN_VP) {
      return Breakpoints.MD;
    }
    return Breakpoints.SM;
  }

  /** 是否属于宽屏断点（md/lg/xl）。 */
  public static isWide(bp: string): boolean {
    return bp !== Breakpoints.SM;
  }
}
