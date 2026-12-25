import { UIContext } from '@kit.ArkUI';
import { picker } from '@kit.CoreFileKit';
import { BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { HdsSnackBar, SnackBarIconOptions, SnackBarMessageOptions,
  SnackBarOperationOptions, SnackBarOperationType } from '@kit.UIDesignKit';
import { VaultInfo } from '@ohos/domain';
import { TrashMoveRecord, VaultPath } from '@ohos/vault';
import { Logger } from '@ohos/common';
import { noteTitleFromPath } from '../../viewmodel/EditorTextUtils';
import { VaultViewModel } from '../../viewmodel/VaultViewModel';

const LOG: Logger = new Logger('OnionNoteAction');

/** 长按手势修饰器：为首页笔记/文件夹条目统一绑定长按弹出操作菜单，避免卡片重复代码；支持动态路径解析以适配虚拟滚动复用；onTrigger 回传触发点窗口坐标（vp）供命令式菜单定位。 */
export class ItemLongPressModifier implements GestureModifier {
  private path: string;
  private isDir: boolean;
  private onTrigger: (path: string, isDir: boolean, x: number, y: number) => void;
  private onEnd: () => void;
  private onCancel: () => void;
  private resolvePath: (() => string) | undefined;

  constructor(path: string, isDir: boolean,
    onTrigger: (path: string, isDir: boolean, x: number, y: number) => void,
    onEnd: () => void,
    onCancel: () => void,
    resolvePath?: () => string) {
    this.path = path;
    this.isDir = isDir;
    this.onTrigger = onTrigger;
    this.onEnd = onEnd;
    this.onCancel = onCancel;
    this.resolvePath = resolvePath;
  }

  applyGesture(event: UIGestureEvent): void {
    event.clearGestures();
    event.addGesture(
      new LongPressGestureHandler({ repeat: false, duration: 320 })
        .onAction((ev: GestureEvent) => {
          const currentPath: string = this.resolvePath !== undefined ? this.resolvePath() : this.path;
          // GestureEvent 无窗口坐标字段，取 fingerList 首指 FingerInfo.globalX/globalY（vp，应用窗口原点）。
          const x: number = ev.fingerList.length > 0 ? ev.fingerList[0].globalX : 0;
          const y: number = ev.fingerList.length > 0 ? ev.fingerList[0].globalY : 0;
          this.onTrigger(currentPath, this.isDir, x, y);
        })
        .onActionEnd((_ev: GestureEvent) => {
          this.onEnd();
        })
        .onActionCancel(() => {
          this.onCancel();
        })
    );
  }
}

export { noteTitleFromPath } from '../../viewmodel/EditorTextUtils';

/** 系统 ContextMenu 锚点钳制坐标与展开方向（防止贴边触发框架 auto-adjust 丢弃 offset）。 */
export class ContextMenuPosition {
  x: number = 0;
  y: number = 0;
  placement: Placement = Placement.BottomLeft;
}

/** 计算系统 ContextMenu 钳制位置（首页与工作台侧栏条目菜单共用）。 */
export function computeContextMenuPosition(x: number, y: number, winLeft: number, winTop: number,
  winWidth: number, winHeight: number): ContextMenuPosition {
  const menuWidthVp = 152;
  const menuFitVp = 356; // 7 项菜单实测约 331vp，留余量
  const edgeMargin = 8;
  const winRight: number = winLeft + winWidth;
  const winBottom: number = winTop + winHeight;
  const maxX: number = Math.max(winLeft + edgeMargin, winRight - menuWidthVp - edgeMargin);
  const clampedX: number = Math.min(Math.max(x, winLeft + edgeMargin), maxX);
  let placement: Placement = Placement.BottomLeft;
  if (winBottom - y - edgeMargin >= menuFitVp) {
    placement = Placement.BottomLeft;
  } else if (y - winTop >= menuFitVp + edgeMargin) {
    placement = Placement.TopLeft;
  }
  const maxBottomY: number = Math.max(winTop + edgeMargin, winBottom - menuFitVp - edgeMargin);
  const clampedY: number = Math.min(Math.max(y, winTop + edgeMargin), maxBottomY);
  const pos: ContextMenuPosition = new ContextMenuPosition();
  pos.x = clampedX;
  pos.y = clampedY;
  pos.placement = placement;
  return pos;
}

/** 通过系统文件选择器导入 zip 仓库（首页 / 工作台 / 仓库管理共用）。 */
export async function importVaultAction(ui: UIContext, vm: VaultViewModel,
  onError: (msg: ResourceStr) => void): Promise<boolean> {
  const context = ui.getHostContext();
  if (context === undefined) {
    return false;
  }
  try {
    const documentPicker = new picker.DocumentViewPicker(context);
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    const uris: string[] = await documentPicker.select(options);
    if (uris.length === 0) {
      return false;
    }
    await vm.importVault(uris[0], 'imported');
    return true;
  } catch (error) {
    const err = error as BusinessError;
    LOG.error(`import vault failed, code=${err.code}, message=${err.message}`);
    onError($r('app.string.msg_import_failed'));
    return false;
  }
}

/** 通过系统保存选择器导出指定仓库为 zip（工作台 / 仓库管理共用）。 */
export async function exportVaultAction(ui: UIContext, vm: VaultViewModel, vault: VaultInfo,
  onError: (msg: ResourceStr) => void): Promise<void> {
  const context = ui.getHostContext();
  if (context === undefined) {
    return;
  }
  try {
    const documentPicker = new picker.DocumentViewPicker(context);
    const options = new picker.DocumentSaveOptions();
    options.newFileNames = [`${vault.name}.zip`];
    const uris: string[] = await documentPicker.save(options);
    if (uris.length === 0) {
      return;
    }
    await vm.exportVault(vault, uris[0]);
  } catch (error) {
    const err = error as BusinessError;
    LOG.error(`export vault failed, code=${err.code}, message=${err.message}`);
    onError($r('app.string.msg_export_failed'));
  }
}

/** 通过系统分享面板把笔记分享为 Markdown 文件（微信/华为分享等）；失败轻提示（首页与工作台共用）。 */
export function shareNoteAction(vm: VaultViewModel, path: string,
  onError: (msg: ResourceStr) => void): void {
  if (path.length === 0) {
    return;
  }
  vm.shareNote(path).catch((error: BusinessError): void => {
    LOG.error(`share note failed, code=${error.code}, message=${error.message}`);
    onError($r('app.string.msg_share_note_failed'));
  });
}

/** 另存笔记到用户选择的位置（文档保存选择器）；失败轻提示（首页与工作台共用）。 */
export function saveNoteAsAction(vm: VaultViewModel, path: string,
  onError: (msg: ResourceStr) => void): void {
  if (path.length === 0) {
    return;
  }
  vm.saveNoteAs(path).catch((error: BusinessError): void => {
    LOG.error(`save note as failed, code=${error.code}, message=${error.message}`);
    onError($r('app.string.msg_save_note_as_failed'));
  });
}

/**
 * 复制当前笔记全文到系统剪贴板（纯文本记录）。
 * 阅读态选区不跨块组件，跨段复制经由该入口整篇取回；内容按当前模式取草稿或已加载正文。
 */
export function copyNoteAction(vm: VaultViewModel,
  onDone: () => void, onError: (msg: ResourceStr) => void): void {
  const content: string = vm.editMode ? vm.draftBuffer : vm.noteContent;
  if (content.length === 0) {
    onError($r('app.string.msg_no_note_selected'));
    return;
  }
  try {
    const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, content);
    pasteboard.getSystemPasteboard().setData(data)
      .then((): void => {
        onDone();
      })
      .catch((error: BusinessError): void => {
        LOG.error(`copy note failed, code=${error.code}, message=${error.message}`);
        onError($r('app.string.msg_copy_note_failed'));
      });
  } catch (error) {
    const err = error as BusinessError;
    LOG.error(`build clipboard failed, code=${err.code}, message=${err.message}`);
    onError($r('app.string.msg_copy_note_failed'));
  }
}

