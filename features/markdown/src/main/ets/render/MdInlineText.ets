import { MdInlineSegment } from '@ohos/domain';
import { TypographyRhythm } from './TypographyRhythm';

/**
 * 行内内容渲染：把拍平后的片段渲染为带样式的 Span 序列。
 * 含 imageTarget 的片段解析成功后渲染为行内 ImageSpan（列表/引用/表头内的图片）。
 */
@ComponentV2
export struct MdInlineText {
  /** 行内图片统一渲染高度（vp）：行内场景限制尺寸，点击可全屏预览。 */
  private static readonly INLINE_IMAGE_HEIGHT: number = 112;
  @Param segments: MdInlineSegment[] = [];
  @Param fontSize: number = 16;
  @Param lineHeightScale: number = 1.6;
  @Param letterSpacing: number = 0;
  @Param proseFontFamily: string = 'HarmonyOS Sans';
  @Param textAlignment: TextAlign = TextAlign.Start;
  @Param forceBold: boolean = false;
  @Event onOpenLink: (target: string, kind: string) => void =
    (target: string, kind: string): void => {};
  @Event onOpenTag: (tag: string) => void = (tag: string): void => {};
  @Event onSelectionChange: (active: boolean) => void = (_active: boolean): void => {};
  /** 解析图片资源为可加载的 URI。 */
  @Event onResolveAsset: (target: string, onResult: (uri: string) => void) => void =
    (target: string, onResult: (uri: string) => void): void => {};
  /** 点击行内图片全屏预览。 */
  @Event onPreviewImage: (uri: string) => void = (_uri: string): void => {};
  /** 与 segments 下标对齐的已解析图片 URI（空串表示未解析或缺失）。 */
  @Local imageUris: string[] = [];

  aboutToAppear(): void {
    for (let index = 0; index < this.segments.length; index++) {
      const segment: MdInlineSegment = this.segments[index];
      if (segment.imageTarget.length === 0) {
        continue;
      }
      const slot: number = index;
      const target: string = segment.imageTarget;
      this.onResolveAsset(target, (uri: string): void => {
        this.imageUris[slot] = uri;
      });
    }
  }

  build() {
    Text() {
      ForEach(this.segments, (segment: MdInlineSegment, index: number) => {
        if (segment.imageTarget.length > 0 && this.resolvedUri(index).length > 0) {
          ImageSpan(this.resolvedUri(index))
            .height(MdInlineText.INLINE_IMAGE_HEIGHT)
            .objectFit(ImageFit.Contain)
            .verticalAlign(ImageSpanAlignment.CENTER)
            .borderRadius(6)
            .onClick(() => {
              this.onPreviewImage(this.resolvedUri(index));
            })
        } else if (segment.imageTarget.length > 0) {
          Span(segment.text)
            .fontSize(this.fontSize)
            .fontFamily(this.proseFontFamily)
            .letterSpacing(this.letterSpacing)
            .fontColor($r('app.color.md_text_secondary'))
        } else if (segment.linkKind.length > 0 || segment.tag.length > 0) {
          Span(segment.text)
            .fontSize(segment.code ? this.fontSize - 1 : this.fontSize)
            .fontWeight(segment.bold || this.forceBold ? FontWeight.Bold : FontWeight.Normal)
            .fontStyle(segment.italic ? FontStyle.Italic : FontStyle.Normal)
            .fontColor(this.segmentColor(segment))
            .fontFamily(segment.code ? 'monospace' : this.proseFontFamily)
            .letterSpacing(segment.code ? 0 : this.letterSpacing)
            .textBackgroundStyle(segment.highlight
              ? { color: $r('app.color.md_highlight_bg'), radius: 4 }
              : { color: Color.Transparent, radius: 0 })
            .decoration({
              type: segment.strike ? TextDecorationType.LineThrough : TextDecorationType.None,
              color: $r('app.color.md_text_primary')
            })
            .onClick(() => {
              this.handleClick(segment);
            })
        } else {
          Span(segment.text)
            .fontSize(segment.code ? this.fontSize - 1 : this.fontSize)
            .fontWeight(segment.bold || this.forceBold ? FontWeight.Bold : FontWeight.Normal)
            .fontStyle(segment.italic ? FontStyle.Italic : FontStyle.Normal)
            .fontColor(this.segmentColor(segment))
            .fontFamily(segment.code ? 'monospace' : this.proseFontFamily)
            .letterSpacing(segment.code ? 0 : this.letterSpacing)
            .textBackgroundStyle(segment.highlight
              ? { color: $r('app.color.md_highlight_bg'), radius: 4 }
              : { color: Color.Transparent, radius: 0 })
            .decoration({
              type: segment.strike ? TextDecorationType.LineThrough : TextDecorationType.None,
              color: $r('app.color.md_text_primary')
            })
        }
      }, (segment: MdInlineSegment, index: number): string =>
        `${index}_${segment.text}_${this.resolvedUri(index)}`)
    }
    .width('100%')
    .fontSize(this.fontSize)
    .lineHeight(TypographyRhythm.lineHeightPx(this.fontSize, this.lineHeightScale))
    .letterSpacing(this.letterSpacing)
    .fontFamily(this.proseFontFamily)
    .textAlign(this.textAlignment)
    .fontColor($r('app.color.md_text_primary'))
    .copyOption(CopyOptions.LocalDevice)
    .onTextSelectionChange((selectionStart: number, selectionEnd: number) => {
      this.onSelectionChange(selectionEnd > selectionStart);
    })
  }

  /** 取已解析的行内图片 URI；越界或未解析返回空串。 */
  private resolvedUri(index: number): string {
    if (index < 0 || index >= this.imageUris.length) {
      return '';
    }
    const uri: string = this.imageUris[index];
    return uri === undefined ? '' : uri;
  }

  private segmentColor(segment: MdInlineSegment): ResourceColor {
    if (segment.linkKind.length > 0) {
      return $r('app.color.md_accent');
    }
    if (segment.tag.length > 0) {
      return $r('app.color.md_accent');
    }
    if (segment.code) {
      return $r('app.color.md_text_secondary');
    }
    return $r('app.color.md_text_primary');
  }

  private handleClick(segment: MdInlineSegment): void {
    if (segment.tag.length > 0) {
      this.onOpenTag(segment.tag);
      return;
    }
    if (segment.linkKind.length > 0) {
      this.onOpenLink(segment.linkTarget, segment.linkKind);
    }
  }
}
