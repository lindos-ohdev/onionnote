import { abilityAccessCtrl, bundleManager, common, Permissions, PermissionRequestResult }
  from '@kit.AbilityKit';
import { Environment, fileShare, picker } from '@kit.CoreFileKit';
import { BusinessError, deviceInfo } from '@kit.BasicServicesKit';
import { Logger } from '@ohos/common';
import { VaultInfo } from '@ohos/domain';
import { DbHelper, VaultDao, VaultManager } from '@ohos/vault';
import { VaultViewModel } from './VaultViewModel';

const LOG: Logger = new Logger('PublicVault');
const DOCUMENTS_PERMISSION: Permissions = 'ohos.permission.READ_WRITE_DOCUMENTS_DIRECTORY';

/** 仓库存储位置：应用内（沙箱）/ 文档目录 / 用户自选目录。 */
export enum VaultLocationKind {
  SANDBOX = 0,
  DOCUMENTS = 1,
  CUSTOM = 2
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
  /** 当前设备是否支持公共目录访问能力（官方明确 FolderObtain 仅 2in1/tablet 支持，手机返回 authResults=2）。 */
  public static isSupported(): boolean {
    return canIUse('SystemCapability.FileManagement.File.Environment.FolderObtain') &&
      deviceInfo.deviceType !== 'phone';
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
   * 启动前检查：恢复已持久化授权——①用户自选目录仓库激活持久化 uri；
   * ②若已登记 Documents 仓库但权限失效则拉起系统授权弹窗。
   */
  public static async ensureStoredVaultAccess(context: common.Context): Promise<void> {
    try {
      await DbHelper.init(context);
      const vaults: VaultInfo[] = await VaultDao.list(context);
      await PublicVaultCreator.activateCustomVaults(vaults);
      await PublicVaultCreator.ensureDocumentsIfNeeded(context, vaults);
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      LOG.warn(`ensure stored vault access failed, code=${err.code}`);
    }
  }

  private static async ensureDocumentsIfNeeded(context: common.Context,
    vaults: VaultInfo[]): Promise<void> {
    if (!PublicVaultCreator.isSupported() || PublicVaultCreator.hasPermission()) {
      return;
    }
    const docDir: string = PublicVaultCreator.baseDir(VaultLocationKind.DOCUMENTS);
    if (docDir.length === 0) {
      return;
    }
    const prefix: string = docDir.endsWith('/') ? docDir : `${docDir}/`;
    for (const vault of vaults) {
      if (vault.rootPath === docDir || vault.rootPath.startsWith(prefix)) {
        await PublicVaultCreator.ensurePermission(context, VaultLocationKind.DOCUMENTS, false);
        return;
      }
    }
  }

  /** 激活用户自选目录仓库的持久化授权（设备重启/应用重启后必需）。 */
  private static async activateCustomVaults(vaults: VaultInfo[]): Promise<void> {
    if (!PublicVaultCreator.isCustomSupported()) {
      return;
    }
    const policies: fileShare.PolicyInfo[] = [];
    for (const vault of vaults) {
      if (vault.locationType === 'userDir' && vault.rootUri.length > 0) {
        const policy: fileShare.PolicyInfo = {
          uri: vault.rootUri,
          operationMode: fileShare.OperationMode.READ_MODE | fileShare.OperationMode.WRITE_MODE
        };
        policies.push(policy);
      }
    }
    if (policies.length === 0) {
      return;
    }
    try {
      await fileShare.activatePermission(policies);
      LOG.info(`activated ${policies.length} custom vault permission(s)`);
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      LOG.warn(`activate custom vault permission failed, code=${err.code}`);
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

  /** 用户自选目录（DocumentViewPicker FOLDER）能力是否可用。 */
  public static isCustomSupported(): boolean {
    return canIUse('SystemCapability.FileManagement.UserFileService.FolderSelection');
  }

  /** 拉起系统目录选择器，返回用户所选目录 uri；取消/失败返回空串。 */
  public static async pickFolder(): Promise<string> {
    try {
      const options: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
      options.selectMode = picker.DocumentSelectMode.FOLDER;
      const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker();
      const uris: string[] = await documentPicker.select(options);
      return uris.length > 0 ? uris[0] : '';
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      LOG.warn(`pick folder failed, code=${err.code}`);
      return '';
    }
  }

  /** 持久化目录 uri 读写授权；失败仅告警（当前会话仍有临时授权可用）。 */
  private static async persistUri(uri: string): Promise<boolean> {
    if (!canIUse('SystemCapability.FileManagement.AppFileService.FolderAuthorization')) {
      return false;
    }
    try {
      const policy: fileShare.PolicyInfo = {
        uri: uri,
        operationMode: fileShare.OperationMode.READ_MODE | fileShare.OperationMode.WRITE_MODE
      };
      await fileShare.persistPermission([policy]);
      return true;
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      LOG.warn(`persist folder permission failed, code=${err.code}`);
      return false;
    }
  }

  /** 取消某用户自选目录仓库的持久化授权（删除仓库时调用，避免授权累积）。 */
  public static async revokeCustom(uri: string): Promise<void> {
    if (uri.length === 0 || !PublicVaultCreator.isCustomSupported()) {
      return;
    }
    try {
      const policy: fileShare.PolicyInfo = {
        uri: uri,
        operationMode: fileShare.OperationMode.READ_MODE | fileShare.OperationMode.WRITE_MODE
      };
      await fileShare.revokePermission([policy]);
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      LOG.warn(`revoke folder permission failed, code=${err.code}`);
    }
  }

  private static async createCustom(context: common.Context, vm: VaultViewModel, name: string,
    seedDemo: boolean): Promise<CreateVaultOutcome> {
    const outcome: CreateVaultOutcome = new CreateVaultOutcome();
    if (!PublicVaultCreator.isCustomSupported()) {
      await vm.createVault(name, seedDemo);
      outcome.created = true;
      return outcome;
    }
    const uri: string = await PublicVaultCreator.pickFolder();
    if (uri.length === 0) {
      outcome.folderMissing = true;
      return outcome;
    }
    // 持久化失败不中止（本次会话仍有临时授权），但必须留痕：重启后该仓库会进入「不可用」态，
    // 需要用户重新授权才能恢复，日志用于定位这类「重启后仓库变空」的反馈。
    const persisted: boolean = await PublicVaultCreator.persistUri(uri);
    if (!persisted) {
      LOG.warn(`custom vault permission not persisted, access may be lost after restart: ${uri}`);
    }
    const manager: VaultManager = await VaultManager.create(context);
    try {
      const vault: VaultInfo = await manager.createVaultFromFolderUri(name, uri);
      await vm.refreshVaults();
      await vm.selectVault(vault);
      outcome.created = true;
      outcome.vault = vault;
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      LOG.warn(`adopt custom vault folder failed: ${err.message}`);
      outcome.folderMissing = true;
    }
    return outcome;
  }

  /**
   * 创建仓库：应用内走既有流程（含示例内容）；文档目录先校验能力与权限；
   * 用户自选目录走系统 picker + 持久化授权。完全不可用时回退应用内并通过 outcome 告知调用方。
   */
  public static async create(context: common.Context, vm: VaultViewModel, name: string,
    kind: number, seedDemo: boolean,
    useExisting: boolean = false): Promise<CreateVaultOutcome> {
    const outcome: CreateVaultOutcome = new CreateVaultOutcome();
    if (kind === VaultLocationKind.CUSTOM) {
      return PublicVaultCreator.createCustom(context, vm, name, seedDemo);
    }
    if (kind === VaultLocationKind.SANDBOX || !PublicVaultCreator.isSupported()) {
      await vm.createVault(name, seedDemo);
      outcome.created = true;
      return outcome;
    }
    const granted: boolean = await PublicVaultCreator.ensurePermission(
      context, VaultLocationKind.DOCUMENTS, true);
    const base: string = granted ? PublicVaultCreator.baseDir(VaultLocationKind.DOCUMENTS) : '';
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
