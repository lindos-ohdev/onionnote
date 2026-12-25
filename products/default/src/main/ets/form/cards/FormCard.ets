interface RawCardTaskItem {
  path?: string;
  rawLine?: string;
  text?: string;
  source?: string;
  done?: boolean;
}

class CardTaskItem {
  path: string = '';
  rawLine: string = '';
  text: string = '';
  source: string = '';
  done: boolean = false;
}

interface CardMessageParams {
  action: string;
  path: string;
  rawLine: string;
}

interface CardMessageAction {
  action: string;
  params: CardMessageParams;
}

interface CardRouterParams {
  shortcutAction: string;
  notePath?: string;
  taskText?: string;
}

interface CardRouterAction {
  action: string;
  abilityName: string;
  params: CardRouterParams;
}

const cardStorage: LocalStorage = new LocalStorage();

/**
 * 桌面服务卡片页面（Ceramic Washi 瓷纸莫兰迪美学，V1 @Component + @LocalStorageProp）：
 * - 完整适配 1*2 / 2*2 / 2*4 / 4*4 四种官方尺寸；
 * - 点击右上/左栏「+」按钮 → router 拉起应用轻量「快速新增待办」弹窗写入今日日记；
 * - 点击待办左侧 28vp 大热区圆环 → message 直接勾选回写源笔记并即时刷新；
 * - 点击待办文案或日记摘要 → router 直达对应源笔记 / 今日日记。
 * - 全部颜色均走 app.color.* 资源，自动适配系统深浅色。
 */
@Entry(cardStorage)
@Component
struct FormCard {
  @LocalStorageProp('title') title: string = '今日待办';
  @LocalStorageProp('scope') scope: string = 'today';
  @LocalStorageProp('vaultName') vaultName: string = '洋葱笔记';
  @LocalStorageProp('todayDay') todayDay: string = '';
  @LocalStorageProp('todayMonth') todayMonth: string = '';
  @LocalStorageProp('weekday') weekday: string = '';
  @LocalStorageProp('dimension') dimension: string = '2*2';
  @LocalStorageProp('dailyNote') dailyNote: string = '今天没有待办事项';
  @LocalStorageProp('taskCount') taskCount: number = 0;
  @LocalStorageProp('taskItemsJson') taskItemsJson: string = '[]';
  @LocalStorageProp('updatedAt') updatedAt: string = '';

  private isAllScope(): boolean {
    return this.scope === 'all';
  }

  private scopeTitle(): string {
    return this.isAllScope() ? '全库待办' : '今日待办';
  }

  private scopeShortTitle(): string {
    return this.isAllScope() ? '全库' : '今日';
  }

  private emptyTitle(): string {
    return this.isAllScope() ? '全库暂无待办事项' : '今天没有待办事项';
  }

  private toggleScope(): void {
    const params: CardMessageParams = {
      action: 'toggle_scope',
      path: '',
      rawLine: ''
    };
    const payload: CardMessageAction = {
      action: 'message',
      params: params
    };
    postCardAction(this, payload);
  }

  private refreshCard(): void {
    const params: CardMessageParams = {
      action: 'refresh',
      path: '',
      rawLine: ''
    };
    const payload: CardMessageAction = {
      action: 'message',
      params: params
    };
    postCardAction(this, payload);
  }

  @Builder
  refreshCircleButton(size: number) {
    Row() {
      Text('↻')
        .fontSize(size >= 28 ? 14 : 12.5)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.design_tint_violet_fg'))
        .lineHeight(size)
    }
    .width(size)
    .height(size)
    .borderRadius(size / 2)
    .backgroundColor($r('app.color.design_tint_violet_pill'))
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .flexShrink(0)
    .onClick(() => {
      this.refreshCard();
    })
  }

  private parseTaskItems(maxCount: number): CardTaskItem[] {
    const items: CardTaskItem[] = [];
    if (this.taskItemsJson.length === 0 || maxCount <= 0) {
      return items;
    }
    try {
      const parsed: RawCardTaskItem[] = JSON.parse(this.taskItemsJson) as RawCardTaskItem[];
      if (!Array.isArray(parsed)) {
        return items;
      }
      for (const raw of parsed) {
        if (items.length >= maxCount) {
          break;
        }
        const path: string = typeof raw.path === 'string' ? raw.path : '';
        const rawLine: string = typeof raw.rawLine === 'string' ? raw.rawLine : '';
        const text: string = typeof raw.text === 'string' ? raw.text : '';
        const source: string = typeof raw.source === 'string' ? raw.source : '';
        const done: boolean = raw.done === true;
        if (path.length > 0 && rawLine.length > 0 && text.length > 0) {
          const item: CardTaskItem = new CardTaskItem();
          item.path = path;
          item.rawLine = rawLine;
          item.text = text;
          item.source = source;
          item.done = done;
          items.push(item);
        }
      }
    } catch (_error) {
    }
    return items;
  }

