# 进行中任务看板

> **规则（见 AGENTS.md「任务文档先行制度」）**：非平凡任务开工前必须在此建立条目；每完成一个子步骤或状态变化（阻塞/换方案/放弃）立即更新；收尾后标记完成并在 `doc/DEVELOPMENT.md` 补记当日「近期变更」。此看板是 agent 崩溃 / 会话中断后恢复上下文的第一凭据，接手者应先读本页再读代码。

## 条目模板

```markdown
### [YYYY-MM-DD] <任务标题>
- 状态：进行中 | 阻塞 | 已完成 | 已放弃
- 目标：<一句话说清要达成什么>
- 范围：<涉及哪些模块/文件；明确不做什么>
- 方案要点：<关键设计决策与理由；引用 DEVELOPMENT.md 相关小节>
- 分步清单：
  - [ ] 步骤 1（负责人/进度备注）
  - [ ] 步骤 2 …
- 风险与回滚：<可能推翻方案的因素、回滚点>
- 最新进度：<最后更新时间 + 当前卡在哪/下一步是什么，接手者从这里继续>
```

## 进行中

### [2026-12-30] 发布 v1.6.19 小版本
- 状态：已完成
- 目标：合入上架检测状态栏对比度修复（`9af40b8`）与深浅色板 WCAG AA 精调（`78846d5`），发布 `v1.6.19`（`versionCode: 1000821`、`buildVersion: "34"`）。
- 范围：`AppScope/app.json5`、`README.md`、`doc/TASKS.md`、Release 产物。

### [2026-12-30] 深浅色板 WCAG AA 对比度精调与 v1.6.19 发版
- 状态：已完成
- 目标：将全仓 `3.38–4.46:1` 的柔和色对精调至 WCAG AA `≥ 4.5:1` 并确保深浅双模式审美温润高级；随后连同状态栏对比度修复（`9af40b8`）一并发布 `v1.6.19`（`versionCode: 1000821`、`buildVersion: "34"`）。
- 范围：`products/default` 与 `features/markdown` 的 `base`/`dark` `color.json`、`DesignPalette.ets`、`GraphView.ets`、`WysiwygStyleHelper.ets`、`AppScope/app.json5`、`README.md`、`doc/DEVELOPMENT.md`。**不做**：改动 `module.json5` 权限。
- 分步清单：
  - [x] 精调强调色、莫兰迪五色标签、深色次级文字与浅色代码高亮至全矩阵 `≥ 4.5:1`（`4.52–6.52:1`）
  - [x] 同步 `DesignPalette.ets` / `GraphView.ets` / `WysiwygStyleHelper.ets` 兜底常量
  - [x] `default` 单测 `116/116` 通过
  - [x] 安装最新 HAP 复核浅色 `ochre` + `#614CC7` 实拍效果
  - [x] 提交色板优化（`78846d5`），版本号升至 `v1.6.19` 并执行 Release 构建签名验签发布
- 最新进度：2026-12-30 16:08 色板优化已提交，正在提交 `v1.6.19` 版本号并打包发布。

### [2026-12-30] 修复上架检测状态栏对比度 < 3（UX 状态栏不通过）
- 状态：已完成
- 目标：根治云测试（Mate 80，HarmonyOS 7.0.0.105，v1.6.12）3 项 UX 状态栏不通过（浅色页面显示白色状态栏文字，对比度 ~1.07 < 3.0）。
- 范围：`ImmersiveWindow.ets`、`AbilityContextHolder.ets`、`DefaultAbility.ets`、`ImmersiveChrome.ets`、`VaultViewModel.ets`、`DesignIndex.ets`（`4695/4756`，净减 60 行）、`EditorPane.ets`（`1812/1815`）、`AbilityHardening.test.ets`、`doc/DEVELOPMENT.md`。**不做**：改动 `module.json5` 权限或 UI 视觉色板。
- 分步清单：
  - [x] 提取 3 份 MHTML 报告 15 张截图并解析 529 MB `hilog-20261226-102130.gz`
  - [x] 修复 4 层并发根因并统一抽取 `ImmersiveChrome.titleBarStyle()`（`EditorPane` 补齐 `contentStyle.titleStyle.mainTitleColor`，彻底消除 `HdsNavigation` 在 `FullPage` 切换时将 `#FF1D1B18` 强行覆盖为 `#FFFFFFFF` 的 C++ 行为）
  - [x] 在 `AbilityHardening.test.ets` 补充 `resolveEffectiveIsDark` 全状态矩阵单测
  - [x] 跑通 `default` 单测（`116/116`）、`devecocli build` 与 `audit-guard.ps1`（`FAIL=0, WARN=1`）
  - [x] 模拟器全矩阵 WCAG 对比度实测（浅色首页/工作台阅读/滚动模糊/抽屉/编辑态 `15.51–15.65:1`，深色首页/工作台/编辑态/搜索/更多 `16.38:1`），`hilog` 确认全部 4 个 `HdsNavigation` 输出 `#FF1D1B18`/`#FFF5EFEA`、零 `#FFFFFFFF` 覆盖
  - [x] 更新 `doc/DEVELOPMENT.md` 并汇报（待用户确认是否一并发版 `v1.6.19`）
- 最新进度：2026-12-30 15:36 全部验证通过，准备提交。

### [2026-12-30] 发布 v1.6.18 小版本
- 状态：已完成
- 目标：合入 PR #16（`1b3a938`）及其 2/3 阶加固（`af54103`），发布 `v1.6.18`（`versionCode: 1000820`、`buildVersion: "33"`）。
- 范围：`AppScope/app.json5`、`README.md`、`doc/TASKS.md`、Release 产物。

### [2026-12-30] 强化 PR #16 自定义字体异步导入并发布 v1.6.18
- 状态：已完成
- 目标：在已合入的 PR #16（`1b3a938`）基础上做 2 阶/3 阶加固，改为原生 `fileIo.copyFile` + `.tmp`/`fsync`/`rename` 原子落盘，补齐字体魔数与体积边界校验、代际取消令牌与结构化结果状态（消除取消误报「导入失败」），经单测与真实开源字体模拟器极限验证后发布 `v1.6.18`。
- 范围：`TypographyFontHelper.ets`、`VaultViewModel.ets`、`SettingsSheet.ets`、三 locale `string.json`（`base`/`en`/`zh_Hant`）、`AbilityHardening.test.ets`、`doc/DEVELOPMENT.md`。**不做**：改动 `DesignIndex.ets` 或 `module.json5` 权限。
- 分步清单：
  - [x] 修改 `TypographyFontHelper.ets`、`VaultViewModel.ets`、`SettingsSheet.ets` 及三语言文案（`573/573/573`）
  - [x] 在 `AbilityHardening.test.ets` 补充字体校验纯函数边界单测
  - [x] 跑通 `check arkts`（0 真实错误）、`default` 单测（`115/115`）、`devecocli build` 与 `audit-guard.ps1`（`FAIL=0`）
  - [x] 使用真实下载开源字体 + 极端边界文件在 `Mate 90 Pro` 全量实测（取消/假 `.ttf`/0B/`81MB`/得意黑 `.otf`/马善政 `.ttf`/霞鹜文楷 25.9MB `.ttf`/思源宋体 26.4MB `.ttc`/站酷快乐体 `.ttf`/坏字体保旧字/冷重启持久化/笔记正文渲染/`恢复默认` 清理）并清理测试文件
  - [x] 更新 `doc/DEVELOPMENT.md`，提交功能修复并发布 `v1.6.18`
- 风险与回滚：`git checkout` 可完整回滚。
- 最新进度：2026-12-30 15:03 全部实测通过并清理测试文件，开始提交并发布 `v1.6.18`。

### [2026-12-30] 发布 v1.6.17 小版本
- 状态：已完成
- 目标：合入 Issue #15 所见模式标题下空行输入样式泄漏修复与单源 span 提取（`37aecbc`），发布 `v1.6.17`（`versionCode: 1000819`、`buildVersion: "32"`）并关闭/回复 Issue #15。
- 范围：`AppScope/app.json5`、`README.md`、`doc/TASKS.md`、Release 产物。

### [2026-12-30] 修复 Issue #15：所见模式标题下空行输入继承 H1 粗体与大字号
- 状态：已完成
- 目标：根治 GitHub Issue #15（在 `# 标题` 下方空列表/任务/引用/正文行输入时，首字被固化为正文字号加粗、后续字沿用 H1 大字号加粗且工具栏误亮 `H1`/`B`），并收口全部同类尾巴与 2 阶/3 阶防回归。
- 范围：`WysiwygStyleHelper.ets`、`WysiwygEditorEngine.ets`（`3743/3748` 行）、`AbilityHardening.test.ets`、`doc/DEVELOPMENT.md`。**不做**：改动 `DesignIndex.ets` 或标题 `\n` 行高语义。
- 分步清单：
  - [x] 拉取 Issue #15 录屏并在 `Mate 90 Pro` 上用 `helloworld` 像素级复现（`h` 小号加粗 + `elloworld` 大号加粗 + 工具栏亮 `B`）
  - [x] 在 `WysiwygStyleHelper.ets` 新增 `shouldNormalizeFreshEmptyLineInput` / `shouldSyncSelectionDespitePendingExpected` / 单源 `inlineFromSpanProps`，改造 `WysiwygEditorEngine.ets`（RC1–RC5 + 6 处同类 `typingStyle` 同步尾巴）
  - [x] 补充边界单测，跑通 `check arkts`（0 错误）、`default` 单测（114/114）、`devecocli build` 与 `audit-guard.ps1`（`FAIL=0`）
  - [x] 在 `Mate 90 Pro` 复测空有序 `1. ordereditem`、空无序 `helloworld`、空待办 `taskitem`、空引用 `quoteok`、主动 `B`+输入（导出 `- **boldtext**`）、未完成划线 `☐ cancelled`、Callout、代码块、`- ## KeepH2`（Issue #10）与标题内续写，并还原 `Edge-Long-Note.md`
- 风险与回滚：`git checkout` 可完整回滚。
- 最新进度：2026-12-30 13:05 已通过全部 4 台模拟器（手机/折叠展开+折叠/平板/二合一自由窗）极限复测，开始提交并发布 `v1.6.17`。

### [2026-12-28] 发布 v1.6.16 小版本
- 状态：已完成
- 目标：合入分享详情页重构与外部导入命名/目录单源化（`0f18f8f`），发布 `v1.6.16`（`versionCode: 1000818`、`buildVersion: "31"`）。
- 范围：`AppScope/app.json5`、`README.md`、`doc/TASKS.md`、Release 产物。

### [2026-12-28] 分享详情页重构（方案 A）与外部导入命名/目录单源化
- 状态：已完成
- 目标：按华为 Share Kit 官方 `share-sec-panel` / `share-sec-panel-back` 规范为 `ShareExtensionAbility` 增加轻量分享详情页，统一系统分享与外部「打开方式」导入的命名/默认目录规则，修复错误码吞没与跨进程设置不同步问题，并支持多文件分享（`maxFileSupported: 10`）。
- 范围：`ExtensionBridge.ets`、`NoteDao.ets`（只读路径列表）、`VaultManager.ets`（`readUriTextDetailed`）、`ShareNoteHelper.ets`（新增）、`ShareExtensionAbility.ets`、`pages/ShareDetailPage.ets`（新增）、`main_pages.json`、`module.json5`、`VaultViewModel.ets`（`3350/3380` 净减 29 行）、三 locale `string.json`（570/570/570）、`ExternalOpen.test.ets`、`doc/DEVELOPMENT.md`。**不做**：改动 `DesignIndex.ets`（保持 `4755/4756`）、改写原外部文件。
- 分步清单：
  - [x] 实测 `Mate 90 Pro` `.md`/`.txt` 分享并核对华为 Share Kit 官方文档
  - [x] 扩展 `ExtensionBridge`、`NoteDao`、`VaultManager.readUriTextDetailed` 与新增 `ShareNoteHelper.ets`
  - [x] 重构 `ShareExtensionAbility.ets`、新增 `ShareDetailPage.ets`、注册路由/多文件 UTD/三语言文案与接线 `VaultViewModel.ets`
  - [x] 补充边界单测，跑通 `check arkts`（0 错误）、`default` 单测（113/113）、`devecocli build` 与 `audit-guard.ps1`
  - [x] 模拟器实测（`Mate 90 Pro` 深色全场景 + `Mate X7` 浅色展开态，发现并修复 `指定目录` 靠后、底部留白偏紧与宽屏芯片居中对齐 3 处 UX 细节）
- 风险与回滚：`git checkout` 可完整回滚。
- 最新进度：2026-12-28 22:34 全部完成（含 `Mate X7` 对齐修正复检）。

### [2026-12-26] 发布 v1.6.15 小版本
- 状态：已完成
- 目标：合入 `MITNC-1.0` 许可证切换、模块声明与三语言「关于 / 许可」文案统一（`10022dd`），发布 `v1.6.15`（`versionCode: 1000817`、`buildVersion: "30"`）。
- 范围：`AppScope/app.json5`、`README.md`、`doc/DEVELOPMENT.md`、`doc/TASKS.md`、Release 产物。

### [2026-12-26] 发布 v1.6.14 小版本
- 状态：已完成
- 目标：合入多形态列表/顶栏宽度优化与 FAB 滚隐（`f54f8b9`）以及分屏双开窄屏自动折叠 + 访问历史后退/前进（`7831188`），发布 `v1.6.14`（`versionCode: 1000816`、`buildVersion: "29"`）。
- 范围：`AppScope/app.json5`、`README.md`、`doc/DEVELOPMENT.md`、`doc/TASKS.md`、Release 产物。

### [2026-12-26] 分屏双开宽度自动折叠（P0）与访问历史后退/前进（P1）
- 状态：已完成
- 目标：解决 `md` / 窄 `lg`（`< 1120vp`）开启「分屏双开」变成极窄竖条的缺陷（P0）；补齐零空间税的会话级笔记访问历史后退/前进（P1）；明确不做 Chrome 式多标签栏。
- 范围：`NoteHistoryStack.ets`（新增）、`DesignIndex.ets`（`4755/4756` 行）、`VaultViewModel.ets`（`3379/3380` 行）、`EditorPane.ets`（`1812/1815` 行）、三 locale `string.json`（545 键）、`AbilityHardening.test.ets`、`doc/DEVELOPMENT.md`。
- 分步清单：
  - [x] 新增纯逻辑 `NoteHistoryStack.ets`
  - [x] 补充 `NoteHistoryStack` 边界单测并接线 `VaultViewModel` / `DesignIndex` / `EditorPane` / `string.json`
  - [x] 跑通 `check arkts`、`default` 单测（107/107）、`devecocli build` 与 `audit-guard.ps1`（`FAIL=0`）
  - [x] 四台模拟器重装并实测 P0（`Mate X7` 自动收左栏双栏 `353+353vp` / 折叠态安全回退 / 关闭恢复左栏 / `MatePad Pro 13` 保留三栏）与 P1（后退/前进/`...` 菜单联动）
  - [x] 更新 `doc/DEVELOPMENT.md` 并汇报
- 最新进度：2026-12-26 14:44 全部完成并实测通过（`hilog` 零错误）。

