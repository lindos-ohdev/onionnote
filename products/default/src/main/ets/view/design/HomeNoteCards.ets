import { VaultPath } from '@ohos/vault';
import { MoreDotsIcon } from '@ohos/common';
import { NoteTimeFormatter } from '../../viewmodel/NoteTimeFormatter';
import { RecentNoteItem } from '../../viewmodel/VaultViewModel';
import {
  formatNoteDisplayTime,
  isDailyNotePath,
  ItemLongPressModifier,
  noteCoverColor,
  noteFolderBadge,
  noteTintBg,
  noteTintFg,
  noteTintPill,
  noteTitleFromPath
} from './NoteActionHelper';

/**
 * 卡片右侧「更多操作」三点按钮（独立 @ComponentV2，适配 Repeat.virtualScroll 组件复用时的响应式着色）。
 */
@ComponentV2
struct CardMoreDotsButton {
  @Param tintColor: Resource = $r('app.color.design_text_secondary');
  @Param compact: boolean = false;
  @Event onTap: (x: number, y: number) => void = (_x: number, _y: number): void => {};

  build() {
    Stack() {
      MoreDotsIcon({
        iconSize: this.compact ? 16 : 18,
        tintColor: this.tintColor,
        iconOpacity: 0.78
      })
    }
    .width(this.compact ? 28 : 36)
    .height(this.compact ? 30 : 36)
    .borderRadius(this.compact ? 10 : 12)
    .responseRegion(this.compact ? { x: -6, y: -6, width: 40, height: 42 } : { x: 0, y: 0, width: 36, height: 36 })
    .hoverEffect(HoverEffect.Highlight)
    .accessibilityText($r('app.string.note_more_actions'))
    .onClick((event: ClickEvent) => {
      this.onTap(event.windowX, event.windowY);
    })
  }
}

function resolveTimelinePrimaryBadge(item: RecentNoteItem, fallbackIdx: number, mtimeSec: number = 0): string {
  if (item.title.length >= 10 && item.title.charAt(4) === '-' && item.title.charAt(7) === '-') {
    return item.title.substring(8, 10);
  }
  const tsMs: number = NoteTimeFormatter.effectiveNoteTimeMs(mtimeSec, item.openedAt);
  if (tsMs > 0) {
    const d: Date = new Date(tsMs);
    const day: number = d.getDate();
    return day < 10 ? `0${day}` : `${day}`;
  }
  if (item.title.length >= 2 && item.title.charAt(0) >= '0' && item.title.charAt(0) <= '9' &&
    item.title.charAt(1) >= '0' && item.title.charAt(1) <= '9') {
    return item.title.substring(0, 2);
  }
  const seq: number = fallbackIdx + 1;
  return seq < 10 ? `0${seq}` : `${seq}`;
}

function resolveTimelineSecondaryBadge(item: RecentNoteItem, mtimeSec: number = 0): ResourceStr {
  if (item.title.length >= 10 && item.title.charAt(4) === '-' && item.title.charAt(7) === '-') {
    const monthNum: number = Number.parseInt(item.title.substring(5, 7));
    if (!Number.isNaN(monthNum) && monthNum >= 1 && monthNum <= 12) {
      return $r('app.string.timeline_month_fmt', monthNum);
    }
  }
  const tsMs: number = NoteTimeFormatter.effectiveNoteTimeMs(mtimeSec, item.openedAt);
  if (tsMs > 0) {
    const d: Date = new Date(tsMs);
    return $r('app.string.timeline_month_fmt', d.getMonth() + 1);
  }
  return $r('app.string.more_stat_notes');
}

function createNoteLongPressModifier(
  resolvePath: () => string,
  onLongPress: (path: string, isDir: boolean, x: number, y: number) => void,
  onLongPressEnd: () => void
): ItemLongPressModifier {
  return new ItemLongPressModifier(
    '',
    false,
    (targetPath: string, isDir: boolean, x: number, y: number): void => {
      onLongPress(targetPath, isDir, x, y);
    },
    (): void => {
      onLongPressEnd();
    },
    (): void => {
      onLongPressEnd();
    },
    resolvePath
  );
}

