import { fileIo } from '@kit.CoreFileKit';
import { Logger } from '@ohos/common';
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
  public static resolve(vaultRoot: string): TemplateSettings {
    const own: TemplateSettings | null = TemplateStorage.readFile(vaultRoot, TemplateStorage.RELATIVE_PATH);
    if (own !== null) {
      return own;
    }
    const obsidian: TemplateSettings | null =
      TemplateStorage.readFile(vaultRoot, TemplateStorage.OBSIDIAN_RELATIVE_PATH);
    if (obsidian !== null) {
      return obsidian;
    }
    const detected: TemplateSettings = new TemplateSettings();
    if (vaultRoot.length > 0) {
      for (const candidate of TemplateStorage.FALLBACK_DIRS) {
        try {
          const abs: string = VaultPath.absolute(vaultRoot, candidate);
          if (fileIo.accessSync(abs) && fileIo.statSync(abs).isDirectory()) {
            detected.folder = candidate;
            break;
          }
        } catch (_ignored) {
        }
      }
    }
    return detected;
  }

  /** 原子写入 `<vaultRoot>/.onionnote/templates.json`。 */
  public static write(vaultRoot: string, settings: TemplateSettings): boolean {
    if (vaultRoot.length === 0) {
      return false;
    }
    const target: string = VaultPath.absolute(vaultRoot, TemplateStorage.RELATIVE_PATH);
    const dir: string = VaultPath.dirname(target);
    const tempPath: string = `${target}.tmp`;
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
      if (dir.length > 0 && !fileIo.accessSync(dir)) {
        fileIo.mkdirSync(dir, true);
      }
      const file = fileIo.openSync(tempPath,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      try {
        fileIo.writeSync(file.fd, payload);
        fileIo.fsyncSync(file.fd);
      } finally {
        fileIo.closeSync(file);
      }
      fileIo.renameSync(tempPath, target);
      return true;
    } catch (error) {
      try {
        if (fileIo.accessSync(tempPath)) {
          fileIo.unlinkSync(tempPath);
        }
      } catch (_ignored) {
      }
      LOG.warn(`write template settings failed: ${target}`);
      return false;
    }
  }

  private static readFile(vaultRoot: string, relativePath: string): TemplateSettings | null {
    if (vaultRoot.length === 0) {
      return null;
    }
    const target: string = VaultPath.absolute(vaultRoot, relativePath);
    try {
      if (!fileIo.accessSync(target)) {
        return null;
      }
      return TemplateStorage.parse(fileIo.readTextSync(target));
    } catch (error) {
      LOG.warn(`read template settings failed: ${target}`);
      return null;
    }
  }
}