### [2026-12-26] 多形态设备笔记列表标题宽度与卡片信息架构优化
- 状态：已完成
- 目标：根治折叠展开态（`Mate X7` `md` `707.2vp`）及窄分栏自由窗（`2in1` `840–950vp` / 手动拖窄）下笔记列表标题严重截断（`Markdo...`）的问题，并消除全端列表卡片的行 2 路径冗余。
- 范围：`HomeNoteCards.ets`、`DesignIndex.ets`（保持 `4755/4756` 行棘轮上限）、`SearchResultHeader.ets`、`EditorPane.ets`（`1801/1815` 行）、`WorkspaceView.ets`（`1862/1864` 行）、三 locale `string.json`（543 键）、`doc/DEVELOPMENT.md`、`doc/TASKS.md`。
- 方案要点：
  - `DesignIndex.ets`：`md` 下 `railBar` 收敛 `80 → 64vp`（padding `12 → 4`，保留 `56vp` 点击项与 `48vp` FAB）；修复 `splitNavBarWidthVp()` 在 `840vp` 的 `-83.5vp` 断崖（`md: min(400, max(280, w*0.5))`、`lg: min(560, max(400, w*0.4))`）；`navBarWidthRange([280, 640])` 收紧为 `[340, 640]` 防止 `lg` 拖窄压碎 `HdsNavigation` 标题与排序芯片。
  - `HomeNoteCards.ets`：三类列表卡片统一去除行 2 冗余 `item.path`，时间移至行 2 与目录徽章并排（徽章补 `flexShrink(1)+Ellipsis`，时间 `flexShrink(0)`）；`HomeRecentNoteCard`/`HomeBookmarkNoteCard` 使用 `@Local cardWidthVp` + `@Computed isCompact`（扣减多选框 `28vp` 后 `< 300vp`）并保留 ≥40×42vp `responseRegion`；`HomeTimelineNoteRow` 将收藏星移至行 2。
  - `SearchResultHeader.ets`：多选态改用 `Flex({ wrap: FlexWrap.Wrap })`，修复 `Mate X7` 展开窄栏下「移入回收站」右侧裁切。
  - `EditorPane.ets` / `WorkspaceView.ets`：新增 `isCompactHeader`（`paneWidthVp < 420vp`）收紧圆按钮为 `38vp`/间距 `4vp`；`isWide` 窄栏收起已存在于 `...` 菜单的「分屏双开」按钮（分屏激活时保留），`!isWide` 窄栏将「收藏」收进 `...` 菜单首项（全端同步补齐菜单入口）；阅读态接入 `MdDocumentView.onScrollOffset` 实现下滑自动隐藏编辑 FAB、上滑/回顶/切篇自动恢复（复用现有 `@Monitor`）。
  - 三 locale `string.json`：精简 `模板库`、`最近删除`、`编辑与新建` 副标题文案（543/543/543），消除 `Mate X7` `更多` 页最后 3 处省略号。
- 分步清单：
  - [x] 四台模拟器取证与华为文档核对
  - [x] 修改 `DesignIndex.ets`、`HomeNoteCards.ets`、`SearchResultHeader.ets`
  - [x] 修改 `EditorPane.ets`、`WorkspaceView.ets` 与三 locale `string.json`
  - [x] 跑通 `check arkts`、`default` 单测（106/106）、`devecocli build` 与 `audit-guard.ps1`
  - [x] 全四台模拟器重装实测（列表/时间线/收藏/多选/更多/右栏顶栏/FAB 滚隐/折叠态/拖窄极限）
  - [x] 补充 `doc/DEVELOPMENT.md` 并汇报完整结果
- 风险与回滚：`git checkout` 可完整回滚。
- 最新进度：2026-12-26 13:46 全部完成并四端复测通过（无裁切、无重叠、无回归）。

### [2026-12-26] 代码块行号升级为 `LayoutManager` 双单 `Text`（恢复跨行划词复制）
- 状态：已完成
- 目标：在保留软折行像素级对齐与不复制行号的前提下，用 `TextController.getLayoutManager()` + 单只读行号 `Text` + 单完整代码 `Text` 恢复原生跨行拖选复制，消除 400 行悬崖并规避 `Canvas` 8192px 纹理上限。
- 范围：`CodeHighlighter.ets`、`features/markdown/Index.ets`、`MdBlockView.ets`、`NoteShareCard.ets`、`LocalUnit.test.ets`、三 locale `string.json`、`doc/DEVELOPMENT.md`。
- 最新进度：2026-12-26 11:11 全部完成：`check arkts` 0 错误、`markdown` **116/116**、`devecocli build` 成功，`Mate 90 Pro` 实测跨行长按拖选（第 1→5 行、行号未入选区）、奇葩混合代码块、420 行无折叠行号与 `Mate X7` 浅色回归均通过。

### [2026-12-26] 发布 v1.6.13 小版本
- 状态：已完成
- 目标：合入 Issue #14 代码块行号显示与全局开关（`87096f3`），发布 `v1.6.13`（`versionCode: 1000815`、`buildVersion: "28"`）并关闭/回复 Issue #14。
- 范围：`AppScope/app.json5`、`README.md`、`doc/DEVELOPMENT.md`、`doc/TASKS.md`、Release 产物。

### [2026-12-26] Issue #14：代码块显示行号（对齐自动折行 + 二三阶最优解加固）
- 状态：已完成
- 目标：落实 GitHub Issue #14 并覆盖二阶/三阶影响：像素级对齐软折行 + `accessibilityLevel('no')` + `uiAppearance.getFontScale()` 适老化缩放 + 分享长图 `codeLineStart` 续编与 `SHARE_CODE_WRAP_CHARS = 26` + >400 行诚实折叠提示 + 全局可逆开关 `showCodeLineNumbers`（默认开，同步 `.onionnote/settings.json`）。
- 范围：`MdModel.ets`、`CodeHighlighter.ets`、`MdBlockView.ets`、`MdDocumentView.ets`、`ShareBlockSplitter.ets`、`NoteShareCard.ets`、`VaultViewModel.ets`、`AppSettingsBackup.ets`、`SettingsSheet.ets`、`EditorPane.ets`、`WorkspaceView.ets`、`DesignIndex.ets`、三 locale `string.json`（`markdown` 与 `default`）、`LocalUnit.test.ets`、`ShareBlockSplitter.test.ets`。
- 最新进度：2026-12-26 10:52 全部完成：三模块单测 **265/265**、`devecocli build` 成功、`Mate 90 Pro` 6 类极端代码块 + `ON/OFF` 开关实测（0 `APP_FREEZE` / 0 `THREAD_BLOCK`）与 `Mate X7` 浅色回归均通过。

### [2026-12-26] 发布 v1.6.12 小版本
- 状态：已完成
- 目标：一并合入桌面卡片 `#task` 清理/排版升级（`2202303`）与阅读器 `2*3*4` 词内单星号误判斜体修复（`a1d8015`），发布 `v1.6.12`（`versionCode: 1000814`、`buildVersion: "27"`）。
- 范围：`AppScope/app.json5`、`README.md`、`doc/DEVELOPMENT.md`、`doc/TASKS.md`、Release 产物。

### [2026-12-26] 桌面服务卡片去除 `#task` 前缀、全尺寸字号与排版优化及复杂待办清理
- 状态：已完成
- 目标：在所有规格桌面服务卡片（`1*2` / `2*2` / `2*4` / `4*4`）隐藏前缀/尾随 `#task`（及用户配置的快捷待办标签），只展示干净的待办正文；优化复杂/奇葩待办的显示清理（Markdown 语法、链接、Wiki 链接、冗余元数据、空白与超长词换行）；按 HarmonyOS 官方设计规范优化全尺寸字号与行数并完成模拟器视觉实测。
- 范围：`FormTaskHelper.ets`、`FormRefreshService.ets`、`cards/FormCard.ets`、`QuickTaskTagSetting.ets`、`features/vault/src/main/ets/db/BlockDao.ets`、`products/default/src/test/AbilityHardening.test.ets`、`doc/DEVELOPMENT.md`。**不做**：修改磁盘源笔记内容、改动 `FormTaskLocator` 原文定位语义。
- 分步清单：
  - [x] 完成代码审计、HarmonyOS 服务卡片规范调研与 `Mate 90 Pro` 基线截图
  - [x] 实现 `formatDisplayText`、有序任务对齐、`locateText` 透传、`QuickTaskTagSetting` 刷新与 `FormCard` 四尺寸排版/字号升级
  - [x] 补充极端复杂待办单测（`AbilityHardening.test.ets`），运行 `check arkts`、单测与 `devecocli build`
  - [x] 在 `Mate 90 Pro` 模拟器上实测全部 4 种规格（`1*2` / `2*2` / `2*4` / `4*4`）与 14 条极端/奇葩待办的视觉截图与交互（当场抓出 `@Builder` 按值传参切断响应式更新的真 Bug、孤立 `·` 换行及 `2*2` 断行密度微调并复测通过）
  - [x] 汇总报告并更新 `doc/DEVELOPMENT.md`、`audit-guard.ps1`
- 最新进度：2026-12-26 已全部完成：`check arkts` 0 错误、`vault` **44/44** / `default` **105/105**、`devecocli build` 成功、`audit-guard` `FAIL=0`，四尺寸卡片视觉与交互（切换全库/勾选回写/跨卡同步/直达源笔记）全部验证通过。

### [2026-12-26] 发布 v1.6.11 小版本
- 状态：已完成
- 目标：发布 `v1.6.11`（`versionCode: 1000813`、`buildVersion: "26"`），包含云端 WebDAV 拉取真实 `mtime` 修复与全仓 `sha256` 大小写/时间戳边界统一。
- 范围：`AppScope/app.json5`、`README.md`、`doc/DEVELOPMENT.md`、`doc/TASKS.md`、Release 产物。

### [2026-12-26] 发布 v1.6.10 小版本
- 状态：已完成
- 目标：完成 `v1.6.10`（`versionCode: 1000812`、`buildVersion: "25"`）版本号更新、release 未签名 `.hap` / `.app` 构建与校验、推送 `main` 与 `v1.6.10` tag，并创建 GitHub Release 上传 `onionnote-1.6.10-unsigned.hap`。
- 范围：`AppScope/app.json5`、`README.md`、`doc/DEVELOPMENT.md`、`doc/TASKS.md`、Release 产物；**不做**：功能改动、签名材料入库。
- 风险与回滚：GitHub Release 严禁附带 `-signed.hap`；本批为凌晨发布，建议白天在真机 `nova 14 Ultra` 复验核心路径。

### [2026-12-26] 大仓库（数千篇笔记）防冻屏与性能优化
- 状态：已完成
- 目标：根治仓库有数千篇笔记时的主线程阻塞与冻屏（`APP_FREEZE`）风险，确保打开、滑动、排序、读写与后台索引全程流畅不卡顿。
- 范围：`VaultTreeScanner.ets`（新增）、`RepoFs.ets`、`VaultManager.ets`、`DbHelper.ets`、`NoteDao.ets`、`IndexPipeline.ets`、`features/vault/Index.ets`、`NoteSortPrefs.ets`、`VaultViewModel.ets`、`DesignIndex.ets`、`LocalUnit.test.ets`。
- 方案要点（对照华为官方文档《多线程操作密集型关系型数据库和文件读写》与 `Interface (Transaction)`、`AGENTS.md` 红线 16/19）：
  - **一阶根因消除**：① 消除 `refreshTree`→`listVaultFiles`→`syncIndex`→逐文件 `statFile` 的 4 重同步遍历；② `IndexPipeline.indexNote` 合并为单写事务（数十次 autocommit fsync → 1 次）；③ `skipHidden` 在目录遍历期直接剪枝 `.history/`、`.trash/` 等隐藏目录；④ `UriRepoFs.list` 优先走 `statSync(path)`（3 syscall → 1 syscall）。
  - **二阶/三阶防回归**：① `VaultTreeScanner.scanPathOffThread` 仅接收纯原始路径/参数并返回纯字段 POD 数组（零 HAR 单例依赖，规避 faqs-arkts-47），URI 仓库自动降级为 12ms 时间片迭代让帧；② `DbHelper.runExclusiveWrite` / `runInTransaction` 串行化全部写事务，杜绝后台索引与用户保存并发触发 `14800024`；③ `scanVault` 改为差异更新（不再先清空整表，避免中途被杀丢索引）并对未变更文件跳过 `sha256` 重算；④ `VaultViewModel` 引入 `indexRunGen` 代际取消令牌，切库/重扫立即中止旧批次，且 `selectVault` 改为首屏立即可用 + 后台 12ms 时间片增量索引；⑤ `refreshAllTags` 改 `Set` O(T)、`DesignIndex.shelfNotes` 改 `mtimeByPath.has` O(1)、`NoteSortPrefs` 缓存 `intl.Collator`（带运行时探针兜底单测宿主）。
- 分步清单：
  - [x] 全链路审计定位 9 处阻塞/冗余 I/O 热点并查阅华为官方并发与事务文档
  - [x] 新建 `VaultTreeScanner.ets` 并改造 `RepoFs`/`VaultManager`/`DbHelper`/`NoteDao`/`IndexPipeline`/`NoteSortPrefs`/`VaultViewModel`/`DesignIndex`
  - [x] 补充 3,000 条大仓库建树与串行写锁恢复单测（4 模块单测全绿）
  - [x] `Mate 90 Pro` 导入 2,500 篇笔记 + 500 份 `.history/` 隐藏快照实测冷启动/滚动/排序/开篇/抽屉与后台索引
- 最新进度：2026-12-26 全部完成：`check arkts` 9 文件 0 错误、`devecocli build` 成功、`audit-guard` `FAIL=0`、`markdown` **113/113** / `vault` **44/44** / `default` **101/101** 全通过；`Mate 90 Pro` 实测 `imported`（2,500 篇，500 份隐藏快照全剪枝）冷启动首帧 ~200ms、快速滑动与 `文件名 ↑/↓` 瞬时响应、后台建满 2,500 篇索引全程 0 `APP_FREEZE` / 0 `THREAD_BLOCK` / 0 `14800024`。

### [2026-12-26] 模拟器端到端实测 Documents/ 与自选目录仓库全流程及极端条件
- 状态：已完成
- 目标：在 `Mate 90 Pro`（`127.0.0.1:5555`）与 `Huawei_2in1_Foldable`（`127.0.0.1:5559`）模拟器上完整点击系统授权/文件选择器弹窗，端到端实测 `文档`（`Documents/`）与 `自选目录`（`userDir`）两类仓库。
- 范围：`features/vault/src/main/ets/manager/RepoFs.ets`、`products/default/src/main/ets/viewmodel/PublicVaultCreator.ets`、`products/default/src/main/ets/view/design/DialogHost.ets`。
- 分步清单：
  - [x] 核查 `VaultManager` / `RepoFs` / 授权持久化代码路径与 debug profile ACL（已确认含 `READ_WRITE_DOCUMENTS_DIRECTORY` 与 `FILE_ACCESS_PERSIST`）
  - [x] 实测 `文档`（`Documents/`）弹窗授权、`mkdir`、写笔记、冷启动与 `renameSync`（抓到 `Documents/` 下 `-13 EACCES` 致命 Bug 并修复）
  - [x] 实测 `自选目录`（系统文件选择器弹窗）选目录建库（含中文/空格/括号、空文件、`.tmp` 过滤）、嵌套写日记、冷启动持久化（`activated 1 custom vault permission(s)`）
  - [x] 实测删除 `userDir` 仓库专用提示文案且磁盘原始文件 100% 保留；核查 `Mate 90 Pro` 手机端 `文档` 误露问题并修复
  - [x] 汇总实测报告并更新 `doc/DEVELOPMENT.md`
- 风险与回滚：三处修复均为最小范围防御性回退/门控；待真机 `nova 14 Ultra` 复验 `自选目录`（手机端 `DocumentSelectMode.FOLDER` 在模拟器上 `浏览` 视图无直选底栏，仅右上角菜单 `多选` 可勾选）与 `Documents/` `utimes` 日志。
- 最新进度：2026-12-26 00:47 已完成全部实测与修复回归：`devecocli check arkts` 0 错误、`devecocli build` 成功、`audit-guard` `FAIL=0`；`2in1` 上 `Doc2in1Test` 创建 `日记/2026-12/2026-12-26.md` 成功且零 `.tmp` 残留；`Custom2in1Test` 冷启动恢复授权、删除不删 `docs2/` 原文件均验证通过；`Mate 90 Pro` 新建弹窗已正确隐藏 `文档` 与无关 `使用已有文件夹` 开关。

### [2026-12-25] 列表时间改为方案 A（绝对时间 + 自然日）并修复同步 mtime 修复遗漏
- 状态：已完成
- 目标：将笔记列表时间统一改为方案 A（今天 `HH:mm` / 昨天 / 当年 `MM-DD` / 跨年 `YYYY-MM-DD`，零 60s 常驻定时器，仅在 `onForeground`/`onPageShow`/同步/保存刷新 `dayKey`），并修复 `becdfb9` 中 `SyncMtimeHelper.applyRepairs` 漏调于正常提交路径 `persistSyncState()` 的 Bug。
- 范围：`NoteTimeFormatter.ets`（新增）、`NoteActionHelper.ets`、`HomeNoteCards.ets`、`RecentNotesPanel.ets`、`VaultViewModel.ets`、`DesignIndex.ets`（0 净增）、`string.json`×3、`SyncModel.ets`、`SyncEngine.ets`、`SyncViewModel.ets`、`AbilityHardening.test.ets`、`SyncEngine.test.ets`。**不做**：改动 `PullSyncIndicator` 的「上次同步」相对时间。
- 方案要点：新建无 UI 依赖的 `NoteTimeFormatter.ets` 作为单一事实源；严格按自然日（`new Date(y, m, d - 1)`）判断「昨天」，消除 48h 滑动窗口误差；`VaultViewModel` 维护 `@Trace dayKey`（由 `refreshTree` / `onForeground` / `onPageShow` / `refreshDerivedViews` 刷新）并通过 `@Param dayKey` 下传四类卡片，确保跨午夜时 `Repeat.virtualScroll` 正常刷新；在 `SyncEngine.persistSyncState()` 采集 `finalEntries` 前调用 `SyncMtimeHelper.applyRepairs()` 并把 `mtimesRepaired` 接入 `SyncViewModel.onSyncComplete`。
- 分步清单：
  - [x] 核查现有时间格式化分散点与 `SyncMtimeHelper.applyRepairs` 调用链（发现仅在 `persistPartialCheckpoint` 调用，成功路径漏调）
  - [x] 新建 `NoteTimeFormatter.ets` 并修复 `SyncModel`/`SyncEngine`/`SyncViewModel`
  - [x] 收敛 `NoteActionHelper`、`HomeNoteCards`、`RecentNotesPanel` 并接线 `VaultViewModel`/`DesignIndex`/三 locale `string.json`
  - [x] 补充单元测试，运行 `check arkts`、单测、`devecocli build`、`audit-guard` 与模拟器验证
