import { MdBlock, MdBlockType, MdDocument } from '@ohos/domain';
import { MarkdownParser, MdBlockView } from '@ohos/markdown';
import { image } from '@kit.ImageKit';
import { drawing } from '@kit.ArkGraphics2D';
import { ComponentContent, UIContext } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '@ohos/common';
import { AbilityContextHolder } from '../../defaultability/AbilityContextHolder';
import { ShareAsImage } from '../../viewmodel/ShareAsImage';
import { splitOversizedBlocks } from './ShareBlockSplitter';

const LOG: Logger = new Logger('NoteShareCard');
/** 首轮分块包含的 Markdown 块数：块越少越不容易超过宿主窗口高度导致静默裁切。 */
const CHUNK_BLOCKS: number = 2;
/** 卡片宽度（vp）：必须小于窗口宽度，否则离屏渲染会被窗口裁掉左右两侧。 */
const CARD_WIDTH: number = 320;
/** 渲染密度（× 设备密度）：2x 时 320vp × 2 × 3.5 ≈ 2240px 宽，长图字迹清晰可读。 */
const BASE_SCALE: number = 2;
/** 单块快照像素高度封顶：远低于 8192px 纹理上限，杜绝 snapshot 100001 静默失败。 */
const MAX_CHUNK_HEIGHT: number = 3000;
/** 拼接总像素高度封顶：2240 × 6000 × 4B ≈ 50MB 内存上限；仅超长笔记触发降采样。 */
const MAX_TOTAL_HEIGHT: number = 6000;
/** 内容长度熔断（字符数）：解析基线 ~5ms/KB，超限即拒绝避免长时间冻结 UI。 */
const MAX_SHARE_CHARS: number = 300000;
/** 进度阶段：解析 → 渲染 → 拼接 → 保存。 */
const STAGE_PARSE: number = 0;
const STAGE_RENDER: number = 1;
const STAGE_STITCH: number = 2;
const STAGE_SAVE: number = 3;

/** 分享进度状态：@Trace 字段驱动进度弹窗刷新，cancelled 由用户返回/点击蒙层置位。 */
@ObservedV2
export class ShareProgressState {
  @Trace stage: number = STAGE_PARSE;
  @Trace done: number = 0;
  @Trace total: number = 1;
  cancelled: boolean = false;
}

/** 分享控制器：宿主页面调用 share(title, markdown) 触发离屏渲染并拉起分享。 */
export class ShareCardController {
  public share: (title: string, markdown: string) => void =
    (_title: string, _markdown: string): void => {};
  /** 分享前置流程（读取文件等）失败时显式提示。 */
  public notifyError: (message: ResourceStr) => void = (_message: ResourceStr): void => {};
}

/** 全局控制器注册点：常驻挂载的 NoteShareCard 在 aboutToAppear 注册，供其他页面复用。 */
export class ShareCardHost {
  public static controller: ShareCardController | null = null;
}

/** 进度弹窗参数载荷（供 openCustomDialog + ComponentContent 使用）。 */
class ShareProgressParams {
  state: ShareProgressState = new ShareProgressState();
}

@Builder
function buildShareProgressDialog(params: ShareProgressParams) {
  ShareProgressDialog({ state: params.state })
}

/** 分享进度弹窗（系统 openCustomDialog 托管蒙层与返回关闭）。 */
@ComponentV2
struct ShareProgressDialog {
  @Param state: ShareProgressState = new ShareProgressState();

  build() {
    Column({ space: 14 }) {
      LoadingProgress()
        .width(36)
        .height(36)
        .color($r('app.color.design_accent'))
      Text(this.state.stage === STAGE_PARSE ? $r('app.string.share_stage_parse') :
        this.state.stage === STAGE_RENDER ? $r('app.string.share_stage_render',
          Math.min(this.state.done, this.state.total), this.state.total) :
        this.state.stage === STAGE_STITCH ? $r('app.string.share_stage_stitch') :
        $r('app.string.share_stage_save'))
        .fontSize(14)
        .fontColor($r('app.color.design_text_primary'))
        .maxLines(2)
    }
    .width(260)
    .padding(24)
    .borderRadius(24)
    .backgroundColor($r('app.color.design_surface_solid'))
    .border({ width: 1, color: $r('app.color.design_stroke') })
    .shadow({ radius: 24, color: $r('app.color.design_shadow'), offsetY: 8 })
  }
}

