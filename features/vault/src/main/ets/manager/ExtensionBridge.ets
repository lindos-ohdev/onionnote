import { common } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';
import { VaultInfo } from '@ohos/domain';
import { Logger } from '@ohos/common';
import { DbHelper } from '../db/DbHelper';

const LOG: Logger = new Logger('ExtensionBridge');

const KEY_LAST_VAULT_ID: string = 'last_vault_id';
const KEY_SHARE_PREFIX: string = 'ext_share_vault_';
const KEY_NEW_NOTE_LOC_PREFIX: string = 'ext_new_note_loc_';
const KEY_BACKUP_RESTORED: string = 'ext_backup_restored';

/** 跨进程持久化的仓库默认新建笔记位置设置。 */
export class VaultNewNoteLocation {
  mode: string = 'root';
  folder: string = '';
}

/** Extension 写入笔记后的轻量跨进程通知载荷。 */
export class ShareNotifyPayload {
  vaultId: number = -1;
  timestamp: number = 0;
  path: string = '';
}

/**
 * 主进程与 ExtensionAbility（Form / Share / Backup）之间的多进程安全桥接层。
 *
 * 根因说明：HarmonyOS Preferences 为单进程内存缓存且非多进程安全，跨进程读写会丢更新或损坏；
 * 因此活跃仓标识与扩展变更通知统一落入 SQLite RDB `app_state` 表（WAL + ACID 多进程安全），
 * 并按 `vaultId` 隔离通知键，消除多仓互相覆盖。
 */
export class ExtensionBridge {
  /** 从仓库列表中优先解析上次活跃仓库；未命中时回退首个仓库，空列表返回 null。 */
  public static resolveActiveVaultFromList(vaults: VaultInfo[], lastVaultId: number): VaultInfo | null {
    if (vaults.length === 0) {
      return null;
    }
    if (lastVaultId > 0) {
      for (const vault of vaults) {
        if (vault.id === lastVaultId) {
          return vault;
        }
      }
    }
    return vaults[0];
  }

  /** 持久化当前活跃仓库 ID 到 RDB，供其他 Extension 进程实时读取。 */
  public static async saveActiveVaultId(context: common.Context, vaultId: number): Promise<void> {
    if (vaultId <= 0) {
      return;
    }
    try {
      await DbHelper.init(context);
      await ExtensionBridge.putState(KEY_LAST_VAULT_ID, `${vaultId}`);
    } catch (error) {
      LOG.warn('saveActiveVaultId failed');
    }
  }

  /** 读取 RDB 中持久化的活跃仓库 ID 并匹配当前仓库对象。 */
  public static async resolveActiveVault(context: common.Context,
    vaults: VaultInfo[]): Promise<VaultInfo | null> {
    if (vaults.length === 0) {
      return null;
    }
    let lastVaultId: number = -1;
    try {
      await DbHelper.init(context);
      const raw: string | null = await ExtensionBridge.getState(KEY_LAST_VAULT_ID);
      if (raw !== null && /^\d+$/.test(raw)) {
        lastVaultId = Number(raw);
      }
    } catch (error) {
      LOG.warn('read active vault from RDB failed');
    }
    return ExtensionBridge.resolveActiveVaultFromList(vaults, lastVaultId);
  }

  /** 序列化跨进程分享/卡片回写通知载荷（vaultId|timestamp|path）。 */
  public static encodeShareNotify(vaultId: number, timestamp: number, path: string): string {
    if (vaultId <= 0 || path.length === 0) {
      return '';
    }
    return `${vaultId}|${Math.max(0, Math.floor(timestamp))}|${path}`;
  }

  /** 解析跨进程分享/卡片回写通知载荷；格式非法时返回 null。 */
  public static parseShareNotify(raw: string): ShareNotifyPayload | null {
    const trimmed: string = raw.trim();
    if (trimmed.length === 0) {
      return null;
    }
    const firstSep: number = trimmed.indexOf('|');
    if (firstSep <= 0) {
      return null;
    }
    const secondSep: number = trimmed.indexOf('|', firstSep + 1);
    if (secondSep <= firstSep + 1) {
      return null;
    }
    const vaultIdStr: string = trimmed.substring(0, firstSep);
    const tsStr: string = trimmed.substring(firstSep + 1, secondSep);
    const path: string = trimmed.substring(secondSep + 1);
    if (!/^\d+$/.test(vaultIdStr) || !/^\d+$/.test(tsStr) || path.length === 0) {
      return null;
    }
    const vaultId: number = Number(vaultIdStr);
    const timestamp: number = Number(tsStr);
    if (!Number.isFinite(vaultId) || vaultId <= 0 || !Number.isFinite(timestamp) || timestamp < 0) {
      return null;
    }
    const payload: ShareNotifyPayload = new ShareNotifyPayload();
    payload.vaultId = vaultId;
    payload.timestamp = timestamp;
    payload.path = path;
    return payload;
  }

