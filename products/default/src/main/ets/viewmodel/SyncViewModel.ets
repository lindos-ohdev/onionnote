import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { preferences } from '@kit.ArkData';
import { SyncConflict, SyncConfig, SyncPlanSummary, SyncSafetyReason, SyncState, SyncStatus,
  VaultInfo } from '@ohos/domain';
import { Logger, SecretStore } from '@ohos/common';
import { DiffLine, FileHistory, RepoFs, RepoFsFactory, SyncStateDao } from '@ohos/vault';
import { SyncEngine } from '@ohos/sync';
import { SyncHandoffHelper, SyncHandoffHint } from './SyncHandoffHelper';
import { AppSettingsBackup } from './AppSettingsBackup';

const LOG: Logger = new Logger('OnionNoteSyncVM');

/** 旧版全局 WebDAV 密码在系统加密存储中的别名（仅用于一次性迁移后清除）。 */
const LEGACY_PASSWORD_ALIAS: string = 'onionnote_webdav_password';
/** 按仓库隔离的 WebDAV 密码在系统加密存储中的别名前缀。 */
const PASSWORD_ALIAS_PREFIX: string = 'onionnote_webdav_password_';

/** 单个仓库的独立同步配置快照。 */
class VaultSyncStoredConfig {
  serverUrl: string = '';
  username: string = '';
  password: string = '';
  remoteRoot: string = 'onionnote';
  caCertPath: string = '';
  skipCertVerify: boolean = false;
  autoSync: boolean = false;
}

/** 单个仓库的独立运行时同步会话（引擎、状态、冲突、定时器完全按仓库隔离）。 */
class VaultSyncSession {
  readonly vaultId: number;
  readonly engine: SyncEngine = new SyncEngine();
  status: SyncStatus = new SyncStatus();
  conflicts: SyncConflict[] = [];
  pendingPlan: SyncPlanSummary = new SyncPlanSummary();
  awaitingConfirmation: boolean = false;
  confirmArmedAt: number = 0;
  syncing: boolean = false;
  cancelled: boolean = false;
  debounceTimer: number = -1;
  retryTimer: number = -1;
  queuedVault: VaultInfo | null = null;
  autoRetryCount: number = 0;
  lastPassiveTriggerAt: number = 0;
  lastAuthFailAt: number = 0;
  lastProblemAlertAt: number = 0;
  lastConflictSignature: string = '';

  constructor(vaultId: number) {
    this.vaultId = vaultId;
  }
}

/**
 * 同步视图模型：按仓库隔离配置持久化、加密凭据、同步执行与状态展示。
 */
@ObservedV2
export class SyncViewModel {
  @Trace activeVaultId: number = 0;
  @Trace configuredVaultIds: number[] = [];
  @Trace serverUrl: string = '';
  @Trace username: string = '';
  @Trace password: string = '';
  @Trace remoteRoot: string = 'onionnote';
  @Trace caCertPath: string = '';
  @Trace skipCertVerify: boolean = false;
  @Trace autoSync: boolean = false;
  @Trace syncSuccessToast: boolean = true;
  @Trace configured: boolean = false;
  @Trace status: SyncStatus = new SyncStatus();
  @Trace conflicts: SyncConflict[] = [];
  @Trace syncing: boolean = false;
  @Trace pendingPlan: SyncPlanSummary = new SyncPlanSummary();
  @Trace awaitingConfirmation: boolean = false;
  @Trace handoffHint: SyncHandoffHint | null = null;
  @Trace missingCredentialVaultCount: number = 0;
  @Trace activeVaultMissingCredential: boolean = false;

  private context: common.Context | null = null;
  private activeConfigLoaded: boolean = false;
  private sessions: Map<number, VaultSyncSession> = new Map<number, VaultSyncSession>();
  private knownVaultIds: number[] = [];
  private migrationChecked: boolean = false;
  private bindSeq: number = 0;
  private static readonly STORE: string = 'onionnote_sync';
  private static readonly MIGRATED_KEY: string = 'perVaultMigrated';
  private static readonly SYNC_SUCCESS_TOAST_KEY: string = 'syncSuccessToast';
  private static readonly EDIT_DEBOUNCE_MS: number = 1500;
  private static readonly PASSIVE_COOLDOWN_MS: number = 20000;
  private static readonly SILENT_RETRY_MS: number = 8000;
  /**
   * 安全确认武装延迟：闸门暂停后确认卡片刚渲染的短时间内忽略「确认继续」，
   * 防止穿透点击/双击投递的第二次点击恰好落在滑入原按钮位置的确认按钮上。
   */
  private static readonly CONFIRM_ARM_DELAY_MS: number = 800;
  /**
   * 认证失败(401/403)后的自动同步冷却期：期间挂起一切自动/无感同步。
   */
  private static readonly AUTH_FAIL_COOLDOWN_MS: number = 5 * 60 * 1000;
  /**
   * 后台同步失败弹窗冷却期：服务器故障/断网期间周期巡检会反复失败，
   * 冷却期内不重复弹窗打扰；手动「立即同步」不受此限制。
   */
  private static readonly PROBLEM_ALERT_COOLDOWN_MS: number = 30 * 60 * 1000;

  /** 同步完成后回调（携带所属仓库 ID，界面层须校验是否仍为当前仓库）。 */
  public onSyncComplete: ((vaultId: number) => void) | null = null;
  public onSettingsRestored: ((vaultId: number) => void) | null = null;
  /** 同步成功轻提示回调（仅在开关开启且手动同步或发生文件变更时触发）。 */
  public onSyncSuccessNotice: ((vaultId: number, message: string) => void) | null = null;
  /** 同步触发安全闸门暂停时回调（携带所属仓库 ID）。 */
  public onNeedsConfirm: ((vaultId: number, plan: SyncPlanSummary) => void) | null = null;
  /** 同步失败（关键问题）回调（携带所属仓库 ID）。 */
  public onSyncProblem: ((vaultId: number, message: string) => void) | null = null;
  /** 出现新的未处理冲突回调（携带所属仓库 ID）。 */
  public onNewConflicts: ((vaultId: number, count: number) => void) | null = null;