- 风险与回滚：`DesignIndex.ets`（4756/4756）、`VaultViewModel.ets`（3380/3380）、`SyncEngine.ets`（1530/1531）均严守基线；真机 `Documents/` 仓库是否允许 `fileIo.utimes` 以及 WebDAV 远端自身是否保留旧 `mtime` 仍需真机实测日志确认（`utimes` 失败时不会写脏 `sync_state`）。
- 最新进度：2026-12-26 00:21 已完成列表时间方案 A、同步 `mtime` 修复与 `HomeTimelineNoteRow` 窄容器紧凑态（`< 320vp` 隐藏冗余迷你封面并收紧间距/按钮，零改 `DesignIndex.ets`）。`check arkts` 0 错误、`default` 单测 **100/100** 通过、`devecocli build` 成功、`audit-guard` `FAIL=0`；四台模拟器全覆盖实测通过：`Mate X7` 窄左栏标题（`会议纪要`/`待办清单`/`读书笔记`/`项目计划`）与 `Templates` 徽章完整展示，`Mate 90 Pro` / `Huawei_2in1_Foldable` / `MatePad Pro 13` 宽形态保持原样零回归。待真机 `nova 14 Ultra` 无线调试上线后确认 `repaired=` 与 `uri utimes` 日志。

### [2026-12-25] 服务卡片「待办事项」升级（+ 新增待办到今日日记 + 四尺寸 Ceramic Washi 美学）
- 状态：已完成
- 目标：在桌面服务卡片增加「+ 新增待办事项」入口（一键拉起主应用轻量弹窗，写入今日日记并立即刷新桌面卡片），并将 `OnionNoteCard` 全部 4 种尺寸（`1*2`/`2*2`/`2*4`/`4*4`）升级为 Ceramic Washi 纸感美学与大触控热区圆环勾选。
- 范围：`form_config.json`、`FormTaskHelper.ets`、`FormExtensionAbility.ets`、`cards/FormCard.ets`、新增 `FormRefreshService.ets`、`FormQuickAddService.ets` 与 `QuickAddTaskDialog.ets`、`AbilityContextHolder.ets`、`DefaultAbility.ets`、`DesignIndex.ets`（最小接线）、`AbilityHardening.test.ets`。
- 方案要点：HarmonyOS 服务卡片不支持卡内弹键盘输入，采用官方最佳实践：`+` 按钮 `postCardAction(router, { shortcutAction: 'quick_add_task' })` 秒拉起 `openCustomDialog` 输入弹窗（自动聚焦）→ `FormTaskHelper.appendTaskToDailyNote` 写入今日日记 `- [ ] xxx` → 索引刷新 → `formProvider.updateForm` 即时刷新所有已添加卡片。卡片数据构建抽离至 `FormRefreshService.ets`（单一事实源），卡片 UI 严格保持 V1 `@Component` + `@LocalStorageProp` 且零硬编码颜色（复用 `app.color.*` 深浅双模式色板）。
- 分步清单：
  - [x] 核查现有卡片代码、`shortcutAction` 路由、今日日记路径 API 与色板资源
  - [x] 增强 `FormTaskHelper.ets`、新增 `FormRefreshService.ets` 与 `FormQuickAddService.ets`、更新 `FormExtensionAbility.ets` 与修复 `form_config.json` 乱码
  - [x] 重设计 `FormCard.ets`（`1*2` / `2*2` / `2*4` / `4*4` 四尺寸 Ceramic Washi 视觉 + 大热区圆环勾选）
  - [x] 新增 `QuickAddTaskDialog.ets`，在 `AbilityContextHolder`/`DefaultAbility`/`DesignIndex` 最小接线 `quick_add_task` 与 `open_note`
  - [x] 补充单元测试、`devecocli check arkts`、`default` 单测、`devecocli build` 与 `audit-guard` 核验
- 风险与回滚：保持 `DesignIndex.ets` ≤ 4756（实际 `4754/4756`）；卡片桌面交互须真机/模拟器手动添加到桌面后最终复验。
- 最新进度：2026-12-25 已完成。`devecocli check arkts` 0 错误、`default` 单测 **98/98** 通过（新增 `supports form card quick task append, dimensions, source label, and summary`）、`devecocli build` 成功（`21s`）、`audit-guard` `FAIL=0`（仅存量大文件 WARN）。待真机/模拟器将卡片手动添加到桌面做视觉与交互复验。

### [2026-12-24] 发布 v1.6.9 小版本
- 状态：已完成
- 目标：将 v1.6.8 之后 18 个提交作为 v1.6.9 发布（GitHub Release 仅未签名 hap + AGC 发布签名 app），并完成发布前回归。
- 范围：`AppScope/app.json5`、`README.md`、`doc/DEVELOPMENT.md`、Release 产物；**不做**：功能改动、签名材料入库。
- 方案要点：版本 `1.6.9` / `1000811` / build 24；Release 提交只动版本与文档（红线 14）；`devecocli build --build-mode release --assemble-type assembleApp` → `hap-sign-tool sign-app` 重签 → `verify-app`/`verify-profile` → GitHub REST API 建 Release 并只上传 `onionnote-1.6.9-unsigned.hap`。
- 分步清单：
  - [x] 发布前回归：audit-guard、四模块单测 248/248、debug build、模拟器冒烟
  - [x] 版本号与 README/DEVELOPMENT 更新
  - [x] release 构建、签名校验、未签名 hap 导出到 `dist/`
  - [x] 提交 Release commit（`7ca683a`）+ 打 tag `v1.6.9` + 推送
  - [x] 创建 GitHub Release 并上传未签名 `onionnote-1.6.9-unsigned.hap`（`2,437,638` 字节）
- 风险与回滚：Release 签名材料在仓库外，产物已校验无敏感条目；回滚点 = 删除 tag/Release 并还原版本号提交。
- 最新进度：2026-12-25 已完成。`v1.6.9` GitHub Release 已附未签名 `.hap`；`onionnote-1.6.9-release-signed.app` 已用新 Release Profile（`oninonnoterelease20261224Release.p7b`，含 `READ_WRITE_DOCUMENTS_DIRECTORY` 与 `FILE_ACCESS_PERSIST` 双 ACL）重签并校验通过（`1,179,922` 字节），已由用户上传 AGC。

### [2026-12-24] Issue #12 跟进：加强同步网络类失败的原因提示
- 状态：已完成
- 目标：落实 issue #12 维护者回复——网络异常（如手机开代理）导致同步未执行/失败时必须给出可定位原因的提示，避免「无报错但没同步」。
- 范围：`features/sync/src/main/ets/provider/WebDavProtocol.ets`（错误码翻译）、`WebDavProvider.ets`（请求/流式失败包装与重试判定）、`features/sync/src/main/ets/engine/SyncErrorPolicy.ets`（网络错误致命化）、`features/sync/Index.ets`（导出）、`products/default/src/main/ets/viewmodel/SyncViewModel.ets`（前置条件缺失提示）、`string.json`×3、单测 2 个文件。**不做**：新增网络探测/代理绕行逻辑。
- 方案要点：把 netstack 23xxxxx 错误码映射为「网络错误：原因(错误码) [请求阶段]；原始信息」统一文案，覆盖 DNS/连接/超时/证书/明文 http 被拦截/代理网关等场景并提示检查代理/VPN；证书、URL、系统拦截类错误不再做无意义重试；`isFatalSyncError` 将「网络错误」判为致命，首条连接失败即中止整轮并只展示一条明确原因；同步因仓库目录不可用或未配置服务器地址而未执行时，也写回 FAILED 状态并在手动触发时弹窗说明。
- 分步清单：
  - [x] `WebDavProtocol` 新增 `networkErrorHint`/`describeNetworkError`/`isTransientNetworkCode`
  - [x] `WebDavProvider` 请求与流式下载失败统一包装，非瞬时网络码立即上抛
  - [x] `isFatalSyncError` 纳入网络错误；`SyncViewModel` 补「未执行」原因提示
  - [x] `string.json` 三 locale 同步新增键与提示文案
  - [x] 补 `WebDavProtocol.test.ets` / `SyncEngine.test.ets` 单测
  - [x] 运行 `check arkts`、`default` 单测、`devecocli build`、`audit-guard`
- 风险与回滚：网络错误改为致命会减少「逐项失败但继续」的容忍度；回滚点 = 撤销上述 4 个 ets 改动与新增文案/单测。`WebDavProvider` 净增 0 行（`destinationPathOf` 纯函数提取到 `WebDavProtocol` 抵消），未上调棘轮基线。
- 最新进度：2026-12-24 全部完成：`check arkts` 7 文件 0 错误、`default` 单测 **97/97** 通过、`devecocli build` 成功（`6.7s`）、`audit-guard` `FAIL=0`（仅存量 WARN），locale 三端键集 511/511 对齐。

### [2026-12-24] 修复华为云测 Mate 60 Pro 侧栏 FileTreeView 越界截断（WorkspaceView）
- 状态：已完成
- 目标：根治云测报告（`HUAWEI_Developer.mhtml`/`2`/`3`）中 `[List] [0, 305, 975, 2811]`、`[0, 502, 975, 3008]` 真实底边溢出屏高 `2720px` 的布局 Bug。
- 根因：`WorkspaceView.ets` 窄屏 `SideBarContainer`（`sideBarWidth(300)` × `3.25` = **`975px`**）内 `Column` 放置了 `notesHeader()`（`305px`）+ 可选 `bookmarkSection()`（`+197px` → `502px`）+ `FileTreeView`；但 `FileTreeView` 未设 `.layoutWeight(1)` 且内部 `List` 写了 `.height('100%')`，导致 `bottom = 305 + 2506 = 2811px` / `502 + 2506 = 3008px`，真的溢出屏底 `91px` / `288px`。
- 修复：`WorkspaceView.ets:612` 给 `FileTreeView` 调用点补 `.layoutWeight(1)`（净增 0 行，保持 `1864/1864`）。云测第 4 条 `[Swiper]` 缺少回弹警告保持 `.effectMode(EdgeEffect.None)` 不回退（否则会重新引入 `1be34f9` 根治的抽屉返回右偏冻结 Bug）。
- 验证：`devecocli check arkts`（0 错误）、`devecocli build` 成功（`6.2s`）、`audit-guard` `FAIL=0`。

### [2026-12-24] 根治从左侧文件夹抽屉返回笔记目录后偶发未居中（Swiper 过冲冻结 + 抽屉分层加固）
- 状态：已完成
- 目标：根治从左侧文件夹抽屉返回笔记目录后偶发向右偏移未居中、需再点一下才归位的问题。
- 范围：新增 `products/default/src/main/ets/viewmodel/DrawerGestureHelper.ets`、`products/default/src/main/ets/pages/DesignIndex.ets`、`products/default/src/test/AbilityHardening.test.ets`。
- 根因与方案要点：
  1. **直接元凶（Mate 90 Pro `d3_swipe_close.jpeg` 100% 复现）**：外层主 `Swiper` 漏写 `.effectMode(EdgeEffect.None)`（内层 `filesSegment` Swiper 已写），右滑打开抽屉时并发手势将第 0 页拉进右边界弹簧过冲态，随即 `.disableSwipe(true)` 将过冲偏移冻结在屏幕上（底栏在 `Swiper` 外故未偏移，`filesPage()` 右偏约 18vp 裁切右侧「文件名」「选择」「列表」图标）。修复：外层主 `Swiper` 补 `.effectMode(EdgeEffect.None)`。
  2. **最佳实践加固**：按红线 2 将 `.shadow` 与 `.clip`/`.borderRadius` 分离至外/内双层 `Stack`；抽出 `DrawerGestureHelper` 单源收敛横向主导判定、开/关夹紧、吸附阈值与位移/进度；修正遮罩 `onActionCancel` 按 `this.showFolderDrawer` 恢复目标态；在 `openFolderDrawer`/`closeFolderDrawer` 的 `animateTo` 增加 `onFinish` 终态兜底归零。
- 分步清单：
  - [x] 新建 `DrawerGestureHelper.ets`
  - [x] 更新 `DesignIndex.ets` 抽屉分层、手势、`onFinish` 兜底与主 `Swiper` `.effectMode(EdgeEffect.None)`（`4730/4756` 行，净减 21 行）
  - [x] 补充 `AbilityHardening.test.ets` 单测
  - [x] 运行 `check arkts`、`default` 单测、`devecocli build`、`audit-guard` 与 Mate 90 Pro 模拟器前后对比回归
- 风险与回滚：回滚点 = 删除 `DrawerGestureHelper.ets` 并还原 `DesignIndex.ets` 改动。
- 最新进度：2026-12-24 全部完成：`check arkts` 3 文件 0 错误、`default` 单测 **91/91** 通过、`devecocli build` 成功（`6.5s`）、Mate 90 Pro（`127.0.0.1:5555`）前后对比截图确认右滑打开→左滑关闭与斜滑滚列表均像素级居中、零崩溃。

### [2026-12-24] 修复 Issue #13：笔记列表默认按「最近修改」排序、双向切换并记住用户选择
- 状态：已完成
- 目标：解决外部 WebDAV 同步日记库打开后默认不是「最近修改」且重启后排序选择丢失的问题（Issue #13），并支持时间（新→旧/旧→新）与文件名（A→Z/Z→A）点击原地切换。
- 范围：新增 `products/default/src/main/ets/viewmodel/NoteSortPrefs.ets`、`products/default/src/main/ets/pages/DesignIndex.ets`（最小接线）、`products/default/src/test/AbilityHardening.test.ets`。
- 方案要点：复用 `onionnote_preferences` 中的 `files_sort_mode`（`0` 默认 / `1` 时间↓ / `3` 时间↑ / `2` 文件名↑ / `4` 文件名↓，出厂默认 `1`），收敛 `normalize()`、`nextMode()`、`isChipSelected()`、`directionArrow()`、`compareMtime()`、`compareName()` 纯函数与 `writeGeneration` 代际保护。
- 分步清单：
  - [x] 核查 `DesignIndex.ets` 排序逻辑与 `refreshAfterSyncChanges` 的 `mtimeByPath` 刷新链
  - [x] 新建 `NoteSortPrefs.ets`（含双向切换与向后兼容档位）并在 `DesignIndex.ets` 最小接线（`4751/4756` 行）
  - [x] 补充 `AbilityHardening.test.ets` 规范化、双向翻转、比较器与代际保护单测
  - [x] 执行 `devecocli check arkts`、`default` 单测、`devecocli build` 及 Mate 90 Pro 模拟器全链路实测
- 风险与回滚：回滚点 = 仅删除 `NoteSortPrefs.ets` 并还原 `DesignIndex.ets` 排序改动。
- 最新进度：2026-12-24 全部完成：`devecocli check arkts`（3 文件 0 错误）、`default` 单测 **90/90** 通过、`devecocli build` **BUILD SUCCESSFUL**（`7.3s`）、`DesignIndex.ets` **4751/4756 行**；Mate 90 Pro（`127.0.0.1:5555`）实测 `1 → 3 → 重启仍 3 → 2 → 4 → 重启仍 4 → 1` 全链路通过。

