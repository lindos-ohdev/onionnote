import { SymbolGlyphModifier } from '@kit.ArkUI';
import { picker } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { MdBlock, MdBlockType, MdPropType, OutlineEntry, VaultInfo } from '@ohos/domain';
import { VaultPath } from '@ohos/vault';
import { DesignMotion, FileTreeView, Logger } from '@ohos/common';
import { MdDocumentView, MdDocumentViewController, MdInlineFlattener } from '@ohos/markdown';
import { AppCommand } from '../../viewmodel/AppCommand';
import { SearchViewModel } from '../../viewmodel/SearchViewModel';
import { VaultViewModel } from '../../viewmodel/VaultViewModel';
import { ShareNoteAction } from '../../viewmodel/ShareNoteAction';
import { CalendarSheet } from './CalendarSheet';
import { CommandPalette } from './CommandPalette';
import { DesignDialogHandle, DesignDialogKind, DialogHostParams } from './DialogHost';
import { EditorPane } from './EditorPane';
import { HandwriteSheet } from './HandwriteSheet';
import { HistorySheet } from './HistorySheet';
import { NoteInfoPanel } from '../NoteInfoPanel';
import { QuickNoteSheet } from './QuickNoteSheet';
import { QuickSwitcher } from './QuickSwitcher';
import { RecentNotesPanel } from './RecentNotesPanel';
import { SearchOverlay } from './SearchOverlay';
import { TrashSheet } from './TrashSheet';
import { ImagePreviewOverlay } from './ImagePreviewOverlay';
import { confirmTrashFolderAction, confirmTrashNoteAction, noteTitleFromPath, saveNoteAsAction, shareNoteAction,
  ThreeDotsIcon } from './NoteActionHelper';

const LOG: Logger = new Logger('WorkspaceView');

/**
 * 工作台返回键信号。
 * NavDestination 的 onBackPressed 无法下探到子组件，通过该 @ObservedV2 信号对象
 * 把返回事件传入 WorkspaceView，由其按内部状态链消费。
 */
@ObservedV2
export class WorkspaceBackSignal {
  @Trace count: number = 0;

  request(): void {
    this.count = this.count + 1;
  }
}

/**
 * Material 3 工作台全屏子视图（Navigation NavDestination，无 router 跳转）。
 *
 * 宽屏（Split 分栏右栏）：编辑器卡片为主（可选分屏副栏）+ 浮动信息面板 + FAB；
 * 窄屏：SideBarContainer 抽屉 + 编辑器 + 右滑信息面板 + 新建 FAB。
 * 常驻全屏容器显式声明 hitTestBehavior（v0.3.0 触摸拦截教训）。
 */
@ComponentV2
export struct WorkspaceView {
  @Param vm: VaultViewModel = new VaultViewModel();
  @Param searchVm: SearchViewModel = new SearchViewModel();
  @Param keyboardHeight: number = 0;    // 键盘高度（vp，NONE 避让下让位）
  @Param isWide: boolean = false;       // 宽屏形态
  @Param topInset: number = 0;          // 状态栏避让高度（vp）
  @Param bottomInset: number = 0;       // 导航条避让高度（vp）
  @Param decorAvoidWidthVp: number = 0; // PC 三键区避让宽度（vp，0=无装饰窗口）
  @Param backSignal: WorkspaceBackSignal = new WorkspaceBackSignal();
  @Event onRequestExit: () => void = (): void => {};
  @Event onEditorKeyboardMode: (active: boolean) => void = (active: boolean): void => {};
  @Event onOpenTag: (tag: string) => void = (tag: string): void => {};
  @Event onNoteMutated: () => void = (): void => {};
  /** 无仓库引导：打开 WebDAV 同步设置。 */
  @Event onRequestSync: () => void = (): void => {};
  /** 外部 Markdown 只读预览：导入当前仓库（editAfter 表示导入后进入编辑态）。 */
  @Event onRequestImportExternal: (editAfter: boolean) => void = (_editAfter: boolean): void => {};
  /** 外部 Markdown 只读预览：关闭预览并恢复会话。 */
  @Event onRequestCloseExternal: () => void = (): void => {};
  /** 2in1 沉浸态：顶栏空白处拖动自由窗口（上抛 @Entry 调用 mainWindow.startMoving）。 */
  @Event onStartWindowMove: () => void = (): void => {};
  /** 打开全局模板中心浮层（'create' 从模板新建 | 'insert' 光标处插入）。 */
  @Event onRequestTemplateSheet: (mode: string) => void = (_mode: string): void => {};

  /** 窄屏文件侧栏（抽屉）。 */
  @Local showSideBar: boolean = false;
  /** 浮动信息面板（默认收起，仅手动开启）。 */
  @Local showInfo: boolean = false;
  /** 编辑区键盘交互态镜像（EditorPane 上抛）。 */
  @Local editorKeyboardMode: boolean = false;
  /** 内容区实际宽高（边缘手势保留区 / 三栏并排阈值判定）。 */
  @Local contentWidth: number = 0;
  @Local contentHeight: number = 0;
  /** 系统自定义弹窗句柄（重命名 / 新建目录 / 移动）。 */
  private dialogHandle: DesignDialogHandle = new DesignDialogHandle();
  /** 回收站浮层。 */
  @Local showTrashSheet: boolean = false;
  /** 历史版本浮层。 */
  @Local showHistorySheet: boolean = false;
  /** 日历浮层。 */
  @Local showCalendarSheet: boolean = false;
  /** 手写速记浮层。 */
  @Local showHandwriteSheet: boolean = false;
  /** 快速闪念浮层。 */
  @Local showQuickNoteSheet: boolean = false;
  /** 命令面板浮层。 */
  @Local showCommandPalette: boolean = false;
  /** 快速切换器浮层。 */
  @Local showQuickSwitcher: boolean = false;
  /** 最近访问浮层。 */
  @Local showRecentPanel: boolean = false;
  /** 全文搜索浮层。 */
  @Local showSearchOverlay: boolean = false;
  /** 快速切换器当前处于分屏选择模式（选中笔记后进第二栏）。 */
  @Local splitPickMode: boolean = false;
  /** 图片全屏预览 URI（非空时展示预览浮层）。 */
  @Local previewImageUri: string = '';
  /** 文件树条目菜单（系统 ContextMenu）目标路径与目录标志。 */
  @Local treeMenuPath: string = '';
  @Local treeMenuIsDir: boolean = false;
  /** 文件树条目菜单显示态与触发点窗口坐标（vp）。 */
  @Local treeMenuVisible: boolean = false;
  @Local treeMenuX: number = 0;
  @Local treeMenuY: number = 0;
  /** 零尺寸锚点窗口位置（onAreaChange 跟踪，offset=触发点-锚点）。 */
  private treeMenuAnchorX: number = 0;
  private treeMenuAnchorY: number = 0;
  private treeMenuPlace: Placement = Placement.BottomLeft; // 菜单展开方向：下方不足时切 TopLeft 向上展开
  @Local rootWidthVp: number = 400;   // 根容器尺寸（vp，菜单钳制基准）
  @Local rootHeightVp: number = 800;

  private docController: MdDocumentViewController = new MdDocumentViewController();
  private secondaryDocController: MdDocumentViewController = new MdDocumentViewController();
  /** 命令面板命令集。 */
  private commands: AppCommand[] = [];

  aboutToAppear(): void {
    this.vm.onScrollToHeading = (heading: string): void => {
      this.scrollToHeading(heading);
    };
    this.vm.onNoteCreated = (path: string): void => {
      this.toast($r('app.string.msg_wiki_created'));
    };
    this.vm.onPreviewAttachment = (uri: string): void => {
      this.animAssign((): void => {
        this.previewImageUri = uri;
      });
    };
    this.commands = this.buildCommands();
  }

  aboutToDisappear(): void {
    this.dialogHandle.close();
    this.vm.onScrollToHeading = (heading: string): void => {};
    this.vm.onNoteCreated = (path: string): void => {};
    this.vm.onPreviewAttachment = (_uri: string): void => {};
  }

  /** @Entry onBackPress 经信号对象触发的返回链。 */
  @Monitor('backSignal.count')
  onBackSignalChanged(): void {
    this.handleBack();
  }