  /** 初始化上下文（配置按仓库绑定时按需加载，同时恢复同步成功提示偏好）。 */
  public async init(context: common.Context): Promise<void> {
    this.context = context;
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, SyncViewModel.STORE);
      const val: preferences.ValueType = await store.get(SyncViewModel.SYNC_SUCCESS_TOAST_KEY, true);
      if (typeof val === 'boolean') {
        this.syncSuccessToast = val;
      }
    } catch (_err) {
    }
  }

  /** 更新同步完成提示开关并持久化。 */
  public async setSyncSuccessToast(enabled: boolean): Promise<void> {
    this.syncSuccessToast = enabled;
    const context: common.Context | null = this.context;
    if (context === null) {
      return;
    }
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, SyncViewModel.STORE);
      await store.put(SyncViewModel.SYNC_SUCCESS_TOAST_KEY, enabled);
      await store.flush();
    } catch (_err) {
    }
  }

  /** 判断指定仓库是否已配置 WebDAV 同步。 */
  public isVaultConfigured(vaultId: number): boolean {
    return vaultId > 0 && this.configuredVaultIds.includes(vaultId);
  }

  /** 判断指定仓库当前是否处于可自动同步状态（配置已加载且开启自动同步）。 */
  public isActiveVaultAutoSyncReady(vaultId: number): boolean {
    return vaultId > 0 && vaultId === this.activeVaultId && this.activeConfigLoaded &&
      this.autoSync && this.serverUrl.trim().length > 0;
  }

  /**
   * 将同步视图模型绑定到当前仓库：
   * 1. 立即切换内存态为目标仓库的独立配置/会话（未就绪前阻止自动同步误跑）；
   * 2. 首次启动时把旧版全局同步配置精准迁移到实际同步过的仓库，绝不广播到其他仓库；
   * 3. 异步加载目标仓库配置，带竞态守卫防止快速切仓导致旧仓库配置写回界面。
   */
  public async bindVault(vault: VaultInfo, allVaults: VaultInfo[] = []): Promise<void> {
    const seq: number = ++this.bindSeq;
    this.activeVaultId = vault.id;
    this.activeConfigLoaded = false;
    this.handoffHint = null;
    this.activeVaultMissingCredential = false;
    this.recordKnownVaultIds(vault, allVaults);
    this.resetConfigFields();
    this.syncUiFromSession(vault.id);

    const context: common.Context | null = this.context;
    if (context === null) {
      return;
    }
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, SyncViewModel.STORE);
      await this.migrateLegacyIfNeeded(store, context, allVaults, vault.id);
      await this.refreshConfiguredVaultIds(store);
      if (seq !== this.bindSeq || vault.id <= 0 || this.activeVaultId !== vault.id) {
        return;
      }
      const loaded: VaultSyncStoredConfig = await this.readVaultConfig(store, vault.id);
      if (seq !== this.bindSeq || this.activeVaultId !== vault.id) {
        return;
      }
      this.applyStoredConfigToUi(loaded);
      this.activeConfigLoaded = true;
      const missingCred: boolean = SyncViewModel.isMissingRestoredCredential(
        loaded.serverUrl, loaded.username, loaded.password);
      this.activeVaultMissingCredential = missingCred;
      if (missingCred) {
        this.sessionOf(vault.id).lastAuthFailAt = Date.now();
      }
      this.syncUiFromSession(vault.id);
    } catch (error) {
      LOG.error(`bind vault sync config failed: vaultId=${vault.id}`);
    }
  }

  /** 保存当前激活仓库的 WebDAV 配置（快照 targetVaultId，防止异步切换串写）。 */
  public async save(): Promise<void> {
    const context: common.Context | null = this.context;
    const targetVaultId: number = this.activeVaultId;
    if (context === null || targetVaultId <= 0 || !this.activeConfigLoaded) {
      return;
    }
    const snapshot: VaultSyncStoredConfig = new VaultSyncStoredConfig();
    snapshot.serverUrl = this.serverUrl;
    snapshot.username = this.username;
    snapshot.password = this.password;
    snapshot.remoteRoot = this.remoteRoot;
    snapshot.caCertPath = this.caCertPath;
    snapshot.skipCertVerify = this.skipCertVerify;
    snapshot.autoSync = this.autoSync;
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, SyncViewModel.STORE);
      const isBlank: boolean = snapshot.serverUrl.trim().length === 0 &&
        snapshot.username.trim().length === 0 &&
        snapshot.password.length === 0 &&
        snapshot.caCertPath.length === 0 &&
        !snapshot.skipCertVerify &&
        !snapshot.autoSync &&
        (snapshot.remoteRoot.trim().length === 0 || snapshot.remoteRoot.trim() === 'onionnote');
      if (isBlank) {
        await SecretStore.remove(SyncViewModel.passwordAlias(targetVaultId));
        await this.eraseVaultConfigKeys(store, targetVaultId);
      } else {
        await this.writeVaultConfig(store, targetVaultId, snapshot);
        this.addKnownVaultId(targetVaultId);
      }
      await this.refreshConfiguredVaultIds(store);
      if (this.activeVaultId === targetVaultId) {
        this.configured = snapshot.serverUrl.trim().length > 0;
        if (snapshot.password.length > 0) {
          this.activeVaultMissingCredential = false;
          this.sessionOf(targetVaultId).lastAuthFailAt = 0;
        }
      }
    } catch (error) {
      LOG.error(`save sync config failed: vaultId=${targetVaultId}`);
    }
  }

  /** 清除当前激活仓库的 WebDAV 同步配置、自动同步、凭据与证书（不影响本地笔记）。 */
  public async clearCurrentVaultConfig(): Promise<void> {
    const targetVaultId: number = this.activeVaultId;
    if (targetVaultId <= 0) {
      return;
    }
    await this.deleteVaultConfig(targetVaultId);
  }

  /** 删除指定仓库的同步配置、运行态会话、加密密码与证书。 */
  public async deleteVaultConfig(vaultId: number): Promise<void> {
    if (vaultId <= 0) {
      return;
    }
    const existing: VaultSyncSession | undefined = this.sessions.get(vaultId);
    if (existing !== undefined) {
      existing.cancelled = true;
      existing.queuedVault = null;
      this.clearSessionDebounceTimer(existing);
      this.clearSessionRetryTimer(existing);
      this.sessions.delete(vaultId);
    }
    const context: common.Context | null = this.context;
    if (context !== null) {
      this.removeVaultCertFile(context, vaultId);
      await SecretStore.remove(SyncViewModel.passwordAlias(vaultId));
      try {
        const store: preferences.Preferences = await preferences.getPreferences(context, SyncViewModel.STORE);
        await this.eraseVaultConfigKeys(store, vaultId);
        this.knownVaultIds = this.knownVaultIds.filter((id: number): boolean => id !== vaultId);
        await this.refreshConfiguredVaultIds(store);
      } catch (error) {
        LOG.error(`delete vault sync config failed: vaultId=${vaultId}`);
      }
    }
    if (this.activeVaultId === vaultId) {
      this.handoffHint = null;
      this.activeVaultMissingCredential = false;
      this.resetConfigFields();
      this.syncUiFromSession(vaultId);
      this.activeConfigLoaded = true;
    }
  }

  /**
   * 计划自动同步（防抖合并：连续保存/编辑仅同步一次；若正在同步则排入同仓库队列）。
   */
  public scheduleAutoSync(vault: VaultInfo, delayMs: number = SyncViewModel.EDIT_DEBOUNCE_MS): void {
    if (vault.id <= 0 || !SyncViewModel.hasLocation(vault) ||
      vault.id !== this.activeVaultId || !this.activeConfigLoaded ||
      !this.autoSync || this.serverUrl.trim().length === 0) {
      return;
    }
    const session: VaultSyncSession = this.sessionOf(vault.id);
    if (session.awaitingConfirmation || this.isSessionInAuthFailCooldown(session)) {
      return;
    }
    if (session.syncing) {
      session.queuedVault = vault;
      return;
    }
    this.clearSessionDebounceTimer(session);
    session.debounceTimer = setTimeout((): void => {
      session.debounceTimer = -1;
      this.runSync(vault, false, false);
    }, delayMs);
  }

  /**
   * 启动、切仓或切回前台时触发轻量无感同步（带冷却节流，仅作用于当前已配置自动同步的仓库）。
   */
  public requestPassiveSync(vault: VaultInfo): void {
    if (vault.id <= 0 || !SyncViewModel.hasLocation(vault) ||
      vault.id !== this.activeVaultId || !this.activeConfigLoaded ||
      !this.autoSync || this.serverUrl.trim().length === 0) {
      return;
    }
    const session: VaultSyncSession = this.sessionOf(vault.id);
    if (session.awaitingConfirmation || session.syncing || this.isSessionInAuthFailCooldown(session)) {
      return;
    }
    const now: number = Date.now();
    if (now - session.lastPassiveTriggerAt < SyncViewModel.PASSIVE_COOLDOWN_MS) {
      return;
    }
    if (session.status.lastSyncAt > 0 && now - session.status.lastSyncAt < SyncViewModel.PASSIVE_COOLDOWN_MS) {
      return;
    }
    session.lastPassiveTriggerAt = now;
    this.scheduleAutoSync(vault, 600);
  }

  /** 释放全部仓库会话的防抖与重试定时器。 */
  public disposeTimers(): void {
    this.sessions.forEach((session: VaultSyncSession): void => {
      this.clearSessionDebounceTimer(session);
      this.clearSessionRetryTimer(session);
      session.queuedVault = null;
    });
  }

  private clearSessionDebounceTimer(session: VaultSyncSession): void {
    if (session.debounceTimer >= 0) {
      clearTimeout(session.debounceTimer);
      session.debounceTimer = -1;
    }
  }

  private clearSessionRetryTimer(session: VaultSyncSession): void {
    if (session.retryTimer >= 0) {
      clearTimeout(session.retryTimer);
      session.retryTimer = -1;
    }
  }

  /** 认证/配置类失败：整库不可达，自动同步进入冷却期等待用户修复。 */
  private static isAuthOrConfigError(message: string): boolean {
    return message.includes('(401)') ||
      message.includes('服务器地址') ||
      message.includes('认证失败');
  }

  /** 执行一次同步（严格绑定目标仓库配置与会话，并发仅在同仓库内合并补跑）。 */
  public async runSync(vault: VaultInfo, confirmed: boolean = false,
    userInitiated: boolean = false): Promise<void> {
    const context: common.Context | null = this.context;
    if (context === null || vault.id <= 0) {
      return;
    }
    const session: VaultSyncSession = this.sessionOf(vault.id);
    if (!SyncViewModel.hasLocation(vault)) {
      if (!session.syncing) {
        this.reportSyncSkipped(vault.id,
          this.resText($r('app.string.sync_error_no_location')), userInitiated);
      }
      return;
    }
    if (session.syncing) {
      if (!userInitiated && !session.awaitingConfirmation && !session.cancelled) {
        session.queuedVault = vault;
      }
      return;
    }
    session.syncing = true;
    const useActiveUiConfig: boolean = vault.id === this.activeVaultId && this.activeConfigLoaded;
    let config: SyncConfig = useActiveUiConfig ? this.buildConfigFromUi() : new SyncConfig();
    let startedEngine: boolean = false;
    try {
      if (useActiveUiConfig) {
        await this.save();
      } else {
        const stored: VaultSyncStoredConfig = await this.loadConfigForVault(vault.id);
        config = SyncViewModel.toSyncConfig(stored);
      }
      if (session.cancelled || this.sessions.get(vault.id) !== session) {
        return;
      }
      if (config.serverUrl.trim().length === 0) {
        this.reportSyncSkipped(vault.id,
          this.resText($r('app.string.sync_error_not_configured')), userInitiated);
        return;
      }
      this.clearSessionDebounceTimer(session);
      this.clearSessionRetryTimer(session);
      session.queuedVault = null;
      session.cancelled = false;
      if (userInitiated) {
        session.autoRetryCount = 0;
        session.lastAuthFailAt = 0;
      }
      startedEngine = true;
      const syncingStatus: SyncStatus = new SyncStatus();
      syncingStatus.state = SyncState.SYNCING;
      syncingStatus.message = 'syncing';
      syncingStatus.lastSyncAt = session.status.lastSyncAt;
      session.status = syncingStatus;
      this.syncUiFromSession(vault.id);
      const resultStatus: SyncStatus = await session.engine.sync(
        vault, config, context, confirmed, (): boolean => session.cancelled);
      if (session.cancelled || this.sessions.get(vault.id) !== session) {
        return;
      }
      session.status = resultStatus;
      session.conflicts = session.engine.getConflicts();
      if (session.status.state === SyncState.PAUSED) {
        session.pendingPlan = session.engine.getPendingPlan();
        session.awaitingConfirmation = true;
        session.confirmArmedAt = Date.now();
        this.syncUiFromSession(vault.id);
        if (this.onNeedsConfirm !== null) {
          this.onNeedsConfirm(vault.id, session.pendingPlan);
        }
        return;
      }
      session.awaitingConfirmation = false;
      session.pendingPlan = new SyncPlanSummary();
      if (session.status.state === SyncState.SUCCESS || session.status.state === SyncState.CONFLICT) {
        session.autoRetryCount = 0;
        session.lastAuthFailAt = 0;
      }
      if (session.status.state === SyncState.FAILED &&
        SyncViewModel.isAuthOrConfigError(session.status.message)) {
        session.lastAuthFailAt = Date.now();
        session.autoRetryCount = 0;
        LOG.warn(`auth/config failure (vaultId=${vault.id}), auto-sync paused for ` +
          `${Math.round(SyncViewModel.AUTH_FAIL_COOLDOWN_MS / 1000)}s`);
      }
      this.syncUiFromSession(vault.id);
      if (this.context !== null && session.status.state === SyncState.SUCCESS) {
        const ctx: common.Context = this.context;
        const vid: number = vault.id;
        AppSettingsBackup.sync(ctx, vault, config).then((restored: boolean): void => {
          if (restored && this.onSettingsRestored !== null) { this.onSettingsRestored(vid); }
        }).catch((): void => {});
      }
      if (this.onSyncComplete !== null && (userInitiated || session.status.pendingDownloads > 0 ||
        session.status.pendingTrashed > 0 || session.conflicts.length > 0 ||
        session.status.bookmarksUpdated || session.status.mtimesRepaired > 0)) {
        this.onSyncComplete(vault.id);
      }
      const hasChanges: boolean = session.status.pendingUploads > 0 ||
        session.status.pendingDownloads > 0 || session.status.pendingTrashed > 0 ||
        session.status.bookmarksUpdated;
      if (session.status.state === SyncState.SUCCESS && this.syncSuccessToast &&
        this.onSyncSuccessNotice !== null && (userInitiated || hasChanges)) {
        const msg: string = this.formatSuccessStatus(session.status);
        if (msg.length > 0) {
          this.onSyncSuccessNotice(vault.id, msg);
        }
      }
      if (!userInitiated && session.status.state === SyncState.FAILED &&
        config.autoSync && !SyncViewModel.isAuthOrConfigError(session.status.message) &&
        session.autoRetryCount < 1) {
        session.autoRetryCount++;
        const retryVault: VaultInfo = vault;
        session.retryTimer = setTimeout((): void => {
          session.retryTimer = -1;
          if (!session.cancelled && this.sessions.get(vault.id) === session) {
            this.runSync(retryVault, false, false);
          }
        }, SyncViewModel.SILENT_RETRY_MS);
      }
      if (session.status.state === SyncState.FAILED && session.retryTimer < 0) {
        this.notifySyncProblem(vault.id, session, session.status.message, userInitiated);
      }
      if (session.status.state === SyncState.CONFLICT) {
        this.notifyNewConflicts(vault.id, session);
      }
    } finally {
      session.syncing = false;
      const pending: VaultInfo | null = this.consumeQueuedVault(session);
      if (startedEngine) {
        this.syncUiFromSession(vault.id);
      }
      if (!session.cancelled && this.sessions.get(vault.id) === session &&
        pending !== null && pending.id === vault.id &&
        this.isActiveVaultAutoSyncReady(vault.id) && !session.awaitingConfirmation) {
        this.scheduleAutoSync(pending, 600);
      }
    }
  }

  /** 关闭跨端接续编辑提示条。 */
  public dismissHandoffHint(): void {
    this.handoffHint = null;
  }

  /** 根据本轮同步拉取结果，计算是否展示「跨端最近编辑接续条」。 */
  public refreshHandoffHint(vaultId: number, selectedPath: string, isEditing: boolean): void {
    if (vaultId <= 0 || vaultId !== this.activeVaultId) {
      return;
    }
    const session: VaultSyncSession | undefined = this.sessions.get(vaultId);
    if (session === undefined) {
      return;
    }
    const candidate: SyncHandoffHint | null = SyncHandoffHelper.pickHandoffCandidate(
      vaultId, session.status, selectedPath, isEditing, Date.now());
    if (candidate !== null) {
      this.handoffHint = candidate;
    }
  }

  /** 判断已配置账号的仓库是否处于「密码凭据缺失」状态（如系统克隆/升级后 AssetStore 未迁移）。 */
  public static isMissingRestoredCredential(serverUrl: string, username: string,
    password: string): boolean {
    return serverUrl.trim().length > 0 && username.trim().length > 0 && password.length === 0;
  }

  /**
   * 备份恢复后审计各已配置仓库的 AssetStore 凭据是否缺失：
   * 缺失密码的仓库暂停自动同步冷却，防止后台死循环 401，并统计总数供 UI 提示重填。
   */
  public async auditRestoredCredentials(vaults: VaultInfo[]): Promise<number> {
    const context: common.Context | null = this.context;
    if (context === null || vaults.length === 0) {
      this.missingCredentialVaultCount = 0;
      this.activeVaultMissingCredential = false;
      return 0;
    }
    let missingCount: number = 0;
    let activeMissing: boolean = false;
    try {
      const store: preferences.Preferences = await preferences.getPreferences(context, SyncViewModel.STORE);
      for (const vault of vaults) {
        if (vault.id <= 0) {
          continue;
        }
        const url: preferences.ValueType = await store.get(SyncViewModel.vaultKey(vault.id, 'serverUrl'), '');
        const user: preferences.ValueType = await store.get(SyncViewModel.vaultKey(vault.id, 'username'), '');
        if (typeof url !== 'string' || url.trim().length === 0 ||
          typeof user !== 'string' || user.trim().length === 0) {
          continue;
        }
        const alias: string = SyncViewModel.passwordAlias(vault.id);
        const secret: string | null = await SecretStore.get(alias);
        const legacyPass: preferences.ValueType = await store.get(SyncViewModel.vaultKey(vault.id, 'password'), '');
        const hasFallback: boolean = typeof legacyPass === 'string' && legacyPass.length > 0;
        if ((secret === null || secret.length === 0) && !hasFallback) {
          missingCount++;
          this.sessionOf(vault.id).lastAuthFailAt = Date.now();
          if (vault.id === this.activeVaultId) {
            activeMissing = true;
          }
        }
      }
    } catch (error) {
      LOG.warn('audit restored credentials failed');
    }
    this.missingCredentialVaultCount = missingCount;
    this.activeVaultMissingCredential = activeMissing;
    return missingCount;
  }

  private consumeQueuedVault(session: VaultSyncSession): VaultInfo | null {
    const queued: VaultInfo | null = session.queuedVault;
    session.queuedVault = null;
    return queued;
  }

  private isSessionInAuthFailCooldown(session: VaultSyncSession): boolean {
    return session.lastAuthFailAt > 0 &&
      Date.now() - session.lastAuthFailAt < SyncViewModel.AUTH_FAIL_COOLDOWN_MS;
  }

  /** 用户确认安全提示后继续执行同步；严格校验仓库匹配与武装延迟。 */
  public async confirmPendingSync(vault: VaultInfo): Promise<void> {
    if (vault.id <= 0 || vault.id !== this.activeVaultId || !this.activeConfigLoaded) {
      return;
    }
    const session: VaultSyncSession = this.sessionOf(vault.id);
    if (!session.awaitingConfirmation || session.confirmArmedAt === 0 ||
      Date.now() - session.confirmArmedAt < SyncViewModel.CONFIRM_ARM_DELAY_MS) {
      LOG.warn('sync confirm ignored: not armed or within arm delay');
      return;
    }
    session.confirmArmedAt = 0;
    await this.runSync(vault, true, true);
  }

  /** 取消当前仓库等待确认的同步，复位为安全空闲状态。 */
  public cancelPendingSync(): void {
    if (this.activeVaultId <= 0) {
      return;
    }
    const session: VaultSyncSession = this.sessionOf(this.activeVaultId);
    session.awaitingConfirmation = false;
    session.confirmArmedAt = 0;
    session.pendingPlan = new SyncPlanSummary();
    if (session.status.state === SyncState.PAUSED) {
      session.status = new SyncStatus();
    }
    this.syncUiFromSession(this.activeVaultId);
  }

  /**
   * 同步因前置条件缺失而未真正执行时，把原因写回状态（设置面板可见），
   * 并在用户手动触发时给出失败提醒——避免「点了同步但毫无反应」。
   */
  private reportSyncSkipped(vaultId: number, message: string, userInitiated: boolean): void {
    const session: VaultSyncSession = this.sessionOf(vaultId);
    const skipped: SyncStatus = new SyncStatus();
    skipped.state = SyncState.FAILED;
    skipped.message = message;
    skipped.lastSyncAt = session.status.lastSyncAt;
    session.status = skipped;
    session.conflicts = [];
    session.pendingPlan = new SyncPlanSummary();
    session.awaitingConfirmation = false;
    session.confirmArmedAt = 0;
    this.syncUiFromSession(vaultId);
    LOG.warn(`sync skipped: vaultId=${vaultId}, reason=${message}`);
    if (userInitiated) {
      this.notifySyncProblem(vaultId, session, message, true);
    }
  }

  private notifySyncProblem(vaultId: number, session: VaultSyncSession,
    message: string, userInitiated: boolean): void {
    const now: number = Date.now();
    if (!userInitiated && now - session.lastProblemAlertAt < SyncViewModel.PROBLEM_ALERT_COOLDOWN_MS) {
      return;
    }
    session.lastProblemAlertAt = now;
    if (this.onSyncProblem !== null) {
      this.onSyncProblem(vaultId, message);
    }
  }

  private notifyNewConflicts(vaultId: number, session: VaultSyncSession): void {
    const paths: string[] = [];
    for (const conflict of session.conflicts) {
      paths.push(conflict.path);
    }
    paths.sort();
    const signature: string = paths.join('\n');
    const changed: boolean = signature !== session.lastConflictSignature;
    session.lastConflictSignature = signature;
    if (session.conflicts.length > 0 && changed && this.onNewConflicts !== null) {
      this.onNewConflicts(vaultId, session.conflicts.length);
    }
  }

  /** 同步失败弹窗正文：失败原因 + 处理建议。 */
  public problemAlertMessage(message: string): string {
    const reason: string = message.length > 0
      ? this.resText($r('app.string.sync_status_failed'), message)
      : this.resText($r('app.string.sync_status_failed_plain'));
    return `${reason}\n\n${this.resText($r('app.string.sync_problem_hint'))}`;
  }

  /** 冲突提醒弹窗正文。 */
  public conflictAlertMessage(count: number): string {
    return this.resText($r('app.string.sync_conflict_alert_message'), count);
  }

  /** 从文件选择器 URI 导入 PEM 证书到当前仓库专属沙箱路径。 */
  public async importCert(uri: string): Promise<boolean> {
    const context: common.Context | null = this.context;
    const targetVaultId: number = this.activeVaultId;
    if (context === null || targetVaultId <= 0 || !this.activeConfigLoaded) {
      return false;
    }
    const destPath: string = SyncViewModel.certFilePath(context, targetVaultId);
    try {
      const src = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
      try {
        const dest = fileIo.openSync(destPath,
          fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
        try {
          fileIo.copyFileSync(src.fd, dest.fd);
        } finally {
          fileIo.closeSync(dest);
        }
      } finally {
        fileIo.closeSync(src);
      }
      if (this.activeVaultId !== targetVaultId) {
        return false;
      }
      this.caCertPath = destPath;
      await this.save();
      return true;
    } catch (error) {
      LOG.error('import cert failed');
      return false;
    }
  }

  /** 移除当前仓库已导入的自定义证书。 */
  public async clearCert(): Promise<void> {
    const context: common.Context | null = this.context;
    const targetVaultId: number = this.activeVaultId;
    if (context !== null && targetVaultId > 0) {
      this.removeVaultCertFile(context, targetVaultId);
    }
    if (this.activeVaultId === targetVaultId) {
      this.caCertPath = '';
      await this.save();
    }
  }

  /** 计算冲突文件与本地版本的行级差异（本地 → 远端冲突副本；二进制图片返回空）。 */
  public diffConflict(vault: VaultInfo, conflict: SyncConflict): DiffLine[] {
    if (!SyncViewModel.hasLocation(vault) || conflict.isBinary) {
      return [];
    }
    try {
      const repo: RepoFs = SyncViewModel.repoOf(vault);
      const localText: string = repo.exists(conflict.path) ? repo.readText(conflict.path) : '';
      const remoteText: string = repo.exists(conflict.conflictPath)
        ? repo.readText(conflict.conflictPath) : '';
      return FileHistory.diff(localText, remoteText);
    } catch (error) {
      LOG.warn('diff conflict failed');
      return [];
    }
  }

  /** 冲突处理：明确将本地版本推送覆盖远端并移除冲突副本。 */
  public async resolveConflictKeepLocal(vault: VaultInfo,
    conflict: SyncConflict): Promise<boolean> {
    const context: common.Context | null = this.context;
    if (context === null || vault.id <= 0 || !SyncViewModel.hasLocation(vault) ||
      vault.id !== this.activeVaultId || !this.activeConfigLoaded) {
      return false;
    }
    const session: VaultSyncSession = this.sessionOf(vault.id);
    if (session.syncing) {
      LOG.warn('resolve conflict rejected: sync in progress');
      return false;
    }
    const config: SyncConfig = this.buildConfigFromUi();
    session.syncing = true;
    this.syncUiFromSession(vault.id);
    try {
      await session.engine.pushConflictKeepLocal(vault, config, conflict, context);
      const repo: RepoFs = SyncViewModel.repoOf(vault);
      if (repo.exists(conflict.conflictPath)) {
        repo.remove(conflict.conflictPath);
      }
      this.removeConflictItem(session, conflict);
      this.syncUiFromSession(vault.id);
      return true;
    } catch (error) {
      LOG.warn('resolve keep local push failed');
      return false;
    } finally {
      session.syncing = false;
      this.syncUiFromSession(vault.id);
    }
  }

  /** 冲突处理：采用远端冲突副本覆盖本地（文本先存历史快照，支持图片附件），并刷新索引与基线。 */
  public async resolveConflictUseRemote(vault: VaultInfo,
    conflict: SyncConflict): Promise<boolean> {
    const context: common.Context | null = this.context;
    if (context === null || vault.id <= 0 || !SyncViewModel.hasLocation(vault) ||
      vault.id !== this.activeVaultId || !this.activeConfigLoaded) {
      return false;
    }
    const session: VaultSyncSession = this.sessionOf(vault.id);
    if (session.syncing) {
      LOG.warn('resolve conflict rejected: sync in progress');
      return false;
    }
    const config: SyncConfig = this.buildConfigFromUi();
    session.syncing = true;
    this.syncUiFromSession(vault.id);
    try {
      const repo: RepoFs = SyncViewModel.repoOf(vault);
      if (!repo.exists(conflict.conflictPath)) {
        return false;
      }
      if (conflict.isBinary) {
        repo.copy(conflict.conflictPath, conflict.path);
      } else {
        const remoteText: string = repo.readText(conflict.conflictPath);
        if (repo.exists(conflict.path)) {
          await FileHistory.snapshot(context, vault, conflict.path);
        }
        await repo.writeText(conflict.path, remoteText);
      }
      repo.remove(conflict.conflictPath);
      await SyncEngine.markConflictUseRemoteResolved(vault, config, conflict, context);
      this.removeConflictItem(session, conflict);
      this.syncUiFromSession(vault.id);
      if (this.onSyncComplete !== null) {
        this.onSyncComplete(vault.id);
      }
      return true;
    } catch (error) {
      LOG.warn('resolve use remote failed');
      return false;
    } finally {
      session.syncing = false;
      this.syncUiFromSession(vault.id);
    }
  }

  private static hasLocation(vault: VaultInfo): boolean {
    return vault.rootPath.length > 0 || vault.rootUri.length > 0;
  }

  private static repoOf(vault: VaultInfo): RepoFs {
    return RepoFsFactory.forVault(vault.rootPath, vault.locationType, vault.rootUri);
  }

  private removeConflictItem(session: VaultSyncSession, target: SyncConflict): void {
    session.conflicts = session.conflicts.filter((item: SyncConflict): boolean =>
      item.path !== target.path);
    if (session.conflicts.length === 0 && session.status.state === SyncState.CONFLICT) {
      const next: SyncStatus = new SyncStatus();
      next.state = SyncState.SUCCESS;
      next.message = 'success';
      next.lastSyncAt = session.status.lastSyncAt;
      next.pendingUploads = session.status.pendingUploads;
      next.pendingDownloads = session.status.pendingDownloads;
      session.status = next;
    }
  }

  /** 返回触发安全暂停原因的本地化文案。 */
  public safetyReasonText(reason: string): string {
    if (reason === SyncSafetyReason.TARGET_CHANGED) {
      return this.resText($r('app.string.sync_confirm_reason_target'));
    }
    if (reason === SyncSafetyReason.BULK_TRASH) {
      return this.resText($r('app.string.sync_confirm_reason_bulk'));
    }
    return this.resText($r('app.string.sync_confirm_reason_initial'));
  }

  /** 返回待确认计划的汇总说明文本。 */
  public safetySummaryText(): string {
    const p: SyncPlanSummary = this.pendingPlan;
    return this.resText($r('app.string.sync_confirm_summary'), p.uploads, p.downloads,
      p.trashes, p.conflicts);
  }

  /** 拼接弹窗确认正文（原因 + 数量统计 + 示例文件路径）。 */
  public safetyAlertMessage(): string {
    const parts: string[] = [
      this.safetyReasonText(this.pendingPlan.reason),
      this.safetySummaryText()
    ];
    if (this.pendingPlan.samplePaths.length > 0) {
      parts.push(this.resText($r('app.string.sync_confirm_samples'),
        this.pendingPlan.samplePaths.join('、')));
    }
    return parts.join('\n');
  }

  /** 状态展示文案（走资源，随系统语言）。 */
  public statusText(): string {
    if (this.status.state === SyncState.SYNCING) {
      return this.resText($r('app.string.sync_status_syncing'));
    }
    if (this.status.state === SyncState.PAUSED) {
      return this.resText($r('app.string.sync_status_paused'));
    }
    if (this.status.state === SyncState.SUCCESS) {
      return this.formatSuccessStatus(this.status);
    }
    if (this.status.state === SyncState.CONFLICT) {
      return this.resText($r('app.string.sync_status_conflict'), this.conflicts.length);
    }
    if (this.status.state === SyncState.FAILED) {
      return this.status.message.length > 0 ?
        this.resText($r('app.string.sync_status_failed'), this.status.message) :
        this.resText($r('app.string.sync_status_failed_plain'));
    }
    return this.resText($r('app.string.sync_status_idle'));
  }

  private formatSuccessStatus(st: SyncStatus): string {
    if (st.pendingTrashed > 0 || st.skippedRemoteDeletes > 0) {
      return this.resText($r('app.string.sync_status_success_detail'),
        st.pendingUploads, st.pendingDownloads, st.pendingTrashed, st.skippedRemoteDeletes);
    }
    return this.resText($r('app.string.sync_status_success'), st.pendingUploads, st.pendingDownloads);
  }

  private resText(resource: Resource, ...args: Array<string | number>): string {
    const context: common.Context | null = this.context;
    if (context === null) {
      return '';
    }
    try {
      return context.resourceManager.getStringSync(resource.id, ...args);
    } catch (error) {
      return '';
    }
  }

  // ==================== 内部按仓存储与迁移实现 ====================

  private sessionOf(vaultId: number): VaultSyncSession {
    let session: VaultSyncSession | undefined = this.sessions.get(vaultId);
    if (session === undefined) {
      session = new VaultSyncSession(vaultId);
      this.sessions.set(vaultId, session);
    }
    return session;
  }

  private syncUiFromSession(vaultId: number): void {
    if (vaultId !== this.activeVaultId) {
      return;
    }
    if (vaultId <= 0) {
      this.status = new SyncStatus();
      this.conflicts = [];
      this.syncing = false;
      this.pendingPlan = new SyncPlanSummary();
      this.awaitingConfirmation = false;
      return;
    }
    const session: VaultSyncSession | undefined = this.sessions.get(vaultId);
    if (session === undefined) {
      this.status = new SyncStatus();
      this.conflicts = [];
      this.syncing = false;
      this.pendingPlan = new SyncPlanSummary();
      this.awaitingConfirmation = false;
      return;
    }
    this.status = session.status;
    this.conflicts = session.conflicts;
    this.syncing = session.syncing;
    this.pendingPlan = session.pendingPlan;
    this.awaitingConfirmation = session.awaitingConfirmation;
  }

  private resetConfigFields(): void {
    this.serverUrl = '';
    this.username = '';
    this.password = '';
    this.remoteRoot = 'onionnote';
    this.caCertPath = '';
    this.skipCertVerify = false;
    this.autoSync = false;
    this.configured = false;
  }

  private applyStoredConfigToUi(cfg: VaultSyncStoredConfig): void {
    this.serverUrl = cfg.serverUrl;
    this.username = cfg.username;
    this.password = cfg.password;
    this.remoteRoot = cfg.remoteRoot.length > 0 ? cfg.remoteRoot : 'onionnote';
    this.caCertPath = cfg.caCertPath;
    this.skipCertVerify = cfg.skipCertVerify;
    this.autoSync = cfg.autoSync;
    this.configured = cfg.serverUrl.trim().length > 0;
  }

  private buildConfigFromUi(): SyncConfig {
    const config: SyncConfig = new SyncConfig();
    config.serverUrl = this.serverUrl;
    config.username = this.username;
    config.password = this.password;
    config.remoteRoot = this.remoteRoot;
    config.caCertPath = this.caCertPath;
    config.skipCertVerify = this.skipCertVerify;
    config.autoSync = this.autoSync;
    return config;
  }

  private static toSyncConfig(stored: VaultSyncStoredConfig): SyncConfig {
    const config: SyncConfig = new SyncConfig();
    config.serverUrl = stored.serverUrl;
    config.username = stored.username;
    config.password = stored.password;
    config.remoteRoot = stored.remoteRoot;
    config.caCertPath = stored.caCertPath;
    config.skipCertVerify = stored.skipCertVerify;
    config.autoSync = stored.autoSync;
    return config;
  }

  private static vaultKey(vaultId: number, field: string): string {
    return `v_${vaultId}_${field}`;
  }

  private static passwordAlias(vaultId: number): string {
    return `${PASSWORD_ALIAS_PREFIX}${vaultId}`;
  }

  private static certFilePath(context: common.Context, vaultId: number): string {
    return `${context.filesDir}/webdav-ca-${vaultId}.pem`;
  }

  private removeVaultCertFile(context: common.Context, vaultId: number): void {
    const certPath: string = SyncViewModel.certFilePath(context, vaultId);
    try {
      if (fileIo.accessSync(certPath)) {
        fileIo.unlinkSync(certPath);
      }
    } catch (error) {
      LOG.warn(`remove vault cert failed: vaultId=${vaultId}`);
    }
  }

  private recordKnownVaultIds(currentVault: VaultInfo, allVaults: VaultInfo[]): void {
    const ids: number[] = [];
    for (const v of allVaults) {
      if (v.id > 0 && !ids.includes(v.id)) {
        ids.push(v.id);
      }
    }
    if (currentVault.id > 0 && !ids.includes(currentVault.id)) {
      ids.push(currentVault.id);
    }
    this.knownVaultIds = ids;
  }

  private addKnownVaultId(vaultId: number): void {
    if (vaultId > 0 && !this.knownVaultIds.includes(vaultId)) {
      this.knownVaultIds.push(vaultId);
    }
  }

  private async refreshConfiguredVaultIds(store: preferences.Preferences): Promise<void> {
    const configuredIds: number[] = [];
    for (const vid of this.knownVaultIds) {
      const url: preferences.ValueType = await store.get(SyncViewModel.vaultKey(vid, 'serverUrl'), '');
      if (typeof url === 'string' && url.trim().length > 0) {
        configuredIds.push(vid);
      }
    }
    this.configuredVaultIds = configuredIds;
  }

  private async loadConfigForVault(vaultId: number): Promise<VaultSyncStoredConfig> {
    const context: common.Context | null = this.context;
    if (context === null || vaultId <= 0) {
      return new VaultSyncStoredConfig();
    }
    const store: preferences.Preferences = await preferences.getPreferences(context, SyncViewModel.STORE);
    return this.readVaultConfig(store, vaultId);
  }

  private async readVaultConfig(store: preferences.Preferences,
    vaultId: number): Promise<VaultSyncStoredConfig> {
    const cfg: VaultSyncStoredConfig = new VaultSyncStoredConfig();
    const url: preferences.ValueType = await store.get(SyncViewModel.vaultKey(vaultId, 'serverUrl'), '');
    const user: preferences.ValueType = await store.get(SyncViewModel.vaultKey(vaultId, 'username'), '');
    const legacyPass: preferences.ValueType = await store.get(SyncViewModel.vaultKey(vaultId, 'password'), '');
    const root: preferences.ValueType = await store.get(SyncViewModel.vaultKey(vaultId, 'remoteRoot'), 'onionnote');
    const cert: preferences.ValueType = await store.get(SyncViewModel.vaultKey(vaultId, 'caCertPath'), '');
    const skipCert: preferences.ValueType = await store.get(SyncViewModel.vaultKey(vaultId, 'skipCertVerify'), false);
    const auto: preferences.ValueType = await store.get(SyncViewModel.vaultKey(vaultId, 'autoSync'), false);
    if (typeof url === 'string') {
      cfg.serverUrl = url;
    }
    if (typeof user === 'string') {
      cfg.username = user;
    }
    cfg.password = await this.loadVaultPassword(store, vaultId,
      typeof legacyPass === 'string' ? legacyPass : '');
    if (typeof root === 'string' && root.length > 0) {
      cfg.remoteRoot = root;
    }
    if (typeof cert === 'string') {
      cfg.caCertPath = cert;
    }
    if (typeof skipCert === 'boolean') {
      cfg.skipCertVerify = skipCert;
    }
    if (typeof auto === 'boolean') {
      cfg.autoSync = auto;
    }
    return cfg;
  }

  private async loadVaultPassword(store: preferences.Preferences, vaultId: number,
    fallbackPlain: string): Promise<string> {
    const alias: string = SyncViewModel.passwordAlias(vaultId);
    const secret: string | null = await SecretStore.get(alias);
    if (secret !== null) {
      if (fallbackPlain.length > 0) {
        await store.put(SyncViewModel.vaultKey(vaultId, 'password'), '');
        await store.flush();
      }
      return secret;
    }
    if (fallbackPlain.length > 0 && await SecretStore.put(alias, fallbackPlain)) {
      await store.put(SyncViewModel.vaultKey(vaultId, 'password'), '');
      await store.flush();
    }
    return fallbackPlain;
  }

  private async writeVaultConfig(store: preferences.Preferences, vaultId: number,
    cfg: VaultSyncStoredConfig): Promise<void> {
    await store.put(SyncViewModel.vaultKey(vaultId, 'serverUrl'), cfg.serverUrl);
    await store.put(SyncViewModel.vaultKey(vaultId, 'username'), cfg.username);
    await store.put(SyncViewModel.vaultKey(vaultId, 'password'),
      await this.persistVaultPassword(vaultId, cfg.password));
    await store.put(SyncViewModel.vaultKey(vaultId, 'remoteRoot'), cfg.remoteRoot);
    await store.put(SyncViewModel.vaultKey(vaultId, 'caCertPath'), cfg.caCertPath);
    await store.put(SyncViewModel.vaultKey(vaultId, 'skipCertVerify'), cfg.skipCertVerify);
    await store.put(SyncViewModel.vaultKey(vaultId, 'autoSync'), cfg.autoSync);
    await store.flush();
  }

  private async eraseVaultConfigKeys(store: preferences.Preferences, vaultId: number): Promise<void> {
    await store.delete(SyncViewModel.vaultKey(vaultId, 'serverUrl'));
    await store.delete(SyncViewModel.vaultKey(vaultId, 'username'));
    await store.delete(SyncViewModel.vaultKey(vaultId, 'password'));
    await store.delete(SyncViewModel.vaultKey(vaultId, 'remoteRoot'));
    await store.delete(SyncViewModel.vaultKey(vaultId, 'caCertPath'));
    await store.delete(SyncViewModel.vaultKey(vaultId, 'skipCertVerify'));
    await store.delete(SyncViewModel.vaultKey(vaultId, 'autoSync'));
    await store.flush();
  }

  private async persistVaultPassword(vaultId: number, password: string): Promise<string> {
    const alias: string = SyncViewModel.passwordAlias(vaultId);
    if (password.length === 0) {
      await SecretStore.remove(alias);
      return '';
    }
    if (await SecretStore.put(alias, password)) {
      return '';
    }
    LOG.warn(`secure store unavailable (vaultId=${vaultId}), password kept in preferences`);
    return password;
  }

  /**
   * 一次性迁移旧版全局同步配置到实际同步过的仓库：
   * 通过 `sync_state` 的 `target_key` 精确匹配目标仓库，避免把配置广播污染到其他仓库。
   */
  private async migrateLegacyIfNeeded(store: preferences.Preferences, context: common.Context,
    allVaults: VaultInfo[], fallbackVaultId: number): Promise<void> {
    if (this.migrationChecked) {
      return;
    }
    const migrated: preferences.ValueType = await store.get(SyncViewModel.MIGRATED_KEY, false);
    if (migrated === true) {
      this.migrationChecked = true;
      return;
    }
    const legacyUrlVal: preferences.ValueType = await store.get('serverUrl', '');
    const legacyUrl: string = typeof legacyUrlVal === 'string' ? legacyUrlVal : '';
    if (legacyUrl.trim().length === 0) {
      await this.clearLegacyGlobalConfig(store, context);
      await store.put(SyncViewModel.MIGRATED_KEY, true);
      await store.flush();
      this.migrationChecked = true;
      return;
    }

    const legacyUserVal: preferences.ValueType = await store.get('username', '');
    const legacyPassVal: preferences.ValueType = await store.get('password', '');
    const legacyRootVal: preferences.ValueType = await store.get('remoteRoot', 'onionnote');
    const legacyCertVal: preferences.ValueType = await store.get('caCertPath', '');
    const legacySkipVal: preferences.ValueType = await store.get('skipCertVerify', false);
    const legacyAutoVal: preferences.ValueType = await store.get('autoSync', false);
    const legacySecret: string | null = await SecretStore.get(LEGACY_PASSWORD_ALIAS);

    const legacyCfg: VaultSyncStoredConfig = new VaultSyncStoredConfig();
    legacyCfg.serverUrl = legacyUrl;
    legacyCfg.username = typeof legacyUserVal === 'string' ? legacyUserVal : '';
    legacyCfg.password = legacySecret !== null ? legacySecret :
      (typeof legacyPassVal === 'string' ? legacyPassVal : '');
    legacyCfg.remoteRoot = typeof legacyRootVal === 'string' && legacyRootVal.length > 0 ?
      legacyRootVal : 'onionnote';
    const legacyCertPath: string = typeof legacyCertVal === 'string' ? legacyCertVal : '';
    legacyCfg.skipCertVerify = typeof legacySkipVal === 'boolean' ? legacySkipVal : false;
    legacyCfg.autoSync = typeof legacyAutoVal === 'boolean' ? legacyAutoVal : false;

    const targetIds: number[] = await this.resolveLegacyMigrationTargets(
      context, legacyCfg.serverUrl, legacyCfg.remoteRoot, allVaults, fallbackVaultId);
    if (targetIds.length === 0) {
      return;
    }

    for (const vid of targetIds) {
      const existingUrl: preferences.ValueType = await store.get(SyncViewModel.vaultKey(vid, 'serverUrl'), '');
      if (typeof existingUrl === 'string' && existingUrl.trim().length > 0) {
        continue;
      }
      const perVaultCfg: VaultSyncStoredConfig = new VaultSyncStoredConfig();
      perVaultCfg.serverUrl = legacyCfg.serverUrl;
      perVaultCfg.username = legacyCfg.username;
      perVaultCfg.password = legacyCfg.password;
      perVaultCfg.remoteRoot = legacyCfg.remoteRoot;
      perVaultCfg.skipCertVerify = legacyCfg.skipCertVerify;
      perVaultCfg.autoSync = legacyCfg.autoSync;
      perVaultCfg.caCertPath = this.copyLegacyCertForVault(context, legacyCertPath, vid);
      await this.writeVaultConfig(store, vid, perVaultCfg);
      this.addKnownVaultId(vid);
    }

    await this.clearLegacyGlobalConfig(store, context);
    await store.put(SyncViewModel.MIGRATED_KEY, true);
    await store.flush();
    this.migrationChecked = true;
    LOG.info(`migrated legacy global sync config to vault(s): ${targetIds.join(',')}`);
  }

  private async resolveLegacyMigrationTargets(context: common.Context, serverUrl: string,
    remoteRoot: string, allVaults: VaultInfo[], fallbackVaultId: number): Promise<number[]> {
    const validIds: Set<number> = new Set<number>();
    for (const v of allVaults) {
      if (v.id > 0) {
        validIds.add(v.id);
      }
    }
    if (fallbackVaultId > 0) {
      validIds.add(fallbackVaultId);
    }
    const targetIds: number[] = [];
    const legacyTargetKey: string = SyncEngine.buildTargetKey(serverUrl, remoteRoot);
    try {
      const vaultTargets: Map<number, string> = await SyncStateDao.listVaultTargets(context);
      vaultTargets.forEach((tkey: string, vid: number): void => {
        if (validIds.has(vid) && (tkey.length === 0 || tkey === legacyTargetKey)) {
          targetIds.push(vid);
        }
      });
    } catch (error) {
      LOG.warn('query sync_state targets during migration failed');
    }
    if (targetIds.length === 0) {
      if (fallbackVaultId > 0) {
        targetIds.push(fallbackVaultId);
      } else if (allVaults.length === 1 && allVaults[0].id > 0) {
        targetIds.push(allVaults[0].id);
      }
    }
    return targetIds;
  }

  private copyLegacyCertForVault(context: common.Context, legacyCertPath: string, vaultId: number): string {
    const defaultLegacyCert: string = `${context.filesDir}/webdav-ca.pem`;
    const sourcePath: string = legacyCertPath.length > 0 && fileIo.accessSync(legacyCertPath)
      ? legacyCertPath
      : (fileIo.accessSync(defaultLegacyCert) ? defaultLegacyCert : '');
    if (sourcePath.length === 0) {
      return '';
    }
    const destPath: string = SyncViewModel.certFilePath(context, vaultId);
    try {
      fileIo.copyFileSync(sourcePath, destPath);
      return destPath;
    } catch (error) {
      LOG.warn(`copy legacy cert failed for vaultId=${vaultId}`);
      return '';
    }
  }

  private async clearLegacyGlobalConfig(store: preferences.Preferences, context: common.Context): Promise<void> {
    await store.delete('serverUrl');
    await store.delete('username');
    await store.delete('password');
    await store.delete('remoteRoot');
    await store.delete('caCertPath');
    await store.delete('skipCertVerify');
    await store.delete('autoSync');
    await SecretStore.remove(LEGACY_PASSWORD_ALIAS);
    const defaultLegacyCert: string = `${context.filesDir}/webdav-ca.pem`;
    try {
      if (fileIo.accessSync(defaultLegacyCert)) {
        fileIo.unlinkSync(defaultLegacyCert);
      }
    } catch (_error) {
    }
  }
}
