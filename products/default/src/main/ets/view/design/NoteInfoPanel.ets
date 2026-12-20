import { BacklinkItem, GraphData, MdPropType, MdProperty, OutlineEntry, UnlinkedMention } from '@ohos/domain';
import { GraphView } from './GraphView';

/** 属性行可观察模型：保持外层 ForEach 节点身份稳定，通过 @Trace 就地刷新行内绑定，避免失焦重建。 */
@ObservedV2
class PropertyRowModel {
  public readonly key: string;
  @Trace public property: MdProperty;
  @Trace public generation: number = 0;

  constructor(property: MdProperty) {
    this.key = property.key;
    this.property = property;
  }
}

/**
 * 笔记信息面板：自定义页签栏承载 大纲 / 反链 / 标签 / 属性 / 图谱。
 *
 * 属性页签为可交互表单：布尔值用开关、列表用可增删的标签胶囊、
 * 日期用日期选择器，修改后由上层回写 frontmatter。
 */
@ComponentV2
export struct NoteInfoPanel {
  @Param noteKey: string = '';
  @Param outlineEntries: OutlineEntry[] = [];
  @Param backlinks: BacklinkItem[] = [];
  @Param unlinked: UnlinkedMention[] = [];
  @Param tags: string[] = [];
  @Param properties: MdProperty[] = [];
  @Param graph: GraphData = new GraphData();
  @Param currentTab: number = 0;
  @Event onTabChange: (index: number) => void = (index: number): void => {};
  @Event onOpenNote: (path: string) => void = (path: string): void => {};
  @Event onOpenTag: (tag: string) => void = (tag: string): void => {};
  @Event onOutlineClick: (entry: OutlineEntry) => void = (entry: OutlineEntry): void => {};
  /** 属性变更：value 用于标量，listValue 用于列表。 */
  @Event onUpdateProperty: (key: string, value: string, listValue: string[]) => void =
    (key: string, value: string, listValue: string[]): void => {};
  /** 新增属性。 */
  @Event onAddProperty: (key: string, type: MdPropType) => void =
    (key: string, type: MdPropType): void => {};
  /** 删除属性。 */
  @Event onRemoveProperty: (key: string) => void = (key: string): void => {};
  /** 未链接提及转双链。 */
  @Event onLinkMention: (path: string, title: string) => void =
    (path: string, title: string): void => {};
  /** 图谱节点点击。 */
  @Event onOpenGraphNode: (path: string) => void = (path: string): void => {};
  @Param showGraphTab: boolean = false;
  private tabsController: TabsController = new TabsController();
  /** 与 properties 同步的行模型缓存（复用同 key 节点，切笔记时重置行内输入态）。 */
  @Local private rowModels: PropertyRowModel[] = [];
  /** 是否正在新增属性。 */
  @Local addingProp: boolean = false;
  /** 新增属性的名称。 */
  @Local newPropKey: string = '';
  /** 新增属性的类型序号：0 文本 / 1 开关 / 2 列表。 */
  @Local newPropTypeIndex: number = 0;

  aboutToAppear(): void {
    this.syncRowModels();
  }

  @Monitor('noteKey')
  onNoteKeyChanged(): void {
    this.addingProp = false;
    this.newPropKey = '';
    this.newPropTypeIndex = 0;
    this.syncRowModels(true);
  }

  @Monitor('properties')
  onPropertiesChanged(): void {
    this.syncRowModels(false);
  }

  private syncRowModels(resetDraft: boolean = false): void {
    const prevByKey: Map<string, PropertyRowModel> = new Map<string, PropertyRowModel>();
    for (const existing of this.rowModels) {
      prevByKey.set(existing.key, existing);
    }
    const next: PropertyRowModel[] = [];
    for (const property of this.properties) {
      const reused: PropertyRowModel | undefined = prevByKey.get(property.key);
      if (reused !== undefined) {
        prevByKey.delete(property.key);
        reused.property = property;
        if (resetDraft) {
          reused.generation++;
        }
        next.push(reused);
      } else {
        next.push(new PropertyRowModel(property));
      }
    }
    this.rowModels = next;
  }