### [2026-12-24] 第四轮复盘后审查修复（门禁/原子写/僵尸API/单测/色板门禁）
- 状态：已完成
- 目标：对 `8d2e8ec` 之后 18 个提交逐条对照红线 1–20 审查，修复发现的结构性问题（不止于 audit-guard 绿）。
- 范围：`scripts/audit-guard.ps1`、`features/vault`（RepoFs/VaultManager/单测）、`features/markdown`（单测）、`products/default`（VaultManagerSheet/DesignIndex/MultiSelectActions/string.json×3）、`doc/DEVELOPMENT.md`、`AGENTS.md`。**不做**：WysiwygEditorEngine 其余 ~85 处 `richController` 调用的逐点包裹（分类结论已入档）。
- 分步清单：
  - [x] 门禁 12 由「仅看最新提交」改为「近 30 天全部源码提交区间扫描」（堵 `c1e6527` 00:08 被掩盖的盲区）
  - [x] `UriRepoFs.writeText/writeBytes` 改 `writeAtomic`（temp+rename，降级 copy）
  - [x] 僵尸 API 清理：`attachVaultFromFolderUri` 删除、`revokeCustom` 接入删除仓库流程、`MultiSelectActions.toggleAll` 删除、`listNames` uri 回退删除
  - [x] 删除 userDir 仓库不删用户磁盘文件 + 专用确认文案（三 locale）+ `removeDirectory` 空路径短路
  - [x] RepoFs `readText` 契约统一（缺失/失败 → '' + warn），基类补注释
  - [x] 新增门禁 16（FAIL）：DesignPalette 硬编码兜底色 vs color.json 对等
  - [x] 补单测：混排列表拆分、`..`/绝对路径归一化与 `RepoUri.join` 不越根
  - [x] 事务守卫覆盖率分类结论入档（红线 18 分类记录）
  - [x] AGENTS.md 设备映射改 netstat+PID 实证法（devecocli emulator list 配对不可信）
  - [x] `devecocli check arkts` / 四模块单测 / `devecocli build` / `audit-guard` 全绿
- 风险与回滚：门禁改动只影响本地提交前置检查；RepoFs 原子写与删除语义变更触及数据路径，回滚点 = 本次开工前 HEAD `1f12437`。
- 最新进度：2026-12-24 全部完成。门禁 16 已做正/负向验证（错位时 FAIL，还原后 PASS）；门禁 12 PASS 文案确认覆盖近 30 天。

### [2026-12-23] 修复 WysiwygEditorEngine 同步重入栈溢出崩溃
- 状态：已完成
- 目标：根治 nova 12 Pro v1.6.7 上 100% 必现的 `RangeError: Stack overflow!`（Fingerprint `da207526...11e0`，`applyInlineTrigger` → `addTextSpan` 同步回调 `onDidChange` → `handleDidChange` → `tryLiveMarkdownTriggers` → `applyInlineTrigger` 无限递归）。
- 范围：`products/default/src/main/ets/view/design/WysiwygEditorEngine.ets`、`WysiwygEditor.ets`、`features/markdown/src/test/LocalUnit.test.ets`。**不做**：添加 `try-catch` 吞 `RangeError`、添加魔法递归深度上限、修改其他未提交任务文件。
- 方案要点：在 `WysiwygEditorEngine` 引入引用计数事务守卫 `programmaticDepth` + `runProgrammaticMutation(fn)`，在 `handleDidChange` 与 `handleSelectionChange` 入口拦截同步重入（避免破坏 `expectedProgrammaticText` 或误清 `pendingTextMutation`），包裹 `applyInlineTrigger`、`applyBlockTrigger`、`tryFinalizeWikiAround`、`tryLiveAutoPairWiki` 四处同步改写点；同时在 `WysiwygEditor.ets` 的 `onDidChange`/`onSelectionChange` 跳过重入期 `dispatchCompletion(null)` 派发，消除无谓的 `stateMgmt` 代理开销与补全弹窗误关。
- 分步清单：
  - [x] 核对两份原始崩溃日志（同 Fingerprint，15s 内连续复现两次）与 `WysiwygEditorEngine.ets` 棘轮基线（3734/3748）
  - [x] 落地 `programmaticDepth` / `runProgrammaticMutation` 并包裹四处高危同步改写点（3730/3748 行）
  - [x] `WysiwygEditor.ets` 跳过重入期 `dispatchCompletion`
  - [x] 补充 `WysiwygTriggers.matchInlineSyntax` 嵌套/连击回归单测（实锤 `#tag ` 为纯文本不动点，证明引擎事务守卫结构性必需）
  - [x] 执行 `devecocli check arkts`、markdown 单测、`devecocli build` 与 `audit-guard` 核验
- 风险与回滚：保持 `WysiwygEditorEngine.ets` 行数 ≤ 3748；回滚点 = 仅还原上述三个文件改动。
- 最新进度：2026-12-23 已完成。`devecocli check arkts` 3 文件 0 错误；`markdown` 单测 **108/108** 通过；`devecocli build` **BUILD SUCCESSFUL**（15.6s）；`audit-guard` 中 `WysiwygEditorEngine.ets` 3730/3748 PASS（另 3 项 FAIL 均来自工作区并行的另一未提交任务）。建议后续真机输入 `#标签 ` 验证零崩溃。

### [2026-12-22] 多选笔记增强 + 任意目录（两期）
- 状态：已完成
- 目标：在一期补齐笔记多选（全选 + 批量移动），并把仓库根抽象为 RepoFs；二期统一支持 2in1/手机端「用户自选任意目录」（DocumentViewPicker FOLDER + persistPermission）且重启后可恢复。
- 范围：`products/default`（DesignIndex / SearchResultHeader / SelectionUtil / DialogHost / PublicVaultCreator）、`features/vault`（VaultManager / VaultDao / 新增 RepoFs）、`features/domain`（VaultInfo）、`features/sync`（SyncEngine / WebDavProvider / ConflictResolver 收口到 RepoFs）。**不做**：多选批量收藏、批量重命名；不改持有 `readonly` 的签名配置。
- 方案要点：一期先落地「多选全选/批量移动」，复用系统 `openCustomDialog` 的 MOVE 场景（`DialogHostParams.targetPaths`）。二期核心是把仓库根抽象为 `RepoFs`（`SandboxRepoFs` 包现有 `fileIo` 路径逻辑，`UriRepoFs` 走 open→fd→list/fstat→close + 统一 `joinUri`），sync 引擎只依赖接口；uri 不进跨设备同步，`sync_index` 增 `repoUri` 触发换仓库全量重建；授权 select→立即 persist→启动 activate→换目录 revoke 旧的，失效进「仓库不可用」态不清索引。参考 `devecocli docs`：`@ohos.fileshare` persistPermission/activatePermission（API12+）、`@ohos.file.picker` DocumentSelectMode.FOLDER。
- 分步清单：
  - [x] 1.1 SelectionUtil 增 `selectAll`；SearchResultHeader 增「全选 / 移动」；DialogHost MOVE 支持批量；DesignIndex 列表 & 搜索页接线
  - [x] 1.2 RepoFs 接口 + SandboxRepoFs/UriRepoFs，收口 features/vault 文件 IO（buildTree/scanVault/refreshNote/relocate/trash/restore/emptyTrash/listTrash/listVaultFiles/importImageBuffer/importAttachment/listTemplates/createTemplate/installPresetTemplates 均走 RepoFs）
  - [x] 1.3 RepoFs 收口 features/sync（SyncEngine / WebDavProvider / ConflictResolver）
  - [x] 2.1 VaultInfo locationType/rootUri + VaultDao 迁移 + PublicVaultCreator CUSTOM（picker/persist/activate/revoke）
  - [x] 2.2 全量收口 rootPath 消费点：BookmarkStorage/TemplateStorage/FileHistory/SyncViewModel 冲突路径均改走 RepoFs；listVaults/listMissingVaults 用 `repo.rootAvailable()`；export/backup 对 userDir 降级（rootPath 为空天然跳过，export 显式抛错）
  - [x] 2.3 uri 建库（createVaultFromFolderUri）+ DocumentViewPicker FOLDER + fileShare.persistPermission/activatePermission/revokePermission + FILE_ACCESS_PERSIST 权限 + 三 locale 文案 + DialogHost CUSTOM chip + DesignIndex 分支泛化
  - [x] 构建 + 单测 + 三端/真机冒烟 + DEVELOPMENT.md 补记
- 风险与回滚：RepoFs 收口是高风险重构，逐文件替换每步 `devecocli build` 验证；`renameSync` 原子写入语义已在接口保留。回滚点 = 本次开工前 HEAD `c0e3794`。
- 最新进度：2026-12-24 全部完成。**nova 14 真机**实测自选 `Download` 目录可用、重启后仍可用；推送前四模块全量单测 **241/241** 通过（`common` 1/1、`markdown` 109/109、`vault` 41/41、`default` 90/90），三台模拟器（`5555` Mate 90 Pro、`5557` MatePad Pro 13、`5559` Huawei_2in1_Foldable）安装启动零应用崩溃。

### [2026-12-21] v1.6.6 小版本发布（GitHub Release 未签名 hap + AGC 发布签名 .app）
- 状态：已完成
- 目标：将 `v1.6.5` 后累积的 Issue #11/#10/#9 修复、代码审查加固、视觉检查修正及三项边角 Bug 根治以 `v1.6.6`（`versionCode: 1000808`、`buildVersion: "21"`）打包发布至 GitHub Release（仅未签名 `.hap`）并产出于 AGC 发布签名 `.app`。
- 范围：`AppScope/app.json5`、`README.md`、`doc/TASKS.md`、`doc/DEVELOPMENT.md`、构建产物（不入库）。**不做**：业务代码改动、修改签名配置、公开附带签名包。
- 分步清单：
  - [x] 发版前最终三端冒烟与 231/231 单测通过
  - [x] 升版本号至 `1.6.6`（`1000808` / `buildVersion: "21"`）并更新 `README.md`
  - [x] 构建并校验 `onionnote-1.6.6-unsigned.hap`（`5811665` 字节，零敏感文件）
  - [x] 构建、签名并校验 `onionnote-1.6.6-release-signed.app`（`1151815` 字节，`verify-app`/`verify-profile` 通过），还原 `BuildProfile.ets`
  - [x] `audit-guard` + 提交 + tag `v1.6.6` + 推送 + 发布 GitHub Release（仅附未签名 `.hap`）
- 风险与回滚：签名材料仅只读引用，构建后已还原 `BuildProfile.ets`；回滚点 = `45a7194`。
- 最新进度：2026-12-21 全部产物已生成并校验通过（`onionnote-1.6.6-unsigned.hap` `5811665`B、`onionnote-1.6.6-release-signed.app` `1151815`B），正在执行 `audit-guard`、提交推送与 GitHub Release 上传。

### [2026-12-21] 第四轮复盘沉淀（门禁13/15、红线18/19、分享纹理余量）
- 状态：已完成
- 目标：把第四轮复盘（近 5 天 PR/返工/根因分析）沉淀为可自动执行的规则与门禁，堵住「locale 手工翻译无校验」「Repeat templateId 运行时契约无静态核对」「半抽象（新增谓词未收敛旧实现）」三类共性根因。
- 范围：`scripts/audit-guard.ps1`（新增门禁 13 locale parity FAIL、门禁 15 Repeat templateId WARN）、`AGENTS.md`（新增红线 18 抽象收敛律、红线 19 UI 线程计算卸载律）、`NoteShareCard.ets`（分享拼接总高 8000→7600 留余量 + TaskPool 延期决策注释）、`doc/DEVELOPMENT.md` 当日补记。**不做**：FormCard V1→V2 迁移（调研结论：`@LocalStorageProp` 为 V1-only、服务卡片绑定 LocalStorage，平台约束须保持 V1，属有意设计）；批量替换现存裸 `WysiwygBlockKind.HEADING` 判断（调研结论：11 处均为合法的「源码 markdown 形态 / Enter-split / 构造」纯类判断，强行改 `isHeadingParagraph` 会引入 Enter 列表续行回归）。
- 方案要点：门禁 13 比对 base/en/zh_Hant 三个 string.json 的 `name` 键集合必须完全一致（当前实测 504/504/504 + markdown 模块 5/5/5 对等）；门禁 15 静态提取 `.templateId(...)` 返回值字面量并核对存在 `.template('<name>', ...)` 注册；红线 18 规定「新增谓词须同 commit 收敛被取代的旧实现点」并明确「纯类判断（serialize/parse/construct/Enter-split）为合法例外」；红线 19 规定 UI 线程 >16ms 计算默认 TaskPool 卸载，但记录本次分享解析 TaskPool 化因「跨 HAR 模块隔离 + 类实例原型丢失」风险而**延期**（现状 setTimeout(40)+进度浮层+大小熔断已满足红线 16）。
- 分步清单：
  - [x] 立项登记
  - [x] 门禁 13 locale parity（FAIL，正/负向验证通过：注入额外键触发 FAIL、还原后 PASS）
  - [x] 门禁 15 Repeat templateId（WARN，PASS：DesignIndex 三处 timeline/featured 均注册）
  - [x] 红线 18/19/20 写入 AGENTS.md
  - [x] NoteShareCard TaskPool 延期注释（实测 MAX_TOTAL_HEIGHT 已 6000 远低于 8192，无需调余量）
  - [x] build SUCCESS + audit-guard FAIL=0 WARN=1 + DEVELOPMENT.md 当日补记
- 风险与回滚：仅新增门禁与文档，不改运行逻辑；`NoteShareCard` 仅加注释。回滚点 = 本次提交前 HEAD。
- 最新进度：2026-12-21 全部完成。门禁 13/15 落地并正负向验证；红线 18/19/20 写入 AGENTS.md；调研澄清两条原拟改项（11 处裸 HEADING 判合法、FormCard V1 属平台约束）不改动仅记录；分享解析 TaskPool 化按红线 19 首判例记录延期理由。`devecocli build` SUCCESS，audit-guard FAIL=0 WARN=1。

### [2026-12-21] 修复 GitHub Issue #11/#10/#9（Callout 容器与公式、列表内嵌标题、繁英多语言）
- 状态：已完成
- 目标：从第一性原理根治 Issue #11（Callout 折叠标题点击被 `copyOption` 拦截 + Callout 作为容器块支持 `$$ \begin{aligned}...\end{aligned} $$` 渲染）、Issue #10（列表容器与标题层级正交解耦，支持 `- ## 今日计划` 双向无损）、Issue #9（新增 `zh_Hant` 繁體中文与 `en` 英文语言包及应用内一键切换）。
- 范围：`features/domain`（`MdModel`）、`features/markdown`（`BlockParser`/`InlineParser`/`MathRenderer`/`MdBlockView`/`WysiwygCodec`）、`products/default`（`WysiwygStyleHelper`/`WysiwygEditorEngine`/`LanguagePicker`/`SettingsSheet`/`string.json`）、`AppScope/resources/`、`features/markdown/src/main/resources/`。**不做**：修改 `SettingsSheet`/`WysiwygEditorEngine` 棘轮基线；不自动向 GitHub 发评论。
- 分步清单：
  - [x] 立项登记
  - [x] 修复 Issue #11（`d94f8f4`：`MdBlock.children` 容器递归 + `InlineParser` `$$` + `MathRenderer` `aligned`/环境 + 移除标题 `copyOption` + 3 项单测）
  - [x] 修复 Issue #10（`2af2fa6`：`MdListItem.headingLevel` + `BlockParser`/`MdBlockView`/`WysiwygCodec`/`WysiwygStyleHelper`/`WysiwygEditorEngine` 委托 + 单测；`WysiwygEditorEngine` 3748→3732 行）
  - [x] 实现 Issue #9（`0741389`：三模块 `zh_Hant` & `en` 资源包各 504/5/1 条 + `LanguagePicker` 独立组件 + `SettingsSheet` 接入；`SettingsSheet` 880→869 行）
  - [x] 全量构建、四模块单测 229/229、三端模拟器实测截图、`audit-guard` 与文档收尾
- 风险与回滚：各修复为独立单 scope 提交，可按 commit 回滚；回滚点 = `1171813`。
- 最新进度：2026-12-21 全部完成：`devecocli build` SUCCESS（`30 s 319 ms`），四模块单测 **229/229** 通过（common 1 / markdown 104 / vault 37 / default 87），三台模拟器（`5555`/`5557`/`5559`）实测零应用崩溃（`5559` 验证 Callout 标题文字直点展开与 `aligned` 多行公式、`5559` 验证列表内嵌标题阅读/所见编辑/源码无损往返、`5557` 验证 `繁體中文`/`English` 实时切换与重启恢复简体）；测试数据与语言设置均已还原。

