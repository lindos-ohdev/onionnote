import { common } from '@kit.AbilityKit';
import { EditorToolbarConfig, EditorToolbarPrefs, TOOLBAR_DEFAULT_ORDER } from './EditorToolbarPrefs';

/** 工具栏条目类别。 */
enum ChipKind {
  FORMAT,
  PICK_IMAGE,
  PICK_ATTACHMENT,
  INSERT_TEMPLATE,
  DIVIDER
}

/**
 * 工具栏命令定义：每项有稳定 key（用于自定义排序、显隐、频次统计与「⋯」更多菜单），
 * syntax 与所见即所得引擎（WysiwygEditorEngine.applyToolbarAction）共用同一命令字。
 */
class ToolbarChipSpec {
  public readonly kind: ChipKind;
  public readonly key: string;
  public readonly label: ResourceStr;
  public readonly a11yRes: Resource | null;
  public readonly syntax: string;
  public readonly fontSize: number;

  constructor(kind: ChipKind, key: string, label: ResourceStr, a11yRes: Resource | null,
    syntax: string, fontSize: number) {
    this.kind = kind;
    this.key = key;
    this.label = label;
    this.a11yRes = a11yRes;
    this.syntax = syntax;
    this.fontSize = fontSize;
  }
}

/**
 * 可配置命令字典表（undo/redo 固定在右侧，不在此表参与排序）。
 */
const CONFIGURABLE_CHIPS: ToolbarChipSpec[] = [
  new ToolbarChipSpec(ChipKind.FORMAT, 'bold', 'B', $r('app.string.toolbar_a11y_bold'), '**', 13),
  new ToolbarChipSpec(ChipKind.FORMAT, 'italic', 'I', $r('app.string.toolbar_a11y_italic'), '*', 13),
  new ToolbarChipSpec(ChipKind.FORMAT, 'strike', 'S', $r('app.string.toolbar_a11y_strike'), '~~', 13),
  new ToolbarChipSpec(ChipKind.FORMAT, 'highlight', '==', $r('app.string.toolbar_a11y_highlight'), '==', 12),
  new ToolbarChipSpec(ChipKind.FORMAT, 'code', '`', $r('app.string.toolbar_a11y_code'), '`', 13),
  new ToolbarChipSpec(ChipKind.FORMAT, 'codeblock', '{ }', $r('app.string.toolbar_a11y_codeblock'), 'codeblock', 11),
  new ToolbarChipSpec(ChipKind.FORMAT, 'heading', 'H', $r('app.string.toolbar_a11y_heading'), 'heading', 13),
  new ToolbarChipSpec(ChipKind.FORMAT, 'quote', '>', $r('app.string.toolbar_a11y_quote'), '> ', 13),
  new ToolbarChipSpec(ChipKind.FORMAT, 'bullet', '-', $r('app.string.toolbar_a11y_bullet'), '- ', 13),
  new ToolbarChipSpec(ChipKind.FORMAT, 'ordered', '1.', $r('app.string.toolbar_a11y_ordered'), '1. ', 12),
  new ToolbarChipSpec(ChipKind.FORMAT, 'task', $r('app.string.toolbar_task'), $r('app.string.toolbar_a11y_task'), '- [ ] ', 11),
  new ToolbarChipSpec(ChipKind.FORMAT, 'indent', 'Tab', $r('app.string.toolbar_a11y_indent'), 'indent', 11),
  new ToolbarChipSpec(ChipKind.FORMAT, 'outdent', '⇧Tab', $r('app.string.toolbar_a11y_outdent'), 'outdent', 11),
  new ToolbarChipSpec(ChipKind.FORMAT, 'hr', '—', $r('app.string.toolbar_a11y_hr'), '---\n', 13),
  new ToolbarChipSpec(ChipKind.FORMAT, 'wikilink', '[[', $r('app.string.toolbar_a11y_wikilink'), '[[', 12),
  new ToolbarChipSpec(ChipKind.FORMAT, 'tag', '#', $r('app.string.toolbar_a11y_tag'), '#', 12),
  new ToolbarChipSpec(ChipKind.PICK_IMAGE, 'image', $r('app.string.toolbar_image'), $r('app.string.toolbar_a11y_image'), '', 11),
  new ToolbarChipSpec(ChipKind.PICK_ATTACHMENT, 'attachment', $r('app.string.toolbar_attachment'), $r('app.string.toolbar_a11y_attachment'), '', 11),
  new ToolbarChipSpec(ChipKind.INSERT_TEMPLATE, 'template', $r('app.string.toolbar_template'), $r('app.string.toolbar_a11y_template'), '', 11),
  new ToolbarChipSpec(ChipKind.FORMAT, 'table', $r('app.string.toolbar_table'), $r('app.string.toolbar_a11y_table'), 'table', 11)
];

