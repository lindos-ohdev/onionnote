import { hilog } from '@kit.PerformanceAnalysisKit';
import { BackupExtensionAbility, BundleVersion } from '@kit.CoreFileKit';
import { DbHelper, ExtensionBridge } from '@ohos/vault';

const DOMAIN = 0x0000;

export default class DefaultBackupAbility extends BackupExtensionAbility {
  async onBackup(): Promise<void> {
    try {
      await DbHelper.checkpoint(this.context);
      hilog.info(DOMAIN, 'OnionNoteBackup', 'onBackup checkpoint ok');
    } catch (error) {
      hilog.warn(DOMAIN, 'OnionNoteBackup', 'onBackup checkpoint failed');
    }
  }

  async onRestore(bundleVersion: BundleVersion): Promise<void> {
    try {
      await DbHelper.init(this.context);
      await ExtensionBridge.markBackupRestored(this.context);
      hilog.info(DOMAIN, 'OnionNoteBackup', 'onRestore ok %{public}s', JSON.stringify(bundleVersion));
    } catch (error) {
      hilog.warn(DOMAIN, 'OnionNoteBackup', 'onRestore post-hook failed');
    }
  }
}
