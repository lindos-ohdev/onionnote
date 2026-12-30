import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { KeyboardAvoidMode, window } from '@kit.ArkUI';
import { AbilityContextHolder } from './AbilityContextHolder';
import { ImmersiveWindow } from './ImmersiveWindow';

const DOMAIN = 0x0000;

export default class DefaultAbility extends UIAbility {
  onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onCreate');
    // 注册 Ability 上下文，供视图模型启动外部链接（系统浏览器）。
    AbilityContextHolder.context = this.context;
    AbilityContextHolder.systemColorMode = this.context.config.colorMode;
    this.extractLaunchWant(want);
  }

  onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onNewWant');
    this.extractLaunchWant(want);
  }

  private extractLaunchWant(want: Want): void {
    this.extractShortcutWant(want);
    this.extractOpenUriWant(want);
  }

  private extractShortcutWant(want: Want): void {
    const params: Record<string, Object> | undefined = want.parameters;
    if (params === undefined) {
      return;
    }
    const actionRaw: Object | undefined = params['shortcutAction'];
    if (typeof actionRaw === 'string' && actionRaw.length > 0) {
      const notePathRaw: Object | undefined = params['notePath'];
      const taskTextRaw: Object | undefined = params['taskText'];
      AbilityContextHolder.pendingShortcutNotePath =
        typeof notePathRaw === 'string' ? notePathRaw.trim() : '';
      AbilityContextHolder.pendingShortcutTaskText =
        typeof taskTextRaw === 'string' ? taskTextRaw.trim() : '';
      AbilityContextHolder.pendingShortcutAction = actionRaw;
      if (AbilityContextHolder.onShortcutAction !== null) {
        AbilityContextHolder.onShortcutAction();
      }
    }
  }

  private extractOpenUriWant(want: Want): void {
    let candidate: string = typeof want.uri === 'string' ? want.uri.trim() : '';
    if (candidate.length === 0 && want.parameters !== undefined) {
      const uriKeys: string[] = ['uri', 'ohos.ability.params.uri'];
      for (const key of uriKeys) {
        const value: Object | undefined = want.parameters[key];
        if (typeof value === 'string' && value.trim().length > 0) {
          candidate = value.trim();
          break;
        }
      }
    }
    if (candidate.length === 0) {
      return;
    }
    if (candidate.startsWith('file://') || candidate.startsWith('content://') ||
      candidate.startsWith('datashare://') || candidate.startsWith('/')) {
      AbilityContextHolder.pendingOpenUri = candidate;
      if (AbilityContextHolder.onOpenUri !== null) {
        AbilityContextHolder.onOpenUri();
      }
    }
  }

  onDestroy(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // Main window is created, set main page for this ability
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageCreate');

    // 唯一 @Entry：Material 3 单页架构（首页四页签 + 页内工作台全屏子视图）。
    windowStage.loadContent('pages/DesignIndex', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'testTag', 'Succeeded in loading the content.');
      // 键盘避让默认压缩模式：弹窗与浮层不会被键盘遮挡。
      // 窄屏编辑器进入键盘交互态时，DesignIndex 会临时切换为 NONE 避让，
      // 使底部悬浮导航栏沉到键盘下方、编辑工具栏紧贴键盘上沿。
      const mainWin = windowStage.getMainWindowSync();
      mainWin.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
      // 记录主窗口并在 loadContent 生效后立即同步状态栏前景色（避免首帧闪烁及 setColorMode 乱序竞态）。
      AbilityContextHolder.mainWindow = mainWin;
      AbilityContextHolder.systemColorMode = this.context.config.colorMode;
      AbilityContextHolder.syncSystemBarColors();
      // 2in1 沉浸式：隐藏系统标题栏（保留三键下沉页面区），由应用 chrome 接管。
      // 文档要求 setWindowDecorVisible 在 loadContent 生效后调用，故置于本回调内。
      ImmersiveWindow.apply(mainWin);
    });

    try {
      const mainWindow = windowStage.getMainWindowSync();
      mainWindow.setWindowLayoutFullScreen(true);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to set layout fullscreen. Cause: %{public}s', JSON.stringify(err));
    }
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    if (newConfig.colorMode !== undefined) {
      AbilityContextHolder.systemColorMode = newConfig.colorMode;
      AbilityContextHolder.syncSystemBarColors();
    }
  }

  onWindowStageDestroy(): void {
    // Main window is destroyed, release UI related resources
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
    AbilityContextHolder.mainWindow = undefined;
  }

  onForeground(): void {
    // Ability has brought to foreground
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground');
    AbilityContextHolder.systemColorMode = this.context.config.colorMode;
    AbilityContextHolder.syncSystemBarColors();
    if (AbilityContextHolder.onForeground !== null) {
      AbilityContextHolder.onForeground();
    }
  }

  onBackground(): void {
    // Ability has back to background
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
    if (AbilityContextHolder.onBackground !== null) {
      AbilityContextHolder.onBackground();
    }
  }
}
