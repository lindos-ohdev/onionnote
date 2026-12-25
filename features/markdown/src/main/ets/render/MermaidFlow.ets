/**
 * Mermaid 流程图解析与分层布局（原生实现，不依赖 mermaid.js）。
 *
 * 支持的语法子集：
 * - `graph TD` / `TB` / `BT` / `LR` / `RL` 与 `flowchart` 声明方向
 * - `A[文本]`、`A(文本)`、`A([文本])`、`A{文本}`、`A((文本))` 节点定义（支持外层引号 `["文本"]` 与内层引号）
 * - `A --> B`、`A -->|标签| B`、`A --- B` 连线
 * - `%%` 开头的注释行忽略
 */
export class FlowNode {
  /** 节点标识。 */
  id: string = '';
  /** 显示文本。 */
  label: string = '';
  /** 布局位置（vp）。 */
  x: number = 0;
  y: number = 0;
  /** 节点尺寸（vp）。 */
  nodeWidth: number = 0;
  nodeHeight: number = 0;
  /** 节点形状：'rect' | 'rounded' | 'diamond' | 'circle'。 */
  shape: string = 'rect';
  /** 是否为判定节点（花括号 / 圆角双圈）。 */
  decision: boolean = false;
  /** 是否为当前笔记（根节点高亮）。 */
  root: boolean = false;
}

/** 流程图连线。 */
export class FlowEdge {
  from: string = '';
  to: string = '';
  label: string = '';
}

/** 解析后的流程图。 */
export class FlowGraph {
  nodes: FlowNode[] = [];
  edges: FlowEdge[] = [];
  /** 画布宽高（vp）。 */
  graphWidth: number = 0;
  graphHeight: number = 0;
  /** 是否解析成功。 */
  valid: boolean = false;
  /** 布局方向：TD / TB / LR / RL / BT。 */
  direction: string = 'TD';
  /** 是否为横向布局。 */
  horizontal: boolean = false;
  /** 是否反向布局（BT / RL）。 */
  reversed: boolean = false;
}

/**
 * Mermaid 流程图解析器（分层 Sugiyama 简化布局）。
 *
 * - 纵向（TD/TB/BT）：层沿 Y 轴按 max(nodeHeight) + VERTICAL_LAYER_GAP 步进；
 *   层内节点沿 X 轴按实际 nodeWidth + NODE_GAP 排列并整体水平居中。
 * - 横向（LR/RL）：层沿 X 轴按 max(nodeWidth) + HORIZONTAL_LAYER_GAP 步进；
 *   层内节点沿 Y 轴按实际 nodeHeight + NODE_GAP 排列并整体垂直居中。
 */
export class MermaidFlow {
  private static readonly NODE_HEIGHT: number = 40;
  private static readonly NODE_HEIGHT_TWO_LINE: number = 54;
  private static readonly MIN_NODE_WIDTH: number = 84;
  private static readonly MAX_NODE_WIDTH: number = 260;
  private static readonly VERTICAL_LAYER_GAP: number = 32;
  private static readonly HORIZONTAL_LAYER_GAP: number = 48;
  private static readonly NODE_GAP: number = 20;
  private static readonly CANVAS_PADDING: number = 16;

