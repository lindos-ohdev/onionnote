import { LengthMetrics, uiMaterial } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import {
  hdsMaterial,
  ScrollEffectOptions,
  ScrollEffectType,
  SystemMaterialParams
} from '@kit.UIDesignKit';

/**
 * 沉浸式顶栏视觉与系统栏常量工厂（单一事实源，供 DesignIndex 四页与 EditorPane 阅读态共用）。
 */
export class ImmersiveChrome {
  /** 深色模式状态栏浅色图标/文字（与 dark/element/color.json 中 design_text_primary 一致）。 */
  public static readonly STATUS_BAR_DARK_CONTENT: string = '#F5EFEA';
  /** 浅色模式状态栏深色图标/文字（与 base/element/color.json 中 design_text_primary 一致）。 */
  public static readonly STATUS_BAR_LIGHT_CONTENT: string = '#1D1B18';
  /** HdsNavigation 渐进模糊高斯半径（统一四页模糊强度）。 */
  public static readonly GRADIENT_BLUR_RADIUS: number = 24;
  /** HdsNavigation 渐进模糊完成滚动距离（vp）。 */
  public static readonly GRADIENT_BLUR_END_OFFSET_VP: number = 36;

  /** 返回当前深浅色对应的状态栏内容前景色。 */
  public static statusBarContentColor(isDark: boolean): string {
    return isDark ? ImmersiveChrome.STATUS_BAR_DARK_CONTENT : ImmersiveChrome.STATUS_BAR_LIGHT_CONTENT;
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
