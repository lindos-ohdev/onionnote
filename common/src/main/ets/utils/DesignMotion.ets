import { curves, display } from '@kit.ArkUI';

/**
 * 统一转场动效规范（DesignMotion）：
 * 1. 基于设备物理尺寸（对角线英寸 + vp 兜底）自适应页面/全屏浮层转场时长：
 *    - < 8.5"（手机）：280 ms（高于 200 ms 下限，留足帧合成余量）
 *    - 8.5" ~ 12"（折叠屏展开/小平板）：320 ms（高于 250 ms 下限）
 *    - > 12"（大平板 / 2in1 桌面）：360 ms（高于 300 ms 下限）
 * 2. 统一采用 ArkUI 弹簧曲线（curves.springCurve），配合淡入淡出 + 位移/缩放组合转场，
 *    避免单帧硬切（0 ms 突变）与纯减速曲线过早停帧导致的时长判定偏短。
 */
export class DesignMotion {
  private static readonly PHONE_PAGE_MS: number = 280;
  private static readonly MID_PAGE_MS: number = 320;
  private static readonly LARGE_PAGE_MS: number = 360;
  private static readonly SPRING_CURVE: ICurve = curves.springCurve(0, 1, 180, 26);
  private static readonly SHEET_SPRING_CURVE: ICurve = curves.springCurve(0, 1, 195, 27);

  /** 根据默认显示屏幕物理对角线英寸与逻辑像素宽度计算合规的全屏转场时长（ms）。 */
  public static pageDurationMs(): number {
    try {
      const d: display.Display = display.getDefaultDisplaySync();
      const dpr: number = d.densityPixels > 0 ? d.densityPixels : 2;
      const wVp: number = d.width > 0 ? d.width / dpr : 0;
      const hVp: number = d.height > 0 ? d.height / dpr : 0;
      const maxVp: number = Math.max(wVp, hVp);
      const minVp: number = Math.min(wVp, hVp);
      let diagInches: number = 0;
      if (d.xDPI > 0 && d.yDPI > 0 && d.width > 0 && d.height > 0) {
        const wIn: number = d.width / d.xDPI;
        const hIn: number = d.height / d.yDPI;
        diagInches = Math.hypot(wIn, hIn);
      }
      if (diagInches > 12.0 || minVp >= 840 || maxVp >= 1200) {
        return DesignMotion.LARGE_PAGE_MS;
      }
      if (diagInches >= 8.5 || minVp >= 600) {
        return DesignMotion.MID_PAGE_MS;
      }
      if (diagInches > 0) {
        return DesignMotion.PHONE_PAGE_MS;
      }
    } catch (error) {
    }
    const bp: string | undefined = AppStorage.get<string>('currentBreakpoint');
    if (bp === 'lg' || bp === 'xl') {
      return DesignMotion.LARGE_PAGE_MS;
    }
    if (bp === 'md') {
      return DesignMotion.MID_PAGE_MS;
    }
    return DesignMotion.PHONE_PAGE_MS;
  }

  /** 浮层/模态卡片动效时长（全屏或准全屏弹层同样满足设备分级时长）。 */
  public static sheetDurationMs(): number {
    return DesignMotion.pageDurationMs();
  }

  /** 轻量控件/内联状态切换时长（如树折叠、局部指示器）。 */
  public static microDurationMs(): number {
    return 240;
  }

  /** 全屏页面转场动画参数（弹簧曲线 + 设备分级时长）。 */
  public static pageParam(): AnimateParam {
    return {
      duration: DesignMotion.pageDurationMs(),
      curve: DesignMotion.SPRING_CURVE
    };
  }

  /** 模态卡片与全屏浮层动画参数（弹簧曲线 + 设备分级时长）。 */
  public static sheetParam(): AnimateParam {
    return {
      duration: DesignMotion.sheetDurationMs(),
      curve: DesignMotion.SHEET_SPRING_CURVE
    };
  }

  /** 局部控件微交互动画参数（弹簧曲线）。 */
  public static microParam(): AnimateParam {
    return {
      duration: DesignMotion.microDurationMs(),
      curve: DesignMotion.SHEET_SPRING_CURVE
    };
  }

  /** 在全屏页面级弹簧动画中执行状态变更（无 UIContext 时退化为同步执行）。 */
  public static animatePage(ui: UIContext | null | undefined, action: () => void): void {
    if (ui === undefined || ui === null) {
      action();
      return;
    }
    ui.animateTo(DesignMotion.pageParam(), action);
  }

  /** 在浮层/抽屉级弹簧动画中执行状态变更（无 UIContext 时退化为同步执行）。 */
  public static animateSheet(ui: UIContext | null | undefined, action: () => void): void {
    if (ui === undefined || ui === null) {
      action();
      return;
    }
    ui.animateTo(DesignMotion.sheetParam(), action);
  }

  /** 在局部微交互弹簧动画中执行状态变更。 */
  public static animateMicro(ui: UIContext | null | undefined, action: () => void): void {
    if (ui === undefined || ui === null) {
      action();
      return;
    }
    ui.animateTo(DesignMotion.microParam(), action);
  }

  /** 页面推入/弹出转场（右侧水平视差滑入 + 淡入淡出 + 弹簧曲线）。 */
  public static pagePushTransition(): TransitionEffect {
    return TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ x: '16%' }))
      .animation(DesignMotion.pageParam());
  }

  /** 底层主页面视差转场（左侧微位移 + 淡入淡出 + 弹簧曲线）。 */
  public static pageUnderTransition(): TransitionEffect {
    return TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ x: '-6%' }))
      .animation(DesignMotion.pageParam());
  }

  /** 编辑器/视图模式切换转场（垂直轻滑 + 淡入淡出 + 弹簧曲线）。 */
  public static contentSlideTransition(): TransitionEffect {
    return TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: 14 }))
      .animation(DesignMotion.pageParam());
  }

  /** 正文区块轻滑转场。 */
  public static subtleContentTransition(): TransitionEffect {
    return TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ y: 8 }))
      .animation(DesignMotion.pageParam());
  }

  /** 右侧信息抽屉滑入/滑出转场（水平平移 + 淡入淡出 + 弹簧曲线）。 */
  public static rightDrawerTransition(): TransitionEffect {
    return TransitionEffect.OPACITY
      .combine(TransitionEffect.translate({ x: '100%' }))
      .animation(DesignMotion.pageParam());
  }

  /** 浮层背景遮罩转场（淡入淡出 + 弹簧曲线）。 */
  public static sheetBackdropTransition(): TransitionEffect {
    return TransitionEffect.OPACITY.animation(DesignMotion.sheetParam());
  }

  /** 模态卡片转场（缩放 + 纵向位移 + 淡入淡出 + 弹簧曲线）。 */
  public static sheetCardTransition(scaleFrom: number = 0.94): TransitionEffect {
    return TransitionEffect.scale({ x: scaleFrom, y: scaleFrom })
      .combine(TransitionEffect.translate({ y: 18 }))
      .combine(TransitionEffect.opacity(0))
      .animation(DesignMotion.sheetParam());
  }
}
