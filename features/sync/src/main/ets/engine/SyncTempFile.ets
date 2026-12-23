import { fileIo } from '@kit.CoreFileKit';
import { Logger } from '@ohos/common';

const LOG: Logger = new Logger('OnionNoteSyncTemp');

/**
 * 同步临时文件工具：仅作用于 cacheDir 下的绝对路径临时文件
 * （下载中转、冲突二进制暂存），不涉及仓库 RepoFs 访问。
 */
export class SyncTempFile {
  /** 读取临时文件全部字节；文件结束或读取异常时返回已读部分。 */
  public static readFileBytes(path: string): ArrayBuffer {
    const file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
    try {
      const s: fileIo.Stat = fileIo.statSync(file.fd);
      const size: number = s.size > 0 ? s.size : 0;
      const buf: ArrayBuffer = new ArrayBuffer(size);
      let offset: number = 0;
      while (offset < size) {
        const read: number = fileIo.readSync(file.fd, buf, { offset: offset, length: size - offset });
        if (read <= 0) {
          break;
        }
        offset += read;
      }
      return buf;
    } finally {
      fileIo.closeSync(file);
    }
  }

  /** 存在才删，删除失败不掩盖原异常。 */
  public static removeSafe(path: string, label: string): void {
    if (path.length === 0) {
      return;
    }
    try {
      if (fileIo.accessSync(path)) {
        fileIo.unlinkSync(path);
      }
    } catch (error) {
      LOG.warn(`cleanup temp file failed (${label}): ${path}`);
    }
  }
}