/** 首页素雅笔记卡片（@ComponentV2 封装以支持 Repeat.virtualScroll 复用刷新）。 */
@ComponentV2
export struct HomeRecentNoteCard {
  @Param item: RecentNoteItem = new RecentNoteItem();
  @Param mtimeSec: number = 0;
  @Param dayKey: string = '';
  @Param bookmarked: boolean = false;
  @Param selected: boolean = false;
  @Param selectionMode: boolean = false;
  @Param checked: boolean = false;
  @Param dailyNoteFolder: string = VaultPath.DAILY_ROOT_DIR;
  @Event onOpen: (path: string) => void = (_path: string): void => {};
  @Event onMore: (path: string, x: number, y: number) => void =
    (_p: string, _x: number, _y: number): void => {};
  @Event onLongPress: (path: string, isDir: boolean, x: number, y: number) => void =
    (_p: string, _d: boolean, _x: number, _y: number): void => {};
  @Event onRightClick: (path: string, isDir: boolean, x: number, y: number) => void =
    (_p: string, _d: boolean, _x: number, _y: number): void => {};
  @Event onLongPressEnd: () => void = (): void => {};

  private longPressMod: ItemLongPressModifier = createNoteLongPressModifier(
    (): string => this.item.path,
    (targetPath: string, isDir: boolean, x: number, y: number): void => {
      this.onLongPress(targetPath, isDir, x, y);
    },
    (): void => { this.onLongPressEnd(); }
  );
  /** 卡片实际宽度（vp），配合多选框扣减驱动紧凑态，避免折叠展开窄左栏标题截断。 */
  @Local cardWidthVp: number = 0;

  @Computed
  get isCompact(): boolean {
    if (this.cardWidthVp <= 0) {
      return false;
    }
    return this.cardWidthVp - (this.selectionMode ? 28 : 0) < 300;
  }

  build() {
    Row({ space: this.isCompact ? 6 : 12 }) {
      if (this.selectionMode) {
        Text(this.checked ? '✓' : '')
          .fontSize(12)
          .fontColor($r('app.color.design_on_accent'))
          .width(20)
          .height(20)
          .textAlign(TextAlign.Center)
          .borderRadius(10)
          .backgroundColor(this.checked ? $r('app.color.design_accent') : $r('app.color.design_elevated'))
          .border({ width: 1, color: $r('app.color.design_stroke') })
      }
      if (!this.isCompact) {
        Stack() {
          SymbolGlyph(isDailyNotePath(this.item.path, this.dailyNoteFolder) ? $r('sys.symbol.calendar') : $r('sys.symbol.doc_plaintext'))
            .fontSize(18)
            .fontColor([noteTintFg(this.item.path)])
            .width(20)
            .height(20)
        }
        .width(38)
        .height(42)
        .borderRadius(11)
        .backgroundColor(noteTintPill(this.item.path))
      }

      Column({ space: 5 }) {
        Row({ space: 5 }) {
          if (this.isCompact && isDailyNotePath(this.item.path, this.dailyNoteFolder)) {
            SymbolGlyph($r('sys.symbol.calendar'))
              .fontSize(14)
              .fontColor([noteTintFg(this.item.path)])
              .width(15)
              .height(15)
              .flexShrink(0)
          }
          Text(this.item.title)
            .fontSize(15.5)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.design_text_primary'))
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.bookmarked) {
            SymbolGlyph($r('sys.symbol.star_fill'))
              .fontSize(13)
              .fontColor([$r('app.color.design_accent')])
              .width(14)
              .height(14)
              .flexShrink(0)
          }
        }
        .width('100%')

        Row({ space: 8 }) {
          Text(noteFolderBadge(this.item.path))
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(noteTintFg(this.item.path))
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .borderRadius(7)
            .backgroundColor(noteTintPill(this.item.path))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)
          if (NoteTimeFormatter.effectiveNoteTimeMs(this.mtimeSec, this.item.openedAt) > 0) {
            Text(this.dayKey.length >= 0 ? formatNoteDisplayTime(NoteTimeFormatter.effectiveNoteTimeMs(this.mtimeSec, this.item.openedAt)) : '')
              .fontSize(11.5)
              .fontColor(noteTintFg(this.item.path))
              .maxLines(1)
              .flexShrink(0)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      CardMoreDotsButton({
        tintColor: noteTintFg(this.item.path),
        compact: this.isCompact,
        onTap: (x: number, y: number): void => {
          this.onMore(this.item.path, x, y);
        }
      })
    }
    .width('100%')
    .padding({ left: 12, right: this.isCompact ? 6 : 10, top: 12, bottom: 12 })
    .borderRadius(16)
    .backgroundColor(noteTintBg(this.item.path))
    .border({
      width: this.selected ? 1.5 : 0.8,
      color: this.selected ? $r('app.color.design_accent') : noteTintPill(this.item.path)
    })
    .hoverEffect(HoverEffect.Highlight)
    .onAreaChange((_oldVal: Area, newVal: Area): void => {
      const w: number = Number(newVal.width);
      if (w > 0 && w !== this.cardWidthVp) {
        this.cardWidthVp = w;
      }
    })
    .gestureModifier(this.longPressMod)
    .onMouse((event: MouseEvent): void => {
      if (event.button === MouseButton.Right && event.action === MouseAction.Press) {
        this.onRightClick(this.item.path, false, event.windowX, event.windowY);
      }
    })
    .onClick(() => {
      this.onOpen(this.item.path);
    })
  }
}

/** 首页收藏笔记卡片（@ComponentV2 封装，支持虚拟滚动正确刷新）。 */
@ComponentV2
export struct HomeBookmarkNoteCard {
  @Param item: RecentNoteItem = new RecentNoteItem();
  @Param mtimeSec: number = 0;
  @Param dayKey: string = '';
  @Param selected: boolean = false;
  @Event onOpen: (path: string) => void = (_path: string): void => {};
  @Event onToggleBookmark: (path: string) => void = (_path: string): void => {};
  @Event onMore: (path: string, x: number, y: number) => void =
    (_p: string, _x: number, _y: number): void => {};
  @Event onLongPress: (path: string, isDir: boolean, x: number, y: number) => void =
    (_p: string, _d: boolean, _x: number, _y: number): void => {};
  @Event onRightClick: (path: string, isDir: boolean, x: number, y: number) => void =
    (_p: string, _d: boolean, _x: number, _y: number): void => {};
  @Event onLongPressEnd: () => void = (): void => {};

