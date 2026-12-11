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

### [2026-12-11] P0 零风险清债：死方法删除 + noteTitle 统一 + NoteInfoSheet 合并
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
