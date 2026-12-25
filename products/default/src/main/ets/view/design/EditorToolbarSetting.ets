import { common } from '@kit.AbilityKit';
import { EditorToolbarConfig, EditorToolbarPrefs } from './EditorToolbarPrefs';

interface ToolbarLabelMeta {
  badge: string;
  titleRes: Resource;
}

function metaForKey(key: string): ToolbarLabelMeta {
  switch (key) {
    case 'bold':
      return { badge: 'B', titleRes: $r('app.string.toolbar_a11y_bold') };
    case 'italic':
      return { badge: 'I', titleRes: $r('app.string.toolbar_a11y_italic') };
    case 'strike':
      return { badge: 'S', titleRes: $r('app.string.toolbar_a11y_strike') };
    case 'highlight':
      return { badge: '==', titleRes: $r('app.string.toolbar_a11y_highlight') };
    case 'code':
      return { badge: '`', titleRes: $r('app.string.toolbar_a11y_code') };
    case 'codeblock':
      return { badge: '{ }', titleRes: $r('app.string.toolbar_a11y_codeblock') };
    case 'heading':
      return { badge: 'H', titleRes: $r('app.string.toolbar_a11y_heading') };
    case 'quote':
      return { badge: '>', titleRes: $r('app.string.toolbar_a11y_quote') };
    case 'bullet':
      return { badge: '-', titleRes: $r('app.string.toolbar_a11y_bullet') };
    case 'ordered':
      return { badge: '1.', titleRes: $r('app.string.toolbar_a11y_ordered') };
    case 'task':
      return { badge: '☑', titleRes: $r('app.string.toolbar_a11y_task') };
    case 'indent':
      return { badge: 'Tab', titleRes: $r('app.string.toolbar_a11y_indent') };
    case 'outdent':
      return { badge: '⇧T', titleRes: $r('app.string.toolbar_a11y_outdent') };
    case 'hr':
      return { badge: '—', titleRes: $r('app.string.toolbar_a11y_hr') };
    case 'wikilink':
      return { badge: '[[', titleRes: $r('app.string.toolbar_a11y_wikilink') };
    case 'tag':
      return { badge: '#', titleRes: $r('app.string.toolbar_a11y_tag') };
    case 'image':
      return { badge: '图', titleRes: $r('app.string.toolbar_a11y_image') };
    case 'attachment':
      return { badge: '附', titleRes: $r('app.string.toolbar_a11y_attachment') };
    case 'template':
      return { badge: '模', titleRes: $r('app.string.toolbar_a11y_template') };
    case 'table':
      return { badge: '表', titleRes: $r('app.string.toolbar_a11y_table') };
    default:
      return { badge: key, titleRes: $r('app.string.toolbar_a11y_bold') };
  }
}

/**
 * 「编辑与新建 → 快捷工具栏」入口组件：点击打开系统半模态面板，
 * 支持自定义排序、显隐、收纳进「⋯」菜单、按使用频率一键重排与恢复默认。
 */