/**
 * 删除成功后弹出带「撤销」按钮的 HDS SnackBar（默认 5s 自动消失）。
 * 点击撤销把记录集合内的文件从回收站按原路径恢复，成功后回调 onMutated 刷新界面。
 */
export function showTrashUndoSnackBar(ui: UIContext, vm: VaultViewModel, title: ResourceStr,
  moves: TrashMoveRecord[], onMutated: () => void, onError: (msg: ResourceStr) => void): void {
  const snackBar: HdsSnackBar = new HdsSnackBar(ui);
  const icon: SnackBarIconOptions = {
    icon: $r('sys.symbol.trash')
  };
  const message: SnackBarMessageOptions = {
    title: title
  };
  let operation: SnackBarOperationOptions = {
    operationType: SnackBarOperationType.CLOSE_BUTTON_ONLY
  };
  if (moves.length > 0) {
    operation = {
      operationType: SnackBarOperationType.TEXT_ONLY,
      content: $r('app.string.action_undo'),
      onContentClick: (): void => {
        vm.undoTrash(moves).then((ok: boolean): void => {
          if (ok) {
            onMutated();
            try {
              ui.getPromptAction().showToast({ message: $r('app.string.trash_restored') });
            } catch (_error) {
            }
          } else {
            onError($r('app.string.msg_restore_failed'));
          }
        });
      }
    };
  }
  snackBar.show(icon, message, operation);
}

