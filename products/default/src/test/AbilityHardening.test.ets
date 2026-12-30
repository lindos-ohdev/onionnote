import { describe, it, expect } from '@ohos/hypium';
import { ConfigurationConstant } from '@kit.AbilityKit';
import { SyncStatus, SyncFileFilter, SyncPathGuard, VaultInfo } from '@ohos/domain';
import { Breakpoints } from '@ohos/common';
import { ExtensionBridge, ShareNotifyPayload, VaultPath } from '@ohos/vault';
import { WysiwygBlockKind, WysiwygInline, WysiwygParagraph, WysiwygTriggers } from '@ohos/markdown';
import { WysiwygStyleHelper } from '../main/ets/view/design/WysiwygStyleHelper';
import { ExternalLinkGuard, ExternalLinkValidation } from '../main/ets/viewmodel/ExternalLinkGuard';
import { NoteSortPrefs } from '../main/ets/viewmodel/NoteSortPrefs';
import { NoteTimeFormatter, NoteTimeLabel } from '../main/ets/viewmodel/NoteTimeFormatter';
import { NoteHistoryStack } from '../main/ets/viewmodel/NoteHistoryStack';
import { DrawerGestureHelper } from '../main/ets/viewmodel/DrawerGestureHelper';
import { SyncHandoffHelper, SyncHandoffHint } from '../main/ets/viewmodel/SyncHandoffHelper';
import { SyncViewModel } from '../main/ets/viewmodel/SyncViewModel';
import { TypographyFontHelper } from '../main/ets/viewmodel/TypographyFontHelper';
import { FormTaskHelper, FormTaskToggleEvent } from '../main/ets/form/FormTaskHelper';
import { FormTaskLocator } from '../main/ets/form/FormTaskLocator';
import { ImmersiveWindow } from '../main/ets/defaultability/ImmersiveWindow';

