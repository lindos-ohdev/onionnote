import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { SyncConfig, VaultInfo } from '@ohos/domain';
import { Logger } from '@ohos/common';
import { RepoFs, RepoFsFactory } from '@ohos/vault';
import { WebDavProvider } from '@ohos/sync';
import { EditorToolbarConfig, EditorToolbarPrefs } from '../view/design/EditorToolbarPrefs';

const LOG: Logger = new Logger('OnionNoteSettingsSync');
const PREF_STORE: string = 'onionnote_preferences';
const FORM_PREF_STORE: string = 'onionnote_form_prefs';
const META_UPDATED_AT_PREFIX: string = 'settings_backup_updated_at_';
const META_LAST_HASH_PREFIX: string = 'settings_backup_last_hash_';

/** 允许随仓库同步的安全非敏感全局配置键（严禁包含 WebDAV 账号/密码/URL/设备路径/卡片 ID）。 */
const MAIN_PREF_KEYS: string[] = [
  'fontSize',
  'themeMode',
  'doubleTapToEdit',
  'loadRemoteImages',
  'showCodeLineNumbers',
  'lineHeightScale',
  'paragraphSpacingScale',
  'letterSpacing',
  'note_sort_mode',
  'editor_toolbar_config_v1'
];

const FORM_PREF_KEYS: string[] = [
  'quick_task_tag',
  'quick_task_heading',
  'quick_task_insert_top',
  'quick_task_show_completed'
];

/** 按仓库隔离的目录偏好键（仓库内 JSON 存无 vaultId 的语义键，恢复时映射回当前 vaultId）。 */
interface VaultScopedSettings {
  newNoteLocationMode?: string;
  newNoteFolder?: string;
  dailyNoteFolder?: string;
  dailyNoteMonthlySubdir?: boolean;
}

interface ToolbarConfigStable {
  order: string[];
  hidden: string[];
  overflow: string[];
  useDefaultDividers: boolean;
}

interface SettingsPayloadSig {
  main: Record<string, string | number | boolean>;
  form: Record<string, string | number | boolean>;
  vault: VaultScopedSettings;
}

interface SettingsBackupDocRaw {
  version?: number;
  updatedAt?: number;
  main?: Record<string, string | number | boolean>;
  form?: Record<string, string | number | boolean>;
  vault?: VaultScopedSettings;
  dailyNoteMonthlySubdir?: boolean;
}

interface SettingsBackupDoc {
  version: number;
  updatedAt: number;
  main: Record<string, string | number | boolean>;
  form: Record<string, string | number | boolean>;
  vault: VaultScopedSettings;
}

/**
 * 应用非敏感配置项的仓库内持久化与 WebDAV 双向同步（`.onionnote/settings.json`）。
 *
 * - 哈希与时间戳按 `vaultId` 隔离，杜绝多仓库互踩；
 * - 剥离高频变动的工具栏点击频次 `counts`，避免打字点加粗就触发跨设备 LWW 覆盖；
 * - 卸载重装 / 恢复数据后，空本地偏好（updatedAt = 0）永远不会覆盖远端已有配置；
 * - 严格白名单校验，绝不将 WebDAV 地址/账号/密码/本地字体绝对路径写入仓库；
 * - 读写 `onionnote_form_prefs` 前先清跨进程缓存，与 `:form` 进程保持一致。
 */
export class AppSettingsBackup {
  public static readonly RELATIVE_PATH: string = '.onionnote/settings.json';

  private static repoOf(vault: VaultInfo): RepoFs | null {
    if (vault.rootPath.length === 0 && vault.rootUri.length === 0) {
      return null;
    }
    return RepoFsFactory.forVault(vault.rootPath, vault.locationType, vault.rootUri);
  }

  private static async getFreshFormPrefs(context: common.Context): Promise<preferences.Preferences> {
    try {
      await preferences.removePreferencesFromCache(context, FORM_PREF_STORE);
    } catch (_err) {
    }
    return await preferences.getPreferences(context, FORM_PREF_STORE);
  }

  /** 将 toolbar 配置 JSON 剥离高频 `counts`，只保留稳定的布局/显隐/托盘配置。 */
  private static stripToolbarCounts(rawJson: string): string {
    try {
      const parsed: Partial<EditorToolbarConfig> = JSON.parse(rawJson) as Partial<EditorToolbarConfig>;
      const normalized: EditorToolbarConfig = EditorToolbarPrefs.normalizeConfig(parsed);
      const stable: ToolbarConfigStable = {
        order: normalized.order,
        hidden: normalized.hidden,
        overflow: normalized.overflow,
        useDefaultDividers: normalized.useDefaultDividers
      };
      return JSON.stringify(stable);
    } catch (_err) {
      return rawJson;
    }
  }

