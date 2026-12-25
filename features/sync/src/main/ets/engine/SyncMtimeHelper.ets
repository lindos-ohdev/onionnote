import { RemoteEntry } from '@ohos/domain';
import { Logger } from '@ohos/common';
import { RepoFs } from '@ohos/vault';

const LOG: Logger = new Logger('OnionNoteMtime');
/** 允许的本地与远端时间偏差阈值（秒）：规避 HTTP Date 秒级舍入与文件系统粒度抖动。 */
const DRIFT_TOLERANCE_SEC: number = 60;
/** 毫秒时间戳下界（> 1e11 约为 1973 年后的毫秒）。 */
const MS_THRESHOLD: number = 100000000000;
/** 合法秒时间戳下界（> 1e9 约为 2001 年后的秒）。 */
const SEC_THRESHOLD: number = 1000000000;

/**
 * 同步时间戳归一化与一致性修复辅助类（单一事实源）。
 *
 * - 统一处理 PROPFIND（毫秒）、HTTP Last-Modified（毫秒）与 manifest（秒/毫秒）多种时间源；
 * - 当 WebDAV 服务端在 HTTP PUT 时重置了 `<getlastmodified>`（变成上传时刻），只要清单记录的
 *   `sha256` 与实际内容一致且清单时间严格更早超过 60s，优先还原清单中记录的真实原始修改时间；
 * - 对外部编辑导致内容哈希变化的文件，绝不沿用过期清单时间，防止时间回退；
 * - 磁盘修复动作严格推迟到规划通过安全闸门后的落盘提交期执行，并回读磁盘 `mtime` 更新基线。
 */
export class SyncMtimeHelper {
  /** 大小写不敏感比较内容哈希（HarmonyOS hash.hash 输出大写 hex，其它客户端/服务端常为小写）；任一为空返回 false。 */
  public static sameHash(a: string, b: string): boolean {
    return a.length > 0 && b.length > 0 && a.toLowerCase() === b.toLowerCase();
  }

  /** 将远端 mtime（毫秒或秒）归一化为毫秒时间戳；无效值返回 0。 */
  public static toMtimeMs(raw: number): number {
    if (!Number.isFinite(raw)) {
      return 0;
    }
    if (raw > MS_THRESHOLD) {
      return Math.floor(raw);
    }
    if (raw > SEC_THRESHOLD) {
      return Math.floor(raw * 1000);
    }
    return 0;
  }

  /**
   * 计算拉取/修复时应采用的远端真实修改时间（毫秒）。
   * 若清单时间合法、与实际内容 `sha256` 严格匹配，且（PROPFIND 时间缺失或被 PUT 推新 >60s），
   * 优先采用清单时间以恢复真实修改时间。
   */
  public static resolveRemoteMtimeMs(entry: RemoteEntry, verifiedHash: string = ''): number {
    const propMs: number = SyncMtimeHelper.toMtimeMs(entry.mtime);
    const manifestMs: number = SyncMtimeHelper.toMtimeMs(entry.manifestMtime);
    const hashMatches: boolean = SyncMtimeHelper.sameHash(verifiedHash, entry.etag);
    if (manifestMs > 0 && hashMatches &&
      (propMs <= 0 || propMs - manifestMs > DRIFT_TOLERANCE_SEC * 1000)) {
      return manifestMs;
    }
    if (propMs > 0) {
      return propMs;
    }
    return manifestMs;
  }

  /**
   * 判断内容已一致的文件是否需要用远端时间修复本地 mtime。
   * 仅当远端时间合法且严格早于本地超过 DRIFT_TOLERANCE_SEC（60s）时返回 true，
   * 防止 WebDAV PUT 上传时间把本地旧笔记覆盖成「刚刚」。
   */
  public static shouldRepairMtime(localMtimeSec: number, remoteRawMtime: number,
    entry?: RemoteEntry, localHash: string = ''): boolean {
    if (!Number.isFinite(localMtimeSec)) {
      return false;
    }
    const remoteMs: number = entry !== undefined
      ? SyncMtimeHelper.resolveRemoteMtimeMs(entry, localHash)
      : SyncMtimeHelper.toMtimeMs(remoteRawMtime);
    if (remoteMs <= 0) {
      return false;
    }
    const remoteSec: number = Math.floor(remoteMs / 1000);
    return Math.floor(localMtimeSec) - remoteSec > DRIFT_TOLERANCE_SEC;
  }

  /** 拉取落盘后回写远端真实 mtime（兼容毫秒与秒、清单 sha256 还原与失败诊断日志）。 */
  public static applyRemoteMtime(repo: RepoFs, entry: RemoteEntry, downloadedHash: string = ''): number {
    const mtimeMs: number = SyncMtimeHelper.resolveRemoteMtimeMs(entry, downloadedHash);
    if (mtimeMs <= 0) {
      LOG.warn(`pull mtime missing/invalid: path=${entry.path} prop=${entry.mtime} manifest=${entry.manifestMtime}`);
      return 0;
    }
    repo.utimes(entry.path, mtimeMs);
    const after = repo.stat(entry.path);
    const targetSec: number = Math.floor(mtimeMs / 1000);
    if (after !== null && Math.abs(after.mtime - targetSec) > DRIFT_TOLERANCE_SEC) {
      LOG.warn(`pull utimes did not persist: path=${entry.path} want=${targetSec} got=${after.mtime}`);
    }
    return mtimeMs;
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
      if (!SyncMtimeHelper.shouldRepairMtime(local.mtime, remote.mtime, remote, local.etag)) {
        continue;
      }
      const targetMs: number = SyncMtimeHelper.resolveRemoteMtimeMs(remote, local.etag);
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