@ComponentV2
export struct EditorToolbarSetting {
  @Local sheetOpen: boolean = false;
  @Local order: string[] = [];
  @Local hidden: string[] = [];
  @Local overflow: string[] = [];
  @Local counts: Record<string, number> = {};
  @Local useDefaultDividers: boolean = true;
  @Local listVersion: number = 0;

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
    this.order = cfg.order.slice();
    this.hidden = cfg.hidden.slice();
    this.overflow = cfg.overflow.slice();
    this.counts = cfg.counts;
    this.useDefaultDividers = cfg.useDefaultDividers;
    this.listVersion++;
  }

  private async persist(): Promise<void> {
    const cfg: EditorToolbarConfig = {
      order: this.order.slice(),
      hidden: this.hidden.slice(),
      overflow: this.overflow.slice(),
      counts: this.counts,
      useDefaultDividers: this.useDefaultDividers
    };
    await EditorToolbarPrefs.save(this.hostContext(), cfg);
  }

  private moveItem(index: number, delta: number): void {
    const target: number = index + delta;
    if (target < 0 || target >= this.order.length) {
      return;
    }
    const next: string[] = this.order.slice();
    const tmp: string = next[index];
    next[index] = next[target];
    next[target] = tmp;
    this.order = next;
    this.useDefaultDividers = false;
    this.listVersion++;
    this.persist();
  }

  private toggleVisible(key: string): void {
    if (this.hidden.includes(key)) {
      this.hidden = this.hidden.filter((k: string): boolean => k !== key);
    } else {
      const next: string[] = this.hidden.slice();
      next.push(key);
      this.hidden = next;
    }
    this.listVersion++;
    this.persist();
  }

  private toggleOverflow(key: string): void {
    if (this.overflow.includes(key)) {
      this.overflow = this.overflow.filter((k: string): boolean => k !== key);
    } else {
      const next: string[] = this.overflow.slice();
      next.push(key);
      this.overflow = next;
    }
    this.listVersion++;
    this.persist();
  }

  private sortByFrequency(): void {
    this.order = EditorToolbarPrefs.sortOrderByFrequency(this.order, this.counts);
    this.useDefaultDividers = false;
    this.listVersion++;
    this.persist();
  }

  private async resetDefault(): Promise<void> {
    const cfg: EditorToolbarConfig = await EditorToolbarPrefs.reset(this.hostContext());
    this.order = cfg.order.slice();
    this.hidden = cfg.hidden.slice();
    this.overflow = cfg.overflow.slice();
    this.counts = cfg.counts;
    this.useDefaultDividers = cfg.useDefaultDividers;
    this.listVersion++;
  }

  private countOf(key: string): number {
    return this.counts[key] !== undefined ? this.counts[key] : 0;
  }

  @Builder
  sheetContent() {
    Column({ space: 10 }) {
      Text($r('app.string.settings_toolbar_hint'))
        .fontSize(12)
        .fontColor($r('app.color.design_text_secondary'))
        .width('100%')
        .lineHeight(18)

      Row({ space: 8 }) {
        Button($r('app.string.settings_toolbar_sort_freq'))
          .type(ButtonType.Normal)
          .fontSize(12.5)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.design_accent'))
          .backgroundColor($r('app.color.design_accent_weak'))
          .borderRadius(10)
          .height(34)
          .layoutWeight(1)
          .onClick((): void => {
            this.sortByFrequency();
          })

        Button($r('app.string.settings_toolbar_reset'))
          .type(ButtonType.Normal)
          .fontSize(12.5)
          .fontColor($r('app.color.design_text_secondary'))
          .backgroundColor($r('app.color.design_elevated'))
          .borderRadius(10)
          .border({ width: 1, color: $r('app.color.design_stroke') })
          .height(34)
          .padding({ left: 14, right: 14 })
          .onClick((): void => {
            this.resetDefault();
          })
      }
      .width('100%')

      List({ space: 6 }) {
        ForEach(this.order, (key: string, idx: number) => {
          ListItem() {
            Row({ space: 8 }) {
              Text(metaForKey(key).badge)
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.hidden.includes(key)
                  ? $r('app.color.design_text_secondary')
                  : $r('app.color.design_text_primary'))
                .textAlign(TextAlign.Center)
                .width(34)
                .height(28)
                .borderRadius(8)
                .backgroundColor($r('app.color.design_elevated'))
                .border({ width: 0.5, color: $r('app.color.design_stroke') })
                .flexShrink(0)

              Column({ space: 1 }) {
                Text(metaForKey(key).titleRes)
                  .fontSize(13.5)
                  .fontColor(this.hidden.includes(key)
                    ? $r('app.color.design_text_secondary')
                    : $r('app.color.design_text_primary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                if (this.countOf(key) > 0) {
                  Text(`×${this.countOf(key)}`)
                    .fontSize(10.5)
                    .fontColor($r('app.color.design_text_secondary'))
                }
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              // 位置切换：主栏 ↔ 「⋯」更多菜单
              Button(this.overflow.includes(key)
                ? $r('app.string.settings_toolbar_in_more')
                : $r('app.string.settings_toolbar_in_main'))
                .type(ButtonType.Normal)
                .fontSize(11)
                .fontColor(this.overflow.includes(key)
                  ? $r('app.color.design_accent')
                  : $r('app.color.design_text_secondary'))
                .backgroundColor(this.overflow.includes(key)
                  ? $r('app.color.design_accent_weak')
                  : $r('app.color.design_elevated'))
                .borderRadius(8)
                .height(26)
                .padding({ left: 8, right: 8 })
                .enabled(!this.hidden.includes(key))
                .opacity(this.hidden.includes(key) ? 0.35 : 1)
                .flexShrink(0)
                .onClick((): void => {
                  this.toggleOverflow(key);
                })

              // 上移 / 下移
              Button('↑')
                .type(ButtonType.Normal)
                .fontSize(13)
                .fontColor($r('app.color.design_text_primary'))
                .backgroundColor($r('app.color.design_elevated'))
                .borderRadius(8)
                .width(28)
                .height(26)
                .padding(0)
                .enabled(idx > 0)
                .opacity(idx > 0 ? 1 : 0.3)
                .flexShrink(0)
                .onClick((): void => {
                  this.moveItem(idx, -1);
                })

              Button('↓')
                .type(ButtonType.Normal)
                .fontSize(13)
                .fontColor($r('app.color.design_text_primary'))
                .backgroundColor($r('app.color.design_elevated'))
                .borderRadius(8)
                .width(28)
                .height(26)
                .padding(0)
                .enabled(idx < this.order.length - 1)
                .opacity(idx < this.order.length - 1 ? 1 : 0.3)
                .flexShrink(0)
                .onClick((): void => {
                  this.moveItem(idx, 1);
                })

              Toggle({ type: ToggleType.Switch, isOn: !this.hidden.includes(key) })
                .selectedColor($r('app.color.design_accent'))
                .width(40)
                .height(22)
                .flexShrink(0)
                .onChange((_isOn: boolean): void => {
                  this.toggleVisible(key);
                })
            }
            .width('100%')
            .padding({ left: 10, right: 10, top: 8, bottom: 8 })
            .borderRadius(12)
            .backgroundColor($r('app.color.design_surface_solid'))
            .border({ width: 0.5, color: $r('app.color.design_stroke') })
            .alignItems(VerticalAlign.Center)
          }
        }, (key: string, idx: number): string =>
          `tb_${this.listVersion}_${idx}_${key}_${this.hidden.includes(key)}_${this.overflow.includes(key)}`)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 20 })
  }

  build() {
    Row({ space: 10 }) {
      Column({ space: 3 }) {
        Text($r('app.string.settings_toolbar_title'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.design_text_primary'))
        Text($r('app.string.settings_toolbar_subtitle'))
          .fontSize(12)
          .fontColor($r('app.color.design_text_secondary'))
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(15)
        .fontColor([$r('app.color.design_text_secondary')])
    }
    .width('100%')
    .padding(16)
    .margin({ top: 10 })
    .borderRadius(20)
    .backgroundColor($r('app.color.design_surface_solid'))
    .border({ width: 1, color: $r('app.color.design_stroke') })
    .alignItems(VerticalAlign.Center)
    .onClick((): void => {
      this.loadConfig().then((): void => {
        this.sheetOpen = true;
      });
    })
    .bindSheet($$this.sheetOpen, this.sheetContent(), {
      height: SheetSize.LARGE,
      dragBar: true,
      showClose: true,
      title: { title: $r('app.string.settings_toolbar_title') },
      backgroundColor: $r('app.color.design_bg')
    })
  }
}