  /** 回收站半模态内容。 */
  @Builder
  trashSheetBuilder() {
    TrashSheet({
      vm: this.vm,
      onClose: (): void => {
        this.showTrashSheet = false;
      },
      onNoteMutated: (): void => {
        this.onNoteMutated();
      }
    })
  }

  /** 历史版本半模态内容。 */
  @Builder
  historySheetBuilder() {
    HistorySheet({
      vm: this.vm,
      onClose: (): void => {
        this.showHistorySheet = false;
      },
      onNoteMutated: (): void => {
        this.onNoteMutated();
      }
    })
  }

  /** 月历半模态内容。 */
  @Builder
  calendarSheetBuilder() {
    CalendarSheet({
      vm: this.vm,
      onClose: (): void => {
        this.showCalendarSheet = false;
      },
      onNoteMutated: (): void => {
        this.onNoteMutated();
      }
    })
  }

  /** 手写速记半模态内容。 */
  @Builder
  handwriteSheetBuilder() {
    HandwriteSheet({
      onSave: (data: ArrayBuffer): void => {
        this.saveHandwrite(data);
      },
      onClose: (): void => {
        this.showHandwriteSheet = false;
      }
    })
  }

  /** 快速闪念半模态内容。 */
  @Builder
  quickNoteSheetBuilder() {
    QuickNoteSheet({
      vm: this.vm,
      onClose: (): void => {
        this.showQuickNoteSheet = false;
      },
      onNoteMutated: (): void => {
        this.onNoteMutated();
      }
    })
  }

  /** 命令面板半模态内容。 */
  @Builder
  commandPaletteBuilder() {
    CommandPalette({
      commands: this.commands,
      onRun: (command: AppCommand): void => {
        this.showCommandPalette = false;
        command.action();
      },
      onClose: (): void => {
        this.showCommandPalette = false;
      }
    })
  }

  /** 快速切换半模态内容。 */
  @Builder
  quickSwitcherBuilder() {
    QuickSwitcher({
      searchVm: this.searchVm,
      onOpenNote: (path: string): void => {
        this.openNoteFromQuickSwitcher(path);
      },
      onClose: (): void => {
        this.showQuickSwitcher = false;
        this.splitPickMode = false;
      }
    })
  }

  /** 最近访问半模态内容。 */
  @Builder
  recentPanelBuilder() {
    RecentNotesPanel({
      vm: this.vm,
      onOpenNote: (path: string): void => {
        this.showRecentPanel = false;
        this.openNoteFrom(path);
      },
      onClose: (): void => {
        this.showRecentPanel = false;
      }
    })
  }

  /** 全文搜索半模态内容。 */
  @Builder
  searchOverlayBuilder() {
    SearchOverlay({
      vm: this.vm,
      searchVm: this.searchVm,
      onOpenNote: (path: string): void => {
        this.showSearchOverlay = false;
        this.openNoteFrom(path);
      },
      onClose: (): void => {
        this.showSearchOverlay = false;
      }
    })
  }