/** 进度弹窗句柄：封装 openCustomDialog / closeCustomDialog 与用户主动关闭的取消语义。 */
class ShareProgressHandle {
  private contentNode: ComponentContent<ShareProgressParams> | null = null;
  private uiContext: UIContext | null = null;
  private selfClosing: boolean = false;

  public open(uiContext: UIContext, state: ShareProgressState): void {
    const params: ShareProgressParams = new ShareProgressParams();
    params.state = state;
    const node: ComponentContent<ShareProgressParams> =
      new ComponentContent<ShareProgressParams>(uiContext, wrapBuilder(buildShareProgressDialog), params);
    this.contentNode = node;
    this.uiContext = uiContext;
    this.selfClosing = false;
    uiContext.getPromptAction().openCustomDialog(node, {
      alignment: DialogAlignment.Center,
      maskColor: $r('app.color.design_dim'),
      autoCancel: true,
      onDidDisappear: (): void => {
        if (this.selfClosing) {
          this.selfClosing = false;
        } else {
          state.cancelled = true;
        }
        if (this.contentNode === node) {
          this.contentNode = null;
        }
        try {
          node.dispose();
        } catch (_err) {
        }
      }
    }).catch((error: BusinessError): void => {
      LOG.error(`open share progress dialog failed, code=${error.code}, message=${error.message}`);
      state.cancelled = true;
      if (this.contentNode === node) {
        this.contentNode = null;
      }
      try {
        node.dispose();
      } catch (_err) {
      }
    });
  }

  public close(): void {
    const node: ComponentContent<ShareProgressParams> | null = this.contentNode;
    const ui: UIContext | null = this.uiContext;
    if (node === null || ui === null) {
      return;
    }
    this.selfClosing = true;
    this.contentNode = null;
    ui.getPromptAction().closeCustomDialog(node).catch((error: BusinessError): void => {
      LOG.warn(`close share progress dialog skipped, code=${error.code}`);
    });
  }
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
  @Param showCodeLineNumbers: boolean = true;
  @Local cardTitle: string = '';
  @Local chunks: MdBlock[][] = [];
  private progress: ShareProgressState = new ShareProgressState();
  private progressHandle: ShareProgressHandle = new ShareProgressHandle();
  private busy: boolean = false;

  aboutToAppear(): void {
    ShareCardHost.controller = this.controller;
    this.controller.share = (title: string, markdown: string): void => {
      this.beginShare(title, markdown);
    };
    this.controller.notifyError = (message: ResourceStr): void => {
      this.toast(message);
    };
  }