  build() {
    Column() {
      Row() {
        this.tabButton(0, $r('app.string.tab_outline'))
        this.tabButton(1, $r('app.string.tab_backlinks'))
        this.tabButton(2, $r('app.string.tab_tags'))
        this.tabButton(3, $r('app.string.tab_props'))
        if (this.showGraphTab) {
          this.tabButton(4, $r('app.string.tab_graph'))
        }
      }
      .width('100%')
      .height(48)
      .border({ width: { bottom: 1 }, color: $r('app.color.design_divider') })

      Tabs({ index: this.currentTab, controller: this.tabsController }) {
        TabContent() {
          this.outlineView()
        }
        TabContent() {
          this.backlinksView()
        }
        TabContent() {
          this.tagsView()
        }
        TabContent() {
          this.propertiesView()
        }
        TabContent() {
          this.graphView()
        }
      }
      .barHeight(0)
      .scrollable(true)
      .width('100%')
      .layoutWeight(1)
      .onChange((index: number) => {
        this.onTabChange(index);
      })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  tabButton(index: number, label: Resource) {
    Column({ space: 3 }) {
      Text(label)
        .fontSize(14)
        .fontWeight(this.currentTab === index ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.currentTab === index ? $r('app.color.design_accent')
          : $r('app.color.design_text_secondary'))
        .maxLines(1)
      Column()
        .width(18)
        .height(2)
        .borderRadius(1)
        .backgroundColor(this.currentTab === index ? $r('app.color.design_accent')
          : Color.Transparent)
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.tabsController.changeIndex(index);
    })
  }

  @Builder
  outlineView() {
    Scroll() {
      Column() {
        if (this.outlineEntries.length === 0) {
          Text($r('app.string.empty_outline'))
            .fontSize(13)
            .fontColor($r('app.color.design_text_secondary'))
            .padding({ top: 12 })
        } else {
          ForEach(this.outlineEntries, (entry: OutlineEntry, index: number) => {
            Text(entry.text)
              .fontSize(14)
              .fontColor($r('app.color.design_text_primary'))
              .width('100%')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .padding({ left: 8 + (entry.level - 1) * 12, top: 6, bottom: 6 })
              .borderRadius(6)
              .onClick(() => {
                this.onOutlineClick(entry);
              })
          }, (entry: OutlineEntry, index: number): string => `outline_${index}_${entry.level}_${entry.text}`)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 8, right: 8, top: 6, bottom: 12 })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  backlinksView() {
    Scroll() {
      Column() {
        if (this.backlinks.length === 0 && this.unlinked.length === 0) {
          Text($r('app.string.empty_backlinks'))
            .fontSize(13)
            .fontColor($r('app.color.design_text_secondary'))
            .padding({ top: 12 })
        } else {
          if (this.backlinks.length > 0) {
            Text($r('app.string.backlinks_linked'))
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.design_text_secondary'))
              .width('100%')
              .margin({ top: 8, bottom: 2 })
            ForEach(this.backlinks, (item: BacklinkItem, index: number) => {
              Column() {
                Text(item.sourceTitle)
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.design_accent'))
                  .width('100%')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(item.context)
                  .fontSize(12)
                  .fontColor($r('app.color.design_text_secondary'))
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
                  .margin({ top: 2 })
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .padding(10)
              .borderRadius(12)
              .backgroundColor($r('app.color.design_elevated'))
              .border({ width: 1, color: $r('app.color.design_stroke') })
              .margin({ top: 6 })
              .onClick(() => {
                this.onOpenNote(item.sourcePath);
              })
            }, (item: BacklinkItem, index: number): string => `backlink_${index}`)
          }
          if (this.unlinked.length > 0) {
            Text($r('app.string.backlinks_unlinked'))
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.design_text_secondary'))
              .width('100%')
              .margin({ top: 12, bottom: 2 })
            ForEach(this.unlinked, (item: UnlinkedMention, index: number) => {
              Column() {
                Row() {
                  Text(item.title)
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.design_text_primary'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1)
                  Text($r('app.string.backlinks_link_it'))
                    .fontSize(12)
                    .fontColor($r('app.color.design_accent'))
                    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                    .borderRadius(8)
                    .backgroundColor($r('app.color.design_accent_weak'))
                    .onClick(() => {
                      this.onLinkMention(item.path, item.title);
                    })
                }
                .width('100%')
                Text(item.context)
                  .fontSize(12)
                  .fontColor($r('app.color.design_text_secondary'))
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
                  .margin({ top: 2 })
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .padding(10)
              .borderRadius(12)
              .backgroundColor($r('app.color.design_elevated'))
              .border({ width: 1, color: $r('app.color.design_stroke') })
              .margin({ top: 6 })
              .onClick(() => {
                this.onOpenNote(item.path);
              })
            }, (item: UnlinkedMention, index: number): string => `unlinked_${index}`)
          }
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 8, right: 8, bottom: 12 })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  tagsView() {
    Scroll() {
      Column() {
        if (this.tags.length === 0) {
          Text($r('app.string.empty_tags'))
            .fontSize(13)
            .fontColor($r('app.color.design_text_secondary'))
            .padding({ top: 6 })
        } else {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.tags, (tag: string, index: number) => {
              Text(`#${tag}`)
                .fontSize(13)
                .fontColor($r('app.color.design_accent'))
                .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                .borderRadius(12)
                .backgroundColor($r('app.color.design_accent_weak'))
                .margin({ right: 8, bottom: 8 })
                .onClick(() => {
                  this.onOpenTag(tag);
                })
            }, (tag: string, index: number): string => `tag_${index}_${tag}`)
          }
          .width('100%')
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 10, right: 10, top: 10, bottom: 12 })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  propertiesView() {
    Scroll() {
      Column() {
        if (this.rowModels.length === 0) {
          Text($r('app.string.empty_props'))
            .fontSize(13)
            .fontColor($r('app.color.design_text_secondary'))
            .padding({ top: 6 })
        } else {
          ForEach(this.rowModels, (model: PropertyRowModel, index: number) => {
            NotePropertyRow({
              model: model,
              onUpdateProperty: (key: string, value: string, listValue: string[]): void => {
                this.onUpdateProperty(key, value, listValue);
              },
              onRemoveProperty: (key: string): void => {
                this.onRemoveProperty(key);
              }
            })
          }, (model: PropertyRowModel, index: number): string => `prop_${model.key}`)
        }
        if (this.addingProp) {
          this.newPropertyForm()
        } else {
          Text($r('app.string.props_add_new'))
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.design_accent'))
            .padding({ left: 12, right: 12, top: 7, bottom: 7 })
            .borderRadius(12)
            .backgroundColor($r('app.color.design_accent_weak'))
            .margin({ top: 10 })
            .onClick(() => {
              this.addingProp = true;
              this.newPropKey = '';
              this.newPropTypeIndex = 0;
            })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 10, right: 10, top: 6, bottom: 12 })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  /** 新增属性表单：属性名 + 类型选择。 */
  @Builder
  newPropertyForm() {
    Column() {
      TextInput({ placeholder: $r('app.string.props_key_hint'), text: this.newPropKey })
        .fontSize(13)
        .height(36)
        .width('100%')
        .padding({ left: 12, right: 12 })
        .borderRadius(10)
        .backgroundColor($r('app.color.design_elevated'))
        .border({ width: 1, color: $r('app.color.design_stroke') })
        .placeholderColor($r('app.color.design_text_secondary'))
        .fontColor($r('app.color.design_text_primary'))
        .caretColor($r('app.color.design_accent'))
        .onChange((value: string): void => {
          this.newPropKey = value;
        })
      Row() {
        this.propTypeChip(0, $r('app.string.props_type_text'))
        this.propTypeChip(1, $r('app.string.props_type_bool'))
        this.propTypeChip(2, $r('app.string.props_type_list'))
      }
      .width('100%')
      .margin({ top: 8 })
      Row() {
        Text($r('app.string.props_add'))
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.design_accent'))
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .borderRadius(10)
          .backgroundColor($r('app.color.design_accent_weak'))
          .onClick(() => {
            this.commitNewProperty();
          })
        Text($r('app.string.dialog_cancel'))
          .fontSize(13)
          .fontColor($r('app.color.design_text_secondary'))
          .padding({ left: 12, right: 8, top: 5, bottom: 5 })
          .onClick(() => {
            this.addingProp = false;
          })
      }
      .width('100%')
      .margin({ top: 8 })
    }
    .width('100%')
    .margin({ top: 10 })
  }

  /** 属性类型选择胶囊。 */
  @Builder
  propTypeChip(index: number, label: Resource) {
    Text(label)
      .fontSize(12)
      .fontColor(this.newPropTypeIndex === index ? $r('app.color.design_accent')
        : $r('app.color.design_text_secondary'))
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .margin({ right: 6 })
      .borderRadius(10)
      .backgroundColor(this.newPropTypeIndex === index ? $r('app.color.design_accent_weak')
        : $r('app.color.design_elevated'))
      .onClick(() => {
        this.newPropTypeIndex = index;
      })
  }

  /** 提交新增属性。 */
  private commitNewProperty(): void {
    const key: string = this.newPropKey.trim();
    if (key.length === 0) {
      return;
    }
    let type: MdPropType = MdPropType.STRING;
    if (this.newPropTypeIndex === 1) {
      type = MdPropType.BOOLEAN;
    } else if (this.newPropTypeIndex === 2) {
      type = MdPropType.LIST;
    }
    this.onAddProperty(key, type);
    this.addingProp = false;
    this.newPropKey = '';
    this.newPropTypeIndex = 0;
  }

  /** 局部关系图谱。 */
  @Builder
  graphView() {
    Column() {
      if (this.graph.nodes.length <= 1) {
        Text($r('app.string.graph_empty'))
          .fontSize(13)
          .fontColor($r('app.color.design_text_secondary'))
      } else {
        GraphView({
          graph: this.graph,
          canvasWidth: 280,
          canvasHeight: 240,
          onOpenNode: (path: string): void => {
            this.onOpenGraphNode(path);
          }
        })
      }
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .justifyContent(FlexAlign.Center)
  }
}

/** 单个属性行独立子组件：持有各自输入草稿与编辑态，通过 PropertyRowModel.@Trace 就地刷新。 */
@ComponentV2
struct NotePropertyRow {
  @Param model: PropertyRowModel = new PropertyRowModel(new MdProperty());
  @Event onUpdateProperty: (key: string, value: string, listValue: string[]) => void =
    (key: string, value: string, listValue: string[]): void => {};
  @Event onRemoveProperty: (key: string) => void = (key: string): void => {};
  @Local private editing: boolean = false;
  @Local private editValue: string = '';
  @Local private listInput: string = '';

  @Monitor('model.generation')
  onGenerationChanged(): void {
    this.editing = false;
    this.editValue = '';
    this.listInput = '';
  }

  build() {
    Column() {
      Row() {
        Text(this.model.property.key)
          .fontSize(13)
          .fontColor($r('app.color.design_text_secondary'))
          .layoutWeight(1)
        SymbolGlyph($r('sys.symbol.xmark'))
          .fontSize(12)
          .fontColor([$r('app.color.design_text_secondary')])
          .width(18)
          .height(18)
          .margin({ right: 6 })
          .onClick(() => {
            this.onRemoveProperty(this.model.property.key);
          })
        if (this.model.property.type === MdPropType.BOOLEAN) {
          Toggle({ type: ToggleType.Switch, isOn: this.model.property.value === 'true' })
            .selectedColor($r('app.color.design_accent'))
            .onChange((isOn: boolean): void => {
              const nextValue: string = isOn ? 'true' : 'false';
              const currentValue: string = this.model.property.value === 'true' ? 'true' : 'false';
              if (nextValue === currentValue) {
                return;
              }
              this.model.property = NotePropertyRow.withScalarValue(this.model.property, nextValue);
              this.onUpdateProperty(this.model.property.key, nextValue, []);
            })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.model.property.type === MdPropType.MAP) {
        // 嵌套 map：按原始块只读展示，避免误当列表/标量编辑导致内容丢失。
        Text(this.model.property.rawBlock)
          .fontSize(12)
          .fontColor($r('app.color.design_text_primary'))
          .width('100%')
          .margin({ top: 4 })
          .padding({ left: 8, right: 8, top: 6, bottom: 6 })
          .borderRadius(8)
          .backgroundColor($r('app.color.design_elevated'))
          .copyOption(CopyOptions.LocalDevice)
      } else if (this.model.property.type === MdPropType.LIST) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.model.property.listValue, (item: string, itemIndex: number) => {
            Row() {
              Text(item)
                .fontSize(12)
                .fontColor($r('app.color.design_text_primary'))
              SymbolGlyph($r('sys.symbol.xmark'))
                .fontSize(12)
                .fontColor([$r('app.color.design_text_secondary')])
                .width(16)
                .height(16)
                .margin({ left: 4 })
                .onClick(() => {
                  this.removeListItem(itemIndex);
                })
            }
            .padding({ left: 8, right: 6, top: 3, bottom: 3 })
            .borderRadius(10)
            .backgroundColor($r('app.color.design_elevated'))
            .margin({ right: 6, top: 6 })
          }, (item: string, itemIndex: number): string => `pv_${this.model.key}_${itemIndex}_${item}`)
        }
        .width('100%')
        Row() {
          TextInput({ placeholder: $r('app.string.props_new_item'), text: this.listInput })
            .fontSize(12)
            .height(34)
            .padding({ left: 10, right: 10 })
            .borderRadius(10)
            .layoutWeight(1)
            .backgroundColor($r('app.color.design_elevated'))
            .border({ width: 1, color: $r('app.color.design_stroke') })
            .placeholderColor($r('app.color.design_text_secondary'))
            .fontColor($r('app.color.design_text_primary'))
            .caretColor($r('app.color.design_accent'))
            .onChange((value: string): void => {
              this.listInput = value;
            })
            .onSubmit(() => {
              this.addListItem();
            })
          Button($r('app.string.props_add'))
            .type(ButtonType.Capsule)
            .height(32)
            .fontSize(12)
            .backgroundColor($r('app.color.design_elevated'))
            .fontColor($r('app.color.design_text_primary'))
            .margin({ left: 6 })
            .onClick(() => {
              this.addListItem();
            })
        }
        .width('100%')
        .margin({ top: 6 })
      } else if (this.model.property.type !== MdPropType.BOOLEAN) {
        if (this.editing) {
          Row() {
            TextInput({ text: this.editValue })
              .fontSize(13)
              .height(34)
              .padding({ left: 10, right: 10 })
              .borderRadius(10)
              .layoutWeight(1)
              .backgroundColor($r('app.color.design_elevated'))
              .border({ width: 1, color: $r('app.color.design_stroke') })
              .fontColor($r('app.color.design_text_primary'))
              .caretColor($r('app.color.design_accent'))
              .onChange((value: string): void => {
                this.editValue = value;
              })
              .onSubmit(() => {
                this.commitEdit();
              })
            Text($r('app.string.props_save'))
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.design_accent'))
              .padding({ left: 8, right: 4 })
              .onClick(() => {
                this.commitEdit();
              })
            Text($r('app.string.dialog_cancel'))
              .fontSize(12)
              .fontColor($r('app.color.design_text_secondary'))
              .padding({ left: 4 })
              .onClick(() => {
                this.editing = false;
              })
          }
          .width('100%')
          .margin({ top: 4 })
        } else {
          Row() {
            Text(this.propertyValue())
              .fontSize(13)
              .fontColor($r('app.color.design_text_primary'))
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            if (this.isDateLike(this.model.property.value)) {
              Text($r('app.string.props_pick_date'))
                .fontSize(12)
                .fontColor($r('app.color.design_accent'))
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .borderRadius(8)
                .backgroundColor($r('app.color.design_accent_weak'))
                .onClick(() => {
                  this.pickDate();
                })
            }
          }
          .width('100%')
          .margin({ top: 4 })
          .onClick(() => {
            this.editing = true;
            this.editValue = this.model.property.value;
          })
        }
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: 8, bottom: 8 })
    .border({ width: { bottom: 1 }, color: $r('app.color.design_divider') })
  }

  private propertyValue(): string {
    if (this.model.property.listValue.length > 0) {
      return this.model.property.listValue.join(', ');
    }
    return this.model.property.value;
  }

  /** 提交标量属性编辑（同步更新行内 @Trace 乐观状态，并上送串行写盘）。 */
  private commitEdit(): void {
    const nextValue: string = this.editValue;
    this.editing = false;
    this.model.property = NotePropertyRow.withScalarValue(this.model.property, nextValue);
    this.onUpdateProperty(this.model.property.key, nextValue, []);
  }

  /** 追加列表属性项。 */
  private addListItem(): void {
    const value: string = this.listInput.trim();
    if (value.length === 0) {
      return;
    }
    const current: MdProperty = this.model.property;
    const next: string[] = current.listValue.slice();
    next.push(value);
    this.listInput = '';
    this.model.property = NotePropertyRow.withListValue(current, next);
    this.onUpdateProperty(current.key, '', next);
  }

  /** 删除列表属性项。 */
  private removeListItem(index: number): void {
    const current: MdProperty = this.model.property;
    const next: string[] = current.listValue.slice();
    if (index < 0 || index >= next.length) {
      return;
    }
    next.splice(index, 1);
    this.model.property = NotePropertyRow.withListValue(current, next);
    this.onUpdateProperty(current.key, '', next);
  }

  private static withListValue(source: MdProperty, listValue: string[]): MdProperty {
    const copy: MdProperty = new MdProperty();
    copy.key = source.key;
    copy.value = '';
    copy.listValue = listValue;
    copy.type = MdPropType.LIST;
    copy.rawBlock = source.rawBlock;
    return copy;
  }

  private static withScalarValue(source: MdProperty, value: string): MdProperty {
    const copy: MdProperty = new MdProperty();
    copy.key = source.key;
    copy.value = value;
    copy.listValue = [];
    copy.type = source.type;
    copy.rawBlock = source.rawBlock;
    return copy;
  }

  /** 判断字符串是否为日期（YYYY-MM-DD）。 */
  private isDateLike(value: string): boolean {
    return /^\d{4}-\d{2}-\d{2}$/.test(value.trim());
  }

  /** 打开日期选择器。 */
  private pickDate(): void {
    const selected: Date = this.parseDate(this.model.property.value);
    this.getUIContext().showDatePickerDialog({
      start: new Date(2000, 0, 1),
      end: new Date(2100, 0, 1),
      selected: selected,
      onDateAccept: (value: Date): void => {
        const month: string = value.getMonth() + 1 < 10
          ? `0${value.getMonth() + 1}` : `${value.getMonth() + 1}`;
        const day: string = value.getDate() < 10 ? `0${value.getDate()}` : `${value.getDate()}`;
        const formatted: string = `${value.getFullYear()}-${month}-${day}`;
        this.model.property = NotePropertyRow.withScalarValue(this.model.property, formatted);
        this.onUpdateProperty(this.model.property.key, formatted, []);
      }
    });
  }

  /** 解析日期字符串，失败时返回今天。 */
  private parseDate(value: string): Date {
    const match: RegExpExecArray | null = /^(\d{4})-(\d{2})-(\d{2})$/.exec(value.trim());
    if (match === null) {
      return new Date();
    }
    return new Date(Number(match[1]), Number(match[2]) - 1, Number(match[3]));
  }
}