const DEFAULT_DIVIDER_AFTER: string[] = ['codeblock', 'heading', 'hr', 'tag'];

function findChipSpec(key: string): ToolbarChipSpec | undefined {
  for (const spec of CONFIGURABLE_CHIPS) {
    if (spec.key === key) {
      return spec;
    }
  }
  return undefined;
}

@ComponentV2
struct ToolbarChip {
  @Param label: ResourceStr = '';
  @Param fontSize: number = 12;
  @Param hPad: number = 10;
  @Param active: boolean = false;
  @Param tapEnabled: boolean = true;
  @Param a11yText: string = '';
  @Event onTap: () => void = (): void => {};

  build() {
    Button(this.label)
      .type(ButtonType.Normal)
      .fontSize(this.fontSize)
      .fontWeight(this.active ? FontWeight.Bold : FontWeight.Medium)
      .fontColor(this.active ? $r('app.color.design_accent') : $r('app.color.design_text_primary'))
      .height(32)
      .constraintSize({ minWidth: 34 })
      .padding({ left: this.hPad, right: this.hPad })
      .backgroundColor(this.active ? $r('app.color.design_accent_weak') : $r('app.color.design_elevated'))
      .borderRadius(10)
      .border({
        width: this.active ? 1.5 : 1,
        color: this.active ? $r('app.color.design_accent') : $r('app.color.design_stroke')
      })
      .focusable(false)
      .enabled(this.tapEnabled)
      .opacity(this.tapEnabled ? 1 : 0.4)
      .hoverEffect(HoverEffect.Highlight)
      .accessibilityText(this.a11yText)
      .onClick(() => {
        this.onTap();
      })
  }
}

/**
 * 编辑模式底部格式化工具栏（可定制单行胶囊条 + 固定撤销/重做 + 「⋯」更多菜单）：
 * - 第一期：支持自定义顺序、显隐、点击频次静默统计与手动重排；固定 ↶/↷ 在右侧；
 *   修复右缘溢出渐隐方向（angle: 90）与分割线动态隐藏；
 * - 第二期：默认将低频插入项收纳至「⋯」弹出菜单（用户可在设置中自由切换主栏/菜单）；
 * - 新增代码块 `{ }` 快捷按钮：所见模式切换代码块，源码模式插入 fenced code block。
 */
@ComponentV2
export struct EditorToolbar {
  @Param undoDepth: number = 0;
  @Param redoDepth: number = 0;
  @Param bottomInset: number = 0;
  @Param activeBold: boolean = false;
  @Param activeItalic: boolean = false;
  @Param activeStrike: boolean = false;
  @Param activeHighlight: boolean = false;
  @Param activeCode: boolean = false;
  @Param activeHeading: number = 0;
  @Param activeBlockKind: string = '';
  @Event onInsertFormat: (syntax: string) => void = (_syntax: string): void => {};
  @Event onUndo: () => void = (): void => {};
  @Event onRedo: () => void = (): void => {};
  @Event onPickImage: () => void = (): void => {};
  @Event onPickAttachment: () => void = (): void => {};
  @Event onInsertTemplate: () => void = (): void => {};
  @Event onDismissKeyboard: () => void = (): void => {};

  /** 内容宽于视口时右缘渐隐提示（滚动条隐藏，溢出必须可感知）。 */
  @Local hasOverflow: boolean = false;
  @Local moreOpen: boolean = false;
  @Local mainChips: ToolbarChipSpec[] = [];
  @Local overflowChips: ToolbarChipSpec[] = [];
  @Local configVersion: number = 0;
  private contentWidthVp: number = 0;
  private viewportWidthVp: number = 0;
  private configListener: () => void = (): void => {
    this.loadConfig();
  };

  aboutToAppear(): void {
    this.applyConfig(EditorToolbarPrefs.createDefaultConfig());
    EditorToolbarPrefs.subscribe(this.configListener);
    this.loadConfig();
  }

  aboutToDisappear(): void {
    EditorToolbarPrefs.unsubscribe(this.configListener);
  }

  private hostContext(): common.Context | null {
    try {
      const ctx = this.getUIContext().getHostContext();
      return ctx !== undefined && ctx !== null ? ctx : null;
    } catch (_err) {
      return null;
    }
  }

  private async loadConfig(): Promise<void> {
    const cfg: EditorToolbarConfig = await EditorToolbarPrefs.load(this.hostContext());
    this.applyConfig(cfg);
  }

