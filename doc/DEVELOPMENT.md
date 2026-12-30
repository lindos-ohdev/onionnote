# 开发状态与设计决策

> 最后更新：2026-12-23。本文档记录各里程碑的功能实现、关键设计决策、验证状态与已知问题，供后续开发（含 AI 协作）快速接续。

## 里程碑历史（git 提交）

| 里程碑 | 内容 |
|---|---|
| M0 | 模块化重构：domain/common/markdown/vault/sync HAR 结构 |
| M1 | Vault 存储层：RDB schema、沙箱文件 IO、zip 导入导出、文件树 UI |
| M2 | ArkTS Markdown 引擎：block/inline/frontmatter 解析器、原生渲染器、12 个单测 |
| M3 | 源码编辑器（TextArea）、增量索引管线（block/link/tag/prop）、大纲/反链/标签/属性面板 |
| M5-M6 | WebDAV 同步引擎（manifest 协议 + 冲突副本）、FTS 搜索、快速切换器、命令面板、设置、ArkWeb HTML 兜底、懒加载文件树 |
| v0.2.0 | 引导页重构（新建/导入/WebDAV 三入口）、新建仓库同时配置 WebDAV、首个仓库预填示例笔记、Dataview TABLE/LIST 查询、编辑格式工具栏 |
| v0.3.x | Material 3 首页 DesignIndex（四页签横滑 + 悬浮胶囊底栏 + FAB 气泡菜单 + Canvas 图谱） |
| v0.4.0 | **单页架构全量重构（7 阶段）**：DesignIndex 唯一 @Entry，旧 4160 行工作台 Index.ets 全部功能迁移为页内全屏子视图 + `view/design/` 组件群（21 文件），深浅双模式 design_ 色板 |
| v0.5.0 | **安全、性能与生产力增强**：Asset Store 密码硬件级加密、DB v4 同步哈希缓存、冲突处理中心、FTS5 自愈 + BM25 排序、未链接提及 RDB 化、页内查找替换、文件树节点操作菜单、图片全屏缩放预览、应用内主题切换 |
| v0.6.0 | **查询引擎 RDB 化、代码高亮、书签、本地快照备份与多端生态**：Dataview/日历 RDB 批量加速、列表项文本与标签入库、原生代码块语法着色、置顶书签、本地定时/一键快照备份恢复、2in1 键盘快捷键与桌面长按快捷方式 |
| v1.0.0 | **全端质感打磨、同步安全无感化、系统打开方式与 1.0 正式发布**：首页默认素雅 5 色莫兰迪纸感列表与原地目录穿透面包屑、透明毛玻璃三页签底栏、按年月分卷日记（`日记/YYYY-MM/YYYY-MM-DD.md`）、自适应大纲浮层与多行编辑工具栏、WebDAV 干跑安全闸门/断点落盘/`.trash/` 软删与新建仓库自签名开关、系统 `.md`「打开方式」只读预览与一键导入、Ceramic Washi 分层应用图标、`md_*` 资源解耦与全模块单测通过 |

- **桌面服务卡片极端审计与模拟器实测加固（2026-12-26）**：
  - **代码审计 5 处修复**：① [BlockDao.ets](features/vault/src/main/ets/db/BlockDao.ets) `findUncompletedTasks` 支持 SQL `pathFilter`（杜绝 `今日待办` 被其他笔记/模板超过 60 条任务挤空）并用 `try/finally` 关闭 `ResultSet`；② [FormExtensionAbility.ets](products/default/src/main/ets/form/FormExtensionAbility.ets) 增加 `safeFormId` 防止 `String(undefined)` 写入脏 ID `"undefined"`；③ [FormRefreshService.ets](products/default/src/main/ets/form/FormRefreshService.ets) 为 `onionnote_form_prefs` 读改写加串行队列 `runSerialized` 防止并发 `removePreferencesFromCache` 覆盖，并在 `parseIdList` 自愈剔除 `"undefined"`/`"null"`；④ [FormCard.ets](products/default/src/main/ets/form/cards/FormCard.ets) `ForEach` 键补入 `item.done` 与 `item.source` 确保时间徽章/勾选态即时刷新；⑤ [FormTaskHelper.ets](products/default/src/main/ets/form/FormTaskHelper.ets) 围栏跳过补齐 `~~~` 波浪线代码块。
  - **模拟器实测抓出并修复 2 处真实 Bug（Mate 90 Pro `127.0.0.1:5555` `4×4` 桌面卡片）**：① 空待办模板行 `- [ ] ` 导致角标虚高（`今日待办 1` 显示空态、`今日待办 2` 仅 1 条可见）→ 在 [BlockDao.ets](features/vault/src/main/ets/db/BlockDao.ets) 与 [FormRefreshService.ets](products/default/src/main/ets/form/FormRefreshService.ets) 双向过滤空任务文本；② 空格后的超长英文/标识（如 `#task ExtremeLongCardTaskTitle_1234567890_EndCheck`）在默认 `BREAK_WORD` 下被整词推至下一行并折叠成 `#task ...`，而卡片编译器不支持 `.wordBreak(WordBreak.BREAK_ALL)`（报 `11706006`）→ 在 [FormCard.ets](products/default/src/main/ets/form/cards/FormCard.ets) 新增 `breakableDisplayText()`，仅在渲染副本中为连续 `≥8` 个非空白 ASCII 字符插入 `\u200B`，不改动底层 `item.text` / 路由 / 勾选参数。
  - **复测与单测验证**：重装 `Mate 90 Pro` 后实测通过——`今日待办 1`（与可见行一致）且长词占满行宽显示 `#task ExtremeLongCardTaskTitle_...`、`01:09` 完整无裁切；勾选后删除线正常、角标实时变为 `0`、徽章更新为 `01:14`；切回 `全库待办 4` 未完成排前且全为 `昨天`、纵向滑动可见已完成区且无重叠；点击正文正常跳回 `2026-12-25` 笔记，`hilog` 零异常。`default` 单测 **101/101** 通过、`devecocli build` 成功、`audit-guard` `FAIL=0`。
- **桌面服务卡片右侧标签改为方案 B（2026-12-26）**：[BlockDao.ets](features/vault/src/main/ets/db/BlockDao.ets) 在 `FormTaskItem` 与 `findUncompletedTasks` 透传 `n.mtime`；[FormRefreshService.ets](products/default/src/main/ets/form/FormRefreshService.ets) 复用 [NoteTimeFormatter.ets](products/default/src/main/ets/viewmodel/NoteTimeFormatter.ets) 单一事实源生成 `HH:mm` / `昨天` / `MM-DD` / `YYYY-MM-DD`，彻底消除原 `shortSourceLabel` 按 6 字符硬截断把 `2026-12-25` 切成 `2026-1…` 的问题；排序保持 `ORDER BY n.mtime DESC, b.ordinal ASC`；移除已无引用的 `FormTaskHelper.shortSourceLabel`。

## 近期变更（2026-12-30，深浅色板 WCAG AA 对比度精调与视觉审美验收）

- **背景**：全仓色板审查发现 5 类前景色在次级背景/标签底上对比度位于 `3.38–4.46:1`（均高于图形 `3.0:1`，但低于正文 WCAG AA `4.5:1`）。按「温润陶土/和纸感、不浑浊、不刺眼、保持主次层级」原则做最小色相偏移精调：
  - **主强调色（浅色）**：`design_accent` / `md_accent` `#6F5BD6 → #614CC7`、`*_accent_weak` `#1A6F5BD6 → #1A614CC7`（`/ design_bg` `4.63 → 5.69:1`、`/ design_elevated` `4.24 → 5.22:1`、`/ accent_weak@elevated` `3.74 → 4.55:1`、`on_accent/accent` `5.07 → 6.24:1`）。
  - **浅色莫兰迪五色标签统一 ≥ 4.5:1**：`design_tint_sage_fg` `#556F5A → #4C6651`（`4.46 → 5.11:1`）、`design_tint_rose_fg` `#8B5A58 → #7E4F4D`（`4.30 → 5.11:1`）、`design_tint_ochre_fg` `#7A6842 → #6E5E3B`（按 RGB 90% 等比压暗保留金赭色相，`4.19 → 4.90:1`）；`violet`（`4.87:1`）与 `sky`（`4.52:1`）已达标保持不变。
  - **深色次级文字**：`design_text_secondary` / `md_text_secondary` `#9E9590 → #ABA29C`（`/ design_elevated #3B3533` `4.11 → 4.81:1`、`/ design_surface_solid #231F1E` `5.56 → 6.52:1`、`/ md_card_bg #2B2624` `5.09 → 5.96:1`），与 `#F5EFEA` 主文字仍保持清晰层级。
  - **浅色 Markdown 语义/代码高亮（`md_card_bg #EFEAE4`）**：`md_danger` `#E84026 → #C13525`（`3.38 → 4.62:1`）、`md_code_string` `#15803D → #126E35`（`4.19 → 5.31:1`）、`md_code_comment` `#78716C → #655F5B`（`4.01 → 5.26:1`）、`md_code_number` `#C2410C → #AE390A`（`4.33 → 5.18:1`）。
  - **兜底常量单源同步**：同步更新 [DesignPalette.ets](products/default/src/main/ets/viewmodel/DesignPalette.ets)、[GraphView.ets](products/default/src/main/ets/view/design/GraphView.ets) 与 [WysiwygStyleHelper.ets](products/default/src/main/ets/view/design/WysiwygStyleHelper.ets)。
- **验证**：`Mate 90 Pro` 深浅双模式全场景实机截图目视复核（首页莫兰迪卡片与胶囊、Markdown 代码块/表格/链接/标签、更多、外观与阅读），确认色相温润统一、无荧光刺眼或发灰浑浊，状态栏对比度保持清晰；`default` 单测 **116/116**、`audit-guard.ps1` `FAIL=0`。

## 近期变更（2026-12-30，修复上架检测状态栏对比度 < 3）

- **问题现象**：云测试（Mate 80，HarmonyOS 7.0.0.105，v1.6.12，报告 ID `1343528143198472333`）3 次 UX 状态栏不通过（`10:30:42`、`10:31:59`、`10:37:19`）：浅色页面（`#F4F4F4`/`#F5F1EE`）顶部状态栏显示白色文字（`#DBDBDB~#FFFFFF`），对比度 `< 3`。首页（`r2_part_1`/`r3_part_1`）为正常黑字，工作台阅读与抽屉（`r1_part_1..5`/`r2_part_5`/`r3_part_5`）全为白字。
- **最本质根因（`hilog` C++ 实证 + 官方文档）**：
  1. **直接元凶（真机+模拟器 100% 复现）**：[EditorPane.ets](products/default/src/main/ets/view/design/EditorPane.ets) 阅读态内嵌 `HdsNavigation()` 使用 `stackBuilder`，既未设置 `.systemBarStyle(...)` 也未设置 `style.originalStyle.contentStyle.titleStyle.mainTitleColor`。按 `ui-design-hdsnavigation` 文档，*"未设置 `systemBarStyle` 属性时，颜色默认值同主标题栏字体颜色"*；模拟器 `hilog` 实证 `AceNavigation: style from Color, color: #FFFFFFFF` → `Navigation[890] change to FullPage` → `StatusBarVMV2: System bar property change from #FF1D1B18 to #FFFFFFFF`，强行覆盖了窗口级正确的 `#FF1D1B18`。
  2. **API 混用与状态机失同步**：[DesignIndex.ets](products/default/src/main/ets/pages/DesignIndex.ets) 原先在 3 个子 `HdsNavigation` 上设置 `.systemBarStyle(...)` 并与窗口级 `setWindowSystemBarProperties` 混用（违反官方文档规则 1），触发 `SetStatusBarColorForNavigation: clear`；且用 `matchMediaSync('(dark-mode: true)')` 判定 `isDarkMode`，在系统深色/应用浅色下与实际渲染背景错位。
  3. **手动切主题与冷启动时序漏洞**：[DefaultAbility.ets](products/default/src/main/ets/defaultability/DefaultAbility.ets) 在 `loadContent` 回调外调 `setColorMode(COLOR_MODE_NOT_SET)` 违反 `ApplicationContext.setColorMode` 约束；[VaultViewModel.ets](products/default/src/main/ets/viewmodel/VaultViewModel.ets) `applyThemeMode` 手动调用 `setColorMode` 不会触发 `onConfigurationUpdate` 回调，未同步状态栏前景色。
- **单源化修复**：
  - [ImmersiveChrome.ets](products/default/src/main/ets/view/design/ImmersiveChrome.ets)：提取共享 `titleBarStyle(scrolled)`（显式绑定 `mainTitleColor: $r('app.color.design_text_primary')`），首页三页与 `EditorPane` 阅读态共用（单源复用，零重复）。
  - [ImmersiveWindow.ets](products/default/src/main/ets/defaultability/ImmersiveWindow.ets)：新增纯函数 `resolveEffectiveIsDark(appThemeMode, configColorMode)`、`resolveStatusBarContentColor` 与 `applySystemBarColors`（单一窗口级权威，不再与 `HdsNavigation.systemBarStyle` 混用）。
  - [AbilityContextHolder.ets](products/default/src/main/ets/defaultability/AbilityContextHolder.ets) / [DefaultAbility.ets](products/default/src/main/ets/defaultability/DefaultAbility.ets) / [VaultViewModel.ets](products/default/src/main/ets/viewmodel/VaultViewModel.ets) / [DesignIndex.ets](products/default/src/main/ets/pages/DesignIndex.ets)：移除 `matchMediaSync`、3 处 `HdsNavigation.systemBarStyle` 与 `loadContent` 外 `setColorMode` 调用；在 `onWindowStageCreate`（`loadContent` 回调内）、`onConfigurationUpdate`、`onForeground` 与 `applyThemeMode` 全生命周期统一调用 `AbilityContextHolder.syncSystemBarColors()`。`DesignIndex.ets` 净减 60 行（`4755 → 4695 / 4756`）。
- **验证**：`hilog` 确认 4 个 `HdsNavigation` 浅色全部 `#FF1D1B18`、深色全部 `#FFF5EFEA`、零 `#FFFFFFFF` 覆盖；`Mate 90 Pro` 全 11 场景像素级 WCAG 对比度实测——浅色首页/工作台阅读/滚动模糊/抽屉/编辑态 `15.51:1 ~ 15.65:1`，深色首页/工作台阅读/滚动模糊/编辑态/搜索/更多 `16.38:1`；`default` 单测 **116/116**、`devecocli build` 成功、`audit-guard.ps1` `FAIL=0, WARN=1`。

## 近期变更（2026-12-30，强化 PR #16 自定义字体异步导入）

- **背景**：PR #16（`1b3a938`）将字体复制改为 64 KB 异步 JS↔NAPI 循环并补了取消标志，但仍存在三类 2 阶/3 阶隐患：① 大 CJK 字体产生数百次 promise 往返且无临时文件原子切换；② 仅校验扩展名，坏/伪装/0 字节/超大文件可能静默注册失败或撑爆沙箱；③ `boolean` 返回值把用户取消误报为「字体导入失败」，且丢弃了 `BusinessError` 错误码日志。
- **方案与修改**：
  - [TypographyFontHelper.ets](products/default/src/main/ets/viewmodel/TypographyFontHelper.ets)：新增 `FontImportStatus`（`SUCCESS`/`CANCELLED`/`BUSY`/`INVALID_FORMAT`/`TOO_LARGE`/`FAILED`）与纯静态校验 `extensionOf` / `isSupportedFontExtension` / `isValidFontSize`（`12 B ~ 80 MB`）/ `isValidFontHeader`（`00 01 00 00`、`OTTO`、`true`、`typ1`、`ttcf`）/ `isSafeSandboxFileName`；`probeFontUri` 独立开闭 fd 预检体积与魔数（避免推进偏移吞掉文件头 12 字节；允许虚拟 provider 报 `stat.size === 0` 进入读头）；`copyFileAtomic` 以全新源/目标 fd 调原生 `fileIo.copyFile(src.fd, dest.fd, 0)` 写 `.tmp`，复核真实落盘 `stat.size`、`fsync`、`safeCloseAsync` 后再 `rename`；`importGen` 代际令牌替代裸布尔 `cancelled`；`ensureFontsDir` 容忍 `EEXIST`（`13900015`）；恢复 `BusinessError` `code`/`message` 日志。
  - [VaultViewModel.ets](products/default/src/main/ets/viewmodel/VaultViewModel.ets)（`3351/3380` 行）：`importCustomFont` 返回 `Promise<FontImportStatus>`，上下文失配或注册失败时清理新文件，注册成功后才删旧文件。
  - [SettingsSheet.ets](products/default/src/main/ets/view/design/SettingsSheet.ets)（`874/880` 行）与三 locale `string.json`（`573/573/573`）：取消导入静默不弹提示，精确区分 `BUSY`/`INVALID_FORMAT`/`TOO_LARGE`/`FAILED`。
  - [AbilityHardening.test.ets](products/default/src/test/AbilityHardening.test.ets)：新增扩展名、5 种魔数、体积边界与沙箱文件名安全校验单测。
- **真实下载开源字体 + 极限边界模拟器实测（`Mate 90 Pro` `127.0.0.1:5555`）**：
  - 异常拦截：取消系统选择器无错误提示；`fake_text.ttf`（38 B，14 ms）/ `empty.ttf`（0 B，2 ms）弹「字体文件无效或已损坏」且零文件落盘；`too_large_81mb.ttf`（81 MB 合法魔数，5 ms）弹「字体文件过大（上限 80 MB）」且保留既有有效字体。
  - 真实字体全格式导入（全部无 `.tmp` 残留、自动清理旧文件）：`valid_italic.ttf`（308 KB，16 ms）、`SmileySans-Oblique.otf`（得意黑，`OTTO`，2.0 MB，44 ms，像素变化 `20.08%`）、`MaShanZheng-Regular.ttf`（马善政，5.9 MB，28 ms，像素变化 `17.76%`）、`LXGWWenKai-Regular.ttf`（霞鹜文楷，25.9 MB，83 ms，像素变化 `11.55%`）、`valid_serif.ttc`（Noto Serif CJK，`ttcf`，26.4 MB，183 ms，像素变化 `10.79%`，冷重启持久化生效）、`ZCOOLKuaiLe-Regular.ttf`（站酷快乐体，1.5 MB，39 ms，实际笔记阅读页正文生效）；「恢复默认」后 `custom_fonts/` 彻底清空。
- **验证**：`devecocli check arkts` 0 真实错误、`default` 单测 **115/115**、`devecocli build` 成功、`audit-guard.ps1` `FAIL=0, WARN=1`。

## 近期变更（2026-12-30，修复 Issue #15 所见模式标题下空行输入继承 H1 样式）

- **问题根因（RC1–RC5）**：
  1. `loadMarkdownInternal`/`applySnapshotPatch`/`runProgrammaticMutation` 在 `isLoadingDocument` 或 `programmaticDepth > 0` 期间给 `expectedProgrammaticText` 赋值后从未清空，导致 `handleSelectionChange` 静默丢弃首点选区变更，工具栏滞留 `H1` 且未同步 `typingStyle`（RC1）；
  2. `handleAboutToIMEInput` 清理 `expectedProgrammaticText` 后未按 `insertOffset` 校准 `typingStyle`（RC2）；
  3. `handleDidChange` 仅对非 `PARAGRAPH` 空行调 `applyParagraphVisualStyle`，而 `inlineFromExistingSpan` 将从上一行标题继承的 `FontWeight.Bold` 误判为用户手动加粗，导致首字固化为正文字号粗体、工具栏切换高亮 `B`（RC3）；
  4. `applyParagraphVisualStyle` 后未调用 `applyTypingStyleForCaret`，导致第 2 个字符起沿用残留 H1 大字号粗体 `typingStyle`（RC4）；
  5. `spliceMetasMultiLine` 结尾未同步 `typingStyle`（RC5）。
- **2 阶/3 阶防回归设计**：
  - [WysiwygStyleHelper.ets](products/default/src/main/ets/view/design/WysiwygStyleHelper.ets)：新增纯函数 `shouldNormalizeFreshEmptyLineInput`（精准放行 `PARAGRAPH`/`BULLET`/`ORDERED`/`TASK`/`QUOTE` 空行 + 真实键盘/IME 输入 + `!typingOverrideActive` + `!triggered` + `!isHeadingParagraph`，保护主动 `B`/`I` 覆盖、Markdown 触发器、粘贴富文本、标题、`- # 标题` Issue #10 与原子块）及 `shouldSyncSelectionDespitePendingExpected`（不清除 `expectedProgrammaticText`，兼顾选区即时同步与异步 `onDidChange` 回声防误触发）。
  - [WysiwygEditorEngine.ets](products/default/src/main/ets/view/design/WysiwygEditorEngine.ets)（`3739/3748` 行）：接入 RC1–RC5，`tryLiveMarkdownTriggers` 返回触发布尔值，空行首次真实输入先将 `[raStart, raEnd)` 归一化为 `defTextStyle(meta)`，再重刷段落样式与 `typingStyle`。
- **同类尾巴与单源化收口（同日追加）**：
  - [WysiwygStyleHelper.ets](products/default/src/main/ets/view/design/WysiwygStyleHelper.ets) 提取单源 `inlineFromSpanProps`，消除 `WysiwygEditorEngine.inlineFromExistingSpan` 与 `buildExtractedTextInline` 的三处历史漂移（① `monospace` 行内代码短路防误加粗/高亮；② `CALLOUT` 标题防误加粗；③ 未完成任务保留用户 `~~划线~~`）。
  - [WysiwygEditorEngine.ets](products/default/src/main/ets/view/design/WysiwygEditorEngine.ets)（`3743/3748` 行）补齐 6 处 `applyTypingStyleForCaret` 同步：`insertImage`（双分支重置 `typingOverrideActive` 并切到图片下方新空行）、`handleOnCut`、`handleSingleEnterSplit`（`CODE`/`MATH` 与 `TABLE`/`IMAGE`）、`handleTap`（仅光标位于被勾选任务行且 `!typingOverrideActive` 时同步，避免误改其他行）、`indentActiveLines`（`!typingOverrideActive`）、`replaceAllKeyword`（钳制偏移防越界）。
- **多形态极限复测（4 台模拟器全过，0 崩溃/0 冻屏）**：
  - `Mate 90 Pro`（手机深色）、`Mate X7`（折叠屏浅色展开 + 折叠态）、`MatePad Pro 13`（平板宽屏）与 `Huawei_2in1_Foldable`（二合一自由窗）均实测 `H1 Title` / `inline code` / `all bold` / `☑ done` / `Callout` / `H3 Title` 后紧跟空行的输入矩阵（`afterh1`/`aftercode`/`afterdoneopenstrike`、`x7h1`/`x7code`、`tabh1`/`tabcode`/`tabbold`/`tabtasktabquotetabord`、`pc1`/`pc2`/`pc3`/`pc4done`/`Cpc5allout`/`H3pc6Title`）以及标题内续写工具栏高亮（`H3` 准确同步），全部零泄漏、零崩溃（注：`Mate X7` 折叠回载入时 `x7code*x7bold*` 变为字面星号属 `v1.6.12` CommonMark 词内单星号规则预期行为）。
- **验证**：`check arkts` 2 文件 0 错误、`default` 单测 **114/114**、`devecocli build` 成功、`audit-guard.ps1` `FAIL=0, WARN=1`；测试笔记均已还原。

## 近期变更（2026-12-28，分享详情页重构与外部导入命名/目录单源化）

- **问题根因**：`Mate 90 Pro` 文件管理器实测显示原 `ShareExtensionAbility` 未调用 `session.loadContent(...)`，静默写入上次活跃仓根目录并强制追加 `-YYYYMMDDHHmmss.md`（约 250–350 ms），所有异常均用 `ShareAbilityResultCode.CLOSE` 吞掉；`ExtensionBridge` 跨进程未同步仓库 `newNoteLocationMode`/`newNoteFolder` 设置；外部「打开方式」`VaultViewModel.importExternalToVault` 亦忽略默认新建目录且与分享逻辑双写分裂。
- **方案落地（方案 A，对照华为 `share-sec-panel` / `share-sec-panel-back` 规范）**：
  - [ShareNoteHelper.ets](products/default/src/main/ets/share/ShareNoteHelper.ets)（新增）：单源收口 `sanitizeRelativeFolder`（先于 normalize 拦截 `..`/隐藏目录/`conflicts`/非法字符）、`sanitizeNoteBaseName`（含 80 字符截断防 255 字节越界）、`buildUniqueNotePath`（**仅同名冲突追加时间戳**，忽略大小写并支持批内去重）、`hasMarkdownHeader`（识别 `---`、BOM 及 `#{1,6}`）、`composeNoteContent`、可见目录提取、字节格式化与预览摘要。
  - [ExtensionBridge.ets](features/vault/src/main/ets/manager/ExtensionBridge.ets)：在多进程安全 SQLite RDB `app_state` 新增 `ext_new_note_loc_<vaultId>`（`mode|folder`），`VaultViewModel.loadNewNoteSettings`/`setNewNoteLocation` 同步写入，`:share` 进程绝不直读 Preferences。
  - [NoteDao.ets](features/vault/src/main/ets/db/NoteDao.ets) / [VaultManager.ets](features/vault/src/main/ets/manager/VaultManager.ets)：新增轻量 `listPathsByVault`、`listDirectFolders`、`listDirectFilePaths`（避免 2,500 篇大仓库扫盘阻塞，同时在写入前复核未索引磁盘文件）及 `readUriTextDetailed`（返回精确字节数与 >10 MB 截断标记）。
  - [ShareExtensionAbility.ets](products/default/src/main/ets/share/ShareExtensionAbility.ets) / [ShareDetailPage.ets](products/default/src/main/ets/pages/ShareDetailPage.ets)（新增）：支持多文件分享（`module.json5` 放开 `maxFileSupported: 10`）；无有效文本/`getSharedData` 失败返回 `ShareAbilityResultCode.ERROR`，取消返回 `BACK`，保存成功返回 `CLOSE` 并写 `markShareSaved`；页面复用 `app.color.*` 深浅双色板，支持文件名编辑、实时同名冲突提示、目标仓库切换、目标目录选择（`根目录` 与 `指定目录` 并列置前 + 已有目录 + 自定义相对路径校验）、内容预览与 >10 MB 截断提醒，横向芯片 `Scroll` 显式 `.align(Alignment.Start)`。
  - [VaultViewModel.ets](products/default/src/main/ets/viewmodel/VaultViewModel.ets)：委托 `ShareNoteHelper` 统一净化与命名并尊重 `resolveNewNoteFolder('')`，物理行数由 `3379` 降至 `3350/3380`。
- **验证**：`devecocli check arkts` 0 错误（新页面直接绑定 `Resource` 无弃用告警）；`default` 单测 **113/113**（新增 6 项命名/目录净化/冲突去重/BOM+H2/跨进程位置桥接用例）；`devecocli build` 成功并重装四台模拟器。`Mate 90 Pro`（深色）与 `Mate X7`（浅色）实测通过：`.md` 无强制时间戳落盘 `folder_01/分享详情页测试.md`、二次分享实时提示冲突并保存 `分享详情页测试-20261228222559.md`、0 字节空文件按 `ERROR` 退回分享面板、`纯文本新测试.txt` 取消按 `BACK` 退回且零落盘、`../bad` 路径拦截红框提示、`ShareInbox/Test` 自动建目录并补 `# 纯文本新测试` 标题、软键盘避让与 `Mate X7` 浅色悬浮卡渲染均正常（测试文件已全部清理）。

## 近期变更（2026-12-26，代码块行号升级为 `LayoutManager` 双单 `Text` 架构，支持跨行划词复制）

- **问题与突破**：v1.6.13 逐行 `Row` 方案虽能对齐软折行，但拆散 `Text` 会阻断原生跨行拖选复制且在 400 行处产生节点悬崖。现升级为 **1 个只读行号 `Text` + 1 个完整代码 `Text`（`TextController.getLayoutManager()`）**：
  - [CodeHighlighter.ets](features/markdown/src/main/ets/render/CodeHighlighter.ets)：新增 `CodeLineRange`、`utf8ByteLength`、`buildGutterText(rawCode, lineRanges, startLine)` 与 `countLogicalLines`，依据视觉行起始位置前是否为 `\n` 输出行号或空行（自动兼容 UTF-16 与 UTF-8 偏移，覆盖中文与 ZWJ Emoji），导出至 `features/markdown/Index.ets`。
  - [MdBlockView.ets](features/markdown/src/main/ets/render/MdBlockView.ets)：阅读态改为 `O(1)` 双单 `Text`（共用 `fontSize`/`lineHeight`/`monospace`，行号栏无 `copyOption` + `.accessibilityLevel('no')`），上限从 400 行提升至 **5000 行**（同时规避 `Canvas` 8192px 纹理上限）；新增 `staticCodeLineRows` 供 [NoteShareCard.ets](products/default/src/main/ets/view/design/NoteShareCard.ets) 离屏截图首帧确定渲染；同步更新三 locale `settings_show_code_line_numbers_desc` 文案。
- **验证**：`check arkts` 5 文件 0 错误、`markdown` **116/116**（新增 `buildsAlignedGutterTextForSoftWrapsBlankLinesUtf8AndUtf16Offsets`）、`devecocli build` 成功；`Mate 90 Pro`（深色 `20fp`）实测奇葩混合代码块（Tab/`🚀👨‍👩‍👧‍👦🎉`/三连空行/89 字符 URL/跨行注释与模板串）像素对齐、**原生跨行长按拖选（第 `1` 行跨越空行 `2–4` 直达第 `5` 行，行号完全不进选区）**、**420 行代码块完整显示行号无折叠无冻屏**（0 `APP_FREEZE` / 0 `THREAD_BLOCK`）与 `Mate X7`（浅色）回归通过。

## 近期变更（2026-12-26，v1.6.13 小版本发布 & Issue #14 代码块行号显示）

- **需求来源**：GitHub Issue #14（`lxl6125`）反馈长文本代码块难以区分自动换行与新起一行。
- **最优解实现（覆盖二阶/三阶影响）**：
  - [CodeHighlighter.ets](features/markdown/src/main/ets/render/CodeHighlighter.ets) 新增 `tokenizeLines(code, lang)`：先对整段源码做单次 `tokenize`（保障跨行 `/* ... */` 注释与模板字符串着色不中断），再按 `\n` 拆分并剥离 `\r`，空逻辑行保留 `[]` 以维持连续行号。
  - [MdBlockView.ets](features/markdown/src/main/ets/render/MdBlockView.ets) `codeView()` 改为按逻辑行逐行 `Row` 渲染（左侧等宽右对齐低对比度行号 + `.accessibilityLevel('no')` 防读屏噪音 + `uiAppearance.getFontScale()` 适老化行号栏缩放 + `0.5vp` 细竖线 + 右侧同 `lineHeight` 着色代码单元格，空行靠 `minHeight: codeLineHeight` 保高）；>400 行超大日志自动回退单 `Text` 并在语言栏诚实提示 `· %d 行（已折叠行号）`（三语种同步）；右上角复制按钮仍复制纯源码。
  - **分享长图连续性**：[MdModel.ets](features/domain/src/main/ets/model/MdModel.ets) 新增 `MdBlock.codeLineStart`（默认 `1`），[ShareBlockSplitter.ets](products/default/src/main/ets/view/design/ShareBlockSplitter.ets) 导出 `SHARE_CODE_WRAP_CHARS = 26`（扣减左侧行号栏）并在切分代码块时连续递推 `codeLineStart`，避免分享长图第 2 块重置回 `1` 或矮窗口裁切。
  - **全局可逆开关**：[VaultViewModel.ets](products/default/src/main/ets/viewmodel/VaultViewModel.ets) 新增 `@Trace showCodeLineNumbers`（默认开）、接入 [AppSettingsBackup.ets](products/default/src/main/ets/viewmodel/AppSettingsBackup.ets)（`.onionnote/settings.json` 多端同步）与 [SettingsSheet.ets](products/default/src/main/ets/view/design/SettingsSheet.ets)（抽离 `toggleSettingLabel` 净减至 `864/880` 行），贯通 [MdDocumentView.ets](features/markdown/src/main/ets/render/MdDocumentView.ets)、[EditorPane.ets](products/default/src/main/ets/view/design/EditorPane.ets)、[WorkspaceView.ets](products/default/src/main/ets/view/design/WorkspaceView.ets)（`1863/1864`）、[NoteShareCard.ets](products/default/src/main/ets/view/design/NoteShareCard.ets) 与 [DesignIndex.ets](products/default/src/main/ets/pages/DesignIndex.ets)（`4756/4756`）；关闭后回退单 `Text` 完整恢复跨行划词与 11%–17% 宽度。
- **验证**：三模块单测 **265/265**（`markdown` **115/115**、`vault` **44/44**、`default` **106/106**，含 emoji/ZWJ、制表符、三连空行、未闭合注释/模板串、420 行、非默认 `codeLineStart` 分片回归）；`devecocli build` 成功；`Mate 90 Pro`（深色，`20fp` 字号）实测 6 类极端代码块（奇葩混合 / 单行折行命令 / 空代码块 / 105 行三位行号 / 420 行折叠提示 `log · 420 行（已折叠行号）` / 未闭合块注释）与 `显示代码块行号` `ON → OFF` 全宽单 `Text` 切换（0 `APP_FREEZE` / 0 `THREAD_BLOCK`）及 `Mate X7`（浅色）冒烟全通过。

## 近期变更（2026-12-26，v1.6.12 小版本发布 & 阅读器词内/算式单星号修复）

- **修复阅读器词内/算式单星号误判斜体**：[InlineParser.ets](features/markdown/src/main/ets/parser/InlineParser.ets) `parseEmphasis` 与 `findMarkerEnd` 对称拦截被 ASCII 字母数字夹住的单星号（`marker === '*' && runLength === 1 && isWordChar(prev) && isWordChar(next)`），根治 `2*3*4` 被误渲染为斜体 `234`（以及 `1920*1080*60`、`a*b*c`、`foo*bar*baz`），同时保留中文无空格斜体（`中文*强调*中文`）、`**` 词内粗体（`**BoldWord**N**ormalWord**`）与外层包裹算式（`**2*3*4**`、`*2*3*4*`）。[LocalUnit.test.ets](features/markdown/src/test/LocalUnit.test.ets) 新增 `keepsIntrawordStarMultiplicationAndPreservesCjkAndNestedEmphasis` 回归用例。
- **发布范围**：`v1.6.11` 后至 `a1d8015`（`2202303` 桌面卡片清理与四尺寸字号排版升级 + `a1d8015` 阅读器单星号边界修复），版本号升至 `1.6.12`（`versionCode: 1000814`、`buildVersion: "27"`）。
- **发布前验证**：`check arkts` 0 错误、`markdown` **114/114**、`vault` **44/44**、`default` **105/105**（共 **263/263**）；`Mate 90 Pro` 全尺寸卡片实测 + 阅读器 `note_external_edit.md` 中 `2*3*4` 原样显示验收通过。

## 近期变更（2026-12-26，桌面服务卡片去除 `#task` 与全尺寸视觉/复杂待办优化）

- **第一性原理根因**：① `BlockDao.findUncompletedTasks` 透传原始行体，`FormCard` 原样渲染 `#task ` 与 Markdown/元数据噪音（在 `2*2` 约 `84vp` 文本列中吃掉 ~45% 宽度，仅能显示 3–4 个字）；② 四尺寸硬编码 `maxLines(1)` 且字号偏小（`9.5fp` 时间徽章/`11.5fp` 正文），浪费 `4*4` 纵向空间且 `2*2` 顶栏宽度紧逼；③ `ForEach` 键缺少 `item.text` 导致显示规则变更后易滞留旧文本；④ `breakableDisplayText` 原 `{8,}` 会误拆 `2026-12-26` 等短日期；⑤ `QuickTaskTagSetting.saveTag` 后未即时刷新桌面卡片。
- **修复与优化**：
  - [FormTaskHelper.ets](products/default/src/main/ets/form/FormTaskHelper.ets)：新增纯函数 `formatDisplayText(rawText, configuredTag, currentYear?)`（复用 `TagRules.isTagChar` 与 `TaskMetadata.apply` 单一事实源）：精确剥离行首/行尾独立 `#task` 与用户配置标签（保留 `#task/work`、`#tasks`、`#task_v2`、句中 `#task` 及其他业务标签）；清理 HTML 注释、图片、Markdown 链接（线性扫描兼容 URL 圆括号）、Wiki 链接（`[[a|b]]`、`[[a#b]]`）、常见行内强调/代码/简单 HTML 与基础实体；仅保留高信号优先级图标与紧凑截止日期（` ·\u00A0MM-DD` / 跨年 `YYYY-MM-DD`，不间断空格防止行尾孤立 `·`）；空壳待办（如仅 `- [ ] #task`）回退原文防空白行。
  - [BlockDao.ets](features/vault/src/main/ets/db/BlockDao.ets) 与 [FormTaskHelper.ets](products/default/src/main/ets/form/FormTaskHelper.ets) 对齐支持有序任务（`1. [ ]` ↔ `1. [x]`）；[FormRefreshService.ets](products/default/src/main/ets/form/FormRefreshService.ets) 透传原文 `locateText` 给 `FormTaskLocator`，保证点击清理后的正文仍精准定位源笔记；[QuickTaskTagSetting.ets](products/default/src/main/ets/view/design/QuickTaskTagSetting.ets) 保存标签后立即调用 `FormRefreshService.refreshAllForms`。
  - [FormCard.ets](products/default/src/main/ets/form/cards/FormCard.ets)：对照 HarmonyOS 服务卡片设计规范升级四尺寸字号与紧凑热区（所有文案 ≥ `10fp`、正文 ≥ `12fp`）：`1*2` 标题 `13fp`/副标 `11fp`、`2*2` 正文 `12fp`（`lineHeight: 15.5`, `maxLines(2)`, 顶栏紧致适配）、`2*4` 左栏收窄至 `29%` + 正文 `12.5fp`（`maxLines(2)`）、`4*4` 正文 `13.5fp`（`lineHeight: 18.5`, `maxLines(2)`）+ 时间徽章 `10.5fp` + 页脚 `10.5fp`；`breakableDisplayText` 改为 `≥12` 字符且优先在 `/ _ - . ? & = :` 后软断行；`ForEach` 键补入 `item.text`。
- **模拟器实测抓出的真 Bug 与复测**：首次实测在 `Mate 90 Pro` 上发现 `taskCount` 从 `0 → 14` 但列表仍停空态——根因是 ArkUI V1 `@Builder` 按值传入 `items: CardTaskItem[]` 切断了 `@LocalStorageProp('taskItemsJson')` 的响应式依赖跟踪；已改为在 `@Builder` 内直读 `this.parseTaskItems(30)` 并加 `cachedJson` 单次解析缓存。同时按真实截图修正孤立 `·` 换行（改 `\u00A0`）与 `2*2` 正文 `12fp` 密度。
- **验证**：`check arkts` 0 错误、`vault` **44/44**、`default` **105/105**（新增 `cleans #task tags and extreme markdown syntax for form card display` 覆盖 15+ 类极端用例）、`devecocli build` 成功；`Mate 90 Pro` 实测 `1*2`/`2*2`/`2*4`/`4*4` 四尺寸卡片 + 14 条极端待办（含超长无空格 50 字符英文词完整 2 行换行、URL 优雅断行、有序任务勾选、`1*2`↔`4*4` 跨卡计数同步 `14→13`、回写 `✅ 2026-12-26` 及点击直达 `note_external_edit.md`）全部通过。

## 近期变更（2026-12-26，v1.6.11 小版本发布）

- **发布范围**：`v1.6.10` 后至 `2f95d7c`（含规则调整为「极端条件测试必做」与云端拉取真实 `mtime` 修复 + 全仓 `sha256` 大小写与时间戳边界统一），版本号升至 `1.6.11`（`versionCode: 1000813`、`buildVersion: "26"`）。
- **发布前验证**：`markdown` **113/113**、`vault` **44/44**、`default` **104/104**、`audit-guard` `FAIL=0, WARN=1`、`Mate 90 Pro` 三场景 WebDAV 极端实测 + 二轮零重复拉取验证 + `Huawei_2in1_Foldable` 冒烟通过。GitHub Release 仅附未签名 `onionnote-1.6.11-unsigned.hap`。

## 近期变更（2026-12-26，修复云端 WebDAV 拉回笔记丢失真实修改时间）

- **问题根因**：从云端 WebDAV 拉回笔记后列表右下角显示最后同步时间，排查发现 4 处根因：
  1. [WebDavProvider.ets](features/sync/src/main/ets/provider/WebDavProvider.ets) `list()` 丢弃了 `.onionnote/manifest.json` 记录的原始 `mtime`（服务端 HTTP `PUT` 重置 `<getlastmodified>` 或缺失时无法恢复真实时间）；
  2. `streamToPath()` 未捕获 HTTP `GET` 响应的 `Last-Modified` 兜底头；
  3. [WebDavProtocol.ets](features/sync/src/main/ets/provider/WebDavProtocol.ets) `parseMultistatus()` 未对 `<getlastmodified>` 做 `xmlUnescape()`；
  4. [RepoFs.ets](features/vault/src/main/ets/manager/RepoFs.ets) `UriRepoFs.utimes()` 在无真实路径时误传 `file://` URI 且缺少整型保护与 `err.message` 诊断日志；[SyncMtimeHelper.ets](features/sync/src/main/ets/engine/SyncMtimeHelper.ets) 拉取后未校验 `stat` 是否真实落盘。
- **极端实测二次抓出的真 Bug**：`@kit.CoreFileKit` 的 `hash.hash(..., 'sha256')` 输出**大写**十六进制，而标准清单/其它客户端常为**小写**，导致 `resolveRemoteMtimeMs` 与 `SyncEngine` 哈希判等失效并引发重复拉取；已新增 `SyncMtimeHelper.sameHash()`（大小写不敏感且拒绝空哈希）统一收敛 `SyncMtimeHelper` + `SyncEngine` 全 5 处判等与 `WebDavProvider.manifestKeyOf*`，并让 `SyncEngine.pullRemote` 消费 `pullEntry` 返回的真实时间戳（消除把老笔记误报成「云端刚更新」的横幅）。
- **全仓同类审计额外修复（4 处）**：① `SyncEngine.checkBinaryEqualOrTemp` 中 `remoteHash === local.etag` 与 ② `ConflictResolver.findMatchingBinaryCopy` 中 `itemHash === targetHash` 均改为 `SyncMtimeHelper.sameHash()`；③ `SyncEngine.pullRemote` 复用 `SyncMtimeHelper.toMtimeMs()`（消除手写换算）；④ `WebDavProvider` 两处 `Date.parse` 与 `WebDavProtocol.mergeManifestEntry` 统一过滤负值/`NaN` 并做 `Math.floor` 取整（RFC 7232 不透明 HTTP ETag `serverTag` 按规范保持大小写敏感）。
- **验证**：`devecocli check arkts` 0 错误、`devecocli build` 成功、`markdown` **113/113**、`vault` **44/44**、`default` **104/104**（新增 `recoversRealManifestMtimeOnlyWhenSha256MatchesAndHandlesExtremeFallbacks`、`extracts Last-Modified header and merges manifest mtime safely`、`comparesContentHashesCaseInsensitivelyAcrossSyncDecisionsAndRejectsEmpty` 及负值/`NaN` 边界断言）、`audit-guard` `FAIL=0, WARN=1`（`WebDavProvider` ≤ 1155、`SyncEngine` ≤ 1531）。**`Mate 90 Pro`（`127.0.0.1:5555`）与 `Huawei_2in1_Foldable`（`127.0.0.1:5559`）实测**：对模拟 WebDAV 服务端同时验证 3 种极端场景——① `PROPFIND` 重置为 `2026-12-26 02:30` 但清单含真实 `mtime` 且 `sha256`（小写）匹配 → **`2024-03-15`**；② `PROPFIND` 缺失 `<getlastmodified>` → 从 `GET Last-Modified` 还原 **`2025-05-10`**；③ 外部同字节修改导致 `sha256` 不匹配 → 拒绝过期清单、保留服务端 **`2025-12-26`**；次轮同步仅拉取故意哈希不匹配的 `note_external_edit.md`（`downloads=1`，`note_manifest_older.md` 零重复拉取），列表排序与时间显示全部正确，假「云端刚更新」横幅消失；断网错误提示 `2300007` 与 `2in1` 窗口冒烟正常。

## 近期变更（2026-12-26，v1.6.10 小版本发布）

- **发布范围**：`v1.6.9`（`1000811`）至 `d348094` 全部提交以 `v1.6.10`（`versionCode: 1000812`、`buildVersion: "25"`）发布——涵盖大仓库数千篇笔记防冻屏重构（`TaskPool` 单遍扫描、单写事务互斥、差异化 `scanVault`、后台 12ms 时间片异步索引与 `intl.Collator` 缓存）、桌面服务卡片方案 B 与极端审计/实测修复、列表时间方案 A 与窄栏紧凑态、成功同步路径 `mtimeRepairs` 修复、`Documents/` 公共目录 `renameSync -13` 降级与手机端无效入口隐藏、下拉同步胶囊/隐藏目录过滤/Mermaid 跑道形节点/快捷工具栏定制等。
- **发布前验证**：四模块单测全通过（`markdown` **113/113**、`vault` **44/44**、`default` **101/101**）；`audit-guard` `FAIL=0, WARN=1`；四台模拟器全覆盖冒烟通过（`Mate 90 Pro` 含 2,500 篇大仓库压测与 `4×4` 桌面卡片实测、`MatePad Pro 13`、`Huawei_2in1_Foldable`、`Mate X7`）。GitHub Release 仅附未签名 `onionnote-1.6.10-unsigned.hap`。
- **真机待补测**：真机 `nova 14 Ultra` 上线后建议补测 WebDAV `repaired=`/`uri utimes` 日志与手机端 `Documents/` 选择器表现。

## 近期变更（2026-12-26，大仓库数千篇笔记防冻屏与性能优化）

- **问题根因（一阶）**：仓库达数千篇笔记时，打开/刷新会触发 `buildTree` → `listVaultFiles` → `syncIndex` 的 `listVaultFiles` → 逐文件 `statFile` **最多 4 重主线程同步遍历**；且 `.history/`/` .trash/` 未在遍历期剪枝（数千份快照白做 `statSync`）；`IndexPipeline.indexNote` 的块/链接/标签/属性/FTS **无事务包裹**（单篇 ~64 次 autocommit fsync）；`selectVault` 同步阻塞等待全量 `syncIndex`；`refreshAllTags` 用 `!names.includes()`（O(T²)）；`DesignIndex.shelfNotes` 用 `vaultFiles.includes()`（O(R×F)）；`NoteSortPrefs` 在排序回调内反复调用 `localeCompare()`。
- **方案与二阶/三阶防护（参考华为官方文档《多线程操作密集型关系型数据库和文件读写》与 `Interface (Transaction)`、`AGENTS.md` 红线 16/19）**：
  - 新增 [VaultTreeScanner.ets](features/vault/src/main/ets/manager/VaultTreeScanner.ets)：`@Concurrent scanDirectoryEntries` 在 **TaskPool** 子线程执行纯路径迭代栈遍历（零 HAR 单例依赖、零类原型，规避 faqs-arkts-47），`skipHidden` 直接跳过 `.` 前缀隐藏条目；URI 仓库自动降级为 `scanRepoChunked`（12ms 时间片让帧）；`buildSnapshotFromEntries` 单遍产出排序后的 `tree`、`files`、`stats` 与 `mtimeMap`。
  - [RepoFs.ets](features/vault/src/main/ets/manager/RepoFs.ets)：`listFilesRecursive` 新增可选 `skipHidden`（默认 `false`，保持备份/回收站语义不变）；新增 `getRootPath()`；`UriRepoFs.list()` 在有真实路径时优先 `fileIo.statSync`（3 syscall → 1 syscall）。
  - [DbHelper.ets](features/vault/src/main/ets/db/DbHelper.ets)、[IndexPipeline.ets](features/vault/src/main/ets/indexer/IndexPipeline.ets)、[NoteDao.ets](features/vault/src/main/ets/db/NoteDao.ets)：新增 `runExclusiveWrite` 串行队列与 `runInTransaction`，将单篇索引的 5 步写操作合并为 **1 次写事务**（读/解析均在事务外），防止后台索引与用户保存并发触发 `14800024`。
  - [VaultManager.ets](features/vault/src/main/ets/manager/VaultManager.ets)：新增 `buildSnapshot`；`listVaultFiles`/`listTemplates` 启用 `skipHidden`；`scanVault` 改为差异更新（不先清空整表，防中途被杀丢索引）+ 未变化文件跳过 `sha256` 重算 + 12ms 让帧。
  - [VaultViewModel.ets](products/default/src/main/ets/viewmodel/VaultViewModel.ets)（**3347/3380 行**，净减 33 行）：`refreshTree` 单遍复用快照与 `fileStatCache`；`selectVault` 首屏立即可用并异步启动 `ensureIndexed`；`syncIndex`/`rescanVault` 引入 `indexRunGen` 代际取消令牌 + 12ms 时间片让帧 + 复用 `fileStatCache`；`refreshAllTags` 改 `Set` O(T)。
  - [NoteSortPrefs.ets](products/default/src/main/ets/viewmodel/NoteSortPrefs.ets)：缓存 `@ohos.intl` `Collator`（带 `compare('a','b') < 0` 探针，兼容单测宿主模拟对象）。
  - [DesignIndex.ets](products/default/src/main/ets/pages/DesignIndex.ets)（**4756/4756 行**，净增 0 行）：`shelfNotes` 改用 `mtimeByPath.has(item.path)`（O(1)）。
- **验证**：`devecocli check arkts` 9 文件 0 错误、`devecocli build` 成功、`audit-guard` `FAIL=0`；四模块单测全通过（`markdown` **113/113**、`vault` **44/44** 含 3,000 条大仓库建树与串行写锁恢复用例、`default` **101/101**）。**模拟器实测（`Mate 90 Pro` `127.0.0.1:5555`）**：导入 2,500 篇笔记 + 500 份 `.history/` 快照的 `stress_2500.zip`（708KB）→ `scanVault` 准确剪枝输出 `2500 notes` → 后台建满 2,500 篇索引同时支持顺畅滚动、切 `文件名 ↑/↓`（`note_01_001` ⇄ `note_25_100`）与秒开笔记（`Stress 1-27`）→ 冷启动首帧 ~200ms（`01:27:02.255`→`01:27:02.452`），抽屉准确显示 `25` 目录 × `100` 篇 = `2500`，`hilog` 全程 **0 `APP_FREEZE` / 0 `THREAD_BLOCK` / 0 `14800024`**。

## 近期变更（2026-12-26，模拟器实测 `Documents/` 与自选目录仓库并修复 3 处真实缺陷）

- **实测抓出的 3 个真实问题**：
  1. **严重：`Documents/` 仓库创建/保存/重命名必败（`-13 EACCES`）**：在 `Huawei_2in1_Foldable` 授权 `READ_WRITE_DOCUMENTS_DIRECTORY` 后建库 `Doc2in1Test` 成功，但新建笔记与创建日记均报 `Failed to rename file with path ret -13` / `Permission denied`。根因：`SandboxRepoFs.writeText` 与 `SandboxRepoFs.rename` 缺少 `renameSync` 失败降级，而 HarmonyOS `Documents/` FUSE 禁止 `renameSync`（`UriRepoFs.writeAtomic` 已有降级故正常）。
  2. **手机端 `文档` 入口误露**：`Mate 90 Pro` 上 `canIUse(FolderObtain)` 返回 `true`，但申请 `READ_WRITE_DOCUMENTS_DIRECTORY` 返回 `authResults=2`（手机不支持），随后静默回退创建沙箱仓库。
  3. **新建弹窗开关误显**：选择 `应用内` / `自选目录` 时仍显示仅对 `文档` 生效的「使用已有文件夹」开关。
- **修复**：
  - [RepoFs.ets](features/vault/src/main/ets/manager/RepoFs.ets)：为 `SandboxRepoFs` 的 `writeText` 与 `writeBytes` 抽出统一 `writeAtomic`（写 `.tmp` → `fsync` → `renameSync` → 失败降级 `copyFileSync` → `finally` 清理 `.tmp`）；`SandboxRepoFs.rename` 补文件 `copy+unlink` 与目录递归 `moveDirFallback` 降级。
  - [PublicVaultCreator.ets](products/default/src/main/ets/viewmodel/PublicVaultCreator.ets)：`isSupported()` 补充 `deviceInfo.deviceType !== 'phone'`。
  - [DialogHost.ets](products/default/src/main/ets/view/design/DialogHost.ets)：`vault_use_existing` 仅在 `vaultLocation === VaultLocationKind.DOCUMENTS` 时展示，`vault_cloud_warning` 仅在非沙箱位置展示。
- **验证**：`devecocli check arkts` 0 错误、`devecocli build` 成功、`audit-guard` `FAIL=0`；`2in1` 实测 `Doc2in1Test` 授权弹窗点击「允许」后成功创建 `日记/2026-12/2026-12-26.md`（零 `.tmp` 残留、零应用错误）；`Custom2in1Test` 经系统 FilePicker 选 `Documents/docs2`（含中文/空格/括号、空文件、`残留.md.tmp`）成功纳管并过滤 `.tmp`、创建嵌套日记成功、冷启动 `activated 1 custom vault permission(s)` 自动恢复、导出 zip 弹窗正常、删除仅移除应用登记且 `docs2/` 磁盘文件 100% 保留；`Mate 90 Pro` 新建弹窗已正确隐藏 `文档` 与无关开关。
- **已知差异**：手机端（`Mate 90 Pro`）系统 FilePicker `selectMode: FOLDER` 在「浏览」模式下无直选底栏（需点右上角 `多选`），官方 `@ohos.file.picker` 亦注明部分目录选择选项仅 `2in1` 支持；真机 `nova 14 Ultra` 上线后建议复验。

## 近期变更（2026-12-26，发布 v1.6.15）

- **范围**：合入 `10022dd`（许可证切换为 `MITNC-1.0`，统一 6 个模块 `oh-package.json5` 声明及 `PRIVACY.md`、`README.md`、三语言应用内文案）。
- **版本**：`AppScope/app.json5` 升至 `1.6.15`（`versionCode: 1000817`、`buildVersion: "30"`），同步更新 `README.md`、`doc/TASKS.md`。
- **产物**：GitHub Release `v1.6.15` 仅附带未签名 `onionnote-1.6.15-unsigned.hap`；本地单独保留发布签名 `onionnote-1.6.15-release-signed.app` 并经 `hap-sign-tool verify-app`/`verify-profile` 校验。

## 近期变更（2026-12-26，切换许可证至 MITNC-1.0）

- 将根目录 `LICENSE` 切换为 `MIT + NO CLAUDE License (MITNC-1.0)`（`SPDX-License-Identifier: LicenseRef-MITNC-1.0`，`Copyright (c) 2026 lindos-ohdev`），来源 `https://mitnc.com/#make`。
- 同步更新 `README.md` 徽章与说明（注明先前以 `MIT` 发布的版本沿用原许可，且 `MITNC-1.0` 属 source-available 而非 OSI 认证开源许可）、`PRIVACY.md` 与三 locale `string.json`（`about_license` / `about_copyright`）。
- 统一全部 6 个模块 `oh-package.json5` 的 `"license"` 字段为 `"LicenseRef-MITNC-1.0"`（替换建工程模板残留的 `Apache-2.0` 与空值），并将 `README.md` 及三 locale `string.json` 中的「开源」泛指文案调整为「源码与许可 / 许可与隐私」。

## 近期变更（2026-12-26，发布 v1.6.14）

- **范围**：合入 `f54f8b9`（多形态列表卡片信息架构、窄栏顶栏、多选换行、`更多` 页副标题精简、阅读态编辑 FAB 自动滚隐）与 `7831188`（`< 1120vp` 分屏双开自动收起左栏、`NoteHistoryStack` 会话级访问历史后退/前进）。
- **版本**：`AppScope/app.json5` 升至 `1.6.14`（`versionCode: 1000816`、`buildVersion: "29"`），同步更新 `README.md`、`doc/TASKS.md`。
- **产物**：GitHub Release `v1.6.14` 仅附带未签名 `onionnote-1.6.14-unsigned.hap`；本地单独保留发布签名 `onionnote-1.6.14-release-signed.app` 并经 `hap-sign-tool verify-app`/`verify-profile` 校验。

## 近期变更（2026-12-26，分屏双开宽度自动折叠 P0 与访问历史后退/前进 P1）

- **方案决策**：保留「分屏双开」服务同时对照场景，明确不做 Chrome 式多标签栏（避免窄屏截断回归与 `VaultViewModel` 单文档架构冲突）；补齐会话级访问历史栈解决来回跳转痛点。
- **改动**：
  - [DesignIndex.ets](products/default/src/main/ets/pages/DesignIndex.ets)（`4755/4756` 行）：`Navigation` 增加 `.hideNavBar(this.isWide && this.vm.secondaryPath.length > 0 && this.screenWidthVp < 1120)`，使 `Mate X7` 展开（`707.2vp`）及窄自由窗（`< 1120vp`）分屏时自动收起左栏、各享半屏，`MatePad Pro 13`（`1440vp`）保留三栏，折叠回 `sm` 或关闭分屏自动恢复左栏。
  - 新增纯逻辑 [NoteHistoryStack.ets](products/default/src/main/ets/viewmodel/NoteHistoryStack.ets)（上限 50、去重、分支截断、重命名/删除/目录前缀同步清理）与单测 [AbilityHardening.test.ets](products/default/src/test/AbilityHardening.test.ets)。
  - [VaultViewModel.ets](products/default/src/main/ets/viewmodel/VaultViewModel.ets)（`3379/3380` 行）：`openNoteInternal` 赢得 `openToken` 后再压栈（防快速切换竞态污染历史），重命名/移动/回退前进传 `recordHistory=false`，在 `rewritePathRefs` / `removePathRefs` / `clearNavigationState` 同步维护历史，并跳过已缺失文件。
  - [EditorPane.ets](products/default/src/main/ets/view/design/EditorPane.ets)（`1812/1815` 行）+ 三 locale `string.json`（545/545/545）：宽屏（`≥ 420vp`）按需显示 `<`/`>` 按钮，紧凑宽栏（`Mate X7` 非分屏）仅显示 `<`，窄屏保持顶栏干净，全端 `...` 菜单内提供「上一篇 / 下一篇」。
- **验证**：`devecocli check arkts` 0 错误、`default` 单测 **107/107**、`devecocli build` 成功、`audit-guard` `FAIL=0`；四台模拟器重装实测通过（`Mate X7` 分屏自动收左栏呈 `353+353vp`、折叠回退安全、关闭分屏恢复左栏、`<` 一键回切与菜单「上一篇 / 下一篇」联动正常；`MatePad Pro 13` 保持三栏并显示 `<`/`>` 双箭头；`hilog` 零异常）。

## 近期变更（2026-12-26，多形态设备笔记列表标题宽度与卡片信息架构优化）

- **根因诊断**：
  1. **结构性宽度被挤压**：`Mate X7` 展开（`2210×2416@500dpi`，`707.2vp` `md`）下 `minContentWidth(360)` 将 `navBarWidth` 钳制为 `347.2vp`，`railBar(80vp)` 占去左栏 23%，`filesPage` 仅剩 `267.2vp`（`morePage` 副标题同步大面积截断）；且 `splitNavBarWidthVp()` 在 `840vp` 从 `0.5×` 突降至 `0.4×`（`-83.5vp` 断崖），`navBarWidthRange([280, 640])` 允许 `lg` 拖窄至 `200vp` 压碎 `HdsNavigation` 标题与排序芯片。
  2. **卡片信息架构冗余（全端共性）**：`HomeRecentNoteCard`（默认视图，此前 `d348094` 仅修了 `HomeTimelineNoteRow`）固定铬占去 `120vp`（左图标框 `50` + 右三点 `48` + padding `22`），行 1 标题与时间互抢（仅剩 `~73vp`，跨年日期 `~43vp`），行 2 同时展示 `noteFolderBadge` 与完整 `item.path`（与 `noteTitleFromPath` 100% 重复，常截断成 `示例/...` / `Temp...`）。
  3. **华为文档对照**：《屏幕类型布局场景》（`bpta-multi-device-screen-layout`）建议在 `lg ≥ 840vp` 将底部导航挪移为侧边栏；综合折痕区（`Mate X7` `foldCreaseRegion` `327.7–379.5vp`）与 `773vp` 方形屏垂直高度（底部胶囊占 `104vp`），本项目在 `md` 保留侧边栏但收敛宽度至 `64vp`，从卡片 IA 根治宽度饥饿。
- **改动**：
  - [DesignIndex.ets](products/default/src/main/ets/pages/DesignIndex.ets)（`4755/4756` 行）：`md` 下 `railBar` 收敛 `80 → 64vp`（padding `12 → 4`，保留 `56vp` 点击项与 `48vp` FAB），`drawerWidthVp` 同步跟随；`splitNavBarWidthVp()` 在 `840vp` 连续衔接于 `400vp`；`navBarWidthRange` 收紧为 `[340, 640]`；`HomeBookmarkNoteCard` 补传 `dayKey`。
  - [HomeNoteCards.ets](products/default/src/main/ets/view/design/HomeNoteCards.ets)：`HomeRecentNoteCard`/`HomeBookmarkNoteCard`/`HomeTimelineNoteRow` 统一去除行 2 冗余 `item.path`，时间移至行 2 与 `noteFolderBadge`（补 `flexShrink(1)+Ellipsis`）并排、`time` 设为 `flexShrink(0)`；前两者新增 `@Local cardWidthVp` + `@Computed isCompact`（扣减多选框后 `< 300vp`，隐藏通用图标框、保留日记/收藏行内图标与 `responseRegion` ≥40×42vp 触控热区）；`HomeTimelineNoteRow` 将收藏星移至行 2 释放标题宽度。
  - [SearchResultHeader.ets](products/default/src/main/ets/view/design/SearchResultHeader.ets)：多选态改用 `Flex({ wrap: FlexWrap.Wrap })`，修复 `Mate X7` 展开窄栏下「移入回收站」右侧裁切。
  - [EditorPane.ets](products/default/src/main/ets/view/design/EditorPane.ets)（`1801/1815` 行）/ [WorkspaceView.ets](products/default/src/main/ets/view/design/WorkspaceView.ets)（`1862/1864` 行）：新增 `isCompactHeader`（`paneWidthVp < 420vp`），紧凑态收紧按钮为 `38vp`/间距 `4vp`，宽栏窄分屏隐藏已存在于 `...` 的分屏双开按钮（激活态保留），窄屏将收藏收进 `...` 菜单首项（全端补齐）；接入 `MdDocumentView.onScrollOffset` 实现下滑自动隐藏编辑 FAB、上滑/回顶/切篇恢复。
  - 三 locale `string.json`（543/543/543）：精简 `模板库`、`最近删除`、`编辑与新建` 副标题文案。
- **验证**：`devecocli check arkts` 0 错误、`default` 单测 **106/106**、`devecocli build` 成功、`audit-guard` `FAIL=0`；四台模拟器全量重装实测通过（`Mate X7` 展开左右双栏标题均 100% 完整、`更多` 页全部 8 条副标题无省略、下滑 FAB 自动隐藏不遮挡正文且上滑恢复、`Mate X7` 折叠态与 `Mate 90 Pro` 大字体标题宽度显著提升、`Huawei_2in1_Foldable` 自由窗与 `MatePad Pro 13` 常规及拖窄至 `340vp` 极限均无回归）。

## 近期变更（2026-12-26，列表时间方案 A 绝对时间 + 自然日，并修复同步 `mtime` 修复漏调）

- **问题**：
  1. 首页列表原先使用相对时间（`N 分钟前 / N 小时前 / 48h 滑动昨天`），静态页面不定时刷新时会停住不走，且时间格式化逻辑在 `NoteActionHelper` 与 `RecentNotesPanel` 中重复实现。
  2. `becdfb9` 中 `SyncMtimeHelper.applyRepairs` 仅被放入异常/取消断点路径 `persistPartialCheckpoint()`，**正常成功同步路径 `persistSyncState()` 漏调**，导致 `plan.mtimeRepairs` 静默丢弃；且 `SyncViewModel.onSyncComplete` 未感知修复事件。
- **改动**：
  - 新增纯工具类 [NoteTimeFormatter.ets](products/default/src/main/ets/viewmodel/NoteTimeFormatter.ets) 作为单一事实源：今天 `HH:mm`、严格自然日昨天（`new Date(y, m, d - 1)`）、当年 `MM-DD`、跨年 `YYYY-MM-DD`，零 60s 定时器；同步收敛 `effectiveNoteTimeMs` 与 `dayKeyOf`。
  - [NoteActionHelper.ets](products/default/src/main/ets/view/design/NoteActionHelper.ets) 改为 `formatNoteDisplayTime`；[HomeNoteCards.ets](products/default/src/main/ets/view/design/HomeNoteCards.ets) 四类卡片接入 `@Param dayKey` 与统一格式化函数；[RecentNotesPanel.ets](products/default/src/main/ets/view/design/RecentNotesPanel.ets) 删除私有 `formatTime` 复用同一入口；三 locale `string.json` 同步清理未再引用的 `design_time_now` / `design_time_min` / `design_time_hour`（541/541/541）。
  - [VaultViewModel.ets](products/default/src/main/ets/viewmodel/VaultViewModel.ets)（**3380/3380 行**）新增 `@Trace dayKey` 与 `refreshDayKey()` 并在 `refreshTree()` 调用；[DesignIndex.ets](products/default/src/main/ets/pages/DesignIndex.ets)（**4756/4756 行**）在 `onForeground` / `onPageShow` / `refreshDerivedViews` 刷新 `dayKey`，并在 3 处 `Repeat.key` 与 4 类卡片下传 `dayKey`（仅跨午夜变化一次）。
  - [SyncModel.ets](features/domain/src/main/ets/model/SyncModel.ets) 新增 `SyncStatus.mtimesRepaired`；[SyncEngine.ets](features/sync/src/main/ets/engine/SyncEngine.ets)（**1530/1531 行**）在 `persistSyncState()` 构造 `finalEntries` 前调用 `SyncMtimeHelper.applyRepairs()` 并记录 `repaired=`；[SyncViewModel.ets](products/default/src/main/ets/viewmodel/SyncViewModel.ets) 在 `mtimesRepaired > 0` 时同样触发 `onSyncComplete`。
  - 单测：[AbilityHardening.test.ets](products/default/src/test/AbilityHardening.test.ets) 新增自然日/跨午夜/48h 边界/跨年/未来偏移/`effectiveNoteTimeMs` 用例；[SyncEngine.test.ets](products/default/src/test/SyncEngine.test.ets) 新增 `FakeMtimeRepoFs` 校验 `applyRepairs` 成功与静默失败分支。
  - [HomeNoteCards.ets](products/default/src/main/ets/view/design/HomeNoteCards.ets)：`HomeTimelineNoteRow` 新增容器宽度驱动的紧凑态（`.onAreaChange` 扣除多选框后 `< 320vp` 触发），隐藏重复标题前 2 字的 `36×42` 迷你封面、收紧间距/按钮并给徽章补 `textOverflow(Ellipsis)`，解决 `Mate X7` 展开窄左栏标题与 `Templates` 被挤成 `...`/`T` 的问题。
- **验证**：`devecocli check arkts` 0 错误、`default` 单测 **100/100** 通过、`devecocli build` 成功、`audit-guard` `FAIL=0`；四台模拟器全覆盖重装实测通过：`Mate X7`（`5561` 展开浅色）紧凑态完整显示 `会议纪要`/`待办清单`/`读书笔记`/`项目计划` 与 `Templates` 徽章及 `00:15`；`Mate 90 Pro`（`5555` 暗色，实测 `00:08`/`昨天`/`2025-05-10`/`2024-03-15`）、`Huawei_2in1_Foldable`（`5559` 自由窗口浅色）、`MatePad Pro 13`（`5557` 平板浅色）均保持原设计无回归。真机 `nova 14 Ultra` 仍待上线验证 `Documents/` 下 `uri utimes` 日志与远端 `mtime`。

## 近期变更（2026-12-25，服务卡片「待办事项」升级：+ 新增待办到今日日记与四尺寸 Ceramic Washi 美学）

- **方案**：HarmonyOS 桌面服务卡片不支持卡内弹键盘输入，按官方最佳实践实现：`+` 按钮通过 `postCardAction(router, { shortcutAction: 'quick_add_task' })` 拉起主应用轻量 `openCustomDialog` 自动聚焦输入框 → 写入当前仓库今日日记 `- [ ] xxx`（缺失则按仓库 `dailyNoteFolder` / `dailyNoteMonthlySubdir` 自动创建）→ 刷新索引 → `formProvider.updateForm` 即时推送更新至所有已添加桌面卡片。
- **改动**：
  - [FormTaskHelper.ets](products/default/src/main/ets/form/FormTaskHelper.ets)：新增 `appendTaskToDailyNote`、`normalizeDimension`、`shortSourceLabel`、`weekdayLabel`、`formatDailySummary` 纯函数。
  - 新增 [FormRefreshService.ets](products/default/src/main/ets/form/FormRefreshService.ets) 收敛 `FormCardData` 构建与 `active_form_ids` / `form_dim_<id>` 持久化（单一事实源）；[FormExtensionAbility.ets](products/default/src/main/ets/form/FormExtensionAbility.ets) 瘦身委托并补 `onRemoveForm` 清理。
  - 新增 [FormQuickAddService.ets](products/default/src/main/ets/form/FormQuickAddService.ets) 负责追加待办到今日日记、刷新索引并触发全量卡片刷新。
  - [FormCard.ets](products/default/src/main/ets/form/cards/FormCard.ets)：V1 `@Component` + `@LocalStorageProp` 全面适配 `1*2`/`2*2`/`2*4`/`4*4` 四尺寸 Ceramic Washi 视觉，零硬编码色值（全部复用 `app.color.*`），大触控热区圆环勾选与正文点击（`open_note`）分离。
  - 新增 [QuickAddTaskDialog.ets](products/default/src/main/ets/view/design/QuickAddTaskDialog.ets)，并在 [AbilityContextHolder.ets](products/default/src/main/ets/defaultability/AbilityContextHolder.ets)、[DefaultAbility.ets](products/default/src/main/ets/defaultability/DefaultAbility.ets)、[DesignIndex.ets](products/default/src/main/ets/pages/DesignIndex.ets)（**4754/4756 行**）完成 `quick_add_task` / `open_note` 最小接线。
  - [form_config.json](products/default/src/main/resources/base/profile/form_config.json)：修复卡片描述乱码为 `"今日日记与待办事项速览"`。
  - [AbilityHardening.test.ets](products/default/src/test/AbilityHardening.test.ets)：新增 `supports form card quick task append, dimensions, source label, and summary` 单测。
- **验证**：`devecocli check arkts` 0 错误、`default` 单测 **98/98** 通过、`devecocli build` 成功（`21s`）、`audit-guard` `FAIL=0`（仅存量大文件 WARN）。
- **模拟器实测与 4 项修复（2026-12-25，Mate 90 Pro `127.0.0.1:5555`）**：
  1. `1*2` 迷你卡文字裁切（`"今日待办"`→`"今日待"`、`"7 项未完成"`→`"7 项未完"`）→ 收紧间距并改为 `"待办"` / `"N 项"`。
  2. `4*4` 大卡底部 `"更新于 xx:xx"` 与第 6 条来源徽章重叠 → 列表上限由 7 条调为 5 条并补 `.clip(true)`，5 条满载实测零重叠。
  3. `Templates/` 占位符任务（`{{cursor}}`）泄漏至桌面卡片 → `FormTaskHelper.isTemplatePath` + `FormRefreshService` 过滤模板目录（补单测）。
  4. 今日日记已存在但仅含标题/待办时仍误显 `"今天还没有写日记"` → 区分 `dailyExists` 状态改为 `"今日日记已创建，点此记录想法"`。
  - **端到端复验**：四尺寸预览（`1*2`/`2*2`/`2*4`/`4*4`）全部无裁切无重叠；桌面添加 `4*4` 卡片后点击 `+ 新增待办` → 弹出 `新增今日待办` 并自动聚焦 → 提交 `FromWidgetBtn` → 回桌面卡片立即刷新为 `5` 条且显示 `今日日记` 徽章。
- **范围切换 + FormKit 回调解析与隐藏目录过滤（2026-12-25）**：
  - 点击卡片标题/范围区（四尺寸全部支持，`1*2`/`2*2` `今日`/`全库`，`2*4`/`4*4` `今日待办 ⇄`/`全库待办 ⇄`）直接通过 `postCardAction(message, { action: 'toggle_scope' })` 原地切换并持久化 `form_scope_<formId>`，无需拉起主应用。
  - 空态/缺省文案改为「今天没有待办事项」/「全库暂无待办事项」（有任务且无日记正文时显示「今日/全库共有 N 项待办事项」），不再提示「今天还没有写日记」。
  - **真机/模拟器深坑修复**：① HarmonyOS FormKit `onFormEvent` 回调 JSON 会在顶层末尾追加重复键 `"action":"message"` 覆盖 `action`，导致 `toggle_scope` 与 `toggle_task` 全部失效 → `FormTaskHelper.unwrapEvent` 优先读取 `parsed.params`；② `.history/` 历史快照文件被 RDB 查出导致重复待办且勾选被安全校验拦截 → `FormTaskHelper.isTemplatePath` 一并过滤隐藏目录（`.` 开头或 `/.`）。
  - **模拟器闭环复验（Mate 90 Pro `127.0.0.1:5555`）**：`今日待办 3` ⇄ `全库待办 5`（无 `.history` 重复）→ 桌面直接勾选 `TestCardTodo` 实时变为 `全库待办 4` → 切回 `今日待办` 勾选 `FromWidgetBtn` 实时显示「今天没有待办事项」（`0` 项）。`default` 单测 **98/98** 通过、`audit-guard` `FAIL=0`。
  - **手动刷新入口与定时周期优化（2026-12-25）**：`2*2`/`2*4`/`4*4` 卡片新增 `↻` 刷新按钮（发送 `action: 'refresh'` 走 `onFormEvent` 原地刷新；`1*2` 保持极简不拥挤）；`form_config.json` 的 `updateDuration` 由 `30`（15 小时）调整为 `2`（1 小时）。
  - **插入「待办事项」标题下 + `#task` 标签设置（2026-12-25）**：`FormTaskHelper.appendTaskToDailyNote` 优先定位今日日记中 `待办事项` 标题（`#`–`######`）并追加到该段末尾（不破坏后续章节），缺失时自动新建 `## 待办事项`；新增 `FormQuickTaskPrefs.ets` 与独立设置卡片 `QuickTaskTagSetting.ets`（放入「设置 → 编辑与新建」，默认 `#task`，支持自定义 / `#task` / `无标签` 切换并自动去重），三端 `string.json` 同步 5 键（516/516）。`default` 单测 **98/98** 通过、`Mate 90 Pro` 实测连续新增两条均准确落在 `## 待办事项` 下并自动附加 `#task`。
  - **精简 `4*4` 卡片（2026-12-25）**：移除中段摘要预览条，顶栏下方直接显示待办列表（上限提升至 6 条），模拟器实测界面更清爽利落。
  - **隔离卡片勾选与范围切换热区（2026-12-25）**：`layout2x2()` 原先将 `toggleScope()` 绑在整个顶栏 `Row`（包裹 `Blank()`/`↻`/`+`），改为仅绑定标题胶囊本身；`layout4x4()` 仅「今日待办 ⇄」标题行响应切换（不含副标题）；`taskRow` 勾选圆环热区扩大至 `30–34vp` 并加 `HitTestMode.Block` 阻止事件透传。`Mate 90 Pro` 实测点击勾选精确触发 `toggle_task` 回写完成。
  - **优化卡片首帧加载速度（2026-12-25）**：`onAddForm` 并行触发 `refreshForm(dim, today)` 与 `registerForm`（不再等待 `preferences.flush()` 阻塞首帧）；`refreshForm` 在同时传入 `dimOverride` 与 `scopeOverride` 时跳过 `preferences` 读取；`buildRealData` 移除已无消费方的 `dailyNoteCandidates` 循环与 `readNote()` 整文件读取。
  - **新增「卡片显示已完成待办」开关（2026-12-25）**：`FormTaskItem` 与 `BlockDao.findUncompletedTasks(..., includeCompleted)` 扩展支持按需返回已完成项（未完成排前）；`FormQuickTaskPrefs` 持久化 `quick_task_show_completed`（默认 `false`）；`QuickTaskTagSetting` 内置开关并切换即触发 `refreshAllForms`；开启时已完成项显示填充紫底 `✓` 圆环与删除线，`FormTaskHelper.applyFormTaskToggleAny` 支持双向勾选/取消勾选；三端 `string.json` 同步至 `518/518` 键。
  - **根治真机 `4*4` 卡片误退化成 `2*2` 布局（2026-12-25）**：`FormRefreshService.refreshForm` 不再在 `preferences` 缺失 `form_dim_<formId>` 时硬塞默认 `'2*2'`，仅在明确知道真实尺寸时才向 `FormBindingData` 下发 `dimension` 字段；`FormExtensionAbility.onUpdateForm` 同步透传 `DIMENSION_KEY`。
  - **修复跨进程 `preferences` 缓存导致全库勾选后跳回今日待办（2026-12-25）**：`FormRefreshService` 与 `FormQuickTaskPrefs` 统一新增 `getFreshPrefs()`（读取前调用 `preferences.removePreferencesFromCache`），确保主应用与独立 `:form` 进程共享的 `form_dim_*`/`form_scope_*`/`quick_task_*` 始终读取最新值。`Mate 90 Pro` 实测切至 `全库待办` 勾选完成后仍稳定停留在 `全库待办 2`。
  - **全仓审计加固（2026-12-25）**：① 将服务卡片偏好从 `onionnote_preferences` 彻底剥离到独立存储 **`onionnote_form_prefs`**（`FormRefreshService` + `FormQuickTaskPrefs` 读写全走 `getFreshPrefs()`），杜绝主应用 `VaultViewModel`/`SyncViewModel`/`NoteSortPrefs` 的 `flush()` 覆盖 `:form` 进程写入的卡片状态；② `FormExtensionAbility.handleToggleTask` 改为始终直接调用 `refreshForm(context, formId)` 立即刷新本卡片并自动补登记 `ensureFormRegistered`，再通过 `refreshAllForms(context, formId)` 刷新其他卡片，杜绝旧卡片因缺失于 `active_form_ids` 而勾选后不刷新的问题。
  - **修复 `Documents`/自选目录仓库快照备份与恢复失效（2026-12-25）**：`VaultManager.createBackup`/`restoreBackup` 原先在 `vault.rootPath.length === 0` 时直接返回空/失败（`userDir` 仓库只有 `rootUri`）；改为通过 `RepoFs` 暂存至沙箱临时目录后走 `zlib.compressFile`（跳过 `.history/`、`.trash/`），恢复时通过 `repo.writeBytes` 写回并重建索引（不清空用户目录）。`vault` 单测 **41/41**、`devecocli build` 成功。
  - **晚间批次：卡片滑动、Mermaid 布局、工具栏定制、下拉同步、配置随仓同步、云端时间显示与工作台通屏（2026-12-25）**：
    - **卡片待办纵向滑动**（`d3e2ee2`）：`MAX_CARD_TASKS` 提升至 `30`；`2*2`/`2*4`/`4*4` 待办列表改为纵向 `List` + `ListItem`（`scrollBar(Auto)`、`edgeEffect(Spring)`、`clip(true)`），不与桌面翻页冲突。
    - **Mermaid 流程图布局与渲染修复**（`7287627`）：修复纵向 `TD` 层间距误用 `nodeWidth` 导致 9 节点被撑至 ~2200vp、节点贴左对齐与并行节点重叠的根因；改用「`Canvas` 画连线/贝塞尔箭头 + 原生 ArkUI 组件画节点」自适应深浅色、CJK/ASCII 视觉宽度估算、外层横滑容器及 `@Monitor('source', 'rootNodeId')`。`markdown` 单测 **112/112** 通过。
    - **快捷工具栏定制（第一/二期）+ 代码块 `{ }` + `⋯` 上方托盘**（`dadb82a`）：新增 `EditorToolbarPrefs.ets`、`EditorToolbarSetting.ets`（设置 → 编辑与新建 → 快捷工具栏），支持 ↑/↓ 自定义顺序、显隐开关、主栏/菜单切换、点击频次静默统计与手动「按使用频率重排」；`↶`/`↷` 固定右侧；新增代码块 `{ }` 按钮（阅读态右上角一键复制）；修复 `linearGradient` 渐隐方向（`angle: 90`）；将 `⋯` 由会抢焦点收起键盘且向下弹出的 `.bindMenu()` 替换为工具栏上方不可聚焦的横向滚动托盘 `moreTray()`。
    - **笔记/收藏页下拉 WebDAV 同步**（`eff1099`）：新增浮空三态胶囊 `PullSyncIndicator.ets`（`↓ 下拉同步` / `↑ 松开立即同步` / `正在同步…` / `✓ 已同步`，含相对时间、450ms 防闪烁、1200ms 冷却、未配置 5s 冷却轻提示、失败提示、无障碍朗读），`Refresh` builder 留空防文字侵入标题栏，进入 `Done` 即启动 2 秒倒计时后淡出隐藏。
    - **非敏感配置项随仓持久化与 WebDAV 双向同步**（`a2dbb5d`）：新增 `AppSettingsBackup.ets`（`.onionnote/settings.json`），白名单同步排版/主题/排序/工具栏布局（剥离高频 `counts`）/目录设置/卡片待办设置；按 `vaultId` 隔离哈希与时间戳、严禁写入账号密码/URL/本地路径/卡片 ID、读写 `onionnote_form_prefs` 前清缓存、远端恢复后异步回调即时重载内存态与刷新卡片。
    - **云端时间同步与首页真实修改时间显示**（`becdfb9`、`068bc5d`）：提取 `SyncMtimeHelper.ets`，统一归一化毫秒/秒级远端 `mtime`；规划期仅收集 `plan.mtimeRepairs`（严格只读），推迟至 `persistSyncState()` 提交期执行并回读磁盘 `mtime` 更新基线，且仅在远端时间严格早于本地 >60s 时回写（防 WebDAV `PUT` 上传时间反向覆盖旧笔记）；`HomeNoteCards.ets` 全部 5 种卡片优先展示真实 `mtime`（无则回退 `openedAt`），跨年日期显示完整 `YYYY-MM-DD`。`default` 单测 **99/99** 通过。
    - **工作台查看/编辑页底部通屏修复**（`2e1025c`）：移除 `WorkspaceView.ets` 最外层硬编码 `.padding({ bottom: this.bottomInset })`，让阅读、编辑、分栏、外部预览与侧栏均延展至屏幕最底端；`editFab` 与键盘收起态 `EditorToolbar` 按 `bottomInset` 单独避让系统手势条（键盘弹出态零重复留白）。
  - **视觉极端测试 4 项修复（2026-12-25，Mate 90 Pro + 临时 WebDAV 实拍复验）**：
    - **下拉同步胶囊停留期零遮挡**：`PullSyncIndicator.ets` 新增 `@Event onDwellChange`（带 `dwellEmitted` 守卫，升级 `design_surface_solid` + `design_shadow`）；`DesignIndex.ets`（净增 0 行，`4756/4756`）在 `Done` 2 秒停留态通过 `animateTo`（180ms EaseOut）平滑将 `Refresh` 内层 `Column` 下移 `40vp`（不干扰 `Drag/OverDrag` 原生下拉与 `Repeat.virtualScroll` 布局），胶囊与 `排序` 栏上下各留 6vp 间距。
    - **隐藏目录彻底退出笔记列表与索引**：`VaultPath.ets` 新增 `isHiddenPath()` 单点判定（`.history/`、`.trash/`、`.obsidian/`、`.onionnote/` 及嵌套 `.` 段）；在 `VaultManager.listVaultFiles`、`listTemplates`、`scanVault` 与 `VaultViewModel.syncIndex`（含历史误索引幽灵行自动清理）统一过滤。刻意保留 `RepoFs.listFilesRecursive` 原始遍历，确保本地 zip 备份保留 `.onionnote/`、`.obsidian/` 配置且 `trashFolder` 完整删净目录。首页计数由 24 降至 14，滚底零 `.history/` 残留。
    - **Mermaid 跑道形节点解析修复**：`MermaidFlow.ets` 在 `edge`/`single` 正则中将 `\(\[[^\]]*\]\)` 置于 `\([^\)]*\)` 之前，并在 `labelOf()` 中优先剥离 `([` / `])` 与外层成对引号，同时兼容含圆括号文本（如 `(["阶段 (v1)"])`）与内层引号。
    - **「快捷工具栏」设置入口卡片视觉统一**：`EditorToolbarSetting.ets` 入口行统一补齐 `padding(16)`、`margin({ top: 10 })`、`borderRadius(20)`、`design_surface_solid` + `1px design_stroke` 圆角卡片容器与 `15fp Medium` / `12fp` 字阶，与上下卡片风格一致。
    - **验证**：`markdown` 单测 **113/113**、`vault` 单测 **42/42**、`devecocli build` 成功、`audit-guard` `FAIL=0, WARN=1`、`Mate 90 Pro` 四项实拍复验全部通过。

## 近期变更（2026-12-24，v1.6.9 小版本发布）

- **发布范围**：将 `v1.6.8`（`1000810`）后至 `f7d880b` 的 18 个提交以 `v1.6.9`（`versionCode: 1000811`、`buildVersion: "24"`）发布——含 userDir 自选目录仓库与 `RepoFs` 全量收口（原子写/安全删除/真实路径读写/位置展示）、笔记与搜索全选批量移动、`RichEditor` 重入栈溢出根治、默认「最近修改」排序与双向持久化（#13）、抽屉过冲冻结与窄屏侧栏越界修复、同步网络错误可诊断化（#12）、DB 迁移失败不抬升 `user_version` 与升级数据风险加固、两轮全仓 review 遗留项清理（`c3d2a27`/`1eec8b1`）。
- **发布前检查**：`audit-guard` `FAIL=0`（仅存量大文件 WARN）；四模块单测 **248/248** 通过（`common` 1/1、`markdown` 109/109、`vault` 41/41、`default` 97/97）；`devecocli build` debug 成功（`13 s 114 ms`）；Mate 90 Pro 模拟器（`127.0.0.1:5555`）覆盖安装启动后进程存活、无新增 faultlog。
- **构建与签名**：`devecocli build --build-mode release --assemble-type assembleApp` 成功（`18 s 193 ms`），产出未签名 `onionnote-1.6.9-unsigned.hap`（`2437638` 字节，`module.json` 校验 `1.6.9` / `1000811` / `com.mrsong.onionnote`，包内仅 module 资源与 abc，零敏感文件）与 `onionnote-default-unsigned.app`（`1165119` 字节）；经 `hap-sign-tool sign-app`（`SHA256withECDSA` / `releaseKey`）签出 `build/outputs/default/onionnote-1.6.9-release-signed.app`（`1179884` 字节），`verify-app` 与 `verify-profile` 通过（`type=release`、`app-distribution-type=app_gallery`、`bundle-name=com.mrsong.onionnote`）；已还原生成 `BuildProfile.ets`。GitHub Release 仅附未签名 `.hap`。
- **已知限制**：真机（nova 14 Ultra）当前安装包 `appIdentifier=6918748760423330061` 与本机 debug/release 签名材料（`6917622074505882182`）不一致，无法覆盖安装保数据（`9568332`）；AGC 发布签名包侧载报 `9568322 not trusted app source`，如需真机验证须走应用市场邀请测试或卸载后装 debug 包。

## 近期变更（2026-12-24，Issue #12 跟进：同步网络类失败给出可定位原因）

- **背景（Issue #12）**：用户手机开启代理后同步偶发"无报错但未更新"，维护者回复要求补提示方便排障。本轮把网络异常从"原始 netstack 英文/空提示"升级为统一可读原因。
- **修复**：
  - [WebDavProtocol.ets](features/sync/src/main/ets/provider/WebDavProtocol.ets)：新增 `networkErrorHint`/`describeNetworkError`/`isTransientNetworkCode`/`isNonRetryableNetworkCode`，覆盖 2300005/6/7/8/18/28/52/55/56/58/60/77/94/997/998，统一文案「网络错误：原因(错误码) [阶段]；原始信息」，并明确提示检查系统代理/VPN；证书、URL、明文 HTTP 拦截类不再无意义重试。`destinationPathOf` 纯函数由 provider 提取至此。
  - [WebDavProvider.ets](features/sync/src/main/ets/provider/WebDavProvider.ets)（**1155/1155 行，净增 0**）：普通请求与流式下载失败都先判定网络错误码，可重试的指数退避，不可重试/重试耗尽的抛出带原因文案。
  - [SyncErrorPolicy.ets](features/sync/src/main/ets/engine/SyncErrorPolicy.ets)：`isFatalSyncError` 纳入「网络错误」——首条连接失败即中止整轮，只展示一条明确原因，避免逐文件失败刷 N 条噪音。
  - [SyncViewModel.ets](products/default/src/main/ets/viewmodel/SyncViewModel.ets)：仓库目录不可用、未配置服务器地址等"同步未执行"场景写回 FAILED 状态并在手动触发时弹窗说明，不再静默返回。
  - 三 locale 同步新增 `sync_error_no_location`/`sync_error_not_configured` 并扩写 `sync_problem_hint`（代理/VPN 与错误码排查指引）。
- **验证**：`devecocli check arkts` 7 文件 0 错误、`default` 单测 **97/97**（新增网络错误文案/重试分类/MOVE Destination 用例）、`devecocli build` 成功（`6.7s`）、`audit-guard` `FAIL=0`、locale parity 511 键三端一致。

## 近期变更（2026-12-24，修复云测窄屏侧栏 FileTreeView 越界截断）

- **根因（修正此前对云测坐标的误判）**：华为云测 Mate 60 Pro（`1260×2720`，`3.25px/vp`）3 条 `[List]` 告警 `[0, 305, 975, 2811]` / `[0, 502, 975, 3008]` 实为 **`WorkspaceView.ets` 窄屏 `SideBarContainer`（`sideBarWidth(300)` × `3.25 = 975px`）** 中的真实溢出：`notesHeader()`（`305px`）与可选 `bookmarkSection()`（`+197px`）下方放置了未加 `.layoutWeight(1)` 的 `FileTreeView`（其根 `List` 写了 `.height('100%')`），导致 `List` 底边超出屏高 `2720` 达 `91px`（无收藏）/ `288px`（有收藏）。
- **修复与取舍**：
  - [WorkspaceView.ets](products/default/src/main/ets/view/design/WorkspaceView.ets)（`1864/1864` 行，净增 0 行）：给 `FileTreeView` 补 `.layoutWeight(1)`，使内部 `List` 严格填满扣除顶栏与收藏后的剩余视口高度。
  - 云测第 4 条 `[Swiper]` 缺少边界回弹警告**有意保持 `.effectMode(EdgeEffect.None)`**：改回 `Spring` 会重新引入 `1be34f9` 刚根治的「抽屉右滑过冲冻结」真实 Bug。
- **验证**：`devecocli check arkts`（0 错误）、`devecocli build` 成功（`6.2s`）、`audit-guard` `FAIL=0`。

## 近期变更（2026-12-24，根治抽屉返回后笔记目录偶发未居中）

- **根因（Mate 90 Pro 模拟器 100% 复现）**：外层主 `Swiper` 漏写 `.effectMode(EdgeEffect.None)`（内层 `filesSegment` Swiper 已写）。右滑展开左侧抽屉时，`drawer_open_pan` 并发手势与主 `Swiper` 同时消费右滑，`Swiper` 第 0 页被拉入右边界弹簧过冲态；随后 `showFolderDrawer = true` 触发 `.disableSwipe(true)` 将过冲偏移冻结在屏幕上（底栏在 `Swiper` 外纹丝不动，唯独 `filesPage()` 右偏 ~18vp 裁切右侧「文件名」「选择」「列表」图标），需再点/滑一次才解除冻结归位。
- **修复**：
  - [DesignIndex.ets](products/default/src/main/ets/pages/DesignIndex.ets)（**4730/4756 行**，净减 21 行）：① 外层主 `Swiper` 补 `.effectMode(EdgeEffect.None)`；② 按红线 2 将 `.shadow` 与 `.clip`/`.borderRadius` 拆至外/内双层 `Stack`；③ 遮罩 `onActionCancel` 改为按 `this.showFolderDrawer` 恢复目标态；④ `openFolderDrawer`/`closeFolderDrawer` 的 `animateTo` 增加 `onFinish` 终态兜底归零。
  - 新增 [DrawerGestureHelper.ets](products/default/src/main/ets/viewmodel/DrawerGestureHelper.ets) 单源收敛横向主导判定（`|offsetX| > |offsetY| * 1.2`）、开/关夹紧、吸附阈值与位移/进度。
  - [AbilityHardening.test.ets](products/default/src/test/AbilityHardening.test.ets)：补充 `guards folder drawer horizontal dominance, clamping, thresholds, and progress` 单测。
- **验证**：`devecocli check arkts`（3 文件 0 错误）、`default` 单测 **91/91** 通过、`devecocli build` 成功（`6.5s`）、Mate 90 Pro（`127.0.0.1:5555`）前后对比截图确认右滑打开→左滑关闭与斜滑滚列表均像素级居中、零崩溃。

## 近期变更（2026-12-24，修复 Issue #13：笔记列表默认按最近修改排序、双向切换与持久化）

- **背景（Issue #13）**：`DesignIndex.ets` 原 `filesSortMode` 为纯内存字段且默认 `0`（原顺序/最后打开），退出重进即丢失，导致外部 WebDAV 同步日记库打开后当天新笔记不在顶部。
- **修复**：
  - 新增 [NoteSortPrefs.ets](products/default/src/main/ets/viewmodel/NoteSortPrefs.ets)：复用 `onionnote_preferences` 的 `files_sort_mode`（出厂默认 `MTIME_DESC = 1`），向后兼容扩展双向档位（`0` 默认、`1` 时间↓、`3` 时间↑、`2` 文件名↑ A→Z、`4` 文件名↓ Z→A）；收敛 `normalize()`、`nextMode()`、`isChipSelected()`、`directionArrow()`、`compareMtime()`、`compareName()` 单一事实源纯函数与 `writeGeneration` 代际防覆盖。
  - [DesignIndex.ets](products/default/src/main/ets/pages/DesignIndex.ets)（**4751/4756 行**，低于棘轮基线）：默认 `MTIME_DESC`、启动异步加载恢复、选中「最近修改」/「文件名」显示紧凑 `↓`/`↑` 指示符、再次点击原地翻转升降序并立即持久化；`sortNoteList()` 委托 `NoteSortPrefs` 比较器。
  - [AbilityHardening.test.ets](products/default/src/test/AbilityHardening.test.ets)：补充 `0/1/2/3/4` 规范化、双向翻转状态机、方向箭头、比较器与代际令牌单测。
- **验证**：`devecocli check arkts`（3 文件 0 错误）、`default` 单测 **90/90** 通过、`devecocli build` 成功（`7.3s`）、Mate 90 Pro 模拟器（`127.0.0.1:5555`）实测单行对齐无折行及 `1 → 3 → 重启仍 3 → 2 → 4 → 重启仍 4 → 1` 全链路通过。
- **推送前全量回归与真机验收（2026-12-24）**：**nova 14 真机**实测用户自选 `Download` 目录建库可用、重启后权限恢复仍可用；四模块全量单测 **241/241** 通过（`common` 1/1、`markdown` 109/109、`vault` 41/41、`default` 90/90）；三台模拟器（`5555` Mate 90 Pro、`5557` MatePad Pro 13、`5559` Huawei_2in1_Foldable）安装启动零应用崩溃（`5555` 仅 1 条 Asset 未存密码 `NotFound` 日志）。

## 近期变更（2026-12-24，第二次全仓 review：异步拒绝兜底 / 僵尸工厂 / 授权持久化留痕）

- **review 范围**：`8d2e8ec`（第四轮复盘）之后 28 个提交逐条对照红线 1–20 复查（含 12-24 新增的 Issue #13 排序、抽屉手势状态机、云测侧栏修复与我此前 5 个修复提交）。正向结论：`NoteSortPrefs`/`DrawerGestureHelper` 均以纯函数收敛并有 `AbilityHardening` 单测（排序 +52 行、抽屉 +32 行）；ForEach 键已含 `filesSortMode` 等变更字段；Swiper 用 `loop(false) + effectMode(None)` 去过冲而列表保留 Spring；新增代码零 `any`/零非法 `as`/零硬编码色值；locale parity 507 键、门禁 12/15/16 全 PASS。
- **修复 1（异步拒绝）**：`readText` 改为「IO 失败抛出」后，`DesignIndex.openWorkspace` 里 `this.vm.openNote(openPath)` 属 fire-and-forget，会变成未处理 Promise 拒绝且工作台已压栈却无内容。补 `.catch` + warn（其余入口 `WorkspaceView`/`TemplateSheet` 本来就有 catch）。
- **修复 2（僵尸 API）**：删除零调用的 `RepoFsFactory.fromUriOrPath`（36d8a6a 引入后从未被使用，仓库一律经 `forVault` 由持久化字段构造）。
- **修复 3（授权持久化留痕）**：`PublicVaultCreator.createCustom` 原先忽略 `persistUri` 的返回值——持久化失败时本次会话仍可用、重启后仓库变「不可用」，用户侧表现为"笔记突然全没了"。现使用返回值并 `LOG.warn` 明确记录（便于定位此类反馈），行为仍不中止创建。
- **验证**：`devecocli check arkts` 0 错误；四模块单测 **242/242**（common 1 + markdown 109 + vault 41 + default 91）；`devecocli build` SUCCESSFUL；`audit-guard` FAIL=0（`DesignIndex.ets` 4734/4756 棘轮内）。
- **遗留建议（本轮已全部处理）**：① 排序方向字形 `↓/↑` 从代码字面量改为资源键 `sort_dir_desc|sort_dir_asc`（三 locale 同步），`NoteSortPrefs.directionArrow` 改为返回语义的 `directionIndicator`（`DIR_NONE/DIR_DESC/DIR_ASC`）；② `NoteSortPrefs.save` 落盘失败补 `LOG.warn`（内存态仍生效，只影响下次启动初值）；③ `scanVault` 仓库根不可用时返回 `0`（不再用 `-1` 哨兵）并在 JSDoc 注明"跳过扫描、索引保持"。
- **review 追加修复**：④ `adoptFolderUriVault` 增加同一 `rootUri` 已纳管时复用既有仓库（防两个仓库索引同一批文件导致重复笔记/双写），并在 `scanVault` 失败时回滚库记录（防「存在但永远空」的僵尸仓库）；⑤ `FileHistory.read` 单条快照不可读时降级为空串 + warn，历史面板不因一条快照失败整体报错。

## 近期变更（2026-12-24，复盘后修复：门禁 12 区间化 / UriRepoFs 原子写 / 僵尸 API / 单测 / 色板门禁）

- **复盘范围与结论**：对第四轮复盘（`8d2e8ec`）之后 18 个提交逐条对照红线 1–20 审查。正向兑现已确认：Release 提交纯版本（红线 14）、SSOT 真收口（红线 11/18，`isDailyNotePath`/`matchListMarker` 均单源）、新增代码零 `any`/零非法 `as`、locale parity 全绿。以下为发现项与修复。
- **门禁 12 盲区修复（红线 17 加固）**：原实现只用 `git log -1` 取最新提交小时，`c1e6527`（12-24 00:08）被次日上午 `1f12437` 掩盖而 PASS。改为扫描最近 30 天全部源码提交（`products/features/common`），任何 00:00–06:59 提交若无同日或更晚的 DEVELOPMENT.md 小节即 WARN。
- **`UriRepoFs` 原子写**：`writeText/writeBytes` 原为 TRUNC 原地直写，userDir 仓库写盘中断会留下截断笔记（与 `SandboxRepoFs` 的 temp+rename 语义不一致，也违背 TASKS 已声明的降级方案）。新增 `writeAtomic()`：先写同目录 `<target>.tmp` → `renameSync` 覆盖；rename 不可用时降级 `copyFileSync` 后清理临时文件。
- **RepoFs `readText` 契约统一**：基类补注释明确「文件不存在或读取失败一律返回空串 + warn，不抛异常」；`SandboxRepoFs.readText` 由裸 `accessSync`（可能抛 13900002）改为 try 包裹 + warn，`UriRepoFs.readText` 失败补 warn 日志，两实现失败语义对齐。
- **僵尸代码清理（红线 4）**：
  - 删除零调用的 `VaultManager.attachVaultFromFolderUri`（与 `createVaultFromFolderUri` 完全同体）。
  - `PublicVaultCreator.revokeCustom` 原本零调用（持久化授权会累积），现接入 `VaultManagerSheet.deleteVault`：删除 userDir 仓库后按 `rootUri` 撤销持久化授权。
  - `MultiSelectActions.toggleAll`（纯转发 `SelectionUtil.selectAll`）删除，`DesignIndex` 两处调用点直接使用 `SelectionUtil.selectAll`。
  - `UriRepoFs.listNames` 删除已知必然失败的 uri 回退分支（`listFileSync` 不接受 uri），空目录不再误打告警。
- **删除 userDir 仓库不触碰用户文件（数据安全）**：`VaultManager.deleteVault` 仅对非 userDir 仓库删除磁盘目录（原实现以空 `rootPath` 调 `removeDirectory`，一旦 rootPath 被回填即会清空用户真实目录，属数据销毁地雷）；`removeDirectory` 增加空路径短路；确认弹窗对 userDir 改用新文案 `dialog_delete_vault_msg_custom`（三 locale 同步：「仅从应用中移除，不删除你设备上的文件」）。
- **门禁 16（新增，FAIL）DesignPalette 色值对等**：`DesignPalette` 为 Canvas/RichEditor 硬编码了 5 组 hex 兜底（`#F5EFEA/#1D1B18` 等），与 `resources/{base,dark}/element/color.json` 人工同步、编译器不可见。新增门禁静态比对 10 个色值，漂移即 FAIL（红线 2「颜色禁硬编码」+ 红线 11 单源）。
- **单测补齐（红线 12 / 业务改动须配测试）**：新增 `splitsMixedOrderedUnorderedListAtSameIndent`（覆盖 `c35cd82` 混排列表拆分行为与嵌套不误拆）、`stripsEscapeSegmentsBeforeBuildingRepoPaths`（`..`/绝对路径归一化与 `RepoUri.join` 不产生越根路径）。
- **`WysiwygEditorEngine` 事务守卫覆盖分类结论（红线 18 分类记录）**：`programmaticDepth` 仅包裹 5 处触发链同步改写点（`applyInlineTrigger`/`applyBlockTrigger`/`tryFinalizeWikiAround`/`tryLiveAutoPairWiki` 等），即崩溃路径上的全部**同帧同步改写**；其余约 85 处 `richController.*` 变更属「先设 `expectedProgrammaticText` 再变更」形态，重入时由 `handleDidChange` 的 expected 护盾提前返回（`WysiwygEditorEngine.ets:815-838`），故无需重复包裹。今后新增「无 expected 护盾的同步改写」必须先包 `runProgrammaticMutation`。
- **文档与流程**：AGENTS.md 设备映射指引改为 `netstat -ano` PID × `Emulator.exe -hvd` 实证法（本轮实测 `devecocli emulator list` 的 Name↔Serial 配对错误：真实为 5555=Mate 90 Pro、5557=Mate X7、5559=2in1 折叠、5563=MateBook Pro）。
- **仓库管理页位置展示（用户反馈）**：沙箱/公共目录仓库显示绝对路径，用户自选目录仓库 `rootPath` 为空导致位置一栏空白。新增 `RepoUri.displayPath(uri)`（去 `file://` 前缀 + 百分号解码，单源供 UI 使用），仓库卡改为 `rootPath || displayPath(rootUri)`；同时修正 `SyncSettingsSheet` 的「立即同步」守卫——原以 `rootPath.length === 0` 拦截，会把 userDir 仓库误判为「无仓库」，改为 `rootPath` 与 `rootUri` 均为空才拦截（SyncEngine 已全量走 RepoFs）。
- **低版本升级兼容性审查（用户关切：文件 IO 改造是否影响老用户）**：
  - **DB 迁移**：v9 仅对 `vault` 表 `ALTER ADD COLUMN location_type DEFAULT 'sandbox' / root_uri DEFAULT ''`（try/catch 幂等），旧行读回即 `sandbox` → `RepoFsFactory` 落到 `SandboxRepoFs(rootPath)`，行为与改造前一致；`note/block/tag/prop/sync_state` 表结构未动，无重扫副作用。
  - **迁移实测（2026-12-24，模拟器实证）**：把 5555 上 `onionnote.db` 头 offset 60 的 `user_version` 手工改回 8 后启动应用，hilog 输出 `vault location_type column already exists or alter failed` → `schema migrated to 9`；`sqlite3` 直查确认 `PRAGMA user_version = 9` 且 6 个历史仓库行均为 `location_type=sandbox / root_uri=''`。注意 RDB 走 WAL，`user_version` 先落 WAL，直接读主库文件头可能仍读到旧值，查询请用 `sqlite3`（读穿 WAL）。
  - **迁移失败自愈**：原实现 ALTER 失败也会把 `user_version` 抬到 9，列缺失将导致 `SELECT location_type` 永久失败且无法自愈。`DbHelper.init` 现增加探测 `SELECT location_type, root_uri FROM vault LIMIT 0`，探测失败则不抬版本并 `LOG.error`，下次启动重试迁移。
  - **磁盘布局**：收藏 `.onionnote/bookmarks.json`、模板设置、历史快照 `FileHistory.DIR`、`.trash/`、`conflicts/` 相对路径常量均未变，老用户已有文件原地可读。
  - **写入语义**：沙箱 `writeText` 仍为 temp+rename 原子写；同步拉取的 `utimes`（远端 mtime 回写）保留，不会因 mtime 丢失产生重复上传。
  - **修复的两处老用户风险**：① `readText` 曾统一成「失败也返回空串」，读失败会在自动保存时把空内容写回覆盖原笔记——已改回「文件不存在 → ''；其余 IO 失败 warn 后抛出」，`UriRepoFs` 仅对 13900002（No such file）返回空串，两实现契约一致且保留既有异常语义；② `scanVault` 原先「先清空索引再列目录」，列目录静默失败（userDir 授权失效/磁盘摘除，`UriRepoFs.list` 返回空数组）会误清整个仓库索引——改为先 `rootAvailable()` 门控（不可用跳过并 warn）且列表取回后才 `removeByVault`。
  - **其余确认无影响**：`deleteVault` 仅对非 userDir 删除磁盘目录（老用户仓库均为 sandbox，行为不变）；`FileHistory` 对 userDir 禁用（只影响新建自选目录仓库）；`RepoFsFactory.forVault` 每次操作新建实例，沙箱实现无额外 IO。
- **验证**（低版本兼容补充）：`devecocli check arkts` 0 错误；vault 单测 41/41；`devecocli build` BUILD SUCCESSFUL；`audit-guard` FAIL=0；5555（Mate 90 Pro）以 `install -r` 覆盖升级既有数据库与旧仓库后启动正常，笔记列表与仓库管理页路径显示正常。

## 近期变更（2026-12-24，修复用户自选目录仓库无法列出/新建笔记与文件夹）

- **现象（真机用户自选目录仓库）**：新建/纳管自选目录后，笔记列表空白；点 FAB「+」新建笔记无反应；左侧抽屉「新建文件夹」提示已添加但列表不显示（磁盘上目录确已创建），无法创建笔记。
- **根因**：`UriRepoFs.list/listFilesRecursive` 直接把目录 **uri** 传给 `fileIo.listFileSync`，而官方契约该接口 `path` 参数为**沙箱路径**（`@ohos.file.fs` 文档：`path - Application sandbox path of the directory`）。于是 `buildTree/scanVault` 永远列出空，文件树/笔记列表为空；写盘（openSync(uri)/mkdir(uri)）本身可用，故出现「磁盘有、界面无」与「+ 无反应（随后 openWorkspace 面对空树）」的一致症状。
- **修复**：[RepoFs.ets](features/vault/src/main/ets/manager/RepoFs.ets) 的 `UriRepoFs` 改为「真实路径优先、uri 回退」：构造时用 `fileUri.FileUri(rootUri).path` 解析真实路径并探测可访问性；`list` 用 `listFileSync(真实路径)`（回退 uri），`stat/readText/exists/writeText/writeBytes/mkdir/remove/rename/copy/openRead/openWrite` 均「路径优先、uri 回退」，`locate` 返回真实路径（供 `fileIo.hash`/WebDAV 读取）。
- **验证**：`devecocli build` BUILD SUCCESSFUL；`audit-guard` FAIL=0；三端（5555/5557/5561）装机启动无崩溃。**待用户在其自选目录场景复测**（模拟器无 userDir 仓库，无法端到端复现）。

## 近期变更（2026-12-23，RepoFs 全量收口 + 用户自选目录（一期多选/二期 RepoFs））

- **数据层**：`DbHelper` v8→v9，`vault` 表新增 `location_type`/`root_uri`（旧库 `ALTER` 回填 `sandbox`/空串，行为不变）；`VaultDao.insert/list` 读写新列。`VaultInfo` 复用既有 `locationType`/`rootUri`。
- **rootPath 消费点全量收口 RepoFs（二期 2.2）**：`BookmarkStorage`（read/readObsidianFallback 同步、write 改 async）、`TemplateStorage`（resolve 同步、write async）、`FileHistory`（snapshot/list/read/rollback/remove 全走 RepoFs 文本读写）签名改吃 `VaultInfo` 内部按 `locationType/rootUri` 构造 RepoFs；`SyncViewModel` 冲突 diff/keepLocal/useRemote 由 `${rootPath}/...` 绝对路径 fileIo 改为 `repo.exists/readText/writeText/copy/remove`；`VaultManager.listVaults/listMissingVaults` 改用 `repo.rootAvailable()`；`exportVault` 对空 `rootPath`（userDir）显式抛错降级。
- **用户自选目录创建（二期 2.3）**：`VaultManager.createVaultFromFolderUri/attachVaultFromFolderUri`（`rootPath=''`、`rootUri=picked uri`、`locationType='userDir'`，即目录为仓库根，立即 `scanVault`）；`PublicVaultCreator` 增 `CUSTOM=2`、`isCustomSupported`、`pickFolder`（`DocumentViewPicker` + `DocumentSelectMode.FOLDER`）、`persistPermission/activatePermission/revokePermission`（`fileShare`）、`createCustom`、启动 `ensureStoredVaultAccess`（激活持久化 uri + Documents 兜底）；`create()` 的 `kind` 参数改 number 避免 `as`。
- **UI/权限/文案**：`module.json5` 声明 `ohos.permission.FILE_ACCESS_PERSIST`；`DialogHost` 增「自选目录」chip（`isCustomSupported` 门控）；`DesignIndex` 建库分支由 `===DOCUMENTS` 泛化为 `!==SANDBOX` 传 `request.location`（净减 1 行，4754/4756 棘轮内）；三 locale 增 `vault_location_custom`。
- **验证**：`devecocli build` BUILD SUCCESSFUL；`audit-guard` FAIL=0；2in1 5555 装机启动、旧库 v9 迁移、首页渲染正常、收藏经 RepoFs 读取（收藏 5）无崩溃。**待办**：系统 picker 的 CUSTOM 端到端与三端布局冒烟需手动真机验证；userDir 仓库 ZIP 导出/备份暂不支持（已降级）。

## 近期变更（2026-12-23，修复 WysiwygEditorEngine 同步重入栈溢出崩溃）

- **根因（nova 12 Pro v1.6.7 两份 `jscrash` 日志，同 Fingerprint `da207526...11e0`，15s 内连续复现两次）**：`RichEditor` native 层（`libarkui_richeditor.z.so`）会在 `deleteSpans` / `addTextSpan` 内部**同步重入**回调 `onSelectionChange` / `onDidChange`。在 `applyInlineTrigger` 调用 `addTextSpan(trig.text, ...)` 瞬间，尾部字符 `trailingChar` 尚未插入且 `prevPlainText` 仍为改写前旧值，`handleDidChange` 拼出的 `newText !== expectedProgrammaticText`，于是清空护盾并继续执行 `tryLiveMarkdownTriggers`。同时 `#tag `（标签 + 空格）经 `matchTrailingTag` 替换后纯文本仍为 `#tag `（幂等文本不动点），导致 100% 必现的 `addTextSpan → onDidChange → handleDidChange → tryLiveMarkdownTriggers → applyInlineTrigger` 无限同步递归与 `RangeError: Stack overflow!`（栈顶恰好爆在 `dispatchCompletion → updateWysiwygCompletion` 的 `stateMgmt` 代理读取处）。
- **修复**：
  - [WysiwygEditorEngine.ets](products/default/src/main/ets/view/design/WysiwygEditorEngine.ets)（`3730/3748` 行）：引入引用计数事务守卫 `programmaticDepth`、`isInProgrammaticMutation()` 与 `runProgrammaticMutation(fn)`（`try/finally` 防异常锁死、支持嵌套）；在 `handleDidChange`（置于 `pendingTextMutation = false` 之前）与 `handleSelectionChange` 入口拦截 `programmaticDepth > 0`；包裹 `applyInlineTrigger`、`applyBlockTrigger`、`tryFinalizeWikiAround`、`tryLiveAutoPairWiki` 四处同步改写点。未添加 `try-catch` 吞 `RangeError` 或魔法递归深度上限。
  - [WysiwygEditor.ets](products/default/src/main/ets/view/design/WysiwygEditor.ets)：`onDidChange` / `onSelectionChange` 在 `isInProgrammaticMutation()` 时直接返回，避免无谓调用 `dispatchCompletion(null)` 与误关双链补全弹窗。
  - [LocalUnit.test.ets](features/markdown/src/test/LocalUnit.test.ets)：新增 `matchesInlineTriggersWithoutLoopingOnSimpleReplacement`（含 `#tag ` 纯文本不动点断言）与 `terminatesRepeatedInlineTriggerMatchingOnNestedDelimiters`。
- **验证**：`devecocli check arkts`（3 文件 0 错误）、`markdown` 单测 **108/108** 通过、`devecocli build` 成功（`15 s 612 ms`）、`audit-guard` 中 `WysiwygEditorEngine.ets` `3730/3748` 通过（其余 3 项 FAIL 均来自工作区并行的另一未提交任务）。

## 近期变更（2026-12-22，v1.6.8 小版本发布）

- **发布范围**：将 `v1.6.7`（`1000809`）后至 `d3525a5` 的全部变更以 `v1.6.8`（`versionCode: 1000810`、`buildVersion: "23"`）发布——含修复 HarmonyOS 6.1 平板竖/横屏误触发 2in1 三键避让导致顶栏操作按钮与编辑 FAB 消失（`8b176fe`）、领域/解析/路径/桌面态单一事实源收敛（`9cd3b7a`）、沉浸顶栏/断点/色板兜底/菜单图标单一事实源收敛与单测回归（`d3525a5`）。
- **构建与校验**：`devecocli build` 成功（`20 s 632 ms`）、四模块单测 **233/233** 通过（`common` 1/1、`markdown` 106/106、`vault` 37/37、`default` 89/89）；已覆盖安装并拉起模拟器 `5559`/`5557` 与 **nova 14 Ultra 真机**（`versionName=1.6.8` / `versionCode=1000810`，零应用崩溃与 `Material inactive` 告警）。导出未签名 `onionnote-1.6.8-unsigned.hap`（`5831626` 字节，`module.json` 校验 `1.6.8` / `1000810`、`com.mrsong.onionnote`，零敏感文件）；`assembleApp -p buildMode=release`（`31 s 751 ms`）产出 `onionnote-default-unsigned.app`（`1142147` 字节），经 `hap-sign-tool sign-app`（`SHA256withECDSA` / `releaseKey`）签出 `build/outputs/default/onionnote-1.6.8-release-signed.app`（`1156912` 字节）。`verify-app` 与 `verify-profile` 通过（`type=release`、`app-distribution-type=app_gallery`、`bundle-name=com.mrsong.onionnote`、`allowed-acls=[ohos.permission.READ_WRITE_DOCUMENTS_DIRECTORY]`），`pack.info` 确认 `1.6.8` / `1000810` / `build 23`；已还原生成 `BuildProfile.ets`。GitHub Release 仅附未签名 `.hap`。

## 近期变更（2026-12-22，全仓 10 项单一事实源（SSOT）收敛与回归测试）

- **反向推演后保留的克制边界（未过度抽象）**：① `ShareExtensionAbility` 仍保留对 `.txt/.html/.org` 等非 md 分享后缀的额外剥离（仅复用 `SyncFileFilter.stripMarkdownExtension`）；② 三处笔记操作菜单因动作集与回调确有差异，只收敛图标常量 `NoteMenuIcons` 而不强并巨型 Builder；③ `MdWebFallback` 运行在独立 ArkWeb HTML 沙箱内，保留自包含 CSS `@media` 深浅色；④ `ConflictResolver` 仅复用 `SyncPathGuard.isHiddenName()` 而未误用会过滤 `conflicts` 目录名的 `isIgnoredDirName()`。
- **10 项收口明细**：
  1. **标签触发单源**：`WysiwygTriggers.matchTrailingTag()` 改为调用 `TagRules.isTagBody()`，与阅读态 `InlineParser` 对齐（拒绝全角标点/色值/纯数字）。
  2. **列表标记单源**：`BlockParser.matchListMarker()` 开放为 `public static`，`SourceFormatActions.indentSelection()` 直接复用（保留 `[ \t]` 前导剥离语义）。
  3. **Markdown 扩展名剥离单源**：`SyncFileFilter` 新增 `MARKDOWN_EXTENSIONS` 与 `stripMarkdownExtension()`；`noteTitleFromPath()`、`VaultViewModel`（2 处）、`ShareExtensionAbility` 统一复用，支持 `.markdown` 且不误截 `v1.2` 等版本号。
  4. **日记路径判定单源**：`VaultPath.isDailyNotePath(path, dailyFolder)` 兼顾当前仓自定义目录、历史默认 `日记/` 与 `YYYY-MM-DD` 前缀；`NoteActionHelper.isDailyNotePath()`、`HomeNoteCards` 与 `DesignIndex` 全链路接入 `this.vm.dailyNoteFolder`。
  5. **桌面编辑入口互斥单源**：`ImmersiveWindow.useHeaderEditPill(isWide, isTargetDevice, decorAvoidWidthVp)` 统一判定，`EditorPane` 顶栏胶囊与 `WorkspaceView` 右下角 FAB 严格互斥（消除 `decorAvoidWidthVp === 0` 代理判断，杜绝双显或全隐）。
  6. **菜单图标单源**：`NoteActionHelper` 新增 `NoteMenuIcons`，三处菜单统一接入，修正首页「分享为图片」误用 `sys.symbol.share`（统一为 `sys.symbol.doc_plaintext`）。
  7. **沉浸顶栏 chrome 单源**：新增 [ImmersiveChrome.ets](products/default/src/main/ets/view/design/ImmersiveChrome.ets) 收敛状态栏色（`#F5EFEA`/`#1D1B18`）、`GRADIENT_BLUR_RADIUS = 24`、`GRADIENT_BLUR_END_OFFSET_VP = 36`、`scrollEffectOpts()`、`systemMaterialEffect()` 与 `createHeaderGlassMaterial()`；`DesignIndex` 4 处状态栏与 3 页模糊配置及 `EditorPane` 全部委托。
  8. **Canvas/所见色板兜底单源**：`DesignPalette` 新增 `colorOr()` 及与 `base/dark color.json` 完全一致的默认色 getter，`WysiwygTableRenderer`、`WysiwygMarginCache`、`WysiwygStyleHelper` 全部委托，消除 `#7C3AED`/`#1C1917` 与 `#6F5BD6`/`#1D1B18` 的漂移。
  9. **宽度断点单源**：`common` 新增 [Breakpoints.ets](common/src/main/ets/constants/Breakpoints.ets)（`STORAGE_KEY`、`SM/MD/LG/XL`、`MD_MIN_VP`/`LG_MIN_VP`、`fromWidthVp()`、`isWide()`），`DesignIndex` 与 `DesignMotion` 共用。
  10. **隐藏名/回收站与路径提取单源**：`SyncPathGuard` 新增 `TRASH_DIR` 与 `isHiddenName()`（`ConflictResolver` 复用）；`EditorPane`（2 处 + `extensionOfUri`）与 `WorkspaceView`（1 处）统一改用 `VaultPath.basename()` / `VaultPath.extension()`。
- **行数与验证**：`DesignIndex.ets` `4753 → 4730/4756`、`EditorPane.ets` `1788 → 1766/1815`、`WorkspaceView.ets` `1864/1864`；`devecocli check arkts`（22 文件 0 错误）、`devecocli build` 成功、四模块单测 **233/233** 通过（`common` 1/1、`markdown` 106/106、`vault` 37/37、`default` 89/89，含新增 `keeps shared SSOT helpers aligned`）；三端模拟器（`5555` / `5557` / `5559`）实测零崩溃、`5555` 仅显示顶栏「编辑」胶囊、`5559` 仅显示右下角编辑 FAB。

## 近期变更（2026-12-22，修复平板竖/横屏误触发 2in1 三键避让导致顶栏操作按钮与编辑 FAB 消失）

- **根因（华为应用市场 MatePad Pro HarmonyOS 6.1 反馈视频定位）**：真机平板上 `win.getTitleButtonRect()` 不抛错也不返回全 0，而是返回顶部居中多窗 `···` 胶囊矩形（`right ≈ windowWidth/2`：竖屏 ~372vp、横屏 ~610vp）；而 `DesignIndex.ets` 原先未按 `ImmersiveWindow.isTargetDevice()` 门控便无条件读取并订阅 `windowTitleButtonRectChange`，导致 `decorAvoidWidthVp` 被误算为 ~436vp（竖屏）/ ~674vp（横屏）。竖屏右栏宽度 ~400vp 被 `padding.right` 压至 ≤0，`所见/搜索/取消/保存` 与阅读态按钮全被挤出视野，同时 `WorkspaceView.ets` 用 `decorAvoidWidthVp === 0` 代理判断触控设备，误隐藏了右下角编辑 FAB。
- **修复**：
  - [ImmersiveWindow.ets](products/default/src/main/ets/defaultability/ImmersiveWindow.ets)：收敛 `DECOR_AVOID_GAP_VP`、`computeDecorAvoidWidthVp()`（门控 `isTargetDevice`、拒绝 `right > 80vp` 居中胶囊及 `raw > 240vp` 异常宽度）与 `clampHeaderDecorAvoidVp()`（为顶栏保底保留 `240vp` 可用内容宽度）。
  - [DesignIndex.ets](products/default/src/main/ets/pages/DesignIndex.ets)（`4753/4756` 行）：`loadWindowInsets()` 与 `aboutToDisappear()` 仅在 `ImmersiveWindow.isTargetDevice()` 时调用/订阅/退订 `getTitleButtonRect` 与 `windowTitleButtonRectChange`（非 2in1 强制归零），`updateDecorAvoid()` 委托 `ImmersiveWindow.computeDecorAvoidWidthVp()`。
  - [EditorPane.ets](products/default/src/main/ets/view/design/EditorPane.ets)（`1788/1815` 行）：`editorHeader()` 与 `narrowEmptyHeader()` 的右侧避让统一经 `ImmersiveWindow.clampHeaderDecorAvoidVp()` 夹紧，防止超窄 2in1 窗口挤压操作按钮。
  - [AbilityHardening.test.ets](products/default/src/test/AbilityHardening.test.ets)：新增 `computes 2in1 decor avoid width safely and rejects tablet centered pill` 单测覆盖平板竖/横屏、正常 2in1 三键、异常居中胶囊、超大宽度与夹紧边界。
- **验证**：`devecocli check arkts` 3 文件 0 错误、`devecocli build` 成功、四模块单测 **232/232** 通过（`common` 1/1、`markdown` 106/106、`vault` 37/37、`default` 88/88）；三端模拟器（`5555` 2in1、`5557` 手机、`5559` MatePad Pro 13）安装验证零崩溃。`5559` 日志确认不再调用 `OnGetTitleButtonRect` / 注册 `windowTitleButtonRectChange`，竖屏与横屏阅读/编辑/查找栏与编辑 FAB 均完整清晰；`5555` 2in1 日志确认 `decor avoid width updated: 139vp (right=0, width=131)` 且顶栏「编辑」胶囊正常避让窗口三键无回归。

## 近期变更（2026-12-21，v1.6.7 小版本发布）

- **发布范围**：将 `v1.6.6`（`1000808`）后至 `b582a2d` 的全部变更以 `v1.6.7`（`versionCode: 1000809`、`buildVersion: "22"`）发布——含统一首页与阅读页渐进模糊基准（`f254222`，消除 `contentStartOffset` 负偏移导致滚动初期撞字）、阅读页状态栏全沉浸穿透与顶栏按钮 `40vp` 升级（`33ea453`）、四页统一 `HdsNavigation` `IMMERSIVE_GRADIENT_BLUR`（`blurRadius: 24`、`blurEffectiveEndOffset: 36vp`）与正文顶栏原生 `ULTRA_THIN` 液态玻璃材质（`b582a2d`）。
- **构建与校验**：`devecocli build` 成功（`4 s 673 ms`）、四模块单测 **231/231** 通过（`common` 1/1、`markdown` 106/106、`vault` 37/37、`default` 87/87）；已覆盖安装并拉起模拟器 `5557` 与 **nova 14 Ultra 真机**（`versionName=1.6.7` / `versionCode=1000809`，零应用崩溃与 `Material inactive` 告警）。导出未签名 `onionnote-1.6.7-unsigned.hap`（`5816284` 字节，`module.json` 校验 `1.6.7` / `1000809`、`com.mrsong.onionnote`，零敏感文件）；`assembleApp -p buildMode=release`（`29 s 770 ms`）产出 `onionnote-default-unsigned.app`（`1138887` 字节），经 `hap-sign-tool sign-app`（`SHA256withECDSA` / `releaseKey`）签出 `build/outputs/default/onionnote-1.6.7-release-signed.app`（`1153653` 字节）。`verify-app` 与 `verify-profile` 通过（`type=release`、`app-distribution-type=app_gallery`、`bundle-name=com.mrsong.onionnote`、`allowed-acls=[ohos.permission.READ_WRITE_DOCUMENTS_DIRECTORY]`），`pack.info` 确认 `1.6.7` / `1000809` / `build 22`；已还原生成 `BuildProfile.ets`。GitHub Release 仅附未签名 `.hap`。

## 近期变更（2026-12-21，四页统一 HdsNavigation 渐进模糊强度并启用正文顶栏系统沉浸材质）

- **根因（官方文档核对）**：① 正文页圆形按钮原先置于自建 `Stack` 的 `Row` 内，超出 `uiMaterial.ImmersiveMaterial` 官方生效作用域（仅限 `Navigation`/`NavDestination`/`HdsNavigation` 标题栏等），且同时叠加 `backgroundColor`/`backgroundBlurStyle`/`border`/`shadow` 遮挡了底层液态玻璃；② `DesignIndex.ets` 三页 `blurRadius: 56` / `blurEffectiveEndOffset: 56vp` 范围过大且与 `EditorPane.ets` 手写 `.linearGradientBlur` 算法/强度不一致。
- **修复**：
  - [MdDocumentView.ets](features/markdown/src/main/ets/render/MdDocumentView.ets)：将 `scroller` 改为 `@Param` 以便外层 `HdsNavigation.bindToScrollable` 绑定；移除 `.contentStartOffset(this.topOffsetVp)`，改为在 frontmatter 或索引 0 列表项施加 `.padding({ top: this.topOffsetVp })`，`.onDidScroll` 直接回调 `this.scroller.currentOffset().yOffset`。
  - [EditorPane.ets](products/default/src/main/ets/view/design/EditorPane.ets)（`1782/1815` 行）：阅读态改用官方 `HdsNavigation`（`ScrollEffectType.IMMERSIVE_GRADIENT_BLUR`、`blurRadius: 24`、`blurEffectiveEndOffset: 36vp`）包裹正文，`editorHeader(true)` 放入 `titleBar.content.stackBuilder`；7 枚圆形按钮统一改为 `Button({ type: ButtonType.Circle })` 并通过 `HeaderGlassBtnModifier` 隔离 API 26+ 与回退态——仅在 `inHdsTitleBar && glassMaterial !== undefined` 时启用 `ImmersiveStyle.ULTRA_THIN` 与透明背景（不叠加 blur/border/shadow），编辑态/外部预览/空态保留原毛玻璃回退。
  - [DesignIndex.ets](products/default/src/main/ets/pages/DesignIndex.ets)（`4754/4756` 行）：`createImmersiveTitleBarStyle(true)` `blurRadius: 56 → 24`，`filesPage`/`searchPage`/`morePage` `blurEffectiveEndOffset: 56vp → 36vp`。
- **验证**：`devecocli check arkts` 3 文件 0 错误、`devecocli build` 成功、四模块单测 **231/231** 通过（`common` 1/1、`markdown` 106/106、`vault` 37/37、`default` 87/87）；已覆盖安装并拉起 **nova 14 Ultra 真机**及模拟器 `5557`/`5559`（`hilog` 零 `Material inactive` 告警、零应用崩溃）。`5557` 四页滚动截图实测确认：目录页/搜索页/更多页/阅读页模糊强度与起止位置一致且贴合各栏底边；阅读页 5 枚圆形按钮呈真实液态玻璃半透明质感（文字模糊透出）；编辑态顶栏回退按钮清晰完整。

## 近期变更（2026-12-21，第四轮复盘沉淀：门禁 13/15、红线 18/19/20、分享 TaskPool 延期决策）

- **第四轮复盘结论（近 5 天 22 commits）**：12-20 上午一次重构拆 4 个单 scope 提交是红线 14 正向兑现；同窗口出现 3 条 fix-on-fix 链（分享管线 5 连补丁、`2af2fa6→d062449` 半抽象、`0741389→2c11d96` locale 漂移）+ 1 条重构回归（`95ee136` Repeat 模板名）。跨链共因 = **同一语义的多个承载点失去单源**（并发模型 / i18n 键值 / 运行时字符串契约），红线 11 只覆盖了谓词一种形态。已写入 AGENTS.md 红线 18（抽象收敛律，含纯类判断合法例外）、19（UI 线程计算卸载律，TaskPool + 跨 HAR 隔离注意）、20（i18n 资源即代码须配 locale 对等门禁）。
- **门禁 13（FAIL，locale parity）**：audit-guard 比对各模块 base/en/zh_Hant string.json 的 `name` 键集合必须完全一致；新增键只改一个 locale 即 FAIL。已做正/负向验证（注入额外键触发 FAIL、还原后 PASS）。当前 base/en/zh_Hant = 504/504/504、markdown 模块 5/5/5 对等。
- **门禁 15（WARN，Repeat templateId 契约）**：静态核对 `.templateId()` 返回的非空模板名必须存在 `.template('<name>', ...)` 注册（运行时字符串契约编译器不可见，`95ee136` 即此类回归）。当前 DesignIndex 三处 `timeline/featured` 均注册，PASS。
- **分享解析 TaskPool 化延期（红线 19 首判例）**：调研确认 `MdBlock`/`MdListItem`/`MdInline` 为纯数据类（无方法/无循环引用）可结构化克隆，但 TaskPool 线程加载 `@ohos/markdown` HAR 受模块化线程隔离（faqs-arkts-47）且类实例跨线程丢失原型，跨 HAR + 原型丢失两项风险使代价高于收益；现状 `setTimeout(40)` 让帧 + 进度浮层 + `MAX_SHARE_CHARS=300000` 熔断 + `MAX_TOTAL_HEIGHT=6000`（已远低于 8192 纹理上限）满足红线 16。已在 `NoteShareCard.ets` 解析调用点注释记录延期理由，量化超标后再单独立项。
- **调研澄清两条原拟改项**：①现存 11 处裸 `WysiwygBlockKind.HEADING` 判断经逐一分类为**合法**——serialize/parse/构造/trigger 属「源码 markdown 形态」纯类判断，`WysiwygEditorEngine:2253` Enter-split 属「列表内嵌标题须走列表续行而非标题退出」，强行改 `isHeadingParagraph` 会引入回归；②`FormCard` 保持 `@Component`(V1) 属**平台约束**（服务卡片绑定 `LocalStorage`，`@LocalStorageProp` 为 V1-only，`@ComponentV2` 不支持），是有意设计非历史包袱。两者均不改动，仅记录分类结论（红线 18 合法例外实例）。
- **验证**：`devecocli build` SUCCESS（23.6s）；audit-guard **FAIL=0 WARN=1**（WARN 为既存大文件建议性提示）。本次仅新增门禁/文档/注释，不改运行逻辑，四模块单测无受影响用例。

## 近期变更（2026-12-21，阅读页状态栏全沉浸穿透与顶栏沉浸光感按钮升级）

- **状态栏全沉浸穿透**：`WorkspaceView.ets` L330 原先在外层容器设 `.padding({ top: this.topInset, bottom: this.bottomInset })`，导致阅读正文在状态栏底边被一刀切平。移除外层 `top` 避让，改在 `DesignIndex.ets` 外层 `Navigation` 与 `workspaceDestination` 的 `NavDestination` 补 `.ignoreLayoutSafeArea([SYSTEM], [TOP, BOTTOM])`；`EditorPane.ets` 接收 `topInset`，将阅读态顶部避让扩至 `this.topInset + 64`、渐进模糊区间扩至 `0 .. (topInset + 56) .. (topInset + 92)`，顶栏与空态顶栏统一 `.margin({ top: this.topInset })`；非沉浸子容器（左侧文件抽屉、宽屏副栏、右侧信息面板）各自保留 `topInset` 避让（`DesignIndex.ets` 4754/4756、`WorkspaceView.ets` 1863/1864）。
- **顶栏沉浸光感按钮材质**：正文页顶部 7 个圆形按钮原先为手写 `36vp` 扁平 `BlurStyle.COMPONENT_REGULAR`，质感显著弱于首页 `HdsNavigation` 按钮。全部升级为 **`40vp × 40vp`**（图标 `20vp`、`MoreDotsIcon` `18vp`）并接入 `uiMaterial.ImmersiveMaterial`（`REGULAR` / `applyShadow: true` / `interactive: true`，仅 `deviceInfo.sdkApiVersion >= 26` 启用、API 24/25 自动回退原玻璃背景+轻阴影），同步精简重复属性链使 `EditorPane.ets` 由 `1808` 降至 **`1758/1815` 行**。
- **验证**：`devecocli check arkts` 3 文件 0 错误、`devecocli build` 成功、四模块单测 **231/231** 通过；已覆盖安装并拉起 **nova 14 Ultra 真机**与模拟器 `5557`/`5559`（日志无应用崩溃）；`5557` 实测截图确认状态栏与顶栏形成连续全沉浸渐进模糊（紫标平滑虚化穿过时间/电量图标背后），5 枚圆形按钮与首页 `HdsNavigation` 尺寸及液态玻璃高光阴影质感一致。

## 近期变更（2026-12-21，统一首页与阅读页顶栏渐进高斯模糊基准）

- **第一性原理根因（全仓普查 `BUG1.mp4` / `BUG2.mp4` vs `正确.mp4`）**：全仓扫描 `HdsNavigation`、`bindToScrollable`、`contentStartOffset`、`linearGradient` 与 `onDidScroll` 确认仅有的 5 处 `.contentStartOffset` 均命中同一底层缺陷——ArkUI `List`/`Grid` 设 `.contentStartOffset(H)` 后顶部静止 `yOffset` 为 **`-H`** 而非 `0`：① 首页「笔记/收藏」4 处虚拟滚动容器（`filesContentTopPadVp ≈ 150vp`）导致 `HdsNavigation` `IMMERSIVE_GRADIENT_BLUR`（`blurEffectiveStartOffset: 0`）在前 150vp 完全不触发（`排序`/`选择` 直接撞字）；② 阅读页 `MdDocumentView`（`contentStartOffset(64)`）配合 `EditorPane` 的 `yOffset > 6` 阈值产生前 70vp 无模糊真空期，且滚过后仅用纯色 `.linearGradient` 盖板而非真正的高斯模糊。`morePage`、`searchPage` 与空态均使用 `Scroll` + 内层 `padding({ top })`（静止 `yOffset = 0`），无同类问题。
- **修复**：① [DesignIndex.ets](products/default/src/main/ets/pages/DesignIndex.ets)（`4752/4756` 行）：移除 4 处 `.contentStartOffset(this.filesContentTopPadVp)`，改为给各自索引 0 的头部 `ListItem`/`GridItem` 加 `.padding({ top: this.filesContentTopPadVp })`，使 `HdsNavigation` 从第 1vp 上滑即平滑渐进模糊；② [MdDocumentView.ets](features/markdown/src/main/ets/render/MdDocumentView.ets)：`.onDidScroll` 回调归一化为 `Math.max(0, yOffset + this.topOffsetVp)`（保留 `.contentStartOffset` 不动以保护大纲 `scrollToBlock` 索引）；③ [EditorPane.ets](products/default/src/main/ets/view/design/EditorPane.ets)（`1807/1815` 行）：用量化 `@Local readingScrollVp`（`0..56vp` 步进 4vp，切笔记归零）与 `@Local paneHeightVp` 在阅读态正文 `Column` 施加原生 `.linearGradientBlur(...)`（静止 `0` 锐利、滚动顶部柔和渐弱到 `0`），移除 `editorHeader()` 原纯色 `.linearGradient` 盖板，零双层模糊消融与编辑态白条回退。
- **验证**：`devecocli check arkts` 3 文件 0 错误、`devecocli build` 成功、四模块单测 **231/231** 通过；已安装至 **nova 14 Ultra 真机**（安装成功，当时设备锁屏待解锁体验）及模拟器 `5557`/`5559`（日志全干净）；`5557` 实测截图确认首页静止锐利、上滑 ~60vp 立刻渐进模糊、阅读页静止锐利、上滑 ~45vp Frontmatter 柔和渐进高斯模糊且回顶完全归零无残留。

## 近期变更（2026-12-21，v1.6.6 小版本发布）

- **发布范围**：将 `v1.6.5`（`1000807`）后至 `45a7194` 的全部变更以 `v1.6.6`（`versionCode: 1000808`、`buildVersion: "21"`）发布——含 Callout 容器块递归渲染 + `aligned` 多行公式支持 + 标题全行可点击（`d94f8f4`）、列表项内嵌标题正交支持与所见保存不误加粗/有序号宽自适应（`2af2fa6`/`d062449`）、繁體中文（`zh_Hant`）与英文（`en`）完整语言包及应用内即时切换与错别字修正（`0741389`/`2c11d96`）、首页卡片「根目录」胶囊国际化（`5c221ce`）、混排列表按有序/无序边界拆分及消除 `WysiwygCodec` 对 Callout 公式 `$$` 与标题起始序号 `1.`/`2)` 的误转义（`c35cd82`）。
- **构建与校验**：发版前最终三端冒烟零应用崩溃、四模块单测 **231/231** 通过（`common` 1/1、`markdown` 106/106、`vault` 37/37、`default` 87/87）。导出未签名 `onionnote-1.6.6-unsigned.hap`（`5811665` 字节，`module.json` 校验 `1.6.6` / `1000808`、`com.mrsong.onionnote`，零敏感文件）；`assembleApp -p buildMode=release`（`33 s 745 ms`）产出 `onionnote-default-unsigned.app`（`1137050` 字节），经 `hap-sign-tool sign-app`（`SHA256withECDSA` / `releaseKey`）签出 `build/outputs/default/onionnote-1.6.6-release-signed.app`（`1151815` 字节）。`verify-app` 通过、`verify-profile` 确认 `type=release` / `app-distribution-type=app_gallery` / `bundle-name=com.mrsong.onionnote` / `allowed-acls=[ohos.permission.READ_WRITE_DOCUMENTS_DIRECTORY]`；`pack.info` 确认 `versionName=1.6.6` / `versionCode=1000808` / `deviceType=phone,tablet,2in1`；已还原生成 `BuildProfile.ets`。GitHub Release 仅附未签名 `.hap`。

## 近期变更（2026-12-21，修复 GitHub Issue #11/#10/#9：Callout 容器与公式、列表内嵌标题、繁英多语言）

- **Issue #11 根因与修复（`d94f8f4`）**：① 标题文字设置了 `.copyOption(CopyOptions.LocalDevice)` 会吞掉点击手势，导致只有无 `copyOption` 的箭头能触发展开——移除标题 `copyOption` 使整行标题均可点击折叠；② Callout 本质是**容器块**而非叶子行内文本，原先扁平解析正文导致块级 `$$...$$` 被单 `$` 误拆、`aligned` 环境与 `&` 原样泄露——在 `MdBlock` 新增 `children: MdBlock[]`，`BlockParser.parseBlocks()` 递归解析（限深 6），`InlineParser` 优先匹配 `$$...$$`，`MathRenderer` 新增 `preprocessEnvironments()`（剥离 `aligned`/`align*`/`cases`/`matrix`/`pmatrix`/`bmatrix`/`gather*`/`split`/`array`、兼容 `\\` 与单 `\` 换行、哨兵保留 `\&` 避开 ArkTS 后行断言），`MdBlockView` 递归渲染 `children`。新增 3 项单测。
- **Issue #10 根因与修复（`2af2fa6`）**：原先列表容器与标题层级互斥（误把 `- ## 今日计划` 当作二选一节点类型），改为正交维度：`MdListItem` 新增 `headingLevel`，`BlockParser.parseList()` 解析任务标记后的 `^(#{1,6})\s+`；`MdBlockView.listItemView()` 按 `TypographyRhythm.headingFontSize` 与 `forceBold` 渲染并保留列表符号；`WysiwygCodec` 双向无损编解码（`extractListHeading()` / `serializeListLine()`）；`WysiwygStyleHelper` 新增 `isHeadingParagraph()` / `applyHeadingToggle()` / `applyHeadingCycle()` 并由 `WysiwygEditorEngine` 委托（`3748 → 3732` 行）。新增 1 项往返单测。
- **Issue #9 实现（`0741389`）**：新增 `AppScope`（`洋蔥筆記`/`OnionNote`）、`features/markdown`（5 条）与 `products/default`（504 条，key 顺序与 `%s`/`%d` 占位符严格对齐、零 `书签`/`書籤` 禁用词，并清理 `回车`→`按 Enter` 与 `远程`→`遠端` 残留）的 `zh_Hant` 与 `en` 资源包；新增独立子组件 `LanguagePicker.ets` 调用 `@kit.LocalizationKit` 的 `i18n.System.getAppPreferredLanguage()` / `setAppPreferredLanguage()`（`default`/`zh-Hans`/`zh-Hant`/`en-Latn-US`）并嵌入 `SettingsSheet` 外观卡片（`880 → 869` 行）。
- **验证结论与既有观测**：`devecocli build` 成功（`30 s 319 ms`）；四模块单元测试 **229/229** 全通过（`common` 1/1、`markdown` 104/104、`vault` 37/37、`default` 87/87）；已还原生成 `BuildProfile.ets`。三台模拟器（`5555` Huawei_2in1_Foldable、`5557` Mate 90 Pro、`5559` MatePad Pro 13）安装最新 debug 包验证通过、零应用崩溃（`5559` 日志含 2 条系统 ArkUI 引擎启动期 `arkModifier.js:getCheckboxWidthModifier` 噪声及无密码仓库的 `AssetService::NotFound` 正常查询）：
  - `5559`（#11 + #10）：实测直点 `点击查看解析` 文字正中展开 Callout，`aligned` 公式清晰渲染为双行 `f(x) = x² + 2x + 1` / `= (x + 1)² ≥ 0`（无 `$beginaligned`/`&`）；阅读态/所见编辑态均保留列表符号并应用标题字号与加粗；源码态往返保持 `- ## 今日计划` / `1. ### 步骤一` / `- [ ] ## 重要任务` 无损。另记录两项**既有**解析/编解码现象（不属本次回归）：① 连续混排 `- ## 今日计划` 与 `1. ### 步骤一` 在阅读态合并为同一无序 `LIST`（无空行分隔，所见态已正确区分 `•` 与 `1.`）；② `WysiwygCodec` 切换源码态会将 Callout 内 `$$` 转义为 `\$\$`、标题内 `1.` 转义为 `1\.`，可在后续专项优化。
  - `5557`（#9）：在「更多 → 外观与阅读」实测切换 `繁體中文` 与 `English` 均**即时生效**（保留原生文字 `简体中文`/`繁體中文` 芯片，零禁用词 `書籤`）；切回 `跟随系统`（`default`）后重启应用完整恢复简体中文。测试结束后已恢复 `5559` 原始 `欢迎.md` 与 `5557` 语言设置。
- **推送前代码审查与三端视觉复核（`d062449` / `2c11d96`）**：
  - `d062449`（#10 漏改修复）：代码审计发现 `WysiwygEditorEngine.ets` 4 处仍裸判 `WysiwygBlockKind.HEADING`（`extractInlineFromSpan` 会在所见保存时将 `- ## 今日计划` 误序列化为 `- ## **今日计划**`、`inspectInlineFlagsAt` 误亮加粗按钮、`emitFormatStateFromFlags` 未高亮 H1–H6、`applyTypingStyleForCaret`），以及空列表项回车退出/非空续行未重置 `level = 0`；同步将 `MdBlockView.ets` 列表序号列由固定 `.width(24)` 改为 `.constraintSize({ minWidth: 24 })` + 右边距防大字号截断。`check arkts` 0 错误、`build` 成功、四模块单测 **229/229** 通过；`5559` 实测所见直接保存 `欢迎.md` 后原样保留 `- ## 今日计划` / `1. ### 步骤一` / `10. ## 第十步` / `- [ ] ## 重要任务`（零多余 `**`）。
  - `2c11d96`（#9 视觉检查修复）：在 `5557` 全页截图（`English` 与 `繁體中文` 的外观页、更多页、首页）目视检查中发现 `zh_Hant` 文案重复错别字（`sync_auto`: `自動自動同步`、`design_more_sync_auto_on`: `自動自動同步已開啟`），已修正为 `自動無感同步` / `自動無感同步已開啟` 并重编复测；同时记录 1 项既有硬编码中文标签（首页卡片副标题 `根目录`），不属本次回归，后续可在清理 `DesignIndex.ets` 时顺带国际化。
  - `5555`（二合一折叠屏）欢迎页截图排版居中清晰；三端日志零应用崩溃（`5557` 的 `AssetService::add Duplicated` 与 `5559` 的 `AssetService::query NotFound` 均属系统密钥库查询噪声）。
- **三项既有边角 Bug 根治（`5c221ce` / `c35cd82`）**：
  - `5c221ce`（i18n）：`NoteActionHelper.noteFolderBadge()` 返回类型由 `string` 改为 `ResourceStr`，无 `/` 时返回 `$r('app.string.settings_new_note_root')`（`根目录`/`根目錄`/`Root`），消除英文与繁體中文首页卡片泄露简体中文 `根目录`。
  - `c35cd82`（Markdown 与编辑器）：① `BlockParser.parseList()` 在同级缩进下遇到 `itemOrdered !== block.ordered` 时拆开新列表（空行前瞻同步校验缩进与有序性），对齐 CommonMark §5.3，使无空行混排 `- ## 今日计划` + `1. ### 步骤一` + `2. ### 步骤二` 分别渲染 `•`、`1.`、`2.`；② `WysiwygCodec` 新增 `escapeBlockStart` 参数（标题行与列表内嵌标题行不再将起始 `1.`/`2)` 转义为 `1\.`/`2\)`），并在 Quote/Callout 解析、序列化与光标偏移三处同步维护 `inMathFence`（对 `$$ ... $$` 围栏及内部公式行原文透传，消除 `\$\$` 误转义与 `\\` 变 `\`）。新增 2 项回归单测并更新列表混排单测。
  - **验证**：`devecocli check arkts` 5 文件 0 错误、`devecocli build` 成功、四模块单测 **231/231** 通过（`common` 1/1、`markdown` 106/106、`vault` 37/37、`default` 87/87）；`5557` 实测首页胶囊在英文显示 `Root`、繁體中文显示 `根目錄`；`5559` 实测无空行混排显示 `•` / `1.` / `2.` / `○`，且所见编辑态保留 `\\`、保存后沙箱 `欢迎.md` 100% 无损（零 `\$\$`、零 `1\.`、零 `2\)`、零 `**`）、再次展开 Callout 公式正常渲染。测试数据与语言已还原。

## 近期变更（2026-12-21，v1.6.5 小版本发布）

- **发布范围**：将 `v1.6.4`（`1000806`）后至 `d07f81f` 的全部变更以 `v1.6.5`（`versionCode: 1000807`、`buildVersion: "20"`）发布——含编辑态顶栏白条与双层模糊消融根治（`3e05fa1`）、分享长图管线加固与 `ShareBlockSplitter`（`98e70ab`/`cd2139e`/`7d5aefa`/`6521cfb`）、历史死代码清理与跨页收敛（`83acdbc`）、搜索状态单源化至 `SearchViewModel`（`7f2bea0`）、视图目录收口与 `action_quick_note` 重命名（`db9d9e1`）、`VaultQueryService` 拆解与棘轮基线下调（`f9a7fa2`）以及三端极端场景实测修复（`3e92f5a`/`6521cfb`/`95ee136`/`2bcab9f`/`2901bac`）。
- **构建与产物**：`devecocli build` 成功（`27 s 436 ms`），导出未签名 `onionnote-1.6.5-unsigned.hap`（`5729463` 字节，`module.json` 校验 `1.6.5` / `1000807`、`com.mrsong.onionnote`，零敏感文件）；`assembleApp -p buildMode=release`（`29 s 85 ms`）产出 `onionnote-default-unsigned.app`（`1114769` 字节），经 `hap-sign-tool sign-app`（`SHA256withECDSA` / `releaseKey` / `onionnote_releaseRelease12月14日.p7b`）签出 `build/outputs/default/onionnote-1.6.5-release-signed.app`（`1129533` 字节）。`verify-app` 通过、`verify-profile` 确认 `type=release` / `app-distribution-type=app_gallery` / `bundle-name=com.mrsong.onionnote` / `allowed-acls=[ohos.permission.READ_WRITE_DOCUMENTS_DIRECTORY]`；`pack.info` 确认 `versionName=1.6.5` / `versionCode=1000807` / `deviceType=phone,tablet,2in1`；已还原 `BuildProfile.ets`。GitHub Release 仅附未签名 `.hap`。

## 近期变更（2026-12-20，三端模拟器极端场景实测与 7 项 Bug 修复）

- **实测覆盖**：在三台模拟器（`5555` Huawei_2in1_Foldable、`5557` Mate 90 Pro、`5559` MatePad Pro 13）上执行极端测试——向 `5555` 注入 6 类极端 Markdown（`empty.md` 0B、`frontmatter_only.md` 54B、400 行超长代码块 `giant_codeblock.md` 35.8KB、`huge_100kb.md` 173KB、`over_300kb.md` 578KB、`adversarial.md` 6.6KB 含 20 层嵌套/20×25 宽表/NBSP·ZWSP·全角·RTL·Emoji/畸形 Dataview/HTML 块/未闭合围栏），在 `5557` 执行 FTS5 极端查询与 `SettingsSheet`/`SyncSettingsSheet` 底部滚动巡检，并在三端执行越界控件（OOB）与 `hilog` 扫描。
- **已修复缺陷（5 个单 scope 提交）**：
  - `3e92f5a` `Fix(editor)`（BUG-1，P1）：`MdDocumentViewController` 新增 `scrollToTop()`，`EditorPane.onNoteOrEditModeChanged()` 切笔记时调用，消除滚动偏移残留与透明顶栏撞字（`EditorPane.ets` 1815/1815 行）。
  - `6521cfb` `Fix(share)`（BUG-2/3/4，P1/P2）：① 新增 `ShareBlockSplitter.ets`（含 4 项单测）按估算折行视觉行数（`18` 行，32 字符/行）切片超长代码块、按 `500` 字符切片超长段落，并将 `CODE`/长段落隔离为单块快照、`CHUNK_BLOCKS` 降至 `2`，根治 `snapshot.createFromBuilder` 在矮窗口（2in1 `1335px`）将单块静默裁切至 `2670px` 的缺陷（实测回归单块 `1152×2008`）；② 新增 `share_empty_note` 文案，空正文与仅 Frontmatter 笔记显式提示 toast（空白文本在弹窗前直接拦截，避免闪烁）；③ 拼接画布取最大宽度比例对齐并先铺白底，且 `parts`/`big` 统一置于 `try/finally` 中释放防泄漏。
  - `95ee136` `Fix(home)`（BUG-5，P1）：`DesignIndex.ets` 三处 `Repeat.templateId()` 将未注册模板名 `'list'`/`'bookmark'`/`'cover'` 改为 `''` 命中默认 `.each()`，消除 `FIX THIS APPLICATION ERROR: __RepeatVirtualScroll2Impl(175): No template found` 报错（`DesignIndex.ets` 4756/4756 行）。
  - `2bcab9f` `Fix(markdown)`（BUG-6，P2）：`MdBlockView.ets` 仅在 `!item.isTask` 时渲染无序圆点，消除任务复选框左侧多余 `•`。
  - `2901bac` `Fix(search)`（BUG-7，P1）：`SearchDao.escapeLike()` 改为 `public static` 并补充单测，同时修复 `appendPropFilter()` 与 `fillPropSnippets()` 两处未转义 `%`/`_`/`\` 且缺 `ESCAPE '\\'` 的缺陷。
- **验证与已知记录**：`devecocli check arkts` 全部修改文件 0 错误；`devecocli build` 成功（`25 s 171 ms`）；四模块单测 **225/225** 通过（`common` 1/1、`markdown` 100/100、`vault` 37/37、`default` 87/87）；复测 `5555` 确认 BUG-1 自动回顶、BUG-6 无圆点、BUG-3 仅 Frontmatter 弹出 `笔记内容为空，无法生成分享图片`、BUG-2 切片单块 `1152×2008`（不再触顶 `2670px`）且中途返回键取消生效；三端 `hilog` 均零 `No template found`/`JSCRASH`/`FATAL`/`TypeError`/`RangeError`；`5555`/`5557`/`5559` 布局 OOB 为 0；`over_300kb.md` 熔断 toast 正常弹出。另记录：`BUG-8` 启动重建含 578KB+173KB 大文件耗时约 13.7s，属既有同步解析基线（不在此轮改 TaskPool）；`AceSheet: radius is not correct type` 为 HarmonyOS 7.0 系统默认半模态日志噪声；`5555` 测试仓库已通过 `bm clean -d` 重置为干净状态。

## 近期变更（2026-12-20，搜索单源化、目录收口、VaultQueryService 拆解与三端冒烟验收）

- **分享长图边缘加固与进度弹窗实色修复（`cd2139e` / `7d5aefa`）**：`NoteShareCard.beginShare()` 在 `setTimeout` 回调解析前增加 `if (this.progress.cancelled)` 提前退出；`renderChunkOrSplit()` 增加单块（`chunk.length === 1 && scale > 0.5`）异常半缩放重试兜底。三端模拟器冒烟时在 5555/5559 抓到 `ShareProgressDialog` 因使用半透明 `design_surface` 导致底层正文文字透出，随后改为 `design_surface_solid` + `1vp` `design_stroke` + `design_shadow`（不设 `.clip(true)`），与 `DialogHost.ets` 一致。
- **搜索状态与高亮行单源化（`7f2bea0`）**：将 `SearchResultRow`、`extractSearchHighlightTerms` 与 `@Trace rows: SearchResultRow[]`（附 `reset()`/`setHits()`）统一迁入 `SearchViewModel.ets`，从 `DesignIndex.ets` 移除重复的 `DesignSearchRow`、`@Local searchKeyword`、`@Local searchRows`、`searchSeq`、`rebuildSearchRows()` 及过期注释。
- **命名与目录收口（`db9d9e1`）**：将 `string.json` 与 `WorkspaceView.ets` 中的误导性 key `action_share` 更名为 `action_quick_note`；修正 `DialogHost.ets` `createWithSync` 默认值为 `false`；将 `view/GraphView.ets` 与 `view/NoteInfoPanel.ets` 迁入 `view/design/` 并同步导入。
- **VaultQueryService 抽离与棘轮下调（`f9a7fa2`）**：新增 `products/default/src/main/ets/viewmodel/VaultQueryService.ets`（422 行），承接 `runDataViewQuery`、`calendarMonth`、`dateKey`、`localGraph` 及私有辅助函数；`VaultViewModel.ets` 由 3743 行降至 3380 行。`scripts/audit-guard.ps1` 棘轮基线同步收紧：`DesignIndex.ets` = `4756`、`VaultViewModel.ets` = `3380`、`WorkspaceView.ets` = `1864`、`SyncEngine.ets` = `1531`。
- **验证与三端冒烟结论**：
  - 构建与单测：`devecocli check arkts` 全阶段 0 错误；`devecocli build` 成功（最终 `21 s 974 ms`）；四模块单元测试 **220/220** 全通过（`common` 1/1、`markdown` 100/100、`vault` 36/36、`default` 83/83）；`7d5aefa` 修复后复跑 `default@default` 83/83 通过；生成的 `BuildProfile.ets` 已还原。
  - 三端模拟器（`5557` Mate 90 Pro、`5555` Huawei_2in1_Foldable、`5559` MatePad Pro 13）全部重装最新包并冒烟零崩溃（无 `JSCRASH`/`FATAL`）：① 5557 搜索 `Google` 命中 `找到 50 篇笔记`（紫色加粗高亮正常）、三点菜单、`NoteInfoPanel`（`属性` 页签展示 `tags: 周报`）、分享长图 `2240x3226 chunks=2 scale=2.000`（`157083B`）；② 5555 `NoteInfoPanel`（`大纲` 页签）、分享长图 `1152x5080 chunks=3 scale=2.000`（`256845B`），修复后复抓 `p2.jpeg`/`p3.jpeg` 确认实色 `ShareProgressDialog`（`(0/3)`→`(1/3)`）无底层文字透出且系统分享面板缩略图清晰；③ 5559 `NoteInfoPanel`（`大纲` 页签）、分享长图 `1280x5652 chunks=3 scale=2.000`（`298207B`）。注：`NoteInfoPanel` 默认显示 `大纲`/`反链`/`标签`/`属性` 四页签（`showGraphTab` 按 `9e3b432` 设计默认 `false`）。

## 近期变更（2026-12-20，分享长图管线加固：异步读取 + 大小熔断 + 2x 二分分块 + 进度弹窗）

- **改动要点**（`ShareNoteAction` / `NoteShareCard` / `ShareAsImage` / `string.json`）：① `ShareNoteAction.run` 将 `fileIo.readTextSync` 改为异步 `fileIo.readText` 并在失败时通过 `ShareCardController.notifyError` 显式提示；② `NoteShareCard` 新增 30 万字符长度熔断（`MAX_SHARE_CHARS`）、`BASE_SCALE = 2`（2x 清晰度渲染）、单块像素高封顶 `MAX_CHUNK_HEIGHT = 3000`（超限按块数递归二分避开 8192px 纹理上限）与总高封顶 `MAX_TOTAL_HEIGHT = 6000`（仅超长笔记触发降采样并 toast 提示），并用系统 `openCustomDialog` 呈现 4 阶段进度弹窗且支持蒙层/返回取消；③ `ShareAsImage` JPEG 质量由 70 提至 88。
- **验证**：`devecocli check arkts`（3 文件 0 错误）、`devecocli build` 与 220 项单测通过；三端模拟器装机冒烟与实色进度弹窗修复已并入上方 `2026-12-20` 验收小节（见 `doc/TASKS.md`）。

## 近期变更（2026-12-20，全仓历史包袱清理与跨页重复逻辑收敛）

- **全史认知成本与遗留包袱审计结论**：底层 `domain`/`markdown`/`vault`/`sync` HAR 分层清晰且单测完备，但 `products/default` 因 v0.4.0 单页重设计未彻底收尾及棘轮压迫下的微文件扩散，叠加了命名化石（`Design*`/`view/design/` 与 `view/` 混放、`action_share` key 实为「快速闪念」）、跨层重复逻辑与死代码。经逐个引用核实后保留全部仍在护航旧版用户升级的兼容性迁移（`DbHelper.migrate`、`FileHistory.encodePathLegacy`、`SyncViewModel.migrateLegacyIfNeeded`、`readLegacyBookmarkPref`、`.mysidian/*` 只读回退、`VaultPath.dailyNoteCandidates`、Obsidian 互操作回退），移除纯死代码与冗余封装。
- **已清理的历史包袱与冗余封装**：
  - 删除 `common/src/main/ets/constants/CommonConstants.ets`（DevEco 空模板 `4f998a2` 遗留的过时断点常量 `0/600/840/1320`，全仓零引用且与现行 `WidthBreakpoint` 冲突）。
  - 删除零引用低层 API：`VaultManager.deleteNote`（绕过回收站的危险永久删文件方法）与 `getVaultsRoot`、`PropDao.ofNote`（已被 `propsByVault` 取代）、`IndexPipeline.reindexVault`、`SyncEngine.getStatus`、`GraphLayoutStats` 与 `GraphLayoutStats.clipLabel`（随 `db4bdb6` 删除全库图谱页遗留，`GraphLayout.compute` 改为 `void`）。
  - 删除 `VaultViewModel` 死方法 `selectedNoteName`、`listSubFolders`、`onTagSelected`（`9e3b432` 遗漏清理项）；删除 `DesignIndex` 死状态 `@Local filesCollapsed`、`tintBgOf`/`tintPillOf`/`tintFgOf` 单行透传包装器，以及 `DesignIndex ↔ WorkspaceView` 之间未消费的 `@Event onRequestSync`。
  - 移除 `NoteActionHelper.ThreeDotsIcon`（含死参数 `_gap`）兼容壳，`DesignIndex`/`EditorPane`/`WorkspaceView` 直接调用 `@ohos/common` 的 `MoreDotsIcon`；在 `NoteActionHelper` 抽出 `computeContextMenuPosition`（收敛 `DesignIndex.openItemMenu` 与 `WorkspaceView.openTreeItemMenu` 重复钳制计算）以及 `importVaultAction`/`exportVaultAction`（收敛 `DesignIndex`/`WorkspaceView`/`VaultManagerSheet` 三处重复的 `DocumentViewPicker` 导入导出模板）。
- **验证**：`devecocli check arkts` 11 个修改文件 0 错误；`devecocli build` 成功；四模块 220 项单测全通过（`common` 1/1、`markdown` 100/100、`vault` 36/36、`default` 83/83）；`audit-guard` `FAIL=0`。

## 近期变更（2026-12-15，编辑器顶栏状态栏割裂与双层模糊消融根治）

- **根因定位（第一性原理）**：`EditorPane.ets` 的 `editorHeader()` 原在 `(this.vm.editMode || this.vm.isExternalMode || this.readingScrolled)` 时开启 `backgroundColor($r('app.color.design_glass_bg'))`（浅色 `#3DFFFFFF`）+ `backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR)` + `0.5vp` 底边框 `design_glass_stroke`。这造成两重结构性缺陷：① `editMode` 与 `isExternalMode` 下主体为不重叠的 `Column` 布局，正文从不穿入顶栏下方，开启常规浅色毛玻璃毫无防重影价值，反而因外层 `NavDestination` 状态栏区保留暖灰底 `design_bg`（`#F7F4F1`）而在状态栏与正文之间夹出一条孤立的亮白 56vp 横条；② 顶栏容器开启 `BlurStyle.COMPONENT_REGULAR` 会与子级圆形操作按钮（`<` / 侧栏 / `🔍` / `☆` / `i` / `⋯`）自身的 `BlurStyle.COMPONENT_REGULAR` + `design_glass_bg` 形成同材质双层模糊消融，抹平按钮圆框轮廓。
- **修复方案**：仅在 `Stack` 阅读态确实发生滚动时（`!this.vm.editMode && !this.vm.isExternalMode && this.readingScrolled`）对 `editorHeader()` 应用与当前宿主画布同源的向下线性渐隐遮罩（窄屏使用 `$r('app.color.design_bg')`，宽屏分栏 `this.isWide` 使用 `$r('app.color.design_surface_solid')`，`0 -> 0.72` 实色过渡到 `1` 透明）；编辑态、外链只读态与未滚动阅读态均保持全透明无底边线，使状态栏、顶栏、圆形毛玻璃胶囊与文档画布保持连续一致。
- **验证结论**：`EditorPane.ets` 1814 行（≤ 1815 棘轮上限）；`devecocli check arkts` 0 errors、`devecocli build` 成功；三模块单元测试全部通过（`default` 83/83、`vault` 36/36、`markdown` 100/100）；Mate 90 Pro（浅/深色阅读顶部、阅读滚动、编辑态）与 Huawei_2in1_Foldable（宽屏分栏阅读滚动、编辑态）装机实测截图确认亮白横条、底边线及双层模糊消融已彻底消除，宽屏分栏滚动渐隐与 `design_surface_solid` 严丝合缝。

## 近期变更（2026-12-14，华为云测 UX 布局 Divider 负坐标截断修复）

- **问题定位（Mate 80 / Mate 90 Pro 1280×2832）**：云测报告在笔记阅读页报 `Divider` 坐标 `[-3, 136, 1, 2734]` 截断。在 Mate 90 Pro 通过 `uitest dumpLayout` 复现确认祖先路径为 `WorkspaceView.narrowLayout()` 的 `SideBarContainer(SideBarContainerType.Overlay) > Divider`（`origBounds=[-3,136][1,2734]`，`visible=true`）——侧栏关闭时 ArkUI 将默认 `1vp` 分割线推到屏幕左缘外 `-3px` 处。
- **官方 API 预检（红线 6）**：查阅 `SideBarContainer.divider` 文档确认 API 12+ 传入 `null` 会保持默认 `1vp` 分割线，`strokeWidth` 合法范围为 `[0, +∞)`。
- **修复**：在 `WorkspaceView.ets` `narrowLayout()` 的 `SideBarContainer` 增加 `.divider(this.showSideBar ? { strokeWidth: 1, color: $r('app.color.design_stroke') } : { strokeWidth: 0 })`（`1908/1908` 行，未超棘轮）。
- **验证**：Mate 90 Pro 装机实测关闭态越界 `Divider` 完全消失（全页应用控件零越界）、展开态 `Divider` 位于 `[1050,136][1054,2734]`；`devecocli check arkts` 0 错误；三模块单测全过（`default@default` 83/83、`vault@default` 36/36、`markdown@default` 100/100）；`versionName` 保持 `1.6.4`，`versionCode` 升至 `1000806` 并将 `SettingsSheet.PRIVACY_POLICY_URL` 更新为新版 AGC 隐私托管链接（`agreementId=2105396087023002048`），同步重签 `.app` 与更新 GitHub `v1.6.4` 未签名 `.hap`。

## 近期变更（2026-12-14，文档目录权限 READ_WRITE_DOCUMENTS_DIRECTORY 合规改造）

- **华为官方文档约束核对**：《开放权限（用户授权）》明确注明 `ohos.permission.READ_WRITE_DOCUMENTS_DIRECTORY` 与 `READ_WRITE_DOWNLOAD_DIRECTORY` 虽然在 API 12+ 级别调整为 `normal`，但为保证兼容性在当前版本仍须按受限权限在 AGC 申请 ACL 与 Profile；声明未获批的受限权限会导致安装失败或 AGC 审核驳回。
- **最小化权限与入口收敛**：从 `module.json5` 移除未申请的 `ohos.permission.READ_WRITE_DOWNLOAD_DIRECTORY`，同步移除 `DialogHost` 的「下载」存储芯片、`PublicVaultCreator` 的 `DOWNLOAD` 分支、`DesignIndex` 的对应分支及 `string.json` 孤儿词条 `vault_location_download`；修正 `perm_reason_public_dir` 为「用于在文档目录中创建并读写笔记仓库文件夹，方便与其他工具共享。」（精确匹配实际用途、以句号结尾且 ≤ 36 中文字符），同步更新 `vault_location_desc`。
- **运行时合规闭环（`PublicVaultCreator` + `DesignIndex`）**：新增 `hasPermission()`（`bundleManager.getBundleInfoForSelfSync` + `atManager.checkAccessTokenSync`）；`ensurePermission` 先校验授权态，未授权时调用 `requestPermissionsFromUser`，若被拒且 `dialogShownResults[0] === false`（此前已永久拒绝未弹窗）在主动新建/纳管场景下调用 `requestPermissionOnSetting` 引导二次授权；新增 `ensureStoredDocumentsPermission`，在 `DesignIndex` 启动加载仓库前仅当库内已登记 Documents 路径且当前无权限时触发恢复授权，避免无 Documents 仓库时启动弹框。
- **验证**：`devecocli check arkts` 0 错误，`devecocli build` SUCCESS，三模块单测全过（`default@default` 83/83、`vault@default` 36/36、`markdown@default` 100/100），已还原生成 `BuildProfile.ets`。

## 近期变更（2026-12-14，v1.6.4 小版本发布）

- **发布范围**：将 12-12 后累积的源码变更以 v1.6.4 小版本发布（versionCode 1000804 / buildVersion 19）。含 `05a49b8`（笔记列表多选 + 系统字体选择 + 公共目录仓库增强 + 分享为长图）、`f102a38`（排版单一事实源 `TypographyRhythm` + 搜索页多选 + 2in1/平板公共目录仓库）、`8ffae68`（移除半模态面板内层 Scroll 修复长内容不可滚动 issue #6）、`6a30ad0`/`b0e453c`（WebDAV 纯协议层抽离 `WebDavProtocol` + 4 项确定性 HTTP 修复）、`002ff74`（WebDAV 只读探测脚本）等。`05a49b8` 已于当日完成三端白天重验 PASS（红线 17）。
- **发布约定**：GitHub Release 仅上传未签名 `onionnote-1.6.4-unsigned.hap`，严禁附签名包；release commit 仅动 `AppScope/app.json5` 版本号与 `README.md`（徽章/下载链接/版本演进表），不夹带业务代码（红线 14）。
- **验证**：audit-guard FAIL=0、`devecocli build` SUCCESS、三模块单测（vault/default/markdown）Failure/Error 均为 0。
- **AGC 商店发布签名 `.app`**：`hvigor assembleApp --buildMode release`（JBR java 入 PATH）产出 `build/outputs/default/onionnote-default-unsigned.app`，再经 `hap-sign-tool sign-app`（SHA256withECDSA / releaseKey，明文密码）签名得 `onionnote-1.6.4-release-signed.app`（1118175 字节）。`verify-app` success；`verify-profile` 确认 `type=release` / `app-distribution-type=app_gallery` / bundle `com.mrsong.onionnote`；解包核对 versionName 1.6.4 / versionCode 1000804 / buildMode release。发布签名 `.app` 不入库、不上 GitHub，仅供 AGC 上架；构建后已还原 `BuildProfile.ets`。

## 近期变更（2026-12-14，第三轮复盘：组合语义、性能基线接入与凌晨提交门禁）

- **复盘范围与最重提交**：12-12 第二轮复盘后共 9 个源码提交。最重/最慢：`dc31c34`（v1.6.3 五合一 26 文件 +1425，次晨真机爆 blur bug，为红线 14 反例）与 `05a49b8`（00:46 凌晨四合一 20 文件 +778：列表多选 + 系统字体 + 公共目录 + 分享长图，为红线 14 落地后首例违规，**白天重验待用户确认后执行**）。正面样本：12-13 单日 6 个小步提交零返工（blur 修复 → WebDAV Step1/Step2 → 冒烟脚本 → 半模态修复 → 排版三合一），证明红线 11-14 + 任务文档先行在实际执行时有效。
- **新根因 ①（组合语义）**：blur bug 自 `28931d7`（12-09 22:12，`bindToScrollable` 绑 4 容器 + HDS 单例模糊态）存活 4 天跨 v1.6.2/v1.6.3 才被真机用户发现；issue #6 六面板 bindSheet（SheetPage 自带滚动）内再套 `Scroll` 致内容不可达；系统 sheet 拖拽手势吞滚动实验后回滚。共性 = 组件单独合规但**组合失效**，API 预检（红线 6）只查了单组件语义。→ 红线 15：组合使用时额外检索该组合的官方 FAQ 约束；绑定滚动/选择/分段的状态验证清单必须含**脏状态转移路径**（滚动中途→切段/关浮层），只测干净状态不算验证。
- **新根因 ②（性能基线已测未接入设计）**：12-13 上午刚测出解析基线（42ms/10KB ~ 3035ms/600KB），同日晚间的分享长图功能即在 UI 线程同步调用 `MarkdownParser.parse` + `fileIo.readTextSync`（大笔记可阻塞 ~3s，ANR 风险）、无进度反馈与大小熔断；固定 6 块/段的分块策略未按像素高度封顶（单段含超长代码块仍可能超 8192px 纹理上限，faqs-arkui-481，截图 100001 静默失败、用户点了无反应）。→ 红线 16：基线是设计输入；UI 线程同步路径预估 >16ms 须加熔断/反馈/异步化；分块按像素高度封顶。**分享长图的 3 处阻塞点 + 纹理边界为已知待办，建议另立任务加固（进度浮层 + 大小熔断 + 像素封顶分块）。**
- **新根因 ③（凌晨提交无自动化拦截）**：红线 14 于 12-12 落地，12-14 即现 `05a49b8` 00:46 违规——规则无门禁会衰减。→ 红线 17 + audit-guard 新门禁 12：检测「00:00–06:59 源码提交 + DEVELOPMENT.md 无当日或更晚补记」时 WARN，白天重验（三端核心路径冒烟）并补记后方可消除。
- **多选/排版/字体走查结论（05a49b8/f102a38 性能审查）**：`SelectionUtil` 纯函数在第二个消费者时提取（红线 7 正确执行）；`TypographyRhythm` 单源收敛（红线 11 落地）；多选行内 `includes()` 开销可忽略；`SystemFontPicker` 一次性枚举无热路径风险；`MdWebFallback`（每 HTML 块一个 ArkWeb 实例）为有意设计，暂不动。
- **棘轮健康度（audit-guard ReadAllLines 口径，含空行）**：8 个基线文件全部**顶在冻结值**——DesignIndex **4882/4882（12-13 模糊修复时 4740，f102a38+05a49b8 两日净增 142 行，零余量，后续任何改动必须先提取子组件）**、VaultViewModel 3776/3776、WysiwygEditorEngine 3748/3748、SettingsSheet 880/880、SyncEngine 1535/1535、WebDavProvider 1155/1155（b0e453c 修复型 +15 记录决策后上调）、WorkspaceView 1906/1908、EditorPane 1813/1815。棘轮作为硬天花板生效（零 FAIL），但增长并未停止而是**贴顶推进**——WebDavProtocol 提取（1516→1155）是唯一真正的减法；DesignIndex 的 +142 说明「提取优先」在功能密集期仍被绕过，需在下轮功能前主动提取（SearchResultHeader 模式已被证明可行）。
- **沉淀落地**：AGENTS.md 新增「2026-12-14 复盘补充」红线 15-17；`scripts/audit-guard.ps1` 新增门禁 12（凌晨提交检测，WARN 级）；quality-gate SKILL 第 4 节同步 4 项；TASKS.md 建第三轮复盘条目。
- **遗留**：分享长图 3 处 UI 线程阻塞点待加固任务（已另立 TASKS.md「分享长图管线加固」条目：进度反馈 + 大小熔断 + 像素高度封顶分块）。
- **05a49b8 白天重验（红线 17 补记，2026-12-14 白天完成）**：三台模拟器重装最新包后冒烟全过——5557 Mate 90 Pro：多选（选择→已选 2→取消）/分享长图（长按菜单→分享为图片→系统分享面板）/系统字体（外观与阅读→HarmonyOS Sans SC 高亮切换）；5555 2in1：同三项（hdc/uitest 手动 + 像素采样确认字体高亮迁移，分享面板截图存证）；5559 MatePad Pro 13：同三项全过。**结论：05a49b8 重验 PASS，无返工需求**。

## 近期变更（2026-12-13，公共目录仓库增强 + 键盘滚动排查）

- **分享笔记为图片**：笔记长按菜单与**笔记预览页右上角菜单**都提供「分享为图片」。`NoteShareCard` 把 Markdown 按 6 块一段离屏渲染，再用 `drawing.Canvas` 纵向拼接成**整篇长图**（不再截断，块数不限；总高超过 8000px 时自动等比缩小后重渲染），排版复用阅读态 `MdBlockView`（标题/列表/引用/代码/表格与应用内一致）；卡片用 `WithTheme({ colorMode: ThemeColorMode.LIGHT })` 固定浅色主题，避免深色模式下浅字配白底看不清。`ShareAsImage` 编码 JPEG（质量 70）落盘到 cache 后经 `@kit.ShareKit` 的 `systemShare` 拉起系统分享面板。踩坑记录：分享 URI 必须用 `fileUri.getUriFromPath()` 生成，直接拼 `file://<沙箱绝对路径>` 会报 `1003702002 IPC data is oversized`。
- **笔记列表多选**：`SearchResultHeader` 提取为独立组件、`SelectionUtil` 提供 `toggle/trashAll` 纯函数，搜索结果与笔记列表共用；`HomeRecentNoteCard`/`HomeTimelineNoteRow` 增加 `selectionMode/checked` 与勾选框；列表头部出现「选择」，进入后计数行变为「已选 N 项 / 取消 / 移入回收站」。5557 与 nova 14 实测通过。
- **系统字体选择**：新增 `SystemFontPicker`（外观设置内横向字体条）与 `VaultViewModel.useSystemFont(family)`；优先用 `getSystemFontList()` 枚举，返回空时回退常见族名并用 `font.getFontByName` 探测可用性。选择后清空导入字体文件、持久化族名并即时应用到编辑/阅读两侧。5557 实测：出现 HarmonyOS Sans / HarmonyOS Sans SC / Noto Sans CJK SC 等选项，选中后标题名更新为所选字体。为满足棘轮：`setFontSize` 改为复用 `writePref`（顺带消除持久化重复实现），VaultViewModel 保持 3776 行、SettingsSheet 保持 880 行。
- **键盘弹起时面板不可滚（视作系统约束）**：实验证明内容内边距随键盘变化可让 `scrollable` 变 true，但系统 sheet 拖拽手势仍吞掉垂直滑动；补丁已回滚，不再投入。
- **纳管已有文件夹**：`VaultManager.attachVaultAt(name, baseDir)` 校验目录存在后建记录并立即 `scanVault` 建索引；新建仓库对话框（仅 2in1/平板）新增「使用已有文件夹」开关，勾选后填入已有目录名即可直接纳管 Git/项目目录，目录不存在时 toast 提示且不创建。5555 实测日志 `attached vault docs2`。
- **目录丢失提示**：`VaultManager.listMissingVaults()` 返回目录已不存在的记录（原 `listVaults` 会静默过滤）；仓库管理面板顶部新增「N 个仓库目录已不存在」区块，可逐条移除记录（仅删记录，不动磁盘），并提示可用「使用已有文件夹」重新纳管。无缺失时不显示，无假阳性。
- **外部同步提示**：新建对话框补充「云盘或 WebDAV 双写可能冲突；.onionnote 目录建议加入版本控制忽略列表」。
- **键盘弹起时面板不可滚（未解决）**：实测键盘弹出后系统 sheet 的 Scroll 为 `scrollable=false`；通过内容底部内边距随键盘高度变化可触发重算变为 `scrollable=true`，但系统 sheet 的拖拽手势仍吞掉垂直滑动，内容依旧不可达——属系统 sheet 行为，已回滚该实验补丁，代码保持干净。

## 近期变更（2026-12-13，排版单一事实源 + 搜索页多选 + 公共目录权限验证）

- **排版单一事实源（issue #7）**：新增 `features/markdown/src/main/ets/render/TypographyRhythm.ets`，收敛标题阶梯（h1..h6 = +10/+7/+5/+3/+2/+1）、行高钳制（1.2–2.4，代码 1.5 上限）与段距系数（正文 0.75 / 列表引用 0.625 / 紧密 0.1875 / 标题 0.5 与 0.375 / 分隔线 0.875）。渲染侧 `MdBlockView`、`MdInlineText`、`MdBlockSpacing` 与编辑侧 `WysiwygStyleHelper` 全部改为调用该模块；此前两侧各写一份并已漂移（阅读态 h1 +8、h4-h6 无层级；编辑态段距固定 12/4/3/2 而阅读态按字号相对）。新增 7 项单测（markdown 模块 100/100 通过）。
- **搜索页多选（issue #7 新需求）**：`DesignIndex` 搜索结果计数行新增「选择」入口，进入后每行出现勾选框、计数行变为「已选 N 项 / 取消 / 移入回收站」；批量删除统一走 `.trash`（可恢复），完成后重跑搜索刷新结果。5557 实测：选中 2 项 → 批量移入回收站 → 搜索结果由 2 变 0。注意入口放在结果顶部而非底部，避免被软键盘遮挡。
- **公共目录仓库（2in1/平板）**：新建仓库对话框新增「存储位置」（应用内 / 下载 / 文档），入口用 `canIUse('SystemCapability.FileManagement.File.Environment.FolderObtain')` 门控——该能力仅 2in1 与平板（API 26+）支持，手机不显示该选项。权限为 `user_grant + availableLevel=normal`，无需 AGC ACL；在 2in1 上实测弹窗「允许访问文档文件夹」→ 授权成功 → 目录创建于 `/storage/Users/currentUser/Documents/<仓库名>`。手机端申请会返回 `authResults=2`（能力不支持），因此不做入口。

## 近期变更（2026-12-13，半模态面板嵌套滚动导致内容不可达）

- **问题（issue #6 反馈）**：手机端同步设置面板的冲突文件、回收站条目在窄屏上触达不到，用户描述为「没有滚动条」。
- **根因（经 a11y dump `bounds` vs `origBounds` 实证）**：`bindSheet` 的 `SheetPage` 本身就是一个 `Scroll`；六个面板又在 builder 里套了一层 `Scroll().flexShrink(1)`，形成嵌套滚动。内容溢出时内层 `Scroll` 的子节点被裁到视口高度（`scrollable=false`），外层系统滚动的可滚动范围又被内层的裁剪高度卡住——多次上滑后内容停在固定位置（实测卡在「正文字体」）。**不是 detent 档位问题**，改 `[SheetSize.MEDIUM, SheetSize.LARGE]` 只是绕过症状。
- **修复**：`SyncSettingsSheet` / `SettingsSheet` / `TrashSheet` / `HistorySheet` / `TemplateSheet` / `VaultManagerSheet` 删除内层 `Scroll`，内容直接交系统 sheet 滚动。面板短内容时 `FIT_CONTENT` 高度自适应不变；长内容时由系统滚动，回收站 116 条可一路滚到「清空回收站」。
- **验证**：5557（Mate 90 Pro 窄屏）外观面板由「卡在正文字体」变为可滚到「主题模式」；回收站 116 条（bosidian 仓库）滚到「清空回收站」；模板面板/设置面板正常；5559 平板 sheet 宽度上限与布局正常。
- **遗留**：键盘弹起时系统 sheet 的 `scrollable` 不随视口重算（关闭键盘后可滚），属系统 sheet 行为，未在本次修复范围内；`DialogHost` 为自定义对话框（非 bindSheet），其内部 Scroll 有确定高度，保持不变。

## 近期变更（2026-12-13，WebDAV 真实服务端端到端冒烟 + 只读探测脚本）

- **`scripts/webdav-probe.ps1`（新增）**：外部只读探测脚本，仅发 OPTIONS + PROPFIND（Depth 0/1/∞），零写操作、可安全直打生产服务器；输出 DAV/Allow 响应头与三深度状态码，并给出判定——全 207 → 走 `propfindRecursive` 快路径；∞ 被拒（403/405 等）→ BFS Depth:1 回退。基于 `System.Net.Http.HttpClient`（PS 5.1 的 `Invoke-WebRequest` 不支持 PROPFIND），`-AllowAutoRedirect=$false`、`-Insecure` 可忽略自签证书。对本机 wsgidav（全 207 → 快路径）与拒 ∞ 代理（403 → BFS 回退）两条判定路径均实测通过。
- **本机真实服务端冒烟环境（临时，不入库）**：`pip install wsgidav cheroot`（仅 Python 用户环境），`wsgidav 4.4.1` 起 `0.0.0.0:8765`（basic auth test/test，root 为 tmp 临时目录）；另写 `reject-infinity-proxy.py`（tmp，8766 反向代理，PROPFIND Depth:infinity → 403，模拟 Apache `DavDepthInfinity off`），冒烟后已关停。以后要重建 wsgidav 环境：最小配置 `{"host":"0.0.0.0","port":8765,"provider_mapping":{"/":{"class":"wsgidav.fs_dav_provider.FilesystemProvider","args":["<空临时目录>"]}},"simple_dc":{"user_mapping":{"*":{"test":{"password":"test"}}}}}` 存为 `wsgidav.json`，`wsgidav --config wsgidav.json` 启动，App 侧配置 `http://<宿主机LAN-IP>:8765/`；注意 Windows 防火墙需放行 8765 入站（模拟器→宿主机方向）。
- **模拟器 5555 装机端到端冒烟（三幕全绿）**：① 首同步——UI 自动化配置服务器/账号/密码后触发，状态行「同步完成（上传 14 · 下载 0）」，服务端落盘 14 篇 + `bookmarks.json` + `manifest.json`；服务端日志证实计划路径：∞ PROPFIND 404 → 回退 BFS Depth:1 → `MKCOL` 自愈 → PUT 409→重试韧性路径。② 删除软删——长按笔记→移入回收站→再同步，状态行「同步完成（上传 0 · 下载 13 · 移入远端回收站 1 · 保留远端未删 0）」，服务端 MOVE 绝对 URL Destination → 201，`.trash/20261213153921_会议纪要-2026-12-07.md` 落盘、原文件移除。③ 拒 ∞ 服务端 BFS 回退——URL 切到 8766 再同步，状态行「同步完成（上传 0 · 下载 0）」，代理日志轨迹 = ∞ PROPFIND 403 → Depth:1 逐层 BFS（根 → Templates/日记/示例 → 日记/2026-12），hilog `propfind depth-infinity failed (403), fallback to depth-1 bfs`，与修复③设计完全一致。
- **附带实证**：401 错误文案携带 `[webdav GET list]` action 标签（修复④用户可见）；hilog 捕获 2300052（server returned nothing）瞬时错误 3 次指数退避重试（241/1369/3572ms），重试机制工作正常；冒烟后 App URL 已恢复 8765 并复验同步成功。
- **冒烟方法论沉淀（模拟器 UI 自动化）**：OHOS 退格键码为 **2055**（KEYCODE_DEL，非 Linux 的 14/67），`uinput -K` 连发过快会丢事件（需 `sleep 0.04+`）；TextInput 聚焦是 `ui text` 生效前提，且**每次输入前必须点击目标字段**（弹窗开关会使 sheet 重排移位，旧坐标易落错字段——本次曾把密码输进 URL 字段）；表单靠 onChange 逐字段保存，`清除配置` 后未触碰的字段不会回存，需重输触发。

## 近期变更（2026-12-13，WebDAV 协议层抽离 + 4 项确定性 HTTP 修复）

- **Step 1 协议层抽离（提交 6a30ad0）**：`WebDavProvider.ets` 从 1516 行拆出纯协议层 `WebDavProtocol.ets`（393 行）——数据模型（`PropfindItem`/`WebDavManifestRaw`/`WebDavFileRaw`）、XML/清单解析（`assertMultistatusPayload`/`parseMultistatus`/`parseManifest`）、URL/路径（`buildBaseUrl`/`encodePath`/`hrefToRelative` 等）、Header/错误（`headerValueOf`/`describeCode`/`isRetryableStatus` 等）全部迁为顶层导出函数；新增 `WebDavProtocol.test.ets` 29 用例（D:/d: 前缀、`&amp;` 反转义、`../` 与反斜杠拦截、子串防错位、异常 Content-Length 等），provider 棘轮基线随之下调 1516→1140。
- **Step 2 四项确定性 HTTP 修复**：① `sendOnce`/`streamFetchOnce` 显式 `usingCache: false`——防系统 HTTP 缓存返回旧 manifest/旧笔记/过期 302；② `buildHeaders()` 不再默认注入 `Content-Type`，8 个 PUT 调用点改传类常量 `TEXT_PUT_HEADERS`/`BINARY_PUT_HEADERS`（GET/HEAD/MKCOL/MOVE 不带无意义 Content-Type，PROPFIND 自带 XML 声明）；③ `propfindRecursive` 仅 401 上抛（不浪费认证尝试、防喂大防暴力破解计数），其余非 2xx（400/403/404/405/500/501/502/507 等）一律返回 null 回退逐层 Depth:1 BFS——首轮 404 由 `ensureRemoteRoot()` 自愈，网关拒大递归也能走通；④ `describeCode` 全部已知码文案统一携带 `[action]` 标签、WebDavProvider 16 处调用点 action 升级为带 HTTP 方法（如 `[webdav PUT push]`、`[webdav MKCOL mkdir]`），MOVE 对绝对 URL Destination 报 502 **或 400** 均降级纯路径形式重试（403 语义不动）。
- **基线上调决策（1140→1155，+15 行）**：净增全部来自四项修复的注释与 `usingCache` 显式字段，属"修复型增长"而非功能膨胀；无子组件可提取（均为方法内字段/分支修改），故按棘轮规则记录决策后上调。后续在 WebDavProvider 内新增功能仍须走提取路线。
- **验证（2026-12-13）**：arkts_check 零错；`default@default` 单测 83/83（describeCode 断言加强为 `[action]` 标签校验）；`devecocli build` SUCCESS；audit-guard FAIL=0。

## 近期变更（2026-12-13，收藏页排序行常驻模糊修复 + 帧率采集结论 + 解析基线与视口清查收尾）

- **收藏页「排序」行常驻模糊（真机 Bug）修复**：现象 = 笔记列表滚动到中途后进入收藏分段，「排序 默认 最近修改 文件名」一行永久发虚，且收藏列表条目少不可滚动、无法自行解除。根因 = `HdsNavigation` 顶栏 `IMMERSIVE_GRADIENT_BLUR` 是**单例状态**、按已绑定滚动容器的滚动事件驱动；`filesPage` 用 `bindToScrollable` 同时绑定 4 个容器（笔记/收藏 × 列表/宫格），隐藏的笔记列表停在旧偏移持续把模糊态"钉"在激活位；`selectFilesSegment` 只把**目标**分段 `scrollEdge(Top)`，故进入收藏时无新滚动事件，模糊态不重算。顶栏 `MaskBlur` 节点实测范围 `[0,168][1272,658]`，其软边下探区恰好覆盖排序行（y567-647），因此该行被常驻模糊。修复 = 只绑定**当前活动分段**的滚动容器（`filesSegment` 三元切换绑定），点击与滑动切段两条路径均重算。验证（排序行区域梯度能量，清晰≈15 / 模糊≈2）：5557 旧包 2.16 → 新包 15.16（点击+滑动两路径）；5555 折叠 16.25、5559 平板 15.71（均为确认滚动后切段）；滚动中顶栏模糊仍正常（2.11），未削弱沉浸效果。真机 MRT-AL10 复验：卸载 AGC 版后 debug 包仍报 `install provision type not same`(9568286)，根因是**隐私空间残留同包名发布签名记录**（`bm uninstall` 报 304、`bm clean` 无效），用户在隐私空间删除旧版后装机成功；复验排序行 13.43（清晰参考 13.55）、滑动切段 13.43、滚动中模糊 1.54，点击/滑动两路径均通过。
- **帧率实测结论（任务 1，只测不改）**：x86 模拟器**无法采集有效帧率**——`SP_daemon -f/-profilerfps/-ohtestfps` 在确认真实滚动（`snapshot_display` 中途截图佐证）时 fps 恒 0/NA；`hidumper -s RenderService -a "<win> hitchs"` 冷启动（必产生慢帧）仍全 0；`hisysevent -rd` 查询挂起。5557/5559 两机一致，判定为模拟器 composer 结构性缺口（非应用问题）。**真机 nova 14 Ultra（MRT-AL10，HarmonyOS 7.0.0.111）补测**：`SP_daemon -f -PKG com.mrsong.onionnote` + `uinput` 交替拖拽滚动长笔记，稳态 15 个采样均值 **119.5fps**（120Hz 屏，min 119）；1832 帧中 >16.67ms 仅 4 帧（0.2%）、>33ms 1 帧、平均帧时 8.55ms。结论：HDS 沉浸模糊滚动**无需降级策略**，不立新任务。
- **解析性能基线**：合成文档 `MarkdownParser` 单线程耗时 10KB≈42ms / 200KB≈965ms / 600KB≈3035ms，线性 ~5ms/KB、无 O(n²)；`openNoteInternal` 已单次解析 + openToken 守卫、`refreshNoteInfo` 走 RDB——热路径无免费优化空间；TaskPool 卸载按红线 7（机制三次法则）暂缓，触发条件 = 真实用户大文档卡顿反馈或真机典型笔记解析 >16ms。
- **手写视口跟踪清查**：`DialogHost` 的 `scrollMaxHeightVp` 化石状态删除，两处调用内联为 `.constraintSize({ maxHeight: 260 })`；其余 `onAreaChange` 用途均合法（bindSheet 系统避让已覆盖键盘场景）。
- **验证（2026-12-13）**：audit-guard FAIL=0（DesignIndex 4740/4882，净 -2 行）；`markdown@default` 单测 94/94；`devecocli build` SUCCESS。

## 近期变更（2026-12-12，第二轮复盘：规则有效性审计 + 类级根因沉淀 + 棘轮全量化）

对 12-10/12-11 沉淀的规则做有效性审计后的按类补齐（分析详见当轮会话报告，规则全文见 AGENTS.md「2026-12-12 复盘补充」红线 11-14）：

- **规则拦截战绩**：红线 5（系统组件优先）实测消灭整类手写浮层 Bug；红线 8 棘轮止住 DesignIndex 增长（4742/4882 持稳）；红线 6（API 预检）在 v1.6.3 批次全程生效；会话补记零滞后。**漏网类别**：BlockParser OOM（`isListItem`/`parseList` 空白类双实现漂移，属「代码级事实多源」病，无任何门禁覆盖）、NoteInfoPanel 属性编辑（V2 身份语义 + 异步竞态，红线 2 写得过窄只管 ForEach 键）、SettingsSheet 5 天 +494 行（棘轮只压一个文件，增长位移到别处——九头蛇效应）。
- **对抗性语料回归落地**：`features/markdown/src/test/LocalUnit.test.ets` 新增 `parsesSeededAdversarialCorpusWithoutHangOrThrow`——固定种子（20261212）LCG 生成 120 篇 × 40 行混排语料（NBSP/全角/em 空白 × 块级触发符 × 行内语法），断言解析有限步完成、块数 ≥1、同种子双跑结果一致（防解析器实例状态泄漏）。93/93 通过。
- **audit-guard 门禁 8 棘轮全量化**：per-file 基线从 DesignIndex 单文件扩展为 8 文件（DesignIndex 4882、VaultViewModel 3776、WysiwygEditorEngine 3748、WorkspaceView 1908、EditorPane 1815、SettingsSheet 880、SyncEngine 1535、WebDavProvider 1516，均为 2026-12-12 冻结值）；基线文件内净增行即 FAIL，提取重构下调基线永远允许。
- **SKILL 同步**：quality-gate 第 4 节新增 5 项检查（事实单源、对抗性语料+真机冒烟、per-file 棘轮、提交卫生与发布解耦）。
- **验证**：audit-guard FAIL=0（8 棘轮全 PASS）；`markdown@default` 单测 93/93；`devecocli build` SUCCESS。

## 近期变更（2026-12-12，v1.6.3 P0+P1 体验精修：所见分割线/空行韵律 + 日记目录自定义 + 同步轻提示 + 排版与字体导入）

围绕 GitHub Issue #4/#5/#6 实施一揽子 P0+P1 改进，按官方 ArkUI/Font API 与不变量收口实现：

- **#6.2 WYSIWYG 分隔线防折行（`WysiwygTriggers.computeHrMetrics` + `WysiwygStyleHelper` + `WysiwygEditorEngine`）**：
  - 保持 20 个 `─` 字符与 span 长度不变量不变，按 `contentWidthVp` 与字号通过 `computeHrMetrics` 自适应收敛分割线字号及负 `letterSpacing`（`-1/-2`），并固定 `'HarmonyOS Sans'` 防止自定义正文字体宽字符度量溢出；`setContentWidthVp` / 排版切换时调用 `refreshHrLines` 就地更新现有分割线段落样式。
- **#5.1 WYSIWYG 空行与段落间距韵律（`WysiwygStyleHelper` + `WysiwygEditorEngine` + `MdBlockSpacing`）**：
  - 原 `WysiwygCodec` 已解析 `tightBreakAfter`，但 `WysiwygStyleHelper.buildParagraphStyle` 一律固定 `paragraphSpacing: 8` 且 `paragraphEqual` 漏比 `tightBreakAfter`。现正文 `tightBreakAfter === true` 收紧至紧凑行距（`3 * scale`）而真实空行分隔使用段落间距（`Math.round(12 * scale)`），列表与引用按下一段同组连续判定避免列表项内部被误拉大；`MdBlockSpacing.topGap` 同步支持 `paragraphSpacingScale`（`0.5..2.0`）。
- **#4.2 WebDAV 同步完成轻提示与防刷屏（`SyncViewModel` + `SyncSettingsSheet` + `DesignIndex`）**：
  - `SyncViewModel` 新增 `@Trace syncSuccessToast`（默认开启，持久化）与独立回调 `onSyncSuccessNotice`（避免复用重索引回调触发无谓重建）。仅在开关开启且「用户手动触发或存在实际文件变更（上传/下载/移除/收藏合并）」时展示简要 toast，后台自动同步无变更静默完成。
- **#6.1 日记独立保存目录与按年月分卷开关（`VaultPath` + `VaultViewModel` + `SettingsSheet`）**：
  - `VaultPath.dailyNotePath` / `dailyNoteCandidates` 参数化支持自定义根目录 `dailyNoteFolder`（默认 `'日记'`，空串即根目录）与 `dailyNoteMonthlySubdir`（默认开启），并保留「同目录另一布局 → `日记/` 分月/平铺 → 根目录 `YYYY-MM-DD.md`」兜底兼容，确保旧日记在日历与快捷入口持续可见。`VaultViewModel` 全链接入 `findExistingDailyPathFromTree`、`findExistingDailyPath`、`openDailyNoteByDate` 与 `appendQuickNote`，并在 `SettingsSheet` 「编辑与新建」区块提供输入框 + 目录快捷胶囊 + 开关。
- **#4.1 阅读/编辑排版微调与本地字体导入（`TypographyFontHelper` + `VaultViewModel` + `SettingsSheet` + `Md*` + `Wysiwyg*`）**：
  - 全仓新增并持久化 `lineHeightScale`（`1.2..2.2`）、`paragraphSpacingScale`（`0.6..2.0`）、`letterSpacing`（`-0.5..3.0 fp`）及自定义正文字体：`TypographyFontHelper` 通过 `DocumentViewPicker` 选取 `.ttf/.otf/.ttc` 拷贝至应用沙箱 `custom_fonts/font_<timestamp>.<ext>` 并调用 `UIContext.getFont().registerFont`（唯一别名防 ArkUI 字体缓存碰撞、替换时清理旧文件）；阅读态（`MdDocumentView`/`MdBlockView`/`MdInlineText`）与所见编辑态（`WysiwygStyleHelper`/`WysiwygEditorEngine`/`WysiwygEditor`/`EditorPane`）实时联动，同时保留代码块/行内代码/公式 `'monospace'` 与分割线 `'HarmonyOS Sans'` 不被误覆盖。
- **验证（2026-12-12）**：
  - `devecocli check arkts` 0 编译错误；`devecocli build` 构建成功；三模块本地单测全部通过（`markdown@default` 92/92、`vault@default` 36/36、`default@default` 54/54，合计 182 项全绿）。
  - 在 `5557` (Mate 90 Pro ~366vp 窄屏)、`5555` (Huawei_2in1_Foldable) 与 `5559` (MatePad Pro 13) 完成装机与 UI 实测：窄屏与宽屏所见编辑模式下分隔线单行闭合、单换行与空行段距清晰区分，外观排版微调滑块与双段实时预览、自定义字体导入入口、WebDAV 同步完成轻提示开关及实况提示气泡、新建日记目录快捷选择与按月分卷开关均表现正常。

## 近期变更（2026-12-11，阅读态远程图片渲染 + 「加载远程图片」开关 + 阅读态「复制全文」）

对齐 Obsidian 徽章渲染体验并缓解阅读态跨段复制的结构限制：

- **远程图片渲染根因修复（`features/markdown` + `VaultViewModel`）**：
  - 根因一：`VaultViewModel.resolveAsset` 的 http(s) 直通分支写在 `selectedPath` 为空的死分支里（6132260 引入），打开笔记后远程 URL 全部走仓内 AttachmentResolver 失败返回空串。修复：http(s) 直通提升到函数入口，受新 `@Trace loadRemoteImages`（默认 true）门控。
  - 根因二：`BlockParser.parseMediaBlock` 按尾部扩展名判图片，shields.io 带 query 串的 URL 被判为 EMBED 渲染成空块。修复：http(s) 目标在 media 块解析中直接判 IMAGE（Obsidian 同语义：`![](url)` 语法本身即声明媒体意图）；`isImageTarget` 先剥 query/fragment 再查扩展名（`x.png?v=2` 也命中）。
  - `MdBlockView` 远程块级图改自然尺寸 + `constraintSize maxWidth 100%`（`width()` 不收 undefined，实证 SDK 签名后用双分支 builder）；本地图片行为不变。编辑态随 `resolveAsset` 修复自动生效（`resolveImageSpanOptions` 对 http 探测失败走兜底尺寸，编辑态徽章偏大为已知限制）。
- **「加载远程图片」设置开关**：`SettingsSheet` 编辑器交互区块新增 Toggle 行（仿 doubleTapToEdit 模式），`VaultViewModel.loadPreferences` 持久化；OFF 时 `resolveAsset` 对 http(s) 返回空，阅读态块塌陷为空、开关状态跨重启保持。
- **阅读态「复制全文」菜单项**：ArkUI `Text` 选区不跨组件（结构限制非回归，70d551d 起从未可能；Obsidian 可跨段因 HTML 单文档、Notion 因自绘选择层，均不适用），经用户确认不重写渲染架构，改为 `NoteActionHelper.copyNoteAction`（pasteboard 纯文本，内容取 `editMode ? draftBuffer : noteContent`）挂入 `EditorPane` 右上操作菜单首项，图标 `sys.symbol.doc_filled_on_doc`（`doc_on_doc` 经 build 证实非 SDK 合法符号名，`id_defined.json` 为权威清单）。
- **验证（2026-12-11）**：`markdown` 单测新增 4 例（远程带 query 徽章→IMAGE、远程 wiki svg?query→IMAGE、isImageTarget strip query/fragment 断言）90/90 全绿；`devecocli build` SUCCESS；三模拟器装机实测全过——5555 Mate 90 Pro：shields.io 绿/橙徽章渲染、开关 OFF 熄灭且重启持久化、恢复 ON、复制全文 toast「已复制笔记全文」；5557 Mate X7 展开宽分栏徽章渲染；5559 二合一折叠自由窗口徽章渲染（首帧空白为网络延迟，等待后正常）。回滚点 705755d。

## 近期变更（2026-12-11，P2 官方组件化全量收尾：bindSheet / openCustomDialog / HdsSnackBar / FAB ContextMenu）

完成 2026-12-09 规划的 P2 全部系统组件化迁移、视觉一致性清理与补验证项：

- **剩余 8 个半模态浮层全量迁移至系统 `.bindSheet()`**：
  - `WorkspaceView` 侧：`CalendarSheet`（`FIT_CONTENT`/`LARGE` + 自适应周行高 + 切月圆钮 `Stack` 居中修正）、`QuickNoteSheet`（`FIT_CONTENT` + 系统键盘避让）、`HandwriteSheet`（`520/LARGE` + `onWillDismiss` 拦截 `DismissReason.SLIDE_DOWN` 防画布向下笔迹误关）、`RecentNotesPanel`（`MEDIUM/LARGE` + `nestedScroll`）、`SearchOverlay`（`LARGE/MEDIUM` + `nestedScroll`）、`CommandPalette` / `QuickSwitcher`（`SheetType.CENTER`、`MEDIUM/LARGE`，`QuickSwitcher.onDisappear` 复位 `splitPickMode`）。
  - `EditorPane` 侧：`WysiwygTableSheet` 迁至 `SheetType.CENTER` `.bindSheet()`，删除手写 `design_dim` 全屏遮罩与手动 `viewportHeightVp` 计算。
  - 全仓其余业务半模态（`SettingsSheet`、`VaultManagerSheet`、`SyncSettingsSheet`、`TemplateSheet`、`TrashSheet`、`HistorySheet`）此前已接入 `.bindSheet()`；仅 `ImagePreviewOverlay` 保留为全屏手势看图灯箱（非半模态表单）。
- **`DialogHost` 迁移至系统 `promptAction.openCustomDialog`**：
  - `DialogHost.ets` 新增 `DialogHostParams` + `DesignDialogHandle`（封装 `ComponentContent` 构建、`openCustomDialog` 居中/蒙层/自动取消与 `onDidDisappear` 节点 `dispose()`）；`DesignIndex` 与 `WorkspaceView` 同步清理死 `@Event onRequestCreateVault` 及手写弹窗返回链。
  - API 选型预检结论：ArkTS `@ComponentV2` 下 `@CustomDialog` 存在代际兼容限制，官方推荐 `UIContext.getPromptAction().openCustomDialog(ComponentContent, BaseDialogOptions)`，默认 `KeyboardAvoidMode.DEFAULT` 自动完成软键盘抬升避让（5555 窄屏重命名弹窗实测软键盘弹出零溢出）。
- **FAB 系统菜单 + 删除 `HdsSnackBar` 撤销 + 残余黑块清理**：
  - `DesignIndex` FAB（`+`）改用 `.bindContextMenu(this.fabMenuBuilder(), ResponseType.LongPress, { placement: Placement.Top })`（API 预检 pitfall：`isShow` 双向绑定重载是纯状态驱动、不响应长按，必须使用旧签名 + `ResponseType.LongPress`），删除 `showFabMenu`/`fabLongPressConsumed`/`fabMenuOverlay`/`overlayScrim`。
  - `VaultManager.trashFolder` 新增 `TrashMoveRecord` + `restoreNoteTo`，`VaultViewModel` 新增 `undoTrash`，`NoteActionHelper.showTrashUndoSnackBar` 与 `TemplateSheet` / `WorkspaceView` / `DesignIndex` 统一接入 5 秒 `HdsSnackBar` 撤销提示（点击「撤销」原路恢复文件并重建父目录）。
  - `SettingsSheet`（`newNoteLocationMode`/`themeMode`）、`DesignIndex.tagSortPill`、`SearchOverlay.tagSortChip` 全部去除 `design_text_primary` 黑底白字，统一改用 `design_accent_weak` + `design_accent`。
- **可选 HDS 组件评估结论（不迁移原因归档）**：
  - `HdsTabs`（`barFloatingStyle`）：查阅官方 API 文档确认 `HdsTabs` 为页面级根 `Tabs` 容器，与本项目宽屏 `Navigation Split` + 左侧 80vp `railBar` + 窄屏分离式独立 FAB（含 `bindContextMenu`）架构不兼容，保持现有双形态胶囊底栏 + `railBar`。
  - `HdsListItemCard`：与当前莫兰迪 5 色纸感卡片 / 时间线 / 书架宫格三形态视觉体系冲突，保持 `HomeNoteCards` 自定义卡片。
- **单测环境解耦修复**：`NoteActionHelper` 引入 `@kit.UIDesignKit`（`HdsSnackBar`）后导致 Node hypium 本地单测运行时加载卡死；将纯字符串函数 `noteTitleFromPath` 归位至无 UI 依赖的 `EditorTextUtils.ets`（`NoteActionHelper` 保留导出兼容），`default@default` 单测恢复 13s 内稳定通过。
- **验证（2026-12-11）**：`devecocli check arkts` 0 真实错误；`devecocli build` 成功；三模块单元测试全绿（`markdown` 86/86、`vault` 35/35、`default` 54/54）；4 台在线模拟器重装最新 HAP（`5555` Mate 90 Pro 窄屏浅色、`5557` Mate X7 折叠深色、`5559` Huawei_2in1_Foldable 桌面 Split、`5563` MateBook Pro 2in1）实测覆盖：FAB 长按 `ContextMenu`、删除 `HdsSnackBar` 撤销条、重命名 `openCustomDialog` 无键盘与软键盘弹出避让、`CalendarSheet`/`SearchOverlay`/`RecentNotesPanel`/`CommandPalette`/`QuickSwitcher` `bindSheet`、深色 `tagSortPill` 与 `SettingsSheet` 胶囊、以及阅读页向下滚动顶栏由透明变为毛玻璃。
- **任务文档先行制度落地（同日）**：AGENTS.md 新增「任务文档先行制度（2026-12-11 定稿）」小节；新建 `doc/TASKS.md` 任务看板（条目模板 + 进行中/已完成分区，非平凡任务开工前建条目、状态变化即更新）；quality-gate SKILL.md 第 4 节新增 Task Doc-First 检查项；修正 AGENTS.md 设备表端口漂移（与上表 12-11 实测一致）。同轮完成全仓架构复盘（136 提交历史 + 近 5 日 17 提交规模/性能审查 + 认知成本地图）：认知成本 Top5 为 VaultViewModel 上帝 VM（103 公开方法/39 Trace/7 回调）、DesignIndex↔WorkspaceView↔EditorPane 三层交互状态重复（键盘模式/图片预览/toast/对话框/菜单各留一份）、模板插入链 5 入口、同步状态三层手工镜像、双搜索状态 + EditorPane 双编辑器路径；安全可删清单：VaultViewModel 死方法 `canGoBackNote`/`goBackNote`/`selectedNoteName`/`onTagSelected`（0 引用）、`NoteInfoSheet` 81 行纯转发包装、`noteTitleOf`/`noteTitleFromPath` 双实现；近 5 日最重提交 0887c94（2768+ 行按仓同步隔离）与 e3f6863（1492+ 行扩展加固）热路径走查无列表级回归，主要性能观察点为 HdsNavigation `IMMERSIVE_GRADIENT_BLUR` 三页滚动模糊在低端机需帧率实测。
- **P0 零风险清债（同日）**：执行复盘 P0 项——① 删除死特性「笔记返回历史」全链（VaultViewModel 死方法 `canGoBackNote`/`goBackNote`、`@Trace canGoBack` 与 `noteHistory` 字段及 6 处维护写入、`openNoteInternal` 的 `recordHistory` 参数）与死方法 `selectedNoteName`/`onTagSelected`；② noteTitle 纯函数单源化（删 `WorkspaceView.noteTitleOf` 与 DesignIndex 私有包装，全仓统一走 `EditorTextUtils.noteTitleFromPath`）；③ `NoteInfoSheet` 81 行纯转发包装并入唯一消费点 `WorkspaceView.infoPanelContent`（VM 绑定 + `confirmRemoveProperty` 二次确认就地内联，文件删除，`showGraphTab` 缺省 false 现状行为保留）。净 -63 行；`devecocli check arkts` 0 错误、`devecocli build` SUCCESS。
- **Nova 14 启动 OOM 崩溃根治与信息面板属性编辑架构修复（同日）**：
  - **BlockParser 死循环 OOM**：真机 Faultlogger（`jscrash-com.mrsong.onionnote-20020601-20261211172557`）证实崩溃点为 `BlockParser.parseList -> BlockParseResult OutOfMemoryError`（约 400MB JS 堆）。根因：`BlockParser.isListItem` 使用 `\s+`（匹配 `\u00A0` NBSP、`\u3000` 全角空格等 Unicode 空白），而 `ecf0619` 后 `parseList` 仅匹配 ASCII `[ \t]` 且无步进不变量保护，导致此类行反复以 `next === start` 退出并无限分配内存。现统一走 `BlockParser.matchListMarker` 并在 `parse()` / `parseList()` 强制严格前进不变量，补充回归单测（`markdown` 87/87）。
  - **NoteInfoPanel 属性刷新、行内隔离与写盘串行**：不采用易致 `TextInput` 失焦重建、Switch 重绑及掩盖内层/并发缺陷的外层值键方案，改为抽出 `@ObservedV2 PropertyRowModel` + `@ComponentV2 NotePropertyRow`：外层 `ForEach` 保持 `prop_${model.key}` 稳定身份并复用 `PropertyRowModel`（避免 `ForEach` 跳过同键子组件重绑定），通过 `@Trace property` 就地更新及 `@Trace generation` 在切换笔记（`noteKey`）时重置行内草稿；每行持有独立 `@Local listInput` / `editing`，修复内层列表项键为 `pv_${model.key}_${itemIndex}_${item}`，并加入乐观更新与 `Toggle` 幂等保护；同步在 `VaultViewModel` 为 `updateProperty`/`addProperty`/`removeProperty` 增加 `propertyOpChain` 串行队列与 `openToken`/路径上下文守卫，防止快速连击与切笔记覆盖写入。
  - **验证**：`devecocli check arkts` 0 错误；单测全绿；`devecocli build` SUCCESS；在 `5555`/`5557`/`5559` 三台模拟器与 Nova 14 Ultra 真机均完成最新 HAP 安装与保活启动，并在真机与 `5559` 实测连续追加多个 `tags` 列表项、删除中间项及跨笔记切换同 key 属性均即时正确刷新。

## 近期变更（2026-12-10，系统右键/长按菜单 + 收藏术语统一 + 全量复盘沉淀）

- **系统 ContextMenu 菜单锚定触发点**（`de70ffa`）：首页/工作台条目操作（长按、更多键、右键）统一 `bindContextMenu` isShown 模式 + 零尺寸锚点左上角定位（faqs-arkui-1509：底部/中心锚点触发 auto-adjust 会静默丢弃 offset 导致菜单滞留左上角）；按触发点下方空间选 BottomLeft/TopLeft；删除 `TreeItemMenuSheet`，笔记/目录操作统一共享菜单 builder。
- **收藏术语统一 + 分段计数实时刷新**（`8fb6904`）：用户可见文案「加入/取消书签」→「加入/取消收藏」（key 不变）；计数不刷新根因 = `TabSegmentButtonV2` 挂载期绑定 items、整体替换无效，`SegmentButtonV2Item` 为 `@ObservedV2`+`@Trace`，原地突变是唯一动态更新路径——DesignIndex 持有持久 items 实例并在 `@Computed` 内突变其 `@Trace text`。5555/5557/5559 实测通过。
- **近 5 日全量复盘沉淀**（详见当轮会话）：
  - `scripts/audit-guard.ps1` 新增 4 项门禁：① DesignIndex God-file 棘轮硬上限 4882 行（FAIL）；② 新增手写 `*Sheet.ets` 警告（系统组件优先）；③ string.json 新增「书签」字样警告（术语单源）；④ DEVELOPMENT.md 会话补记滞后警告（比对最近源码提交日期与最新小节日期）。教训：全角括号写在无 BOM 的 .ps1 内被 PS 5.1 按 ANSI 读成乱码致正则失配，已改 `[char]` 码位（与「严禁 Set-Content 重写中文文件」同根因）。
  - AGENTS.md「架构红线」新增 2026-12-10 复盘补充第 5-10 条：系统组件优先、API 选型预检、机制三次法则、God-file 棘轮、用户术语单源、会话补记。
  - `.agents/skills/onionnote-quality-gate/SKILL.md` 第 4 节同步新增对应检查清单项。

## 近期变更（2026-12-09，华为 HDS 官方组件化 P0/P1：沉浸光感顶栏 + 搜索页/工作台统一）

### 已完成
- **笔记/搜索/更多**三页顶栏统一为官方 `HdsNavigation`（`MINI` + `ScrollEffectType.IMMERSIVE_GRADIENT_BLUR` + `hdsMaterial.ADAPTIVE`），分段控件用 `TabSegmentButtonV2`（`module.json5` 已启用 `ohos.arkui.UIMaterial.state`）。
- 要点（均为实测坑）：
  - `originalStyle`/`scrollEffectStyle` 必须显式设文字/图标色，否则静止态默认白字；`blurRadius` 只放 `scrollEffectStyle`，放进 `originalStyle` 会让静止态首行内容发糊（见 `createImmersiveTitleBarStyle(scrolled)`）。
  - `titleBar` 需 `avoidLayoutSafeArea: true` 才避让状态栏；`menu.value` 内联写、带 `isEnabled: true`、图标直接 `$r('sys.symbol.*')`（`@Computed` + `SymbolGlyphModifier` 实测不渲染）；`subTitle` 用字符串（`subTitleBuilder` 仅 MODAL 生效）。
  - 列表/宫格的工具行放进 `List`/`Grid` 首个 Item 并配 `contentStartOffset`，内容才能滚入顶栏下方。
- 搜索页：原生 `Search` + `TabSegmentButtonV2`，删除手写模式药丸/拖拽热区/玻璃渐变状态。
- 底部胶囊：选中态改品牌紫（与宽屏 `railBar` 统一）、`design_glass_pill` 提亮、`BlurStyle.COMPONENT_REGULAR`；抽屉收起钮图标居中。
- 工作台（`EditorPane`/`WorkspaceView`/`MdDocumentView`）：顶栏统一 56vp，圆形毛玻璃操作钮；阅读态顶栏浮于正文之上，静止透明、滚动后毛玻璃（`MdDocumentView` 新增 `topOffsetVp`/`onScrollOffset`）；2in1 桌面端顶栏出现「编辑」主按钮并隐藏右下 FAB（触控平板/折叠屏保留 FAB）；Split 左右栏去掉悬浮卡片边距，改细分隔线。
- 注意：工作台目的地必须保持 `NavDestination`（外层是 `Navigation`；`HdsNavDestination` 会触发静态检查 `nav-destination-root-node`）。

### 下一步（P2，已于 2026-12-11 全部完成/评估归档）
1. ~~**半模态浮层 → 官方 `.bindSheet()`**~~ → **已完成**：`SettingsSheet`/`VaultManagerSheet`/`TemplateSheet`/`TrashSheet`/`SyncSettingsSheet`/`HistorySheet`/`CalendarSheet`/`QuickNoteSheet`/`HandwriteSheet`/`RecentNotesPanel`/`SearchOverlay`/`CommandPalette`/`QuickSwitcher`/`WysiwygTableSheet` 全量迁移。
2. ~~**菜单 → `.bindMenu()` / `.bindContextMenu()`**~~ → **已完成**：`TreeItemMenuSheet`（`de70ffa`）与 FAB 气泡菜单均已迁移系统 `ContextMenu`。
3. ~~**对话框**~~ → **已完成**：`DialogHost` 迁移至 `promptAction.openCustomDialog`（`ComponentContent`）；删除撤销接入 `HdsSnackBar`。
4. ~~**残余黑色实心小块**~~ → **已完成**：`SettingsSheet`、`DesignIndex.tagSortPill`、`SearchOverlay.tagSortChip` 均已改 `design_accent_weak` + `design_accent`。
5. ~~**可选**~~ → **已评估保留现状**：`HdsTabs` 与 `HdsListItemCard` 不适配 `Navigation Split` + `railBar` + 莫兰迪三形态卡片设计（详见 2026-12-11 记录）。
6. ~~**补验证**~~ → **已完成**：`5559` 长笔记阅读滚动顶栏透明→毛玻璃、`5555` Mate 90 Pro 全流程与软键盘避让、`5557` 深色态与 `5563` 2in1 实测通过。

## 近期变更（2026-12-06，Issue #1 PC 沉浸式适配 M4.5：Navigation Split 化 + 官方断点体系 + 宽分栏内容限宽）

> M4.5 形态定案：lg 断点 Split 分栏（首页=navBar 常驻、工作台=NavDestination 压栈）；宽屏 Split 砍掉工作台文件树栏（首页 navBar 承担浏览，工作台=编辑器+浮动信息面板）；转场全部吃系统（删自制 `DesignMotion.pagePushTransition`）。M4（桌面交互归一）、列表 lanes、graphPage 死代码、HDS token 迁移仍为 non-goal。

- **Navigation Split 化**（`DesignIndex.build`）：`Navigation.mode(isWide ? Split : Stack)`，工作台由全屏子视图改为 `navDestination(this.workspaceDestination)` 压栈；`navBarWidth(splitNavBarWidthVp())`（md 取 1/2、lg 取 2/5 屏宽，夹 [280, 560]vp）+ `navBarWidthRange([280, 640])` 允许用户拖宽 + `minContentWidth(360)`。折叠占位 Bug 修复：`onNavigationModeChange` 补推 `ensureSplitWorkspace()`——折叠展开瞬间在 onAreaChange 里 push 会被转场吞掉（faqs-arkui-409），切回单栏时系统自动弹出无交互占位页无需手动清理。
- **WorkspaceView Split 布局**（`splitWorkspaceLayout` + `WorkspaceLaunchSignal` seq 递增触发）：宽屏工作台=编辑器+浮动信息面板；`exitWorkspace`/`collapseWorkspaceToHome` 宽窄形态分叉；返回键先关全局浮层再下发工作台返回链。
- **宽分栏内容限宽居中**（步骤 4）：用户拖宽 navBar 后 search/more 两页内容列 `constraintSize({ maxWidth: WIDE_CONTENT_MAX_VP=420 })` + 现有 `Scroll.align(Alignment.Top)` 水平居中，玻璃顶栏保持通栏；files 列表不限宽作对照组；navBar ≤420vp 时零变化。弃 GridRow 方案：默认 navBar 下 span8 内容比手机还窄；限宽方案窄屏/默认宽度完全 no-op。
- **验证**（2026-12-06 四模拟器全装当日新包，a11y 几何实测）：5555（2in1，lg Split）navBar 560vp→swiper 480vp 时 search/more 内容精确 **420.0vp 居中**（两侧各 30vp 对称），拖宽 navBar 至 640vp→swiper 560vp 时仍 420.0vp（两侧 70vp）；files 卡片 448.9vp=swiper−2×16 通栏；默认窗口（navBar 445vp、swiper 365vp）内容全宽 no-op。5557 手机（窗口 365.7vp@560dpi）新旧包 a11y 树逐节点一致零回归；5559 Mate X7 展开（swiper 278vp）、5561 MateBook（swiper 360vp）均 no-op 全宽。M4.5 全链路四模拟器回归早前已 PASS（5555 Split 全链路 EmptyState/加载/Back/FAB 短按长按/模板二次触发/长按删除/标签检索、5559 折叠全周期、5561 冷启动恢复、5557）。
- **重装旧包教训**：5555 曾残留 13:08 旧包（限宽≈380vp 生效但值不符）导致 A/B 误判——验证前必须 `bm dump -n com.mrsong.onionnote` 核对 installTime；本轮四台全部重装当日包（5557 旧包已 6.7 天、5559 7.7 天、5561 2 小时）。**密度勘定**（`%LOCALAPPDATA%\Huawei\Emulator26.0\productConfig.json` + 几何反推）：5555=3296×2472@288dpi（1.8px/vp，展开态即配置态，此前「display 自发变更」系误判）；5557=1280×2832@560dpi（3.5px/vp）；a11y bounds 均为物理 px，vp 换算必须先定密度。PS5.1 `ConvertFrom-Json` 解析大 a11y dump 抛递归异常，改用 Node 解析（`build/scratch/parse-dump.js`、`parse-dump2.js`）。

## 近期变更（2026-12-06，Issue #1 PC 沉浸式适配 M3：玻璃光感顶栏 + 窗口拖拽热区 + 滚动玻璃渐变）

- **结构返工（关键 bug 修复）**：初版「wrapper Stack{玻璃层 height('100%'); 内容}」方案中玻璃层把 wrapper 撑满整页、内容被 Stack 默认居中（MateBook 实测顶栏落在 y879 而非顶部）。返工为最终结构：三页顶栏为页面 Stack 直接子节点，玻璃视觉=顶栏内容自身 `backgroundColor(glassOn ? design_glass_bg : Transparent)` 弹簧动画 + 常驻 `backgroundBlurStyle(BlurStyle.Thin)`；原 `topBarGlassLayer` builder 删除。
- **窗口拖拽热区**（`topBarDragHotzone` builder）：纯触摸兄弟层垫在顶栏之下、列表之上，高度由各顶栏 `.onAreaChange` 回填（`filesTopBarHeightVp/searchTopBarHeightVp/moreTopBarHeightVp`）；`.hitTestBehavior(isTargetDevice() ? Default : None)`——2in1 消费触摸调 `startWindowMoving()`（`mainWindow.startMoving()`，非自由窗 1300004 静默 catch），手机/折叠 None 穿透零回归。
- **滚动玻璃渐变**：files 主列表 `.onScrollIndex(first > 0)`、more Scroll `onDidScroll(offset > 4)` 两态切换 `filesGlassOn/moreGlassOn`，值变才 `animateTo + springMotion(0.4,0.9)`；search 常开。沉浸光感 metadata（`ohos.arkui.UIMaterial.state: enable`，module 级）只对弹窗/Navigation/Tabs 生效，自制 chrome 用系统材质原语（design_glass_bg + BlurStyle.Thin）。
- **验证**（四模拟器实测，2026-12-06）：2in1 Foldable 顶栏空白拖动→窗口精确随动（位移=拖动矢量）；上边缘拖拽=resize；三页顶栏顶置；MateBook 顶栏修复生效（y297 顶置，bug 时 y879 居中）且三页注入正常；Mate 90 Pro 三页顶栏 bounds 与 M2 完全一致零回归；Mate X7 展开 rail 三页 + 折叠手机布局均正常。滚动 tint（#3DFFFFFF 浅色）为设计上弱效果，像素采样 B 通道 +1.8 与理论值吻合。
- **验证方法论更新**：`uitest dumpLayout` 会包含**隐藏节点**（如关闭态抽屉），a11y 树结构≠视觉渲染，判定布局必须以截图像素采样（System.Drawing）或几何坐标为准；5555 触摸/点击注入实测正常（2026-11-11「注入无响应」结论过时，MateBook 5561 注入亦恢复）；`uinput -T -m x1 y1 x2 y2 ms` 可注入拖拽（窗口拖动/边缘 resize 均验证通过）。

## 近期变更（2026-12-06，Issue #1 PC 沉浸式适配 M2：2in1 窗口沉浸层 + 宽屏 navigation rail）

> 方案 A（M3 外壳进化）定稿：效果层永远用系统材质原语不手写 shader；布局自定义、路由 destination 化；M3 只做布局语言不做像素特效。HDS（方案 B）重评估触发条件（满足任二）：HDS 连续两大版本无破坏性变更 / HDS titleBar 能表达 M3 / 放弃 M3 身份。

- **沉浸窗口层**（新增 `defaultability/ImmersiveWindow.ets`，接入 `DefaultAbility.onWindowStageCreate` loadContent 回调）：仅 `deviceInfo.deviceType === '2in1'` 生效，`setWindowDecorVisible(false)` 隐藏系统标题栏（应用图标/标题/标题条消失，最小化/最大化/关闭三键保留并下沉页面区右上角）+ `setWindowDecorHeight(40)` + `setDecorButtonStyle`（28vp 按钮/12vp 间距）；`ENABLED` 常量 kill-switch 常驻，全链路 try/catch 静默降级（非装饰窗口报 801/1300004 直接回退系统标题栏）。
- **三键区避让**（`DesignIndex` / `WorkspaceView`）：`@Local decorAvoidWidthVp` 由 `getTitleButtonRect()` 初值 + `on('windowTitleButtonRectChange')` 订阅驱动（实测 right=0、width=131vp，避让 139vp 含 8vp 安全间距），首页 files/search/more 三页顶栏右 padding 与工作台宽屏三栏右缘整体左移避让；`aboutToDisappear` 解绑订阅。
- **宽屏 navigation rail**（`DesignIndex.homeContent` 重构）：`isWide`（≥600vp onAreaChange 断点）时首页由底部胶囊栏切换为左侧 80vp rail（56vp 页签单元、激活态玻璃胶囊高亮、底部 56vp FAB）；`homeSwiper` 提取为宽窄共用 builder；FAB 逻辑提取为 `fabButton(sizeVp)` 底栏/rail 共用；FAB 气泡菜单锚点按形态切换（宽屏锚 rail 底部左缘）。窄屏（<600vp）底部胶囊栏形态不变。
- **验证**（四模拟器实测）：MateBook Pro（2in1）标题栏消失、三键下沉 38vp 条带、顶栏玻璃圆钮避让三键区、rail+工作台三栏正常；Huawei_2in1_Foldable 沉浸+rail 生效；Mate 90 Pro 窄屏无回归；Mate X7 展开态正确走 rail（无沉浸，符合 deviceType 门控）。已知待办：隐藏标题栏后窗口拖拽依赖 hover 顶部唤起的系统浮动标题栏（37vp），M3 计划顶栏 `onTouch` → `startMoving()` 应用自有拖拽热区。

## 近期变更（2026-11-28，AGC 审核 UX/兼容性 4 项修复：图标尺寸、弹簧转场、HiDPI 离屏与响应式布局）

- **统一设备分级弹簧转场**（`common/src/main/ets/utils/DesignMotion.ets`）：根据屏幕物理对角线英寸与逻辑像素自适应页面/浮层时长（<8.5" 280ms、8.5"–12" 320ms、>12" 360ms），全仓替换 `Curve.Friction` 与编辑态/源码切换 0ms 硬切为 `curves.springCurve` + 位移/缩放淡入淡出；为 `WysiwygEditor` / `WysiwygEditorEngine` 补充 `detach()` 防止退场动画期防抖回调串写。
- **全端图标最小尺寸合规**（`common/src/main/ets/ui/MoreDotsIcon.ets`、`ic_more_horiz.svg`、`ic_menu_staggered.svg`）：消除微粒几何拼装图标，改为单节点 ≥16vp SVG；全仓小号 `SymbolGlyph` 补显式 `.width()`/`.height()`（≥14–18vp），消除紧凑字宽导致的 `<12vp`/`<8vp` 不通过项。
- **HiDPI 离屏画布与响应式防截断**：`WysiwygTableRenderer` / `WysiwygMarginCache` 升级 `LengthMetricsUnit.PX` 按 `densityPixels` 绘制原生高分位图；`WysiwygEditorEngine.resolveImageSpanOptions` 按真实尺寸 `ImageFit.Contain` 等比落排；`DesignIndex` 搜索标签广场改纵向 `Scroll + Flex(FlexWrap.Wrap)`、`filesToolbarRow` 去 `Blank()` 消除窄屏右溢出截断。
- **验证**：`devecocli check arkts`（39 文件）0 真实错误；`:markdown@default` 80/80、`:vault@default` 24/24 全通过；`devecocli build` 成功；三模拟器四形态（Mate 90 Pro、Mate X7 展开/折叠、MatePad Pro 13）实测图标 ≥14vp、无截断/模糊。

## 近期变更（2026-11-28，隐私同意架构切换：删除应用内首启门槛，交由应用市场托管系统弹窗）

合规复查发现**比 datashare 更严重的上架隐患**：应用在 AGC 用「协议中心托管」隐私声明时，官方《隐私管理服务》文档明确——首次打开系统会默认弹标准化隐私弹窗，"请勿在应用内自行实现弹窗展示隐私声明，否则发布审核将被驳回"（FAQ faqs-appgallery-84 即双弹窗真实驳回案例）。此前不知道系统弹窗存在：hdc/sideload 安装在上架前永远不弹系统弹窗（FAQ faqs-appgallery-67），模拟器测试存在结构性盲区，自建门槛浮层因此被误当成唯一方案。

- **架构决策（用户定案方案 A）**：隐私同意完全交由应用市场协议中心托管的系统标准弹窗（商店分发渠道自动生效）；GitHub sideload 版无任何同意门槛；**应用内严禁再自建首启同意弹窗/门槛**（托管+自建=双弹窗=审核驳回）。
- **删除首启门槛**：`DesignIndex.aboutToAppear` 改为直接 `startAppInit`；删除 `showPrivacyGate` 状态、`handlePrivacyAgree`/`handlePrivacyDisagree`、`onBackPress` 门槛拦截、门槛浮层挂载；`VaultViewModel.hasAgreedPrivacy`/`agreePrivacy` 死代码删除（存量 `privacyAgreed` preferences 键成孤儿，无害）。
- **应用内入口改网页跳转**：删除 PrivacyGateOverlay 组件文件与 string.json 16 条隐私文案（gate 4 条 + 政策正文 12 条）；SettingsSheet 关于页「隐私政策」行改为 `vm.openExternalLink` 跳转 AGC 托管协议网页（`PRIVACY_POLICY_URL = https://agreement-drcn.hispace.dbankcloud.cn/index.html?lang=zh&agreementId=2093566050594510080`），与 GitHub/License 行同模式；`onOpenPrivacy` 事件链整体移除。「应用内可持续访问隐私政策」合规要求由该跳转入口满足。
- 验证：`devecocli check arkts`（3 文件）0 错误；`devecocli build` exitCode=0；string.json 381 条解析合法；全项目无 privacy_gate/PrivacyGateOverlay/hasAgreedPrivacy 等残留引用。
- 后续如需运行时查同意状态/主动拉起标准弹窗：`@kit.AppGalleryKit` 的 `privacyManager`（`getAppPrivacyResult`/`requestAppPrivacyConsent`，需上架后真机，模拟器不支持）。

## 近期变更（2026-11-28，v1.5.5 AGC 上架准备：发布证书与发布签名 App Pack）

- **上架自检全通过**：敏感材料泄漏检查（git diff/包内条目）、权限（仅 INTERNET）、应用信息（v1.5.5/1000705、vendor=mrsong）、`devecocli build`、markdown 单测 80/80、`onionnote-1.5.5-signed.hap`（debug 签名装机包 4.65MB）。
- **应用内隐私政策与 AGC 托管版逐字对齐**（`462ea56`）：string.json 全文替换为托管版内容（标题/引言/四章正文/生效日期），PrivacyGateOverlay 渲染标题→日期→引言→四章→生效日期；check arkts + build 通过。
- **发布证书申请（AGC）**：keytool 首次 RSA 4096 被 AGC 拒"CSR 文件无效"，按 FAQ faqs-appgallery-69 改 **EC 256** 重新生成后通过；AGC 下发发布证书（华为 Root CA G2 → Developer Relations CA G2 → 叶子证书链）与发布 Profile（type=release、分发类型=app_gallery、有效期至 2029-11-28、bundle-name 一致、内嵌证书指纹一致）；密钥库密码换 36 位明文存 `release_key_password.txt`（密钥对不变）。
- **build-profile 双 product 方案失败回滚**：尝试 release signingConfig + release product 构建，hvigor 00303116 要求密码字段 ≥32 且为 material 目录加密密文，明文走不通；已全部回滚，日常构建链路（default + debug 签名）不动。
- **hap-sign-tool 发布签名成功**：release 模式构建 `onionnote-default-unsigned.app` → `sign-app`（SHA256withECDSA/localSign/发布证书+发布 Profile）→ `onionnote-1.5.5-release-signed.app`。
- **产物验证全通过**：`verify-app` success（摘要校验 true；输出文件须 `.cer` 后缀，`.pem` 报 11012005）；`verify-profile` 确认包内 Profile type=release；解包确认 hap 结构完整（module.json/ets/resources/pack.info 齐全）；5555 Mate 90 Pro 装机冒烟——发布签名 hap `hdc install` 成功、启动正常、隐私政策首启门槛浮层（托管版文案）正确渲染。
- **体积澄清（勿误判）**：release `.app` 仅 0.92MB vs debug hap 4.65MB——项目无 native 代码（hap 不含 .so），差异全部来自 release 混淆压缩 `modules.abc`（~4.4MB→1.7MB），内容完整。
- 发布打包流程已固化到 AGENTS.md「AGC 上架发布签名与打包流程」。

## 近期变更（2026-11-27，隐私政策浮层接线：AGC 上架合规最后一环）

承接 2026-11-26 的 `95b48d9`（PrivacyGateOverlay 组件 + PRIVACY.md + 19 条文案），本轮完成接线（`a16db82`）：

- **首启强制同意门槛**：`DesignIndex.aboutToAppear` 重构为先查 `VaultViewModel.hasAgreedPrivacy`（preferences `onionnote_preferences`、键 `privacyAgreed`，读失败按未同意）；同意→`startAppInit`（searchVm.setContext、syncVm.init、vm.init、AbilityContextHolder 回调注册、darkModeListener 全部后移），未同意→`showPrivacyGate` 全屏浮层遮蔽 + `onBackPress` 拦截返回键。「不同意」= `AbilityContextHolder.context.terminateSelf()` 退出应用；「同意」= 持久化后关门槛再 `startAppInit`——同意前不初始化任何数据、不建立网络连接（华为上架合规要求）。
- **设置内可持续访问**：SettingsSheet 关于页开源分组新增「隐私政策」行（`sys.symbol.lock_shield`），打开 `showPrivacyPolicy` 查看模式浮层（viewOnly：右上角 X、无同意/不同意按钮），返回键动画关闭。
- 验证：`devecocli check arkts` 4 文件 0 错误、单测 markdown 80/80 + vault 24/24 + default 47/47、签名构建成功；**三台模拟器全流程实测通过**——5555 Mate 90 Pro 窄屏（首启门槛→不同意退出→重启门槛重现→同意进入→重启跳过门槛（持久化）→关于页入口→查看浮层→返回键关闭）、5557 Mate X7 展开宽屏（门槛全屏遮蔽无拉伸、同意进入）、5559 MatePad 横屏（居中布局无错位、同意进入）。

## 近期变更（2026-11-26，dataview 勾选冻结行修复 + 编辑态点标题改名）

用户报告两 bug，均在 5555 Mate 90 Pro 模拟器实测复现→定位→修复→回归：

- **① Dataview TASK 勾选"卡住/复点反向改写"（ForEach 索引键复用陷阱）**：症状——跨笔记任务勾选后行不消失（末位行会消失）、反复点会把已完成任务悄悄翻回未完成、重开文件再点才正常。根因：`MdBlockView.dataViewTaskView` 的 ForEach 键生成器用数组下标 `dv_${index}_${checked}`；`toggleDataViewTask` 乐观翻转后把不匹配任务从 `dataTasks` 移除，剩余任务下标前移与被删行键相同，ArkUI ForEach"键相同即复用不重执行 builder"→复用被删任务的旧行（旧视觉+旧闭包）：勾选行冻结、再点触发旧对象翻转回写源文件、末位移除因键消失而正常。修复：`@Local dataTasksRev` 修订号在每次翻转时自增，键改身份+版本 `dv_${rev}_${path}_${lineNumber}_${checked}`（chips 键同理）——移除后剩余行键不变正确复用、被删行键消失立即销毁、rev bump 使组头（按 index 判断 needGroupHeader）随移除重算。实测：连续勾选非末位两行均立即消失、源文件 `[x]`+`✅ 日期` 写入正确、剩余行上移无冻结。
- **② 编辑模式点标题不能改名（须先保存再改）**：两层根因——(a) `EditorPane.editorHeader` 标题 onClick 有 `!this.vm.editMode` guard，编辑态点击无效；(b) 即使经侧栏长按改名，`renameNote → openNote → applyDocument` 无条件 `editMode=false` 把用户踢回预览。修复：去掉 (a) guard；`renameNote`/`moveNote` 开头捕获 `resumeEdit`，重开改用 `openNoteInternal(newPath, false)`（顺手修二阶问题：`openNote` 会把已不存在的旧路径压入返回历史，返回键打开死路径），重开后 `startEdit()` 恢复编辑会话（改名前脏草稿已随旧路径落盘，内容零丢失）。实测：新建笔记自动进入所见编辑态→点标题弹重命名对话框→改名→仍在编辑态（所见/取消/保存俱在）→继续输入保存，内容落盘到新名文件。
- UI 自动化经验：退格清空输入框用 `hdc shell uinput -K -d 2055 -u 2055`（KEYCODE_DEL=2055；`devecocli ui keyevent 2055` 无效）；对话框输入框点击位置决定光标落点（点击偏右置尾）；键盘弹出会使 DialogHost 上移，后续按钮坐标需重取 a11y dump。
- 验证：markdown 80/80、`devecocli check arkts` 3 个编辑文件 0 错误、`devecocli build` 签名构建成功、两 bug 全流程模拟器实测通过（测试数据已还原：2026-11-26.md 逐字节一致；测试笔记 uitest-rename-01 已移入回收站待用户清空）。

## 近期变更（2026-11-24，inline 转义往返重建 + `.tmp` 孤儿清理 + 分享扩展实测）

从第一性原理修复 v1.5.3 已知限制中的三项（先质疑问题定义、再推演二阶影响后动手）：

- **① inline 转义序列化往返丢失（信息论视角）**：`InlineParser` 消费 `\*` 等转义产出无标记文本，而 `WysiwygCodec` 序列化侧从 plain 文本"裸"生成 Markdown——投影回原文是有损的。修复 = 在序列化侧重建转义协议对偶（`escapePlainRun`）：
  - **规则表**：无条件转义 `` ` `` `*` `$`（防代码/强调/数学定界）；`\` 仅当下一字符为 ASCII 标点或位于 run 末尾；`_` 仅词界处；`~`/`=` 仅成对（next===同字符）或 run 末尾；`!` 仅 run 末字符且 exclaimUnsafe（防与前文拼接成 `![[`）；`#` 行首 + next 空格/`#`/`'` 或 isTagLikeAt；行首块级触发转义 `-` `+` `>` `|`、`<` next 字母/`/`/`!`、有序列表仅转义点号分隔符。
  - **刻意的非转义（勿"修复"）**：`[` 及其后随 `!` 不转义——EMBED/WIKI_LINK 片段在模型中是原文透传（`pushWikiMediaBlock`/walkMdInlines 产出 `plain('![[...]]')` 原文 inline），转义 `[` 会破坏 `![[嵌入笔记]]` 类内容往返（曾引入后被 80 用例中 2 例打回）；用户键入 `[[x]]` 自动成链是 Obsidian 预期行为。
  - **配套修复 InlineParser.parseWiki 既有潜伏 bug**：`isEmbed` 原只查源码前一位字符 `charAt(start-1)==='!'`，序列化器产出 `\!` 后被转义的 `!` 仍触发嵌入检测；新增 `isCharEscaped`（前导反斜杠奇偶计数，`\\!`/`\\\!` 均正确判别）豁免被转义的 `!`。
  - 转义在 `serializeInlines`/`inlineSourceOffset`/`inlineWysiwygOffset` 三处消费点语义一致；fast-path 依据 run 的 changed 标志。
- **② `.tmp` 固定名并发互踩（前提证伪）**：推演证明"并发互踩窗口"实际为零——`writeNote` 全同步写（open→write→close 无 await，JS 单线程不会交错），真实风险是**崩溃残留孤儿 `.tmp`**（进程在 rename 前被杀，文件永驻仓库目录）。修复走最小面：`VaultManager.deleteNote`/`relocateNote` 调 `removeStaleTempFile` 清理同名 `.tmp`；`writeNote`/`FileHistory.rollback` 补原子性契约注释。不修假问题（未引入唯一临时名/锁）。
- **③ 分享扩展实测（5555 Mate 90 Pro 模拟器，触摸注入本轮已恢复）**：
  - 注册合规性经 `bm dump` 与 Share Kit 文档双重确认（action `ohos.want.action.sendData` + entity `entity.system.share` + uris `general.markdown`/`general.plain-text`；文档明确 uri 内 `scheme` 为预留字段不参与匹配）。
  - **浏览器页面分享**（example.com → 菜单 → 分享）：系统面板正常弹出但 MySidian 正确缺席——浏览器分享的是 URL/hyperlink 型记录，不匹配 plain-text/markdown，属预期非缺陷。
  - **`.md` 文件分享 E2E**（浏览器经 GitLab raw `?inline=false` 强制下载 README.md 至用户存储 → 文件管理器长按 → 分享 → 全部 → MySidian）：`ShareExtensionAbility` 无头落盘 `README-20261124004744.md`（5869B 内容逐字节保真）、`note` 表登记、应用列表按"最近修改"置顶、打开渲染正常——**全链路通过**。
  - **`.txt` 文件分享 E2E**（同一文件改名 README.txt 再分享）：`general.plain-text` 分支匹配成功，落盘 `README.txt-20261124005849.md` + DB 登记通过。
  - 实测中发现并已修复：`saveAsNote` 标题清理原先只剥 `.md|.markdown`，`.txt` 源文件会把扩展名留在笔记名中间（`README.txt-<stamp>.md`）——已扩展剥离集合为 `md|markdown|txt|text|log|html?|org`（ShareExtensionAbility.ets）。
- 验证：markdown 80/80（新增 5 测试 + 2 组 escapedBang/realBang 回归断言）、vault 24/24、default 47/47；`devecocli check arkts` 5 个编辑文件 0 错误；`devecocli build` 签名构建成功。

## 近期变更（2026-11-23，WebDAV 读路径流式化 + 双重体积熔断）

从第一性原理修复 v1.5.3 已知限制「远端 `remote.size===0` 时读路径无体积上限（OOM 风险）」：

- **本质原因（信任边界错位）**：内存安全决策原先依赖服务器自报元数据（`remote.size`），而内存安全必须在消费点（读取本身）强制执行——服务器可谎报 size 或 PROPFIND/GET 之间内容变化（TOCTOU）。
- **新增 `SyncLimits.ets`（features/sync）**：`MAX_SYNC_FILE_BYTES`（64MB）、`STREAM_HARD_CAP_BYTES`（64MB + 1MB 余量）、`SyncOversizedError extends Error`（含 byteCount，消息不含 401/403/无权限等 fatal 关键字，不会被误判中止整轮）、纯函数 `isDeclaredOverCap`/`isStreamOverCap`——引擎与供应方共用的唯一体积上限来源。
- **WebDavProvider 流式重写**：`pull`/`pullBinary` 统一走 `streamToPath`（`requestInStream` 流式 GET，分块直写 `${destPath}.sync-tmp`，fsync + rename 原子替换；readTimeout 放宽 300000ms）；单次流内双防线——`headersReceive` 的 Content-Length 前置校验 + `dataReceive` 分块累计熔断（chunked 传输/谎报/无 Content-Length 均兜住），超限 destroy 连接并抛 `SyncOversizedError`；Content-Length 头解析大小写不敏感。
- **`sendOnce` 加 `maxLimit=STREAM_HARD_CAP_BYTES`**：修复潜在 bug——缓冲式请求默认 5MB 上限会截断大 PROPFIND/manifest/readRemote 响应；2300023/2300063（流式写入失败/超 maxLimit）映射为 SyncOversizedError。
- **引擎 oversized 语义（PullOutcome 三态）**：`pullRemote` 返回 ok/oversized/error；oversized 走静默跳过（记 warn 不计 itemErrors，与规划期超限跳过同哲学——超限是持续性状态，不应每轮永久报「失败」）；CHECK_CONTENT 探测、CONFLICT 二进制预载、`executeConflicts` 均 oversized 分支跳过本轮、基线不变下轮重试。规划期 size 检查保留为省带宽优化/防御纵深（强制点已移至供应方读取路径）。
- **历史包袱清理**：删除 `requestBinary` 包装（3 调用点改直调 request）、死代码 `writeText`/`writeBytes`/`toArrayBuffer`；pushBinary 改直调 `request(PUT)`。`pull`/`pullBinary` 统一后逐字节保真（原 writeText 解码再编码改为字节直落）。
- **ArkTS 坑位记录**：`arkts-limited-throw`——throw 语句不接受联合类型（含 null）变量，即使有 null 收窄；用数值状态位（`fuseBytes`）记熔断状态、throw 点现场构造 Error 解决。
- 验证：`devecocli check arkts` 0 错误；`devecocli build` exitCode=0（签名构建成功）；四模块单测全绿（default 47 / markdown 75 / vault 24，含新增 SyncLimitsTest 3 用例：熔断边界、hard cap 余量、错误类型语义）。

## 近期变更（2026-11-23，v1.5.3：全项目六域对抗性审查修复 40+ 项）

同步（Sync）/ 仓库（Vault）/ Markdown 解析 / WYSIWYG 编辑器 / 编辑 UI / ViewModel 六域并行复扫后的修复，数据损坏类优先：

- **A 批（同步引擎）**：`LocalCollectResult` 结构化收集结果（entries + oversizedPaths）；远端 429/503 限流自适应请求间距（pacing 衰减，对齐 sync-engine 插件惩罚策略）；冲突预载临时文件统一登记销毁（`preloadedTempPaths`）。
- **B 批（仓库管理）**：`restoreBackup` stash-swap 原子化；`syncIndex` conflicts/ 目录过滤；ZipTransfer 导入导出分块传输（大文件不再整包读入内存）；`FileHistory.nextStamp` 时间戳防碰撞；prop 值入库转义；`scanVault` 失败原子回滚。
- **C 批（Markdown 解析）**：ATX/Setext/table/media 块 `rawContent` 落库（渲染 ForEach key 稳定化，修复勾选不翻转/列表不刷新类问题）；`splitTableRow` 扫描式 `\|` 转义识别（不再误劈含转义管道的单元格）；`parseList` 软换行懒续行（缩进续行不再吞入列表项、任务标记随续行保留、块级起始行不再被误吞为续行、空行断开续行）；`MdDocumentView` ForEach key 含 `keyHash`（解析期算好，兜底 contentHash(rawContent)）。新增 7 个单测。
- **D 批（WYSIWYG 引擎，数据损坏防御）**：`deletionBreaksAtomicLine` 精确判定——表格/图片原子行允许整块删除与空行吸收，取消会产生合并损坏的边界删除（D1：前向/选区/兜底三重守卫 + IME 多行插入取消 + `spliceMetasMultiLine` 原子 lead 降级与被替换表格位图释放）；原子行行首退格取消、上一行非原子时光标移上一行末尾（D2）；撤销快照降频 `TYPING_SNAPSHOT_WINDOW_MS=2000`——纯文本输入期跳过按键内全量导出、结构变化/停顿同步补拍、删除路径不跳过（D3，撤销粒度 ≤2s 有界）。
- **E 批（编辑 UI）**：闪念追加编辑态以草稿为 base 且追加后立即落盘（防幽灵内容）；手写导出 `exportImage` async/await + try/finally 释放 PixelMap/ImagePacker；DialogHost 三处关闭前捕获 `PromptAction`（卸载后 toast 不再静默失败）。
- **F 批（复扫修复）**：
  - `saveProperties` 编辑态以 `draftBuffer` 为 base 重建 frontmatter（原从磁盘读旧正文覆盖草稿，用户未落盘正文编辑丢失）；
  - 数学块首行内容丢失（P1）：`$$x = 1` 开栏与内容同行时 `WysiwygCodec.consumeMathBlock` 与 `BlockParser.parseMath` 均丢弃首行——两处修复 + 4 断言单测；
  - `renameNote`/`moveNote` 改名/移动前先落盘脏草稿（原改名后 `openNote` 内 `saveDraft` 仍写旧 `selectedPath`，复活旧文件造成内容分叉）；`saveDraft` 写盘前快照（await 期间尾部按键不再产生“假已保存”）；
  - 同步超限文件结转（P2）：本地超限跳过的文件其远端清单条目与基线行在 `persistSyncState` 原样结转（原全量覆写 manifest/基线会丢哈希记录，退化为冲突/逐文件探测）；远端超限拉取仅记日志不再计 `itemErrors`（原每轮永久报“失败”）；
  - PROPFIND 200 非 multistatus 防误判（P2）：`assertMultistatusPayload` 校验响应体，网关 HTML 错误页不再被当作空远端（否则本地整库被误判“远端已删”批量进回收站）；
  - `restoreBackup` stash 保护漏洞（P2，B1 修复不完整）：stash 搬移纳入内层保护（搬移中途失败只合并搬回、不清空仓库）；回滚失败保留 stash 供人工恢复（外层 finally 不再无条件删除）；
  - ZipTransfer `copyFileToUri`：target 打开失败不再泄漏 source fd；`writeSync` 按返回值循环补写（部分写入不再产出截断导出文件）；
  - `MdPropertiesView` ForEach key 补 `listValue`/`rawBlock`；`FileHistory.rollback`/`writeNote` rename 失败清理 `.tmp` 残留。
- **编辑器复扫收编 15 项**：查找替换拒绝触及表格/图片原子行占位符（`rangeTouchesAtomicLine`）；期望文本分支泄漏修复（增量拼接与控制器全量一致时同步缓存消费期望）；`applyTableEdit` 先离屏渲染后提交（渲染失败零副作用）；EditorPane 异步定时器句柄统一管理（销毁/重入清除）；图片/附件选择器异步返回后会话校验（防插入已切换笔记）；`syncMetaCountToPlainText` 截断释放表格位图；文档切换重置撤销降频状态；imageMap 无限累积修剪；选区夹紧；死三目清理；IMAGE 行与 TABLE 行同走原子块守卫；源码模式程序化替换补撤销快照；任务勾选命中区按 `WysiwygMarginCache` 真实几何推导（indent*18+4，15vp）。
- **已知限制（本轮记录不修）**：~~inline 转义反斜杠往返丢失（`\*a\*` → `*a*`，InlineParser 丢 `\` 且序列化不还原，需重建转义往返协议）~~ → **已于 2026-11-24 修复**（escapePlainRun 转义协议对偶，见当日"近期变更"）；远端 `remote.size===0` 时读路径无体积上限（OOM 风险，需流式上限；**已于同日修复**，见上方流式熔断段落）；`syncIndex` 非事务化（中断留半索引，下轮全量自愈）；~~`.tmp` 固定名并发写互踩（同笔记并发保存窗口极小）~~ → **前提证伪并已于 2026-11-24 修复**（并发窗口实为零，真实风险为崩溃残留孤儿，deleteNote/relocateNote 清理，见当日"近期变更"）；`createVault` 半程失败留孤儿目录；`createBackup` 半程 zip 残留；TOCTOU（listFileSync/statSync 竞态）；闪念在编辑器中不实时显示（draftBuffer 非响应式，编辑器是权威来源）。
- 验证：`devecocli check arkts` 全轮次 0 错误；`devecocli build` exitCode=0（签名构建成功）；新增 11 个单测断言（Batch C 7 + Batch F 4）。

## 近期变更（2026-11-22，编辑工具栏命令化重构：参考 obsidian-editing-toolbar）

从信息架构层面重做底部编辑工具栏（此前 6→20 按钮一路加法、零分组、屏外按钮不可知），架构与语义对齐 obsidian-editing-toolbar 的命令化设计，"更深而非更大"：

- **命令注册表（EditorToolbar.ets）**：按钮不再逐个硬编码，改为 `TOOLBAR_CHIPS` 命令表（稳定 key + 命令字 + a11y 资源），命令字与所见引擎 `applyToolbarAction` 共用，为将来使用统计/自定义排序/子菜单预留；同时修正注释"17 个按钮"与实际 20 个的漂移。
- **渐进披露五分组**：行内（B/I/S/==/`）| 标题 | 块级（>/-/1./任务/—）| 历史（↶/↷）| 插入（图片/附件/表格/[[/#），组间竖分隔线；`-[]`→`任务`、`IMG`→`图片` 等不可读标签资源化。
- **标题单键循环**：H1/H2/H3 三按钮折叠为一个 H 键，点击循环 正文→H1→H2→H3→H4→正文（所见模式走引擎 `cycleHeadingOnActiveParagraph`——引擎早已实现但从未被工具栏调用；源码模式新实现 `cycleHeadingAtCaret`），激活态显示当前级别（H2 等）。
- **源码模式语义对齐（SourceFormatActions.ets，纯函数可单测）**：此前源码模式选中文字点 B 只在光标处插 `**` 不包裹选区。现在行内标记有选区包裹/再点解包、无选区光标处成对插入/再点移除（toggle）；`[[` 成对插入光标落对内；表格模板资源化（`editor_table_template`，原硬编码中文）。
- **撤销/重做真实禁用态**（`.enabled` + opacity，原来仅 opacity 仍可点击）；工具栏动作压独立撤销快照（`pushToolbarUndoSnapshot`，不参与 600ms 输入合并）。
- **溢出可感知**：内容宽于视口时右缘渐隐提示（内容/视口 `onAreaChange` 宽度比对，此 SDK `Scroller` 无 `maxXOffset` 不可用）。**实测修复**：渐隐遮罩初始 `HitTestMode.None` 会阻塞下层兄弟节点触摸测试——被其覆盖的芯片（如滚动到右缘的 `[[`、`↷`）点击无响应且无任何报错，改为 `HitTestMode.Transparent` 后穿透正常（None 语义：自身与子节点不响应但事件不下传；Transparent：参与命中但不阻塞下层）。
- **收起键盘按钮**：工具栏右侧固定 ⌄（`sys.symbol.chevron_down`），所见模式走新增 `WysiwygEditorBridge.stopEditing`（RichEditor `stopEditing`），源码模式 `FocusController.clearFocus`；工具栏显隐仍与键盘联动。
- **无障碍**：全部条目带 `accessibilityText`（仅接受 string，经 `getStringSync(res.id)` 规范重载取资源，读取失败回退默认标签）。
- 已知取舍：源码模式块级命令（列表/引用）多行选区批量前缀暂未做（与所见模式行为差异保留）；`heading` 循环最多 H4 与引擎对齐。
- 验证：`devecocli check arkts`（4 文件）0 错误；`devecocli build` exitCode=0（签名构建成功）。三台模拟器 a11y 树端到端实测（verify_ui 视觉模型当日故障，改走 `devecocli ui` 布局/点击 + 文本 diff 证据链）：5555 窄屏源码模式 H 五步循环 0→H1→H4→0、B 成对插入/移除、`[[` 成对插入、`—` 插入、↶/↷ 真实禁用态与撤销重做往返、⌄ 收起键盘后正文恢复全高、遮罩区点击回归全过；5557 折叠屏展开态所见模式 H1→H2→H3 循环、⌄ 收起键盘全过（注意该机 IME 首启有隐私协议+键盘布局向导两步弹窗）；5559 平板三栏 17 芯片全量展示、`[[` 插入+撤销全过。

## 近期变更（2026-11-21，v1.5.1：坚果云 WebDAV 实战兼容 + 同步可观测性）

773 文件全库在坚果云（`dav.jianguoyun.com`）端到端实测暴露的兼容缺陷修复，全部实测验证：

- **#7 depth-infinity 静默降级检测（WebDavProvider）**：坚果云对 `Depth: infinity` 仍返回 207 但只含 Depth:1 一级条目（20 个响应），引擎曾据此误判远端仅剩 5 个文件、规划 682 项批量删除（被 bulkTrash 闸门拦截）。修复：响应含子目录却无任何嵌套文件即判定降级返回 null，回退逐层 BFS 枚举（实测列全 687 文件）；全空目录树误判仅多几次无害请求。
- **#8 基线 etag 回填（SyncEngine.buildExecutionPlan）**：坚果云 PUT 不返回 ETag，首传遇限流清单未写入时基线 serverTag 全空 → 每轮同步对全部文件逐个 `readRemote` GET 内容探测，严格限流服务端配额直接打爆死锁（探测炸在规划阶段连 plan 都出不来）。修复：远端条目无哈希时用本地已同步基线的 fileHash 回填 etag（基线 synced / targetKey 一致 / serverTag 不冲突 / size 一致四重防护）。实测：687 条回填 → 零探测 → 86 项补传一轮完成，773 文件全量同步成功。
- **#2 拉取回写远端 mtime（SyncEngine）**：`downloadRemote` 落盘后 `fileIo.utimes` 回写 PROPFIND 原始毫秒 mtime，否则临时文件 rename 的落盘时间覆盖远端历史时间（「最近修改」排序与 mtime 检测失真）；秒级 mtime（清单回退路径）不回写防错设 1970。
- **#6 同步失败/冲突主动提醒（SyncViewModel + DesignIndex）**：后台自动同步失败重试耗尽或不可重试时弹窗提醒（30 分钟冷却去重，手动同步不冷却）；出现新的未处理冲突按路径集合签名去重提醒，「去处理」一键跳转同步设置；后台同步触发安全暂停也走 onNeedsConfirm（此前仅手动同步提醒，自动同步会永远静默等待确认）。
- **#1 任务复选框勾选不翻转（BlockParser）**：列表块 rawContent 为空导致勾选后重解析 ForEach key 恒定、框架复用旧节点。修复：列表原始行写入 rawContent 参与渲染 key 哈希；新增单测覆盖。
- **#5 文档附件卡片（BlockParser + MdBlockView）**：`![[报告.pdf]]` 等 PDF/Office/EPUB/TXT 附件解析为 ATTACHMENT 块渲染附件卡片（图标+名称+「文档附件 · 点击打开」），点击经 onOpenAttachment 调系统查看器打开。
- **坚果云行为备忘**：PUT 无 ETag；PROPFIND 文件级 404（仅目录）；GET 不存在 404；限流 503 BlockedTemporarily 约 30 分钟自愈；WebDAV 拒绝目录 DELETE（403，仅网页端可删）。
- 验证：fnOS ↔ 坚果云往返切换全链路（targetChanged 闸门、冲突副本、基线切换）；最终 fnOS 静默无操作同步 `targetChanged=false, 773↔773`；autoSync 自动触发正常。

## 近期变更（2026-11-19，基线弃用 API 清零：showToast / AlertDialog / getParams / getStringSync / packing）

清理构建输出中全部弃用警告（10 处，SDK `@deprecated`/`@useinstead` 逐一核对）：

- **AlertDialog.show → UIContext.showAlertDialog**（7 处）：DesignIndex（同步安全确认）/ NoteActionHelper（笔记+目录移入回收站确认，导出函数新增 `ui: UIContext` 首参，调用方 DesignIndex/WorkspaceView 传 `this.getUIContext()`）/ NoteInfoSheet（删属性）/ TrashSheet（清空回收站）/ VaultManagerSheet（删仓库）。
- **promptAction.showToast → this.toast()**（DesignIndex pickCertFile，复用既有 UIContext PromptAction 助手）；DesignIndex 顶部 `@kit.ArkUI` import 同步移除 `promptAction`/`router`。
- **router.getParams() → this.getUIContext().getRouter().getParams()**（DesignIndex handleLaunchParams，弃用于 API 18，官方 useinstead UIContext Router；调用点在 `vm.init().then()` 异步回调，UI 上下文已就绪）。
- **resourceManager.getStringSync(resource, ...args) → getStringSync(resource.id, ...args)**（SyncViewModel resText，Resource+args 重载弃用于 API 20，官方 useinstead resId+args 重载）。
- **ImagePacker.packing → packToData**（HandwriteSheet exportImage，弃用于 API 13，同为 `Promise<ArrayBuffer>` 签名零语义差异）。
- 验证：`devecocli check arkts`（8 文件）0 错误；`devecocli build` exitCode=0 且弃用警告清零。三台模拟器部署冒烟 PASS；5555 + 5557 实测长按笔记 → 移入回收站确认弹窗（新 showAlertDialog 路径）渲染/取消正常；5555 点「立即同步」后同步状态行「同步完成（上传 0 · 下载 0）」正常渲染（resText 新重载格式化输出）。

## 近期变更（2026-11-19，v1.5.0 发布前对抗性审查：同步丢失类缺陷 / 首页热路径性能）

三路对抗性审查（WYSIWYG / 同步引擎 / 首页索引性能）后的修复，同步侧与首页侧要点：

- **A2 PULL_NEW 拉取文件不落盘基线与清单（丢失类）**：`persistSyncState` 只合并规划快照内的本地条目，远端新增（本地规划时不存在）的成功拉取文件被遗漏——全量覆写的远端 manifest 丢失这些条目、本地基线缺失，窗口期内远端删除该文件会被 `PUSH_NEW` 推回复活。修复：`succeededPulls` 命中但不在快照的落盘文件 stat+重哈希后并入 finalEntries（SyncEngine.ets）。
- **A1 TRASH_LOCAL 跨同步目标误删本地文件（丢失类）**：`decideLocalEntry` 对「远端消失 + 基线 synced 未改」一律回收站本地，但基线 targetKey 为空（历史遗留）或属于其他服务器/目录时不能证明当前远端删过它——切换同步目标后远端暂缺的文件会被整批误判为「他端删除」。修复：新增 `currentTargetKey` 参数，TRASH_LOCAL 要求非空且 `baseline.targetKey === currentTargetKey`，否则 fail-safe 走 PUSH_NEW（一轮成功后基线自动补全 targetKey 自愈）；SyncEngine.test.ets 补 4 个守卫用例。
- **A3 冲突「保留本地」静默覆盖远端并发修改（丢失类）**：`pushConflictKeepLocal` 推送前 `provider.stat()` 比对 ETag 与 `conflict.remoteServerTag`，不一致中止并保留冲突，交由下轮重新决策。
- **B1/B2 错误分级过宽**：引擎 `isFatalSyncError` 移除 `(400)`、`SyncViewModel.isAuthOrConfigError` 移除 `(403)/(400)/无权限`——PROPFIND 已成功后这些只是文件级错误，不应中止整轮或把自动同步打入冷却期。
- **B3/C1 同步文件体积上限**：新增 `MAX_SYNC_FILE_BYTES=64MB`，collectLocalEntries 超限跳过、executePulls 超限记 itemError 跳过，防单个超大文件拖死整库哈希/拉取。
- **G1 423 Locked 入瞬态码**：`WebDavProvider.isTransientHttpCode` 加 423（部分服务器并发写入期短暂返回），不再被吞成永久跳过。
- **F3 根级 conflicts/ 不入笔记索引**：`VaultManager.scanVault` 跳过 `conflicts/` 前缀，冲突副本不再混入列表/搜索/统计（trashFolder 与文件树不受影响）。
- **Hot#1 同步后全量重建改增量刷新**：`onSyncComplete` 从 `rescanVault`（735 篇全量重建十几秒）改为新方法 `VaultViewModel.refreshAfterSyncChanges()`（refreshTree + syncIndex 增量 + 打开笔记刷新 + 最近 + 图谱）；rescanVault 中打开笔记刷新块提取为 `refreshOpenNoteFromDisk()` 复用。
- **Hot#2 返回首页同仓库短路**：`restoreSession` 在 `currentVault.id > 0` 时只刷最近列表与收藏，跳过 selectVault 全链（全库 statSync 比对）。
- **Hot#3 目录计数单遍缓存**：新增 `folderCounts`（vaultFiles 单遍派生 path→{notes,attachments}，refreshTree 置空惰性重建），`countMarkdownFilesUnder/countAttachmentsUnder` 从 O(F) 线性扫描降为 O(1) 查表——抽屉/根目录求值从 O(2×D×F) 降为 O(F) 一次性。
- **syncIndex 批量块计数**：新增 `BlockDao.countsForVault`（一次 GROUP BY），替换逐篇 `countOfNote` 串行查询（735 次 → 1 次）。
- **E1 reindexPaths 循环外建解析表**：`buildResolverFromNotes` 提到循环前一次传入 indexNote。
- **loadBookmarks Set 化**：`vaultFiles.includes`（O(B×F)）改 Set 查找。
- **首页 Repeat key 修正**：文件/书签/宫格三处列表 key 追加 `openedAt`（同路径重开后强制重建卡片）；标签 chip key 移除 `activeTag`（此前每次点选标签全网格销毁重建，滚动位置丢失——V2 细粒度更新可保证高亮刷新）。
- **6 处 fire-and-forget 补 .catch**：DesignIndex loadVaultGraph×2 / createNote×2 / openDailyNote / restoreSession。
- 验证：`devecocli check arkts`（10 文件）0 错误；`devecocli build` exitCode=0（签名构建成功）。

## 近期变更（2026-11-19，WYSIWYG 编辑器 v1.4.0 评审修复：粘贴数据损坏 / 表格位图泄漏 / 按键全篇扫描）

严格代码评审后修复 Top 3 缺陷（WysiwygEditorEngine.ets / WysiwygCodec.ets）：

- **D1 粘贴/回车插入空行数据损坏**：运行时新建段落默认 `tightBreakAfter=false`，多行粘贴后导出时每行之间被插入空行（5000 行笔记粘贴即损坏）。修复：`spliceMetasMultiLine` 内部行强制 tight、旧尾行的块边界紧凑标志迁移到新序列末行；Enter 拆行各路径（HR/段落/标题/连续列表/通用）统一「新行继承旧行 gap、旧行变 tight」语义，列表内回车不再产生松散空行。
- **M1 撤销/重做表格 PixelMap 泄漏**：`applySnapshotPatch` 增量补丁给重渲染表格分配新 `blockGroupId`，旧表格位图（2-6MB/张）在 Map 中永久滞留。修复：补丁完成后新增 `releaseStaleTablePixelMaps()`，比对当前 metas 引用的 tableId，释放并删除全部孤儿位图。
- **P1 按键热路径 O(n) 全篇扫描**：`syncMetaCountToPlainText` 的 `split('\n')` 与 `countNewlines` 前缀字符循环每按键执行 6-8 次。修复：新增 `lineStarts` 行起始偏移索引缓存（`ensureLineIndex` 惰性构建、同一字符串引用 O(1) 命中），热路径 `lineIndexAt`（二分）/`lineRangeAt`（O(1)）替换 IME 输入前/删除前/变更/选区/格式态/补全查询等全部逐键调用点。
- **P2 源码→所见切换光标映射 O(k²)**：`WysiwygCodec.wysiwygOffsetFromSource` 逐段线性调用 O(k) 的 `sourceOffsetFromWysiwyg`。修复：段行首源码偏移单调不减，改二分定位目标段落，降为 O(k·log k)。
- 验证：`devecocli check arkts`（2 文件）0 错误；`devecocli build` exitCode=0（签名构建成功）。

## 近期变更（2026-11-17，搜索页标签面板改固定五行横向滑动网格）

- 痛点：标签模式原用 `Flex(wrap)` 平铺全部标签（355 个），面板随页面无限撑高，选完标签要滚很久才能看到筛选结果。
- 改造：标签区改为 **Grid `rowsTemplate('1fr 1fr 1fr 1fr 1fr')` 固定 5 行、左右滑动**（高 212vp，列宽自适应内容），配 `Repeat virtualScroll` 懒加载，几百标签内存恒定；排序切换（数量↓/名称）、清除筛选、计数徽标全部保留。
- 效果：面板总高固定约 300vp，选中标签后筛选结果紧跟其后立即可见（实测 #google「找到 4 篇笔记」直接可见，无需滚动）；三台模拟器部署冒烟 PASS，5555 实测横向滑动/点选筛选全通过。

## 近期变更（2026-11-17，更多页新增「关于」页）

- 设置组新增第 5 行「关于」（m_about，`sys.symbol.info_circle`，副标题「GitHub 开源项目」），复用 SettingsSheet 浮层新增 `SettingsSheetMode.ABOUT` 模式。
- 关于页内容：应用图标（startIcon）+ 名称 + **动态版本号**（`bundleManager.getBundleInfoForSelfSync` 读 versionName，替换原硬编码 v1.2.0）；简介与数据说明；开源分组三行（GitHub 仓库 / 检查更新→Releases / 开源许可→LICENSE，点击经 `openExternalLink` 跳系统浏览器）；MIT 版权行。
- 清理：删除外观 sheet 底部 `settings_about` 硬编码版本文案及其字符串资源（版本信息统一由关于页动态展示，避免双份维护）。

## 近期变更（2026-11-17，首页/工作台交互重构：更多页瘦身、FAB 语义统一、新建即编辑）

### 1. 更多页签重构（移除低价值模块，收敛层级）
- 删除「知识库四联统计卡」（moreStatsCard，笔记/收藏/标签/快照数字入口）与「最近笔记足迹卡」（moreHistoryCard）——统计可从文件页段栏直接看到，足迹与文件页时间线重复。
- 工具组删除「标签管理」入口（m_tags）——标签浏览已在搜索页标签模式（modeChips 全文/标签/属性）全覆盖；`openTagSearch()` 方法随之删除（工作台标签芯片跳转 `openWorkspaceTagSearch` 保留）。
- 新结构仅两层白卡：**笔记工具**（今日日记/模板库）+ **设置与数据**（仓库管理/WebDAV 同步/外观与阅读/备份与维护）。

### 2. 工作台 FAB：新建笔记 → 进入编辑模式（WorkspaceView/EditorPane）
- `newNoteFab` 重命名 `editFab`：点击 `vm.startEdit()` 进入当前笔记编辑态；显示条件收紧为 `!editMode && selectedPath 非空 && 非外部只读模式`（无选中笔记/外部预览不再显示）。
- **顶部编辑按钮移除**（决策：与 FAB 功能重复，精简阅读态顶栏为 收藏星标 + 信息面板 + 三点菜单）；`promptImportBeforeEdit()` 一并删除（外部预览导入走横幅按钮）。
- 快捷键迁移：Ctrl+E → editFab；Ctrl+N（新建笔记）保留为 notesHeader 隐藏热区（与 Ctrl+P/Ctrl+O 同款 Blank 挂载方式）。

### 3. 首页新建与编辑界面统一（移除简陋快速编辑器半模态）
- 首页 FAB **短按**：原打开 editorSheet 快速笔记半模态 → 改为 `createNoteAndJump()` 直接新建并跳入工作台**编辑态**（与编辑现有笔记完全同一界面，消除割裂感）；长按气泡菜单（今日日记/新建笔记/模板库）不变。
- 关键修正：`createNoteAndJump()`/`openDailyAndJump()`/`quick_note` 桌面快捷方式均改为 `openWorkspace({})` **不传 openPath**——`openNote→applyDocument` 会复位 `editMode=false`，而 `vm.createNote()` 内部已 openNote+startEdit，重复传 openPath 会把编辑态打回阅读态（旧 bug：气泡新建后落到阅读模式）。
- 整体删除：editorSheet Builder、showQuickEditor/draftTitle/draftBody 状态、openQuickEditor/closeQuickEditor/saveQuickEditor、DesignInsertChip 类与 insertChips 数组、VaultViewModel.createQuickNote()（无调用方）；返回键链、外部打开前弹层清理同步更新。

### 4. 验证
- `devecocli check arkts`（4 文件）仅剩已知 app.string 误报；`devecocli build` exitCode=0。
- 三台模拟器（5555 Mate 90 Pro kk 库 / 5557 Mate X7 / 5559 MatePad）部署冒烟 PASS；5555 a11y 树确认首页结构完好（736 篇段栏/三页签/FAB）。
- 触摸注入受已知模拟器环境问题限制，更多页新结构与 FAB 新交互未做点击走查（触摸不可用），待模拟器重启后可人工或授权 `verify_ui` 验证。

## 近期变更（2026-11-17，文件页懒加载重构：修复大仓库卡顿与内存暴涨闪退）

### 1. 根因定位（Mate 90 Pro kk 库 735 篇实测）
- 旧实现：文件页笔记/收藏两分段在非懒加载 `Scroll` 中用 `ForEach` 一次性构建全部笔记卡片（列表/时间线/宫格三种视图均如此），735 张卡片 → 冷启动 RSS **690MB**（`hidumper --mem` 显示 native heap 446MB，ArkTS 堆仅 45MB）、首帧后主线程阻塞 **3.18s**（`recv vsync timeout` 日志）；真机内存吃紧被系统查杀即"闪退"。小仓库（12 篇）对照 RSS 仅 231MB，差值随笔记数线性增长。

### 2. 重构方案（DesignIndex.ets）
- **列表/时间线模式**：`Scroll + ForEach` → `List({space,scroller}) + Repeat<RecentNoteItem>().virtualScroll({totalCount}).key().each()`，`.cachedCount(6)`，仅构建可见+缓存卡片，滚动内存恒定；底部用 `.contentEndOffset(胶囊底栏高度)` 预留避让。
- **书架宫格模式**：`Grid(undefined, {regularSize:[1,1], irregularIndexes, onGetIrregularSizeByIndex}) + Repeat().virtualScroll()`，首项精选大卡用 `irregularIndexes:[0]` + `[1,2]` 跨双列，`templateId/template('featured')` 双模板区分精选大卡与便签卡。
- 排序/文件夹筛选工具行改为固定 `filesToolbarRow`/`bookmarksToolbarRow`（不再随列表滚动），空态保留 Scroll 壳。
- 删除废弃的 `noteGridThreeCol`/`gridNoteRows`（行拆分全量构建路径）。

### 3. 验证（三台模拟器实测）
- Mate 90 Pro（735 篇）：冷启动 RSS **690MB → 283MB（-59%）**，vsync timeout（3.18s 主线程阻塞）消除；a11y 树仅含 ~8 张可见卡片（旧实现 ~735 张全量挂载），卡片标题/文件夹徽章/路径/排序胶囊/底部导航渲染完整。
- Mate X7、MatePad Pro 13：安装冒烟 PASS，RSS 231~234MB 无回归。
- 触摸注入受已知模拟器环境问题限制，时间线/宫格深滚动未实际驱动（结构同构、构建通过）；`verify_ui` 未执行（待用户授权后可做 UI 走查）。

## 近期变更（2026-11-17，标签系统对齐 Obsidian 规范）

### 1. 标签合法性单源收敛（TagRules）
- 新建 `features/markdown/.../parser/TagRules.ets`，四处字符集重复实现（InlineParser/SearchTextParser/DataViewQuery/IndexPipeline）收敛为一份：标签体允许 ASCII 字母数字 + `_-/` + CJK 文字（汉字/假名/谚文/々〆〇 白名单区间），拒绝 CJK 标点（`）、`，`等全角字符）、纯数字（`#2026`）与 3/4/6/8 位十六进制色值（`#1A1A2E` 设计令牌误报源）；`#0day`、`#6g` 等含非 hex 字母的仍为合法标签。
- frontmatter 显式 tags 同样走 `TagRules.isTagBody` 校验（`IndexPipeline.addTag`），非法值（如 `192.168.3.115`）不入索引，属性卡仍按原文展示。

### 2. 大小写不敏感、下划线与嵌套标签
- 标签允许 `_`（`#to_do` 完整解析）；索引时统一小写归一，查询侧 SQL `COLLATE NOCASE` + LIKE（过渡期旧混合大小写行无需等重索引即可命中）。
- 嵌套标签层级匹配：搜 `#项目` 命中 `#项目/进行中`——TagDao/SearchDao 用 `tag = ? COLLATE NOCASE OR tag LIKE 'xx/%' ESCAPE '\'`；DataViewQuery 边界扫描（后继为非标签字符或 `/` 才命中，避免 `#项目2` 误报）。

### 3. `tag:` 搜索语法
- 新建 `SearchTextParser`（markdown/parser）：`tag:#x`/`#x` 包含、`-tag:#x`/`-#x` 排除、`OR` 同组备选、`AND`/相邻分别要求，剩余词保留为关键词；`SearchQuery` 新增 `tagGroups/tagExcludes`，`SearchDao.search` 解析并拼 SQL（含 LIKE `ESCAPE '\'` 转义）。

### 4. DB 迁移 v7 + 全量重索引 + 孤儿行清理
- `CURRENT_VERSION` 6→7（v6 仅为过渡版未发布）：迁移块 `version < 7` 设 `pendingFullReindex` 标记并 `DELETE FROM tag WHERE note_id NOT IN (SELECT id FROM note)` 清理已删笔记遗留的孤儿标签行（kk 库实测清出 40+ 行）；`VaultViewModel.ensureIndexed` 消费标记后 fire-and-forget `rescanVault()`，升级用户自动全量重索引清除旧规则误报。
- 新增单测：`rejectsCjkPunctuationInTag`、`rejectsNumericAndHexColorAsTag`、`parsesUnderscoreTag`、`matchesNestedTagHierarchy`、`matchesTagCaseInsensitive`、`parsesSearchTextTagClauses`。

### 5. 验证（三台模拟器实测）
- Mate 90 Pro（kk 库 735 篇）：v7 迁移日志 + 全量重索引完成，标签 394→353，`#10）`/`#1a1a2e）导航`/`#9，deepseek`/`#192.168.3.115` 等残留全部清除（sqlite3 直查 DB 确认零残留），合法标签（`#/plan/26`/`#0day`/`#ai` 43/`#task`/`#开源情报`/嵌套 `#ai/*`）全保留且全部小写。
- `tag:` 语法 SQL 语义在设备 DB 实测：`tag:#ai`=55（含 `ai/deepseek` 等子标签嵌套命中）、大写 `tag:#AI` 同为 55（NOCASE 生效）、`tag:#开源情报`=14、排除子句 NOT IN 正常；搜索框 UI 文本注入受已知模拟器环境问题限制未驱动，解析逻辑由单测覆盖。
- Mate X7（示例仓库 12 标签）与 MatePad Pro 13（6 标签）均迁移 v7、标签列表干净无垃圾。

## 近期变更（2026-11-17）

### 1. 阅读态正文顶部渲染 frontmatter 属性卡（问题 1+2）
- 新增 `MdPropertiesView`（markdown 模块）：阅读态正文顶部以圆角卡片展示 YAML frontmatter 属性行（key 次要色 + 值），`tags`/`tag` 属性渲染为可点击胶囊芯片（去 `#` 展示、点击跳转标签检索，与正文行内标签一致），列表值渲染为普通芯片，嵌套 map 以等宽字体原文保留，空值显示 `—`；芯片分词与 `FrontmatterParser` 一致（空白/逗号/`#` 分界）。
- `MdDocumentView` 在块列表前插入属性卡 `ListItem`（仅 `frontmatter.properties` 非空时），`scrollToBlock` 大纲定位按属性卡占位 +1 偏移修正；工作台阅读态与编辑器预览态共用生效。
- 已在 Mate 90 Pro（kk 库 737 篇）、Mate X7 与 MatePad Pro 13（示例仓库，含宽屏三栏）实测：属性卡渲染、标签芯片点击跳转标签检索均正常。

### 2. 工作台新建笔记直接进入编辑态（问题 3）
- `VaultViewModel.createNote` 在 `openNote` 后调用 `startEdit()`：FAB / 菜单 / Ctrl+N 新建笔记不再停留在阅读态，直接进入编辑器（模板路径原本即进编辑态，行为统一）。
- Mate 90 Pro 实测：FAB 新建 → 编辑器（标题栏取消/保存 + TextArea）→ 输入 → 保存 → 阅读态渲染正常，测试笔记已清理。

### 3. 修复跨设备删除后笔记"自动恢复"（同步引擎核心缺陷，已提交 2af939c）
- **根因**（模拟器持久 hilog 实锤）：`decideLocalEntry` 对"本地存在 + 远端消失"一律返回 `PUSH_NEW`，即使本地基线 synced 且内容未变。多设备同库时，A 端删除笔记（远端 MOVE 至 `.trash/`）后，B 端下一轮同步把该文件**重新推回远端**，A 端再按 serverTag 变化 `PULL_NEW` 拉回——删除在 10 分钟被动同步周期内"自动恢复"（实测日志：2026-11-16 22:13 `real 731→729` 后模拟器 `sync push` 重传手机端刚删的 2 篇笔记）。
- **修复**：`decideLocalEntry` 在 `remote === undefined` 且基线 `synced`、`baseline.fileHash === local.etag`（本地未改）时返回新增决策 `TRASH_LOCAL`；新增 `executeLocalTrashes` 经 `VaultManager.trashNote` 把本地文件移入仓库回收站并清理索引，执行前用 `WebDavProvider.stat()` 独立 HEAD 探测二次确认远端确实已不存在（防部分列举/竞态误删），远端仍存在则跳过等待下轮自愈。本地已改（哈希与基线不符）仍走 `PUSH_NEW` 保留用户修改。
- 远端软删与本地传播统一计入 `evaluateSafetyGate` 批量删除闸门（≥10 个或 ≥30% 需确认），`SyncPlanSummary.trashes` 合并两侧计数，确认卡片与样例路径（`collectSamplePaths`）覆盖 `localTrashes`。
- 单测：`SyncEngine.test.ets` 新增 synced/已改/conflict/local_deleted/无基线 五分支决策断言。

### 4. 修复空笔记推送失败被误判为认证故障（WebDAV 空请求体缺陷，已提交 2af939c）
- `sendOnce` 对空字符串 body 也设置 `options.extraData = ''`，OH http 模块抛 BusinessError 401 "Parameter error"（本地参数校验错误，非 HTTP 401），经 3 次重试后进入 `isAuthOrConfigError` 的 `(401)` 匹配 → `sync partial failure` → **300s 认证冷却**，期间一切自动同步静默停摆（新建笔记 1 秒后的首次推送即触发）。空字符串 body 现直接省略 `extraData`（0 字节 PUT 正常发送）。
- `WebDavProvider.stat()` 由全量 `list('')` 重查改为单路径 HEAD 探测（原实现与列举同源，无法防部分列举误判；该方法此前无调用方，语义安全变更）。

### 5. 验证（Mate 90 Pro 模拟器 + 真实 fnOS WebDAV 实测，同步修复部分）
- 工作台 FAB 新建空笔记 → 2 秒后自动同步推送 0 字节文件一次成功（旧版必报 `Parameter error (401)` 并进入冷却；远端 HEAD 确认 `200 len=0`）。
- PowerShell 模拟另一设备将远端文件 MOVE 至 `.trash/` → 模拟器下轮 `sync trash local`（无 `sync push`），本地文件入 `1794886649221_未命名-*.md` 回收站、DB 行清理；再下一轮 737/737/737 全一致无复活。
- 三台模拟器（Mate 90 Pro / Mate X7 / MatePad Pro 13）安装启动无异常。

## 近期变更（v1.0.0，2026-11-15）

### 1. 首页质感重构、透明毛玻璃与原地目录穿透
- 首页「笔记」默认采用列表视图，引入 5 组低饱和莫兰迪纸色令牌（浅/深双主题 `design_tint_*`），移除单行横向溢出（搜索标签与编辑器 17 项工具栏统一 `FlexWrap.Wrap` 自动换行，解决浅色模式下编辑工具栏按钮文字对比问题）。
- 顶栏、分段胶囊、搜索框与悬浮分离式底栏统一采用半透明毛玻璃（`BlurStyle.Thin` + `design_glass_*`），内容滚动经过控件下方实时变色。
- 「更多」与设置中心按单一职责去重（移除鸡肋「工作台」与重复快捷按钮，设置分为「外观与阅读」/「备份与维护」两张紧凑卡片）；隐藏 `NoteInfoPanel` 默认知识图谱入口（代码完整保留）。
- 首页「笔记 / 文件夹」列表改为原地逐级穿透浏览，顶部展示可点击面包屑（`全部目录 › 父目录 › 当前目录`），列表/宫格双视图切换且不误开正文文档，系统返回键逐级向上退出。

### 2. 日记年月分卷与全场景形态自适应
- 将每日日记、闪念追加、日历跳转与桌面服务卡片统一收口至 `VaultPath.dailyNotePath`（`日记/YYYY-MM/YYYY-MM-DD.md`），兼容历史根目录日记，并修复 `VaultPath.dirname` 对多层目录创建的前导斜杠 bug。
- 解耦窄屏/折叠屏（`< 900vp`）浮动信息抽屉与宽屏平板固定三栏，避免打开笔记时误弹右侧大纲遮挡正文。

### 3. WebDAV 无感安全同步与自签名开关
- `SyncEngine` 升级为干跑规划 + `evaluateSafetyGate` 安全闸门 + `persistPartialCheckpoint` 逐文件断点落盘：零差异或纯拉取静默通过，本地删除改为 `WebDAV MOVE` 至 `.trash/` 软删除（服务端不支持 MOVE 时写墓碑保留远端），并绑定 `targetKey` 防止换库/换目录误删。
- 新建仓库配置（`DialogHost`）与同步设置（`SyncSettingsSheet`）提供独立的「跳过证书校验」开关（默认关闭），适配自签名内网 WebDAV。

### 4. 系统 `.md`「打开方式」与 Share URI 支持
- `module.json5` 新增 `FileOpen` skill（`entity.system.default` + `viewData`/`editData`，匹配 `general.markdown`、`text/markdown` 及 `.md`/`.markdown`），支持文件管理器及其他应用冷/热启动打开外部 Markdown（`DefaultAbility` + `AbilityContextHolder`）。
- 外部文件以只读原生预览呈现（顶部提示条 + 内存提取大纲/标签 + 编辑防误改引导弹窗），支持一键导入当前仓库（含无库时建库导入），并补齐 `ShareExtensionAbility` 对文件 URI 的文本读取。

### 5. 全新分层应用图标、测试与代码规范收尾
- 重绘 `Ceramic Washi & Obsidian Prism Fold` 鸿蒙分层应用图标（`$media:layered_image` `1024×1024`）及浅/深双主题 `256×256` 冷启动图标（`startIcon.png`），同步统一桌面与应用内显示名称为 `MySidian` 及关于页 `v1.0.0` 版本信息。
- 将 `features/markdown` 内 `MdBlockView` / `MdMermaidView` 的 `app.color.design_*` 跨模块引用迁移为模块自有 `app.color.md_*`，消除 `md_dataview_empty` 重复声明告警，修复 `CodeHighlighter` 缺少 Python `'def'` 关键字及补全单测索引断言、`HighFrequencyLog` 等 CodeLinter 问题。

## 近期变更（v0.6.0，2026-11-15）

### 1. 查询引擎 RDB 加速与列表项索引闭环（完成原待办 #4）
- **列表/任务块全文与标签入库**：修复 `BlockDao.plainTextOfBlock` 对 `LIST` 块（`block.inlines` 为空、文本存于 `block.items`）返回空串的缺陷，新增 `itemsText` 递归提取列表文本入库 `block.block_text` 与 `note_fts`；`IndexPipeline` 新增 `collectItemTags` 递归提取列表项内 `#tag` 入库 `tag` 表。
- **Dataview TABLE/LIST 与 TASK 查询 RDB 化**：`TagDao.tagsByVault` 与 `PropDao.propsByVault` 单次 SQL 批量拉取全库笔记的标签与属性；`VaultViewModel.collectEntries` 在无正文 `contains(text, ...)` 过滤时零磁盘 I/O 直接从 RDB 组装 `NoteEntry`；`runDataViewQuery` 对 `TASK` 查询支持按 `TagDao.notesByTag` 预过滤候选笔记。
- **日历月度统计批量 SQL 化**：新增 `BlockDao.listBlocksByPaths`（200 条分批 `IN` 查询），`VaultViewModel.calendarMonth` 不再逐篇读取磁盘 Markdown 文件解析未完成任务数。

### 2. 原生代码块语法着色（完成原待办 #3）
- 新增 `features/markdown/src/main/ets/render/CodeHighlighter.ets`：零正则回溯风险的线性扫描词法分析器，识别行/块注释（`//`、`/* */`、`#`）、字符串（`"`、`'`、`` ` ``）、数字字面量、ArkTS/TS/JS/Python/Java/Go/Rust/C/SQL 关键字与常见类型名。
- 深浅双色板新增 `md_code_keyword`、`md_code_string`、`md_code_comment`、`md_code_number`、`md_code_type`；`MdBlockView.codeView` 使用多色 `Span` 渲染，并新增 `CodeHighlighter.test.ets`（4 项单测）。

### 3. 书签置顶系统（`★ 书签`，完成原待办 #5）
- `VaultViewModel` 新增按仓库持久化的 `@Trace bookmarks: string[]`（支持 `isBookmarked`、`toggleBookmark`，并在笔记重命名/移动/移入回收站时自动同步或清理书签路径）。
- 三处 UI 联动：编辑器顶栏预览态星标按钮（`sys.symbol.star` / `star_fill`）、文件树节点菜单（`TreeItemMenuSheet` 加入/取消书签）、工作台侧栏顶部「★ 书签」置顶区与首页「文件」页签顶部「★ 书签」卡片区。

### 4. 定期与一键本地快照备份恢复
- `ZipTransfer` 新增沙箱直写 `compressToFile` / `decompressFromFile`；`VaultManager` 新增 `createBackup`、`listBackups`、`restoreBackup`（存于 `<filesDir>/backups/vault_<id>_<timestamp>.zip`，自动轮转最多保留 5 份）。
- `VaultViewModel` 在打开仓库时按 24 小时周期自动创建本地快照备份（`autoBackupIfNeeded`）；`SettingsSheet` 新增「本地快照备份」专区，支持一键创建快照、查看快照时间与体积、一键恢复任意快照并自动重建索引。

### 5. 2in1 / 平板键盘快捷键与桌面长按快捷方式
- **2in1 键盘快捷键**：`EditorPane` 与 `WorkspaceView` 挂载 `.keyboardShortcut`——`Ctrl+S` 保存草稿、`Ctrl+E` 切换编辑/阅读、`Ctrl+F` 页内查找替换、`Ctrl+N` 新建笔记、`Ctrl+P` 命令面板、`Ctrl+O` 快速切换器。
- **桌面长按快捷方式（App Shortcuts）**：新增 `shortcuts_config.json` 与 `module.json5` `ohos.ability.shortcuts` 元数据，提供「新建闪念」「今日日记」「全局搜索」三项桌面快捷入口，支持冷启动与热启动（`DefaultAbility` + `AbilityContextHolder` + `DesignIndex.consumeShortcutAction`）。
- 应用版本号升至 `v0.6.0`（`versionCode: 1000008`）。

## 近期变更（v0.2.0，已发布）

### 引导页与首次体验（2026-11-10）

- **引导页**（`emptyVaultView` 重构）：欢迎徽章偏上布局（修复图标过靠下），下方三行操作卡片——新建仓库 / 导入仓库 / 配置 WebDAV 同步（已配置时显示"WebDAV 已配置"）。
- **新建仓库 + WebDAV 一步完成**：新建对话框新增"同时配置 WebDAV 同步"开关（默认开、预填已有配置），展开服务器/用户名/密码/远端目录四项；点「创建」后保存配置、开启自动同步并触发首次同步（`applyCreateSyncConfig`）。
- **首个仓库预填示例笔记**：`DemoVaultContent`（欢迎 / Markdown 语法示例 / 任务清单，含 frontmatter、标签、wiki 链接、dataview 任务查询）；`VaultViewModel.createVault` 判断 `vaults.length === 0` 走 `createDemoVault`，之后新建均为空仓库；对话框名称预填"示例仓库"。
- **流程**：全新安装 → 引导页 → 点"新建仓库" → 进入预填示例内容的仓库（Nova 14 真机验证）。

### Dataview TABLE/LIST 查询（2026-11-10）

- `DataViewQuery` 解析 TABLE（`FROM` 后列头 `|a|b|` + 数据行）与 LIST（逐行条目）；`parsedOk` 区分可执行查询。
- `MdBlockView` 新增 `dataViewTableView` / `dataViewListView` 渲染；TASK 查询行为不变。
- `MdWebFallback` 高度改为内容估算（`estimateHeight`，220-600vp 封顶），不再固定 220。

### 编辑格式工具栏（2026-11-10）

- 编辑模式底部工具栏（`editToolbar`）：标题/加粗/列表/任务/有序列表/分隔线快捷插入；TextArea 聚焦显示、失焦隐藏。

## 近期变更（未发布，v0.4.0）

### 审美、架构安全与生产力全方位优化（2026-11-15）

- **安全与同步层加固**：
  - **WebDAV 密码硬件级加密（Asset Store Kit）**：新增 `common/src/main/ets/utils/SecretStore.ets`（`@kit.AssetStoreKit`，`DEVICE_FIRST_UNLOCKED` 访问控制）；`SyncViewModel` 启动自动将旧版 `preferences` 明文密码迁移至 `SecretStore` 并清空明文残留（真机/模拟器 hilog 与 preferences XML 实测验证）。
  - **证书校验风险警示与状态本地化**：`SyncSettingsSheet` 开启「跳过证书验证」时展示 `$r('app.color.design_danger')` 红色安全提示；`SyncViewModel.statusText` 全面接入 `$r('app.string.sync_status_*')`。
  - **同步冲突处理中心（Conflict Center）**：`SyncSettingsSheet` 与 `SyncViewModel` 新增冲突逐条「对比差异」（内联展开 LCS 行级 Diff）、「保留本地」（清理冲突副本）、「采用远端」（先调用 `FileHistory.snapshot` 保护本地，再覆盖并重索引）。
  - **同步本地哈希缓存（DB v4）与决策单测**：`DbHelper` 升至 v4（`sync_state` 新增 `size` 列，平滑 `ALTER TABLE` 迁移）；`SyncEngine.isHashReusable` 对 `mtime` 与 `size` 未变且早于上次同步 2 秒以上的文件直接复用基线 SHA-256，消除大库同步全量重算；抽出 `SyncEngine.decideLocalEntry` / `decideRemoteOnlyEntry` 纯函数并新增 `SyncEngine.test.ets`（9 项单测）。
- **搜索、索引与大库性能**：
  - **FTS5 自愈与 BM25 相关性排序**：`DbHelper` 每次打开探测 `FTS_V1`，`VaultViewModel.syncIndex` 对比 `listFtsRowIds` 自动补建缺失的全文索引；`SearchDao.searchByFts` 引入 `bm25(note_fts, 10.0, 1.0)` 标题高权重排序；`SearchDao.fillSnippets` 改为 200 条分批 `note_id IN (...)` + `ESCAPE '\'`，消除 `N+1` 查询。
  - **未链接提及 RDB 化**：`BlockDao.findMentions` 直接在 `block` 表按 `LIKE ... ESCAPE '\'` 检索正文块，消除逐篇读取磁盘 Markdown 文件的开销。
- **编辑器、文件树与阅读体验（完成原待办 #1/#2/#3/#4）**：
  - **页内查找与替换**：新增 `FindReplaceUtils`、`FindReplaceBar` 与 `FindReplace.test.ets`（7 项单测）；编辑态顶栏放大镜按钮展开查找/替换栏，支持匹配计数、上下跳转（`setTextSelection` + `MenuPolicy.HIDE`）、单次替换与全部替换（自动记入撤销栈）。
  - **文件树节点操作菜单**：`FileTreeView` 新增行尾 `⋯` 按钮与 `onItemAction` 回调；新增 `TreeItemMenuSheet`（文件夹：在此新建笔记 / 新建子文件夹；笔记：打开 / 分屏双开 / 重命名 / 移动到… / 移入回收站）。
  - **图片全屏预览与双指缩放**：新增 `ImagePreviewOverlay`（`PinchGesture` 1x–5x 缩放、`PanGesture` 拖拽、双击 1x/2.5x 切换、返回键关闭），点击笔记内任意图片即可全屏查看。
  - **全库图谱手势增强**：`DesignIndex` 图谱页支持双指捏合缩放（1x–16x）、单指平移、缩放按钮及按节点度数动态分级显示标签。
- **审美、深浅色切换与无障碍**：
  - **设计令牌与语义色收敛**：新增 `DesignTokens.ets`；新增 `design_on_accent`（浅色 `#FFFFFF` / 深色 `#141211`），清除 9 个视图文件中的 `Color.White` 与硬编码十六进制色值。
  - **应用内主题模式切换**：`SettingsSheet` 新增「主题模式」（跟随系统 / 浅色 / 深色）胶囊选择器，联动 `ApplicationContext.setColorMode` 并持久化，解锁模拟器的深色模式实机验证。
  - **无障碍基线**：为 `EditorPane` 与 `WorkspaceView` 核心纯图标按钮补齐 `.accessibilityText(...)`。

### 单页架构 Material 3 全量重构（2026-11-15，7 阶段）

以 DesignIndex 为**唯一 @Entry**，旧 4160 行工作台 `pages/Index.ets` 全部功能等价迁移为**页内全屏子视图**，删除 router 跳转与旧组件群（净删 ~5400 行）。

- **阶段 1**（75e75b7）：design_ 色板深浅双模式（base/dark 两份 color.json，跟随系统）；`DesignPalette` 运行时取色；drawGraph design 化。
- **阶段 2**（cfaf906）：单页状态机——DesignIndex 内 HOME（四页签）/WORKSPACE 两模式切换（viewMode + animateTo 进出场）；键盘避让策略迁移（窄屏编辑态 NONE、其余 RESIZE）；`WorkspaceView` 骨架。
- **阶段 3**（d220aa7）：工作台核心迁移——`CompletionPopup`/`EditorToolbar`/`NoteInfoSheet`/`EditorPane` 新建，WorkspaceView 重写（文件树/编辑器/信息面板三区）；`sys.symbol.sidebar_left` 不存在，以 SDK `id_defined.json` 查证换 `rectangle_lefthalf_inset_filled`。
- **阶段 4**（9a90423）：弹层 A——`DialogHost`（新建仓库/删除确认/重建索引/创建请求四场景）、`TrashSheet`/`HistorySheet`/`TemplateSheet`。
- **阶段 5**（8642f62）：弹层 B 与全局浮层——`CalendarSheet`/`HandwriteSheet`/`QuickNoteSheet`/`CommandPalette`/`QuickSwitcher`/`RecentNotesPanel`/`SearchOverlay`/`OnboardView`/`SyncSettingsSheet`/`SettingsSheet`/`VaultManagerSheet` 共 11 件；WorkspaceView 全量接线（17 项 moreMenu、handleBack 全链、命令表、手写插入桥接、快切分屏）；DesignIndex 顶层 Stack 挂全局浮层。
- **阶段 6**（387fbc9）：删除 `pages/Index.ets` 与 8 个已替换旧组件（CalendarPanel/CommandPalette/HandwritePanel/QuickSwitcher/RecentNotesPanel/SearchOverlay/SettingsOverlay/SyncSettings）；`main_pages.json` 只留 DesignIndex；外部启动参数迁移至 DesignIndex（`handleLaunchParams`：openPath/expandPath/action→工作台或全局浮层）。**保留** `view/NoteInfoPanel.ets` + `GraphView.ets`——design 层 `NoteInfoSheet` 是其 Material 3 包装层（五页签数据引擎），后续如需彻底收编可把二者内联进 design。
- **阶段 7**：验证与文档（本节）。

**验证状态（2026-11-15，阶段 6 后）**：`devecocli build` 成功（24s）；三台模拟器（5555 Mate 90 Pro / 5559 Mate X7 / 5557 MatePad）签名包安装启动成功、Smoke PASS，截图像素分析 avgRGB≈245-247 且文件 235-346KB（浅色主题、内容丰富、非白屏）；faultlog 仅存 2026-11-11 旧 jscrash（重构前遗留），本轮零新增。真机（nova 14 Ultra，192.168.3.149:42073）签名包安装启动成功、Smoke PASS。深色模式运行时验证受阻：该模拟器镜像不支持 `persist.ace.darkmode` 参数（errNum 1002），settings 表无 dark/theme 键，无法 hdc 强切；dark 色板正确性以构建期资源校验为准，待模拟器设置界面手动切换或真机补验。

关键机制：

- **返回键下探**：onBackPress 无法直达子组件——`WorkspaceBackSignal`（@ObservedV2+@Trace count）信号对象，DesignIndex onBackPress→request()，WorkspaceView @Monitor('backSignal.count') 消费，链序 dialog→trash→…→sideBar→exit。
- **弹层按需挂载**：父级 if 条件渲染→每次打开全新实例，内部 @Local 在 aboutToAppear 按场景预填。
- **手写插入桥接**：`VaultViewModel.onInsertTextAtCaret` 钩子 + EditorPane 生命周期注册 + WorkspaceView.saveHandwrite 分流（编辑态直插/预览态 startEdit+150ms 延迟+atEnd）。
- **状态分代纪律**：WorkspaceView 为 @ComponentV2（@Local/@Param/@Event/@Monitor），深层突变配 slice()/key 重建；Vm 均 @ObservedV2+@Trace。

### Material 3 首页改版：DesignIndex（2026-11-14）

- **新首页 `pages/DesignIndex.ets`**（约 1785 行，`@Entry`）：Material 3 悬浮分离式胶囊底栏（左侧胶囊页签含滑块指示器 + 右侧 FAB），四个页签——文件（根级目录卡片 + 最近笔记）、搜索（全文/标签/属性三模式 chips，头/命中/尾三段高亮拼接，250ms 防抖）、图谱（力导向布局 Canvas 绘制，选中节点放大加光晕、关联边高亮，再点选中节点跳工作台打开）、更多（同步/导出/模板等入口）。
- **入口切换**：`DefaultAbility.loadContent` 改为 `pages/DesignIndex`；原 `pages/Index` 降级为编辑工作台，经 `router.pushUrl` 携参进入。`main_pages.json` 注册两个页面。
- **首页→工作台路由参数**（`Index.handleLaunchParams`，`vm.init` 完成后处理、防重入）：`openPath` 直接打开笔记、`expandPath` 展开目录、`action`（`templates`/`vaults`/`settings`）打开指定面板。
- **VaultViewModel 扩展**：`RootFolderSummary`（根级目录笔记数摘要 `rootFolders`，`refreshRootFolders` 在 `refreshTree` 后汇总）、`restoreSession()`（从工作台返回首页后恢复上次会话）、`createQuickNote()`（首页闪念/快速笔记：标题非法字符过滤、同名追加时间戳、空标题用「闪念-时间戳」）。
- **资源**：string.json +452 行；color.json 深浅色各 +48 行（design_* 系列）；版本 0.3.1 → 0.4.0（versionCode 1000007）；`.gitignore` 增加 `/dist/`。
- **验证**（2026-11-14）：`devecocli check arkts` 无真实错误（仅剩已知资源名误报）；`devecocli build` 成功；三台模拟器（5555 Mate 90 Pro / 5559 Mate X7 / 5557 MatePad）装机启动成功，无 faultlog，hilog 确认 "Succeeded in loading the content"，截图像素分析为暗色主题且内容丰富（非白屏）。a11y 树仍只返回根节点（已知模拟器环境问题），点击级交互验证待模拟器恢复后补验；多模态截图识别工具本轮 400 报错不可用。

### 全面 bug 排查修复（2026-11-12）

三个并行探查（存储/同步、Markdown 引擎、UI 层）共审出约 40 项问题，全部修复：

- **同步/存储**：`SyncStateDao` 重写（vault 维度 + 事务化）+ DB v3 迁移；`SyncProvider` 补 `deleteRemote`；WebDavProvider 逐级 MKCOL / 幂等删除 / 临时文件 + rename 原子写；SyncEngine 删除传播、pull 前快照、etag 统一 sha256、冲突副本走 `readRemote`；NoteDao FTS 清理；回收站序号防覆盖；FileHistory 新编码 + 旧编码兼容 + 回滚前快照；LinkRewriter 路径限定；`{{cursor}}` 截断修正。
- **Markdown 引擎**：有序列表保留源码序号（M10）；闭合围栏须纯围栏字符（M8）；URL 自动链接括号配平（InlineParser `findUrlEnd`）；frontmatter 嵌套 map 以 `MdPropType.MAP` + `rawBlock` 原样保留、可删除（M7）；DataView 日期比较改算子模型（dueOp/startOp/scheduledOp，M4）；`FROM #tag` 统一笔记级语义；Mermaid 双圆/边正则交替修复（M11）；数学公式脚本递归深度防护。
- **UI 层**：任务勾选按行号定位替换（`MdListItem.lineNumber`，失配回退首处匹配，U12/M2）；`syncIndex` 清幽灵行（U8）；`openToken` 防打开笔记竞态（U9）；重命名/移动改写历史与最近路径引用（U13）；快速追加补末行换行（U14）；切笔记/编辑态切换清撤销栈与补全（`@Monitor`，U1/U11）；非编辑态手写先入编辑（U5）；4 处 ForEach key 改稳定唯一值（U3）；分享扩展按官方 Share Kit 重写（`getSharedData` + `terminateSelfWithResult`）；卡片 formId 改 `FormParam.IDENTITY_KEY`（U10）；`CopyOptions.Default` → `LocalDevice`。

### v0.3.0 触摸全死回归：根因与修复（2026-11-12）

- **现象**：v0.3.0 所有界面触摸完全无响应（仅系统返回键可用），三台模拟器与真机一致；v0.2.0 正常。最初疑似"模拟器触摸注入失效"，实为应用自身回归。
- **根因**：4b71a43（键盘避让重做）把全部弹层统一包进一个**常驻全屏 `Stack`**（`Index.ets` `build()` 根 Stack 的最后一个子节点，见上文"弹层让位"设计）。无弹层激活时该 Stack 虽为空，但仍占满 100%×100% 且位于最上层——ArkUI 容器按 bounds 参与命中测试，视觉为空并不豁免——**拦截了整屏触摸**。
- **定位**：hap 级/字段级/环境级排查（签名、pack.info、AOT、install 幻影）逐一排除后，源码二分锁定 4b71a43；再对 Index.ets 做 hunk 级二分（dbacd36 基底 + 子集 patch + 编译桩），单 hunk（overlays 包裹 Stack）即可复现触死。
- **修复**：该 overlays Stack 追加 `.hitTestBehavior(HitTestMode.Transparent)`——空态时触摸穿透到底层内容；弹层出现后其子节点自身（Default 模式）照常消费触摸，弹层交互不受影响。
- **验证**（三台模拟器）：5559 全流程（欢迎页点击 → 新建仓库对话框聚焦输入「示例仓库修复测试仓」→ 创建成功进入主界面）；5555 点击打开笔记、5557 文件树展开均正常（真实仓库 `install -r` 保数据升级，零改动）。键盘避让的 padding 上移逻辑不受影响（创建对话框聚焦时正常上移让位键盘）。

### 验证状态（2026-11-12）

- `devecocli check arkts` 通过（仅剩已知资源名误报，真实错误 6 处已修：SharedRecord 可空字段、`SyncBaselineRow` 未导出、CopyOptions 枚举值）；`devecocli build` 成功。
- 三台模拟器（5555/5557/5559）安装新版启动正常、无新增 crash（a11y 渲染验证：5555 任务清单、5557/5559 目录树均正常）。
- 5559 内容注入回归测试通过：有序列表源码序号（5/6/10）、含括号 URL 自动链接、live dataview `TABLE ... FROM #tag WHERE due < date(today) AND start <= date(today)` 正确渲染出该笔记行（页面级 FROM #tag + 日期算子端到端生效）。
- **交互项验证受阻**：三台模拟器触摸注入再次全部失效（含重启后仍无效，5557 重启后 file 通道恢复正常、5559 重启后触摸仍失效），任务勾选、撤销清理、手写保存、分享/卡片扩展等交互行为本轮无法驱动，待模拟器恢复或真机补验。

### 键盘避让重做：编辑工具栏紧贴键盘，底部导航栏沉到键盘下（2026-11-11）

- **问题**：原先全局 `KeyboardAvoidMode.RESIZE`，键盘弹出时整个页面压缩，底部「笔记 / 设置」悬浮导航栏被一起顶到键盘上方，挡住视线。
- **方案**（`Index.ets`）：窄屏且编辑区进入「键盘交互态」（`editorKeyboardMode`）时改用 `KeyboardAvoidMode.NONE`——页面不被压缩，底部导航栏沉到键盘下方不可见；编辑区按 `keyboardHeightChange` 事件抬升 `keyboardHeight`，使编辑格式工具栏紧贴键盘上沿。
  - 键盘高度：Index.ets 订阅 `window.on('keyboardHeightChange')`，`aboutToDisappear` 取消订阅。
  - 避让策略切换：编辑器 `onTouch`（先于聚焦）即切换为 NONE，避免键盘弹出瞬间页面跳动；切页签 / 取消保存时恢复 RESIZE。
  - 弹层让位：所有弹层统一包进一个 `Stack`，NONE 避让时按键盘高度 `padding` 上移，弹层不会被键盘遮挡。
  - 宽屏（≥600vp）无底部悬浮导航栏，保持 RESIZE 不变。

### 六个「代码级断层」修补（2026-11-11）

1. **模板 `{{cursor}}` 少截 1 字符**：`TemplateEngine.render` 用 `+ 9` 截断占位符（实际长度 10），正文会残留 `}`。改为按 `CURSOR_TOKEN.length` 截断；并新增单测。
2. **模板光标位置未生效**：`createNoteWithTemplate` / `openDailyNote` / `openWeeklyNote` / `openDailyNoteByDate` 计算了 `cursorOffset` 却没用。现在置 `vm.pendingCaret` 并进入编辑态，页面在 `TextArea.onAppear` 里调用 `textEditorController.caretPosition()` 定位光标。
3. **编辑模式返回键丢弃草稿**：`onBackPress` 直接 `cancelEdit()`。改为 `exitEditWithSave()`——草稿有变化则自动保存并提示「已自动保存修改」，无变化才取消。
4. **编辑工具栏窄屏溢出**：15+ 个按钮塞在不可滚动 `Row` 里，撤销/重做/IMG 被裁切。改为 `Scroll`（横向）+ `scrollBar(BarState.Off)`，并新增 `[[`、`#` 快捷按钮（17 个按钮）。
5. **回收站无查看/恢复入口**：`listTrash()` / `restoreNote()` 已有实现但 UI 缺失。新增 `trashOverlay()` 浮层（逐条「恢复」+ 底部「清空回收站」），菜单新增「回收站」入口。
6. **未创建双链无响应 / 嵌入忽略锚点**：
   - `openLink` 解析不到笔记时自动创建同名笔记并打开（双链「先写链接，后填内容」），并提示「已创建新笔记」。
   - `loadEmbed` 支持 `![[笔记#章节]]`：新增 `extractSection()`，抽取目标标题到下一个同级/更高级标题之间的正文。

### 属性面板增删属性（2026-11-11）

- `NoteInfoPanel` 属性页签新增「+ 新增属性」表单（属性名 + 文本/开关/列表类型选择），每个属性行新增删除按钮。
- `VaultViewModel` 新增 `addProperty()` / `removeProperty()`，`updateProperty()` 改为「不存在则新建」；抽出 `currentProperties()` / `saveProperties()` 复用读写链路。

### Markdown 与编辑体验增强（2026-11-11）

- **==高亮==**：`MdInlineType.HIGHLIGHT` + InlineParser 解析 + `MdInlineSegment.highlight` + `MdInlineText` 用 `textBackgroundStyle` 着色（新增 `md_highlight_bg` 深浅色资源）。
- **宽表格横向滚动**：表格外包横向 `Scroll`，每列 `constraintSize({ minWidth: 96 })`，列多时不再被压成竖条。
- **补全增强**：`getWikiCompletionCandidates` 改为「前缀命中在前、包含命中在后」（输入 `[[读书` 可命中「2026-读书笔记」）；新增 `getTagCompletionCandidates`，输入 `#` 提示仓库内已有标签。候选项新增 `replaceFrom` 字段，补全时替换已输入的查询串。
- **点击标题重命名**：编辑器标题栏点击笔记标题直接打开重命名对话框。

### 验证状态（2026-11-11）

- `devecocli build` 通过；`devecocli check arkts` 仅剩已知的资源名误报。
- 新增单测：`TemplateEngine` 光标/占位符 4 例、补全前缀/包含与标签补全 3 例（hypium 仅能在 DevEco Studio 内运行）。
- **UI 交互验证受阻**：三台模拟器（5555/5557/5559）的触摸注入（`devecocli ui click` / `uitest uiInput click` / `uinput -T -c`）全部无响应（命令返回成功但界面无变化，a11y 树与实际渲染不一致），本轮只能完成构建级与代码级验证，交互项需在模拟器恢复后补验。

### 代码走查后的加固（2026-11-11）

对本次改动做了独立代码走查，发现并修复以下问题：

| 问题 | 修复 |
|---|---|
| 前缀补全会把已输入的前缀丢掉（`[[读书` → `[[笔记]]`） | 候选项统一「整体替换查询串」：`insertText = 完整标题 + ']]'`，`replaceFrom` 指向查询起点 |
| 自动建笔记可能覆盖同名文件 | 建前先查 `NoteDao.findByPath`，命中则直接打开，不写文件 |
| 历史回滚会被旧草稿覆盖 | 回滚前 `cancelEdit()`；切换笔记前自动落盘草稿（新增保护） |
| `replaceEditorText` 的中间空串回调污染撤销栈（首次撤销清空正文） | 新增 `programmaticEdit` 标志，程序化写入期间屏蔽 onChange |
| 退出编辑后避让策略未复位 | `exitEditWithSave` / `onBlur` / 键盘收起事件统一重新评估策略 |
| 点工具栏按钮会让输入框失焦、工具栏消失 | 17 个工具栏按钮加 `focusable(false)` |
| 工具栏横向滚动被编辑器侧滑手势抢走 | 横向 PanGesture 从编辑器容器移到正文（编辑区 / 预览区） |
| 返回键未关闭回收站等新弹层 | `onBackPress` 补齐全部弹层（回收站/重命名/新建目录/移动/日历/历史/模板/闪念/手写） |
| 属性写回会丢失嵌套 map / 注释等未识别内容 | `FrontmatterSerializer` 改为「按 key 合并」：只替换被改属性块，其余原样保留 |
| 属性面板顺序与写回不一致（DB 排序 vs 文件顺序） | 面板改用文件解析结果（与写回同源） |
| 删除属性立即落盘不可撤销 | 删除前弹二次确认；属性列表 ForEach key 改用属性名 |
| `==高亮==` 可匹配空内容（`====` 被吞） | 要求高亮体非空 |
| 章节锚点会误判代码块内的 `#` 注释行 | `extractSection` 跳过 ``` 围栏 |
| 周报跨年周命名与 Obsidian 不一致 | `weekKey` 改用 ISO 周年（2024-12-30 → 2025-W01） |
| 标签补全会命中 `C#` / URL 片段 | `#` 必须是标签起始（前面为空白/行首/`(`/`[`） |

### 待办（下一轮，按优先级）

1. ~~文件树长按菜单：目录（在此新建/新建子目录/重命名/删除）、文件（重命名/移动/回收站/分屏打开）。~~ → 已完成（`TreeItemMenuSheet` + `FileTreeView.onItemAction`）。
2. ~~页内查找 & 替换（当前只有全库搜索）。~~ → 已完成（`FindReplaceBar` + `FindReplaceUtils`）。
3. ~~图片点击全屏预览 + 双指缩放；代码块语法着色。~~ → 已全部完成（`ImagePreviewOverlay` + `CodeHighlighter`）。
4. ~~未链接提及（`unlinkedMentions`）、Dataview TABLE/LIST（`collectEntries`）、日历统计（`calendarMonth`）改走 RDB 索引。~~ → 已全部完成（`BlockDao.findMentions`、`TagDao.tagsByVault`、`PropDao.propsByVault`、`BlockDao.listBlocksByPaths`）。
5. ~~书签（★ 置顶区）与全屏全局图谱入口。~~ → 已全部完成（`VaultViewModel.bookmarks` + 首页/工作台书签区 + `DesignIndex` 图谱页）。

### Dataview live TABLE/LIST + 勾选实时消失（2026-11-10，TODO #4/#5 完成）

- TABLE/LIST 查询由静态解析升级为**联动索引数据**：`DataViewQuery` 解析列/条件，`VaultViewModel` 基于索引实时求值（不依赖 Web 兜底）。
- Dataview 任务**勾选后实时从列表消失**（符合查询条件即重新求值），对齐 Obsidian live query 行为。
- `LocalUnit.test.ets` 扩至 32 测（DataViewQuery 相关 8 测）；5559 验证 TABLE/LIST 渲染与勾选实时消失通过。

### 编辑工具栏两项修复（2026-11-10）

- **输入法遮挡修复**：`DefaultAbility` 在 loadContent 后设置 `setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE)`（官方 FAQ faqs-arkui-53 推荐做法）。键盘弹出时页面整体压缩，编辑工具栏自然贴在键盘上方，不再被遮挡。
- **insertFormat 失效修复**：`draftBuffer` 非响应式导致程序化更新不触发 TextArea 重渲染，且 `cursorPos` 仅在 onFocus 时记录（过期）。改为 Index.ets 持有 `TextAreaController`，`insertFormat` 用 `getCaretOffset().index` 取实时光标 + `addText(syntax, {offset: caret})` 原生插入；保留 `updateDraft` 拼接兜底防 draftBuffer 失同步。
- 三台模拟器验证通过：5559 窄屏（含保存落盘 + 文件内容复核）、5557 宽屏平板、5555 折叠屏（真实仓库上以插入后取消方式验证，未触碰用户数据）。

## v0.1.x 设计要点（历史参考）

### 响应式布局改造（适配 Mate X7 折叠屏）

- **断点**：`isWide = contentWidth >= 600vp`；`fixedPanelEnabled = contentWidth >= 900vp`。
- 窄屏（<600vp）：抽屉式文件树 + 底部 miniBar（半圆悬浮按钮 + 菜单：新建笔记/最近访问等）。
- 中等宽（600-900vp，如 Mate X7 展开 ~650vp）：文件树固定 250vp，**信息面板不挤压编辑区**，以 360vp 右侧悬浮层呈现（position/markAnchor x=100%、translate 过渡、左边框+阴影、自带关闭按钮、返回键可关）。
- 宽屏（≥900vp，如平板）：文件树 280vp + 固定信息面板 300vp。
- `onAreaChange` 宽窄切换时 `showRightPanel` 默认值 = `width >= 900`，不覆盖用户手动切换状态。
- **历史教训**：曾因宽屏分支固定宽度叠加（树 280 + 面板 300 + navRail 88）把 650vp 的 X7 编辑器挤到 0px——中等宽必须走悬浮层而非三栏并排。

### obsidian-tasks 兼容

- `TaskMetadata`（features/markdown/parser）：`- [ ]` 语法、✅ done / 🛫 start / ⏫⏬ priority / 🔁 recurrence / 📅 due 等 emoji 元数据的解析与回写。
- 勾选回写：`[ ]→[x]` 追加 `✅ YYYY-MM-DD`；取消勾选移除 ✅ 日期。
- 渲染在 MdBlockView 任务行：SymbolGlyph 复选框 + 行内文本 + 元数据 chips（task 标签、优先级、截止等）。

### Dataview 查询块（TASK 查询）

- **解析**：`DataViewQuery.ets`——```` ```dataview ```` 代码块内 `TASK` 类型 + `WHERE` 子句（AND 连接：`completed` / `!completed` / `contains(tags, "#x")` / `contains(text, "y")` / `file.name != this.file.name`）+ `GROUP BY file.link`。非 TASK 查询仍按普通代码块渲染。
- **渲染**：MdBlockView `dataViewTaskView()`——按来源文件分组（分组头 = 文件名）、任务行（复选框 + 文本 + chips）、空态文案 `md_dataview_empty`。
- **数据流**：MdBlockView `aboutToAppear` 解析查询 → `onLoadDataView(query, onResult)` 事件 → Index.ets 接线 → `VaultViewModel.runDataViewQuery()`（`dataViewCache: Map<string, DataViewTask[]>`，key = `query|selectedPath`，写操作后清缓存）。
- **勾选回写**：MdBlockView `toggleDataViewTask`（本地 checked 突变 + `slice()` 强制 ForEach key `dv_${index}_${task.item.checked}` 重建）→ `onToggleDataViewTask(task, checked)` → `VaultViewModel.toggleTaskInNote()`：
  - 来源笔记 = 当前笔记：复用 `toggleTask()`（noteContent 替换 + 重解析）。
  - 跨笔记：readNote → replace → writeNote → 清缓存 → refreshNote。
  - **关键修复（2026-11-09）**：勾选后必须同步 `task.item.rawLine = nextLine`，否则二次勾选（取消）基于旧行文本计算无 diff 而提前 return，无法还原。
- 已在真机 + 三台模拟器验证：渲染、过滤（`WHERE !completed` 排除已完成）、勾选往返回写均正常。

### 信息面板页签调整（2026-11-09）

- 大纲/反链/标签/属性页签字号 13fp → 15fp，选中页签 Medium 字重，页签栏高 42 → 48（NoteInfoPanel.ets）。

### 其他近期功能

- **最近访问**：RecentNotesPanel，按最近打开排序。
- **miniBar 菜单**：窄屏底部半圆悬浮按钮展开菜单（新建笔记等）。
- **信息面板右滑呼出**：宽屏从屏幕右缘右滑打开信息面板。
- **导航栏**：NavRail（宽屏侧栏）+ 底部 Tabs（窄屏）双形态。

### 四大功能批次 + P1/P2 增强（2026-11-11，未发布）

**A 文件树管理**：新建文件夹 / 重命名 / 移动到… / 移入回收站 / 清空回收站（`.trash` + 时间戳防重名，可恢复）；`NoteDao.updatePath/removeByPath/listByPathPrefix`（保 id，不 delete+insert）；`LinkRewriter`（`[[旧名]]`、`|别名`、`#锚点` 精确重写，lookahead 匹配）；`AttachmentResolver`。

**B 双链闭环与嵌入**：锚点链接（`[[笔记#标题]]`）可点击跳转（`openLink` 拆锚点 + 360ms `scrollToBlock`）；外链走 `AbilityContextHolder` + `startAbility(Want{uri})` 拉起浏览器；`![[笔记]]` 嵌入块递归渲染（depth ≤ 2，只读）。

**C 图片附件全链路**：`![[x.png]]` / `![](path)` 独占行识别为图片块（支持 `|300` 像素宽）；`![[笔记]]` 为嵌入块；工具栏 IMG → PhotoViewPicker → 拷入 `attachments/` → 插入引用；同步层新增 `pushBinary/pullBinary/mkdirRemote`，WebDAV 支持二进制与 MKCOL，`SyncFileFilter` 分流，冲突 local-wins。

**D 编辑器生产力**：Wiki 补全浮层（光标跟随 + 候选过滤）、列表续行、撤销/重做（600ms 合并、50 步上限、`expectedText` 守卫防 onChange 递归）、工具栏 ↶ ↷ IMG。

**P1**：模板系统（`TemplateEngine`：`{{title}}/{{date}}/{{date:FMT}}/{{time}}/{{week}}/{{cursor}}`，支持默认/日记/周报模板）；属性面板交互式编辑（BOOLEAN→Toggle、LIST→标签胶囊增删、日期→日期选择器、标量→行内编辑，回写并重索引）；Dataview `SORT field ASC|DESC` / `LIMIT n` / 日期比较（`due` vs `today`/`now()`）；Callout 折叠（`> [!NOTE]- 标题`）；原生 LaTeX 渲染（`MathRenderer.toPlain`，Unicode 上下标）与原生 Mermaid 渲染（`MermaidFlow` 分层布局 + Canvas 绘图）；文件历史（`.history/` 快照 ≤ 20、LCS 行级 Diff、回滚）；日历面板（月历网格、有日记圆点、未完成角标、本周周报、日记创建）。

**P2**：局部图谱（1~2 跳 outgoing+backlinks，力导向布局，信息面板第 5 页签）；分屏双开（宽屏第二栏只读预览 + 关闭按钮）；服务卡片（`FormExtensionAbility` + `form_config.json`）；分享面板（`ShareExtensionAbility`，外部 Markdown 转笔记）；手写速记（Canvas 采集 → PixelMap → PNG → `attachments/` → 插入引用）；反链面板增加「未链接提及」与一键转双链。

### 验证阶段修复的缺陷（2026-11-11）

1. **Mermaid 解析崩溃（App 闪退）**：`MermaidFlow.parse` 正则捕获组编号错位（`edge[3]` 当作 label、`edge[4]` 当作目标节点），目标节点为 `undefined` → `node.label` 为 `undefined` → `.length` 抛 TypeError，含 Mermaid 图的笔记一打开即崩。已修正捕获组并捕获两端节点形状，另加 `try/catch` 兜底降级为展示源码。
2. **数学公式渲染空白**：块级公式走 ArkWeb（`loadData` 未生效）渲染为空盒；行内公式只剥离 `$` 不排版。改为原生渲染：`MathRenderer.toPlain` 输出 Unicode 上下标文本（`a²`、`E = mc²`、`(1)/(2)`、`√(x)`），块级居中显示、行内走 `MdInlineFlattener`。
3. **列表型属性之后的键被丢弃**：`FrontmatterParser` 在解析列表属性后仍自增游标，导致 `tags:` 之后的 `due:` 等属性既不显示也会在属性回写时丢失。已修正游标推进逻辑并补单测。
4. **外部改动不入索引**：应用只索引「无 block 的笔记」，被外部修改（同步 / 手动覆盖）的笔记其属性、大纲、反链长期为旧值。新增 `VaultViewModel.syncIndex()`：按 mtime + size 增量比对，仅重建变化笔记（启动与同步完成后调用）。
5. **宽屏缺少笔记级菜单**：平板/折叠宽屏布局没有笔记列表头部，重命名/回收站/日历/模板/历史/分屏双开等入口不可达。已在编辑器标题栏补 `sys.symbol.more` 按钮（`bindMenu(moreMenuBuilder)`），分屏时自动收起右侧信息面板。
6. **改名后反链未重写**：`IndexPipeline.collectLinks` 只遍历 `block.inlines`，漏掉列表项中的链接。已补 `collectItemLinks` 递归列表项，并在 `renameNote` 保留文件扫描兜底 `rewriteLinksByScan`。

### 三机验证记录（2026-11-11）

| 设备 | 形态 | 验证内容 | 结果 |
|---|---|---|---|
| 127.0.0.1:5559 | 窄屏手机 1280×2832 | 改名→双链自动重写、回收站、日历、属性面板、局部图谱、Callout/数学/Mermaid/Dataview SORT+LIMIT | 通过（测试仓库已还原为空） |
| 127.0.0.1:5557 | 宽屏平板 2880×1920 | 三栏布局、笔记级菜单、分屏双开第二栏 | 通过 |
| 127.0.0.1:5555 | 折叠屏 2210×2416 | 宽屏布局、笔记级菜单入口 | 通过 |

> 5555 / 5557 为用户真实仓库，验证仅只读（打开笔记、切换面板、进入菜单），未写入任何内容。

## 关键架构决策

### 存储与索引

- 笔记文件存应用沙箱 `files/vaults/<vaultId>_<name>/`；元数据入 RDB（relationalStore）。
- DAO 层：Note/Block/Link/Prop/Search(FTS)/Tag/Vault/SyncState。**直接向沙箱推新文件不会入索引**——必须经 VaultManager 写入或覆盖 DB 已登记笔记后 refreshNote。
- IndexPipeline 增量索引：block/link/tag/prop 表随笔记保存更新，支撑大纲/反链/标签/属性面板与搜索。

### Markdown 管线

```
raw → FrontmatterParser → BlockParser（块级：标题/列表/任务/代码/引用/表格/dataview…）
    → InlineParser（行内：强调/链接/标签/wikilink/行内代码…）
    → MdDocument 模型
渲染：MdDocumentView → MdBlockView（按块分发）→ MdInlineText（行内）
兜底：MdWebFallback（ArkWeb 渲染复杂 HTML 块）
```

### 状态管理约定

- ViewModels（VaultViewModel/SearchViewModel/SyncViewModel）用 `@ObservedV2` + `@Trace`。
- 页面 Index.ets 及 products/default 下全部组件均为 V2（`@ComponentV2` + `@Local/@Param/@Event` 等），通过事件回调与子组件交互。
- 跨层异步数据用回调式事件（如 `onLoadDataView(query, onResult)`）。
- `VaultViewModel.draftBuffer` 刻意保持非响应式（非 `@Trace`），避免输入时重建 TextArea 造成光标跳动；程序化更新须走 `TextAreaController`（见"编辑格式工具栏"）。

## 已知问题与 TODO

1. **CLI 单元测试命令**：`common`、`markdown`、`vault`、`default` 四模块均可通过 DevEco Studio 安装目录 `hvigorw.js test --mode module -p "module=common@default,markdown@default,vault@default,default@default"` 在本地命令行直接执行。
2. `devecocli check arkts` 资源引用误报（见 AGENTS.md）。
3. `C:\Users\song\.local\bin\deveco.exe` 可能被 WDAC 拦截，用 Temp 副本 workaround（见 AGENTS.md）。
4. ~~Dataview TABLE/LIST 为静态解析渲染~~ → 已完成 live 化（见"近期变更"）。
5. ~~Dataview 勾选后任务不实时从列表消失~~ → 已完成实时消失（见"近期变更"）。
6. 真机验证遗留：`2026-10-15.md` Gemini OAuth 任务曾被勾选、`Hermes记录.md` 有一行误插 `验证任务A`，待用户在应用内手动处理（用户数据，非代码问题）。
7. 5555（折叠屏模拟器）UI 自动化偶发 a11y 树与实际渲染不一致、Toggle 点击不生效（"设置→仓库管理→新建"对话框），根因未明；屏幕熄灭也会导致点击失效（先 `power-shell wakeup; power-shell setmode 602`）。
8. **服务卡片为静态视图**：本 SDK 卡片应用禁 `@StorageLink/@StorageProp`（`'StorageLink' can't support form application`）且未提供 `FormComponent`，卡片页无法取动态数据；真实数据由 `formProvider.updateForm` 发布（卡片侧渲染未验证）。可在设置里手动添加卡片。
9. ~~**分享面板**已注册为 `entity.system.share` 扩展（`skills`），需从第三方应用分享 Markdown 才会触发；系统分享面板的实测触发路径未覆盖~~ → **已于 2026-11-24 实测覆盖**：`.md`/`.txt` 文件分享全链路通过（文件管理器 → 分享面板 → MySidian → 落盘 + DB + UI），浏览器 URL 分享正确缺席（类型不匹配），见当日"近期变更"。
10. **数学公式为 Unicode 近似**：分数渲染为 `(a)/(b)`（非堆叠），复杂公式（矩阵、多行对齐）不支持；如需专业排版需引入 KaTeX/Web 方案。
11. **宽屏分屏时右侧信息面板自动收起**：分屏 + 信息面板同时展开会把正文挤得过窄，故分屏时优先收起信息面板（可手动再打开）。

## 验证环境备注

- 三台模拟器形态覆盖：窄屏（5559）/ 中等宽折叠（5555）/ 宽屏平板（5557），UI 改动应三机回归。
- 测试数据注入与 UI 自动化技巧见 AGENTS.md"模拟器专属技巧"与"UI 自动化要点"。
