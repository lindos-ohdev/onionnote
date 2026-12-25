# AGENTS.md — AI 协作指南

本文档面向 AI 编码助手（及新成员），说明本项目的构建/验证工作流、代码规范与已知坑。项目概览见 `README.md`，开发状态见 `doc/DEVELOPMENT.md`。

## 构建与验证命令

```powershell
devecocli build                          # 构建（权威验证；成功才算完成）
devecocli check arkts <.ets 文件列表>      # 静态检查，build 前跑一次（非替代）
devecocli run --skip-build               # 装机运行（必须先 build 成功）
```

- `devecocli check arkts` 对 `"app.string.xxx"` 资源引用会报 "Unknown resource name" —— **已知误报**，以 `devecocli build` 为权威。
- 若 `C:\Users\song\.local\bin\deveco.exe` 被 Device Guard / WDAC 拦截（报 "blocked by your organization's Device Guard policy"），复制到 `C:\Users\song\AppData\Local\Temp\deveco\` 再以 `deveco2.exe __devecocli-proxy -- build` 调用。
- 单元测试位于 `features/markdown/src/test/LocalUnit.test.ets`（等）。CLI 可直接跑（无需 DevEco Studio GUI）：`$env:DEVECO_SDK_HOME="C:\Program Files\Huawei\DevEco Studio\sdk"; & "C:\Program Files\Huawei\DevEco Studio\tools\node\node.exe" "C:\Program Files\Huawei\DevEco Studio\tools\hvigor\bin\hvigorw.js" --mode module -p module=markdown@default test --no-daemon`；结果文本在 `features/markdown/.test/default/intermediates/test/coverage_data/test_result.txt`（75 用例约 16s；DEVECO_SDK_HOME 未设时报 00303217 配置错误）。
- 移动/重命名文件或调整 import（含按棘轮规则提取子文件）后，必须对受影响文件重跑 `devecocli check arkts` 与 `devecocli build`。
- 修复 Bug 或改动业务逻辑时，默认补充或更新对应单元测试（即使未显式要求）；聚焦验证可按目标模块单独运行单测。

### 签名配置与敏感材料（严禁入库）

- git 跟踪的 `build-profile.json5` 的 `signingConfigs` 恒为空数组 `[]`（签名材料不上传）。
- 本地 `build-profile.json5` 含签名材料，已设 `git update-index --skip-worktree` 隔离（`git ls-files -v` 显示 `S`）；签名版备份在 `build-profile.signed.json5`（已 gitignore）。
- 新克隆/换机后：复制 `build-profile.signed.json5` 覆盖 `build-profile.json5` 并重设 skip-worktree；或在 DevEco Studio（File → Project Structure → Signing Configs）重新自动签名。
- 无签名配置时 `devecocli build` 只产出 `default-default-unsigned.hap`（无法装机），必须带签名材料构建。
- **AGC 与凭据文件防护**：`.gitignore` 已屏蔽 `agconnect-services.json`（`**/agconnect-services.json`）、签名与证书私钥（`*.p12`、`*.p7b`、`*.cer`、`*.pem`、`*.key`、`*.keystore`、`*.jks`）及 `.env*`；**严禁**使用 `git add -f` 强行提交，也禁止将 `client_secret`、`agcgw`、`developer_id`、`cp_id`、真实账号/Token/WebDAV 密码、本地用户绝对路径及私密笔记内容写入源码、测试、截图或 `README.md`。

### AGC 上架发布签名与打包流程（hap-sign-tool）

日常 `devecocli build`（debug 材料自动签名）仅供装机调试；**AGC 上架的发布签名 `.app` 不走 build-profile**（hvigor 密码字段仅接受 DevEco material 目录加密的密文，明文密码无法配置），改用官方 hap-sign-tool 对 unsigned 包明文签名：

1. **发布证书与 Profile**（AGC 申请，放 git 仓库外独立目录，本机在项目同级 `鸿蒙调试与发布证书\`）：CSR 密钥算法必须 **EC**（`keytool -genkeypair -keyalg EC -keysize 256`），RSA 会被 AGC 拒"CSR 文件无效"（FAQ faqs-appgallery-69）；发布 Profile type=release、分发类型=app_gallery；keystore 密码明文存同目录 `release_key_password.txt`。**续期节点：发布证书与发布 Profile 同日到期 2029-11-28**（3 年期），到期前需在 AGC 重新申请并重签；发布证书每账号上限 3 个（已用 1），**发布私钥 p12+密码是唯一不可再生资产**（丢失即烧配额），必须保持 git 仓库外独立目录 + 异地加密备份。
2. **构建 unsigned release 包**：release 模式（混淆开启）产出 `build\outputs\default\onionnote-default-unsigned.app`；release 构建需 java 在 PATH（JBR 在 DevEco Studio `jbr\bin`），否则 `spawn java ENOENT`。注意：release 构建会把各模块生成的 `BuildProfile.ets`（`BUILD_MODE_NAME`/`DEBUG`）翻成 release，提交前 `git checkout -- */BuildProfile.ets` 还原。
3. **sign-app 签名**：`java -jar <DevEco sdk>\default\openharmony\toolchains\lib\hap-sign-tool.jar sign-app -keyAlias "releaseKey" -signAlg "SHA256withECDSA" -mode "localSign" -appCertFile <发布.cer> -profileFile <发布.p7b> -inFile <unsigned.app> -keystoreFile <发布.p12> -outFile <版本-release-signed.app> -keyPwd <明文> -keystorePwd <明文>`。
4. **验证**：`verify-app -inFile <signed.app> -outCertChain out.cer -outProfile out.p7b`（输出后缀必须 `.cer`，`.pem` 报 11012005）→ `verify-profile` 确认 type=release → 装机冒烟（发布签名 hap 可直接 `hdc install`，卸载重装会清沙箱数据，先 tar 备份 vaults）。
5. **体积勿误判**：本项目无 native 代码（hap 不含 .so），release `.app` 约 1MB 属正常（混淆后 `modules.abc` ~1.7MB）；与 debug hap ~4.6MB 的差异是未混淆 abc，不是缺内容。

### 隐私同意架构（2026-11-28 定案，勿回退）

- AGC「协议中心托管」隐私声明 → **系统标准隐私弹窗**负责首启征得同意（仅商店分发渠道生效）；**应用内严禁自建首启同意弹窗/门槛**——托管+自建=双弹窗，官方明确"发布审核将被驳回"（《隐私管理服务》文档、FAQ faqs-appgallery-84）。
- hdc/sideload 安装在上架前不弹系统弹窗属正常现象（FAQ faqs-appgallery-67），模拟器测试看不到系统弹窗不是 bug；GitHub sideload 版无同意门槛是**预期行为**。
- 应用内「关于 → 隐私政策」入口 = `vm.openExternalLink` 跳转 AGC 托管协议网页（URL 在 `SettingsSheet.PRIVACY_POLICY_URL`），满足"应用内可持续访问"合规要求。
- 如需运行时查同意状态/主动拉起标准弹窗：`@kit.AppGalleryKit` 的 `privacyManager`（`getAppPrivacyResult`/`requestAppPrivacyConsent`/`getAppPrivacyMgmtInfo`，需应用上架后真机，模拟器不支持）。

### 发布与提交前安全自检约定

- 发布新版本时，GitHub Release 仅上传**未签名**安装包（`default-default-unsigned.hap`，重命名为 `onionnote-x.y.z-unsigned.hap`），严禁公开附带 `-signed.hap`（注：`v0.1.0`、`v0.1.1`、`v0.2.0`、`v0.6.0`、`v1.1.0` 等早期历史 Release 曾附带过 `-signed.hap`，现已严格禁止）。
- 创建 Release 走 GitHub REST API：`git credential fill`（输入需 LF 文件重定向，PowerShell 管道 CRLF 会报错）取 token；body 用 `[System.IO.File]::ReadAllText` 读入（PS 5.1 的 `Get-Content` 字符串带 PSPath 属性导致 422）。
- **提交与发版前必须自检**：检查 `git diff --cached`、新增文件及产出 `.hap` 包内条目，确保不含 `agconnect-services.json`、私钥/证书、凭据、本机绝对路径或个人隐私邮箱；Git 提交作者保持使用 noreply 邮箱，如工作区存在无关本地改动，须在干净隔离的 tag worktree 中打包发布以保证源码与产物一致。
- **新增/变更权限必须提醒更新 AGC Profile**：只要改动任何 `module.json5` 中的 `requestPermissions`（尤其受限 ACL 权限如 `READ_WRITE_DOCUMENTS_DIRECTORY`、`FILE_ACCESS_PERSIST`），必须在回复与发版前显式提醒用户在 **AGC 重新申请权限并更新 Debug 与 Release 两份 Profile（`.p7b`）**，本地更新 `build-profile.json5`（保持 `skip-worktree`），并用 `hap-sign-tool verify-profile` 复核 `allowed-acls` 与 `verify-app` 后再打包上架（`scripts/audit-guard.ps1` 门禁 17 自动提醒）。

## 测试设备环境

| 设备 | 连接 | 说明 |
|---|---|---|
| Mate 90 Pro 手机模拟器 | `127.0.0.1:5555` | 1280x2832 @560dpi（3.5px/vp，~366vp sm），窄屏形态（底部悬浮导航栏 + 键盘避让问题的高发机型） |
| Mate X7 折叠屏模拟器 | `127.0.0.1:5557` | 展开 2210x2416 ~737vp md；折叠态 1080x2444 ~360vp 可复现窄屏布局 |
| Huawei_2in1_Foldable 二合一折叠模拟器 | `127.0.0.1:5559` | 展开 3296x2472 @288dpi（1.8px/vp，~1831vp lg 自由窗口）；折叠/外屏 2472x1648；M4.5 Split 主测机型 |
| MateBook Pro 2in1 模拟器 | `127.0.0.1:5563` | 自由窗口默认 ~829vp md，宽屏固定面板形态 |
| MatePad Pro 13 平板模拟器 | （当前未启动） | 2880x1920，宽屏固定面板形态 |
| 真机（无线调试） | `192.168.3.149:42073` | 端口可能变化；`hdc tconn <ip:port>` 重连（nova 14 Ultra） |

- 启动应用：`hdc -t <dev> shell aa start -a DefaultAbility -b com.mrsong.onionnote`（**没有** EntryAbility，用错报 10104001）。
- **真机 debug 包被拒 `install provision type not same`(9568286)**：设备曾装过 AGC 发布签名版且残留记录时发生；`bm uninstall` 报 304、`bm clean -n <bundle> -d/-c` 无效。2026-12-13 实测根因是**隐私空间（或子用户）里残留同包名旧版**——在隐私空间删除后即可安装 debug 包。排查顺序：隐私空间/子用户 → 重装商店版后卸载时选「不保留数据」→ 重启。
- 多设备在线时 devecocli 子命令必须带 `--device`。
- 用户要求：**UI 功能验证尽量在三台模拟器上都做**。
- **模拟器端口会变，且 `devecocli emulator list` 的 Name↔Serial 配对可能整体错位**：2026-12-24 实测该命令输出 5555=Huawei_2in1_Foldable/5557=Mate 90 Pro/5559=Mate X7，而 netstat 实证真实为 **5555=Mate 90 Pro、5557=Mate X7、5559=Huawei_2in1_Foldable、5563=MateBook Pro**（与 2026-12-11 一致）。权威判定法：`netstat -ano | Select-String ':55(55|57|59|63)\s'` 取监听 PID → `Get-CimInstance Win32_Process | ? { $_.CommandLine -match 'Emulator.exe' }` 读 `-hvd`/`-start` 名对应；亦可交叉验证截图分辨率。仅靠 emulator list 会在错误机型上"验证"功能（历史上按错误映射记录的机型验收需复核）。分辨率/密度参考 `%LOCALAPPDATA%\Huawei\Emulator26.0\productConfig.json`。
- 折叠屏模拟器可用 `devecocli emulator fold --target <serial> open|close` 切换形态（折叠态即窄屏布局）。
- **注入状态（2026-12-06 实测）**：四台模拟器 `uitest uiInput click` 均正常；`uinput -T -m x1 y1 x2 y2 ms` 拖拽注入正常（可驱动自由窗口移动/边缘 resize）。2026-11-11「触摸注入均无响应」的结论已过时（当时可能未重启模拟器）。注意 `uitest dumpLayout` 会包含**隐藏节点**（关闭态抽屉等），a11y 树≠视觉渲染，布局判定须以截图像素采样或几何坐标为准。
- **验证前核对安装时间**：模拟器可能残留旧包（曾致限宽 A/B 误判——设备上是 13:08 旧包而源码已到 18:27）。验证新功能前先 `hdc -t <dev> shell bm dump -n com.mrsong.onionnote` 核对 installTime，必要时 `hdc -t <dev> install -r products\default\build\default\outputs\default\default-default-signed.hap` 重装。

### UI 自动化要点（devecocli ui）

- `ui layout --format json` 输出 a11y 树（数组，节点含 bounds[l,t,r,b]/text/clickable），用 PowerShell `ConvertFrom-Json` 解析定位坐标。
- `ui screenshot --path <目录或.png>`：路径必须是**已存在目录或 .png 文件**（.jpeg 后缀会报错）。
- `ui text <str>`：**不支持换行**（原始 LF 会拆参、字面 `\n` 按字面输入、uinput -K -t 拒绝 LF）；以 `-` 开头的文本需 `--` 分隔；输入前先点击目标输入框聚焦。
- TextArea 无法通过键值（2046/28）输入换行；多行文本编辑建议用 hdc 沙箱直推文件（仅模拟器）。
- 主模型无视觉能力时，用 `recognize_ui_components` 工具分析截图（它不返回精确像素坐标，需 a11y dump 配合）。

### 模拟器专属技巧（userdebug）

- 可直接访问应用沙箱：`hdc shell ls /data/app/el2/100/base/com.mrsong.onionnote/haps/default/files/vaults/<id>_<name>/`；**真机不行**。
- 测试数据注入：`hdc file send 本地.md 沙箱内已有笔记路径` 覆盖内容 → `aa force-stop` → 重启应用。必须**覆盖 DB 中已登记的笔记**，新文件不会被索引。
- 真机锁屏自动解锁：power-shell wakeup + setmode 602 → 双击屏重试人脸 → 上滑。

## 任务文档先行制度（2026-12-11 定稿，勿回退）

- **开工前**：非平凡任务（涉及多文件改动、架构决策、或预计跨会话）必须先在 `doc/TASKS.md` 建立任务条目（模板见该文件）：目标、范围、方案要点、分步清单（含状态）、风险与回滚点。平凡的单词修改/文档润色不强制。
- **过程中**：每完成一个子步骤、或状态变化（阻塞、换方案、放弃），**立即**更新条目并刷新「最新进度」字段；严禁积攒到收尾一次性补写。这是 agent 崩溃 / 会话中断后接手者恢复上下文的第一凭据——接手顺序：`doc/TASKS.md`（进行中任务）→ 本文档 → `doc/DEVELOPMENT.md` 近期变更 → 代码。
- **收尾**：完成的条目标记「已完成」，摘要并入 `doc/DEVELOPMENT.md` 当日「近期变更」小节（audit-guard 门禁 11 比对提交日期）；未完成则保留条目并注明「进行中 + 下一步」，严禁静默遗弃。
- 与架构红线 10「会话补记」互补：补记管**结果**（提交日必须有当日小节），本制度管**过程**（任务进行中随时可被接手）。

## 代码规范（ArkTS 严格模式）

- 禁 `any`/`unknown`/`as` 断言（`JSON.parse` 后 cast 一次到命名 raw 模型除外）、禁索引签名（用 `Record<K,V>`）、禁解构、禁 `obj[key]` 动态取值、禁 `var`/`require`/动态 import。
- 对象字面量必须有显式类型上下文（类型化变量/参数/interface）。
- 状态管理按 struct 分代，**V1/V2 不得混用**：
  - V1 `@Component`：`@State/@Prop/@Link/@Provide/@Consume/@Observed+@ObjectLink` 等
  - V2 `@ComponentV2`：`@Local/@Param/@Once/@Event/@Provider/@Consumer/@Computed/@Monitor`，类装饰器 `@ObservedV2`+`@Trace`
- `build()` 与 `@Builder` 内只能放 UI 语法（属性值内三元可用，语句级 if/switch 禁止）；本地声明提升到文件作用域。
- 生命周期钩子（aboutToAppear 等）不得 private；V1 struct 不定义 getter 访问器。
- `@Param` 命名避开组件属性名（width/height/size 等）；跨文件引用必须 export，import 形式与 export 形式匹配。
- 深层状态突变不触发 V2 浅观察：用"突变 + 数组 slice()"或 key 含变化字段的 ForEach 强制重建。
- 动画统一通过 `@ohos/common` `DesignMotion`（设备分级时长 280/320/360ms + 弹簧曲线 `springCurve`，局部手势指示器可用 `curves.springMotion`，禁止新建 `Curve.Friction` 或 0ms 硬切）；`hilog` 记日志（`@kit.PerformanceAnalysisKit`）；`BusinessError` 仅从 `@kit.BasicServicesKit` 导入。
- 深浅色双模式：颜色一律走 `app.color.*` 资源，禁止硬编码。

## 架构红线与防返工不变量（2026-12-07 复盘沉淀）

基于仓库 118 次提交与 20 天密集返工复盘，新增或修改代码必须遵守以下不变量：

1. **聚合边界与异步并发**：
   - 严禁把单仓/单文档状态放在全局单例字段；状态归属按 `vaultId` / `docKey` 显式索引，并配清理钩子。
   - 异步流程（同步、打开、保存、选择器回调）必须在**首个 `await` 之前**同步获取互斥锁并快照请求上下文（`vaultId` / `docKey` / 配置），`await` 返回后必须校验代际令牌与取消标记。
2. **ArkUI 引擎不变量（勿用 CSS 心智假设）**：
   - **百分比受限弹窗**：外层带 `maxHeight: '84%'` 类约束时，`Column` 下的 `Scroll().flexShrink(1)` 不会主动扣除固定顶/底栏高度，硬编码 `maxHeight: 280/320` 在软键盘 `RESIZE` 下必溢出。统一在根 `Stack` 用 `.onAreaChange` 实时跟踪 `viewportHeightVp`，给 `Scroll` 设动态 `scrollMaxHeightVp()`；**严禁**在带 `.shadow(...)` 的卡片节点同写 `.clip(true)`。
   - **单行带操作键顶栏**：标题包入 `Stack.layoutWeight(1).clip(true)`（仅在 2in1 避让时放底层拖拽热区），右侧按钮全部 `.flexShrink(0)` + `.maxLines(1)`；禁止用 `Text.flexShrink(1)` 与 `Blank().layoutWeight(1)` 对顶。
   - **可变列表 `ForEach` 键**：排序、过滤或移除行时，键禁止裸用 `index`，必须使用「稳定身份 + 版本/变更字段」。
   - **视觉遮罩穿透**：仅作渐变遮罩的层使用 `HitTestMode.Transparent`（切忌用 `HitTestMode.None` 误吞下层点击）。
   - **通用图标资源路径**：`app.media.*` 通用图标统一放入 `common/src/main/resources/base/media/`（规避 `devecocli check arkts` 对 `products/default/` 嵌套路径漏扫导致的误报）。
3. **不可信外部边界消费点强约束**：网络体积熔断、WebDAV XML 响应合法性（`assertMultistatusPayload`）、路径逃逸/隐藏目录检测（`..` 校验必须在 `normalize` 之前）必须在消费边界就地强执行，禁止信任远端 `size` 或前序归一化假设。
4. **零僵尸代码与提交前自动化门禁**：
   - 删减或隐藏 UI 入口（页签/浮层/文案）时，必须在同一提交内清理对应的后台查询、定时刷新与孤儿文案；大型功能拆小步提交，避免 >2000 行无单测盲区合入；上架前隐私/能力先查 AGC 官方文档与 FAQ（sideload 行为不代表商店真机）。
   - 每次准备提交前运行 `powershell -ExecutionPolicy Bypass -File scripts/audit-guard.ps1`，确认全部硬性门禁 `[PASS]` 后再 `git commit`。

### 2026-12-10 复盘补充（近 5 日 Bug/返工共性根因沉淀）

5. **系统组件优先（防"手写三遍"）**：新浮层/菜单/对话框一律优先系统与官方组件——`.bindSheet()`、`.bindContextMenu()`、`promptAction.openCustomDialog`、HDS（`HdsNavigation`、`HdsSnackBar` 等）；手写全屏 Stack 浮层仅当系统组件确实无法满足且理由记录在 DEVELOPMENT.md 时才允许（audit-guard 对新增手写 `*Sheet.ets` 发警告）。教训：手写 M3 玻璃顶栏 3 天后被 HDS 官方组件取代、`TreeItemMenuSheet` 被 `bindContextMenu` 取代、手写弹窗连付 3 天键盘避让成本。
6. **API 选型预检**：采用任何新 ArkUI/HDS 组件前，先用 `devecocli docs search` 查官方文档与 FAQ（组件名 + 约束/限制/锚点/键盘），确认绑定时机与更新路径（如 `SegmentButtonV2` 挂载期绑定 items、`@ObservedV2` 原地突变是唯一动态更新方式；`ContextMenu` 锚点 auto-adjust 会丢弃 offset，见 faqs-arkui-1509），结论记入 DEVELOPMENT.md；禁止"验证阶段才发现组件语义"。
7. **机制三次法则**：不为首个消费者引入新机制/信号/抽象（教训：`WorkspaceLaunchSignal` 12-06 引入、12-07 即删）；出现第二次重复需求再抽象，抽象须同时记录删除条件。
8. **God-file 棘轮上限**：`DesignIndex.ets` 硬上限 4882 行（audit-guard 硬门禁 FAIL，现状已满载）；新功能必须拆出独立子组件文件而不是继续往里加；只有明确的提取重构才允许下调基线，**禁止上调**。
9. **用户术语单源**：用户可见文案术语全局唯一——「收藏」统一后禁止再向 string.json 引入「书签」字样（audit-guard 警告）；改名/统一术语时必须全仓搜索旧词并同步 string.json、分段控件标签、README 与文档。
10. **会话补记**：当日有源码提交的工作会话结束前，必须在 `doc/DEVELOPMENT.md` 增加当日"近期变更"小节（audit-guard 比对最近源码提交日期与最新小节日期，滞后即警告）；2026-12-05/07/08/10 四个最忙日无补记是教训。

### 2026-12-12 复盘补充（第二轮复盘：规则有效性审计后的类级根因沉淀）

对 12-10 沉淀规则做了有效性审计：红线 5/6/8/10 与门禁实测生效（系统组件化后整类 Bug 消失、DesignIndex 棘轮止增、文档零滞后），但 12-11/12-12 的 OOM 崩溃与 NoteInfoPanel 重构证明仍有**规则管不住的 Bug 类别**。以下按类补齐：

11. **代码级事实单源**：同一语义判定在解析/渲染/编辑三侧只允许一个实现（OOM 根因 = `isListItem` 的 `\s+` 与 `parseList` 的 `[ \t]` 两份「列表缩进」定义漂移；修复模板 = 统一收敛到 `matchListMarker` 单点）。新增任何「字符串→语义」谓词前必须 grep 是否已有实现，有则复用；禁止并写第二份再靠人工「对齐」。收藏/书签（文案）、noteTitle 双实现（命名）、空白类（解析）是同一疾病的三次发作。
12. **不可信输入的对抗性语料回归**：解析器、同步 XML、导入导出等消费不可信输入的边界，除手写用例外必须维持对抗性语料回归（固定种子伪随机 Unicode 语料，见 `LocalUnit.test.ets` 的 `parsesSeededAdversarialCorpusWithoutHangOrThrow` 与步进不变量兜底 `BlockParser.parse` 主循环）；改这些文件必须跑通对应模块单测再提交。模拟器 IME 只产 ASCII 空白——Unicode 空白类缺陷（OOM、输入法相关）是模拟器的结构性盲区，**解析器/输入法/键盘三类改动的验收必须含真机冒烟**。
13. **棘轮全量覆盖（防九头蛇）**：压住单个文件的复杂度只会把增长挤到别的文件（12-10 给 DesignIndex 上棘轮后，SettingsSheet 5 天 +494 行/+128%、WysiwygEditorEngine/VaultViewModel 持续膨胀）。audit-guard 门禁 8 已改为**全部 ≥1500 行文件 + 快速膨胀的 SettingsSheet（冻结 880）per-file 基线**；在基线文件内净增行即 FAIL，增长一律走「提取子组件/子 VM 文件」，提取重构下调基线永远允许。
14. **提交卫生与发布解耦**：一个 scope 一个提交（反例：dc31c34 五合一 26 文件、8d6f15b 三合一——回滚与 git bisect 粒度差）；Release 提交只动版本号不夹带功能。

### 2026-12-14 复盘补充（第三轮复盘：组合语义、基线接入与凌晨门禁）

12-13 单日 6 个小步提交零返工证明红线 11-14 生效；但同窗口仍出现三类**规则管不住**的新问题：blur bug 自 28931d7（12-09 22:12）存活 4 天跨 v1.6.2/v1.6.3 两个发布才被真机用户发现、issue #6 六面板嵌套滚动不可达、05a49b8（00:46）成为红线 14 落地后首例凌晨四合一违规。按类补齐：

15. **系统组件组合语义预检 + 脏状态转移验证**：红线 6 的 API 预检只覆盖单组件；组件**单独合规但组合失效**是新 Bug 主类（bindSheet 的 SheetPage 自带滚动 vs 面板内再套 Scroll→内容不可达；HdsNavigation 模糊为**单例状态** vs bindToScrollable 绑 4 容器→隐藏分段旧偏移钉死模糊；系统 sheet 拖拽手势吞垂直滚动）。规则：a) 系统组件与滚动容器/键盘/手势/分段状态**组合**使用时，必须额外检索该组合的官方约束（FAQ 关键词：「嵌套滚动」「多滚动容器」「单例」「键盘避让」「滚动截图」），结论记入 DEVELOPMENT.md；b) 任何绑定滚动/选择/分段的状态，验证清单必须含**脏状态转移路径**（滚动中途→切段/切页/关浮层后状态是否残留），只测干净状态不算验证——blur bug 的验证清单缺的正是这条。
16. **性能基线接入设计**：DEVELOPMENT.md 的实测基线是**设计输入**而非档案。解析基线（42ms/10KB ~ 3035ms/600KB，线性 ~5ms/KB）与组件纹理上限（常见 8192px，`hidumper -s 10 -a 'vktextureLimit'`，见 faqs-arkui-481）必须在设计阶段对照：a) UI 线程同步调用解析/IO/组件截图前先按基线估时，预估超 16ms 的路径须加进度反馈、大小熔断或异步化（反例：分享图片在 UI 线程同步 `MarkdownParser.parse` + `readTextSync`，大笔记可阻塞 ~3s，ANR 风险）；b) 分块渲染策略按**像素高度**封顶而非固定块数（反例：固定 6 块/段，单段含超长代码块仍可能超 8192px 纹理上限→截图 100001 静默失败，用户点了无反应）。
17. **极端条件测试必做（替代原凌晨重验，2026-12-26 定稿）**：常规单测/冒烟通过后，合入或发版前必须补充并实际执行**极端条件测试**（单测 + 相关模拟器实测，禁止只测“干净正常数据”）：
    - **边界与异常数据**：空值/空行/零/负数/`NaN`/超长无空格英文或标识、中文/空格/括号文件名、跨午夜/跨年/极端时间戳、`.history`/`.trash` 等隐藏目录噪音；
    - **规模与性能压力**：大仓库（数千篇笔记）、大文件、长列表/深层目录，验证首帧响应、滚动/排序流畅度且无 `APP_FREEZE`/`14800024`；
    - **并发与脏状态转移**：快速切库/重扫/取消、并发写事务、滚动中途切页/切段/关浮层、权限失效或网络中断回退；
    - **平台与权限差异**：按受影响形态在对应模拟器实测（手机 / 折叠屏 / 2in1 / 平板、`Documents/` 与 `userDir`、系统弹窗与服务卡片），真机专属能力标注待真机补测；未实际验证的项目不得宣称通过。

### 2026-12-21 复盘补充（第四轮复盘：抽象收敛、locale 单源与 UI 线程卸载）

对近 5 天 22 个提交（12-20 重构批 + 12-21 issue 修复批）做了全量复盘：12-20 上午一次重构拆 4 个单 scope 提交是红线 14 的正向兑现；但同窗口出现 3 条 fix-on-fix 链（分享管线 5 连补丁、列表内嵌标题 `2af2fa6→d062449`、i18n `0741389→2c11d96`）与 1 条重构回归（`95ee136` Repeat 模板名崩溃）。跨链最大公约数根因 = **「同一语义的多个承载点失去单源」以三种新形态复发**（并发模型缺单源 / i18n 键值跨 locale 无校验 / 运行时字符串契约无类型绑定），红线 11 只覆盖了「字符串→语义谓词」一种形态。按类补齐：

18. **抽象收敛律（半抽象禁令）**：引入新谓词/新抽象时，必须**同 commit 收敛被它取代的所有旧实现点**——只新增不替换 = 两个谓词并存，旧路径下次仍按旧语义出错（教训：`2af2fa6` 新增 `isHeadingParagraph()` 却留 4 处裸判 `WysiwygBlockKind.HEADING`，`d062449` 当夜再补）。**合法例外**：纯类判断——serialize/parse/构造/trigger 等「源码 markdown 形态」判断，与 Enter-split 这类「列表内嵌标题须走列表续行而非标题退出」的语义分支，**必须保持裸 `kind === HEADING`**，强行改 `isHeadingParagraph` 会引入回归。落地前先 grep 全部命中点逐一分类（替换 vs 合法保留），audit-guard 不对此设硬门，但 DEVELOPMENT.md 须记录分类结论。
19. **UI 线程计算卸载律（红线 16 补强）**：UI 调用栈内按 5ms/KB 基线预估 >16ms 的解析/序列化/图像合成，默认评估 **TaskPool** 子线程卸载（官方模式：faqs-arkts-40 `sendData` 主线程通信 + faqs-arkts-threading-model-15 可取消）；纯数据类（无方法/无循环引用，如 `MdBlock` 树）可结构化克隆传输。**跨 HAR 模块隔离注意**：TaskPool 线程加载的 HAR 因模块化线程隔离无法被主线程复用（faqs-arkts-47），且类实例跨线程传输丢失原型（仅读字段场景可用）。不满足 TaskPool 条件时，退而求其次 = setTimeout 让帧 + 进度浮层 + 大小熔断（现状分享管线即此形态），并在代码注释与 TASKS.md 记录延期理由。
20. **i18n 资源即代码，须配 locale 对等门禁**：手工翻译 N 键 × M locale 必出漂移（`0741389` 504×3 纯手工 → `2c11d96` 繁中 `自動自動` 错别字）。audit-guard **门禁 13（FAIL）** 比对各模块 base/en/zh_Hant string.json 的 `name` 键集合必须完全一致；新增键只改一个 locale 即 FAIL。**门禁 15（WARN）** 静态核对 `.templateId()` 返回的非空模板名必须存在 `.template('<name>', ...)` 注册（运行时字符串契约，编译器看不见，`95ee136` 即此类回归）。

## 编辑文件注意

- **严禁用 PowerShell Set-Content/Out-File 重写含中文的源码/资源文件**（编码会破坏），必须用专用编辑工具。
- 中文资源统一在 `products/default/src/main/resources/base/element/string.json`；模块级资源在各自模块 resources 下。
- 需要新权限时在 `module.json5` 声明（user_grant 需 reason + usedScene）。

## 里程碑与当前状态

git 历史以 M0-M6 里程碑推进（见 `git log`）；近期开发（未提交部分）见 `doc/DEVELOPMENT.md` 的"近期变更"。完成功能后应主动询问用户是否提交。
