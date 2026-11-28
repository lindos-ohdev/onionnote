/**
 * 统一三点「更多操作」矢量图标（单节点 SVG Image >= 16vp，替代微粒 Circle 组合）：
 * - 避免 sys.symbol.more 渲染成四宫格图标而与视图切换/更多页混淆
 * - 单节点渲染降低虚拟滚动列表开销并保证图标尺寸 >= 12vp 合规阈值
 */
@ComponentV2
export struct MoreDotsIcon {
  @Param iconSize: number = 18;
  @Param tintColor: ResourceColor = $r('sys.color.ohos_id_color_text_secondary');
  @Param iconOpacity: number = 0.85;

  build() {
    Image($r('app.media.ic_more_horiz'))
      .width(this.iconSize)
      .height(this.iconSize)
      .objectFit(ImageFit.Contain)
      .fillColor(this.tintColor)
      .opacity(this.iconOpacity)
  }
}
