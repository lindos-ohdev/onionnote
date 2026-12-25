import { FlowEdge, FlowGraph, FlowNode, MermaidFlow } from './MermaidFlow';

interface EdgeBadge {
  key: string;
  label: string;
  x: number;
  y: number;
}

/**
 * Mermaid 流程图原生渲染器。
 *
 * - 连线与箭头由 ArkUI Canvas 绘制（直连或平滑贝塞尔曲线）；
 * - 节点由原生 ArkUI 组件渲染（自动跟随深浅色主题、精确居中、圆角/胶囊/圆/菱形区分）；
 * - 支持横向滚动容器（宽图不裁切，窄图居中展示）与连线标签胶囊；
 * - 监听 `source` 变化自动重新解析与重绘。
 */
@ComponentV2
export struct MdMermaidView {
  @Param source: string = '';
  /** 根节点标识（通常为当前笔记名），会高亮显示。 */
  @Param rootNodeId: string = '';
  @Local graph: FlowGraph = new FlowGraph();
  @Local edgeBadges: EdgeBadge[] = [];
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private context: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private canvasReady: boolean = false;

  aboutToAppear(): void {
    this.rebuildGraph();
  }

  @Monitor('source', 'rootNodeId')
  onSourceChanged(): void {
    this.rebuildGraph();
    if (this.canvasReady) {
      this.drawGraph();
    }
  }

  private rebuildGraph(): void {
    // 解析异常时降级为展示源码，避免因非法图表导致应用崩溃。
    try {
      this.graph = MermaidFlow.parse(this.source);
    } catch (_error) {
      this.graph = new FlowGraph();
    }
    for (const node of this.graph.nodes) {
      node.root = node.id === this.rootNodeId;
    }
    this.edgeBadges = this.computeEdgeBadges();
  }

  private computeEdgeBadges(): EdgeBadge[] {
    const badges: EdgeBadge[] = [];
    for (let i = 0; i < this.graph.edges.length; i++) {
      const edge: FlowEdge = this.graph.edges[i];
      if (edge.label.length === 0) {
        continue;
      }
      const from: FlowNode | undefined = this.findNode(edge.from);
      const to: FlowNode | undefined = this.findNode(edge.to);
      if (from === undefined || to === undefined) {
        continue;
      }
      const pts: number[] = this.edgeEndpoints(from, to);
      const badge: EdgeBadge = {
        key: `el_${i}_${edge.from}_${edge.to}`,
        label: edge.label,
        x: (pts[0] + pts[2]) / 2,
        y: (pts[1] + pts[3]) / 2
      };
      badges.push(badge);
    }
    return badges;
  }

  private nodeRadius(node: FlowNode): number {
    if (node.shape === 'circle') {
      return node.nodeHeight / 2;
    }
    if (node.shape === 'rounded') {
      return 18;
    }
    return 9;
  }

