interface RawCardTaskItem {
  path?: string;
  rawLine?: string;
  text?: string;
}

class CardTaskItem {
  path: string = '';
  rawLine: string = '';
  text: string = '';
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
}

interface CardRouterAction {
  action: string;
  abilityName: string;
  params: CardRouterParams;
}

const cardStorage: LocalStorage = new LocalStorage();

/**
 * 桌面服务卡片页面（基于 LocalStorage + @LocalStorageProp + postCardAction）：
 * - 实时绑定 FormExtensionAbility 推送的今日日记摘要与 RDB 未完成待办；
 * - 点击待办项发送 message 事件，直接回写源笔记并重建派生索引；
 * - 点击标题/日记摘要通过 router 拉起应用进入今日日记。
 */
@Entry(cardStorage)
@Component
struct FormCard {
  @LocalStorageProp('title') title: string = '洋葱笔记';
  @LocalStorageProp('dailyNote') dailyNote: string = '加载中…';
  @LocalStorageProp('taskItemsJson') taskItemsJson: string = '[]';
  @LocalStorageProp('updatedAt') updatedAt: string = '';

  private parseTaskItems(): CardTaskItem[] {
    const items: CardTaskItem[] = [];
    if (this.taskItemsJson.length === 0) {
      return items;
    }
    try {
      const parsed: RawCardTaskItem[] = JSON.parse(this.taskItemsJson) as RawCardTaskItem[];
      if (!Array.isArray(parsed)) {
        return items;
      }
      for (const raw of parsed) {
        if (items.length >= 4) {
          break;
        }
        const path: string = typeof raw.path === 'string' ? raw.path : '';
        const rawLine: string = typeof raw.rawLine === 'string' ? raw.rawLine : '';
        const text: string = typeof raw.text === 'string' ? raw.text : '';
        if (path.length > 0 && rawLine.length > 0 && text.length > 0) {
          const item: CardTaskItem = new CardTaskItem();
          item.path = path;
          item.rawLine = rawLine;
          item.text = text;
          items.push(item);
        }
      }
    } catch (_error) {
    }
    return items;
  }

  private openDailyNote(): void {
    const routerParams: CardRouterParams = { shortcutAction: 'daily_note' };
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

  build() {
    Column({ space: 6 }) {
      Row() {
        Text(this.title.length > 0 ? this.title : '洋葱笔记')
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.design_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        if (this.updatedAt.length > 0) {
          Text(this.updatedAt.length >= 5 ? this.updatedAt.substring(this.updatedAt.length - 5) : this.updatedAt)
            .fontSize(9)
            .fontColor($r('app.color.design_text_secondary'))
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.openDailyNote();
      })

      if (this.parseTaskItems().length > 0) {
        Column({ space: 4 }) {
          ForEach(this.parseTaskItems(), (item: CardTaskItem) => {
            Row({ space: 6 }) {
              Row()
                .width(12)
                .height(12)
                .borderRadius(3)
                .border({ width: 1.5, color: $r('app.color.design_accent') })
              Text(item.text)
                .fontSize(11)
                .fontColor($r('app.color.design_text_primary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.toggleTask(item);
            })
          }, (item: CardTaskItem, idx: number): string => `${idx}_${item.path}_${item.rawLine}`)
        }
        .width('100%')
        .layoutWeight(1)
      } else {
        Text(this.dailyNote.length > 0 ? this.dailyNote : '今天还没有写日记')
          .fontSize(11)
          .fontColor($r('app.color.design_text_secondary'))
          .maxLines(3)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .layoutWeight(1)
          .onClick(() => {
            this.openDailyNote();
          })
      }
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(10)
    .backgroundColor($r('app.color.design_bg'))
  }
}