export default function abilityHardeningTest() {
  describe('AbilityHardeningTest', () => {
    it('validates outbound external links with strict scheme whitelist', 0, () => {
      const okHttps: ExternalLinkValidation = ExternalLinkGuard.validate('  HTTPS://Developer.Huawei.com/doc?a=1  ');
      expect(okHttps.allowed).assertTrue();
      expect(okHttps.scheme).assertEqual('https');
      expect(okHttps.normalizedUrl).assertEqual('https://Developer.Huawei.com/doc?a=1');

      const okHttp: ExternalLinkValidation = ExternalLinkGuard.validate('http://notes.example.com:8080/notes');
      expect(okHttp.allowed).assertTrue();
      expect(okHttp.scheme).assertEqual('http');

      const okMail: ExternalLinkValidation = ExternalLinkGuard.validate('MAILTO:support@example.com');
      expect(okMail.allowed).assertTrue();
      expect(okMail.scheme).assertEqual('mailto');
      expect(okMail.normalizedUrl).assertEqual('mailto:support@example.com');

      expect(ExternalLinkGuard.validate('').allowed).assertFalse();
      expect(ExternalLinkGuard.validate('javascript:alert(1)').allowed).assertFalse();
      expect(ExternalLinkGuard.validate('file:///etc/passwd').allowed).assertFalse();
      expect(ExternalLinkGuard.validate('content://com.other/secret').allowed).assertFalse();
      expect(ExternalLinkGuard.validate('https://').allowed).assertFalse();
      expect(ExternalLinkGuard.validate('https://example.com/a\r\nb').allowed).assertFalse();
      expect(ExternalLinkGuard.validate('mailto:invalid').allowed).assertFalse();
      expect(ExternalLinkGuard.validate(`https://example.com/${'a'.repeat(2050)}`).allowed).assertFalse();
    });

    it('parses form toggle events and blocks path traversal before normalize', 0, () => {
      const validRaw: string = JSON.stringify({
        action: 'toggle_task',
        path: '日记/2026-12/2026-12-07.md',
        rawLine: '- [ ] 完成发布前检查'
      });
      const ev: FormTaskToggleEvent | null = FormTaskHelper.parseFormEvent(validRaw);
      expect(ev !== null).assertTrue();
      expect(ev!.path).assertEqual('日记/2026-12/2026-12-07.md');
      expect(ev!.rawLine).assertEqual('- [ ] 完成发布前检查');

      expect(FormTaskHelper.parseFormEvent('not-json')).assertNull();
      expect(FormTaskHelper.parseFormEvent(JSON.stringify({
        action: 'toggle_task',
        path: '../outside/secret.md',
        rawLine: '- [ ] x'
      }))).assertNull();
      expect(FormTaskHelper.parseFormEvent(JSON.stringify({
        action: 'toggle_task',
        path: '/abs/path.md',
        rawLine: '- [ ] x'
      }))).assertNull();
      expect(FormTaskHelper.parseFormEvent(JSON.stringify({
        action: 'other_action',
        path: 'a.md',
        rawLine: '- [ ] x'
      }))).assertNull();
    });

    it('toggles matching uncompleted task line while preserving CRLF and rejecting checked line', 0, () => {
      const lfDoc: string = '# 今日\n- [ ] 买牛奶\n- [ ] 写单测\n';
      const lfRes: string | null = FormTaskHelper.applyFormTaskToggle(lfDoc, '- [ ] 写单测');
      expect(lfRes !== null).assertTrue();
      expect(lfRes!.indexOf('- [x] 写单测') >= 0).assertTrue();
      expect(lfRes!.indexOf('- [ ] 买牛奶') >= 0).assertTrue();

      const crlfDoc: string = '# 今日\r\n- [ ] 买牛奶\r\n';
      const crlfRes: string | null = FormTaskHelper.applyFormTaskToggle(crlfDoc, '- [ ] 买牛奶');
      expect(crlfRes !== null).assertTrue();
      expect(crlfRes!.indexOf('- [x] 买牛奶') >= 0).assertTrue();
      expect(crlfRes!.indexOf('\r\n') >= 0).assertTrue();

      expect(FormTaskHelper.applyFormTaskToggle(lfDoc, '- [x] 已完成')).assertNull();
      expect(FormTaskHelper.applyFormTaskToggle(lfDoc, '- [ ] 不存在')).assertNull();
    });

    it('picks sync handoff hint only for fresh remote edits not currently being edited', 0, () => {
      const now: number = 1790000000000;
      const status: SyncStatus = new SyncStatus();
      status.pendingDownloads = 1;
      status.latestPulledNotePath = '项目/架构复核.md';
      status.latestPulledNoteMtime = now - 5 * 60 * 1000;

      const hint: SyncHandoffHint | null = SyncHandoffHelper.pickHandoffCandidate(
        2, status, '欢迎.md', false, now);
      expect(hint !== null).assertTrue();
      expect(hint!.vaultId).assertEqual(2);
      expect(hint!.path).assertEqual('项目/架构复核.md');
      expect(hint!.title).assertEqual('架构复核');

      // 正在编辑同一篇笔记时不弹出接续提示
      expect(SyncHandoffHelper.pickHandoffCandidate(2, status, '项目/架构复核.md', true, now)).assertNull();

      // 超过 30 分钟窗口不提示
      const stale: SyncStatus = new SyncStatus();
      stale.pendingDownloads = 1;
      stale.latestPulledNotePath = '旧笔记.md';
      stale.latestPulledNoteMtime = now - 45 * 60 * 1000;
      expect(SyncHandoffHelper.pickHandoffCandidate(2, stale, '', false, now)).assertNull();

      // 无远端下载时不提示
      const noDown: SyncStatus = new SyncStatus();
      noDown.pendingDownloads = 0;
      noDown.latestPulledNotePath = '项目/架构复核.md';
      noDown.latestPulledNoteMtime = now - 60000;
      expect(SyncHandoffHelper.pickHandoffCandidate(2, noDown, '', false, now)).assertNull();
    });

    it('resolves active vault preference with fallback and parses share notification payload', 0, () => {
      const v1: VaultInfo = new VaultInfo();
      v1.id = 1;
      v1.name = '默认仓';
      const v2: VaultInfo = new VaultInfo();
      v2.id = 4;
      v2.name = '工作仓';

      expect(ExtensionBridge.resolveActiveVaultFromList([v1, v2], 4)!.id).assertEqual(4);
      expect(ExtensionBridge.resolveActiveVaultFromList([v1, v2], 99)!.id).assertEqual(1);
      expect(ExtensionBridge.resolveActiveVaultFromList([], 4)).assertNull();

      const encoded: string = ExtensionBridge.encodeShareNotify(4, 1790000123456, '收件箱/剪藏|笔记.md');
      const parsed: ShareNotifyPayload | null = ExtensionBridge.parseShareNotify(encoded);
      expect(parsed !== null).assertTrue();
      expect(parsed!.vaultId).assertEqual(4);
      expect(parsed!.timestamp).assertEqual(1790000123456);
      expect(parsed!.path).assertEqual('收件箱/剪藏|笔记.md');

      expect(ExtensionBridge.parseShareNotify('')).assertNull();
      expect(ExtensionBridge.parseShareNotify('abc|123|a.md')).assertNull();
      expect(ExtensionBridge.parseShareNotify('0|123|a.md')).assertNull();
    });

    it('detects missing WebDAV credential invariant across configured vaults', 0, () => {
      expect(SyncViewModel.isMissingRestoredCredential('https://dav.example.com', 'song', '')).assertTrue();
      expect(SyncViewModel.isMissingRestoredCredential('https://dav.example.com', 'song', 'secret')).assertFalse();
      expect(SyncViewModel.isMissingRestoredCredential('https://dav.example.com', '  ', '')).assertFalse();
      expect(SyncViewModel.isMissingRestoredCredential('  ', 'song', '')).assertFalse();
    });

    it('computes 2in1 decor avoid width safely and rejects tablet centered pill', 0, () => {
      // 平板竖/横屏返回居中多窗胶囊（right≈半屏宽）或任意非 2in1 设备：一律返回 0。
      expect(ImmersiveWindow.computeDecorAvoidWidthVp(372, 56, false)).assertEqual(0);
      expect(ImmersiveWindow.computeDecorAvoidWidthVp(610, 56, false)).assertEqual(0);
      // 2in1 正常右上角三键矩形。
      expect(ImmersiveWindow.computeDecorAvoidWidthVp(12, 108, true)).assertEqual(128);
      // 2in1 异常居中胶囊与超大异常宽度保护。
      expect(ImmersiveWindow.computeDecorAvoidWidthVp(372, 56, true)).assertEqual(0);
      expect(ImmersiveWindow.computeDecorAvoidWidthVp(12, 240, true)).assertEqual(0);
      expect(ImmersiveWindow.computeDecorAvoidWidthVp(0, 0, true)).assertEqual(0);
      expect(ImmersiveWindow.computeDecorAvoidWidthVp(-10, 80, true)).assertEqual(0);
      // 顶栏夹紧保护：保底保留 240vp 给标题与操作按钮。
      expect(ImmersiveWindow.clampHeaderDecorAvoidVp(128, 300)).assertEqual(60);
      expect(ImmersiveWindow.clampHeaderDecorAvoidVp(128, 200)).assertEqual(0);
      expect(ImmersiveWindow.clampHeaderDecorAvoidVp(128, 600)).assertEqual(128);
      expect(ImmersiveWindow.clampHeaderDecorAvoidVp(0, 400)).assertEqual(0);
      // 顶栏编辑胶囊与右下角 FAB 严格互斥判定。
      expect(ImmersiveWindow.useHeaderEditPill(true, true, 139)).assertTrue();
      expect(ImmersiveWindow.useHeaderEditPill(true, true, 0)).assertFalse();
      expect(ImmersiveWindow.useHeaderEditPill(false, true, 139)).assertFalse();
      expect(ImmersiveWindow.useHeaderEditPill(true, false, 139)).assertFalse();
    });

    it('keeps shared SSOT helpers aligned across domain, vault, markdown, and common', 0, () => {
      // Markdown 扩展名剥离不误截普通版本号/目录名
      expect(SyncFileFilter.stripMarkdownExtension('hello.MD')).assertEqual('hello');
      expect(SyncFileFilter.stripMarkdownExtension('guide.markdown')).assertEqual('guide');
      expect(SyncFileFilter.stripMarkdownExtension('v1.2')).assertEqual('v1.2');
      // 隐藏文件/目录单源
      expect(SyncPathGuard.isHiddenName('.trash')).assertTrue();
      expect(SyncPathGuard.isHiddenName('notes')).assertFalse();
      // 自定义日记目录识别（同时兼容历史默认目录与日期前缀）
      expect(VaultPath.isDailyNotePath('Journal/随笔.md', 'Journal')).assertTrue();
      expect(VaultPath.isDailyNotePath('日记/随笔.md', 'Journal')).assertTrue();
      expect(VaultPath.isDailyNotePath('Inbox/2026-12-22.md', 'Journal')).assertTrue();
      expect(VaultPath.isDailyNotePath('Inbox/随笔.md', 'Journal')).assertFalse();
      expect(VaultPath.isDailyNotePath('随笔.md', '')).assertFalse();
      // 所见标签触发与 TagRules 单源对齐（拒绝全角标点与色值，放行普通标签）
      expect(WysiwygTriggers.matchInlineSyntax('#ai ') !== null).assertTrue();
      expect(WysiwygTriggers.matchInlineSyntax('#foo，bar ')).assertNull();
      expect(WysiwygTriggers.matchInlineSyntax('#10） ')).assertNull();
      expect(WysiwygTriggers.matchInlineSyntax('#1A1A2E ')).assertNull();
      // 断点判定单源
      expect(Breakpoints.fromWidthVp(360)).assertEqual(Breakpoints.SM);
      expect(Breakpoints.fromWidthVp(600)).assertEqual(Breakpoints.MD);
      expect(Breakpoints.fromWidthVp(840)).assertEqual(Breakpoints.LG);
      expect(Breakpoints.isWide(Breakpoints.SM)).assertFalse();
      expect(Breakpoints.isWide(Breakpoints.MD)).assertTrue();
    });

    it('normalizes persisted note sort mode with recent-modified default and guards stale load', 0, () => {
      expect(NoteSortPrefs.normalize(undefined)).assertEqual(NoteSortPrefs.MTIME_DESC);
      expect(NoteSortPrefs.normalize(null)).assertEqual(NoteSortPrefs.MTIME_DESC);
      expect(NoteSortPrefs.normalize('1')).assertEqual(NoteSortPrefs.MTIME_DESC);
      expect(NoteSortPrefs.normalize(true)).assertEqual(NoteSortPrefs.MTIME_DESC);
      expect(NoteSortPrefs.normalize(-1)).assertEqual(NoteSortPrefs.MTIME_DESC);
      expect(NoteSortPrefs.normalize(5)).assertEqual(NoteSortPrefs.MTIME_DESC);
      expect(NoteSortPrefs.normalize(NaN)).assertEqual(NoteSortPrefs.MTIME_DESC);
      expect(NoteSortPrefs.normalize(NoteSortPrefs.DEFAULT_ORDER)).assertEqual(NoteSortPrefs.DEFAULT_ORDER);
      expect(NoteSortPrefs.normalize(NoteSortPrefs.MTIME_DESC)).assertEqual(NoteSortPrefs.MTIME_DESC);
      expect(NoteSortPrefs.normalize(NoteSortPrefs.NAME_ASC)).assertEqual(NoteSortPrefs.NAME_ASC);
      expect(NoteSortPrefs.normalize(NoteSortPrefs.MTIME_ASC)).assertEqual(NoteSortPrefs.MTIME_ASC);
      expect(NoteSortPrefs.normalize(NoteSortPrefs.NAME_DESC)).assertEqual(NoteSortPrefs.NAME_DESC);

      // 双向切换语义与箭头显示
      expect(NoteSortPrefs.nextMode(NoteSortPrefs.DEFAULT_ORDER, NoteSortPrefs.DEFAULT_ORDER))
        .assertEqual(NoteSortPrefs.DEFAULT_ORDER);
      expect(NoteSortPrefs.nextMode(NoteSortPrefs.DEFAULT_ORDER, NoteSortPrefs.MTIME_DESC))
        .assertEqual(NoteSortPrefs.MTIME_DESC);
      expect(NoteSortPrefs.nextMode(NoteSortPrefs.MTIME_DESC, NoteSortPrefs.MTIME_DESC))
        .assertEqual(NoteSortPrefs.MTIME_ASC);
      expect(NoteSortPrefs.nextMode(NoteSortPrefs.MTIME_ASC, NoteSortPrefs.MTIME_DESC))
        .assertEqual(NoteSortPrefs.MTIME_DESC);
      expect(NoteSortPrefs.nextMode(NoteSortPrefs.MTIME_DESC, NoteSortPrefs.NAME_ASC))
        .assertEqual(NoteSortPrefs.NAME_ASC);
      expect(NoteSortPrefs.nextMode(NoteSortPrefs.NAME_ASC, NoteSortPrefs.NAME_ASC))
        .assertEqual(NoteSortPrefs.NAME_DESC);
      expect(NoteSortPrefs.nextMode(NoteSortPrefs.NAME_DESC, NoteSortPrefs.NAME_ASC))
        .assertEqual(NoteSortPrefs.NAME_ASC);

      expect(NoteSortPrefs.isChipSelected(NoteSortPrefs.MTIME_ASC, NoteSortPrefs.MTIME_DESC)).assertTrue();
      expect(NoteSortPrefs.isChipSelected(NoteSortPrefs.NAME_DESC, NoteSortPrefs.NAME_ASC)).assertTrue();
      expect(NoteSortPrefs.directionIndicator(NoteSortPrefs.MTIME_DESC, NoteSortPrefs.MTIME_DESC))
        .assertEqual(NoteSortPrefs.DIR_DESC);
      expect(NoteSortPrefs.directionIndicator(NoteSortPrefs.MTIME_ASC, NoteSortPrefs.MTIME_DESC))
        .assertEqual(NoteSortPrefs.DIR_ASC);
      expect(NoteSortPrefs.directionIndicator(NoteSortPrefs.NAME_ASC, NoteSortPrefs.NAME_ASC))
        .assertEqual(NoteSortPrefs.DIR_ASC);
      expect(NoteSortPrefs.directionIndicator(NoteSortPrefs.NAME_DESC, NoteSortPrefs.NAME_ASC))
        .assertEqual(NoteSortPrefs.DIR_DESC);
      expect(NoteSortPrefs.directionIndicator(NoteSortPrefs.MTIME_DESC, NoteSortPrefs.NAME_ASC))
        .assertEqual(NoteSortPrefs.DIR_NONE);

      // 比较器方向验证
      expect(NoteSortPrefs.compareMtime(100, 200, 'a.md', 'b.md', NoteSortPrefs.MTIME_DESC) > 0).assertTrue();
      expect(NoteSortPrefs.compareMtime(100, 200, 'a.md', 'b.md', NoteSortPrefs.MTIME_ASC) < 0).assertTrue();
      expect(NoteSortPrefs.compareName('Alpha', 'Beta', 'a.md', 'b.md', NoteSortPrefs.NAME_ASC) < 0).assertTrue();
      expect(NoteSortPrefs.compareName('Alpha', 'Beta', 'a.md', 'b.md', NoteSortPrefs.NAME_DESC) > 0).assertTrue();

      const genBefore: number = NoteSortPrefs.currentGeneration();
      expect(NoteSortPrefs.shouldApplyLoaded(genBefore)).assertTrue();
      const genAfter: number = NoteSortPrefs.markUserWrite();
      expect(NoteSortPrefs.shouldApplyLoaded(genBefore)).assertFalse();
      expect(NoteSortPrefs.shouldApplyLoaded(genAfter)).assertTrue();
    });

    it('guards folder drawer horizontal dominance, clamping, thresholds, and progress', 0, () => {
      // 非横向主导（垂直斜滑）不得触发抽屉拖拽遮罩
      expect(DrawerGestureHelper.isHorizontalPan(20, 20)).assertFalse();
      expect(DrawerGestureHelper.isHorizontalPan(20, 30)).assertFalse();
      expect(DrawerGestureHelper.isHorizontalPan(25, 10)).assertTrue();
      expect(DrawerGestureHelper.computeOpenDragDelta(20, 25, 280, false)).assertNull();
      expect(DrawerGestureHelper.computeOpenDragDelta(-10, 0, 280, false)).assertNull();
      expect(DrawerGestureHelper.computeOpenDragDelta(40, 0, 280, true)).assertNull();
      expect(DrawerGestureHelper.computeOpenDragDelta(40, 5, 280, false)).assertEqual(40);
      expect(DrawerGestureHelper.computeOpenDragDelta(400, 0, 280, false)).assertEqual(280);

      // 左滑关闭夹紧与非左滑忽略
      expect(DrawerGestureHelper.computeCloseDragDelta(10, 280)).assertNull();
      expect(DrawerGestureHelper.computeCloseDragDelta(-50, 280)).assertEqual(-50);
      expect(DrawerGestureHelper.computeCloseDragDelta(-400, 280)).assertEqual(-280);

      // 吸附阈值与进度
      expect(DrawerGestureHelper.shouldOpenAfterOpenPan(67, 419)).assertFalse();
      expect(DrawerGestureHelper.shouldOpenAfterOpenPan(68, 0)).assertTrue();
      expect(DrawerGestureHelper.shouldOpenAfterOpenPan(0, 420)).assertTrue();
      expect(DrawerGestureHelper.shouldCloseAfterClosePan(-55, -399)).assertFalse();
      expect(DrawerGestureHelper.shouldCloseAfterClosePan(-56, 0)).assertTrue();
      expect(DrawerGestureHelper.shouldCloseAfterClosePan(0, -400)).assertTrue();
      expect(DrawerGestureHelper.computeOffsetVp(false, 0, 280)).assertEqual(0);
      expect(DrawerGestureHelper.computeOffsetVp(true, 0, 280)).assertEqual(280);
      expect(DrawerGestureHelper.computeOffsetVp(true, -100, 280)).assertEqual(180);
      expect(DrawerGestureHelper.computeOffsetVp(false, -30, 280)).assertEqual(0);
      expect(DrawerGestureHelper.computeProgress(140, 280)).assertEqual(0.5);
      expect(DrawerGestureHelper.computeProgress(0, 0)).assertEqual(0);
    });

    it('supports form card quick task append, dimensions, source label, and summary', 0, () => {
      // 追加待办到今日日记「待办事项」标题下（缺失则自动创建，支持自动追加 #task 标签与去重）
      expect(FormTaskHelper.normalizeTaskTag('task')).assertEqual('#task');
      expect(FormTaskHelper.normalizeTaskTag('  #todo  extra')).assertEqual('#todo');
      expect(FormTaskHelper.normalizeTaskTag('   ')).assertEqual('');
      expect(FormTaskHelper.appendTaskToDailyNote('', '买牛奶', '2026-12-25', '#task'))
        .assertEqual('# 2026-12-25\n\n## 待办事项\n\n- [ ] #task 买牛奶\n');
      expect(FormTaskHelper.appendTaskToDailyNote('# 2026-12-25\n\n正文', '写周报', '2026-12-25', 'task'))
        .assertEqual('# 2026-12-25\n\n正文\n\n## 待办事项\n\n- [ ] #task 写周报\n');
      expect(FormTaskHelper.appendTaskToDailyNote(
        '# 2026-12-25\n\n## 待办事项\n- [ ] #task 旧任务\n\n## 随笔\n今天不错\n',
        '开会\n评审',
        '2026-12-25',
        '#task'
      )).assertEqual('# 2026-12-25\n\n## 待办事项\n- [ ] #task 旧任务\n- [ ] #task 开会 评审\n\n## 随笔\n今天不错\n');
      // 兼容前导 emoji / 后缀冒号括号 / 缺空格的「待办事项」标题，并跳过代码块中的伪标题
      expect(FormTaskHelper.appendTaskToDailyNote(
        '# 2026-12-25\n\n## 📝 待办事项：\n- [ ] #task 旧任务\n\n## 随笔\n今天不错\n',
        '新任务',
        '2026-12-25',
        '#task'
      )).assertEqual('# 2026-12-25\n\n## 📝 待办事项：\n- [ ] #task 旧任务\n- [ ] #task 新任务\n\n## 随笔\n今天不错\n');
      expect(FormTaskHelper.appendTaskToDailyNote(
        '# 2026-12-25\n\n##待办事项\n- [ ] #task A\n',
        'B',
        '2026-12-25',
        '#task'
      )).assertEqual('# 2026-12-25\n\n##待办事项\n- [ ] #task A\n- [ ] #task B\n');
      // 多级标题路径（待办事项/今日新增）与插入顺序（顶部 vs 末尾）
      expect(FormTaskHelper.appendTaskToDailyNote(
        '# 2026-12-25\n\n## 待办事项\n\n### 今日新增\n- [ ] #task 旧任务\n\n### 延期\n- [ ] #task 延期任务\n',
        '新任务',
        '2026-12-25',
        '#task',
        '待办事项/今日新增',
        false
      )).assertEqual('# 2026-12-25\n\n## 待办事项\n\n### 今日新增\n- [ ] #task 旧任务\n- [ ] #task 新任务\n\n### 延期\n- [ ] #task 延期任务\n');
      expect(FormTaskHelper.appendTaskToDailyNote(
        '# 2026-12-25\n\n## 待办事项\n\n### 今日新增\n- [ ] #task 旧任务\n',
        '顶置任务',
        '2026-12-25',
        '#task',
        '待办事项/今日新增',
        true
      )).assertEqual('# 2026-12-25\n\n## 待办事项\n\n### 今日新增\n- [ ] #task 顶置任务\n- [ ] #task 旧任务\n');
      // 父标题存在但子标题缺失时，自动在父标题段内新建 ### 今日新增
      expect(FormTaskHelper.appendTaskToDailyNote(
        '# 2026-12-25\n\n## 待办事项\n- [ ] #task 旧任务\n\n## 随笔\n正文\n',
        '首条新增',
        '2026-12-25',
        '#task',
        '待办事项/今日新增',
        false
      )).assertEqual('# 2026-12-25\n\n## 待办事项\n- [ ] #task 旧任务\n\n### 今日新增\n- [ ] #task 首条新增\n\n## 随笔\n正文\n');
      // 完整缺失时文末补建 ## 待办事项 + ### 今日新增
      expect(FormTaskHelper.appendTaskToDailyNote(
        '# 2026-12-25\n\n正文',
        '首条',
        '2026-12-25',
        '#task',
        '待办事项/今日新增',
        false
      )).assertEqual('# 2026-12-25\n\n正文\n\n## 待办事项\n\n### 今日新增\n\n- [ ] #task 首条\n');
      // 文本已含 #task 时不重复追加
      expect(FormTaskHelper.appendTaskToDailyNote(
        '# 2026-12-25\n\n## 待办事项\n',
        '已带标签 #task',
        '2026-12-25',
        '#task'
      )).assertEqual('# 2026-12-25\n\n## 待办事项\n- [ ] 已带标签 #task\n');
      expect(FormTaskHelper.appendTaskToDailyNote('x', '   ', '2026-12-25')).assertNull();

      // 双向勾选切换（供开启「显示已完成」的卡片直接取消勾选）
      const checkedOut: string | null = FormTaskHelper.applyFormTaskToggleAny('- [ ] 喝水\n', '- [ ] 喝水');
      expect(checkedOut !== null && checkedOut.startsWith('- [x] 喝水')).assertTrue();
      expect(FormTaskHelper.applyFormTaskToggleAny('- [x] 喝水\n', '- [x] 喝水')).assertEqual('- [ ] 喝水\n');

      // 待办定位编码与块查找
      expect(FormTaskLocator.encode('买牛奶')).assertEqual(`${FormTaskLocator.PREFIX}买牛奶`);
      expect(FormTaskLocator.encode('   ')).assertEqual('');

      // 尺寸规范化
      expect(FormTaskHelper.normalizeDimension(1)).assertEqual(FormTaskHelper.DIM_1X2);
      expect(FormTaskHelper.normalizeDimension('2*4')).assertEqual(FormTaskHelper.DIM_2X4);
      expect(FormTaskHelper.normalizeDimension(4)).assertEqual(FormTaskHelper.DIM_4X4);
      expect(FormTaskHelper.normalizeDimension(99)).assertEqual(FormTaskHelper.DIM_2X2);

      // 星期标签（桌面卡片右侧日期时间标签统一复用 NoteTimeFormatter，见下方用例）
      expect(FormTaskHelper.weekdayLabel(0)).assertEqual('周日');
      expect(FormTaskHelper.weekdayLabel(5)).assertEqual('周五');

      // 范围切换（今日待办 ↔ 全库待办）与事件识别
      expect(FormTaskHelper.normalizeScope('all')).assertEqual(FormTaskHelper.SCOPE_ALL);
      expect(FormTaskHelper.normalizeScope('today')).assertEqual(FormTaskHelper.SCOPE_TODAY);
      expect(FormTaskHelper.normalizeScope('invalid')).assertEqual(FormTaskHelper.SCOPE_TODAY);
      expect(FormTaskHelper.toggleScope(FormTaskHelper.SCOPE_TODAY)).assertEqual(FormTaskHelper.SCOPE_ALL);
      expect(FormTaskHelper.toggleScope(FormTaskHelper.SCOPE_ALL)).assertEqual(FormTaskHelper.SCOPE_TODAY);
      expect(FormTaskHelper.isToggleScopeEvent('{"action":"toggle_scope"}')).assertTrue();
      // 真实 HarmonyOS FormKit 回调会在顶层追加重复键 "action":"message"，必须优先读取 params
      expect(FormTaskHelper.isToggleScopeEvent(
        '{"action":"toggle_scope","path":"","rawLine":"","params":{"action":"toggle_scope","path":"","rawLine":""},"action":"message"}'
      )).assertTrue();
      const wrappedToggle = FormTaskHelper.parseFormEvent(
        '{"action":"toggle_task","path":"a.md","rawLine":"- [ ] x","params":{"action":"toggle_task","path":"a.md","rawLine":"- [ ] x"},"action":"message"}'
      );
      expect(wrappedToggle !== null).assertTrue();
      expect(wrappedToggle?.path).assertEqual('a.md');
      expect(FormTaskHelper.isToggleScopeEvent('{"action":"toggle_task"}')).assertFalse();
      expect(FormTaskHelper.isTodayDailyPath('日记/2026-12/2026-12-25.md', '2026-12-25')).assertTrue();
      expect(FormTaskHelper.isTodayDailyPath('工作/任务清单.md', '2026-12-25')).assertFalse();

      // 模板目录与隐藏目录过滤
      expect(FormTaskHelper.isTemplatePath('Templates/日记.md')).assertTrue();
      expect(FormTaskHelper.isTemplatePath('notes/templates/todo.md')).assertTrue();
      expect(FormTaskHelper.isTemplatePath('template/daily.md')).assertTrue();
      expect(FormTaskHelper.isTemplatePath('.history/日记__2026-12__2026-12-25.md')).assertTrue();
      expect(FormTaskHelper.isTemplatePath('.trash/old.md')).assertTrue();
      expect(FormTaskHelper.isTemplatePath('日记/2026-12/2026-12-25.md')).assertFalse();

      // 摘要剥离 frontmatter、标题与任务行
      const raw: string = '---\ntitle: 测试\n---\n# 标题\n- [ ] 未完成任务\n> 今天状态不错\n继续推进。';
      expect(FormTaskHelper.formatDailySummary(raw, 40)).assertEqual('今天状态不错 继续推进。');
    });

    it('cleans #task tags and extreme markdown syntax for form card display', 0, () => {
      // 前缀/大小写/全角空格/重复/冒号分隔/行尾独立 #task
      expect(FormTaskHelper.formatDisplayText('#task 买牛奶', '#task', 2026)).assertEqual('买牛奶');
      expect(FormTaskHelper.formatDisplayText('#TASK\u3000买牛奶', '#task', 2026)).assertEqual('买牛奶');
      expect(FormTaskHelper.formatDisplayText('#task #task 买牛奶', '#task', 2026)).assertEqual('买牛奶');
      expect(FormTaskHelper.formatDisplayText('#task：准备周会材料', '#task', 2026)).assertEqual('准备周会材料');
      expect(FormTaskHelper.formatDisplayText('#task - 核对账单', '#task', 2026)).assertEqual('核对账单');
      expect(FormTaskHelper.formatDisplayText('买牛奶 #task', '#task', 2026)).assertEqual('买牛奶');
      expect(FormTaskHelper.formatDisplayText('**#task** 紧急处理', '#task', 2026)).assertEqual('紧急处理');
      // 自定义配置标签同样隐藏（同时仍隐藏 #task）
      expect(FormTaskHelper.formatDisplayText('#todo 整理报销单', '#todo', 2026)).assertEqual('整理报销单');
      expect(FormTaskHelper.formatDisplayText('#task #todo 双标签', '#todo', 2026)).assertEqual('双标签');
      // 严守 TagRules 边界：不得误伤复合标签、子标签、普通句中提及、无空白粘连
      expect(FormTaskHelper.formatDisplayText('#task/work 写季度总结', '#task', 2026)).assertEqual('#task/work 写季度总结');
      expect(FormTaskHelper.formatDisplayText('#tasks 批量处理', '#task', 2026)).assertEqual('#tasks 批量处理');
      expect(FormTaskHelper.formatDisplayText('#task_v2 升级脚本', '#task', 2026)).assertEqual('#task_v2 升级脚本');
      expect(FormTaskHelper.formatDisplayText('修复 #task 解析边界', '#task', 2026)).assertEqual('修复 #task 解析边界');
      expect(FormTaskHelper.formatDisplayText('#task #work 保留业务标签', '#task', 2026)).assertEqual('#work 保留业务标签');
      // 复杂 Markdown 语法与奇葩嵌套（链接/含括号URL/Wiki链接/图片/加粗/代码/HTML/实体）
      expect(FormTaskHelper.formatDisplayText(
        '#task **准备** [需求评审](https://en.wikipedia.org/wiki/Foo_(bar)) &amp; `TagRules.isTagChar` <!-- 注释 -->',
        '#task', 2026
      )).assertEqual('准备 需求评审 & TagRules.isTagChar');
      expect(FormTaskHelper.formatDisplayText(
        '#task 查看 [[项目计划/Q4#里程碑一|里程碑一]] 与 [[技术方案#并发锁]]',
        '#task', 2026
      )).assertEqual('查看 里程碑一 与 技术方案 · 并发锁');
      expect(FormTaskHelper.formatDisplayText(
        '#task foo_bar_baz 与 2*3*4 还有 <u>重点</u><br/>第二行 ![截图](a.png)',
        '#task', 2026
      )).assertEqual('foo_bar_baz 与 2*3*4 还有 重点 第二行 截图');
      expect(FormTaskHelper.formatDisplayText('#task ~~旧~~ ==新== ***极重要***', '#task', 2026))
        .assertEqual('旧 新 极重要');
      // Obsidian-Tasks 元数据：剥离冗余字段，仅保留高信号优先级与紧凑截止日期
      expect(FormTaskHelper.formatDisplayText(
        '#task 提交季度报销单 📅 2026-12-30 ➕ 2026-12-20 🛫 2026-12-21 ⏫ #task',
        '#task', 2026
      )).assertEqual('⏫ 提交季度报销单 ·\u00A012-30');
      expect(FormTaskHelper.formatDisplayText('#task 跨年截止 📅 2027-01-05', '#task', 2026))
        .assertEqual('跨年截止 ·\u00A02027-01-05');
      // 极端空壳兜底：仅含 #task 或仅含元数据，不得变成空白行
      expect(FormTaskHelper.formatDisplayText('#task', '#task', 2026)).assertEqual('#task');
      expect(FormTaskHelper.formatDisplayText('#task ➕ 2026-12-26', '#task', 2026)).assertEqual('#task ➕ 2026-12-26');
      expect(FormTaskHelper.formatDisplayText('\u00A0\u200B\uFEFF  \t ', '#task', 2026)).assertEqual('');
      // 有序任务列表勾选与取消勾选
      const orderedDone: string | null = FormTaskHelper.applyFormTaskToggleAny('1. [ ] 买苹果\n', '1. [ ] 买苹果');
      expect(orderedDone !== null && orderedDone.startsWith('1. [x] 买苹果')).assertTrue();
      expect(FormTaskHelper.applyFormTaskToggleAny('1. [x] 买苹果\n', '1. [x] 买苹果')).assertEqual('1. [ ] 买苹果\n');
    });

    it('formats note times by local calendar day without relative timers', 0, () => {
      const now: number = new Date(2026, 11, 25, 0, 5, 0).getTime();
      expect(NoteTimeFormatter.dayKeyOf(now)).assertEqual('2026-12-25');

      // 无效时间
      const emptyZero: NoteTimeLabel = NoteTimeFormatter.format(0, now);
      expect(emptyZero.isYesterday).assertFalse();
      expect(emptyZero.text).assertEqual('');

      // 今天：HH:mm 补零
      const today: NoteTimeLabel = NoteTimeFormatter.format(new Date(2026, 11, 25, 0, 3, 0).getTime(), now);
      expect(today.isYesterday).assertFalse();
      expect(today.text).assertEqual('00:03');

      // 严格自然日昨天：即使仅相隔 10 分钟（00:05 vs 23:55）也显示昨天
      const yestCrossMidnight: NoteTimeLabel =
        NoteTimeFormatter.format(new Date(2026, 11, 24, 23, 55, 0).getTime(), now);
      expect(yestCrossMidnight.isYesterday).assertTrue();

      // 前天但在 48 小时滑动窗口内：应显示 12-23，而不是昨天
      const noonNow: number = new Date(2026, 11, 25, 10, 0, 0).getTime();
      const twoDaysAgo: NoteTimeLabel =
        NoteTimeFormatter.format(new Date(2026, 11, 23, 23, 55, 0).getTime(), noonNow);
      expect(twoDaysAgo.isYesterday).assertFalse();
      expect(twoDaysAgo.text).assertEqual('12-23');

      // 跨年昨天：2026-01-01 看 2025-12-31
      const newYear: number = new Date(2026, 0, 1, 9, 0, 0).getTime();
      const lastYearEve: NoteTimeLabel =
        NoteTimeFormatter.format(new Date(2025, 11, 31, 22, 0, 0).getTime(), newYear);
      expect(lastYearEve.isYesterday).assertTrue();

      // 跨年更早：YYYY-MM-DD
      const prevYear: NoteTimeLabel =
        NoteTimeFormatter.format(new Date(2025, 4, 9, 12, 0, 0).getTime(), now);
      expect(prevYear.isYesterday).assertFalse();
      expect(prevYear.text).assertEqual('2025-05-09');

      // 未来时钟轻微超前：不误判昨天或负值
      const future: NoteTimeLabel =
        NoteTimeFormatter.format(new Date(2026, 11, 26, 8, 0, 0).getTime(), now);
      expect(future.isYesterday).assertFalse();
      expect(future.text).assertEqual('12-26');

      // 有效时间戳选择：秒 / 毫秒 / 回退 openedAt
      expect(NoteTimeFormatter.effectiveNoteTimeMs(1766650000, 123)).assertEqual(1766650000000);
      expect(NoteTimeFormatter.effectiveNoteTimeMs(1766650000123, 123)).assertEqual(1766650000123);
      expect(NoteTimeFormatter.effectiveNoteTimeMs(0, 1766650000500)).assertEqual(1766650000500);
      // 极端值：非有限数/负数回退 openedAt；均非法归 0；精确 1e11 边界
      expect(NoteTimeFormatter.effectiveNoteTimeMs(Number.NaN, 1766650000500)).assertEqual(1766650000500);
      expect(NoteTimeFormatter.effectiveNoteTimeMs(Number.POSITIVE_INFINITY, 1766650000500)).assertEqual(1766650000500);
      expect(NoteTimeFormatter.effectiveNoteTimeMs(-1, -5)).assertEqual(0);
      expect(NoteTimeFormatter.effectiveNoteTimeMs(100000000000, 0)).assertEqual(100000000000000);
      expect(NoteTimeFormatter.effectiveNoteTimeMs(100000000001, 0)).assertEqual(100000000001);

      // 极端日历边界：午夜临界、闰年 2/29、平年 2/28、月末、跨年、未来与极值时间戳
      expect(NoteTimeFormatter.format(Number.NaN, now).text).assertEqual('');
      expect(NoteTimeFormatter.format(Number.POSITIVE_INFINITY, now).text).assertEqual('');
      expect(NoteTimeFormatter.format(-1000, now).text).assertEqual('');
      expect(NoteTimeFormatter.format(now, Number.NaN).text).assertEqual('');
      expect(NoteTimeFormatter.dayKeyOf(new Date(2026, 0, 5, 9, 0, 0).getTime())).assertEqual('2026-01-05');

      const midnightToday: number = new Date(2026, 11, 25, 0, 0, 0, 0).getTime();
      expect(NoteTimeFormatter.format(new Date(2026, 11, 24, 23, 59, 59, 999).getTime(), midnightToday).isYesterday).assertTrue();
      expect(NoteTimeFormatter.format(midnightToday, midnightToday).text).assertEqual('00:00');
      expect(NoteTimeFormatter.format(new Date(2026, 11, 25, 23, 59, 59, 999).getTime(), midnightToday).text).assertEqual('23:59');

      // 闰年 2024-02-29 与平年 2026-02-28
      const leapMar1: number = new Date(2024, 2, 1, 8, 0, 0).getTime();
      expect(NoteTimeFormatter.format(new Date(2024, 1, 29, 23, 0, 0).getTime(), leapMar1).isYesterday).assertTrue();
      const leapFeb29: number = new Date(2024, 1, 29, 8, 0, 0).getTime();
      expect(NoteTimeFormatter.format(new Date(2024, 1, 28, 23, 0, 0).getTime(), leapFeb29).isYesterday).assertTrue();
      expect(NoteTimeFormatter.format(new Date(2024, 1, 28, 23, 0, 0).getTime(), leapMar1).text).assertEqual('02-28');
      const nonLeapMar1: number = new Date(2026, 2, 1, 8, 0, 0).getTime();
      expect(NoteTimeFormatter.format(new Date(2026, 1, 28, 12, 0, 0).getTime(), nonLeapMar1).isYesterday).assertTrue();

      // 大小月末翻页与跨年更早
      expect(NoteTimeFormatter.format(new Date(2026, 3, 30, 18, 0, 0).getTime(), new Date(2026, 4, 1, 6, 0, 0).getTime()).isYesterday).assertTrue();
      expect(NoteTimeFormatter.format(new Date(2026, 6, 31, 18, 0, 0).getTime(), new Date(2026, 7, 1, 6, 0, 0).getTime()).isYesterday).assertTrue();
      const dec30PrevYear: NoteTimeLabel = NoteTimeFormatter.format(new Date(2025, 11, 30, 23, 59, 0).getTime(), newYear);
      expect(dec30PrevYear.isYesterday).assertFalse();
      expect(dec30PrevYear.text).assertEqual('2025-12-30');

      // 未来时间：同日未来 HH:mm、次年 YYYY-MM-DD、远古 1970、远未来 2999 与超范围 Date 安全降级
      expect(NoteTimeFormatter.format(new Date(2026, 11, 25, 2, 30, 0).getTime(), now).text).assertEqual('02:30');
      expect(NoteTimeFormatter.format(new Date(2027, 0, 1, 0, 0, 0).getTime(), now).text).assertEqual('2027-01-01');
      expect(NoteTimeFormatter.format(new Date(1970, 0, 1, 12, 0, 0).getTime(), now).text).assertEqual('1970-01-01');
      expect(NoteTimeFormatter.format(new Date(2999, 11, 31, 23, 59, 0).getTime(), now).text).assertEqual('2999-12-31');
      // 1e20 是有限数但超出 JS Date 上界（8.64e15）：须安全返回空串而非 NaN-NaN-NaN
      expect(NoteTimeFormatter.format(1e20, now).text).assertEqual('');
      // 9999-12-31 在 Windows MSVC 本地测试 CRT 下可能为 Invalid Date，但在任意平台均不得抛异常或输出 NaN
      const farLabel: NoteTimeLabel = NoteTimeFormatter.format(new Date(9999, 11, 31, 23, 59, 0).getTime(), now);
      expect(farLabel.text.includes('NaN')).assertFalse();
    });

    it('handles extreme desktop service card task parsing, toggling, and appending', 0, () => {
      // 1) 事件解析极端输入与越界拦截
      expect(FormTaskHelper.parseFormEvent('')).assertNull();
      expect(FormTaskHelper.parseFormEvent('null')).assertNull();
      expect(FormTaskHelper.parseFormEvent('123')).assertNull();
      expect(FormTaskHelper.parseFormEvent('"hello"')).assertNull();
      expect(FormTaskHelper.parseFormEvent(JSON.stringify({ action: 'toggle_task', path: 'a\\..\\b.md', rawLine: '- [ ] x' }))).assertNull();
      expect(FormTaskHelper.parseFormEvent(JSON.stringify({ action: 'toggle_task', path: '/etc/passwd', rawLine: '- [ ] x' }))).assertNull();
      expect(FormTaskHelper.parseFormEvent(JSON.stringify({ action: 'toggle_task', path: '.history/a.md', rawLine: '- [ ] x' }))).assertNull();
      expect(FormTaskHelper.parseFormEvent(JSON.stringify({ action: 'toggle_task', path: 'ok.md', rawLine: '' }))).assertNull();
      expect(FormTaskHelper.isToggleScopeEvent('')).assertFalse();
      expect(FormTaskHelper.isToggleScopeEvent('null')).assertFalse();

      // 2) 双向勾选：缩进子任务、CRLF、大写 [X]、正则特殊字符与空行拦截（TaskMetadata.toggle 勾选时追加 ✅ YYYY-MM-DD）
      const crlfDoc: string = '# 日记\r\n  - [ ] 检查 $1 $$ (a+b)\r\n- [X] 已完成项\r\n';
      const checked: string | null = FormTaskHelper.applyFormTaskToggleAny(crlfDoc, '  - [ ] 检查 $1 $$ (a+b)\r');
      expect(checked !== null).assertTrue();
      expect(checked!.includes('  - [x] 检查 $1 $$ (a+b) ✅ ')).assertTrue();
      expect(checked!.indexOf('\r\n') > 0 && checked!.indexOf('\n') === checked!.indexOf('\r\n') + 1).assertTrue();
      const unchecked: string | null = FormTaskHelper.applyFormTaskToggleAny(checked!, '- [X] 已完成项');
      expect(unchecked !== null).assertTrue();
      expect(unchecked!.includes('- [ ] 已完成项\r\n')).assertTrue();
      expect(FormTaskHelper.applyFormTaskToggleAny(crlfDoc, '- [ ]')).assertNull();
      expect(FormTaskHelper.applyFormTaskToggleAny(crlfDoc, '- [ ] 不存在')).assertNull();
      expect(FormTaskHelper.applyFormTaskToggle('', '- [ ] x')).assertNull();

      // 3) appendTaskToDailyNote：忽略 ~~~ / ``` 代码块伪标题、多级补建、insertTop、$ 字符与标签去重
      expect(FormTaskHelper.appendTaskToDailyNote('', '   \n\t  ', '2026-12-26')).assertNull();
      const withFences: string =
        '# 2026-12-26\n\n~~~\n## 待办事项\n伪标题\n~~~\n\n```\n## 待办事项\n代码块伪标题\n```\n\n## 待办事项\n- [ ] 旧任务\n';
      const appendedBottom: string | null = FormTaskHelper.appendTaskToDailyNote(
        withFences, '价格 $1 $$ $&\n换行', '2026-12-26', '#c++', '待办事项', false
      );
      expect(appendedBottom !== null).assertTrue();
      expect(appendedBottom!.includes('伪标题\n~~~\n')).assertTrue();
      expect(appendedBottom!.endsWith('- [ ] 旧任务\n- [ ] #c++ 价格 $1 $$ $& 换行\n')).assertTrue();

      const appendedTop: string | null = FormTaskHelper.appendTaskToDailyNote(
        withFences, '#task 置顶任务', '2026-12-26', 'task', '待办事项', true
      );
      expect(appendedTop !== null).assertTrue();
      expect(appendedTop!.includes('## 待办事项\n- [ ] #task 置顶任务\n- [ ] 旧任务\n')).assertTrue();

      // 部分命中多级路径：在已有父标题下补建子标题
      const partialDoc: string = '# 2026-12-26\r\n\r\n## 工作\r\n- 普通项\r\n';
      const partialOut: string | null = FormTaskHelper.appendTaskToDailyNote(
        partialDoc, '写周报', '2026-12-26', '', '工作/今日新增', false
      );
      expect(partialOut !== null).assertTrue();
      expect(partialOut!.includes('### 今日新增\r\n- [ ] 写周报\r\n')).assertTrue();

      // 4) 标签/标题规范化与模板/摘要极端输入
      expect(FormTaskHelper.normalizeTaskTag('')).assertEqual('');
      expect(FormTaskHelper.normalizeTaskTag('   #   ')).assertEqual('');
      expect(FormTaskHelper.normalizeTaskTag('todo extra')).assertEqual('#todo');
      expect(FormTaskHelper.parseHeadingPath('///待办//子项///').join('/')).assertEqual('待办/子项');
      expect(FormTaskHelper.parseHeadingPath('   ').join('/')).assertEqual('待办事项');
      expect(FormTaskHelper.isTemplatePath('TEMPLATES/a.md')).assertTrue();
      expect(FormTaskHelper.isTemplatePath('a/template/b.md')).assertTrue();
      expect(FormTaskHelper.formatDailySummary('---\n未闭合\n# 标题\n- [ ] 任务', 20)).assertEqual('--- 未闭合');
      expect(FormTaskHelper.formatDailySummary('一二三四五六七八九十', 5)).assertEqual('一二三四五…');
    });

    it('manages note visit history stack back/forward, rename, delete, and cap', 0, () => {
      const h: NoteHistoryStack = new NoteHistoryStack();
      expect(h.canGoBack()).assertFalse();
      expect(h.canGoForward()).assertFalse();
      expect(h.goBack()).assertEqual('');

      // 忽略空路径与连续重复
      h.push('');
      h.push('a.md');
      h.push('a.md');
      expect(h.size()).assertEqual(1);
      expect(h.canGoBack()).assertFalse();

      // 后退与前进
      h.push('b.md');
      h.push('c.md');
      expect(h.canGoBack()).assertTrue();
      expect(h.goBack()).assertEqual('b.md');
      expect(h.canGoForward()).assertTrue();
      expect(h.goBack()).assertEqual('a.md');
      expect(h.canGoBack()).assertFalse();
      expect(h.goForward()).assertEqual('b.md');

      // 后退后打开新笔记会截断前进分支
      h.push('d.md');
      expect(h.canGoForward()).assertFalse();
      expect(h.current()).assertEqual('d.md');
      expect(h.goBack()).assertEqual('b.md');
      expect(h.goBack()).assertEqual('a.md');

      // 重命名/移动同步路径并合并相邻重复
      h.push('x.md');
      h.push('y.md');
      h.renamePath('y.md', 'x.md');
      expect(h.current()).assertEqual('x.md');
      expect(h.goBack()).assertEqual('a.md');

      // 删除当前/目录前缀与相邻去重
      h.push('dir/1.md');
      h.push('dir/2.md');
      h.push('keep.md');
      h.removeMatching((p: string): boolean => p.startsWith('dir/'));
      expect(h.current()).assertEqual('keep.md');
      expect(h.goBack()).assertEqual('a.md');

      // 上限截断 50
      h.clear();
      for (let i: number = 0; i < 65; i++) {
        h.push(`n_${i}.md`);
      }
      expect(h.size()).assertEqual(NoteHistoryStack.MAX_SIZE);
      expect(h.current()).assertEqual('n_64.md');
    });

    it('normalizes fresh empty-line IME input without overriding headings, user bold, triggers, or paste', 0, () => {
      const makePara = (kind: WysiwygBlockKind, level: number = 0): WysiwygParagraph => {
        const p: WysiwygParagraph = new WysiwygParagraph();
        p.kind = kind;
        p.level = level;
        return p;
      };
      // 空正文/无序/有序/待办/引用在真实 IME 首次上屏且无主动覆盖与触发时必须归一化
      expect(WysiwygStyleHelper.shouldNormalizeFreshEmptyLineInput(
        makePara(WysiwygBlockKind.PARAGRAPH), true, true, false, false)).assertTrue();
      expect(WysiwygStyleHelper.shouldNormalizeFreshEmptyLineInput(
        makePara(WysiwygBlockKind.BULLET), true, true, false, false)).assertTrue();
      expect(WysiwygStyleHelper.shouldNormalizeFreshEmptyLineInput(
        makePara(WysiwygBlockKind.ORDERED), true, true, false, false)).assertTrue();
      expect(WysiwygStyleHelper.shouldNormalizeFreshEmptyLineInput(
        makePara(WysiwygBlockKind.TASK), true, true, false, false)).assertTrue();
      expect(WysiwygStyleHelper.shouldNormalizeFreshEmptyLineInput(
        makePara(WysiwygBlockKind.QUOTE), true, true, false, false)).assertTrue();

      // 保护边界：非空行 / 粘贴富文本 / 主动 B/I 覆盖 / 已触发 Markdown 语法
      expect(WysiwygStyleHelper.shouldNormalizeFreshEmptyLineInput(
        makePara(WysiwygBlockKind.BULLET), false, true, false, false)).assertFalse();
      expect(WysiwygStyleHelper.shouldNormalizeFreshEmptyLineInput(
        makePara(WysiwygBlockKind.BULLET), true, false, false, false)).assertFalse();
      expect(WysiwygStyleHelper.shouldNormalizeFreshEmptyLineInput(
        makePara(WysiwygBlockKind.BULLET), true, true, true, false)).assertFalse();
      expect(WysiwygStyleHelper.shouldNormalizeFreshEmptyLineInput(
        makePara(WysiwygBlockKind.BULLET), true, true, false, true)).assertFalse();

      // 保护边界：标题、列表内嵌标题（Issue #10）、代码块、Callout 标题与原子块
      expect(WysiwygStyleHelper.shouldNormalizeFreshEmptyLineInput(
        makePara(WysiwygBlockKind.HEADING, 1), true, true, false, false)).assertFalse();
      expect(WysiwygStyleHelper.shouldNormalizeFreshEmptyLineInput(
        makePara(WysiwygBlockKind.BULLET, 2), true, true, false, false)).assertFalse();
      expect(WysiwygStyleHelper.shouldNormalizeFreshEmptyLineInput(
        makePara(WysiwygBlockKind.CODE), true, true, false, false)).assertFalse();
      expect(WysiwygStyleHelper.shouldNormalizeFreshEmptyLineInput(
        makePara(WysiwygBlockKind.CALLOUT), true, true, false, false)).assertFalse();
      expect(WysiwygStyleHelper.shouldNormalizeFreshEmptyLineInput(
        makePara(WysiwygBlockKind.TABLE), true, true, false, false)).assertFalse();
      expect(WysiwygStyleHelper.shouldNormalizeFreshEmptyLineInput(
        makePara(WysiwygBlockKind.IMAGE), true, true, false, false)).assertFalse();
      expect(WysiwygStyleHelper.shouldNormalizeFreshEmptyLineInput(
        makePara(WysiwygBlockKind.HR), true, true, false, false)).assertFalse();
      expect(WysiwygStyleHelper.shouldNormalizeFreshEmptyLineInput(
        makePara(WysiwygBlockKind.EMBED), true, true, false, false)).assertFalse();

      // RC1：仅当非加载、非编程变更、非按键中间态且 expected 与当前文本一致时允许选区即时同步
      expect(WysiwygStyleHelper.shouldSyncSelectionDespitePendingExpected(
        false, 0, false, 'abc', 'abc')).assertTrue();
      expect(WysiwygStyleHelper.shouldSyncSelectionDespitePendingExpected(
        true, 0, false, 'abc', 'abc')).assertFalse();
      expect(WysiwygStyleHelper.shouldSyncSelectionDespitePendingExpected(
        false, 1, false, 'abc', 'abc')).assertFalse();
      expect(WysiwygStyleHelper.shouldSyncSelectionDespitePendingExpected(
        false, 0, true, 'abc', 'abc')).assertFalse();
      expect(WysiwygStyleHelper.shouldSyncSelectionDespitePendingExpected(
        false, 0, false, 'abc', 'ab')).assertFalse();
      expect(WysiwygStyleHelper.shouldSyncSelectionDespitePendingExpected(
        false, 0, false, null, 'abc')).assertFalse();

      // 单源 inlineFromSpanProps：等宽代码短路、标题/Callout 屏蔽粗体、已完成任务屏蔽划线
      const monoTs: RichEditorTextStyleResult = {
        fontColor: '#000000',
        fontSize: 15,
        fontStyle: FontStyle.Italic,
        fontWeight: FontWeight.Bold,
        fontFamily: 'monospace',
        decoration: { type: TextDecorationType.LineThrough, color: '#000000' },
        textBackgroundStyle: { color: '#FFFF00' }
      };
      const monoInl: WysiwygInline = WysiwygStyleHelper.inlineFromSpanProps(
        makePara(WysiwygBlockKind.PARAGRAPH), 'const x = 1', undefined, monoTs);
      expect(monoInl.code).assertTrue();
      expect(monoInl.bold).assertFalse();
      expect(monoInl.italic).assertFalse();
      expect(monoInl.strike).assertFalse();
      expect(monoInl.highlight).assertFalse();

      const boldTs: RichEditorTextStyleResult = {
        fontColor: '#000000',
        fontSize: 15,
        fontStyle: FontStyle.Normal,
        fontWeight: FontWeight.Bold,
        fontFamily: 'HarmonyOS Sans',
        decoration: { type: TextDecorationType.LineThrough, color: '#000000' }
      };
      const calloutInl: WysiwygInline = WysiwygStyleHelper.inlineFromSpanProps(
        makePara(WysiwygBlockKind.CALLOUT), 'Note title', undefined, boldTs);
      expect(calloutInl.bold).assertFalse();
      expect(calloutInl.strike).assertTrue();

      const checkedTask: WysiwygParagraph = makePara(WysiwygBlockKind.TASK);
      checkedTask.checked = true;
      const checkedInl: WysiwygInline = WysiwygStyleHelper.inlineFromSpanProps(
        checkedTask, 'done', undefined, boldTs);
      expect(checkedInl.bold).assertTrue();
      expect(checkedInl.strike).assertFalse();

      const openTask: WysiwygParagraph = makePara(WysiwygBlockKind.TASK);
      const openInl: WysiwygInline = WysiwygStyleHelper.inlineFromSpanProps(
        openTask, 'cancelled', undefined, boldTs);
      expect(openInl.strike).assertTrue();
    });

    it('validates custom font extension, magic header, size, and safe sandbox name', 0, () => {
      // 扩展名（大小写不敏感 + 多点号）
      expect(TypographyFontHelper.isSupportedFontExtension('NotoSansSC-Regular.ttf')).assertTrue();
      expect(TypographyFontHelper.isSupportedFontExtension('LXGWWenKai.OTF')).assertTrue();
      expect(TypographyFontHelper.isSupportedFontExtension('Songti.v2.TtC')).assertTrue();
      expect(TypographyFontHelper.isSupportedFontExtension('fake.woff2')).assertFalse();
      expect(TypographyFontHelper.isSupportedFontExtension('readme.md')).assertFalse();
      expect(TypographyFontHelper.isSupportedFontExtension('noext')).assertFalse();
      expect(TypographyFontHelper.isSupportedFontExtension('')).assertFalse();

      // 魔数：全部 5 种合法 sfnt / TTC 签名 + 截断/伪装/空数组拒绝
      expect(TypographyFontHelper.isValidFontHeader(new Uint8Array([0x00, 0x01, 0x00, 0x00, 0, 1]))).assertTrue();
      expect(TypographyFontHelper.isValidFontHeader(new Uint8Array([0x4F, 0x54, 0x54, 0x4F]))).assertTrue(); // OTTO
      expect(TypographyFontHelper.isValidFontHeader(new Uint8Array([0x74, 0x72, 0x75, 0x65]))).assertTrue(); // true
      expect(TypographyFontHelper.isValidFontHeader(new Uint8Array([0x74, 0x79, 0x70, 0x31]))).assertTrue(); // typ1
      expect(TypographyFontHelper.isValidFontHeader(new Uint8Array([0x74, 0x74, 0x63, 0x66]))).assertTrue(); // ttcf
      expect(TypographyFontHelper.isValidFontHeader(new Uint8Array([0x00, 0x01, 0x00]))).assertFalse();
      expect(TypographyFontHelper.isValidFontHeader(new Uint8Array([]))).assertFalse();
      expect(TypographyFontHelper.isValidFontHeader(new Uint8Array([0x48, 0x65, 0x6C, 0x6C]))).assertFalse(); // Hell
      expect(TypographyFontHelper.isValidFontHeader(new Uint8Array([0x50, 0x4B, 0x03, 0x04]))).assertFalse(); // ZIP

      // 体积边界：0 / 11 / 12 / 80MB / 80MB+1 / 非有限数
      expect(TypographyFontHelper.isValidFontSize(0)).assertFalse();
      expect(TypographyFontHelper.isValidFontSize(11)).assertFalse();
      expect(TypographyFontHelper.isValidFontSize(12)).assertTrue();
      expect(TypographyFontHelper.isValidFontSize(TypographyFontHelper.MAX_FONT_BYTES)).assertTrue();
      expect(TypographyFontHelper.isValidFontSize(TypographyFontHelper.MAX_FONT_BYTES + 1)).assertFalse();
      expect(TypographyFontHelper.isValidFontSize(-5)).assertFalse();
      expect(TypographyFontHelper.isValidFontSize(Number.NaN)).assertFalse();

      // 沙箱单段文件名安全校验
      expect(TypographyFontHelper.isSafeSandboxFileName('font_123456.ttf')).assertTrue();
      expect(TypographyFontHelper.isSafeSandboxFileName('font_123456.ttf.tmp')).assertTrue();
      expect(TypographyFontHelper.isSafeSandboxFileName('')).assertFalse();
      expect(TypographyFontHelper.isSafeSandboxFileName('../secret.ttf')).assertFalse();
      expect(TypographyFontHelper.isSafeSandboxFileName('sub/font.ttf')).assertFalse();
      expect(TypographyFontHelper.isSafeSandboxFileName('sub\\font.ttf')).assertFalse();
    });

    it('resolves effective dark mode and status bar content color without relying on mediaquery', 0, () => {
      const notSet: number = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
      const dark: number = ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
      const light: number = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;

      // 跟随系统：严格遵从运行期 config.colorMode
      expect(ImmersiveWindow.resolveEffectiveIsDark(notSet, dark)).assertTrue();
      expect(ImmersiveWindow.resolveEffectiveIsDark(notSet, light)).assertFalse();
      expect(ImmersiveWindow.resolveEffectiveIsDark(notSet, undefined)).assertFalse();
      expect(ImmersiveWindow.resolveEffectiveIsDark(notSet, notSet)).assertFalse();

      // 应用显式指定浅/深色：覆盖系统模式（避免系统深色+应用浅色时状态栏变白）
      expect(ImmersiveWindow.resolveEffectiveIsDark(light, dark)).assertFalse();
      expect(ImmersiveWindow.resolveEffectiveIsDark(light, light)).assertFalse();
      expect(ImmersiveWindow.resolveEffectiveIsDark(dark, light)).assertTrue();
      expect(ImmersiveWindow.resolveEffectiveIsDark(dark, dark)).assertTrue();

      // 前景色映射与 base/dark color.json design_text_primary 一致
      expect(ImmersiveWindow.resolveStatusBarContentColor(false)).assertEqual('#1D1B18');
      expect(ImmersiveWindow.resolveStatusBarContentColor(true)).assertEqual('#F5EFEA');
    });
  });
}