  build() {
    Column() {
      if (this.graph.valid) {
        Scroll() {
          Row() {
            Stack() {
              Canvas(this.context)
                .width(this.graph.graphWidth)
                .height(this.graph.graphHeight)
                .onReady((): void => {
                  this.canvasReady = true;
                  this.drawGraph();
                })

              ForEach(this.graph.nodes, (node: FlowNode) => {
                Column() {
                  Text(node.label)
                    .fontSize(12.5)
                    .lineHeight(17)
                    .fontWeight(node.root ? FontWeight.Bold : FontWeight.Medium)
                    .fontColor(node.root ? $r('app.color.md_accent') : $r('app.color.md_text_primary'))
                    .textAlign(TextAlign.Center)
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .width(node.nodeWidth)
                .height(node.nodeHeight)
                .padding({ left: 10, right: 10 })
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .borderRadius(this.nodeRadius(node))
                .backgroundColor(node.root ? $r('app.color.md_accent_weak') : $r('app.color.md_card_bg'))
                .border({
                  width: node.root ? 1.5 : 1,
                  color: node.root ? $r('app.color.md_accent') : $r('app.color.md_divider')
                })
                .position({ x: node.x, y: node.y })
              }, (node: FlowNode): string => `mn_${node.id}_${node.label}_${node.x}_${node.y}`)

              ForEach(this.edgeBadges, (badge: EdgeBadge) => {
                Text(badge.label)
                  .fontSize(10.5)
                  .fontColor($r('app.color.md_text_secondary'))
                  .padding({ left: 6, right: 6, top: 1, bottom: 1 })
                  .borderRadius(6)
                  .backgroundColor($r('app.color.md_card_bg'))
                  .border({ width: 0.5, color: $r('app.color.md_divider') })
                  .position({ x: badge.x, y: badge.y })
                  .translate({ x: '-50%', y: '-50%' })
              }, (badge: EdgeBadge): string => badge.key)
            }
            .width(this.graph.graphWidth)
            .height(this.graph.graphHeight)
          }
          .constraintSize({ minWidth: '100%' })
          .justifyContent(FlexAlign.Center)
        }
        .width('100%')
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      } else {
        Text(this.source)
          .fontSize(11)
          .fontFamily('monospace')
          .fontColor($r('app.color.md_text_secondary'))
          .width('100%')
          .padding(10)
          .borderRadius(8)
          .backgroundColor($r('app.color.md_card_bg'))
      }
    }
    .width('100%')
    .padding({ top: 8, bottom: 8, left: 6, right: 6 })
    .borderRadius(12)
    .border({ width: 0.5, color: $r('app.color.md_divider') })
    .alignItems(HorizontalAlign.Center)
  }

  /** 计算连线起点与终点坐标 `[x1, y1, x2, y2]`。 */
  private edgeEndpoints(from: FlowNode, to: FlowNode): number[] {
    if (this.graph.horizontal) {
      if (this.graph.reversed) {
        return [
          from.x,
          from.y + from.nodeHeight / 2,
          to.x + to.nodeWidth,
          to.y + to.nodeHeight / 2
        ];
      }
      return [
        from.x + from.nodeWidth,
        from.y + from.nodeHeight / 2,
        to.x,
        to.y + to.nodeHeight / 2
      ];
    }
    if (this.graph.reversed) {
      return [
        from.x + from.nodeWidth / 2,
        from.y,
        to.x + to.nodeWidth / 2,
        to.y + to.nodeHeight
      ];
    }
    return [
      from.x + from.nodeWidth / 2,
      from.y + from.nodeHeight,
      to.x + to.nodeWidth / 2,
      to.y
    ];
  }

  /** 绘制连线与箭头（节点由原生 ArkUI 组件渲染）。 */
  private drawGraph(): void {
    const ctx: CanvasRenderingContext2D = this.context;
    ctx.clearRect(0, 0, this.graph.graphWidth, this.graph.graphHeight);
    ctx.lineWidth = 1.5;
    ctx.lineCap = 'round';
    ctx.strokeStyle = 'rgba(130, 124, 140, 0.72)';
    ctx.fillStyle = 'rgba(130, 124, 140, 0.85)';

    for (const edge of this.graph.edges) {
      const from: FlowNode | undefined = this.findNode(edge.from);
      const to: FlowNode | undefined = this.findNode(edge.to);
      if (from === undefined || to === undefined) {
        continue;
      }
      this.drawEdge(ctx, from, to);
    }
  }

  /** 绘制一条连线（直连或平滑贝塞尔曲线）与三角形箭头。 */
  private drawEdge(ctx: CanvasRenderingContext2D, from: FlowNode, to: FlowNode): void {
    const pts: number[] = this.edgeEndpoints(from, to);
    const x1: number = pts[0];
    const y1: number = pts[1];
    const x2: number = pts[2];
    const y2: number = pts[3];

    ctx.beginPath();
    ctx.moveTo(x1, y1);
    let angle: number = Math.atan2(y2 - y1, x2 - x1);
    if (this.graph.horizontal) {
      if (Math.abs(y2 - y1) < 1) {
        ctx.lineTo(x2, y2);
      } else {
        const midX: number = (x1 + x2) / 2;
        ctx.bezierCurveTo(midX, y1, midX, y2, x2, y2);
        angle = this.graph.reversed ? Math.PI : 0;
      }
    } else {
      if (Math.abs(x2 - x1) < 1) {
        ctx.lineTo(x2, y2);
      } else {
        const midY: number = (y1 + y2) / 2;
        ctx.bezierCurveTo(x1, midY, x2, midY, x2, y2);
        angle = this.graph.reversed ? -Math.PI / 2 : Math.PI / 2;
      }
    }
    ctx.stroke();

    // 箭头（尖端对齐终点边框）
    const size: number = 7;
    ctx.beginPath();
    ctx.moveTo(x2, y2);
    ctx.lineTo(x2 - size * Math.cos(angle - Math.PI / 6), y2 - size * Math.sin(angle - Math.PI / 6));
    ctx.lineTo(x2 - size * Math.cos(angle + Math.PI / 6), y2 - size * Math.sin(angle + Math.PI / 6));
    ctx.closePath();
    ctx.fill();
  }

  /** 按标识查找节点。 */
  private findNode(id: string): FlowNode | undefined {
    for (const node of this.graph.nodes) {
      if (node.id === id) {
        return node;
      }
    }
    return undefined;
  }
}