/** 二次确认后将指定笔记移入回收站（首页与工作台共用），成功后弹带撤销的 SnackBar。 */
export function confirmTrashNoteAction(ui: UIContext, vm: VaultViewModel, path: string,
  onMutated: () => void, onError: (msg: ResourceStr) => void): void {
  if (path.length === 0) {
    onError($r('app.string.msg_no_note_selected'));
    return;
  }
  ui.showAlertDialog({
    title: $r('app.string.dialog_trash_title'),
    message: $r('app.string.dialog_trash_msg'),
    primaryButton: {
      value: $r('app.string.dialog_cancel'),
      action: (): void => {}
    },
    secondaryButton: {
      value: $r('app.string.action_trash'),
      fontColor: $r('app.color.design_danger'),
      action: (): void => {
        vm.trashNote(path).then((undo: TrashMoveRecord | null): void => {
          if (undo === null) {
            onError($r('app.string.msg_trash_failed'));
            return;
          }
          onMutated();
          showTrashUndoSnackBar(ui, vm, $r('app.string.msg_trash_done'), [undo], onMutated, onError);
        });
      }
    },
    alignment: DialogAlignment.Bottom
  });
}

/** 二次确认后将指定文件夹及其内所有笔记移入回收站并删除目录（首页与工作台共用），成功后弹带撤销的 SnackBar。 */
export function confirmTrashFolderAction(ui: UIContext, vm: VaultViewModel, dirPath: string,
  onMutated: () => void, onError: (msg: ResourceStr) => void): void {
  if (dirPath.length === 0) {
    return;
  }
  const slash: number = dirPath.lastIndexOf('/');
  const leaf: string = slash >= 0 ? dirPath.substring(slash + 1) : dirPath;
  const noteCount: number = vm.countNotesInFolder(dirPath);
  const message: ResourceStr = noteCount > 0
    ? $r('app.string.dialog_trash_folder_msg_with_notes', leaf, noteCount)
    : $r('app.string.dialog_trash_folder_msg_empty', leaf);
  ui.showAlertDialog({
    title: $r('app.string.dialog_trash_folder_title'),
    message: message,
    primaryButton: {
      value: $r('app.string.dialog_cancel'),
      action: (): void => {}
    },
    secondaryButton: {
      value: $r('app.string.action_delete_folder'),
      fontColor: $r('app.color.design_danger'),
      action: (): void => {
        vm.trashFolder(dirPath).then((undoMoves: TrashMoveRecord[] | null): void => {
          if (undoMoves === null) {
            onError($r('app.string.msg_trash_folder_failed'));
            return;
          }
          onMutated();
          showTrashUndoSnackBar(ui, vm, $r('app.string.msg_trash_folder_done'), undoMoves, onMutated, onError);
        });
      }
    },
    alignment: DialogAlignment.Bottom
  });
}

const NOTE_TINT_BG_PALETTE: Resource[] = [
  $r('app.color.design_tint_sage_bg'),
  $r('app.color.design_tint_ochre_bg'),
  $r('app.color.design_tint_rose_bg'),
  $r('app.color.design_tint_violet_bg'),
  $r('app.color.design_tint_sky_bg')
];

const NOTE_TINT_PILL_PALETTE: Resource[] = [
  $r('app.color.design_tint_sage_pill'),
  $r('app.color.design_tint_ochre_pill'),
  $r('app.color.design_tint_rose_pill'),
  $r('app.color.design_tint_violet_pill'),
  $r('app.color.design_tint_sky_pill')
];

const NOTE_TINT_FG_PALETTE: Resource[] = [
  $r('app.color.design_tint_sage_fg'),
  $r('app.color.design_tint_ochre_fg'),
  $r('app.color.design_tint_rose_fg'),
  $r('app.color.design_tint_violet_fg'),
  $r('app.color.design_tint_sky_fg')
];