### [2026-12-21] v1.6.5 小版本发布（GitHub Release 未签名 hap + AGC 发布签名 .app）
- 状态：已完成
- 目标：将 `v1.6.4` 后累积的编辑器顶栏/滚动复位修复、分享长图全面加固、全仓死代码清理、`VaultQueryService` 拆解与三端极端场景 7 项 Bug 修复以 `v1.6.5`（`versionCode: 1000807`、`buildVersion: "20"`）推送至 GitHub 并同时产出未签名 `.hap` 与 AGC 发布签名 `.app`。
- 范围：`AppScope/app.json5`、`README.md`、`doc/TASKS.md`、`doc/DEVELOPMENT.md`、构建产物（不入库）。**不做**：业务代码改动、修改签名配置、公开附带签名包。
- 方案要点：GitHub Release 仅上传未签名 `onionnote-1.6.5-unsigned.hap`；AGC 商店包走 `assembleApp --buildMode release` + `hap-sign-tool sign-app`（`onionnote_releaseRelease12月14日.p7b`）明文签名并校验。
- 分步清单：
  - [x] 升版本号至 `1.6.5`（`1000807` / `buildVersion: "20"`）并更新 `README.md`
  - [x] 构建并校验 `onionnote-1.6.5-unsigned.hap`（`5729463` 字节，零敏感文件）
  - [x] 构建、签名并校验 `onionnote-1.6.5-release-signed.app`（`1129533` 字节，`verify-app`/`verify-profile` 通过），还原 `BuildProfile.ets`
  - [x] `audit-guard` + 提交 + tag `v1.6.5` + `git push` + GitHub Release 上传未签名 `.hap`
- 风险与回滚：签名材料仅只读引用，已还原 `BuildProfile.ets`；回滚点 = `d07f81f`。
- 最新进度：2026-12-21 全部产物已生成并校验通过（`onionnote-1.6.5-unsigned.hap` `5729463`B、`onionnote-1.6.5-release-signed.app` `1129533`B），准备提交推送并发布 GitHub Release。

### [2026-12-20] 三端模拟器极端场景全量实测与 Bug 修复
- 状态：已完成
- 目标：在三台模拟器（`5557` Mate 90 Pro、`5555` Huawei_2in1_Foldable、`5559` MatePad Pro 13）上执行极端场景全量实测，暴露并修复所有真实/潜在 Bug（崩溃、卡死、静默失败、数据不一致、脏状态残留、深浅色与多形态布局缺陷）。
- 范围：极端 Markdown 语料（空文件、仅 Frontmatter、400 行超长代码块、173KB 长文、578KB 超熔断文件、20 层嵌套/宽表格/Unicode 空白/畸形 Dataview/HTML 块对抗样本）、分享长图边界与取消中断、5557 FTS5 极端查询、Settings/Sync 窄屏滚动、三端 OOB 布局与 `hilog` 扫描。**不做**：BUG-8 启动同步全量索引重构（TaskPool 卸载暂不立项）。
- 方案要点：5 个单 scope 提交修复 BUG-1~7——`3e92f5a`（`MdDocumentView.scrollToTop()` + `EditorPane.onNoteOrEditModeChanged()` 复位阅读滚动）、`6521cfb`（新增 `ShareBlockSplitter` 按估算视觉行数 18 行切片超长代码块/500 字符切分超长段落、独立分块、`share_empty_note` 提示、最大宽对齐白底填充、`try/finally` 释放 `PixelMap`）、`95ee136`（`DesignIndex` `Repeat.templateId` 改返回 `''` 命中默认 `.each()`）、`2bcab9f`（`MdBlockView` 任务项隐藏多余圆点 `•`）、`2901bac`（`SearchDao.escapeLike` 公开并在 `appendPropFilter`/`fillPropSnippets` 双处转义 + `ESCAPE '\\'`）。
- 分步清单：
  - [x] 立项登记并核对三台模拟器安装包/清空 hilog
  - [x] 执行极端场景实测并汇总 `defect_report.md`（确认 BUG-1~7，FTS5 极端查询零报错，三端 0 OOB）
  - [x] 修复全部 7 项确认 Bug（5 个单 scope 提交 + 新增 5 项单测）
  - [x] 清理/重置 `5555` 测试仓库、构建、225/225 单测、三端装机回归与 `audit-guard` 收尾
- 风险与回滚：各修复均为独立单 scope 提交，可按 commit 粒度回滚；回滚点 = `0004595`。
- 最新进度：2026-12-20 全部完成：`devecocli build` SUCCESS（`25 s 171 ms`），四模块单测 **225/225** 通过（common 1 / markdown 100 / vault 37 / default 87），三端模拟器（5555/5557/5559）回归 `hilog` 零 `No template found`/`JSCRASH`/`FATAL`/`TypeError`/`RangeError`，`5555` 已验证切笔记自动回顶（`reg_bug1_top.jpeg`）、无多余圆点、仅 Frontmatter 笔记 toast（`final_bug3_fm_toast.jpeg`）、400 行代码块单块 `1152×2008`（未再触及 `2670px` 窗口裁切，`final_bug2_giant_done.jpeg`）及渲染中途返回键取消生效。

### [2026-12-20] 搜索单源化、视图目录收口与 VaultQueryService 拆解
- 状态：已完成
- 目标：落实认知成本审计后的后续结构收口——补齐分享长图边缘兜底、消除 `DesignIndex` 与 `SearchViewModel` 的搜索状态双写、修正命名/目录遗留并拆解 `VaultViewModel` 查询服务，同时下调 `audit-guard.ps1` 棘轮基线。
- 范围：`NoteShareCard.ets`、`SearchViewModel.ets`、`DesignIndex.ets`、`DialogHost.ets`、`WorkspaceView.ets`、`string.json`、`GraphView.ets`/`NoteInfoPanel.ets`（移至 `view/design/`）、新增 `VaultQueryService.ets`、`VaultViewModel.ets`、`scripts/audit-guard.ps1`。**不做**：视觉改版、变更 `showGraphTab` 默认行为、修改兼容性迁移代码。
- 方案要点：1) `cd2139e` 在 `NoteShareCard.beginShare()` 解析前增加取消提前退出，在 `renderChunkOrSplit()` 增加单块超限半缩放重试兜底；2) `7f2bea0` 将 `SearchResultRow`/`extractSearchHighlightTerms` 与 `@Trace rows` 下沉 `SearchViewModel`，移除 `DesignIndex` 冗余状态与 `rebuildSearchRows()`；3) `db9d9e1` 将 `action_share` 更名为 `action_quick_note`、将 `DialogHost.createWithSync` 默认态修正为 `false`、将 `GraphView.ets` 与 `NoteInfoPanel.ets` 迁入 `view/design/`；4) `f9a7fa2` 从 `VaultViewModel` 抽离 `VaultQueryService.ets`（`runDataViewQuery`/`calendarMonth`/`dateKey`/`localGraph`），`VaultViewModel` 3743 → 3380 行，棘轮基线下调至 `DesignIndex` 4756 / `VaultViewModel` 3380 / `WorkspaceView` 1864 / `SyncEngine` 1531；5) `7d5aefa` 修复三端冒烟发现的 `ShareProgressDialog` 半透明背景透字问题。
- 分步清单：
  - [x] `cd2139e` 补齐分享长图取消提前退出与单块半缩放重试
  - [x] `7f2bea0` 搜索状态与高亮行派生单源化至 `SearchViewModel`
  - [x] `db9d9e1` 视图目录收口、`action_quick_note` 重命名与 `DialogHost` 默认态修正
  - [x] `f9a7fa2` 抽离 `VaultQueryService` 并下调 `audit-guard.ps1` 棘轮基线
  - [x] `7d5aefa` 修复 `ShareProgressDialog` 实色背景并完成构建、220 项单测与三端冒烟
- 风险与回滚：各阶段均按单 scope 独立提交，可按 commit 粒度回滚；回滚点 = `83acdbc`。
- 最新进度：2026-12-20 全部完成：`devecocli build` SUCCESS，四模块 220/220 单测通过，三端模拟器（5557/5555/5559）冒烟通过，5555 复抓 `p2.jpeg`/`p3.jpeg` 确认实色进度弹窗无底字透出。

### [2026-12-19] 全仓历史包袱清理与跨页重复逻辑收敛
- 状态：已完成
- 目标：基于 Git 全史与认知成本审计，安全移除已废弃的模板遗留、零引用公共 API、未清除的死方法/死绑定与三点图标兼容壳，并收敛 3 处重复的 zip 导入/导出与 2 处重复的 `ContextMenu` 锚点定位逻辑。
- 范围：`common/src/main/ets/constants/CommonConstants.ets`（整文件删除）、`features/vault`（`VaultManager`、`PropDao`、`IndexPipeline`）、`features/sync`（`SyncEngine`）、`products/default`（`GraphLayout`、`VaultViewModel`、`NoteActionHelper`、`DesignIndex`、`WorkspaceView`、`EditorPane`、`VaultManagerSheet`）。**不做**：破坏未完成的工作区分享长图改动（`NoteShareCard`/`ShareAsImage`/`ShareNoteAction`/`string.json`）、不删除仍在护航旧版升级用户的兼容性迁移（`DbHelper.migrate`、`FileHistory.encodePathLegacy`、`SyncViewModel.migrateLegacyIfNeeded`、`readLegacyBookmarkPref`、`.mysidian/*` 只读回退、`VaultPath.dailyNoteCandidates`）。
- 方案要点：1) 移除零引用死代码与危险遗留（`CommonConstants`、`VaultManager.deleteNote`/`getVaultsRoot`、`PropDao.ofNote`、`IndexPipeline.reindexVault`、`SyncEngine.getStatus`、`GraphLayoutStats`/`clipLabel`、`VaultViewModel.selectedNoteName`/`listSubFolders`/`onTagSelected`、`DesignIndex.filesCollapsed`/`tint*Of`、`WorkspaceView.onRequestSync`）；2) 去壳并直调 `@ohos/common` `MoreDotsIcon`，移除 `NoteActionHelper.ThreeDotsIcon`；3) 在 `NoteActionHelper` 抽出 `computeContextMenuPosition` 与 `importVaultAction`/`exportVaultAction` 消除 2x/3x 跨文件拷贝。
- 分步清单：
  - [x] 完成 Git 全史演进与全仓引用审计
  - [x] 清理死代码与历史模板遗留（`CommonConstants`、死 API、死 `@Local`/`@Event`/包装器）
  - [x] 合并 `ThreeDotsIcon` → `MoreDotsIcon`、抽出 `computeContextMenuPosition` 与 `importVaultAction`/`exportVaultAction`
  - [x] `devecocli check arkts` + `devecocli build` + 四模块单测 + `audit-guard` + `DEVELOPMENT.md` 补记
- 风险与回滚：不触碰当前工作区未提交的分享长图 WIP；所有待删符号均经全仓（含单测）`git grep` 校验零外部引用；回滚点 = `c7adfc9`。
- 最新进度：2026-12-19 已完成全部清理与收敛验证：`devecocli check arkts` 11 文件 0 错误，`devecocli build` SUCCESS，四模块 220 项单测全绿（common 1 / markdown 100 / vault 36 / default 83），`BuildProfile.ets` 已还原。

### [2026-12-14] 编辑器顶栏状态栏割裂与双层模糊消融根治（EditorPane）
- 状态：已完成
- 目标：消除编辑态/外链预览态顶栏出现突兀白色横条、底边线及圆形玻璃按钮轮廓消融的问题，并统一阅读态滚动遮罩与画布/状态栏色彩连续性。
- 范围：`products/default/src/main/ets/view/design/EditorPane.ets`（`editorHeader()` 背景/模糊/描边规则）。**不做**：顶栏按钮信息架构重排、外部 `HdsNavigation` 页面改动。
- 方案要点：从第一性原理排查：`editorHeader()` 原将 `BlurStyle.COMPONENT_REGULAR` + `design_glass_bg`（浅色 `#3DFFFFFF`）+ 底边框同时绑定在 `editMode || isExternalMode || readingScrolled` 上。① `editMode`/`isExternalMode` 为 `Column` 流式布局，正文不从顶栏下方穿过，强开系统常规浅色模糊无防重影收益，反而因 `NavDestination` 状态栏区保留 `design_bg`（`#F7F4F1`）而在状态栏与正文之间夹出亮白横条；② 顶栏自身开启 `BlurStyle.COMPONENT_REGULAR` 会与子按钮（`<`/侧栏/`🔍`/`☆`/`i`/`⋯`）的同材质模糊相互消融，抹平按钮圆框轮廓。改为仅在 `Stack` 阅读态发生滚动（`!editMode && !isExternalMode && readingScrolled`）时启用与当前画布同源的向下渐变遮罩（窄屏 `design_bg` / 宽屏分栏 `design_surface_solid` → `Color.Transparent`），编辑态/外链态/未滚动阅读态保持纯透明无边框。
- 分步清单：
  - [x] 完成第一性原理与反证推演，确认问题非系统默认框而是双层模糊 + 布局拓扑混用
  - [x] 修改 `EditorPane.ets` `editorHeader()`（保持 ≤1815 行棘轮内，现 1814 行）
  - [x] Mate 90 Pro 浅/深色（阅读顶部、阅读滚动、编辑态）与 2in1 宽屏分栏装机实测截图对比
  - [x] `check arkts` + `build` + 单元测试 + `audit-guard` + `DEVELOPMENT.md` 补记
- 风险与回滚：渐变遮罩依赖 `isWide` 与 `WorkspaceView` 画布背景对应关系（窄屏 `design_bg`、宽屏 `design_surface_solid`）；回滚点 = `d618961`。
- 最新进度：2026-12-14 已完成修复与验证：Mate 90 Pro（浅/深色阅读顶部、滚动、编辑态）与 Huawei_2in1_Foldable（宽屏分栏阅读滚动、编辑态）截图均确认白条与双层模糊消融消除；三模块单元测试全部通过（default 83/83、vault 36/36、markdown 100/100）。

### [2026-12-14] 修复华为云测 UX 应用内布局 Divider 截断（[-3, 136, 1, 2734]）
- 状态：已完成
- 目标：消除 Mate 80（1280×2832）云测 UX 检测报告的 `Divider` 负坐标截断问题（`[-3, 136, 1, 2734]`）。
- 范围：`products/default/src/main/ets/view/design/WorkspaceView.ets`（`narrowLayout()` 中 `SideBarContainer` 的 `.divider` 属性）。**不做**：宽屏分栏与抽屉视觉改版。
- 方案要点：在 Mate 90 Pro（1280×2832）实测定位：`WorkspaceView.narrowLayout()` 的 `SideBarContainer(SideBarContainerType.Overlay)` 未设置 `.divider`，关闭态使用默认 `1vp` 分割线，其 `origBounds=[-3,136][1,2734]` 越过屏幕左缘 `-3px`。按 ArkUI `SideBarContainer.divider` 文档（`null` 在 API 12+ 保持默认 1vp，不可用），改为关闭态显式 `{ strokeWidth: 0 }`、展开态 `{ strokeWidth: 1, color: $r('app.color.design_stroke') }`，消除屏幕外负坐标节点。
- 分步清单：
  - [x] 在 Mate 90 Pro 复现并确认祖先路径 `SideBarContainer > Divider`（`origBounds=[-3,136][1,2734]`）
  - [x] 修改 `WorkspaceView.ets` 补充 `.divider(...)`（1908/1908 行，未超棘轮）
  - [x] 编译装机到 Mate 90 Pro 实测关闭态与展开态 `Divider` 坐标均不越界
  - [x] 运行 `check arkts`、`build`、单测、`audit-guard`、更新 release 签名 `.app` 与 `DEVELOPMENT.md` 补记
- 风险与回滚：已实测 `{ strokeWidth: 0 }` 彻底消除负坐标越界；回滚点 = 当前工作区。
- 最新进度：2026-12-14 全部完成：Mate 90 Pro 关闭态越界 Divider 归零、展开态位于 `[1050,136][1054,2734]`，三模块单测全过（83/36/100），正在等待 release `.app` 重签完成。