  private applyConfig(cfg: EditorToolbarConfig): void {
    const main: ToolbarChipSpec[] = [];
    const overflow: ToolbarChipSpec[] = [];
    const useDivs: boolean = cfg.useDefaultDividers;
    const order: string[] = cfg.order.length > 0 ? cfg.order : TOOLBAR_DEFAULT_ORDER;
    for (const key of order) {
      if (cfg.hidden.includes(key)) {
        continue;
      }
      const spec: ToolbarChipSpec | undefined = findChipSpec(key);
      if (spec === undefined) {
        continue;
      }
      if (cfg.overflow.includes(key)) {
        overflow.push(spec);
      } else {
        main.push(spec);
        if (useDivs && DEFAULT_DIVIDER_AFTER.includes(key)) {
          main.push(new ToolbarChipSpec(ChipKind.DIVIDER, `div_${key}`, '', null, '', 12));
        }
      }
    }
    // 去掉末尾多余分割线
    while (main.length > 0 && main[main.length - 1].kind === ChipKind.DIVIDER) {
      main.pop();
    }
    this.mainChips = main;
    this.overflowChips = overflow;
    if (overflow.length === 0) {
      this.moreOpen = false;
    }
    this.configVersion++;
  }

  private invokeChip(spec: ToolbarChipSpec): void {
    EditorToolbarPrefs.recordUse(this.hostContext(), spec.key);
    if (spec.kind === ChipKind.PICK_IMAGE) {
      this.onPickImage();
    } else if (spec.kind === ChipKind.PICK_ATTACHMENT) {
      this.onPickAttachment();
    } else if (spec.kind === ChipKind.INSERT_TEMPLATE) {
      this.onInsertTemplate();
    } else {
      this.onInsertFormat(spec.syntax);
    }
  }

  /** FORMAT 命令激活态映射（所见模式由引擎格式态驱动，源码模式由 EditorPane 置空）。 */
  private chipActive(spec: ToolbarChipSpec): boolean {
    if (spec.kind !== ChipKind.FORMAT) {
      return false;
    }
    switch (spec.key) {
      case 'bold':
        return this.activeBold;
      case 'italic':
        return this.activeItalic;
      case 'strike':
        return this.activeStrike;
      case 'highlight':
        return this.activeHighlight;
      case 'code':
        return this.activeCode;
      case 'codeblock':
        return this.activeBlockKind === 'code';
      case 'heading':
        return this.activeHeading > 0;
      case 'quote':
        return this.activeBlockKind === 'quote';
      case 'bullet':
        return this.activeBlockKind === 'bullet';
      case 'ordered':
        return this.activeBlockKind === 'ordered';
      case 'task':
        return this.activeBlockKind === 'task';
      default:
        return false;
    }
  }

  /** 命令内容宽度/视口宽度变化后刷新溢出提示。 */
  private refreshOverflow(): void {
    this.hasOverflow = this.contentWidthVp > this.viewportWidthVp + 1;
  }

  /** 无障碍朗读文本（资源化文案，读取失败回退空串使用默认标签）。 */
  private resolveA11yText(res: Resource | null): string {
    if (res === null) {
      return '';
    }
    try {
      const hostCtx = this.getUIContext().getHostContext();
      if (hostCtx !== undefined && hostCtx !== null) {
        return hostCtx.resourceManager.getStringSync(res.id);
      }
    } catch (_error) {
    }
    return '';
  }

  private menuItemLabel(spec: ToolbarChipSpec): string {
    if (spec.a11yRes !== null) {
      const resolved: string = this.resolveA11yText(spec.a11yRes);
      if (resolved.length > 0) {
        return resolved;
      }
    }
    return typeof spec.label === 'string' ? spec.label : spec.key;
  }