  /** 将远端恢复的 toolbar 布局与本机已有点击频次 `counts` 合并。 */
  private static mergeToolbarCounts(remoteJson: string, localJson: string): string {
    try {
      const remoteCfg: EditorToolbarConfig = EditorToolbarPrefs.normalizeConfig(
        JSON.parse(remoteJson) as Partial<EditorToolbarConfig>);
      if (localJson.length > 0) {
        const localCfg: EditorToolbarConfig = EditorToolbarPrefs.normalizeConfig(
          JSON.parse(localJson) as Partial<EditorToolbarConfig>);
        remoteCfg.counts = localCfg.counts;
      }
      return JSON.stringify(remoteCfg);
    } catch (_err) {
      return remoteJson;
    }
  }

  private static readLocalVaultDoc(vault: VaultInfo): SettingsBackupDoc | null {
    const repo: RepoFs | null = AppSettingsBackup.repoOf(vault);
    if (repo === null) {
      return null;
    }
    try {
      if (!repo.exists(AppSettingsBackup.RELATIVE_PATH)) {
        return null;
      }
      return AppSettingsBackup.parseDoc(repo.readText(AppSettingsBackup.RELATIVE_PATH));
    } catch (_err) {
      return null;
    }
  }

  private static async writeLocalVaultDoc(vault: VaultInfo, doc: SettingsBackupDoc): Promise<void> {
    const repo: RepoFs | null = AppSettingsBackup.repoOf(vault);
    if (repo === null) {
      return;
    }
    try {
      await repo.writeText(AppSettingsBackup.RELATIVE_PATH, JSON.stringify(doc, null, 2));
    } catch (_err) {
      LOG.warn('write .onionnote/settings.json failed');
    }
  }

  private static parseDoc(raw: string): SettingsBackupDoc | null {
    try {
      const parsed: SettingsBackupDocRaw = JSON.parse(raw) as SettingsBackupDocRaw;
      if (parsed === null || typeof parsed !== 'object') {
        return null;
      }
      const doc: SettingsBackupDoc = {
        version: 1,
        updatedAt: typeof parsed.updatedAt === 'number' && !isNaN(parsed.updatedAt) ? parsed.updatedAt : 0,
        main: {},
        form: {},
        vault: {}
      };
      if (parsed.main !== undefined && parsed.main !== null && typeof parsed.main === 'object') {
        for (const key of MAIN_PREF_KEYS) {
          const val = parsed.main[key];
          if (typeof val === 'string' || typeof val === 'number' || typeof val === 'boolean') {
            doc.main[key] = key === 'editor_toolbar_config_v1' && typeof val === 'string'
              ? AppSettingsBackup.stripToolbarCounts(val)
              : val;
          }
        }
      }
      if (parsed.form !== undefined && parsed.form !== null && typeof parsed.form === 'object') {
        for (const key of FORM_PREF_KEYS) {
          const val = parsed.form[key];
          if (typeof val === 'string' || typeof val === 'number' || typeof val === 'boolean') {
            doc.form[key] = val;
          }
        }
      }
      if (parsed.vault !== undefined && parsed.vault !== null && typeof parsed.vault === 'object') {
        if (typeof parsed.vault.newNoteLocationMode === 'string') {
          doc.vault.newNoteLocationMode = parsed.vault.newNoteLocationMode;
        }
        if (typeof parsed.vault.newNoteFolder === 'string') {
          doc.vault.newNoteFolder = parsed.vault.newNoteFolder;
        }
        if (typeof parsed.vault.dailyNoteFolder === 'string') {
          doc.vault.dailyNoteFolder = parsed.vault.dailyNoteFolder;
        }
        if (typeof parsed.vault.dailyNoteMonthlySubdir === 'boolean') {
          doc.vault.dailyNoteMonthlySubdir = parsed.vault.dailyNoteMonthlySubdir;
        }
      } else if (typeof parsed.dailyNoteMonthlySubdir === 'boolean') {
        // 兼容早期顶层 dailyNoteMonthlySubdir 字段
        doc.vault.dailyNoteMonthlySubdir = parsed.dailyNoteMonthlySubdir;
      }
      return doc;
    } catch (_err) {
      return null;
    }
  }