  build() {
    Stack() {
      // 全局键鼠快捷键（宽屏 Split 与窄屏均挂载，避免 Split 隐去 notesHeader 后 Ctrl+N/O/P 失效）
      Row() {
        Blank().width(0).height(0)
          .keyboardShortcut('p', [ModifierKey.CTRL])
          .onClick(() => {
            if (this.vm.vaults.length > 0) {
              this.animAssign((): void => {
                this.showCommandPalette = true;
              });
            }
          })
        Blank().width(0).height(0)
          .keyboardShortcut('o', [ModifierKey.CTRL])
          .onClick(() => {
            if (this.vm.vaults.length > 0) {
              this.openQuickSwitcher();
            }
          })
        Blank().width(0).height(0)
          .keyboardShortcut('n', [ModifierKey.CTRL])
          .onClick(() => {
            if (this.vm.vaults.length > 0) {
              this.vm.createNote().then((): void => {
                this.onNoteMutated();
              }).catch((error: BusinessError): void => {
                LOG.error(`create note failed, code=${error.code}, message=${error.message}`);
              });
            }
          })
      }
      .width(0)
      .height(0)

      Column() {
        if (this.vm.vaults.length === 0 && this.vm.isExternalMode) {
          this.externalOnlyLayout()
        } else if (this.vm.vaults.length > 0 && this.isWide) {
          this.splitWorkspaceLayout()
        } else if (this.vm.vaults.length > 0) {
          this.narrowLayout()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.design_bg'))
      .padding({ top: this.topInset, bottom: this.bottomInset })
      .onAreaChange((_oldArea: Area, newArea: Area) => {
        this.contentWidth = Number(newArea.width);
        this.contentHeight = Number(newArea.height);
      })
      .hitTestBehavior(HitTestMode.Default)

      // ===== 弹层（对话框由 openCustomDialog 托管；其余半模态由 bindSheet 托管）=====

      // 回收站半模态（系统 bindSheet；返回键与下拉关闭由半模态自身消费）
      Column()
        .width(0)
        .height(0)
        .bindSheet(this.showTrashSheet!!, this.trashSheetBuilder(), {
          preferType: SheetType.BOTTOM,
          detents: [SheetSize.FIT_CONTENT, SheetSize.LARGE],
          backgroundColor: $r('app.color.design_surface_solid'),
          maskColor: $r('app.color.design_dim'),
          blurStyle: BlurStyle.Thin,
          showClose: false,
          width: this.isWide ? 460 : '100%'
        })

      // 历史版本半模态
      Column()
        .width(0)
        .height(0)
        .bindSheet(this.showHistorySheet!!, this.historySheetBuilder(), {
          preferType: SheetType.BOTTOM,
          detents: [SheetSize.FIT_CONTENT, SheetSize.LARGE],
          backgroundColor: $r('app.color.design_surface_solid'),
          maskColor: $r('app.color.design_dim'),
          blurStyle: BlurStyle.Thin,
          showClose: false,
          width: this.isWide ? 460 : '100%'
        })

      // 日历半模态
      Column()
        .width(0)
        .height(0)
        .bindSheet(this.showCalendarSheet!!, this.calendarSheetBuilder(), {
          preferType: SheetType.BOTTOM,
          detents: [SheetSize.FIT_CONTENT, SheetSize.LARGE],
          backgroundColor: $r('app.color.design_surface_solid'),
          maskColor: $r('app.color.design_dim'),
          blurStyle: BlurStyle.Thin,
          showClose: false,
          width: this.isWide ? 460 : '100%'
        })

      // 手写速记半模态（拦截 SLIDE_DOWN，避免画布向下笔迹误关面板）
      Column()
        .width(0)
        .height(0)
        .bindSheet(this.showHandwriteSheet!!, this.handwriteSheetBuilder(), {
          preferType: SheetType.BOTTOM,
          detents: [520, SheetSize.LARGE],
          backgroundColor: $r('app.color.design_surface_solid'),
          maskColor: $r('app.color.design_dim'),
          blurStyle: BlurStyle.Thin,
          showClose: false,
          width: this.isWide ? 540 : '100%',
          onWillDismiss: (action: DismissSheetAction): void => {
            if (action.reason !== DismissReason.SLIDE_DOWN) {
              action.dismiss();
            }
          }
        })

      // 快速闪念半模态
      Column()
        .width(0)
        .height(0)
        .bindSheet(this.showQuickNoteSheet!!, this.quickNoteSheetBuilder(), {
          preferType: SheetType.BOTTOM,
          detents: [SheetSize.FIT_CONTENT],
          backgroundColor: $r('app.color.design_surface_solid'),
          maskColor: $r('app.color.design_dim'),
          blurStyle: BlurStyle.Thin,
          showClose: false,
          width: this.isWide ? 460 : '100%'
        })

      // 命令面板半模态
      Column()
        .width(0)
        .height(0)
        .bindSheet(this.showCommandPalette!!, this.commandPaletteBuilder(), {
          preferType: SheetType.CENTER,
          detents: [SheetSize.MEDIUM, SheetSize.LARGE],
          backgroundColor: $r('app.color.design_surface_solid'),
          maskColor: $r('app.color.design_dim'),
          blurStyle: BlurStyle.Thin,
          showClose: false,
          width: this.isWide ? 520 : '100%'
        })

      // 快速切换半模态
      Column()
        .width(0)
        .height(0)
        .bindSheet(this.showQuickSwitcher!!, this.quickSwitcherBuilder(), {
          preferType: SheetType.CENTER,
          detents: [SheetSize.MEDIUM, SheetSize.LARGE],
          backgroundColor: $r('app.color.design_surface_solid'),
          maskColor: $r('app.color.design_dim'),
          blurStyle: BlurStyle.Thin,
          showClose: false,
          width: this.isWide ? 520 : '100%',
          onDisappear: (): void => {
            this.splitPickMode = false;
          }
        })

      // 最近访问半模态
      Column()
        .width(0)
        .height(0)
        .bindSheet(this.showRecentPanel!!, this.recentPanelBuilder(), {
          preferType: SheetType.BOTTOM,
          detents: [SheetSize.MEDIUM, SheetSize.LARGE],
          backgroundColor: $r('app.color.design_surface_solid'),
          maskColor: $r('app.color.design_dim'),
          blurStyle: BlurStyle.Thin,
          showClose: false,
          width: this.isWide ? 500 : '100%'
        })

      // 全文搜索半模态
      Column()
        .width(0)
        .height(0)
        .bindSheet(this.showSearchOverlay!!, this.searchOverlayBuilder(), {
          preferType: SheetType.BOTTOM,
          detents: [SheetSize.LARGE, SheetSize.MEDIUM],
          backgroundColor: $r('app.color.design_surface_solid'),
          maskColor: $r('app.color.design_dim'),
          blurStyle: BlurStyle.Thin,
          showClose: false,
          width: this.isWide ? 560 : '100%'
        })

      // 文件树条目菜单（系统 ContextMenu 命令式弹出：⋯ 按钮 / 右键触发）。
      // 零尺寸锚点钉在根容器左上角：锚点下方有空间，菜单不会触发"位置自动调整"，
      // 否则按 ContextMenuOptions.offset 注释，一旦自动调整发生 offset 即失效（faqs-arkui-1509）。
      // offset 相对锚点 = 触发点窗口坐标 - 锚点位置；下方空间不足时在 openTreeItemMenu 切 TopLeft。
      Column()
        .width(0)
        .height(0)
        .position({ x: 0, y: 0 })
        .onAreaChange((_oldArea: Area, newArea: Area): void => {
          this.treeMenuAnchorX = Number(newArea.globalPosition.x);
          this.treeMenuAnchorY = Number(newArea.globalPosition.y);
        })
        .bindContextMenu(this.treeMenuVisible!!, this.treeItemMenuBuilder(), {
          placement: this.treeMenuPlace,
          offset: {
            x: this.treeMenuX - this.treeMenuAnchorX,
            y: this.treeMenuY - this.treeMenuAnchorY
          }
        })

      if (this.previewImageUri.length > 0) {
        ImagePreviewOverlay({
          uri: this.previewImageUri,
          onClose: (): void => {
            this.animAssign((): void => {
              this.previewImageUri = '';
            });
          }
        })
      }
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_oldArea: Area, newArea: Area): void => {
      const w: number = Number(newArea.width);
      const h: number = Number(newArea.height);
      if (w > 0) {
        this.rootWidthVp = w;
      }
      if (h > 0) {
        this.rootHeightVp = h;
      }
    })
  }

  // ==================== 宽屏分栏布局（Navigation Split 右栏目的地） ====================

  /** 宽屏 Split 布局：右栏与左栏首页无缝贴合对齐（0.5vp 竖向分隔线 + 同步 56vp 顶栏高度），触控平板/折叠屏保留右下角编辑 FAB，2in1 由顶栏编辑胶囊承载。 */
  @Builder
  splitWorkspaceLayout() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Row() {
        Stack({ alignContent: Alignment.BottomEnd }) {
          Column() {
            this.workspaceEditorPane(true, this.vm.secondaryPath.length > 0 ? 0 : this.decorAvoidWidthVp)
          }
          .width('100%')
          .height('100%')
          .backgroundColor($r('app.color.design_surface_solid'))
          .borderRadius(0)
          .border({
            width: { left: 0.5 },
            color: $r('app.color.design_stroke')
          })
          .margin(0)
          .clip(true)

          // 主编辑 FAB 仅在触控平板/折叠屏显示；2in1 桌面端已收进顶栏「编辑」主胶囊按钮。
          if (!this.vm.editMode && this.vm.selectedPath.length > 0 && !this.vm.isExternalMode &&
            this.decorAvoidWidthVp === 0) {
            this.editFab(24)
          }
        }
        .layoutWeight(1)
        .height('100%')

        if (this.vm.secondaryPath.length > 0) {
          Column() {
            this.secondaryArea()
          }
          .layoutWeight(1)
          .height('100%')
          .backgroundColor($r('app.color.design_surface_solid'))
          .borderRadius(0)
          .border({
            width: { left: 0.5 },
            color: $r('app.color.design_stroke')
          })
          .margin(0)
          .clip(true)
        }
      }
      .width('100%')
      .height('100%')

      // 浮动信息面板（宽屏唯一信息面板形态；2in1 沉浸态遮罩全宽覆盖，仅面板头部避让顶栏三键）
      if (this.showInfo) {
        this.floatingInfoOverlay()
      }
    }
    .width('100%')
    .height('100%')
    .transition(DesignMotion.contentSlideTransition())
  }

  // ==================== 窄屏布局 ====================

  @Builder
  narrowLayout() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      SideBarContainer(SideBarContainerType.Overlay) {
        Column() {
          this.notesHeader()
          if (this.vm.bookmarks.length > 0) {
            this.bookmarkSection()
          }
          FileTreeView({
            items: this.vm.treeItems,
            selectedPath: this.vm.selectedPath,
            selectedBgColor: $r('app.color.design_accent_weak'),
            selectedTextColor: $r('app.color.design_text_primary'),
            textColor: $r('app.color.design_text_primary'),
            secondaryTextColor: $r('app.color.design_text_secondary'),
            onSelect: (path: string, isDir: boolean): void => {
              this.openNoteFrom(path);
            },
            onToggle: (path: string): void => {
              this.vm.toggleDir(path);
            },
            onMoveNote: (path: string, destDir: string): void => {
              this.moveNoteTo(path, destDir);
            },
            onItemAction: (path: string, isDir: boolean, x: number, y: number): void => {
              this.openTreeItemMenu(path, isDir, x, y);
            },
            onItemRightClick: (path: string, isDir: boolean, x: number, y: number): void => {
              this.openTreeItemMenu(path, isDir, x, y);
            }
          })
        }
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.design_bg'))

        Column() {
          this.workspaceEditorPane(false, this.decorAvoidWidthVp)
        }
        .width('100%')
        .height('100%')
        // NONE 避让下页面未被压缩：键盘弹出时编辑区与工具栏整体让出键盘高度。
        .padding({
          bottom: this.editorKeyboardMode && this.keyboardHeight > 0 ? this.keyboardHeight : 0
        })
      }
      .showSideBar(this.showSideBar)
      .sideBarWidth(300)
      .minSideBarWidth(220)
      .maxSideBarWidth(360)
      .autoHide(true)
      .showControlButton(false)
      .divider(this.showSideBar ? { strokeWidth: 1, color: $r('app.color.design_stroke') } :
        { strokeWidth: 0 })
      .onChange((visible: boolean) => {
        this.showSideBar = visible;
      })
      .width('100%')
      .height('100%')

      if (!this.vm.editMode && this.vm.selectedPath.length > 0 && !this.vm.isExternalMode) {
        this.editFab(this.editorKeyboardMode && this.keyboardHeight > 0 ?
          this.keyboardHeight + 20 : 20)
      }

      // 窄屏信息面板：右缘滑入覆盖层（与非三栏宽屏共享同一浮层部件）
      if (this.showInfo) {
        this.floatingInfoOverlay()
      }
    }
    .width('100%')
    .height('100%')
    .transition(DesignMotion.contentSlideTransition())
  }

  /** 无任何仓库时打开外部 Markdown 的全屏只读预览布局（支持右侧信息面板）。 */
  @Builder
  externalOnlyLayout() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column() {
        this.workspaceEditorPane(false, this.decorAvoidWidthVp)
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.design_surface_solid'))

      if (this.showInfo) {
        this.floatingInfoOverlay()
      }
    }
    .width('100%')
    .height('100%')
    .transition(DesignMotion.contentSlideTransition())
  }

  /** 共享编辑器面板实例（宽屏分栏 / 窄屏抽屉 / 无仓库外部预览统一复用）。 */
  @Builder
  workspaceEditorPane(wideMode: boolean, headerDecorAvoidVp: number = 0) {
    EditorPane({
      vm: this.vm,
      isWide: wideMode,
      keyboardHeight: this.keyboardHeight,
      contentWidth: this.contentWidth,
      headerDecorAvoidVp: headerDecorAvoidVp,
      splitActive: this.vm.secondaryPath.length > 0,
      docController: this.docController,
      onStartWindowMove: (): void => {
        this.onStartWindowMove();
      },
      onEditorKeyboardMode: (active: boolean): void => {
        this.editorKeyboardMode = active;
        this.onEditorKeyboardMode(active);
      },
      onRequestExit: (): void => {
        if (this.vm.isExternalMode) {
          this.onRequestCloseExternal();
        } else {
          this.onRequestExit();
        }
      },
      onToggleSidebar: (): void => {
        if (!wideMode && this.vm.vaults.length > 0) {
          this.animAssign((): void => {
            this.showSideBar = !this.showSideBar;
          });
        }
      },
      onToggleInfoPanel: (): void => {
        this.animAssign((): void => {
          this.showInfo = !this.showInfo;
        });
      },
      onToggleSplit: (): void => {
        if (this.vm.secondaryPath.length > 0) {
          this.vm.closeSecondary();
        } else {
          this.openSplitPicker();
        }
      },
      onRequestRename: (): void => {
        this.openRenameDialog();
      },
      onRequestMove: (): void => {
        this.openMoveDialog();
      },
      onRequestTrash: (): void => {
        this.confirmTrashNote();
      },
      onRequestHistory: (): void => {
        this.showHistorySheet = true;
      },
      onRequestSplit: (): void => {
        this.openSplitPicker();
      },
      onRequestShare: (): void => {
        shareNoteAction(this.vm, this.vm.selectedPath, (msg: ResourceStr): void => {
          this.toast(msg);
        });
      },
      onRequestSaveAs: (): void => {
        saveNoteAsAction(this.vm, this.vm.selectedPath, (msg: ResourceStr): void => {
          this.toast(msg);
        });
      },
      onRequestInsertTemplate: (): void => {
        this.openTemplateInsertSheet();
      },
      onRequestSaveAsTemplate: (): void => {
        this.saveCurrentNoteAsTemplate();
      },
      onDismissOverlays: (): void => {
        this.dismissOverlays();
      },
      onContentSwipe: (offsetX: number): void => {
        this.handleContentSwipe(offsetX);
      },
      onOpenTag: (tag: string): void => {
        this.onOpenTag(tag);
      },
      onNoteMutated: (): void => {
        this.onNoteMutated();
      },
      onPreviewImage: (uri: string): void => {
        this.animAssign((): void => {
          this.previewImageUri = uri;
        });
      },
      onRequestImportExternal: (editAfter: boolean): void => {
        this.onRequestImportExternal(editAfter);
      },
      onRequestCloseExternal: (): void => {
        this.onRequestCloseExternal();
      }
    })
  }

  // ==================== 公共部件 ====================

  /** 手机与非三栏设备的右缘浮动信息抽屉（点击遮罩或右上角关闭按钮收起）。 */
  @Builder
  floatingInfoOverlay() {
    Stack({ alignContent: Alignment.End }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.design_dim'))
        .onClick(() => {
          this.animAssign((): void => {
            this.showInfo = false;
          });
        })

      Column() {
        Row() {
          Text(this.vm.noteTitle)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.design_text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          Stack() {
            SymbolGlyph($r('sys.symbol.xmark'))
              .fontSize(16)
              .fontColor([$r('app.color.design_text_secondary')])
              .width(18)
              .height(18)
          }
          .width(36)
          .height(36)
          .borderRadius(18)
          .backgroundColor($r('app.color.design_elevated'))
          .alignContent(Alignment.Center)
          .hoverEffect(HoverEffect.Highlight)
          .accessibilityText($r('app.string.action_cancel'))
          .onClick(() => {
            this.animAssign((): void => {
              this.showInfo = false;
            });
          })
        }
        .width('100%')
        .height(52)
        .padding({ left: 16, right: 12 })
        .alignItems(VerticalAlign.Center)
        .border({ width: { bottom: 1 }, color: $r('app.color.design_divider') })

        Column() {
          this.infoPanelContent()
        }
        .layoutWeight(1)
      }
      .width(this.isWide ? 360 : '88%')
      .height('100%')
      // 2in1 沉浸态：抽屉顶缘避开 48vp 窗口三键条带，关闭按钮不与三键冲突且保留全宽头部
      .padding({ top: this.decorAvoidWidthVp > 0 ? 48 : 0 })
      .backgroundColor($r('app.color.design_surface_solid'))
      .border({ width: { left: 1 }, color: $r('app.color.design_stroke') })
      .shadow({ radius: 20, color: $r('app.color.design_shadow'), offsetX: -4 })
      .onClick(() => {
      })
      .transition(DesignMotion.rightDrawerTransition())
    }
    .width('100%')
    .height('100%')
    .transition(DesignMotion.sheetBackdropTransition())
  }

  /** 文件树头部：返回首页 + 仓库名 + 更多菜单（仅窄屏侧栏抽屉挂载）。 */
  @Builder
  notesHeader() {
    Row() {
      SymbolGlyph($r('sys.symbol.chevron_left'))
        .fontSize(22)
        .fontColor([$r('app.color.design_text_primary')])
        .width(40)
        .height(40)
        .margin({ left: -4 })
        .accessibilityText($r('app.string.action_back'))
        .onClick(() => {
          this.onRequestExit();
        })
      Text(this.vm.currentVault.name.length > 0 ? this.vm.currentVault.name : $r('app.string.app_title'))
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.design_text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Stack() {
        ThreeDotsIcon(3.5, 3, $r('app.color.design_text_primary'), 0.85)
      }
      .width(40)
      .height(40)
      .borderRadius(20)
      .alignContent(Alignment.Center)
      .accessibilityText($r('app.string.design_tab_more'))
      .bindMenu(this.moreMenuBuilder)
    }
    .width('100%')
    .height(56)
    .padding({ left: 12, right: 4 })
    .alignItems(VerticalAlign.Center)
  }

  /** 侧栏置顶书签列表。 */
  @Builder
  bookmarkSection() {
    Column({ space: 2 }) {
      Row({ space: 6 }) {
        SymbolGlyph($r('sys.symbol.star_fill'))
          .fontSize(13)
          .fontColor([$r('app.color.design_accent')])
          .width(14)
          .height(14)
        Text($r('app.string.bookmark_section'))
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.design_text_secondary'))
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: 4, bottom: 2 })

      ForEach(this.vm.bookmarks, (path: string) => {
        Row({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.doc_text'))
            .fontSize(14)
            .fontColor([path === this.vm.selectedPath ?
              $r('app.color.design_accent') : $r('app.color.design_text_secondary')])
            .width(16)
            .height(16)
          Text(noteTitleFromPath(path))
            .fontSize(13)
            .fontColor(path === this.vm.selectedPath ?
              $r('app.color.design_text_primary') : $r('app.color.design_text_secondary'))
            .fontWeight(path === this.vm.selectedPath ? FontWeight.Medium : FontWeight.Normal)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          SymbolGlyph($r('sys.symbol.star_fill'))
            .fontSize(14)
            .fontColor([$r('app.color.design_accent')])
            .width(24)
            .height(24)
            .onClick(() => {
              this.vm.toggleBookmark(path).then((): void => {
                this.toast($r('app.string.msg_bookmark_removed'));
              }).catch((error: BusinessError): void => {
                LOG.error(`toggle bookmark failed, code=${error.code}, message=${error.message}`);
              });
            })
        }
        .width('100%')
        .height(32)
        .padding({ left: 10, right: 6 })
        .borderRadius(8)
        .backgroundColor(path === this.vm.selectedPath ?
          $r('app.color.design_accent_weak') : Color.Transparent)
        .onClick(() => {
          this.openNoteFrom(path);
        })
      }, (path: string) => path)
    }
    .width('100%')
    .padding({ left: 8, right: 8, bottom: 6 })
    .border({ width: { bottom: 1 }, color: $r('app.color.design_divider') })
  }

  /** 更多菜单：文件操作与弹层入口（对标旧工作台全量菜单）。 */
  @Builder
  moreMenuBuilder() {
    Menu() {
      MenuItem({ content: $r('app.string.menu_quick_switch') })
        .onClick(() => {
          this.openQuickSwitcher();
        })
      MenuItem({ content: $r('app.string.menu_command_palette') })
        .onClick(() => {
          this.animAssign((): void => {
            this.showCommandPalette = true;
          });
        })
      MenuItem({ content: $r('app.string.action_search') })
        .onClick(() => {
          this.openSearchOverlay();
        })
      MenuItem({ content: $r('app.string.action_new_note') })
        .onClick(() => {
          this.vm.createNote().then((): void => {
            this.onNoteMutated();
          }).catch((error: BusinessError): void => {
            LOG.error(`create note failed, code=${error.code}, message=${error.message}`);
          });
        })
      MenuItem({ content: $r('app.string.action_new_folder') })
        .onClick(() => {
          this.openDialog(DesignDialogKind.NEW_FOLDER);
        })
      MenuItem({ content: $r('app.string.action_rename') })
        .onClick(() => {
          this.openRenameDialog();
        })
      MenuItem({ content: $r('app.string.action_move') })
        .onClick(() => {
          this.openMoveDialog();
        })
      MenuItem({ content: $r('app.string.action_trash') })
        .onClick(() => {
          this.confirmTrashNote();
        })
      MenuItem({ content: $r('app.string.action_trash_list') })
        .onClick(() => {
          this.showTrashSheet = true;
        })
      MenuItem({ content: $r('app.string.action_calendar') })
        .onClick(() => {
          this.animAssign((): void => {
            this.showCalendarSheet = true;
          });
        })
      MenuItem({ content: $r('app.string.action_template') })
        .onClick(() => {
          this.showSideBar = false;
          this.onRequestTemplateSheet('create');
        })
      MenuItem({ content: $r('app.string.action_history') })
        .onClick(() => {
          this.showHistorySheet = true;
        })
      MenuItem({ content: $r('app.string.action_split') })
        .onClick(() => {
          this.openSplitPicker();
        })
      MenuItem({ content: $r('app.string.action_share') })
        .onClick(() => {
          this.animAssign((): void => {
            this.showQuickNoteSheet = true;
          });
        })
      MenuItem({ content: $r('app.string.action_handwrite') })
        .onClick(() => {
          this.animAssign((): void => {
            this.showHandwriteSheet = true;
          });
        })
      MenuItem({ content: $r('app.string.action_import_vault') })
        .onClick(() => {
          this.importVault();
        })
      MenuItem({ content: $r('app.string.action_export_vault') })
        .onClick(() => {
          this.exportVault(this.vm.currentVault);
        })
      MenuItem({ content: $r('app.string.recent_notes_title') })
        .onClick(() => {
          this.openRecentPanel();
        })
    }
  }

  /** 文件树条目操作菜单内容（系统 ContextMenu；目录与笔记分流，对齐原 TreeItemMenuSheet 能力）。 */
  @Builder
  treeItemMenuBuilder() {
    Menu() {
      if (this.treeMenuIsDir) {
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.square_and_pencil')),
          content: $r('app.string.tree_new_note_here')
        })
          .onClick(() => {
            this.vm.createNote(this.treeMenuPath).then((): void => {
              this.onNoteMutated();
            }).catch((error: BusinessError): void => {
              LOG.error(`create note in ${this.treeMenuPath} failed, code=${error.code}, message=${error.message}`);
            });
          })
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.folder')),
          content: $r('app.string.tree_new_subfolder')
        })
          .onClick(() => {
            this.vm.pendingFolderPrefix = `${this.treeMenuPath}/`;
            this.openDialog(DesignDialogKind.NEW_FOLDER);
          })
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.trash'))
            .fontColor([$r('app.color.design_danger')]),
          content: $r('app.string.action_delete_folder')
        })
          .contentFontColor($r('app.color.design_danger'))
          .onClick(() => {
            this.confirmTrashFolder(this.treeMenuPath);
          })
      } else {
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.doc_plaintext')),
          content: $r('app.string.vault_card_open')
        })
          .onClick(() => {
            this.openNoteFrom(this.treeMenuPath);
          })
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier(this.vm.isBookmarked(this.treeMenuPath) ?
            $r('sys.symbol.star_fill') : $r('sys.symbol.star')),
          content: this.vm.isBookmarked(this.treeMenuPath) ?
            $r('app.string.bookmark_remove') : $r('app.string.bookmark_add')
        })
          .onClick(() => {
            this.vm.toggleBookmark(this.treeMenuPath).then((added: boolean): void => {
              this.toast(added ? $r('app.string.msg_bookmark_added') : $r('app.string.msg_bookmark_removed'));
            }).catch((error: BusinessError): void => {
              LOG.error(`toggle bookmark failed, code=${error.code}, message=${error.message}`);
            });
          })
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.rectangle_grid_1x2')),
          content: $r('app.string.action_split')
        })
          .onClick(() => {
            this.showInfo = false;
            this.vm.openSecondary(this.treeMenuPath).catch((error: BusinessError): void => {
              LOG.error(`open secondary note failed, code=${error.code}, message=${error.message}`);
            });
          })
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.doc_plaintext_and_pencil')),
          content: $r('app.string.action_rename')
        })
          .onClick(() => { this.openRenameDialog(this.treeMenuPath); })
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.folder')),
          content: $r('app.string.action_move')
        })
          .onClick(() => { this.openMoveDialog(this.treeMenuPath); })
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.share')),
          content: $r('app.string.action_share_note')
        })
          .onClick(() => {
            shareNoteAction(this.vm, this.treeMenuPath, (msg: ResourceStr): void => { this.toast(msg); });
          })
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.doc_plaintext')),
          content: $r('app.string.action_share_image')
        })
          .onClick(() => { ShareNoteAction.runWithHost(this.vm, this.treeMenuPath); })
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.square_and_arrow_down')),
          content: $r('app.string.action_save_as')
        })
          .onClick(() => {
            saveNoteAsAction(this.vm, this.treeMenuPath, (msg: ResourceStr): void => { this.toast(msg); });
          })
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.trash'))
            .fontColor([$r('app.color.design_danger')]),
          content: $r('app.string.action_trash')
        })
          .contentFontColor($r('app.color.design_danger'))
          .onClick(() => {
            this.confirmTrashNote(this.treeMenuPath);
          })
      }
    }
  }

  /** 打开文件树条目操作菜单（⋯ 按钮 / 右键共用；坐标为触发点窗口 vp）。 */
  private openTreeItemMenu(path: string, isDir: boolean, x: number, y: number): void {
    if (path.length === 0) {
      return;
    }
    this.treeMenuPath = path;
    this.treeMenuIsDir = isDir;
    // 与 DesignIndex.openItemMenu 相同的钳制与方向选择：目标位置保持在屏内，
    // 防止菜单因空间不足被框架自动调整而丢弃 offset。锚点在根容器左上角，
    // 锚点窗口位置 + 根容器尺寸 ≈ 工作台可视窗口边界。
    const menuWidthVp = 152;
    const menuFitVp = 356; // 7 项菜单实测约 331vp，留余量
    const edgeMargin = 8;
    const winLeft: number = this.treeMenuAnchorX;
    const winTop: number = this.treeMenuAnchorY;
    const winRight: number = winLeft + this.rootWidthVp;
    const winBottom: number = winTop + this.rootHeightVp;
    const maxX: number = Math.max(winLeft + edgeMargin, winRight - menuWidthVp - edgeMargin);
    const clampedX: number = Math.min(Math.max(x, winLeft + edgeMargin), maxX);
    if (winBottom - y - edgeMargin >= menuFitVp) {
      this.treeMenuPlace = Placement.BottomLeft;
    } else if (y - winTop >= menuFitVp + edgeMargin) {
      this.treeMenuPlace = Placement.TopLeft;
    } else {
      this.treeMenuPlace = Placement.BottomLeft; // 极矮窗口兜底：配合下方 y 钳制
    }
    const maxBottomY: number = Math.max(winTop + edgeMargin, winBottom - menuFitVp - edgeMargin);
    const clampedY: number = Math.min(Math.max(y, winTop + edgeMargin), maxBottomY);
    this.treeMenuX = clampedX;
    this.treeMenuY = clampedY;
    this.treeMenuVisible = true;
  }

  /** 信息面板内容（宽屏固定栏 / 宽屏浮动栏 / 窄屏覆盖层共用）：
   *  大纲 / 反链 / 标签 / 属性 / 图谱五页签，数据统一取自 VaultViewModel，
   *  属性删除二次确认内置，打开笔记 / 标签 / 大纲定位在本地处理。 */
  @Builder
  infoPanelContent() {
    NoteInfoPanel({
      noteKey: this.vm.selectedPath,
      outlineEntries: this.vm.outline,
      backlinks: this.vm.backlinks,
      unlinked: this.vm.unlinked,
      tags: this.vm.noteTags,
      properties: this.vm.noteProperties,
      graph: this.vm.graph,
      currentTab: this.vm.infoTabIndex,
      onTabChange: (index: number): void => {
        this.vm.setInfoTab(index);
        if (index === 1) {
          this.vm.loadUnlinked();
        } else if (index === 4) {
          this.vm.loadGraph();
        }
      },
      onOpenNote: (path: string): void => {
        this.openNoteFrom(path);
      },
      onOpenTag: (tag: string): void => {
        this.onOpenTag(tag);
      },
      onOutlineClick: (entry: OutlineEntry): void => {
        this.scrollToOutlineEntry(entry);
      },
      onUpdateProperty: (key: string, value: string, listValue: string[]): void => {
        this.vm.updateProperty(key, value, listValue);
      },
      onAddProperty: (key: string, type: MdPropType): void => {
        this.vm.addProperty(key, type);
      },
      onRemoveProperty: (key: string): void => {
        this.confirmRemoveProperty(key);
      },
      onLinkMention: (path: string, title: string): void => {
        this.vm.linkMention(path, title);
      },
      onOpenGraphNode: (path: string): void => {
        this.openNoteFrom(path);
      }
    })
  }

  /** 删除属性前二次确认（属性删除立即落盘，不可撤销）。 */
  private confirmRemoveProperty(key: string): void {
    this.getUIContext().showAlertDialog({
      title: $r('app.string.props_delete'),
      message: key,
      primaryButton: {
        value: $r('app.string.dialog_cancel'),
        action: (): void => {
        }
      },
      secondaryButton: {
        value: $r('app.string.dialog_confirm'),
        fontColor: $r('app.color.design_danger'),
        action: (): void => {
          this.vm.removeProperty(key);
        }
      },
      alignment: DialogAlignment.Bottom
    });
  }

  /** 分屏第二栏：只读预览参考笔记（平板 / 折叠屏 / 2in1 宽态）。 */
  @Builder
  secondaryArea() {
    Column() {
      Row() {
        Stack({ alignContent: Alignment.Start }) {
          if (this.decorAvoidWidthVp > 0) {
            Row()
              .width('100%')
              .height('100%')
              .onTouch((event: TouchEvent) => {
                if (event.type === TouchType.Down) {
                  this.onStartWindowMove();
                }
              })
          }
          Text(VaultPath.basenameWithoutExt(this.vm.secondaryPath))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.design_text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: '100%' })
            .padding({ right: 6 })
        }
        .layoutWeight(1)
        .height('100%')
        .clip(true)

        Stack() {
          SymbolGlyph($r('sys.symbol.doc_text_on_doc_text'))
            .fontSize(15)
            .fontColor([$r('app.color.design_text_secondary')])
            .width(18)
            .height(18)
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .margin({ right: 6 })
        .flexShrink(0)
        .backgroundColor($r('app.color.design_elevated'))
        .alignContent(Alignment.Center)
        .hoverEffect(HoverEffect.Highlight)
        .accessibilityText($r('app.string.split_switch_note'))
        .onClick(() => {
          this.openSplitPicker();
        })

        Stack() {
          SymbolGlyph($r('sys.symbol.square_and_pencil'))
            .fontSize(15)
            .fontColor([$r('app.color.design_accent')])
            .width(18)
            .height(18)
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .margin({ right: 6 })
        .flexShrink(0)
        .backgroundColor($r('app.color.design_accent_weak'))
        .alignContent(Alignment.Center)
        .hoverEffect(HoverEffect.Highlight)
        .accessibilityText($r('app.string.split_swap_primary'))
        .onClick(() => {
          this.vm.swapPrimaryAndSecondary().catch((error: BusinessError): void => {
            LOG.error(`swap split failed, code=${error.code}, message=${error.message}`);
          });
        })

        Stack() {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(15)
            .fontColor([$r('app.color.design_text_secondary')])
            .width(18)
            .height(18)
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .flexShrink(0)
        .backgroundColor($r('app.color.design_elevated'))
        .alignContent(Alignment.Center)
        .hoverEffect(HoverEffect.Highlight)
        .accessibilityText($r('app.string.split_close'))
        .onClick(() => {
          this.vm.closeSecondary();
        })
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 12 + this.decorAvoidWidthVp })
      .alignItems(VerticalAlign.Center)
      .border({ width: { bottom: 0.5 }, color: $r('app.color.design_divider') })

      MdDocumentView({
        document: this.vm.secondaryDocument,
        docKey: this.vm.secondaryPath,
        fontSize: this.vm.fontSize,
        lineHeightScale: this.vm.lineHeightScale,
        paragraphSpacingScale: this.vm.paragraphSpacingScale,
        letterSpacing: this.vm.letterSpacing,
        proseFontFamily: this.vm.customFontFamily,
        controller: this.secondaryDocController,
        onOpenLink: (target: string, kind: string): void => {
          this.vm.openSecondaryLink(target, kind);
        },
        onToggleTask: (rawLine: string, lineNumber: number, checked: boolean): void => {
          this.vm.toggleSecondaryTask(rawLine, lineNumber, checked).then((): void => {
            this.onNoteMutated();
          });
        },
        onLoadEmbed: (target: string, onResult: (text: string) => void): void => {
          this.vm.loadEmbed(target).then((text: string): void => {
            onResult(text);
          });
        },
        onResolveAsset: (target: string, onResult: (uri: string) => void): void => {
          onResult(this.vm.resolveAsset(target));
        },
        onPreviewImage: (uri: string): void => {
          this.animAssign((): void => {
            this.previewImageUri = uri;
          });
        },
        onOpenAttachment: (target: string): void => {
          this.vm.openAttachmentByTarget(target);
        }
      })
      .layoutWeight(1)
      .padding({ left: 16, right: 16 })
    }
    .width('100%')
    .height('100%')
  }

  /** 编辑当前笔记悬浮按钮（遵循鸿蒙 56vp 圆形主操作 FAB 规范：悬浮于正文右下角，强调色高对比 + 悬停缩放）。 */
  @Builder
  editFab(bottomMargin: number) {
    Column() {
      SymbolGlyph($r('sys.symbol.square_and_pencil'))
        .fontSize(24)
        .fontColor([$r('app.color.design_on_accent')])
        .width(24)
        .height(24)
    }
    .width(56)
    .height(56)
    .borderRadius(28)
    .backgroundColor($r('app.color.design_accent'))
    .shadow({ radius: 20, color: $r('app.color.design_shadow'), offsetY: 8 })
    .justifyContent(FlexAlign.Center)
    .margin({ right: 24, bottom: bottomMargin })
    .hoverEffect(HoverEffect.Scale)
    .accessibilityText($r('app.string.action_edit'))
    .keyboardShortcut('e', [ModifierKey.CTRL])
    .transition(DesignMotion.sheetCardTransition(0.84))
    .onClick(() => {
      this.vm.startEdit();
    })
  }

  // ==================== 布局判定与交互 ====================

  /** 在过渡动画中修改状态。 */
  private animAssign(action: () => void): void {
    DesignMotion.animateSheet(this.getUIContext(), action);
  }

  /** 系统返回链：关闭弹层 → 退出编辑（自动保存）→ 收窄屏浮层 → 返回首页。 */
  private handleBack(): void {
    if (this.previewImageUri.length > 0) {
      this.animAssign((): void => {
        this.previewImageUri = '';
      });
      return;
    }
    if (this.treeMenuVisible) {
      this.treeMenuVisible = false;
      return;
    }
    if (this.dialogHandle.isOpen()) {
      this.dialogHandle.close();
      return;
    }
    // 回收站 / 历史 / 日历 / 闪念 / 手写 / 搜索 / 快切 / 最近 / 命令面板均已迁移系统 bindSheet 半模态：返回键由半模态自身消费。
    if (this.vm.editMode) {
      this.exitEditWithSave();
      return;
    }
    if (this.showInfo) {
      this.animAssign((): void => {
        this.showInfo = false;
      });
      return;
    }
    if (!this.isWide && this.showSideBar) {
      this.animAssign((): void => {
        this.showSideBar = false;
      });
      return;
    }
    if (this.vm.isExternalMode) {
      this.onRequestCloseExternal();
      return;
    }
    this.onRequestExit();
  }

  /**
   * 返回键退出编辑：有改动则自动保存。
   * 侧滑返回极易误触，直接丢弃草稿会丢失整段输入（对标 Obsidian 的自动保存）。
   */
  private exitEditWithSave(): void {
    this.onEditorKeyboardMode(false);
    if (this.vm.draftBuffer === this.vm.noteContent) {
      this.vm.cancelEdit();
      return;
    }
    this.vm.saveDraft().then((): void => {
      this.toast($r('app.string.msg_edit_autosaved'));
      this.onNoteMutated();
    }).catch((error: BusinessError): void => {
      LOG.error(`save draft failed, code=${error.code}, message=${error.message}`);
    });
  }

  /** 打开笔记并收起非三栏设备的浮动层（信息抽屉 / 窄屏文件侧栏）。 */
  private openNoteFrom(path: string): void {
    this.vm.openNote(path).catch((error: BusinessError): void => {
      LOG.error(`open note failed, code=${error.code}, message=${error.message}`);
    });
    this.animAssign((): void => {
      this.showInfo = false;
      if (!this.isWide) {
        this.showSideBar = false;
      }
    });
  }

  /** 正文区横向滑动：收起浮层或呼出文件侧栏 / 双链信息。 */
  private handleContentSwipe(offsetX: number): void {
    if (offsetX > 60) {
      if (this.showInfo) {
        this.animAssign((): void => {
          this.showInfo = false;
        });
        return;
      }
      if (this.isWide || this.showSideBar) {
        return;
      }
      this.animAssign((): void => {
        this.showSideBar = true;
      });
    } else if (offsetX < -60) {
      if (!this.isWide && this.showSideBar) {
        this.animAssign((): void => {
          this.showSideBar = false;
        });
        return;
      }
      this.openBacklinks();
    }
  }

  /** 收起浮层：信息抽屉与窄屏文件侧栏。 */
  private dismissOverlays(): void {
    if (this.showInfo) {
      this.animAssign((): void => {
        this.showInfo = false;
      });
    }
    if (!this.isWide && this.showSideBar) {
      this.animAssign((): void => {
        this.showSideBar = false;
      });
    }
  }

  /** 打开双链信息（浮动抽屉形态）。 */
  private openBacklinks(): void {
    this.vm.setInfoTab(1);
    this.animAssign((): void => {
      this.showInfo = true;
    });
  }

  /** 大纲点击定位：编辑模式下先保存草稿并切回预览，再滚动到目标标题块。 */
  private async scrollToOutlineEntry(entry: OutlineEntry): Promise<void> {
    if (this.vm.editMode) {
      await this.vm.saveDraft();
      this.onNoteMutated();
      setTimeout((): void => {
        this.docController.scrollToBlock(entry.ordinal);
      }, 360);
    } else {
      this.docController.scrollToBlock(entry.ordinal);
    }
  }

  /** 滚动到指定标题块：按标题文本匹配块序号。 */
  private scrollToHeading(heading: string): void {
    const target: string = heading.trim().toLowerCase();
    if (target.length === 0) {
      return;
    }
    const blocks: MdBlock[] = this.vm.document.blocks;
    for (let i = 0; i < blocks.length; i++) {
      const block: MdBlock = blocks[i];
      if (block.type !== MdBlockType.HEADING) {
        continue;
      }
      if (this.headingText(block).toLowerCase() === target) {
        setTimeout((): void => {
          this.docController.scrollToBlock(i);
        }, 360);
        return;
      }
    }
    LOG.info(`heading not found: ${heading}`);
  }

  /** 标题块的纯文本。 */
  private headingText(block: MdBlock): string {
    let text: string = '';
    const segments = MdInlineFlattener.flatten(block.inlines);
    for (const segment of segments) {
      text += segment.text;
    }
    return text.trim();
  }

  /** 打开指定场景对话框（系统 openCustomDialog）。 */
  private openDialog(kind: string, targetPath: string = ''): void {
    const params: DialogHostParams = new DialogHostParams();
    params.kind = kind;
    params.targetPath = targetPath;
    params.vm = this.vm;
    params.onNoteMutated = (): void => {
      this.onNoteMutated();
    };
    this.dialogHandle.open(this.getUIContext(), params);
  }

  /** 打开重命名对话框（无选中笔记时提示）。 */
  private openRenameDialog(targetPath: string = ''): void {
    const resolved: string = targetPath.length > 0 ? targetPath : this.vm.selectedPath;
    if (resolved.length === 0) {
      this.toast($r('app.string.msg_no_note_selected'));
      return;
    }
    this.openDialog(DesignDialogKind.RENAME, resolved);
  }

  /** 打开移动目标目录选择对话框（无选中笔记时提示）。 */
  private openMoveDialog(targetPath: string = ''): void {
    const resolved: string = targetPath.length > 0 ? targetPath : this.vm.selectedPath;
    if (resolved.length === 0) {
      this.toast($r('app.string.msg_no_note_selected'));
      return;
    }
    this.openDialog(DesignDialogKind.MOVE, resolved);
  }

  /** 文件树拖拽：把笔记移动到目标目录。 */
  private moveNoteTo(path: string, destDir: string): void {
    this.vm.moveNote(path, destDir).then((ok: boolean): void => {
      if (!ok) {
        this.toast($r('app.string.msg_move_failed'));
        return;
      }
      this.toast($r('app.string.msg_move_done'));
      this.onNoteMutated();
    }).catch((error: BusinessError): void => {
      LOG.error(`move note failed, code=${error.code}, message=${error.message}`);
    });
  }

  // ==================== 快切 / 搜索 / 最近 / 命令面板 ====================

  /** 打开快速切换器（笔记跳转）。 */
  private openQuickSwitcher(): void {
    this.searchVm.loadNotes(this.vm.currentVault.id);
    this.animAssign((): void => {
      this.showQuickSwitcher = true;
    });
  }

  /** 打开分屏选择：复用快速切换器选择第二栏笔记。 */
  private openSplitPicker(): void {
    this.splitPickMode = true;
    this.showInfo = false;
    this.searchVm.loadNotes(this.vm.currentVault.id);
    this.animAssign((): void => {
      this.showQuickSwitcher = true;
    });
  }

  /** 快速切换器选中笔记：分屏模式下进第二栏，否则直接打开。 */
  private openNoteFromQuickSwitcher(path: string): void {
    const splitPick: boolean = this.splitPickMode;
    this.animAssign((): void => {
      this.showQuickSwitcher = false;
      this.splitPickMode = false;
    });
    if (splitPick) {
      this.vm.openSecondary(path).catch((error: BusinessError): void => {
        LOG.error(`open secondary note failed, code=${error.code}, message=${error.message}`);
      });
      return;
    }
    this.openNoteFrom(path);
  }

  /** 打开全文搜索浮层并展示初始结果。 */
  private openSearchOverlay(): void {
    this.animAssign((): void => {
      this.showSearchOverlay = true;
    });
    this.searchVm.search(this.vm.currentVault.id, '').catch((error: BusinessError): void => {
      LOG.error(`search failed, code=${error.code}, message=${error.message}`);
    });
  }

  /** 打开最近访问浮层。 */
  private openRecentPanel(): void {
    this.vm.loadRecentNotes().catch((error: BusinessError): void => {
      LOG.error(`load recent notes failed, code=${error.code}, message=${error.message}`);
    });
    this.animAssign((): void => {
      this.showRecentPanel = true;
    });
  }

  /** 命令面板命令集（对标旧 buildCommands）。 */
  private buildCommands(): AppCommand[] {
    const commands: AppCommand[] = [];
    const search: AppCommand = new AppCommand();
    search.id = 'search';
    search.title = '搜索全文';
    search.action = (): void => {
      this.openSearchOverlay();
    };
    commands.push(search);

    const quick: AppCommand = new AppCommand();
    quick.id = 'quick';
    quick.title = '快速跳转到笔记';
    quick.action = (): void => {
      this.openQuickSwitcher();
    };
    commands.push(quick);

    const newNote: AppCommand = new AppCommand();
    newNote.id = 'new_note';
    newNote.title = '新建笔记';
    newNote.action = (): void => {
      this.vm.createNote().then((): void => {
        this.onNoteMutated();
      }).catch((error: BusinessError): void => {
        LOG.error(`create note failed, code=${error.code}, message=${error.message}`);
      });
    };
    commands.push(newNote);

    const newFromTemplate: AppCommand = new AppCommand();
    newFromTemplate.id = 'new_from_template';
    newFromTemplate.title = '从模板新建笔记';
    newFromTemplate.action = (): void => {
      this.onRequestTemplateSheet('create');
    };
    commands.push(newFromTemplate);

    const insertTemplate: AppCommand = new AppCommand();
    insertTemplate.id = 'insert_template';
    insertTemplate.title = '插入模板到当前笔记';
    insertTemplate.action = (): void => {
      this.openTemplateInsertSheet();
    };
    commands.push(insertTemplate);

    const recentNote: AppCommand = new AppCommand();
    recentNote.id = 'open_recent_note';
    recentNote.title = '最近访问的笔记';
    recentNote.action = (): void => {
      this.openRecentPanel();
    };
    commands.push(recentNote);

    const dailyNote: AppCommand = new AppCommand();
    dailyNote.id = 'open_daily_note';
    dailyNote.title = '打开今天的日记';
    dailyNote.action = (): void => {
      this.vm.openDailyNote().then((): void => {
        this.onNoteMutated();
      }).catch((error: BusinessError): void => {
        LOG.error(`open daily note failed, code=${error.code}, message=${error.message}`);
      });
    };
    commands.push(dailyNote);

    const exportCommand: AppCommand = new AppCommand();
    exportCommand.id = 'export';
    exportCommand.title = '导出仓库为 zip';
    exportCommand.action = (): void => {
      this.exportVault(this.vm.currentVault);
    };
    commands.push(exportCommand);

    const reindex: AppCommand = new AppCommand();
    reindex.id = 'reindex';
    reindex.title = '重建索引';
    reindex.action = (): void => {
      this.vm.rescanVault().then((): void => {
        this.toast($r('app.string.msg_reindex_done'));
      }).catch((error: BusinessError): void => {
        LOG.error(`rescan vault failed, code=${error.code}, message=${error.message}`);
      });
    };
    commands.push(reindex);

    return commands;
  }

  // ==================== 手写 / 回收站 / 仓库导入导出 ====================

  /** 打开模板浮层（向当前笔记光标处插入模板）。 */
  private openTemplateInsertSheet(): void {
    if (this.vm.selectedPath.length === 0 || this.vm.isExternalMode) {
      this.toast($r('app.string.msg_no_note_selected'));
      return;
    }
    this.onRequestTemplateSheet('insert');
  }

  /** 将当前笔记另存为仓库模板。 */
  private saveCurrentNoteAsTemplate(): void {
    if (this.vm.selectedPath.length === 0 || this.vm.isExternalMode) {
      this.toast($r('app.string.msg_no_note_selected'));
      return;
    }
    this.vm.saveCurrentNoteAsTemplate().then((savedPath: string): void => {
      if (savedPath.length > 0) {
        this.toast($r('app.string.msg_saved_as_template', this.vm.templateFolder));
        this.onNoteMutated();
      } else {
        this.toast($r('app.string.msg_template_create_failed'));
      }
    }).catch((error: BusinessError): void => {
      LOG.error(`save as template failed, code=${error.code}, message=${error.message}`);
    });
  }

  /** 保存手写内容为附件并插入编辑器（非编辑态先进入编辑，避免插入丢失）。 */
  private saveHandwrite(data: ArrayBuffer): void {
    this.vm.saveImageAttachment(data, 'png').then((relative: string): void => {
      this.animAssign((): void => {
        this.showHandwriteSheet = false;
      });
      if (relative.length === 0) {
        return;
      }
      const name: string = relative.substring(relative.lastIndexOf('/') + 1);
      const insert: string = `![[${name}]]`;
      if (this.vm.editMode) {
        this.vm.onInsertTextAtCaret(insert, false);
      } else {
        // 预览态下无编辑器：先进入编辑，待挂载完成后把图片追加到文末。
        this.vm.startEdit();
        setTimeout((): void => {
          this.vm.onInsertTextAtCaret(insert, true);
        }, 150);
      }
      this.toast($r('app.string.msg_handwrite_saved'));
    }).catch((error: BusinessError): void => {
      LOG.error(`save handwrite image failed, code=${error.code}, message=${error.message}`);
    });
  }

  /** 确认把指定（或当前）笔记移入回收站。 */
  private confirmTrashNote(targetPath: string = ''): void {
    const path: string = targetPath.length > 0 ? targetPath : this.vm.selectedPath;
    confirmTrashNoteAction(this.getUIContext(), this.vm, path, (): void => {
      this.onNoteMutated();
      if (!this.isWide && this.vm.selectedPath.length === 0) {
        this.onRequestExit();
      }
    }, (msg: ResourceStr): void => {
      this.toast(msg);
    });
  }

  /** 确认删除文件夹并把其内容移入回收站。 */
  private confirmTrashFolder(dirPath: string): void {
    confirmTrashFolderAction(this.getUIContext(), this.vm, dirPath, (): void => {
      this.onNoteMutated();
      if (!this.isWide && this.vm.selectedPath.length === 0) {
        this.onRequestExit();
      }
    }, (msg: ResourceStr): void => {
      this.toast(msg);
    });
  }

  /** 导入 zip 仓库。 */
  private async importVault(): Promise<void> {
    const context = this.getUIContext().getHostContext();
    if (context === undefined) {
      return;
    }
    try {
      const documentPicker = new picker.DocumentViewPicker(context);
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      const uris: string[] = await documentPicker.select(options);
      if (uris.length === 0) {
        return;
      }
      await this.vm.importVault(uris[0], 'imported');
      this.onNoteMutated();
    } catch (error) {
      const err = error as BusinessError;
      LOG.error(`import vault failed, code=${err.code}, message=${err.message}`);
      this.toast($r('app.string.msg_import_failed'));
    }
  }

  /** 导出仓库为 zip。 */
  private async exportVault(vault: VaultInfo): Promise<void> {
    const context = this.getUIContext().getHostContext();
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
      await this.vm.exportVault(vault, uris[0]);
    } catch (error) {
      const err = error as BusinessError;
      LOG.error(`export vault failed, code=${err.code}, message=${err.message}`);
      this.toast($r('app.string.msg_export_failed'));
    }
  }

  /** 轻提示（使用 UIContext 的 PromptAction，避免全局 promptAction 的弃用告警）。 */
  private toast(message: ResourceStr): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }
}
