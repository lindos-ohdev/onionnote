import { describe, it, expect } from '@ohos/hypium';
import { SyncStatus, VaultInfo } from '@ohos/domain';
import { ExtensionBridge, ShareNotifyPayload } from '@ohos/vault';
import { ExternalLinkGuard, ExternalLinkValidation } from '../main/ets/viewmodel/ExternalLinkGuard';
import { SyncHandoffHelper, SyncHandoffHint } from '../main/ets/viewmodel/SyncHandoffHelper';
import { SyncViewModel } from '../main/ets/viewmodel/SyncViewModel';
import { FormTaskHelper, FormTaskToggleEvent } from '../main/ets/form/FormTaskHelper';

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
  });
}
