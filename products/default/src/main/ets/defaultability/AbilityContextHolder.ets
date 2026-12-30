import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { ImmersiveWindow } from './ImmersiveWindow';

/**
 * Ability 上下文持有者。
 * 视图模型等非 UI 层需要启动外部链接（系统浏览器）时，通过这里拿到 UIAbilityContext。
 * 由 DefaultAbility.onCreate 注册，进程内单例。
 */
export class AbilityContextHolder {
  /** 当前 UIAbility 上下文；未注册时为 undefined。 */
  public static context: common.UIAbilityContext | undefined = undefined;
  /** 主窗口引用（用于窗口级统一同步状态栏与导航条前景色）。 */
  public static mainWindow: window.Window | undefined = undefined;
  /** 用户在应用内设置的主题偏好（COLOR_MODE_NOT_SET / DARK / LIGHT）。 */
  public static appThemeMode: number = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
  /** 最新运行期环境 colorMode（来自 context.config.colorMode / onConfigurationUpdate）。 */
  public static systemColorMode: number | undefined = undefined;

  /** 按应用偏好与运行期环境 colorMode 统一同步系统栏前景色。 */
  public static syncSystemBarColors(): void {
    const isDark: boolean = ImmersiveWindow.resolveEffectiveIsDark(
      AbilityContextHolder.appThemeMode, AbilityContextHolder.systemColorMode);
    ImmersiveWindow.applySystemBarColors(AbilityContextHolder.mainWindow, isDark);
  }
  /** 桌面长按快捷方式/服务卡片待消费动作（quick_note / daily_note / search / quick_add_task / open_note）。 */
  public static pendingShortcutAction: string = '';
  /** 服务卡片跳转指定笔记时携带的相对路径。 */
  public static pendingShortcutNotePath: string = '';
  /** 服务卡片跳转指定待办时携带的任务文本（用于打开后自动定位滚动）。 */
  public static pendingShortcutTaskText: string = '';
  /** 热启动快捷方式动作回调（由 DesignIndex 注册）。 */
  public static onShortcutAction: (() => void) | null = null;
  /** 外部文件管理器或其他应用传入的待打开文件 URI。 */
  public static pendingOpenUri: string = '';
  /** 热启动打开外部文件回调（由 DesignIndex 注册）。 */
  public static onOpenUri: (() => void) | null = null;
  /** 应用回到前台回调（由 DesignIndex 注册，用于触发无感静默同步）。 */
  public static onForeground: (() => void) | null = null;
  /** 应用退入后台回调（由 DesignIndex 注册，用于静默落盘未保存的编辑草稿）。 */
  public static onBackground: (() => void) | null = null;
}
