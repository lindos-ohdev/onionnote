import { abilityAccessCtrl, bundleManager, common, Permissions, PermissionRequestResult }
  from '@kit.AbilityKit';
import { Environment } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '@ohos/common';
import { VaultInfo } from '@ohos/domain';
import { DbHelper, VaultDao, VaultManager } from '@ohos/vault';
import { VaultViewModel } from './VaultViewModel';

const LOG: Logger = new Logger('PublicVault');
const DOCUMENTS_PERMISSION: Permissions = 'ohos.permission.READ_WRITE_DOCUMENTS_DIRECTORY';

/** 仓库存储位置：应用内（沙箱）/ 文档目录。 */
export enum VaultLocationKind {
  SANDBOX = 0,
  DOCUMENTS = 1
}

/** 新建结果。 */
export class CreateVaultOutcome {
  public created: boolean = false;
  public permissionDenied: boolean = false;
  public folderMissing: boolean = false;
  public vault: VaultInfo | null = null;
}

/**
 * 公共目录仓库创建：在 Documents 下建立或纳管用户可见的仓库文件夹，
 * 便于文件管理器、Git 与外部编辑器直接访问。
 *
 * 平台与合规约束：目录环境能力 FolderObtain 仅 2in1 与平板（API 26+）支持，手机不可用，
 * 因此入口必须先用 isSupported() 门控；READ_WRITE_DOCUMENTS_DIRECTORY 为 user_grant 权限，
 * API 12+ 权限级别虽为 normal，但官方兼容文档要求仍在 AGC 按受限权限申请 ACL 与 Profile。
 */
export class PublicVaultCreator {
  /** 当前设备是否支持公共目录访问能力。 */
  public static isSupported(): boolean {
    return canIUse('SystemCapability.FileManagement.File.Environment.FolderObtain');
  }

  /** 校验当前是否已获 Documents 目录读写权限。 */
  public static hasPermission(): boolean {
    try {
      const bundleInfo: bundleManager.BundleInfo = bundleManager.getBundleInfoForSelfSync(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      const tokenId: number = bundleInfo.appInfo.accessTokenId;
      const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      return atManager.checkAccessTokenSync(tokenId, DOCUMENTS_PERMISSION) ===
        abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      LOG.warn(`check documents dir permission failed, code=${err.code}`);
      return false;
    }
  }

  /**
   * 申请文档目录读写权限；应用内位置直接放行。
   * 已授权时直接返回；若用户此前已拒绝（未弹窗），可在主动交互时拉起权限设置引导授权。
   */
  public static async ensurePermission(context: common.Context,
    kind: VaultLocationKind, allowSettingPrompt: boolean = true): Promise<boolean> {
    if (kind === VaultLocationKind.SANDBOX) {
      return true;
    }
    if (PublicVaultCreator.hasPermission()) {
      return true;
    }
    const perms: Permissions[] = [DOCUMENTS_PERMISSION];
    try {
      const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      const result: PermissionRequestResult = await atManager.requestPermissionsFromUser(context, perms);
      const granted: boolean = result.authResults.length > 0 && result.authResults[0] === 0;
      LOG.info(`documents dir permission granted=${granted} codes=${result.authResults.join(',')}`);
      if (granted) {
        return true;
      }
      const dialogShown: boolean = result.dialogShownResults !== undefined &&
        result.dialogShownResults.length > 0 && result.dialogShownResults[0];
      if (!dialogShown && allowSettingPrompt) {
        const settingResult: abilityAccessCtrl.GrantStatus[] =
          await atManager.requestPermissionOnSetting(context, perms);
        const grantedOnSetting: boolean = settingResult.length > 0 &&
          settingResult[0] === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
        LOG.info(`documents dir permission on setting granted=${grantedOnSetting}`);
        return grantedOnSetting;
      }
      return false;
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      LOG.warn(`request documents dir permission failed, code=${err.code}`);
      return false;
    }
  }

  /**
   * 启动前检查：若已登记位于 Documents 下的仓库但当前权限失效（撤销或单次授权过期），
   * 触发系统授权弹窗恢复访问后再加载仓库列表；无 Documents 仓库时不请求权限。
   */
  public static async ensureStoredDocumentsPermission(context: common.Context): Promise<void> {
    if (!PublicVaultCreator.isSupported() || PublicVaultCreator.hasPermission()) {
      return;
    }
    try {
      const docDir: string = PublicVaultCreator.baseDir(VaultLocationKind.DOCUMENTS);
      if (docDir.length === 0) {
        return;
      }
      await DbHelper.init(context);
      const vaults: VaultInfo[] = await VaultDao.list(context);
      const prefix: string = docDir.endsWith('/') ? docDir : `${docDir}/`;
      let hasDocumentsVault: boolean = false;
      for (const vault of vaults) {
        if (vault.rootPath === docDir || vault.rootPath.startsWith(prefix)) {
          hasDocumentsVault = true;
          break;
        }
      }
      if (hasDocumentsVault) {
        await PublicVaultCreator.ensurePermission(context, VaultLocationKind.DOCUMENTS, false);
      }
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      LOG.warn(`ensure stored documents permission failed, code=${err.code}`);
    }
  }

  /** 文档目录绝对路径；应用内、能力不支持或不可用时返回空串。 */
  public static baseDir(kind: VaultLocationKind): string {
    if (kind !== VaultLocationKind.DOCUMENTS || !PublicVaultCreator.isSupported()) {
      return '';
    }
    try {
      return Environment.getUserDocumentDir();
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      LOG.warn(`resolve documents dir failed, code=${err.code}`);
    }
    return '';
  }

  /**
   * 创建仓库：应用内走既有流程（含示例内容）；文档目录先校验能力与权限，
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
    const granted: boolean = await PublicVaultCreator.ensurePermission(context, kind, true);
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
