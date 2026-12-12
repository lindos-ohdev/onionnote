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

（暂无进行中任务）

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
