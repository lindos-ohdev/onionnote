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
  /** 自由窗口最小宽度（vp）：允许缩至窄屏 sm 形态，防止过度缩放致布局截断。 */
  private static readonly MIN_WINDOW_WIDTH_VP: number = 360;
  /** 自由窗口最小高度（vp）。 */
  private static readonly MIN_WINDOW_HEIGHT_VP: number = 480;

  /** 是否为本次沉浸改造的目标设备形态（仅 2in1 自由窗口）。 */
  static isTargetDevice(): boolean {
    return ImmersiveWindow.ENABLED && deviceInfo.deviceType === '2in1';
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
