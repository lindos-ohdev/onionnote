import { ConfigurationConstant } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { BusinessError, deviceInfo } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0001;
const TAG = 'ImmersiveWindow';

/**
 * 2in1 沉浸式窗口配置（Issue #1 PC 沉浸式适配 · 方案 A / M2）。
 *
 * 职责：隐藏系统装饰标题栏（应用图标、标题文字与标题条），仅保留最小化/最大化/关闭
 * 三键——三键随之下沉到页面区右上角，由页面按 window.getTitleButtonRect() 避让，
 * 页面内容延伸至窗口顶部形成沉浸 chrome。
 *
 * 降级策略：仅在 2in1 设备生效；非装饰窗口形态（手机/折叠屏/平板）调用会抛
 * 801/1300004，全链路 try/catch 静默降级为系统默认标题栏，不影响现有 UI。
 * ENABLED 为总开关（kill-switch），线上问题可一键回退。
 */
export class ImmersiveWindow {
  /** 沉浸模式总开关：false 时完全回退系统默认标题栏行为。 */
  static readonly ENABLED: boolean = true;
  /** 沉浸态装饰条带高度（vp）：与工作台顶栏 48vp 等高，三键与顶栏按钮水平齐平。 */
  static readonly DECOR_HEIGHT_VP: number = 48;
  /** 三键区避让额外安全间距（vp）。 */
  static readonly DECOR_AVOID_GAP_VP: number = 8;
  /** 合法右上角三键距窗口右缘最大水平偏移（vp）：排除平板居中多窗 `···` 胶囊（约半屏宽）。 */
  private static readonly MAX_RIGHT_MARGIN_VP: number = 80;
  /** 合法三键避让宽度上限（vp）。 */
  private static readonly MAX_DECOR_AVOID_VP: number = 240;
  /** 顶栏保底可用内容宽度（vp）：防止超窄窗口把操作按钮挤出视野。 */
  private static readonly MIN_HEADER_CONTENT_VP: number = 240;
  /** 自由窗口最小宽度（vp）：允许缩至窄屏 sm 形态，防止过度缩放致布局截断。 */
  private static readonly MIN_WINDOW_WIDTH_VP: number = 360;
  /** 自由窗口最小高度（vp）。 */
  private static readonly MIN_WINDOW_HEIGHT_VP: number = 480;
  /** 深色模式状态栏浅色图标/文字（与 dark/element/color.json 中 design_text_primary 一致）。 */
  static readonly STATUS_BAR_DARK_CONTENT: string = '#F5EFEA';
  /** 浅色模式状态栏深色图标/文字（与 base/element/color.json 中 design_text_primary 一致）。 */
  static readonly STATUS_BAR_LIGHT_CONTENT: string = '#1D1B18';

  /**
   * 判定当前窗口实际应呈现的深浅色状态（单一事实源）：
   * - 应用内显式指定浅/深色时优先遵从应用设置；
   * - 跟随系统（COLOR_MODE_NOT_SET）时严格以运行期 config.colorMode 为准，
   *   禁止依赖可能与实际渲染主题错位的 `matchMediaSync('(dark-mode: true)')`。
   */
  static resolveEffectiveIsDark(appThemeMode: number, configColorMode: number | undefined): boolean {
    if (appThemeMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK) {
      return true;
    }
    if (appThemeMode === ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT) {
      return false;
    }
    return configColorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
  }

  /** 返回当前深浅色对应的状态栏/导航条前景色（浅底深字 #1D1B18、深底浅字 #F5EFEA）。 */
  static resolveStatusBarContentColor(isDark: boolean): string {
    return isDark ? ImmersiveWindow.STATUS_BAR_DARK_CONTENT : ImmersiveWindow.STATUS_BAR_LIGHT_CONTENT;
  }

  /**
   * 窗口级统一同步系统状态栏与导航条前景色。
   * 遵循 ArkUI 官方规范（ts-basic-components-navigation），不与 Navigation/HdsNavigation.systemBarStyle 混用，
   * 避免压入 NavDestination 时触发 `SetStatusBarColorForNavigation: clear` 恢复默认白色状态栏。
   */
  static applySystemBarColors(mainWindow: window.Window | undefined, isDark: boolean): void {
    if (mainWindow === undefined) {
      return;
    }
    const contentColor: string = ImmersiveWindow.resolveStatusBarContentColor(isDark);
    try {
      mainWindow.setWindowSystemBarProperties({
        statusBarContentColor: contentColor,
        navigationBarContentColor: contentColor
      }).catch((error: BusinessError): void => {
        hilog.debug(DOMAIN, TAG, 'setWindowSystemBarProperties ignored, code=%{public}d', error.code);
      });
    } catch (error) {
      const err = error as BusinessError;
      hilog.debug(DOMAIN, TAG, 'setWindowSystemBarProperties unsupported, code=%{public}d', err.code);
    }
  }