  private static payloadSignature(doc: SettingsBackupDoc): string {
    const sig: SettingsPayloadSig = {
      main: doc.main,
      form: doc.form,
      vault: doc.vault
    };
    return JSON.stringify(sig);
  }

  private static async exportFromPrefs(context: common.Context, vaultId: number): Promise<SettingsBackupDoc> {
    const mainStore: preferences.Preferences = await preferences.getPreferences(context, PREF_STORE);
    const mainVals: Record<string, string | number | boolean> = {};
    for (const key of MAIN_PREF_KEYS) {
      if (await mainStore.has(key)) {
        const val: preferences.ValueType = await mainStore.get(key, '');
        if (typeof val === 'string' || typeof val === 'number' || typeof val === 'boolean') {
          mainVals[key] = key === 'editor_toolbar_config_v1' && typeof val === 'string'
            ? AppSettingsBackup.stripToolbarCounts(val)
            : val;
        }
      }
    }
    const formStore: preferences.Preferences = await AppSettingsBackup.getFreshFormPrefs(context);
    const formVals: Record<string, string | number | boolean> = {};
    for (const key of FORM_PREF_KEYS) {
      if (await formStore.has(key)) {
        const val: preferences.ValueType = await formStore.get(key, '');
        if (typeof val === 'string' || typeof val === 'number' || typeof val === 'boolean') {
          formVals[key] = val;
        }
      }
    }
    const vaultVals: VaultScopedSettings = {};
    if (await mainStore.has(`newNoteLocationMode_${vaultId}`)) {
      const v: preferences.ValueType = await mainStore.get(`newNoteLocationMode_${vaultId}`, 'root');
      if (typeof v === 'string') {
        vaultVals.newNoteLocationMode = v;
      }
    }
    if (await mainStore.has(`newNoteFolder_${vaultId}`)) {
      const v: preferences.ValueType = await mainStore.get(`newNoteFolder_${vaultId}`, '');
      if (typeof v === 'string') {
        vaultVals.newNoteFolder = v;
      }
    }
    if (await mainStore.has(`dailyNoteFolder_${vaultId}`)) {
      const v: preferences.ValueType = await mainStore.get(`dailyNoteFolder_${vaultId}`, '');
      if (typeof v === 'string') {
        vaultVals.dailyNoteFolder = v;
      }
    }
    if (await mainStore.has(`dailyNoteMonthlySubdir_${vaultId}`)) {
      const v: preferences.ValueType = await mainStore.get(`dailyNoteMonthlySubdir_${vaultId}`, true);
      if (typeof v === 'boolean') {
        vaultVals.dailyNoteMonthlySubdir = v;
      }
    }
    const doc: SettingsBackupDoc = {
      version: 1,
      updatedAt: 0,
      main: mainVals,
      form: formVals,
      vault: vaultVals
    };
    const hasAnyValue: boolean = Object.keys(doc.main).length > 0 ||
      Object.keys(doc.form).length > 0 || Object.keys(doc.vault).length > 0;
    const hashKey: string = `${META_LAST_HASH_PREFIX}${vaultId}`;
    const timeKey: string = `${META_UPDATED_AT_PREFIX}${vaultId}`;
    const prevHash: preferences.ValueType = await mainStore.get(hashKey, '');
    const prevTime: preferences.ValueType = await mainStore.get(timeKey, 0);
    const curHash: string = AppSettingsBackup.payloadSignature(doc);
    if (!hasAnyValue) {
      doc.updatedAt = 0;
    } else if (typeof prevHash === 'string' && prevHash === curHash && typeof prevTime === 'number' && prevTime > 0) {
      doc.updatedAt = prevTime;
    } else {
      doc.updatedAt = Date.now();
      await mainStore.put(hashKey, curHash);
      await mainStore.put(timeKey, doc.updatedAt);
      await mainStore.flush();
    }
    return doc;
  }