  @Builder
  moreTray() {
    Scroll() {
      Row({ space: 6 }) {
        ForEach(this.overflowChips, (spec: ToolbarChipSpec) => {
          ToolbarChip({
            label: this.menuItemLabel(spec),
            fontSize: 12,
            hPad: 11,
            active: this.chipActive(spec),
            tapEnabled: true,
            a11yText: this.resolveA11yText(spec.a11yRes),
            onTap: (): void => {
              this.moreOpen = false;
              this.invokeChip(spec);
            }
          })
        }, (spec: ToolbarChipSpec): string => `om_${this.configVersion}_${spec.key}`)
      }
      .constraintSize({ minWidth: '100%' })
      .height(44)
      .padding({ left: 10, right: 10 })
      .justifyContent(FlexAlign.End)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(44)
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .backgroundColor($r('app.color.design_glass_bg'))
    .backgroundBlurStyle(BlurStyle.Thin)
    .border({ width: { top: 1 }, color: $r('app.color.design_divider') })
    .transition(TransitionEffect.OPACITY.combine(TransitionEffect.move(TransitionEdge.BOTTOM))
      .animation({ duration: 150, curve: Curve.EaseOut }))
  }

  @Builder
  chipView(spec: ToolbarChipSpec) {
    if (spec.kind === ChipKind.DIVIDER) {
      Divider()
        .vertical(true)
        .height(18)
        .strokeWidth(1)
        .color($r('app.color.design_divider'))
        .margin({ left: 3, right: 3 })
    } else {
      ToolbarChip({
        label: spec.key === 'heading'
          ? (this.activeHeading > 0 ? `H${this.activeHeading}` : 'H')
          : spec.label,
        fontSize: spec.fontSize,
        hPad: spec.kind === ChipKind.PICK_IMAGE ? 9 : 10,
        active: this.chipActive(spec),
        tapEnabled: true,
        a11yText: this.resolveA11yText(spec.a11yRes),
        onTap: (): void => { this.invokeChip(spec); }
      })
    }
  }

  build() {
    Column() {
      if (this.moreOpen && this.overflowChips.length > 0) {
        this.moreTray()
      }
      Row() {
      Stack() {
        Scroll() {
          Row({ space: 6 }) {
            ForEach(this.mainChips, (spec: ToolbarChipSpec) => {
              this.chipView(spec)
            }, (spec: ToolbarChipSpec): string => `mc_${this.configVersion}_${spec.key}`)
          }
          .height('100%')
          .alignItems(VerticalAlign.Center)
          .padding({ left: 10, right: 12 })
          .onAreaChange((_oldArea: Area, newArea: Area): void => {
            this.contentWidthVp = Number(newArea.width);
            this.refreshOverflow();
          })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .height('100%')
        .onAreaChange((_oldArea: Area, newArea: Area): void => {
          this.viewportWidthVp = Number(newArea.width);
          this.refreshOverflow();
        })

        if (this.hasOverflow) {
          Row() {
            Column()
              .width(20)
              .height('100%')
              .linearGradient({
                angle: 90,
                colors: [[Color.Transparent, 0], [$r('app.color.design_glass_bg'), 1]]
              })
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.End)
          .hitTestBehavior(HitTestMode.Transparent)
        }
      }
      .height('100%')
      .layoutWeight(1)

      // 固定右侧操作区：「⋯」更多菜单 + 撤销/重做 + 收起键盘（窄屏始终一触即达）
      Row({ space: 4 }) {
        Divider()
          .vertical(true)
          .height(22)
          .strokeWidth(1)
          .color($r('app.color.design_divider'))
          .margin({ right: 2 })

        if (this.overflowChips.length > 0) {
          Button('⋯')
            .type(ButtonType.Normal)
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.moreOpen ? $r('app.color.design_accent') : $r('app.color.design_text_primary'))
            .width(32)
            .height(32)
            .padding(0)
            .backgroundColor(this.moreOpen ? $r('app.color.design_accent_weak') : $r('app.color.design_elevated'))
            .borderRadius(10)
            .border({
              width: this.moreOpen ? 1.5 : 1,
              color: this.moreOpen ? $r('app.color.design_accent') : $r('app.color.design_stroke')
            })
            .focusable(false)
            .hoverEffect(HoverEffect.Highlight)
            .accessibilityText(this.resolveA11yText($r('app.string.toolbar_a11y_more')))
            .onClick((): void => {
              this.moreOpen = !this.moreOpen;
            })
        }

        ToolbarChip({
          label: '↶', fontSize: 14, hPad: 8, active: false,
          tapEnabled: this.undoDepth > 0,
          a11yText: this.resolveA11yText($r('app.string.toolbar_a11y_undo')),
          onTap: (): void => { this.onUndo(); }
        })

        ToolbarChip({
          label: '↷', fontSize: 14, hPad: 8, active: false,
          tapEnabled: this.redoDepth > 0,
          a11yText: this.resolveA11yText($r('app.string.toolbar_a11y_redo')),
          onTap: (): void => { this.onRedo(); }
        })

        Button() {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(16)
            .fontColor([$r('app.color.design_text_primary')])
            .width(18)
            .height(18)
        }
        .type(ButtonType.Normal)
        .height(32)
        .padding({ left: 8, right: 8 })
        .backgroundColor($r('app.color.design_elevated'))
        .borderRadius(10)
        .border({ width: 1, color: $r('app.color.design_stroke') })
        .focusable(false)
        .hoverEffect(HoverEffect.Highlight)
        .accessibilityText(this.resolveA11yText($r('app.string.toolbar_a11y_keyboard')))
        .onClick((): void => {
          this.onDismissKeyboard();
        })
      }
      .flexShrink(0)
      .padding({ right: 8 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(48)
    .backgroundColor($r('app.color.design_glass_bg'))
    .backgroundBlurStyle(BlurStyle.Thin)
    .border({ width: { top: 1 }, color: $r('app.color.design_divider') })
    }
    .width('100%')
    .padding({ bottom: this.bottomInset })
    .backgroundColor(this.bottomInset > 0 ? $r('app.color.design_glass_bg') : Color.Transparent)
  }
}