  /** 是否为本次沉浸改造的目标设备形态（仅 2in1 自由窗口）。 */
  static isTargetDevice(): boolean {
    return ImmersiveWindow.ENABLED && deviceInfo.deviceType === '2in1';
  }

  /**
   * 宽屏桌面端是否由顶栏「编辑」胶囊承载主编辑入口（与右下角 Edit FAB 严格互斥，避免双显或全隐）。
   */
  static useHeaderEditPill(isWide: boolean, isTargetDevice: boolean, decorAvoidWidthVp: number): boolean {
    return isWide && isTargetDevice && decorAvoidWidthVp > 0;
  }

  /**
   * 计算 2in1 右上角三键区避让宽度（vp）。
   * 仅目标设备（2in1）生效；非装饰窗口或非右上角矩形（如平板居中多窗胶囊）返回 0。
   */
  static computeDecorAvoidWidthVp(rightVp: number, widthVp: number, isTargetDevice: boolean): number {
    if (!isTargetDevice) {
      return 0;
    }
    const safeRight: number = Number.isFinite(rightVp) ? rightVp : -1;
    const safeWidth: number = Number.isFinite(widthVp) ? widthVp : 0;
    if (safeWidth <= 0 || safeRight < 0 || safeRight > ImmersiveWindow.MAX_RIGHT_MARGIN_VP) {
      return 0;
    }
    const raw: number = safeRight + safeWidth + ImmersiveWindow.DECOR_AVOID_GAP_VP;
    return raw > ImmersiveWindow.MAX_DECOR_AVOID_VP ? 0 : raw;
  }

  /** 按当前面板宽度夹紧顶栏右侧避让值，确保至少保留 MIN_HEADER_CONTENT_VP 给标题与操作按钮。 */
  static clampHeaderDecorAvoidVp(avoidVp: number, paneWidthVp: number): number {
    if (!(avoidVp > 0)) {
      return 0;
    }
    if (paneWidthVp > 0) {
      return Math.min(avoidVp, Math.max(0, paneWidthVp - ImmersiveWindow.MIN_HEADER_CONTENT_VP));
    }
    return avoidVp;
  }

  /**
   * 应用沉浸式窗口配置。须在主窗口 loadContent 生效后调用
   * （文档要求：setWindowDecorVisible 需在 loadContent 之后调用才生效）。
   */
  static apply(mainWindow: window.Window): void {
    if (!ImmersiveWindow.isTargetDevice()) {
      return;
    }
    try {
      // 隐藏标题栏图标/标题/背景条，三键保留并下沉到页面区（页面需避让）。
      mainWindow.setWindowDecorVisible(false);
    } catch (error) {
      const err = error as BusinessError;
      hilog.info(DOMAIN, TAG, 'setWindowDecorVisible unsupported, fallback to system titlebar, code=%{public}d',
        err.code);
      return;
    }
    try {
      mainWindow.setWindowDecorHeight(ImmersiveWindow.DECOR_HEIGHT_VP);
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(DOMAIN, TAG, 'setWindowDecorHeight failed, keep default height, code=%{public}d', err.code);
    }
    try {
      const buttonStyle: window.DecorButtonStyle = {
        buttonBackgroundSize: 28,
        spacingBetweenButtons: 12,
        closeButtonRightMargin: 12
      };
      mainWindow.setDecorButtonStyle(buttonStyle);
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(DOMAIN, TAG, 'setDecorButtonStyle failed, keep default style, code=%{public}d', err.code);
    }
    try {
      const uiContext = mainWindow.getUIContext();
      const limits: window.WindowLimits = {
        minWidth: Math.round(uiContext.vp2px(ImmersiveWindow.MIN_WINDOW_WIDTH_VP)),
        minHeight: Math.round(uiContext.vp2px(ImmersiveWindow.MIN_WINDOW_HEIGHT_VP))
      };
      mainWindow.setWindowLimits(limits).catch((error: BusinessError): void => {
        hilog.debug(DOMAIN, TAG, 'setWindowLimits ignored, code=%{public}d', error.code);
      });
    } catch (error) {
      const err = error as BusinessError;
      hilog.debug(DOMAIN, TAG, 'setWindowLimits unsupported, code=%{public}d', err.code);
    }
  }
}
