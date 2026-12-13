import { abilityAccessCtrl, common, Permissions, PermissionRequestResult } from '@kit.AbilityKit';
import { Environment } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '@ohos/common';
import { VaultInfo } from '@ohos/domain';
import { VaultManager } from '@ohos/vault';
import { VaultViewModel } from './VaultViewModel';

const LOG: Logger = new Logger('PublicVault');

/** 仓库存储位置：应用内（沙箱）/ 下载目录 / 文档目录。 */
export enum VaultLocationKind {
  SANDBOX = 0,
  DOWNLOAD = 1,
  DOCUMENTS = 2
}

/** 新建结果。 */
export class CreateVaultOutcome {
  public created: boolean = false;
  public permissionDenied: boolean = false;
  public folderMissing: boolean = false;
  public vault: VaultInfo | null = null;
}

/**
 * 公共目录仓库创建：在 Download / Documents 下建立用户可见的仓库文件夹，
 * 便于文件管理器、Git 与外部编辑器直接访问。
 *
 * 平台约束：目录环境能力 FolderObtain 仅 2in1 与平板（API 26+）支持，手机不可用，
 * 因此入口必须先用 isSupported() 门控；权限本身为 user_grant + normal，无需 ACL 申请。
 */
export class PublicVaultCreator {
  /** 当前设备是否支持公共目录访问能力。 */
  public static isSupported(): boolean {
    return canIUse('SystemCapability.FileManagement.File.Environment.FolderObtain');
  }

  /** 申请对应目录的读写权限；应用内位置直接放行。 */
  public static async ensurePermission(context: common.Context,
    kind: VaultLocationKind): Promise<boolean> {
    if (kind === VaultLocationKind.SANDBOX) {
      return true;
    }
    const perms: Permissions[] = kind === VaultLocationKind.DOWNLOAD
      ? ['ohos.permission.READ_WRITE_DOWNLOAD_DIRECTORY']
      : ['ohos.permission.READ_WRITE_DOCUMENTS_DIRECTORY'];
    try {
      const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      const result: PermissionRequestResult = await atManager.requestPermissionsFromUser(context, perms);
      const granted: boolean = result.authResults.length > 0 && result.authResults[0] === 0;
      LOG.info(`public dir permission granted=${granted} codes=${result.authResults.join(',')}`);
      return granted;
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      LOG.warn(`request public dir permission failed, code=${err.code}`);
      return false;
    }
  }

  /** 公共目录绝对路径；应用内、能力不支持或不可用时返回空串。 */
  public static baseDir(kind: VaultLocationKind): string {
    if (!PublicVaultCreator.isSupported()) {
      return '';
    }
    try {
      if (kind === VaultLocationKind.DOWNLOAD) {
        return Environment.getUserDownloadDir();
      }
      if (kind === VaultLocationKind.DOCUMENTS) {
        return Environment.getUserDocumentDir();
      }
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      LOG.warn(`resolve public dir failed, code=${err.code}`);
    }
    return '';
  }

  /**
   * 创建仓库：应用内走既有流程（含示例内容）；公共目录先校验能力与权限，
   * 不可用时回退应用内，并通过 outcome 告知调用方。
   */
  public static async create(context: common.Context, vm: VaultViewModel, name: string,
    kind: VaultLocationKind, seedDemo: boolean,
    useExisting: boolean = false): Promise<CreateVaultOutcome> {
    const outcome: CreateVaultOutcome = new CreateVaultOutcome();
    if (kind === VaultLocationKind.SANDBOX || !PublicVaultCreator.isSupported()) {
      await vm.createVault(name, seedDemo);
      outcome.created = true;
      return outcome;
    }
    const granted: boolean = await PublicVaultCreator.ensurePermission(context, kind);
    const base: string = granted ? PublicVaultCreator.baseDir(kind) : '';
    if (!granted || base.length === 0) {
      outcome.permissionDenied = true;
      await vm.createVault(name, seedDemo);
      outcome.created = true;
      return outcome;
    }
    const manager: VaultManager = await VaultManager.create(context);
    if (useExisting) {
      try {
        const attached: VaultInfo = await manager.attachVaultAt(name, base);
        await vm.refreshVaults();
        await vm.selectVault(attached);
        outcome.created = true;
        outcome.vault = attached;
      } catch (error) {
        const err: BusinessError = error as BusinessError;
        LOG.warn(`attach existing vault folder failed: ${err.message}`);
        outcome.folderMissing = true;
      }
      return outcome;
    }
    const vault: VaultInfo = await manager.createVaultAt(name, base);
    await vm.refreshVaults();
    await vm.selectVault(vault);
    outcome.created = true;
    outcome.vault = vault;
    return outcome;
  }
}
