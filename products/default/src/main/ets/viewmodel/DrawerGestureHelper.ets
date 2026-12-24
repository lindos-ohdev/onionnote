/** 首页左侧文件夹抽屉手势与位移纯计算工具（单一事实源，便于单元测试）。 */
export class DrawerGestureHelper {
  public static readonly OPEN_DISTANCE_VP: number = 68;
  public static readonly OPEN_VELOCITY: number = 420;
  public static readonly CLOSE_DISTANCE_VP: number = -56;
  public static readonly CLOSE_VELOCITY: number = -400;
  public static readonly HORIZ_DOMINANCE_RATIO: number = 1.2;

  /** 判断当前手势是否为明确的横向主导滑动（避免垂直斜滑滚列表误触抽屉遮罩）。 */
  public static isHorizontalPan(offsetX: number, offsetY: number): boolean {
    return Math.abs(offsetX) > Math.abs(offsetY) * DrawerGestureHelper.HORIZ_DOMINANCE_RATIO;
  }

  /** 计算右滑展开抽屉时的合法位移增量；不满足展开条件时返回 null（调用方跳过写入）。 */
  public static computeOpenDragDelta(
    offsetX: number,
    offsetY: number,
    drawerWidthVp: number,
    isDrawerOpen: boolean
  ): number | null {
    if (isDrawerOpen || offsetX <= 0 || drawerWidthVp <= 0) {
      return null;
    }
    if (!DrawerGestureHelper.isHorizontalPan(offsetX, offsetY)) {
      return null;
    }
    return Math.min(drawerWidthVp, offsetX);
  }

  /** 计算左滑收起抽屉时的合法位移增量；非左滑返回 null。 */
  public static computeCloseDragDelta(offsetX: number, drawerWidthVp: number): number | null {
    if (offsetX >= 0 || drawerWidthVp <= 0) {
      return null;
    }
    return Math.max(-drawerWidthVp, offsetX);
  }

  public static shouldOpenAfterOpenPan(offsetX: number, velocityX: number): boolean {
    return offsetX >= DrawerGestureHelper.OPEN_DISTANCE_VP || velocityX >= DrawerGestureHelper.OPEN_VELOCITY;
  }

  public static shouldCloseAfterClosePan(offsetX: number, velocityX: number): boolean {
    return offsetX <= DrawerGestureHelper.CLOSE_DISTANCE_VP || velocityX <= DrawerGestureHelper.CLOSE_VELOCITY;
  }

  public static computeOffsetVp(showDrawer: boolean, dragDeltaVp: number, drawerWidthVp: number): number {
    if (drawerWidthVp <= 0) {
      return 0;
    }
    const base: number = showDrawer ? drawerWidthVp : 0;
    return Math.max(0, Math.min(drawerWidthVp, base + dragDeltaVp));
  }

  public static computeProgress(offsetVp: number, drawerWidthVp: number): number {
    if (drawerWidthVp <= 0) {
      return 0;
    }
    return Math.max(0, Math.min(1, offsetVp / drawerWidthVp));
  }
}
