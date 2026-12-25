/**
 * 仓库路径处理工具：统一使用 '/' 作为相对路径分隔符。
 */
export class VaultPath {
  /** 拼接仓库根路径与相对路径。 */
  public static join(root: string, relative: string): string {
    if (relative.length === 0) {
      return root;
    }
    return `${root}/${VaultPath.normalize(relative)}`;
  }

  /** 规范化相对路径：反斜杠转正斜杠，去掉前导 './' 与 '/'。 */
  public static normalize(relative: string): string {
    let result: string = relative.replace(/\\/g, '/');
    while (result.startsWith('./')) {
      result = result.substring(2);
    }
    while (result.startsWith('/')) {
      result = result.substring(1);
    }
    if (result.split('/').includes('..')) {
      const segments: string[] = result.split('/');
      const kept: string[] = [];
      for (const segment of segments) {
        if (segment !== '..') {
          kept.push(segment);
        }
      }
      result = kept.join('/');
    }
    return result;
  }

  /** 把相对路径转成绝对路径。 */
  public static absolute(root: string, relative: string): string {
    return VaultPath.join(root, relative);
  }

  /** 文件名（不含目录）。 */
  public static basename(path: string): string {
    const normalized: string = VaultPath.normalize(path);
    const index: number = normalized.lastIndexOf('/');
    return index < 0 ? normalized : normalized.substring(index + 1);
  }

  /** 文件名去掉扩展名。 */
  public static basenameWithoutExt(path: string): string {
    const name: string = VaultPath.basename(path);
    const index: number = name.lastIndexOf('.');
    return index <= 0 ? name : name.substring(0, index);
  }

  /** 默认日记根目录名。 */
  public static readonly DAILY_ROOT_DIR: string = '日记';

  /**
   * 判断笔记相对路径是否属于日记文件：
   * 命中当前配置的日记目录、历史默认 `日记/` 目录，或文件名符合 `YYYY-MM-DD` 前缀。
   */
  public static isDailyNotePath(path: string, dailyFolder: string = VaultPath.DAILY_ROOT_DIR): boolean {
    const normalized: string = VaultPath.normalize(path);
    const cleanCfg: string = VaultPath.cleanDailyFolder(dailyFolder);
    if (cleanCfg.length > 0 && normalized.startsWith(`${cleanCfg}/`)) {
      return true;
    }
    if (normalized.startsWith(`${VaultPath.DAILY_ROOT_DIR}/`)) {
      return true;
    }
    const base: string = VaultPath.basename(normalized);
    return base.length >= 10 && base.charAt(4) === '-' && base.charAt(7) === '-' &&
      /^\d{4}-\d{2}-\d{2}/.test(base);
  }

  /** 规范化日记根目录（去掉首尾斜杠；空串代表仓库根目录）。 */
  private static cleanDailyFolder(folder: string): string {
    let clean: string = VaultPath.normalize(folder.trim());
    while (clean.endsWith('/')) {
      clean = clean.substring(0, clean.length - 1);
    }
    return clean;
  }

  /** 按目录与是否按月分卷拼接日记相对路径。 */
  public static dailyNotePath(dateKey: string, rootDir: string = VaultPath.DAILY_ROOT_DIR,
    monthlySubdir: boolean = true): string {
    const cleanKey: string = VaultPath.normalize(dateKey).replace(/\.md$/i, '');
    const cleanDir: string = VaultPath.cleanDailyFolder(rootDir);
    const segments: string[] = [];
    if (cleanDir.length > 0) {
      segments.push(cleanDir);
    }
    if (monthlySubdir && cleanKey.length >= 7) {
      segments.push(cleanKey.substring(0, 7));
    }
    segments.push(`${cleanKey}.md`);
    return segments.join('/');
  }

  /** 返回同一天日记的候选路径（当前配置优先，兼容同目录平铺/分月、默认 `日记/` 与历史根目录日记）。 */
  public static dailyNoteCandidates(dateKey: string, rootDir: string = VaultPath.DAILY_ROOT_DIR,
    monthlySubdir: boolean = true): string[] {
    const cleanKey: string = VaultPath.normalize(dateKey).replace(/\.md$/i, '');
    const candidates: string[] = [
      VaultPath.dailyNotePath(cleanKey, rootDir, monthlySubdir),
      VaultPath.dailyNotePath(cleanKey, rootDir, !monthlySubdir),
      VaultPath.dailyNotePath(cleanKey, VaultPath.DAILY_ROOT_DIR, true),
      VaultPath.dailyNotePath(cleanKey, VaultPath.DAILY_ROOT_DIR, false),
      `${cleanKey}.md`
    ];
    const deduped: string[] = [];
    for (const candidate of candidates) {
      if (!deduped.includes(candidate)) {
        deduped.push(candidate);
      }
    }
    return deduped;
  }

  /** 目录名（不含末尾分隔符；若入参为绝对路径则保留前导 `/`）。 */
  public static dirname(path: string): string {
    const trimmed: string = path.trim();
    const isAbsolute: boolean = trimmed.startsWith('/') || trimmed.startsWith('\\');
    const normalized: string = VaultPath.normalize(path);
    const index: number = normalized.lastIndexOf('/');
    if (index <= 0) {
      return isAbsolute ? '/' : '';
    }
    const parent: string = normalized.substring(0, index);
    return isAbsolute ? `/${parent}` : parent;
  }

  /** 扩展名（小写，不含点），无扩展名时返回空串。 */
  public static extension(path: string): string {
    const name: string = VaultPath.basename(path);
    const index: number = name.lastIndexOf('.');
    return index <= 0 ? '' : name.substring(index + 1).toLowerCase();
  }

  /** 是否为 Markdown 笔记文件。 */
  public static isMarkdown(path: string): boolean {
    const ext: string = VaultPath.extension(path);
    return ext === 'md' || ext === 'markdown';
  }

  /** 是否包含以 '.' 开头的隐藏目录或文件（如 .history/、.trash/、.obsidian/、.onionnote/）。 */
  public static isHiddenPath(relative: string): boolean {
    const normalized: string = VaultPath.normalize(relative);
    if (normalized.length === 0) {
      return false;
    }
    const segments: string[] = normalized.split('/');
    for (const seg of segments) {
      if (seg.length > 0 && seg.startsWith('.')) {
        return true;
      }
    }
    return false;
  }

  /** 清理仓库名中的非法字符。 */
  public static sanitizeName(name: string): string {
    const cleaned: string = name.replace(/[\\/:*?"<>|\s]+/g, '_').trim();
    return cleaned.length === 0 ? 'vault' : cleaned;
  }
}
