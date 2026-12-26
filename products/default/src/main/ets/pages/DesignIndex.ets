import {
  curves,
  KeyboardAvoidMode,
  LengthMetrics,
  mediaquery,
  SegmentButtonV2ItemOptions,
  SegmentButtonV2Items,
  SymbolGlyphModifier,
  TabSegmentButtonV2,
  window
} from '@kit.ArkUI';
import {
  BottomBuilderShowType,
  DividerShowType,
  HdsNavigation,
  HdsNavigationTitleBarStyle,
  HdsNavigationTitleMode
} from '@kit.UIDesignKit';
import { bundleManager, common, ConfigurationConstant } from '@kit.AbilityKit';
import { picker } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { SyncState, TagRef, VaultInfo } from '@ohos/domain';
import { ExtensionBridge, ShareNotifyPayload, TemplateRenderResult } from '@ohos/vault';
import { Breakpoints, DesignMotion, Logger, MoreDotsIcon } from '@ohos/common';
import { FormTaskLocator } from '../form/FormTaskLocator';
import { HighlightSegment } from '@ohos/markdown';
import { SettingsSheet, SettingsSheetMode } from '../view/design/SettingsSheet';
import { SyncSettingsSheet } from '../view/design/SyncSettingsSheet';
import { TemplateSheet } from '../view/design/TemplateSheet';
import { TrashSheet } from '../view/design/TrashSheet';
import { VaultManagerSheet } from '../view/design/VaultManagerSheet';
import { ImagePreviewOverlay } from '../view/design/ImagePreviewOverlay';
import {
  HomeBookCoverCard,
  HomeBookmarkNoteCard,
  HomeFeaturedSpreadCard,
  HomeRecentNoteCard,
  HomeTimelineNoteRow
} from '../view/design/HomeNoteCards';
import { PullSyncIndicator } from '../view/design/PullSyncIndicator'; import { FormRefreshService } from '../form/FormRefreshService';
import {
  computeContextMenuPosition,
  confirmTrashFolderAction,
  confirmTrashNoteAction,
  ContextMenuPosition,
  importVaultAction,
  ItemLongPressModifier,
  NoteMenuIcons,
  noteTintBg,
  noteTintFg,
  noteTintPill,
  noteTitleFromPath as resolveNoteTitle,
  saveNoteAsAction,
  shareNoteAction
} from '../view/design/NoteActionHelper';
import { WorkspaceView, WorkspaceBackSignal } from '../view/design/WorkspaceView';
import { OnboardView } from '../view/design/OnboardView';
import { CreateVaultRequest, DesignDialogHandle, DesignDialogKind, DialogHostParams } from '../view/design/DialogHost';
import { openBatchMoveDialog } from '../view/design/BatchMoveDialog';
import { openQuickAddTaskDialog } from '../view/design/QuickAddTaskDialog';
import { appendQuickTaskToToday } from '../form/FormQuickAddService';
import { SearchResultHeader } from '../view/design/SearchResultHeader';
import { NoteShareCard, ShareCardController } from '../view/design/NoteShareCard';
import { ShareNoteAction } from '../viewmodel/ShareNoteAction';
import { NoteSortPrefs } from '../viewmodel/NoteSortPrefs';
import { DrawerGestureHelper } from '../viewmodel/DrawerGestureHelper';
import { SelectionUtil } from '../viewmodel/SelectionUtil';
import { MultiSelectActions } from '../viewmodel/MultiSelectActions';
import { SearchResultRow, SearchViewModel, TagSortMode } from '../viewmodel/SearchViewModel';
import { SyncViewModel } from '../viewmodel/SyncViewModel';
import { SyncHandoffHint } from '../viewmodel/SyncHandoffHelper';
import { DrawerFolderItem, RecentNoteItem, VaultAttachmentItem, VaultViewModel } from '../viewmodel/VaultViewModel';
import { CreateVaultOutcome, PublicVaultCreator, VaultLocationKind } from '../viewmodel/PublicVaultCreator';
import { AbilityContextHolder } from '../defaultability/AbilityContextHolder';
import { ImmersiveWindow } from '../defaultability/ImmersiveWindow';
import { ImmersiveChrome } from '../view/design/ImmersiveChrome';

const LOG: Logger = new Logger('DesignIndex');

// ===== Material 3 悬浮分离式胶囊底栏尺寸常量（vp） =====
const BAR_SIDE_VP: number = 16;               // 底栏左右外边距
const BAR_BOTTOM_VP: number = 16;             // 底栏距屏幕底部
const CAPSULE_HEIGHT_VP: number = 64;         // 左侧胶囊高度
const FAB_SIZE_VP: number = 64;               // 右侧 FAB 边长
const BAR_GAP_VP: number = 12;                // 胶囊与 FAB 间距
const SLIDER_WIDTH_VP: number = 76;           // 滑块指示器宽度（适配三页签底栏）
const SLIDER_HEIGHT_VP: number = 54;          // 滑块指示器高度
const SLIDER_RADIUS_VP: number = 27;          // 滑块指示器圆角
const RAIL_WIDTH_VP: number = 80;             // 宽屏 lg navigation rail 宽度（md 收敛为 64）
const RAIL_ITEM_VP: number = 56;              // rail 页签单元边长
const RAIL_FAB_VP: number = 48;               // rail 底部 FAB 边长（收敛尺寸不抢居中页签重心）
const WIDE_CONTENT_MAX_VP: number = 420;     // 宽 navBar 下 search/more 内容限宽（超出部分水平居中）
const SEARCH_DEBOUNCE_MS: number = 250;       // 搜索防抖时长

// ===== 页签定义 =====
class DesignTabDef {
  keyId: string;
  label: Resource;
  symbol: Resource;

  constructor(keyId: string, label: Resource, symbol: Resource) {
    this.keyId = keyId;
    this.label = label;
    this.symbol = symbol;
  }
}

// ===== 更多页：入口（宫格 + 列表通用） =====
class DesignMoreEntry {
  keyId: string;
  title: Resource;
  sub: ResourceStr;
  symbol: Resource;

  constructor(keyId: string, title: Resource, sub: ResourceStr, symbol: Resource) {
    this.keyId = keyId;
    this.title = title;
    this.sub = sub;
    this.symbol = symbol;
  }
}

// ===== FAB 长按气泡菜单动作 =====
class DesignBubbleAction {
  keyId: string;
  label: Resource;
  symbol: Resource;

  constructor(keyId: string, label: Resource, symbol: Resource) {
    this.keyId = keyId;
    this.label = label;
    this.symbol = symbol;
  }
}

/**
 * Material 3 设计首页：Espresso 深色主题、悬浮分离式胶囊底部栏。
 *
 * 单页架构：本页为唯一 @Entry，Navigation 宿主承载四页签首页（navBar 常驻），
 * 工作台以 NavDestination 压栈——窄屏全屏转场、宽屏 Split 右侧分栏，无 router 跳转。
 * 键盘避让、窗口订阅与自动同步定时器等 @Entry 级生命周期统一归本页管理。
 */
@Entry
@ComponentV2
struct DesignIndex {
  // ===== 视图模型 =====
  @Local vm: VaultViewModel = new VaultViewModel();
  @Local searchVm: SearchViewModel = new SearchViewModel();
  @Local syncVm: SyncViewModel = new SyncViewModel();

  // ===== 交互状态 =====
  @Local currentTabIndex: number = 0;      // 当前页签
  @Local swipeOffsetVp: number = 0;        // 手势滑动跟手偏移（vp，滑向下一页为负）
  @Local indicatorScale: number = 1;       // 滑块指示器缩放（跟手时轻微收缩）
  @Local capsuleWidthVp: number = 0;       // 胶囊实际宽度（滑块定位基准）
  @Local swiperWidthVp: number = 0;        // Swiper 实际宽度（偏移换算基准）
  @Local topInset: number = 0;             // 顶部避让高度（状态栏 / 顶挖孔，vp）
  @Local bottomInset: number = 0;          // 底部避让高度（导航条 / 底挖孔，vp）
  @Local leftInset: number = 0;            // 左侧避让宽度（横屏摄像头挖孔等，vp）
  @Local rightInset: number = 0;           // 右侧避让宽度（横屏摄像头挖孔等，vp）
  @Local decorAvoidWidthVp: number = 0;    // PC 三键区避让宽度（vp，0=无装饰窗口无需避让）
  @Local filesSegment: number = 0;         // 文件页子页签：0 笔记 / 1 收藏
  @Local currentFolderPath: string = '';   // 文件页：当前抽屉选中的文件夹路径（'' 为全部笔记）
  @Local filesViewMode: number = 0;        // 文件页视图模式：0 素雅列表 / 1 时间线流 / 2 书架宫格
  @Local filesSortMode: number = NoteSortPrefs.MTIME_DESC; // 笔记排序：0 默认 / 1 最近修改 / 2 文件名
  @Local showFolderDrawer: boolean = false;// 左侧文件夹抽屉开关
  @Local drawerDragDeltaVp: number = 0;    // 抽屉拖动手势实时偏移（vp）
  @Local screenWidthVp: number = 390;      // 根容器宽度（vp，抽屉宽度与位移基准）
  @Local screenHeightVp: number = 800;     // 根容器高度（vp，长按菜单展开方向判定基准）
  @Local expandedDrawerDirs: string[] = [];// 左侧抽屉内展开的子目录路径列表
  @Local showHomeTrashSheet: boolean = false; // 抽屉打开的回收站浮层
  @Local templateSheetMode: string = ''; // 模板中心浮层模式（'' 关闭 / 'create' 新建 / 'insert' 光标插入）
  @Local searchSelecting: boolean = false;// 搜索页：多选模式
  @Local searchSelected: string[] = [];// 搜索页：已选路径
  @Local listSelecting: boolean = false;// 笔记列表：多选模式
  @Local listSelected: string[] = [];// 笔记列表：已选路径
  @Local shareCardController: ShareCardController = new ShareCardController();// 笔记分享为图片
  @Local showSyncPanel: boolean = false;   // 同步设置浮层（全局，首页/工作台共用）
  @Local dismissedMissingCredVaultIds: number[] = []; // 本会话内手动关闭「密码缺失提示条」的仓库 ID 集合
  @Local settingsSheetMode: number = SettingsSheetMode.NONE; // 外观与维护浮层模式（-1 关闭 / 0 外观与阅读 / 1 备份与维护 / 2 关于 / 3 编辑与新建）
  @Local settingsSheetOpen: boolean = false; // 外观与维护半模态 sheet 开关（bindSheet）
  @Local templateSheetOpen: boolean = false; // 模板中心半模态 sheet 开关（bindSheet）
  @Local appVersionName: string = '';      // 当前应用版本号（供更多页「关于」摘要展示）

  @Local showVaultManager: boolean = false; // 仓库管理浮层（全局，首页/工作台共用）
  @Local homeMenuPath: string = '';        // 首页操作菜单（系统 ContextMenu）目标路径
  @Local homeMenuIsDir: boolean = false;   // 首页操作菜单目标是否目录
  @Local homeMenuVisible: boolean = false; // 首页操作菜单显示态（长按/更多/右键触发）
  @Local homeMenuX: number = 0;            // 首页操作菜单触发点窗口坐标（vp）
  @Local homeMenuY: number = 0;
  private homeMenuAnchorX: number = 0;     // 零尺寸锚点窗口位置（onAreaChange 跟踪，offset=触发点-锚点）
  private homeMenuAnchorY: number = 0;
  private homeMenuPlace: Placement = Placement.BottomLeft; // 菜单展开方向：下方不足时切 TopLeft 向上展开
  @Local homeDialogOpen: boolean = false; // 首页重命名/新建子目录/移动对话框开关
  @Local homePreviewImageUri: string = ''; // 首页/抽屉点击图片附件时的全屏预览 URI
  @Local widthBp: string = 'sm';           // 官方宽度断点三档：sm <600 / md <840 / lg ≥840（vp）
  @Local showCreateVaultDialog: boolean = false; // 新建仓库对话框开关
  private vaultDialogHandle: DesignDialogHandle = new DesignDialogHandle();
  private homeDialogHandle: DesignDialogHandle = new DesignDialogHandle();
  private pendingExternalImport: boolean = false; // 建库完成后自动导入外部预览文件
  private pendingExternalEditAfter: boolean = false; // 导入后是否立即进入编辑态
  @Local keyboardHeight: number = 0;       // 键盘高度（vp，NONE 避让下让位）
  @Local editorKeyboardMode: boolean = false; // 编辑区键盘交互态（切换 NONE 避让）
  @Local isDarkMode: boolean = false;    // 深色模式标志（供 HdsNavigation.systemBarStyle 同步状态栏前景色）

  // ===== 控制器与画布上下文 =====
  private swiperController: SwiperController = new SwiperController();
  private filesSubSwiperController: SwiperController = new SwiperController();
  // 工作台返回首页重建 Swiper 时的初始页签（避免每次滑动联动重置动画）
  private homeInitialTabIndex: number = 0;
  private homeInitialSubTab: number = 0;
  private filesScroller: Scroller = new Scroller();
  private bookmarksScroller: Scroller = new Scroller();
  private notesGridScroller: Scroller = new Scroller();
  private bookmarksGridScroller: Scroller = new Scroller();
  private searchScroller: Scroller = new Scroller(); // 搜索页内容滚动（顶栏玻璃渐变判定基准）
  private moreScroller: Scroller = new Scroller(); // 更多页内容滚动（绑定 HdsNavigation 渐进模糊）
  private searchDebounceId: number = -1;
  private disposed: boolean = false;             // 页面已销毁：阻止销毁后注册回调/消费定时器
  private itemLongPressConsumed: boolean = false; // 列表/卡片长按释放防误触打开
  private itemLongPressTimer: number = -1;
  @Local initReady: boolean = false;             // 视图模型初始化完成（未就绪前不渲染引导页防闪烁）
  private syncReady: boolean = false;            // 同步配置初始化完成
  private darkModeListener: mediaquery.MediaQueryListener | null = null; // 深浅色切换监听（Canvas 重绘）
  /** 主窗口：用于订阅键盘高度变化。 */
  private mainWindow: window.Window | undefined = undefined;
  /** 键盘高度变化回调（单位 px）。 */
  private keyboardCallback: (height: number) => void = (height: number): void => {
    this.keyboardHeight = this.getUIContext().px2vp(height);
    // 键盘高度变化后重新评估避让策略（含收起时恢复 RESIZE）。
    this.applyKeyboardAvoidMode();
  };
  /** PC 三键区矩形变化回调：沉浸态下三键下沉页面区，顶栏需按宽度避让。 */
  private titleButtonRectCallback: (rect: window.TitleButtonRect) => void =
    (rect: window.TitleButtonRect): void => {
      this.updateDecorAvoid(rect);
    };
  /** 系统避让区变化回调（横竖屏旋转、折叠展开、分屏/悬浮窗/挖孔变化时实时刷新四向避让）。 */
  private avoidAreaCallback: (data: window.AvoidAreaOptions) => void =
    (data: window.AvoidAreaOptions): void => {
      if (data.type === window.AvoidAreaType.TYPE_SYSTEM ||
        data.type === window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR ||
        data.type === window.AvoidAreaType.TYPE_CUTOUT) {
        if (this.mainWindow !== undefined) {
          this.refreshWindowAvoidAreas(this.mainWindow);
        }
      }
    };
  /** 自动同步周期定时器句柄。 */
  private autoSyncTimer: number = -1;
  @Local pullRefreshing: boolean = false;
  @Local pullStatus: RefreshStatus = RefreshStatus.Inactive; @Local pullDwell: boolean = false;
  private lastPullAt: number = 0;
  /** 工作台返回键信号（NavDestination onBackPressed → WorkspaceView 返回链）。 */
  private workspaceBackSignal: WorkspaceBackSignal = new WorkspaceBackSignal();
  /** Navigation 路由栈：工作台以 NavDestination 压栈（窄屏全屏转场 / 宽屏 Split 右侧分栏）。 */
  private navPathStack: NavPathStack = new NavPathStack();
  /** 自动同步后台巡检周期（10 分钟）。 */
  private static readonly AUTO_SYNC_INTERVAL_MS: number = 10 * 60 * 1000;

  /** 宽屏形态（md/lg 断点）：键盘避让策略与 Navigation Split 分栏判定依据。 */
  @Computed
  get isWide(): boolean {
    return Breakpoints.isWide(this.widthBp);
  }

  /**
   * 首页 navBar 顶栏右侧三键避让宽度（vp）。
   * 宽屏 Split 模式下 navBar 位于窗口左侧，右上角三键落在右侧工作台分栏，无需避让；
   * 仅窄屏 Stack 形态（如 2in1 自由窗口拖窄至 <600vp）navBar 通栏时避让。
   */
  @Computed
  get navBarDecorAvoidVp(): number {
    return this.isWide ? 0 : this.decorAvoidWidthVp;
  }

  /** 首页列表/滚动区底部留白：窄屏避让悬浮胶囊底栏，宽屏无底栏仅留安全呼吸边距。 */
  @Computed
  get listBottomInsetVp(): number {
    return this.isWide ? this.bottomInset + 24 : CAPSULE_HEIGHT_VP + BAR_BOTTOM_VP + this.bottomInset + 24;
  }

  /** 笔记页内容区顶距（HdsNavigation MINI 56vp + bottomBuilder 52vp + 4vp 呼吸间距）。 */
  @Computed
  get filesContentTopPadVp(): number {
    return this.topInset + 112;
  }

  /** 搜索页内容区顶距（HdsNavigation MINI 56vp + bottomBuilder 102vp + 8vp 呼吸间距）。 */
  @Computed
  get searchContentTopPadVp(): number {
    return this.topInset + 166;
  }

  /** 更多页内容区顶距（HdsNavigation MINI 56vp + 4vp 呼吸间距）。 */
  @Computed
  get moreContentTopPadVp(): number {
    return this.topInset + 60;
  }

  /** 书架宫格响应式列数（供 Grid columnsTemplate 与头部跨整行计算共用）。 */
  @Computed
  get bookshelfColumnCount(): number {
    if (this.swiperWidthVp > 0 && this.swiperWidthVp < 320) {
      return 2;
    }
    if (this.swiperWidthVp >= 500) {
      return 4;
    }
    return 3;
  }

  /** 书架宫格响应式列数模板（鸿蒙重复布局规范：随容器宽度动态切换 2/3/4 列）。 */
  @Computed
  get bookshelfColumnsTemplate(): string {
    if (this.bookshelfColumnCount === 2) {
      return '1fr 1fr';
    }
    if (this.bookshelfColumnCount === 4) {
      return '1fr 1fr 1fr 1fr';
    }
    return '1fr 1fr 1fr';
  }