  /**
   * 解析 Mermaid 源码并计算布局。
   */
  public static parse(source: string): FlowGraph {
    const graph: FlowGraph = new FlowGraph();
    const lines: string[] = source.split('\n');
    let direction: string = 'TD';
    let started: boolean = false;
    const order: string[] = [];
    const labels: Record<string, string> = {};
    const decisions: Record<string, boolean> = {};
    const shapes: Record<string, string> = {};

    for (let index = 0; index < lines.length; index++) {
      const raw: string = lines[index].trim();
      if (raw.length === 0 || raw.startsWith('%%')) {
        continue;
      }
      const header: RegExpExecArray | null = /^(graph|flowchart)\s+(TD|TB|LR|RL|BT)/i.exec(raw);
      if (header !== null) {
        direction = header[2].toUpperCase();
        started = true;
        continue;
      }
      // 捕获组：1=起点标识 2=起点形状 3=连线标签 4=终点标识 5=终点形状
      // 形状交替中 ((x)) 与 ([x]) 必须放在 (x) 之前，否则会被 (x) 先行截断导致残留括号或匹配失败。
      const edge: RegExpExecArray | null =
        /^([A-Za-z0-9_]+)(\(\([^\)]*\)\)|\(\[[^\]]*\]\)|\[[^\]]*\]|\([^\)]*\)|\{[^\}]*\})?\s*(?:-->|---)\s*(?:\|([^|]*)\|\s*)?([A-Za-z0-9_]+)(\(\([^\)]*\)\)|\(\[[^\]]*\]\)|\[[^\]]*\]|\([^\)]*\)|\{[^\}]*\})?$/
          .exec(raw);
      if (edge !== null) {
        started = true;
        const from: string = edge[1];
        const to: string = edge[4];
        const fromShape: string = edge[2] === undefined ? '' : edge[2];
        const toShape: string = edge[5] === undefined ? '' : edge[5];
        const edgeLabel: string = edge[3] === undefined ? '' : edge[3].trim();
        MermaidFlow.touch(order, labels, decisions, shapes, from);
        MermaidFlow.touch(order, labels, decisions, shapes, to);
        MermaidFlow.applyShape(labels, decisions, shapes, from, fromShape);
        MermaidFlow.applyShape(labels, decisions, shapes, to, toShape);
        const flowEdge: FlowEdge = new FlowEdge();
        flowEdge.from = from;
        flowEdge.to = to;
        flowEdge.label = edgeLabel;
        graph.edges.push(flowEdge);
        continue;
      }
      const single: RegExpExecArray | null =
        /^([A-Za-z0-9_]+)\s*(\(\([^\)]*\)\)|\(\[[^\]]*\]\)|\[[^\]]*\]|\([^\)]*\)|\{[^\}]*\})$/.exec(raw);
      if (single !== null) {
        started = true;
        const id: string = single[1];
        MermaidFlow.touch(order, labels, decisions, shapes, id);
        MermaidFlow.applyShape(labels, decisions, shapes, id, single[2]);
      }
    }

    if (!started || graph.edges.length === 0) {
      return graph;
    }

    // 节点列表与基于视觉宽度的尺寸估算（区分 CJK 与 ASCII）
    for (const id of order) {
      if (id.length === 0) {
        continue;
      }
      const node: FlowNode = new FlowNode();
      node.id = id;
      const label: string = labels[id] === undefined ? id : labels[id];
      node.label = label;
      node.decision = decisions[id] === true;
      node.shape = shapes[id] === undefined ? 'rect' : shapes[id];
      const estimated: number = MermaidFlow.visualWidth(label) + 32;
      if (node.shape === 'diamond') {
        node.nodeWidth = Math.max(MermaidFlow.MIN_NODE_WIDTH + 12,
          Math.min(MermaidFlow.MAX_NODE_WIDTH, Math.ceil(estimated + 24)));
        node.nodeHeight = estimated + 24 > MermaidFlow.MAX_NODE_WIDTH
          ? MermaidFlow.NODE_HEIGHT_TWO_LINE + 6
          : MermaidFlow.NODE_HEIGHT + 8;
      } else if (node.shape === 'circle') {
        const size: number = Math.max(48, Math.min(88, Math.ceil(estimated)));
        node.nodeWidth = size;
        node.nodeHeight = size;
      } else {
        node.nodeWidth = Math.max(MermaidFlow.MIN_NODE_WIDTH,
          Math.min(MermaidFlow.MAX_NODE_WIDTH, Math.ceil(estimated)));
        node.nodeHeight = estimated > MermaidFlow.MAX_NODE_WIDTH
          ? MermaidFlow.NODE_HEIGHT_TWO_LINE
          : MermaidFlow.NODE_HEIGHT;
      }
      graph.nodes.push(node);
    }

    graph.direction = direction;
    graph.horizontal = direction === 'LR' || direction === 'RL';
    graph.reversed = direction === 'BT' || direction === 'RL';
    MermaidFlow.layout(graph);
    graph.valid = true;
    return graph;
  }

  /** 按 CJK 全角与 ASCII 半角估算文本视觉宽度（vp，字号 12.5）。 */
  private static visualWidth(text: string): number {
    let width: number = 0;
    for (let i = 0; i < text.length; i++) {
      const code: number = text.charCodeAt(i);
      if (code > 0x7f) {
        width += 12.8;
      } else if (code === 0x20 || code === 0x2f || code === 0x2d || code === 0x2e || code === 0x3a) {
        width += 4.5;
      } else if (code >= 0x41 && code <= 0x5a) {
        width += 8.2;
      } else {
        width += 6.8;
      }
    }
    return width;
  }

  /** 注册节点（保持首次出现顺序）。 */
  private static touch(order: string[], labels: Record<string, string>,
    decisions: Record<string, boolean>, shapes: Record<string, string>, id: string): void {
    if (id.length === 0) {
      return;
    }
    if (!order.includes(id)) {
      order.push(id);
      labels[id] = id;
      decisions[id] = false;
      shapes[id] = 'rect';
    }
  }

  /** 应用节点形状：写入显示文本、形状类型与判定标记。 */
  private static applyShape(labels: Record<string, string>, decisions: Record<string, boolean>,
    shapes: Record<string, string>, id: string, shape: string): void {
    if (shape.length === 0) {
      return;
    }
    const label: string = MermaidFlow.labelOf(shape);
    if (label.length > 0) {
      labels[id] = label;
    }
    if (shape.startsWith('((')) {
      shapes[id] = 'circle';
      decisions[id] = true;
    } else if (shape.startsWith('{')) {
      shapes[id] = 'diamond';
      decisions[id] = true;
    } else if (shape.startsWith('(')) {
      shapes[id] = 'rounded';
      decisions[id] = false;
    } else {
      shapes[id] = 'rect';
      decisions[id] = false;
    }
  }

  /** 提取节点形状中的显示文本（剥离外层成对引号，保留内层引号）。 */
  private static labelOf(shape: string): string {
    let inner: string = '';
    if (shape.startsWith('((') && shape.endsWith('))') && shape.length >= 4) {
      inner = shape.substring(2, shape.length - 2).trim();
    } else if (shape.startsWith('([') && shape.endsWith('])') && shape.length >= 4) {
      inner = shape.substring(2, shape.length - 2).trim();
    } else {
      const open: number = shape.indexOf('[');
      const open2: number = shape.indexOf('(');
      const open3: number = shape.indexOf('{');
      let start: number = -1;
      let end: number = shape.length;
      if (open >= 0 && (open2 < 0 || open < open2) && (open3 < 0 || open < open3)) {
        start = open + 1;
        end = shape.lastIndexOf(']');
      } else if (open3 >= 0 && (open2 < 0 || open3 < open2)) {
        start = open3 + 1;
        end = shape.lastIndexOf('}');
      } else if (open2 >= 0) {
        start = open2 + 1;
        end = shape.lastIndexOf(')');
      }
      if (start < 0 || end <= start) {
        return '';
      }
      inner = shape.substring(start, end).trim();
    }
    if (inner.length >= 2 && inner.startsWith('"') && inner.endsWith('"')) {
      return inner.substring(1, inner.length - 1).trim();
    }
    return inner;
  }

  /** 分层布局：按最长路径求层级，层内按实际尺寸排列并整体居中。 */
  private static layout(graph: FlowGraph): void {
    const depthMap: Record<string, number> = {};
    for (const node of graph.nodes) {
      depthMap[node.id] = 0;
    }
    // 迭代松弛：最多 nodeCount 轮，确保有环图也能终止且最长路径层级正确。
    const rounds: number = graph.nodes.length;
    for (let round = 0; round < rounds; round++) {
      let changed: boolean = false;
      for (const edge of graph.edges) {
        const fromDepth: number = depthMap[edge.from];
        const toDepth: number = depthMap[edge.to];
        if (toDepth < fromDepth + 1) {
          depthMap[edge.to] = fromDepth + 1;
          changed = true;
        }
      }
      if (!changed) {
        break;
      }
    }

    const layerCount: number = MermaidFlow.maxDepth(depthMap) + 1;
    const layers: FlowNode[][] = [];
    for (let i = 0; i < layerCount; i++) {
      layers.push([]);
    }
    for (const node of graph.nodes) {
      const rawDepth: number = depthMap[node.id];
      const layerIdx: number = graph.reversed ? (layerCount - 1 - rawDepth) : rawDepth;
      layers[layerIdx].push(node);
    }

    const pad: number = MermaidFlow.CANVAS_PADDING;
    if (graph.horizontal) {
      // 横向（LR / RL）：层沿 X 轴步进，层内沿 Y 轴排列并垂直居中
      const layerMaxW: number[] = new Array<number>(layerCount).fill(0);
      const layerTotalH: number[] = new Array<number>(layerCount).fill(0);
      let maxTotalH: number = 0;
      for (let d = 0; d < layerCount; d++) {
        const group: FlowNode[] = layers[d];
        let totalH: number = 0;
        for (let i = 0; i < group.length; i++) {
          if (group[i].nodeWidth > layerMaxW[d]) {
            layerMaxW[d] = group[i].nodeWidth;
          }
          totalH += group[i].nodeHeight;
          if (i > 0) {
            totalH += MermaidFlow.NODE_GAP;
          }
        }
        layerTotalH[d] = totalH;
        if (totalH > maxTotalH) {
          maxTotalH = totalH;
        }
      }
      let cursorX: number = pad;
      for (let d = 0; d < layerCount; d++) {
        const group: FlowNode[] = layers[d];
        let cursorY: number = pad + (maxTotalH - layerTotalH[d]) / 2;
        for (const node of group) {
          node.x = cursorX + (layerMaxW[d] - node.nodeWidth) / 2;
          node.y = cursorY;
          cursorY += node.nodeHeight + MermaidFlow.NODE_GAP;
        }
        cursorX += layerMaxW[d] + MermaidFlow.HORIZONTAL_LAYER_GAP;
      }
      graph.graphWidth = Math.max(pad * 2, cursorX - MermaidFlow.HORIZONTAL_LAYER_GAP + pad);
      graph.graphHeight = maxTotalH + pad * 2;
      return;
    }

    // 纵向（TD / TB / BT）：层沿 Y 轴步进（用 max(nodeHeight) 而非 nodeWidth），
    // 层内沿 X 轴按实际 nodeWidth + NODE_GAP 排列并整体水平居中。
    const layerMaxH: number[] = new Array<number>(layerCount).fill(0);
    const layerTotalW: number[] = new Array<number>(layerCount).fill(0);
    let maxTotalW: number = 0;
    for (let d = 0; d < layerCount; d++) {
      const group: FlowNode[] = layers[d];
      let totalW: number = 0;
      for (let i = 0; i < group.length; i++) {
        if (group[i].nodeHeight > layerMaxH[d]) {
          layerMaxH[d] = group[i].nodeHeight;
        }
        totalW += group[i].nodeWidth;
        if (i > 0) {
          totalW += MermaidFlow.NODE_GAP;
        }
      }
      layerTotalW[d] = totalW;
      if (totalW > maxTotalW) {
        maxTotalW = totalW;
      }
    }
    let cursorY: number = pad;
    for (let d = 0; d < layerCount; d++) {
      const group: FlowNode[] = layers[d];
      let cursorX: number = pad + (maxTotalW - layerTotalW[d]) / 2;
      for (const node of group) {
        node.x = cursorX;
        node.y = cursorY + (layerMaxH[d] - node.nodeHeight) / 2;
        cursorX += node.nodeWidth + MermaidFlow.NODE_GAP;
      }
      cursorY += layerMaxH[d] + MermaidFlow.VERTICAL_LAYER_GAP;
    }
    graph.graphWidth = maxTotalW + pad * 2;
    graph.graphHeight = Math.max(pad * 2, cursorY - MermaidFlow.VERTICAL_LAYER_GAP + pad);
  }

  /** 最大层级。 */
  private static maxDepth(depthMap: Record<string, number>): number {
    let max: number = 0;
    const keys: string[] = Object.keys(depthMap);
    for (const key of keys) {
      if (depthMap[key] > max) {
        max = depthMap[key];
      }
    }
    return max;
  }
}
