interface RawCardTaskItem {
  path?: string;
  rawLine?: string;
  text?: string;
  locateText?: string;
  source?: string;
  done?: boolean;
}

class CardTaskItem {
  path: string = '';
  rawLine: string = '';
  text: string = '';
  locateText: string = '';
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

  private cachedJson: string = '';
  private cachedItems: CardTaskItem[] = [];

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
    if (maxCount <= 0 || this.taskItemsJson.length === 0) {
      return [];
    }
    if (this.cachedJson === this.taskItemsJson && this.cachedItems.length <= maxCount) {
      return this.cachedItems;
    }
    const items: CardTaskItem[] = [];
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
        const locateText: string = typeof raw.locateText === 'string' ? raw.locateText : '';
        const source: string = typeof raw.source === 'string' ? raw.source : '';
        const done: boolean = raw.done === true;
        if (path.length > 0 && rawLine.length > 0 && text.length > 0) {
          const item: CardTaskItem = new CardTaskItem();
          item.path = path;
          item.rawLine = rawLine;
          item.text = text;
          item.locateText = locateText;
          item.source = source;
          item.done = done;
          items.push(item);
        }
      }
    } catch (_error) {
    }
    this.cachedJson = this.taskItemsJson;
    this.cachedItems = items;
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
   * 卡片不支持 wordBreak(WordBreak.BREAK_ALL)（编译报错 11706006）。
   * 仅对 ≥12 字符的连续非空白 ASCII 串（URL、长标识、哈希等）做显示级软断行：
   * - 不拆短词与日期（如 2026-12-26、v1.6.11、HarmonyOS）；
   * - 优先在 / _ - . ? & = : 之后插入零宽空格；
   * - 若不含分隔符的子段仍 ≥12 字符，再按字符插入零宽空格，避免 maxLines(2) 异常截断。
   */
  private breakableDisplayText(text: string): string {
    return text.replace(/[A-Za-z0-9_.\-/:?&=+@#%]{12,}/g, (segment: string): string => {
      const soft: string = segment.replace(/([/_\-.?&=:])/g, '$1\u200B');
      return soft.replace(/[A-Za-z0-9+@#%]{12,}/g, (pure: string): string => {
        return pure.split('').join('\u200B');
      });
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
  taskRow(item: CardTaskItem, showSource: boolean, mode: number) {
    // mode: 0=2x2紧凑, 1=2x4中等, 2=4x4宽松
    Row({ space: mode === 0 ? 3 : 4 }) {
      // 独立触控热区（24–28vp 宽 × ≥28–34vp 高），兼顾窄卡正文宽度与点击精度
      Row() {
        Row() {
          if (item.done) {
            Text('✓')
              .fontSize(mode === 2 ? 10.5 : 10)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.design_on_accent'))
          }
        }
        .width(mode === 0 ? 14 : (mode === 1 ? 14.5 : 15.5))
        .height(mode === 0 ? 14 : (mode === 1 ? 14.5 : 15.5))
        .borderRadius(mode === 0 ? 7 : (mode === 1 ? 7.25 : 7.75))
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .border({ width: 1.5, color: $r('app.color.design_accent') })
        .backgroundColor(item.done ? $r('app.color.design_accent') : $r('app.color.design_surface_solid'))
      }
      .width(mode === 0 ? 24 : (mode === 1 ? 26 : 28))
      .height(mode === 0 ? 28 : (mode === 1 ? 30 : 34))
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .flexShrink(0)
      .hitTestBehavior(HitTestMode.Block)
      .onClick(() => {
        this.toggleTask(item);
      })

      Text(this.breakableDisplayText(item.text))
        .fontSize(mode === 2 ? 13.5 : (mode === 1 ? 12.5 : 12))
        .lineHeight(mode === 0 ? 15.5 : (mode === 1 ? 16.5 : 18.5))
        .fontColor(item.done ? $r('app.color.design_text_secondary') : $r('app.color.design_text_primary'))
        .decoration({ type: item.done ? TextDecorationType.LineThrough : TextDecorationType.None })
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
        .onClick(() => {
          this.openRouter('open_note', item.path, item.locateText.length > 0 ? item.locateText : item.text);
        })

      if (showSource && item.source.length > 0) {
        Text(item.source)
          .fontSize(10.5)
          .fontColor($r('app.color.design_tint_violet_fg'))
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .borderRadius(6)
          .backgroundColor($r('app.color.design_tint_violet_bg'))
          .maxLines(1)
          .flexShrink(0)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: mode === 0 ? 30 : (mode === 1 ? 32 : 38) })
    .padding({ left: mode === 0 ? 1 : 2, right: mode === 0 ? 6 : 8, top: mode === 0 ? 3 : 4, bottom: mode === 0 ? 3 : 4 })
    .borderRadius(mode === 0 ? 8 : 10)
    .backgroundColor($r('app.color.design_surface_solid'))
    .border({ width: 0.5, color: $r('app.color.design_stroke') })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  taskListSection(keyPrefix: string, showSource: boolean, mode: number, emptyHint: string) {
    if (this.parseTaskItems(30).length > 0) {
      List({ space: mode === 0 ? 4 : 5 }) {
        ForEach(this.parseTaskItems(30), (item: CardTaskItem) => {
          ListItem() {
            this.taskRow(item, showSource, mode)
          }
        }, (item: CardTaskItem, idx: number): string =>
          `${keyPrefix}_${idx}_${item.path}_${item.rawLine}_${item.text}_${item.done ? 1 : 0}_${item.source}`)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
      .edgeEffect(EdgeEffect.Spring)
      .clip(true)
    } else {
      this.emptyTaskState(emptyHint)
    }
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
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.design_text_primary'))
          .maxLines(1)
        Text(this.taskCount > 0 ? `${this.taskCount} 项` : '无待办')
          .fontSize(11)
          .fontColor($r('app.color.design_text_secondary'))
          .maxLines(1)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .onClick(() => {
        this.toggleScope();
      })
      this.addCircleButton(28)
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
      Row({ space: 4 }) {
        // 仅标题胶囊响应范围切换，避免包裹 Blank/+ /↻ 导致误触
        Row({ space: 4 }) {
          this.dateBadge(20)
          Text(this.scopeShortTitle())
            .fontSize(12.5)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.design_text_primary'))
            .maxLines(1)
          Text(this.countBadgeText())
            .fontSize(10.5)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.design_tint_violet_fg'))
            .padding({ left: 4, right: 4, top: 1, bottom: 1 })
            .borderRadius(6)
            .backgroundColor($r('app.color.design_tint_violet_pill'))
            .maxLines(1)
        }
        .alignItems(VerticalAlign.Center)
        .padding({ right: 2, top: 1, bottom: 1 })
        .borderRadius(8)
        .hitTestBehavior(HitTestMode.Block)
        .onClick(() => {
          this.toggleScope();
        })

        Blank()
        this.refreshCircleButton(21)
        this.addCircleButton(22)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      this.taskListSection('2x2', false, 0, '点右上角 + 记一条')
    }
    .width('100%')
    .height('100%')
    .padding(10)
    .backgroundColor($r('app.color.design_bg'))
  }

  // ==================== 2*4 横向宽卡 ====================
  @Builder
  layout2x4() {
    Row({ space: 8 }) {
      // 左栏：紧凑品牌瓷纸日期区 + 新增待办胶囊（控制在 29%，为右侧正文让出更多空间）
      Column() {
        Column({ space: 2 }) {
          Text(this.todayMonth.length > 0 ? `${this.todayMonth} ${this.weekday}` : '今日')
            .fontSize(10.5)
            .fontColor($r('app.color.design_tint_violet_fg'))
            .maxLines(1)
          Text(this.dayLabel())
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.design_text_primary'))
            .lineHeight(32)
          Text(this.taskCount > 0 ? `${this.taskCount} 项待办` : '无待办')
            .fontSize(10.5)
            .fontColor($r('app.color.design_text_secondary'))
            .maxLines(1)
          Text(`${this.scopeShortTitle()} ⇄`)
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.design_tint_violet_fg'))
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(6)
            .backgroundColor($r('app.color.design_tint_violet_pill'))
            .margin({ top: 3 })
            .maxLines(1)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .onClick(() => {
          this.toggleScope();
        })

        Blank()

        Row({ space: 4 }) {
          Row({ space: 2 }) {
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
          .height(26)
          .borderRadius(13)
          .backgroundColor($r('app.color.design_accent'))
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.openRouter('quick_add_task');
          })

          this.refreshCircleButton(26)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width('29%')
      .constraintSize({ minWidth: 82, maxWidth: 96 })
      .height('100%')
      .padding(9)
      .borderRadius(14)
      .backgroundColor($r('app.color.design_tint_violet_bg'))

      // 右栏：可滚动待办清单
      Column() {
        this.taskListSection('2x4', false, 1, '点左侧 + 新建')
      }
      .layoutWeight(1)
      .height('100%')
      .justifyContent(FlexAlign.Start)
    }
    .width('100%')
    .height('100%')
    .padding(10)
    .backgroundColor($r('app.color.design_bg'))
  }

  // ==================== 4*4 全能大卡 ====================
  @Builder
  layout4x4() {
    Column({ space: 8 }) {
      // 顶栏：日期 + 仓库名 + 新建待办胶囊
      Row({ space: 8 }) {
        this.dateBadge(32)
        Column({ space: 1 }) {
          Row({ space: 6 }) {
            Text(this.scopeTitle())
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.design_text_primary'))
              .maxLines(1)
            Text(this.countBadgeText())
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.design_tint_violet_fg'))
              .padding({ left: 6, right: 6, top: 1, bottom: 1 })
              .borderRadius(6)
              .backgroundColor($r('app.color.design_tint_violet_pill'))
              .maxLines(1)
            Text('⇄')
              .fontSize(12)
              .fontColor($r('app.color.design_tint_violet_fg'))
          }
          .padding({ right: 4, top: 1, bottom: 1 })
          .hitTestBehavior(HitTestMode.Block)
          .onClick(() => {
            this.toggleScope();
          })

          Text(`${this.vaultName}${this.todayMonth.length > 0 ? ' · ' + this.todayMonth + this.todayDay + '日 ' + this.weekday : ''}`)
            .fontSize(11)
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
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.design_on_accent'))
            .maxLines(1)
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
      this.taskListSection('4x4', true, 2, '点击右上角「+ 新增待办」写入今日日记')

      Row({ space: 6 }) {
        Text(this.updatedAt.length > 0 ? `更新于 ${this.updatedAt}` : '点击刷新')
          .fontSize(10.5)
          .fontColor($r('app.color.design_text_secondary'))
        Text('↻')
          .fontSize(13)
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
    .padding(12)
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