/** 按路径哈希稳定选取 5 款素雅低饱和纸色索引。 */
export function noteTintIndex(path: string): number {
  let hash: number = 0;
  for (let i: number = 0; i < path.length; i++) {
    hash = (hash * 31 + path.charCodeAt(i)) & 0x7fffffff;
  }
  return hash % NOTE_TINT_BG_PALETTE.length;
}

/** 笔记/目录卡片底色令牌。 */
export function noteTintBg(path: string): Resource {
  return NOTE_TINT_BG_PALETTE[noteTintIndex(path)];
}

/** 笔记/目录徽章与描边柔彩色令牌。 */
export function noteTintPill(path: string): Resource {
  return NOTE_TINT_PILL_PALETTE[noteTintIndex(path)];
}

/** 笔记/目录前景色令牌。 */
export function noteTintFg(path: string): Resource {
  return NOTE_TINT_FG_PALETTE[noteTintIndex(path)];
}

/** 按路径哈希稳定选取 4 款莫兰迪便签封面色。 */
export function noteCoverColor(path: string): Resource {
  let hash: number = 0;
  for (let i: number = 0; i < path.length; i++) {
    hash = (hash * 31 + path.charCodeAt(i)) & 0x7fffffff;
  }
  const idx: number = hash % 4;
  if (idx === 0) {
    return $r('app.color.design_cover_rose');
  }
  if (idx === 1) {
    return $r('app.color.design_cover_sage');
  }
  if (idx === 2) {
    return $r('app.color.design_cover_ochre');
  }
  return $r('app.color.design_cover_violet');
}

/** 提取笔记所属目录名称（保留嵌套路径如 `日记 · 2026-11`）。 */
export function noteFolderBadge(path: string): ResourceStr {
  const lastSlash: number = path.lastIndexOf('/');
  return lastSlash > 0
    ? path.substring(0, lastSlash).replace(/\//g, ' · ')
    : $r('app.string.settings_new_note_root');
}

/** 笔记操作菜单共享图标（首页/文件树/正文顶栏三处菜单共用，防止同类动作图标漂移）。 */
export class NoteMenuIcons {
  public static readonly OPEN: Resource = $r('sys.symbol.doc_plaintext');
  public static readonly COPY_ALL: Resource = $r('sys.symbol.doc_filled_on_doc');
  public static readonly RENAME: Resource = $r('sys.symbol.doc_plaintext_and_pencil');
  public static readonly MOVE: Resource = $r('sys.symbol.folder');
  public static readonly SHARE_NOTE: Resource = $r('sys.symbol.share');
  public static readonly SHARE_IMAGE: Resource = $r('sys.symbol.doc_plaintext');
  public static readonly SAVE_AS: Resource = $r('sys.symbol.square_and_arrow_down');
  public static readonly SPLIT: Resource = $r('sys.symbol.rectangle_grid_1x2');
  public static readonly TRASH: Resource = $r('sys.symbol.trash');
}

/** 判断笔记路径是否属于日记文件（委托 VaultPath，支持自定义日记目录并兼容历史默认目录）。 */
export function isDailyNotePath(path: string, dailyFolder: string = VaultPath.DAILY_ROOT_DIR): boolean {
  return VaultPath.isDailyNotePath(path, dailyFolder);
}

/** 最近访问的相对时间文案。 */
export function formatNoteRelativeTime(openedAt: number): ResourceStr {
  if (openedAt <= 0) {
    return '';
  }
  const diffMs: number = Date.now() - openedAt;
  const minuteMs: number = 60 * 1000;
  const hourMs: number = 60 * minuteMs;
  const dayMs: number = 24 * hourMs;
  if (diffMs < minuteMs) {
    return $r('app.string.design_time_now');
  }
  if (diffMs < hourMs) {
    return $r('app.string.design_time_min', Math.floor(diffMs / minuteMs));
  }
  if (diffMs < dayMs) {
    return $r('app.string.design_time_hour', Math.floor(diffMs / hourMs));
  }
  if (diffMs < 2 * dayMs) {
    return $r('app.string.design_time_yesterday');
  }
  const date: Date = new Date(openedAt);
  const pad = (value: number): string => value < 10 ? `0${value}` : `${value}`;
  if (date.getFullYear() !== new Date().getFullYear()) {
    return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
  }
  return `${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
}