  /** 按仓库隔离记录分享/卡片扩展落盘通知，供对应仓库切入前台时刷新。 */
  public static async markShareSaved(context: common.Context, vaultId: number,
    path: string): Promise<void> {
    const encoded: string = ExtensionBridge.encodeShareNotify(vaultId, Date.now(), path);
    if (encoded.length === 0) {
      return;
    }
    try {
      await DbHelper.init(context);
      await ExtensionBridge.putState(`${KEY_SHARE_PREFIX}${vaultId}`, encoded);
    } catch (error) {
      LOG.warn('markShareSaved failed');
    }
  }

  /** 消费并清空指定仓库的扩展落盘通知（不误清其他仓库未读通知）。 */
  public static async consumeShareSavedForVault(context: common.Context,
    vaultId: number): Promise<ShareNotifyPayload | null> {
    if (vaultId <= 0) {
      return null;
    }
    const key: string = `${KEY_SHARE_PREFIX}${vaultId}`;
    try {
      await DbHelper.init(context);
      const raw: string | null = await ExtensionBridge.takeState(key);
      if (raw === null) {
        return null;
      }
      return ExtensionBridge.parseShareNotify(raw);
    } catch (error) {
      LOG.warn('consumeShareSavedForVault failed');
      return null;
    }
  }

  /** 净化跨进程共享的相对目录（拒绝 `..` 逃逸、隐藏目录与 conflicts）。 */
  private static sanitizeSharedFolder(raw: string): string {
    const slash: string = raw.trim().replace(/\\/g, '/');
    if (slash.length === 0) {
      return '';
    }
    const rawParts: string[] = slash.split('/');
    for (const seg of rawParts) {
      if (seg === '..') {
        return '';
      }
    }
    const cleanParts: string[] = [];
    for (const seg of rawParts) {
      const trimmed: string = seg.trim();
      if (trimmed.length === 0 || trimmed === '.') {
        continue;
      }
      if (trimmed.startsWith('.') || (cleanParts.length === 0 && trimmed === 'conflicts')) {
        return '';
      }
      cleanParts.push(trimmed);
    }
    return cleanParts.join('/');
  }

  /** 序列化仓库默认新建笔记位置（mode|folder）。 */
  public static encodeNewNoteLocation(mode: string, folder: string): string {
    const safeMode: string = (mode === 'current' || mode === 'folder') ? mode : 'root';
    const safeFolder: string = safeMode === 'folder' ? ExtensionBridge.sanitizeSharedFolder(folder) : '';
    return `${safeMode}|${safeFolder}`;
  }

  /** 解析仓库默认新建笔记位置；非法值回退为 root。 */
  public static parseNewNoteLocation(raw: string): VaultNewNoteLocation {
    const res: VaultNewNoteLocation = new VaultNewNoteLocation();
    const trimmed: string = raw.trim();
    const sep: number = trimmed.indexOf('|');
    if (sep <= 0) {
      return res;
    }
    const mode: string = trimmed.substring(0, sep);
    const folder: string = trimmed.substring(sep + 1);
    if (mode === 'folder') {
      const cleanFolder: string = ExtensionBridge.sanitizeSharedFolder(folder);
      res.mode = cleanFolder.length > 0 ? 'folder' : 'root';
      res.folder = cleanFolder;
      return res;
    }
    res.mode = mode === 'current' ? 'current' : 'root';
    res.folder = '';
    return res;
  }