  private static async applyToPrefs(context: common.Context, vaultId: number, doc: SettingsBackupDoc): Promise<void> {
    const mainStore: preferences.Preferences = await preferences.getPreferences(context, PREF_STORE);
    const mainKeys: string[] = Object.keys(doc.main);
    for (const key of mainKeys) {
      const val = doc.main[key];
      if (key === 'editor_toolbar_config_v1' && typeof val === 'string') {
        const localRaw: preferences.ValueType = await mainStore.get(key, '');
        const merged: string = AppSettingsBackup.mergeToolbarCounts(val, typeof localRaw === 'string' ? localRaw : '');
        await mainStore.put(key, merged);
      } else {
        await mainStore.put(key, val);
      }
    }
    if (doc.vault.newNoteLocationMode !== undefined) {
      await mainStore.put(`newNoteLocationMode_${vaultId}`, doc.vault.newNoteLocationMode);
    }
    if (doc.vault.newNoteFolder !== undefined) {
      await mainStore.put(`newNoteFolder_${vaultId}`, doc.vault.newNoteFolder);
    }
    if (doc.vault.dailyNoteFolder !== undefined) {
      await mainStore.put(`dailyNoteFolder_${vaultId}`, doc.vault.dailyNoteFolder);
    }
    if (doc.vault.dailyNoteMonthlySubdir !== undefined) {
      await mainStore.put(`dailyNoteMonthlySubdir_${vaultId}`, doc.vault.dailyNoteMonthlySubdir);
    }
    const hash: string = AppSettingsBackup.payloadSignature(doc);
    await mainStore.put(`${META_LAST_HASH_PREFIX}${vaultId}`, hash);
    await mainStore.put(`${META_UPDATED_AT_PREFIX}${vaultId}`, doc.updatedAt);
    await mainStore.flush();

    const formKeys: string[] = Object.keys(doc.form);
    if (formKeys.length > 0) {
      const formStore: preferences.Preferences = await AppSettingsBackup.getFreshFormPrefs(context);
      for (const key of formKeys) {
        await formStore.put(key, doc.form[key]);
      }
      await formStore.flush();
    }
    EditorToolbarPrefs.invalidateCache();
  }

  /**
   * 双向同步非敏感配置（`.onionnote/settings.json`）。
   * 返回 true 表示从远端/本地恢复了更新的配置（调用方应重载内存态与桌面卡片）。
   */
  public static async sync(context: common.Context, vault: VaultInfo, config: SyncConfig): Promise<boolean> {
    if (config.serverUrl.trim().length === 0) {
      return false;
    }
    try {
      const localPrefs: SettingsBackupDoc = await AppSettingsBackup.exportFromPrefs(context, vault.id);
      const localFile: SettingsBackupDoc | null = AppSettingsBackup.readLocalVaultDoc(vault);
      let bestLocal: SettingsBackupDoc = localPrefs;
      if (localFile !== null && localFile.updatedAt > bestLocal.updatedAt) {
        bestLocal = localFile;
      }

      const provider: WebDavProvider = new WebDavProvider();
      await provider.connect(config);
      const remoteRaw: string | null = await provider.readRemoteMetadata(AppSettingsBackup.RELATIVE_PATH);
      const remoteDoc: SettingsBackupDoc | null = remoteRaw !== null ? AppSettingsBackup.parseDoc(remoteRaw) : null;

      if (bestLocal.updatedAt === 0 && (remoteDoc === null || remoteDoc.updatedAt === 0)) {
        return false;
      }

      if (remoteDoc !== null && remoteDoc.updatedAt > bestLocal.updatedAt) {
        await AppSettingsBackup.applyToPrefs(context, vault.id, remoteDoc);
        await AppSettingsBackup.writeLocalVaultDoc(vault, remoteDoc);
        LOG.info(`restored app settings from remote (vaultId=${vault.id}, updatedAt=${remoteDoc.updatedAt})`);
        return true;
      }

      let restoredFromLocalFile: boolean = false;
      if (localFile !== null && localFile.updatedAt > localPrefs.updatedAt) {
        await AppSettingsBackup.applyToPrefs(context, vault.id, localFile);
        restoredFromLocalFile = true;
      }
      if (localFile === null || bestLocal.updatedAt > localFile.updatedAt) {
        await AppSettingsBackup.writeLocalVaultDoc(vault, bestLocal);
      }
      if (remoteDoc === null || bestLocal.updatedAt > remoteDoc.updatedAt) {
        await provider.writeRemoteMetadata(AppSettingsBackup.RELATIVE_PATH, JSON.stringify(bestLocal, null, 2));
        LOG.info(`pushed app settings to remote (vaultId=${vault.id}, updatedAt=${bestLocal.updatedAt})`);
      }
      return restoredFromLocalFile;
    } catch (error) {
      LOG.warn(`sync app settings skipped: ${error instanceof Error ? error.message : String(error)}`);
      return false;
    }
  }
}