  private openRouter(shortcutAction: string, notePath?: string, taskText?: string): void {
    const routerParams: CardRouterParams = { shortcutAction: shortcutAction };
    if (notePath !== undefined && notePath.length > 0) {
      routerParams.notePath = notePath;
    }
    if (taskText !== undefined && taskText.length > 0) {
      routerParams.taskText = taskText;
    }
    const action: CardRouterAction = {
      action: 'router',
      abilityName: 'DefaultAbility',
      params: routerParams
    };
    postCardAction(this, action);
  }

  private toggleTask(item: CardTaskItem): void {
    const msgParams: CardMessageParams = {
      action: 'toggle_task',
      path: item.path,
      rawLine: item.rawLine
    };
    const action: CardMessageAction = {
      action: 'message',
      params: msgParams
    };
    postCardAction(this, action);
  }

  private dayLabel(): string {
    return this.todayDay.length > 0 ? this.todayDay : '·';
  }

  private countBadgeText(): string {
    return this.taskCount > 0 ? `${this.taskCount}` : '0';
  }

  /**
   * 卡片不支持 wordBreak(WordBreak.BREAK_ALL)（编译报错 11706006），默认 BREAK_WORD 会把空格后的
   * 长英文/标识整词推到下一行并在 maxLines(1) 下变成 "#task ..."。仅在渲染副本中为连续 ≥8 个
   * 非空白 ASCII 字符插入零宽空格，不改动底层 item.text / openRouter / toggleTask 数据。
   */
  private breakableDisplayText(text: string): string {
    return text.replace(/[A-Za-z0-9_.\-/]{8,}/g, (segment: string): string => {
      return segment.split('').join('\u200B');
    });
  }