  private longPressMod: ItemLongPressModifier = createNoteLongPressModifier(
    (): string => this.item.path,
    (targetPath: string, isDir: boolean, x: number, y: number): void => {
      this.onLongPress(targetPath, isDir, x, y);
    },
    (): void => { this.onLongPressEnd(); }
  );
  @Local cardWidthVp: number = 0;

  @Computed
  get isCompact(): boolean {
    return this.cardWidthVp > 0 && this.cardWidthVp < 300;
  }

  build() {
    Row({ space: this.isCompact ? 6 : 12 }) {
      if (!this.isCompact) {
        Stack() {
          SymbolGlyph($r('sys.symbol.star_fill'))
            .fontSize(16)
            .fontColor([$r('app.color.design_accent')])
            .width(18)
            .height(18)
        }
        .width(36)
        .height(36)
        .borderRadius(10)
        .backgroundColor(noteTintPill(this.item.path))
        .onClick(() => {
          this.onToggleBookmark(this.item.path);
        })
      }

      Column({ space: 5 }) {
        Row({ space: 5 }) {
          if (this.isCompact) {
            Stack() {
              SymbolGlyph($r('sys.symbol.star_fill'))
                .fontSize(13)
                .fontColor([$r('app.color.design_accent')])
                .width(14)
                .height(14)
            }
            .width(18)
            .height(20)
            .flexShrink(0)
            .responseRegion({ x: -6, y: -6, width: 30, height: 32 })
            .onClick(() => {
              this.onToggleBookmark(this.item.path);
            })
          }
          Text(noteTitleFromPath(this.item.path))
            .fontSize(15.5)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.design_text_primary'))
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        Row({ space: 8 }) {
          Text(noteFolderBadge(this.item.path))
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(noteTintFg(this.item.path))
            .padding({ left: 7, right: 7, top: 2, bottom: 2 })
            .borderRadius(7)
            .backgroundColor(noteTintPill(this.item.path))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)
          if (NoteTimeFormatter.effectiveNoteTimeMs(this.mtimeSec, this.item.openedAt) > 0) {
            Text(this.dayKey.length >= 0 ? formatNoteDisplayTime(NoteTimeFormatter.effectiveNoteTimeMs(this.mtimeSec, this.item.openedAt)) : '')
              .fontSize(11.5)
              .fontColor(noteTintFg(this.item.path))
              .maxLines(1)
              .flexShrink(0)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      CardMoreDotsButton({
        tintColor: noteTintFg(this.item.path),
        compact: this.isCompact,
        onTap: (x: number, y: number): void => {
          this.onMore(this.item.path, x, y);
        }
      })
    }
    .width('100%')
    .padding({ left: 12, right: this.isCompact ? 6 : 10, top: 12, bottom: 12 })
    .borderRadius(16)
    .backgroundColor(noteTintBg(this.item.path))
    .border({
      width: this.selected ? 1.5 : 0.8,
      color: this.selected ? $r('app.color.design_accent') : noteTintPill(this.item.path)
    })
    .hoverEffect(HoverEffect.Highlight)
    .onAreaChange((_oldVal: Area, newVal: Area): void => {
      const w: number = Number(newVal.width);
      if (w > 0 && w !== this.cardWidthVp) {
        this.cardWidthVp = w;
      }
    })
    .gestureModifier(this.longPressMod)
    .onMouse((event: MouseEvent): void => {
      if (event.button === MouseButton.Right && event.action === MouseAction.Press) {
        this.onRightClick(this.item.path, false, event.windowX, event.windowY);
      }
    })
    .onClick(() => {
      this.onOpen(this.item.path);
    })
  }
}

/** 时间线流单行笔记卡片（@ComponentV2 封装，支持 Repeat.virtualScroll 复用刷新）。 */
@ComponentV2
export struct HomeTimelineNoteRow {
  @Param item: RecentNoteItem = new RecentNoteItem();
  @Param mtimeSec: number = 0;
  @Param dayKey: string = '';
  @Param index: number = 0;
  @Param bookmarked: boolean = false;
  @Param selected: boolean = false;
  @Param selectionMode: boolean = false;
  @Param checked: boolean = false;
  @Event onOpen: (path: string) => void = (_path: string): void => {};
  @Event onToggleBookmark: (path: string) => void = (_path: string): void => {};
  @Event onMore: (path: string, x: number, y: number) => void =
    (_p: string, _x: number, _y: number): void => {};
  @Event onLongPress: (path: string, isDir: boolean, x: number, y: number) => void =
    (_p: string, _d: boolean, _x: number, _y: number): void => {};
  @Event onRightClick: (path: string, isDir: boolean, x: number, y: number) => void =
    (_p: string, _d: boolean, _x: number, _y: number): void => {};
  @Event onLongPressEnd: () => void = (): void => {};

  private longPressMod: ItemLongPressModifier = createNoteLongPressModifier(
    (): string => this.item.path,
    (targetPath: string, isDir: boolean, x: number, y: number): void => {
      this.onLongPress(targetPath, isDir, x, y);
    },
    (): void => { this.onLongPressEnd(); }
  );
  /** 容器宽度驱动的紧凑态（< 320vp，适配折叠展开窄左栏、小窗分屏与多选模式）。 */
  @Local cardWidthVp: number = 0;

  @Computed
  get isCompact(): boolean {
    if (this.cardWidthVp <= 0) {
      return false;
    }
    return this.cardWidthVp - (this.selectionMode ? 28 : 0) < 320;
  }

  build() {
    Row({ space: this.isCompact ? 8 : 12 }) {
      if (this.selectionMode) {
        Text(this.checked ? '✓' : '')
          .fontSize(12)
          .fontColor($r('app.color.design_on_accent'))
          .width(20)
          .height(20)
          .textAlign(TextAlign.Center)
          .borderRadius(10)
          .backgroundColor(this.checked ? $r('app.color.design_accent') : $r('app.color.design_elevated'))
          .border({ width: 1, color: $r('app.color.design_stroke') })
      }
      Column({ space: 2 }) {
        Text(resolveTimelinePrimaryBadge(this.item, this.index, this.mtimeSec))
          .fontSize(this.isCompact ? 19 : 22)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.design_text_primary'))
        Text(resolveTimelineSecondaryBadge(this.item, this.mtimeSec))
          .fontSize(11)
          .fontColor($r('app.color.design_text_secondary'))
      }
      .width(this.isCompact ? 36 : 44)
      .alignItems(HorizontalAlign.Start)
      .padding({ top: 4 })

      Column({ space: this.isCompact ? 8 : 10 }) {
        Row({ space: this.isCompact ? 6 : 10 }) {
          if (!this.isCompact) {
            Column() {
              Text(this.item.title.length > 0 ?
                this.item.title.substring(0, Math.min(2, this.item.title.length)) : 'MD')
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.design_cover_text'))
                .maxLines(1)
            }
            .width(36)
            .height(42)
            .borderRadius(8)
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
            .backgroundColor(noteCoverColor(this.item.path))
            .border({ width: 1, color: $r('app.color.design_stroke') })
          }

          Text(this.item.title)
            .fontSize(this.isCompact ? 15 : 16)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.design_text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)

          CardMoreDotsButton({
            tintColor: noteTintFg(this.item.path),
            compact: this.isCompact,
            onTap: (x: number, y: number): void => {
              this.onMore(this.item.path, x, y);
            }
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Row({ space: 6 }) {
          Text(noteFolderBadge(this.item.path))
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(noteTintFg(this.item.path))
            .padding({ left: this.isCompact ? 6 : 8, right: this.isCompact ? 6 : 8, top: 2, bottom: 2 })
            .borderRadius(8)
            .backgroundColor(noteTintPill(this.item.path))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)
          Blank()
          Stack() {
            SymbolGlyph(this.bookmarked ? $r('sys.symbol.star_fill') : $r('sys.symbol.star'))
              .fontSize(15)
              .fontColor([this.bookmarked ?
                $r('app.color.design_accent') : noteTintFg(this.item.path)])
              .width(16)
              .height(16)
          }
          .width(24)
          .height(24)
          .flexShrink(0)
          .onClick(() => {
            this.onToggleBookmark(this.item.path);
          })
          if (NoteTimeFormatter.effectiveNoteTimeMs(this.mtimeSec, this.item.openedAt) > 0) {
            Text(this.dayKey.length >= 0 ? formatNoteDisplayTime(NoteTimeFormatter.effectiveNoteTimeMs(this.mtimeSec, this.item.openedAt)) : '')
              .fontSize(11)
              .fontColor(noteTintFg(this.item.path))
              .maxLines(1)
              .flexShrink(0)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .layoutWeight(1)
      .padding(this.isCompact ? 10 : 14)
      .borderRadius(18)
      .backgroundColor(noteTintBg(this.item.path))
      .border({
        width: this.selected ? 1.5 : 0.8,
        color: this.selected ? $r('app.color.design_accent') : noteTintPill(this.item.path)
      })
      .hoverEffect(HoverEffect.Highlight)
      .gestureModifier(this.longPressMod)
      .onMouse((event: MouseEvent): void => {
        if (event.button === MouseButton.Right && event.action === MouseAction.Press) {
          this.onRightClick(this.item.path, false, event.windowX, event.windowY);
        }
      })
      .onClick(() => {
        this.onOpen(this.item.path);
      })
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .onAreaChange((_oldVal: Area, newVal: Area): void => {
      const w: number = Number(newVal.width);
      if (w > 0 && w !== this.cardWidthVp) {
        this.cardWidthVp = w;
      }
    })
  }
}

/** 书架宫格模式莫兰迪便签封面卡（@ComponentV2 封装，支持 Repeat.virtualScroll 复用刷新）。 */
@ComponentV2
export struct HomeBookCoverCard {
  @Param item: RecentNoteItem = new RecentNoteItem();
  @Param mtimeSec: number = 0;
  @Param dayKey: string = '';
  @Param coverHeight: number = 130;
  @Param bookmarked: boolean = false;
  @Param selected: boolean = false;
  @Event onOpen: (path: string) => void = (_path: string): void => {};
  @Event onToggleBookmark: (path: string) => void = (_path: string): void => {};
  @Event onMore: (path: string, x: number, y: number) => void =
    (_p: string, _x: number, _y: number): void => {};
  @Event onLongPress: (path: string, isDir: boolean, x: number, y: number) => void =
    (_p: string, _d: boolean, _x: number, _y: number): void => {};
  @Event onRightClick: (path: string, isDir: boolean, x: number, y: number) => void =
    (_p: string, _d: boolean, _x: number, _y: number): void => {};
  @Event onLongPressEnd: () => void = (): void => {};

  private longPressMod: ItemLongPressModifier = createNoteLongPressModifier(
    (): string => this.item.path,
    (targetPath: string, isDir: boolean, x: number, y: number): void => {
      this.onLongPress(targetPath, isDir, x, y);
    },
    (): void => { this.onLongPressEnd(); }
  );

  build() {
    Column({ space: 6 }) {
      Column() {
        Column() {
          Row() {
            Blank()
            Stack() {
              SymbolGlyph(this.bookmarked ? $r('sys.symbol.star_fill') : $r('sys.symbol.star'))
                .fontSize(13)
                .fontColor([$r('app.color.design_cover_text')])
                .width(16)
                .height(16)
                .opacity(this.bookmarked ? 1.0 : 0.72)
            }
            .width(22)
            .height(22)
            .alignContent(Alignment.Center)
            .onClick(() => {
              this.onToggleBookmark(this.item.path);
            })
          }
          .width('100%')

          Text(this.item.title)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.design_cover_text'))
            .textAlign(TextAlign.Center)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .lineHeight(16)
            .width('100%')
            .margin({ top: 4 })

          Row()
            .width(18)
            .height(1)
            .backgroundColor($r('app.color.design_cover_text'))
            .opacity(0.65)
            .margin({ top: 6 })

          Blank()

          Text(noteFolderBadge(this.item.path))
            .fontSize(10)
            .fontColor($r('app.color.design_cover_text'))
            .opacity(0.85)
            .maxLines(1)
        }
        .width('100%')
        .height('100%')
        .padding({ left: 7, right: 7, top: 5, bottom: 7 })
        .borderRadius(6)
        .border({ width: 1, color: $r('app.color.design_cover_text') })
        .alignItems(HorizontalAlign.Center)
      }
      .width('100%')
      .height(this.coverHeight)
      .padding(6)
      .borderRadius(10)
      .backgroundColor(noteCoverColor(this.item.path))
      .border({
        width: this.selected ? 2 : 1,
        color: this.selected ? $r('app.color.design_accent') : $r('app.color.design_stroke')
      })
      .shadow({ radius: 10, color: $r('app.color.design_shadow'), offsetY: 3 })
      .hoverEffect(HoverEffect.Highlight)

      Text(this.item.title)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.design_text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      Row({ space: 4 }) {
        Text(NoteTimeFormatter.effectiveNoteTimeMs(this.mtimeSec, this.item.openedAt) > 0 ?
          (this.dayKey.length >= 0 ? formatNoteDisplayTime(NoteTimeFormatter.effectiveNoteTimeMs(this.mtimeSec, this.item.openedAt)) : '') : this.item.path)
          .fontSize(11)
          .fontColor($r('app.color.design_text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        CardMoreDotsButton({
          tintColor: $r('app.color.design_text_secondary'),
          compact: true,
          onTap: (x: number, y: number): void => {
            this.onMore(this.item.path, x, y);
          }
        })
      }
      .width('100%')
      .height(24)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .gestureModifier(this.longPressMod)
    .onMouse((event: MouseEvent): void => {
      if (event.button === MouseButton.Right && event.action === MouseAction.Press) {
        this.onRightClick(this.item.path, false, event.windowX, event.windowY);
      }
    })
    .onClick(() => {
      this.onOpen(this.item.path);
    })
  }
}

/** 书架宫格首行 2:1 最近编辑笔记精选大卡（@ComponentV2 封装）。 */
@ComponentV2
export struct HomeFeaturedSpreadCard {
  @Param item: RecentNoteItem = new RecentNoteItem();
  @Param mtimeSec: number = 0;
  @Param dayKey: string = '';
  @Param bookmarked: boolean = false;
  @Param selected: boolean = false;
  @Event onOpen: (path: string) => void = (_path: string): void => {};
  @Event onToggleBookmark: (path: string) => void = (_path: string): void => {};
  @Event onMore: (path: string, x: number, y: number) => void =
    (_p: string, _x: number, _y: number): void => {};
  @Event onLongPress: (path: string, isDir: boolean, x: number, y: number) => void =
    (_p: string, _d: boolean, _x: number, _y: number): void => {};
  @Event onRightClick: (path: string, isDir: boolean, x: number, y: number) => void =
    (_p: string, _d: boolean, _x: number, _y: number): void => {};
  @Event onLongPressEnd: () => void = (): void => {};

  private longPressMod: ItemLongPressModifier = createNoteLongPressModifier(
    (): string => this.item.path,
    (targetPath: string, isDir: boolean, x: number, y: number): void => {
      this.onLongPress(targetPath, isDir, x, y);
    },
    (): void => { this.onLongPressEnd(); }
  );

  build() {
    Column({ space: 6 }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        Column({ space: 6 }) {
          Row({ space: 6 }) {
            Text($r('app.string.files_featured_badge'))
              .fontSize(10)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.design_accent'))
              .padding({ left: 7, right: 7, top: 2, bottom: 2 })
              .borderRadius(6)
              .backgroundColor($r('app.color.design_accent_weak'))
            Text(noteFolderBadge(this.item.path))
              .fontSize(10)
              .fontColor($r('app.color.design_cover_text'))
              .opacity(0.65)
              .maxLines(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Text(this.item.title)
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.design_cover_text'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .lineHeight(20)
            .width('100%')

          Blank()

          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.doc_plaintext'))
              .fontSize(13)
              .fontColor([$r('app.color.design_cover_text')])
              .width(14)
              .height(14)
              .opacity(0.7)
            Text(this.item.path)
              .fontSize(10)
              .fontColor($r('app.color.design_cover_text'))
              .opacity(0.7)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .height('100%')
        .padding({ left: 12, right: 12, top: 12, bottom: 10 })
        .alignItems(HorizontalAlign.Start)

        Stack() {
          SymbolGlyph(this.bookmarked ? $r('sys.symbol.star_fill') : $r('sys.symbol.star'))
            .fontSize(15)
            .fontColor([this.bookmarked ?
              $r('app.color.design_accent') : $r('app.color.design_cover_text')])
            .width(16)
            .height(16)
        }
        .width(28)
        .height(28)
        .margin({ top: 4, right: 4 })
        .onClick(() => {
          this.onToggleBookmark(this.item.path);
        })
      }
      .width('100%')
      .height(124)
      .borderRadius(12)
      .backgroundColor($r('app.color.design_cover_ink'))
      .border({
        width: this.selected ? 2 : 1,
        color: this.selected ? $r('app.color.design_accent') : $r('app.color.design_stroke')
      })
      .shadow({ radius: 12, color: $r('app.color.design_shadow'), offsetY: 4 })
      .hoverEffect(HoverEffect.Highlight)

      Text(this.item.title)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.design_text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      Row({ space: 4 }) {
        Text(NoteTimeFormatter.effectiveNoteTimeMs(this.mtimeSec, this.item.openedAt) > 0 ?
          (this.dayKey.length >= 0 ? formatNoteDisplayTime(NoteTimeFormatter.effectiveNoteTimeMs(this.mtimeSec, this.item.openedAt)) : '') : noteFolderBadge(this.item.path))
          .fontSize(11)
          .fontColor($r('app.color.design_text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        CardMoreDotsButton({
          tintColor: $r('app.color.design_text_secondary'),
          compact: true,
          onTap: (x: number, y: number): void => {
            this.onMore(this.item.path, x, y);
          }
        })
      }
      .width('100%')
      .height(24)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .gestureModifier(this.longPressMod)
    .onMouse((event: MouseEvent): void => {
      if (event.button === MouseButton.Right && event.action === MouseAction.Press) {
        this.onRightClick(this.item.path, false, event.windowX, event.windowY);
      }
    })
    .onClick(() => {
      this.onOpen(this.item.path);
    })
  }
}