  /** 分享入口：熔断 + 先弹进度再解析（避免大笔记冻结期间无反馈）。 */
  private beginShare(title: string, markdown: string): void {
    if (this.busy) {
      this.toast($r('app.string.share_generating'));
      return;
    }
    if (markdown.trim().length === 0) {
      this.toast($r('app.string.share_empty_note'));
      return;
    }
    if (markdown.length > MAX_SHARE_CHARS) {
      this.toast($r('app.string.share_too_large'));
      return;
    }
    this.busy = true;
    this.cardTitle = title;
    this.progress.stage = STAGE_PARSE;
    this.progress.done = 0;
    this.progress.total = 1;
    this.progress.cancelled = false;
    this.progressHandle.open(this.getUIContext(), this.progress);
    // 让进度弹窗先渲染一帧，再执行同步解析（解析基线 ~5ms/KB）。
    // 红线 19（UI 线程计算卸载）：此处解析仍在 UI 线程，理论最优为 TaskPool 子线程。
    // 但 TaskPool 线程加载 @ohos/markdown HAR 受模块化线程隔离限制无法被主线程复用
    // （faqs-arkts-47），且 MdBlock 类实例跨线程结构化克隆会丢失原型（仅读字段可用、
    // 但本链路 MdBlockView/splitOversizedBlocks 依赖其行为）。跨 HAR + 原型丢失两项
    // 风险使 TaskPool 化代价高于收益，故退而求其次 = setTimeout 让帧 + 进度浮层 +
    // MAX_SHARE_CHARS 大小熔断（已满足红线 16）。若后续解析耗时可量化超标，再单独立项。
    setTimeout((): void => {
      if (this.progress.cancelled) {
        this.finishShare();
        return;
      }
      const doc: MdDocument = MarkdownParser.parse(markdown);
      if (doc.blocks.length === 0) {
        this.finishShare();
        this.toast($r('app.string.share_empty_note'));
        return;
      }
      const prepared: MdBlock[] = splitOversizedBlocks(doc.blocks);
      const chunks: MdBlock[][] = [];
      let pending: MdBlock[] = [];
      for (const b of prepared) {
        if (b.type === MdBlockType.CODE || (b.type === MdBlockType.PARAGRAPH && b.rawContent.length >= 300)) {
          if (pending.length > 0) {
            chunks.push(pending);
            pending = [];
          }
          chunks.push([b]);
        } else {
          pending.push(b);
          if (pending.length >= CHUNK_BLOCKS) {
            chunks.push(pending);
            pending = [];
          }
        }
      }
      if (pending.length > 0) {
        chunks.push(pending);
      }
      this.chunks = chunks;
      this.progress.total = chunks.length;
      this.progress.stage = STAGE_RENDER;
      this.capture()
        .then((): void => {
          this.finishShare();
        })
        .catch((error: BusinessError): void => {
          LOG.error(`capture share card failed, code=${error.code}, message=${error.message}`);
          this.toast($r('app.string.msg_share_note_failed'));
          this.finishShare();
        });
    }, 40);
  }

  private finishShare(): void {
    this.busy = false;
    this.progressHandle.close();
  }