  @Builder
  addCircleButton(size: number) {
    Row() {
      Text('+')
        .fontSize(size >= 30 ? 18 : 15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.design_on_accent'))
        .lineHeight(size >= 30 ? 18 : 15)
    }
    .width(size)
    .height(size)
    .borderRadius(size / 2)
    .backgroundColor($r('app.color.design_accent'))
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.openRouter('quick_add_task');
    })
  }

  @Builder
  dateBadge(size: number) {
    Column() {
      Text(this.dayLabel())
        .fontSize(size >= 28 ? 13 : 11)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.design_tint_violet_fg'))
        .lineHeight(size >= 28 ? 15 : 13)
    }
    .width(size)
    .height(size)
    .borderRadius(size >= 28 ? 9 : 7)
    .backgroundColor($r('app.color.design_tint_violet_pill'))
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  taskRow(item: CardTaskItem, showSource: boolean, compact: boolean) {
    Row({ space: 4 }) {
      // 大触控热区（30–34vp），隔离点击事件防止误触其他区域
      Row() {
        Row() {
          if (item.done) {
            Text('✓')
              .fontSize(compact ? 9.5 : 10.5)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.design_on_accent'))
          }
        }
          .width(compact ? 15 : 16)
          .height(compact ? 15 : 16)
          .borderRadius(compact ? 7.5 : 8)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .border({ width: 1.6, color: $r('app.color.design_accent') })
          .backgroundColor(item.done ? $r('app.color.design_accent') : $r('app.color.design_surface_solid'))
      }
      .width(compact ? 30 : 34)
      .height(compact ? 30 : 34)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .flexShrink(0)
      .hitTestBehavior(HitTestMode.Block)
      .onClick(() => {
        this.toggleTask(item);
      })

      Text(this.breakableDisplayText(item.text))
        .fontSize(compact ? 11.5 : 12.5)
        .fontColor(item.done ? $r('app.color.design_text_secondary') : $r('app.color.design_text_primary'))
        .decoration({ type: item.done ? TextDecorationType.LineThrough : TextDecorationType.None })
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
        .onClick(() => {
          this.openRouter('open_note', item.path, item.text);
        })

      if (showSource && item.source.length > 0) {
        Text(item.source)
          .fontSize(9.5)
          .fontColor($r('app.color.design_tint_violet_fg'))
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .borderRadius(6)
          .backgroundColor($r('app.color.design_tint_violet_bg'))
          .maxLines(1)
          .flexShrink(0)
      }
    }
    .width('100%')
    .padding({ left: 2, right: 8, top: compact ? 2 : 4, bottom: compact ? 2 : 4 })
    .borderRadius(compact ? 8 : 10)
    .backgroundColor($r('app.color.design_surface_solid'))
    .border({ width: 0.5, color: $r('app.color.design_stroke') })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  emptyTaskState(hintText: string) {
    Column({ space: 4 }) {
      Text(this.emptyTitle())
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.design_text_primary'))
      Text(hintText)
        .fontSize(10.5)
        .fontColor($r('app.color.design_text_secondary'))
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .padding({ left: 6, right: 6 })
    .borderRadius(12)
    .backgroundColor($r('app.color.design_tint_sage_bg'))
    .onClick(() => {
      this.openRouter('quick_add_task');
    })
  }

  // ==================== 1*2 迷你快捷条 ====================
  @Builder
  layout1x2() {
    Row({ space: 6 }) {
      this.dateBadge(28)
      Column({ space: 1 }) {
        Text(this.scopeShortTitle())
          .fontSize(12.5)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.design_text_primary'))
          .maxLines(1)
        Text(this.taskCount > 0 ? `${this.taskCount} 项` : '无待办')
          .fontSize(10.5)
          .fontColor($r('app.color.design_text_secondary'))
          .maxLines(1)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .onClick(() => {
        this.toggleScope();
      })
      this.addCircleButton(26)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 10, right: 10 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.design_bg'))
  }

  // ==================== 2*2 标准方卡 ====================
  @Builder
  layout2x2() {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        // 仅标题胶囊响应范围切换，避免包裹 Blank/+ /↻ 导致误触
        Row({ space: 5 }) {
          this.dateBadge(22)
          Text(this.scopeShortTitle())
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.design_text_primary'))
            .maxLines(1)
          Text(this.countBadgeText())
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.design_tint_violet_fg'))
            .padding({ left: 5, right: 5, top: 1, bottom: 1 })
            .borderRadius(6)
            .backgroundColor($r('app.color.design_tint_violet_pill'))
        }
        .alignItems(VerticalAlign.Center)
        .padding({ right: 2, top: 2, bottom: 2 })
        .borderRadius(8)
        .hitTestBehavior(HitTestMode.Block)
        .onClick(() => {
          this.toggleScope();
        })

        Blank()
        this.refreshCircleButton(22)
        this.addCircleButton(24)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.parseTaskItems(30).length > 0) {
        List({ space: 4 }) {
          ForEach(this.parseTaskItems(30), (item: CardTaskItem) => {
            ListItem() {
              this.taskRow(item, false, true)
            }
          }, (item: CardTaskItem, idx: number): string => `2x2_${idx}_${item.path}_${item.rawLine}_${item.done ? 1 : 0}_${item.source}`)
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Auto)
        .edgeEffect(EdgeEffect.Spring)
        .clip(true)
      } else {
        this.emptyTaskState('点右上角 + 记一条')
      }
    }
    .width('100%')
    .height('100%')
    .padding(11)
    .backgroundColor($r('app.color.design_bg'))
  }

  // ==================== 2*4 横向宽卡 ====================
  @Builder
  layout2x4() {
    Row({ space: 10 }) {
      // 左栏：品牌瓷纸日期区 + 新增待办胶囊
      Column() {
        Column({ space: 2 }) {
          Text(this.todayMonth.length > 0 ? `${this.todayMonth} ${this.weekday}` : '今日')
            .fontSize(10.5)
            .fontColor($r('app.color.design_tint_violet_fg'))
            .maxLines(1)
          Text(this.dayLabel())
            .fontSize(30)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.design_text_primary'))
            .lineHeight(34)
          Text(this.taskCount > 0 ? `${this.taskCount} 项待办` : '无待办')
            .fontSize(10.5)
            .fontColor($r('app.color.design_text_secondary'))
          Text(`${this.scopeTitle()} ⇄`)
            .fontSize(9.5)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.design_tint_violet_fg'))
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(6)
            .backgroundColor($r('app.color.design_tint_violet_pill'))
            .margin({ top: 4 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .onClick(() => {
          this.toggleScope();
        })

        Blank()

        Row({ space: 5 }) {
          Row({ space: 3 }) {
            Text('+')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.design_on_accent'))
            Text('新建')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.design_on_accent'))
              .maxLines(1)
          }
          .layoutWeight(1)
          .height(28)
          .borderRadius(14)
          .backgroundColor($r('app.color.design_accent'))
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.openRouter('quick_add_task');
          })

          this.refreshCircleButton(28)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width('34%')
      .height('100%')
      .padding(11)
      .borderRadius(14)
      .backgroundColor($r('app.color.design_tint_violet_bg'))

      // 右栏：可滚动待办清单
      Column() {
        if (this.parseTaskItems(30).length > 0) {
          List({ space: 5 }) {
            ForEach(this.parseTaskItems(30), (item: CardTaskItem) => {
              ListItem() {
                this.taskRow(item, false, true)
              }
            }, (item: CardTaskItem, idx: number): string => `2x4_${idx}_${item.path}_${item.rawLine}_${item.done ? 1 : 0}_${item.source}`)
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Auto)
          .edgeEffect(EdgeEffect.Spring)
          .clip(true)
        } else {
          this.emptyTaskState('点击左侧「新建待办」写入今日日记')
        }
      }
      .layoutWeight(1)
      .height('100%')
      .justifyContent(FlexAlign.Start)
    }
    .width('100%')
    .height('100%')
    .padding(11)
    .backgroundColor($r('app.color.design_bg'))
  }

  // ==================== 4*4 全能大卡 ====================
  @Builder
  layout4x4() {
    Column({ space: 10 }) {
      // 顶栏：日期 + 仓库名 + 新建待办胶囊
      Row({ space: 8 }) {
        this.dateBadge(32)
        Column({ space: 1 }) {
          Row({ space: 6 }) {
            Text(this.scopeTitle())
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.design_text_primary'))
            Text(this.countBadgeText())
              .fontSize(10.5)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.design_tint_violet_fg'))
              .padding({ left: 6, right: 6, top: 1, bottom: 1 })
              .borderRadius(6)
              .backgroundColor($r('app.color.design_tint_violet_pill'))
            Text('⇄')
              .fontSize(11)
              .fontColor($r('app.color.design_tint_violet_fg'))
          }
          .padding({ right: 4, top: 2, bottom: 2 })
          .hitTestBehavior(HitTestMode.Block)
          .onClick(() => {
            this.toggleScope();
          })

          Text(`${this.vaultName}${this.todayMonth.length > 0 ? ' · ' + this.todayMonth + this.todayDay + '日 ' + this.weekday : ''}`)
            .fontSize(10.5)
            .fontColor($r('app.color.design_text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Row({ space: 4 }) {
          Text('+')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.design_on_accent'))
          Text('新增待办')
            .fontSize(11.5)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.design_on_accent'))
        }
        .height(30)
        .padding({ left: 11, right: 11 })
        .borderRadius(15)
        .backgroundColor($r('app.color.design_accent'))
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .flexShrink(0)
        .onClick(() => {
          this.openRouter('quick_add_task');
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // 可滚动待办清单（右侧展示所属笔记修改时间，复用方案 A 单一事实源）
      if (this.parseTaskItems(30).length > 0) {
        List({ space: 5 }) {
          ForEach(this.parseTaskItems(30), (item: CardTaskItem) => {
            ListItem() {
              this.taskRow(item, true, false)
            }
          }, (item: CardTaskItem, idx: number): string => `4x4_${idx}_${item.path}_${item.rawLine}_${item.done ? 1 : 0}_${item.source}`)
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Auto)
        .edgeEffect(EdgeEffect.Spring)
        .clip(true)
      } else {
        this.emptyTaskState('点击右上角「+ 新增待办」写入今日日记')
      }

      Row({ space: 6 }) {
        Text(this.updatedAt.length > 0 ? `更新于 ${this.updatedAt}` : '点击刷新')
          .fontSize(9.5)
          .fontColor($r('app.color.design_text_secondary'))
        Text('↻')
          .fontSize(12)
          .fontColor($r('app.color.design_tint_violet_fg'))
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.refreshCard();
      })
    }
    .width('100%')
    .height('100%')
    .padding(14)
    .backgroundColor($r('app.color.design_bg'))
  }

  build() {
    if (this.dimension === '1*2') {
      this.layout1x2()
    } else if (this.dimension === '2*4') {
      this.layout2x4()
    } else if (this.dimension === '4*4') {
      this.layout4x4()
    } else {
      this.layout2x2()
    }
  }
}
