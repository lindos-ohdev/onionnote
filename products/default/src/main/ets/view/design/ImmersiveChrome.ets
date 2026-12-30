import { LengthMetrics, uiMaterial } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import {
  hdsMaterial,
  HdsNavigationTitleBarStyle,
  ScrollEffectOptions,
  ScrollEffectType,
  SystemMaterialParams
} from '@kit.UIDesignKit';
import { ImmersiveWindow } from '../../defaultability/ImmersiveWindow';

/**
 * 沉浸式顶栏视觉与系统栏常量工厂（单一事实源，供 DesignIndex 四页与 EditorPane 阅读态共用）。
 */
export class ImmersiveChrome {
  /** 深色模式状态栏浅色图标/文字（复用 ImmersiveWindow 单一常量源）。 */
  public static readonly STATUS_BAR_DARK_CONTENT: string = ImmersiveWindow.STATUS_BAR_DARK_CONTENT;
  /** 浅色模式状态栏深色图标/文字（复用 ImmersiveWindow 单一常量源）。 */
  public static readonly STATUS_BAR_LIGHT_CONTENT: string = ImmersiveWindow.STATUS_BAR_LIGHT_CONTENT;
  /** HdsNavigation 渐进模糊高斯半径（统一四页模糊强度）。 */
  public static readonly GRADIENT_BLUR_RADIUS: number = 24;
  /** HdsNavigation 渐进模糊完成滚动距离（vp）。 */
  public static readonly GRADIENT_BLUR_END_OFFSET_VP: number = 36;

  /** 返回当前深浅色对应的状态栏内容前景色。 */
  public static statusBarContentColor(isDark: boolean): string {
    return ImmersiveWindow.resolveStatusBarContentColor(isDark);
  }

  /**
   * 沉浸光感渐进模糊顶栏的静止/滚动后显式深浅对比样式（单一事实源，供首页三页与 EditorPane 阅读态共用）。
   * 显式声明 contentStyle.titleStyle.mainTitleColor 是硬性要求：HdsNavigation 未设置 systemBarStyle 时
   * 会取主标题栏字体颜色作为系统状态栏文字颜色，缺省时在浅色模式下会被 C++ 层强行改写为 #FFFFFFFF（白字隐形）。
   */
  public static titleBarStyle(scrolled: boolean): HdsNavigationTitleBarStyle {
    return {
      backgroundStyle: scrolled ? {
        backgroundColor: Color.Transparent,
        blurRadius: ImmersiveChrome.GRADIENT_BLUR_RADIUS
      } : {
        backgroundColor: Color.Transparent
      },
      contentStyle: {
        titleStyle: {
          mainTitleColor: $r('app.color.design_text_primary'),
          subTitleColor: $r('app.color.design_text_secondary')
        },
        backIconStyle: {
          iconColor: $r('app.color.design_text_primary')
        },
        menuStyle: {
          iconColor: $r('app.color.design_text_primary')
        }
      }
    };
  }

  /** 返回统一的 HdsNavigation 渐进模糊滚动配置。 */
  public static scrollEffectOpts(): ScrollEffectOptions {
    return {
      enableScrollEffect: true,
      scrollEffectType: ScrollEffectType.IMMERSIVE_GRADIENT_BLUR,
      blurEffectiveStartOffset: LengthMetrics.vp(0),
      blurEffectiveEndOffset: LengthMetrics.vp(ImmersiveChrome.GRADIENT_BLUR_END_OFFSET_VP)
    };
  }

  /** 返回统一的 HdsNavigation 系统材质配置。 */
  public static systemMaterialEffect(): SystemMaterialParams {
    return {
      materialType: hdsMaterial.MaterialType.ADAPTIVE,
      materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
    };
  }

  /** API 26+ 创建顶栏圆形按钮原生超薄沉浸液态玻璃材质；旧版本返回 undefined 走毛玻璃回退。 */
  public static createHeaderGlassMaterial(): uiMaterial.ImmersiveMaterial | undefined {
    try {
      if (deviceInfo.sdkApiVersion >= 26) {
        return new uiMaterial.ImmersiveMaterial({
          style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
          applyShadow: true,
          interactive: true
        });
      }
    } catch (_error) {
    }
    return undefined;
  }
}
