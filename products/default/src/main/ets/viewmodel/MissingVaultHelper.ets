import { common } from '@kit.AbilityKit';
import { VaultInfo } from '@ohos/domain';
import { VaultManager } from '@ohos/vault';

/**
 * 目录丢失仓库的记录维护：
 * 仓库目录被外部删除/移动后，listVaults 会把它过滤掉导致"静默消失"，
 * 这里单独取出这些记录供仓库管理面板提示与移除（仅删记录，不动磁盘文件）。
 */
export class MissingVaultHelper {
  /** 列出目录已不存在的仓库记录。 */
  public static async list(context: common.Context): Promise<VaultInfo[]> {
    const manager: VaultManager = await VaultManager.create(context);
    return manager.listMissingVaults();
  }

  /** 移除一条目录已丢失的仓库记录。 */
  public static async remove(context: common.Context, vault: VaultInfo): Promise<void> {
    const manager: VaultManager = await VaultManager.create(context);
    await manager.deleteVault(vault);
  }
}