### [2026-12-14] 文档目录权限（READ_WRITE_DOCUMENTS_DIRECTORY）合规改造
- 状态：已完成
- 目标：移除未申请的 Download 目录权限及入口，仅保留已获 AGC 审批的 `ohos.permission.READ_WRITE_DOCUMENTS_DIRECTORY`，并按华为官方文档补齐运行时合规校验与说明文案。
- 范围：`products/default/src/main/module.json5`、`products/default/src/main/resources/base/element/string.json`、`PublicVaultCreator.ets`、`DialogHost.ets`、`DesignIndex.ets`。**不做**：其它公共目录（Desktop）扩展、Profile/签名文件改动。
- 方案要点：华为《开放权限（用户授权）》与《声明权限》《应用权限申请》明确要求：① `READ_WRITE_DOWNLOAD_DIRECTORY` / `READ_WRITE_DOCUMENTS_DIRECTORY` 虽在 API 12+ 变为 `normal`，但兼容要求仍按受限权限在 AGC 申请 ACL 与 Profile，未获批权限不可声明；② `reason` 须如实匹配实际使用场景并以句号结尾；③ 运行时先 `checkAccessTokenSync` 检查再 `requestPermissionsFromUser`，若 `dialogShownResults[0] === false`（此前已拒绝未弹窗）在主动触发场景下调用 `requestPermissionOnSetting` 引导授权；④ 启动时若已有 Documents 仓库且权限被收回/过期，先触发授权恢复再列出仓库。
- 分步清单：
  - [x] 查阅华为官方权限/目录文档与现有代码
  - [x] 移除 `READ_WRITE_DOWNLOAD_DIRECTORY` 声明、UI 入口与无用文案，规范 `perm_reason_public_dir`
  - [x] 补齐 `PublicVaultCreator` 运行时合规检查（`checkAccessTokenSync`、`requestPermissionOnSetting` 与启动前已存 Documents 仓库恢复）及调用方同步
  - [x] `devecocli check arkts` + `devecocli build` + 三模块单测 + `audit-guard` 验证
- 风险与回滚：已存在的 Download 公共目录旧仓库记录若存在会归入缺失目录提示（用户仅需 Documents）；回滚点 = HEAD（`ed130a8`）。
- 最新进度：2026-12-14 全部完成：`devecocli check arkts` 0 错误，`devecocli build` SUCCESS，三模块单测全过（default 83 / vault 36 / markdown 100），`BuildProfile.ets` 已还原。

### [2026-12-14] v1.6.4 生成 AGC 商店发布签名 .app
- 状态：已完成
- 目标：为 v1.6.4 产出发布签名 AppGallery `.app`（`onionnote-1.6.4-release-signed.app`），供 AGC 上架。
- 范围：release 构建（混淆）→ unsigned app → hap-sign-tool sign-app 发布签名 → verify-app/verify-profile；**不入库**（`.app` 产物与证书均在仓库外，GitHub 不发布）。
- 方案要点（见 AGENTS.md「AGC 上架发布签名与打包流程」）：不走 build-profile（明文密码不支持），改用 hap-sign-tool 对 unsigned.app 明文签名；证书 `鸿蒙调试与发布证书/`（release.cer / releaseRelease.p7b / release.p12 + release_key_password.txt）。
- 分步清单：
  - [x] release assembleApp 产出 `build/outputs/default/onionnote-default-unsigned.app`（JBR java 入 PATH，1153458 字节）
  - [x] hap-sign-tool sign-app（SHA256withECDSA / releaseKey）→ `onionnote-1.6.4-release-signed.app`（1118175 字节）
  - [x] verify-app success + verify-profile 确认 `type=release` / `app-distribution-type=app_gallery` / bundle 正确；解包核对 versionName 1.6.4 / versionCode 1000804 / buildMode release
  - [x] 还原 BuildProfile.ets（release 构建已翻转，`git checkout --` 恢复）
- 风险与回滚：签名材料为不可再生资产，仅只读引用未移动/覆盖；`.app` 不提交、不入 GitHub Release（仅上传 AGC）。
- 最新进度：2026-12-14 全部完成，发布签名 `.app` 已生成并验证通过，位于 `build/outputs/default/onionnote-1.6.4-release-signed.app`。

### [2026-12-14] v1.6.4 小版本发布（提交 GitHub + Release 未签名 hap）
- 状态：已完成
- 目标：将 12-12 后累积的源码变更（多选/系统字体/分享长图/公共目录仓库/排版单源/WebDAV 修复/嵌套滚动修复）以 v1.6.4 小版本提交 GitHub 并发布未签名 hap。
- 范围：`AppScope/app.json5`（versionCode 1000804 / versionName 1.6.4 / buildVersion 19）、`README.md`（徽章/链接/版本演进）、`doc/DEVELOPMENT.md`、`doc/TASKS.md`；**不做**业务代码改动、不改签名配置。
- 方案要点：沿用既有发布约定——GitHub Release 仅上传未签名 `onionnote-1.6.4-unsigned.hap`（严禁附签名包）；release commit 仅动版本与 README/文档。
- 分步清单：
  - [x] 立项
  - [x] 升版本号 + README + 文档补记
  - [x] audit-guard FAIL=0 + devecocli build SUCCESS + 三模块单测（vault 36 / default 83 / markdown 100，全 0 失败）
  - [x] 生成未签名 hap 重命名 `onionnote-1.6.4-unsigned.hap`（解包核对 versionName 1.6.4 / 1000804）
  - [x] commit（ed130a8）+ push main + tag v1.6.4 + GitHub Release（id 481121102）上传未签名 hap（5690404 字节）
- 风险与回滚：已还原 `BuildProfile.ets`；工作区干净；回滚点 = 9403b62。
- 最新进度：2026-12-14 全部完成，Release https://github.com/lindos-ohdev/onionnote/releases/tag/v1.6.4 资产已上传。

### [2026-12-14] 分享长图管线加固（进度反馈 + 大小熔断 + 像素高度封顶分块 + 超长高图字迹模糊根治）
- 状态：已完成
- 目标：消除分享长图管线 3 处 UI 线程阻塞点与 1 处静默失败边界（红线 16 的首个落地对象）：大笔记分享不冻结 UI、超长内容不静默失败、用户有进度反馈；并根治超长拼接后整体等比缩小导致的字迹模糊（`scale = 8000/total` 全局降采样，1120px 宽文字发虚）。
- 范围：`ShareNoteAction`（readTextSync）、`NoteShareCard`（MarkdownParser.parse 同步、renderChunks 串行无进度、固定 6 块/段未按像素封顶）、可选 `ShareAsImage`。**不做**：分享卡片视觉改版、WebDAV/导出管线。
- 方案要点（对照 DEVELOPMENT.md 解析基线与 faqs-arkui-481 纹理上限 8192px）：
  1. IO/解析移出 UI 线程或加大小熔断：读取前按文件大小预估（基线 ~5ms/KB），超阈值（如 200KB≈1s）先弹确认或直接熔断提示；`readTextSync` 换 taskpool 异步。
  2. 分块按**像素高度**封顶：每块渲染前估算内容高度，单块不超 `MAX_TEXTURE_HEIGHT/scale`（8192px 余量）；当前「固定 6 块/段，单段含超长代码块仍可能超上限 → snapshot 100001 静默失败」。
  3. 进度反馈 + 失败显式提示：renderChunks 循环加进度浮层（N/M 块）与 catch 内 toast/AlertDialog（当前 catch 仅 LOG.error，用户点了没反应）。
  4. 内存峰值：8000px 上限 ≈36MB RGBA 缓冲，拼接前后及时 release（现状已部分做，复查）。
- 分步清单：
  - [x] 1：大小熔断（`MAX_SHARE_CHARS=300000`）+ IO 异步化（`readTextSync`→`fileIo.readText`）
  - [x] 2：像素高度封顶分块（超 `3000px` 递归二分）+ `2x` 渲染密度根治字迹模糊（仅超 `6000px` 降采样并提示，JPEG quality `70→88`）
  - [x] 3：进度弹窗（`openCustomDialog` 系统组件 + 取消中断）+ 失败显式 toast
  - [x] 4：三端模拟器/真机冒烟（进度弹窗、超长笔记分块与降采样、蒙层取消中断）
- 风险与回滚：2x 渲染内存翻倍（2240×6000×4B ≈ 50MB 封顶，旧值 36MB）；进度弹窗用 openCustomDialog 系统组件（红线 5）；回滚点 = HEAD。
- 最新进度：2026-12-20 全部完成：补齐取消提前退出解析与单块超限半缩放重试（`cd2139e`）；三端模拟器实测通过（5557 Mate 90 Pro：`2240x3226 chunks=2 scale=2.000` `157083B`；5555 Huawei_2in1_Foldable：`1152x5080 chunks=3 scale=2.000` `256845B`；5559 MatePad Pro 13：`1280x5652 chunks=3 scale=2.000` `298207B`，均零崩溃）；冒烟期间捕获 `ShareProgressDialog` 使用半透明 `design_surface` 导致底层正文透字，已改用 `design_surface_solid` + `design_stroke` + `design_shadow`（`7d5aefa`），并在 5555 复抓 `p2.jpeg`/`p3.jpeg` 确认实色卡片 `(0/3)`→`(1/3)` 无底字透出。

