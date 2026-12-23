import { Logger } from '@ohos/common';
import { VaultInfo } from '@ohos/domain';
import { RepoFs, RepoFsFactory, FsMeta } from './RepoFs';
import { TemplateEngine } from './TemplateEngine';
import { VaultPath } from './VaultPath';

const LOG: Logger = new Logger('OnionNoteTemplates');

/** JSON 解析用原始模板配置结构（ArkTS 严格模式单次断言）。 */
interface RawTemplateSettings {
  folder?: string;
  dateFormat?: string;
  timeFormat?: string;
}

/** 仓库级模板配置（对齐 Obsidian 核心模板插件）。 */
export class TemplateSettings {
  folder: string = TemplateEngine.TEMPLATES_DIR;
  dateFormat: string = TemplateEngine.DEFAULT_DATE_FORMAT;
  timeFormat: string = TemplateEngine.DEFAULT_TIME_FORMAT;
}

/**
 * 仓库内模板设置持久化（`<vaultRoot>/.onionnote/templates.json`）。
 *
 * 支持只读回退 Obsidian 的 `.obsidian/templates.json`，
 * 并在均无配置时自动探测常见模板目录（Templates / templates / 模板）。
 */
export class TemplateStorage {
  public static readonly RELATIVE_PATH: string = '.onionnote/templates.json';
  public static readonly OBSIDIAN_RELATIVE_PATH: string = '.obsidian/templates.json';
  private static readonly FALLBACK_DIRS: string[] = ['Templates', 'templates', '模板'];

  /** 净化模板目录相对路径，拒绝越界与系统隐藏目录。 */
  public static sanitizeFolder(folder: string): string {
    const rawSlash: string = folder.trim().replace(/\\/g, '/');
    if (rawSlash.split('/').includes('..')) {
      return TemplateEngine.TEMPLATES_DIR;
    }
    let cleaned: string = VaultPath.normalize(rawSlash);
    while (cleaned.endsWith('/')) {
      cleaned = cleaned.substring(0, cleaned.length - 1);
    }
    if (cleaned.length === 0 || cleaned === '.') {
      return TemplateEngine.TEMPLATES_DIR;
    }
    const segments: string[] = cleaned.split('/');
    if (segments[0] === 'conflicts' ||
      segments.some((seg: string): boolean => seg.startsWith('.'))) {
      return TemplateEngine.TEMPLATES_DIR;
    }
    return cleaned;
  }

  /** 净化日期/时间格式串。 */
  public static sanitizeFormat(format: string, fallback: string): string {
    const trimmed: string = format.trim();
    return trimmed.length > 0 ? trimmed : fallback;
  }

  /** 解析 JSON 文本为 TemplateSettings。 */
  public static parse(raw: string): TemplateSettings | null {
    const trimmed: string = raw.trim();
    if (trimmed.length === 0) {
      return null;
    }
    try {
      const parsed: RawTemplateSettings = JSON.parse(trimmed) as RawTemplateSettings;
      const settings: TemplateSettings = new TemplateSettings();
      if (typeof parsed.folder === 'string' && parsed.folder.trim().length > 0) {
        settings.folder = TemplateStorage.sanitizeFolder(parsed.folder);
      }
      if (typeof parsed.dateFormat === 'string' && parsed.dateFormat.trim().length > 0) {
        settings.dateFormat = parsed.dateFormat.trim();
      }
      if (typeof parsed.timeFormat === 'string' && parsed.timeFormat.trim().length > 0) {
        settings.timeFormat = parsed.timeFormat.trim();
      }
      return settings;
    } catch (error) {
      LOG.warn('parse template settings json failed');
      return null;
    }
  }

  /** 读取仓库有效模板配置：`.onionnote/templates.json` → `.obsidian/templates.json` → 目录探测。 */
  public static resolve(vault: VaultInfo): TemplateSettings {
    const repo: RepoFs | null = TemplateStorage.repoOf(vault);
    if (repo === null) {
      return new TemplateSettings();
    }
    const own: TemplateSettings | null = TemplateStorage.readFile(repo, TemplateStorage.RELATIVE_PATH);
    if (own !== null) {
      return own;
    }
    const obsidian: TemplateSettings | null =
      TemplateStorage.readFile(repo, TemplateStorage.OBSIDIAN_RELATIVE_PATH);
    if (obsidian !== null) {
      return obsidian;
    }
    const detected: TemplateSettings = new TemplateSettings();
    for (const candidate of TemplateStorage.FALLBACK_DIRS) {
      try {
        const meta: FsMeta | null = repo.stat(candidate);
        if (meta !== null && meta.isDir) {
          detected.folder = candidate;
          break;
        }
      } catch (_ignored) {
      }
    }
    return detected;
  }

  /** 原子写入 `<vaultRoot>/.onionnote/templates.json`。 */
  public static async write(vault: VaultInfo, settings: TemplateSettings): Promise<boolean> {
    const repo: RepoFs | null = TemplateStorage.repoOf(vault);
    if (repo === null) {
      return false;
    }
    const normalized: TemplateSettings = new TemplateSettings();
    normalized.folder = TemplateStorage.sanitizeFolder(settings.folder);
    normalized.dateFormat = TemplateStorage.sanitizeFormat(
      settings.dateFormat, TemplateEngine.DEFAULT_DATE_FORMAT);
    normalized.timeFormat = TemplateStorage.sanitizeFormat(
      settings.timeFormat, TemplateEngine.DEFAULT_TIME_FORMAT);
    const doc: RawTemplateSettings = {
      folder: normalized.folder,
      dateFormat: normalized.dateFormat,
      timeFormat: normalized.timeFormat
    };
    const payload: string = JSON.stringify(doc, null, 2);
    try {
      await repo.writeText(TemplateStorage.RELATIVE_PATH, payload);
      return true;
    } catch (error) {
      LOG.warn(`write template settings failed: ${TemplateStorage.RELATIVE_PATH}`);
      return false;
    }
  }

  private static repoOf(vault: VaultInfo): RepoFs | null {
    if (vault.rootPath.length === 0 && vault.rootUri.length === 0) {
      return null;
    }
    return RepoFsFactory.forVault(vault.rootPath, vault.locationType, vault.rootUri);
  }

  private static readFile(repo: RepoFs, relativePath: string): TemplateSettings | null {
    try {
      if (!repo.exists(relativePath)) {
        return null;
      }
      return TemplateStorage.parse(repo.readText(relativePath));
    } catch (error) {
      LOG.warn(`read template settings failed: ${relativePath}`);
      return null;
    }
  }
}