  private toast(message: ResourceStr): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  @Builder
  blocksCard(blocks: MdBlock[], showTitle: boolean) {
    // 分享图固定浅色主题：深色模式下若沿用主题色会出现浅字配白底看不清。
    WithTheme({ colorMode: ThemeColorMode.LIGHT }) {
      Column({ space: 10 }) {
        if (showTitle) {
          Text(this.cardTitle)
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.Black)
            .width('100%')
        }
        ForEach(blocks, (block: MdBlock, index: number) => {
          MdBlockView({
            block: block,
            fontSize: this.fontSize,
            lineHeightScale: this.lineHeightScale,
            paragraphSpacingScale: this.paragraphSpacingScale,
            letterSpacing: this.letterSpacing,
            proseFontFamily: this.proseFontFamily,
            showCodeLineNumbers: this.showCodeLineNumbers,
            staticCodeLineRows: true,
            topGap: index === 0 ? 0 : 10
          })
        }, (block: MdBlock, index: number): string => `share_${index}_${block.keyHash}`)
      }
      .width(CARD_WIDTH)
      .padding(24)
      .alignItems(HorizontalAlign.Start)
      .backgroundColor(Color.White)
    }
  }

  /** 渲染单块；快照高度超过封顶时按块数递归二分（标题仅落在首个产出分块）。 */
  private async renderChunkOrSplit(chunk: MdBlock[], showTitle: boolean, scale: number,
    parts: image.PixelMap[]): Promise<void> {
    if (this.progress.cancelled) {
      return;
    }
    const snapshot = this.getUIContext().getComponentSnapshot();
    let part: image.PixelMap;
    try {
      part = await snapshot.createFromBuilder((): void => {
        this.blocksCard(chunk, showTitle);
      }, 60, true, { scale: scale });
    } catch (error) {
      if (chunk.length === 1 && scale > 0.5) {
        LOG.warn(`single block snapshot failed at scale=${scale}, retrying at half scale`);
        await this.renderChunkOrSplit(chunk, showTitle, scale * 0.5, parts);
        return;
      }
      throw error as Error;
    }
    const info: image.ImageInfo = await part.getImageInfo();
    if (info.size.height > MAX_CHUNK_HEIGHT && chunk.length > 1) {
      part.release();
      const mid: number = Math.floor(chunk.length / 2);
      await this.renderChunkOrSplit(chunk.slice(0, mid), showTitle, scale, parts);
      await this.renderChunkOrSplit(chunk.slice(mid), false, scale, parts);
      return;
    }
    parts.push(part);
    this.progress.done = parts.length;
    this.progress.total = Math.max(this.chunks.length, parts.length);
  }

  /** 按块渲染并做像素高度封顶；用户取消时释放已渲染分块并返回空数组。 */
  private async renderAdaptive(scale: number): Promise<image.PixelMap[]> {
    const parts: image.PixelMap[] = [];
    for (let i = 0; i < this.chunks.length; i++) {
      if (this.progress.cancelled) {
        for (const part of parts) {
          part.release();
        }
        return [];
      }
      await this.renderChunkOrSplit(this.chunks[i], i === 0, scale, parts);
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
    if (this.chunks.length === 0) {
      return;
    }
    let scale: number = BASE_SCALE;
    let parts: image.PixelMap[] = [];
    let big: image.PixelMap | null = null;
    try {
      parts = await this.renderAdaptive(scale);
      if (parts.length === 0) {
        return;
      }
      let total: number = await this.totalHeight(parts);
      if (total > MAX_TOTAL_HEIGHT) {
        // 超长笔记：仅此时按总像素高度比例降采样（常规笔记恒为 2x 全清晰度）。
        for (const part of parts) {
          part.release();
        }
        parts = [];
        scale = BASE_SCALE * MAX_TOTAL_HEIGHT / total;
        parts = await this.renderAdaptive(scale);
        if (parts.length === 0) {
          return;
        }
        total = await this.totalHeight(parts);
        this.toast($r('app.string.share_compressed'));
      }
      this.progress.stage = STAGE_STITCH;
      let width: number = 0;
      const infos: image.ImageInfo[] = [];
      for (const part of parts) {
        const info: image.ImageInfo = await part.getImageInfo();
        infos.push(info);
        if (info.size.width > width) {
          width = info.size.width;
        }
      }
      // 兼容单块半缩放重试：若某块宽度小于目标画布宽，按比例放大对齐后再计算总高度。
      let alignedTotal: number = 0;
      for (let i = 0; i < parts.length; i++) {
        const info: image.ImageInfo = infos[i];
        if (info.size.width > 0 && info.size.width < width) {
          const ratio: number = width / info.size.width;
          await parts[i].scale(ratio, ratio);
          infos[i] = await parts[i].getImageInfo();
        }
        alignedTotal += infos[i].size.height;
      }
      total = alignedTotal;
      big = image.createPixelMapSync({
        size: { width: width, height: total },
        pixelFormat: image.PixelMapFormat.RGBA_8888,
        editable: true
      });
      const canvas: drawing.Canvas = new drawing.Canvas(big);
      canvas.drawColor({ alpha: 255, red: 255, green: 255, blue: 255 });
      let y: number = 0;
      for (let i = 0; i < parts.length; i++) {
        canvas.drawImage(parts[i], 0, y);
        y += infos[i].size.height;
        parts[i].release();
      }
      parts = [];
      LOG.info(`share image ${width}x${total} chunks=${this.chunks.length} scale=${scale.toFixed(3)}`);
      if (this.progress.cancelled) {
        return;
      }
      this.progress.stage = STAGE_SAVE;
      const context = AbilityContextHolder.context;
      if (context !== undefined) {
        await ShareAsImage.share(context, big, this.cardTitle);
      }
    } finally {
      for (const part of parts) {
        try {
          part.release();
        } catch (_err) {
        }
      }
      if (big !== null) {
        try {
          big.release();
        } catch (_err) {
        }
      }
    }
  }

  build() {
    Column()
      .width(0)
      .height(0)
  }
}
