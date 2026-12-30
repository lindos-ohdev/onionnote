<div align="center">

<img src="doc/screenshots/app-icon-1024.png" width="96" alt="洋葱笔记 应用图标"/>

# 洋葱笔记（OnionNote）

**HarmonyOS 原生 · 本地优先 · 双链 Markdown 知识库应用**

[![Version](https://img.shields.io/badge/version-v1.6.19-614CC7?style=flat-square)](AppScope/app.json5)
[![Platform](https://img.shields.io/badge/HarmonyOS-API%2024%2B%20(%E5%85%BC%E5%AE%B9%2026.0.0)-262321?style=flat-square)](#构建与运行)
[![ArkTS](https://img.shields.io/badge/ArkTS-ComponentV2%20%2B%20Trace-556F5A?style=flat-square)](#技术架构与模块结构)
[![Local-First](https://img.shields.io/badge/Storage-Local--First%20%2B%20WebDAV-7A6842?style=flat-square)](#五webdav-流式安全同步与本地快照备份)
[![License](https://img.shields.io/badge/License-MITNC--1.0-4B5563?style=flat-square)](LICENSE)

面向 HarmonyOS 生态的本地优先（Local-First）Markdown 知识库与双链笔记应用。<br/>
纯血 ArkTS 原生渲染与所见即所得写作 · HiDPI 表格与矢量图表 · 毫秒级 RDB / FTS5 中文检索引擎 · WebDAV 流式增量同步 · 全场景多端自适应。

[**华为应用市场邀请测试**](https://appgallery.huawei.com/apptest/iccQPCNYX4) · [**GitHub Release (v1.6.19)**](https://github.com/lindos-ohdev/onionnote/releases/tag/v1.6.19) · [界面预览](#界面预览) · [核心特性](#核心特性) · [架构设计](#技术架构与模块结构) · [构建与运行](#构建与运行)

<br/>

<img src="doc/promo/hero-banner.png" width="100%" alt="洋葱笔记 OnionNote 全场景宣传头图"/>

</div>

---

## 体验安装与下载渠道

| 渠道 | 适用对象与说明 | 获取入口 |
|---|---|---|
| **华为应用市场（AppGallery 邀请测试）** | 推荐终端用户直接使用，官方商店通道分发与自动更新（当前处于公开邀请测试阶段） | [**加入邀请测试体验**](https://appgallery.huawei.com/apptest/iccQPCNYX4)<br/>`https://appgallery.huawei.com/apptest/iccQPCNYX4` |
| **GitHub Releases（未签名包）** | 供开发者源码对照、模拟器调试或自行配置个人签名证书重签安装（严禁分发调试签名包） | [`onionnote-1.6.19-unsigned.hap`](https://github.com/lindos-ohdev/onionnote/releases/download/v1.6.19/onionnote-1.6.19-unsigned.hap)（[v1.6.19 发布页](https://github.com/lindos-ohdev/onionnote/releases/tag/v1.6.19)） |

---

## 基本信息

| 项目 | 说明 |
|---|---|
| **当前版本** | `v1.6.19`（`versionCode: 1000821`） |
| **应用包名** | `com.mrsong.onionnote`（`vendor: mrsong`） |
| **入口与扩展能力** | `DefaultAbility`、桌面服务卡片（`FormExtensionAbility`）、系统 `.md` / 纯文本分享接收（`ShareExtensionAbility`）、系统文件「打开方式」（`file` scheme `viewData` / `editData`）、应用数据备份恢复（`DefaultBackupAbility`）与桌面长按快捷方式 |
| **适配设备形态** | 手机（Phone）、折叠屏 / 阔直屏（Foldable）、平板（Tablet）与 PC / 2in1 键盘操作 |
| **系统与构建工具** | HarmonyOS API 24+（`targetSdkVersion 26.0.0` / `compatible 6.1.1(24)`），`hvigor` / `devecocli` |
| **状态与动效体系** | 严格模式 ArkTS，`@ComponentV2` + `@ObservedV2` / `@Trace` + `@Computed`；[`DesignMotion`](common/src/main/ets/utils/DesignMotion.ets) 设备分级弹簧动效与浅/深色自适应令牌 |
| **权限与隐私** | 默认声明 `ohos.permission.INTERNET`（用于自配置 WebDAV 同步与外链跳转），另在 2in1 / 平板按需声明 `ohos.permission.READ_WRITE_DOCUMENTS_DIRECTORY`（仅在用户主动选择将仓库存到「文档」目录时弹窗授权）；应用商店渠道接入标准化隐私声明托管，应用内「设置 → 关于 → 隐私政策」随时可查阅 |

---

## 界面预览

> **莫兰迪暖纸美学 · 纯原生 ArkUI 渲染 · 全场景多端协同**：以下展示图已按应用商店规范制作完成，无文字商业视觉底图同步归档于 [`doc/promo/backgrounds/`](doc/promo/backgrounds/)，供后续商店头图或活动海报二次排版复用。

### 1. 全场景宽屏体验（平板 / 折叠屏 / PC 2in1）

<table>
  <tr>
    <td align="center" colspan="2">
      <img src="doc/promo/wide/01-three-pane-workspace.png" width="100%" alt="经典三栏知识库工作台"/><br/>
      <sub><b>经典三栏知识库工作台</b> · <code>Navigation Split</code> 目录树 + 原生排版 + 大纲/反链/标签/属性四维协同</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="doc/promo/wide/02-desktop-wysiwyg.png" width="100%" alt="桌面级所见即所得编辑"/><br/>
      <sub><b>桌面级所见即所得编辑</b> · HiDPI 物理像素表格 · 快捷键操控</sub>
    </td>
    <td align="center" width="50%">
      <img src="doc/promo/wide/03-all-scenarios.png" width="100%" alt="全端融合浅深随心切换"/><br/>
      <sub><b>全端融合 · 浅深随心切换</b> · 折叠屏标签广场 · 深色护眼主题</sub>
    </td>
  </tr>
</table>

### 2. 手机端核心体验（应用商店 9:16 展示图）

<table>
  <tr>
    <td align="center" width="33%">
      <img src="doc/promo/phone/01-morandi-home.png" width="260" alt="纸感极简主页"/><br/>
      <sub><b>纸感极简主页</b><br/>双子页签 · 悬浮毛玻璃底栏</sub>
    </td>
    <td align="center" width="33%">
      <img src="doc/promo/phone/02-native-markdown.png" width="260" alt="原生 Markdown 排版"/><br/>
      <sub><b>原生 Markdown 排版</b><br/>零 WebView · 长按划词复制</sub>
    </td>
    <td align="center" width="33%">
      <img src="doc/promo/phone/03-wysiwyg-editor.png" width="260" alt="沉浸所见即所得"/><br/>
      <sub><b>沉浸所见即所得</b><br/>可编辑属性卡 · 源码无损互转</sub>
    </td>
  </tr>
</table>

<table>
  <tr>
    <td align="center" width="50%">
      <img src="doc/promo/phone/04-dataview-tags.png" width="280" alt="动态看板与标签广场"/><br/>
      <sub><b>动态看板与标签广场</b><br/>Live Dataview 勾选回写 · FTS5 中文检索</sub>
    </td>
    <td align="center" width="50%">
      <img src="doc/promo/phone/05-local-webdav.png" width="280" alt="本地优先与云端同步"/><br/>
      <sub><b>本地优先与云端同步</b><br/>WebDAV 流式同步 · 24h 快照备份</sub>
    </td>
  </tr>
</table>

<details>
<summary><b>展开查看原始实机截图与素材目录说明</b></summary>

- **宣传图成品（带真机机模与中文排版）**：[`doc/promo/hero-banner.png`](doc/promo/hero-banner.png)、[`doc/promo/phone/`](doc/promo/phone/)（`1080×1920`）、[`doc/promo/wide/`](doc/promo/wide/)（`1920×1080`）
- **无文字纯视觉商业底图**：[`doc/promo/backgrounds/`](doc/promo/backgrounds/)（9 张同风格莫兰迪暖纸 + 磨砂玻璃纯背景，可直接导入 Figma / Canva / PS 添加自定义活动文案）
- **原始未包装实机截图**：[`doc/agc-screenshots/`](doc/agc-screenshots/) 与 [`doc/screenshots/`](doc/screenshots/)

</details>

---

## 核心特性

### 一、Material 3 极简主页、分级弹簧转场与全端矢量视觉
- **设备物理尺寸分级弹簧转场（`DesignMotion`）**：
  - [`DesignMotion`](common/src/main/ets/utils/DesignMotion.ets) 通过 `display.getDefaultDisplaySync()` 读取物理对角线英寸与逻辑像素宽度，自动分级调度页面与全屏浮层转场时长（手机 `<8.5"` **280 ms**、折叠屏 `8.5"–12"` **320 ms**、平板/2in1 `>12"` **360 ms**），统一采用 ArkUI `curves.springCurve` 搭配视差滑入、微缩放与淡入淡出，彻底消除页面切换与进入/退出编辑态的 0 ms 单帧硬切。
- **单节点矢量图标与自适应工具栏**：
  - 采用单节点 SVG 图标（[`MoreDotsIcon`](common/src/main/ets/ui/MoreDotsIcon.ets) 与顶栏 `ic_menu_staggered.svg`）并统一全仓最小图标边界，杜绝微粒几何拼装图标或字形收缩问题；首页目录筛选胶囊与排序胶囊采用响应式 `FlexWrap.Wrap` 布局，目录切换与排序共存在窄屏手机上自动换行不溢出截断。
- **左滑抽屉与嵌套横滑切换**：
  - 首页「笔记」顶部精简为 `笔记 | 收藏` 双子页签，支持列表 / 时间线 / 书架宫格一键切换与 `默认 / 最近修改 / 文件名` 三维排序；点击左上角菜单按钮或右拉手势可推开主视图露出文件夹抽屉；底部胶囊栏与顶部子页签支持 `SELF_FIRST` 嵌套联动横滑。

### 二、自研原生 ArkTS Markdown 解析与阅读渲染引擎
- **零 WebView 原生排版与阅读选词复制**：
  - 正文、标题、引用、Callout（`> [!NOTE]-` 折叠块）、列表、代码块、公式与属性卡全部由纯 ArkTS 渲染，均启用 `CopyOptions.LocalDevice` 支持长按划词复制；存在选区期间自动屏蔽外层滑动冲突，并与 `[[双链]]`、外链、`#标签` 点击跳转完全解耦。
- **多语言词法高亮、数学公式与原生图表**：
  - [`CodeHighlighter`](features/markdown/src/main/ets/render/CodeHighlighter.ets) 支持 ArkTS / TypeScript / JavaScript / Python / Java / Go / Rust / C / SQL 等高亮与一键复制；[`MathRenderer`](features/markdown/src/main/ets/render/MathRenderer.ets) 原生排版行内与块级公式（保留 `$$x = 1` 开栏同行内容）；[`MermaidFlow`](features/markdown/src/main/ets/render/MermaidFlow.ets) 基于原生 Canvas 绘制流程图；复杂 HTML 区块由 [`MdWebFallback`](features/markdown/src/main/ets/render/MdWebFallback.ets) 安全兜底。
  - [`ImagePreviewOverlay`](products/default/src/main/ets/view/design/ImagePreviewOverlay.ets) 支持全屏 `1x–5x` 双指捏合缩放、平移与双击复位；非 Markdown 文档附件（PDF / DOCX / XLSX 等）直接渲染为附件卡片并调用系统查看器打开。

### 三、纯原生所见即所得写作、HiDPI 离屏渲染与全链路文件管理
- **无损所见即所得（WYSIWYG）与退场守卫**：
  - 基于原生 `RichEditor` 打造「所见 ↔ 源码 ↔ 纯阅读」三态体验，[`WysiwygCodec`](features/markdown/src/main/ets/editor/WysiwygCodec.ets) 支持双向光标位置映射、50 步防抖撤销重做，以及 `escapePlainRun` 转义协议对偶（与 [`InlineParser`](features/markdown/src/main/ets/parser/InlineParser.ets) `isCharEscaped` 对称，保证 `\*`、`$` 与 `![[嵌入]]` 经编辑往返零语义漂移）。
  - [`WysiwygEditor`](products/default/src/main/ets/view/design/WysiwygEditor.ets) 与 [`WysiwygEditorEngine`](products/default/src/main/ets/view/design/WysiwygEditorEngine.ets) 内置 `detach()` 销毁守卫，配合渐隐退场动效阻断退出瞬间防抖回调误覆写；编辑模式下可直接点击顶部标题重命名笔记并保留当前编辑会话。
- **HiDPI 离屏表格与等比插图**：
  - [`WysiwygTableRenderer`](products/default/src/main/ets/view/design/WysiwygTableRenderer.ets) 与 [`WysiwygMarginCache`](products/default/src/main/ets/view/design/WysiwygMarginCache.ets) 使用 `LengthMetricsUnit.PX` 按当前屏幕 `densityPixels` 绘制物理像素级表格卡片、列表复选框、序号与引用竖线，告别高密屏拉伸模糊；点击表格即唤起 [`WysiwygTableSheet`](products/default/src/main/ets/view/design/WysiwygTableSheet.ets) 进行可视网格/源码双工编辑。
  - 图片插入与加载经 `resolveImageSpanOptions` 读取源图真实宽高比，以 `ImageFit.Contain` 与视口自适应上限等比落排不裁切变形。
- **命令化五分组编辑工具栏与全类型附件**：
  - [`EditorToolbar`](products/default/src/main/ets/view/design/EditorToolbar.ets) 采用 `TOOLBAR_CHIPS` 命令注册表划分为行内 / 标题（`正文→H1→H4` 循环）/ 块级 / 历史（真实 `.enabled` 状态）/ 插入（图片、PDF/Office/音视频全类型附件与 `[[双链]]`/`#标签` 补全）五组，支持右缘渐隐提示与收起键盘；内置 [`FindReplaceBar`](products/default/src/main/ets/view/design/FindReplaceBar.ets) 页内查找替换与 6 套模板（日记、周报、会议纪要、读书笔记、项目计划、待办清单）分卷日记（`日记/YYYY-MM/YYYY-MM-DD.md`）。

### 四、RDB v7 索引、FTS5 中文搜索与 Live Dataview
- **Obsidian 规范标签与自适应标签广场**：
  - [`TagRules`](features/markdown/src/main/ets/parser/TagRules.ets) 与 RDB v7 实现单源标签校验（支持下划线 `#to_do`、嵌套层级 `#项目/进行中`、CJK 标签并自动过滤色值与纯数字误报），搜索页支持 `tag:#x`、`-tag:#x`、`OR` 检索；标签广场使用可滚动自适应换行的 `FlexWrap.Wrap` 流式面板，支持 `数量↓ / 名称` 一键切换，彻底避免长标签右边缘截断。
- **FTS5 中文分词、Live Dataview 与四维信息面板**：
  - [`Tokenizer`](features/vault/src/main/ets/indexer/Tokenizer.ets) 中文 bigram 分词配合 BM25 标题加权检索；[`DataViewQuery`](features/markdown/src/main/ets/parser/DataViewQuery.ets) 原生求值 `TASK` / `TABLE` / `LIST`，跨笔记任务行采用修订号复合键防列表复用冻结并直接回写源文件 `[x]` 与完成日期；[`NoteInfoPanel`](products/default/src/main/ets/view/NoteInfoPanel.ets) 整合大纲、反向链接、未链接提及与可交互 Frontmatter 属性表单。

### 五、WebDAV 流式安全同步与本地快照备份
- **流式传输与双重体积熔断**：
  - 凭据经 `@kit.AssetStoreKit`（[`SecretStore`](common/src/main/ets/utils/SecretStore.ets)）硬件级加密存储，支持自定义 CA 证书与自签名 HTTPS 独立开关；[`WebDavProvider`](features/sync/src/main/ets/provider/WebDavProvider.ets) 通过 `requestInStream` 流式下载 + [`SyncLimits`](features/sync/src/main/ets/SyncLimits.ets) `Content-Length` 与分块累计 64 MB 双重熔断，先写临时文件再 `fsync + rename` 原子落盘。
- **主流网盘兼容与断电安全保护**：
  - 自动探测坚果云等 WebDAV 服务对 `Depth: infinity` 的静默降级并回退逐层 BFS 枚举，支持基线哈希回填与远端 mtime 保真；兼容 `.mysidian/manifest.json` 历史同步数据只读迁移；支持 `TRASH_LOCAL` 跨端软删防误恢复、LCS 行级冲突 Diff 审阅、异常弹窗提醒以及 24 小时自动本地 zip 快照备份恢复。

### 六、全场景多端融合与生态能力
- **快捷键与多端布局**：适配手机（`<600vp`）、折叠屏（`600–899vp`）与平板/2in1（`>=900vp`），支持 `Ctrl+S` 保存、`Ctrl+E` 切换编辑/阅读、`Ctrl+F` 查找替换、`Ctrl+N` 新建、`Ctrl+P` 命令面板、`Ctrl+O` 快速切换。
- **系统分享、「打开方式」与服务卡片**：支持从系统文件管理器通过 `file` scheme「打开方式」只读预览外部 Markdown 并一键入库；支持 `ShareExtensionAbility` 接收系统分享的 `.md` / `.txt` 文件；提供 `FormExtensionAbility` 桌面卡片、Canvas 手写批注与桌面长按快捷入口。

---

## 技术架构与模块结构

工程按单向依赖划分 HAR 模块与 `entry` 产物：

```text
products/default (UI · ViewModel · 能力扩展)
   ├──▶ features/markdown (原生解析 · 排版渲染 · WYSIWYG 编解码 · Math · Mermaid)
   ├──▶ features/vault    (RDB v7 Schema · FTS5 · 存储历史 · 模板 · zip 备份)
   ├──▶ features/sync     (WebDAV 协议 · 流式传输熔断 · 增量同步引擎 · 冲突解决)
   └──▶ features/domain · common (领域模型 · AssetStoreKit · DesignMotion · 响应式断点)
```

> 依赖纪律：`default → markdown / vault / sync / domain / common`；`markdown / vault / sync → domain / common`；严禁逆向或循环依赖。

<details>
<summary><b>展开查看完整工程目录结构</b></summary>

```text
AppScope/                         应用级配置与版本信息（v1.6.19, versionCode: 1000821）
common/                           HAR：通用 UI、响应式工具、统一动效与硬件加密存储
  constants/                      CommonConstants
  ui/                             EmptyState、FileTreeView、FileTreeDataSource、MoreDotsIcon
  utils/                          DesignMotion、Logger、SecretStore
features/
  domain/                         HAR：领域模型与服务接口（MdModel、VaultModel、BookmarkModel、SyncModel、SyncFileFilter）
  markdown/                       HAR：自研原生 Markdown 引擎与双向编解码
    editor/                       WysiwygModel / WysiwygCodec / WysiwygTableCodec / WysiwygTriggers
    parser/                       BlockParser / InlineParser / FrontmatterParser / FrontmatterSerializer /
                                  MarkdownParser / SearchTextParser / TagRules / TaskMetadata / DataViewQuery
    render/                       MdDocumentView / MdBlockView / MdPropertiesView / MdInlineText /
                                  MdInlineFlattener / CodeHighlighter / MathRenderer / MermaidFlow /
                                  MdMermaidView / MdWebFallback
  vault/                          HAR：本地知识库存储、历史快照与 RDB v7 / FTS5 索引
    db/                           DbHelper (Schema v7) / VaultDao / NoteDao / BlockDao / LinkDao /
                                  TagDao / PropDao / SearchDao (FTS5) / SyncStateDao
    manager/                      VaultManager / VaultPath / BookmarkStorage / TemplateEngine / LinkRewriter /
                                  AttachmentResolver / NoteResolver / FileHistory / FuzzyMatcher /
                                  ZipTransfer / DemoVaultContent
    indexer/                      IndexPipeline / Tokenizer
  sync/                           HAR：WebDAV 同步引擎与体积限流熔断
    SyncLimits.ets                64MB 单文件流式熔断上限与状态语义
    engine/                       SyncEngine / ConflictResolver
    provider/                     WebDavProvider
products/default/                 主工程入口（entry）
  pages/DesignIndex.ets           唯一 @Entry：左抽屉导航、联动 Swiper、毛玻璃底栏与页内工作台
  defaultability/                 DefaultAbility / AbilityContextHolder
  defaultbackupability/           DefaultBackupAbility
  form/                           FormExtensionAbility & FormCard 桌面服务卡片
  share/                          ShareExtensionAbility 系统分享接收
  view/design/                    WorkspaceView、EditorPane、WysiwygEditor、WysiwygEditorEngine、
                                  WysiwygTableSheet、WysiwygTableRenderer、WysiwygPropertiesCard、
                                  WysiwygMarginCache、HomeNoteCards、EditorToolbar、FindReplaceBar、
                                  SettingsSheet、SyncSettingsSheet 等 30+ 原生界面组件
  view/                           NoteInfoPanel、GraphView
  viewmodel/                      VaultViewModel、SearchViewModel、SyncViewModel、DesignTokens 等
```

</details>

---

## 构建与运行

### 环境要求
* **DevEco Studio**（HarmonyOS SDK `26.0.0` / compatible `6.1.1(24)`）与 **`devecocli`**
* 仓库内 `build-profile.json5` 默认保持 `signingConfigs: []`；本地构建调试 HAP 需先在 DevEco Studio 配置自动签名材料，或直接运行单元测试。

### 常用命令（PowerShell）

```powershell
# 1. 构建本地调试 HAP（需已配置本地调试签名）
devecocli build

# 2. ArkTS 静态检查
devecocli check arkts <目标 .ets 文件列表>

# 3. 运行单元测试（如 markdown / vault）
$env:DEVECO_SDK_HOME = "<DevEco Studio 路径>\sdk"
& "<DevEco Studio 路径>\tools\node\node.exe" `
  "<DevEco Studio 路径>\tools\hvigor\bin\hvigorw.js" `
  --mode module -p module=markdown@default test --no-daemon

# 4. 构建未签名 Release App Pack（需将 JBR 加入 PATH）
$env:PATH = "<DevEco Studio 路径>\jbr\bin;" + $env:PATH
& "<DevEco Studio 路径>\tools\node\node.exe" `
  "<DevEco Studio 路径>\tools\hvigor\bin\hvigorw.js" `
  --mode project -p product=default -p buildMode=release assembleApp --no-daemon

# 5. 安装调试包到真机 / 模拟器并启动
hdc install -r products/default/build/default/outputs/default/default-default-signed.hap
hdc shell aa start -a DefaultAbility -b com.mrsong.onionnote
```

> 上架合规与安全说明：GitHub Release 仅发布未签名包 `onionnote-1.6.19-unsigned.hap`，不包含开发者签名证书与任何敏感凭据；终端用户请优先通过 [**华为应用市场邀请测试**](https://appgallery.huawei.com/apptest/iccQPCNYX4) 获取官方签名体验包。

---

## 版本演进

| 版本 | 核心里程碑 |
|---|---|
| **`v1.6.19`** | **修复上架检测状态栏对比度不足 & 深浅色板 WCAG AA 精调**：1）根治浅色工作台/阅读页顶部状态栏出现白字（对比度 `< 3`）的问题：为 `EditorPane` 内嵌 `HdsNavigation` 与首页三页统一复用 `ImmersiveChrome.titleBarStyle()` 显式绑定 `mainTitleColor`，移除与窗口级 API 混用的 3 处 `HdsNavigation.systemBarStyle` 及 `matchMediaSync`，改为 `ImmersiveWindow.resolveEffectiveIsDark()` 并在 `loadContent`/切后台回前台/配置变化/手动切换主题全生命周期统一同步状态栏前景色（浅色 `15.51–15.65:1`、深色 `16.38:1`）；2）保持温润纸感与莫兰迪五色审美，将全仓偏柔和的前景色对统一精调至 WCAG AA `≥ 4.5:1`（`design_accent`/`md_accent` `#6F5BD6 → #614CC7`、`sage`/`rose`/`ochre` 标签、`dark` 次级文字 `#9E9590 → #ABA29C` 及浅色代码高亮与 `md_danger`）。 |
| **`v1.6.18`** | **自定义字体异步导入优化与边界加固（PR #16 + 2/3 阶加固）**：1）改用原生 `fileIo.copyFile` + `.tmp`/`fsync`/`rename` 原子落盘替代 64 KB JS 循环，消除导入大 CJK 字体时的主线程阻塞与半写入残留；2）补齐扩展名、5 种 sfnt/TTC 魔数（`00 01 00 00`/`OTTO`/`true`/`typ1`/`ttcf`）及 `12 B ~ 80 MB` 体积边界校验（独立探针 fd 防偏移截断，复制后复核真实大小）；3）引入 `FontImportStatus` 与 `importGen` 代际令牌，取消选择器静默无误报、精确区分忙/损坏/过大/失败提示，并恢复 `BusinessError` 错误码日志。 |
| **`v1.6.17`** | **修复所见模式标题下空行输入继承粗体/大字号（Issue #15）**：1）修复 `expectedProgrammaticText` 滞留屏蔽首点选区回调、输入前未校准 `typingStyle`、空行首次上屏把继承自标题/加粗/代码/已完成任务的样式固化为永久行内格式及重刷后未重置 `typingStyle` 等根因（RC1–RC5），覆盖空正文/无序/有序/待办/引用且保护主动 `B`/`I`、Markdown 触发器、富文本粘贴与 `- # 标题`；2）提取单源 `WysiwygStyleHelper.inlineFromSpanProps`，一并修复等宽代码短路、Callout 标题防误加粗及未完成任务保留 `~~划线~~` 三处漂移；3）补齐 `insertImage`、`handleOnCut`、`handleSingleEnterSplit`（`CODE`/`MATH` 与 `TABLE`/`IMAGE`）、`handleTap`（勾选任务）、`indentActiveLines` 与 `replaceAllKeyword` 6 处 `typingStyle` 同步。 |
| **`v1.6.16`** | **系统分享详情页重构 & 外部导入命名/目录单源化**：按华为 Share Kit 官方 `share-sec-panel` / `share-sec-panel-back` 规范为 `ShareExtensionAbility` 新增轻量分享详情页（支持文件名编辑、仅同名冲突才追加时间戳、实时冲突提示、目标仓库切换、保存目录选择（`根目录`/`指定目录`/已有目录及路径逃逸校验）、内容预览与 >10 MB 截断提醒，支持多文件批量分享 `maxFileSupported: 10`）；无有效文本/异常按 `ERROR` 退回分享面板、取消按 `BACK`、保存按 `CLOSE`；`ExtensionBridge` 通过 SQLite RDB 跨进程同步默认新建位置设置；外部「打开方式」导入复用同一单源 `ShareNoteHelper` 并尊重默认新建目录。 |
| **`v1.6.15`** | **许可证切换为 `MITNC-1.0`**：自本版本起项目采用 `MIT + NO CLAUDE License (MITNC-1.0)`（`LicenseRef-MITNC-1.0`，源码可见/非 OSI 认证开源许可；此前已按 `MIT License` 发布的版本沿用原许可）；同步统一全部 6 个模块 `oh-package.json5` 的 `license` 字段、`PRIVACY.md`、`README.md` 与应用内三语言「关于 / 许可」文案。 |
| **`v1.6.14`** | **多形态列表/顶栏宽度优化、阅读态 FAB 自动滚隐、分屏自动折叠与访问历史后退/前进**：1）全端列表卡片（默认/收藏/时间线）去除行 2 冗余路径并将时间下移与目录徽章并排（徽章自适应省略、时间不截断）；`HomeRecentNoteCard`/`HomeBookmarkNoteCard` 随容器宽度（`< 300vp`，扣减多选框）自动切紧凑态并保留 ≥`40×42vp` 触控热区，`HomeTimelineNoteRow` 将收藏星移至行 2；2）`md` 侧栏收敛 `80 → 64vp`，消除 `splitNavBarWidthVp()` 在 `840vp` 处的 `-83.5vp` 断崖并将 `navBarWidthRange` 下限收紧至 `340vp`；多选工具栏改 `FlexWrap` 自动换行；`更多` 页 3 条副标题三语言精简；3）`EditorPane` 紧凑顶栏（`< 420vp`）收紧圆按钮为 `38vp`，宽屏窄栏收起重复的分屏双开按钮、窄屏将收藏收进 `...` 菜单首项（全端补齐），阅读态下滑自动隐藏编辑 FAB、上滑/回顶/切篇恢复；4）分屏双开在 `< 1120vp` 窗口（如 `Mate X7` 展开 `707.2vp`）自动收起左栏让两篇笔记各享半屏（折叠回手机或关闭分屏自动恢复），大屏保留三栏；5）新增纯逻辑 `NoteHistoryStack`（上限 50、竞态防护、重命名/删除联动），宽屏标题左侧按需提供 `<`/`>`、紧凑宽栏提供 `<`，全端 `...` 菜单提供「上一篇 / 下一篇」。 |
| **`v1.6.13`** | **代码块行号显示与原生跨行复制（Issue #14）**：采用 `TextController.getLayoutManager()` 双单 `Text` 架构（1 个只读行号 `Text` + 1 个完整代码 `Text`），长行软折行时行号像素级对齐逻辑行首，同时原生支持跨行划词复制且行号不会被选中或复制；单次分词按行切分保障跨行块注释与模板字符串着色连续，空行等高不塌陷，无障碍屏蔽读屏噪音并适配系统 `fontScale` 大字体，支持高达 5000 行不折叠；分享长图分片支持 `codeLineStart` 连续续编；「编辑与新建 → 阅读与编辑交互」提供全局开关「显示代码块行号」（默认开，随 `.onionnote/settings.json` 多端同步），关闭后可获得更宽代码区域。 |
| **`v1.6.12`** | **桌面服务卡片隐藏 `#task`、复杂待办显示清理与四尺寸字号排版升级 + 修复阅读器词内/算式单星号误判斜体**：1）所有规格桌面卡片（`1*2`/`2*2`/`2*4`/`4*4`）自动隐藏行首/行尾独立 `#task` 与用户配置的快捷待办标签（复用 `TagRules.isTagChar` 边界，保留 `#task/work`、`#tasks`、句中 `#task` 及其他业务标签），清理 Markdown 链接/图片/Wiki 链接/强调/HTML/冗余元数据并保留优先级与紧凑截止日期（`·\u00A0MM-DD`），空壳待办回退原文；2）`BlockDao` 与 `FormTaskHelper` 对齐支持有序任务（`1. [ ]`），`FormRefreshService` 透传原文 `locateText` 保障跳转精准，`QuickTaskTagSetting` 保存标签即刷新卡片；3）对照 HarmonyOS 规范升级四尺寸字号与紧凑热区（文案 ≥ `10fp`、正文 ≥ `12fp`、开放 `maxLines(2)`，优化长串软断行不拆短日期），修复 ArkUI V1 `@Builder` 按值传参切断响应式更新的真 Bug；4）修复 `InlineParser` 对词内/算式单星号（如 `2*3*4`、`1920*1080*60`、`a*b*c`）误判斜体的问题（保留中文无空格斜体与 `**` 词内粗体）。 |
| **`v1.6.11`** | **修复云端 WebDAV 拉回丢失真实修改时间 & 统一全仓哈希大小写与时间戳边界**：1）`WebDavProvider.list()` 通过 `mergeManifestEntry` 保留 `.onionnote/manifest.json` 的原始 `mtime`（`PROPFIND` 被 PUT 重置或缺失时，经 `sha256` 校验精确还原真实修改时间）；2）`streamToPath()` 捕获 HTTP `GET Last-Modified` 头兜底，`<getlastmodified>` 补 `xmlUnescape()`；3）新增单一事实源 `SyncMtimeHelper.sameHash()`（大小写不敏感且拒绝空哈希），统一收敛 `SyncMtimeHelper`、`SyncEngine` 全部 6 处哈希判等、`ConflictResolver` 与 `WebDavProvider.manifestKeyOf*`，消除 HarmonyOS 大写 `sha256` 与其它客户端小写 `sha256` 导致的误重复拉取；4）`pullRemote` 消费还原后的真实时间戳（消除假「云端刚更新」横幅），`RepoFs.utimes()` 补整型保护、路径防误传与诊断日志，并统一过滤负值/`NaN` 异常时间戳。 |
| **`v1.6.10`** | **大仓库防冻屏优化、桌面服务卡片升级、列表时间方案 A 与公共目录兼容修复**：1）大仓库性能重构：新增 `VaultTreeScanner` 在 `TaskPool` 子线程单遍迭代扫描并剪枝 `.history`/`.trash`，URI 仓库 12ms 时间片让帧；`DbHelper.runInTransaction` 将单篇索引合并为单写事务并串行化防 `14800024`；`scanVault` 改为差异更新并跳过未变更文件 `sha256`；`selectVault` 首屏立即可用并后台异步增量索引（带 `indexRunGen` 代际取消）；`NoteSortPrefs` 缓存 `intl.Collator`；`refreshAllTags` 改 O(T)、`shelfNotes` 改 O(1)。2,500 篇笔记模拟器实测冷启动首帧 ~200ms、0 冻屏；2）桌面服务卡片：右侧标签改为修改时间（方案 B），修复空待办行虚增角标计数与超长英文/标识提前截断（`\u200B` 渲染断词），加固 `pathFilter`、`ResultSet` 关闭、`safeFormId` 与偏好串行队列；3）首页列表时间统一为方案 A（今天 `HH:mm` / 自然日昨天 / `MM-DD` / `YYYY-MM-DD`）并补齐 `HomeTimelineNoteRow` 窄栏紧凑态；4）修复成功同步路径漏调 `mtimeRepairs`、`Documents/` 公共目录 `renameSync -13` 与手机端误露 `文档` 入口；5）含下拉同步胶囊零遮挡、隐藏目录过滤、Mermaid 跑道形节点与工具栏定制等体验完善。 |
| **`v1.6.9`** | **用户自选目录仓库、批量选择与同步可诊断性增强**：1）全面收口 `RepoFs` 仓库根抽象，新增 userDir 仓库（`location_type`/`root_uri` 持久化、真实路径列出/读写、原子写与安全删除、权限持久化与失效提示），修复自选目录空列表/无法新建，并在仓库管理页展示实际位置；2）笔记与搜索结果支持「选择」全选、批量移入回收站与批量移动；3）修复 `RichEditor` 同步重入导致的 `Stack overflow` 崩溃（引用计数事务守卫）；4）笔记列表默认「最近修改」排序，时间/文件名双向切换并持久化（#13）；5）修复抽屉返回后主 `Swiper` 过冲冻结与窄屏侧栏 `FileTreeView` 底边越界；6）同步网络异常（代理/VPN、DNS、证书、明文 HTTP 拦截等）统一输出「原因 + 错误码 + 请求阶段 + 原始信息」，首条连接失败即中止整轮，目录不可用/未配置时不再静默返回（#12）；7）DB 迁移失败不再抬升 `user_version`，`readText` 失败不再静默成空串，`scanVault` 先校验仓库根再清索引，降低升级数据风险。 |
| **`v1.6.8`** | **修复平板竖/横屏顶栏与编辑按钮消失 + 全仓 10 项单一事实源（SSOT）收敛**：1）修复 HarmonyOS 6.1 平板（MatePad Pro）上 `getTitleButtonRect()` 返回居中多窗 `···` 胶囊被误算为 ~436vp/674vp 三键避让导致竖屏编辑/保存按钮消失及编辑 FAB 被误隐藏的问题，限制仅 2in1 订阅并增加几何范围守卫与顶栏保底宽度（`240vp`）；2）桌面顶栏「编辑」胶囊与右下角 FAB 改为 `ImmersiveWindow.useHeaderEditPill()` 严格互斥；3）收敛标签触发（复用 `TagRules`）、列表标记（复用 `BlockParser.matchListMarker`）、Markdown 扩展名剥离（`.md`/`.markdown` 且不误截 `v1.2`）、自定义日记目录判定、隐藏名/回收站常量、笔记菜单图标（修正首页「分享为图片」图标）、沉浸顶栏模糊/状态栏配置（`ImmersiveChrome`）、Canvas 色板兜底（`DesignPalette`）与宽度断点（`Breakpoints`），并补齐跨模块单测回归。 |
| **`v1.6.7`** | **全页沉浸式渐进模糊统一与正文顶栏系统液态玻璃材质升级**：1）修复 `contentStartOffset` 导致顶部静止 `yOffset` 为负、上滑初期模糊滞后与撞字问题（首页 4 处列表/网格与阅读页统一改为首项 `padding({ top })`）；2）阅读态实现状态栏全沉浸穿透（外层移除顶部硬裁切避让，正文自然延伸至状态栏下方），非沉浸子容器（抽屉、副栏、信息面板）保留独立避让；3）目录、搜索、更多与阅读页全面统一为官方 `HdsNavigation` `IMMERSIVE_GRADIENT_BLUR`（`blurRadius: 24`、`blurEffectiveEndOffset: 36vp`），模糊范围贴合各栏底边且强度一致；4）阅读态顶栏移入 `HdsNavigation.titleBar.content.stackBuilder` 并切换为 `ButtonType.Circle` + API 26+ 原生 `uiMaterial.ImmersiveStyle.ULTRA_THIN` 液态玻璃材质（无额外背景/描边/阴影遮挡），编辑态、外部预览与空态自动保持毛玻璃回退。 |
| **`v1.6.6`** | **繁英多语言、Callout 容器与公式升级、列表内嵌标题与所见无损往返修复**：1）新增繁體中文（`zh_Hant`）与英文（`en`）完整语言包，并在「更多 → 外观与阅读 → 应用语言」提供即时切换（`跟随系统 / 简体中文 / 繁體中文 / English`），同步国际化首页卡片「根目录」胶囊并修正繁中重复文案（#9）；2）重构 Callout 为容器块递归解析与渲染，支持内嵌多行 `aligned`/`cases`/`matrix` 等公式环境预处理，移除标题复制手势使整行标题均可点击折叠/展开（#11）；3）解耦列表容器与标题层级，支持 `- ## 今日计划`、`1. ### 步骤一`、`- [ ] ## 重要任务` 在阅读态、所见态与源码间无损往返且保存不误加粗，按有序/无序边界拆分连续混排列表（#10）；4）修复 `WysiwygCodec` 往返时将 Callout 块级公式 `$$` 误转义为 `\$\$`、标题起始 `1.`/`2)` 误转义为 `1\.`/`2\)` 及削减 `\\` 的问题。 |
| **`v1.6.5`** | **编辑体验精修、分享长图全面加固、架构收敛与极端场景 Bug 修复**：1）消除编辑态/外链预览态顶栏白条割裂与双层模糊消融，阅读态切换笔记自动复位滚动偏移避免正文撞顶栏；2）分享长图管线全面加固：异步读取、30 万字符熔断、2x 清晰度渲染、新增 `ShareBlockSplitter` 按估算视觉行切片超长代码块/段落防止矮窗口静默截断、实色进度弹窗与取消中断、空笔记与仅 Frontmatter 显式提示及 `PixelMap` 异常安全释放；3）搜索状态与高亮行单源化至 `SearchViewModel`，并补齐属性查询与片段回查的 SQL LIKE 通配符转义；4）修复首页 `Repeat` 虚拟滚动未注册模板名导致的运行报错，移除任务列表项复选框左侧多余圆点；5）抽离 `VaultQueryService` 下调核心文件棘轮基线，清理全仓历史死代码并收敛跨页重复菜单与导入导出逻辑。 |
| **`v1.6.4`** | **笔记列表多选、系统字体选择、分享为长图与文档目录仓库**：1）笔记列表与搜索结果新增「选择」多选模式，计数行支持「已选 N 项 / 取消 / 移入回收站」批量软删除（统一走 `.trash` 可恢复）；2）外观设置新增系统字体选择器，优先枚举系统字体族并即时应用到编辑/阅读两侧；3）新增「分享笔记为图片」——`NoteShareCard` 分段离屏渲染 + `drawing.Canvas` 纵向无损拼接整篇长图，经系统分享面板导出；4）2in1/平板新增「存储位置」文档目录仓库（`Documents`）与「使用已有文件夹」纳管，补齐运行时权限校验与丢失提示；5）排版统一收敛到 `TypographyRhythm` 单一事实源（标题阶梯/行高/段距），修复六个半模态面板嵌套滚动导致长内容不可达（issue #6）及窄屏阅读页 `SideBarContainer` 关闭态分割线越界问题；6）WebDAV 抽离纯协议层 `WebDavProtocol` 并完成 4 项确定性 HTTP 修复（禁用缓存、按需 Content-Type、Depth:infinity 非 401 回退 BFS、MOVE 400 降级）。 |
| **`v1.6.3`** | **所见排版精修、自定义字体/行高段距、日记独立路径与 WebDAV 轻提示**：1）修复窄屏及大字号/自定义字体下所见即所得分割线（`---`）折行问题，自适应收敛字号与负字距并锁定系统字族；2）修复所见模式正文单换行（`\n`）与空行段落（`\n\n`）间距混同，并与阅读态统一接入段距缩放；3）外观设置新增行高倍率、段落间距、字符间距滑块及沙箱本地字体导入（`.ttf/.otf/.ttc`）双段实时预览；4）支持每仓独立配置日记默认目录与「按年月子目录存放」开关并兼容历史目录回退；5）WebDAV 同步新增「同步完成轻提示」开关（手动同步或真实变更提示、后台空轮询静默），阅读态同步支持远程徽章/图片渲染与「复制全文」入口。 |
| **`v1.6.2`** | **HDS 系统组件化升级、Obsidian 阅读排版对齐与稳定性/属性修复**：1）笔记/搜索/更多顶栏接入 `HdsNavigation` 沉浸光感模糊与 `TabSegmentButtonV2`，全部半模态迁至系统 `.bindSheet()`，弹窗改 `openCustomDialog`、长按菜单改 `ContextMenu`、删笔记接入 5 秒 `HdsSnackBar` 撤销；2）阅读态引入块间距计算（[`MdBlockSpacing`](features/markdown/src/main/ets/render/MdBlockSpacing.ets)）与轻量 `<br/>` 间隔，并保留行内空格与空列表项；3）新增快捷工具栏 `Tab` / `⇧Tab` 缩进、新建笔记默认目录自定义及阅读双击快速编辑；4）根治 [`BlockParser`](features/markdown/src/main/ets/parser/BlockParser.ets) 对 Unicode 空白符列表死循环 OOM 崩溃；5）重构 [`NoteInfoPanel`](products/default/src/main/ets/view/NoteInfoPanel.ets) 拆出 `NotePropertyRow` + 串行写盘队列，修复列表属性不刷新与覆盖问题。 |
| **`v1.6.1`** | **按仓同步隔离、模板工作流重构与多端弹窗/导航体验精修**：1）按仓隔离 WebDAV 同步配置与定时巡检、重构 Obsidian 风格模板中心并修复长标题顶栏越界；2）百分比受限弹窗统一视口自适应滚动高度修复键盘弹出越界，并将通用图标迁入 `common` 模块；3）将模板中心提升为全局浮层（移除 `WorkspaceLaunchSignal`），并补齐窄屏空工作台自动退栈守卫与兜底顶栏；4）清理不可达图谱页与冗余资源，沉淀架构红线与提交前自动化门禁。 |
| **`v1.6.0`** | **全场景沉浸分栏与交互重塑、全文组合检索及零仓库首启门户重构**：1）M3 2in1 沉浸式窗口（`ImmersiveWindow`）与 M4.5 `Navigation Split` 宽屏自适应分栏、Split 顶栏按钮对齐与 2in1 悬浮编辑 FAB、书架 2/3/4 列响应式网格；2）全文组合查询（空格 `AND`、`OR`、`-排除`、`"精确短语"`、`path:`、`#tag`）与多词分段高亮；3）退后台草稿静默落盘与所见编辑器实时导出防丢失、四向动态避让区（含摄像头挖孔）与深浅状态栏对比度同步、外观字号实时预览与空间毛玻璃细节打磨；4）[`OnboardView`](products/default/src/main/ets/view/design/OnboardView.ets) 提升为零仓库顶层全屏首启门户、冷启防闪烁、`从 WebDAV 同步恢复` 闭环并清理冗余引导包袱。 |
| **`v1.5.8`** | **编辑器行内图片渲染/剪贴修复与笔记分享/另存为**：flattener 新增 imageTarget 使列表/引用等行内场景图片以 `ImageSpan` 渲染（未解析回退文本）；长按图片剪切/复制写纯文本剪贴板，粘贴端整行 `![[x.png]]` 通用转换为原子图片行（外部来源同样生效）；新建仓库/移动弹窗键盘避让修复；笔记详情标题统一 `VaultPath.basename` 与列表/树一致；新增笔记系统分享（`general.markdown`）与另存为（`DocumentViewPicker`），入口挂编辑器菜单与文件树长按菜单，操作前自动落盘脏草稿。 |
| **`v1.5.7`** | **收藏随仓库持久化 + WebDAV CRDT 同步与迁移后搜索刷新**：收藏数据以 LWW-Element-Set CRDT 格式存放在仓库内 `.onionnote/bookmarks.json`（[`BookmarkModel`](features/domain/src/main/ets/model/BookmarkModel.ets) / [`BookmarkStorage`](features/vault/src/main/ets/manager/BookmarkStorage.ets)），支持 ZIP 导出导入、本地快照备份恢复、WebDAV 双向无冲突同步、旧版偏好设置自动迁移与 Obsidian `.obsidian/bookmarks.json` 只读导入；修复仓库迁移/同步/恢复后搜索与标签广场未刷新问题，索引器统一支持 `.md` / `.markdown` 并隔离单文件异常。 |
| **`v1.5.6`** | **AGC 检测 UX/兼容性全面修复、品牌更名与隐私托管上线**：品牌正式定名「洋葱笔记（OnionNote）」（`com.mrsong.onionnote`，`vendor: mrsong`）并保留 `.mysidian` 远端兼容；新增 [`DesignMotion`](common/src/main/ets/utils/DesignMotion.ets) 按屏幕物理尺寸与逻辑分辨率分级调度 `280/320/360ms` 弹簧转场与 `WysiwygEditor.detach()` 退场守卫；新增 [`MoreDotsIcon`](common/src/main/ets/ui/MoreDotsIcon.ets) 与全仓图标显式 ≥14–18vp 尺寸；`WysiwygTableRenderer` / `MarginCache` 升级 `LengthMetricsUnit.PX` HiDPI 渲染、图片改 `ImageFit.Contain` 等比落排、标签广场改纵向滚动换行及首页排序栏防溢出；删除 `datashare` 非扩展声明并切换应用市场托管标准隐私弹窗；发布应用市场邀请测试版本。 |
| **`v1.5.5`** | **Dataview 勾选冻结行修复与编辑态点标题改名**：`MdBlockView` 跨笔记 `TASK` 列表行改用修订号复合键 `dv_${rev}_${path}_${行号}_${checked}` 修复乐观移除后行闭包复用错误；放开编辑模式标题点击重命名限制并恢复编辑会话。 |
| **`v1.5.4`** | **inline 转义往返重建、`.tmp` 孤儿清理与分享扩展 E2E**：`WysiwygCodec` 新增 `escapePlainRun` 对偶转义协议并与 `InlineParser.isCharEscaped` 对齐；删除/移动清理残余 `.tmp`；`.md`/`.txt` 系统分享全链路验证通过。 |
| **`v1.5.3`** | **全项目六域对抗性审查修复（40+ 项）**：同步超限清单结转、`restoreBackup` 分级回滚保护、数学块开栏同行保留、所见引擎防抖与缓存生命周期加固、导出 `fd` 泄漏修复。 |
| **`v1.5.2`** | **编辑工具栏命令化重构**：五分组 `TOOLBAR_CHIPS` 命令注册表、标题 H1→H4 单键循环、源码模式智能包裹/解包（`SourceFormatActions`）、撤销重做真实禁用态与右缘渐隐提示。 |
| **`v1.5.1`** | **WebDAV 坚果云实战兼容与可观测性增强**：`Depth: infinity` 静默降级自动回退逐层 BFS、基线哈希回填、远端 mtime 回写、后台异常弹窗提醒与弃用 API 清零。 |
| **`v1.5.0`** | **同步防丢失与首页热路径性能优化**：WebDAV 64MB 流式读取与双重体积熔断（`SyncLimits`）、冲突比对 ETag 守卫、所见编辑行偏移二分至 $O(\log n)$、增量目录刷新与统计缓存。 |
| **`v1.4.x`** | **纯原生所见即所得与全类型附件体系**：零 WebView `RichEditor` 所见编辑器、`OffscreenCanvas` 表格卡片与 `WysiwygTableSheet`、PDF/Office/音视频附件同步、虚拟滚动复用修复。 |
| **`v1.0.0–v1.3.x`** | **架构定型与全场景体验**：Material 3 左抽屉 + 联动横滑、`Repeat virtualScroll` 万级笔记懒加载、`TagRules` 与 RDB v7 规范标签、分层品牌图标、系统 `file` scheme「打开方式」与按年月分卷日记。 |
| **`v0.4.0–v0.6.0`** | **核心引擎奠基**：单页模块化 HAR 架构、`SecretStore` 硬件级凭据加密、FTS5 + BM25 中文搜索、原生代码块着色、Dataview RDB 批量求值、桌面服务卡片与 2in1 快捷键。 |

---

## 相关文档与许可

* 架构决策与详细开发日志：[`doc/DEVELOPMENT.md`](doc/DEVELOPMENT.md)
* 工程规范与构建/发布约定：[`AGENTS.md`](AGENTS.md)
* 许可证：本项目后续版本采用 [`MIT + NO CLAUDE License (MITNC-1.0)`](LICENSE)（`LicenseRef-MITNC-1.0`，源码可见/非 OSI 认证开源许可；此前已按 `MIT License` 发布的版本仍沿用原许可）。
