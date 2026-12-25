import { describe, it, expect } from '@ohos/hypium';
import { SyncStatus, SyncFileFilter, SyncPathGuard, VaultInfo } from '@ohos/domain';
import { Breakpoints } from '@ohos/common';
import { ExtensionBridge, ShareNotifyPayload, VaultPath } from '@ohos/vault';
import { WysiwygTriggers } from '@ohos/markdown';
import { ExternalLinkGuard, ExternalLinkValidation } from '../main/ets/viewmodel/ExternalLinkGuard';
import { NoteSortPrefs } from '../main/ets/viewmodel/NoteSortPrefs';
import { DrawerGestureHelper } from '../main/ets/viewmodel/DrawerGestureHelper';
import { SyncHandoffHelper, SyncHandoffHint } from '../main/ets/viewmodel/SyncHandoffHelper';
import { SyncViewModel } from '../main/ets/viewmodel/SyncViewModel';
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

      // 来源标签与星期
      expect(FormTaskHelper.shortSourceLabel('日记/2026-12/2026-12-25.md', '2026-12-25')).assertEqual('今日日记');
      expect(FormTaskHelper.shortSourceLabel('工作/项目计划.md', '2026-12-25')).assertEqual('项目计划');
      expect(FormTaskHelper.shortSourceLabel('工作/非常长的笔记标题测试.md', '2026-12-25')).assertEqual('非常长的笔记…');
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
  });
}
