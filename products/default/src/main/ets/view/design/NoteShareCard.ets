import { MdBlock, MdDocument } from '@ohos/domain';
import { MarkdownParser, MdBlockView } from '@ohos/markdown';
import { image } from '@kit.ImageKit';
import { drawing } from '@kit.ArkGraphics2D';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '@ohos/common';
import { AbilityContextHolder } from '../../defaultability/AbilityContextHolder';
import { ShareAsImage } from '../../viewmodel/ShareAsImage';

const LOG: Logger = new Logger('NoteShareCard');
/** 单块卡片包含的 Markdown 块数：块越少单张快照越稳，拼接总高度不受纹理上限影响。 */
const CHUNK_BLOCKS: number = 6;
/** 卡片宽度（vp）：必须小于窗口宽度，否则离屏渲染会被窗口裁掉左右两侧。 */
const CARD_WIDTH: number = 320;
/** 首轮快照缩放（× 设备密度）：320vp × 3.5 ≈ 1120px，清晰且完整。 */
const BASE_SCALE: number = 1;
/** 单张纹理高度上限保护。 */
const MAX_TEXTURE_HEIGHT: number = 8000;

/** 分享控制器：宿主页面调用 share(title, markdown) 触发离屏渲染并拉起分享。 */
export class ShareCardController {
  public share: (title: string, markdown: string) => void =
    (_title: string, _markdown: string): void => {};
}

/** 全局控制器注册点：常驻挂载的 NoteShareCard 在 aboutToAppear 注册，供其他页面复用。 */
export class ShareCardHost {
  public static controller: ShareCardController | null = null;
}

/**
 * 笔记分享卡片：把 Markdown 按块切成多段离屏渲染，再纵向拼接成整篇长图。
 * 组件本身不占布局（0×0），由宿主页面常驻挂载以承接分享调用。
 */
@ComponentV2
export struct NoteShareCard {
  @Param controller: ShareCardController = new ShareCardController();
  @Param fontSize: number = 16;
  @Param lineHeightScale: number = 1.6;
  @Param paragraphSpacingScale: number = 1.0;
  @Param letterSpacing: number = 0;
  @Param proseFontFamily: string = 'HarmonyOS Sans';
  @Local cardTitle: string = '';
  @Local chunks: MdBlock[][] = [];

  aboutToAppear(): void {
    ShareCardHost.controller = this.controller;
    this.controller.share = (title: string, markdown: string): void => {
      this.cardTitle = title;
      const doc: MdDocument = MarkdownParser.parse(markdown);
      const chunks: MdBlock[][] = [];
      for (let i = 0; i < doc.blocks.length; i += CHUNK_BLOCKS) {
        const part: MdBlock[] = [];
        for (let j = i; j < doc.blocks.length && j < i + CHUNK_BLOCKS; j++) {
          part.push(doc.blocks[j]);
        }
        chunks.push(part);
      }
      this.chunks = chunks;
      this.capture().catch((): void => {
      });
    };
  }

  @Builder
  chunkCard(chunkIndex: number) {
    // 分享图固定浅色主题：深色模式下若沿用主题色会出现浅字配白底看不清。
    WithTheme({ colorMode: ThemeColorMode.LIGHT }) {
      Column({ space: 10 }) {
        if (chunkIndex === 0) {
          Text(this.cardTitle)
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.Black)
            .width('100%')
        }
        ForEach(this.chunks[chunkIndex], (block: MdBlock, index: number) => {
          MdBlockView({
            block: block,
            fontSize: this.fontSize,
            lineHeightScale: this.lineHeightScale,
            paragraphSpacingScale: this.paragraphSpacingScale,
            letterSpacing: this.letterSpacing,
            proseFontFamily: this.proseFontFamily,
            topGap: index === 0 ? 0 : 10
          })
        }, (block: MdBlock, index: number): string => `share_${chunkIndex}_${index}_${block.keyHash}`)
      }
      .width(CARD_WIDTH)
      .padding(24)
      .alignItems(HorizontalAlign.Start)
      .backgroundColor(Color.White)
    }
  }

  /** 渲染全部分块并返回像素高度合计。 */
  private async renderChunks(scale: number): Promise<image.PixelMap[]> {
    const snapshot = this.getUIContext().getComponentSnapshot();
    const parts: image.PixelMap[] = [];
    for (let i = 0; i < this.chunks.length; i++) {
      const part: image.PixelMap = await snapshot.createFromBuilder(() => {
        this.chunkCard(i);
      }, 60, true, { scale: scale });
      parts.push(part);
    }
    return parts;
  }

  private async totalHeight(parts: image.PixelMap[]): Promise<number> {
    let total: number = 0;
    for (const part of parts) {
      const info: image.ImageInfo = await part.getImageInfo();
      total += info.size.height;
    }
    return total;
  }

  private async capture(): Promise<void> {
    try {
      if (this.chunks.length === 0) {
        return;
      }
      let scale: number = BASE_SCALE;
      let parts: image.PixelMap[] = await this.renderChunks(scale);
      let total: number = await this.totalHeight(parts);
      if (total > MAX_TEXTURE_HEIGHT) {
        // 超长笔记按比例整体缩小后重渲染，保证一张图完整包含全文。
        for (const part of parts) {
          part.release();
        }
        scale = BASE_SCALE * MAX_TEXTURE_HEIGHT / total;
        parts = await this.renderChunks(scale);
        total = await this.totalHeight(parts);
      }
      const firstInfo: image.ImageInfo = await parts[0].getImageInfo();
      const width: number = firstInfo.size.width;
      const big: image.PixelMap = image.createPixelMapSync({
        size: { width: width, height: total },
        pixelFormat: image.PixelMapFormat.RGBA_8888,
        editable: true
      });
      const canvas: drawing.Canvas = new drawing.Canvas(big);
      let y: number = 0;
      for (const part of parts) {
        const info: image.ImageInfo = await part.getImageInfo();
        canvas.drawImage(part, 0, y);
        y += info.size.height;
        part.release();
      }
      LOG.info(`share image ${width}x${total} chunks=${this.chunks.length} scale=${scale.toFixed(3)}`);
      const context = AbilityContextHolder.context;
      if (context !== undefined) {
        await ShareAsImage.share(context, big, this.cardTitle);
      }
      big.release();
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      LOG.error(`capture share card failed, code=${err.code}, message=${err.message}`);
    }
  }

  build() {
    Column()
      .width(0)
      .height(0)
  }
}