  /**
   * 笔记页顶部官方 TabSegmentButtonV2 项实例（含笔记数与收藏数）。
   * TabSegmentButtonV2 在挂载时绑定 items 内的 item 对象，之后整体替换 items 参数不会刷新文案；
   * 因此持久持有同一实例，在 @Computed 内原地更新 @Trace text 驱动刷新
   * （SegmentButtonV2Item 为 @ObservedV2、text 为 @Trace，原地变更为官方支持的动态更新路径）。
   */
  private readonly filesSegmentItemsCache: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: $r('app.string.files_seg_shelf', 0) },
    { text: $r('app.string.files_seg_bookmarks', 0) }
  ]);

  @Computed
  get filesSegmentItems(): SegmentButtonV2Items {
    this.filesSegmentItemsCache[0].text = $r('app.string.files_seg_shelf', this.scopedNotes.length);
    this.filesSegmentItemsCache[1].text = $r('app.string.files_seg_bookmarks', this.vm.bookmarks.length);
    return this.filesSegmentItemsCache;
  }

  /** 搜索页顶部官方模式分段控件项列表（全文 / 标签 / 属性）。 */
  @Computed
  get searchModeSegmentItems(): SegmentButtonV2Items {
    const opts: SegmentButtonV2ItemOptions[] = [
      { text: $r('app.string.design_search_mode_full') },
      { text: $r('app.string.design_search_mode_tag') },
      { text: $r('app.string.design_search_mode_prop') }
    ];
    return new SegmentButtonV2Items(opts);
  }

  /** 沉浸光感渐进模糊顶栏的静止/滚动后显式深浅对比文字与图标样式（静止态不设 blurRadius 以保持列表首行锐利）。 */
  private createImmersiveTitleBarStyle(scrolled: boolean): HdsNavigationTitleBarStyle {
    return {
      backgroundStyle: scrolled ? {
        backgroundColor: Color.Transparent,
        blurRadius: ImmersiveChrome.GRADIENT_BLUR_RADIUS
      } : {
        backgroundColor: Color.Transparent
      },
      contentStyle: {
        titleStyle: {
          mainTitleColor: $r('app.color.design_text_primary'),
          subTitleColor: $r('app.color.design_text_secondary')
        },
        backIconStyle: {
          iconColor: $r('app.color.design_text_primary')
        },
        menuStyle: {
          iconColor: $r('app.color.design_text_primary')
        }
      }
    };
  }

  // ===== 静态定义 =====
  readonly tabDefs: DesignTabDef[] = [
    new DesignTabDef('t_files', $r('app.string.design_tab_files'), $r('sys.symbol.doc_plaintext')),
    new DesignTabDef('t_search', $r('app.string.design_tab_search'), $r('sys.symbol.magnifyingglass')),
    new DesignTabDef('t_more', $r('app.string.design_tab_more'), $r('sys.symbol.more'))
  ];

  readonly bubbleActions: DesignBubbleAction[] = [
    new DesignBubbleAction('bubble_daily', $r('app.string.design_fab_daily'), $r('sys.symbol.calendar')),
    new DesignBubbleAction('bubble_note', $r('app.string.design_fab_new_note'), $r('sys.symbol.square_and_pencil')),
    new DesignBubbleAction('bubble_template', $r('app.string.design_fab_template'), $r('sys.symbol.doc_text_on_doc_text'))
  ];

  aboutToAppear(): void {
    const context = this.getUIContext().getHostContext();
    if (context === undefined) {
      LOG.error('host context is unavailable');
      return;
    }
    this.loadWindowInsets();
    this.vm.attachUi(this.getUIContext());
    try {
      const info: bundleManager.BundleInfo = bundleManager.getBundleInfoForSelfSync(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
      this.appVersionName = info.versionName;
    } catch (_error) {
      this.appVersionName = '';
    }
    AppStorage.setOrCreate(Breakpoints.STORAGE_KEY, this.widthBp);
    // 隐私同意由应用市场协议中心托管的系统标准弹窗负责；应用内自建首启同意弹窗会与系统弹窗
    // 叠加成双弹窗（官方 FAQ：审核将被驳回），故此处直接进入启动链。
    this.startAppInit(context);
  }

  /** 完整启动链：数据初始化与网络连接。 */
  private startAppInit(context: common.Context): void {
    this.searchVm.setContext(context);
    this.syncVm.init(context);
    NoteSortPrefs.load(context).then((mode: number): void => { if (mode >= 0) { this.filesSortMode = mode; } });
    // 仓库删除前同步清理该仓库独立的 WebDAV 配置、会话与定时器。
    this.vm.onBeforeDeleteVault = async (vaultId: number): Promise<void> => {
      await this.syncVm.deleteVaultConfig(vaultId);
      if (vaultId === this.vm.currentVault.id) {
        this.stopAutoSyncTimer();
      }
    };
    // 收藏变更后若开启自动同步，自动调度推送 `.onionnote/bookmarks.json`。
    this.vm.onBookmarksChanged = (): void => {
      this.syncNowIfAuto();
    };
    // 同步拉取了新文件或收藏元数据后做增量索引与收藏刷新（仅刷新仍处于当前视野的仓库）。
    this.syncVm.onSyncComplete = (vaultId: number): void => {
      if (vaultId !== this.vm.currentVault.id) {
        return;
      }
      this.vm.refreshAfterSyncChanges().then((): void => {
        this.refreshDerivedViews();
        this.syncVm.refreshHandoffHint(vaultId, this.vm.selectedPath, this.vm.editMode);
      }).catch((error: BusinessError): void => {
        LOG.error(`refresh after sync failed: ${error.message}`);
      });
    };
    this.syncVm.onSettingsRestored = (vaultId: number): void => {
      if (vaultId !== this.vm.currentVault.id) { return; } const ctx = this.getUIContext().getHostContext();
      if (ctx !== undefined && ctx !== null) { this.vm.loadPreferences(ctx); FormRefreshService.refreshAllForms(ctx); } this.vm.loadNewNoteSettings(this.vm.currentVault).then((): void => { this.refreshDerivedViews(); }); };
    this.syncVm.onSyncSuccessNotice = (vaultId: number, message: string): void => {
      if (vaultId === this.vm.currentVault.id) {
        this.toast(message);
      }
    };
    this.syncVm.onNeedsConfirm = (vaultId: number): void => {
      if (vaultId !== this.vm.currentVault.id) {
        return;
      }
      this.showSyncSafetyConfirmDialog();
    };
    this.syncVm.onSyncProblem = (vaultId: number, message: string): void => {
      if (vaultId !== this.vm.currentVault.id) {
        return;
      }
      this.showSyncProblemDialog(message);
    };
    this.syncVm.onNewConflicts = (vaultId: number, count: number): void => {
      if (vaultId !== this.vm.currentVault.id) {
        return;
      }
      this.showSyncConflictAlertDialog(count);
    };
    PublicVaultCreator.ensureStoredVaultAccess(context)
      .then((): Promise<void> => this.vm.init(context)).then((): void => {
      this.initReady = true;
      this.lastObservedVaultId = this.vm.currentVault.id;
      this.handleLaunchParams();
      this.consumeShortcutAction();
      this.consumePendingOpenUri();
      this.ensureSplitWorkspace();
      this.bindSyncToCurrentVault().then((): void => {
        this.handlePostInitExtensionHooks(context);
      }).catch((error: BusinessError): void => {
        LOG.error(`bind sync on init failed: ${error.message}`);
      });
    });
    AbilityContextHolder.onShortcutAction = (): void => {
      if (this.initReady) {
        this.consumeShortcutAction();
      }
    };
    AbilityContextHolder.onOpenUri = (): void => {
      if (this.initReady) {
        this.consumePendingOpenUri();
      }
    };
    AbilityContextHolder.onForeground = (): void => {
      if (this.initReady) {
        this.vm.refreshDayKey(); this.checkExternalExtensionChanges();
      }
      if (this.initReady && this.syncReady &&
        this.syncVm.isActiveVaultAutoSyncReady(this.vm.currentVault.id)) {
        this.syncVm.requestPassiveSync(this.vm.currentVault);
      }
    };
    AbilityContextHolder.onBackground = (): void => {
      if (!this.initReady) {
        return;
      }
      this.vm.flushDirtyDraftSilent().then((saved: boolean): void => {
        if (saved) {
          this.syncNowIfAuto();
        }
      }).catch((error: BusinessError): void => {
        LOG.error(`background draft flush failed: ${error.message}`);
      });
    };
    // 深浅色切换：同步状态栏/导航栏前景色
    this.darkModeListener = this.getUIContext().getMediaQuery().matchMediaSync('(dark-mode: true)');
    this.isDarkMode = this.darkModeListener.matches;
    this.darkModeListener.on('change', (result: mediaquery.MediaQueryResult) => {
      this.syncSystemBarColors(result.matches);
    });
  }

  onPageShow(): void {
    if (this.initReady) {
      this.vm.refreshDayKey(); this.consumeShortcutAction();
      this.consumePendingOpenUri();
      this.checkExternalExtensionChanges();
    }
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.vaultDialogHandle.close();
    this.homeDialogHandle.close();
    AbilityContextHolder.onShortcutAction = null;
    AbilityContextHolder.onOpenUri = null;
    AbilityContextHolder.onForeground = null;
    AbilityContextHolder.onBackground = null;
    this.stopAutoSyncTimer();
    this.syncVm.disposeTimers();
    if (this.itemLongPressTimer >= 0) {
      clearTimeout(this.itemLongPressTimer);
      this.itemLongPressTimer = -1;
    }
    if (this.searchDebounceId >= 0) {
      clearTimeout(this.searchDebounceId);
      this.searchDebounceId = -1;
    }
    if (this.mainWindow !== undefined) {
      this.mainWindow.off('keyboardHeightChange', this.keyboardCallback);
      if (ImmersiveWindow.isTargetDevice()) {
        try { this.mainWindow.off('windowTitleButtonRectChange', this.titleButtonRectCallback); } catch (_err) {}
      }
      try {
        this.mainWindow.off('avoidAreaChange', this.avoidAreaCallback);
      } catch (_error) {
      }
      this.mainWindow = undefined;
    }
    if (this.darkModeListener !== null) {
      this.darkModeListener.off('change');
      this.darkModeListener = null;
    }
  }

  /** 记录上一次观测的仓库 ID（区分真实切换仓库与同仓库重扫）。 */
  private lastObservedVaultId: number = -1;
  /** 新建仓库流程内部显式绑定同步配置期间，抑制 Monitor 重复触发 bindSyncToCurrentVault。 */
  private suppressVaultSyncBind: boolean = false;

  /** 切换仓库后清空首页目录穿透路径，同仓库刷新则保留当前浏览位置。 */
  @Monitor('vm.currentVault')
  onCurrentVaultChanged(): void {
    const nextId: number = this.vm.currentVault.id;
    if (this.lastObservedVaultId >= 0 && nextId !== this.lastObservedVaultId) {
      this.currentFolderPath = '';
      this.showFolderDrawer = false;
      this.drawerDragDeltaVp = 0;
      this.expandedDrawerDirs = [];
      this.showHomeTrashSheet = false;
      this.templateSheetMode = '';
      this.templateSheetOpen = false;
      this.homeMenuVisible = false;
      this.homeDialogHandle.close();
      this.itemLongPressConsumed = false;
      // 搜索状态按仓库闭包：残留旧仓库的搜索结果会引导 openWorkspace
      // 打开新仓库里不存在的路径，编辑保存后会在新仓库凭空创建该文件。
      this.searchVm.reset();
      if (this.searchDebounceId >= 0) {
        clearTimeout(this.searchDebounceId);
        this.searchDebounceId = -1;
      }
      // 切换仓库时立即切换同步绑定与定时器，杜绝旧仓库定时同步或配置串仓。
      if (!this.suppressVaultSyncBind) {
        this.bindSyncToCurrentVault().catch((error: BusinessError): void => {
          LOG.error(`bind sync on vault switch failed: ${error.message}`);
        });
      }
      this.applyKeyboardAvoidMode();
      if (!this.isWide && this.navPathStack.size() > 0 && !this.vm.isExternalMode) {
        this.collapseWorkspaceToHome();
      }
    }
    this.lastObservedVaultId = nextId;
  }

  /** 删光最后一个仓库后自动清栈并回落到顶层全屏引导门户。 */
  @Monitor('vm.vaults')
  onVaultsChanged(): void {
    if (!this.initReady || this.vm.vaults.length > 0 || this.vm.isExternalMode) {
      return;
    }
    this.showFolderDrawer = false;
    this.drawerDragDeltaVp = 0;
    this.currentFolderPath = '';
    this.showVaultManager = false;
    this.templateSheetMode = '';
    this.templateSheetOpen = false;
    if (this.navPathStack.size() > 0) {
      this.navPathStack.clear(false);
    }
  }

  /** 仓库索引完成或变更后（切库/导入/恢复备份/WebDAV 同步）自动刷新标签与搜索。 */
  @Monitor('vm.indexRevision')
  onIndexRevisionChanged(): void {
    if (this.vm.currentVault.id <= 0) {
      this.searchVm.reset();
      return;
    }
    this.refreshDerivedViews();
  }

  /** 关闭最上层全局浮层（首页 / 工作台两模式共用）；返回 true 表示本次返回键已消费。 */
  private dismissTopGlobalOverlay(): boolean {
    if (this.homePreviewImageUri.length > 0) {
      DesignMotion.animateSheet(this.getUIContext(), () => {
        this.homePreviewImageUri = '';
      });
      return true;
    }
    if (this.homeDialogHandle.isOpen()) {
      this.homeDialogHandle.close();
      return true;
    }
    if (this.homeMenuVisible) {
      this.homeMenuVisible = false;
      return true;
    }
    // 回收站 / 模板中心 / 仓库管理 / 同步设置 / 外观维护已迁移到系统 bindSheet 半模态：
    // 返回键由半模态自身消费，此处不再逐个关闭。
    if (this.vaultDialogHandle.isOpen()) {
      this.vaultDialogHandle.close();
      return true;
    }
    return false;
  }

  /** 系统返回键（工作台目的地未消费时兜底：首页浮层 → 抽屉 → FAB 菜单 → 目录筛选 → 默认退出）。 */
  onBackPress(): boolean {
    if (this.dismissTopGlobalOverlay()) {
      return true;
    }
    if (this.showFolderDrawer) {
      this.closeFolderDrawer();
      return true;
    }
    if (this.currentTabIndex === 0 && this.filesSegment === 0 && this.currentFolderPath.length > 0) {
      this.selectFolderFilter('');
      return true;
    }
    return false;
  }

  /** 同步设置半模态内容。 */
  @Builder
  syncSettingsSheetBuilder() {
    SyncSettingsSheet({
      syncVm: this.syncVm,
      vault: this.vm.currentVault,
      onImportCert: (): void => {
        this.pickCertFile();
      },
      onAutoSyncChange: (value: boolean): void => {
        this.syncVm.autoSync = value;
        this.restartAutoSyncTimer();
      },
      onSyncNow: (): void => {
        this.syncVm.runSync(this.vm.currentVault, false, true);
      },
      onClose: (): void => {
        this.showSyncPanel = false;
      }
    })
  }

  /** 外观与维护半模态内容。 */
  @Builder
  settingsSheetBuilder() {
    SettingsSheet({
      vm: this.vm,
      mode: this.settingsSheetMode,
      onClose: (): void => {
        this.settingsSheetOpen = false;
      }
    })
  }

  /** 仓库管理半模态内容。 */
  @Builder
  vaultManagerSheetBuilder() {
    VaultManagerSheet({
      vm: this.vm,
      syncVm: this.syncVm,
      onCreateVault: (): void => {
        this.showVaultManager = false;
        this.openCreateVaultDialog(false);
      },
      onClose: (): void => {
        this.showVaultManager = false;
      }
    })
  }

  /** 首页回收站半模态内容。 */
  @Builder
  homeTrashSheetBuilder() {
    TrashSheet({
      vm: this.vm,
      onClose: (): void => {
        this.showHomeTrashSheet = false;
      },
      onNoteMutated: (): void => {
        this.onHomeNoteMutated();
      }
    })
  }

  /** 模板中心半模态内容。 */
  @Builder
  templateSheetBuilder() {
    TemplateSheet({
      vm: this.vm,
      mode: this.templateSheetMode,
      onClose: (): void => {
        this.closeTemplateSheet();
      },
      onNoteMutated: (): void => {
        this.onHomeNoteMutated();
        if (!this.isWide && this.navPathStack.size() > 0 &&
          this.vm.selectedPath.length === 0 && !this.vm.isExternalMode) {
          this.collapseWorkspaceToHome();
        }
      },
      onOpenNoteResult: (): void => {
        this.openWorkspace({});
      },
      onInsertRendered: (rendered: TemplateRenderResult): void => {
        this.insertTemplateIntoEditor(rendered);
      }
    })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      if (!this.initReady) {
        // 冷启动初始化期间保持与启动窗一致的纯色画布，避免老用户闪现零仓库引导页。
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor($r('app.color.design_bg'))
      } else if (this.vm.vaults.length === 0 && !this.vm.isExternalMode) {
        Column() {
          OnboardView({
            topInset: this.topInset,
            bottomInset: this.bottomInset,
            decorAvoidWidthVp: this.decorAvoidWidthVp,
            syncConfigured: this.syncVm.configured,
            onCreateVault: (): void => {
              this.openCreateVaultDialog(false);
            },
            onImportVault: (): void => {
              this.importVaultFromHome();
            },
            onSyncRestore: (): void => {
              this.openCreateVaultDialog(true);
            },
            onOpenAppearance: (): void => {
              this.openSettingsSheet(SettingsSheetMode.APPEARANCE);
            },
            onOpenAbout: (): void => {
              this.openSettingsSheet(SettingsSheetMode.ABOUT);
            },
            onStartWindowMove: (): void => {
              this.startWindowMoving();
            }
          })
        }
        .width('100%')
        .height('100%')
        .padding({ left: this.leftInset, right: this.rightInset })
        .backgroundColor($r('app.color.design_bg'))
      } else {
        // 导航宿主：navBar 常驻首页（窄屏胶囊栏 / 宽屏 rail + 页面区），
        // 工作台以 NavDestination 压栈——窄屏全屏转场、宽屏 Split 右侧分栏（系统转场）。
        Navigation(this.navPathStack) {
          this.homeDrawerShell()
        }
        .mode(this.isWide ? NavigationMode.Split : NavigationMode.Stack)
        .hideTitleBar(true).hideNavBar(this.isWide && this.vm.secondaryPath.length > 0 && this.screenWidthVp < 1120)
      .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
        .navBarWidth(this.splitNavBarWidthVp())
        .navBarWidthRange([340, 640])
        .minContentWidth(360)
        .padding({ left: this.leftInset, right: this.rightInset })
        .backgroundColor($r('app.color.design_bg'))
        .navDestination(this.workspaceDestination)
        // 模式切换完成后补推 Split 占位（折叠展开瞬间在 onAreaChange 里 push 会被转场吞掉）；
        // 切回单栏时系统自动弹出无交互的占位页（faqs-arkui-409），无需手动清理。
        .onNavigationModeChange((mode: NavigationMode) => {
          if (mode === NavigationMode.Split) {
            this.ensureSplitWorkspace();
          } else if (mode === NavigationMode.Stack && this.navPathStack.size() > 0 &&
            this.vm.selectedPath.length === 0 && !this.vm.isExternalMode) {
            this.collapseWorkspaceToHome();
          }
        })
      }

      // ===== 全局浮层（首页 / 引导页 / 工作台共用；新建仓库与首页对话框已迁至 openCustomDialog）=====

      // 同步设置半模态（系统 bindSheet；配置保存与定时器重建在 onDisappear 统一兜底，
      // 同时覆盖右上角关闭、下拉关闭与外部强制关闭三条路径）
      Column()
        .width(0)
        .height(0)
        .bindSheet(this.showSyncPanel!!, this.syncSettingsSheetBuilder(), {
          preferType: SheetType.BOTTOM,
          detents: [SheetSize.FIT_CONTENT, SheetSize.LARGE],
          backgroundColor: $r('app.color.design_surface_solid'),
          maskColor: $r('app.color.design_dim'),
          blurStyle: BlurStyle.Thin,
          showClose: false,
          width: this.isWide ? 520 : '100%',
          onDisappear: (): void => {
            if (this.vm.currentVault.id > 0) {
              this.syncVm.save().then((): void => {
                this.restartAutoSyncTimer();
              });
            }
          }
        })

      // 外观与维护半模态（mode 复位在 onDisappear，配合 settingsSheetOpen 双状态管理）
      Column()
        .width(0)
        .height(0)
        .bindSheet(this.settingsSheetOpen!!, this.settingsSheetBuilder(), {
          preferType: SheetType.BOTTOM,
          detents: [SheetSize.FIT_CONTENT, SheetSize.LARGE],
          backgroundColor: $r('app.color.design_bg'),
          maskColor: $r('app.color.design_dim'),
          blurStyle: BlurStyle.Thin,
          showClose: false,
          width: this.isWide ? 520 : '100%',
          onDisappear: (): void => {
            this.settingsSheetMode = SettingsSheetMode.NONE;
          }
        })

      // 仓库管理半模态
      Column()
        .width(0)
        .height(0)
        .bindSheet(this.showVaultManager!!, this.vaultManagerSheetBuilder(), {
          preferType: SheetType.BOTTOM,
          detents: [SheetSize.FIT_CONTENT, SheetSize.LARGE],
          backgroundColor: $r('app.color.design_surface_solid'),
          maskColor: $r('app.color.design_dim'),
          blurStyle: BlurStyle.Thin,
          showClose: false,
          width: this.isWide ? 520 : '100%'
        })

      // 首页回收站半模态（左侧抽屉「最近删除」入口打开）
      Column()
        .width(0)
        .height(0)
        .bindSheet(this.showHomeTrashSheet!!, this.homeTrashSheetBuilder(), {
          preferType: SheetType.BOTTOM,
          detents: [SheetSize.FIT_CONTENT, SheetSize.LARGE],
          backgroundColor: $r('app.color.design_surface_solid'),
          maskColor: $r('app.color.design_dim'),
          blurStyle: BlurStyle.Thin,
          showClose: false,
          width: this.isWide ? 460 : '100%'
        })

      // 模板中心半模态（全局，首页与工作台共用；mode 复位与键盘避让恢复在 onDisappear）
      Column()
        .width(0)
        .height(0)
        .bindSheet(this.templateSheetOpen!!, this.templateSheetBuilder(), {
          preferType: SheetType.BOTTOM,
          detents: [SheetSize.FIT_CONTENT, SheetSize.LARGE],
          backgroundColor: $r('app.color.design_surface_solid'),
          maskColor: $r('app.color.design_dim'),
          blurStyle: BlurStyle.Thin,
          showClose: false,
          width: this.isWide ? 480 : '100%',
          onDisappear: (): void => {
            this.templateSheetMode = '';
            this.applyKeyboardAvoidMode();
          }
        })

      NoteShareCard({
        controller: this.shareCardController,
        fontSize: this.vm.fontSize,
        lineHeightScale: this.vm.lineHeightScale,
        paragraphSpacingScale: this.vm.paragraphSpacingScale,
        letterSpacing: this.vm.letterSpacing,
        proseFontFamily: this.vm.customFontFamily, showCodeLineNumbers: this.vm.showCodeLineNumbers
      })

      // 首页条目操作菜单（系统 ContextMenu 命令式弹出：长按卡片 / 点按更多 / 右键触发）。
      // 零尺寸锚点钉在根容器左上角：锚点下方有空间，菜单不会触发"位置自动调整"，
      // 否则按 ContextMenuOptions.offset 注释，一旦自动调整发生 offset 即失效、菜单落回默认位置
      //（faqs-arkui-1509 的官方方案同此）。offset 相对锚点 = 触发点窗口坐标 - 锚点位置；
      // 触发点下方空间不足时在 openItemMenu 里切 TopLeft 向上展开，避免目标越界引发自动调整。
      Column()
        .width(0)
        .height(0)
        .position({ x: 0, y: 0 })
        .onAreaChange((_oldArea: Area, newArea: Area): void => {
          this.homeMenuAnchorX = Number(newArea.globalPosition.x);
          this.homeMenuAnchorY = Number(newArea.globalPosition.y);
        })
        .bindContextMenu(this.homeMenuVisible!!, this.homeItemMenuBuilder(), {
          placement: this.homeMenuPlace,
          offset: {
            x: this.homeMenuX - this.homeMenuAnchorX,
            y: this.homeMenuY - this.homeMenuAnchorY
          },
          onDisappear: (): void => {
            this.itemLongPressConsumed = false;
          }
        })

      if (this.homePreviewImageUri.length > 0) {
        ImagePreviewOverlay({
          uri: this.homePreviewImageUri,
          onClose: (): void => {
            DesignMotion.animateSheet(this.getUIContext(), () => {
              this.homePreviewImageUri = '';
            });
          }
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.design_bg'))
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      const w: number = Number(newArea.width);
      if (w > 0) {
        this.screenWidthVp = w;
        this.updateWidthBreakpoint(w);
      }
      const h: number = Number(newArea.height);
      if (h > 0) {
        this.screenHeightVp = h;
      }
    })
  }

  /**
   * 应用官方宽度断点三档（sm <600 / md <840 / lg ≥840 vp）。
   * 跨档时重新评估键盘避让策略（宽屏无底部悬浮导航栏）。
   */
  private updateWidthBreakpoint(w: number): void {
    const bp: string = Breakpoints.fromWidthVp(w);
    if (bp === this.widthBp) {
      return;
    }
    this.widthBp = bp;
    AppStorage.setOrCreate(Breakpoints.STORAGE_KEY, bp);
    this.applyKeyboardAvoidMode();
  }

  /** Split 分栏 navBar 宽度：md/lg 在 840vp 处连续衔接于 400vp，消除 0.5x→0.4x 断崖。 */
  private splitNavBarWidthVp(): number {
    return this.widthBp === Breakpoints.LG ? Math.min(560, Math.max(400, this.screenWidthVp * 0.4)) : Math.min(400, Math.max(280, this.screenWidthVp * 0.5));
  }

  /** 宽屏 Split 分栏空栈时自动压入工作台占位（EditorPane 空态），无动画。 */
  private ensureSplitWorkspace(): void {
    if (this.isWide && this.navPathStack.size() === 0 && this.vm.vaults.length > 0) {
      this.navPathStack.pushPathByName('workspace', undefined, false);
    }
  }

  /** 工作台路由目的地：返回键先关全局浮层，再下发工作台返回链（退出由显式 pop 完成）。 */
  @Builder
  workspaceDestination(name: string) {
    if (name === 'workspace') {
      NavDestination() {
        WorkspaceView({
          vm: this.vm,
          searchVm: this.searchVm,
          keyboardHeight: this.keyboardHeight,
          isWide: this.isWide,
          topInset: this.topInset,
          bottomInset: this.bottomInset,
          decorAvoidWidthVp: this.decorAvoidWidthVp,
          backSignal: this.workspaceBackSignal,
          onRequestExit: (): void => {
            this.exitWorkspace();
          },
          onEditorKeyboardMode: (active: boolean): void => {
            this.setEditorKeyboardMode(active);
          },
          onOpenTag: (tag: string): void => {
            this.collapseWorkspaceToHome();
            this.openWorkspaceTagSearch(tag);
          },
          onNoteMutated: (): void => {
            this.syncNowIfAuto();
          },
          onRequestImportExternal: (editAfter: boolean): void => {
            this.handleImportExternalRequest(editAfter);
          },
          onRequestCloseExternal: (): void => {
            this.closeExternalPreview();
          },
          onStartWindowMove: (): void => {
            this.startWindowMoving();
          },
          onRequestTemplateSheet: (mode: string): void => {
            this.openTemplateSheet(mode);
          }
        })
      }
      .hideTitleBar(true)
      .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
      .backgroundColor($r('app.color.design_bg'))
      .onBackPressed(() => {
        if (this.dismissTopGlobalOverlay()) {
          return true;
        }
        this.workspaceBackSignal.request();
        return true;
      })
    }
  }

  /**
   * 首页外壳：底层为左侧文件夹抽屉，上层为随手势/弹性动效向右推开的主视图（带圆角、微缩与遮罩）。
   */
  @Builder
  homeDrawerShell() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.vm.vaults.length > 0) {
        this.folderDrawerPanel()
      }

      Stack({ alignContent: Alignment.TopStart }) {
        Stack({ alignContent: Alignment.TopStart }) {
          this.homeContent()
          if (this.showFolderDrawer || this.drawerDragDeltaVp !== 0) {
            Column()
              .width('100%').height('100%')
              .backgroundColor($r('app.color.design_dim'))
              .opacity(0.15 + 0.35 * this.drawerProgress)
              .onClick(() => { this.closeFolderDrawer(); })
              .gesture(
                PanGesture({ fingers: 1, direction: PanDirection.Left, distance: 8 })
                  .onActionUpdate((event: GestureEvent) => {
                    const delta: number | null = DrawerGestureHelper.computeCloseDragDelta(event.offsetX, this.drawerWidthVp);
                    if (delta !== null) { this.drawerDragDeltaVp = delta; }
                  })
                  .onActionEnd((event: GestureEvent) => {
                    if (DrawerGestureHelper.shouldCloseAfterClosePan(event.offsetX, event.velocityX)) { this.closeFolderDrawer(); }
                    else { this.openFolderDrawer(); }
                  })
                  .onActionCancel(() => {
                    if (this.showFolderDrawer) { this.openFolderDrawer(); } else { this.closeFolderDrawer(); }
                  })
              )
          }
        }
        .width('100%').height('100%')
        .backgroundColor($r('app.color.design_bg'))
        .borderRadius(this.drawerProgress > 0.02 ? 24 : 0)
        .clip(this.drawerProgress > 0.02)
      }
      .width('100%').height('100%')
      .borderRadius(this.drawerProgress > 0.02 ? 24 : 0)
      .shadow(this.drawerProgress > 0.02 ? { radius: 28, color: $r('app.color.design_shadow'), offsetX: -8, offsetY: 4 } : { radius: 0, color: Color.Transparent })
      .scale({ x: 1 - 0.03 * this.drawerProgress, y: 1 - 0.03 * this.drawerProgress })
      .translate({ x: this.drawerOffsetVp })
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .backgroundColor($r('app.color.design_bg'))
    .transition(DesignMotion.pageUnderTransition())
  }

  /** 左侧抽屉文件夹面板：全部笔记 / 收藏 / 最近删除 + 嵌套文件夹树 + 底部新建文件夹。 */
  @Builder
  folderDrawerPanel() {
    Column({ space: 12 }) {
      // 抽屉顶栏：仓库切换胶囊 + 收起抽屉按钮
      Row({ space: 8 }) {
        Row({ space: 6 }) {
          Stack() {
            SymbolGlyph($r('sys.symbol.folder'))
              .fontSize(14)
              .fontColor([$r('app.color.design_accent')])
              .width(16)
              .height(16)
          }
          .width(26)
          .height(26)
          .borderRadius(8)
          .backgroundColor($r('app.color.design_accent_weak'))

          Text(this.vm.currentVault.name)
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.design_text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)

          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(13)
            .fontColor([$r('app.color.design_text_secondary')])
            .width(16)
            .height(16)
        }
        .layoutWeight(1)
        .height(38)
        .padding({ left: 8, right: 10 })
        .borderRadius(14)
        .backgroundColor($r('app.color.design_surface_solid'))
        .border({ width: 1, color: $r('app.color.design_stroke') })
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.closeFolderDrawer();
          this.showVaultManager = true;
        })

        Row() {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(18)
            .fontColor([$r('app.color.design_text_primary')])
        }
        .width(36)
        .height(36)
        .borderRadius(18)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .backgroundColor($r('app.color.design_glass_bg'))
        .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR)
        .border({ width: 1, color: $r('app.color.design_glass_stroke') })
        .accessibilityText($r('app.string.drawer_close_a11y'))
        .onClick(() => {
          this.closeFolderDrawer();
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column({ space: 14 }) {
          // 智能视图分组：全部笔记 / 收藏 / 最近删除
          Column() {
            this.drawerQuickRow(0)
            Divider()
              .color($r('app.color.design_divider'))
              .margin({ left: 46, right: 12 })
            this.drawerQuickRow(1)
            Divider()
              .color($r('app.color.design_divider'))
              .margin({ left: 46, right: 12 })
            this.drawerQuickRow(2)
          }
          .width('100%')
          .padding(6)
          .borderRadius(18)
          .backgroundColor($r('app.color.design_surface_solid'))
          .border({ width: 1, color: $r('app.color.design_stroke') })

          // 文件夹目录树
          Column({ space: 8 }) {
            Row() {
              Text($r('app.string.drawer_folders'))
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.design_text_secondary'))
                .layoutWeight(1)
              Text(`${this.drawerFolders.length}`)
                .fontSize(11)
                .fontColor($r('app.color.design_text_secondary'))
            }
            .width('100%')
            .padding({ left: 4, right: 4 })

            Column({ space: 2 }) {
              if (this.drawerFolders.length === 0) {
                Text($r('app.string.drawer_empty_folders'))
                  .fontSize(12.5)
                  .fontColor($r('app.color.design_text_secondary'))
                  .width('100%')
                  .padding({ top: 18, bottom: 18, left: 12, right: 12 })
                  .textAlign(TextAlign.Center)
              } else {
                ForEach(this.drawerFolders, (folder: DrawerFolderItem) => {
                  this.drawerFolderRow(folder)
                }, (folder: DrawerFolderItem) =>
                  `${folder.path}_${folder.noteCount}_${folder.attachmentCount}_${this.isDrawerDirExpanded(folder.path)}_${this.filesSegment === 0 && this.currentFolderPath === folder.path}`)
              }
            }
            .width('100%')
            .padding(6)
            .borderRadius(18)
            .backgroundColor($r('app.color.design_surface_solid'))
            .border({ width: 1, color: $r('app.color.design_stroke') })
          }
          .width('100%')
        }
        .width('100%')
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .margin({ bottom: 2 })

      // 抽屉底部操作：新建文件夹
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.plus'))
          .fontSize(16)
          .fontColor([$r('app.color.design_accent')])
          .width(18)
          .height(18)
        Text($r('app.string.drawer_new_folder'))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.design_accent'))
      }
      .width('100%')
      .height(44)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .borderRadius(22)
      .backgroundColor($r('app.color.design_accent_weak'))
      .border({ width: 1, color: $r('app.color.design_stroke') })
      .onClick(() => {
        this.vm.pendingFolderPrefix = '';
        this.openHomeDialog(DesignDialogKind.NEW_FOLDER, '');
      })
    }
    .width(this.drawerWidthVp)
    .height('100%')
    .padding({
      top: this.topInset + 10,
      bottom: Math.max(this.bottomInset, 14) + 10,
      left: 14,
      right: 14
    })
    .backgroundColor($r('app.color.design_bg'))
    .border({ width: { right: 1 }, color: $r('app.color.design_divider') })
    .translate({ x: -24 * (1 - this.drawerProgress) })
    .opacity(0.4 + 0.6 * this.drawerProgress)
    .hitTestBehavior(this.showFolderDrawer ? HitTestMode.Default : HitTestMode.None)
  }

  /** 抽屉顶部的智能筛选行（kind: 0 全部笔记 / 1 收藏 / 2 最近删除，直接读取响应式状态）。 */
  @Builder
  drawerQuickRow(kind: number) {
    Row({ space: 10 }) {
      Stack() {
        SymbolGlyph(this.drawerQuickIcon(kind))
          .fontSize(16)
          .fontColor([this.drawerQuickSelected(kind) ?
            $r('app.color.design_accent') : $r('app.color.design_text_secondary')])
          .width(18)
          .height(18)
      }
      .width(30)
      .height(30)
      .borderRadius(9)
      .backgroundColor(this.drawerQuickSelected(kind) ?
        $r('app.color.design_accent_weak') : $r('app.color.design_elevated'))

      Text(this.drawerQuickLabel(kind))
        .fontSize(14.5)
        .fontWeight(this.drawerQuickSelected(kind) ? FontWeight.Bold : FontWeight.Medium)
        .fontColor($r('app.color.design_text_primary'))
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      if (kind !== 2) {
        Text(`${kind === 0 ? this.allMarkdownCount : this.vm.bookmarks.length}`)
          .fontSize(12)
          .fontWeight(this.drawerQuickSelected(kind) ? FontWeight.Bold : FontWeight.Normal)
          .fontColor(this.drawerQuickSelected(kind) ?
            $r('app.color.design_accent') : $r('app.color.design_text_secondary'))
      } else {
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(13)
          .fontColor([$r('app.color.design_text_secondary')])
          .width(16)
          .height(16)
          .opacity(0.6)
      }
    }
    .width('100%')
    .height(44)
    .padding({ left: 8, right: 10 })
    .borderRadius(12)
    .backgroundColor(this.drawerQuickSelected(kind) ?
      $r('app.color.design_accent_weak') : Color.Transparent)
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.onDrawerQuickTap(kind);
    })
  }

  private drawerQuickIcon(kind: number): Resource {
    if (kind === 1) {
      return $r('sys.symbol.star_fill');
    }
    if (kind === 2) {
      return $r('sys.symbol.trash');
    }
    return $r('sys.symbol.doc_plaintext');
  }

  private drawerQuickLabel(kind: number): Resource {
    if (kind === 1) {
      return $r('app.string.drawer_bookmarks');
    }
    if (kind === 2) {
      return $r('app.string.drawer_trash');
    }
    return $r('app.string.drawer_all_notes');
  }

  private drawerQuickSelected(kind: number): boolean {
    if (kind === 0) {
      return this.filesSegment === 0 && this.currentFolderPath.length === 0;
    }
    if (kind === 1) {
      return this.filesSegment === 1;
    }
    return false;
  }

  private onDrawerQuickTap(kind: number): void {
    if (kind === 0) {
      this.selectFolderFilter('');
      return;
    }
    if (kind === 1) {
      this.closeFolderDrawer();
      this.changeTab(0);
      this.selectFilesSegment(1);
      return;
    }
    this.closeFolderDrawer();
    this.showHomeTrashSheet = true;
  }

  /** 抽屉内的文件夹条目（支持展开子目录、选中筛选、长按或右侧更多操作）。 */
  @Builder
  drawerFolderRow(folder: DrawerFolderItem) {
    Row({ space: 6 }) {
      if (folder.hasChildren) {
        Stack() {
          SymbolGlyph(this.isDrawerDirExpanded(folder.path) ?
            $r('sys.symbol.chevron_down') : $r('sys.symbol.chevron_right'))
            .fontSize(13)
            .fontColor([$r('app.color.design_text_secondary')])
            .width(16)
            .height(16)
        }
        .width(22)
        .height(28)
        .alignContent(Alignment.Center)
        .onClick(() => {
          this.toggleDrawerDir(folder.path);
        })
      } else {
        Row()
          .width(22)
      }

      Stack() {
        SymbolGlyph($r('sys.symbol.folder'))
          .fontSize(15)
          .fontColor([noteTintFg(folder.path)])
          .width(16)
          .height(16)
      }
      .width(28)
      .height(28)
      .borderRadius(8)
      .backgroundColor(noteTintPill(folder.path))

      Text(folder.name)
        .fontSize(14.5)
        .fontWeight(this.filesSegment === 0 && this.currentFolderPath === folder.path ?
          FontWeight.Bold : FontWeight.Medium)
        .fontColor($r('app.color.design_text_primary'))
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      Text(`${folder.noteCount + folder.attachmentCount}`)
        .fontSize(12)
        .fontColor(this.filesSegment === 0 && this.currentFolderPath === folder.path ?
          noteTintFg(folder.path) : $r('app.color.design_text_secondary'))

      this.itemMoreButton(folder.path, true, noteTintFg(folder.path), true)
    }
    .width('100%')
    .height(44)
    .padding({ left: 6 + folder.depth * 14, right: 6 })
    .borderRadius(12)
    .backgroundColor(this.filesSegment === 0 && this.currentFolderPath === folder.path ?
      noteTintBg(folder.path) : Color.Transparent)
    .border({
      width: 0.8,
      color: this.filesSegment === 0 && this.currentFolderPath === folder.path ?
        noteTintPill(folder.path) : Color.Transparent
    })
    .alignItems(VerticalAlign.Center)
    .gestureModifier(this.longPressFor(folder.path, true))
    .onMouse((event: MouseEvent): void => {
      if (event.button === MouseButton.Right && event.action === MouseAction.Press) {
        this.openItemMenu(folder.path, true, event.windowX, event.windowY);
      }
    })
    .onClick(() => {
      this.handleCardTap(() => {
        this.selectFolderFilter(folder.path);
      });
    })
  }

  /**
   * 首页内容：三页签横滑 + 导航 + FAB 气泡菜单浮层。
   * 宽屏（≥600vp，PC/平板横屏）：左侧 navigation rail + 右侧页面区；
   * 窄屏：底部悬浮毛玻璃胶囊栏（原有形态不变）。
   */
  @Builder
  homeContent() {
    Stack({ alignContent: Alignment.Bottom }) {
      if (this.isWide) {
        Row() {
          this.railBar()

          Column() {
            this.homeSwiper()
          }
          .layoutWeight(1)
          .height('100%')
        }
        .width('100%')
        .height('100%')
      } else {
        // 内容区：笔记 / 搜索 / 更多 三个页面横滑
        this.homeSwiper()

        // 底部悬浮分离式毛玻璃胶囊 + 毛玻璃 FAB
        this.bottomBar()
      }
    }
    .width('100%')
    .height('100%')
  }

  /** 首页三页签横滑容器（宽窄形态共用）。 */
  @Builder
  homeSwiper() {
    Swiper(this.swiperController) {
      this.filesPage()
      this.searchPage()
      this.morePage()
    }
    .index(this.homeInitialTabIndex)
    .width('100%')
    .height('100%')
    .indicator(false)
    .loop(false)
    .effectMode(EdgeEffect.None)
    .disableSwipe(this.showFolderDrawer || this.drawerDragDeltaVp !== 0)
    .onGestureSwipe((_index: number, extraInfo: SwiperAnimationEvent) => {
      // 手势滑动：滑块实时跟手并轻微收缩
      this.swipeOffsetVp = extraInfo.currentOffset;
      this.indicatorScale = 0.92;
    })
    .onAnimationStart((_index: number, targetIndex: number, _extraInfo: SwiperAnimationEvent) => {
      // 松手/点击页签：滑块弹性归位
      this.springIndicatorTo(targetIndex);
    })
    .onChange((index: number) => {
      if (index !== this.currentTabIndex) {
        this.springIndicatorTo(index);
      }
    })
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      this.swiperWidthVp = Number(newArea.width);
    })
  }

  // ==================== 宽屏 navigation rail ====================

  /** 宽屏左侧导航栏：页签组垂直居中 + 紫色高亮无圆框 + 底部收敛 FAB。 */
  @Builder
  railBar() {
    Column() {
      // 上弹性留白：使页签组在大屏侧栏内垂直居中
      Blank()
        .constraintSize({ minHeight: 12 })

      Column({ space: 24 }) {
        ForEach(this.tabDefs, (tab: DesignTabDef, index: number) => {
          Column({ space: 4 }) {
            SymbolGlyph(tab.symbol)
              .fontSize(24)
              .fontColor([index === this.currentTabIndex ?
                $r('app.color.design_accent') : $r('app.color.design_text_secondary')])
              .width(24)
              .height(24)
            Text(tab.label)
              .fontSize(11)
              .fontWeight(index === this.currentTabIndex ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(index === this.currentTabIndex ?
                $r('app.color.design_accent') : $r('app.color.design_text_secondary'))
          }
          .justifyContent(FlexAlign.Center)
          .width(RAIL_ITEM_VP)
          .height(RAIL_ITEM_VP)
          .borderRadius(16)
          .hoverEffect(HoverEffect.Highlight)
          .onClick(() => {
            this.changeTab(index);
          })
        }, (tab: DesignTabDef) => tab.keyId)
      }
      .alignItems(HorizontalAlign.Center)

      // 下弹性留白：FAB 沉底，与居中页签保持呼吸空间
      Blank()
        .constraintSize({ minHeight: 16 })

      this.fabButton(RAIL_FAB_VP)
    }
    .width(this.widthBp === Breakpoints.LG ? RAIL_WIDTH_VP : 64)
    .height('100%')
    .alignItems(HorizontalAlign.Center)
    .padding({ top: this.topInset + 8, bottom: this.bottomInset + 16, left: this.widthBp === Breakpoints.LG ? 12 : 4, right: this.widthBp === Breakpoints.LG ? 12 : 4 })
    .backgroundColor($r('app.color.design_glass_bg'))
    .border({ width: { right: 0.5 }, color: $r('app.color.design_stroke') })
  }

  // ==================== 底部悬浮毛玻璃栏 ====================

  @Builder
  bottomBar() {
    Row({ space: BAR_GAP_VP }) {
      // 左：胶囊导航（常规级系统模糊 + 明亮玻璃滑块指示器 + 紫韵选中态与 railBar 统一）
      Stack() {
        // 滑块指示器：跟随手势偏移，松手弹性归位
        Stack() {
        }
        .width(SLIDER_WIDTH_VP)
        .height(SLIDER_HEIGHT_VP)
        .borderRadius(SLIDER_RADIUS_VP)
        .backgroundColor($r('app.color.design_glass_pill'))
        .border({ width: 1, color: $r('app.color.design_glass_stroke') })
        .shadow({ radius: 10, color: $r('app.color.design_shadow'), offsetY: 2 })
        .position({ x: this.sliderXVp, y: (CAPSULE_HEIGHT_VP - SLIDER_HEIGHT_VP) / 2 })
        .scale({ x: this.indicatorScale, y: this.indicatorScale })

        // 页签单元
        Row() {
          ForEach(this.tabDefs, (tab: DesignTabDef, index: number) => {
            Column({ space: 2 }) {
              SymbolGlyph(tab.symbol)
                .fontSize(22)
                .fontColor([index === this.currentTabIndex ?
                  $r('app.color.design_accent') : $r('app.color.design_text_secondary')])
                .width(24)
                .height(24)
              Text(tab.label)
                .fontSize(10)
                .fontWeight(index === this.currentTabIndex ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(index === this.currentTabIndex ?
                  $r('app.color.design_accent') : $r('app.color.design_text_secondary'))
            }
            .justifyContent(FlexAlign.Center)
            .layoutWeight(1)
            .height('100%')
            .onClick(() => {
              this.changeTab(index);
            })
          }, (tab: DesignTabDef) => tab.keyId)
        }
        .width('100%')
        .height('100%')
      }
      .layoutWeight(1)
      .height(CAPSULE_HEIGHT_VP)
      .backgroundColor($r('app.color.design_glass_bg'))
      .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR)
      .borderRadius(CAPSULE_HEIGHT_VP / 2)
      .border({ width: 1, color: $r('app.color.design_glass_stroke') })
      .shadow({ radius: 28, color: $r('app.color.design_shadow'), offsetY: 10 })
      .onAreaChange((_oldArea: Area, newArea: Area) => {
        this.capsuleWidthVp = Number(newArea.width);
      })

      // 右：毛玻璃悬浮 FAB（短按快速闪念笔记 / 长按气泡菜单）
      this.fabButton(FAB_SIZE_VP)
    }
    .width('100%')
    .padding({ left: BAR_SIDE_VP, right: BAR_SIDE_VP })
    .margin({ bottom: BAR_BOTTOM_VP + this.bottomInset })
  }

  /** 毛玻璃悬浮 FAB（短按快速闪念笔记 / 长按或右键弹系统气泡菜单）：窄屏底栏与宽屏 rail 共用。 */
  @Builder
  fabButton(sizeVp: number) {
    Stack() {
      SymbolGlyph($r('sys.symbol.plus'))
        .fontSize(sizeVp >= 56 ? 26 : 22)
        .fontColor([$r('app.color.design_text_primary')])
        .width(sizeVp >= 56 ? 26 : 22)
        .height(sizeVp >= 56 ? 26 : 22)
    }
    .width(sizeVp)
    .height(sizeVp)
    .borderRadius(sizeVp / 2)
    .backgroundColor($r('app.color.design_glass_bg'))
    .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR)
    .border({ width: 1, color: $r('app.color.design_glass_stroke') })
    .shadow({
      radius: sizeVp >= 56 ? 28 : 16,
      color: $r('app.color.design_shadow'),
      offsetY: sizeVp >= 56 ? 10 : 5
    })
    .hoverEffect(HoverEffect.Scale)
    .accessibilityText($r('app.string.action_new_note'))
    .onClick(() => {
      if (this.vm.vaults.length === 0) {
        this.openCreateVaultDialog(false);
        return;
      }
      this.createNoteAndJump();
    })
    // 系统 ContextMenu（旧签名 + ResponseType.LongPress 才有内建长按/右键触发；
    // isShow 双向绑定重载是纯状态驱动、不响应长按，实测踩坑）。
    // 长按时长为系统默认（与其他系统菜单一致）；菜单关闭与外部点击由系统托管。
    .bindContextMenu(this.fabMenuBuilder(), ResponseType.LongPress, {
      placement: Placement.Top
    })
  }

  // ==================== 笔记页 ====================

  @Builder
  filesPage() {
    HdsNavigation() {
      // 内层子页签 Swiper（笔记 ↔ 收藏）：SELF_FIRST 保证先划完顶部子页签，再向右滑无缝切到底栏「搜索」
      // 分段内容自带 List/Grid 虚拟滚动容器，经 bindToScrollable 驱动官方沉浸光感渐进模糊
      Swiper(this.filesSubSwiperController) {
        this.notesSegmentContent()
        this.bookmarkSegmentContent()
      }
      .index(this.homeInitialSubTab)
      .width('100%')
      .height('100%')
      .indicator(false)
      .loop(false)
      .effectMode(EdgeEffect.None)
      .nestedScroll(SwiperNestedScrollMode.SELF_FIRST)
      .disableSwipe(this.showFolderDrawer || this.drawerDragDeltaVp !== 0)
      .onAnimationStart((_index: number, targetIndex: number, _extraInfo: SwiperAnimationEvent) => {
        if (targetIndex !== this.filesSegment) {
          this.filesSegment = targetIndex;
          this.homeInitialSubTab = targetIndex;
        }
      })
      .onChange((index: number) => {
        if (index !== this.filesSegment) {
          this.filesSegment = index;
          this.homeInitialSubTab = index;
        }
      })
    }
    .mode(NavigationMode.Stack)
    .titleMode(HdsNavigationTitleMode.MINI)
    .hideBackButton(false)
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.design_bg'))
    // 顶栏动态模糊为单例状态，按最后滚动事件驱动：只绑定当前活动分段，避免隐藏分段停留
    // 中途的旧偏移让顶栏模糊常驻（2026-12-13 真机：滚动笔记后切收藏，「排序」行常驻模糊）。
    .bindToScrollable(this.filesSegment === 0 ? [this.filesScroller, this.notesGridScroller] :
      [this.bookmarksScroller, this.bookmarksGridScroller])
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
    .systemBarStyle(
      { statusBarContentColor: ImmersiveChrome.statusBarContentColor(this.isDarkMode) },
      { statusBarContentColor: ImmersiveChrome.statusBarContentColor(this.isDarkMode) }
    )
    .titleBar({
      avoidLayoutSafeArea: true,
      enableComponentSafeArea: false,
      padding: {
        start: LengthMetrics.vp(BAR_SIDE_VP),
        end: LengthMetrics.vp(BAR_SIDE_VP + this.navBarDecorAvoidVp)
      },
      content: {
        backIcon: {
          icon: $r('app.media.ic_menu_staggered'),
          label: $r('app.string.drawer_open_a11y'),
          action: (): void => {
            this.openFolderDrawer();
          }
        },
        title: {
          mainTitle: this.currentFolderPath.length > 0 ?
            this.folderLeafName(this.currentFolderPath) : this.vm.currentVault.name,
          subTitle: this.currentFolderPath.length > 0 ?
            `${this.vm.currentVault.name} · ${this.scopedNotes.length}` :
            $r('app.string.drawer_note_count', this.scopedNotes.length)
        },
        menu: {
          value: [
            {
              content: {
                icon: $r('sys.symbol.calendar'),
                label: $r('app.string.design_more_daily'),
                isEnabled: true,
                action: (): void => {
                  this.openDailyAndJump();
                }
              }
            },
            {
              content: {
                icon: this.filesViewMode === 1 ? $r('sys.symbol.clock') :
                  (this.filesViewMode === 2 ? $r('sys.symbol.square_grid_2x2') : $r('sys.symbol.list_bullet')),
                label: $r('app.string.files_view_mode_a11y'),
                isEnabled: true,
                action: (): void => {
                  this.cycleFilesViewMode();
                }
              }
            }
          ]
        },
        bottomBuilder: {
          builder: (): void => {
            this.filesSegmentBar();
          },
          height: 52,
          showType: BottomBuilderShowType.DIRECTLY_SHOW
        },
        divider: {
          showType: DividerShowType.OFF
        }
      },
      style: {
        originalStyle: this.createImmersiveTitleBarStyle(false),
        scrollEffectStyle: this.createImmersiveTitleBarStyle(true),
        scrollEffectOpts: ImmersiveChrome.scrollEffectOpts(),
        systemMaterialEffect: ImmersiveChrome.systemMaterialEffect()
      }
    })
    .parallelGesture(
      PanGesture({ fingers: 1, direction: PanDirection.Right, distance: 14 })
        .tag('drawer_open_pan')
        .onActionUpdate((event: GestureEvent) => {
          const delta: number | null = DrawerGestureHelper.computeOpenDragDelta(
            event.offsetX, event.offsetY, this.drawerWidthVp, this.showFolderDrawer);
          if (delta !== null) { this.drawerDragDeltaVp = delta; }
        })
        .onActionEnd((event: GestureEvent) => {
          if (this.showFolderDrawer) { this.drawerDragDeltaVp = 0; return; }
          if (DrawerGestureHelper.shouldOpenAfterOpenPan(event.offsetX, event.velocityX)) { this.openFolderDrawer(); }
          else { this.closeFolderDrawer(); }
        })
        .onActionCancel(() => {
          if (!this.showFolderDrawer) {
            this.closeFolderDrawer();
          }
        })
    )
    .onGestureJudgeBegin((gestureInfo: GestureInfo, event: BaseGestureEvent): GestureJudgeResult => {
      if (gestureInfo.tag === 'drawer_open_pan') {
        if (this.vm.vaults.length === 0 || this.currentTabIndex !== 0 ||
          this.filesSegment !== 0 || this.showFolderDrawer) {
          return GestureJudgeResult.REJECT;
        }
        if (event.fingerList.length > 0 && event.fingerList[0].globalX < 24) {
          return GestureJudgeResult.REJECT;
        }
      }
      return GestureJudgeResult.CONTINUE;
    })
  }

  /** 笔记页双子页签官方 TabSegmentButtonV2（配合 UIMaterial.state=enable 呈现沉浸光感液态玻璃）。 */
  @Builder
  filesSegmentBar() {
    Row() {
      TabSegmentButtonV2({
        items: this.filesSegmentItems,
        selectedIndex: this.filesSegment,
        onItemClicked: (index: number): void => {
          this.selectFilesSegment(index);
        },
        enableStateAnimation: true
      })
        .width('100%')
    }
    .width('100%')
    .height(52)
    .padding({ left: BAR_SIDE_VP, right: BAR_SIDE_VP })
    .alignItems(VerticalAlign.Center)
  }

  private selectFilesSegment(seg: number): void {
    const clamped: number = Math.max(0, Math.min(1, seg));
    if (this.vm.vaults.length > 0) {
      this.filesSubSwiperController.changeIndex(clamped, true);
    }
    this.filesSegment = clamped;
    this.homeInitialSubTab = clamped;
    if (clamped === 0) {
      this.filesScroller.scrollEdge(Edge.Top);
      this.notesGridScroller.scrollEdge(Edge.Top);
    } else {
      this.bookmarksScroller.scrollEdge(Edge.Top);
      this.bookmarksGridScroller.scrollEdge(Edge.Top);
    }
  }

  /** 笔记排序切换胶囊行（默认 / 最近修改 / 文件名）。 */
  @Builder
  filesSortChips() {
    Row({ space: 6 }) {
      Text($r('app.string.files_sort_label'))
        .fontSize(11)
        .fontColor($r('app.color.design_text_secondary'))
      this.sortChip(0, $r('app.string.files_sort_default'))
      this.sortChip(1, $r('app.string.files_sort_mtime'))
      this.sortChip(2, $r('app.string.files_sort_name'))
    }
    .alignItems(VerticalAlign.Center)
  }

  /** 单个排序芯片（轻量化文字标签态；时间/文件名再次点击切换升降序）。 */
  @Builder
  sortChip(mode: number, label: Resource) {
    Row({ space: 2 }) {
      Text(label)
        .fontSize(11)
        .fontWeight(NoteSortPrefs.isChipSelected(this.filesSortMode, mode) ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(NoteSortPrefs.isChipSelected(this.filesSortMode, mode) ? $r('app.color.design_accent') : $r('app.color.design_text_secondary'))
      if (NoteSortPrefs.directionIndicator(this.filesSortMode, mode) !== NoteSortPrefs.DIR_NONE) {
        Text(NoteSortPrefs.directionIndicator(this.filesSortMode, mode) === NoteSortPrefs.DIR_DESC
          ? $r('app.string.sort_dir_desc') : $r('app.string.sort_dir_asc'))
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.design_accent'))
      }
    }
    .padding({ left: 8, right: 8, top: 4, bottom: 4 })
    .borderRadius(10)
    .backgroundColor(NoteSortPrefs.isChipSelected(this.filesSortMode, mode) ? $r('app.color.design_accent_weak') : Color.Transparent)
    .onClick(() => {
      const next: number = NoteSortPrefs.nextMode(this.filesSortMode, mode);
      if (next === this.filesSortMode) { return; }
      DesignMotion.animateMicro(this.getUIContext(), () => { this.filesSortMode = next; });
      NoteSortPrefs.saveFromContext(this.getUIContext().getHostContext(), next);
    })
  }

  /** 文件页工具行（随列表/宫格一起滚入顶栏玻璃之下，不占固定视觉空间）。 */
  @Builder
  filesToolbarRow() {
    Flex({
      wrap: FlexWrap.Wrap,
      justifyContent: this.currentFolderPath.length > 0 ? FlexAlign.SpaceBetween : FlexAlign.End,
      alignItems: ItemAlign.Center
    }) {
      if (this.currentFolderPath.length > 0) {
        Row({ space: 5 }) {
          SymbolGlyph($r('sys.symbol.folder'))
            .fontSize(13)
            .fontColor([noteTintFg(this.currentFolderPath)])
            .width(14)
            .height(14)
          Text(this.folderLeafName(this.currentFolderPath))
            .fontSize(11.5)
            .fontWeight(FontWeight.Medium)
            .fontColor(noteTintFg(this.currentFolderPath))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1)
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(12)
            .fontColor([noteTintFg(this.currentFolderPath)])
            .width(14)
            .height(14)
        }
        .padding({ left: 9, right: 8, top: 4, bottom: 4 })
        .borderRadius(12)
        .backgroundColor(noteTintPill(this.currentFolderPath))
        .constraintSize({ maxWidth: '100%' })
        .margin({ right: 8, top: 2, bottom: 2 })
        .onClick(() => {
          this.selectFolderFilter('');
        })
      }
      Row() {
        this.filesSortChips()
      }
      .margin({ top: 2, bottom: 2 })
    }
    .width('100%')
    .padding({ top: 2, bottom: 4 })
  }

  @Builder pullSyncHeader() { Column().width(1).height(0) }
  @Builder pullSyncPill() { PullSyncIndicator({ topPadVp: this.filesContentTopPadVp, status: this.pullStatus, lastSyncAt: this.syncVm.status.lastSyncAt, configured: this.syncVm.serverUrl.trim().length > 0, onDwellChange: (active: boolean): void => { this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, (): void => { this.pullDwell = active; }); } }) }
  private triggerPullSync(): void {
    const now: number = Date.now();
    this.pullRefreshing = true;
    if (this.syncVm.serverUrl.trim().length === 0) {
      setTimeout((): void => { this.pullRefreshing = false; }, 300);
      if (now - this.lastPullAt > 5000) {
        this.lastPullAt = now;
        this.toast($r('app.string.sync_pull_not_configured'));
      }
      return;
    }
    const minWait: Promise<void> = new Promise<void>((resolve): void => { setTimeout((): void => { resolve(); }, 450); });
    const didRun: boolean = now - this.lastPullAt >= 1200;
    const job: Promise<void> = didRun ? (() => { this.lastPullAt = now; return this.syncVm.runSync(this.vm.currentVault, false, true); })() : Promise.resolve();
    Promise.all([job, minWait]).then((): void => {
      this.pullRefreshing = false;
      if (didRun && this.syncVm.status.state === SyncState.FAILED) { this.toast($r('app.string.sync_pull_error_hint')); }
    }).catch((): void => { this.pullRefreshing = false; });
  }
  /** 分段 0：笔记与目录附件视图。列表/时间线走 List+Repeat 虚拟滚动，书架宫格走 Grid+Repeat，均穿透滚动至顶栏下方；下拉触发 WebDAV 同步。 */
  @Builder notesSegmentContent() {
    Stack({ alignContent: Alignment.Top }) {
    Refresh({ refreshing: this.pullRefreshing, builder: this.pullSyncHeader() }) {
      Column() {
      if (this.scopedNotes.length === 0 && this.scopedAttachments.length === 0) {
        Scroll(this.filesScroller) {
          Column() {
            if (this.currentFolderPath.length > 0) { this.filesToolbarRow() }
            Text(this.currentFolderPath.length > 0 ? $r('app.string.files_folder_empty') : $r('app.string.design_files_empty'))
              .fontSize(13).fontColor($r('app.color.design_text_secondary')).width('100%').padding({ top: 36, bottom: 36, left: 20, right: 20 }).textAlign(TextAlign.Center)
          }.width('100%').padding({ left: BAR_SIDE_VP, right: BAR_SIDE_VP, top: this.filesContentTopPadVp, bottom: this.listBottomInsetVp })
        }.width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
      } else if (this.scopedNotes.length === 0) {
        List({ space: 10, scroller: this.filesScroller }) {
          ListItem() {
            this.filesToolbarRow()
          }.padding({ top: this.filesContentTopPadVp })
          ForEach(this.scopedAttachments, (att: VaultAttachmentItem) => {
            ListItem() {
              this.attachmentItemCard(att)
            }
          }, (att: VaultAttachmentItem): string => `att_only_${att.path}`)
        }
        .cachedCount(6)
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .contentEndOffset(this.listBottomInsetVp)
        .padding({ left: BAR_SIDE_VP, right: BAR_SIDE_VP })
      } else if (this.filesViewMode === 2) {
        this.bookshelfGridView(this.currentFolderPath.length === 0, false)
      } else {
        List({ space: 10, scroller: this.filesScroller }) {
          ListItem() {
            Column() {
              this.filesToolbarRow()
              this.homeNoticeBanners()
              if (this.scopedNotes.length > 0) {
                SearchResultHeader({
                  countLabel: $r('app.string.design_tab_files'), selecting: this.listSelecting,
                  selectedCount: this.listSelected.length, totalCount: this.scopedNotes.length, hasResults: true,
                  onStartSelect: (): void => { this.listSelecting = true; this.listSelected = []; },
                  onCancel: (): void => { this.exitListSelection(); },
                  onSelectAll: (): void => { this.listSelected = SelectionUtil.selectAll(MultiSelectActions.listPaths(this.scopedNotes), this.listSelected); },
                  onMove: (): void => { this.moveListSelection(); },
                  onTrash: (): void => { this.trashListSelection(); }
                })
              }
            }
            .width('100%')
          }.padding({ top: this.filesContentTopPadVp })
          Repeat<RecentNoteItem>(this.scopedNotes)
            .virtualScroll({ totalCount: this.scopedNotes.length })
            .key((item: RecentNoteItem, _index: number) => this.filesViewMode === 1 ?
              `tl_${this.vm.dayKey}_${this.currentFolderPath}_${this.filesSortMode}_${item.path}_${this.vm.mtimeByPath.get(item.path) ?? 0}_${item.openedAt}_${this.isWide && this.vm.selectedPath === item.path ? 1 : 0}` :
              `note_${this.vm.dayKey}_${this.currentFolderPath}_${this.filesSortMode}_${item.path}_${this.vm.mtimeByPath.get(item.path) ?? 0}_${item.openedAt}_${this.isWide && this.vm.selectedPath === item.path ? 1 : 0}`)
            .templateId((_item: RecentNoteItem, _index: number): string =>
              this.filesViewMode === 1 ? 'timeline' : '')
            .each((ri: RepeatItem<RecentNoteItem>) => {
              ListItem() {
                HomeRecentNoteCard({
                  item: ri.item, mtimeSec: this.vm.mtimeByPath.get(ri.item.path) ?? 0, dayKey: this.vm.dayKey,
                  bookmarked: this.vm.isBookmarked(ri.item.path),
                  selected: this.isWide && this.vm.selectedPath === ri.item.path,
                  dailyNoteFolder: this.vm.dailyNoteFolder,
                  selectionMode: this.listSelecting,
                  checked: this.listSelected.includes(ri.item.path),
                  onOpen: (p: string): void => { this.openHomeNoteCardOrToggle(p); },
                  onMore: (p: string, x: number, y: number): void => { this.openHomeNoteMore(p, x, y); },
                  onLongPress: (p: string, d: boolean, x: number, y: number): void => { this.triggerCardLongPress(p, d, x, y); },
                  onRightClick: (p: string, d: boolean, x: number, y: number): void => { this.openItemMenu(p, d, x, y); },
                  onLongPressEnd: (): void => { this.scheduleClearLongPressConsumed(); }
                })
              }
            })
            .template('timeline', (ri: RepeatItem<RecentNoteItem>) => {
              ListItem() {
                HomeTimelineNoteRow({
                  item: ri.item, mtimeSec: this.vm.mtimeByPath.get(ri.item.path) ?? 0, dayKey: this.vm.dayKey,
                  index: ri.index,
                  bookmarked: this.vm.isBookmarked(ri.item.path),
                  selected: this.isWide && this.vm.selectedPath === ri.item.path,
                  onOpen: (p: string): void => { this.openHomeNoteCard(p); },
                  onToggleBookmark: (p: string): void => { this.toggleHomeBookmarkCard(p); },
                  onMore: (p: string, x: number, y: number): void => { this.openHomeNoteMore(p, x, y); },
                  onLongPress: (p: string, d: boolean, x: number, y: number): void => { this.triggerCardLongPress(p, d, x, y); },
                  onRightClick: (p: string, d: boolean, x: number, y: number): void => { this.openItemMenu(p, d, x, y); },
                  onLongPressEnd: (): void => { this.scheduleClearLongPressConsumed(); }
                })
              }
            })
          if (this.scopedAttachments.length > 0) {
            ListItem() {
              Text($r('app.string.files_attachments_heading'))
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.design_text_secondary'))
                .padding({ left: 4, top: 8, bottom: 2 })
            }
            ForEach(this.scopedAttachments, (att: VaultAttachmentItem) => {
              ListItem() {
                this.attachmentItemCard(att)
              }
            }, (att: VaultAttachmentItem): string => `att_${att.path}`)
          }
        }
        .cachedCount(6)
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .contentEndOffset(this.listBottomInsetVp)
        .padding({ left: BAR_SIDE_VP, right: BAR_SIDE_VP })
      }
      }.width('100%').height('100%').translate({ y: this.pullDwell ? 40 : 0 })
    }
    .refreshOffset(42).pullToRefresh(true).onStateChange((state: RefreshStatus): void => { this.pullStatus = state; }).onRefreshing((): void => { this.triggerPullSync(); }).width('100%').height('100%')
    this.pullSyncPill()
    }.width('100%').height('100%')
  }

  /** 收藏分段工具行（随列表/宫格一起滚入顶栏玻璃之下）。 */
  @Builder
  bookmarksToolbarRow() {
    Row() {
      Blank()
      this.filesSortChips()
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ top: 2, bottom: 4 })
  }

  /** 分段 1：星标收藏笔记视图（与笔记分段同构，懒加载且穿透滚动至顶栏下方）。 */
  @Builder bookmarkSegmentContent() {
    Stack({ alignContent: Alignment.Top }) {
    Refresh({ refreshing: this.pullRefreshing, builder: this.pullSyncHeader() }) {
      Column() {
      if (this.vm.bookmarks.length === 0) {
        Scroll(this.bookmarksScroller) {
          Column() {
            Text($r('app.string.files_bookmarks_empty')).fontSize(13).fontColor($r('app.color.design_text_secondary')).width('100%').padding({ top: 36, bottom: 36, left: 20, right: 20 }).textAlign(TextAlign.Center)
          }.width('100%').padding({ left: BAR_SIDE_VP, right: BAR_SIDE_VP, top: this.filesContentTopPadVp, bottom: this.listBottomInsetVp })
        }.width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
      } else if (this.filesViewMode === 2) {
        this.bookshelfGridView(false, true)
      } else {
        List({ space: 10, scroller: this.bookmarksScroller }) {
          ListItem() {
            this.bookmarksToolbarRow()
          }.padding({ top: this.filesContentTopPadVp })
          Repeat<RecentNoteItem>(this.bookmarkNotes)
            .virtualScroll({ totalCount: this.bookmarkNotes.length })
            .key((item: RecentNoteItem, _index: number) => this.filesViewMode === 1 ?
              `bmtl_${this.vm.dayKey}_${this.filesSortMode}_${item.path}_${this.vm.mtimeByPath.get(item.path) ?? 0}_${item.openedAt}_${this.isWide && this.vm.selectedPath === item.path ? 1 : 0}` :
              `bm_${this.vm.dayKey}_${this.filesSortMode}_${item.path}_${this.vm.mtimeByPath.get(item.path) ?? 0}_${item.openedAt}_${this.isWide && this.vm.selectedPath === item.path ? 1 : 0}`)
            .templateId((_item: RecentNoteItem, _index: number): string =>
              this.filesViewMode === 1 ? 'timeline' : '')
            .each((ri: RepeatItem<RecentNoteItem>) => {
              ListItem() {
                HomeBookmarkNoteCard({
                  item: ri.item, mtimeSec: this.vm.mtimeByPath.get(ri.item.path) ?? 0, dayKey: this.vm.dayKey,
                  selected: this.isWide && this.vm.selectedPath === ri.item.path,
                  onOpen: (p: string): void => { this.openHomeNoteCard(p); },
                  onToggleBookmark: (p: string): void => { this.toggleHomeBookmarkCard(p); },
                  onMore: (p: string, x: number, y: number): void => { this.openHomeNoteMore(p, x, y); },
                  onLongPress: (p: string, d: boolean, x: number, y: number): void => { this.triggerCardLongPress(p, d, x, y); },
                  onRightClick: (p: string, d: boolean, x: number, y: number): void => { this.openItemMenu(p, d, x, y); },
                  onLongPressEnd: (): void => { this.scheduleClearLongPressConsumed(); }
                })
              }
            })
            .template('timeline', (ri: RepeatItem<RecentNoteItem>) => {
              ListItem() {
                HomeTimelineNoteRow({
                  item: ri.item, mtimeSec: this.vm.mtimeByPath.get(ri.item.path) ?? 0, dayKey: this.vm.dayKey,
                  index: ri.index,
                  bookmarked: this.vm.isBookmarked(ri.item.path),
                  selected: this.isWide && this.vm.selectedPath === ri.item.path,
                  onOpen: (p: string): void => { this.openHomeNoteCard(p); },
                  onToggleBookmark: (p: string): void => { this.toggleHomeBookmarkCard(p); },
                  onMore: (p: string, x: number, y: number): void => { this.openHomeNoteMore(p, x, y); },
                  onLongPress: (p: string, d: boolean, x: number, y: number): void => { this.triggerCardLongPress(p, d, x, y); },
                  onRightClick: (p: string, d: boolean, x: number, y: number): void => { this.openItemMenu(p, d, x, y); },
                  onLongPressEnd: (): void => { this.scheduleClearLongPressConsumed(); }
                })
              }
            })
        }
        .cachedCount(6)
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .contentEndOffset(this.listBottomInsetVp)
        .padding({ left: BAR_SIDE_VP, right: BAR_SIDE_VP })
      }
      }.width('100%').height('100%').translate({ y: this.pullDwell ? 40 : 0 })
    }
    .refreshOffset(42).pullToRefresh(true)
    .onStateChange((state: RefreshStatus): void => { this.pullStatus = state; })
    .onRefreshing((): void => { this.triggerPullSync(); })
    .width('100%').height('100%')
    this.pullSyncPill()
    }.width('100%').height('100%')
  }

  /**
   * 笔记卡片宫格视图（Grid+Repeat 虚拟滚动懒加载，索引 0 为跨整行工具栏/横幅头，整体穿透顶栏滚动）：
   * - showFeatured=true 时，索引 1 为「2:1 精选最近编辑区」（columnSpan=2 的深墨黑最近笔记大卡）；
   * - 其余笔记以响应式列数莫兰迪便签卡片宫格呈现。
   */
  @Builder
  bookshelfGridView(showFeatured: boolean, onlyBookmarks: boolean) {
    Grid(onlyBookmarks ? this.bookmarksGridScroller : this.notesGridScroller, {
      regularSize: [1, 1],
      irregularIndexes: showFeatured ? [0, 1] : [0],
      onGetIrregularSizeByIndex: (index: number): [number, number] =>
        index === 0 ? [1, this.bookshelfColumnCount] : [1, 2]
    }) {
      GridItem() {
        Column() {
          if (onlyBookmarks) {
            this.bookmarksToolbarRow()
          } else {
            this.filesToolbarRow()
            this.homeNoticeBanners()
            if (this.scopedAttachments.length > 0) {
              List({ space: 8 }) {
                ForEach(this.scopedAttachments, (att: VaultAttachmentItem) => {
                  ListItem() {
                    this.attachmentChipCard(att)
                  }
                }, (att: VaultAttachmentItem): string => `g_att_${att.path}`)
              }
              .listDirection(Axis.Horizontal)
              .scrollBar(BarState.Off)
              .width('100%')
              .height(42)
              .padding({ bottom: 6 })
            }
          }
        }
        .width('100%').padding({ top: this.filesContentTopPadVp })
      }

      Repeat<RecentNoteItem>(this.gridNotesForSource(onlyBookmarks ? 1 : 0))
        .virtualScroll({ totalCount: this.gridNotesForSource(onlyBookmarks ? 1 : 0).length })
        .key((item: RecentNoteItem, index: number) =>
          `grid_${this.vm.dayKey}_${onlyBookmarks ? 1 : 0}_${this.currentFolderPath}_${this.filesSortMode}_${item.path}_${this.vm.mtimeByPath.get(item.path) ?? 0}_${item.openedAt}_${this.isWide && this.vm.selectedPath === item.path ? 1 : 0}`)
        .templateId((item: RecentNoteItem, index: number): string =>
          (showFeatured && index === 0) ? 'featured' : '')
        .each((ri: RepeatItem<RecentNoteItem>) => {
          GridItem() {
            HomeBookCoverCard({
              item: ri.item, mtimeSec: this.vm.mtimeByPath.get(ri.item.path) ?? 0, dayKey: this.vm.dayKey,
              coverHeight: 130,
              bookmarked: this.vm.isBookmarked(ri.item.path),
              selected: this.isWide && this.vm.selectedPath === ri.item.path,
              onOpen: (p: string): void => { this.openHomeNoteCard(p); },
              onToggleBookmark: (p: string): void => { this.toggleHomeBookmarkCard(p); },
              onMore: (p: string, x: number, y: number): void => { this.openHomeNoteMore(p, x, y); },
              onLongPress: (p: string, d: boolean, x: number, y: number): void => { this.triggerCardLongPress(p, d, x, y); },
              onRightClick: (p: string, d: boolean, x: number, y: number): void => { this.openItemMenu(p, d, x, y); },
              onLongPressEnd: (): void => { this.scheduleClearLongPressConsumed(); }
            })
          }
        })
        .template('featured', (ri: RepeatItem<RecentNoteItem>) => {
          GridItem() {
            HomeFeaturedSpreadCard({
              item: ri.item, mtimeSec: this.vm.mtimeByPath.get(ri.item.path) ?? 0, dayKey: this.vm.dayKey,
              bookmarked: this.vm.isBookmarked(ri.item.path),
              selected: this.isWide && this.vm.selectedPath === ri.item.path,
              onOpen: (p: string): void => { this.openHomeNoteCard(p); },
              onToggleBookmark: (p: string): void => { this.toggleHomeBookmarkCard(p); },
              onMore: (p: string, x: number, y: number): void => { this.openHomeNoteMore(p, x, y); },
              onLongPress: (p: string, d: boolean, x: number, y: number): void => { this.triggerCardLongPress(p, d, x, y); },
              onRightClick: (p: string, d: boolean, x: number, y: number): void => { this.openItemMenu(p, d, x, y); },
              onLongPressEnd: (): void => { this.scheduleClearLongPressConsumed(); }
            })
          }
        }, { cachedCount: 1 })
    }
    .columnsTemplate(this.bookshelfColumnsTemplate)
    .columnsGap(12)
    .rowsGap(16)
    .cachedCount(3)
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .contentEndOffset(this.listBottomInsetVp)
    .padding({ left: BAR_SIDE_VP, right: BAR_SIDE_VP })
  }

  /** 汇总展示笔记列表（供「更多 → 最近笔记」卡片使用）。 */
  @Computed
  get shelfNotes(): RecentNoteItem[] {
    const result: RecentNoteItem[] = [];
    const seen: Set<string> = new Set<string>();
    for (const item of this.vm.recentNotes) {
      if (!this.vm.mtimeByPath.has(item.path)) {
        continue;
      }
      result.push(item);
      seen.add(item.path);
    }
    for (const path of this.vm.vaultFiles) {
      if (result.length >= 18) {
        break;
      }
      if (path.toLowerCase().endsWith('.md') && !seen.has(path)) {
        seen.add(path);
        result.push({
          path: path,
          title: resolveNoteTitle(path),
          openedAt: 0
        });
      }
    }
    return result;
  }

  /** 仓库内全部 Markdown 笔记数。 */
  @Computed
  get allMarkdownCount(): number {
    let count: number = 0;
    for (const path of this.vm.vaultFiles) {
      if (path.toLowerCase().endsWith('.md')) {
        count++;
      }
    }
    return count;
  }

  /** 左侧抽屉选定范围（全部笔记 或 指定文件夹及其子目录）下的完整笔记列表（按排序模式整理）。 */
  @Computed
  get scopedNotes(): RecentNoteItem[] {
    const recentTimeByPath: Map<string, number> = new Map<string, number>();
    const recentOrder: string[] = [];
    for (const recent of this.vm.recentNotes) {
      if (!recentTimeByPath.has(recent.path)) {
        recentTimeByPath.set(recent.path, recent.openedAt);
        recentOrder.push(recent.path);
      }
    }
    const prefix: string = this.currentFolderPath.length > 0 ? `${this.currentFolderPath}/` : '';
    const allowed: Set<string> = new Set<string>();
    for (const path of this.vm.vaultFiles) {
      if (!path.toLowerCase().endsWith('.md')) {
        continue;
      }
      if (prefix.length === 0 || path.startsWith(prefix)) {
        allowed.add(path);
      }
    }
    const result: RecentNoteItem[] = [];
    const seen: Set<string> = new Set<string>();
    for (const path of recentOrder) {
      if (!allowed.has(path)) {
        continue;
      }
      seen.add(path);
      const openedAt: number | undefined = recentTimeByPath.get(path);
      result.push({
        path: path,
        title: resolveNoteTitle(path),
        openedAt: openedAt !== undefined ? openedAt : 0
      });
    }
    for (const path of allowed) {
      if (seen.has(path)) {
        continue;
      }
      seen.add(path);
      result.push({
        path: path,
        title: resolveNoteTitle(path),
        openedAt: 0
      });
    }
    return this.sortNoteList(result);
  }

  /** 当前选中文件夹内的非 Markdown 附件列表（图片、PDF、DOCX 等）。 */
  @Computed
  get scopedAttachments(): VaultAttachmentItem[] {
    if (this.currentFolderPath.length === 0) {
      return [];
    }
    return this.vm.listAttachmentsInFolder(this.currentFolderPath);
  }

  /** 左侧抽屉文件夹目录树平铺列表（随文件树与展开状态实时响应）。 */
  @Computed
  get drawerFolders(): DrawerFolderItem[] {
    if (this.vm.vaultFiles.length === 0 && this.vm.rootFolders.length === 0 &&
      this.vm.treeItems.length === 0) {
      return [];
    }
    return this.vm.listDrawerFolders(this.expandedDrawerDirs);
  }

  /** 左侧抽屉宽度（窄屏占约 78%，宽屏 Split 按 navBar 实际宽度约束，避免窄分栏下抽屉裁切）。 */
  @Computed
  get drawerWidthVp(): number {
    if (this.isWide && this.swiperWidthVp > 0) {
      const navW: number = this.swiperWidthVp + (this.widthBp === Breakpoints.LG ? RAIL_WIDTH_VP : 64);
      const candidate: number = Math.round(navW * 0.82);
      return Math.min(304, Math.max(220, candidate));
    }
    const candidate: number = Math.round(this.screenWidthVp * 0.78);
    return Math.min(304, Math.max(240, candidate));
  }

  @Computed
  get drawerOffsetVp(): number {
    return DrawerGestureHelper.computeOffsetVp(this.showFolderDrawer, this.drawerDragDeltaVp, this.drawerWidthVp);
  }

  @Computed
  get drawerProgress(): number {
    return DrawerGestureHelper.computeProgress(this.drawerOffsetVp, this.drawerWidthVp);
  }

  /** 收藏笔记转为 RecentNoteItem 列表（按当前排序模式整理）。 */
  @Computed
  get bookmarkNotes(): RecentNoteItem[] {
    const recentTimeByPath: Map<string, number> = new Map<string, number>();
    for (const recent of this.vm.recentNotes) {
      recentTimeByPath.set(recent.path, recent.openedAt);
    }
    const result: RecentNoteItem[] = [];
    for (const path of this.vm.bookmarks) {
      const openedAt: number | undefined = recentTimeByPath.get(path);
      result.push({
        path: path,
        title: resolveNoteTitle(path),
        openedAt: openedAt !== undefined ? openedAt : 0
      });
    }
    return this.sortNoteList(result);
  }

  /** 按当前排序模式整理笔记列表：0 默认 / 1 时间↓ / 3 时间↑ / 2 文件名 A→Z / 4 文件名 Z→A。 */
  private sortNoteList(items: RecentNoteItem[]): RecentNoteItem[] {
    if (this.filesSortMode === NoteSortPrefs.DEFAULT_ORDER || items.length < 2) { return items; }
    const sorted: RecentNoteItem[] = items.slice();
    const mode: number = this.filesSortMode;
    if (NoteSortPrefs.isMtimeMode(mode)) {
      sorted.sort((a: RecentNoteItem, b: RecentNoteItem): number =>
        NoteSortPrefs.compareMtime(this.vm.mtimeByPath.get(a.path) ?? 0, this.vm.mtimeByPath.get(b.path) ?? 0, a.path, b.path, mode));
      return sorted;
    }
    sorted.sort((a: RecentNoteItem, b: RecentNoteItem): number =>
      NoteSortPrefs.compareName(a.title, b.title, a.path, b.path, mode));
    return sorted;
  }

  private gridNotesForSource(source: number): RecentNoteItem[] {
    if (source === 1) {
      return this.bookmarkNotes;
    }
    return this.scopedNotes;
  }

  /** 展开左侧文件夹抽屉（弹性曲线，终态兜底归零偏移增量）。 */
  private openFolderDrawer(): void {
    this.getUIContext().animateTo({
      curve: curves.springMotion(0.38, 0.88),
      onFinish: (): void => { if (this.showFolderDrawer && this.drawerDragDeltaVp !== 0) { this.drawerDragDeltaVp = 0; } }
    }, () => { this.showFolderDrawer = true; this.drawerDragDeltaVp = 0; });
  }

  /** 收起左侧文件夹抽屉（弹性曲线，终态兜底归零偏移增量）。 */
  private closeFolderDrawer(): void {
    this.getUIContext().animateTo({
      curve: curves.springMotion(0.38, 0.88),
      onFinish: (): void => { if (!this.showFolderDrawer && this.drawerDragDeltaVp !== 0) { this.drawerDragDeltaVp = 0; } }
    }, () => { this.showFolderDrawer = false; this.drawerDragDeltaVp = 0; });
  }

  /** 在抽屉或菜单中选定文件夹筛选范围并回到「笔记」列表。 */
  private selectFolderFilter(folderPath: string): void {
    this.currentFolderPath = folderPath;
    this.closeFolderDrawer();
    this.changeTab(0);
    this.selectFilesSegment(0);
    this.filesScroller.scrollEdge(Edge.Top);
  }

  /** 切换抽屉内目录节点的子目录展开状态。 */
  private toggleDrawerDir(path: string): void {
    const idx: number = this.expandedDrawerDirs.indexOf(path);
    const next: string[] = this.expandedDrawerDirs.slice();
    if (idx >= 0) {
      next.splice(idx, 1);
    } else {
      next.push(path);
    }
    DesignMotion.animateMicro(this.getUIContext(), () => {
      this.expandedDrawerDirs = next;
    });
  }

  private isDrawerDirExpanded(path: string): boolean {
    return this.expandedDrawerDirs.includes(path);
  }

  /** 循环切换视图样式：素雅列表 → 时间线流 → 书架宫格。 */
  private cycleFilesViewMode(): void {
    const next: number = (this.filesViewMode + 1) % 3;
    DesignMotion.animatePage(this.getUIContext(), () => {
      this.filesViewMode = next;
    });
    const label: Resource = next === 0 ? $r('app.string.files_view_list_label') :
      (next === 1 ? $r('app.string.files_view_timeline_label') : $r('app.string.files_view_grid_label'));
    this.toast(label);
  }

  private folderLeafName(folderPath: string): string {
    const slash: number = folderPath.lastIndexOf('/');
    return slash >= 0 ? folderPath.substring(slash + 1) : folderPath;
  }

  /** 搜索页标签排序切换胶囊（按数量从多到少 / 按名称）。 */
  @Builder
  tagSortPill(mode: number, label: Resource) {
    Text(label)
      .fontSize(11)
      .fontWeight(this.searchVm.tagSortMode === mode ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.searchVm.tagSortMode === mode ?
        $r('app.color.design_accent') : $r('app.color.design_text_secondary'))
      .padding({ left: 9, right: 9, top: 4, bottom: 4 })
      .borderRadius(11)
      .backgroundColor(this.searchVm.tagSortMode === mode ?
        $r('app.color.design_accent_weak') : $r('app.color.design_elevated'))
      .border({
        width: 1,
        color: this.searchVm.tagSortMode === mode ?
          $r('app.color.design_accent') : $r('app.color.design_stroke')
      })
      .onClick(() => {
        if (this.searchVm.tagSortMode === mode) {
          return;
        }
        DesignMotion.animateMicro(this.getUIContext(), () => {
          this.searchVm.setTagSortMode(mode);
        });
      })
  }

  /** 在首页打开或预览选中文件夹下的附件（图片弹出缩放预览，PDF/DOCX 调用系统查看）。 */
  private openHomeAttachment(item: VaultAttachmentItem): void {
    this.vm.onPreviewAttachment = (uri: string): void => {
      DesignMotion.animateSheet(this.getUIContext(), () => {
        this.homePreviewImageUri = uri;
      });
    };
    const opened: boolean = this.vm.openAttachmentFile(item.path);
    if (!opened) {
      this.toast($r('app.string.msg_attachment_failed'));
    }
  }

  /** 文件页书架宫格模式顶部横向附件胶囊。 */
  @Builder
  attachmentChipCard(item: VaultAttachmentItem) {
    Row({ space: 6 }) {
      SymbolGlyph($r('sys.symbol.doc_text'))
        .fontSize(14)
        .fontColor([noteTintFg(item.path)])
        .width(16)
        .height(16)
      Text(item.name)
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.design_text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: 160 })
      if (item.ext.length > 0) {
        Text(item.ext)
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .fontColor(noteTintFg(item.path))
          .padding({ left: 5, right: 5, top: 1, bottom: 1 })
          .borderRadius(6)
          .backgroundColor(noteTintPill(item.path))
      }
    }
    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
    .borderRadius(12)
    .backgroundColor(noteTintBg(item.path))
    .border({ width: 0.8, color: noteTintPill(item.path) })
    .onClick(() => {
      this.handleCardTap(() => {
        this.openHomeAttachment(item);
      });
    })
  }

  /** 文件页目录视图中的附件卡片（图片直接显示缩略图并点击全屏预览，PDF/DOCX 显示类型徽标并调系统查看）。 */
  @Builder
  attachmentItemCard(item: VaultAttachmentItem) {
    Row({ space: 12 }) {
      Stack() {
        if (item.isImage && this.vm.attachmentFileUri(item.path).length > 0) {
          Image(this.vm.attachmentFileUri(item.path))
            .width(38)
            .height(42)
            .objectFit(ImageFit.Cover)
            .borderRadius(11)
        } else {
          SymbolGlyph($r('sys.symbol.doc_text'))
            .fontSize(18)
            .fontColor([noteTintFg(item.path)])
            .width(20)
            .height(20)
        }
      }
      .width(38)
      .height(42)
      .borderRadius(11)
      .backgroundColor(noteTintPill(item.path))

      Column({ space: 5 }) {
        Text(item.name)
          .fontSize(15.5)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.design_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Row({ space: 6 }) {
          if (item.ext.length > 0) {
            Text(item.ext)
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor(noteTintFg(item.path))
              .padding({ left: 7, right: 7, top: 2, bottom: 2 })
              .borderRadius(7)
              .backgroundColor(noteTintPill(item.path))
              .maxLines(1)
          }
          Text(item.path)
            .fontSize(11.5)
            .fontColor($r('app.color.design_text_secondary'))
            .opacity(0.85)
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 12, bottom: 12 })
    .borderRadius(16)
    .backgroundColor(noteTintBg(item.path))
    .border({ width: 0.8, color: noteTintPill(item.path) })
    .onClick(() => {
      this.handleCardTap(() => {
        this.openHomeAttachment(item);
      });
    })
  }

  /** 条目卡片最右侧「更多操作」入口（点击即弹出与长按/右键一致的操作菜单）。 */
  @Builder
  itemMoreButton(path: string, isDir: boolean, tintColor: Resource, compact: boolean) {
    Stack() {
      MoreDotsIcon({
        iconSize: 16,
        tintColor: tintColor,
        iconOpacity: 0.78
      })
    }
    .width(compact ? 26 : 34)
    .height(compact ? 24 : 34)
    .borderRadius(compact ? 8 : 10)
    .accessibilityText(isDir ? $r('app.string.files_folder_actions') : $r('app.string.note_more_actions'))
    .onClick((event: ClickEvent) => {
      this.handleCardTap(() => {
        this.openItemMenu(path, isDir, event.windowX, event.windowY);
      });
    })
  }

  // ==================== 搜索页 ====================

  @Builder
  searchTopControlsBuilder() {
    Column({ space: 8 }) {
      Search({ value: this.searchVm.keyword, placeholder: $r('app.string.design_search_hint') })
        .width('100%')
        .height(40)
        .backgroundColor($r('app.color.design_surface_solid'))
        .placeholderColor($r('app.color.design_text_secondary'))
        .placeholderFont({ size: 14 })
        .textFont({ size: 14 })
        .fontColor($r('app.color.design_text_primary'))
        .cancelButton({ style: CancelButtonStyle.INPUT })
        .onChange((value: string) => {
          this.onSearchKeywordChange(value);
        })
        .onSubmit((value: string) => {
          this.onSearchKeywordChange(value);
        })

      TabSegmentButtonV2({
        items: this.searchModeSegmentItems,
        selectedIndex: this.searchVm.searchMode,
        onItemClicked: (index: number): void => {
          this.switchSearchMode(index);
        },
        enableStateAnimation: true
      })
        .width('100%')
    }
    .width('100%')
    .height(102)
    .padding({ left: BAR_SIDE_VP, right: BAR_SIDE_VP, top: 2, bottom: 4 })
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  searchPage() {
    HdsNavigation() {
      Scroll(this.searchScroller) {
        Column({ space: 12 }) {
          // 全文模式：检索前引导提示卡
          if (this.searchVm.searchMode === 0 && !this.hasSearched) {
              Row({ space: 10 }) {
                SymbolGlyph($r('sys.symbol.magnifyingglass'))
                  .fontSize(16)
                  .fontColor([$r('app.color.design_accent')])
                  .width(18)
                  .height(18)
                Text($r('app.string.design_search_full_hint'))
                  .fontSize(13)
                  .fontColor($r('app.color.design_text_secondary'))
                  .layoutWeight(1)
              }
              .width('100%')
              .padding({ top: 16, bottom: 16, left: 16, right: 16 })
              .borderRadius(20)
              .backgroundColor($r('app.color.design_surface_solid'))
              .border({ width: 1, color: $r('app.color.design_stroke') })
            }

            // 标签模式：多行自动换行平铺标签面板（限高纵向滚动，消除窄屏横向分栏截断）
            if (this.searchVm.searchMode === 1) {
              if (this.searchVm.tagChips.length === 0) {
                Row({ space: 10 }) {
                  SymbolGlyph($r('sys.symbol.hash'))
                    .fontSize(16)
                    .fontColor([$r('app.color.design_accent')])
                    .width(18)
                    .height(18)
                  Text($r('app.string.design_search_tag_hint'))
                    .fontSize(13)
                    .fontColor($r('app.color.design_text_secondary'))
                    .layoutWeight(1)
                }
                .width('100%')
                .padding({ top: 16, bottom: 16, left: 16, right: 16 })
                .borderRadius(20)
                .backgroundColor($r('app.color.design_surface_solid'))
                .border({ width: 1, color: $r('app.color.design_stroke') })
              } else {
                Column({ space: 12 }) {
                  Row({ space: 6 }) {
                    SymbolGlyph($r('sys.symbol.hash'))
                      .fontSize(15)
                      .fontColor([$r('app.color.design_accent')])
                      .width(16)
                      .height(16)
                    Text($r('app.string.search_tags_all_header', this.searchVm.tagChips.length))
                      .fontSize(14)
                      .fontWeight(FontWeight.Bold)
                      .fontColor($r('app.color.design_text_primary'))
                      .layoutWeight(1)
                    Row({ space: 4 }) {
                      this.tagSortPill(TagSortMode.COUNT_DESC, $r('app.string.search_tags_sort_count'))
                      this.tagSortPill(TagSortMode.NAME_ASC, $r('app.string.search_tags_sort_name'))
                    }
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center)

                  Row({ space: 8 }) {
                    if (this.searchVm.activeTag.length > 0) {
                      Row({ space: 4 }) {
                        Text($r('app.string.search_tags_clear_filter', this.searchVm.activeTag))
                          .fontSize(12)
                          .fontWeight(FontWeight.Medium)
                          .fontColor($r('app.color.design_accent'))
                        SymbolGlyph($r('sys.symbol.xmark'))
                          .fontSize(12)
                          .fontColor([$r('app.color.design_accent')])
                          .width(14)
                          .height(14)
                      }
                      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                      .borderRadius(12)
                      .backgroundColor($r('app.color.design_accent_weak'))
                      .onClick(() => {
                        this.selectTagChip(this.searchVm.activeTag);
                      })
                    } else {
                      Text($r('app.string.search_tags_tap_hint'))
                        .fontSize(12)
                        .fontColor($r('app.color.design_text_secondary'))
                    }
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Center)

                  // 多行自动换行标签区（限高纵向滚动，确保每个标签胶囊完整显示无右侧截断）
                  Scroll() {
                    Flex({
                      wrap: FlexWrap.Wrap,
                      alignItems: ItemAlign.Start,
                      alignContent: FlexAlign.Start
                    }) {
                      ForEach(this.searchVm.tagChips, (chip: TagRef) => {
                        Row({ space: 6 }) {
                          Text(`#${chip.tag}`)
                            .fontSize(13)
                            .fontWeight(chip.tag === this.searchVm.activeTag ? FontWeight.Bold : FontWeight.Medium)
                            .fontColor(chip.tag === this.searchVm.activeTag ?
                              $r('app.color.design_on_accent') : $r('app.color.design_text_primary'))
                            .maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                            .flexShrink(1)
                          Text(`${chip.count}`)
                            .fontSize(11)
                            .fontWeight(FontWeight.Medium)
                            .fontColor(chip.tag === this.searchVm.activeTag ?
                              $r('app.color.design_on_accent') : $r('app.color.design_accent'))
                            .padding({ left: 6, right: 6, top: 1, bottom: 1 })
                            .borderRadius(8)
                            .backgroundColor(chip.tag === this.searchVm.activeTag ?
                              $r('app.color.design_glass_pill') : $r('app.color.design_accent_weak'))
                        }
                        .padding({ left: 12, right: 10, top: 6, bottom: 6 })
                        .borderRadius(16)
                        .backgroundColor(chip.tag === this.searchVm.activeTag ?
                          $r('app.color.design_accent') : $r('app.color.design_elevated'))
                        .border({
                          width: 1,
                          color: chip.tag === this.searchVm.activeTag ?
                            $r('app.color.design_accent') : $r('app.color.design_stroke')
                        })
                        .constraintSize({ maxWidth: '100%' })
                        .margin({ right: 8, bottom: 8 })
                        .onClick(() => {
                          this.selectTagChip(chip.tag);
                        })
                      }, (chip: TagRef): string =>
                        `${this.searchVm.tagSortMode}_${chip.tag}_${chip.count}`)
                    }
                    .width('100%')
                  }
                  .width('100%')
                  .align(Alignment.TopStart)
                  .constraintSize({ maxHeight: 224 })
                  .scrollBar(BarState.Auto)
                  .edgeEffect(EdgeEffect.Spring)
                }
                .width('100%')
                .padding({ left: 16, right: 16, top: 14, bottom: 10 })
                .borderRadius(20)
                .backgroundColor($r('app.color.design_surface_solid'))
                .border({ width: 1, color: $r('app.color.design_stroke') })
              }
            }

            // 属性模式：格式提示卡片
            if (this.searchVm.searchMode === 2 && !this.hasSearched) {
              Row({ space: 10 }) {
                SymbolGlyph($r('sys.symbol.list_bullet'))
                  .fontSize(16)
                  .fontColor([$r('app.color.design_accent')])
                  .width(18)
                  .height(18)
                Text($r('app.string.design_search_prop_hint'))
                  .fontSize(13)
                  .fontColor($r('app.color.design_text_secondary'))
                  .layoutWeight(1)
              }
              .width('100%')
              .padding({ top: 16, bottom: 16, left: 16, right: 16 })
              .borderRadius(20)
              .backgroundColor($r('app.color.design_surface_solid'))
              .border({ width: 1, color: $r('app.color.design_stroke') })
            }

            if (this.hasSearched) {
              SearchResultHeader({
                countLabel: this.searchCountLabel, selecting: this.searchSelecting,
                selectedCount: this.searchSelected.length, totalCount: this.searchVm.rows.length,
                hasResults: this.searchVm.rows.length > 0,
                onStartSelect: (): void => { this.searchSelecting = true; this.searchSelected = []; },
                onCancel: (): void => { this.exitSearchSelection(); },
                onSelectAll: (): void => { this.searchSelected = SelectionUtil.selectAll(MultiSelectActions.searchPaths(this.searchVm.rows), this.searchSelected); },
                onMove: (): void => { this.moveSearchSelection(); },
                onTrash: (): void => { this.trashSearchSelection(); }
              })
            }

            // 命中列表（关键词高亮）
            ForEach(this.searchVm.rows, (row: SearchResultRow) => {
              this.searchHitCell(row)
            }, (row: SearchResultRow) => row.keyId)
        }
        .width('100%')
        // 宽 navBar（用户拖宽分栏）下内容限宽居中，Scroll.align(Top) 提供水平居中；玻璃顶栏保持通栏
        .constraintSize({ maxWidth: WIDE_CONTENT_MAX_VP })
        .padding({
          left: BAR_SIDE_VP,
          right: BAR_SIDE_VP,
          top: this.searchContentTopPadVp,
          bottom: this.listBottomInsetVp
        })
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .mode(NavigationMode.Stack)
    .titleMode(HdsNavigationTitleMode.MINI)
    .hideBackButton(true)
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.design_bg'))
    .bindToScrollable([this.searchScroller])
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
    .systemBarStyle(
      { statusBarContentColor: ImmersiveChrome.statusBarContentColor(this.isDarkMode) },
      { statusBarContentColor: ImmersiveChrome.statusBarContentColor(this.isDarkMode) }
    )
    .titleBar({
      avoidLayoutSafeArea: true,
      enableComponentSafeArea: false,
      padding: {
        start: LengthMetrics.vp(BAR_SIDE_VP),
        end: LengthMetrics.vp(BAR_SIDE_VP + this.navBarDecorAvoidVp)
      },
      content: {
        title: {
          mainTitle: $r('app.string.design_tab_search')
        },
        bottomBuilder: {
          builder: (): void => {
            this.searchTopControlsBuilder();
          },
          height: 102,
          showType: BottomBuilderShowType.DIRECTLY_SHOW
        },
        divider: {
          showType: DividerShowType.OFF
        }
      },
      style: {
        originalStyle: this.createImmersiveTitleBarStyle(false),
        scrollEffectStyle: this.createImmersiveTitleBarStyle(true),
        scrollEffectOpts: ImmersiveChrome.scrollEffectOpts(),
        systemMaterialEffect: ImmersiveChrome.systemMaterialEffect()
      }
    })
  }

  @Builder
  searchHitCell(row: SearchResultRow) {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        if (this.searchSelecting) {
          Text(this.searchSelected.includes(row.path) ? '✓' : '')
            .fontSize(12)
            .fontColor($r('app.color.design_on_accent'))
            .width(18)
            .height(18)
            .textAlign(TextAlign.Center)
            .borderRadius(9)
            .backgroundColor(this.searchSelected.includes(row.path)
              ? $r('app.color.design_accent') : $r('app.color.design_elevated'))
            .border({ width: 1, color: $r('app.color.design_stroke') })
        }
        Text() {
          ForEach(row.titleSegments, (seg: HighlightSegment) => {
            Span(seg.text)
              .fontColor(seg.hit ? $r('app.color.design_accent') : $r('app.color.design_text_primary'))
              .fontWeight(seg.hit ? FontWeight.Bold : FontWeight.Medium)
          }, (seg: HighlightSegment, index: number): string => `t_${index}_${seg.hit}_${seg.text}`)
        }
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)

        this.itemMoreButton(row.path, false, $r('app.color.design_text_secondary'), true)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text() {
        ForEach(row.bodySegments, (seg: HighlightSegment) => {
          Span(seg.text)
            .fontColor(seg.hit ? $r('app.color.design_accent') : $r('app.color.design_text_secondary'))
            .fontWeight(seg.hit ? FontWeight.Bold : FontWeight.Normal)
        }, (seg: HighlightSegment, index: number): string => `b_${index}_${seg.hit}_${seg.text}`)
      }
      .fontSize(13)
      .fontColor($r('app.color.design_text_secondary'))
      .maxLines(2)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .width('100%')
    }
    .width('100%')
    .padding(14)
    .borderRadius(18)
    .backgroundColor($r('app.color.design_surface_solid'))
    .border({ width: 1, color: $r('app.color.design_stroke') })
    .hoverEffect(HoverEffect.Highlight)
    .gestureModifier(this.longPressFor(row.path, false))
    .onMouse((event: MouseEvent): void => {
      if (event.button === MouseButton.Right && event.action === MouseAction.Press) {
        this.openItemMenu(row.path, false, event.windowX, event.windowY);
      }
    })
    .onClick(() => {
      if (this.searchSelecting) {
        this.toggleSearchSelection(row.path);
        return;
      }
      this.handleCardTap(() => {
        this.openWorkspace({ 'openPath': row.path });
      });
    })
  }

  /** 切换搜索结果勾选。 */
  private toggleSearchSelection(path: string): void {
    this.searchSelected = SelectionUtil.toggle(this.searchSelected, path);
  }

  /** 列表点按：多选模式下切换勾选，否则打开笔记。 */
  private openHomeNoteCardOrToggle(path: string): void {
    if (this.listSelecting) {
      this.toggleListSelection(path);
      return;
    }
    this.openHomeNoteCard(path);
  }
  /** 切换列表勾选。 */
  private toggleListSelection(path: string): void {
    this.listSelected = SelectionUtil.toggle(this.listSelected, path);
  }
  /** 退出列表多选。 */
  private exitListSelection(): void {
    this.listSelecting = false;
    this.listSelected = [];
  }
  /** 批量移入回收站（列表）。 */
  private trashListSelection(): void {
    const paths: string[] = this.listSelected.slice();
    if (paths.length === 0) {
      return;
    }
    this.exitListSelection();
    this.trashListPaths(paths).catch(() => {
    });
  }

  /** 逐条移入回收站并刷新列表。 */
  private async trashListPaths(paths: string[]): Promise<void> {
    await SelectionUtil.trashAll(paths, (p: string): Promise<void> => this.vm.trashNote(p).then((): void => {}));
    this.refreshDerivedViews();
  }
  /** 退出搜索多选。 */
  private exitSearchSelection(): void {
    this.searchSelecting = false;
    this.searchSelected = [];
  }

  /** 批量移入回收站并刷新搜索结果。 */
  private trashSearchSelection(): void {
    const paths: string[] = this.searchSelected.slice();
    if (paths.length === 0) {
      return;
    }
    this.exitSearchSelection();
    this.trashSearchPaths(paths).catch(() => {
    });
  }

  /** 逐条移入回收站（走回收站可恢复），完成后重跑搜索刷新结果。 */
  private async trashSearchPaths(paths: string[]): Promise<void> {
    await SelectionUtil.trashAll(paths, (p: string): Promise<void> => this.vm.trashNote(p).then((): void => {}));
    await this.searchVm.search(this.vm.currentVault.id, this.searchVm.keyword);
  }

  /** 批量移动搜索结果。 */
  private moveSearchSelection(): void {
    openBatchMoveDialog(this.getUIContext(), this.vm, this.homeDialogHandle, this.searchSelected,
      (): void => {
        this.exitSearchSelection();
        this.searchVm.search(this.vm.currentVault.id, this.searchVm.keyword).catch((): void => {});
      }, (open: boolean): void => { this.homeDialogOpen = open; });
  }

  /** 批量移动列表。 */
  private moveListSelection(): void {
    openBatchMoveDialog(this.getUIContext(), this.vm, this.homeDialogHandle, this.listSelected,
      (): void => {
        this.exitListSelection();
        this.refreshDerivedViews();
      }, (open: boolean): void => { this.homeDialogOpen = open; });
  }

  // ==================== 更多页 ====================

  @Builder
  morePage() {
    HdsNavigation() {
      // 内容区穿透官方渐进模糊顶栏（bindToScrollable 驱动 IMMERSIVE_GRADIENT_BLUR）
      Scroll(this.moreScroller) {
        Column() {
          // 1. 快捷创作分组（今日日记 / 模板库）
          this.moreSectionLabel($r('app.string.design_more_section_create'), true)
          this.moreToolsGroupCard()

          // 2. 当前仓库与数据管理分组（仓库管理 / WebDAV 同步 / 备份与维护 / 最近删除）
          this.moreSectionLabel($r('app.string.design_more_section_vault', this.vm.currentVault.name), false)
          this.moreVaultGroupCard()

          // 3. 阅读与编辑偏好分组（外观与阅读 / 编辑与新建）
          this.moreSectionLabel($r('app.string.design_more_section_prefs'), false)
          this.morePrefsGroupCard()

          // 4. 独立收尾卡片：关于
          this.moreAboutGroupCard()
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        // 宽 navBar 下内容限宽居中（与 searchPage 一致），顶栏保持通栏
        .constraintSize({ maxWidth: WIDE_CONTENT_MAX_VP })
        .padding({
          left: BAR_SIDE_VP,
          right: BAR_SIDE_VP,
          top: this.moreContentTopPadVp,
          bottom: this.listBottomInsetVp
        })
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .mode(NavigationMode.Stack)
    .titleMode(HdsNavigationTitleMode.MINI)
    .hideBackButton(true)
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.design_bg'))
    .bindToScrollable([this.moreScroller])
    .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
    .systemBarStyle(
      { statusBarContentColor: ImmersiveChrome.statusBarContentColor(this.isDarkMode) },
      { statusBarContentColor: ImmersiveChrome.statusBarContentColor(this.isDarkMode) }
    )
    .titleBar({
      avoidLayoutSafeArea: true,
      enableComponentSafeArea: false,
      padding: {
        start: LengthMetrics.vp(BAR_SIDE_VP),
        end: LengthMetrics.vp(BAR_SIDE_VP + this.navBarDecorAvoidVp)
      },
      content: {
        title: {
          mainTitle: $r('app.string.design_tab_more')
        },
        divider: {
          showType: DividerShowType.OFF
        }
      },
      style: {
        originalStyle: this.createImmersiveTitleBarStyle(false),
        scrollEffectStyle: this.createImmersiveTitleBarStyle(true),
        scrollEffectOpts: ImmersiveChrome.scrollEffectOpts(),
        systemMaterialEffect: ImmersiveChrome.systemMaterialEffect()
      }
    })
  }

  /** 更多页分组小标题。 */
  @Builder
  moreSectionLabel(label: ResourceStr, isFirst: boolean) {
    Text(label)
      .fontSize(12)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.design_text_secondary'))
      .width('100%')
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .padding({ left: 12, right: 12 })
      .margin({ top: isFirst ? 4 : 20, bottom: 8 })
  }

  /** 更多页卡片 1：快捷创作分组白卡（今日日记 / 模板库）。 */
  @Builder
  moreToolsGroupCard() {
    Column() {
      ForEach(this.moreTools, (entry: DesignMoreEntry, index: number) => {
        Column() {
          if (index > 0) {
            Divider()
              .color($r('app.color.design_divider'))
              .margin({ left: 64, right: 16 })
          }
          this.moreListRow(entry)
        }
        .width('100%')
      }, (entry: DesignMoreEntry) => entry.keyId)
    }
    .width('100%')
    .borderRadius(20)
    .backgroundColor($r('app.color.design_surface_solid'))
    .border({ width: 1, color: $r('app.color.design_stroke') })
    .clip(true)
  }

  /** 快捷创作入口（今日日记 / 模板库）。 */
  @Computed
  get moreTools(): DesignMoreEntry[] {
    return [
      new DesignMoreEntry('m_daily', $r('app.string.design_more_daily'),
        $r('app.string.design_more_daily_sub'), $r('sys.symbol.calendar')),
      new DesignMoreEntry('m_templates', $r('app.string.design_more_templates'),
        $r('app.string.design_more_templates_sub'), $r('sys.symbol.doc_text_on_doc_text'))
    ];
  }

  /** 更多页卡片 2：当前仓库与数据管理分组白卡（仓库管理 / WebDAV 同步 / 备份与维护 / 最近删除）。 */
  @Builder
  moreVaultGroupCard() {
    Column() {
      ForEach(this.moreVaultEntries, (entry: DesignMoreEntry, index: number) => {
        Column() {
          if (index > 0) {
            Divider()
              .color($r('app.color.design_divider'))
              .margin({ left: 64, right: 16 })
          }
          this.moreListRow(entry)
        }
        .width('100%')
      }, (entry: DesignMoreEntry) =>
        `${entry.keyId}_${this.vm.currentVault.name}_${this.vm.vaults.length}_${this.syncVm.configured}_${this.syncVm.syncing}_${this.syncVm.awaitingConfirmation}_${this.syncVm.status.state}_${this.syncVm.conflicts.length}_${this.syncVm.autoSync}_${this.vm.backups.length}`)
    }
    .width('100%')
    .borderRadius(20)
    .backgroundColor($r('app.color.design_surface_solid'))
    .border({ width: 1, color: $r('app.color.design_stroke') })
    .clip(true)
  }

  /** 当前仓库与数据管理入口。 */
  @Computed
  get moreVaultEntries(): DesignMoreEntry[] {
    return [
      new DesignMoreEntry('m_vaults', $r('app.string.more_service_vaults'),
        $r('app.string.design_more_vaults_sub', this.vm.vaults.length), $r('sys.symbol.folder')),
      new DesignMoreEntry('m_sync', $r('app.string.design_more_sync'),
        this.syncSummaryResource(), $r('sys.symbol.arrow_clockwise')),
      new DesignMoreEntry('m_backup', $r('app.string.design_more_backup'),
        $r('app.string.design_more_backup_sub', this.vm.backups.length), $r('sys.symbol.doc_zipper')),
      new DesignMoreEntry('m_trash', $r('app.string.drawer_trash'),
        $r('app.string.design_more_trash_sub'), $r('sys.symbol.trash'))
    ];
  }

  /** 更多页卡片 3：阅读与编辑偏好分组白卡（外观与阅读 / 编辑与新建）。 */
  @Builder
  morePrefsGroupCard() {
    Column() {
      ForEach(this.morePrefEntries, (entry: DesignMoreEntry, index: number) => {
        Column() {
          if (index > 0) {
            Divider()
              .color($r('app.color.design_divider'))
              .margin({ left: 64, right: 16 })
          }
          this.moreListRow(entry)
        }
        .width('100%')
      }, (entry: DesignMoreEntry) =>
        `${entry.keyId}_${this.vm.fontSize}_${this.vm.themeMode}_${this.vm.newNoteLocationMode}_${this.vm.newNoteFolder}_${this.vm.doubleTapToEdit}`)
    }
    .width('100%')
    .borderRadius(20)
    .backgroundColor($r('app.color.design_surface_solid'))
    .border({ width: 1, color: $r('app.color.design_stroke') })
    .clip(true)
  }

  /** 阅读与编辑偏好入口。 */
  @Computed
  get morePrefEntries(): DesignMoreEntry[] {
    return [
      new DesignMoreEntry('m_appearance', $r('app.string.design_more_appearance'),
        this.appearanceSummaryLabel(), $r('sys.symbol.paintpalette')),
      new DesignMoreEntry('m_editor', $r('app.string.settings_editor_section'),
        this.editorSummaryLabel(), $r('sys.symbol.square_and_pencil'))
    ];
  }

  /** 更多页卡片 4：独立收尾「关于」白卡。 */
  @Builder
  moreAboutGroupCard() {
    Column() {
      this.moreListRow(new DesignMoreEntry('m_about', $r('app.string.design_more_about'),
        this.aboutSummaryLabel(), $r('sys.symbol.info_circle')))
    }
    .width('100%')
    .margin({ top: 20 })
    .borderRadius(20)
    .backgroundColor($r('app.color.design_surface_solid'))
    .border({ width: 1, color: $r('app.color.design_stroke') })
    .clip(true)
  }

  /** 生成「更多 -> WebDAV 同步」卡片的实时状态副标题。 */
  private syncSummaryResource(): Resource {
    if (!this.syncVm.configured) {
      return $r('app.string.design_more_sync_not_configured');
    }
    if (this.syncVm.syncing) {
      return $r('app.string.design_more_sync_syncing');
    }
    if (this.syncVm.awaitingConfirmation) {
      return $r('app.string.design_more_sync_paused');
    }
    if (this.syncVm.conflicts.length > 0 || this.syncVm.status.state === SyncState.CONFLICT) {
      return $r('app.string.design_more_sync_conflict', this.syncVm.conflicts.length);
    }
    if (this.syncVm.status.state === SyncState.FAILED) {
      return $r('app.string.design_more_sync_failed');
    }
    if (this.syncVm.autoSync) {
      return $r('app.string.design_more_sync_auto_on');
    }
    return $r('app.string.design_more_sync_configured');
  }

  /** 生成外观与阅读列表项的当前配置摘要。 */
  private appearanceSummaryLabel(): Resource {
    if (this.vm.themeMode === ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT) {
      return $r('app.string.design_more_appearance_value_light', this.vm.fontSize);
    }
    if (this.vm.themeMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK) {
      return $r('app.string.design_more_appearance_value_dark', this.vm.fontSize);
    }
    return $r('app.string.design_more_appearance_value_system', this.vm.fontSize);
  }

  /** 生成「编辑与新建」列表项的当前配置摘要。 */
  private editorSummaryLabel(): Resource {
    const tapOn: boolean = this.vm.doubleTapToEdit;
    if (this.vm.newNoteLocationMode === 'current') {
      return tapOn ? $r('app.string.design_more_editor_sub_current_on') :
        $r('app.string.design_more_editor_sub_current_off');
    }
    if (this.vm.newNoteLocationMode === 'folder' && this.vm.newNoteFolder.length > 0) {
      return tapOn ? $r('app.string.design_more_editor_sub_folder_on', this.vm.newNoteFolder) :
        $r('app.string.design_more_editor_sub_folder_off', this.vm.newNoteFolder);
    }
    return tapOn ? $r('app.string.design_more_editor_sub_root_on') :
      $r('app.string.design_more_editor_sub_root_off');
  }

  /** 生成「关于」列表项的版本号摘要。 */
  private aboutSummaryLabel(): Resource {
    if (this.appVersionName.length > 0) {
      return $r('app.string.design_more_about_version_sub', this.appVersionName);
    }
    return $r('app.string.design_more_about_sub');
  }

  @Builder
  moreListRow(entry: DesignMoreEntry) {
    Row({ space: 12 }) {
      Stack() {
        SymbolGlyph(entry.symbol)
          .fontSize(20)
          .fontColor([$r('app.color.design_accent')])
          .width(22)
          .height(22)
      }
      .width(40)
      .height(40)
      .borderRadius(20)
      .backgroundColor($r('app.color.design_elevated'))

      Column({ space: 2 }) {
        Text(entry.title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.design_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(entry.sub)
          .fontSize(12)
          .fontColor($r('app.color.design_text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(14)
        .fontColor([$r('app.color.design_text_secondary')])
        .width(16)
        .height(16)
        .opacity(0.6)
    }
    .width('100%')
    .padding(14)
    .hoverEffect(HoverEffect.Highlight)
    .onClick(() => {
      this.onMoreEntry(entry.keyId);
    })
  }

  // ==================== FAB 气泡菜单 ====================

  /** FAB 系统 ContextMenu 内容：日记 / 新建笔记 / 模板中心三项。 */
  @Builder
  fabMenuBuilder() {
    Menu() {
      ForEach(this.bubbleActions, (action: DesignBubbleAction) => {
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier(action.symbol)
            .fontColor([$r('app.color.design_accent')]),
          content: action.label
        })
          .onClick(() => {
            this.onBubbleAction(action.keyId);
          })
      }, (action: DesignBubbleAction) => action.keyId)
    }
  }

  // ==================== 私有逻辑 ====================

  /** 滑块指示器 x 坐标（vp）：页签槽位 + 手势偏移换算，带边界收敛。 */
  @Computed
  get sliderXVp(): number {
    const slotVp: number = this.capsuleWidthVp / this.tabDefs.length;
    if (slotVp <= 0 || this.swiperWidthVp <= 0) {
      return 0;
    }
    let xVp: number = slotVp * this.currentTabIndex + (slotVp - SLIDER_WIDTH_VP) / 2
      - (this.swipeOffsetVp / this.swiperWidthVp) * slotVp;
    const maxXVp: number = this.capsuleWidthVp - SLIDER_WIDTH_VP;
    if (xVp < 0) {
      xVp = 0;
    }
    if (xVp > maxXVp) {
      xVp = maxXVp;
    }
    return xVp;
  }

  /** 是否已有搜索条件（关键词或选中标签）。 */
  @Computed
  get hasSearched(): boolean {
    return this.searchVm.keyword.trim().length > 0 || this.searchVm.activeTag.length > 0;
  }

  /** 搜索结果计数文案。 */
  @Computed
  get searchCountLabel(): ResourceStr {
    if (this.searchVm.rows.length > 0) {
      return $r('app.string.design_search_result_count', this.searchVm.rows.length);
    }
    return $r('app.string.design_search_no_result');
  }

  /** 读取系统避让区：状态栏、导航条与挖孔区四向避让，并订阅实时变化。 */
  private loadWindowInsets(): void {
    const context = this.getUIContext().getHostContext();
    if (context === undefined) {
      return;
    }
    window.getLastWindow(context).then((win: window.Window) => {
      if (this.disposed) {
        // aboutToDisappear 已解绑键盘回调，此处置订阅会泄漏到下次进入页面。
        return;
      }
      this.mainWindow = win;
      this.refreshWindowAvoidAreas(win);
      this.syncSystemBarColors(this.darkModeListener !== null ? this.darkModeListener.matches : false);
      try {
        win.on('avoidAreaChange', this.avoidAreaCallback);
      } catch (error) {
        const err = error as BusinessError;
        LOG.error(`subscribe avoidAreaChange failed, code=${err.code}, message=${err.message}`);
      }
      // 订阅键盘高度变化：键盘弹出时按高度抬升编辑区，使编辑工具栏紧贴键盘上沿。
      win.on('keyboardHeightChange', this.keyboardCallback);
      // 仅 2in1 沉浸态订阅三键区；平板返回居中多窗胶囊，盲目避让会压垮顶栏。
      if (ImmersiveWindow.isTargetDevice()) {
        try { this.updateDecorAvoid(win.getTitleButtonRect()); } catch (_err) {
          LOG.debug('getTitleButtonRect unsupported');
        }
        try { win.on('windowTitleButtonRectChange', this.titleButtonRectCallback); } catch (_err) {
          LOG.error('subscribe windowTitleButtonRectChange failed');
        }
      } else {
        this.decorAvoidWidthVp = 0;
      }
    }).catch((error: BusinessError) => {
      LOG.error(`load window insets failed, code=${error.code}, message=${error.message}`);
    });
  }

  /** 按系统栏、手势导航条与摄像头挖孔计算四向安全避让（vp）。 */
  private refreshWindowAvoidAreas(win: window.Window): void {
    try {
      const ui: UIContext = this.getUIContext();
      const system = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const nav = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const cutout = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);
      const topVp: number = ui.px2vp(Math.max(system.topRect.height, cutout.topRect.height));
      const bottomVp: number = ui.px2vp(Math.max(system.bottomRect.height, nav.bottomRect.height,
        cutout.bottomRect.height));
      const leftVp: number = ui.px2vp(Math.max(system.leftRect.width, cutout.leftRect.width));
      const rightVp: number = ui.px2vp(Math.max(system.rightRect.width, cutout.rightRect.width));
      if (topVp !== this.topInset) {
        this.topInset = topVp;
      }
      if (bottomVp !== this.bottomInset) {
        this.bottomInset = bottomVp;
      }
      if (leftVp !== this.leftInset) {
        this.leftInset = leftVp;
      }
      if (rightVp !== this.rightInset) {
        this.rightInset = rightVp;
      }
    } catch (error) {
      const err = error as BusinessError;
      LOG.error(`refresh avoid area failed, code=${err.code}, message=${err.message}`);
    }
  }

  /** 沉浸全屏模式下同步系统状态栏与导航条前景色，确保深浅主题下图标文字清晰对比。 */
  private syncSystemBarColors(isDark: boolean): void {
    this.isDarkMode = isDark;
    if (this.mainWindow === undefined) {
      return;
    }
    const contentColor: string = ImmersiveChrome.statusBarContentColor(isDark);
    try {
      this.mainWindow.setWindowSystemBarProperties({
        statusBarContentColor: contentColor,
        navigationBarContentColor: contentColor
      }).catch((error: BusinessError): void => {
        LOG.debug(`setWindowSystemBarProperties ignored, code=${error.code}, message=${error.message}`);
      });
    } catch (error) {
      const err = error as BusinessError;
      LOG.debug(`setWindowSystemBarProperties unsupported, code=${err.code}`);
    }
  }

  /**
   * 按三键区矩形更新顶栏避让宽度。
   * rect 位于窗口右上角：right=三键区右边界距窗口右缘的水平距离，width=三键区宽度（均 vp）。
   * 避让宽度 = right + width + 安全间距；无装饰窗口 rect 全 0，保持 0 不避让。
   */
  private updateDecorAvoid(rect: window.TitleButtonRect): void {
    const rightVp: number = Number(rect.right) || 0;
    const widthVp: number = Number(rect.width) || 0;
    const avoidVp: number = ImmersiveWindow.computeDecorAvoidWidthVp(
      rightVp, widthVp, ImmersiveWindow.isTargetDevice());
    if (avoidVp !== this.decorAvoidWidthVp) {
      LOG.info(`decor avoid width updated: ${avoidVp}vp (right=${rightVp}, width=${widthVp})`);
      this.decorAvoidWidthVp = avoidVp;
    }
  }

  /**
   * 2in1 沉浸态：顶栏空白热区按下拖动自由窗口（startMoving 后系统接管移动）。
   * 仅 2in1 目标设备调用；非自由窗口形态由 catch 静默降级。
   */
  private startWindowMoving(): void {
    if (!ImmersiveWindow.isTargetDevice() || this.mainWindow === undefined) {
      return;
    }
    try {
      this.mainWindow.startMoving().catch((error: BusinessError): void => {
        LOG.debug(`startMoving ignored, code=${error.code}, message=${error.message}`);
      });
    } catch (error) {
      const err = error as BusinessError;
      LOG.debug(`startMoving failed, code=${err.code}, message=${err.message}`);
    }
  }

  /** 切换页签：驱动 Swiper 并让滑块弹性滑向目标。 */
  private changeTab(index: number): void {
    if (index === this.currentTabIndex) {
      return;
    }
    this.swiperController.changeIndex(index, true);
    this.springIndicatorTo(index);
  }

  /** 滑块弹性归位：springMotion 物理弹簧曲线。 */
  private springIndicatorTo(targetIndex: number): void {
    const clamped: number = Math.max(0, Math.min(this.tabDefs.length - 1, targetIndex));
    this.getUIContext().animateTo({ curve: curves.springMotion(0.35, 0.85) }, () => {
      this.currentTabIndex = clamped;
      this.swipeOffsetVp = 0;
      this.indicatorScale = 1;
    });
    // 工作台模式下调用 changeTab 时 Swiper 未挂载，changeIndex 静默失效；
    // 同步初始索引，保证返回首页重挂载后页面与滑块高亮一致，
    // 否则点击高亮页签会因索引相等直接 return，用户被卡在错误页面。
    this.homeInitialTabIndex = clamped;
    if (clamped === 1 && this.vm.currentVault.id > 0 &&
      this.searchVm.searchMode === 1 && this.searchVm.tagChips.length === 0) {
      this.runSearch();
    }
  }

  /** 打开工作台目的地：处理携带参数；空栈压栈（窄屏全屏 / 宽屏占位分栏），已挂载仅更新状态。 */
  private openWorkspace(params: Record<string, Object>): void {
    this.showFolderDrawer = false;
    this.drawerDragDeltaVp = 0;
    const openPathRaw: Object | undefined = params['openPath'];
    const openPath: string = typeof openPathRaw === 'string' ? openPathRaw : '';
    if (openPath.length > 0) {
      this.syncVm.dismissHandoffHint();
      // 读取失败（权限/IO）时 openNote 会 reject：此处 fire-and-forget，必须就地吞掉并记日志，
      // 否则成为未处理拒绝且工作台已压栈却无内容。
      this.vm.openNote(openPath).catch((error: BusinessError): void => {
        LOG.warn(`open workspace note failed, code=${error.code}`);
      });
    }
    if (this.navPathStack.size() === 0) {
      this.navPathStack.pushPathByName('workspace', undefined);
    }
  }

  /** 退出工作台：窄屏弹栈回首页并恢复会话；宽屏 Split 常驻分栏，仅关闭笔记回到空态占位。 */
  private exitWorkspace(): void {
    this.setEditorKeyboardMode(false);
    if (this.isWide) {
      this.vm.closeNote();
      this.refreshDerivedViews();
      return;
    }
    this.homeInitialTabIndex = this.currentTabIndex;
    this.homeInitialSubTab = this.filesSegment;
    this.navPathStack.pop();
    this.refreshAfterReturn();
  }

  /** 收起工作台聚焦首页（标签搜索等场景）：窄屏弹栈；宽屏分栏常驻，保留编辑现场仅切页签。 */
  private collapseWorkspaceToHome(): void {
    this.setEditorKeyboardMode(false);
    if (!this.isWide && this.navPathStack.size() > 0) {
      this.homeInitialTabIndex = this.currentTabIndex;
      this.homeInitialSubTab = this.filesSegment;
      this.navPathStack.pop();
      this.refreshAfterReturn();
    }
  }

  /**
   * 应用键盘避让策略。
   * 窄屏（底部悬浮导航栏形态）下，编辑区进入键盘交互态时改用 NONE 避让：
   * 页面不被压缩，仅编辑工具栏贴在键盘上沿；其余场景保持 RESIZE
   * （弹窗与浮层不会被键盘遮挡）。
   */
  private applyKeyboardAvoidMode(): void {
    const useNone: boolean = this.noneAvoidActive();
    const mode: KeyboardAvoidMode = useNone ? KeyboardAvoidMode.NONE : KeyboardAvoidMode.RESIZE;
    this.getUIContext().setKeyboardAvoidMode(mode);
  }

  /** 任一全局模态浮层处于打开态（需保证键盘弹出走 RESIZE 避让，关闭后恢复编辑态策略）。 */
  private hasGlobalOverlayOpen(): boolean {
    return this.showCreateVaultDialog || this.showSyncPanel || this.showVaultManager ||
      this.showHomeTrashSheet || this.templateSheetMode.length > 0 ||
      this.settingsSheetMode !== SettingsSheetMode.NONE || this.homeMenuVisible ||
      this.homeDialogOpen || this.homePreviewImageUri.length > 0;
  }

  /** NONE 避让是否生效（页面不被压缩，需手动让出键盘高度）。 */
  private noneAvoidActive(): boolean {
    return this.editorKeyboardMode && this.navPathStack.size() > 0 && !this.isWide &&
      !this.hasGlobalOverlayOpen();
  }

  /** 打开全局模板中心浮层（'create' 从模板新建 | 'insert' 向当前笔记光标处插入）。 */
  private openTemplateSheet(mode: string): void {
    if (this.vm.vaults.length === 0) {
      this.openCreateVaultDialog(false);
      return;
    }
    if (mode === 'insert' && (this.vm.selectedPath.length === 0 || this.vm.isExternalMode)) {
      this.toast($r('app.string.msg_no_note_selected'));
      return;
    }
    this.templateSheetMode = mode;
    this.templateSheetOpen = true;
    this.applyKeyboardAvoidMode();
  }

  /** 关闭全局模板中心半模态并恢复键盘避让策略。 */
  private closeTemplateSheet(): void {
    if (this.templateSheetMode.length === 0) {
      return;
    }
    this.templateSheetOpen = false;
  }

  /** 将渲染后的模板内容插入当前笔记（非编辑态先自动进入编辑态）。 */
  private insertTemplateIntoEditor(rendered: TemplateRenderResult): void {
    if (this.vm.selectedPath.length === 0 || this.vm.isExternalMode) {
      return;
    }
    if (this.vm.editMode) {
      if (this.vm.onInsertTemplateAtCaret !== null) {
        this.vm.onInsertTemplateAtCaret(rendered);
      }
      this.toast($r('app.string.msg_template_inserted'));
      return;
    }
    this.vm.startEditWithTemplateInsert(rendered);
    this.toast($r('app.string.msg_template_inserted'));
  }

  /** 首页路由参数是否已处理（防重入）。 */
  private launchHandled: boolean = false;

  /**
   * 处理外部启动路由参数：
   * openPath 打开笔记（进工作台）、expandPath 在首页目录原地定位、
   * action 打开指定面板（templates / vaults / settings）。
   */
  private handleLaunchParams(): void {
    if (this.launchHandled) {
      return;
    }
    const params: Record<string, Object> | undefined =
      this.getUIContext().getRouter().getParams() as Record<string, Object> | undefined;
    if (params === undefined) {
      return;
    }
    this.launchHandled = true;
    const openPathRaw: Object | undefined = params['openPath'];
    const openPath: string = typeof openPathRaw === 'string' ? openPathRaw : '';
    if (openPath.length > 0) {
      this.openWorkspace({ 'openPath': openPath });
      return;
    }
    const expandPathRaw: Object | undefined = params['expandPath'];
    const expandPath: string = typeof expandPathRaw === 'string' ? expandPathRaw : '';
    if (expandPath.length > 0) {
      this.filesSegment = 0;
      this.homeInitialSubTab = 0;
      this.currentFolderPath = expandPath;
      return;
    }
    const actionRaw: Object | undefined = params['action'];
    const action: string = typeof actionRaw === 'string' ? actionRaw : '';
    if (action === 'templates') {
      this.openTemplateSheet('create');
      return;
    }
    if (action === 'vaults') {
      this.showVaultManager = true;
      return;
    }
    if (action === 'settings') {
      this.openSettingsSheet(SettingsSheetMode.APPEARANCE);
    }
  }

  /** 消费桌面长按快捷方式注入的动作（quick_note / daily_note / search）。 */
  private consumeShortcutAction(): void {
    const action: string = AbilityContextHolder.pendingShortcutAction;
    const notePath: string = AbilityContextHolder.pendingShortcutNotePath;
    const taskText: string = AbilityContextHolder.pendingShortcutTaskText;
    if (action.length === 0) { return; }
    AbilityContextHolder.pendingShortcutAction = '';
    AbilityContextHolder.pendingShortcutNotePath = ''; AbilityContextHolder.pendingShortcutTaskText = '';
    if (action === 'quick_add_task') {
      const ctx = this.getUIContext().getHostContext();
      if (ctx !== undefined && this.vm.currentVault.id > 0) {
        openQuickAddTaskDialog(this.getUIContext(), (text: string): void => {
          appendQuickTaskToToday(ctx, this.vm.currentVault, this.vm.dailyNoteFolder, this.vm.dailyNoteMonthlySubdir, text)
            .then((ok: boolean): void => { if (ok) { this.vm.refreshAfterSyncChanges().catch((): void => {}); this.toast('已添加到今日日记'); } })
            .catch((): void => { this.toast('添加待办失败'); });
        });
      }
      return;
    }
    if (action === 'open_note' && notePath.length > 0) {
      const encoded: string = FormTaskLocator.encode(taskText);
      this.vm.openNote(notePath).then((): void => { this.openWorkspace({}); if (encoded.length > 0) { setTimeout((): void => { this.vm.onScrollToHeading(encoded); }, 420); } }).catch((): void => {});
      return;
    }
    if (action === 'quick_note') {
      this.createNoteAndJump();
      return;
    }
    if (action === 'daily_note') {
      this.openDailyAndJump();
      return;
    }
    if (action === 'search') {
      this.collapseWorkspaceToHome();
      this.changeTab(1);
    }
  }

  /** 消费文件管理器或其他应用传入的待打开外部 Markdown URI（冷/热启动共用）。 */
  private consumePendingOpenUri(): void {
    const uri: string = AbilityContextHolder.pendingOpenUri;
    if (uri.length === 0) {
      return;
    }
    AbilityContextHolder.pendingOpenUri = '';
    this.pendingExternalImport = false;
    this.pendingExternalEditAfter = false;
    const openExternal = (): void => {
      this.dismissAllModalsForExternal();
      const ok: boolean = this.vm.openExternalUri(uri);
      if (!ok) {
        this.toast($r('app.string.msg_external_read_failed'));
        return;
      }
      if (this.navPathStack.size() === 0) {
        this.openWorkspace({});
      }
    };
    if (this.vm.editMode && this.vm.draftBuffer !== this.vm.noteContent &&
      this.vm.selectedPath.length > 0) {
      this.setEditorKeyboardMode(false);
      this.vm.saveDraft().then((): void => {
        this.syncNowIfAuto();
        openExternal();
      }).catch((error: BusinessError): void => {
        // 草稿保存失败也要继续打开外部文件：URI 已被消费，静默丢弃
        // 用户的「打开文件」意图比保留一次失败的保存更糟。
        LOG.error(`save draft before open external failed: ${error.message}`);
        openExternal();
      });
      return;
    }
    this.setEditorKeyboardMode(false);
    openExternal();
  }

  /** 打开外部文件前先收起可能遮挡正文的首页弹层/弹窗。 */
  private dismissAllModalsForExternal(): void {
    this.showSyncPanel = false;
    this.showVaultManager = false;
    this.settingsSheetMode = SettingsSheetMode.NONE;
    this.settingsSheetOpen = false;
    this.vaultDialogHandle.close();
    this.homeMenuVisible = false;
    this.homeDialogHandle.close();
    this.templateSheetMode = '';
    this.templateSheetOpen = false;
  }

  /** 处理外部只读预览导入仓库请求；若尚无仓库则先弹出建库对话框。 */
  private handleImportExternalRequest(editAfter: boolean): void {
    if (!this.vm.isExternalMode) {
      return;
    }
    if (this.vm.vaults.length === 0) {
      this.pendingExternalImport = true;
      this.pendingExternalEditAfter = editAfter;
      this.openCreateVaultDialog(false);
      return;
    }
    this.finishImportExternal(editAfter);
  }

  /** 执行外部预览文件落盘导入，并按需进入编辑态。 */
  private async finishImportExternal(editAfter: boolean): Promise<void> {
    try {
      const importedPath: string = await this.vm.importExternalToVault();
      if (importedPath.length === 0) {
        this.toast($r('app.string.msg_create_failed'));
        return;
      }
      this.toast($r('app.string.msg_external_imported', importedPath));
      this.syncNowIfAuto();
      if (editAfter) {
        this.vm.startEdit();
      }
    } catch (error) {
      // handleImportExternalRequest 以 fire-and-forget 调用本方法，
      // 写盘失败若无兜底将成为未处理拒绝且用户无任何反馈。
      const err = error as BusinessError;
      LOG.error(`import external failed: ${err.message}`);
      this.toast($r('app.string.msg_create_failed'));
    }
  }

  /** 关闭外部 Markdown 只读预览，回到首页或恢复既有会话。 */
  private closeExternalPreview(): void {
    this.pendingExternalImport = false;
    this.pendingExternalEditAfter = false;
    this.vm.closeNote();
    this.exitWorkspace();
  }

  /** 进入 / 退出编辑区键盘交互态。 */
  private setEditorKeyboardMode(active: boolean): void {
    if (this.editorKeyboardMode === active) {
      return;
    }
    this.editorKeyboardMode = active;
    this.applyKeyboardAvoidMode();
  }

  /** 将同步视图模型绑定到当前仓库，重建定时器并按需触发无感同步。 */
  private async bindSyncToCurrentVault(): Promise<void> {
    this.stopAutoSyncTimer();
    const targetVault: VaultInfo = this.vm.currentVault;
    await this.syncVm.bindVault(targetVault, this.vm.vaults);
    if (this.disposed || this.vm.currentVault.id !== targetVault.id) {
      return;
    }
    this.syncReady = true;
    this.restartAutoSyncTimer();
    this.maybeTriggerLaunchSync();
    this.checkExternalExtensionChanges();
  }

  /** 启动后检查备份恢复标记与分享/卡片扩展落盘通知。 */
  private handlePostInitExtensionHooks(context: common.Context): void {
    ExtensionBridge.consumeBackupRestored(context).then(async (restored: boolean): Promise<void> => {
      if (this.disposed) {
        return;
      }
      if (restored) {
        await this.vm.refreshAfterSyncChanges();
        this.refreshDerivedViews();
        await this.syncVm.auditRestoredCredentials(this.vm.vaults);
      }
      this.checkExternalExtensionChanges();
    }).catch((_error: BusinessError): void => {
      this.checkExternalExtensionChanges();
    });
  }

  /** 检查并消费 ShareExtensionAbility / FormExtensionAbility 写入当前仓库的变更（按 vaultId 隔离消费）。 */
  private checkExternalExtensionChanges(): void {
    const context = this.getUIContext().getHostContext();
    const vaultId: number = this.vm.currentVault.id;
    if (context === undefined || this.disposed || vaultId <= 0) {
      return;
    }
    ExtensionBridge.consumeShareSavedForVault(context, vaultId)
      .then((payload: ShareNotifyPayload | null): void => {
        if (payload === null || this.disposed || vaultId !== this.vm.currentVault.id) {
          return;
        }
        this.vm.refreshAfterSyncChanges().then((): void => {
          if (this.disposed) {
            return;
          }
          this.refreshDerivedViews();
          this.syncNowIfAuto();
          this.toast($r('app.string.msg_ext_share_synced'));
        }).catch((error: BusinessError): void => {
          LOG.warn(`refresh after extension save failed: ${error.message}`);
        });
      }).catch((_error: BusinessError): void => {
      });
  }

  private shouldShowMissingCredBanner(): boolean {
    return this.syncVm.activeVaultMissingCredential &&
      this.vm.currentVault.id > 0 &&
      !this.dismissedMissingCredVaultIds.includes(this.vm.currentVault.id);
  }

  /** 首页通知条区域：WebDAV 凭据缺失提醒（响应式不变量驱动）+ 跨端同步接续编辑条。 */
  @Builder
  homeNoticeBanners() {
    if (this.shouldShowMissingCredBanner() || (this.syncVm.handoffHint !== null &&
      this.syncVm.handoffHint.vaultId === this.vm.currentVault.id)) {
      Column({ space: 8 }) {
        if (this.shouldShowMissingCredBanner()) {
          Row({ space: 10 }) {
            SymbolGlyph($r('sys.symbol.info_circle'))
              .fontSize(16)
              .fontColor([$r('app.color.design_tint_ochre_fg')])
              .width(18)
              .height(18)
              .flexShrink(0)
            Text($r('app.string.backup_restore_cred_hint'))
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.design_text_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            Text($r('app.string.backup_restore_cred_action'))
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.design_accent'))
              .maxLines(1)
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .borderRadius(12)
              .backgroundColor($r('app.color.design_accent_weak'))
              .flexShrink(0)
              .onClick(() => {
                this.showSyncPanel = true;
              })
            Stack() {
              SymbolGlyph($r('sys.symbol.xmark'))
                .fontSize(12)
                .fontColor([$r('app.color.design_text_secondary')])
                .width(14)
                .height(14)
            }
            .width(24)
            .height(24)
            .borderRadius(12)
            .flexShrink(0)
            .alignContent(Alignment.Center)
            .onClick(() => {
              const vid: number = this.vm.currentVault.id;
              if (vid > 0 && !this.dismissedMissingCredVaultIds.includes(vid)) {
                this.dismissedMissingCredVaultIds = [...this.dismissedMissingCredVaultIds, vid];
              }
            })
          }
          .width('100%')
          .padding({ left: 12, right: 10, top: 8, bottom: 8 })
          .borderRadius(14)
          .backgroundColor($r('app.color.design_tint_ochre_bg'))
          .border({ width: 1, color: $r('app.color.design_stroke') })
          .alignItems(VerticalAlign.Center)
        }

        if (this.syncVm.handoffHint !== null &&
          this.syncVm.handoffHint.vaultId === this.vm.currentVault.id) {
          Row({ space: 10 }) {
            SymbolGlyph($r('sys.symbol.clock'))
              .fontSize(16)
              .fontColor([$r('app.color.design_accent')])
              .width(18)
              .height(18)
              .flexShrink(0)
            Text($r('app.string.handoff_banner_title', this.syncVm.handoffHint.title))
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.design_text_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            Text($r('app.string.handoff_banner_action'))
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.design_on_accent'))
              .maxLines(1)
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .borderRadius(12)
              .backgroundColor($r('app.color.design_accent'))
              .flexShrink(0)
              .onClick(() => {
                const hint: SyncHandoffHint | null = this.syncVm.handoffHint;
                this.syncVm.dismissHandoffHint();
                if (hint !== null) {
                  this.openWorkspace({ 'openPath': hint.path });
                }
              })
            Stack() {
              SymbolGlyph($r('sys.symbol.xmark'))
                .fontSize(12)
                .fontColor([$r('app.color.design_text_secondary')])
                .width(14)
                .height(14)
            }
            .width(24)
            .height(24)
            .borderRadius(12)
            .flexShrink(0)
            .alignContent(Alignment.Center)
            .onClick(() => {
              this.syncVm.dismissHandoffHint();
            })
          }
          .width('100%')
          .padding({ left: 12, right: 10, top: 8, bottom: 8 })
          .borderRadius(14)
          .backgroundColor($r('app.color.design_tint_violet_bg'))
          .border({ width: 1, color: $r('app.color.design_stroke') })
          .alignItems(VerticalAlign.Center)
        }
      }
      .width('100%')
      .padding({ bottom: 8 })
    }
  }

  /** 启动后首次同时就绪时触发一次轻量无感同步。 */
  private maybeTriggerLaunchSync(): void {
    if (!this.initReady || !this.syncReady ||
      !this.syncVm.isActiveVaultAutoSyncReady(this.vm.currentVault.id)) {
      return;
    }
    this.syncVm.requestPassiveSync(this.vm.currentVault);
  }

  /** 自动同步开启时防抖合并触发同步（保存 / 新建 / 删除后调用，不丢连续编辑）。 */
  private syncNowIfAuto(): void {
    if (!this.syncVm.isActiveVaultAutoSyncReady(this.vm.currentVault.id)) {
      return;
    }
    this.syncVm.scheduleAutoSync(this.vm.currentVault);
  }

  /** 依据当前仓库自动同步开关重建周期同步定时器。 */
  private restartAutoSyncTimer(): void {
    this.stopAutoSyncTimer();
    if (!this.syncVm.isActiveVaultAutoSyncReady(this.vm.currentVault.id)) {
      return;
    }
    this.autoSyncTimer = setInterval((): void => {
      this.syncNowIfAuto();
    }, DesignIndex.AUTO_SYNC_INTERVAL_MS);
  }

  private stopAutoSyncTimer(): void {
    if (this.autoSyncTimer >= 0) {
      clearInterval(this.autoSyncTimer);
      this.autoSyncTimer = -1;
    }
  }

  /** 气泡菜单动作分发。 */
  private onBubbleAction(keyId: string): void {
    if (this.vm.vaults.length === 0) {
      this.openCreateVaultDialog(false);
      return;
    }
    if (keyId === 'bubble_daily') {
      this.openDailyAndJump();
      return;
    }
    if (keyId === 'bubble_note') {
      this.createNoteAndJump();
      return;
    }
    if (keyId === 'bubble_template') {
      this.openTemplateSheet('create');
      return;
    }
  }

  /** 打开今天的日记并跳转工作台（新建日记自动进入编辑态）。 */
  private openDailyAndJump(): void {
    if (this.vm.vaults.length === 0) {
      this.openCreateVaultDialog(false);
      return;
    }
    this.vm.openDailyNote().then((ok: boolean): void => {
      if (ok) {
        // 不传 openPath：openNote 会经 applyDocument 复位编辑态，
        // createNote/openDailyNote 内部已完成打开并进入编辑，直接切换视图即可。
        this.openWorkspace({});
      }
    }).catch((error: BusinessError): void => {
      LOG.error(`open daily note failed: ${error.message}`);
    });
  }

  /** 新建空白笔记并跳转工作台编辑态。 */
  private createNoteAndJump(): void {
    if (this.vm.vaults.length === 0) {
      this.openCreateVaultDialog(false);
      return;
    }
    this.vm.createNote().then((): void => {
      this.openWorkspace({});
    }).catch((error: BusinessError): void => {
      LOG.error(`create note failed: ${error.message}`);
    });
  }

  /** 打开外观 / 维护设置半模态（mode 决定落地分栏，open 驱动 bindSheet）。 */
  private openSettingsSheet(mode: number): void {
    this.settingsSheetMode = mode;
    this.settingsSheetOpen = true;
  }

  /** 更多页工具与设置行入口分发。 */
  private onMoreEntry(keyId: string): void {
    if (keyId === 'm_daily') {
      this.openDailyAndJump();
      return;
    }
    if (keyId === 'm_templates') {
      this.openTemplateSheet('create');
      return;
    }
    if (keyId === 'm_vaults') {
      this.showVaultManager = true;
      return;
    }
    if (keyId === 'm_sync') {
      this.showSyncPanel = true;
      return;
    }
    if (keyId === 'm_backup') {
      this.openSettingsSheet(SettingsSheetMode.MAINTENANCE);
      return;
    }
    if (keyId === 'm_trash') {
      this.showHomeTrashSheet = true;
      return;
    }
    if (keyId === 'm_appearance') {
      this.openSettingsSheet(SettingsSheetMode.APPEARANCE);
      return;
    }
    if (keyId === 'm_editor') {
      this.openSettingsSheet(SettingsSheetMode.EDITOR);
      return;
    }
    if (keyId === 'm_about') {
      this.openSettingsSheet(SettingsSheetMode.ABOUT);
      return;
    }
  }

  /** 工作台上报的标签点击：回首页搜索页并定位该标签下的笔记。 */
  private openWorkspaceTagSearch(tag: string): void {
    this.changeTab(1);
    if (this.vm.currentVault.id > 0) {
      this.searchVm.setMode(this.vm.currentVault.id, 1).then((): void => {
        this.searchVm.selectTag(this.vm.currentVault.id, tag).catch((error: BusinessError): void => {
          LOG.error(`open workspace tag search failed: ${error.message}`);
        });
      }).catch((error: BusinessError): void => {
        LOG.error(`set tag search mode failed: ${error.message}`);
      });
    }
  }

  /** 搜索输入防抖。 */
  private onSearchKeywordChange(value: string): void {
    if (value.length === 0) {
      this.clearSearch();
      return;
    }
    this.searchVm.keyword = value;
    if (this.searchDebounceId >= 0) {
      clearTimeout(this.searchDebounceId);
    }
    this.searchDebounceId = setTimeout((): void => {
      this.runSearch();
    }, SEARCH_DEBOUNCE_MS);
  }

  /** 清空搜索并复位结果。 */
  private clearSearch(): void {
    if (this.searchDebounceId >= 0) {
      clearTimeout(this.searchDebounceId);
      this.searchDebounceId = -1;
    }
    this.searchVm.keyword = '';
    this.runSearch();
  }

  /** 执行搜索（结果与高亮行由 SearchViewModel 单源派生）。 */
  private runSearch(): void {
    if (this.vm.currentVault.id <= 0) {
      return;
    }
    this.searchVm.search(this.vm.currentVault.id, this.searchVm.keyword).catch((error: BusinessError): void => {
      LOG.error(`search failed: ${error.message}`);
    });
  }

  /** 切换搜索模式（0 全文 / 1 标签 / 2 属性）。 */
  private switchSearchMode(mode: number): void {
    if (this.vm.currentVault.id <= 0) {
      return;
    }
    if (this.searchDebounceId >= 0) {
      clearTimeout(this.searchDebounceId);
      this.searchDebounceId = -1;
    }
    this.searchVm.setMode(this.vm.currentVault.id, mode).catch((error: BusinessError): void => {
      LOG.error(`switch search mode failed: ${error.message}`);
    });
  }

  /** 选中一个标签，展示该标签下的笔记。 */
  private selectTagChip(tag: string): void {
    if (this.vm.currentVault.id <= 0) {
      return;
    }
    this.searchVm.selectTag(this.vm.currentVault.id, tag).catch((error: BusinessError): void => {
      LOG.error(`select tag search failed: ${error.message}`);
    });
  }

  /** 从工作台返回：恢复最近会话（仓库/笔记/图谱/搜索）。 */
  private refreshAfterReturn(): void {
    this.vm.restoreSession().then((): void => {
      this.refreshDerivedViews();
    }).catch((error: BusinessError): void => {
      LOG.error(`restore session failed: ${error.message}`);
    });
  }

  /** 需要时刷新搜索结果。 */
  private refreshDerivedViews(): void {
    this.vm.refreshDayKey(); if (this.searchVm.searchMode === 1 ||
      this.searchVm.keyword.trim().length > 0 ||
      this.searchVm.activeTag.length > 0) {
      this.runSearch();
    }
  }

  private openHomeNoteCard(path: string): void {
    this.handleCardTap(() => {
      this.openWorkspace({ 'openPath': path });
    });
  }

  private openHomeNoteMore(path: string, x: number, y: number): void {
    this.handleCardTap(() => {
      this.openItemMenu(path, false, x, y);
    });
  }

  private toggleHomeBookmarkCard(path: string): void {
    this.handleCardTap(() => {
      this.vm.toggleBookmark(path);
    });
  }

  /** 触发长按操作菜单并置防误触标记（供列表/宫格卡片与条目共用的唯一入口）。 */
  private triggerCardLongPress(targetPath: string, targetIsDir: boolean, x: number, y: number): void {
    if (this.itemLongPressTimer >= 0) {
      clearTimeout(this.itemLongPressTimer);
      this.itemLongPressTimer = -1;
    }
    this.itemLongPressConsumed = true;
    this.openItemMenu(targetPath, targetIsDir, x, y);
  }

  /** 为首页笔记或目录条目构造统一长按手势修饰器。 */
  private longPressFor(path: string, isDir: boolean): ItemLongPressModifier {
    return new ItemLongPressModifier(
      path,
      isDir,
      (targetPath: string, targetIsDir: boolean, x: number, y: number): void => {
        this.triggerCardLongPress(targetPath, targetIsDir, x, y);
      },
      (): void => {
        this.scheduleClearLongPressConsumed();
      },
      (): void => {
        this.scheduleClearLongPressConsumed();
      }
    );
  }

  /** 长按抬手后延时清除防误触标志，吞掉长按末尾附带的 click。 */
  private scheduleClearLongPressConsumed(): void {
    if (this.itemLongPressTimer >= 0) {
      clearTimeout(this.itemLongPressTimer);
    }
    this.itemLongPressTimer = setTimeout((): void => {
      this.itemLongPressConsumed = false;
      this.itemLongPressTimer = -1;
    }, 180);
  }

  /** 统一点击守护：刚结束长按时吞掉抬手点击，其余情况正常执行。 */
  private handleCardTap(action: () => void): void {    if (this.itemLongPressConsumed) {
      this.itemLongPressConsumed = false;
      return;
    }
    action();
  }

  /** 打开首页条目操作菜单（供长按、更多按钮与右键共用；坐标为触发点窗口 vp）。 */
  private openItemMenu(path: string, isDir: boolean, x: number, y: number): void {
    if (path.length === 0) {
      return;
    }
    this.homeMenuIsDir = isDir;
    this.homeMenuPath = path;
    const pos: ContextMenuPosition = computeContextMenuPosition(
      x, y, 0, 0, this.screenWidthVp, this.screenHeightVp);
    this.homeMenuPlace = pos.placement;
    this.homeMenuX = pos.x;
    this.homeMenuY = pos.y;
    this.homeMenuVisible = true;
  }

  /** 首页条目操作菜单内容（系统 ContextMenu；目录与笔记分流，对齐原 TreeItemMenuSheet 能力）。 */
  @Builder
  homeItemMenuBuilder() {
    Menu() {
      if (this.homeMenuIsDir) {
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.folder')),
          content: $r('app.string.tree_open_folder')
        })
          .onClick(() => {
            this.selectFolderFilter(this.homeMenuPath);
          })
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.square_and_pencil')),
          content: $r('app.string.tree_new_note_here')
        })
          .onClick(() => {
            this.vm.createNote(this.homeMenuPath).then((): void => {
              this.onHomeNoteMutated();
              this.openWorkspace({});
            }).catch((error: BusinessError): void => {
              LOG.error(`create note in folder failed: ${error.message}`);
            });
          })
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.folder')),
          content: $r('app.string.tree_new_subfolder')
        })
          .onClick(() => {
            this.vm.pendingFolderPrefix = `${this.homeMenuPath}/`;
            this.openHomeDialog(DesignDialogKind.NEW_FOLDER, '');
          })
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.trash'))
            .fontColor([$r('app.color.design_danger')]),
          content: $r('app.string.action_delete_folder')
        })
          .contentFontColor($r('app.color.design_danger'))
          .onClick(() => {
            this.confirmTrashHomeFolder(this.homeMenuPath);
          })
      } else {
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.doc_plaintext')),
          content: $r('app.string.vault_card_open')
        })
          .onClick(() => {
            this.openWorkspace({ 'openPath': this.homeMenuPath });
          })
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier(NoteMenuIcons.SHARE_IMAGE),
          content: $r('app.string.action_share_image')
        })
          .onClick(() => {
            ShareNoteAction.run(this.vm, this.homeMenuPath, this.shareCardController);
          })
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier(this.vm.isBookmarked(this.homeMenuPath) ?
            $r('sys.symbol.star_fill') : $r('sys.symbol.star')),
          content: this.vm.isBookmarked(this.homeMenuPath) ?
            $r('app.string.bookmark_remove') : $r('app.string.bookmark_add')
        })
          .onClick(() => {
            this.vm.toggleBookmark(this.homeMenuPath).then((added: boolean): void => {
              this.toast(added ? $r('app.string.msg_bookmark_added') : $r('app.string.msg_bookmark_removed'));
            });
          })
        if (this.isWide && this.vm.selectedPath.length > 0 && this.vm.selectedPath !== this.homeMenuPath) {
          MenuItem({
            symbolStartIcon: new SymbolGlyphModifier(NoteMenuIcons.SPLIT),
            content: $r('app.string.action_split')
          })
            .onClick(() => {
              this.vm.openSecondary(this.homeMenuPath).then((): void => {
                this.openWorkspace({});
              });
            })
        }
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier(NoteMenuIcons.RENAME),
          content: $r('app.string.action_rename')
        })
          .onClick(() => {
            this.openHomeDialog(DesignDialogKind.RENAME, this.homeMenuPath);
          })
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier(NoteMenuIcons.MOVE),
          content: $r('app.string.action_move')
        })
          .onClick(() => {
            this.openHomeDialog(DesignDialogKind.MOVE, this.homeMenuPath);
          })
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier(NoteMenuIcons.SHARE_NOTE),
          content: $r('app.string.action_share_note')
        })
          .onClick(() => {
            shareNoteAction(this.vm, this.homeMenuPath, (msg: ResourceStr): void => {
              this.toast(msg);
            });
          })
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier(NoteMenuIcons.SAVE_AS),
          content: $r('app.string.action_save_as')
        })
          .onClick(() => {
            saveNoteAsAction(this.vm, this.homeMenuPath, (msg: ResourceStr): void => {
              this.toast(msg);
            });
          })
        MenuItem({
          symbolStartIcon: new SymbolGlyphModifier(NoteMenuIcons.TRASH)
            .fontColor([$r('app.color.design_danger')]),
          content: $r('app.string.action_trash')
        })
          .contentFontColor($r('app.color.design_danger'))
          .onClick(() => {
            this.confirmTrashHomeNote(this.homeMenuPath);
          })
      }
    }
  }

  /** 打开首页重命名 / 新建子目录 / 移动笔记对话框（系统 openCustomDialog）。 */
  private openHomeDialog(kind: string, targetPath: string): void {
    const params: DialogHostParams = new DialogHostParams();
    params.kind = kind;
    params.targetPath = targetPath;
    params.vm = this.vm;
    params.onNoteMutated = (): void => {
      this.onHomeNoteMutated();
    };
    this.homeDialogOpen = true;
    this.homeDialogHandle.open(this.getUIContext(), params, (): void => {
      this.homeDialogOpen = false;
    });
  }

  /** 首页确认将笔记移入回收站。 */
  private confirmTrashHomeNote(path: string): void {
    confirmTrashNoteAction(this.getUIContext(), this.vm, path, (): void => {
      this.onHomeNoteMutated();
    }, (msg: ResourceStr): void => {
      this.toast(msg);
    });
  }

  /** 首页确认将目录及其笔记移入回收站并删除空目录。 */
  private confirmTrashHomeFolder(dirPath: string): void {
    confirmTrashFolderAction(this.getUIContext(), this.vm, dirPath, (): void => {
      if (this.currentFolderPath === dirPath || this.currentFolderPath.startsWith(`${dirPath}/`)) {
        const lastSlash: number = dirPath.lastIndexOf('/');
        this.currentFolderPath = lastSlash > 0 ? dirPath.substring(0, lastSlash) : '';
      }
      this.onHomeNoteMutated();
    }, (msg: ResourceStr): void => {
      this.toast(msg);
    });
  }

  /** 首页完成增删改移后刷新衍生视图并在开启自动同步时触发同步。 */
  private onHomeNoteMutated(): void {
    this.refreshDerivedViews();
    this.syncNowIfAuto();
  }

  /** 从文件选择器导入 PEM 证书。 */
  private async pickCertFile(): Promise<void> {
    const context = this.getUIContext().getHostContext();
    if (context === undefined) {
      return;
    }
    try {
      const documentPicker = new picker.DocumentViewPicker(context);
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['.pem', '.crt', '.cer'];
      const uris: string[] = await documentPicker.select(options);
      if (uris.length === 0) {
        return;
      }
      const ok: boolean = await this.syncVm.importCert(uris[0]);
      if (!ok) {
        this.toast($r('app.string.msg_cert_import_failed'));
      }
    } catch (error) {
      const err = error as BusinessError;
      LOG.error(`pick cert failed, code=${err.code}, message=${err.message}`);
    }
  }

  /** 打开新建仓库对话框（系统 openCustomDialog；withSync 控制是否默认展开 WebDAV 同步配置）。 */
  private openCreateVaultDialog(withSync: boolean): void {
    const params: DialogHostParams = new DialogHostParams();
    params.kind = DesignDialogKind.CREATE_VAULT;
    params.vm = this.vm;
    params.initialWithSync = withSync;
    params.initialSyncUrl = this.vm.vaults.length === 0 ? this.syncVm.serverUrl : '';
    params.initialSyncUser = this.vm.vaults.length === 0 ? this.syncVm.username : '';
    params.initialSyncPass = this.vm.vaults.length === 0 ? this.syncVm.password : '';
    params.initialSyncRoot = this.vm.vaults.length === 0 ? this.syncVm.remoteRoot : 'onionnote';
    params.initialSkipCert = this.vm.vaults.length === 0 ? this.syncVm.skipCertVerify : false;
    params.onCreateVault = (request: CreateVaultRequest): void => {
      this.createVaultFromDialog(request);
    };
    this.showCreateVaultDialog = true;
    this.vaultDialogHandle.open(this.getUIContext(), params, (): void => {
      this.showCreateVaultDialog = false;
    });
  }

  /** 从首页 / 零仓库引导页导入 zip 仓库，导入完成后刷新主页与宽屏分栏。 */
  private async importVaultFromHome(): Promise<void> {
    const imported: boolean = await importVaultAction(this.getUIContext(), this.vm,
      (msg: ResourceStr): void => {
        this.toast(msg);
      });
    if (imported) {
      this.ensureSplitWorkspace();
      this.refreshDerivedViews();
    }
  }

  /** 新建仓库对话框确认：若同时启用 WebDAV 则跳过示例笔记直接从远端拉取，防止示例笔记污染已有库。 */
  private async createVaultFromDialog(request: CreateVaultRequest): Promise<void> {
    const shouldImportExternal: boolean = this.pendingExternalImport;
    const editAfterImport: boolean = this.pendingExternalEditAfter;
    this.pendingExternalImport = false;
    this.pendingExternalEditAfter = false;
    this.suppressVaultSyncBind = true;
    try {
      const hasSync: boolean = request.withSync && request.serverUrl.trim().length > 0;
      const seedDemo: boolean = !hasSync && !shouldImportExternal;
      if (request.location !== VaultLocationKind.SANDBOX) {
        const hostCtx = this.getUIContext().getHostContext();
        if (hostCtx !== undefined) {
          const outcome: CreateVaultOutcome =
            await PublicVaultCreator.create(hostCtx, this.vm, request.name, request.location, seedDemo,
              request.useExisting);
          if (outcome.folderMissing) {
            this.getUIContext().getPromptAction().showToast({
              message: $r('app.string.msg_vault_folder_missing')
            });
            return;
          }
          if (outcome.permissionDenied) {
            this.getUIContext().getPromptAction().showToast({
              message: $r('app.string.msg_public_dir_permission_denied')
            });
          }
        } else {
          await this.vm.createVault(request.name, seedDemo);
        }
      } else {
        await this.vm.createVault(request.name, seedDemo);
      }
      this.ensureSplitWorkspace();
      this.refreshDerivedViews();
      await this.applyCreateSyncConfig(request);
      if (shouldImportExternal && this.vm.isExternalMode) {
        await this.finishImportExternal(editAfterImport);
      }
    } catch (error) {
      const err = error as BusinessError;
      LOG.error(`create vault failed, code=${err.code}, message=${err.message}`);
      this.toast($r('app.string.msg_create_failed'));
    } finally {
      this.suppressVaultSyncBind = false;
    }
  }

  /** 新建仓库时先绑定到新仓库，再按需保存 WebDAV 配置、启用自动同步并触发首次同步。 */
  private async applyCreateSyncConfig(request: CreateVaultRequest): Promise<void> {
    await this.syncVm.bindVault(this.vm.currentVault, this.vm.vaults);
    this.syncReady = true;
    const url: string = request.serverUrl.trim();
    if (!request.withSync || url.length === 0) {
      this.restartAutoSyncTimer();
      return;
    }
    this.syncVm.serverUrl = url;
    this.syncVm.username = request.username.trim();
    this.syncVm.password = request.password;
    const root: string = request.remoteRoot.trim();
    this.syncVm.remoteRoot = root.length > 0 ? root : 'onionnote';
    this.syncVm.skipCertVerify = request.skipCertVerify;
    this.syncVm.autoSync = true;
    await this.syncVm.save();
    this.restartAutoSyncTimer();
    this.toast($r('app.string.msg_sync_config_saved'));
    await this.syncVm.runSync(this.vm.currentVault, false, true);
  }

  /** 安全闸门触发后弹出摘要确认框（切换远端目标 / 首次非空合并 / 批量移入回收站）。 */
  private showSyncSafetyConfirmDialog(): void {
    this.getUIContext().showAlertDialog({
      title: $r('app.string.sync_confirm_title'),
      message: this.syncVm.safetyAlertMessage(),
      primaryButton: {
        value: $r('app.string.dialog_cancel'),
        action: (): void => {
          this.syncVm.cancelPendingSync();
        }
      },
      secondaryButton: {
        value: $r('app.string.sync_confirm_proceed'),
        fontColor: $r('app.color.design_accent'),
        action: (): void => {
          this.syncVm.confirmPendingSync(this.vm.currentVault);
        }
      },
      alignment: DialogAlignment.Bottom
    });
  }

  /** 关键同步失败弹窗提醒（静默重试耗尽/认证类失败时触发，手动同步始终提醒）。 */
  private showSyncProblemDialog(message: string): void {
    this.getUIContext().showAlertDialog({
      title: $r('app.string.sync_problem_title'),
      message: this.syncVm.problemAlertMessage(message),
      primaryButton: {
        value: $r('app.string.dialog_cancel'),
        action: (): void => {
        }
      },
      secondaryButton: {
        value: $r('app.string.sync_conflict_alert_go'),
        fontColor: $r('app.color.design_accent'),
        action: (): void => {
          this.showSyncPanel = true;
        }
      },
      alignment: DialogAlignment.Bottom
    });
  }

  /** 检测到新的未处理冲突：弹窗提醒并可直接打开同步设置处理。 */
  private showSyncConflictAlertDialog(count: number): void {
    this.getUIContext().showAlertDialog({
      title: $r('app.string.sync_conflict_alert_title'),
      message: this.syncVm.conflictAlertMessage(count),
      primaryButton: {
        value: $r('app.string.dialog_cancel'),
        action: (): void => {
        }
      },
      secondaryButton: {
        value: $r('app.string.sync_conflict_alert_go'),
        fontColor: $r('app.color.design_accent'),
        action: (): void => {
          this.showSyncPanel = true;
        }
      },
      alignment: DialogAlignment.Bottom
    });
  }

  /** 轻提示（使用 UIContext 的 PromptAction，避免全局 promptAction 的弃用告警）。 */
  private toast(message: ResourceStr): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }
}