### [2026-12-14] 第三轮复盘：12-12 后提交/近 5 日返工根因 + 05a49b8 凌晨提交重验状态确认
- 状态：已完成
- 目标：1) 分析 2026-12-12 复盘后的全部提交（dc31c34/6b7882e/d72d617/6a30ad0/b0e453c/002ff74/8ffae68/f102a38/05a49b8），定位最慢/最重者并审查卡顿风险；2) 复盘 12-09~12-14 Bug/返工/回滚共性根因（重点：blur bug 跨 2 个发布存活 4 天、issue #6 嵌套滚动、issue #7 排版漂移、键盘实验回滚）；3) 审计红线 11-14 对 12-13/12-14 的拦截效果（05a49b8 凌晨四合一为首例 post-rule 违规）；4) 沉淀新规则 15-17 + audit-guard 门禁 12 + SKILL 同步；5) 确认 05a49b8（00:46 凌晨提交）白天重验状态。
- 范围：git 历史 + doc/* + scripts/audit-guard.ps1 + .agents/skills/* + 05a49b8 新增性能敏感代码走查（NoteShareCard/ShareAsImage/SelectionUtil/SearchResultHeader/SystemFontPicker）；分析 + 规则落地，不改业务代码。
- 方案要点：新根因三类——①系统组件「组合语义」未预检（bindSheet 自带滚动 vs 内层 Scroll、HDS 单例模糊态 vs 4 容器绑定、sheet 手势吞滚动，均为组件单独合规但组合失效）；②性能基线已测未接入设计（解析 42ms/10KB~3035ms/600KB 基线当天产出，分享图片功能同步调用同解析器且无大小熔断/进度反馈；纹理 8192px 上限 vs 固定 6 块/段分块）；③凌晨提交无自动化拦截（05a49b8 00:46 四合一为红线 14 落地后首例违规）。
- 分步清单：
  - [x] 采集 12-12 后全部提交与 diff（9 提交；最重 dc31c34 +1425 五合一、05a49b8 +778 凌晨四合一；12-13 单日 6 个小步提交零返工为正面样本）
  - [x] DEVELOPMENT.md/TASKS.md 交叉阅读 + 官方文档对照（faqs-arkui-481 纹理上限 8192 与分块拼接方案互证）
  - [x] 性能热点走查（分享图片管线 3 处 UI 线程阻塞点 + 单段超纹理上限静默失败边界；多选/排版/字体选择无卡顿风险）
  - [x] 根因归纳（组合语义/基线接入/凌晨门禁三类新根因；规则 7/8/11/12 在 12-13 生效的正面确认）
  - [x] 沉淀实施：AGENTS.md 红线 15-17 + audit-guard 门禁 12（凌晨提交检测）+ quality-gate SKILL 第 4 节同步
  - [x] 全量验证：audit-guard FAIL=0 / WARN=1（大文件提示；新门禁 12 对当前状态 PASS，重验结论待补）。**口径修正**：audit-guard ReadAllLines（含空行）为权威，DesignIndex 已 4740→4882 顶满硬上限零余量（此前 Measure-Object 读数 4632 漏算空行为误判）
  - [x] 05a49b8 白天三端重验（2026-12-14 白天，用户确认后执行）：重装最新包后三台模拟器冒烟——5557 Mate 90 Pro（verify_ui）：多选「选择→已选 2→取消」/长按菜单「分享为图片」拉起系统分享面板/设置「外观与阅读」切换 HarmonyOS Sans SC 高亮生效；5555 2in1（hdc/uitest 手动，含切到示例仓库取数）：已选 2 项→取消、分享面板（华为分享/保存至图库）出现并截图存证、字体芯片像素采样确认高亮从 HarmonyOS Sans 移至 HarmonyOS Sans SC；5559 MatePad Pro 13（手动）：三项同路径全部通过（像素采样同上）。**结论：05a49b8 白天重验 PASS，红线 17 门禁 12 要求满足**
- 风险与回滚：纯规则/门禁/文档改动，无业务风险；门禁 12 为 WARN 级（非 FAIL），避免误伤合法深夜会话。
- 最新进度：2026-12-14 全部完成：分析+规则 15-17+门禁 12+SKILL 同步+05a49b8 三端白天重验 PASS；分享长图加固另立任务（见下一条目）。

### [2026-12-13] 公共目录仓库增强（已有文件夹 / 目录丢失提示）+ 键盘滚动排查
- 状态：已完成
- 目标：1) 新建仓库支持"使用已有文件夹"直接纳管；2) 目录被外部删除时提示并允许移除记录；3) 新建对话框补充云盘/WebDAV 双写与 `.onionnote` 提示；4) 排查键盘弹起时面板不可滚。
- 范围：`VaultManager`（attach/listMissing）、`PublicVaultCreator`、`DialogHost`、`VaultManagerSheet`、`MissingVaultHelper`、`DesignIndex`。**不做**：笔记列表多选、自定义字体实测（另立）。
- 分步清单：
  - [x] 3：`attachVaultAt` 纳管已有文件夹（校验存在 + 立即建索引）+ 对话框「使用已有文件夹」开关；5555 实测 `attached vault docs2`
  - [x] 4：`listMissingVaults` + `MissingVaultHelper` + 仓库管理面板「目录已不存在」区块（移除仅删记录）；无缺失时无假阳性
  - [x] 7：对话框新增提示「云盘/WebDAV 双写可能冲突；.onionnote 建议加入忽略列表」
  - [x] 2：笔记列表多选（`SearchResultHeader` 提取为独立组件 + `SelectionUtil` 纯函数复用；列表行 `HomeRecentNoteCard`/`HomeTimelineNoteRow` 增加勾选；5557 与 nova 14 实测「选择 → 已选 N 项 → 取消」）
  - [x] 5：系统字体选择（`SystemFontPicker` 组件 + `VaultViewModel.useSystemFont`；`getSystemFontList` 为空时回退常见族名探测；5557 实测选中 Noto Sans CJK SC 并持久化）
  - [x] 6：视作系统约束（键盘弹起时系统 sheet 拖拽手势吞掉滚动，已回滚实验补丁并记录，不再投入）
  - [x] 分享笔记为图片：笔记长按菜单 + 笔记预览页右上角菜单均可分享；分块离屏渲染 + `drawing.Canvas` 纵向拼接成整篇长图（不限块数，超 8000px 自动等比缩小），排版复用阅读态 `MdBlockView`；卡片固定浅色主题（`WithTheme`）避免深色模式浅字白底；5557/nova 14 实测拉起分享面板
- 风险与回滚：DesignIndex 仅剩 20 行余量，后续任何列表改动须先提取组件。回滚点 = 7e6fc62。
- 最新进度：2026-12-14 全部子项完成（含 2 多选与 5 系统字体，6 定位系统手势行为未落码），收尾标记已完成。

### [2026-12-13] 排版单一事实源 + 搜索页多选 + 公共目录仓库（2in1/平板）
- 状态：已完成
- 目标：1) 修复 issue #7「编辑态与阅读态排版不统一」；2) issue #7 新需求「搜索页多选批量操作」；3) 评估并验证「公共目录（Download/Documents）建仓库」。
- 范围：`features/markdown` 排版韵律模块与渲染、`WysiwygStyleHelper`、`SearchOverlay`/`DesignIndex` 搜索多选、权限与公共目录调研。**不做**：分享图片、仓库位置迁移、ACL 申请。
- 方案要点：排版数值收敛到 `TypographyRhythm` 单一事实源（两侧共用）；多选落在 DesignIndex 搜索页（含 checkbox + 批量移入回收站）；公共目录先做权限可行性实测。
- 分步清单：
  - [x] P1：新建 `TypographyRhythm`（标题阶梯/行高钳制/段距系数）+ 渲染与编辑器双侧接入 + 7 项单测（markdown 模块 100/100 通过）+ build 成功
  - [x] P2：公共目录仓库（仅 2in1/平板）：`canIUse(FolderObtain)` 门控 + 运行时申请 `READ_WRITE_DOCUMENTS_DIRECTORY`；5555 实测授权成功，仓库落盘 `/storage/Users/currentUser/Documents/pcvault`；手机不支持该能力，不显示入口
  - [x] P3：搜索页多选（结果计数行「选择」入口 + 行内勾选 + 已选 N 项 + 移入回收站），5557 实测：选中 2 项 → 批量入回收站 → 结果由 2 变 0/1
  - [x] 三设备回归（5557 手机 / 5555 2in1 / 5559 平板）+ audit-guard + 文档补记 + 提交（f102a38）
- 风险与回滚：DesignIndex 4835/4882（棘轮余量 47 行，后续搜索相关改动须先提取）；排版统一会改变阅读态 h4-h6 视觉（恢复层级，属预期改进）。回滚点 = 8ffae68。
- 最新进度：2026-12-13 全部完成并提交（f102a38）。回归：5557 手机验证搜索多选（选中→批量入回收站→结果刷新）与面板滚动；5555 2in1、5559 平板验证公共目录仓库（存储位置入口→权限弹窗→授权→落盘 `Documents/<仓库名>`）；手机端入口按 `FolderObtain` 能力门控隐藏。

### [2026-12-13] 半模态面板内容不可滚动（issue #6 反馈：同步冲突/回收站触达不到）
- 状态：已完成
- 目标：修复窄屏下半模态面板（同步设置、回收站、外观设置等）内容超出视口后**无法滚动到全部内容**的问题；冲突文件、回收站条目在手机上可触达。
- 范围：`products/default/src/main/ets/view/design/{SyncSettingsSheet,TrashSheet,SettingsSheet,TemplateSheet,HistorySheet,VaultManagerSheet}.ets` 的内层滚动容器；`WorkspaceView`/`DesignIndex` 的 bindSheet 选项。**不做**：视觉改版、面板信息架构重排（另立任务）。
- 方案要点：系统 bindSheet 的 SheetPage 自带滚动容器（a11y 树 `SheetWrapper > SheetPage > Scroll > Column`），面板内再套 `Scroll().flexShrink(1)` 形成嵌套滚动 → 内层 `scrollable=false`、内容被裁、外层到不了内层底部（实测：字号调大造溢出后多次上滑，内容卡在"正文字体"不再下移）。本质修法 = 删除内层 Scroll，交给系统 sheet 滚动；先改 SyncSettingsSheet 做 A/B 实证，再全量推广。
- 分步清单：
  - [x] 复现与取证：5557 窄屏 dump `bounds` vs `origBounds`（外层 Scroll 视口 2612 / 内容 3312；内层 Scroll 子节点 orig 3242 但 `scrollable=false`），多次上滑无法到达底部
  - [x] 推翻初始假设：不是 detent 档位问题，而是系统 SheetPage 已自带滚动容器 + 面板内再套 `Scroll` 的嵌套滚动；内容溢出时外层被内层裁剪高度卡住
  - [x] A/B 实证：SyncSettingsSheet / SettingsSheet 去掉内层 Scroll → build → 5557 装机：外观面板可滚到「主题模式」，修复前卡在「正文字体」
  - [x] 推广到 TrashSheet / HistorySheet / TemplateSheet / VaultManagerSheet（同步面板内容恰装下，无滚动需求）
  - [x] 5557 实证：回收站 116 条（bosidian 仓库）可一路滚到「清空回收站」；模板面板/设置面板正常；5559 平板布局与宽度上限正常
  - [x] 文档补记 + audit-guard
- 风险与回滚：面板标题栏与底部操作按钮随内容滚动（原先也在系统滚动区内，行为一致）；键盘弹起时系统 sheet 的 `scrollable` 不随视口重算（关闭键盘后可滚，属系统行为，未在本次范围内处理）。回滚点 = 002ff74。
- 最新进度：2026-12-13 六个面板内层 Scroll 全部移除，手机/平板实证通过；遗留「键盘弹起时不可滚」为系统 sheet 行为，另行评估。

### [2026-12-13] WebDAV 真实服务端冒烟 + 外部只读探测脚本（上任务可选后续）
- 状态：已完成
- 目标：1) 新建只读探测脚本（OPTIONS/PROPFIND Depth 0/1/∞，零写操作，可安全打生产服务器），验证 4 项 HTTP 修复背后的服务端行为假设；2) 本机 `wsgidav` 起真实 WebDAV 服务端，模拟器装机端到端冒烟（配置同步 → 推送/清单/列表/软删全链路）。
- 范围：新建 `scripts/webdav-probe.ps1`；本机临时起 wsgidav（pip 安装，端口 8765，basic auth test/test，root 为临时目录）；模拟器 5555 装机冒烟。**不做**：应用代码改动、生产服务器写入、凭据入库。
- 方案要点：探测脚本只发 OPTIONS + PROPFIND（只读），输出 DAV/Allow 头与三种 Depth 状态码 + 判定（infinity 支持 → 走 propfindRecursive 快路径；否则 BFS 回退）；冒烟用 UI 自动化在设置面板配置 `http://<宿主机LAN-IP>:8765/` 后触发同步，服务端目录内容与 app 同步状态行双向核对。
- 分步清单：
  - [x] pip install wsgidav 并起服务（0.0.0.0:8765，basic auth test/test，WsgiDAV/4.4.1 + cheroot）
  - [x] 编写 scripts/webdav-probe.ps1（只读探测，OPTIONS+PROPFIND 三深度）+ 对本机 wsgidav 实测（全 207 → 快路径判定）；另起 8766 拒 infinity 代理（模拟 Apache DavDepthInfinity off）实测 403 → BFS 回退判定，两条判定路径均验证
  - [x] 模拟器 5555 装机 → UI 配置同步 → 触发同步 → 双向核对（首同步「上传 14 · 下载 0」，服务端落盘 14 篇 + bookmarks.json + manifest.json；服务端日志证实 infinity 404 → BFS 回退 → MKCOL 自愈 → PUT 409→重试韧性路径）
  - [x] 删除→软删冒烟：长按笔记→移入回收站→再同步「上传 0 · 下载 13 · 移入远端回收站 1」，服务端 MOVE 绝对 URL Destination → 201，`.trash/20261213153921_*.md` 落盘、原文件移除
  - [x] 8766（拒 infinity）下 App 内 BFS 回退路径冒烟：同步成功（「上传 0 · 下载 0」），代理日志轨迹 = infinity PROPFIND 403 → Depth:1 逐层 BFS（根→Templates/日记/示例→日记/2026-12），hilog `propfind depth-infinity failed (403), fallback to depth-1 bfs`
  - [x] 附带收获：401 错误文案带 `[webdav GET list]` action 标签（修复④实证）；hilog 见 2300052 瞬时错误 3 次指数退避重试（241/1369/3572ms）；冒烟后已将 URL 恢复 8765 并复验同步成功
  - [x] 收尾：文档补记 + 询问是否提交脚本
- 风险与回滚：Windows 防火墙可能拦 8765 入站（模拟器→宿主机方向），必要时加临时防火墙规则；wsgidav 安装仅入 Python 用户环境，不动项目依赖；8766 拒 infinity 代理为临时测试 harness（tmp 目录，不入库）。回滚点为当前 HEAD（d6c3b47）。
- 最新进度：2026-12-13 全部完成：探测脚本双判定实测通过；5555 装机端到端冒烟三幕（首同步/软删 MOVE/拒 infinity BFS 回退）全绿，8766 代理已关停、App 已恢复 8765。等待用户确认提交脚本。

### [2026-12-13] WebDAV 协议层抽离 + 单测补齐 + 4 项确定性 HTTP 修复
- 状态：已完成
- 目标：WebDavProvider.ets（1516/1516 棘轮满载、零单测）拆出纯协议层 WebDavProtocol.ets 并纳入单测；再落 4 项确定性修复（usingCache:false、Content-Type 按需、Depth:infinity 非 401 失败回退 BFS、describeCode 带 action + MOVE 400 降级路径 Destination）。
- 范围：`features/sync/src/main/ets/provider/WebDavProvider.ets`、新建 `features/sync/src/main/ets/provider/WebDavProtocol.ets`、`features/sync/Index.ets`、sync 单测、`scripts/audit-guard.ps1` 基线下调。**不做**：stat() HEAD 语义改动、getetag→ETag 改名、MOVE 403 语义改动、能力缓存、用户侧兼容开关。
- 方案要点：先拆后改（Step 1 纯抽离零运行时风险 → Step 2 四项修复 → Step 3 单测/build/audit-guard/真实服务端冒烟验证）。
- 分步清单：
  - [x] Step 1：抽离纯协议逻辑到 WebDavProtocol.ets（393 行）+ Index.ets 导出 + WebDavProtocol.test.ets 29 用例（products/default 单测 83/83）+ 基线下调 1516→1140（提交 6a30ad0）
  - [x] Step 2：4 处 HTTP 修复（usingCache:false；buildHeaders 不再默认 Content-Type、8 个 PUT 调用点显式 TEXT/BINARY_PUT_HEADERS；propfindRecursive 仅 401 上抛、其余非 2xx 回退 BFS；describeCode 全码文案带 [action] 标签 + 调用点 action 带 HTTP 方法 + MOVE 400 也降级路径 Destination）
  - [x] Step 3：单测 83/83（describeCode [action] 断言加强）+ arkts_check 零错 + devecocli build SUCCESS + audit-guard FAIL=0（WebDavProvider 基线 1140→1155，+15 行为修复注释与 usingCache 显式字段，决策记录于 DEVELOPMENT.md）
- 风险与回滚：抽离须保持函数签名与可见性语义一致（private static → 导出函数，调用点同步改）；回滚点为当前 HEAD。
- 最新进度：2026-12-13 全部完成并分两步提交（Step 1 = 6a30ad0，Step 2 = b0e453c）；可选后续（真实服务端冒烟与外部只读探测脚本）未实施，如需要另立任务。

### [2026-12-13] 修复收藏页排序行常驻模糊（HDS 顶栏滚动模糊状态跨分段不重置）
- 状态：已完成
- 目标：收藏分段（笔记/收藏 Swiper 第 2 页）在笔记列表滚动后进入时，"排序 默认 最近修改 文件名"一行被顶栏 `MaskBlur` 常驻模糊；要求任何进入路径下该行都随列表偏移正确清晰/模糊。
- 范围：`products/default/src/main/ets/pages/DesignIndex.ets` 的 `filesPage`（HdsNavigation titleBar scrollEffect + Swiper 分段切换）。不做 HDS 顶栏样式重设计。
- 方案要点：根因 = `bindToScrollable([filesScroller, bookmarksScroller, notesGridScroller, bookmarksGridScroller])` 绑定 4 个滚动容器，而 HDS 顶栏 `IMMERSIVE_GRADIENT_BLUR` 是**单例状态**，按"最后滚动事件"驱动；`selectFilesSegment` 只把**目标分段** `scrollEdge(Top)`，隐藏的笔记列表仍停在中途偏移 → 模糊态保持激活。`MaskBlur` 节点范围 `[0,168][1272,658]` 下探到排序行（y567-647）→ 该行被模糊。**采用方案 ①**：只绑定当前活动分段滚动容器（`filesSegment` 三元切换），点击/滑动切段均重算。
- 分步清单：
  - [x] 真机复现 + 量化（排序行区域梯度能量：清晰 12.25 / 模糊 1.73；收藏列表仅 4 条不可滚动，模糊无法自行解除）
  - [x] 定位根因（4 容器绑定 + 单例模糊态 + selectFilesSegment 只回顶目标分段；MaskBlur 几何实测）
  - [x] 实施方案 ① → `devecocli build` SUCCESS → 三模拟器复验（5557 旧包 2.16 → 新包 15.16，点击+滑动两路径；5555 16.25；5559 15.71；滚动中模糊仍生效 2.11）
  - [x] audit-guard FAIL=0（DesignIndex 4740/4882，净 -2 行）+ markdown 单测 94/94 + build SUCCESS
  - [x] 真机（MRT-AL10）复验：卸载 AGC 版后 debug 包仍被拒（9568286），根因 = **隐私空间残留同包名发布签名记录**，删除后装机成功；复验排序行 13.43（参考 13.55），滑动切段同值，滚动中模糊仍生效 1.54
- 风险与回滚：若某场景切段后顶栏模糊不出现，回退为"切段时同步归零离开分段 scroller"方案（会丢弃离开分段滚动位置）。回滚点：本次提交前 HEAD。
- 最新进度：2026-12-13 三模拟器 + 真机 MRT-AL10 全部验证通过（真机点击/滑动两路径），代码与文档就绪，等待用户确认提交。

### [2026-12-12] 复盘后续三项：HDS 滚动模糊帧率实测 + 解析性能基线与卸载评估 + 手写视口跟踪清查
- 状态：已完成
- 目标：1) `IMMERSIVE_GRADIENT_BLUR` 三页滚动在低端口径设备实测帧率，判定是否需降级策略；2) MarkdownParser 大文档解析耗时基线测量 + TaskPool 卸载可行性评估（含模型序列化约束），按「不为假问题引入机制」原则决定是否实施；3) bindSheet 化后残余手写视口跟踪（onAreaChange/viewportHeightVp/scrollMaxHeightVp）全量清查，可证死代码就地清理。
- 范围：1) 只测不改正（若掉帧另立降级任务）；2) 基线测试入 `LocalUnit.test.ets`，卸载实施仅当基线证明必要；3) `products/default/src/main/ets/view/design/*` 静态清查 + 可证死代码删除。
- 方案要点：帧率采样用 SP_daemon/hidumper（模拟器可用性待验证，模拟器帧率仅为指示性、非低端真机口径，结论需注明局限）；解析基线用 Date.now() 粗测 100KB/500KB 量级合成文档，单测断言宽松上界防 CI 抖动；视口跟踪清查以「bindSheet 系统避让已覆盖键盘场景」为判据，仅删可证死代码。
- 分步清单：
  - [x] 帧率实测：模拟器采集失效（SP_daemon fps 恒 0/NA、RenderService hitchs 冷启动为 0、hisysevent 挂起）→ 真机 MRT-AL10 补测：稳态 119.5fps（120Hz）、1832 帧中 >16.67ms 仅 4 帧（0.2%）→ 无需降级
  - [x] 解析基线：10KB 42ms / 200KB 965ms / 600KB 3035ms（线性 ~5ms/KB）→ TaskPool 卸载暂缓
  - [x] 视口跟踪清查：DialogHost `scrollMaxHeightVp` 已删，其余用途合法
  - [x] 全量验证（audit-guard FAIL=0 + 单测 94/94 + build SUCCESS）+ 文档补记
- 风险与回滚：任务 2 若实施 TaskPool 卸载涉及异步化 openNote 热路径，需代际令牌防竞态（红线 1）；回滚点为当前 HEAD。
- 最新进度：2026-12-13 三项全部收尾（含真机帧率补测，详见 DEVELOPMENT.md 2026-12-13 小节），等待用户确认提交。

### [2026-12-12] 近5日慢 PR/返工复盘 + 规则有效性审计 + 全史架构包袱识别（第二轮）
- 状态：已完成
- 目标：1) 定位 12-08~12-12 最慢/最重提交并分析慢因；2) 复盘该窗口 bug/返工/回滚/重复修改的共性根因；3) **审计 12-10/12-11 已沉淀红线与 audit-guard 门禁对新 Bug（BlockParser OOM 等）的实际拦截效果**；4) 全史架构演变走查，识别可安全移除的历史包袱；5) 对照华为官方文档最佳实践；6) 产出新规则/自动化/Skill 建议。
- 范围：git 全史 + doc/* + scripts/audit-guard.ps1 + .agents/skills/*；分析 + 沉淀实施，不动业务代码（仅测试与门禁/文档）。
- 方案要点：与 12-11 复盘形成对照——核心增量是检验旧规则在 12-11/12-12 的 OOM 崩溃、v1.6.3 五合一提交上是否生效，找「规则管不住的 Bug 类别」并按类补齐（事实单源/对抗性语料/棘轮全量/提交卫生/真机门禁）。
- 分步清单：
  - [x] 采集 12-08~12-12 提交数据与时间线（18 提交，含 5 个 >1400 行大提交）
  - [x] DEVELOPMENT.md / audit-guard.ps1 / quality-gate SKILL 交叉阅读
  - [x] 最慢提交定位与慢因分析（e3f6863 晨 07:04 过夜会话、2b4f03e 凌晨 00:54、dc31c34 五合一 26 文件）
  - [x] 返工链梳理与共性根因（OOM/NBSP、NoteInfoPanel V2 身份+异步竞态、SettingsSheet 九头蛇增长、键盘避让 12-07 手写→12-11 系统组件化即过时）
  - [x] 全史热点文件/架构演变走查（144 提交；VaultViewModel 42 次/DesignIndex 40 次最高频）
  - [x] 华为官方文档对照（帧率分析 bpta-zhenlv、长列表丢帧、@Reusable、TaskPool、RichEditor FAQ）
  - [x] 二阶/三阶影响推演 + 跨领域方案（DORA 小批量、fuzz 语料、棘轮九头螺）
  - [x] 沉淀实施：① `LocalUnit.test.ets` 新增 `parsesSeededAdversarialCorpusWithoutHangOrThrow`（固定种子 120 篇 Unicode 对抗语料 + 双跑确定性断言）；② audit-guard 门禁 8 棘轮全量化（8 文件 per-file 基线，SettingsSheet 冻结 880）；③ AGENTS.md 新增 2026-12-12 复盘补充红线 11-14；④ quality-gate SKILL 第 4 节同步 5 项
  - [x] 验证：audit-guard FAIL=0（8 棘轮全 PASS）、markdown 单测 93/93、`devecocli build` SUCCESS
- 风险与回滚：棘轮冻结当前值为硬门禁，后续在基线文件内净增行将 FAIL——属预期强制力，提取重构下调基线永远允许。回滚点：本次改动前 HEAD（204fa99）。
- 最新进度：2026-12-12 全部完成，报告已当轮会话输出，等待用户确认是否提交。

### [2026-12-11] 阅读态远程图片渲染（Obsidian 徽章等）+ 复制全文入口
- 状态：已完成
- 目标：1) 笔记中的远程图片（`![alt](https://...)`，如 shields.io 徽章）在阅读态/编辑态直接显示，带「加载远程图片」设置开关（默认开）；2) 阅读态补「复制全文」菜单项，缓解原生分块渲染下无法跨段选择复制的结构限制。
- 范围：`features/markdown`（BlockParser.ets、MdBlockView.ets）、`products/default`（VaultViewModel.ets、SettingsSheet.ets、NoteActionHelper.ets、EditorPane.ets、string.json）+ markdown 单测。**不做**：跨段选择渲染架构重写（Notion 式自绘选择层否决）、wiki `![[http://...]]` 无扩展名嵌入的编辑态特判、远程图片本地缓存。
- 方案要点：
  - 根因一：`VaultViewModel.resolveAsset` 的 http(s) 直通分支写在 `selectedPath` 为空的死分支里，打开笔记后远程 URL 全部走仓内 AttachmentResolver 失败返回空串。修复：http(s) 直通提升到函数入口，受新 `@Trace loadRemoteImages`（默认 true）门控。
  - 根因二：`BlockParser.parseMediaBlock` 按尾部扩展名判图片，shields.io 带 query 串的 URL 判为 EMBED 渲染成空块。修复：http(s) 目标在 media 块解析中直接判 IMAGE（Obsidian 同语义：`![](url)` 语法本身即声明媒体意图）；`isImageTarget` 先剥 query/fragment 再查扩展名（惠及 `x.png?v=2`）。
  - 阅读态块级远程图尺寸：宽不强制 100%，改自然尺寸 + `constraintSize maxWidth 100%`（对齐 Obsidian：徽章按原始小尺寸、大图封顶容器宽）；本地图片行为不变。
  - 编辑态（WysiwygCodec pushMdImageBlock 本就无扩展名门）随 resolveAsset 修复自动生效；`resolveImageSpanOptions` 对 http 探测失败走兜底尺寸（已知限制：编辑态徽章偏大，记录不阻塞）。
  - 复制全文：`NoteActionHelper.copyNoteAction`（pasteboard 纯文本 + Toast），挂入 EditorPane 右上操作菜单首项；内容取 `editMode ? draftBuffer : noteContent`。
  - 跨段复制结论（用户已确认场景为阅读态）：ArkUI Text 选区不跨组件，非回归而是结构限制；编辑态单 RichEditor 跨段复制天然可用，不为阅读态跨段选择重写渲染层。
- 分步清单：
  - [x] BlockParser：parseMediaBlock http→IMAGE + isImageTarget strip query + 单测
  - [x] VaultViewModel：loadRemoteImages 状态/持久化/resolveAsset 直通提升
  - [x] MdBlockView：远程块图自然尺寸渲染（constraintSize 封顶，width() 不收 undefined 改双分支 builder）
  - [x] SettingsSheet 开关 + string.json 文案
  - [x] NoteActionHelper.copyNoteAction + EditorPane 菜单项
  - [x] arkts_check（一次性）→ markdown 单测（90/90 过，新增 4 例）→ devecocli build（doc_on_doc 非法符号名经 build 证实，换 doc_filled_on_doc）→ 三模拟器装机验证（5555 徽章渲染/开关 OFF 熄灭且重启持久化/恢复 ON/复制全文 toast 全过；5557、5559 徽章渲染过，5559 首帧空白为网络延迟）
  - [x] DEVELOPMENT.md 补记 + 询问是否提交
- 风险与回滚：远程加载存在追踪像素类隐私泄漏与流量消耗（与 Obsidian 默认行为一致，已用开关缓解）；断网/404 时块级图显示空白占位文案。回滚点：本次提交前 HEAD（705755d）。
- 最新进度：2026-12-11 全部完成：build 通过 + 90/90 单测 + 三模拟器验证通过，待用户确认提交。
- 状态：已完成
- 目标：执行 2026-12-11 架构复盘报告的 P0 清理项，消除零引用死代码与最易混淆的命名重复。
- 范围：`products/default` 的 VaultViewModel、WorkspaceView、NoteInfoSheet/NoteInfoPanel 及其引用点；**不做** God-file/上帝 VM 拆分、不删 .mysidian 兼容、不动迁移链。
- 方案要点：
  - P0-1 删 VaultViewModel 死方法 `canGoBackNote`:633、`goBackNote`:638、`selectedNoteName`:2142、`onTagSelected`:2753（全仓 0 引用，grep 实测）
  - P0-2 `WorkspaceView.noteTitleOf`:1360 废弃，统一走 `EditorTextUtils.noteTitleFromPath`
  - P0-3 `NoteInfoSheet`（81 行纯事件转发包装）并入 `NoteInfoPanel` 消费点，删除包装文件
- 分步清单：
  - [x] P0-1 删 4 个死方法（连带清理死机制：@Trace canGoBack、noteHistory 字段及 6 处维护写入、openNoteInternal recordHistory 参数）
  - [x] P0-2 统一 noteTitle 纯函数（WorkspaceView.noteTitleOf / DesignIndex 私有包装删除，全部走 EditorTextUtils.noteTitleFromPath，NoteActionHelper 再导出不变）
  - [x] P0-3 合并 NoteInfoSheet（VM 绑定并入 WorkspaceView.infoPanelContent + confirmRemoveProperty，文件已删，全仓 0 残留引用；showGraphTab 缺省 false 现状行为保留）
  - [x] arkts_check（一次性覆盖全部改动 .ets）+ devecocli build（均通过，2026-12-11）
  - [x] DEVELOPMENT.md 补记 + 询问是否提交（用户确认，提交 9e3b432）
- 风险与回滚：纯删除/合并，无行为变更；回滚点为本次提交前 HEAD（6c52060）。NoteInfoSheet 若合并后发现运行期引用（动态 import/字符串路由）立即恢复——已预检 main_pages.json 仅注册 DesignIndex，无路由引用。
- 最新进度：2026-12-11 全部完成并提交（9e3b432，净 -80 行）。

## 已完成

### [2026-12-12] v1.6.3 P0+P1 批处理：WYSIWYG 分隔符防折行/空行韵律 + 日记目录自定义 + WebDAV 完成提示 + 排版行高段距与本地字体
- 状态：已完成
- 目标：一揽子解决 GitHub Issue #4/#5/#6 的 P0 缺陷与 P1 高价值需求：1) 所见即所得分隔符窄屏不折行；2) 所见即所得段落空行间距（`\n` vs `\n\n`）视觉与编辑闭环；3) WebDAV 同步完成提示（开关+智能防刷屏）；4) 新建日记目录/按月分卷与新建笔记独立自定义且日历/闪念全链路同步兼容；5) 排版精细化（行高/段距/字距）及本地 `.ttf/.otf` 自定义字体导入注册。
- 范围：`features/markdown`（`WysiwygTriggers`、`WysiwygCodec`、`MdBlockSpacing`、`MdDocumentView`、`MdBlockView`、`MdInlineText`、`Index`）、`features/vault`（`VaultPath`）、`products/default`（`WysiwygStyleHelper`、`WysiwygEditor`、`WysiwygEditorEngine`、`EditorPane`、`VaultViewModel`、`SyncViewModel`、`TypographyFontHelper`、`SettingsSheet`、`SyncSettingsSheet`、`WorkspaceView`、`DesignIndex`、`string.json`）+ 对应单测。**不做**：解析 Obsidian `theme.css`、花式扩展复选框、工具栏自动重排、Things 主题色板（留 P2）。
- 方案要点：
  - HR 分隔符：不缩死固定字符数也不破坏 span 长度不变量，保持 20 个 `─` + 强制 `'HarmonyOS Sans'` + `WysiwygTriggers.computeHrMetrics` 按 `contentWidthVp` 自适应收缩字号与负 `letterSpacing`（`-1/-2`），`setContentWidthVp` / 排版变更时实时重算。
  - WYSIWYG 空行：`WysiwygStyleHelper.buildParagraphStyle` 区分正文 `tightBreakAfter`（紧凑 vs 空行段距 * `paragraphSpacingScale`），列表/引用内部同组连续保持紧凑；`paragraphEqual` 纳入 `tightBreakAfter` 比较，配合 `MdBlockSpacing.topGap` 阅读态倍乘联动。
  - WebDAV 提示：独立于重索引回调增加 `SyncViewModel.onSyncSuccessNotice`，仅在 `syncSuccessToast` 开启且「手动同步或有真实变更（上传/下载/移除/收藏合并）」时弹窗，后台无变更轮询静默。
  - 日记路径：`VaultPath.dailyNotePath`/`dailyNoteCandidates` 接入 `dailyNoteFolder` + `dailyNoteMonthlySubdir`，贯穿今日日记、指定日期、`calendarMonth`（`findExistingDailyPathFromTree`）与 `appendQuickNote`，并保留历史 `日记/` 与根目录回退兼容。
  - 排版与字体：行高倍数 / 段距倍数 / 字距全仓穿透阅读与所见编辑器；自定义字体经 `DocumentViewPicker` 拷贝入应用沙箱 `custom_fonts/font_<ts>.<ext>` 后由 `UIContext.getFont().registerFont`（唯一别名防缓存冲突），同时保留 `CODE`/`MATH`/`HR` 专用字体不被误覆盖。
- 分步清单：
  - [x] 检索华为官方文档（`RichEditor` / `Font` / `ArkGraphics2D` / `DocumentViewPicker`）并完成第一性原理与反例推演
  - [x] 修复 WYSIWYG 分隔符防折行与空行段落间距（`WysiwygTriggers`、`WysiwygCodec`、`WysiwygStyleHelper`、`WysiwygEditorEngine`、`MdBlockSpacing`）
  - [x] 扩展 `VaultPath` 与 `VaultViewModel` 自定义日记位置、`SyncViewModel` 同步提示、`TypographyFontHelper` 字体与排版参数
  - [x] 更新 `SettingsSheet`、`SyncSettingsSheet`、`MdDocumentView`、`MdBlockView`、`MdInlineText`、`WysiwygEditor`、`EditorPane`、`WorkspaceView`、`DesignIndex`、`string.json`
  - [x] 补充单元测试并通过 `devecocli check arkts`、`markdown`(92/92) / `vault`(36/36) / `default`(54/54) 单测与 `devecocli build`
  - [x] 在 `5557` (Mate 90 Pro 366vp 窄屏)、`5555` (Huawei_2in1_Foldable)、`5559` (MatePad Pro 13) 完成装机与 UI/渲染实测，更新文档并通过 `audit-guard.ps1`
- 风险与回滚：`DesignIndex.ets` 维持 4742 行（硬上限 4882 行）。回滚点为本批改动前工作区基线。
- 最新进度：2026-12-12 全部 5 项实施、构建、182 项全量单测与三端模拟器 UI/所见渲染实测完成，准备等待用户确认提交。

### [2026-12-11] 修复 Nova 14 真机 BlockParser 死循环 OOM 崩溃与 NoteInfoPanel 属性编辑缺陷
- 状态：已完成
- 目标：定位并根治 Nova 14 Ultra 真机启动 OOM 崩溃；从第一性原理重新审视并修复 `NoteInfoPanel` 列表/标量属性编辑不刷新与数据覆盖问题。
- 范围：`features/markdown`（`BlockParser.ets` + `LocalUnit.test.ets`）、`products/default`（`NoteInfoPanel.ets` + `WorkspaceView.ets` + `VaultViewModel.ets`）。
- 方案要点：
  - 真机崩溃：`BlockParser.isListItem`（`\s+`）与 `BlockParser.parseList`（`[ \t]`）对 `\u00A0` / `\u3000` 等 Unicode 空白符判定不一致且主循环无步进不变量保护 → 死循环分配至 JS 堆 ~400MB OOM。已统一 `BlockParser.matchListMarker` 并加固 `parse()` / `parseList()` 严格步进不变量。
  - 属性编辑：外层 `ForEach` 改值键会导致重建失焦、`BOOLEAN` Switch 重绑风险且无法解决全局共用 `@Local listInput`、内层 `pv_${key}_${itemIndex}` 删首项错位及异步读写并发丢数据。已拆出 `@ObservedV2 PropertyRowModel` + `@ComponentV2 NotePropertyRow`（稳定行实例、`@Trace` 就地刷新、行内独立输入、内层键值含项、切笔记 `generation` 重置、`Toggle` 幂等保护）并在 `VaultViewModel` 串行化属性读写队列 + 代际/笔记上下文校验。
- 分步清单：
  - [x] 连接 Nova 14 真机抓取 `jscrash` Faultlogger 定位 `BlockParser.parseList` OOM 根因
  - [x] 检查 `WysiwygCodec` 与 `VaultViewModel.saveProperties` 并完成一/二/三阶推演与反例自检
  - [x] 修复 `BlockParser.ets` 并新增 Unicode 空白符列表回归单测
  - [x] 重构 `NoteInfoPanel.ets`、`WorkspaceView.ets` 与 `VaultViewModel.ets` 属性更新串行队列
  - [x] 通过 `devecocli check arkts`、`markdown`/`vault`/`default` 单测及 `devecocli build`
  - [x] 在 `5555`/`5557`/`5559` 三台模拟器及 Nova 14 Ultra 真机完成安装启动、连续添加/删除/切换笔记属性全流程实测（零崩溃、即时刷新）
  - [x] 更新 `TASKS.md`/`DEVELOPMENT.md` 并通过 `audit-guard.ps1`
- 风险与回滚：已合入代码均经构建与单测验证；真机历史安装需匹配签名或先备份后重装。回滚点为 `9e3b432`。
- 最新进度：2026-12-11 全部完成，待用户确认后决定是否提交。

### [2026-12-11] 全仓架构复盘、认知成本评估与近 5 日 PR 性能审查
- 状态：已完成
- 目标：梳理 Git 历史与架构演变，区分有意设计/历史遗留/可删包袱，评估新人接手认知成本，复盘近 5 日最重提交的性能风险，并沉淀「任务文档先行」规则。
- 范围：全仓（git 历史 + AGENTS/DEVELOPMENT/README + products/features/common 源码走查），不改业务代码。
- 方案要点：历史以 git log 136 次提交 + DEVELOPMENT.md 里程碑对齐；性能以近 5 日 17 个提交的规模/时间分布 + 热路径代码走查为依据。
- 分步清单：
  - [x] Git 历史与里程碑梳理（M0→M6 → v0.4 单页重构 → v1.0 → v1.4 WYSIWYG → v1.6 HDS 化）
  - [x] 近 5 日提交规模/间隔分析（最重：0887c94 2768 行、e3f6863 1492 行、2b4f03e/de70ffa/28931d7 ~1600 行级）
  - [x] 热路径走查（列表 Repeat.virtualScroll 键、同步防抖/冷却、定时器清单、@Computed 副作用点）
  - [x] 认知成本与历史包袱地图（products/default 与 features 两路并行走查）
  - [x] AGENTS.md 新增「任务文档先行制度」+ 本看板 + quality-gate 技能清单项
- 风险与回滚：纯文档与规则变更，无回滚风险。
- 最新进度：2026-12-11 全部完成。报告已当轮会话输出；摘要补记 DEVELOPMENT.md 2026-12-11 小节末条。
