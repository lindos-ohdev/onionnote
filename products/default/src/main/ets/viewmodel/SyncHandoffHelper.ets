import { SyncStatus } from '@ohos/domain';
import { VaultPath } from '@ohos/vault';

/** 跨端最近编辑接续提示数据。 */
export class SyncHandoffHint {
  vaultId: number = 0;
  path: string = '';
  title: string = '';
  remoteMtimeMs: number = 0;
}

/**
 * 同步接续提示筛选器：在前台 WebDAV 拉取完成后判断是否提示用户
 * 「云端刚刚更新了某篇笔记，点击继续编辑」。
 */
export class SyncHandoffHelper {
  /** 默认接续时间窗口：30 分钟内其他端有编辑即视为可接续会话。 */
  public static readonly DEFAULT_WINDOW_MS: number = 30 * 60 * 1000;
  /** 允许跨设备系统时钟轻微超前容差（5 分钟）。 */
  private static readonly MAX_CLOCK_SKEW_MS: number = 5 * 60 * 1000;

  public static pickHandoffCandidate(vaultId: number, status: SyncStatus,
    currentSelectedPath: string, isEditing: boolean, nowMs: number,
    windowMs: number = SyncHandoffHelper.DEFAULT_WINDOW_MS): SyncHandoffHint | null {
    if (vaultId <= 0 || status.pendingDownloads <= 0 || status.latestPulledNotePath.length === 0) {
      return null;
    }
    const path: string = status.latestPulledNotePath;
    if (isEditing && currentSelectedPath === path) {
      return null;
    }
    const mtimeMs: number = status.latestPulledNoteMtime;
    if (mtimeMs <= 0) {
      return null;
    }
    const ageMs: number = nowMs - mtimeMs;
    if (ageMs > windowMs || mtimeMs - nowMs > SyncHandoffHelper.MAX_CLOCK_SKEW_MS) {
      return null;
    }
    const hint: SyncHandoffHint = new SyncHandoffHint();
    hint.vaultId = vaultId;
    hint.path = path;
    hint.title = VaultPath.basenameWithoutExt(path);
    hint.remoteMtimeMs = mtimeMs;
    return hint;
  }
}
