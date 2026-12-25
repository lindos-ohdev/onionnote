import { RemoteEntry } from '@ohos/domain';
import { RepoFs } from '@ohos/vault';

/** 允许的本地与远端时间偏差阈值（秒）：规避 HTTP Date 秒级舍入与文件系统粒度抖动。 */
const DRIFT_TOLERANCE_SEC: number = 60;
/** 毫秒时间戳下界（> 1e11 约为 1973 年后的毫秒）。 */
const MS_THRESHOLD: number = 100000000000;
/** 合法秒时间戳下界（> 1e9 约为 2001 年后的秒）。 */
const SEC_THRESHOLD: number = 1000000000;

/**
 * 同步时间戳归一化与一致性修复辅助类（单一事实源）。
 *
 * - 统一处理 PROPFIND（毫秒）与 manifest 回退（秒）两种远端 mtime 单位；
 * - 对内容已确认一致的文件，**仅在远端时间严格早于本地超过 60 秒时**回写修复
 *   （避免不支持保留 mtime 的 WebDAV 服务器把 HTTP PUT 上传时刻反向覆盖旧笔记的真实修改时间）；
 * - 磁盘修复动作严格推迟到规划通过安全闸门后的落盘提交期执行，保持规划期只读无副作用；
 * - 修复后立即读回磁盘真实 mtime 更新 `verifiedEqualEntries` 与 `sync_state`，
 *   避免破坏 `SyncEngine.isHashReusable` 哈希缓存命中率。
 */
export class SyncMtimeHelper {
  /** 将远端 mtime（毫秒或秒）归一化为毫秒时间戳；无效值返回 0。 */
  public static toMtimeMs(raw: number): number {
    if (!Number.isFinite(raw)) {
      return 0;
    }
    if (raw > MS_THRESHOLD) {
      return raw;
    }
    if (raw > SEC_THRESHOLD) {
      return raw * 1000;
    }
    return 0;
  }

  /**
   * 判断内容已一致的文件是否需要用远端时间修复本地 mtime。
   * 仅当远端时间合法且严格早于本地超过 DRIFT_TOLERANCE_SEC（60s）时返回 true，
   * 防止 WebDAV PUT 上传时间把本地旧笔记覆盖成「刚刚」。
   */
  public static shouldRepairMtime(localMtimeSec: number, remoteRawMtime: number): boolean {
    if (!Number.isFinite(localMtimeSec)) {
      return false;
    }
    const remoteMs: number = SyncMtimeHelper.toMtimeMs(remoteRawMtime);
    if (remoteMs <= 0) {
      return false;
    }
    const remoteSec: number = Math.floor(remoteMs / 1000);
    return Math.floor(localMtimeSec) - remoteSec > DRIFT_TOLERANCE_SEC;
  }

  /** 拉取落盘后回写远端原始 mtime（兼容毫秒与秒）。 */
  public static applyRemoteMtime(repo: RepoFs, entry: RemoteEntry): void {
    const mtimeMs: number = SyncMtimeHelper.toMtimeMs(entry.mtime);
    if (mtimeMs > 0) {
      repo.utimes(entry.path, mtimeMs);
    }
  }

  /**
   * 在同步提交期批量执行 mtime 修复，并将磁盘真实回读的 mtime 写入 `verifiedEqualEntries`
   * 以便同一事务内同步更新 `sync_state.mtime`。返回实际修复的文件数。
   */
  public static applyRepairs(repo: RepoFs, repairs: Array<[RemoteEntry, RemoteEntry]>,
    verifiedEqualEntries: RemoteEntry[]): number {
    let fixed: number = 0;
    for (const pair of repairs) {
      const local: RemoteEntry = pair[0];
      const remote: RemoteEntry = pair[1];
      if (!SyncMtimeHelper.shouldRepairMtime(local.mtime, remote.mtime)) {
        continue;
      }
      const targetMs: number = SyncMtimeHelper.toMtimeMs(remote.mtime);
      repo.utimes(local.path, targetMs);
      const updated = repo.stat(local.path);
      if (updated !== null && updated.mtime !== local.mtime) {
        local.mtime = updated.mtime;
        if (!verifiedEqualEntries.includes(local)) {
          verifiedEqualEntries.push(local);
        }
        fixed++;
      }
    }
    return fixed;
  }
}