  /** 持久化仓库默认新建笔记位置到 RDB，供 :share 等扩展进程跨进程读取。 */
  public static async saveVaultNewNoteLocation(context: common.Context, vaultId: number,
    mode: string, folder: string): Promise<void> {
    if (vaultId <= 0) {
      return;
    }
    try {
      await DbHelper.init(context);
      const encoded: string = ExtensionBridge.encodeNewNoteLocation(mode, folder);
      await ExtensionBridge.putState(`${KEY_NEW_NOTE_LOC_PREFIX}${vaultId}`, encoded);
    } catch (error) {
      LOG.warn('saveVaultNewNoteLocation failed');
    }
  }

  /** 在扩展进程中解析目标仓库的默认保存目录（仅 folder 模式返回子目录，其余返回根目录空串）。 */
  public static async resolveVaultNewNoteFolder(context: common.Context,
    vaultId: number): Promise<string> {
    if (vaultId <= 0) {
      return '';
    }
    try {
      await DbHelper.init(context);
      const raw: string | null = await ExtensionBridge.getState(`${KEY_NEW_NOTE_LOC_PREFIX}${vaultId}`);
      if (raw === null) {
        return '';
      }
      const parsed: VaultNewNoteLocation = ExtensionBridge.parseNewNoteLocation(raw);
      return parsed.mode === 'folder' ? parsed.folder : '';
    } catch (error) {
      LOG.warn('resolveVaultNewNoteFolder failed');
      return '';
    }
  }

  /** 消费并清空任意最近一条扩展落盘通知。 */
  public static async consumeShareSaved(context: common.Context): Promise<ShareNotifyPayload | null> {
    try {
      await DbHelper.init(context);
      const store: relationalStore.RdbStore = await DbHelper.getStore();
      const args: Array<relationalStore.ValueType> = [`${KEY_SHARE_PREFIX}%`];
      const result = await store.querySql(
        'SELECT key, value FROM app_state WHERE key LIKE ? ORDER BY updated_at DESC LIMIT 1', args);
      let key: string = '';
      let raw: string = '';
      if (result.goToFirstRow()) {
        key = result.getString(0);
        raw = result.getString(1);
      }
      result.close();
      if (key.length === 0 || raw.length === 0) {
        return null;
      }
      await store.executeSql('DELETE FROM app_state WHERE key = ?', [key]);
      return ExtensionBridge.parseShareNotify(raw);
    } catch (error) {
      LOG.warn('consumeShareSaved failed');
      return null;
    }
  }

  /** 标记应用数据刚经过系统备份恢复，提示主进程校准索引。 */
  public static async markBackupRestored(context: common.Context): Promise<void> {
    try {
      await DbHelper.init(context);
      await ExtensionBridge.putState(KEY_BACKUP_RESTORED, '1');
    } catch (error) {
      LOG.warn('markBackupRestored failed');
    }
  }

  /** 消费并复位系统备份恢复标记。 */
  public static async consumeBackupRestored(context: common.Context): Promise<boolean> {
    try {
      await DbHelper.init(context);
      const raw: string | null = await ExtensionBridge.takeState(KEY_BACKUP_RESTORED);
      return raw === '1';
    } catch (error) {
      LOG.warn('consumeBackupRestored failed');
      return false;
    }
  }

  private static async putState(key: string, value: string): Promise<void> {
    const store: relationalStore.RdbStore = await DbHelper.getStore();
    const args: Array<relationalStore.ValueType> = [key, value, Date.now()];
    await store.executeSql(
      'INSERT INTO app_state (key, value, updated_at) VALUES (?, ?, ?) ' +
      'ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at', args);
  }

  private static async getState(key: string): Promise<string | null> {
    const store: relationalStore.RdbStore = await DbHelper.getStore();
    const result = await store.querySql('SELECT value FROM app_state WHERE key = ? LIMIT 1', [key]);
    let value: string | null = null;
    if (result.goToFirstRow()) {
      value = result.getString(0);
    }
    result.close();
    return value;
  }

  private static async takeState(key: string): Promise<string | null> {
    const store: relationalStore.RdbStore = await DbHelper.getStore();
    const result = await store.querySql('SELECT value FROM app_state WHERE key = ? LIMIT 1', [key]);
    let value: string | null = null;
    if (result.goToFirstRow()) {
      value = result.getString(0);
    }
    result.close();
    if (value !== null) {
      await store.executeSql('DELETE FROM app_state WHERE key = ?', [key]);
    }
    return value;
  }
}
